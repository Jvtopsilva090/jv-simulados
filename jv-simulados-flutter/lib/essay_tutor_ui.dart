import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:sqflite/sqflite.dart';
import 'essay_tutor.dart';
import 'local_repository.dart';
import 'integrations_screen.dart';

Future<String?> tutorConsent(BuildContext context) async {
  final saved = await readGeminiKey();
  if (!context.mounted) return null;
  if (saved != null && saved.isNotEmpty) {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Autorizar envio ao Gemini'),
        content: const Text(
          'Envie somente conteúdo autorizado. O nível gratuito pode usar o conteúdo para melhorar produtos.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Enviar'),
          ),
        ],
      ),
    );
    return ok == true ? saved : null;
  }
  final controller = TextEditingController();
  final key = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Tutor Gemini'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Envie somente conteúdo autorizado. O nível gratuito pode usar o conteúdo para melhorar produtos Google. A chave não será salva.',
            ),
            TextField(
              controller: controller,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'Sua chave Gemini'),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Cancelar'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(ctx, controller.text.trim()),
          child: const Text('Autorizar envio'),
        ),
      ],
    ),
  );
  controller.dispose();
  return key;
}

Future<void> tutorPut(LocalRepository repo, String key, Object data) async {
  await repo.db.insert('essay_settings', {
    'key': key,
    'value': jsonEncode(data),
  }, conflictAlgorithm: ConflictAlgorithm.replace);
}

Future<dynamic> tutorGet(LocalRepository repo, String key) async {
  final rows = await repo.db.query(
    'essay_settings',
    where: 'key=?',
    whereArgs: [key],
  );
  return rows.isEmpty ? null : jsonDecode(rows.first['value'] as String);
}

class TutorGenerator extends StatefulWidget {
  const TutorGenerator({super.key, required this.repo, this.onUse});
  final LocalRepository repo;
  final ValueChanged<Map<String, dynamic>>? onUse;
  @override
  State<TutorGenerator> createState() => _TutorGeneratorState();
}

class _TutorGeneratorState extends State<TutorGenerator> {
  final subject = TextEditingController(),
      topic = TextEditingController(),
      excerpt = TextEditingController();
  String style = 'caso', format = 'discursiva', message = '';
  int count = 3, level = 2;
  bool busy = false;
  List<Map<String, dynamic>> items = [], bank = [];
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final saved = await tutorGet(widget.repo, 'tutor_bank_v1');
    if (mounted) {
      setState(
        () => bank = saved == null
            ? []
            : List<Map<String, dynamic>>.from(
                (saved as List).map((e) => Map<String, dynamic>.from(e as Map)),
              ),
      );
    }
  }

  @override
  void dispose() {
    subject.dispose();
    topic.dispose();
    excerpt.dispose();
    super.dispose();
  }

  Future<void> generate() async {
    final spec = TutorSpec(
      subject.text.trim(),
      topic.text.trim(),
      excerpt.text.trim(),
      style,
      format,
      count,
      level,
    );
    try {
      spec.validate();
    } catch (e) {
      setState(() => message = '$e');
      return;
    }
    final key = await tutorConsent(context);
    if (!mounted || key == null || key.isEmpty) return;
    setState(() {
      busy = true;
      message = 'Gerando…';
      items = [];
    });
    final client = http.Client();
    try {
      final result = reviewTutorItems(
        spec,
        await tutorRequest(client, key, spec.prompt()),
      );
      if (mounted) {
        setState(() {
          items = result.items;
          message =
              'Solicitadas: ${result.requested} · Válidas: ${result.items.length} · ${result.rejected.join(' | ')} Revise antes de salvar.';
        });
      }
    } catch (e) {
      if (mounted) setState(() => message = '$e');
    } finally {
      client.close();
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> save(Map<String, dynamic> q) async {
    if (bank.any(
      (b) =>
          tutorFingerprint(b['statement'] as String) ==
          tutorFingerprint(q['statement'] as String),
    )) {
      setState(() => message = 'Questão duplicada.');
      return;
    }
    final next = [...bank, q];
    await tutorPut(widget.repo, 'tutor_bank_v1', next);
    if (mounted) {
      setState(() {
        bank = next;
        items.remove(q);
        message = 'Questão IA salva.';
      });
    }
  }

  Widget field(TextEditingController c, String label) => TextField(
    controller: c,
    onChanged: (_) => setState(() {}),
    decoration: InputDecoration(labelText: label),
  );
  Widget choice(
    String label,
    String value,
    List<String> values,
    ValueChanged<String?> change,
  ) => DropdownButtonFormField<String>(
    initialValue: value,
    decoration: InputDecoration(labelText: label),
    items: values
        .map((v) => DropdownMenuItem(value: v, child: Text(v)))
        .toList(),
    onChanged: change,
  );
  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Gerar exercícios com IA',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
          ),
          field(subject, 'Disciplina'),
          field(topic, 'Assunto ou subassunto'),
          field(excerpt, 'Trecho autorizado do edital (opcional)'),
          choice('Estilo', style, [
            'conceitual',
            'pratica',
            'caso',
          ], (v) => setState(() => style = v!)),
          choice('Formato', format, [
            'discursiva',
            'multipla',
            'certo_errado',
          ], (v) => setState(() => format = v!)),
          DropdownButtonFormField<int>(
            initialValue: count,
            decoration: const InputDecoration(labelText: 'Quantidade'),
            items: List.generate(
              10,
              (i) => DropdownMenuItem(value: i + 1, child: Text('${i + 1}')),
            ),
            onChanged: (v) => setState(() => count = v!),
          ),
          DropdownButtonFormField<int>(
            initialValue: level,
            decoration: const InputDecoration(labelText: 'Nível'),
            items: List.generate(
              5,
              (i) => DropdownMenuItem(
                value: i + 1,
                child: Text(
                  '${i + 1} · ${['Básico', 'Intermediário', 'Avançado', 'Complexo', 'Especialista'][i]}',
                ),
              ),
            ),
            onChanged: (v) => setState(() => level = v!),
          ),
          Text(
            'Seleção · ${subject.text.isEmpty ? 'Disciplina obrigatória' : subject.text} · ${topic.text.isEmpty ? 'Assunto livre' : topic.text} · $format · nível $level · $count questões',
          ),
          const Text(
            'A geração usa Gemini e requer chave e conexão. O treino salvo funciona offline.',
          ),
          if (busy) const LinearProgressIndicator(),
          FilledButton(
            onPressed: busy ? null : generate,
            child: const Text('Gerar com Gemini'),
          ),
          Text(message),
          for (final q in [...items])
            Card(
              child: Column(
                children: [
                  Text('Gerada por IA · ${q['statement']}'),
                  Text(
                    '${q['options']} · Gabarito de treino: ${q['answerIndex']} · ${q['criteria']}',
                  ),
                  TextButton(
                    onPressed: () => save(q),
                    child: const Text('Revisei · salvar'),
                  ),
                  TextButton(
                    onPressed: () => setState(() => items.remove(q)),
                    child: const Text('Descartar'),
                  ),
                ],
              ),
            ),
          const Text('Banco de treino IA'),
          for (final q in bank)
            ExpansionTile(
              title: Text('${q['subject']} · ${q['topic']} · IA'),
              children: [
                Text('${q['statement']}'),
                Text('${q['options']} · ${q['criteria']}'),
                if (q['format'] != 'discursiva') ...[
                  for (int i = 0; i < (q['options'] as List).length; i++)
                    TextButton(
                      onPressed: () => setState(
                        () => message = i == q['answerIndex']
                            ? 'Acerto · gabarito de treino IA'
                            : 'Erro · gabarito de treino: ${q['answerIndex']}',
                      ),
                      child: Text(
                        '${String.fromCharCode(65 + i)} · ${q['options'][i]}',
                      ),
                    ),
                ],
                if (widget.onUse != null)
                  TextButton(
                    onPressed: () => widget.onUse!(q),
                    child: const Text('Usar no treino'),
                  ),
              ],
            ),
        ],
      ),
    ),
  );
}

class TutorCorrection extends StatefulWidget {
  const TutorCorrection({
    super.key,
    required this.repo,
    required this.id,
    required this.statement,
    required this.response,
  });
  final LocalRepository repo;
  final int id;
  final String statement, response;
  @override
  State<TutorCorrection> createState() => _TutorCorrectionState();
}

class _TutorCorrectionState extends State<TutorCorrection> {
  final criteria = TextEditingController(
    text:
        '[{"name":"Domínio técnico","points":40},{"name":"Aplicação e argumentação","points":40},{"name":"Clareza e estrutura","points":20}]',
  );
  final mirror = TextEditingController();
  dynamic feedback;
  String message = '';
  bool busy = false;
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final f = await tutorGet(widget.repo, 'tutor_feedback_${widget.id}');
    final bank = await tutorGet(widget.repo, 'tutor_bank_v1');
    List<dynamic>? generatedCriteria;
    if (f == null && bank is List) {
      for (final q in bank) {
        if (q is Map &&
            q['format'] == 'discursiva' &&
            q['statement'] == widget.statement &&
            q['criteria'] is List) {
          generatedCriteria = q['criteria'] as List;
          break;
        }
      }
    }

    if (mounted) {
      setState(() {
        feedback = f;
        if (generatedCriteria != null) {
          criteria.text = jsonEncode(generatedCriteria);
        }
        if (f is Map && f['criteria'] != null) {
          criteria.text = jsonEncode(f['criteria']);
        }
        if (f is Map && f['mirror'] is String) {
          mirror.text = f['mirror'] as String;
        }
      });
    }
  }

  @override
  void dispose() {
    criteria.dispose();
    mirror.dispose();
    super.dispose();
  }

  Future<void> correct() async {
    late List<dynamic> rubric;
    late String prompt;
    try {
      rubric = jsonDecode(criteria.text) as List;
      prompt = correctionPrompt(
        widget.statement,
        widget.response,
        rubric,
        mirror.text,
      );
    } catch (e) {
      setState(() => message = '$e');
      return;
    }
    final key = await tutorConsent(context);
    if (!mounted || key == null || key.isEmpty) return;
    setState(() {
      busy = true;
      message = 'Corrigindo…';
    });
    final client = http.Client();
    try {
      final result = await tutorRequest(client, key, prompt);
      final total = validateTutorFeedback(rubric, result);
      final saved = {
        'estimated': total,
        'feedback': result,
        'criteria': rubric,
        'mirror': mirror.text,
      };
      await tutorPut(widget.repo, 'tutor_feedback_${widget.id}', saved);
      if (mounted) {
        setState(() {
          feedback = saved;
          message = 'Correção salva.';
        });
      }
    } catch (e) {
      if (mounted) setState(() => message = '$e');
    } finally {
      client.close();
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Correção didática por IA · nota estimada'),
          TextField(
            controller: criteria,
            maxLines: 3,
            decoration: const InputDecoration(
              labelText: 'Critérios de treino JSON (somam 100)',
            ),
          ),
          TextField(
            controller: mirror,
            maxLines: 3,
            maxLength: 6000,
            decoration: const InputDecoration(
              labelText: 'Espelho autorizado (opcional)',
            ),
          ),
          FilledButton(
            onPressed: busy ? null : correct,
            child: const Text('Corrigir com Gemini'),
          ),
          Text(message),
          if (feedback != null) ...[
            Text('Estimativa IA: ${feedback['estimated']}/100'),
            for (final k in [
              'scores',
              'correct',
              'omissions',
              'errors',
              'concepts',
              'structure',
              'model',
              'rewrite',
            ])
              Text('$k: ${feedback['feedback'][k]}'),
          ],
        ],
      ),
    ),
  );
}
