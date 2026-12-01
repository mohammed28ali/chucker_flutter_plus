import 'package:chucker_flutter_plus/src/core/core.dart';
import 'package:chucker_flutter_plus/src/features/network_inspector/domain/entities/network_transaction.dart';
import 'package:chucker_flutter_plus/src/features/network_inspector/presentation/pages/request_detail_page.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

NetworkTransaction _makeTransaction({
  String? rawRequestBody,
  String? rawResponseBody,
}) {
  return NetworkTransaction(
    id: '1',
    startedAt: DateTime(2026, 1, 1, 12, 0, 0),
    completedAt: DateTime(2026, 1, 1, 12, 0, 1),
    method: 'GET',
    uri: Uri.parse('https://example.com/api/posts'),
    statusCode: 200,
    requestHeaders: const {
      'accept': 'application/json',
      'content-type': 'application/json',
    },
    responseHeaders: const {'content-type': 'application/json'},
    rawRequestBody: rawRequestBody,
    rawResponseBody: rawResponseBody,
    contentType: 'application/json',
  );
}

void main() {
  testWidgets('RequestDetailPage response tab lays out without flex error', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: RequestDetailPage(
          transaction: _makeTransaction(
            rawResponseBody: '{"id":1,"title":"Hello"}',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text(AppStrings.tabResponse));
    await tester.pumpAndSettle();

    expect(find.text(AppStrings.labelFormatted), findsOneWidget);
    expect(find.byType(Switch), findsOneWidget);

    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();

    await tester.tap(find.text(AppStrings.bodyViewTree));
    await tester.pumpAndSettle();

    await tester.tap(find.text(AppStrings.bodyViewPretty));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
  });

  testWidgets('RequestDetailPage response tab handles null body', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(home: RequestDetailPage(transaction: _makeTransaction())),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text(AppStrings.tabResponse));
    await tester.pumpAndSettle();

    expect(find.text(AppStrings.noBody), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('share fences tree and cURL and copies a bare cURL command', (
    tester,
  ) async {
    const shareChannel = MethodChannel('dev.fluttercommunity.plus/share');
    final messenger = tester.binding.defaultBinaryMessenger;
    final shared = <String>[];
    String? clipboard;
    messenger.setMockMethodCallHandler(shareChannel, (call) async {
      expect(call.method, 'share');
      shared.add(call.arguments['text'] as String);
      return null;
    });
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        clipboard = call.arguments['text'] as String;
      }
      return null;
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(shareChannel, null);
      messenger.setMockMethodCallHandler(SystemChannels.platform, null);
    });

    await tester.pumpWidget(
      MaterialApp(home: RequestDetailPage(transaction: _makeTransaction())),
    );

    for (final format in ['Plain text', 'Tree formatted', 'cURL']) {
      await tester.tap(find.byTooltip('Share request'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(format));
      await tester.pumpAndSettle();
    }

    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text(AppStrings.copyCurl));
    await tester.pumpAndSettle();

    expect(shared, hasLength(3));
    expect(shared[0], startsWith('*Summary*\n'));
    expect(shared[1], startsWith('```\nNetwork request\n'));
    expect(shared[1], endsWith('\n```'));
    expect(clipboard, startsWith("curl -X 'GET' \\\n"));
    expect(clipboard, endsWith("  'https://example.com/api/posts'"));
    expect(shared[2], '```\n$clipboard\n```');
  });

  testWidgets('RequestDetailPage request tab has Formatted switch and views', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: RequestDetailPage(
          transaction: _makeTransaction(
            rawRequestBody: '{"name":"Alice","role":"admin"}',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text(AppStrings.tabRequest));
    await tester.pumpAndSettle();

    expect(find.text(AppStrings.labelFormatted), findsOneWidget);
    expect(find.byType(Switch), findsOneWidget);

    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();

    await tester.tap(find.text(AppStrings.bodyViewTree));
    await tester.pumpAndSettle();

    await tester.tap(find.text(AppStrings.bodyViewPretty));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
  });
}
