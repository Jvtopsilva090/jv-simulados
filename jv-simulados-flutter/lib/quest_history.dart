import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'quest_api.dart';
import 'quest_draft.dart';

/// Protected corrections are opened only after checking the current subscription.
class QuestHistoryScreen extends StatefulWidget {
  const QuestHistoryScreen({super.key, this.store, this.client});
  final QuestDraftStore? store;
  final QuestApiClient? client;

  @override
  State<QuestHistoryScreen> createState() => _QuestHistoryScreenState();
}

class _QuestHistoryScreenState extends State<QuestHistoryScreen> {
  late final api = widget.client ?? QuestApiClient();
  late final store = widget.store ?? QuestDraftStore.instance;
  List<Map<String, dynamic>>? rows;
  bool failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      failed = false;
      rows = null;
    });
    try {
      await api.quota();
      final saved = await store.history();
      if (mounted) setState(() => rows = saved);
    } catch (_) {
      if (mounted) setState(() => failed = true);
    }
  }

  @override
  void dispose() {
    api.close();
    super.dispose();
  }

  Future<void> _video(QuestQuestion q) async {
    final uri = Uri.https('www.youtube.com', '/results', {
      'search_query': '${q.subject} ${q.topic} aula concurso',
    });
    try {
      if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
        throw StateError('Não foi possível abrir o YouTube.');
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Não foi possível abrir o YouTube.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Correções Quest API')),
    body: failed
        ? Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Verifique a conexão e a assinatura Quest API.'),
                TextButton(
                  onPressed: _load,
                  child: const Text('Tentar novamente'),
                ),
              ],
            ),
          )
        : rows == null
        ? const Center(child: CircularProgressIndicator())
        : rows!.isEmpty
        ? const Center(child: Text('Nenhuma correção online disponível.'))
        : ListView(
            padding: const EdgeInsets.all(16),
            children: rows!.map(_session).toList(),
          ),
  );

  Widget _session(Map<String, dynamic> row) {
    final questions = (row['questions'] as List)
        .map(
          (q) =>
              QuestQuestion.fromSnapshot(Map<String, dynamic>.from(q as Map)),
        )
        .toList();
    final answers = Map<String, int>.from(row['answers'] as Map);
    final marked = Set<String>.from(row['marked'] as List? ?? const []);
    final errors = questions.where((q) => answers[q.id] != q.answer).toList();
    final review = questions
        .where((q) => answers[q.id] != q.answer || marked.contains(q.id))
        .toList();
    final date = DateTime.parse(row['started'] as String).toLocal();
    return Card(
      child: ExpansionTile(
        title: Text('Sessão ${date.day}/${date.month}/${date.year}'),
        subtitle: Text(
          '${questions.length - errors.length}/${questions.length} acertos',
        ),
        children: [
          if (review.isEmpty)
            const Padding(
              padding: EdgeInsets.all(12),
              child: Text('Nenhum erro ou questão em branco.'),
            ),
          ...review.map(
            (q) => Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    q.statement,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  Text(
                    'Sua resposta: ${answers[q.id] == null ? 'Em branco' : q.options[answers[q.id]!]}',
                  ),
                  Text('Gabarito: ${q.options[q.answer]}'),
                  if (marked.contains(q.id)) const Text('Marcada para revisão'),
                  if (q.explanation.isNotEmpty)
                    Text('Explicação: ${q.explanation}'),
                  if (q.attribution.isNotEmpty) Text('Fonte: ${q.attribution}'),
                  TextButton(
                    onPressed: () => _video(q),
                    child: const Text('Buscar aulas no YouTube'),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
