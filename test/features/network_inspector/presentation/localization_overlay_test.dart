import 'dart:io';

import 'package:chucker_flutter_plus/chucker_flutter_plus.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart' hide GlobalMaterialLocalizations;

import 'package:chucker_flutter_plus/src/features/network_inspector/data/datasources/local/chucker_hive.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory hiveDirectory;

  setUpAll(() async {
    hiveDirectory = await Directory.systemTemp.createTemp(
      'chucker_localizations_test_',
    );
    Hive.init(hiveDirectory.path);
    ChuckerHive.markInitialized();
  });

  tearDown(ChuckerFlutterPlus.hideInspector);

  testWidgets('host Navigator back closes inspector without popping host', (
    tester,
  ) async {
    final key = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: key,
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => ChuckerFlutterPlus.showInspector(context),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(key.currentState!.canPop(), isFalse);
    expect(find.text('Open'), findsOneWidget);
  });

  testWidgets('Router host back closes inspector and keeps router page', (
    tester,
  ) async {
    final router = RouterConfig<Object>(
      routerDelegate: _TestRouterDelegate(),
      routeInformationParser: _TestRouteParser(),
    );
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Router host'), findsOneWidget);
    expect(find.text('Open'), findsOneWidget);
  });

  tearDownAll(() async {
    await ChuckerFlutterPlus.dispose();
    await Hive.close();
    await hiveDirectory.delete(recursive: true);
  });

  testWidgets('inspector search field builds with host localizations', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('fr'),
        supportedLocales: const [Locale('en'), Locale('fr')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
        ],
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () => ChuckerFlutterPlus.showInspector(context),
                child: const Text('Open inspector'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open inspector'));
    await tester.pumpAndSettle();

    expect(find.byType(TextField), findsOneWidget);
    expect(
      Localizations.localeOf(tester.element(find.byType(TextField))),
      const Locale('fr'),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('open inspector follows host locale changes', (tester) async {
    late StateSetter changeLocale;
    var locale = const Locale('en');

    await tester.pumpWidget(
      StatefulBuilder(
        builder: (context, setState) {
          changeLocale = setState;
          return MaterialApp(
            locale: locale,
            supportedLocales: const [Locale('en'), Locale('fr')],
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
            ],
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () => ChuckerFlutterPlus.showInspector(context),
                    child: const Text('Open inspector'),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );

    await tester.tap(find.text('Open inspector'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    changeLocale(() => locale = const Locale('fr'));
    await tester.pumpAndSettle();
    expect(
      Localizations.localeOf(tester.element(find.byType(TextField))),
      const Locale('fr'),
    );
    expect(tester.takeException(), isNull);
  });
}

class _TestRouteParser extends RouteInformationParser<Object> {
  @override
  Future<Object> parseRouteInformation(
    RouteInformation routeInformation,
  ) async => routeInformation.uri.path;
}

class _TestRouterDelegate extends RouterDelegate<Object>
    with ChangeNotifier, PopNavigatorRouterDelegateMixin<Object> {
  @override
  final navigatorKey = GlobalKey<NavigatorState>();

  @override
  Object get currentConfiguration => '/';

  @override
  Future<void> setNewRoutePath(Object configuration) async {}

  @override
  Widget build(BuildContext context) => Navigator(
    key: navigatorKey,
    onGenerateRoute: (_) => MaterialPageRoute<void>(
      builder: (context) => Scaffold(
        body: Builder(
          builder: (context) => Column(
            children: [
              const Text('Router host'),
              TextButton(
                onPressed: () => ChuckerFlutterPlus.showInspector(context),
                child: const Text('Open'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
