import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../../config/dependency_injection/chucker_dependencies.dart';
import '../../../../core/core.dart';
import '../../domain/entities/network_transaction.dart';
import '../../domain/repositories/network_transaction_repository.dart';
import '../widgets/section_card.dart';
import '../utils/execution_time_color.dart';

/// Charts and summaries derived from the locally captured request history.
class PerformancePage extends StatefulWidget {
  const PerformancePage({required this.dependencies, super.key});

  final ChuckerDependencies dependencies;

  @override
  State<PerformancePage> createState() => _PerformancePageState();
}

class _PerformancePageState extends State<PerformancePage> {
  late Future<List<NetworkTransaction>> _future;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() => _future = widget.dependencies.transactions.getAll();

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.ltr,
    child: Scaffold(
      appBar: AppBar(
        title: const Text('Performance'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: () => setState(() {
              _load();
            }),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: FutureBuilder<List<NetworkTransaction>>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          final transactions = snapshot.data ?? const <NetworkTransaction>[];
          if (transactions.isEmpty) {
            return const Center(child: Text('No captured requests yet'));
          }
          return _PerformanceContent(
            transactions: transactions,
            repository: widget.dependencies.transactions,
          );
        },
      ),
    ),
  );
}

class _PerformanceContent extends StatelessWidget {
  const _PerformanceContent({
    required this.transactions,
    required this.repository,
  });
  final List<NetworkTransaction> transactions;
  final NetworkTransactionRepository repository;

  @override
  Widget build(BuildContext context) {
    final durations =
        transactions.map((t) => t.duration.inMilliseconds).toList()..sort();
    final average = NetworkTransaction.averageDuration(
      transactions,
    ).inMilliseconds;
    final errors = transactions.where((t) => !t.succeeded).length;
    final successRate =
        (transactions.length - errors) * 100 / transactions.length;
    final bandwidth = transactions.fold<int>(
      0,
      (sum, t) => sum + t.responseBodySize,
    );
    final methods = <String, int>{};
    final hostCounts = <String, int>{};
    for (final t in transactions) {
      methods.update(t.method, (count) => count + 1, ifAbsent: () => 1);
      hostCounts.update(t.host, (count) => count + 1, ifAbsent: () => 1);
    }
    final endpointGroups = <String, List<NetworkTransaction>>{};
    for (final transaction in transactions) {
      endpointGroups
          .putIfAbsent(transaction.endpointKey, () => [])
          .add(transaction);
    }
    final slowestEndpoints =
        endpointGroups.entries
            .map(
              (entry) => (
                transaction: entry.value.first,
                transactions: entry.value,
                count: entry.value.length,
                average: NetworkTransaction.averageDuration(entry.value),
              ),
            )
            .toList()
          ..sort((a, b) => b.average.compareTo(a.average));
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        _MetricStrip(
          metrics: [
            _MetricData('Requests', '${transactions.length}', Icons.swap_vert),
            _MetricData(
              'Success rate',
              '${successRate.toStringAsFixed(1)}%',
              Icons.check_circle_outline,
            ),
            _MetricData(
              'Response data',
              _formatBytes(bandwidth),
              Icons.download_outlined,
            ),
            _MetricData('Avg latency', '$average ms', Icons.bolt),
            _MetricData(
              'P95 latency',
              '${_percentile(durations, .95)} ms',
              Icons.speed,
            ),
            _MetricData(
              'Error rate',
              '${(100 - successRate).toStringAsFixed(1)}%',
              Icons.error_outline,
            ),
          ],
        ),
        const SizedBox(height: 12),
        SectionCard(
          title: 'Latency distribution',
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
            child: _LatencyChart(transactions: transactions),
          ),
        ),
        const SizedBox(height: 8),
        SectionCard(
          title: 'Request volume',
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
            child: _VolumeChart(transactions: transactions),
          ),
        ),
        const SizedBox(height: 8),
        SectionCard(
          title: 'Status codes',
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
            child: _StatusChart(transactions: transactions),
          ),
        ),
        const SizedBox(height: 8),
        SectionCard(
          title: 'Call counts',
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Column(
              children: [
                _RatioBars(title: 'Methods', counts: methods),
                const SizedBox(height: 14),
                _RatioBars(title: 'Hosts', counts: hostCounts, limit: 6),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        SectionCard(
          title: 'Slowest endpoints · average latency',
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Column(
              children: slowestEndpoints.take(5).map((endpoint) {
                final transaction = endpoint.transaction;
                return InkWell(
                  onTap: () => _showEndpointRequests(
                    context,
                    endpoint.transactions,
                    transaction.endpointKey,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              transaction.method,
                              style: Theme.of(context).textTheme.labelMedium
                                  ?.copyWith(
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.onSurfaceVariant,
                                  ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      transaction.endpointPath,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleSmall
                                          ?.copyWith(
                                            color: Theme.of(
                                              context,
                                            ).colorScheme.primary,
                                            decoration:
                                                TextDecoration.underline,
                                            decorationColor: Theme.of(
                                              context,
                                            ).colorScheme.primary,
                                          ),
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  Icon(
                                    Icons.open_in_new,
                                    size: 14,
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.primary,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '${transaction.host} · ${endpoint.count} requests',
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(
                                color: Theme.of(
                                  context,
                                ).colorScheme.onSurfaceVariant,
                              ),
                        ),
                        const SizedBox(height: 4),
                        Align(
                          alignment: Alignment.bottomRight,
                          child: Text(
                            '${endpoint.average.inMilliseconds} ms avg',
                            style: TextStyle(
                              color: getExecutionTimeColor(
                                endpoint.average.inMilliseconds,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
        ),
      ],
    );
  }

  void _showEndpointRequests(
    BuildContext context,
    List<NetworkTransaction> requests,
    String endpointKey,
  ) {
    context.pushNamed(
      Routes.endpointRequests,
      arguments: {
        'transactions': requests,
        'endpointKey': endpointKey,
        'repository': repository,
      },
    );
  }

  static int _percentile(List<int> sorted, double percentile) =>
      sorted[((sorted.length - 1) * percentile).ceil()];

  static String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }
}

class _RatioBars extends StatelessWidget {
  const _RatioBars({
    required this.title,
    required this.counts,
    this.limit = 20,
    this.colorFor,
  });
  final String title;
  final Map<String, int> counts;
  final int limit;
  final Color Function(String key)? colorFor;

  @override
  Widget build(BuildContext context) {
    final entries = counts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final shown = entries.take(limit).toList();
    final total = counts.values.fold<int>(0, (sum, count) => sum + count);
    final maximum = shown.isEmpty ? 1 : shown.first.value;
    final defaultColor = Theme.of(context).colorScheme.primary;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Text(title, style: Theme.of(context).textTheme.titleSmall),
        ),
        for (final entry in shown)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: _buildRatioRow(
                context,
                entry,
                total,
                maximum,
                defaultColor,
              ),
            ),
          ),
      ],
    );
  }

  List<Widget> _buildRatioRow(
    BuildContext context,
    MapEntry<String, int> entry,
    int total,
    int maximum,
    Color defaultColor,
  ) {
    final color = colorFor?.call(entry.key) ?? defaultColor;
    return [
      SizedBox(
        width: 88,
        child: Text(
          entry.key,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.labelMedium,
        ),
      ),
      const SizedBox(width: 8),
      Expanded(
        child: ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: entry.value / maximum,
            minHeight: 8,
            color: color,
            backgroundColor: color.withValues(alpha: .12),
          ),
        ),
      ),
      const SizedBox(width: 8),
      SizedBox(
        width: 68,
        child: Text(
          '${entry.value} · ${(entry.value * 100 / total).toStringAsFixed(0)}%',
          textAlign: TextAlign.end,
          style: Theme.of(context).textTheme.labelSmall,
        ),
      ),
    ];
  }
}

class _MetricData {
  const _MetricData(this.label, this.value, this.icon);
  final String label, value;
  final IconData icon;
}

class _MetricStrip extends StatelessWidget {
  const _MetricStrip({required this.metrics});
  final List<_MetricData> metrics;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final compact = constraints.maxWidth < 420;
      return GridView.count(
        crossAxisCount: compact ? 2 : 4,
        crossAxisSpacing: 8,
        mainAxisSpacing: 8,
        // Keep enough vertical room for the icon, value, and label at larger
        // text scales. The metric grid is shrink-wrapped inside the page's
        // scrolling list, so a taller card does not constrain the page.
        childAspectRatio: compact ? 2.1 : 1.65,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        children: metrics
            .map(
              (m) => Card(
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        m.icon,
                        size: 17,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        m.value,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.bold),
                      ),
                      Text(
                        m.label,
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
                    ],
                  ),
                ),
              ),
            )
            .toList(),
      );
    },
  );
}

class _LatencyChart extends StatelessWidget {
  const _LatencyChart({required this.transactions});
  final List<NetworkTransaction> transactions;

  @override
  Widget build(BuildContext context) {
    final sorted = transactions.toList()
      ..sort((a, b) => a.startedAt.compareTo(b.startedAt));
    final sample = sorted.length > 30
        ? sorted.sublist(sorted.length - 30)
        : sorted;
    return SizedBox(
      height: 190,
      child: Column(
        children: [
          Expanded(
            child: CustomPaint(
              size: Size.infinite,
              painter: _LinePainter(
                values: sample
                    .map((t) => t.duration.inMilliseconds.toDouble())
                    .toList(),
                color: Theme.of(context).colorScheme.primary,
                gridColor: Theme.of(context).colorScheme.outlineVariant,
                textDirection: Directionality.of(context),
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Most recent ${sample.length} requests · latency (ms)',
            style: Theme.of(context).textTheme.labelSmall,
          ),
        ],
      ),
    );
  }
}

class _LinePainter extends CustomPainter {
  _LinePainter({
    required this.values,
    required this.color,
    required this.gridColor,
    required this.textDirection,
  });
  final List<double> values;
  final Color color, gridColor;
  final TextDirection textDirection;

  @override
  void paint(Canvas canvas, Size size) {
    const inset = 8.0;
    final chart = Rect.fromLTRB(
      inset,
      inset,
      size.width - inset,
      size.height - inset,
    );
    final grid = Paint()
      ..color = gridColor
      ..strokeWidth = 1;
    for (var i = 0; i < 4; i++) {
      final y = chart.top + chart.height * i / 3;
      canvas.drawLine(Offset(chart.left, y), Offset(chart.right, y), grid);
    }
    if (values.isEmpty) return;
    final maxValue = math.max(1.0, values.reduce(math.max));
    final path = Path();
    final points = <Offset>[];
    for (var i = 0; i < values.length; i++) {
      final x = values.length == 1
          ? chart.center.dx
          : chart.left + chart.width * i / (values.length - 1);
      final y = chart.bottom - chart.height * values[i] / maxValue;
      points.add(Offset(x, y));
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..strokeWidth = 2.5
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    final pointPaint = Paint()..color = color;
    final labelStyle = TextStyle(
      color: color,
      fontSize: 10,
      fontWeight: FontWeight.w600,
    );
    for (var i = 0; i < points.length; i++) {
      final point = points[i];
      canvas.drawCircle(point, 3, pointPaint);
      final label = TextPainter(
        text: TextSpan(text: values[i].round().toString(), style: labelStyle),
        textDirection: textDirection,
      )..layout();
      final labelX = (point.dx - label.width / 2).clamp(
        chart.left,
        chart.right - label.width,
      );
      final labelY = point.dy - label.height - 5 < chart.top
          ? point.dy + 5
          : point.dy - label.height - 5;
      label.paint(canvas, Offset(labelX, labelY));
    }
  }

  @override
  bool shouldRepaint(covariant _LinePainter old) =>
      old.values != values || old.color != color || old.gridColor != gridColor;
}

class _VolumeChart extends StatelessWidget {
  const _VolumeChart({required this.transactions});
  final List<NetworkTransaction> transactions;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final counts = List<int>.filled(12, 0);
    for (final t in transactions) {
      final age = now.difference(t.startedAt).inMinutes;
      if (age >= 0 && age < 60) counts[11 - age ~/ 5]++;
    }
    return SizedBox(
      height: 150,
      child: Column(
        children: [
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final maximum = math.max(1, counts.reduce(math.max));
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final count in counts)
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 2),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              Text(
                                '$count',
                                style: Theme.of(context).textTheme.labelSmall,
                              ),
                              const SizedBox(height: 3),
                              Tooltip(
                                message: '$count requests',
                                child: Container(
                                  height:
                                      (constraints.maxHeight - 20) *
                                      count /
                                      maximum,
                                  decoration: BoxDecoration(
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.tertiary,
                                    borderRadius: const BorderRadius.vertical(
                                      top: Radius.circular(4),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Requests per 5 min · last hour',
            style: Theme.of(context).textTheme.labelSmall,
          ),
        ],
      ),
    );
  }
}

class _StatusChart extends StatelessWidget {
  const _StatusChart({required this.transactions});
  final List<NetworkTransaction> transactions;

  @override
  Widget build(BuildContext context) {
    final groups = <String, int>{
      '2xx': 0,
      '3xx': 0,
      '4xx': 0,
      '5xx': 0,
      'No status/error': 0,
    };
    for (final t in transactions) {
      final code = t.statusCode;
      final key = code == null ? 'No status/error' : '${code ~/ 100}xx';
      groups.update(
        groups.containsKey(key) ? key : 'No status/error',
        (n) => n + 1,
      );
    }
    return _RatioBars(
      title: 'Status groups',
      counts: groups,
      colorFor: (status) => switch (status) {
        '2xx' => Colors.green,
        '3xx' => Colors.cyan,
        '4xx' => Colors.orange,
        '5xx' => Colors.red,
        _ => Colors.blueGrey,
      },
    );
  }
}
