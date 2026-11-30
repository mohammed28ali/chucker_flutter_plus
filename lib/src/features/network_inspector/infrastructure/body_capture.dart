import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:dio/dio.dart';
import '../../../network_logging/log_redactor.dart';

class BodyCapture {
  static const multipartPreviewPrefix = 'CHUCKER_MULTIPART_PREVIEW:';
  static const maximumMultipartPreviewBytes = 256 * 1024;

  static String? raw(Object? value) {
    if (value == null) return null;
    if (value is String) return value;
    if (value is List<int>) return base64Encode(value);
    try {
      return jsonEncode(value);
    } catch (_) {
      return value.toString();
    }
  }

  /// Encodes binary response bodies for persistence and previews.
  /// Dio may return bytes as either a [Uint8List] or another integer list.
  static String? mediaRaw(Object? value) {
    if (value is List<int>) return base64Encode(value);
    return raw(value);
  }

  /// Encodes a response body according to its declared media type.
  static String? responseRaw(Object? value, String? contentType) {
    final type = contentType?.toLowerCase() ?? '';
    if (type.startsWith('image/') || type.startsWith('video/')) {
      if (value is List<int>) {
        return 'data:${type.split(';').first};base64,${base64Encode(value)}';
      }
    }
    return raw(value);
  }

  static int size(Object? value, String? rawValue) {
    if (value is Uint8List || value is List<int>) {
      return (value as List<int>).length;
    }
    return rawValue == null ? 0 : utf8.encode(rawValue).length;
  }

  /// Finds image/video data URLs in JSON responses and multipart response parts.
  static List<Map<String, Object?>> responseMedia(Object? value) {
    final found = <Map<String, Object?>>[];
    void visit(Object? item, [String? name]) {
      if (item is Map) {
        for (final entry in item.entries) {
          visit(entry.value, '${entry.key}');
        }
      } else if (item is List) {
        for (var i = 0; i < item.length; i++) {
          visit(item[i], name == null ? '$i' : '$name[$i]');
        }
      } else if (item is String && item.startsWith('data:')) {
        final comma = item.indexOf(',');
        if (comma < 0) return;
        final type = item.substring(
          5,
          item.indexOf(';') < 0 ? comma : item.indexOf(';'),
        );
        if (!(type.startsWith('image/') || type.startsWith('video/'))) return;
        try {
          final bytes = base64Decode(item.substring(comma + 1));
          found.add({
            'name': name,
            'contentType': type,
            'size': bytes.length,
            'rawBody': item,
          });
        } on FormatException {
          // Ignore malformed media data URLs.
        }
      }
    }

    if (value is String) {
      try {
        visit(jsonDecode(value));
      } on FormatException {
        // Non-JSON responses cannot contain structured media parts.
      }
    } else {
      visit(value);
    }
    return found;
  }

  static Future<(int?, int?)> imageDimensions(
    Object? value,
    String? contentType,
  ) async {
    if (!(contentType?.toLowerCase().startsWith('image/') ?? false) ||
        value is! List<int>) {
      return (null, null);
    }
    ui.Codec? codec;
    ui.Image? image;
    try {
      codec = await ui.instantiateImageCodec(Uint8List.fromList(value));
      image = (await codec.getNextFrame()).image;
      return (image.width, image.height);
    } on Object {
      return (null, null);
    } finally {
      image?.dispose();
      codec?.dispose();
    }
  }

  static Future<String?> multipartBody(Object? value) async {
    if (value is! FormData) return raw(value);
    final entries = <Map<String, Object?>>[];
    for (final field in value.fields) {
      entries.add({'kind': 'field', 'name': field.key, 'value': field.value});
    }
    for (final entry in value.files) {
      final file = entry.value;
      List<int>? bytes;
      if (file.length <= maximumMultipartPreviewBytes) {
        try {
          final builder = BytesBuilder(copy: false);
          await for (final chunk
              in file.isFinalized ? file.clone().finalize() : file.finalize()) {
            builder.add(chunk);
          }
          bytes = builder.takeBytes();
        } catch (_) {
          bytes = null;
        }
      }
      entries.add({
        'kind': 'file',
        'name': entry.key,
        'filename': file.filename,
        'contentType':
            file.contentType?.toString() ?? 'application/octet-stream',
        'size': file.length,
        if (bytes != null) 'base64': base64Encode(bytes),
      });
    }
    return '$multipartPreviewPrefix${jsonEncode(entries)}';
  }

  static Map<String, String> redact(
    Map<String, String> headers,
    Set<String> sensitive,
  ) => Map.unmodifiable(
    headers.map(
      (key, value) => MapEntry(
        key,
        sensitive.any((item) => _normalize(item) == _normalize(key))
            ? '██REDACTED██'
            : value,
      ),
    ),
  );

  static String? redactBody(
    String? body,
    LogRedactor redactor, {
    String? contentType,
  }) {
    if (body == null) return body;
    if (body.startsWith(multipartPreviewPrefix)) {
      try {
        final entries =
            jsonDecode(body.substring(multipartPreviewPrefix.length))
                as List<dynamic>;
        final redacted = entries.map((entry) {
          final map = (entry as Map).cast<String, Object?>();
          if (map['kind'] == 'field') {
            return {
              ...map,
              'value':
                  (redactor.redactValue({map['name']: map['value']}) as Map)
                      .cast<String, Object?>()[map['name']],
            };
          }
          return map;
        }).toList();
        return '$multipartPreviewPrefix${jsonEncode(redacted)}';
      } on Object {
        return body;
      }
    }
    if (contentType?.toLowerCase().contains(
          'application/x-www-form-urlencoded',
        ) ??
        false) {
      return body
          .split('&')
          .map((pair) {
            final split = pair.indexOf('=');
            final encodedKey = split < 0 ? pair : pair.substring(0, split);
            final key = Uri.decodeQueryComponent(encodedKey);
            final value = split < 0 ? '' : pair.substring(split + 1);
            final probe = (redactor.redactValue({key: ''}) as Map)[key];
            final redacted = probe == redactor.replacement
                ? Uri.encodeQueryComponent(redactor.replacement)
                : value;
            return split < 0 ? encodedKey : '$encodedKey=$redacted';
          })
          .join('&');
    }
    try {
      return jsonEncode(redactor.redactValue(jsonDecode(body)));
    } on FormatException {
      return body;
    }
  }

  static String _normalize(String value) =>
      value.toLowerCase().replaceAll(RegExp('[^a-z0-9]'), '');
}
