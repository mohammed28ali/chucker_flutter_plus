import 'dart:convert';

import '../../../../network_logging/curl_command_builder.dart';
import '../../domain/entities/network_transaction.dart';
import '../chucker_flutter.dart';

class RequestShareFormatter {
  const RequestShareFormatter(this._transaction);

  final NetworkTransaction _transaction;

  String formatAsText() => [
    [
      '*Summary*',
      '*${_transaction.method}* $_url',
      for (final (label, value) in _summaryFields) '*$label:* $value',
    ].join('\n'),
    _formatTextGroup('Request', _requestSections),
    _formatTextGroup('Response', _responseSections),
  ].join('\n\n');

  String formatAsTree() {
    final output = StringBuffer('Network request');
    _writeTreeGroup(output, 'Summary', [
      '${_transaction.method} $_url',
      for (final (label, value) in _summaryFields) '$label: $value',
    ]);
    _writeTreeGroup(output, 'Request', [
      for (final (label, value) in _requestSections) '$label\n${value ?? '-'}',
    ]);
    _writeTreeGroup(output, 'Response', [
      for (final (label, value) in _responseSections) '$label\n${value ?? '-'}',
    ], isLast: true);
    return output.toString();
  }

  String buildCurl() => CurlCommandBuilder.build(
    method: _transaction.method,
    url: _url,
    headers: ChuckerFlutterPlus.redactHeaders(_transaction.requestHeaders),
    body: _redactedRequestBody,
    multiline: true,
  );

  static String monospaceBlock(String value) => '```\n$value\n```';

  Uri get _url {
    return ChuckerFlutterPlus.redactUri(_transaction.uri);
  }

  List<(String, String)> get _summaryFields => [
    ('Status', '${_transaction.statusCode ?? 'Pending'}'),
    ('Duration', '${_transaction.duration.inMilliseconds} ms'),
    ('Timestamp', _transaction.startedAt.toIso8601String()),
    if (_transaction.error case final error?)
      ('Error', ChuckerFlutterPlus.redactUriText(error) ?? error),
  ];

  String? get _redactedRequestBody => ChuckerFlutterPlus.redactBody(
    _transaction.rawRequestBody,
    contentType: _contentType(_transaction.requestHeaders),
  );

  List<(String, String?)> get _requestSections => [
    ('Headers', _formatHeaders(_transaction.requestHeaders)),
    ('Body', _formatBody(_redactedRequestBody)),
  ];

  List<(String, String?)> get _responseSections => [
    ('Headers', _formatHeaders(_transaction.responseHeaders)),
    (
      'Body',
      _formatBody(
        ChuckerFlutterPlus.redactBody(
          _transaction.rawResponseBody,
          contentType:
              _contentType(_transaction.responseHeaders) ??
              _transaction.contentType,
        ),
      ),
    ),
  ];

  static String? _contentType(Map<String, String> headers) {
    for (final entry in headers.entries) {
      if (entry.key.toLowerCase() == 'content-type') return entry.value;
    }
    return null;
  }

  static String? _formatHeaders(Map<String, String> headers) {
    if (headers.isEmpty) return null;
    return ChuckerFlutterPlus.redactHeaders(
      headers,
    ).entries.map((entry) => '${entry.key}: ${entry.value}').join('\n');
  }

  static String? _formatBody(String? body) {
    final trimmed = body?.trim();
    if (trimmed == null || trimmed.isEmpty) return null;
    try {
      return const JsonEncoder.withIndent('  ').convert(jsonDecode(trimmed));
    } on FormatException {
      return trimmed;
    }
  }

  static String _formatTextGroup(
    String title,
    List<(String, String?)> sections,
  ) => [
    '*$title*',
    for (final (label, value) in sections)
      '*$title $label*\n${value == null ? '_None_' : monospaceBlock(value)}',
  ].join('\n\n');

  static void _writeTreeGroup(
    StringBuffer output,
    String title,
    List<String> sections, {
    bool isLast = false,
  }) {
    _writeTreeSection(output, '', title, isLast: isLast);
    final prefix = isLast ? '    ' : '│   ';
    for (var i = 0; i < sections.length; i++) {
      _writeTreeSection(
        output,
        prefix,
        sections[i],
        isLast: i == sections.length - 1,
      );
    }
  }

  static void _writeTreeSection(
    StringBuffer output,
    String prefix,
    String value, {
    required bool isLast,
  }) {
    final lines = const LineSplitter().convert(value);
    final branch = isLast ? '└── ' : '├── ';
    final continuation = isLast ? '    ' : '│   ';
    output.write('\n$prefix$branch${lines.first}');
    for (final line in lines.skip(1)) {
      output.write('\n$prefix$continuation$line');
    }
  }
}
