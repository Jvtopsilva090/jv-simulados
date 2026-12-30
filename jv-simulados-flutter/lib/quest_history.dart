import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'quest_api.dart';
import 'lesson_query.dart';
import 'gemini_review.dart';
import 'quest_draft.dart';
import 'models.dart';

/// Protected corrections are opened only after checking the current subscription.
class QuestHistoryScreen extends StatefulWidget {
  const QuestHistoryScreen({
    super.key,
    this.store,
    this.client,
    this.initialErrorsOnly = false,
    this.session,
  });
  final bool initialErrorsOnly;
  final OnlineSessionSummary? session;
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
  String failure = '';
  final Set<String> errorsOnly = {};
  final Set<String> expandedFilters = {};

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
      var saved = await store.history();
      final session = widget.session;
      if (session != null) {
        final matches = saved.where((row) {
          final started = DateTime.tryParse(row['started'] as String? ?? '');
          final questions = row['questions'] as List? ?? [];
          final answers = row['answers'] as Map? ?? {};
          if (started == null ||
              questions.length != session.total ||
              (row['seconds'] as int? ?? -1) != session.usedSeconds) {
            return false;
          }
          final correct = questions
              .where((q) => answers[q['id']] == q['answer'])
              .length;
          return correct == session.correct &&
              (started
                      .add(Duration(seconds: session.usedSeconds))
                      .difference(session.finishedAt)
                      .inSeconds
                      .abs() <=
                  1);
        }).toList();
        saved = matches.length == 1 ? matches : [];
      }
      // Only the provider may authorize displaying protected question snapshots.
      if (saved.isNotEmpty) await api.quota();
      if (mounted) setState(() => rows = saved);
    } catch (e) {
      if (mounted) {
        setState(() {
          failed = true;
          failure = e is StateError
              ? e.message
              : 'Verifique a conexão e a chave em Integrações.';
        });
      }
    }
  }

  @override
  void dispose() {
    api.close();
    super.dispose();
  }

  Future<void> _video(QuestQuestion q) async {
    final uri = Uri.https('www.youtube.com', '/results', {
      'search_query': lessonQuery(q.subject, q.topic, q.statement),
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
                Text(failure),
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Voltar às configurações anteriores'),
                ),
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
        ? const Center(
            child: Text(
              'Esta sessão possui apenas o resumo ou seus detalhes protegidos não estão mais disponíveis.',
            ),
          )
        : ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (widget.initialErrorsOnly)
                const Padding(padding: EdgeInsets.only(bottom: 12),
                  child: Text('Abra uma sessão para rever erros e marcações. A revisão pode ser feita antes do prazo.')),
              if (widget.session != null && rows!.isNotEmpty)
                GeminiBatchReview(
                  questions: [
                    for (final row in rows!)
                      for (final raw in row['questions'] as List)
                        (
                          QuestQuestion.fromSnapshot(
                            Map<String, dynamic>.from(raw as Map),
                          ),
                          (row['answers'] as Map)[raw['id']] as int?,
                        ),
                  ],
                ),
              ...rows!.map(_session),
            ],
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
    final key = row['started'] as String;
    final filtered =
        errorsOnly.contains(key) ||
        (widget.initialErrorsOnly && !expandedFilters.contains(key));
    final review = filtered
        ? questions
              .where((q) => (answers.containsKey(q.id) && answers[q.id] != q.answer) || marked.contains(q.id))
              .toList()
        : questions;
    final date = DateTime.parse(row['started'] as String).toLocal();
    return Card(
      child: ExpansionTile(
        title: Text('Sessão ${date.day}/${date.month}/${date.year}'),
        subtitle: Text(
          '${questions.where((q) => answers[q.id] == q.answer).length}/${questions.length} acertos',
        ),
        children: [
          SwitchListTile(
            title: const Text('Mostrar apenas erros e marcadas'),
            value: filtered,
            onChanged: (value) => setState(() {
              expandedFilters.add(key);
              if (value) {
                errorsOnly.add(key);
              } else {
                errorsOnly.remove(key);
              }
            }),
          ),
          if (review.isEmpty)
            const Padding(
              padding: EdgeInsets.all(12),
              child: Text('Nenhum erro ou marcação nesta sessão.'),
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
                  Text(
                    studyExplanation(
                      q.options,
                      q.answer,
                      answers[q.id],
                      q.statement,
                      q.explanation,
                    ),
                  ),
                  GeminiReviewButton(question: q, selected: answers[q.id]),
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
