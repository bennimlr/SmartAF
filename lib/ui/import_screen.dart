import 'package:material_ui/material_ui.dart';

import '../models/pack.dart';
import '../services/pack_store.dart';

/// Paste a pack that Claude wrote (see docs/lernpaket.md), check it, save it.
class ImportScreen extends StatefulWidget {
  const ImportScreen({super.key, required this.store});
  final PackStore store;

  @override
  State<ImportScreen> createState() => _ImportScreenState();
}

class _ImportScreenState extends State<ImportScreen> {
  final _text = TextEditingController();
  LearnPack? _preview;
  String? _error;

  void _check() {
    setState(() {
      try {
        _preview = PackStore.parse(_text.text);
        _error = null;
      } on PackFormatException catch (e) {
        _preview = null;
        _error = e.message;
      }
    });
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = _preview;
    final replaces = p != null && widget.store.packs.any((x) => x.id == p.id);
    return Scaffold(
      appBar: AppBar(title: const Text('Lernpaket hinzufügen')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'Bitte Claude um ein Lernpaket zu deinem Thema (die Vorlage steht in docs/lernpaket.md) '
            'und füge den Text hier ein.',
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _text,
            minLines: 8,
            maxLines: 16,
            style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
            decoration: const InputDecoration(
              border: OutlineInputBorder(),
              hintText: '{ "format": "smartaf-lernpaket", … }',
            ),
            onChanged: (_) => setState(() {
              _preview = null;
              _error = null;
            }),
          ),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton(onPressed: _check, child: const Text('Prüfen')),
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
          ],
          if (p != null) ...[
            const SizedBox(height: 16),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(p.title, style: theme.textTheme.titleLarge),
                    Text(
                      'Kategorie: ${p.category} · ${p.lessons.length} Lektionen · '
                      '${p.ordered ? 'der Reihe nach' : 'freie Reihenfolge'}',
                    ),
                    if (p.description.isNotEmpty) ...[const SizedBox(height: 8), Text(p.description)],
                    const SizedBox(height: 8),
                    Text(
                      'Quellen: ${{for (final l in p.lessons)
                        for (final s in l.sources) s.publisher}.join(', ')}',
                    ),
                    if (p.keywords.isNotEmpty) Text('News-Stichwörter: ${p.keywords.join(', ')}'),
                    if (replaces) ...[
                      const SizedBox(height: 8),
                      Text(
                        'Ersetzt das vorhandene Paket mit derselben Id. Dein Fortschritt bleibt erhalten.',
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.icon(
                onPressed: () async {
                  await widget.store.importPack(p);
                  if (context.mounted) Navigator.of(context).pop();
                },
                icon: const Icon(Icons.download_done),
                label: Text(replaces ? 'Paket ersetzen' : 'Paket hinzufügen'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
