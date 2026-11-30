import 'package:chucker_flutter_plus/src/features/network_inspector/domain/entities/network_transaction.dart';
import 'package:chucker_flutter_plus/src/features/network_inspector/presentation/chucker_flutter.dart';
import 'package:chucker_flutter_plus/src/features/network_inspector/presentation/utils/request_share_formatter.dart';
import 'package:flutter_test/flutter_test.dart';

RequestShareFormatter _formatter({
  int? statusCode,
  Map<String, String> requestHeaders = const {},
  Map<String, String> responseHeaders = const {},
  String? requestBody,
  String? responseBody,
  String? responseContentType,
  String? error,
}) => RequestShareFormatter(
  NetworkTransaction(
    id: '1',
    startedAt: DateTime.utc(2026, 1, 1, 12),
    completedAt: DateTime.utc(2026, 1, 1, 12, 0, 1),
    method: 'POST',
    uri: Uri.parse('https://example.com/api/posts?token=query-secret&page=2'),
    statusCode: statusCode,
    requestHeaders: requestHeaders,
    responseHeaders: responseHeaders,
    rawRequestBody: requestBody,
    rawResponseBody: responseBody,
    contentType: responseContentType,
    error: error,
  ),
);

RequestShareFormatter _jsonExchange() => _formatter(
  statusCode: 503,
  requestHeaders: const {
    'Authorization': 'Bearer request-secret',
    'Content-Type': 'application/json',
  },
  responseHeaders: const {'Set-Cookie': 'session=response-secret'},
  requestBody: '{"user":{"password":"body-secret"}}',
  responseBody: '[{"token":"response-body-secret","retry":true}]',
  error: 'Service unavailable\nRetry later',
);

void main() {
  setUp(() {
    final previous = ChuckerFlutterPlus.redactionReplacement;
    ChuckerFlutterPlus.redactionReplacement = '[redacted]';
    addTearDown(() {
      ChuckerFlutterPlus.redactionReplacement = previous;
    });
  });

  test('plain text separates summary, headers, and pretty JSON bodies', () {
    expect(_jsonExchange().formatAsText(), '''
*Summary*
*POST* https://example.com/api/posts?token=%5Bredacted%5D&page=2
*Status:* 503
*Duration:* 1000 ms
*Timestamp:* 2026-01-01T12:00:00.000Z
*Error:* Service unavailable
Retry later

*Request*

*Request Headers*
```
Authorization: [redacted]
Content-Type: application/json
```

*Request Body*
```
{
  "user": {
    "password": "[redacted]"
  }
}
```

*Response*

*Response Headers*
```
Set-Cookie: [redacted]
```

*Response Body*
```
[
  {
    "token": "[redacted]",
    "retry": true
  }
]
```''');
  });

  test('tree aligns multiline values beneath the correct branches', () {
    expect(
      RequestShareFormatter.monospaceBlock(_jsonExchange().formatAsTree()),
      '''
```
Network request
├── Summary
│   ├── POST https://example.com/api/posts?token=%5Bredacted%5D&page=2
│   ├── Status: 503
│   ├── Duration: 1000 ms
│   ├── Timestamp: 2026-01-01T12:00:00.000Z
│   └── Error: Service unavailable
│       Retry later
├── Request
│   ├── Headers
│   │   Authorization: [redacted]
│   │   Content-Type: application/json
│   └── Body
│       {
│         "user": {
│           "password": "[redacted]"
│         }
│       }
└── Response
    ├── Headers
    │   Set-Cookie: [redacted]
    └── Body
        [
          {
            "token": "[redacted]",
            "retry": true
          }
        ]
```''',
    );
  });

  test('null and whitespace-only bodies keep their sections visible', () {
    final formatter = _formatter(responseBody: ' \n  ');
    final text = formatter.formatAsText();
    final tree = formatter.formatAsTree();

    expect(text, contains('*Status:* Pending'));
    expect(text, isNot(contains('*Error:*')));
    for (final section in [
      'Request Headers',
      'Request Body',
      'Response Headers',
      'Response Body',
    ]) {
      expect(text, contains('*$section*\n_None_'));
    }
    expect(tree, contains('│   └── Timestamp: 2026-01-01T12:00:00.000Z'));
    expect(
      tree,
      endsWith('''
├── Request
│   ├── Headers
│   │   -
│   └── Body
│       -
└── Response
    ├── Headers
    │   -
    └── Body
        -'''),
    );
    expect(formatter.buildCurl(), isNot(contains('--data-raw')));
  });

  test('text and tree trim non-JSON bodies and redact form data', () {
    final formatter = _formatter(
      requestHeaders: const {
        'CONTENT-TYPE': 'application/x-www-form-urlencoded',
      },
      requestBody: 'token=form-secret&name=me',
      responseBody: '  service unavailable\ntry again  ',
    );

    expect(
      formatter.formatAsText(),
      contains('*Request Body*\n```\ntoken=%5Bredacted%5D&name=me\n```'),
    );
    expect(
      formatter.formatAsText(),
      endsWith('*Response Body*\n```\nservice unavailable\ntry again\n```'),
    );
    expect(
      formatter.formatAsTree(),
      contains('│       token=%5Bredacted%5D&name=me'),
    );
    expect(
      formatter.formatAsTree(),
      endsWith('    └── Body\n        service unavailable\n        try again'),
    );
    expect(
      formatter.buildCurl(),
      contains("--data-raw 'token=%5Bredacted%5D&name=me'"),
    );
  });

  test('response form redaction falls back to recorded content type', () {
    final formatter = _formatter(
      responseBody: 'password=response-secret',
      responseContentType: 'application/x-www-form-urlencoded',
    );

    expect(formatter.formatAsText(), contains('password=%5Bredacted%5D'));
    expect(formatter.formatAsTree(), contains('password=%5Bredacted%5D'));
  });

  test('cURL uses redacted request data and POSIX continuations', () {
    final command = _jsonExchange().buildCurl();

    expect(
      command,
      r'''
curl -X 'POST' \
  -H 'Authorization: [redacted]' \
  -H 'Content-Type: application/json' \
  --data-raw '{"user":{"password":"[redacted]"}}' \
  'https://example.com/api/posts?token=%5Bredacted%5D&page=2'
'''
          .trimRight(),
    );
    expect(RequestShareFormatter.monospaceBlock(command), '```\n$command\n```');
  });
}
