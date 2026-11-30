import 'dart:async';

import 'package:dio/dio.dart';

import '../../domain/entities/network_transaction.dart';
import '../body_capture.dart';
import '../../presentation/chucker_flutter.dart';

class ChuckerDioInterceptor extends Interceptor {
  static const _startedAtKey = 'chucker_flutter_plus.started_at';

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    options.extra[_startedAtKey] = DateTime.now();
    handler.next(options);
  }

  @override
  void onResponse(
    Response<dynamic> response,
    ResponseInterceptorHandler handler,
  ) {
    handler.next(response);
    unawaited(_recordResponse(response).catchError((Object _) {}));
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    handler.next(err);
    unawaited(_recordError(err).catchError((Object _) {}));
  }

  Future<void> _recordResponse(Response<dynamic> response) async {
    final request = response.requestOptions;
    final dimensions = await BodyCapture.imageDimensions(
      response.data,
      response.headers.value('content-type'),
    );
    _record(
      NetworkTransaction(
        id: _id(request),
        startedAt: _startedAt(request),
        completedAt: DateTime.now(),
        method: request.method,
        uri: ChuckerFlutterPlus.redactUri(request.uri),
        statusCode: response.statusCode,
        requestHeaders: ChuckerFlutterPlus.redactHeaders(
          _requestHeaders(request.headers),
        ),
        responseHeaders: ChuckerFlutterPlus.redactHeaders(
          _headers(response.headers),
        ),
        rawRequestBody: ChuckerFlutterPlus.redactBody(
          await BodyCapture.multipartBody(request.data),
          contentType: request.contentType,
        ),
        rawResponseBody: ChuckerFlutterPlus.redactBody(
          BodyCapture.responseRaw(
            response.data,
            response.headers.value('content-type'),
          ),
        ),
        requestBodySize: BodyCapture.size(
          request.data,
          BodyCapture.raw(request.data),
        ),
        responseBodySize: _responseSize(response),
        contentType: response.headers.value('content-type'),
        imageWidth: dimensions.$1,
        imageHeight: dimensions.$2,
        responseMedia: BodyCapture.responseMedia(
          response.data,
        ).map(NetworkMediaAttachment.fromJson).toList(growable: false),
      ),
    );
  }

  Future<void> _recordError(DioException error) async {
    final request = error.requestOptions;
    final response = error.response;
    _record(
      NetworkTransaction(
        id: _id(request),
        startedAt: _startedAt(request),
        completedAt: DateTime.now(),
        method: request.method,
        uri: ChuckerFlutterPlus.redactUri(request.uri),
        statusCode: response?.statusCode,
        requestHeaders: ChuckerFlutterPlus.redactHeaders(
          _requestHeaders(request.headers),
        ),
        responseHeaders: response == null
            ? const {}
            : ChuckerFlutterPlus.redactHeaders(_headers(response.headers)),
        rawRequestBody: ChuckerFlutterPlus.redactBody(
          await BodyCapture.multipartBody(request.data),
          contentType: request.contentType,
        ),
        rawResponseBody: response == null
            ? null
            : ChuckerFlutterPlus.redactBody(
                BodyCapture.responseRaw(
                  response.data,
                  response.headers.value('content-type'),
                ),
              ),
        requestBodySize: BodyCapture.size(
          request.data,
          BodyCapture.raw(request.data),
        ),
        responseBodySize: response == null ? 0 : _responseSize(response),
        contentType: response?.headers.value('content-type'),
        responseMedia: response == null
            ? const []
            : BodyCapture.responseMedia(
                response.data,
              ).map(NetworkMediaAttachment.fromJson).toList(growable: false),
        error: ChuckerFlutterPlus.redactUriText(
          error.message ?? error.type.name,
        ),
        stackTrace: ChuckerFlutterPlus.redactUriText(
          error.stackTrace.toString(),
        ),
      ),
    );
  }

  Future<void> _record(NetworkTransaction transaction) {
    return ChuckerFlutterPlus.record(transaction);
  }

  DateTime _startedAt(RequestOptions request) =>
      request.extra[_startedAtKey] as DateTime? ?? DateTime.now();

  String _id(RequestOptions request) =>
      '${request.hashCode}-${DateTime.now().microsecondsSinceEpoch}';

  Map<String, String> _headers(Headers headers) =>
      headers.map.map((key, values) => MapEntry(key, values.join(', ')));

  Map<String, String> _requestHeaders(Map<String, dynamic> headers) =>
      headers.map((key, value) => MapEntry(key, value.toString()));

  int _responseSize(Response<dynamic> response) {
    final declared = int.tryParse(
      response.headers.value('content-length') ?? '',
    );
    return declared ??
        BodyCapture.size(response.data, BodyCapture.raw(response.data));
  }
}
