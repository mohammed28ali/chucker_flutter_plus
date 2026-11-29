import 'package:chucker_flutter_plus/chucker_flutter_plus.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('refuses to send configured redaction markers in a URL', () async {
    var clientCreated = false;
    final replay = RequestReplay(
      clientFactory: () {
        clientCreated = true;
        throw StateError('must not create a client');
      },
    );
    final now = DateTime.now();
    final transaction = NetworkTransaction(
      id: 'redacted',
      startedAt: now,
      completedAt: now,
      method: 'GET',
      uri: Uri.parse('https://example.test/?token=██REDACTED██'),
      statusCode: 200,
      requestHeaders: const {},
      responseHeaders: const {},
    );

    await expectLater(
      replay.send(transaction, headers: const {}),
      throwsArgumentError,
    );
    final cleanTransaction = NetworkTransaction(
      id: 'redacted-body',
      startedAt: now,
      completedAt: now,
      method: 'POST',
      uri: Uri.parse('https://example.test/'),
      statusCode: 200,
      requestHeaders: const {},
      responseHeaders: const {},
    );
    await expectLater(
      replay.send(
        cleanTransaction,
        headers: const {},
        body:
            'token=${Uri.encodeQueryComponent(ChuckerFlutterPlus.redactionReplacement)}',
      ),
      throwsArgumentError,
    );
    expect(clientCreated, isFalse);
  });
}
