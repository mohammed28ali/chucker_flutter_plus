import 'dart:convert';

import 'package:chucker_flutter_plus/src/features/network_inspector/infrastructure/body_capture.dart';
import 'package:chucker_flutter_plus/chucker_flutter_plus.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('captures multipart fields and multiple file previews', () async {
    final form = FormData()
      ..fields.addAll([
        const MapEntry('caption', 'Vacation'),
        const MapEntry('album', 'summer'),
      ])
      ..files.addAll([
        MapEntry(
          'photos',
          MultipartFile.fromBytes(
            [1, 2, 3],
            filename: 'first.png',
            contentType: DioMediaType('image', 'png'),
          ),
        ),
        MapEntry(
          'photos',
          MultipartFile.fromBytes(
            [4, 5],
            filename: 'second.jpg',
            contentType: DioMediaType('image', 'jpeg'),
          ),
        ),
      ]);

    final raw = await BodyCapture.multipartBody(form);

    expect(raw, startsWith(BodyCapture.multipartPreviewPrefix));
    final entries =
        jsonDecode(raw!.substring(BodyCapture.multipartPreviewPrefix.length))
            as List<dynamic>;
    expect(entries.where((entry) => entry['kind'] == 'field'), hasLength(2));
    final files = entries.where((entry) => entry['kind'] == 'file').toList();
    expect(files, hasLength(2));
    expect(files.first['filename'], 'first.png');
    expect(files.first['base64'], base64Encode([1, 2, 3]));
    expect(files.last['filename'], 'second.jpg');
  });

  test('does not retain preview bytes above the configured limit', () async {
    final form = FormData()
      ..files.add(
        MapEntry(
          'video',
          MultipartFile.fromBytes(
            List<int>.filled(BodyCapture.maximumMultipartPreviewBytes + 1, 0),
            filename: 'large.mp4',
            contentType: DioMediaType('video', 'mp4'),
          ),
        ),
      );

    final raw = await BodyCapture.multipartBody(form);
    final entries =
        jsonDecode(raw!.substring(BodyCapture.multipartPreviewPrefix.length))
            as List<dynamic>;

    expect(
      entries.single['size'],
      BodyCapture.maximumMultipartPreviewBytes + 1,
    );
    expect(entries.single.containsKey('base64'), isFalse);
  });

  test('captures previews after Dio has finalized multipart data', () async {
    final form = FormData()
      ..files.add(
        MapEntry(
          'photo',
          MultipartFile.fromBytes(
            [1, 2, 3],
            filename: 'upload.png',
            contentType: DioMediaType('image', 'png'),
          ),
        ),
      );
    await form.readAsBytes();

    final raw = await BodyCapture.multipartBody(form);
    final entries =
        jsonDecode(raw!.substring(BodyCapture.multipartPreviewPrefix.length))
            as List<dynamic>;

    expect(entries.single['base64'], base64Encode([1, 2, 3]));
  });

  test('redacts sensitive multipart field values in the preview', () async {
    final form = FormData()
      ..fields.addAll([
        const MapEntry('api_key', 'do-not-store'),
        const MapEntry('description', 'safe'),
      ]);

    final rawPreview = await BodyCapture.multipartBody(form);
    final preview = ChuckerFlutterPlus.redactBody(rawPreview);
    final entries =
        jsonDecode(
              preview!.substring(BodyCapture.multipartPreviewPrefix.length),
            )
            as List<dynamic>;
    final apiKey = entries.firstWhere((entry) => entry['name'] == 'api_key');

    expect(apiKey['value'], ChuckerFlutterPlus.redactionReplacement);
  });

  test(
    'redacts URL encoded secret fields and sensitive URL query parameters',
    () {
      expect(
        ChuckerFlutterPlus.redactBody(
          'api_key=secret&keep=hello+world',
          contentType: 'application/x-www-form-urlencoded',
        ),
        contains(
          'api_key=${Uri.encodeQueryComponent(ChuckerFlutterPlus.redactionReplacement)}',
        ),
      );
      final uri = ChuckerFlutterPlus.redactUri(
        Uri.parse('https://example.test/items?access_token=secret&keep=ok'),
      );
      expect(
        uri.queryParameters['access_token'],
        ChuckerFlutterPlus.redactionReplacement,
      );
      expect(uri.queryParameters['keep'], 'ok');
    },
  );
}
