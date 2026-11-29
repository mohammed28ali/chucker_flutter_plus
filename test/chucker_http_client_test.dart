import 'dart:async';
import 'dart:convert';

import 'package:chucker_flutter_plus/chucker_flutter_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

void main() {
  test(
    'returns before a streamed response is consumed and preserves all bytes',
    () async {
      final controller = StreamController<List<int>>();
      final client = ChuckerHttpClient(_StreamClient(controller.stream));
      final response = await client
          .send(http.Request('GET', Uri.parse('https://example.test/stream')))
          .timeout(const Duration(seconds: 1));

      controller.add(utf8.encode('first'));
      controller.add(utf8.encode('second'));
      final delivered = response.stream.toBytes();
      await controller.close();

      expect(utf8.decode(await delivered), 'firstsecond');
      client.close();
    },
  );
}

class _StreamClient extends http.BaseClient {
  _StreamClient(this.stream);

  final Stream<List<int>> stream;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async =>
      http.StreamedResponse(stream, 200, request: request);
}
