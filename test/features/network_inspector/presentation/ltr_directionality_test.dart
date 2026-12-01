import 'dart:io';

import 'package:chucker_flutter_plus/chucker_flutter_plus.dart';
import 'package:chucker_flutter_plus/src/features/network_inspector/data/datasources/local/chucker_hive.dart';
import 'package:chucker_flutter_plus/src/features/network_inspector/presentation/inspector_settings.dart';
import 'package:chucker_flutter_plus/src/features/network_inspector/presentation/pages/network_inspector_page.dart';
import 'package:chucker_flutter_plus/src/features/network_inspector/presentation/request_banner.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory hiveDirectory;

  setUpAll(() async {
    hiveDirectory = await Directory.systemTemp.createTemp(
      'chucker_ltr_directionality_test_',
    );
    Hive.init(hiveDirectory.path);
    ChuckerHive.markInitialized();
  });

  tearDown(ChuckerFlutterPlus.hideInspector);

  tearDownAll(() async {
    await ChuckerFlutterPlus.dispose();
    await Hive.close();
    await hiveDirectory.delete(recursive: true);
  });

  testWidgets('inspector overlay stays LTR inside an RTL host app', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) =>
            Directionality(textDirection: TextDirection.rtl, child: child!),
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => ChuckerFlutterPlus.showInspector(context),
              child: const Text('Host Button'),
            ),
          ),
        ),
      ),
    );

    expect(
      Directionality.of(tester.element(find.text('Host Button'))),
      TextDirection.rtl,
    );

    await tester.tap(find.text('Host Button'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byType(NetworkInspectorPage), findsOneWidget);
    expect(
      Directionality.of(tester.element(find.byType(NetworkInspectorPage))),
      TextDirection.ltr,
    );
    expect(
      Directionality.of(tester.element(find.text('Host Button'))),
      TextDirection.rtl,
    );
  });

  testWidgets('in-app request banner stays LTR inside an RTL host app', (
    tester,
  ) async {
    final controller = RequestBannerController();
    addTearDown(controller.dismiss);

    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) =>
            Directionality(textDirection: TextDirection.rtl, child: child!),
        home: Builder(
          builder: (context) {
            controller.bind(context);
            return const Scaffold(body: Text('Host'));
          },
        ),
      ),
    );

    controller.show(
      NetworkTransaction(
        id: 'tx-1',
        startedAt: DateTime(2026, 1, 1),
        completedAt: DateTime(2026, 1, 1, 0, 0, 1),
        method: 'GET',
        uri: Uri.parse('https://example.com/rtl-test'),
        statusCode: 200,
        requestHeaders: const {},
        responseHeaders: const {},
      ),
      const InspectorSettings(bannerDuration: Duration(seconds: 10)),
      () {},
    );

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('GET'), findsOneWidget);
    expect(
      Directionality.of(tester.element(find.text('GET'))),
      TextDirection.ltr,
    );
    expect(
      Directionality.of(tester.element(find.text('Host'))),
      TextDirection.rtl,
    );
  });

  testWidgets('speed test sheet stays LTR inside an RTL host app', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) =>
            Directionality(textDirection: TextDirection.rtl, child: child!),
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => ChuckerFlutterPlus.showSpeedTest(context),
              child: const Text('Open Speed Test'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open Speed Test'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Connection lab'), findsOneWidget);
    expect(
      Directionality.of(tester.element(find.text('Connection lab'))),
      TextDirection.ltr,
    );
    expect(
      Directionality.of(tester.element(find.text('Open Speed Test'))),
      TextDirection.rtl,
    );
  });
}
