/// Encoding and parsing for Chucker notification tap payloads.
///
/// The stable format is `chucker:<percent-encoded-request-id>`. The prefix
/// distinguishes Chucker notifications from application and FCM payloads.
class ChuckerNotificationPayload {
  ChuckerNotificationPayload._();

  static const prefix = 'chucker:';

  /// Encodes a request ID for use as a notification payload.
  static String encode(String requestId) {
    if (requestId.isEmpty || requestId.trim().isEmpty) {
      throw ArgumentError.value(requestId, 'requestId', 'Must not be empty.');
    }
    return '$prefix${Uri.encodeComponent(requestId)}';
  }

  /// Returns the request ID for a valid Chucker payload, or null otherwise.
  ///
  /// This method never throws for malformed or non-Chucker payloads.
  static String? tryParse(String? payload) {
    if (payload == null || !payload.startsWith(prefix)) return null;
    final encodedId = payload.substring(prefix.length);
    if (encodedId.isEmpty) return null;
    try {
      final requestId = Uri.decodeComponent(encodedId);
      if (requestId.isEmpty || requestId.trim().isEmpty) return null;
      // Accept only the canonical encoding emitted by [encode].
      if (Uri.encodeComponent(requestId) != encodedId) return null;
      return requestId;
    } on FormatException {
      return null;
    }
  }
}
