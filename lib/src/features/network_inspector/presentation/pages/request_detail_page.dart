import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:video_player/video_player.dart';
import 'package:chucker_flutter_plus/src/features/network_inspector/infrastructure/body_capture.dart';
import 'package:chucker_flutter_plus/src/network_logging/curl_command_builder.dart';

import '../../../../core/core.dart';
import '../../domain/entities/network_transaction.dart';
import '../../domain/repositories/network_transaction_repository.dart';
import '../chucker_flutter.dart';
import '../widgets/body_viewer.dart';
import '../widgets/headers_section.dart';
import '../widgets/key_value_row.dart';
import '../widgets/method_chip.dart';
import '../widgets/section_card.dart';
import '../widgets/status_badge.dart';
import '../utils/execution_time_color.dart';

class RequestDetailPage extends StatefulWidget {
  const RequestDetailPage({
    super.key,
    required this.transaction,
    this.transactions,
  });
  final NetworkTransaction transaction;
  final NetworkTransactionRepository? transactions;

  @override
  State<RequestDetailPage> createState() => _RequestDetailPageState();
}

class _RequestDetailPageState extends State<RequestDetailPage>
    with TickerProviderStateMixin {
  late TabController _tabCtrl;
  late final List<_TabDef> _tabs;
  Duration? _endpointAverage;

  @override
  void initState() {
    super.initState();
    _loadEndpointAverage();
    final t = widget.transaction;
    _tabs = [
      const _TabDef(AppStrings.tabOverview, Icons.info_outline),
      const _TabDef(AppStrings.tabRequest, Icons.upload_outlined),
      const _TabDef(AppStrings.tabResponse, Icons.download_outlined),
      if (t.error != null)
        const _TabDef(AppStrings.tabError, Icons.error_outline),
      if (_isMedia(t) ||
          t.responseMedia.isNotEmpty ||
          _multipartAttachments(t.rawRequestBody).isNotEmpty)
        const _TabDef(AppStrings.tabMedia, Icons.image_outlined),
    ];
    _tabCtrl = TabController(length: _tabs.length, vsync: this);
  }

  Future<void> _loadEndpointAverage() async {
    final repository = widget.transactions;
    if (repository == null) return;
    final average = await repository.getEndpointAverageDuration(
      widget.transaction,
    );
    if (mounted) setState(() => _endpointAverage = average);
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    super.dispose();
  }

  bool _isMedia(NetworkTransaction t) {
    final ct = t.contentType?.toLowerCase() ?? '';
    return ct.startsWith('image/') || ct.startsWith('video/');
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.transaction;
    final theme = Theme.of(context);

    return Scaffold(
      body: NestedScrollView(
        headerSliverBuilder: (ctx, innerBoxScrolled) => [
          SliverAppBar(
            expandedHeight: 180,
            pinned: true,
            floating: false,
            snap: false,
            leading: IconButton(
              icon: const Icon(Icons.arrow_back),
              onPressed: () => context.pop(),
            ),
            actions: [
              IconButton(
                icon: const Icon(Icons.share_outlined),
                tooltip: 'Share request',
                onPressed: () => _shareRequest(t),
              ),
              PopupMenuButton<String>(
                icon: const Icon(Icons.more_vert),
                itemBuilder: (_) => [
                  const PopupMenuItem(
                    value: 'copy_curl',
                    child: ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(Icons.terminal),
                      title: Text(AppStrings.copyCurl),
                    ),
                  ),
                  const PopupMenuItem(
                    value: 'copy_url',
                    child: ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(Icons.link),
                      title: Text(AppStrings.copyUrl),
                    ),
                  ),
                  const PopupMenuItem(
                    value: 'share_json',
                    child: ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(Icons.data_object),
                      title: Text(AppStrings.shareAsJson),
                    ),
                  ),
                ],
                onSelected: (v) {
                  _onAction(v, t);
                },
              ),
            ],
            flexibleSpace: FlexibleSpaceBar(
              collapseMode: CollapseMode.pin,
              background: Container(
                color: theme.scaffoldBackgroundColor,
                child: SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSizes.paddingLg,
                      56,
                      AppSizes.paddingLg,
                      0,
                    ),
                    child: _Header(transaction: t),
                  ),
                ),
              ),
            ),
            bottom: TabBar(
              controller: _tabCtrl,
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              tabs: _tabs
                  .map(
                    (tab) => Tab(
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(tab.icon, size: AppSizes.iconMd),
                          const SizedBox(width: AppSizes.gap6),
                          Text(tab.label),
                        ],
                      ),
                    ),
                  )
                  .toList(),
            ),
          ),
        ],
        body: TabBarView(
          controller: _tabCtrl,
          children: _tabs.map((tab) => _buildTab(tab.label, t)).toList(),
        ),
      ),
    );
  }

  Widget _buildTab(String label, NetworkTransaction t) {
    return switch (label) {
      AppStrings.tabOverview => _OverviewTab(
        transaction: t,
        endpointAverage: _endpointAverage,
      ),
      AppStrings.tabRequest => _RequestTab(transaction: t),
      AppStrings.tabResponse => _ResponseTab(transaction: t),
      AppStrings.tabError => _ErrorTab(transaction: t),
      AppStrings.tabMedia => _MediaTab(transaction: t),
      _ => const SizedBox.shrink(),
    };
  }

  Future<void> _shareRequest(NetworkTransaction t) async {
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
      'curl' => _buildCurl(t),
      'tree' => _formatRequestAsTree(t),
      _ => _formatRequestAsText(t),
    };
    await SharePlus.instance.share(ShareParams(text: text));
  }

  String _formatRequestAsText(NetworkTransaction t) =>
      '${t.method} ${t.uri}\n'
      'Status: ${t.statusCode ?? 'Pending'}\n'
      'Timestamp: ${t.startedAt.toIso8601String()}\n'
      'Duration: ${t.duration.inMilliseconds} ms\n'
      'Request headers: ${const JsonEncoder.withIndent('  ').convert(t.requestHeaders)}\n'
      'Request body: ${t.rawRequestBody ?? '-'}\n'
      'Response headers: ${const JsonEncoder.withIndent('  ').convert(t.responseHeaders)}\n'
      'Response body: ${t.rawResponseBody ?? '-'}'
      '${t.error == null ? '' : '\nError: ${t.error}'}';

  String _formatRequestAsTree(NetworkTransaction t) {
    final output = StringBuffer('Network request\n')
      ..write('└── ${t.method} ${t.uri}\n')
      ..write('    ├── Status: ${t.statusCode ?? 'Pending'}\n')
      ..write('    ├── Timestamp: ${t.startedAt.toIso8601String()}\n')
      ..write('    ├── Duration: ${t.duration.inMilliseconds} ms');
    if (t.error case final error?) output.write('\n    ├── Error: $error');
    _writeTreeSection(output, 'Request headers', t.requestHeaders);
    _writeTreeSection(output, 'Request body', t.rawRequestBody);
    _writeTreeSection(output, 'Response headers', t.responseHeaders);
    _writeTreeSection(output, 'Response body', t.rawResponseBody);
    return output.toString();
  }

  void _writeTreeSection(StringBuffer output, String title, Object? value) {
    if (value == null || value.toString().isEmpty) return;
    final formatted = value is Map || value is List
        ? const JsonEncoder.withIndent('  ').convert(value)
        : value.toString();
    final lines = formatted.split('\n');
    output.write('\n    ├── $title: ${lines.first}');
    for (final line in lines.skip(1)) {
      output.write('\n    │   $line');
    }
  }

  void _onAction(String action, NetworkTransaction t) async {
    switch (action) {
      case 'copy_curl':
        await Clipboard.setData(ClipboardData(text: _buildCurl(t)));
        if (mounted) {
          context.successSnackBar(AppStrings.curlCopied);
        }
      case 'copy_url':
        await Clipboard.setData(ClipboardData(text: t.uri.toString()));
        if (mounted) {
          context.successSnackBar(AppStrings.urlCopied);
        }
      case 'share_json':
        final json = jsonEncode({
          'url': t.uri.toString(),
          'method': t.method,
          'statusCode': t.statusCode,
          'durationMs': t.duration.inMilliseconds,
          'requestHeaders': t.requestHeaders,
          'responseHeaders': t.responseHeaders,
          'requestBody': t.rawRequestBody,
          'responseBody': t.rawResponseBody,
        });
        await SharePlus.instance.share(ShareParams(text: json));
    }
  }

  String _buildCurl(NetworkTransaction t) {
    return CurlCommandBuilder.build(
      method: t.method,
      url: ChuckerFlutterPlus.redactUri(t.uri),
      headers: ChuckerFlutterPlus.redactHeaders(t.requestHeaders),
      body: ChuckerFlutterPlus.redactBody(
        t.rawRequestBody,
        contentType: t.requestHeaders.entries
            .where((entry) => entry.key.toLowerCase() == 'content-type')
            .map((entry) => entry.value)
            .firstOrNull,
      ),
    );
  }
}

// ── Tab definitions ──────────────────────────────────────────────────────────

class _TabDef {
  const _TabDef(this.label, this.icon);
  final String label;
  final IconData icon;
}

// ── Collapsing header ────────────────────────────────────────────────────────

class _Header extends StatefulWidget {
  const _Header({required this.transaction});
  final NetworkTransaction transaction;
  @override
  State<_Header> createState() => _HeaderState();
}

class _HeaderState extends State<_Header> {
  bool _urlExpanded = false;

  @override
  Widget build(BuildContext context) {
    final t = widget.transaction;
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Method + status + duration
        Row(
          children: [
            MethodChip(t.method),
            const SizedBox(width: AppSizes.gap8),
            StatusBadge(t.statusCode, error: t.error),
            const SizedBox(width: AppSizes.gap8),
            Text(
              _fmtDuration(t.duration),
              style: TextStyle(
                fontSize: AppSizes.textMd,
                fontWeight: FontWeight.w600,
                color: getExecutionTimeColor(t.duration.inMilliseconds),
              ),
            ),
            const Spacer(),
            Text(
              _relTime(t.startedAt),
              style: TextStyle(
                fontSize: AppSizes.textMd,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSizes.gap8),
        // URL (expandable)
        GestureDetector(
          onTap: () => setState(() => _urlExpanded = !_urlExpanded),
          onLongPress: () {
            Clipboard.setData(ClipboardData(text: t.uri.toString()));
            context.successSnackBar(AppStrings.urlCopied);
          },
          child: AnimatedCrossFade(
            firstChild: Text(
              t.uri.toString(),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: 'monospace',
                fontSize: AppSizes.textSmPlus,
                color: theme.colorScheme.primary,
                height: 1.4,
              ),
            ),
            secondChild: SelectableText(
              t.uri.toString(),
              style: TextStyle(
                fontFamily: 'monospace',
                fontSize: AppSizes.textSmPlus,
                color: theme.colorScheme.primary,
                height: 1.4,
              ),
            ),
            crossFadeState: _urlExpanded
                ? CrossFadeState.showSecond
                : CrossFadeState.showFirst,
            duration: const Duration(milliseconds: 200),
          ),
        ),
        const SizedBox(height: AppSizes.gap8),
        // Size row
        Row(
          children: [
            Icon(
              Icons.upload_outlined,
              size: AppSizes.icon14,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: AppSizes.gap4),
            Text(
              _sizeStr(t.requestBodySize),
              style: TextStyle(
                fontSize: AppSizes.textSm,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(width: AppSizes.gap12),
            Icon(
              Icons.download_outlined,
              size: AppSizes.icon14,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: AppSizes.gap4),
            Text(
              _sizeStr(t.responseBodySize),
              style: TextStyle(
                fontSize: AppSizes.textSm,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ],
    );
  }

  String _fmtDuration(Duration d) {
    if (d.inSeconds >= 1) {
      return '${(d.inMilliseconds / 1000).toStringAsFixed(1)}s';
    }
    return '${d.inMilliseconds}ms';
  }

  String _relTime(DateTime dt) {
    final diff = DateTime.now().difference(dt);
    if (diff.inSeconds < 60) return '${diff.inSeconds}s ago';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    return '${diff.inHours}h ago';
  }

  static String _sizeStr(int bytes) => bytes < 1024
      ? '$bytes B'
      : bytes < 1024 * 1024
      ? '${(bytes / 1024).toStringAsFixed(1)} KB'
      : '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}

// ── Overview tab ─────────────────────────────────────────────────────────────

class _OverviewTab extends StatelessWidget {
  const _OverviewTab({required this.transaction, this.endpointAverage});
  final NetworkTransaction transaction;
  final Duration? endpointAverage;

  @override
  Widget build(BuildContext context) {
    final t = transaction;
    final rows = <(String, String, bool)>[
      (AppStrings.labelUrl, t.uri.toString(), true),
      (AppStrings.labelMethod, t.method, false),
      (
        AppStrings.labelStatus,
        t.statusCode != null ? '${t.statusCode}' : AppStrings.filterError,
        false,
      ),
      (AppStrings.labelHost, t.host, true),
      (AppStrings.labelPath, t.endpointPath, true),
      (AppStrings.labelQuery, t.uri.query.isEmpty ? '—' : t.uri.query, true),
      (AppStrings.labelContentType, t.contentType ?? '—', false),
      (AppStrings.labelRequestSize, _sizeStr(t.requestBodySize), false),
      (AppStrings.labelResponseSize, _sizeStr(t.responseBodySize), false),
      (AppStrings.labelDuration, '${t.duration.inMilliseconds} ms', false),
      if (endpointAverage != null)
        ('Endpoint average', '${endpointAverage!.inMilliseconds} ms', false),
      (AppStrings.labelStarted, t.startedAt.toLocal().toString(), false),
      (AppStrings.labelCompleted, t.completedAt.toLocal().toString(), false),
      if (t.requestBodyTruncated)
        (AppStrings.labelRequestBody, AppStrings.labelTruncated, false),
      if (t.responseBodyTruncated)
        (AppStrings.labelResponseBody, AppStrings.labelTruncated, false),
      if (t.imageWidth != null && t.imageHeight != null)
        (
          AppStrings.labelDimensions,
          '${t.imageWidth} × ${t.imageHeight}',
          false,
        ),
    ];

    return ListView(
      padding: const EdgeInsets.all(AppSizes.paddingLg),
      children: [
        SectionCard(
          title: AppStrings.labelGeneral,
          child: Column(
            children: [
              for (int i = 0; i < rows.length; i++) ...[
                KeyValueRow(
                  label: rows[i].$1,
                  value: rows[i].$2,
                  monospace: rows[i].$3,
                  valueColor: rows[i].$1 == AppStrings.labelDuration
                      ? getExecutionTimeColor(t.duration.inMilliseconds)
                      : rows[i].$1 == 'Endpoint average' &&
                            endpointAverage != null
                      ? getExecutionTimeColor(endpointAverage!.inMilliseconds)
                      : null,
                ),
                if (i < rows.length - 1) const KeyValueDivider(),
              ],
            ],
          ),
        ),
      ],
    );
  }

  static String _sizeStr(int bytes) => bytes < 1024
      ? '$bytes B'
      : bytes < 1024 * 1024
      ? '${(bytes / 1024).toStringAsFixed(1)} KB'
      : '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}

// ── Request tab ───────────────────────────────────────────────────────────────

class _RequestTab extends StatelessWidget {
  const _RequestTab({required this.transaction});
  final NetworkTransaction transaction;

  @override
  Widget build(BuildContext context) {
    final t = transaction;
    return ListView(
      padding: const EdgeInsets.all(AppSizes.paddingLg),
      children: [
        HeadersSection(
          headers: t.requestHeaders,
          title: AppStrings.labelRequestHeaders,
          initiallyExpanded: false,
          sensitiveKeys: ChuckerFlutterPlus.sensitiveHeaders,
        ),
        const SizedBox(height: AppSizes.gap12),
        SectionCard(
          title: AppStrings.requestBodyLabel,
          padding: EdgeInsets.zero,
          child: BodyViewer(
            body: t.rawRequestBody,
            contentType: _headerValue(t.requestHeaders, 'content-type'),
            truncated: t.requestBodyTruncated,
            label: AppStrings.requestBodyLabel,
          ),
        ),
      ],
    );
  }
}

String? _headerValue(Map<String, String> headers, String name) {
  for (final entry in headers.entries) {
    if (entry.key.toLowerCase() == name.toLowerCase()) return entry.value;
  }
  return null;
}

// ── Response tab ──────────────────────────────────────────────────────────────

class _ResponseTab extends StatefulWidget {
  const _ResponseTab({required this.transaction});
  final NetworkTransaction transaction;

  @override
  State<_ResponseTab> createState() => _ResponseTabState();
}

class _ResponseTabState extends State<_ResponseTab> {
  bool _formatted = false;

  String? _formatIfJson(String? raw) {
    if (raw == null || raw.isEmpty) return raw;
    if (!_formatted) return raw;
    try {
      return const JsonEncoder.withIndent('  ').convert(jsonDecode(raw));
    } catch (_) {
      return raw;
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.transaction;
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.all(AppSizes.paddingLg),
      children: [
        HeadersSection(
          headers: t.responseHeaders,
          title: AppStrings.labelResponseHeaders,
          sensitiveKeys: ChuckerFlutterPlus.sensitiveHeaders,
        ),
        const SizedBox(height: AppSizes.gap12),
        SectionCard(
          title: AppStrings.responseBodyLabel,
          padding: EdgeInsets.zero,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Spacer(),
                  const Text(
                    AppStrings.labelFormatted,
                    style: TextStyle(fontSize: AppSizes.textBase),
                  ),
                  Switch(
                    value: _formatted,
                    thumbColor: WidgetStateProperty.resolveWith(
                      (states) => states.contains(WidgetState.selected)
                          ? theme.colorScheme.onPrimary
                          : null,
                    ),
                    onChanged: (value) => setState(() => _formatted = value),
                  ),
                ],
              ),
              BodyViewer(
                body: _formatIfJson(t.rawResponseBody),
                contentType:
                    t.contentType ??
                    t.responseHeaders['content-type'] ??
                    t.responseHeaders['Content-Type'],
                truncated: t.responseBodyTruncated,
                label: AppStrings.responseBodyLabel,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// ── Error tab ─────────────────────────────────────────────────────────────────

class _ErrorTab extends StatelessWidget {
  const _ErrorTab({required this.transaction});
  final NetworkTransaction transaction;

  String _hint(String? error) {
    if (error == null) return '';
    final e = error.toLowerCase();
    if (e.contains('timeout') || e.contains('timedout')) {
      return AppStrings.errorTimeout;
    }
    if (e.contains('connection refused') || e.contains('connrefused')) {
      return AppStrings.errorConnRefused;
    }
    if (e.contains('certificate') || e.contains('ssl') || e.contains('tls')) {
      return AppStrings.errorSsl;
    }
    if (e.contains('no route') ||
        e.contains('unreachable') ||
        e.contains('network')) {
      return AppStrings.errorNetworkUnreachable;
    }
    return '';
  }

  @override
  Widget build(BuildContext context) {
    final t = transaction;
    final theme = Theme.of(context);
    final hint = _hint(t.error);

    return ListView(
      padding: const EdgeInsets.all(AppSizes.paddingLg),
      children: [
        if (hint.isNotEmpty)
          Container(
            margin: const EdgeInsets.only(bottom: AppSizes.gap16),
            padding: const EdgeInsets.all(AppSizes.paddingLg),
            decoration: BoxDecoration(
              color: theme.colorScheme.tertiaryContainer,
              borderRadius: BorderRadius.circular(AppSizes.radiusMd),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.lightbulb_outline,
                  color: theme.colorScheme.onTertiaryContainer,
                  size: AppSizes.iconLg,
                ),
                const SizedBox(width: AppSizes.gap12),
                Expanded(
                  child: Text(
                    hint,
                    style: TextStyle(
                      color: theme.colorScheme.onTertiaryContainer,
                      fontSize: AppSizes.textBase,
                      height: 1.5,
                    ),
                  ),
                ),
              ],
            ),
          ),
        SectionCard(
          title: AppStrings.tabError,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              KeyValueRow(label: AppStrings.labelType, value: t.error ?? '—'),
              if (t.stackTrace != null) ...[
                const KeyValueDivider(),
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSizes.paddingLg,
                    AppSizes.paddingSm,
                    AppSizes.paddingLg,
                    AppSizes.paddingSm,
                  ),
                  child: Text(
                    AppStrings.labelStackTrace,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.8,
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSizes.paddingLg,
                    0,
                    AppSizes.paddingLg,
                    AppSizes.paddingSm,
                  ),
                  child: SelectableText(
                    t.stackTrace!,
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: AppSizes.textSmPlus,
                      height: 1.6,
                      color: theme.colorScheme.error,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

// ── Media tab ─────────────────────────────────────────────────────────────────

class _MediaTab extends StatelessWidget {
  const _MediaTab({required this.transaction});
  final NetworkTransaction transaction;

  @override
  Widget build(BuildContext context) {
    final t = transaction;
    final ct = t.contentType?.toLowerCase() ?? '';
    final isImage = ct.startsWith('image/');
    final isVideo = ct.startsWith('video/');
    final previewBytes = (isImage || isVideo)
        ? _decodeMediaBytes(t.rawResponseBody)
        : null;
    final attachments = _multipartAttachments(t.rawRequestBody);
    final responseMedia = t.responseMedia;

    return ListView(
      padding: const EdgeInsets.all(AppSizes.paddingLg),
      children: [
        SectionCard(
          title: AppStrings.labelMediaInfo,
          child: Column(
            children: [
              KeyValueRow(
                label: AppStrings.labelContentType,
                value: t.contentType ?? '—',
              ),
              const KeyValueDivider(),
              KeyValueRow(
                label: AppStrings.labelSize,
                value: _sizeStr(t.responseBodySize),
              ),
              if (t.imageWidth != null && t.imageHeight != null) ...[
                const KeyValueDivider(),
                KeyValueRow(
                  label: AppStrings.labelDimensions,
                  value: '${t.imageWidth} × ${t.imageHeight} px',
                ),
              ],
            ],
          ),
        ),
        if (isImage || isVideo) ...[
          const SizedBox(height: AppSizes.gap12),
          SectionCard(
            title: AppStrings.labelPreview,
            child: Padding(
              padding: const EdgeInsets.all(AppSizes.paddingLg),
              child: isImage
                  ? _ImageMediaPreview(
                      url: t.uri,
                      bytes: previewBytes,
                      onTap: previewBytes == null
                          ? null
                          : () => _showFullImage(context, previewBytes),
                    )
                  : _VideoMediaPreview(
                      url: t.uri,
                      contentType: t.contentType ?? 'video/unknown',
                      size: _sizeStr(t.responseBodySize),
                    ),
            ),
          ),
        ],
        if (responseMedia.isNotEmpty) ...[
          const SizedBox(height: AppSizes.gap12),
          SectionCard(
            title: 'Response media',
            child: Column(
              children: [
                for (final media in responseMedia)
                  _AttachmentPreview(
                    attachment: {
                      'filename':
                          media.filename ?? media.name ?? 'Response media',
                      'contentType': media.contentType,
                      'size': media.size,
                      if (media.rawBody != null) 'base64': media.rawBody,
                    },
                  ),
              ],
            ),
          ),
        ],
        if (attachments.isNotEmpty) ...[
          const SizedBox(height: AppSizes.gap12),
          SectionCard(
            title: 'Request attachments',
            child: Column(
              children: [
                for (final attachment in attachments)
                  _AttachmentPreview(attachment: attachment),
              ],
            ),
          ),
        ],
      ],
    );
  }

  void _showFullImage(BuildContext context, List<int> bytes) {
    context.pushNamed(
      Routes.mediaPreview,
      arguments: bytes is Uint8List ? bytes : Uint8List.fromList(bytes),
    );
  }

  static String _sizeStr(int bytes) => bytes < 1024
      ? '$bytes B'
      : bytes < 1024 * 1024
      ? '${(bytes / 1024).toStringAsFixed(1)} KB'
      : '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}

List<Map<String, Object?>> _multipartAttachments(String? body) {
  if (body == null || !body.startsWith(BodyCapture.multipartPreviewPrefix)) {
    return const [];
  }
  try {
    final values =
        jsonDecode(body.substring(BodyCapture.multipartPreviewPrefix.length))
            as List<dynamic>;
    return values
        .whereType<Map>()
        .map((value) => value.cast<String, Object?>())
        .where((value) => value['kind'] == 'file')
        .toList();
  } on Object {
    return const [];
  }
}

class _AttachmentPreview extends StatelessWidget {
  const _AttachmentPreview({required this.attachment});
  final Map<String, Object?> attachment;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final name = attachment['filename'] as String? ?? 'Unnamed file';
    final type =
        attachment['contentType'] as String? ?? 'application/octet-stream';
    final size = attachment['size'] as int? ?? 0;
    final encoded = attachment['base64'] as String?;
    final bytes = encoded == null ? null : _decodeMediaBytes(encoded);
    final isImage = type.toLowerCase().startsWith('image/');
    final isVideo = type.toLowerCase().startsWith('video/');
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSizes.gap12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (isImage && bytes != null)
            GestureDetector(
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => Scaffold(
                    appBar: AppBar(title: Text(name)),
                    body: Center(
                      child: InteractiveViewer(
                        child: Image.memory(Uint8List.fromList(bytes)),
                      ),
                    ),
                  ),
                ),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(AppSizes.radius8),
                child: Image.memory(
                  Uint8List.fromList(bytes),
                  width: double.infinity,
                  height: 220,
                  fit: BoxFit.contain,
                  errorBuilder: (_, _, _) => const _MediaPlaceholder(),
                ),
              ),
            )
          else
            Container(
              width: double.infinity,
              constraints: const BoxConstraints(minHeight: 120),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(AppSizes.radius8),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    isVideo ? Icons.movie_outlined : Icons.attach_file,
                    size: AppSizes.iconXxl,
                    color: theme.colorScheme.primary,
                  ),
                  if (isVideo) Text('Video preview unavailable'),
                  if (isImage && bytes == null)
                    Text('Image preview unavailable'),
                  if (!isImage && !isVideo) Text('Preview unavailable'),
                ],
              ),
            ),
          const SizedBox(height: AppSizes.gap8),
          KeyValueRow(label: 'File name', value: name),
          const KeyValueDivider(),
          KeyValueRow(label: 'File type', value: type),
          const KeyValueDivider(),
          KeyValueRow(label: 'File size', value: _formatSize(size)),
        ],
      ),
    );
  }

  String _formatSize(int bytes) => bytes < 1024
      ? '$bytes B'
      : bytes < 1024 * 1024
      ? '${(bytes / 1024).toStringAsFixed(1)} KB'
      : '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}

List<int>? _decodeMediaBytes(String? body) {
  if (body == null || body.isEmpty) return null;
  try {
    final comma = body.startsWith('data:') ? body.indexOf(',') : -1;
    return base64Decode(comma >= 0 ? body.substring(comma + 1) : body);
  } on FormatException {
    return null;
  }
}

class _ImageMediaPreview extends StatelessWidget {
  const _ImageMediaPreview({
    required this.url,
    required this.bytes,
    required this.onTap,
  });
  final Uri url;
  final List<int>? bytes;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: bytes == null ? null : onTap,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppSizes.radius8),
        child: Image.network(
          url.toString(),
          fit: BoxFit.contain,
          errorBuilder: (context, error, stackTrace) => bytes == null
              ? const _MediaPlaceholder()
              : Image.memory(Uint8List.fromList(bytes!), fit: BoxFit.contain),
        ),
      ),
    );
  }
}

class _VideoMediaPreview extends StatelessWidget {
  const _VideoMediaPreview({
    required this.url,
    required this.contentType,
    required this.size,
  });

  final Uri url;
  final String contentType;
  final String size;

  @override
  Widget build(BuildContext context) {
    if (url.scheme != 'http' && url.scheme != 'https') {
      return Text('Video preview unavailable · $contentType · $size');
    }
    return _InlineVideoPlayer(url: url, size: size);
  }
}

class _InlineVideoPlayer extends StatefulWidget {
  const _InlineVideoPlayer({required this.url, required this.size});
  final Uri url;
  final String size;

  @override
  State<_InlineVideoPlayer> createState() => _InlineVideoPlayerState();
}

class _InlineVideoPlayerState extends State<_InlineVideoPlayer> {
  late final VideoPlayerController _controller;

  @override
  void initState() {
    super.initState();
    _controller = VideoPlayerController.networkUrl(widget.url);
    _controller
        .initialize()
        .then((_) {
          if (mounted) setState(() {});
        })
        .catchError((Object _) {
          if (mounted) setState(() {});
        });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_controller.value.isInitialized) {
      return Column(
        children: [
          const _MediaPlaceholder(),
          Text('Video size: ${widget.size}'),
        ],
      );
    }
    return Column(
      children: [
        AspectRatio(
          aspectRatio: _controller.value.aspectRatio,
          child: VideoPlayer(_controller),
        ),
        VideoProgressIndicator(_controller, allowScrubbing: true),
        Row(
          children: [
            IconButton(
              onPressed: () => setState(
                () => _controller.value.isPlaying
                    ? _controller.pause()
                    : _controller.play(),
              ),
              icon: Icon(
                _controller.value.isPlaying ? Icons.pause : Icons.play_arrow,
              ),
            ),
            Text('Video size: ${widget.size}'),
          ],
        ),
      ],
    );
  }
}

class _MediaPlaceholder extends StatelessWidget {
  const _MediaPlaceholder();
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      height: 200,
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(AppSizes.radius8),
      ),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.image_not_supported_outlined,
              size: AppSizes.iconXxl,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: AppSizes.gap8),
            Text(
              AppStrings.previewNotAvailable,
              style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}
