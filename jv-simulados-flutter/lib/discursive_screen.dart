
import 'package:flutter/material.dart';

import 'local_repository.dart';
import 'essay_tutor_ui.dart';
import 'essay_tutor.dart' show originalEssayPrompt;

class DiscursiveScreen extends StatefulWidget {
  const DiscursiveScreen({super.key, required this.repo});
  final LocalRepository repo;

  @override
  State<DiscursiveScreen> createState() => _DiscursiveScreenState();
}

class _DiscursiveScreenState extends State<DiscursiveScreen> {
  Color get secondaryText => Theme.of(context).brightness == Brightness.light
      ? const Color(0xff485d75)
      : const Color(0xffa7bbd3);
  final prompt = TextEditingController(
    text: originalEssayPrompt,
  );
  final answer = TextEditingController();
  final labels = const [
    'Domínio técnico',
    'Argumentação',
    'Organização',
    'Clareza',
  ];
  List<int> weights = [3, 2, 1, 1];
  List<int> scores = [0, 0, 0, 0];
  List<Map<String, Object?>> history = [];
  bool saving = false;
  final resultKey = GlobalKey();
  int? resultId;
  String resultPrompt = '', resultAnswer = '';
  String? message;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final draft = await tutorGet(widget.repo, 'tutor_draft_v1');
    if (draft is Map && mounted && answer.text.isEmpty) {
      prompt.text = draft['prompt'] as String? ?? prompt.text;
      answer.text = draft['response'] as String? ?? '';
    }
    final savedWeights = await widget.repo.essayWeights();
    final attempts = await widget.repo.essayAttempts();
    if (mounted) {
      setState(() {
        weights = savedWeights;
        history = attempts;
      });
    }
  }

  @override
  void dispose() {
    prompt.dispose();
    answer.dispose();
    super.dispose();
  }

  void saveDraft() {
    tutorPut(widget.repo, 'tutor_draft_v1', {
      'prompt': prompt.text,
      'response': answer.text,
    }).catchError((Object e) {
      if (mounted) setState(() => message = 'Falha ao salvar rascunho: $e');
    });
  }

  Future<void> _saveWeights() async {
    try {
      await widget.repo.saveEssayWeights(weights);
      if (mounted) setState(() => message = 'Pesos de treino salvos.');
    } catch (e) {
      if (mounted) setState(() => message = '$e');
    }
  }

  Future<void> _save() async {
    if (saving) return;
    setState(() => saving = true);
    try {
      final savedPrompt = prompt.text.trim(), savedAnswer = answer.text.trim();
      final id = await widget.repo.saveEssay(
        savedPrompt,
        savedAnswer,
        scores,
        weights,
        evaluated: false,
      );
      if (!mounted) return;
      setState(() {
        resultId = id;
        resultPrompt = savedPrompt;
        resultAnswer = savedAnswer;
        message = 'Resposta finalizada e salva neste aparelho.';
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final ctx = resultKey.currentContext;
        if (ctx != null) {
          Scrollable.ensureVisible(
            ctx,
            duration: const Duration(milliseconds: 250),
          );
        }
      });
      await tutorPut(widget.repo, 'tutor_draft_v1', {
        'prompt': prompt.text,
        'response': '',
      });
      answer.clear();
      scores = [0, 0, 0, 0];
      await _load();
    } catch (e) {
      if (mounted) setState(() => message = '$e');
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final valid = weights.any((v) => v > 0);
    final estimate = valid ? LocalRepository.essayEstimate(scores, weights) : 0;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          'Estudos discursivos',
          style: TextStyle(fontSize: 25, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        Text(
          'Use critérios do edital ou espelho autorizado quando disponíveis. A nota de treino é uma estimativa e não representa avaliação oficial.',
          style: TextStyle(color: secondaryText),
        ),
        const SizedBox(height: 16),
        const Text(
          'Treino discursivo · enunciado editável · avaliação local ou Gemini opcional',
        ),
        TutorGenerator(
          repo: widget.repo,
          onUse: (q) {
            if (q['format'] != 'discursiva') {
              setState(
                () => message = 'Este exercício pertence ao banco objetivo.',
              );
              return;
            }
            if (answer.text.trim().isNotEmpty) {
              setState(
                () => message =
                    'Salve sua resposta atual antes de trocar o enunciado.',
              );
              return;
            }
            setState(() {
              prompt.text = q['statement'] as String;
              message = 'Exercício gerado por IA selecionado.';
            });
            saveDraft();
          },
        ),
        if (message != null)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Text(message!),
            ),
          ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Caso prático',
                  style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 12),
                ValueListenableBuilder<TextEditingValue>(
                  valueListenable: prompt,
                  builder: (context, value, _) => Text(value.text, style: Theme.of(context).textTheme.bodyLarge),
                ),
                ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  title: const Text('Editar enunciado'),
                  children: [
                    TextField(controller: prompt, onChanged: (_) => saveDraft(),
                      minLines: 3, maxLines: 12,
                      decoration: const InputDecoration(labelText: 'Enunciado do caso',
                        alignLabelWithHint: true)),
                    const SizedBox(height: 12),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: answer,
                  onChanged: (_) => saveDraft(),
                  minLines: 5,
                  maxLines: 16,
                  decoration: const InputDecoration(labelText: 'Sua resposta',
                    alignLabelWithHint: true, floatingLabelBehavior: FloatingLabelBehavior.always,
                    hintText: 'Justifique suas decisões em parágrafos.'),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  title: const Text('Configurar pesos'),
                  subtitle: const Text('Pesos de treino de 0 a 5'),
                  children: [
                    for (var i = 0; i < 4; i++)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(labels[i]),
                          DropdownButtonFormField<int>(
                            initialValue: weights[i], isExpanded: true,
                            decoration: const InputDecoration(labelText: 'Peso'),
                            items: List.generate(6, (v) => DropdownMenuItem(value: v, child: Text('Peso $v'))),
                            onChanged: (v) => setState(() => weights[i] = v!),
                          ),
                        ]),
                      ),
                    TextButton.icon(onPressed: valid ? _saveWeights : null,
                      icon: const Icon(Icons.save_outlined), label: const Text('Salvar meus pesos')),
                  ],
                ),
                const Divider(),
                const Text('Autoavaliação · 0 a 5', style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                for (var i = 0; i < 4; i++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('${labels[i]} · ${scores[i]}/5'),
                      Slider(
                        value: scores[i].toDouble(), min: 0, max: 5, divisions: 5,
                        label: '${scores[i]}/5',
                        semanticFormatterCallback: (v) => '${v.round()} de 5',
                        onChanged: (v) => setState(() => scores[i] = v.round()),
                      ),
                      Row(mainAxisAlignment: MainAxisAlignment.spaceAround,
                        children: [for (var n = 0; n <= 5; n++) Text('$n')]),
                    ]),
                  ),
                Text(
                  'Estimativa: $estimate/100',
                  style: const TextStyle(
                    fontSize: 21,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: saving || !valid || resultId != null
                      ? null
                      : _save,
                  icon: const Icon(Icons.check),
                  label: const Text('Finalizar e ver resultado'),
                ),
              ],
            ),
          ),
        ),
        if (resultId != null)
          Card(
            key: resultKey,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Resultado do estudo',
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                  ),
                  Text(resultPrompt),
                  const Text('Sua resposta'),
                  Text(resultAnswer),
                  TutorCorrection(
                    key: ValueKey(resultId),
                    repo: widget.repo,
                    id: resultId!,
                    statement: resultPrompt,
                    response: resultAnswer,
                    autoStart: true,
                  ),
                  TextButton(
                    onPressed: () => setState(() => resultId = null),
                    child: const Text('Fechar resultado'),
                  ),
                ],
              ),
            ),
          ),
        const SizedBox(height: 18),
        Text(
          'Estudos salvos: ${history.length}',
          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
        ),
        for (final row in history)
          Card(
            child: ExpansionTile(
              title: Text(
                'Estudo finalizado · ${DateTime.parse(row['created_at'] as String).toLocal().day}/${DateTime.parse(row['created_at'] as String).toLocal().month}',
              ),
              subtitle: Text(
                row['prompt'] as String,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              children: [
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(row['response'] as String),
                      TutorCorrection(
                        repo: widget.repo,
                        id: row['id'] as int,
                        statement: row['prompt'] as String,
                        response: row['response'] as String,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Autoavaliação local disponível após preenchimento dos critérios.',
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
