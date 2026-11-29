import 'dart:convert';

import 'package:http/http.dart' as http;

import '../domain/entities/network_transaction.dart';

/// Sends a captured request again using a short-lived `package:http` client.
/// Replay responses are returned to the caller and are not stored in history.
class RequestReplay {
  const RequestReplay({http.Client Function()? clientFactory})
    : _clientFactory = clientFactory ?? http.Client.new;

  final http.Client Function() _clientFactory;

  Future<ReplayResult> send(
    NetworkTransaction transaction, {
    required Map<String, String> headers,
    String? body,
  }) async {
    final client = _clientFactory();
    final startedAt = DateTime.now();
    try {
      final request = http.Request(transaction.method, transaction.uri)
        ..headers.addAll(headers);
      if (body != null && body.isNotEmpty) {
        request.body = body;
      }
      final streamed = await client.send(request);
      final bytes = await streamed.stream.toBytes();
      return ReplayResult(
        uri: transaction.uri,
        method: transaction.method,
        statusCode: streamed.statusCode,
        reasonPhrase: streamed.reasonPhrase,
        headers: streamed.headers,
        body: _decode(bytes, streamed.headers['content-type']),
        duration: DateTime.now().difference(startedAt),
      );
    } finally {
      client.close();
    }
  }

  static String _decode(List<int> bytes, String? contentType) {
    final charset = contentType
        ?.split(';')
        .map((part) => part.trim())
        .where((part) => part.toLowerCase().startsWith('charset='))
        .map(
          (part) => part
              .substring('charset='.length)
              .replaceAll('"', '')
              .replaceAll("'", ''),
        )
        .firstOrNull;
    try {
      return Encoding.getByName(charset ?? 'utf-8')!.decode(bytes);
    } on Object {
      return 'Binary response (${bytes.length} bytes)';
    }
  }
}

class ReplayResult {
  const ReplayResult({
    required this.uri,
    required this.method,
    required this.statusCode,
    required this.reasonPhrase,
    required this.headers,
    required this.body,
    required this.duration,
  });

  final Uri uri;
  final String method;
  final int statusCode;
  final String? reasonPhrase;
  final Map<String, String> headers;
  final String body;
  final Duration duration;
}
