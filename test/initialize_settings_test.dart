import 'dart:io';

import 'package:chucker_flutter_plus/chucker_flutter_plus.dart';
import 'package:chucker_flutter_plus/src/features/network_inspector/data/datasources/local/chucker_hive.dart';
import 'package:chucker_flutter_plus/src/features/network_inspector/data/repositories/network_transaction_repository_impl.dart';
import 'package:chucker_flutter_plus/src/features/network_inspector/presentation/inspector_settings.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory directory;

  setUpAll(() async {
    directory = await Directory.systemTemp.createTemp('inspector_settings');
    Hive.init(directory.path);
    ChuckerHive.markInitialized();
  });

  tearDownAll(() async {
    await Hive.close();
    await directory.delete(recursive: true);
  });

  test('initialize keeps saved user choices over code defaults', () async {
    await ChuckerFlutterPlus.settings.save(
      const InspectorSettings(
        inAppBanner: false,
        systemNotifications: false,
        maximumEntries: 50,
      ),
    );

    await ChuckerFlutterPlus.initialize(
      maximumEntries: 100,
      showInAppNotification: true,
      enableNotifications: true,
    );

    expect(ChuckerFlutterPlus.settings.value.inAppBanner, isFalse);
    expect(ChuckerFlutterPlus.settings.value.systemNotifications, isFalse);
    expect(ChuckerFlutterPlus.settings.value.maximumEntries, 50);
  });

  test('initialize does not persist code values as user overrides', () async {
    await ChuckerFlutterPlus.initialize(
      maximumEntries: 75,
      showInAppNotification: false,
      showStatusBarNotification: false,
    );

    expect(ChuckerFlutterPlus.settings.userOverrides, isEmpty);
  });

  test(
    'updateConfig preserves custom rules and configured retention',
    () async {
      ChuckerFlutterPlus.configure(
        maximumEntries: 20,
        retention: const Duration(days: 7),
        redactHeaders: const {'x-private-key'},
        redactBodyKeys: const {'private_value'},
        redactionReplacement: '<private>',
      );

      await Inspector.updateConfig(
        const InspectorConfig(
          maximumEntries: 40,
          showStatusBarNotification: false,
          redactHeaders: {'x-private-key'},
          redactBodyKeys: {'private_value'},
          redactionReplacement: '<private>',
        ),
      );

      final repository =
          ChuckerFlutterPlus.dependencies.transactions
              as NetworkTransactionRepositoryImpl;
      expect(repository.retention, const Duration(days: 7));
      expect(ChuckerFlutterPlus.sensitiveHeaders, contains('x-private-key'));
      expect(ChuckerFlutterPlus.sensitiveBodyKeys, contains('private_value'));
      expect(ChuckerFlutterPlus.redactionReplacement, '<private>');
    },
  );
}
