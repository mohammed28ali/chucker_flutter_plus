import 'package:chucker_flutter_plus/src/config/theme/inspector_theme.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'dart:convert';

import '../../../config/dependency_injection/chucker_dependencies.dart';
import '../data/repositories/network_transaction_repository_impl.dart';
import '../../../core/routes/routes.dart';
import '../domain/entities/network_transaction.dart';
import '../infrastructure/body_capture.dart';
import '../infrastructure/notifications/chucker_notification_service.dart';
import '../infrastructure/notifications/chucker_notification_payload.dart';
import 'inspector_settings.dart';
import 'inspector_config.dart';
import 'request_banner.dart';
import '../../../speed_test/chucker_speed_test.dart';
import '../../../network_logging/log_redactor.dart';
import '../../../network_logging/redaction_defaults.dart';

class ChuckerFlutterPlus {
  ChuckerFlutterPlus._();
  static bool showOnRelease = false;
  static bool showNotification = false;
  static String notificationChannelName = 'Network inspector';

  /// Theme override for the inspector overlay. [ThemeMode.system] follows the
  /// host app brightness without inheriting its colors or typography.
  static ThemeMode themeMode = ThemeMode.light;
  static Set<String> sensitiveHeaders = RedactionDefaults.headers;
  static Set<String> sensitiveBodyKeys = RedactionDefaults.bodyKeys;
  static String redactionReplacement = RedactionDefaults.inspectorReplacement;
  static final GlobalKey<NavigatorState> navigatorKey =
      GlobalKey<NavigatorState>();
  static final NavigatorObserver navigatorObserver =
      _ChuckerNavigatorObserver();

  static ChuckerDependencies _dependencies = ChuckerDependencies.create();
  static Duration? _configuredRetention;
  static ChuckerDependencies get dependencies => _dependencies;
  static OverlayEntry? _entry;
  static ChuckerNotificationService? _notifications;
  static GlobalKey<NavigatorState> _notificationNavigatorKey = navigatorKey;
  static String? _pendingNotificationRequestId;
  static String? _openedNotificationRequestId;
  static final settings = InspectorSettingsStore();
  static final _banner = RequestBannerController();
  static bool get isEnabled => kDebugMode || showOnRelease;

  static NotificationDelivery notificationDelivery({
    required bool isForeground,
    required InspectorSettings settings,
  }) {
    if (isForeground && settings.inAppBanner) return NotificationDelivery.inApp;
    if (settings.systemNotifications &&
        (!isForeground ||
            !settings.inAppBanner ||
            settings.statusBarWhileForeground)) {
      return NotificationDelivery.statusBar;
    }
    return NotificationDelivery.none;
  }

  static Future<void> initialize({
    int maximumEntries = 100,
    Duration? retention,
    bool? enableOnRelease,
    bool enableNotifications = false,
    bool showInAppNotification = true,
    bool? showStatusBarNotification,
    bool statusBarWhileForeground = false,
    Duration inAppNotificationDuration = const Duration(seconds: 3),
    BannerPosition inAppNotificationPosition = BannerPosition.top,
    bool notifyOnlyOnError = false,
    String notificationChannelName = 'Network inspector',
    String androidNotificationIcon =
        ChuckerNotificationService.defaultAndroidIcon,
    bool hostManagedNotifications = false,
    List<int>? encryptionKey,
    Set<String> redactHeaders = RedactionDefaults.headers,
    Set<String> redactBodyKeys = RedactionDefaults.bodyKeys,
    String redactionReplacement = RedactionDefaults.inspectorReplacement,
    GlobalKey<NavigatorState>? navigatorKey,
    void Function(String? payload)? onUnrecognizedNotificationPayload,
  }) async {
    await settings.load();
    final saved = settings.value;
    final overrides = settings.userOverrides;
    final effectiveSettings = InspectorSettings(
      inAppBanner: overrides.contains('banner')
          ? saved.inAppBanner
          : showInAppNotification,
      systemNotifications: overrides.contains('system')
          ? saved.systemNotifications
          : showStatusBarNotification ?? enableNotifications,
      statusBarWhileForeground: overrides.contains('statusForeground')
          ? saved.statusBarWhileForeground
          : statusBarWhileForeground,
      bannerDuration: overrides.contains('duration')
          ? saved.bannerDuration
          : inAppNotificationDuration,
      bannerPosition: overrides.contains('position')
          ? saved.bannerPosition
          : inAppNotificationPosition,
      onlyErrors: overrides.contains('errors')
          ? saved.onlyErrors
          : notifyOnlyOnError,
      maximumEntries: overrides.contains('max')
          ? saved.maximumEntries
          : maximumEntries,
    );
    configure(
      maximumEntries: effectiveSettings.maximumEntries,
      retention: retention,
      encryptionKey: encryptionKey,
      enableOnRelease: enableOnRelease,
      redactHeaders: redactHeaders,
      redactBodyKeys: redactBodyKeys,
      redactionReplacement: redactionReplacement,
    );
    final effectiveNavKey = navigatorKey ?? ChuckerFlutterPlus.navigatorKey;
    _notificationNavigatorKey = effectiveNavKey;
    if (effectiveNavKey.currentContext case final context?
        when context.mounted) {
      _banner.bind(context);
    }
    final showSystemNotifications = effectiveSettings.systemNotifications;
    showNotification = showSystemNotifications;
    ChuckerFlutterPlus.notificationChannelName = notificationChannelName;
    if (showSystemNotifications) {
      _notifications = ChuckerNotificationService(
        onRequestSelected: (id) {
          _openNotificationRequest(id, effectiveNavKey);
        },
        onUnrecognizedPayload: onUnrecognizedNotificationPayload,
      );
      await _notifications!.initialize(
        channelName: notificationChannelName,
        androidIcon: androidNotificationIcon,
        hostManaged: hostManagedNotifications,
      );
    }
  }

  static void configure({
    int? maximumEntries,
    Duration? retention,
    bool? enableOnRelease,
    Set<String>? redactHeaders,
    Set<String>? redactBodyKeys,
    String? redactionReplacement,
    List<int>? encryptionKey,
  }) {
    final effectiveMaximumEntries =
        maximumEntries ??
        (_dependencies.transactions is NetworkTransactionRepositoryImpl
            ? (_dependencies.transactions as NetworkTransactionRepositoryImpl)
                  .maximumEntries
            : 100);
    if (effectiveMaximumEntries < 0) {
      throw ArgumentError.value(
        effectiveMaximumEntries,
        'maximumEntries',
        'Must not be negative.',
      );
    }
    showOnRelease = enableOnRelease ?? showOnRelease;
    if (retention != null) _configuredRetention = retention;
    sensitiveHeaders = (redactHeaders ?? sensitiveHeaders)
        .map((e) => e.toLowerCase())
        .toSet();
    sensitiveBodyKeys = (redactBodyKeys ?? sensitiveBodyKeys)
        .map((e) => e.toLowerCase())
        .toSet();
    ChuckerFlutterPlus.redactionReplacement =
        redactionReplacement ?? ChuckerFlutterPlus.redactionReplacement;
    final current = _dependencies.transactions;
    if (current is NetworkTransactionRepositoryImpl) {
      current.maximumEntries = effectiveMaximumEntries;
      current.retention = _configuredRetention;
    } else {
      _dependencies = ChuckerDependencies.create(
        maximumEntries: effectiveMaximumEntries,
        retention: _configuredRetention,
        encryptionKey: encryptionKey,
      );
    }
  }

  static Map<String, String> redactHeaders(Map<String, String> headers) =>
      BodyCapture.redact(headers, sensitiveHeaders).map(
        (key, value) => MapEntry(
          key,
          value == '██REDACTED██' ? redactionReplacement : value,
        ),
      );

  static String? redactBody(String? body, {String? contentType}) =>
      BodyCapture.redactBody(
        body,
        LogRedactor(
          sensitiveJsonKeys: sensitiveBodyKeys,
          replacement: redactionReplacement,
        ),
        contentType: contentType,
      );

  static Uri redactUri(Uri uri) {
    return LogRedactor(
      sensitiveHeaders: sensitiveHeaders,
      sensitiveJsonKeys: sensitiveBodyKeys,
      replacement: redactionReplacement,
    ).redactUri(uri);
  }

  static String? redactUriText(String? value) {
    if (value == null) return null;
    return LogRedactor(
      sensitiveHeaders: sensitiveHeaders,
      sensitiveJsonKeys: sensitiveBodyKeys,
      replacement: redactionReplacement,
    ).redactText(value);
  }

  static bool uriContainsRedactionMarker(Uri uri, [String? marker]) {
    final value = marker ?? redactionReplacement;
    if (uri.toString().contains(value)) return true;
    return uri.queryParametersAll.values.any(
      (values) => values.any((item) => item.contains(value)),
    );
  }

  static bool containsRedactionMarker(String text, [String? marker]) {
    final value = marker ?? redactionReplacement;
    if (text.contains(value)) return true;
    try {
      return Uri.decodeComponent(text).contains(value) ||
          Uri.decodeQueryComponent(text).contains(value);
    } on FormatException {
      return false;
    }
  }

  static void showChuckerScreen([BuildContext? context]) =>
      showInspector(context);

  /// Handles a notification payload created by Chucker.
  ///
  /// Call this before decoding payloads in an app-owned notification handler.
  /// Chucker payloads use `chucker:<percent-encoded-request-id>`. A recognized
  /// payload opens the inspector at that request and returns true. Malformed
  /// Chucker-prefixed payloads are consumed without routing so app handlers do
  /// not try to decode them as application JSON. Other payloads return false.
  static bool handleNotificationPayload(String? payload) {
    if (payload == null ||
        !payload.startsWith(ChuckerNotificationPayload.prefix)) {
      return false;
    }
    final requestId = ChuckerNotificationPayload.tryParse(payload);
    if (requestId != null) {
      _openNotificationRequest(requestId, _notificationNavigatorKey);
    }
    return true;
  }

  static void showInspector([BuildContext? context, String? requestId]) {
    final ctx = context ?? navigatorKey.currentContext ?? _banner.context;
    if (ctx == null) {
      if (!isEnabled || _entry != null) return;
      throw StateError(
        'showInspector requires a BuildContext below an Overlay, or set '
        'navigatorKey: ChuckerFlutterPlus.navigatorKey or '
        'navigatorObservers: [ChuckerFlutterPlus.navigatorObserver] in MaterialApp.',
      );
    }
    if (!isEnabled || _entry != null) return;
    final overlay = Overlay.maybeOf(ctx, rootOverlay: true);
    if (overlay == null) {
      throw StateError('showInspector requires a context below an Overlay.');
    }
    _banner.bind(ctx);
    _entry = OverlayEntry(
      builder: (_) =>
          _IsolatedInspector(dependencies: _dependencies, requestId: requestId),
    );
    overlay.insert(_entry!);
  }

  static void _openNotificationRequest(
    String requestId,
    GlobalKey<NavigatorState>? preferredKey,
  ) {
    if (_openedNotificationRequestId == requestId && _entry != null) return;
    _openedNotificationRequestId = requestId;
    final context =
        preferredKey?.currentContext ??
        navigatorKey.currentContext ??
        _banner.context;
    if (context != null && context.mounted) {
      showInspector(context, requestId);
    } else {
      // The notification can launch the process before runApp has attached a
      // Navigator. Retry after the first frame; the observer also drains this
      // value when the app uses the package's navigator observer.
      _pendingNotificationRequestId = requestId;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final pending = _pendingNotificationRequestId;
        final readyContext =
            preferredKey?.currentContext ??
            navigatorKey.currentContext ??
            _banner.context;
        if (pending == requestId &&
            readyContext != null &&
            readyContext.mounted) {
          _pendingNotificationRequestId = null;
          showInspector(readyContext, pending);
        }
      });
    }
  }

  static void hideInspector() {
    _entry?.remove();
    _entry = null;
    _openedNotificationRequestId = null;
  }

  /// Opens a standalone internet speed test for download, upload, and latency.
  ///
  /// Endpoints default to Cloudflare's public speed test service. Pass custom
  /// URLs when using an organization's own test server.
  static Future<void> showSpeedTest(
    BuildContext context, {
    String downloadUrl = 'https://speed.cloudflare.com/__down?bytes=25000000',
    String uploadUrl = 'https://speed.cloudflare.com/__up',
    String latencyUrl = 'https://speed.cloudflare.com/__down?bytes=0',
  }) => ChuckerSpeedTest.show(
    context,
    downloadUrl: downloadUrl,
    uploadUrl: uploadUrl,
    latencyUrl: latencyUrl,
  );

  static Widget button({Key? key}) => Builder(
    builder: (context) => IconButton(
      key: key,
      tooltip: 'Network inspector',
      icon: const Icon(Icons.network_check),
      onPressed: isEnabled ? () => showInspector(context) : null,
    ),
  );

  static Future<void> record(NetworkTransaction transaction) async {
    if (!isEnabled) return;
    await _dependencies.recordTransaction(transaction);
    final lifecycleState = WidgetsBinding.instance.lifecycleState;
    // Before the first frame Flutter may report `inactive` (or null). Requests
    // during startup are still in-app activity and should use the banner.
    final foreground =
        lifecycleState != AppLifecycleState.paused &&
        lifecycleState != AppLifecycleState.detached;
    final canShow = !settings.value.onlyErrors || !transaction.succeeded;
    final currentSettings = settings.value;
    final showInAppBanner = foreground && currentSettings.inAppBanner;
    final showStatusBarNotification =
        currentSettings.systemNotifications &&
        (!foreground || currentSettings.statusBarWhileForeground);
    if (showInAppBanner && canShow) {
      if (_banner.context == null || !_banner.context!.mounted) {
        if (navigatorKey.currentContext case final ctx? when ctx.mounted) {
          _banner.bind(ctx);
        }
      }
      _banner.show(transaction, settings.value, () {
        _banner.dismiss();
        final context = _banner.context ?? navigatorKey.currentContext;
        if (context != null) showInspector(context, transaction.id);
      });
    }
    if (showStatusBarNotification && showNotification && canShow) {
      await _notifications?.show(
        transaction,
        channelName: notificationChannelName,
      );
    }
  }

  static Future<void> clearLogs() => _dependencies.transactions.clear();
  static Future<String> exportLogs() async => jsonEncode(
    (await _dependencies.transactions.getAll())
        .map(
          (t) => {
            'id': t.id,
            'method': t.method,
            'url': t.uri.toString(),
            'statusCode': t.statusCode,
            'timestamp': t.startedAt.toIso8601String(),
            'durationMs': t.duration.inMilliseconds,
            'requestHeaders': t.requestHeaders,
            'responseHeaders': t.responseHeaders,
            'requestBody': t.rawRequestBody,
            'responseBody': t.rawResponseBody,
            'error': redactUriText(t.error),
          },
        )
        .toList(),
  );
  static Future<void> dispose() async {
    hideInspector();
    await _dependencies.transactions.dispose();
  }
}

/// Concise public facade for configuration-object based setup.
class Inspector {
  Inspector._();
  static Future<void> init({
    required InspectorConfig config,
    GlobalKey<NavigatorState>? navigatorKey,
    void Function(String? payload)? onUnrecognizedNotificationPayload,
  }) async {
    await ChuckerFlutterPlus.initialize(
      maximumEntries: config.maximumEntries ?? 100,
      enableOnRelease: config.enableOnRelease,
      redactHeaders: config.redactHeaders,
      redactBodyKeys: config.redactBodyKeys,
      redactionReplacement: config.redactionReplacement,
      enableNotifications: config.showStatusBarNotification,
      androidNotificationIcon: config.androidNotificationIcon,
      hostManagedNotifications: config.hostManagedNotifications,
      encryptionKey: config.encryptionKey,
      navigatorKey: navigatorKey,
      onUnrecognizedNotificationPayload: onUnrecognizedNotificationPayload,
    );
    await updateConfig(config);
  }

  static Future<void> updateConfig(InspectorConfig config) async {
    if (config.showStatusBarNotification &&
        ChuckerFlutterPlus._notifications == null) {
      await ChuckerFlutterPlus.initialize(
        maximumEntries: config.maximumEntries ?? 100,
        enableNotifications: true,
        androidNotificationIcon: config.androidNotificationIcon,
        hostManagedNotifications: config.hostManagedNotifications,
        encryptionKey: config.encryptionKey,
      );
    }
    final previous = ChuckerFlutterPlus.settings.value;
    ChuckerFlutterPlus.settings.value = InspectorSettings(
      inAppBanner: config.showInAppNotification,
      systemNotifications: config.showStatusBarNotification,
      statusBarWhileForeground: config.statusBarWhileForeground,
      bannerDuration: config.inAppNotificationDuration,
      bannerPosition: config.inAppNotificationPosition,
      onlyErrors: config.notifyOnlyOnError,
      maximumEntries: config.maximumEntries ?? previous.maximumEntries,
    );
    ChuckerFlutterPlus.showNotification = config.showStatusBarNotification;
    ChuckerFlutterPlus.configure(
      maximumEntries:
          config.maximumEntries ??
          (ChuckerFlutterPlus.dependencies.transactions
                  as NetworkTransactionRepositoryImpl)
              .maximumEntries,
      encryptionKey: config.encryptionKey,
      enableOnRelease: config.enableOnRelease,
      redactHeaders: config.redactHeaders,
      redactBodyKeys: config.redactBodyKeys,
      redactionReplacement: config.redactionReplacement,
    );
  }

  static Future<void> clearLogs() => ChuckerFlutterPlus.clearLogs();
  static Future<String> exportLogs() => ChuckerFlutterPlus.exportLogs();
  static Future<void> dispose() => ChuckerFlutterPlus.dispose();
}

/// A self-contained overlay widget that provides an isolated Material 3 theme
/// so the inspector never inherits or modifies the host app's theme.
class _IsolatedInspector extends StatefulWidget {
  const _IsolatedInspector({required this.dependencies, this.requestId});
  final ChuckerDependencies dependencies;
  final String? requestId;

  @override
  State<_IsolatedInspector> createState() => _IsolatedInspectorState();
}

class _IsolatedInspectorState extends State<_IsolatedInspector> {
  Brightness? _hostBrightness;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _hostBrightness =
        MediaQuery.maybeOf(context)?.platformBrightness ??
        WidgetsBinding.instance.platformDispatcher.platformBrightness;
  }

  @override
  Widget build(BuildContext context) {
    final dark =
        ChuckerFlutterPlus.themeMode == ThemeMode.dark ||
        (ChuckerFlutterPlus.themeMode == ThemeMode.system &&
            _hostBrightness == Brightness.dark);
    final theme = dark ? InspectorTheme.dark() : InspectorTheme.light();
    return SizedBox.expand(
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: Theme(
          data: theme,
          child: MediaQuery(
            data:
                MediaQuery.maybeOf(context)?.copyWith(
                  platformBrightness: dark ? Brightness.dark : Brightness.light,
                ) ??
                MediaQueryData(
                  platformBrightness: dark ? Brightness.dark : Brightness.light,
                ),
            child: Material(
              color: theme.scaffoldBackgroundColor,
              child: Localizations.override(
                context: context,
                // material_ui has its own MaterialLocalizations type, separate
                // from Flutter's. Keep host delegates and also load the
                // delegates needed by inspector widgets.
                delegates: [
                  ...GlobalMaterialLocalizations.delegates,
                  DefaultMaterialLocalizations.delegate,
                ],
                child: SafeArea(
                  child: PopScope(
                    canPop: false,
                    onPopInvokedWithResult: (didPop, result) {
                      if (didPop) return;
                      final navigator = Navigator.of(context);
                      if (navigator.canPop()) {
                        navigator.pop();
                      } else {
                        ChuckerFlutterPlus.hideInspector();
                      }
                    },
                    child: Navigator(
                      onGenerateRoute: (routeSettings) =>
                          AppRoutes.onGenerateRoute(
                            routeSettings,
                            dependencies: widget.dependencies,
                            initialRequestId: widget.requestId,
                            onClose: ChuckerFlutterPlus.hideInspector,
                          ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ChuckerNavigatorObserver extends NavigatorObserver {
  void _bindRoute(Route<dynamic>? route) {
    final navigator = route?.navigator;
    final context =
        (route is ModalRoute<dynamic> ? route.subtreeContext : null) ??
        navigator?.context ??
        ChuckerFlutterPlus.navigatorKey.currentContext;
    if (context != null && context.mounted) {
      ChuckerFlutterPlus._banner.bind(context, overlay: navigator?.overlay);
      final requestId = ChuckerFlutterPlus._pendingNotificationRequestId;
      if (requestId != null && ChuckerFlutterPlus._entry == null) {
        ChuckerFlutterPlus._pendingNotificationRequestId = null;
        ChuckerFlutterPlus.showInspector(context, requestId);
      }
    }
  }

  void _updateContext(Route<dynamic>? route) {
    _bindRoute(route);
    // didPush can run before the Navigator has built its Overlay. Bind again
    // after the frame so the first request can show a banner without needing
    // another widget (such as the inspector button) to provide an overlay.
    WidgetsBinding.instance.addPostFrameCallback((_) => _bindRoute(route));
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didPush(route, previousRoute);
    _updateContext(route);
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didPop(route, previousRoute);
    _updateContext(previousRoute);
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    super.didReplace(newRoute: newRoute, oldRoute: oldRoute);
    _updateContext(newRoute);
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didRemove(route, previousRoute);
    _updateContext(previousRoute);
  }
}

/// Alias for backwards compatibility with `chucker_flutter`.
typedef ChuckerFlutter = ChuckerFlutterPlus;
