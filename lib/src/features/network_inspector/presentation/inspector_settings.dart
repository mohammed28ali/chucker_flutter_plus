import 'package:material_ui/material_ui.dart';
import 'package:hive_ce/hive.dart';
import 'package:hive_ce_flutter/hive_flutter.dart';
import '../data/datasources/local/chucker_hive.dart';

enum BannerPosition { top, bottom }

class InspectorSettings {
  const InspectorSettings({
    this.inAppBanner = true,
    this.systemNotifications = true,
    this.statusBarWhileForeground = false,
    this.bannerDuration = const Duration(seconds: 3),
    this.bannerPosition = BannerPosition.top,
    this.onlyErrors = false,
    this.maximumEntries = 100,
  });
  final bool inAppBanner,
      systemNotifications,
      statusBarWhileForeground,
      onlyErrors;
  final Duration bannerDuration;
  final BannerPosition bannerPosition;
  final int maximumEntries;
  InspectorSettings copyWith({
    bool? inAppBanner,
    bool? systemNotifications,
    bool? statusBarWhileForeground,
    Duration? bannerDuration,
    BannerPosition? bannerPosition,
    bool? onlyErrors,
    int? maximumEntries,
  }) => InspectorSettings(
    inAppBanner: inAppBanner ?? this.inAppBanner,
    systemNotifications: systemNotifications ?? this.systemNotifications,
    statusBarWhileForeground:
        statusBarWhileForeground ?? this.statusBarWhileForeground,
    bannerDuration: bannerDuration ?? this.bannerDuration,
    bannerPosition: bannerPosition ?? this.bannerPosition,
    onlyErrors: onlyErrors ?? this.onlyErrors,
    maximumEntries: maximumEntries ?? this.maximumEntries,
  );
}

class InspectorSettingsStore extends ValueNotifier<InspectorSettings> {
  InspectorSettingsStore() : super(const InspectorSettings());
  static const _boxName = 'chucker_flutter_plus_settings';
  Box<Map>? _box;
  bool hasSavedSettings = false;
  final Set<String> userOverrides = <String>{};
  Future<Box<Map>> get _open async {
    await ChuckerHive.initialize();
    return _box ??= await Hive.openBox<Map>(_boxName);
  }

  Future<void> load() async {
    final box = await _open;
    final p = box.get('settings') ?? const <String, dynamic>{};
    final version = p['schemaVersion'] as int? ?? 1;
    if (version < 2 && box.containsKey('settings')) {
      // Schema v1 persisted defaults and user choices indistinguishably.
      // Discard it so current code defaults regain precedence.
      await box.delete('settings');
    }
    final migrated = version < 2;
    userOverrides
      ..clear()
      ..addAll(
        migrated
            ? const <String>[]
            : (p['overrides'] as List? ?? const []).cast<String>(),
      );
    hasSavedSettings = userOverrides.isNotEmpty;
    value = InspectorSettings(
      inAppBanner: userOverrides.contains('banner')
          ? p['banner'] as bool? ?? true
          : value.inAppBanner,
      systemNotifications: userOverrides.contains('system')
          ? p['system'] as bool? ?? true
          : value.systemNotifications,
      statusBarWhileForeground: userOverrides.contains('statusForeground')
          ? p['statusForeground'] as bool? ?? false
          : value.statusBarWhileForeground,
      onlyErrors: userOverrides.contains('errors')
          ? p['errors'] as bool? ?? false
          : value.onlyErrors,
      bannerDuration: userOverrides.contains('duration')
          ? Duration(milliseconds: p['duration'] as int? ?? 3000)
          : value.bannerDuration,
      bannerPosition: userOverrides.contains('position')
          ? (p['position'] as String? ?? 'top') == 'bottom'
                ? BannerPosition.bottom
                : BannerPosition.top
          : value.bannerPosition,
      maximumEntries: userOverrides.contains('max')
          ? p['max'] as int? ?? 100
          : value.maximumEntries,
    );
  }

  Future<void> save(InspectorSettings next) async {
    await saveOverrides(next, const {});
  }

  Future<void> saveOverrides(InspectorSettings next, Set<String> fields) async {
    value = next;
    userOverrides.addAll(fields);
    await (await _open).put('settings', <String, dynamic>{
      'schemaVersion': 2,
      'overrides': userOverrides.toList(),
      'banner': next.inAppBanner,
      'system': next.systemNotifications,
      'statusForeground': next.statusBarWhileForeground,
      'errors': next.onlyErrors,
      'duration': next.bannerDuration.inMilliseconds,
      'position': next.bannerPosition.name,
      'max': next.maximumEntries,
    });
  }
}
