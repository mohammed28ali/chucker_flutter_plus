import 'package:material_ui/material_ui.dart';

import '../../../../core/core.dart';
import '../chucker_flutter.dart';
import '../inspector_settings.dart';

/// Settings page for the network inspector — fully isolated from host app.
class InspectorSettingsPage extends StatelessWidget {
  const InspectorSettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Scaffold(
      appBar: AppBar(title: const Text(AppStrings.inspectorSettingsTitle)),
      body: ValueListenableBuilder<InspectorSettings>(
        valueListenable: ChuckerFlutterPlus.settings,
        builder: (context, s, _) => ListView(
          children: [
            // ── Notifications ────────────────────────────────────────────────
            const _SectionHeader(AppStrings.sectionNotifications),
            _SwitchTile(
              title: AppStrings.inAppBanner,
              subtitle: AppStrings.inAppBannerSubtitle,
              value: s.inAppBanner,
              onChanged: (v) => ChuckerFlutterPlus.settings.saveOverrides(
                s.copyWith(inAppBanner: v),
                const {'banner'},
              ),
            ),
            _SwitchTile(
              title: AppStrings.systemNotifications,
              subtitle: AppStrings.systemNotificationsSubtitle,
              value: s.systemNotifications,
              onChanged: (v) => ChuckerFlutterPlus.settings.saveOverrides(
                s.copyWith(systemNotifications: v),
                const {'system'},
              ),
            ),
            _SwitchTile(
              title: AppStrings.statusBarWhileForeground,
              subtitle: AppStrings.statusBarWhileForegroundSubtitle,
              value: s.statusBarWhileForeground,
              onChanged: (v) => ChuckerFlutterPlus.settings.saveOverrides(
                s.copyWith(statusBarWhileForeground: v),
                const {'statusForeground'},
              ),
            ),
            _SwitchTile(
              title: AppStrings.notifyOnlyOnError,
              subtitle: AppStrings.notifyOnlyOnErrorSubtitle,
              value: s.onlyErrors,
              onChanged: (v) => ChuckerFlutterPlus.settings.saveOverrides(
                s.copyWith(onlyErrors: v),
                const {'errors'},
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSizes.paddingLg,
                vertical: AppSizes.paddingXs,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          AppStrings.bannerDuration,
                          style: theme.textTheme.bodyLarge,
                        ),
                        Text(
                          AppStrings.bannerDurationSubtitle,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  DropdownButton<int>(
                    value: s.bannerDuration.inSeconds.clamp(1, 10),
                    items: const [1, 3, 5, 10]
                        .map(
                          (v) =>
                              DropdownMenuItem(value: v, child: Text('$v s')),
                        )
                        .toList(),
                    onChanged: (v) {
                      if (v != null) {
                        ChuckerFlutterPlus.settings.saveOverrides(
                          s.copyWith(bannerDuration: Duration(seconds: v)),
                          const {'duration'},
                        );
                      }
                    },
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSizes.paddingLg,
                vertical: AppSizes.paddingXs,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          AppStrings.bannerPosition,
                          style: theme.textTheme.bodyLarge,
                        ),
                        Text(
                          AppStrings.bannerPositionSubtitle,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  DropdownButton<BannerPosition>(
                    value: s.bannerPosition,
                    items: BannerPosition.values
                        .map(
                          (p) => DropdownMenuItem(
                            value: p,
                            child: Text(
                              p == BannerPosition.top
                                  ? AppStrings.positionTop
                                  : AppStrings.positionBottom,
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: (p) {
                      if (p != null) {
                        ChuckerFlutterPlus.settings.saveOverrides(
                          s.copyWith(bannerPosition: p),
                          const {'position'},
                        );
                      }
                    },
                  ),
                ],
              ),
            ),

            // ── Storage ──────────────────────────────────────────────────────
            const Divider(
              height: AppSizes.gap32,
              indent: AppSizes.paddingLg,
              endIndent: AppSizes.paddingLg,
            ),
            const _SectionHeader(AppStrings.sectionStorage),
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSizes.paddingLg,
                vertical: AppSizes.paddingXs,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          AppStrings.maxLogEntries,
                          style: theme.textTheme.bodyLarge,
                        ),
                        Text(
                          AppStrings.maxLogEntriesSubtitle,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  DropdownButton<int>(
                    value: [50, 100, 200, 500].contains(s.maximumEntries)
                        ? s.maximumEntries
                        : 100,
                    items: const [50, 100, 200, 500]
                        .map(
                          (n) => DropdownMenuItem(value: n, child: Text('$n')),
                        )
                        .toList(),
                    onChanged: (n) async {
                      if (n != null) {
                        await ChuckerFlutterPlus.settings.saveOverrides(
                          s.copyWith(maximumEntries: n),
                          const {'max'},
                        );
                        ChuckerFlutterPlus.configure(maximumEntries: n);
                      }
                    },
                  ),
                ],
              ),
            ),

            // ── Danger Zone ──────────────────────────────────────────────────
            _DangerZone(
              title: AppStrings.sectionDangerZone,
              onConfirm: () => _confirmClear(context),
            ),
            const SizedBox(height: AppSizes.gap24),
          ],
        ),
      ),
      ),
    );
  }

  Future<void> _confirmClear(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      // Settings is shown inside the inspector's nested Navigator. Keep the
      // confirmation in that package navigator instead of the host app.
      useRootNavigator: false,
      builder: (_) => AlertDialog(
        title: const Text(AppStrings.clearLogsTitle),
        content: const Text(AppStrings.clearLogsMessage),
        actions: [
          TextButton(
            onPressed: () => context.pop(false),
            child: const Text(AppStrings.cancel),
          ),
          FilledButton(
            onPressed: () => context.pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
            ),
            child: const Text(AppStrings.clear),
          ),
        ],
      ),
    );
    if (ok == true) {
      await ChuckerFlutterPlus.clearLogs();
      if (context.mounted) {
        context.successSnackBar(AppStrings.allLogsCleared);
      }
    }
  }
}

class _DangerZone extends StatefulWidget {
  const _DangerZone({required this.title, required this.onConfirm});

  final String title;
  final VoidCallback onConfirm;

  @override
  State<_DangerZone> createState() => _DangerZoneState();
}

class _DangerZoneState extends State<_DangerZone> {
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSizes.paddingLg,
        AppSizes.gap24,
        AppSizes.paddingLg,
        AppSizes.gap24,
      ),
      child: Material(
        color: colors.errorContainer.withValues(alpha: .3),
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppSizes.radiusLg),
          side: BorderSide(color: colors.error.withValues(alpha: .55)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.all(AppSizes.paddingMd),
              child: Row(
                children: [
                  Icon(Icons.warning_amber_rounded, color: colors.error),
                  const SizedBox(width: AppSizes.paddingMd),
                  Expanded(
                    child: Text(
                      widget.title.toUpperCase(),
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: colors.error,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.1,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: colors.error.withValues(alpha: .25)),
            Padding(
              padding: const EdgeInsets.all(AppSizes.paddingMd),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Clear all captured requests',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: AppSizes.gap2),
                  Text(
                    'This permanently deletes all captured requests.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: AppSizes.paddingMd),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        foregroundColor: colors.onError,
                        backgroundColor: colors.error,
                        minimumSize: const Size(double.infinity, 52),
                      ),
                      icon: const Icon(Icons.delete_forever_outlined),
                      label: const Text(AppStrings.clearAllCapturedRequests),
                      onPressed: widget.onConfirm,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader(this.title);
  final String title;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSizes.paddingLg,
        AppSizes.paddingLg,
        AppSizes.paddingLg,
        AppSizes.paddingXs,
      ),
      child: Text(
        title.toUpperCase(),
        style: theme.textTheme.labelSmall?.copyWith(
          color: theme.colorScheme.primary,
          fontWeight: FontWeight.w700,
          letterSpacing: 1.2,
        ),
      ),
    );
  }
}

class _SwitchTile extends StatelessWidget {
  const _SwitchTile({
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });
  final String title, subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SwitchListTile(
      title: Text(title),
      subtitle: Text(
        subtitle,
        style: theme.textTheme.bodySmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
          height: 1.4,
        ),
      ),
      value: value,
      onChanged: onChanged,
    );
  }
}
