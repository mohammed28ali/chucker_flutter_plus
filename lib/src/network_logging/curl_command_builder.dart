/// Builds POSIX-shell-safe cURL commands for captured requests.
abstract final class CurlCommandBuilder {
  static String build({
    required String method,
    required Uri url,
    Map<String, String> headers = const {},
    String? body,
    List<(String, String)> multipartFields = const [],
  }) {
    final parts = <String>['curl', '-X', quote(method)];
    for (final entry in headers.entries) {
      parts.addAll(['-H', quote('${entry.key}: ${entry.value}')]);
    }
    if (body != null && multipartFields.isEmpty) {
      parts.addAll(['--data-raw', quote(body)]);
    }
    for (final field in multipartFields) {
      parts.addAll(['-F', quote('${field.$1}=${field.$2}')]);
    }
    parts.add(quote(url.toString()));
    return parts.join(' ');
  }

  static String quote(String value) => "'${value.replaceAll("'", "'\\''")}'";
}
