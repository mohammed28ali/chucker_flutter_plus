import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:chucker_flutter_plus/src/config/theme/inspector_colors.dart';
import 'package:chucker_flutter_plus/src/core/core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../../../config/dependency_injection/chucker_dependencies.dart';
import '../../domain/entities/network_transaction.dart';
import '../chucker_flutter.dart';
import '../widgets/empty_state.dart';
import '../widgets/method_chip.dart';
import '../widgets/status_badge.dart';
import '../widgets/summary_header.dart';
import '../../../../network_logging/curl_command_builder.dart';
import '../utils/execution_time_color.dart';

// ── Sort options ────────────────────────────────────────────────────────────

enum _SortMode { newest, slowest, largest }

// ── Main list page ──────────────────────────────────────────────────────────

class NetworkInspectorPage extends StatefulWidget {
  const NetworkInspectorPage({
    required this.dependencies,
    this.initiallySelectedId,
    this.onClose,
    super.key,
  });
  final ChuckerDependencies dependencies;
  final String? initiallySelectedId;
  final VoidCallback? onClose;

  @override
  State<NetworkInspectorPage> createState() => _NetworkInspectorPageState();
}

class _NetworkInspectorPageState extends State<NetworkInspectorPage> {
  late Future<List<NetworkTransaction>> _future;
  final _searchCtrl = TextEditingController();
  String _query = '';
  String _methodFilter = AppStrings.filterAll;
  String _statusFilter =
      AppStrings.filterAll; // 'All', '2', '3', '4', '5', 'Error'
  bool _errorsOnly = false;
  _SortMode _sort = _SortMode.newest;
  bool _openedInitial = false;
  final Set<String> _selected = {};
  final Set<String> _deleted = {};
  bool _selectMode = false;
  bool _compareMode = false;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _reload() {
    setState(() {
      _future = widget.dependencies.transactions.getAll();
    });
  }

  Future<void> _clearAll() async {
    final ok = await showDialog<bool>(
      context: context,
      // The inspector is hosted in its own nested Navigator inside an
      // OverlayEntry. Keep this dialog on that Navigator so it is rendered
      // within the package inspector instead of over the host app.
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
            child: const Text(AppStrings.clearAll),
          ),
        ],
      ),
    );
    if (ok == true) {
      await widget.dependencies.transactions.clear();
      _reload();
    }
  }

  List<NetworkTransaction> _filter(List<NetworkTransaction> all) {
    var list = all.where((t) {
      if (_deleted.contains(t.id)) return false;
      final q = _query.toLowerCase();
      final matchesQuery =
          q.isEmpty ||
          t.uri.toString().toLowerCase().contains(q) ||
          t.method.toLowerCase().contains(q) ||
          '${t.statusCode}'.contains(q) ||
          (t.rawResponseBody?.toLowerCase().contains(q) ?? false);
      final matchesMethod =
          _methodFilter == AppStrings.filterAll || t.method == _methodFilter;
      final matchesStatus =
          _statusFilter == AppStrings.filterAll ||
          (_statusFilter == AppStrings.filterError && t.error != null) ||
          '${t.statusCode ?? 0}'.startsWith(_statusFilter);
      final matchesErrors = !_errorsOnly || !t.succeeded;
      return matchesQuery && matchesMethod && matchesStatus && matchesErrors;
    }).toList();

    return switch (_sort) {
      _SortMode.newest =>
        list..sort((a, b) => b.startedAt.compareTo(a.startedAt)),
      _SortMode.slowest =>
        list..sort((a, b) => b.duration.compareTo(a.duration)),
      _SortMode.largest =>
        list..sort((a, b) => b.responseBodySize.compareTo(a.responseBodySize)),
    };
  }

  Future<void> _deleteRequest(String id) async {
    try {
      await widget.dependencies.transactions.delete(id);
    } catch (error) {
      if (mounted) context.errorSnackBar('Could not delete request: $error');
    } finally {
      if (mounted) {
        _deleted.remove(id);
        _reload();
      }
    }
  }

  void _openDetail(BuildContext context, NetworkTransaction t) {
    context.pushNamed(
      Routes.requestDetail,
      arguments: {
        'transaction': t,
        'repository': widget.dependencies.transactions,
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Scaffold(
      appBar: _selectMode ? _selectAppBar(theme) : _normalAppBar(theme),
      body: FutureBuilder<List<NetworkTransaction>>(
        future: _future,
        builder: (context, snapshot) {
          final all = snapshot.data ?? const <NetworkTransaction>[];

          // Auto-open initial
          if (!_openedInitial && widget.initiallySelectedId != null) {
            final match = all
                .where((t) => t.id == widget.initiallySelectedId)
                .cast<NetworkTransaction?>()
                .firstOrNull;
            if (match != null) {
              _openedInitial = true;
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) _openDetail(context, match);
              });
            }
          }

          final filtered = _filter(all);
          final loading = snapshot.connectionState != ConnectionState.done;

          return Column(
            children: [
              // Summary header
              if (all.isNotEmpty) SummaryHeader(transactions: all),
              // Search bar
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: TextField(
                  controller: _searchCtrl,
                  onChanged: (v) => setState(() => _query = v),
                  decoration: InputDecoration(
                    prefixIcon: const Icon(Icons.search, size: 20),
                    hintText: 'Search requests, hosts, status…',
                    suffixIcon: _query.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.close, size: 18),
                            onPressed: () {
                              _searchCtrl.clear();
                              setState(() => _query = '');
                            },
                          )
                        : null,
                  ),
                ),
              ),
              // Filter + sort chips
              _FiltersRow(
                all: all,
                methodFilter: _methodFilter,
                statusFilter: _statusFilter,
                errorsOnly: _errorsOnly,
                sort: _sort,
                onMethodChanged: (v) => setState(() => _methodFilter = v),
                onStatusChanged: (v) => setState(() => _statusFilter = v),
                onErrorsOnlyChanged: (v) => setState(() {
                  _errorsOnly = v;
                  if (v) {
                    _methodFilter = AppStrings.filterAll;
                    _statusFilter = AppStrings.filterAll;
                  }
                }),
                onSortChanged: (v) => setState(() => _sort = v),
              ),
              const SizedBox(height: 4),
              // List
              Expanded(
                child: loading
                    ? const Center(child: CircularProgressIndicator())
                    : filtered.isEmpty
                    ? EmptyState(filtered: all.isNotEmpty)
                    : ListView.builder(
                        itemCount: filtered.length,
                        itemBuilder: (_, i) {
                          final t = filtered[i];
                          return _TransactionTile(
                            transaction: t,
                            selected: _selected.contains(t.id),
                            selectMode: _selectMode || _compareMode,
                            onTap: () {
                              if (_compareMode) {
                                setState(() {
                                  if (_selected.contains(t.id)) {
                                    _selected.remove(t.id);
                                  } else if (_selected.length < 2) {
                                    _selected.add(t.id);
                                  }
                                  if (_selected.length == 2) {
                                    final selected = filtered
                                        .where(
                                          (item) => _selected.contains(item.id),
                                        )
                                        .toList();
                                    _compareMode = false;
                                    _selected.clear();
                                    context.pushNamed(
                                      Routes.requestCompare,
                                      arguments: selected,
                                    );
                                  }
                                });
                                return;
                              }
                              if (_selectMode) {
                                setState(() {
                                  if (_selected.contains(t.id)) {
                                    _selected.remove(t.id);
                                  } else {
                                    _selected.add(t.id);
                                  }
                                  if (_selected.isEmpty) _selectMode = false;
                                });
                              } else {
                                _openDetail(context, t);
                              }
                            },
                            onLongPress: () => setState(() {
                              _selectMode = true;
                              _selected.add(t.id);
                            }),
                            onDelete: () async {
                              setState(() => _deleted.add(t.id));
                              unawaited(_deleteRequest(t.id));
                            },
                          );
                        },
                      ),
              ),
            ],
          );
        },
      ),
      ),
    );
  }

  AppBar _normalAppBar(ThemeData theme) => AppBar(
    leading: widget.onClose != null
        ? IconButton(
            icon: const Icon(Icons.close),
            tooltip: AppStrings.close,
            onPressed: widget.onClose,
          )
        : null,
    title: const Text(AppStrings.networkInspectorTitle),
    actions: [
      IconButton(
        icon: const Icon(Icons.refresh_rounded),
        tooltip: AppStrings.refresh,
        onPressed: _reload,
      ),
      PopupMenuButton<String>(
        icon: const Icon(Icons.more_vert),
        tooltip: AppStrings.moreOptions,
        itemBuilder: (_) => [
          const PopupMenuItem(
            value: 'performance',
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.insights_outlined),
              title: Text('Performance dashboard'),
            ),
          ),
          const PopupMenuItem(
            value: 'speed_test',
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.speed),
              title: Text('Network speed test'),
            ),
          ),
          const PopupMenuItem(
            value: 'compare',
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.compare_arrows),
              title: Text('Compare two requests'),
            ),
          ),
          const PopupMenuItem(
            value: 'settings',
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.settings_outlined),
              title: Text(AppStrings.settings),
            ),
          ),
          const PopupMenuItem(
            value: 'export',
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.file_download_outlined),
              title: Text(AppStrings.exportLogs),
            ),
          ),
          const PopupMenuItem(
            value: 'clear',
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.delete_outline, color: Colors.red),
              title: Text(
                AppStrings.clearAll,
                style: TextStyle(color: Colors.red),
              ),
            ),
          ),
        ],
        onSelected: (v) async {
          if (v == 'performance') {
            context.pushNamed(Routes.performance);
          } else if (v == 'speed_test') {
            await ChuckerFlutterPlus.showSpeedTest(context);
          } else if (v == 'compare') {
            setState(() {
              _compareMode = true;
              _selected.clear();
            });
          } else if (v == 'settings') {
            context.pushNamed(Routes.settings);
          } else if (v == 'export') {
            try {
              final json = await ChuckerFlutterPlus.exportLogs();
              final text = _formatLogsAsTree(json);
              await SharePlus.instance.share(
                ShareParams(
                  files: [
                    XFile.fromData(
                      Uint8List.fromList(utf8.encode(json)),
                      mimeType: 'application/json',
                    ),
                  ],
                  fileNameOverrides: ['chucker_logs.json'],
                  text: text,
                ),
              );
            } catch (error) {
              if (mounted) {
                context.errorSnackBar('Could not export logs: $error');
              }
            }
          } else if (v == 'clear') {
            await _clearAll();
          }
        },
      ),
    ],
  );

  String _formatLogsAsTree(String json) {
    final logs = jsonDecode(json) as List<dynamic>;
    if (logs.isEmpty) return 'Chucker network logs\n└── No logs';

    final output = StringBuffer('Chucker network logs');
    for (var index = 0; index < logs.length; index++) {
      final log = logs[index] as Map<String, dynamic>;
      final isLast = index == logs.length - 1;
      final branch = isLast ? '└── ' : '├── ';
      final child = isLast ? '    ' : '│   ';
      output
        ..write('\n$branch${log['method']} ${log['url']}')
        ..write('\n$child├── Status: ${log['statusCode'] ?? 'Pending'}')
        ..write('\n$child├── Timestamp: ${log['timestamp']}')
        ..write('\n$child├── Duration: ${log['durationMs']} ms');

      final error = log['error'];
      if (error != null) output.write('\n$child├── Error: $error');
      _writeTreeSection(
        output,
        child,
        'Request headers',
        log['requestHeaders'],
      );
      _writeTreeSection(output, child, 'Request body', log['requestBody']);
      _writeTreeSection(
        output,
        child,
        'Response headers',
        log['responseHeaders'],
      );
      _writeTreeSection(output, child, 'Response body', log['responseBody']);
    }
    return output.toString();
  }

  Future<void> _shareSelected() async {
    final transactions = (await _future)
        .where((transaction) => _selected.contains(transaction.id))
        .toList();
    if (transactions.isEmpty || !mounted) return;

    final format = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.text_snippet_outlined),
              title: const Text('Plain text'),
              onTap: () => Navigator.pop(context, 'text'),
            ),
            ListTile(
              leading: const Icon(Icons.terminal),
              title: const Text('cURL'),
              onTap: () => Navigator.pop(context, 'curl'),
            ),
            ListTile(
              leading: const Icon(Icons.account_tree_outlined),
              title: const Text('Tree formatted'),
              onTap: () => Navigator.pop(context, 'tree'),
            ),
          ],
        ),
      ),
    );
    if (format == null || !mounted) return;

    final text = switch (format) {
      'curl' => transactions.map(_buildCurl).join('\n\n'),
      'tree' => _formatLogsAsTree(
        jsonEncode(
          transactions
              .map(
                (t) => {
                  'method': t.method,
                  'url': ChuckerFlutterPlus.redactUri(t.uri).toString(),
                  'statusCode': t.statusCode,
                  'timestamp': t.startedAt.toIso8601String(),
                  'durationMs': t.duration.inMilliseconds,
                  'requestHeaders': t.requestHeaders,
                  'responseHeaders': t.responseHeaders,
                  'requestBody': t.rawRequestBody,
                  'responseBody': t.rawResponseBody,
                  'error': ChuckerFlutterPlus.redactUriText(t.error),
                },
              )
              .toList(),
        ),
      ),
      _ =>
        transactions
            .map(
              (t) =>
                  '${t.method} ${t.uri}\n'
                  'Status: ${t.statusCode ?? 'Pending'}\n'
                  'Duration: ${t.duration.inMilliseconds} ms\n'
                  'Request body: ${t.rawRequestBody ?? '-'}\n'
                  'Response body: ${t.rawResponseBody ?? '-'}',
            )
            .join('\n\n'),
    };
    await SharePlus.instance.share(ShareParams(text: text));
  }

  String _buildCurl(NetworkTransaction transaction) => CurlCommandBuilder.build(
    method: transaction.method,
    url: ChuckerFlutterPlus.redactUri(transaction.uri),
    headers: ChuckerFlutterPlus.redactHeaders(transaction.requestHeaders),
    body: ChuckerFlutterPlus.redactBody(
      transaction.rawRequestBody,
      contentType: transaction.requestHeaders.entries
          .where((entry) => entry.key.toLowerCase() == 'content-type')
          .map((entry) => entry.value)
          .firstOrNull,
    ),
  );

  void _writeTreeSection(
    StringBuffer output,
    String prefix,
    String title,
    Object? value,
  ) {
    if (value == null || value.toString().isEmpty) return;
    final formatted = value is Map || value is List
        ? const JsonEncoder.withIndent('  ').convert(value)
        : value.toString();
    final lines = formatted.split('\n');
    output.write('\n$prefix├── $title: ${lines.first}');
    for (final line in lines.skip(1)) {
      output.write('\n$prefix│   $line');
    }
  }

  AppBar _selectAppBar(ThemeData theme) => AppBar(
    leading: IconButton(
      icon: const Icon(Icons.close),
      onPressed: () => setState(() {
        _selectMode = false;
        _selected.clear();
      }),
    ),
    title: Text('${_selected.length} selected'),
    actions: [
      IconButton(
        icon: const Icon(Icons.share_outlined),
        tooltip: 'Share selected logs',
        onPressed: _selected.isEmpty ? null : _shareSelected,
      ),
      IconButton(
        icon: const Icon(Icons.delete_outline),
        tooltip: AppStrings.deleteSelected,
        onPressed: () async {
          final ids = _selected.toList();
          await widget.dependencies.transactions.deleteMany(ids);
          setState(() {
            _selectMode = false;
            _selected.clear();
            _future = widget.dependencies.transactions.getAll();
          });
        },
      ),
    ],
  );
}

// ── Filters row ─────────────────────────────────────────────────────────────

class _FiltersRow extends StatelessWidget {
  const _FiltersRow({
    required this.all,
    required this.methodFilter,
    required this.statusFilter,
    required this.errorsOnly,
    required this.sort,
    required this.onMethodChanged,
    required this.onStatusChanged,
    required this.onErrorsOnlyChanged,
    required this.onSortChanged,
  });
  final List<NetworkTransaction> all;
  final String methodFilter, statusFilter;
  final bool errorsOnly;
  final _SortMode sort;
  final ValueChanged<String> onMethodChanged, onStatusChanged;
  final ValueChanged<bool> onErrorsOnlyChanged;
  final ValueChanged<_SortMode> onSortChanged;

  @override
  Widget build(BuildContext context) {
    final methods = {AppStrings.filterAll, ...all.map((t) => t.method)};
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSizes.paddingMd,
        vertical: AppSizes.paddingSm,
      ),
      child: Row(
        children: [
          // Method chips
          ...methods.map(
            (m) => Padding(
              padding: const EdgeInsets.only(right: AppSizes.gap6),
              child: _FilterChip(
                label: m,
                selected: methodFilter == m,
                color: m == AppStrings.filterAll
                    ? null
                    : InspectorColors.methodColor(m),
                onSelected: () => onMethodChanged(m),
              ),
            ),
          ),
          const SizedBox(width: AppSizes.gap4),
          // Status chips stay visible; selecting one clears Errors only.
          ...[
            (AppStrings.filterAll, null),
            ('2xx', InspectorColors.status2xx),
            ('3xx', InspectorColors.status3xx),
            ('4xx', InspectorColors.status4xx),
            ('5xx', InspectorColors.status5xx),
          ].map((entry) {
            final label = entry.$1;
            final color = entry.$2;
            final key = label == AppStrings.filterAll
                ? AppStrings.filterAll
                : label[0];
            return Padding(
              padding: const EdgeInsets.only(right: AppSizes.gap6),
              child: _FilterChip(
                label: label,
                selected: statusFilter == key && !errorsOnly,
                color: color,
                onSelected: () {
                  onErrorsOnlyChanged(false);
                  onStatusChanged(key);
                },
              ),
            );
          }),
          const SizedBox(width: AppSizes.gap4),
          Padding(
            padding: const EdgeInsets.only(right: AppSizes.gap6),
            child: _FilterChip(
              label: AppStrings.filterErrorsOnly,
              selected: errorsOnly,
              color: InspectorColors.statusError,
              icon: Icons.error_outline,
              onSelected: () => onErrorsOnlyChanged(!errorsOnly),
            ),
          ),
          const SizedBox(width: AppSizes.gap4),
          // Sort
          _SortChip(current: sort, onChanged: onSortChanged),
        ],
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onSelected,
    this.color,
    this.icon,
  });
  final String label;
  final bool selected;
  final Color? color;
  final IconData? icon;
  final VoidCallback onSelected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = color ?? theme.colorScheme.primary;
    return GestureDetector(
      onTap: onSelected,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(
          horizontal: AppSizes.paddingSm + 2,
          vertical: AppSizes.paddingXs + 1,
        ),
        decoration: BoxDecoration(
          color: selected
              ? c.withValues(alpha: 0.15)
              : theme.colorScheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected ? c : theme.colorScheme.outlineVariant,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(
                icon,
                size: 13,
                color: selected ? c : theme.colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: 4),
            ],
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w400,
                color: selected ? c : theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SortChip extends StatelessWidget {
  const _SortChip({required this.current, required this.onChanged});
  final _SortMode current;
  final ValueChanged<_SortMode> onChanged;

  String get _label => switch (current) {
    _SortMode.newest => AppStrings.sortNewest,
    _SortMode.slowest => AppStrings.sortSlowest,
    _SortMode.largest => AppStrings.sortLargest,
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return PopupMenuButton<_SortMode>(
      initialValue: current,
      onSelected: onChanged,
      itemBuilder: (_) => [
        const PopupMenuItem(
          value: _SortMode.newest,
          child: ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.schedule),
            title: Text(AppStrings.newestFirst),
          ),
        ),
        const PopupMenuItem(
          value: _SortMode.slowest,
          child: ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.timer_outlined),
            title: Text(AppStrings.slowestFirst),
          ),
        ),
        const PopupMenuItem(
          value: _SortMode.largest,
          child: ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.data_usage_outlined),
            title: Text(AppStrings.largestFirst),
          ),
        ),
      ],
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSizes.paddingMd - 2,
          vertical: 5,
        ),
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: theme.colorScheme.outlineVariant),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.sort, size: AppSizes.iconXs + 3),
            const SizedBox(width: AppSizes.gap4),
            Text(
              _label,
              style: const TextStyle(
                fontSize: AppSizes.textMd,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(width: AppSizes.gap2),
            const Icon(Icons.arrow_drop_down, size: AppSizes.iconMd),
          ],
        ),
      ),
    );
  }
}

// ── Transaction tile ─────────────────────────────────────────────────────────

class _TransactionTile extends StatelessWidget {
  const _TransactionTile({
    required this.transaction,
    required this.onTap,
    required this.onLongPress,
    required this.onDelete,
    this.selected = false,
    this.selectMode = false,
  });
  final NetworkTransaction transaction;
  final VoidCallback onTap, onLongPress, onDelete;
  final bool selected, selectMode;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = transaction;

    return Dismissible(
      key: ValueKey(t.id),
      direction: DismissDirection.endToStart,
      onDismissed: (_) => onDelete(),
      background: Container(
        color: theme.colorScheme.errorContainer,
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        child: Icon(
          Icons.delete_outline,
          color: theme.colorScheme.onErrorContainer,
        ),
      ),
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          color: selected
              ? theme.colorScheme.primaryContainer.withValues(alpha: 0.5)
              : Colors.transparent,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
            child: Row(
              children: [
                if (selectMode)
                  Padding(
                    padding: const EdgeInsets.only(right: 12),
                    child: Icon(
                      selected
                          ? Icons.check_circle
                          : Icons.radio_button_unchecked,
                      color: selected
                          ? theme.colorScheme.primary
                          : theme.colorScheme.onSurfaceVariant,
                      size: 20,
                    ),
                  ),
                // Method chip
                Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    MethodChip(t.method, small: true),
                    const SizedBox(height: 5),
                    StatusBadge(t.statusCode, error: t.error, small: true),
                  ],
                ),
                const SizedBox(width: 12),
                // URL info
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${t.uri.host}${t.uri.path.isEmpty ? '/' : t.uri.path}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: theme.colorScheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${t.method}  ${t.uri.query.isEmpty ? 'No query parameters' : '${t.uri.queryParameters.length} query parameter${t.uri.queryParameters.length == 1 ? '' : 's'}'}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 11,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                // Right meta column
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      _formatDuration(t.duration),
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: getExecutionTimeColor(t.duration.inMilliseconds),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _relativeTime(t.startedAt),
                      style: TextStyle(
                        fontSize: 11,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    if (t.responseBodySize > 0) ...[
                      const SizedBox(height: 2),
                      Text(
                        _sizeStr(t.responseBodySize),
                        style: TextStyle(
                          fontSize: 11,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _formatDuration(Duration d) {
    if (d.inSeconds >= 1) {
      return '${(d.inMilliseconds / 1000).toStringAsFixed(1)}s';
    }
    return '${d.inMilliseconds}ms';
  }

  String _relativeTime(DateTime dt) {
    final diff = DateTime.now().difference(dt);
    if (diff.inSeconds < 60) return '${diff.inSeconds}s ago';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    return '${diff.inDays}d ago';
  }

  static String _sizeStr(int bytes) => bytes < 1024
      ? '$bytes B'
      : bytes < 1024 * 1024
      ? '${(bytes / 1024).toStringAsFixed(1)} KB'
      : '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}
