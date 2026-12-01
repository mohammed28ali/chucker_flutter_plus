import 'dart:math' as math;
import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../../domain/entities/network_transaction.dart';
import '../widgets/method_chip.dart';
import '../widgets/section_card.dart';
import '../utils/execution_time_color.dart';
import '../widgets/status_badge.dart';

class RequestComparePage extends StatelessWidget {
  const RequestComparePage({required this.requests, super.key});
  final List<NetworkTransaction> requests;

  @override
  Widget build(BuildContext context) {
    if (requests.length != 2) {
      return Directionality(
        textDirection: TextDirection.ltr,
        child: Scaffold(
          appBar: AppBar(title: const Text('Compare requests')),
          body: const Center(child: Text('Select two requests to compare.')),
        ),
      );
    }
    final left = requests[0];
    final right = requests[1];
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Scaffold(
      appBar: AppBar(
        title: const Text('Request comparison'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Center(
              child: _DifferenceCount(left: left, right: right),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
        children: [
          _PairHeader(left: left, right: right),
          const SizedBox(height: 16),
          _MetricsSection(left: left, right: right),
          const SizedBox(height: 12),
          _HeadersSection(left: left, right: right),
          const SizedBox(height: 12),
          _BodySection(
            title: 'Request body',
            left: left.rawRequestBody,
            right: right.rawRequestBody,
            leftTruncated: left.requestBodyTruncated,
            rightTruncated: right.requestBodyTruncated,
          ),
          const SizedBox(height: 12),
          _BodySection(
            title: 'Response body',
            left: left.rawResponseBody,
            right: right.rawResponseBody,
            leftTruncated: left.responseBodyTruncated,
            rightTruncated: right.responseBodyTruncated,
            vertical: true,
          ),
          if (left.error != null || right.error != null) ...[
            const SizedBox(height: 12),
            _TextPairSection(
              title: 'Errors',
              leftLabel: 'REQUEST A',
              rightLabel: 'REQUEST B',
              left: left.error ?? 'No error',
              right: right.error ?? 'No error',
            ),
          ],
        ],
      ),
      ),
    );
  }
}

class _PairHeader extends StatelessWidget {
  const _PairHeader({required this.left, required this.right});
  final NetworkTransaction left;
  final NetworkTransaction right;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(
        child: _RequestIdentity(transaction: left, label: 'REQUEST A'),
      ),
      const SizedBox(width: 10),
      Expanded(
        child: _RequestIdentity(transaction: right, label: 'REQUEST B'),
      ),
    ],
  );
}

class _RequestIdentity extends StatelessWidget {
  const _RequestIdentity({required this.transaction, required this.label});
  final NetworkTransaction transaction;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(13),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w800,
                letterSpacing: 1,
              ),
            ),
            const SizedBox(height: 9),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                MethodChip(transaction.method, small: true),
                StatusBadge(
                  transaction.statusCode,
                  error: transaction.error,
                  small: true,
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              transaction.uri.host,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            Text(
              '${transaction.uri.path}${transaction.uri.hasQuery ? '?${transaction.uri.query}' : ''}',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                fontFamily: 'monospace',
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DifferenceCount extends StatelessWidget {
  const _DifferenceCount({required this.left, required this.right});
  final NetworkTransaction left;
  final NetworkTransaction right;

  @override
  Widget build(BuildContext context) {
    final count = [
      left.method != right.method,
      left.uri != right.uri,
      left.statusCode != right.statusCode,
      left.duration != right.duration,
      left.requestBodySize != right.requestBodySize,
      left.responseBodySize != right.responseBodySize,
      !_mapsEqual(left.requestHeaders, right.requestHeaders),
      left.rawRequestBody != right.rawRequestBody,
      left.rawResponseBody != right.rawResponseBody,
    ].where((value) => value).length;
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: count == 0 ? colors.primaryContainer : colors.tertiaryContainer,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        count == 0 ? 'MATCH' : '$count DIFFERENCES',
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          fontWeight: FontWeight.w800,
          letterSpacing: .5,
        ),
      ),
    );
  }
}

class _MetricsSection extends StatelessWidget {
  const _MetricsSection({required this.left, required this.right});
  final NetworkTransaction left;
  final NetworkTransaction right;

  @override
  Widget build(BuildContext context) => SectionCard(
    title: 'Overview',
    trailing: const _Legend(),
    padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
    child: Column(
      children: [
        _MetricRow(
          label: 'Status',
          left: left.statusCode == null ? 'Error' : '${left.statusCode}',
          right: right.statusCode == null ? 'Error' : '${right.statusCode}',
          different: left.statusCode != right.statusCode,
        ),
        _MetricRow(
          label: 'Duration',
          left: _duration(left.duration),
          right: _duration(right.duration),
          different: left.duration != right.duration,
          leftValue: left.duration.inMicroseconds.toDouble(),
          rightValue: right.duration.inMicroseconds.toDouble(),
          lowerIsBetter: true,
        ),
        _MetricRow(
          label: 'Request size',
          left: _bytes(left.requestBodySize),
          right: _bytes(right.requestBodySize),
          different: left.requestBodySize != right.requestBodySize,
          leftValue: left.requestBodySize.toDouble(),
          rightValue: right.requestBodySize.toDouble(),
        ),
        _MetricRow(
          label: 'Response size',
          left: _bytes(left.responseBodySize),
          right: _bytes(right.responseBodySize),
          different: left.responseBodySize != right.responseBodySize,
          leftValue: left.responseBodySize.toDouble(),
          rightValue: right.responseBodySize.toDouble(),
        ),
      ],
    ),
  );
}

class _Legend extends StatelessWidget {
  const _Legend();
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _LegendDot(color: colors.primary, label: 'A'),
        const SizedBox(width: 8),
        _LegendDot(color: colors.tertiary, label: 'B'),
      ],
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});
  final Color color;
  final String label;
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 7,
        height: 7,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      ),
      const SizedBox(width: 4),
      Text(label, style: Theme.of(context).textTheme.labelSmall),
    ],
  );
}

class _MetricRow extends StatelessWidget {
  const _MetricRow({
    required this.label,
    required this.left,
    required this.right,
    required this.different,
    this.leftValue,
    this.rightValue,
    this.lowerIsBetter = false,
  });
  final String label;
  final String left;
  final String right;
  final bool different;
  final double? leftValue;
  final double? rightValue;
  final bool lowerIsBetter;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final isDuration = label == 'Duration';
    final maxValue = math.max(leftValue ?? 0, rightValue ?? 0);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: _MetricValue(
                  value: left,
                  emphasis: different && _leftWins,
                  color: isDuration
                      ? getExecutionTimeColor(leftValue ?? 0)
                      : colors.primary,
                ),
              ),
              SizedBox(
                width: 78,
                child: Text(
                  label,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ),
              Expanded(
                child: _MetricValue(
                  value: right,
                  alignEnd: true,
                  emphasis: different && !_leftWins,
                  color: isDuration
                      ? getExecutionTimeColor(rightValue ?? 0)
                      : colors.tertiary,
                ),
              ),
            ],
          ),
          if (maxValue > 0) ...[
            const SizedBox(height: 7),
            Row(
              children: [
                Expanded(
                  child: _Bar(
                    value: leftValue ?? 0,
                    maximum: maxValue,
                    color: isDuration
                        ? getExecutionTimeColor(leftValue ?? 0)
                        : colors.primary,
                  ),
                ),
                const SizedBox(width: 86),
                Expanded(
                  child: _Bar(
                    value: rightValue ?? 0,
                    maximum: maxValue,
                    color: isDuration
                        ? getExecutionTimeColor(rightValue ?? 0)
                        : colors.tertiary,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  bool get _leftWins => lowerIsBetter
      ? (leftValue ?? double.infinity) < (rightValue ?? double.infinity)
      : (leftValue ?? 0) > (rightValue ?? 0);
}

class _MetricValue extends StatelessWidget {
  const _MetricValue({
    required this.value,
    required this.emphasis,
    required this.color,
    this.alignEnd = false,
  });
  final String value;
  final bool emphasis;
  final Color color;
  final bool alignEnd;
  @override
  Widget build(BuildContext context) => Text(
    value,
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    textAlign: alignEnd ? TextAlign.end : TextAlign.start,
    style: Theme.of(context).textTheme.titleSmall?.copyWith(
      fontWeight: emphasis ? FontWeight.w800 : FontWeight.w600,
      color: emphasis ? color : null,
      fontFeatures: const [FontFeature.tabularFigures()],
    ),
  );
}

class _Bar extends StatelessWidget {
  const _Bar({required this.value, required this.maximum, required this.color});
  final double value;
  final double maximum;
  final Color color;
  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    child: FractionallySizedBox(
      widthFactor: (value / maximum).clamp(.025, 1),
      child: Container(
        height: 4,
        decoration: BoxDecoration(
          color: color.withValues(alpha: .7),
          borderRadius: BorderRadius.circular(8),
        ),
      ),
    ),
  );
}

class _HeadersSection extends StatelessWidget {
  const _HeadersSection({required this.left, required this.right});
  final NetworkTransaction left;
  final NetworkTransaction right;

  @override
  Widget build(BuildContext context) {
    final keys = {
      ...left.requestHeaders.keys,
      ...right.requestHeaders.keys,
    }.toList()..sort();
    return SectionCard(
      title: 'Request headers',
      trailing: Text(
        '${keys.length} fields',
        style: Theme.of(context).textTheme.labelSmall,
      ),
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      child: keys.isEmpty
          ? const _EmptyValue(label: 'No captured request headers')
          : Column(
              children: [
                for (final key in keys)
                  _ComparisonCell(
                    label: key,
                    left: _headerValue(left.requestHeaders, key),
                    right: _headerValue(right.requestHeaders, key),
                  ),
              ],
            ),
    );
  }
}

String _headerValue(Map<String, String> headers, String key) {
  for (final entry in headers.entries) {
    if (entry.key.toLowerCase() == key.toLowerCase()) return entry.value;
  }
  return '—';
}

class _BodySection extends StatelessWidget {
  const _BodySection({
    required this.title,
    required this.left,
    required this.right,
    required this.leftTruncated,
    required this.rightTruncated,
    this.vertical = false,
  });
  final String title;
  final String? left;
  final String? right;
  final bool leftTruncated;
  final bool rightTruncated;
  final bool vertical;

  @override
  Widget build(BuildContext context) => SectionCard(
    title: title,
    padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
    child: vertical
        ? Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _BodyValue(
                  label: 'REQUEST A',
                  value: left,
                  truncated: leftTruncated,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _BodyValue(
                  label: 'REQUEST B',
                  value: right,
                  truncated: rightTruncated,
                ),
              ),
            ],
          )
        : Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _BodyValue(value: left, truncated: leftTruncated),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _BodyValue(value: right, truncated: rightTruncated),
              ),
            ],
          ),
  );
}

class _BodyValue extends StatelessWidget {
  const _BodyValue({required this.value, required this.truncated, this.label});
  final String? label;
  final String? value;
  final bool truncated;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final text = value;
    final formattedText = _formatJson(text);
    return Container(
      constraints: const BoxConstraints(minHeight: 66, maxHeight: 320),
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
      ),
      child: text == null || text.isEmpty
          ? const _EmptyValue(label: 'No body')
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (label != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Text(
                      label!,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                if (truncated)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Text(
                      'TRUNCATED',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: colors.error,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                Expanded(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.vertical,
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: SelectableText(
                        formattedText,
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 11,
                          height: 1.4,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}

String _formatJson(String? value) {
  if (value == null || value.isEmpty) return '';
  try {
    final decoded = jsonDecode(value);
    return const JsonEncoder.withIndent('  ').convert(decoded);
  } on FormatException {
    return value;
  }
}

class _TextPairSection extends StatelessWidget {
  const _TextPairSection({
    required this.title,
    required this.leftLabel,
    required this.rightLabel,
    required this.left,
    required this.right,
  });
  final String title, leftLabel, rightLabel, left, right;
  @override
  Widget build(BuildContext context) => SectionCard(
    title: title,
    padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
    child: Row(
      children: [
        Expanded(
          child: _LabeledValue(label: leftLabel, value: left),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _LabeledValue(label: rightLabel, value: right),
        ),
      ],
    ),
  );
}

class _ComparisonCell extends StatelessWidget {
  const _ComparisonCell({
    required this.label,
    required this.left,
    required this.right,
  });
  final String label, left, right;
  @override
  Widget build(BuildContext context) {
    final different = left != right;
    final colors = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(top: 7),
      padding: const EdgeInsets.all(9),
      decoration: BoxDecoration(
        color: different
            ? colors.tertiaryContainer.withValues(alpha: .35)
            : colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: Theme.of(
              context,
            ).textTheme.labelSmall?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 5),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: SelectableText(
                  left,
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 11),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: SelectableText(
                  right,
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 11),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _LabeledValue extends StatelessWidget {
  const _LabeledValue({required this.label, required this.value});
  final String label, value;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        label,
        style: Theme.of(
          context,
        ).textTheme.labelSmall?.copyWith(fontWeight: FontWeight.bold),
      ),
      const SizedBox(height: 6),
      SelectableText(
        value,
        style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
      ),
    ],
  );
}

class _EmptyValue extends StatelessWidget {
  const _EmptyValue({required this.label});
  final String label;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 14),
    child: Text(
      label,
      style: Theme.of(context).textTheme.bodySmall?.copyWith(
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    ),
  );
}

bool _mapsEqual(Map<String, String> a, Map<String, String> b) {
  if (a.length != b.length) return false;
  for (final entry in a.entries) {
    if (_headerValue(b, entry.key) != entry.value) return false;
  }
  return true;
}

String _duration(Duration duration) => duration.inSeconds > 0
    ? '${(duration.inMilliseconds / 1000).toStringAsFixed(2)} s'
    : '${duration.inMilliseconds} ms';

String _bytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
}
