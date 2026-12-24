import 'package:flutter/material.dart';

import 'quest_api.dart';

class PersonalPlanDialog extends StatefulWidget {
  const PersonalPlanDialog({
    super.key,
    required this.initial,
    required this.client,
  });
  final Map<String, dynamic>? initial;
  final QuestApiClient client;
  @override
  State<PersonalPlanDialog> createState() => _PersonalPlanDialogState();
}

class _PersonalPlanDialogState extends State<PersonalPlanDialog> {
  late final TextEditingController name, subject, topic;
  late DateTime start;
  late int weeks, minutes;
  late Set<int> days;
  late List<Map<String, dynamic>> topics;
  List<String> results = [], topicResults = [];
  final paste = TextEditingController();
  bool loading = false;
  String? message;
  static const labels = ['Seg', 'Ter', 'Qua', 'Qui', 'Sex', 'Sáb', 'Dom'];
  @override
  void initState() {
    super.initState();
    final p = widget.initial;
    name = TextEditingController(text: p?['name'] as String? ?? '');
    subject = TextEditingController();
    topic = TextEditingController();
    final now = DateTime.now();
    start = p == null
        ? DateTime(now.year, now.month, now.day - (now.weekday - 1))
        : DateTime.parse(p['start'] as String);
    weeks = p?['weeks'] as int? ?? 8;
    minutes = p?['minutes'] as int? ?? 60;
    days = (p?['days'] as List?)?.cast<int>().toSet() ?? {1, 2, 3, 4, 5};
    topics = ((p?['topics'] as List?) ?? [])
        .map((t) => Map<String, dynamic>.from(t as Map))
        .toList();
  }

  @override
  void dispose() {
    name.dispose();
    subject.dispose();
    topic.dispose();
    paste.dispose();
    super.dispose();
  }

  Future<void> search() async {
    setState(() {
      loading = true;
      message = null;
    });
    try {
      final found = await widget.client.matters(subject.text.trim());
      if (mounted) {
        setState(() {
          results = found;
          message = 'Selecione uma matéria oficial ou refine a busca.';
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          results = [];
          message =
              'Quest API indisponível. Configure sua chave ou digite a matéria.';
        });
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> searchTopics() async {
    if (subject.text.trim().isEmpty) {
      setState(() => message = 'Selecione uma matéria primeiro.');
      return;
    }
    setState(() {
      loading = true;
      message = null;
    });
    try {
      final found = await widget.client.topics(
        subject.text.trim(),
        topic.text.trim(),
      );
      if (mounted) {
        setState(() {
          topicResults = found;
          message = 'Selecione um assunto oficial.';
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          topicResults = [];
          message = 'Não foi possível consultar assuntos. Digite manualmente.';
        });
      }
    } finally {
      if (mounted) {
        setState(() => loading = false);
      }
    }
  }

  Future<void> pickStart() async {
    final date = await showDatePicker(
      context: context,
      initialDate: start,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100, 12, 31),
    );
    if (date != null && mounted) {
      setState(
        () => start = DateTime(
          date.year,
          date.month,
          date.day - (date.weekday - 1),
        ),
      );
    }
  }

  void add() {
    final s = subject.text.trim(), t = topic.text.trim();
    if (s.isEmpty || t.isEmpty || topics.length >= 100) {
      setState(() => message = 'Informe matéria e assunto (máximo 100).');
      return;
    }
    setState(() {
      topics.add({'subject': s, 'topic': t});
      topic.clear();
      message = null;
      results = [];
    });
  }

  void importText() {
    final lines = paste.text
        .split(RegExp(r'[\n\r]+'))
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty);
    final added = <Map<String, dynamic>>[];
    for (final line in lines) {
      final parts = line
          .replaceFirst(RegExp(r'^[-•]\s*'), '')
          .split(RegExp(r'\s*[:|]\s*|\s+·\s+'));
      if (parts.length < 2 ||
          parts.first.isEmpty ||
          parts.sublist(1).join(': ').isEmpty ||
          parts.first.length > 120 ||
          parts.sublist(1).join(': ').length > 180) {
        setState(
          () => message =
              'Use uma linha por assunto no formato Matéria: Assunto.',
        );
        return;
      }
      added.add({'subject': parts.first, 'topic': parts.sublist(1).join(': ')});
    }
    if (topics.length + added.length > 100) {
      setState(() => message = 'Máximo de 100 assuntos.');
      return;
    }
    setState(() {
      topics.addAll(added);
      paste.clear();
      message = 'Assuntos adicionados para revisão.';
    });
  }

  void save() {
    if (name.text.trim().isEmpty || days.isEmpty || topics.isEmpty) {
      setState(() => message = 'Informe o nome, ao menos um dia e um assunto.');
      return;
    }
    Navigator.pop(context, {
      'name': name.text.trim(),
      'start': start.toIso8601String().substring(0, 10),
      'weeks': weeks,
      'minutes': minutes,
      'days': days.toList()..sort(),
      'topics': topics,
    });
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Seu plano de estudos'),
    content: SizedBox(
      width: 480,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: name,
              maxLength: 120,
              decoration: const InputDecoration(labelText: 'Nome do plano'),
            ),
            TextButton.icon(
              onPressed: pickStart,
              icon: const Icon(Icons.calendar_month),
              label: Text(
                'Início (segunda-feira) · ${start.day}/${start.month}/${start.year}',
              ),
            ),
            TextFormField(
              initialValue: '$weeks',
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Semanas (1 a 52)'),
              onChanged: (v) => weeks = int.tryParse(v) ?? 0,
            ),
            DropdownButtonFormField<int>(
              initialValue: minutes,
              decoration: const InputDecoration(
                labelText: 'Minutos por dia de estudo',
              ),
              items: [
                for (final n in ({
                  minutes,
                  ...[15, 20, 30, 45, 60, 90, 120, 180, 240, 360, 480],
                }.toList()..sort()))
                  DropdownMenuItem(value: n, child: Text('$n min')),
              ],
              onChanged: (v) {
                if (v != null) setState(() => minutes = v);
              },
            ),
            const Text('Dias de estudo'),
            Wrap(
              spacing: 4,
              children: [
                for (var i = 1; i <= 7; i++)
                  FilterChip(
                    label: Text(labels[i - 1]),
                    selected: days.contains(i),
                    onSelected: (v) => setState(() {
                      if (v) {
                        days.add(i);
                      } else {
                        days.remove(i);
                      }
                    }),
                  ),
              ],
            ),
            ExpansionTile(
              title: const Text('Colar lista de matérias e assuntos'),
              children: [
                TextField(
                  controller: paste,
                  maxLines: 4,
                  decoration: const InputDecoration(
                    hintText: 'Redes: TCP/IP\nBanco de Dados: SQL',
                  ),
                ),
                TextButton(
                  onPressed: importText,
                  child: const Text('Adicionar lista'),
                ),
              ],
            ),
            TextField(
              controller: subject,
              maxLength: 120,
              decoration: const InputDecoration(labelText: 'Matéria'),
            ),
            TextButton.icon(
              onPressed: loading ? null : search,
              icon: const Icon(Icons.search),
              label: Text(loading ? 'Buscando...' : 'Buscar na Quest API'),
            ),
            for (final item in results)
              ListTile(
                dense: true,
                title: Text(item),
                onTap: () => setState(() {
                  subject.text = item;
                  results = [];
                }),
              ),
            TextField(
              controller: topic,
              maxLength: 180,
              decoration: const InputDecoration(labelText: 'Assunto'),
            ),
            TextButton.icon(
              onPressed: loading ? null : searchTopics,
              icon: const Icon(Icons.search),
              label: const Text('Buscar assuntos oficiais'),
            ),
            for (final item in topicResults)
              ListTile(
                dense: true,
                title: Text(item),
                onTap: () => setState(() {
                  topic.text = item;
                  topicResults = [];
                }),
              ),
            TextButton(onPressed: add, child: const Text('Adicionar assunto')),
            for (var i = 0; i < topics.length; i++)
              ListTile(
                dense: true,
                title: Text('${topics[i]['subject']} · ${topics[i]['topic']}'),
                trailing: IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => setState(() => topics.removeAt(i)),
                ),
              ),
            if (message != null) Text(message!, semanticsLabel: message),
            const Text(
              'Os assuntos se repetem em ordem nos dias escolhidos. Você pode editar o plano depois.',
            ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancelar'),
      ),
      FilledButton(onPressed: save, child: const Text('Salvar plano')),
    ],
  );
}
