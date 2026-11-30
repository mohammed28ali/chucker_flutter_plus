import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../../domain/entities/network_transaction.dart';
import '../body_capture.dart';
import '../../presentation/chucker_flutter.dart';

class ChuckerHttpClient extends http.BaseClient {
  static const maximumCapturedResponseBytes = 1024 * 1024;
  ChuckerHttpClient(this._client);

  final http.Client _client;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final startedAt = DateTime.now();
    if (!ChuckerFlutterPlus.isEnabled) return _client.send(request);
    try {
      final response = await _client.send(request);
      final captured = BytesBuilder(copy: false);
      var capturedBytes = 0;
      var truncated = false;
      final stream = response.stream.transform(
        StreamTransformer<List<int>, List<int>>.fromHandlers(
          handleData: (chunk, sink) {
            final room = maximumCapturedResponseBytes - capturedBytes;
            if (room > 0) {
              final kept = chunk.length <= room
                  ? chunk
                  : chunk.sublist(0, room);
              captured.add(kept);
              capturedBytes += kept.length;
            }
            if (chunk.length > room) truncated = true;
            sink.add(chunk);
          },
          handleError: (error, stack, sink) {
            unawaited(_recordFailure(request, startedAt, error, stack));
            sink.addError(error, stack);
          },
          handleDone: (sink) {
            unawaited(
              _recordResponse(
                request,
                response,
                startedAt,
                captured.takeBytes(),
                truncated,
              ),
            );
            sink.close();
          },
        ),
      );
      return http.StreamedResponse(
        http.ByteStream(stream),
        response.statusCode,
        contentLength: response.contentLength,
        request: response.request,
        headers: response.headers,
        isRedirect: response.isRedirect,
        persistentConnection: response.persistentConnection,
        reasonPhrase: response.reasonPhrase,
      );
    } catch (error, stackTrace) {
      unawaited(_recordFailure(request, startedAt, error, stackTrace));
      rethrow;
    }
  }

  Future<void> _recordResponse(
    http.BaseRequest request,
    http.StreamedResponse response,
    DateTime startedAt,
    List<int> bytes,
    bool truncated,
  ) async {
    try {
      final contentType = response.headers['content-type'];
      final dimensions = await BodyCapture.imageDimensions(bytes, contentType);
      await ChuckerFlutterPlus.record(
        NetworkTransaction(
          id: '${request.hashCode}-${startedAt.microsecondsSinceEpoch}',
          startedAt: startedAt,
          completedAt: DateTime.now(),
          method: request.method,
          uri: ChuckerFlutterPlus.redactUri(request.url),
          statusCode: response.statusCode,
          requestHeaders: ChuckerFlutterPlus.redactHeaders(request.headers),
          responseHeaders: ChuckerFlutterPlus.redactHeaders(response.headers),
          rawRequestBody: ChuckerFlutterPlus.redactBody(
            _requestBody(request),
            contentType: request.headers['content-type'],
          ),
          rawResponseBody: ChuckerFlutterPlus.redactBody(
            BodyCapture.responseRaw(bytes, response.headers['content-type']),
          ),
          requestBodySize: _requestBodySize(request),
          responseBodySize: response.contentLength ?? bytes.length,
          responseBodyTruncated: truncated,
          contentType: contentType,
          imageWidth: dimensions.$1,
          imageHeight: dimensions.$2,
          responseMedia: BodyCapture.responseMedia(
            BodyCapture.responseRaw(bytes, contentType),
          ).map(NetworkMediaAttachment.fromJson).toList(growable: false),
        ),
      );
    } catch (_) {
      // Inspector failures must not affect delivery of the response stream.
    }
  }

  Future<void> _recordFailure(
    http.BaseRequest request,
    DateTime startedAt,
    Object error,
    StackTrace stackTrace,
  ) async {
    try {
      await ChuckerFlutterPlus.record(
        NetworkTransaction(
          id: '${request.hashCode}-${startedAt.microsecondsSinceEpoch}',
          startedAt: startedAt,
          completedAt: DateTime.now(),
          method: request.method,
          uri: ChuckerFlutterPlus.redactUri(request.url),
          statusCode: null,
          requestHeaders: ChuckerFlutterPlus.redactHeaders(request.headers),
          responseHeaders: const {},
          rawRequestBody: ChuckerFlutterPlus.redactBody(
            _requestBody(request),
            contentType: request.headers['content-type'],
          ),
          requestBodySize: _requestBodySize(request),
          error: ChuckerFlutterPlus.redactUriText(error.toString()),
          stackTrace: ChuckerFlutterPlus.redactUriText(stackTrace.toString()),
        ),
      );
    } catch (_) {
      // Capture failures are isolated from host requests.
    }
  }

  @override
  void close() => _client.close();

  static String? _requestBody(http.BaseRequest request) {
    if (request case http.Request(:final body)) {
      return body;
    }
    if (request case http.MultipartRequest(:final fields)) {
      return jsonEncode(fields);
    }
    return null;
  }

  static int _requestBodySize(http.BaseRequest request) =>
      request.contentLength ?? BodyCapture.size(null, _requestBody(request));
}
