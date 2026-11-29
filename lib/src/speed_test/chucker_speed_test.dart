import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:http/http.dart' as http;

/// Opens a standalone internet speed test screen.
///
/// Supply URLs for a download file and an upload endpoint that accepts POST
/// requests. The defaults use Cloudflare's public speed test service.
class ChuckerSpeedTest {
  ChuckerSpeedTest._();

  static Future<void> show(
    BuildContext context, {
    String downloadUrl = 'https://speed.cloudflare.com/__down?bytes=25000000',
    String uploadUrl = 'https://speed.cloudflare.com/__up',
    String latencyUrl = 'https://speed.cloudflare.com/__down?bytes=0',
  }) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Theme.of(context).colorScheme.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (_) => _SpeedTestPage(
      downloadUrl: downloadUrl,
      uploadUrl: uploadUrl,
      latencyUrl: latencyUrl,
    ),
  );
}

enum _TestPhase { idle, latency, download, upload, done, error }

class _SpeedTestPage extends StatefulWidget {
  const _SpeedTestPage({
    required this.downloadUrl,
    required this.uploadUrl,
    required this.latencyUrl,
  });

  final String downloadUrl;
  final String uploadUrl;
  final String latencyUrl;

  @override
  State<_SpeedTestPage> createState() => _SpeedTestPageState();
}

class _SpeedTestPageState extends State<_SpeedTestPage> {
  _TestPhase _phase = _TestPhase.idle;
  double? _ping;
  double? _download;
  double? _upload;
  double? _liveSpeed;
  final List<double> _speedSamples = [];
  DateTime? _startedAt;
  Duration? _elapsed;
  String? _error;
  http.Client? _client;

  @override
  void dispose() {
    _client?.close();
    super.dispose();
  }

  Future<void> _run() async {
    _client?.close();
    final client = http.Client();
    _client = client;
    setState(() {
      _phase = _TestPhase.latency;
      _ping = _download = _upload = null;
      _liveSpeed = null;
      _speedSamples.clear();
      _startedAt = DateTime.now();
      _elapsed = null;
      _error = null;
    });
    try {
      final ping = await _measurePing(client);
      if (!mounted) return;
      setState(() {
        _ping = ping;
        _phase = _TestPhase.download;
      });
      final download = await _measureDownload(client);
      if (!mounted) return;
      setState(() {
        _download = download;
        _liveSpeed = null;
        _phase = _TestPhase.upload;
      });
      final upload = await _measureUpload(client);
      if (!mounted) return;
      setState(() {
        _upload = upload;
        _phase = _TestPhase.done;
        _elapsed = DateTime.now().difference(_startedAt!);
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Speed test failed: $e';
        _phase = _TestPhase.error;
      });
    } finally {
      client.close();
      if (identical(_client, client)) _client = null;
    }
  }

  Future<double> _measurePing(http.Client client) async {
    final samples = <double>[];
    for (var i = 0; i < 3; i++) {
      final watch = Stopwatch()..start();
      final response = await client
          .get(Uri.parse(widget.latencyUrl))
          .timeout(const Duration(seconds: 15));
      watch.stop();
      if (response.statusCode < 200 || response.statusCode >= 400) {
        throw http.ClientException(
          'Latency endpoint returned ${response.statusCode}',
        );
      }
      samples.add(watch.elapsedMicroseconds / 1000);
    }
    samples.sort();
    return samples[samples.length ~/ 2];
  }

  Future<double> _measureDownload(http.Client client) async {
    final request = http.Request('GET', Uri.parse(widget.downloadUrl));
    final watch = Stopwatch()..start();
    final response = await client
        .send(request)
        .timeout(const Duration(seconds: 60));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw http.ClientException(
        'Download endpoint returned ${response.statusCode}',
      );
    }
    var bytes = 0;
    await for (final chunk in response.stream.timeout(
      const Duration(seconds: 30),
    )) {
      bytes += chunk.length;
      if (mounted && watch.elapsedMicroseconds > 0) {
        setState(() {
          _liveSpeed = _mbps(bytes, watch.elapsed);
          _addSpeedSample(_liveSpeed!);
        });
      }
    }
    watch.stop();
    return _mbps(bytes, watch.elapsed);
  }

  Future<double> _measureUpload(http.Client client) async {
    const size = 5 * 1024 * 1024;
    final payload = List<int>.generate(
      size,
      (i) => (i * 31 + 17) & 0xff,
      growable: false,
    );
    final request = http.StreamedRequest('POST', Uri.parse(widget.uploadUrl))
      ..contentLength = size
      ..headers['content-type'] = 'application/octet-stream';
    final watch = Stopwatch()..start();
    final responseFuture = client
        .send(request)
        .timeout(const Duration(seconds: 60));
    const chunkSize = 64 * 1024;
    var sent = 0;
    while (sent < payload.length) {
      final end = math.min(sent + chunkSize, payload.length);
      request.sink.add(payload.sublist(sent, end));
      sent = end;
      if (watch.elapsedMicroseconds > 0 && mounted) {
        setState(() {
          _liveSpeed = _mbps(sent, watch.elapsed);
          _addSpeedSample(_liveSpeed!);
        });
      }
      await Future<void>.delayed(Duration.zero);
    }
    await request.sink.close();
    final response = await responseFuture;
    await response.stream.drain<void>();
    watch.stop();
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw http.ClientException(
        'Upload endpoint returned ${response.statusCode}',
      );
    }
    return _mbps(size, watch.elapsed);
  }

  double _mbps(int bytes, Duration duration) =>
      bytes * 8 / math.max(duration.inMicroseconds, 1);

  void _addSpeedSample(double value) {
    _speedSamples.add(value);
    if (_speedSamples.length > 36) _speedSamples.removeAt(0);
  }

  String get _status => switch (_phase) {
    _TestPhase.idle => 'Ready to check your connection',
    _TestPhase.latency => 'Measuring latency…',
    _TestPhase.download => 'Measuring download…',
    _TestPhase.upload => 'Measuring upload…',
    _TestPhase.done => 'Test complete',
    _TestPhase.error => _error ?? 'Test failed',
  };

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    final running =
        _phase == _TestPhase.latency ||
        _phase == _TestPhase.download ||
        _phase == _TestPhase.upload;
    final current = switch (_phase) {
      _TestPhase.latency => _ping,
      _TestPhase.download => _liveSpeed ?? _download,
      _TestPhase.upload => _liveSpeed ?? _upload,
      _TestPhase.done => _download,
      _ => null,
    };
    final currentUnit = _phase == _TestPhase.latency ? 'ms' : 'Mbps';
    final phaseColor = _phase == _TestPhase.error
        ? colorScheme.error
        : const Color(0xFF14B8A6);
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * .88,
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Text(
                    'Connection lab',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: const Color(0xFF14B8A6).withValues(alpha: .12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.radar_rounded,
                      color: Color(0xFF0D9488),
                    ),
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Text(
                      'Network performance',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              _SpeedHero(
                phase: _phase,
                current: current,
                currentUnit: currentUnit,
                status: _status,
                color: phaseColor,
                running: running,
                samples: _speedSamples,
              ),
              const SizedBox(height: 14),
              _QualityCard(
                ping: _ping,
                download: _download,
                upload: _upload,
                phase: _phase,
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: _Metric(
                      label: 'PING',
                      value: _ping == null
                          ? '—'
                          : '${_ping!.toStringAsFixed(1)} ms',
                      icon: Icons.graphic_eq_rounded,
                      accent: const Color(0xFF3B82F6),
                    ),
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: _Metric(
                      label: 'DOWNLOAD',
                      value: _download == null
                          ? '—'
                          : '${_download!.toStringAsFixed(2)} Mbps',
                      icon: Icons.south_rounded,
                      accent: const Color(0xFF10B981),
                    ),
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: _Metric(
                      label: 'UPLOAD',
                      value: _upload == null
                          ? '—'
                          : '${_upload!.toStringAsFixed(2)} Mbps',
                      icon: Icons.north_rounded,
                      accent: const Color(0xFF8B5CF6),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 17),
              _PhaseTrack(phase: _phase),
              if (_phase == _TestPhase.done) ...[
                const SizedBox(height: 12),
                _ResultFooter(elapsed: _elapsed, timestamp: _startedAt),
              ],
              if (_phase == _TestPhase.error) ...[
                const SizedBox(height: 12),
                _ErrorCard(message: _error ?? 'An unexpected error occurred.'),
              ],
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                height: 52,
                child: FilledButton.icon(
                  onPressed: running ? null : _run,
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF0D9488),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(15),
                    ),
                  ),
                  icon: Icon(
                    _phase == _TestPhase.done || _phase == _TestPhase.error
                        ? Icons.replay_rounded
                        : Icons.bolt_rounded,
                  ),
                  label: Text(
                    running
                        ? 'Testing your connection…'
                        : _phase == _TestPhase.done ||
                              _phase == _TestPhase.error
                        ? 'Run test again'
                        : 'Start speed test',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SpeedHero extends StatelessWidget {
  const _SpeedHero({
    required this.phase,
    required this.current,
    required this.currentUnit,
    required this.status,
    required this.color,
    required this.running,
    required this.samples,
  });
  final _TestPhase phase;
  final double? current;
  final String currentUnit;
  final String status;
  final Color color;
  final bool running;
  final List<double> samples;

  @override
  Widget build(BuildContext context) {
    final speed = current;
    final valueText = speed == null ? '—' : speed.toStringAsFixed(2);
    final activePhase = switch (phase) {
      _TestPhase.latency => 'LATENCY',
      _TestPhase.download => 'DOWNLOAD',
      _TestPhase.upload => 'UPLOAD',
      _TestPhase.done => 'COMPLETE',
      _TestPhase.error => 'ISSUE DETECTED',
      _ => 'READY TO TEST',
    };
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 17),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF0F292F), Color(0xFF123F40), Color(0xFF145A52)],
        ),
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0D9488).withValues(alpha: .18),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  color: running
                      ? const Color(0xFF5EEAD4)
                      : const Color(0xFF34D399),
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF5EEAD4).withValues(alpha: .8),
                      blurRadius: 8,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 7),
              Text(
                activePhase,
                style: const TextStyle(
                  color: Color(0xFF99F6E4),
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.5,
                ),
              ),
              const Spacer(),
              const Icon(
                Icons.wifi_tethering_rounded,
                color: Color(0xFF5EEAD4),
                size: 17,
              ),
              const SizedBox(width: 5),
              const Text(
                'LIVE',
                style: TextStyle(
                  color: Color(0xFFCCFBF1),
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            height: 178,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Positioned.fill(
                  child: CustomPaint(
                    painter: _SpeedGraphPainter(
                      samples: samples,
                      color: const Color(0xFF5EEAD4),
                    ),
                  ),
                ),
                Container(
                  width: 132,
                  height: 132,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.white.withValues(alpha: .045),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: .08),
                    ),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        valueText,
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: valueText.length > 6 ? 31 : 38,
                          height: 1,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -1.5,
                        ),
                        maxLines: 1,
                        softWrap: false,
                      ),
                      const SizedBox(height: 5),
                      Text(
                        phase == _TestPhase.done
                            ? 'DOWNLOAD • Mbps'
                            : currentUnit,
                        style: const TextStyle(
                          color: Color(0xFF99F6E4),
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          letterSpacing: .5,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Text(
            status,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: phase == _TestPhase.error
                  ? const Color(0xFFFECACA)
                  : const Color(0xFFD1FAE5),
              fontSize: 13,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

class _PhaseTrack extends StatelessWidget {
  const _PhaseTrack({required this.phase});
  final _TestPhase phase;

  @override
  Widget build(BuildContext context) {
    final active = switch (phase) {
      _TestPhase.latency => 0,
      _TestPhase.download => 1,
      _TestPhase.upload || _TestPhase.done => 2,
      _ => -1,
    };
    const labels = ['Ping', 'Download', 'Upload'];
    const icons = [
      Icons.graphic_eq_rounded,
      Icons.south_rounded,
      Icons.north_rounded,
    ];
    return Row(
      children: [
        for (var i = 0; i < labels.length; i++) ...[
          Expanded(
            child: Row(
              children: [
                Container(
                  width: 27,
                  height: 27,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: i <= active
                        ? const Color(0xFFCCFBF1)
                        : Theme.of(context).colorScheme.surfaceContainerHighest,
                  ),
                  child: Icon(
                    icons[i],
                    size: 14,
                    color: i <= active
                        ? const Color(0xFF0D9488)
                        : Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    labels[i],
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: i <= active
                          ? const Color(0xFF0D9488)
                          : Theme.of(context).colorScheme.onSurfaceVariant,
                      fontWeight: i <= active
                          ? FontWeight.w700
                          : FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (i < labels.length - 1)
            Container(
              width: 15,
              height: 1,
              color: Theme.of(context).colorScheme.outlineVariant,
            ),
        ],
      ],
    );
  }
}

class _SpeedGraphPainter extends CustomPainter {
  const _SpeedGraphPainter({required this.samples, required this.color});
  final List<double> samples;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final gridPaint = Paint()
      ..color = Colors.white.withValues(alpha: .09)
      ..strokeWidth = 1;
    for (var i = 1; i < 4; i++) {
      final y = size.height * i / 4;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }
    if (samples.length < 2) return;
    final maxValue = math.max(samples.reduce(math.max), 1.0);
    final path = Path();
    for (var i = 0; i < samples.length; i++) {
      final point = Offset(
        size.width * i / (samples.length - 1),
        size.height - 12 - (samples[i] / maxValue) * (size.height - 24),
      );
      if (i == 0) {
        path.moveTo(point.dx, point.dy);
      } else {
        path.lineTo(point.dx, point.dy);
      }
    }
    final fill = Path.from(path)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(
      fill,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [color.withValues(alpha: .22), color.withValues(alpha: 0)],
        ).createShader(Offset.zero & size),
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..strokeWidth = 2.5
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(covariant _SpeedGraphPainter oldDelegate) =>
      oldDelegate.samples != samples || oldDelegate.color != color;
}

class _QualityCard extends StatelessWidget {
  const _QualityCard({
    required this.ping,
    required this.download,
    required this.upload,
    required this.phase,
  });
  final double? ping;
  final double? download;
  final double? upload;
  final _TestPhase phase;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final score = _qualityScore(ping, download, upload);
    final title = score == null
        ? 'Connection quality'
        : score >= 85
        ? 'Excellent connection'
        : score >= 65
        ? 'Good connection'
        : score >= 40
        ? 'Fair connection'
        : 'Needs improvement';
    final accent = score == null
        ? colorScheme.primary
        : score >= 65
        ? const Color(0xFF0D9488)
        : const Color(0xFFF59E0B);
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: colorScheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.insights_rounded, size: 19, color: accent),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (score != null)
                Text(
                  '$score/100',
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: accent,
                    fontWeight: FontWeight.w700,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: score == null ? 0 : score / 100,
              minHeight: 7,
              backgroundColor: colorScheme.surfaceContainerHighest,
              color: accent,
            ),
          ),
          const SizedBox(height: 11),
          Text(
            _qualityDescription(ping, download, upload, phase),
            style: theme.textTheme.bodySmall?.copyWith(
              color: colorScheme.onSurfaceVariant,
              height: 1.35,
            ),
          ),
        ],
      ),
    );
  }

  static int? _qualityScore(double? ping, double? download, double? upload) {
    if (ping == null && download == null && upload == null) return null;
    final latency = ping == null ? null : (100 - ping * 1.2).clamp(0, 100);
    final down = download == null ? null : (download / 1.5).clamp(0, 100);
    final up = upload == null ? null : (upload / .6).clamp(0, 100);
    final values = [latency, down, up].whereType<num>().toList();
    return (values.reduce((a, b) => a + b) / values.length).round();
  }

  static String _qualityDescription(
    double? ping,
    double? download,
    double? upload,
    _TestPhase phase,
  ) {
    if (ping == null && download == null && upload == null)
      return 'Run a test to see how your connection handles calls, streaming, and uploads.';
    if (phase != _TestPhase.done)
      return 'Quality updates as the test measures latency and transfer speed.';
    final pingText = ping! < 40
        ? 'responsive latency'
        : ping < 100
        ? 'moderate latency'
        : 'high latency';
    final downloadText = download! >= 25
        ? 'fast downloads'
        : download >= 5
        ? 'everyday downloads'
        : 'slower downloads';
    final uploadText = upload! >= 10
        ? 'strong uploads'
        : upload >= 2
        ? 'steady uploads'
        : 'limited upload capacity';
    return 'Your results show $pingText, $downloadText, and $uploadText.';
  }
}

class _ResultFooter extends StatelessWidget {
  const _ResultFooter({required this.elapsed, required this.timestamp});
  final Duration? elapsed;
  final DateTime? timestamp;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final time = timestamp;
    final elapsedMs = elapsed?.inMilliseconds;
    return Row(
      children: [
        Icon(
          Icons.check_circle_rounded,
          size: 16,
          color: const Color(0xFF0D9488),
        ),
        const SizedBox(width: 7),
        Expanded(
          child: Text(
            time == null
                ? 'Results saved for this session'
                : 'Completed ${time.toLocal().toString().substring(11, 16)}',
            style: theme.textTheme.labelMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        if (elapsedMs != null)
          Text(
            '${(elapsedMs / 1000).toStringAsFixed(1)} sec',
            style: theme.textTheme.labelMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
      ],
    );
  }
}

class _ErrorCard extends StatelessWidget {
  const _ErrorCard({required this.message});
  final String message;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: colors.errorContainer.withValues(alpha: .55),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.warning_amber_rounded, size: 18, color: colors.error),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              message,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: colors.onErrorContainer),
            ),
          ),
        ],
      ),
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric({
    required this.label,
    required this.value,
    required this.icon,
    required this.accent,
  });
  final String label;
  final String value;
  final IconData icon;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      constraints: const BoxConstraints(minHeight: 84),
      padding: const EdgeInsets.fromLTRB(9, 10, 8, 9),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 15, color: accent),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontSize: 9,
                    letterSpacing: .7,
                    color: theme.colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              maxLines: 1,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
                letterSpacing: -.2,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
