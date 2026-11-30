import 'dart:convert';
import 'package:flutter/foundation.dart';

import 'log_redactor.dart';
import 'network_log_models.dart';
import 'curl_command_builder.dart';

typedef NetworkLogPrinter = void Function(String message);

/// Client-independent formatter and printer for network activity.
class NetworkLogger {
  NetworkLogger({
    this.config = const NetworkLogConfig(),
    NetworkLogPrinter? printer,
    LogRedactor? redactor,
  }) : printer = printer ?? _defaultPrinter,
       redactor =
           redactor ??
           LogRedactor(
             sensitiveHeaders: config.sensitiveHeaders,
             sensitiveJsonKeys: config.sensitiveJsonKeys,
           );

  final NetworkLogConfig config;
  final NetworkLogPrinter printer;
  final LogRedactor redactor;
  // ignore: avoid_print
  static void _defaultPrinter(String message) => print(message);
  bool get _enabled =>
      config.forceLogging ||
      (config.enabled && (kDebugMode || config.enableOnRelease));

  void logRequest(NetworkRequestLog request) => _safe(() {
    if (!_enabled || request.loggingDisabled || !config.logRequests) return;
    final b = StringBuffer(
      '${config.requestColor}┌─ ${request.method} ${redactor.redactUri(request.url)}\n',
    );
    if (config.logCurlCommand) b.writeln('│ cURL: ${curlCommand(request)}');
    if (config.logRequestHeaders) {
      b.writeln('│ Headers: ${_json(redactor.redactHeaders(request.headers))}');
    }
    if (config.logRequestBody) {
      b.writeln('│ Body: ${_formatBody(request.body)}');
      if (request.multipartParts.isNotEmpty) {
        b.writeln('│ Multipart: ${_json(_multipart(request.multipartParts))}');
      }
    }
    b.write('└─${config.resetColor}');
    printer(b.toString());
  });

  void logResponse(
    Object value, [
    NetworkResponseLog? legacyResponse,
    Duration? legacyDuration,
  ]) => _safe(() {
    final response = value is NetworkResponseLog ? value : legacyResponse;
    final request = value is NetworkRequestLog ? value : response?.request;
    if (response == null || request == null) return;
    if (!_enabled || request.loggingDisabled || !config.logResponses) {
      return;
    }
    final status = response.statusCode;
    final duration = legacyDuration ?? response.duration;
    final color = status >= 500
        ? config.errorColor
        : status >= 400
        ? '\x1B[33m'
        : status >= 300
        ? '\x1B[36m'
        : config.responseColor;
    final b = StringBuffer(
      '$color┌─ ${request.method} ${redactor.redactUri(request.url)} [$status] ${duration.inMilliseconds}ms\n',
    );
    if (duration >= config.slowRequestThreshold) {
      b.writeln(
        '│ SLOW REQUEST (>${config.slowRequestThreshold.inMilliseconds}ms)',
      );
    }
    if (config.logResponseHeaders) {
      b.writeln(
        '│ Headers: ${_json(redactor.redactHeaders(response.headers))}',
      );
    }
    if (config.logResponseBody) {
      b.writeln('│ Body: ${_formatBody(response.body)}');
    }
    b.write('└─${config.resetColor}');
    printer(b.toString());
  });

  void logError(
    Object value, [
    NetworkErrorLog? legacyError,
    Duration? legacyDuration,
  ]) => _safe(() {
    final error = value is NetworkErrorLog ? value : legacyError;
    final request = value is NetworkRequestLog ? value : error?.request;
    if (error == null || request == null) return;
    if (!_enabled || request.loggingDisabled || !config.logErrors) return;
    final duration = legacyDuration ?? error.duration;
    final b = StringBuffer(
      '${config.errorColor}┌─ ${request.method} ${redactor.redactUri(request.url)} ERROR ${error.statusCode ?? ''} ${duration.inMilliseconds}ms\n',
    );
    b.writeln(
      '│ ${error.type ?? error.error.runtimeType}: ${redactor.redactText(error.error.toString())}',
    );
    if (config.logResponseHeaders && error.headers.isNotEmpty) {
      b.writeln('│ Headers: ${_json(redactor.redactHeaders(error.headers))}');
    }
    if (config.logErrorBody) b.writeln('│ Body: ${_formatBody(error.body)}');
    if (duration >= config.slowRequestThreshold) {
      b.writeln(
        '│ SLOW REQUEST (>${config.slowRequestThreshold.inMilliseconds}ms)',
      );
    }
    b.write('└─${config.resetColor}');
    printer(b.toString());
  });

  String curlCommand(NetworkRequestLog request) {
    final multipart = <(String, String)>[];
    for (final part in request.multipartParts) {
      final value =
          redactor.sensitiveJsonKeys.any(
            (key) => key.toLowerCase() == part.name.toLowerCase(),
          )
          ? redactor.replacement
          : redactor.redactValue(part.value);
      multipart.add((
        part.name,
        part.fileName != null ? '@${part.fileName}' : '${value ?? ''}',
      ));
    }
    final headers = redactor
        .redactHeaders(request.headers)
        .map((key, value) => MapEntry(key, '$value'));
    return CurlCommandBuilder.build(
      method: request.method,
      url: redactor.redactUri(request.url),
      headers: headers,
      body: request.body == null
          ? null
          : _bodyString(_redactBody(request.body)),
      multipartFields: multipart,
    );
  }

  String _formatBody(Object? value) {
    if (value == null) return '<empty>';
    final text = _bodyString(_redactBody(value));
    if (text.length <= config.maxBodyLength) return text;
    return '${text.substring(0, config.maxBodyLength)}… [truncated ${text.length - config.maxBodyLength} chars]';
  }

  Object? _redactBody(Object? value) {
    if (value is String) {
      try {
        return redactor.redactValue(jsonDecode(value));
      } on FormatException {
        return value;
      }
    }
    return redactor.redactValue(value);
  }

  String _bodyString(Object? value) => value is String
      ? value
      : const JsonEncoder.withIndent('  ').convert(value);
  String _json(Object? value) =>
      const JsonEncoder.withIndent('  ').convert(value);
  List<Map<String, Object?>> _multipart(List<NetworkMultipartPart> parts) => [
    for (final p in parts)
      {
        'name': p.name,
        if (p.value != null) 'value': redactor.redactValue(p.value),
        if (p.fileName != null) 'fileName': p.fileName,
        if (p.contentType != null) 'contentType': p.contentType,
        if (p.length != null) 'length': p.length,
      },
  ];
  void _safe(void Function() action) {
    try {
      action();
    } catch (_) {
      /* Logging must not affect requests. */
    }
  }
}
