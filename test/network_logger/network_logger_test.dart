import 'package:chucker_flutter_plus/chucker_flutter_plus.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('cURL builder safely quotes single quotes in headers and body', () {
    final command = CurlCommandBuilder.build(
      method: 'POST',
      url: Uri.parse('https://example.test/path'),
      headers: const {'x-note': "it's safe"},
      body: "owner's data",
    );

    expect(command, contains("'x-note: it'\\''s safe'"));
    expect(command, contains("'owner'\\''s data'"));
  });

  test('redacts sensitive headers and nested JSON keys', () {
    final redactor = LogRedactor();
    expect(
      redactor.headers({'Authorization': 'secret'})['Authorization'],
      '[REDACTED]',
    );
    expect(redactor.body('{"user":{"password":"secret"},"ok":true}'), {
      'user': {'password': '[REDACTED]'},
      'ok': true,
    });
  });

  test(
    'redacts URL query values, repeated values, and user info in every log',
    () {
      final output = <String>[];
      final logger = NetworkLogger(printer: output.add);
      final request = NetworkRequestLog(
        method: 'GET',
        url: Uri.parse(
          'https://user:pass@example.test/items?token=one&token=two&client_secret=hidden&id_token=id&ok=yes',
        ),
      );

      logger.logRequest(request);
      logger.logResponse(request, const NetworkResponseLog(statusCode: 200));
      logger.logError(
        request,
        NetworkErrorLog(request: request, error: 'failed ${request.url}'),
      );

      expect(output, hasLength(3));
      for (final line in output) {
        expect(line, isNot(contains('user')));
        expect(line, isNot(contains('pass')));
        expect(line, isNot(contains('one')));
        expect(line, isNot(contains('two')));
        expect(line, isNot(contains('hidden')));
        expect(line, isNot(contains('id=')));
      }
    },
  );

  test('redacting a URL without a query does not add a question mark', () {
    final logger = NetworkLogger(printer: (_) {});
    final command = logger.curlCommand(
      NetworkRequestLog(
        method: 'GET',
        url: Uri.parse('https://example.test/items'),
      ),
    );
    expect(command, contains('https://example.test/items'));
    expect(command, isNot(contains('/items?')));
  });

  test('logs request, cURL, response status color, and slow threshold', () {
    final output = <String>[];
    final logger = NetworkLogger(
      config: const NetworkLogConfig(
        slowRequestThreshold: Duration(milliseconds: 1),
      ),
      printer: output.add,
    );
    final request = NetworkRequestLog(
      method: 'POST',
      url: Uri.parse('https://example.test/items'),
      headers: const {'Authorization': 'secret'},
      body: const {'password': 'secret'},
    );
    logger.logRequest(request);
    logger.logResponse(
      request,
      const NetworkResponseLog(statusCode: 503, body: 'oops'),
      const Duration(seconds: 2),
    );
    expect(output.first, contains('curl -X'));
    expect(output.first, isNot(contains('secret')));
    expect(output.last, contains('SLOW REQUEST'));
    expect(output.last, contains('\x1B[31m'));
  });

  test('truncates bodies and suppresses disabled requests', () {
    final output = <String>[];
    final logger = NetworkLogger(
      config: const NetworkLogConfig(maxBodyLength: 5, logCurlCommand: false),
      printer: output.add,
    );
    logger.logRequest(
      NetworkRequestLog(
        method: 'POST',
        url: Uri.parse('https://example.test'),
        body: 'abcdefgh',
      ),
    );
    logger.logRequest(
      NetworkRequestLog(
        method: 'GET',
        url: Uri.parse('https://example.test'),
        enabled: false,
      ),
    );
    expect(output, hasLength(1));
    expect(output.single, contains('[truncated'));
  });

  test('printer exceptions never escape', () {
    final logger = NetworkLogger(
      printer: (_) => throw StateError('printer failure'),
    );
    expect(
      () => logger.logRequest(
        NetworkRequestLog(
          method: 'GET',
          url: Uri.parse('https://example.test'),
        ),
      ),
      returnsNormally,
    );
  });
}
