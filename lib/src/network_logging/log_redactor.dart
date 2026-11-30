import 'dart:convert';

import 'redaction_defaults.dart';

/// Redacts common secrets from headers and nested JSON-like values.
class LogRedactor {
  const LogRedactor({
    this.sensitiveHeaders = RedactionDefaults.headers,
    this.sensitiveJsonKeys = RedactionDefaults.bodyKeys,
    this.replacement = '[REDACTED]',
  });
  final Set<String> sensitiveHeaders;
  final Set<String> sensitiveJsonKeys;
  final String replacement;

  Map<String, Object?> redactHeaders(Map<String, Object?> headers) => {
    for (final entry in headers.entries)
      entry.key: _contains(sensitiveHeaders, entry.key)
          ? replacement
          : redactValue(entry.value),
  };

  Map<String, Object?> headers(Map<String, Object?> input) =>
      redactHeaders(input);

  Object? body(Object? input) {
    if (input is String) {
      try {
        return redactValue(jsonDecode(input));
      } on FormatException {
        return input;
      }
    }
    return redactValue(input);
  }

  /// Redacts URL user information and sensitive query parameters.
  Uri redactUri(Uri uri) {
    final sensitive = <String>{...sensitiveHeaders, ...sensitiveJsonKeys};
    final query = <String, List<String>>{};
    for (final entry in uri.queryParametersAll.entries) {
      query[entry.key] = _contains(sensitive, entry.key)
          ? <String>[replacement]
          : entry.value;
    }
    final safeUri = uri.replace(
      userInfo: uri.userInfo.isEmpty ? null : replacement,
      queryParameters: query.isEmpty ? null : query,
    );
    return query.isEmpty ? safeUri.replace(query: null) : safeUri;
  }

  String redactText(String text) {
    // URLs may be embedded in exception messages and stack traces.
    return text.replaceAllMapped(RegExp("https?://[^\\s\\\"'<>]+"), (match) {
      final source = match.group(0)!;
      try {
        final uri = Uri.parse(source);
        return redactUri(uri).toString();
      } on FormatException {
        return source;
      }
    });
  }

  Object? redactValue(Object? value) {
    if (value is Map) {
      return {
        for (final entry in value.entries)
          entry.key
              .toString(): _contains(sensitiveJsonKeys, entry.key.toString())
              ? replacement
              : redactValue(entry.value),
      };
    }
    if (value is Iterable) {
      return value.map(redactValue).toList(growable: false);
    }
    return value;
  }

  bool _contains(Set<String> values, String candidate) =>
      values.any((value) => _normalize(value) == _normalize(candidate));

  String _normalize(String value) =>
      value.toLowerCase().replaceAll(RegExp('[^a-z0-9]'), '');
}
