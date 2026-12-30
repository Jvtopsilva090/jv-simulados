import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart';

import 'models.dart';
import 'subject_filter.dart';

class LocalRepository {
  LocalRepository({this.databasePath});
  final String? databasePath;
  Database? _database;
  Map<String, dynamic>? _plan;
  Database get db =>
      _database ?? (throw StateError('Banco ainda não inicializado'));

  Future<void> open() async {
    final file =
        databasePath ??
        path.join(await getDatabasesPath(), 'jv-simulados-android.db');
    _database = await openDatabase(
      file,
      version: 7,
      onConfigure: (database) async {
        await database.execute('PRAGMA foreign_keys=ON');
      },
      onCreate: (database, version) async {
        await database.execute(
          'CREATE TABLE questions(id INTEGER PRIMARY KEY AUTOINCREMENT, subject TEXT NOT NULL, topic TEXT NOT NULL, statement TEXT NOT NULL, options_json TEXT NOT NULL, answer_index INTEGER NOT NULL, explanation TEXT NOT NULL DEFAULT \'\', video_url TEXT NOT NULL DEFAULT \'\', source TEXT NOT NULL, source_ref TEXT NOT NULL UNIQUE, difficulty INTEGER, verified INTEGER NOT NULL DEFAULT 0 CHECK(verified IN (0,1)))',
        );
        await database.execute(
          'CREATE INDEX idx_questions_subject ON questions(subject,topic,verified)',
        );
        await database.execute(
          'CREATE TABLE exams(id INTEGER PRIMARY KEY AUTOINCREMENT, started_at TEXT NOT NULL, deadline TEXT NOT NULL, finished_at TEXT, status TEXT NOT NULL CHECK(status IN (\'ACTIVE\',\'FINISHED\')), mode TEXT NOT NULL, duration_minutes INTEGER NOT NULL)',
        );
        await database.execute(
          'CREATE TABLE exam_items(exam_id INTEGER NOT NULL REFERENCES exams(id), position INTEGER NOT NULL, question_id INTEGER NOT NULL REFERENCES questions(id), correct_snapshot INTEGER NOT NULL, selected INTEGER, marked INTEGER NOT NULL DEFAULT 0, answered_at TEXT, PRIMARY KEY(exam_id,position), UNIQUE(exam_id,question_id))',
        );
        await database.execute(
          'CREATE INDEX idx_exam_items_question ON exam_items(question_id)',
        );
        await database.execute(
          'CREATE TABLE review_schedule(question_id INTEGER PRIMARY KEY REFERENCES questions(id), stage INTEGER NOT NULL, due_at TEXT, last_result TEXT NOT NULL)',
        );
        await database.execute(
          'CREATE TABLE study_slots(id INTEGER PRIMARY KEY AUTOINCREMENT, week_index INTEGER NOT NULL, day_index INTEGER NOT NULL, slot_index INTEGER NOT NULL, subject TEXT NOT NULL, topic TEXT NOT NULL, completed_minutes INTEGER NOT NULL DEFAULT 0, UNIQUE(week_index,day_index,slot_index))',
        );
        await database.execute(
          'CREATE TABLE online_sessions(id INTEGER PRIMARY KEY AUTOINCREMENT, finished_at TEXT NOT NULL, used_seconds INTEGER NOT NULL, correct_count INTEGER NOT NULL, question_count INTEGER NOT NULL, started_at TEXT)',
        );
        await database.execute(
          'CREATE TABLE essay_attempts(id INTEGER PRIMARY KEY AUTOINCREMENT, created_at TEXT NOT NULL, prompt TEXT NOT NULL, response TEXT NOT NULL, scores_json TEXT NOT NULL, estimate INTEGER NOT NULL)',
        );
        await database.execute(
          'CREATE TABLE essay_settings(key TEXT PRIMARY KEY, value TEXT NOT NULL)',
        );
        await database.execute(
          'CREATE TABLE favorite_questions(question_id INTEGER PRIMARY KEY REFERENCES questions(id))',
        );
        await database.execute(
          'CREATE TABLE app_settings(key TEXT PRIMARY KEY, value TEXT NOT NULL)',
        );
      },
      onUpgrade: (database, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await database.execute(
            "ALTER TABLE questions ADD COLUMN video_url TEXT NOT NULL DEFAULT ''",
          );
        }
        if (oldVersion < 3) {
          await database.execute(
            'CREATE TABLE IF NOT EXISTS online_sessions(id INTEGER PRIMARY KEY AUTOINCREMENT, finished_at TEXT NOT NULL, used_seconds INTEGER NOT NULL, correct_count INTEGER NOT NULL, question_count INTEGER NOT NULL)',
          );
        }
        if (oldVersion < 4) {
          await database.execute(
            'CREATE TABLE IF NOT EXISTS essay_attempts(id INTEGER PRIMARY KEY AUTOINCREMENT, created_at TEXT NOT NULL, prompt TEXT NOT NULL, response TEXT NOT NULL, scores_json TEXT NOT NULL, estimate INTEGER NOT NULL)',
          );
          await database.execute(
            'CREATE TABLE IF NOT EXISTS essay_settings(key TEXT PRIMARY KEY, value TEXT NOT NULL)',
          );
        }
        if (oldVersion < 5) {
          await database.execute(
            'CREATE TABLE IF NOT EXISTS favorite_questions(question_id INTEGER PRIMARY KEY REFERENCES questions(id))',
          );
        }
        if (oldVersion < 6) {
          await database.execute(
            'CREATE TABLE IF NOT EXISTS app_settings(key TEXT PRIMARY KEY, value TEXT NOT NULL)',
          );
        }
        if (oldVersion < 7) {
          await database.execute(
            'ALTER TABLE online_sessions ADD COLUMN started_at TEXT',
          );
        }
      },
    );
    await db.execute(
      'CREATE TABLE IF NOT EXISTS online_result_metrics(started_at TEXT PRIMARY KEY, wrong_count INTEGER NOT NULL, blank_count INTEGER NOT NULL)',
    );
    await db.rawInsert(
      "INSERT OR IGNORE INTO app_settings(key,value) SELECT 'legacy_plan_enabled_v1', CASE WHEN EXISTS(SELECT 1 FROM study_slots) THEN '1' ELSE '0' END",
    );
    await _seedIfEmpty();
    await db.execute(
      'CREATE TABLE IF NOT EXISTS mixed_used_questions(question_id INTEGER PRIMARY KEY REFERENCES questions(id))',
    );
    await _backfillMarkedReviews();
    _plan = await personalPlan();
  }

  Future<void> _backfillMarkedReviews() async {
    await db.rawInsert(
      "INSERT OR IGNORE INTO review_schedule(question_id,stage,due_at,last_result) "
      "SELECT i.question_id,1,MIN(e.finished_at),'MARKED' "
      "FROM exam_items i JOIN exams e ON e.id=i.exam_id "
      "WHERE e.status='FINISHED' AND i.marked=1 "
      "GROUP BY i.question_id",
    );
  }

  Future<void> _seedIfEmpty() async {
    final count =
        Sqflite.firstIntValue(
          await db.rawQuery('SELECT COUNT(*) FROM questions'),
        ) ??
        0;
    if (count == 0) {
      final explanations = <String, String>{};
      for (final line in const LineSplitter().convert(
        await rootBundle.loadString('assets/demo-explanations.txt'),
      )) {
        final separator = line.indexOf('|');
        if (separator > 0 && !line.startsWith('#')) {
          explanations[line.substring(0, separator)] = line.substring(
            separator + 1,
          );
        }
      }
      final lines = const LineSplitter().convert(
        await rootBundle.loadString('assets/demo-questions.txt'),
      );
      await db.transaction((transaction) async {
        var number = 0;
        for (final line in lines) {
          if (line.isEmpty || line.startsWith('#')) continue;
          final fields = line.split('|');
          if (fields.length != 8) {
            throw FormatException(
              'Questão demonstrativa inválida: ${number + 1}',
            );
          }
          final reference = 'demo-${++number}';
          await transaction.insert('questions', {
            'subject': fields[0],
            'topic': fields[1],
            'statement': fields[2],
            'options_json': jsonEncode(fields.sublist(3, 7)),
            'answer_index': int.parse(fields[7]),
            'explanation': explanations[reference] ?? '',
            'source': 'Autoral demonstrativa',
            'source_ref': reference,
            'verified': 1,
          });
        }
      });
    }
    final slots =
        Sqflite.firstIntValue(
          await db.rawQuery('SELECT COUNT(*) FROM study_slots'),
        ) ??
        0;
    if (slots == 0) await _seedSchedule();
  }

  Future<void> _seedSchedule() async {
    const subjects = [
      ['Português', 'Engenharia de Software'],
      ['Matemática e Raciocínio Lógico', 'Banco de Dados'],
      ['Legislação Institucional', 'Segurança da Informação'],
      [
        'Desenvolvimento de Sistemas',
        'Inteligência Artificial e sistemas agentivos',
      ],
      ['Redes e Sistemas Operacionais', 'Governança de TI ou Legislação de TI'],
      [
        'Questões e revisão semanal',
        'Estudo de caso discursivo e inglês técnico',
      ],
    ];
    const topics = [
      [
        'Interpretação,Coesão,Pontuação,Concordância,Crase',
        'Requisitos,Testes,Versionamento,Ágil,Arquitetura',
      ],
      [
        'Porcentagem,Proporção,Lógica,Sequências,Probabilidade',
        'SQL,Chaves,Transações,Normalização,Índices',
      ],
      [
        'Lei Orgânica,Regimento Interno,Ética',
        'Autenticação,Autorização,Senhas,Backups,Criptografia',
      ],
      [
        'Java,APIs,Testes de integração',
        'Fundamentos de IA,Agentes,Ética em IA',
      ],
      ['Redes,Sistemas Operacionais', 'Governança,Legislação de TI'],
      ['Revisão semanal,Questões comentadas', 'Estudo de caso,Inglês técnico'],
    ];
    await db.transaction((transaction) async {
      for (var week = 0; week < 11; week++) {
        for (var day = 0; day < 6; day++) {
          for (var slot = 0; slot < 2; slot++) {
            final cycle = topics[day][slot].split(',');
            await transaction.insert('study_slots', {
              'week_index': week,
              'day_index': day + 1,
              'slot_index': slot + 1,
              'subject': subjects[day][slot],
              'topic': cycle[week % cycle.length],
            });
          }
        }
      }
    });
  }

  Future<bool> legacyPlan() async {
    final rows = await db.query(
      'app_settings',
      where: 'key=?',
      whereArgs: ['legacy_plan_enabled_v1'],
    );
    return rows.isNotEmpty && rows.single['value'] == '1';
  }

  Future<bool> hasSavedPersonalPlan() async {
    final rows = await db.query(
      'app_settings',
      where: 'key=?',
      whereArgs: ['personal_plan_v1'],
    );
    return rows.isNotEmpty;
  }

  Future<void> setPlanMode(String mode) async {
    if (!['legacy', 'personal'].contains(mode)) {
      throw ArgumentError('Modo inválido.');
    }
    await db.insert('app_settings', {
      'key': 'personal_plan_mode_v1',
      'value': mode,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    _plan = await personalPlan();
  }

  Future<Map<String, dynamic>?> personalPlan() async {
    final mode = await db.query(
      'app_settings',
      where: 'key=?',
      whereArgs: ['personal_plan_mode_v1'],
    );
    if (mode.isNotEmpty && mode.single['value'] == 'legacy') return null;
    final rows = await db.query(
      'app_settings',
      where: 'key=?',
      whereArgs: ['personal_plan_v1'],
    );
    if (rows.isEmpty) return null;
    return jsonDecode(rows.single['value'] as String) as Map<String, dynamic>;
  }

  Future<void> savePersonalPlan(Map<String, dynamic> plan) async {
    final start = DateTime.tryParse(plan['start'] as String? ?? '');
    final days = (plan['days'] as List?)?.cast<int>();
    final topics = plan['topics'] as List?;
    if (start == null ||
        start.weekday != 1 ||
        start.year < 2000 ||
        start.year > 2100 ||
        (plan['name'] as String? ?? '').trim().isEmpty ||
        (plan['name'] as String).length > 120 ||
        plan['weeks'] is! int ||
        plan['weeks'] < 1 ||
        plan['weeks'] > 52 ||
        plan['minutes'] is! int ||
        plan['minutes'] < 15 ||
        plan['minutes'] > 480 ||
        days == null ||
        days.isEmpty ||
        days.toSet().length != days.length ||
        days.any((d) => d < 1 || d > 7) ||
        topics == null ||
        topics.isEmpty ||
        topics.length > 100 ||
        topics.any(
          (t) =>
              t is! Map ||
              t['subject'] is! String ||
              t['topic'] is! String ||
              (t['subject'] as String).trim().isEmpty ||
              (t['subject'] as String).length > 120 ||
              (t['topic'] as String).trim().isEmpty ||
              (t['topic'] as String).length > 180,
        )) {
      throw ArgumentError(
        'Confira o nome, início na segunda-feira, semanas, dias e assuntos.',
      );
    }
    await db.insert('app_settings', {
      'key': 'personal_plan_v1',
      'value': jsonEncode(plan),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    await setPlanMode('personal');
    _plan = Map<String, dynamic>.from(plan);
  }

  Future<List<StudySlot>> _personalSlots(
    Map<String, dynamic> plan,
    int week,
  ) async {
    if (week < 0 || week >= (plan['weeks'] as int)) {
      throw ArgumentError('Semana fora do plano.');
    }
    final start = DateTime.parse(plan['start'] as String);
    final days = (plan['days'] as List).cast<int>().toList()..sort();
    final topics = plan['topics'] as List;
    final result = <StudySlot>[];
    for (var i = 0; i < days.length; i++) {
      final day = days[i];
      final date = DateTime(
        start.year,
        start.month,
        start.day + week * 7 + day - 1,
      );
      final topic = topics[(week * days.length + i) % topics.length] as Map;
      final subjectName = topic['subject'] as String;
      final topicName = topic['topic'] as String;
      final key =
          'personal_progress_v1:${jsonEncode([date.toIso8601String().substring(0, 10), subjectName, topicName])}';
      final rows = await db.query(
        'app_settings',
        where: 'key=?',
        whereArgs: [key],
      );
      result.add(
        StudySlot(
          id: -1 - week * 7 - day,
          week: week,
          day: day,
          slot: 1,
          subject: subjectName,
          topic: topicName,
          completedMinutes: rows.isEmpty
              ? 0
              : int.tryParse(rows.single['value'] as String) ?? 0,
          actualDate: date,
        ),
      );
    }
    return result;
  }

  int currentWeek([DateTime? date]) {
    final now = date ?? DateTime.now();
    final today = DateTime.utc(now.year, now.month, now.day);
    final start = _plan == null
        ? DateTime.utc(2026, 11, 2)
        : DateTime.parse(_plan!['start'] as String).toUtc();
    return ((today.difference(start).inDays / 7).floor()).clamp(
      0,
      (_plan?['weeks'] as int? ?? 11) - 1,
    );
  }

  Future<List<StudyQuestion>> questions({
    String? subject,
    bool verifiedOnly = true,
  }) async {
    final conditions = <String>[];
    final args = <Object?>[];
    if (verifiedOnly) conditions.add('verified=1');
    if (subject != null && subject != 'Todas') {
      conditions.add('subject=?');
      args.add(subject);
    }
    final where = conditions.isEmpty ? '' : 'WHERE ${conditions.join(' AND ')}';
    final rows = await db.rawQuery(
      'SELECT * FROM questions $where ORDER BY id',
      args,
    );
    return rows.map(StudyQuestion.fromRow).toList();
  }

  Future<Set<int>> favoriteQuestionIds() async {
    final rows = await db.query('favorite_questions', columns: ['question_id']);
    return rows.map((row) => row['question_id'] as int).toSet();
  }

  Future<int> dailyGoalMinutes() async {
    final rows = await db.query(
      'app_settings',
      columns: ['value'],
      where: 'key=?',
      whereArgs: ['daily_goal_minutes'],
    );
    final value = rows.isEmpty
        ? null
        : int.tryParse(rows.single['value'] as String);
    return value != null && value >= 0 && value <= 480 ? value : 60;
  }

  Future<String> updateChannel() async {
    final rows = await db.query(
      'app_settings',
      where: 'key=?',
      whereArgs: ['update_channel'],
    );
    return rows.isNotEmpty && rows.single['value'] == 'stable'
        ? 'stable'
        : 'beta';
  }

  Future<void> saveUpdateChannel(String channel) async {
    if (!['beta', 'stable'].contains(channel)) {
      throw ArgumentError('Canal inválido.');
    }
    await db.insert('app_settings', {
      'key': 'update_channel',
      'value': channel,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<bool> lightTheme() async {
    final rows = await db.query(
      'app_settings',
      columns: ['value'],
      where: 'key=?',
      whereArgs: ['light_theme'],
    );
    return rows.isNotEmpty && rows.single['value'] == '1';
  }

  Future<bool> hasExamDate() async {
    final rows = await db.query(
      'app_settings',
      where: 'key=?',
      whereArgs: ['exam_date'],
    );
    return (rows.isNotEmpty &&
            DateTime.tryParse(rows.single['value'] as String) != null) ||
        await legacyPlan();
  }

  Future<DateTime> examDate() async {
    final rows = await db.query(
      'app_settings',
      columns: ['value'],
      where: 'key=?',
      whereArgs: ['exam_date'],
    );
    final value = rows.isEmpty
        ? null
        : DateTime.tryParse(rows.single['value'] as String);
    return value != null && value.year >= 2000 && value.year <= 2100
        ? DateTime(value.year, value.month, value.day)
        : await legacyPlan()
        ? DateTime(2027, 1, 17)
        : DateTime.now();
  }

  Future<void> saveExamDate(DateTime date) async {
    final value = DateTime(date.year, date.month, date.day);
    if (value.year < 2000 || value.year > 2100) {
      throw ArgumentError('Data da prova fora do intervalo permitido.');
    }
    await db.insert('app_settings', {
      'key': 'exam_date',
      'value':
          '${value.year.toString().padLeft(4, '0')}-${value.month.toString().padLeft(2, '0')}-${value.day.toString().padLeft(2, '0')}',
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> saveLightTheme(bool light) async {
    await db.insert('app_settings', {
      'key': 'light_theme',
      'value': light ? '1' : '0',
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> saveDailyGoalMinutes(int minutes) async {
    if (minutes < 0 || minutes > 480) {
      throw ArgumentError('A meta diária deve ficar entre 0 e 480 minutos.');
    }
    await db.insert('app_settings', {
      'key': 'daily_goal_minutes',
      'value': '$minutes',
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<int> todayStudySeconds() async {
    final today = DateTime.now();
    final midnight = DateTime(today.year, today.month, today.day);
    final tomorrow = DateTime(today.year, today.month, today.day + 1);
    final localExamRows = await db.rawQuery(
      "SELECT COALESCE(SUM(MAX(0, (MIN(julianday(finished_at),julianday(started_at)+duration_minutes/1440.0,julianday(?))-MAX(julianday(started_at),julianday(?)))*86400)),0) AS seconds FROM exams WHERE status='FINISHED' AND julianday(finished_at)>julianday(?) AND julianday(started_at)<julianday(?)",
      [
        tomorrow.toUtc().toIso8601String(),
        midnight.toUtc().toIso8601String(),
        midnight.toUtc().toIso8601String(),
        tomorrow.toUtc().toIso8601String(),
      ],
    );
    final onlineRows = await db.rawQuery(
      "SELECT COALESCE(SUM(MAX(0,(MIN(julianday(finished_at),julianday(?))-MAX(COALESCE(julianday(started_at),julianday(finished_at)-used_seconds/86400.0),julianday(?)))*86400)),0) AS seconds FROM online_sessions WHERE julianday(finished_at)>julianday(?) AND COALESCE(julianday(started_at),julianday(finished_at)-used_seconds/86400.0)<julianday(?)",
      [
        tomorrow.toUtc().toIso8601String(),
        midnight.toUtc().toIso8601String(),
        midnight.toUtc().toIso8601String(),
        tomorrow.toUtc().toIso8601String(),
      ],
    );
    var seconds =
        ((localExamRows.single['seconds'] as num?)?.round() ?? 0) +
        ((onlineRows.single['seconds'] as num?)?.round() ?? 0);
    final plan = await personalPlan();
    if (plan != null) {
      final first = DateTime.parse(plan['start'] as String);
      final elapsed = DateTime.utc(
        today.year,
        today.month,
        today.day,
      ).difference(DateTime.utc(first.year, first.month, first.day)).inDays;
      if (elapsed >= 0 && elapsed ~/ 7 < (plan['weeks'] as int)) {
        final slots = await weekSlots(elapsed ~/ 7);
        seconds += slots
            .where((slot) => slot.day == today.weekday)
            .fold<int>(0, (sum, slot) => sum + slot.completedMinutes * 60);
      }
    } else {
      final start = DateTime(2026, 11, 2);
      final end = DateTime(2027, 1, 16, 23, 59, 59);
      if (!today.isBefore(start) && !today.isAfter(end) && today.weekday <= 6) {
        final rows = await db.rawQuery(
          'SELECT COALESCE(SUM(completed_minutes),0) AS minutes FROM study_slots WHERE week_index=? AND day_index=?',
          [currentWeek(today), today.weekday],
        );
        seconds += ((rows.single['minutes'] as num?)?.toInt() ?? 0) * 60;
      }
    }
    return seconds;
  }

  Future<bool> toggleFavorite(int questionId) async {
    final existing = await db.query(
      'favorite_questions',
      where: 'question_id=?',
      whereArgs: [questionId],
      limit: 1,
    );
    if (existing.isNotEmpty) {
      await db.delete(
        'favorite_questions',
        where: 'question_id=?',
        whereArgs: [questionId],
      );
      return false;
    }
    await db.insert('favorite_questions', {'question_id': questionId});
    return true;
  }

  Future<List<String>> subjects() async {
    final rows = await db.rawQuery(
      'SELECT DISTINCT subject FROM questions WHERE verified=1 ORDER BY subject',
    );
    return rows.map((row) => row['subject'] as String).toList();
  }

  Future<Set<int>> usedQuestionIds() async {
    final rows = await db.rawQuery(
      "SELECT DISTINCT i.question_id FROM exam_items i JOIN exams e ON e.id=i.exam_id WHERE e.status='FINISHED' UNION SELECT question_id FROM mixed_used_questions",
    );
    return rows.map((row) => row['question_id'] as int).toSet();
  }

  /// Record local items from a mixed session without copying API content.
  Future<void> recordMixedLocalAnswers(Map<int, (int?, bool)> answers) async {
    await db.transaction((tx) async {
      for (final entry in answers.entries) {
        final id = entry.key;
        final rows = await tx.query(
          'questions',
          columns: ['answer_index'],
          where: 'id=? AND verified=1',
          whereArgs: [id],
        );
        if (rows.isEmpty) continue;
        final (answer, marked) = entry.value;
        final wrong = answer != null && answer != rows.single['answer_index'];
        if (wrong || marked) {
          final now = DateTime.now().toUtc();
          await tx.insert('review_schedule', {
            'question_id': id,
            'stage': 1,
            'due_at': (wrong ? now.add(const Duration(days: 1)) : now)
                .toIso8601String(),
            'last_result': wrong ? 'WRONG' : 'MARKED',
          }, conflictAlgorithm: ConflictAlgorithm.replace);
        }
        await tx.insert('mixed_used_questions', {
          'question_id': id,
        }, conflictAlgorithm: ConflictAlgorithm.ignore);
      }
    });
  }

  Future<List<StudyQuestion>> eligibleQuestions({
    required String mode,
    String subject = 'Todas',
    int week = 0,
    int difficulty = 0,
    bool repeat = false,
  }) async {
    var pool = (await questions())
        .where((q) => matchesLocalSubject(subject, q.subject, q.topic))
        .toList();
    if (difficulty > 0) {
      pool = pool
          .where((question) => question.difficulty == difficulty)
          .toList();
    }
    if (mode == 'weekly') {
      final slots = await weekSlots(week);
      pool = pool
          .where(
            (question) => slots.any(
              (slot) =>
                  matchesLocalSubject(
                    slot.subject,
                    question.subject,
                    question.topic,
                  ) &&
                  normalizeSubject(slot.topic) ==
                      normalizeSubject(question.topic),
            ),
          )
          .toList();
    }
    if (mode == 'review') {
      final rows = await db.query(
        'review_schedule',
        columns: ['question_id'],
        where: 'stage>0',
      );
      final reviewIds = rows.map((row) => row['question_id'] as int).toSet();
      pool = pool.where((question) => reviewIds.contains(question.id)).toList();
    } else if (!repeat) {
      final used = await usedQuestionIds();
      pool = pool.where((question) => !used.contains(question.id)).toList();
    }
    return pool;
  }

  static List<StudyQuestion> proportionalSample(
    List<StudyQuestion> pool,
    int count,
    Random random,
  ) {
    final groups = <String, List<StudyQuestion>>{};
    for (final question in pool) {
      groups.putIfAbsent(question.subject, () => []).add(question);
    }
    final quota = <String, int>{};
    var assigned = 0;
    for (final entry in groups.entries) {
      final base = count * entry.value.length ~/ pool.length;
      quota[entry.key] = base;
      assigned += base;
    }
    final priority = groups.keys.toList()
      ..sort((a, b) {
        final remainderA = count * groups[a]!.length % pool.length;
        final remainderB = count * groups[b]!.length % pool.length;
        final order = remainderB.compareTo(remainderA);
        return order == 0 ? a.compareTo(b) : order;
      });
    for (var index = 0; index < count - assigned; index++) {
      quota[priority[index]] = quota[priority[index]]! + 1;
    }
    final chosen = <StudyQuestion>[];
    for (final entry in groups.entries) {
      entry.value.shuffle(random);
      chosen.addAll(entry.value.take(quota[entry.key]!));
    }
    chosen.shuffle(random);
    return chosen;
  }

  Future<ExamSession> startExam({
    required int count,
    required int minutes,
    required String mode,
    String subject = 'Todas',
    int week = 0,
    int difficulty = 0,
    bool repeat = false,
    bool proportional = true,
  }) async {
    if (count < 1 || count > 500 || minutes < 1 || minutes > 180) {
      throw ArgumentError('Quantidade ou duração inválida.');
    }
    if (await activeExam() != null) {
      throw StateError('Já existe um simulado em andamento.');
    }
    final pool = await eligibleQuestions(
      mode: mode,
      subject: subject,
      week: week,
      difficulty: difficulty,
      repeat: repeat,
    );
    if (pool.length < count) {
      throw StateError(
        'Há somente ${pool.length} questões elegíveis. Ajuste a quantidade.',
      );
    }
    final random = Random.secure();
    final selected = proportional && mode != 'review' && subject == 'Todas'
        ? proportionalSample(pool, count, random)
        : (pool..shuffle(random)).take(count).toList();
    final now = DateTime.now().toUtc();
    final id = await db.transaction((transaction) async {
      final examId = await transaction.insert('exams', {
        'started_at': now.toIso8601String(),
        'deadline': now.add(Duration(minutes: minutes)).toIso8601String(),
        'status': 'ACTIVE',
        'mode': mode.toUpperCase(),
        'duration_minutes': minutes,
      });
      for (var index = 0; index < selected.length; index++) {
        await transaction.insert('exam_items', {
          'exam_id': examId,
          'position': index,
          'question_id': selected[index].id,
          'correct_snapshot': selected[index].answer,
        });
      }
      return examId;
    });
    return (await loadExam(id))!;
  }

  Future<ExamSession?> activeExam() async {
    final rows = await db.query(
      'exams',
      columns: ['id'],
      where: "status='ACTIVE'",
      orderBy: 'id DESC',
      limit: 1,
    );
    if (rows.isEmpty) return null;
    final exam = await loadExam(rows.first['id'] as int);
    if (exam != null && exam.remaining == Duration.zero) {
      await finishExam(exam.id);
      return null;
    }
    return exam;
  }

  Future<ExamSession?> loadExam(int id) async {
    final rows = await db.query(
      'exams',
      where: 'id=?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    final row = rows.first;
    final items = await db.rawQuery(
      'SELECT i.position,i.correct_snapshot,i.selected,i.marked,q.* FROM exam_items i JOIN questions q ON q.id=i.question_id WHERE i.exam_id=? ORDER BY i.position',
      [id],
    );
    return ExamSession(
      id: id,
      startedAt: DateTime.parse(row['started_at'] as String),
      deadline: DateTime.parse(row['deadline'] as String),
      status: row['status'] as String,
      mode: row['mode'] as String,
      items: items
          .map(
            (item) => ExamQuestion(
              position: item['position'] as int,
              question: StudyQuestion.fromRow(item),
              correctAnswer: item['correct_snapshot'] as int,
              selected: item['selected'] as int?,
              marked: (item['marked'] as int) == 1,
            ),
          )
          .toList(),
    );
  }

  Future<ExamSession> saveAnswer(
    int examId,
    int questionId,
    int? answer,
    bool marked,
  ) async {
    await db.transaction((transaction) async {
      final rows = await transaction.query(
        'exams',
        columns: ['status', 'deadline'],
        where: 'id=?',
        whereArgs: [examId],
      );
      if (rows.isEmpty || rows.first['status'] != 'ACTIVE') {
        throw StateError('Simulado encerrado.');
      }
      if (!DateTime.parse(
        rows.first['deadline'] as String,
      ).isAfter(DateTime.now())) {
        throw StateError('Tempo esgotado.');
      }
      final item = await transaction.rawQuery(
        'SELECT q.options_json FROM exam_items i JOIN questions q ON q.id=i.question_id WHERE i.exam_id=? AND i.question_id=?',
        [examId, questionId],
      );
      if (item.isEmpty) {
        throw StateError('Questão não pertence a este simulado.');
      }
      final options = jsonDecode(item.single['options_json'] as String) as List;
      if (answer != null && (answer < 0 || answer >= options.length)) {
        throw ArgumentError('Alternativa inválida.');
      }
      final changed = await transaction.update(
        'exam_items',
        {
          'selected': answer,
          'marked': marked ? 1 : 0,
          'answered_at': answer == null
              ? null
              : DateTime.now().toUtc().toIso8601String(),
        },
        where: 'exam_id=? AND question_id=?',
        whereArgs: [examId, questionId],
      );
      if (changed != 1) {
        throw StateError('Questão não pertence a este simulado.');
      }
    });
    return (await loadExam(examId))!;
  }

  Future<void> finishExam(int id) async {
    await db.transaction((transaction) async {
      final rows = await transaction.query(
        'exams',
        columns: ['status', 'mode', 'deadline'],
        where: 'id=?',
        whereArgs: [id],
      );
      if (rows.isEmpty) throw StateError('Simulado não encontrado.');
      if (rows.first['status'] == 'FINISHED') return;
      final current = DateTime.now().toUtc();
      final deadline = DateTime.parse(rows.first['deadline'] as String).toUtc();
      final now = current.isAfter(deadline) ? deadline : current;
      await transaction.update(
        'exams',
        {'status': 'FINISHED', 'finished_at': now.toIso8601String()},
        where: 'id=? AND status=\'ACTIVE\'',
        whereArgs: [id],
      );
      final items = await transaction.query(
        'exam_items',
        columns: ['question_id', 'correct_snapshot', 'selected', 'marked'],
        where: 'exam_id=?',
        whereArgs: [id],
      );
      for (final item in items) {
        final selected = item['selected'] as int?;
        final questionId = item['question_id'] as int;
        final marked = item['marked'] == 1;
        if (selected != null && selected != item['correct_snapshot']) {
          await transaction.insert('review_schedule', {
            'question_id': questionId,
            'stage': 1,
            'due_at': now.add(const Duration(days: 1)).toIso8601String(),
            'last_result': 'WRONG',
          }, conflictAlgorithm: ConflictAlgorithm.replace);
        } else if (rows.first['mode'] == 'REVIEW' && selected != null) {
          final review = await transaction.query(
            'review_schedule',
            where: 'question_id=?',
            whereArgs: [questionId],
          );
          if (review.isNotEmpty) {
            final stage = review.first['stage'] as int;
            final next = stage == 1
                ? 7
                : stage == 7
                ? 30
                : 0;
            await transaction.update(
              'review_schedule',
              {
                'stage': next,
                'due_at': next == 0
                    ? null
                    : now.add(Duration(days: next)).toIso8601String(),
                'last_result': 'CORRECT',
              },
              where: 'question_id=?',
              whereArgs: [questionId],
            );
          } else if (marked) {
            await transaction.insert('review_schedule', {
              'question_id': questionId,
              'stage': 1,
              'due_at': now.toIso8601String(),
              'last_result': 'MARKED',
            });
          }
        } else if (marked) {
          await transaction.insert('review_schedule', {
            'question_id': questionId,
            'stage': 1,
            'due_at': now.toIso8601String(),
            'last_result': 'MARKED',
          }, conflictAlgorithm: ConflictAlgorithm.ignore);
        }
      }
    });
  }

  Future<List<ExamSummary>> history() async {
    final exams = await db.query(
      'exams',
      where: "status='FINISHED'",
      orderBy: 'finished_at DESC',
    );
    final result = <ExamSummary>[];
    for (final exam in exams) {
      final id = exam['id'] as int;
      final items = await db.query(
        'exam_items',
        columns: ['selected', 'correct_snapshot'],
        where: 'exam_id=?',
        whereArgs: [id],
      );
      var correct = 0, wrong = 0, blank = 0;
      for (final item in items) {
        final answer = item['selected'] as int?;
        if (answer == null) {
          blank++;
        } else if (answer == item['correct_snapshot']) {
          correct++;
        } else {
          wrong++;
        }
      }
      final start = DateTime.parse(exam['started_at'] as String);
      final finish = DateTime.parse(exam['finished_at'] as String);
      result.add(
        ExamSummary(
          id: id,
          finishedAt: finish,
          correct: correct,
          wrong: wrong,
          blank: blank,
          total: items.length,
          usedSeconds: finish
              .difference(start)
              .inSeconds
              .clamp(0, (exam['duration_minutes'] as int) * 60),
        ),
      );
    }
    return result;
  }

  Future<List<OnlineSessionSummary>> onlineHistory() async {
    final rows = await db.rawQuery(
      'SELECT s.*,m.wrong_count,m.blank_count FROM online_sessions s LEFT JOIN online_result_metrics m ON m.started_at=s.started_at ORDER BY s.finished_at DESC',
    );
    return rows
        .map(
          (row) => OnlineSessionSummary(
            id: row['id'] as int,
            finishedAt: DateTime.parse(row['finished_at'] as String),
            correct: row['correct_count'] as int,
            total: row['question_count'] as int,
            usedSeconds: row['used_seconds'] as int,
            wrong: row['wrong_count'] as int?,
            blank: row['blank_count'] as int?,
          ),
        )
        .toList();
  }

  Future<List<StudySlot>> weekSlots(int week) async {
    final plan = await personalPlan();
    if (plan != null) return _personalSlots(plan, week);
    if (!await legacyPlan()) return [];
    if (week < 0 || week > 10) {
      throw ArgumentError('Semana fora do cronograma.');
    }
    final rows = await db.query(
      'study_slots',
      where: 'week_index=?',
      whereArgs: [week],
      orderBy: 'day_index,slot_index',
    );
    return rows
        .map(
          (row) => StudySlot(
            id: row['id'] as int,
            week: row['week_index'] as int,
            day: row['day_index'] as int,
            slot: row['slot_index'] as int,
            subject: row['subject'] as String,
            topic: row['topic'] as String,
            completedMinutes: row['completed_minutes'] as int,
          ),
        )
        .toList();
  }

  Future<int> studiedMinutes() async =>
      Sqflite.firstIntValue(
        await db.rawQuery(
          'SELECT COALESCE(SUM(completed_minutes),0) FROM study_slots',
        ),
      ) ??
      0;

  Future<int> examStudySeconds() async {
    final rows = await db.rawQuery(
      "SELECT COALESCE(SUM(MAX(0, MIN((julianday(finished_at)-julianday(started_at))*86400, duration_minutes*60))),0) AS seconds FROM exams WHERE status='FINISHED'",
    );
    return (rows.first['seconds'] as num?)?.round() ?? 0;
  }

  Future<int> onlineStudySeconds() async =>
      Sqflite.firstIntValue(
        await db.rawQuery(
          'SELECT COALESCE(SUM(used_seconds),0) FROM online_sessions',
        ),
      ) ??
      0;

  Future<void> recordOnlineSession(
    int seconds,
    int correct,
    int total, {
    DateTime? startedAt,
    int? wrong,
    int? blank,
  }) async {
    if (seconds < 0 || correct < 0 || total < correct) {
      throw ArgumentError('Resumo de treino inválido.');
    }
    final start =
        (startedAt ?? DateTime.now().subtract(Duration(seconds: seconds)))
            .toUtc();
    await db.transaction((tx) async {
      final key = start.toIso8601String();
      final existing = await tx.query(
        'online_sessions',
        where: 'started_at=?',
        whereArgs: [key],
        limit: 1,
      );
      if (existing.isNotEmpty) return;
      await tx.insert('online_sessions', {
        'started_at': key,
        'finished_at': start.add(Duration(seconds: seconds)).toIso8601String(),
        'used_seconds': seconds,
        'correct_count': correct,
        'question_count': total,
      });
      if (wrong != null &&
          blank != null &&
          wrong >= 0 &&
          blank >= 0 &&
          correct + wrong + blank == total) {
        await tx.insert('online_result_metrics', {
          'started_at': key,
          'wrong_count': wrong,
          'blank_count': blank,
        });
      }
    });
  }

  Future<List<int>> essayWeights() async {
    final rows = await db.query(
      'essay_settings',
      where: 'key=?',
      whereArgs: ['weights'],
    );
    if (rows.isEmpty) return [3, 2, 1, 1];
    final values = (jsonDecode(rows.single['value'] as String) as List)
        .map((value) => (value as num).toInt())
        .toList();
    return values.length == 4 ? values : [3, 2, 1, 1];
  }

  Future<void> saveEssayWeights(List<int> weights) async {
    if (weights.length != 4 ||
        weights.any((v) => v < 0 || v > 5) ||
        weights.every((v) => v == 0)) {
      throw ArgumentError(
        'Escolha quatro pesos entre 0 e 5, com algum peso positivo.',
      );
    }
    await db.insert('essay_settings', {
      'key': 'weights',
      'value': jsonEncode(weights),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  static int essayEstimate(List<int> scores, List<int> weights) {
    if (scores.length != 4 ||
        weights.length != 4 ||
        scores.any((v) => v < 0 || v > 5) ||
        weights.any((v) => v < 0 || v > 5) ||
        weights.every((v) => v == 0)) {
      throw ArgumentError('Notas ou pesos inválidos.');
    }
    final earned = List.generate(
      4,
      (i) => scores[i] * weights[i],
    ).reduce((a, b) => a + b);
    return (earned * 100 / (5 * weights.reduce((a, b) => a + b))).round();
  }

  Future<int> saveEssay(
    String prompt,
    String response,
    List<int> scores,
    List<int> weights, {
    bool evaluated = true,
  }) async {
    if (prompt.trim().isEmpty || response.trim().isEmpty) {
      throw ArgumentError('Informe o caso e sua resposta.');
    }
    final estimate = essayEstimate(scores, weights);
    return db.insert('essay_attempts', {
      'created_at': DateTime.now().toUtc().toIso8601String(),
      'prompt': prompt.trim(),
      'response': response.trim(),
      'scores_json': jsonEncode(scores),
      'estimate': evaluated ? estimate : -1,
    });
  }

  Future<List<Map<String, Object?>>> essayAttempts() async =>
      db.query('essay_attempts', orderBy: 'created_at DESC');

  Future<int> importQuestionsJson(String document) async {
    final data = jsonDecode(document);
    if (data is! Map || data['questions'] is! List) {
      throw const FormatException('JSON deve conter uma lista questions.');
    }
    final license = (data['license'] ?? '').toString().trim();
    if (license.isEmpty) {
      throw const FormatException(
        'Informe a licença ou autorização no campo license.',
      );
    }
    final rows = data['questions'] as List;
    if (rows.isEmpty || rows.length > 10000) {
      throw const FormatException(
        'O arquivo deve conter de 1 a 10.000 questões.',
      );
    }
    final checked = <Map<String, Object?>>[];
    final references = <String>{};
    for (var index = 0; index < rows.length; index++) {
      final row = rows[index];
      if (row is! Map) throw FormatException('Questão ${index + 1} inválida.');
      String field(String key) => (row[key] ?? '').toString().trim();
      final subject = field('subject'), topic = field('topic');
      final statement = field('statement'), source = field('source');
      final reference = field('sourceRef');
      final options = row['options'];
      final answer = row['answerIndex'];
      if ([
            subject,
            topic,
            statement,
            source,
            reference,
          ].any((v) => v.isEmpty) ||
          options is! List ||
          options.length < 4 ||
          options.length > 5 ||
          options.any((v) => v is! String || v.trim().isEmpty) ||
          answer is! int ||
          answer < 0 ||
          answer >= options.length ||
          !references.add(reference)) {
        throw FormatException(
          'Questão ${index + 1}: campos, alternativas, gabarito ou referência inválidos.',
        );
      }
      if (source.toLowerCase().contains('quest api') ||
          license.toLowerCase().contains('quest api')) {
        throw const FormatException(
          'O conteúdo da Quest API não pode ser importado para o banco local.',
        );
      }
      checked.add({
        'subject': subject,
        'topic': topic,
        'statement': statement,
        'options_json': jsonEncode(options),
        'answer_index': answer,
        'explanation': field('explanation'),
        'source': '$source · $license',
        'source_ref': reference,
        'verified': 0,
      });
    }
    return db.transaction((transaction) async {
      var inserted = 0;
      for (final row in checked) {
        final id = await transaction.insert(
          'questions',
          row,
          conflictAlgorithm: ConflictAlgorithm.ignore,
        );
        if (id > 0) inserted++;
      }
      return inserted;
    });
  }

  Future<Uint8List> exportStudyBackup() async {
    final directory = await Directory(
      path.dirname(db.path),
    ).createTemp('jv-backup-');
    final target = path.join(directory.path, 'study.db');
    try {
      // VACUUM INTO creates a consistent SQLite snapshot, including committed WAL data.
      await db.execute('VACUUM INTO ?', [target]);
      return await File(target).readAsBytes();
    } finally {
      await directory.delete(recursive: true);
    }
  }

  Future<void> restoreStudyBackup(Uint8List bytes) async {
    if (bytes.length < 100 ||
        bytes.length > 50 * 1024 * 1024 ||
        ascii.decode(bytes.take(16).toList(), allowInvalid: true) !=
            'SQLite format 3\u0000') {
      throw const FormatException(
        'Arquivo SQLite inválido ou maior que 50 MB.',
      );
    }
    final original = db.path;
    final staging = await Directory(
      path.dirname(original),
    ).createTemp('jv-restore-');
    final candidate = path.join(staging.path, 'candidate.db');
    final rollback = path.join(staging.path, 'previous.db');
    var keepRecovery = false;
    try {
      await File(candidate).writeAsBytes(bytes, flush: true);
      final check = await openDatabase(
        candidate,
        readOnly: true,
        singleInstance: false,
      );
      try {
        final integrity = await check.rawQuery('PRAGMA integrity_check');
        final version =
            Sqflite.firstIntValue(
              await check.rawQuery('PRAGMA user_version'),
            ) ??
            0;
        final tables = (await check.rawQuery(
          "SELECT name FROM sqlite_master WHERE type='table'",
        )).map((r) => r['name']).toSet();
        final questionColumns = (await check.rawQuery(
          'PRAGMA table_info(questions)',
        )).map((r) => r['name']).toSet();
        final examColumns = (await check.rawQuery(
          'PRAGMA table_info(exams)',
        )).map((r) => r['name']).toSet();
        if (integrity.first.values.first != 'ok' ||
            version < 4 ||
            version > 7 ||
            !questionColumns.containsAll({
              'subject',
              'topic',
              'options_json',
              'answer_index',
              'verified',
            }) ||
            !examColumns.containsAll({
              'started_at',
              'deadline',
              'duration_minutes',
            }) ||
            !tables.containsAll({
              'questions',
              'exams',
              'exam_items',
              'study_slots',
              'review_schedule',
            })) {
          throw const FormatException('Backup incompatível ou danificado.');
        }
      } finally {
        await check.close();
      }
      final snapshot = await exportStudyBackup();
      await File(rollback).writeAsBytes(snapshot, flush: true);
      final recovery = File(
        path.join(
          path.dirname(original),
          'before-restore-${DateTime.now().microsecondsSinceEpoch}.db',
        ),
      );
      await File(rollback).copy(recovery.path);
      keepRecovery = true;
      await db.close();
      _database = null;
      try {
        await File(candidate).copy(original);
        await open();
      } catch (_) {
        if (_database != null) await db.close();
        _database = null;
        await File(rollback).copy(original);
        await open();
        keepRecovery = false;
        rethrow;
      }
      keepRecovery = false;
    } finally {
      if (!keepRecovery) await staging.delete(recursive: true);
    }
  }

  Future<File?> latestRecoveryBackup() async {
    final directory = Directory(path.dirname(db.path));
    final files = await directory
        .list()
        .where(
          (entry) =>
              entry is File &&
              path.basename(entry.path).startsWith('before-restore-') &&
              entry.path.endsWith('.db'),
        )
        .cast<File>()
        .toList();
    if (files.isEmpty) return null;
    final dated = await Future.wait(
      files.map((file) async => (file, await file.lastModified())),
    );
    dated.sort((a, b) => b.$2.compareTo(a.$2));
    return dated.first.$1;
  }

  Future<void> updateSlot(
    StudySlot slot,
    String subject,
    String topic,
    int minutes,
  ) async {
    if (subject.trim().isEmpty ||
        topic.trim().isEmpty ||
        minutes < 0 ||
        minutes > 480) {
      throw ArgumentError('Confira disciplina, assunto e minutos (0 a 480).');
    }
    if (slot.id < 0) {
      if (subject.trim() != slot.subject || topic.trim() != slot.topic) {
        throw ArgumentError('Edite os assuntos no plano.');
      }
      final key =
          'personal_progress_v1:${jsonEncode([slot.date.toIso8601String().substring(0, 10), slot.subject, slot.topic])}';
      await db.insert('app_settings', {
        'key': key,
        'value': '$minutes',
      }, conflictAlgorithm: ConflictAlgorithm.replace);
      return;
    }
    await db.update(
      'study_slots',
      {
        'subject': subject.trim(),
        'topic': topic.trim(),
        'completed_minutes': minutes,
      },
      where: 'id=?',
      whereArgs: [slot.id],
    );
  }

  Future<List<ReviewItem>> reviews() async {
    final rows = await db.rawQuery(
      'SELECT r.stage,r.due_at,q.* FROM review_schedule r JOIN questions q ON q.id=r.question_id WHERE r.stage>0 ORDER BY r.due_at',
    );
    return rows
        .map(
          (row) => ReviewItem(
            question: StudyQuestion.fromRow(row),
            stage: row['stage'] as int,
            dueAt: row['due_at'] == null
                ? null
                : DateTime.parse(row['due_at'] as String),
          ),
        )
        .toList();
  }

  Future<void> addAuthorial({
    int? id,
    required String subject,
    required String topic,
    required String statement,
    required List<String> options,
    required int answer,
    String explanation = '',
    String videoUrl = '',
    int? difficulty,
  }) async {
    if (difficulty != null && (difficulty < 1 || difficulty > 5)) {
      throw ArgumentError('Dificuldade deve estar entre 1 e 5.');
    }
    if (subject.trim().isEmpty ||
        topic.trim().isEmpty ||
        statement.trim().isEmpty ||
        options.length < 2 ||
        options.length > 10 ||
        answer < 0 ||
        answer >= options.length) {
      throw ArgumentError(
        'Preencha disciplina, assunto, enunciado, alternativas e gabarito.',
      );
    }
    if (options.any((option) => option.trim().isEmpty) ||
        options.map((option) => option.trim().toLowerCase()).toSet().length !=
            options.length) {
      throw ArgumentError(
        'As alternativas precisam ser distintas e não podem ficar vazias.',
      );
    }
    final video = videoUrl.trim();
    if (video.isNotEmpty && !isYouTubeVideoUrl(video)) {
      throw ArgumentError(
        'Use um link HTTPS do YouTube ou deixe o campo vazio.',
      );
    }
    final values = <String, Object?>{
      'subject': subject.trim(),
      'topic': topic.trim(),
      'statement': statement.trim(),
      'options_json': jsonEncode(
        options.map((option) => option.trim()).toList(),
      ),
      'answer_index': answer,
      'explanation': explanation.trim(),
      'video_url': video,
      'verified': 0,
      'difficulty': difficulty,
    };
    await db.transaction((transaction) async {
      if (id != null) {
        final existing = await transaction.rawQuery(
          "SELECT source_ref,(SELECT COUNT(*) FROM exam_items WHERE question_id=questions.id) AS uses FROM questions WHERE id=? AND source='Autoral do usuário'",
          [id],
        );
        if (existing.isEmpty ||
            !(existing.single['source_ref'] as String).startsWith(
              'authorial:',
            )) {
          throw StateError('Questão autoral não encontrada.');
        }
        if ((existing.single['uses'] as int) > 0) {
          throw StateError(
            'Questão já utilizada. Crie uma nova para preservar o histórico.',
          );
        }
      }
      final duplicates = await transaction.query(
        'questions',
        columns: ['id'],
        where:
            'subject=? COLLATE NOCASE AND statement=? COLLATE NOCASE AND id<>?',
        whereArgs: [subject.trim(), statement.trim(), id ?? -1],
        limit: 1,
      );
      if (duplicates.isNotEmpty) {
        throw ArgumentError('Questão duplicada no banco.');
      }
      if (id != null) {
        await transaction.update(
          'questions',
          values,
          where: 'id=?',
          whereArgs: [id],
        );
      } else {
        await transaction.insert('questions', {
          ...values,
          'source': 'Autoral do usuário',
          'source_ref': 'authorial:${DateTime.now().microsecondsSinceEpoch}',
        });
      }
    });
  }

  static bool isYouTubeVideoUrl(String value) {
    final uri = Uri.tryParse(value);
    if (uri == null || uri.scheme != 'https') return false;
    return {
      'youtube.com',
      'www.youtube.com',
      'm.youtube.com',
      'youtu.be',
    }.contains(uri.host.toLowerCase());
  }

  Future<void> reviewAuthorial(int id, int answer, bool approve) async {
    final rows = await db.query(
      'questions',
      where: 'id=? AND verified=0',
      whereArgs: [id],
    );
    if (rows.isEmpty) throw StateError('Questão pendente não encontrada.');
    final options = List<String>.from(
      jsonDecode(rows.first['options_json'] as String) as List,
    );
    if (answer < 0 || answer >= options.length) {
      throw ArgumentError('Gabarito inválido.');
    }
    if (approve) {
      await db.update(
        'questions',
        {'answer_index': answer, 'verified': 1},
        where: 'id=?',
        whereArgs: [id],
      );
    } else {
      await db.delete('questions', where: 'id=?', whereArgs: [id]);
    }
  }

  /// Approve only explicitly selected pending questions using their stored keys.
  Future<int> approveReviewedQuestions(Set<int> ids) async {
    if (ids.isEmpty) return 0;
    return db.transaction((transaction) async {
      var count = 0;
      for (final id in ids) {
        final rows = await transaction.query(
          'questions',
          columns: ['options_json', 'answer_index'],
          where: 'id=? AND verified=0',
          whereArgs: [id],
        );
        if (rows.isEmpty) throw StateError('Questão não está pendente.');
        final options =
            jsonDecode(rows.single['options_json'] as String) as List;
        final answer = rows.single['answer_index'] as int;
        if (answer < 0 || answer >= options.length) {
          throw StateError('Gabarito inválido.');
        }
        count += await transaction.update(
          'questions',
          {'verified': 1},
          where: 'id=? AND verified=0',
          whereArgs: [id],
        );
      }
      return count;
    });
  }
}
