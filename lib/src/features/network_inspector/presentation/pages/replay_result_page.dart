import 'package:material_ui/material_ui.dart';

import '../../infrastructure/request_replay.dart';
import '../widgets/section_card.dart';

class ReplayResultPage extends StatelessWidget {
  const ReplayResultPage({required this.result, super.key});
  final ReplayResult result;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Replay response')),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        SectionCard(
          title: 'Response',
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${result.method} ${result.uri}',
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 8),
                Text(
                  '${result.statusCode} ${result.reasonPhrase ?? ''} · ${result.duration.inMilliseconds} ms',
                ),
                const SizedBox(height: 12),
                SelectableText(
                  result.body,
                  style: const TextStyle(fontFamily: 'monospace'),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        SectionCard(
          title: 'Response headers',
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final entry in result.headers.entries)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: SelectableText('${entry.key}: ${entry.value}'),
                  ),
              ],
            ),
          ),
        ),
      ],
    ),
  );
}
