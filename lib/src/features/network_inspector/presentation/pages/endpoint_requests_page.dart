import 'package:material_ui/material_ui.dart';

import '../../../../config/theme/inspector_colors.dart';
import '../../../../core/core.dart';
import '../../domain/entities/network_transaction.dart';
import '../../domain/repositories/network_transaction_repository.dart';
import '../utils/execution_time_color.dart';
import '../widgets/empty_state.dart';
import '../widgets/method_chip.dart';
import '../widgets/status_badge.dart';

enum _SortMode { newest, slowest, largest }

/// Request history for one endpoint, with the same search and filters as the
/// main network inspector.
class EndpointRequestsPage extends StatefulWidget {
  const EndpointRequestsPage({
    required this.transactions,
    required this.endpointKey,
    required this.repository,
    super.key,
  });

  final List<NetworkTransaction> transactions;
  final String endpointKey;
  final NetworkTransactionRepository repository;

  @override
  State<EndpointRequestsPage> createState() => _EndpointRequestsPageState();
}

class _EndpointRequestsPageState extends State<EndpointRequestsPage> {
  final _searchController = TextEditingController();
  String _query = '';
  String _method = AppStrings.filterAll;
  String _status = AppStrings.filterAll;
  bool _errorsOnly = false;
  _SortMode _sort = _SortMode.newest;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<NetworkTransaction> _filtered() {
    final query = _query.toLowerCase();
    final result = widget.transactions.where((transaction) {
      final matchesQuery =
          query.isEmpty ||
          transaction.uri.toString().toLowerCase().contains(query) ||
          transaction.method.toLowerCase().contains(query) ||
          '${transaction.statusCode}'.contains(query) ||
          (transaction.rawResponseBody?.toLowerCase().contains(query) ?? false);
      final matchesMethod =
          _method == AppStrings.filterAll || transaction.method == _method;
      final matchesStatus =
          _status == AppStrings.filterAll ||
          (_status == AppStrings.filterError && transaction.error != null) ||
          '${transaction.statusCode ?? 0}'.startsWith(_status);
      return matchesQuery &&
          matchesMethod &&
          matchesStatus &&
          (!_errorsOnly || !transaction.succeeded);
    }).toList();

    switch (_sort) {
      case _SortMode.newest:
        result.sort((a, b) => b.startedAt.compareTo(a.startedAt));
      case _SortMode.slowest:
        result.sort((a, b) => b.duration.compareTo(a.duration));
      case _SortMode.largest:
        result.sort((a, b) => b.responseBodySize.compareTo(a.responseBodySize));
    }
    return result;
  }

  @override
  Widget build(BuildContext context) {
    final requests = _filtered();
    final first = widget.transactions.first;
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Scaffold(
      appBar: AppBar(
        title: const Text('Endpoint requests'),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(34),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                '${first.method} · ${first.host}${first.endpointPath} · ${widget.transactions.length} requests',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          ),
        ),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: TextField(
              controller: _searchController,
              onChanged: (value) => setState(() => _query = value),
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search, size: 20),
                hintText: 'Search requests, hosts, status…',
                suffixIcon: _query.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.close, size: 18),
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _query = '');
                        },
                      ),
              ),
            ),
          ),
          _FiltersRow(
            transactions: widget.transactions,
            method: _method,
            status: _status,
            errorsOnly: _errorsOnly,
            sort: _sort,
            onMethodChanged: (value) => setState(() => _method = value),
            onStatusChanged: (value) => setState(() => _status = value),
            onErrorsChanged: (value) => setState(() {
              _errorsOnly = value;
              if (value) {
                _method = AppStrings.filterAll;
                _status = AppStrings.filterAll;
              }
            }),
            onSortChanged: (value) => setState(() => _sort = value),
          ),
          Expanded(
            child: requests.isEmpty
                ? EmptyState(filtered: widget.transactions.isNotEmpty)
                : ListView.builder(
                    itemCount: requests.length,
                    itemBuilder: (context, index) => _RequestTile(
                      transaction: requests[index],
                      onTap: () => context.pushNamed(
                        Routes.requestDetail,
                        arguments: {
                          'transaction': requests[index],
                          'repository': widget.repository,
                        },
                      ),
                    ),
                  ),
          ),
        ],
      ),
      ),
    );
  }
}

class _FiltersRow extends StatelessWidget {
  const _FiltersRow({
    required this.transactions,
    required this.method,
    required this.status,
    required this.errorsOnly,
    required this.sort,
    required this.onMethodChanged,
    required this.onStatusChanged,
    required this.onErrorsChanged,
    required this.onSortChanged,
  });

  final List<NetworkTransaction> transactions;
  final String method;
  final String status;
  final bool errorsOnly;
  final _SortMode sort;
  final ValueChanged<String> onMethodChanged;
  final ValueChanged<String> onStatusChanged;
  final ValueChanged<bool> onErrorsChanged;
  final ValueChanged<_SortMode> onSortChanged;

  @override
  Widget build(BuildContext context) {
    final methods = {
      AppStrings.filterAll,
      ...transactions.map((t) => t.method),
    };
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          ...methods.map(
            (value) => Padding(
              padding: const EdgeInsets.only(right: 6),
              child: _FilterChip(
                label: value,
                selected: method == value,
                color: value == AppStrings.filterAll
                    ? null
                    : InspectorColors.methodColor(value),
                onTap: () => onMethodChanged(value),
              ),
            ),
          ),
          ...[
            (AppStrings.filterAll, null),
            ('2xx', InspectorColors.status2xx),
            ('3xx', InspectorColors.status3xx),
            ('4xx', InspectorColors.status4xx),
            ('5xx', InspectorColors.status5xx),
          ].map((entry) {
            final key = entry.$1 == AppStrings.filterAll
                ? AppStrings.filterAll
                : entry.$1[0];
            return Padding(
              padding: const EdgeInsets.only(right: 6),
              child: _FilterChip(
                label: entry.$1,
                selected: status == key && !errorsOnly,
                color: entry.$2,
                onTap: () {
                  onErrorsChanged(false);
                  onStatusChanged(key);
                },
              ),
            );
          }),
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: _FilterChip(
              label: AppStrings.filterErrorsOnly,
              selected: errorsOnly,
              color: InspectorColors.statusError,
              icon: Icons.error_outline,
              onTap: () => onErrorsChanged(!errorsOnly),
            ),
          ),
          PopupMenuButton<_SortMode>(
            initialValue: sort,
            onSelected: onSortChanged,
            itemBuilder: (_) => const [
              PopupMenuItem(
                value: _SortMode.newest,
                child: Text('Newest first'),
              ),
              PopupMenuItem(
                value: _SortMode.slowest,
                child: Text('Slowest first'),
              ),
              PopupMenuItem(
                value: _SortMode.largest,
                child: Text('Largest first'),
              ),
            ],
            child: Chip(
              label: Text(switch (sort) {
                _SortMode.newest => AppStrings.sortNewest,
                _SortMode.slowest => AppStrings.sortSlowest,
                _SortMode.largest => AppStrings.sortLargest,
              }),
            ),
          ),
        ],
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
    this.color,
    this.icon,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Color? color;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final activeColor = color ?? theme.colorScheme.primary;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: selected
              ? activeColor.withValues(alpha: 0.15)
              : theme.colorScheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected ? activeColor : theme.colorScheme.outlineVariant,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 13, color: activeColor),
              const SizedBox(width: 4),
            ],
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w400,
                color: selected
                    ? activeColor
                    : theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RequestTile extends StatelessWidget {
  const _RequestTile({required this.transaction, required this.onTap});
  final NetworkTransaction transaction;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = transaction;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
        child: Row(
          children: [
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
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${t.uri.host}${t.endpointPath}',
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
                    '${t.uri.query.isEmpty ? 'No query parameters' : '${t.uri.queryParameters.length} query parameters'} · ${t.requestHeaders.length} headers',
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
                    _size(t.responseBodySize),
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
    );
  }

  static String _formatDuration(Duration duration) => duration.inSeconds >= 1
      ? '${(duration.inMilliseconds / 1000).toStringAsFixed(1)}s'
      : '${duration.inMilliseconds}ms';

  static String _relativeTime(DateTime time) {
    final difference = DateTime.now().difference(time);
    if (difference.inSeconds < 60) return '${difference.inSeconds}s ago';
    if (difference.inMinutes < 60) return '${difference.inMinutes}m ago';
    if (difference.inHours < 24) return '${difference.inHours}h ago';
    return '${difference.inDays}d ago';
  }

  static String _size(int bytes) => bytes < 1024
      ? '$bytes B'
      : bytes < 1024 * 1024
      ? '${(bytes / 1024).toStringAsFixed(1)} KB'
      : '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}
