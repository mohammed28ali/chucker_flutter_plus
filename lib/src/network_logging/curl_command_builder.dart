/// Builds POSIX-shell-safe cURL commands for captured requests.
abstract final class CurlCommandBuilder {
  /// With [multiline], options and the URL are separated by line continuations.
  static String build({
    required String method,
    required Uri url,
    Map<String, String> headers = const {},
    String? body,
    List<(String, String)> multipartFields = const [],
    bool multiline = false,
  }) {
    final parts = <String>['curl -X ${quote(method)}'];
    for (final entry in headers.entries) {
      parts.add('-H ${quote('${entry.key}: ${entry.value}')}');
    }
    if (body != null && multipartFields.isEmpty) {
      parts.add('--data-raw ${quote(body)}');
    }
    for (final field in multipartFields) {
      parts.add('-F ${quote('${field.$1}=${field.$2}')}');
    }
    parts.add(quote(url.toString()));
    return parts.join(multiline ? ' \\\n  ' : ' ');
  }

  static String quote(String value) => "'${value.replaceAll("'", "'\\''")}'";
}
