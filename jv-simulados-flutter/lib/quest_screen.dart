import 'dart:async';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'quest_api.dart';
import 'lesson_query.dart';
import 'gemini_review.dart';
import 'quest_draft.dart';
import 'models.dart';
import 'subject_filter.dart';

const _base = Color(0xff101e33);
const _accent = Color(0xff28c7e7);

class QuestScreen extends StatefulWidget {
  const QuestScreen({
    super.key,
    this.client,
    this.draftStore,
    this.planSlots = const [],
    this.autoPrepare = false,
    this.examMode = false,
    this.mixSubjects = false,
    this.exactTopics = false,
    this.preferredSubject,
    this.requestedCount = 5,
    this.durationMinutes = 30,
    this.difficulty = 0,
    this.onSessionFinished,
    this.onResultCounts,
    this.onLocalFallback,
    this.onDraftChanged,
    this.onResultSaved,
    this.localQuestions = const [],
    this.onMixedFinished,
    this.onNewExam,
  });
  final QuestApiClient? client;
  final QuestDraftStore? draftStore;
  final List<StudySlot> planSlots;
  final bool autoPrepare, examMode, mixSubjects, exactTopics;
  final String? preferredSubject;
  final int requestedCount, durationMinutes;
  final int difficulty;
  final Future<void> Function(
    int seconds,
    int correct,
    int total,
    DateTime started,
  )?
  onSessionFinished;
  final Future<void> Function(
    int seconds,
    int correct,
    int total,
    DateTime started,
    int wrong,
    int blank,
  )?
  onResultCounts;
  final VoidCallback? onLocalFallback;
  final VoidCallback? onDraftChanged;
  final VoidCallback? onResultSaved;
  final List<StudyQuestion> localQuestions;
  final Future<void> Function(Map<int, (int?, bool)>)? onMixedFinished;
  final VoidCallback? onNewExam;
  @override
  State<QuestScreen> createState() => _QuestScreenState();
}

class _QuestScreenState extends State<QuestScreen> {
  Future<void> _openLessons(QuestQuestion question) async {
    final uri = Uri.https('www.youtube.com', '/results', {
      'search_query': lessonQuery(
        question.subject,
        question.topic,
        question.statement,
      ),
    });
    try {
      if (await launchUrl(uri, mode: LaunchMode.externalApplication)) return;
    } catch (_) {
      // Report the failure below.
    }
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Não foi possível abrir o YouTube. Confira a internet.',
          ),
        ),
      );
    }
  }

  bool get light => Theme.of(context).brightness == Brightness.light;
  Color get soft => light ? const Color(0xff485d75) : const Color(0xffa7bbd3);
  Color get accent => light ? const Color(0xff006a91) : _accent;

  late final QuestApiClient api = widget.client ?? QuestApiClient();
  final bankSearch = TextEditingController(text: 'FCC');
  final matterSearch = TextEditingController();
  final topicSearch = TextEditingController();
  bool hasKey = false, loading = false, submitted = false, hasMore = false;
  bool errorsOnly = false;
  int examIndex = 0;
  final Set<String> marked = {};
  late final QuestDraftStore draft =
      widget.draftStore ?? QuestDraftStore.instance;
  String? bank, matter, topic, year, cursor, error, planTopicNotice;
  QuestQuota? balance;
  QuestQuote? estimate;
  List<String> banks = [], matters = [], topics = [];
  List<QuestQuestion> questions = [];
  Map<String, int> answers = {};
  int wanted = 5, skipped = 0;
  bool nextPage = false;
  DateTime? sessionStartedAt;
  Timer? sessionClock;
  bool recording = false;
  bool correctionAttempted = false;
  bool recoveryPending = false;

  Future<void> _saveDraft() async {
    if ((widget.client != null && widget.draftStore == null) ||
        !widget.examMode ||
        sessionStartedAt == null ||
        submitted ||
        questions.isEmpty ||
        questions.any((q) => !q.local)) {
      return;
    }
    try {
      await draft.save(
        questions,
        answers,
        marked,
        sessionStartedAt!,
        examMinutes,
        examIndex,
      );
      if (mounted) widget.onDraftChanged?.call();
    } catch (_) {
      if (mounted) {
        setState(
          () => error =
              'Não foi possível salvar o progresso online neste aparelho.',
        );
      }
    }
  }

  Future<bool> _restoreDraft() async {
    if (await draft.exists() && mounted) setState(() => recoveryPending = true);
    final data = await draft.read();
    if (data == null) return false;
    final started = DateTime.parse(data['started'] as String);
    if (DateTime.now().difference(started) > const Duration(days: 30)) {
      await draft.clear();
      if (mounted) setState(() => recoveryPending = false);
      return false;
    }
    if (mounted) setState(() => recoveryPending = true);
    // Restore locally authored sessions only.
    final restored = (data['questions'] as List)
        .map(
          (q) =>
              QuestQuestion.fromSnapshot(Map<String, dynamic>.from(q as Map)),
        )
        .toList();
    if (restored.any((q) => !q.local)) await api.quota();
    if (restored.isEmpty || restored.length > 70) {
      throw const FormatException('Progresso online inválido.');
    }
    if (!mounted) return true;
    setState(() {
      questions = restored;
      answers = Map<String, int>.from(data['answers'] as Map);
      marked
        ..clear()
        ..addAll(List<String>.from(data['marked'] as List));
      sessionStartedAt = DateTime.parse(data['started'] as String);
      restoredMinutes = (data['minutes'] as int).clamp(1, 180);
      examIndex = (data['index'] as int).clamp(0, restored.length - 1);
      recoveryPending = false;
    });
    if (DateTime.now().difference(sessionStartedAt!).inSeconds >=
        examMinutes * 60) {
      await _submit();
    }
    return true;
  }

  int get examMinutes => restoredMinutes ?? widget.durationMinutes;
  int? restoredMinutes;

  String _remainingTime() {
    final elapsed = DateTime.now().difference(sessionStartedAt!).inSeconds;
    final seconds = (examMinutes * 60 - elapsed).clamp(0, examMinutes * 60);
    return '${seconds ~/ 60}min ${(seconds % 60).toString().padLeft(2, '0')}s';
  }

  Future<void> _discardDraft() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Descartar simulado online?'),
        content: const Text('As respostas desta sessão serão apagadas.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('Descartar'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await draft.clear();
    if (mounted) widget.onDraftChanged?.call();
    if (mounted) {
      setState(() {
        _filtersChanged();
        restoredMinutes = null;
      });
    }
  }

  Future<void> _submit() async {
    if (submitted || recording || questions.isEmpty) return;
    correctionAttempted = true;
    setState(() {
      submitted = true;
      recording = true;
    });
    try {
      if (widget.examMode &&
          sessionStartedAt != null &&
          questions.any((q) => !q.local)) {
        await draft.savePending(
          questions,
          answers,
          marked,
          sessionStartedAt!,
          examMinutes,
        );
      }
      // Resolve only at correction time. Keep the session if the provider fails.
      for (var i = 0; i < questions.length; i++) {
        if (questions[i].answer < 0) {
          questions[i] = await api.withAnswer(questions[i]);
        }
      }
      if (widget.examMode && sessionStartedAt != null) {
        final seconds = DateTime.now()
            .difference(sessionStartedAt!)
            .inSeconds
            .clamp(0, examMinutes * 60);
        final correct = questions
            .where((q) => answers[q.id] == q.answer)
            .length;
        await widget.onMixedFinished?.call({
          for (final q in questions.where(
            (q) => q.local && q.id.startsWith('local:'),
          ))
            int.parse(q.id.substring(6)): (
              answers[q.id],
              marked.contains(q.id),
            ),
        });
        if (questions.every((q) => q.local)) {
          await draft.saveCompleted(
            questions,
            answers,
            sessionStartedAt!,
            seconds,
            marked: marked,
          );
        }
        if (widget.onResultCounts != null) {
          final blank = questions
              .where((q) => !answers.containsKey(q.id))
              .length;
          await widget.onResultCounts!.call(
            seconds,
            correct,
            questions.length,
            sessionStartedAt!,
            questions.length - correct - blank,
            blank,
          );
        } else {
          await widget.onSessionFinished?.call(
            seconds,
            correct,
            questions.length,
            sessionStartedAt!,
          );
        }
        await draft.clearPending();
        await draft.clear();
        if (mounted) widget.onDraftChanged?.call();
        if (mounted) widget.onResultSaved?.call();
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          submitted = false;
          error =
              'Correção pendente. O progresso foi preservado quando possível. Tente novamente: $e';
        });
      }
    } finally {
      if (mounted) setState(() => recording = false);
    }
  }

  Future<void> _recoverPending() async {
    final data = await draft.pending();
    if (data == null) return;
    final rows = data['questions'] as List;
    final selected = Map<String, int>.from(data['answers'] as Map);
    final started = DateTime.parse(data['started'] as String);
    var correct = 0, blank = 0;
    final localAnswers = <int, (int?, bool)>{};
    final marks = List<String>.from(data['marked'] as List);
    for (final raw in rows) {
      final row = Map<String, dynamic>.from(raw as Map);
      if (row['local'] == true) {
        final q = QuestQuestion.fromSnapshot(
          Map<String, dynamic>.from(row['snapshot'] as Map),
        );
        final answer = selected[q.id];
        if (answer == null) {
          blank++;
        } else if (answer == q.answer) {
          correct++;
        }
        if (q.id.startsWith('local:')) {
          localAnswers[int.parse(q.id.substring(6))] = (
            answer,
            marks.contains(q.id),
          );
        }
      } else {
        final count = row['count'] as int;
        if (count < 2 || count > 10) {
          throw const FormatException('Alternativas inválidas.');
        }
        final id = row['id'] as String;
        final q = QuestQuestion(
          id: id,
          statement: '',
          options: row['trueFalse'] == true
              ? ['Certo', 'Errado']
              : List.generate(count, (i) => String.fromCharCode(65 + i)),
          answer: -1,
          subject: '',
          topic: '',
          bank: '',
          year: '',
          organization: '',
          role: '',
          attribution: '',
        );
        // An unanswered item needs no key to count as blank.
        final answer = selected[id];
        if (answer == null) {
          blank++;
          continue;
        }
        if (answer == await api.answerFor(q)) correct++;
      }
    }
    final seconds = (DateTime.tryParse(data['finished'] as String? ?? '') ?? DateTime.now())
        .difference(started)
        .inSeconds
        .clamp(0, (data['minutes'] as int) * 60);
    await widget.onMixedFinished?.call(localAnswers);
    if (widget.onResultCounts != null) {
      await widget.onResultCounts!(
        seconds,
        correct,
        rows.length,
        started,
        rows.length - correct - blank,
        blank,
      );
    } else {
      await widget.onSessionFinished?.call(
        seconds,
        correct,
        rows.length,
        started,
      );
    }
    await draft.clearPending();
    if (mounted) {
      widget.onResultSaved?.call();
      setState(() {
        error = 'Resultado recuperado e registrado no histórico.';
      });
    }
  }

  Future<void> _confirmSubmit() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Finalizar simulado?'),
        content: Text(
          '${questions.length - answers.length} questões em branco.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Continuar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('Finalizar'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) await _submit();
  }

  @override
  void initState() {
    super.initState();
    wanted = widget.requestedCount.clamp(1, 70);
    _checkKey();
    if (widget.examMode) {
      sessionClock = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted || sessionStartedAt == null || submitted) return;
        if (!correctionAttempted &&
            DateTime.now().difference(sessionStartedAt!).inSeconds >=
                examMinutes * 60) {
          _submit();
        } else {
          setState(() {});
        }
      });
    }
  }

  @override
  void dispose() {
    api.close();
    sessionClock?.cancel();
    bankSearch.dispose();
    matterSearch.dispose();
    topicSearch.dispose();
    super.dispose();
  }

  Future<void> _checkKey() async {
    try {
      final value = await api.hasKey();
      if (mounted) setState(() => hasKey = value);
      if (widget.examMode &&
          mounted &&
          (widget.client == null || widget.draftStore != null)) {
        try {
          if (await _restoreDraft()) return;
        } catch (_) {
          if (mounted) {
            setState(
              () => error =
                  'Não foi possível recuperar o simulado online. Verifique a conexão e a chave.',
            );
          }
          return;
        }
      }
      if (value && widget.autoPrepare && mounted) await _useMyPlan();
    } catch (_) {
      if (mounted) {
        setState(() {
          hasKey = false;
          error =
              'Não foi possível ler a chave neste aparelho. Configure-a novamente.';
        });
      }
    }
  }

  Future<void> _run(Future<void> Function() task) async {
    if (loading) return;
    setState(() {
      loading = true;
      error = null;
    });
    try {
      await task();
    } catch (exception) {
      if (mounted) {
        if (widget.examMode &&
            widget.autoPrepare &&
            questions.isEmpty &&
            widget.localQuestions.isNotEmpty) {
          setState(() {
            questions = widget.localQuestions
                .take(wanted)
                .map(
                  (q) => QuestQuestion(
                    id: 'local:${q.id}',
                    statement: q.statement,
                    options: q.options,
                    answer: q.answer,
                    subject: q.subject,
                    topic: q.topic,
                    bank: '',
                    year: '',
                    organization: '',
                    role: '',
                    attribution: q.source,
                    aiAuthorial:
                        q.sourceRef.startsWith('authorial:') &&
                        q.source == 'Autoral do usuário',
                    local: true,
                    explanation: q.explanation,
                  ),
                )
                .toList();
            examIndex = 0;
            sessionStartedAt = DateTime.now();
            restoredMinutes = null;
            error =
                'Quest API indisponível para este filtro. Simulado montado com o banco local.';
          });
          await _saveDraft();
          return;
        }
        setState(
          () => error = exception.toString().replaceFirst(
            RegExp(r'^(Bad state|Invalid argument):\s*'),
            '',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  void _filtersChanged() {
    planTopicNotice = null;
    estimate = null;
    cursor = null;
    hasMore = false;
    nextPage = false;
    questions = [];
    answers = {};
    submitted = false;
    examIndex = 0;
    marked.clear();
    sessionStartedAt = null;
  }

  String? _officialMatter(String subject, String? slotTopic) {
    if (normalizeSubject(subject) == 'redes e sistemas operacionais' &&
        (slotTopic == null || slotTopic.isEmpty)) {
      return null;
    }
    final name = _normalize(subject);
    final detail = _normalize(slotTopic ?? '');
    if (name == 'portugues') return 'Língua Portuguesa';
    if (name == 'matematica e raciocinio logico') {
      return detail.contains('logica') || detail.contains('raciocinio')
          ? 'Raciocínio Lógico'
          : 'Matemática';
    }
    if (name == 'desenvolvimento de sistemas') {
      return 'Desenvolvimento de Software';
    }
    if (name == 'inteligencia artificial e sistemas agentivos') {
      return 'Inteligência Artificial';
    }
    if (name == 'redes e sistemas operacionais') {
      return detail.contains('sistemas operacionais')
          ? 'Sistemas Operacionais'
          : 'Redes de Computadores';
    }
    if (name == 'governanca de ti ou legislacao de ti') {
      return detail.contains('governanca') ? 'Governança de TI' : null;
    }
    if (name == 'legislacao institucional') return null;
    return subject;
  }

  Future<void> _configureKey() async {
    final input = TextEditingController();
    var validating = false;
    String? validationError;
    final save = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          title: const Text('Chave da Quest API'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'A chave será validada pela consulta gratuita de cota antes de ser guardada neste celular.',
              ),
              const SizedBox(height: 16),
              TextField(
                controller: input,
                obscureText: true,
                autocorrect: false,
                enableSuggestions: false,
                decoration: const InputDecoration(
                  labelText: 'API Key',
                  prefixIcon: Icon(Icons.key_outlined),
                ),
              ),
              if (validationError != null) ...[
                const SizedBox(height: 12),
                Text(
                  validationError!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: validating
                  ? null
                  : () => Navigator.pop(context, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: validating
                  ? null
                  : () async {
                      update(() {
                        validating = true;
                        validationError = null;
                      });
                      try {
                        await api.saveKey(input.text);
                        if (context.mounted) Navigator.pop(context, true);
                      } catch (e) {
                        if (context.mounted) {
                          update(() {
                            validating = false;
                            validationError = e is StateError
                                ? e.message
                                : 'Não foi possível validar ou guardar a chave. Confira a conexão e tente novamente.';
                          });
                        }
                      }
                    },
              child: Text(validating ? 'Validando...' : 'Validar e guardar'),
            ),
          ],
        ),
      ),
    );
    if (save == true) {
      await _run(() async {
        if (mounted) widget.onDraftChanged?.call();
        setState(() {
          hasKey = true;
          balance = null;
          estimate = null;
        });
      });
    }
    input.dispose();
  }

  Future<void> _removeKey() async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remover chave deste celular?'),
        content: Text(
          'As questões locais e os simulados salvos continuam no aparelho.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Remover'),
          ),
        ],
      ),
    );
    if (yes != true) return;
    await _run(() async {
      await api.removeKey();
      await draft.clear();
      if (mounted) widget.onDraftChanged?.call();
      setState(() {
        hasKey = false;
        balance = null;
        estimate = null;
        questions = [];
        answers = {};
        cursor = null;
      });
    });
  }

  Future<void> _fetchBanks() => _run(() async {
    final found = await api.banks(bankSearch.text);
    setState(() {
      banks = found;
      bank = found.contains(bank) ? bank : null;
      _filtersChanged();
    });
  });
  Future<void> _fetchMatters() => _run(() async {
    final found = await api.matters(matterSearch.text);
    setState(() {
      matters = found;
      matter = null;
      topic = null;
      topics = [];
      _filtersChanged();
    });
  });
  Future<void> _fetchTopics() => _run(() async {
    final found = await api.topics(matter ?? '', topicSearch.text);
    setState(() {
      topics = found;
      topic = null;
      _filtersChanged();
    });
  });
  Future<void> _quota() => _run(() async {
    final value = await api.quota();
    setState(() => balance = value);
  });
  static String _normalize(String value) => value
      .toLowerCase()
      .replaceAll(RegExp(r'[áàâã]'), 'a')
      .replaceAll(RegExp(r'[éê]'), 'e')
      .replaceAll(RegExp(r'[í]'), 'i')
      .replaceAll(RegExp(r'[óôõ]'), 'o')
      .replaceAll(RegExp(r'[úü]'), 'u')
      .replaceAll(RegExp(r'[ç]'), 'c')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  Future<void> _useMyPlan() => _run(() async {
    final ordered = [...widget.planSlots]
      ..sort((a, b) {
        final today = DateTime.now().weekday;
        final aRank = a.day >= today ? a.day - today : a.day + 7 - today;
        final bRank = b.day >= today ? b.day - today : b.day + 7 - today;
        return aRank != bRank
            ? aRank.compareTo(bRank)
            : a.slot.compareTo(b.slot);
      });
    if (ordered.isEmpty && widget.preferredSubject == null) {
      throw StateError('Cronograma ainda não carregado.');
    }
    final officialBanks = widget.examMode && widget.autoPrepare
        ? <String>[]
        : await api.banks('FCC');
    final chosenBank = widget.examMode && widget.autoPrepare
        ? ''
        : officialBanks.where((v) => _normalize(v) == 'fcc').firstOrNull ?? '';
    String? chosenMatter;
    String? secondMatter;
    StudySlot? chosenSlot;
    List<String> officialMatters = [];
    if (widget.examMode && widget.preferredSubject != null) {
      final matches = <String>[];
      for (final requested in questSubjectsFor(widget.preferredSubject!)) {
        final found = await api.matters(requested);
        final match = found
            .where((v) => _normalize(v) == _normalize(requested))
            .firstOrNull;
        if (match != null) {
          matches.add(match);
          officialMatters.addAll(found);
        }
      }
      if (matches.isNotEmpty) chosenMatter = matches.first;
      if (matches.length > 1 && wanted > 1) secondMatter = matches[1];
    } else {
      for (final slot in ordered.where(
        (slot) =>
            widget.preferredSubject == null ||
            _normalize(slot.subject) == _normalize(widget.preferredSubject!),
      )) {
        if (slot.subject == 'Questões e revisão semanal' ||
            slot.subject.startsWith('Estudo de caso')) {
          continue;
        }
        final requested = _officialMatter(slot.subject, slot.topic);
        if (requested == null) continue;
        final found = await api.matters(requested);
        final match = found
            .where((v) => _normalize(v) == _normalize(requested))
            .firstOrNull;
        if (match != null) {
          if (chosenMatter == null) {
            chosenMatter = match;
            chosenSlot = slot;
            officialMatters = found;
            if (!widget.mixSubjects || wanted < 2) break;
          } else if (_normalize(match) != _normalize(chosenMatter)) {
            secondMatter = match;
            break;
          }
        }
      }
    }
    if (chosenMatter == null &&
        widget.preferredSubject != null &&
        !widget.examMode) {
      final requested = _officialMatter(widget.preferredSubject!, null);
      if (requested != null) {
        final found = await api.matters(requested);
        chosenMatter = found
            .where((v) => _normalize(v) == _normalize(requested))
            .firstOrNull;
        officialMatters = found;
      }
    }
    if (chosenMatter == null) {
      throw StateError(
        'A disciplina não corresponde aos filtros oficiais. Escolha outra matéria na Quest API.',
      );
    }
    final officialTopics = chosenSlot == null
        ? <String>[]
        : await api.topics(chosenMatter, chosenSlot.topic);
    final chosenTopic =
        chosenSlot == null || (widget.examMode && !widget.exactTopics)
        ? null
        : officialTopics
              .where((v) => _normalize(v) == _normalize(chosenSlot!.topic))
              .firstOrNull;
    if (widget.exactTopics && chosenSlot != null && chosenTopic == null) {
      throw StateError(
        'O assunto da semana não está disponível na Quest API. Use o banco local para este treino.',
      );
    }
    final local = widget.examMode
        ? widget.localQuestions.take(wanted ~/ 2).toList()
        : <StudyQuestion>[];
    final onlineWanted = wanted - local.length;
    final quote = onlineWanted > 0
        ? await api.quote(onlineWanted)
        : const QuestQuote(
            count: 0,
            unitCost: 0,
            remaining: 0,
            unlimited: false,
          );
    String? secondTopic;
    if (widget.exactTopics && secondMatter != null) {
      final slot = ordered
          .where((s) => _officialMatter(s.subject, s.topic) == secondMatter)
          .firstOrNull;
      if (slot == null) {
        throw StateError('Assunto da segunda matéria indisponível.');
      }
      final found = await api.topics(secondMatter, slot.topic);
      secondTopic = found
          .where((v) => _normalize(v) == _normalize(slot.topic))
          .firstOrNull;
      if (secondTopic == null) {
        throw StateError(
          'O segundo assunto da semana não está disponível na Quest API. Use o banco local.',
        );
      }
    }
    QuestPage? firstPage;
    QuestPage? secondPage;
    String? secondError;
    if (widget.examMode && widget.autoPrepare) {
      final firstCount = secondMatter == null
          ? onlineWanted.clamp(0, quote.count)
          : (onlineWanted.clamp(0, quote.count) + 1) ~/ 2;
      final firstQuote = QuestQuote(
        count: firstCount,
        unitCost: quote.unitCost,
        remaining: quote.remaining,
        unlimited: quote.unlimited,
      );
      if (firstCount > 0) {
        firstPage = await api.searchExam(
          matter: chosenMatter,
          topic: chosenTopic,
          quote: firstQuote,
          difficulty: widget.difficulty == 0 ? null : widget.difficulty,
        );
      }
      final secondCount = onlineWanted.clamp(0, quote.count) - firstCount;
      if (secondMatter != null && secondCount > 0) {
        try {
          secondPage = await api.searchExam(
            matter: secondMatter,
            topic: secondTopic,
            difficulty: widget.difficulty == 0 ? null : widget.difficulty,
            quote: QuestQuote(
              count: secondCount,
              unitCost: quote.unitCost,
              remaining: quote.remaining,
              unlimited: quote.unlimited,
            ),
          );
        } catch (e) {
          secondError = 'A segunda matéria não foi carregada: $e';
        }
      }
    }
    if (!mounted) return;
    setState(() {
      _filtersChanged();
      banks = officialBanks;
      bank = chosenBank.isEmpty ? null : chosenBank;
      matters = officialMatters;
      matter = chosenMatter;
      topics = officialTopics;
      topic = chosenTopic;
      planTopicNotice = chosenSlot != null && chosenTopic == null
          ? 'O assunto "${chosenSlot.topic}" não existe como filtro exato. A busca usará toda a matéria $chosenMatter.'
          : null;
      if (secondMatter != null) {
        planTopicNotice =
            '${planTopicNotice ?? ''} Matérias do simulado: $chosenMatter e $secondMatter.'
                .trim();
      }
      if (secondError != null) error = secondError;
      bankSearch.text = chosenBank;
      matterSearch.text = chosenMatter!;
      topicSearch.text = chosenSlot?.topic ?? '';
      estimate = firstPage == null ? quote : null;
      if (firstPage != null || local.isNotEmpty) {
        final first = (firstPage?.questions ?? const <QuestQuestion>[]).where(
          (q) =>
              (widget.difficulty == 0 || q.difficulty == widget.difficulty) &&
              _normalize(q.subject) == _normalize(chosenMatter!) &&
              (!widget.exactTopics ||
                  _normalize(q.topic) == _normalize(chosenTopic!)),
        );
        final second =
            secondPage?.questions.where(
              (q) =>
                  (widget.difficulty == 0 ||
                      q.difficulty == widget.difficulty) &&
                  _normalize(q.subject) == _normalize(secondMatter!) &&
                  (!widget.exactTopics ||
                      _normalize(q.topic) == _normalize(secondTopic!)),
            ) ??
            const <QuestQuestion>[];
        final onlineItems = [...first, ...second].take(onlineWanted).toList();
        final localItems =
            [
              ...local,
              ...widget.localQuestions
                  .skip(local.length)
                  .take(wanted - local.length - onlineItems.length),
            ].map(
              (q) => QuestQuestion(
                id: 'local:${q.id}',
                statement: q.statement,
                options: q.options,
                answer: q.answer,
                subject: q.subject,
                topic: q.topic,
                bank: '',
                year: '',
                organization: '',
                role: '',
                attribution: q.source,
                aiAuthorial:
                    q.sourceRef.startsWith('authorial:') &&
                    q.source == 'Autoral do usuário',
                explanation: q.explanation,
                local: true,
              ),
            );
        questions = [...localItems, ...onlineItems]..shuffle();
        if (questions.isEmpty) {
          error =
              'A API não retornou questões compatíveis com os filtros selecionados.';
        }
        skipped = (firstPage?.skipped ?? 0) + (secondPage?.skipped ?? 0);
        hasMore = secondMatter == null && (firstPage?.hasMore ?? false);
        cursor = secondMatter == null ? firstPage?.nextCursor : null;
        sessionStartedAt = null;
        restoredMinutes = null;
      }
      balance = QuestQuota(
        remaining: quote.remaining,
        used: 0,
        unlimited: quote.unlimited,
      );
    });
    if (widget.examMode &&
        questions.isNotEmpty &&
        questions.length < wanted &&
        mounted) {
      final accept = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Questões insuficientes'),
          content: Text(
            'Foram encontradas ${questions.length} de $wanted questões com os filtros atuais. Deseja iniciar com essa quantidade?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Voltar aos filtros'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Iniciar assim'),
            ),
          ],
        ),
      );
      if (!mounted) return;
      if (accept != true) {
        setState(() {
          questions = [];
          sessionStartedAt = null;
        });
        return;
      }
    }
    if (mounted && widget.examMode && questions.isNotEmpty) {
      setState(() => sessionStartedAt = DateTime.now());
    }
    if (firstPage != null || local.isNotEmpty) await _saveDraft();
  });
  Future<void> _quote({bool next = false}) => _run(() async {
    if (bank == null) throw StateError('Escolha uma banca na lista oficial.');
    final quote = await api.quote(wanted);
    setState(() {
      estimate = quote;
      nextPage = next;
    });
  });
  Future<void> _search() => _run(() async {
    final quote = estimate;
    if (quote == null || bank == null) {
      throw StateError('Confira o custo antes da busca.');
    }
    final page = await api.search(
      bank: bank!,
      matter: matter,
      topic: topic,
      year: year,
      quote: quote,
      cursor: nextPage ? cursor : null,
    );
    setState(() {
      questions = page.questions;
      skipped = page.skipped;
      cursor = page.nextCursor;
      hasMore = page.hasMore;
      answers = {};
      submitted = false;
      correctionAttempted = false;
      sessionStartedAt = widget.examMode ? DateTime.now() : null;
      estimate = null;
      nextPage = false;
      restoredMinutes = null;
    });
    await _saveDraft();
  });

  Widget _panel(Widget content) => Container(
    margin: const EdgeInsets.only(bottom: 14),
    padding: const EdgeInsets.all(18),
    decoration: BoxDecoration(
      color: light ? Colors.white : _base,
      borderRadius: BorderRadius.circular(22),
      border: Border.all(
        color: light
            ? const Color(0xffd2dfeb)
            : Colors.white.withValues(alpha: .08),
      ),
    ),
    child: content,
  );

  Widget _searchRow(
    TextEditingController controller,
    String label,
    VoidCallback action,
  ) => Row(
    children: [
      Expanded(
        child: TextField(
          controller: controller,
          textInputAction: TextInputAction.search,
          onSubmitted: (_) => action(),
          decoration: InputDecoration(
            labelText: label,
            prefixIcon: const Icon(Icons.search),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
          ),
        ),
      ),
      const SizedBox(width: 8),
      IconButton.filledTonal(
        onPressed: loading ? null : action,
        icon: const Icon(Icons.arrow_forward),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    if (widget.examMode && questions.isNotEmpty && !submitted) {
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _panel(
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Simulado · ${answers.length}/${questions.length} respondidas',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                if (sessionStartedAt != null)
                  Text(
                    'Tempo restante: ${_remainingTime()}',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                const SizedBox(height: 10),
                LinearProgressIndicator(
                  value: answers.length / questions.length,
                ),
                Wrap(
                  children: List.generate(
                    questions.length,
                    (i) => Padding(
                      padding: const EdgeInsets.all(3),
                      child: ChoiceChip(
                        label: Text(
                          '${i + 1}${marked.contains(questions[i].id) ? ' ★' : ''}',
                        ),
                        selected: i == examIndex,
                        avatar: answers.containsKey(questions[i].id)
                            ? const Icon(Icons.check, size: 15)
                            : null,
                        onSelected: (_) {
                          setState(() => examIndex = i);
                          _saveDraft();
                        },
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          _questionCard(examIndex, questions[examIndex]),
          Wrap(
            spacing: 8,
            children: [
              OutlinedButton(
                onPressed: examIndex == 0
                    ? null
                    : () {
                        setState(() => examIndex--);
                        _saveDraft();
                      },
                child: const Text('Anterior'),
              ),
              OutlinedButton(
                onPressed: () {
                  setState(() {
                    final id = questions[examIndex].id;
                    if (!marked.remove(id)) marked.add(id);
                  });
                  _saveDraft();
                },
                child: Text(
                  marked.contains(questions[examIndex].id)
                      ? 'Marcada'
                      : 'Marcar',
                ),
              ),
              OutlinedButton(
                onPressed: examIndex == questions.length - 1
                    ? null
                    : () {
                        setState(() => examIndex++);
                        _saveDraft();
                      },
                child: const Text('Próxima'),
              ),
              FilledButton(
                onPressed: _confirmSubmit,
                child: const Text('Finalizar'),
              ),
              TextButton(
                onPressed: _discardDraft,
                child: const Text('Descartar sessão'),
              ),
            ],
          ),
        ],
      );
    }
    return _trainingList(context);
  }

  Widget _trainingList(BuildContext context) => ListView(
    padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
    children: [
      if (widget.examMode)
        FutureBuilder<Map<String, dynamic>?>(
          future: draft.pending(),
          builder: (context, snapshot) => snapshot.data == null
              ? const SizedBox.shrink()
              : _panel(
                  Column(
                    children: [
                      const Text(
                        'Há respostas entregues com correção pendente.',
                      ),
                      TextButton(
                        onPressed: loading ? null : () => _run(_recoverPending),
                        child: const Text('Tentar corrigir novamente'),
                      ),
                    ],
                  ),
                ),
        ),
      if (widget.examMode && recoveryPending)
        _panel(
          Column(
            children: [
              const Text('Há um simulado online salvo neste aparelho.'),
              TextButton(
                onPressed: () => _run(() async {
                  await _restoreDraft();
                }),
                child: const Text('Tentar recuperar'),
              ),
              TextButton(
                onPressed: () async {
                  await _discardDraft();
                  if (mounted && !await draft.exists()) {
                    setState(() => recoveryPending = false);
                  }
                },
                child: const Text('Descartar progresso salvo'),
              ),
            ],
          ),
        ),
      if (widget.examMode &&
          widget.onLocalFallback != null &&
          questions.isEmpty)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: OutlinedButton.icon(
            onPressed: loading ? null : widget.onLocalFallback,
            icon: const Icon(Icons.storage_outlined),
            label: const Text('Usar banco local neste simulado'),
          ),
        ),
      Container(
        padding: const EdgeInsets.all(22),
        margin: const EdgeInsets.only(bottom: 16),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(26),
          gradient: LinearGradient(
            colors: light
                ? const [
                    Color(0xffc7e8fa),
                    Color(0xffdceefa),
                    Color(0xffe3f2fa),
                  ]
                : const [
                    Color(0xff0a4685),
                    Color(0xff073b54),
                    Color(0xff102238),
                  ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          boxShadow: [
            BoxShadow(color: _accent.withValues(alpha: .12), blurRadius: 30),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.auto_awesome, color: accent),
                SizedBox(width: 8),
                Text(
                  'QUEST API V2',
                  style: TextStyle(
                    color: _accent,
                    letterSpacing: 2,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 13),
            Text(
              widget.examMode
                  ? 'Simulado do meu plano'
                  : 'Questões de concursos reais',
              style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 7),
            Text(
              widget.examMode
                  ? 'Matéria do seu plano em todas as bancas. Confira o custo antes de iniciar.'
                  : 'Filtre por banca e matéria. O custo aparece antes de buscar questões com gabarito.',
              style: TextStyle(color: soft),
            ),
          ],
        ),
      ),
      if (error != null)
        _panel(
          Row(
            children: [
              const Icon(Icons.error_outline, color: Colors.orangeAccent),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  error!,
                  style: const TextStyle(color: Colors.orangeAccent),
                ),
              ),
            ],
          ),
        ),
      if (loading)
        const Padding(
          padding: EdgeInsets.only(bottom: 14),
          child: LinearProgressIndicator(),
        ),
      if (!hasKey) ...[
        _panel(
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Conecte sua conta',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              Text(
                'Crie sua conta no site da Quest API e gere sua própria chave no painel. Ela fica protegida neste aparelho.',
                style: TextStyle(color: soft),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: loading ? null : _configureKey,
                icon: const Icon(Icons.key),
                label: const Text('Configurar chave'),
              ),
              TextButton.icon(
                onPressed: () => launchUrl(
                  Uri.parse('https://quest.api.br/'),
                  mode: LaunchMode.externalApplication,
                ),
                icon: const Icon(Icons.open_in_new),
                label: const Text('Criar minha chave no site da Quest API'),
              ),
            ],
          ),
        ),
      ] else ...[
        _panel(
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Questões do meu plano',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              Text(
                'Escolhe uma matéria do cronograma e, se existir, o assunto exato. O simulado automático consulta todas as bancas.',
                style: TextStyle(color: soft),
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: loading || widget.planSlots.isEmpty
                    ? null
                    : _useMyPlan,
                icon: const Icon(Icons.auto_awesome),
                label: const Text('Preparar treino do meu plano'),
              ),
              if (matter != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    'Selecionado: $matter${topic == null ? '' : ' · $topic'}',
                    style: const TextStyle(color: _accent),
                  ),
                ),
              if (planTopicNotice != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(planTopicNotice!, style: TextStyle(color: soft)),
                ),
            ],
          ),
        ),
        _panel(
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.verified_user_outlined,
                    color: Color(0xff6be4b3),
                  ),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'Chave guardada neste celular',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Remover chave',
                    onPressed: loading ? null : _removeKey,
                    icon: const Icon(Icons.key_off_outlined),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                balance == null
                    ? 'Cota ainda não consultada'
                    : balance!.unlimited
                    ? 'Plano sem limite de créditos'
                    : '${balance!.remaining} créditos restantes · ${balance!.used} usados',
                style: TextStyle(color: soft),
              ),
              TextButton.icon(
                onPressed: loading ? null : _quota,
                icon: const Icon(Icons.refresh),
                label: const Text('Consultar cota (grátis)'),
              ),
            ],
          ),
        ),
        _panel(
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '1  Escolha os filtros',
                style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 15),
              _searchRow(bankSearch, 'Buscar banca (ex.: FCC)', _fetchBanks),
              if (banks.isNotEmpty) ...[
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  key: ValueKey('bank-${banks.join('|')}'),
                  initialValue: bank,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Banca oficial'),
                  items: banks
                      .map(
                        (name) => DropdownMenuItem(
                          value: name,
                          child: Text(name, overflow: TextOverflow.ellipsis),
                        ),
                      )
                      .toList(),
                  onChanged: (value) {
                    setState(() => bank = value);
                    _filtersChanged();
                  },
                ),
              ],
              const SizedBox(height: 14),
              _searchRow(
                matterSearch,
                'Buscar matéria (opcional)',
                _fetchMatters,
              ),
              if (matters.isNotEmpty) ...[
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  key: ValueKey('matter-${matters.join('|')}'),
                  initialValue: matter,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Matéria oficial',
                  ),
                  items: matters
                      .map(
                        (name) => DropdownMenuItem(
                          value: name,
                          child: Text(name, overflow: TextOverflow.ellipsis),
                        ),
                      )
                      .toList(),
                  onChanged: (value) {
                    setState(() {
                      matter = value;
                      topic = null;
                      topics = [];
                    });
                    _filtersChanged();
                  },
                ),
              ],
              if (matter != null) ...[
                const SizedBox(height: 14),
                _searchRow(
                  topicSearch,
                  'Buscar assunto (opcional)',
                  _fetchTopics,
                ),
                if (topics.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    key: ValueKey('topic-${topics.join('|')}'),
                    initialValue: topic,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Assunto oficial',
                    ),
                    items: topics
                        .map(
                          (name) => DropdownMenuItem(
                            value: name,
                            child: Text(name, overflow: TextOverflow.ellipsis),
                          ),
                        )
                        .toList(),
                    onChanged: (value) {
                      setState(() => topic = value);
                      _filtersChanged();
                    },
                  ),
                ],
              ],
              const SizedBox(height: 14),
              TextFormField(
                initialValue: year ?? '',
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Ano da prova (opcional)',
                  prefixIcon: Icon(Icons.event),
                ),
                onChanged: (value) {
                  setState(() {
                    year = value.trim().isEmpty ? null : value.trim();
                    _filtersChanged();
                  });
                },
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                children: [5, 10, 20, 30, 45, 50, 70]
                    .map(
                      (number) => ChoiceChip(
                        label: Text('$number questões'),
                        selected: wanted == number,
                        onSelected: (_) {
                          setState(() => wanted = number);
                          _filtersChanged();
                        },
                      ),
                    )
                    .toList(),
              ),
            ],
          ),
        ),
        _panel(
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '2  Confira o custo',
                style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              Text(
                'A busca traz enunciados sem gabarito. Ao corrigir, cada gabarito consultado também consome créditos. O valor máximo inclui ambos.',
                style: TextStyle(color: soft),
              ),
              const SizedBox(height: 14),
              FilledButton.tonalIcon(
                onPressed: loading || bank == null ? null : () => _quote(),
                icon: const Icon(Icons.calculate_outlined),
                label: const Text('Ver estimativa grátis'),
              ),
              if (estimate != null) ...[
                const SizedBox(height: 16),
                Text(
                  'Até ${estimate!.count} questões · no máximo ${estimate!.maximumCost} créditos',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    color: _accent,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  'O valor real depende de quantas questões a API devolver.',
                  style: TextStyle(color: soft),
                ),
                const SizedBox(height: 13),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: loading ? null : _search,
                    icon: const Icon(Icons.search),
                    label: Text(
                      nextPage
                          ? 'Buscar próxima página'
                          : 'Buscar questões agora',
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        if (questions.isNotEmpty || skipped > 0) ...[
          if (widget.examMode && sessionStartedAt != null)
            _panel(
              Text(
                submitted
                    ? 'Simulado encerrado'
                    : 'Tempo restante: ${_remainingTime()}',
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          _panel(
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Treino temporário',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 6),
                Text(
                  '${questions.length} questões exibidas${skipped > 0 ? ' · $skipped ignoradas por mídia ou gabarito inválido' : ''}.',
                  style: TextStyle(color: soft),
                ),
                const SizedBox(height: 6),
                Text(
                  widget.examMode
                      ? 'O progresso é protegido no aparelho e exige conexão válida para recuperação.'
                      : 'O conteúdo do treino manual fica apenas nesta tela.',
                  style: TextStyle(color: soft),
                ),
              ],
            ),
          ),
          if (submitted)
            GeminiBatchReview(
              questions: [for (final q in questions) (q, answers[q.id])],
            ),
          if (submitted)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Mostrar somente erros e questões em branco'),
              value: errorsOnly,
              onChanged: (value) => setState(() => errorsOnly = value),
            ),
          ...questions
              .asMap()
              .entries
              .where(
                (entry) =>
                    !submitted ||
                    !errorsOnly ||
                    answers[entry.value.id] != entry.value.answer,
              )
              .map((entry) => _questionCard(entry.key, entry.value)),
          if (questions.isNotEmpty && !submitted)
            FilledButton.icon(
              onPressed: _submit,
              icon: const Icon(Icons.fact_check_outlined),
              label: const Text('Corrigir treino'),
            ),
          if (questions.isNotEmpty && submitted)
            _panel(
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${questions.where((q) => answers[q.id] == q.answer).length} de ${questions.length} acertos',
                    style: const TextStyle(
                      fontSize: 21,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  LinearProgressIndicator(
                    value:
                        questions
                            .where((q) => answers[q.id] == q.answer)
                            .length /
                        questions.length,
                  ),
                ],
              ),
            ),
          if (widget.examMode && submitted && widget.onNewExam != null)
            FilledButton.icon(
              onPressed: widget.onNewExam,
              icon: const Icon(Icons.add),
              label: const Text('Configurar novo simulado'),
            ),
          if (hasMore && cursor != null)
            OutlinedButton.icon(
              onPressed: loading ? null : () => _quote(next: true),
              icon: const Icon(Icons.navigate_next),
              label: const Text('Preparar próxima página'),
            ),
        ],
      ],
    ],
  );

  Widget _questionCard(int index, QuestQuestion question) => _panel(
    Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'QUESTÃO ${index + 1}  ·  ${question.subject.isEmpty ? 'Concurso' : question.subject}',
          style: const TextStyle(
            color: _accent,
            fontWeight: FontWeight.bold,
            fontSize: 12,
            letterSpacing: 1,
          ),
        ),
        const SizedBox(height: 10),
        Text(
          question.statement,
          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 14),
        ...question.options.asMap().entries.map((entry) {
          final selected = answers[question.id] == entry.key;
          final correct = submitted && question.answer == entry.key;
          final wrong = submitted && selected && !correct;
          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: InkWell(
              borderRadius: BorderRadius.circular(13),
              onTap: submitted
                  ? null
                  : () {
                      setState(() => answers[question.id] = entry.key);
                      _saveDraft();
                    },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                padding: const EdgeInsets.all(13),
                decoration: BoxDecoration(
                  color: light
                      ? (wrong
                            ? const Color(0xffffd5d5)
                            : correct
                            ? const Color(0xffc9f1df)
                            : selected
                            ? const Color(0xffc7e8fa)
                            : const Color(0xffedf4fa))
                      : wrong
                      ? const Color(0xff632d39)
                      : correct
                      ? const Color(0xff124d3c)
                      : selected
                      ? const Color(0xff164b68)
                      : const Color(0xff1b2c43),
                  borderRadius: BorderRadius.circular(13),
                  border: Border.all(
                    color: wrong
                        ? Colors.redAccent
                        : correct
                        ? const Color(0xff6be4b3)
                        : selected
                        ? _accent
                        : Colors.white.withValues(alpha: .08),
                  ),
                ),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 14,
                      backgroundColor: correct
                          ? const Color(0xff6be4b3)
                          : selected
                          ? _accent
                          : const Color(0xff30445c),
                      child: Text(
                        String.fromCharCode(65 + entry.key),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    const SizedBox(width: 11),
                    Expanded(child: Text(entry.value)),
                    if (correct)
                      const Icon(
                        Icons.check_circle,
                        color: Color(0xff6be4b3),
                        size: 18,
                      ),
                  ],
                ),
              ),
            ),
          );
        }),
        const SizedBox(height: 7),
        Text(
          question.local
              ? 'Fonte local · ${question.attribution}'
              : 'Fonte: Quest API · ${question.bank} ${question.year} · ${question.organization} ${question.role}',
          style: TextStyle(color: soft, fontSize: 12),
        ),
        if (question.attribution.isNotEmpty)
          Text(
            question.attribution,
            style: TextStyle(color: soft, fontSize: 12),
          ),
        if (question.topic.isNotEmpty)
          Text(
            'Assunto: ${question.topic}',
            style: TextStyle(color: soft, fontSize: 12),
          ),
        if (submitted)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(
              studyExplanation(
                question.options,
                question.answer,
                answers[question.id],
                question.statement,
                question.explanation,
              ),
            ),
          ),
        if (submitted)
          GeminiReviewButton(
            question: question,
            selected: answers[question.id],
          ),
        if (submitted)
          TextButton.icon(
            onPressed: () => _openLessons(question),
            icon: const Icon(Icons.play_circle_outline),
            label: const Text('Buscar aulas no YouTube'),
          ),
      ],
    ),
  );
}
