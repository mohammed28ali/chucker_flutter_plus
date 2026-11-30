import '../../domain/entities/network_transaction.dart';

class NetworkTransactionModel extends NetworkTransaction {
  NetworkTransactionModel({
    required super.id,
    required super.startedAt,
    required super.completedAt,
    required super.method,
    required super.uri,
    required super.statusCode,
    required super.requestHeaders,
    required super.responseHeaders,
    super.rawRequestBody,
    super.rawResponseBody,
    super.requestBodySize,
    super.responseBodySize,
    super.contentType,
    super.imageWidth,
    super.imageHeight,
    super.responseMedia,
    super.error,
    super.stackTrace,
    super.requestBodyTruncated,
    super.responseBodyTruncated,
  });

  factory NetworkTransactionModel.fromEntity(NetworkTransaction transaction) =>
      NetworkTransactionModel(
        id: transaction.id,
        startedAt: transaction.startedAt,
        completedAt: transaction.completedAt,
        method: transaction.method,
        uri: transaction.uri,
        statusCode: transaction.statusCode,
        requestHeaders: transaction.requestHeaders,
        responseHeaders: transaction.responseHeaders,
        rawRequestBody: transaction.rawRequestBody,
        rawResponseBody: transaction.rawResponseBody,
        requestBodySize: transaction.requestBodySize,
        responseBodySize: transaction.responseBodySize,
        contentType: transaction.contentType,
        imageWidth: transaction.imageWidth,
        imageHeight: transaction.imageHeight,
        responseMedia: transaction.responseMedia,
        error: transaction.error,
        stackTrace: transaction.stackTrace,
        requestBodyTruncated: transaction.requestBodyTruncated,
        responseBodyTruncated: transaction.responseBodyTruncated,
      );

  factory NetworkTransactionModel.fromJson(
    Map<String, Object?> json,
  ) => NetworkTransactionModel(
    id: json['id']! as String,
    startedAt: DateTime.parse(json['startedAt']! as String),
    completedAt: DateTime.parse(json['completedAt']! as String),
    method: json['method']! as String,
    uri: Uri.parse(json['uri']! as String),
    statusCode: json['statusCode'] as int?,
    requestHeaders: _stringMap(json['requestHeaders']),
    responseHeaders: _stringMap(json['responseHeaders']),
    rawRequestBody: json['rawRequestBody'] as String?,
    rawResponseBody: json['rawResponseBody'] as String?,
    requestBodySize: json['requestBodySize'] as int? ?? 0,
    responseBodySize: json['responseBodySize'] as int? ?? 0,
    contentType: json['contentType'] as String?,
    imageWidth: json['imageWidth'] as int?,
    imageHeight: json['imageHeight'] as int?,
    responseMedia: (json['responseMedia'] as List<Object?>? ?? const [])
        .whereType<Map>()
        .map(
          (entry) =>
              NetworkMediaAttachment.fromJson(entry.cast<String, Object?>()),
        )
        .toList(growable: false),
    error: json['error'] as String?,
    stackTrace: json['stackTrace'] as String?,
    requestBodyTruncated: json['requestBodyTruncated'] as bool? ?? false,
    responseBodyTruncated: json['responseBodyTruncated'] as bool? ?? false,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'schemaVersion': 1,
    'startedAt': startedAt.toIso8601String(),
    'completedAt': completedAt.toIso8601String(),
    'method': method,
    'uri': uri.toString(),
    'statusCode': statusCode,
    'requestHeaders': requestHeaders,
    'responseHeaders': responseHeaders,
    'rawRequestBody': rawRequestBody,
    'rawResponseBody': rawResponseBody,
    'requestBodySize': requestBodySize,
    'responseBodySize': responseBodySize,
    'contentType': contentType,
    'imageWidth': imageWidth,
    'imageHeight': imageHeight,
    'responseMedia': responseMedia.map((media) => media.toJson()).toList(),
    'error': error,
    'stackTrace': stackTrace,
    'requestBodyTruncated': requestBodyTruncated,
    'responseBodyTruncated': responseBodyTruncated,
  };

  static Map<String, String> _stringMap(Object? value) =>
      (value as Map<Object?, Object?>? ?? const {}).map(
        (key, entry) => MapEntry('$key', '$entry'),
      );
}
