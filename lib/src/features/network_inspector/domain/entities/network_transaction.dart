import 'dart:convert';

class NetworkTransaction {
  NetworkTransaction({
    required this.id,
    required this.startedAt,
    required this.completedAt,
    required this.method,
    required this.uri,
    required this.statusCode,
    required this.requestHeaders,
    required this.responseHeaders,
    String? rawRequestBody,
    String? rawResponseBody,
    Object? requestBody,
    Object? responseBody,
    this.requestBodySize = 0,
    this.responseBodySize = 0,
    this.contentType,
    this.imageWidth,
    this.imageHeight,
    this.responseMedia = const [],
    this.error,
    this.stackTrace,
    this.requestBodyTruncated = false,
    this.responseBodyTruncated = false,
  }) : rawRequestBody = rawRequestBody ?? _legacyRaw(requestBody),
       rawResponseBody = rawResponseBody ?? _legacyRaw(responseBody);

  final String id;
  final DateTime startedAt;
  final DateTime completedAt;
  final String method;
  final Uri uri;
  final int? statusCode;
  final Map<String, String> requestHeaders;
  final Map<String, String> responseHeaders;
  final String? rawRequestBody;
  final String? rawResponseBody;
  final int requestBodySize;
  final int responseBodySize;
  final String? contentType;
  final int? imageWidth;
  final int? imageHeight;

  /// Additional image/video parts from a multipart or structured response.
  final List<NetworkMediaAttachment> responseMedia;
  final String? error;
  final String? stackTrace;
  final bool requestBodyTruncated;
  final bool responseBodyTruncated;

  Duration get duration => completedAt.difference(startedAt);

  String get endpointPath => uri.path.isEmpty ? '/' : uri.path;

  String get endpointKey =>
      '${uri.scheme}://${uri.host}:${uri.port}|${method.toUpperCase()}|$endpointPath';

  static Duration averageDuration(Iterable<NetworkTransaction> transactions) {
    var total = 0;
    var count = 0;
    for (final transaction in transactions) {
      total += transaction.duration.inMicroseconds;
      count++;
    }
    return count == 0
        ? Duration.zero
        : Duration(microseconds: (total / count).round());
  }

  bool get succeeded =>
      statusCode != null && statusCode! < 400 && error == null;

  String get host => uri.host;

  static String? _legacyRaw(Object? value) {
    if (value == null) return null;
    if (value is String) return value;
    try {
      return jsonEncode(value);
    } catch (_) {
      return value.toString();
    }
  }
}

class NetworkMediaAttachment {
  const NetworkMediaAttachment({
    required this.contentType,
    required this.size,
    this.name,
    this.filename,
    this.rawBody,
  });

  final String contentType;
  final int size;
  final String? name;
  final String? filename;

  /// Data URL for image/video bytes, when available.
  final String? rawBody;

  Map<String, Object?> toJson() => {
    'contentType': contentType,
    'size': size,
    'name': name,
    'filename': filename,
    'rawBody': rawBody,
  };

  factory NetworkMediaAttachment.fromJson(Map<String, Object?> json) =>
      NetworkMediaAttachment(
        contentType:
            json['contentType'] as String? ?? 'application/octet-stream',
        size: json['size'] as int? ?? 0,
        name: json['name'] as String?,
        filename: json['filename'] as String?,
        rawBody: json['rawBody'] as String?,
      );
}
