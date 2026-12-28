import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:sqflite/sqflite.dart';
import 'essay_tutor.dart';
import 'local_repository.dart';
import 'integrations_screen.dart';
import 'dart:async';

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
      if (mounted) {
        setState(
          () => message = 'Não foi possível avaliar. Resposta preservada. $e',
        );
      }
    } finally {
      client.close();
      if (mounted) setState(() => busy = false);
    }
  }

  Future<bool> save(Map<String, dynamic> q) async {
    if (bank.any(
      (b) =>
          tutorFingerprint(b['statement'] as String) ==
          tutorFingerprint(q['statement'] as String),
    )) {
      setState(() => message = 'Questão duplicada.');
      return false;
    }
    try {
      final next = [...bank, q];
      await tutorPut(widget.repo, 'tutor_bank_v1', next);
      if (!mounted) return false;
      setState(() {
        bank = next;
        items.remove(q);
        message = 'Exercício salvo no banco local.';
      });
      return true;
    } catch (_) {
      if (mounted) {
        setState(() => message = 'Falha ao salvar. Tente novamente.');
      }
      return false;
    }
  }

  Widget rubric(Map<String, dynamic> q) {
    final criteria = (q['criteria'] as List? ?? []);
    final total = criteria.fold<int>(0, (sum, c) => sum + (c['points'] as int));
    return ExpansionTile(
      title: Text('Critérios de treino · $total pontos'),
      children: [
        for (final c in criteria)
          ListTile(
            title: Text('${c['name']}'),
            trailing: Text('${c['points']} pts'),
          ),
      ],
    );
  }

  Widget review(Map<String, dynamic> q) => q['format'] == 'discursiva'
      ? rubric(q)
      : ExpansionTile(
          title: const Text('Alternativas e gabarito de treino'),
          children: [
            for (int i = 0; i < (q['options'] as List).length; i++)
              ListTile(
                title: Text(
                  '${String.fromCharCode(65 + i)} · ${q['options'][i]}',
                ),
                subtitle: i == q['answerIndex'] ? const Text('Correta') : null,
              ),
          ],
        );
  Future<void> practice(Map<String, dynamic> q) async {
    if (q['format'] == 'discursiva' && widget.onUse != null) {
      widget.onUse!(q);
      return;
    }
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => TutorPracticeDialog(question: q),
    );
  }

  Widget field(TextEditingController c, String label) => Padding(
    padding: const EdgeInsets.only(top: 16),
    child: TextField(controller: c, onChanged: (_) => setState(() {}),
      maxLines: c == excerpt ? 3 : 1,
      decoration: InputDecoration(labelText: label, alignLabelWithHint: c == excerpt)),
  );
  Widget choice(
    String label,
    String value,
    List<String> values,
    ValueChanged<String?> change,
  ) => Padding(
    padding: const EdgeInsets.only(top: 16),
    child: DropdownButtonFormField<String>(
      initialValue: value, isExpanded: true,
      decoration: InputDecoration(labelText: label),
      items: values.map((v) => DropdownMenuItem(value: v,
        child: Text(const {'conceitual':'Conceitual','pratica':'Aplicação prática',
          'caso':'Estudo de caso','discursiva':'Discursiva','multipla':'Múltipla escolha',
          'certo_errado':'Certo ou errado'}[v] ?? v, overflow: TextOverflow.ellipsis))).toList(),
      onChanged: change,
    ),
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
          const SizedBox(height: 16),
          DropdownButtonFormField<int>(
            isExpanded: true,
            initialValue: count,
            decoration: const InputDecoration(labelText: 'Quantidade'),
            items: List.generate(
              10,
              (i) => DropdownMenuItem(value: i + 1, child: Text('${i + 1}')),
            ),
            onChanged: (v) => setState(() => count = v!),
          ),
          const SizedBox(height: 16),
          DropdownButtonFormField<int>(
            isExpanded: true,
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
                  review(q),
                  FilledButton(
                    onPressed: () => save(q),
                    child: const Text('Salvar no banco'),
                  ),
                  TextButton(
                    onPressed: () async {
                      if (await save(q)) await practice(q);
                    },
                    child: const Text('Salvar e começar treino'),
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
                TextButton(
                  onPressed: () => practice(q),
                  child: const Text('Iniciar treino'),
                ),
                review(q),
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
    this.autoStart = false,
  });
  final LocalRepository repo;
  final int id;
  final String statement, response;
  final bool autoStart;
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
  bool eligible = false;
  http.Client? activeClient;
  int requestId = 0;
  @override
  void initState() {
    super.initState();
    load().then((_) async {
      if (mounted &&
          widget.autoStart &&
          feedback == null &&
          await readGeminiKey() != null &&
          mounted) {
        await correct();
      }
    });
  }

  Future<void> load() async {
    final f = await tutorGet(widget.repo, 'tutor_feedback_${widget.id}');
    final bank = await tutorGet(widget.repo, 'tutor_bank_v1');
    final allowed = widget.statement.trim() == originalEssayPrompt ||
        (bank is List && bank.any((q) => q is Map && q['format'] == 'discursiva' &&
          q['statement'] == widget.statement));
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
        eligible = allowed;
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
    requestId++;
    activeClient?.close();
    criteria.dispose();
    mirror.dispose();
    super.dispose();
  }

  Future<void> correct() async {
    if (!eligible) {
      setState(() => message = 'Origem sem autorização para envio à IA. Use a autoavaliação local.');
      return;
    }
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
      message = 'Corrigindo sua resposta… A tentativa já está salva.';
    });
    final client = http.Client();
    activeClient = client;
    final current = ++requestId;
    try {
      final result = await tutorRequest(client, key, prompt);
      if (current != requestId) return;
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
      if (mounted && current == requestId) {
        setState(() {
          busy = false;
          activeClient = null;
        });
      }
    }
  }

  void cancelCorrection() {
    requestId++;
    activeClient?.close();
    activeClient = null;
    if (mounted) {
      setState(() {
        busy = false;
        message = 'Correção cancelada. Resposta preservada.';
      });
    }
  }

  Future<void> editCriterion(List<dynamic> rows, int index) async {
    final existing = index < rows.length ? rows[index] as Map : null;
    final name = TextEditingController(
      text: existing?['name']?.toString() ?? '',
    );
    final points = TextEditingController(
      text: existing?['points']?.toString() ?? '',
    );
    final action = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Critério de treino'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: name,
              decoration: const InputDecoration(labelText: 'Critério'),
            ),
            TextField(
              controller: points,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Pontos'),
            ),
          ],
        ),
        actions: [
          if (existing != null)
            TextButton(
              onPressed: () => Navigator.pop(ctx, 'remove'),
              child: const Text('Remover'),
            ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'save'),
            child: const Text('Salvar'),
          ),
        ],
      ),
    );
    if (action == 'remove') rows.removeAt(index);
    if (action == 'save') {
      final n = int.tryParse(points.text);
      if (name.text.trim().isNotEmpty && n != null && n > 0 && n <= 100) {
        final row = {'name': name.text.trim(), 'points': n};
        if (index < rows.length) {
          rows[index] = row;
        } else {
          rows.add(row);
        }
      }
    }
    name.dispose();
    points.dispose();
    if (mounted) setState(() => criteria.text = jsonEncode(rows));
  }

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Correção didática por IA · nota estimada, não oficial'),
          if (feedback == null)
            const Text('Ainda não avaliada por IA. A resposta está salva.'),
          if (busy) const LinearProgressIndicator(),
          const Text('Critérios de treino · total de 100 pontos'),
          Builder(
            builder: (context) {
              List<dynamic> rows;
              try {
                rows = jsonDecode(criteria.text) as List;
              } catch (_) {
                rows = [];
              }
              return Column(
                children: [
                  for (int i = 0; i < rows.length; i++)
                    ListTile(
                      title: Text('${rows[i]['name']}'),
                      trailing: Text('${rows[i]['points']} pts'),
                      onTap: () => editCriterion(rows, i),
                    ),
                  TextButton(
                    onPressed: () => editCriterion(rows, rows.length),
                    child: const Text('Adicionar critério'),
                  ),
                ],
              );
            },
          ),
          TextField(
            controller: mirror,
            maxLines: 3,
            maxLength: 6000,
            decoration: const InputDecoration(
              labelText: 'Espelho autorizado (opcional)',
            ),
          ),
          if (busy)
            TextButton(
              onPressed: cancelCorrection,
              child: const Text('Cancelar correção'),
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
              if (k == 'scores') ...[
                const Text('Pontos por critério'),
                for (
                  int i = 0;
                  i < (feedback['feedback']['scores'] as List).length;
                  i++
                )
                  Text(
                    '${feedback['feedback']['scores'][i]['name']} · ${feedback['feedback']['scores'][i]['points']} / ${feedback['criteria'][i]['points']} pts',
                  ),
              ] else
                Text(
                  '${{'correct': 'Acertos', 'omissions': 'Lacunas', 'errors': 'Erros', 'concepts': 'Conceitos', 'structure': 'Clareza e estrutura', 'model': 'Resposta-modelo', 'rewrite': 'Como melhorar'}[k]}: ${feedback['feedback'][k]}',
                ),
          ],
        ],
      ),
    ),
  );
}

class TutorPracticeDialog extends StatefulWidget {
  const TutorPracticeDialog({super.key, required this.question});
  final Map<String, dynamic> question;
  @override
  State<TutorPracticeDialog> createState() => _TutorPracticeDialogState();
}

class _TutorPracticeDialogState extends State<TutorPracticeDialog> {
  int? selected;
  final response = TextEditingController();
  bool submitted = false;
  @override
  void dispose() {
    response.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final q = widget.question, written = q['format'] == 'discursiva';
    final options = q['options'] as List;
    return AlertDialog(
      title: const Text('Treino IA'),
      content: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${q['statement']}'),
            if (written)
              TextField(
                controller: response,
                maxLines: 5,
                readOnly: submitted,
                decoration: const InputDecoration(labelText: 'Sua resposta'),
              ),
            if (!written)
              for (int i = 0; i < options.length; i++)
                TextButton(
                  onPressed: submitted
                      ? null
                      : () => setState(() {
                          selected = i;
                          submitted = true;
                        }),
                  child: Text('${String.fromCharCode(65 + i)} · ${options[i]}'),
                ),
            if (submitted && !written)
              Text(
                '${selected == q['answerIndex'] ? 'Acerto' : 'Erro'} · Gabarito: ${String.fromCharCode(65 + (q['answerIndex'] as int))}',
              ),
            if (submitted && written) ...[
              const Text('Resposta entregue · critérios de treino'),
              for (final c in q['criteria'] as List)
                Text('${c['name']} · ${c['points']} pts'),
            ],
          ],
        ),
      ),
      actions: [
        if (written && !submitted)
          TextButton(
            onPressed: () =>
                setState(() => submitted = response.text.trim().isNotEmpty),
            child: const Text('Entregar resposta'),
          ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Fechar'),
        ),
      ],
    );
  }
}
