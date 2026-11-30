import 'package:chucker_flutter_plus/src/core/core.dart';
import 'package:chucker_flutter_plus/src/features/network_inspector/domain/entities/network_transaction.dart';
import 'package:chucker_flutter_plus/src/features/network_inspector/presentation/pages/request_detail_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

NetworkTransaction _makeTransaction({String? rawResponseBody}) {
  return NetworkTransaction(
    id: '1',
    startedAt: DateTime(2026, 1, 1, 12, 0, 0),
    completedAt: DateTime(2026, 1, 1, 12, 0, 1),
    method: 'GET',
    uri: Uri.parse('https://example.com/api/posts'),
    statusCode: 200,
    requestHeaders: const {'accept': 'application/json'},
    responseHeaders: const {'content-type': 'application/json'},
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
      MaterialApp(
        home: RequestDetailPage(transaction: _makeTransaction()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text(AppStrings.tabResponse));
    await tester.pumpAndSettle();

    expect(find.text(AppStrings.noBody), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
