import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:jv_simulados_flutter/local_repository.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  test('erros futuros e marcações ficam disponíveis após reabrir o banco', () async {
    final directory = await Directory.systemTemp.createTemp('jv-review-persist-');
    final path = '${directory.path}/study.db';
    var repo = LocalRepository(databasePath: path);
    try {
      await repo.open();
      final questions = await repo.questions();
      final wrong = questions.first;
      final marked = questions[1];
      final correct = questions[2];
      await repo.recordMixedLocalAnswers({
        wrong.id: ((wrong.answer + 1) % wrong.options.length, false),
        marked.id: (marked.answer, true),
        correct.id: (correct.answer, false),
      });
      await repo.db.close();
      repo = LocalRepository(databasePath: path);
      await repo.open();
      final rows = await repo.db.query('review_schedule');
      final byId = {for (final row in rows) row['question_id']: row};
      expect(byId[wrong.id]?['last_result'], 'WRONG');
      expect(DateTime.parse(byId[wrong.id]!['due_at'] as String).isAfter(DateTime.now()), isTrue);
      expect(byId[marked.id]?['last_result'], 'MARKED');
      expect(byId.containsKey(correct.id), isFalse);
      expect((await repo.reviews()).map((r) => r.question.id), containsAll([wrong.id, marked.id]));
    } finally {
      await repo.db.close();
      await directory.delete(recursive: true);
    }
  });

  test(
    'simulado integrado registra questões locais usadas e erros para revisão',
    () async {
      final directory = await Directory.systemTemp.createTemp('jv-mixed-');
      final repo = LocalRepository(databasePath: '${directory.path}/study.db');
      try {
        await repo.open();
        final q = (await repo.questions()).first;
        await repo.recordMixedLocalAnswers({
          q.id: ((q.answer + 1) % q.options.length, false),
        });
        expect(await repo.usedQuestionIds(), contains(q.id));
        final reviews = await repo.db.query(
          'review_schedule',
          where: 'question_id=?',
          whereArgs: [q.id],
        );
        expect(reviews.single['last_result'], 'WRONG');
        expect(
          (await repo.eligibleQuestions(
            mode: 'normal',
          )).any((item) => item.id == q.id),
          isFalse,
        );
      } finally {
        await repo.db.close();
        await directory.delete(recursive: true);
      }
    },
  );

  test(
    'aprovação em lote é atômica e limitada aos itens selecionados',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'jv-review-batch-',
      );
      final repo = LocalRepository(databasePath: '${directory.path}/study.db');
      try {
        await repo.open();
        await repo.addAuthorial(
          subject: 'Banco de Dados',
          topic: 'SQL',
          statement: 'Qual comando consulta dados?',
          options: ['SELECT', 'DROP'],
          answer: 0,
        );
        final pending = (await repo.questions(
          verifiedOnly: false,
        )).singleWhere((q) => q.source == 'Autoral do usuário');
        await expectLater(
          repo.approveReviewedQuestions({pending.id, -1}),
          throwsStateError,
        );
        expect(
          (await repo.questions()).any((q) => q.id == pending.id),
          isFalse,
        );
        expect(await repo.approveReviewedQuestions({pending.id}), 1);
        expect((await repo.questions()).any((q) => q.id == pending.id), isTrue);
      } finally {
        await repo.db.close();
        await directory.delete(recursive: true);
      }
    },
  );

  test('tempo diário divide sessões online na virada do dia', () async {
    final directory = await Directory.systemTemp.createTemp('jv-time-');
    final repo = LocalRepository(databasePath: '${directory.path}/study.db');
    try {
      await repo.open();
      final now = DateTime.now();
      final midnight = DateTime(now.year, now.month, now.day);
      final baseline = await repo.todayStudySeconds();
      await repo.recordOnlineSession(
        120,
        1,
        1,
        startedAt: midnight.subtract(const Duration(seconds: 60)),
      );
      expect(await repo.todayStudySeconds(), closeTo(baseline + 60, 1));
      expect(await repo.onlineStudySeconds(), 120);
      expect((await repo.onlineHistory()).single.usedSeconds, 120);
    } finally {
      await repo.db.close();
      await directory.delete(recursive: true);
    }
  });

  test(
    'questão autoral pode ser editada antes do uso sem alterar histórico',
    () async {
      final directory = await Directory.systemTemp.createTemp('jv-edit-');
      final repo = LocalRepository(databasePath: '${directory.path}/study.db');
      try {
        await repo.open();
        await repo.addAuthorial(
          subject: 'Banco de Dados',
          topic: 'Teste',
          statement: 'Enunciado autoral de teste',
          options: ['Primeira', 'Segunda'],
          answer: 0,
        );
        final q = (await repo.questions(
          verifiedOnly: false,
        )).singleWhere((q) => q.source == 'Autoral do usuário');
        await repo.addAuthorial(
          id: q.id,
          subject: q.subject,
          topic: q.topic,
          statement: 'Enunciado corrigido de teste',
          options: ['Primeira', 'Segunda'],
          answer: 1,
        );
        await repo.reviewAuthorial(q.id, 1, true);
        final exam = await repo.startExam(
          count: 1,
          minutes: 10,
          mode: 'normal',
          subject: q.subject,
          repeat: true,
        );
        // Force the authored question into a session without depending on random selection.
        await repo.finishExam(exam.id);
        await repo.db.rawInsert(
          'INSERT OR IGNORE INTO exam_items(exam_id,position,question_id,correct_snapshot) VALUES(?,99,?,1)',
          [exam.id, q.id],
        );
        await expectLater(
          repo.addAuthorial(
            id: q.id,
            subject: q.subject,
            topic: q.topic,
            statement: 'Outra alteração',
            options: ['Primeira', 'Segunda'],
            answer: 0,
          ),
          throwsStateError,
        );
        await expectLater(
          repo.addAuthorial(
            subject: q.subject,
            topic: q.topic,
            statement: 'Enunciado corrigido de teste',
            options: ['Primeira', 'Segunda'],
            answer: 0,
          ),
          throwsArgumentError,
        );
      } finally {
        await repo.db.close();
        await directory.delete(recursive: true);
      }
    },
  );

  test('retomada após o prazo encerra no horário do limite', () async {
    final directory = await Directory.systemTemp.createTemp('jv-expiry-');
    final repo = LocalRepository(databasePath: '${directory.path}/study.db');
    try {
      await repo.open();
      final exam = await repo.startExam(
        count: 1,
        minutes: 10,
        mode: 'normal',
        subject: 'Português',
        repeat: true,
      );
      final deadline = DateTime.now().toUtc().subtract(
        const Duration(minutes: 5),
      );
      await repo.db.update(
        'exams',
        {
          'started_at': deadline
              .subtract(const Duration(minutes: 10))
              .toIso8601String(),
          'deadline': deadline.toIso8601String(),
        },
        where: 'id=?',
        whereArgs: [exam.id],
      );
      expect(await repo.activeExam(), isNull);
      final row = (await repo.db.query(
        'exams',
        where: 'id=?',
        whereArgs: [exam.id],
      )).single;
      expect(DateTime.parse(row['finished_at'] as String), deadline);
      expect((await repo.history()).single.usedSeconds, 600);
    } finally {
      await repo.db.close();
      await directory.delete(recursive: true);
    }
  });

  test('rejeita alternativas inválidas sem alterar a resposta salva', () async {
    final directory = await Directory.systemTemp.createTemp('jv-answer-');
    final repo = LocalRepository(databasePath: '${directory.path}/study.db');
    try {
      await repo.open();
      final exam = await repo.startExam(
        count: 1,
        minutes: 10,
        mode: 'normal',
        subject: 'Engenharia de Software',
        repeat: true,
      );
      final item = exam.items.single;
      await repo.saveAnswer(
        exam.id,
        item.question.id,
        item.correctAnswer,
        true,
      );
      for (final invalid in [-1, item.question.options.length]) {
        await expectLater(
          repo.saveAnswer(exam.id, item.question.id, invalid, false),
          throwsArgumentError,
        );
      }
      await expectLater(
        repo.saveAnswer(exam.id, -1, null, false),
        throwsStateError,
      );
      final restored = (await repo.loadExam(exam.id))!.items.single;
      expect(restored.selected, item.correctAnswer);
      expect(restored.marked, isTrue);
      await repo.finishExam(exam.id);
      await expectLater(
        repo.saveAnswer(exam.id, item.question.id, null, false),
        throwsStateError,
      );
    } finally {
      await repo.db.close();
      await directory.delete(recursive: true);
    }
  });

  test('pacotes MMLU preservam origem e ficam pendentes', () async {
    final directory = await Directory.systemTemp.createTemp('jv-mmlu-');
    final repo = LocalRepository(databasePath: '${directory.path}/study.db');
    try {
      await repo.open();
      for (final number in [1, 2]) {
        final document = await File('assets/mmlu-$number.json').readAsString();
        expect(
          await repo.importQuestionsJson(document),
          number == 1 ? 800 : 763,
        );
        expect(await repo.importQuestionsJson(document), 0);
      }
      final pending = (await repo.questions(
        verifiedOnly: false,
      )).where((q) => q.source.contains('MMLU')).toList();
      expect(pending, hasLength(1563));
      expect(
        (await repo.questions()).where((q) => q.source.contains('MMLU')),
        isEmpty,
      );
    } finally {
      await repo.db.close();
      await directory.delete(recursive: true);
    }
  });

  test('pacote POSCOMP preserva origem e exige conferência', () async {
    final directory = await Directory.systemTemp.createTemp('jv-poscomp-');
    final repo = LocalRepository(databasePath: '${directory.path}/study.db');
    try {
      await repo.open();
      final document = await File('assets/poscomp.json').readAsString();
      expect(await repo.importQuestionsJson(document), 130);
      expect(await repo.importQuestionsJson(document), 0);
      final pending = (await repo.questions(
        verifiedOnly: false,
      )).where((q) => q.source.contains('POSCOMP')).toList();
      expect(pending, hasLength(130));
      await repo.reviewAuthorial(pending.first.id, pending.first.answer, true);
      expect(
        (await repo.questions()).where((q) => q.source.contains('POSCOMP')),
        hasLength(1),
      );
    } finally {
      await repo.db.close();
      await directory.delete(recursive: true);
    }
  });

  test(
    'disciplina específica, tempo e revisões sobrevivem à atualização',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'jv-repository-test-',
      );
      final file = '${directory.path}${Platform.pathSeparator}study.db';
      try {
        final repo = LocalRepository(databasePath: file);
        await repo.open();
        final questions = await repo.questions(
          subject: 'Engenharia de Software',
        );
        expect(questions, isNotEmpty);
        expect(
          questions.every((q) => q.subject == 'Engenharia de Software'),
          isTrue,
        );
        final eligible = await repo.eligibleQuestions(
          mode: 'normal',
          subject: 'Engenharia de Software',
          repeat: true,
        );
        expect(
          eligible.every((q) => q.subject == 'Engenharia de Software'),
          isTrue,
        );

        final marked = await repo.startExam(
          count: 1,
          minutes: 10,
          mode: 'normal',
          subject: 'Engenharia de Software',
          repeat: true,
        );
        await repo.saveAnswer(
          marked.id,
          marked.items.single.question.id,
          marked.items.single.correctAnswer,
          true,
        );
        await repo.finishExam(marked.id);
        expect((await repo.reviews()).length, 1);

        final wrong = await repo.startExam(
          count: 1,
          minutes: 10,
          mode: 'normal',
          subject: 'Português',
          repeat: true,
        );
        final question = wrong.items.single;
        await repo.saveAnswer(
          wrong.id,
          question.question.id,
          (question.correctAnswer + 1) % question.question.options.length,
          false,
        );
        await repo.finishExam(wrong.id);
        expect((await repo.reviews()).length, 2);
        expect((await repo.history()).length, 2);
        expect(await repo.dailyGoalMinutes(), 60);
        expect(await repo.hasExamDate(), isFalse);
        await repo.saveExamDate(DateTime(2027, 4, 11));
        expect(await repo.examDate(), DateTime(2027, 4, 11));
        await expectLater(
          repo.saveExamDate(DateTime(1999)),
          throwsArgumentError,
        );
        expect(await repo.examDate(), DateTime(2027, 4, 11));
        await repo.saveDailyGoalMinutes(90);
        expect(await repo.lightTheme(), isFalse);
        await repo.saveLightTheme(true);
        expect(await repo.toggleFavorite(questions.first.id), isTrue);
        expect(await repo.favoriteQuestionIds(), contains(questions.first.id));
        final finished = (await repo.db.query(
          'exams',
          where: 'id=?',
          whereArgs: [wrong.id],
        )).single;
        final end = DateTime.parse(finished['finished_at'] as String);
        await repo.db.update(
          'exams',
          {
            'started_at': end
                .subtract(const Duration(minutes: 2))
                .toIso8601String(),
          },
          where: 'id=?',
          whereArgs: [wrong.id],
        );
        expect(await repo.examStudySeconds(), greaterThanOrEqualTo(119));
        await repo.db.close();

        final reopened = LocalRepository(databasePath: file);
        await reopened.open();
        expect((await reopened.history()).length, 2);
        expect(await reopened.dailyGoalMinutes(), 90);
        expect(await reopened.lightTheme(), isTrue);
        expect((await reopened.reviews()).length, 2);
        expect(
          await reopened.favoriteQuestionIds(),
          contains(questions.first.id),
        );
        expect(await reopened.toggleFavorite(questions.first.id), isFalse);
        expect(await reopened.favoriteQuestionIds(), isEmpty);
        await reopened.db.close();
      } finally {
        await directory.delete(recursive: true);
      }
    },
  );

  test('aceita somente link HTTPS do YouTube no cadastro', () {
    expect(LocalRepository.isYouTubeVideoUrl('https://youtu.be/abc'), isTrue);
    expect(
      LocalRepository.isYouTubeVideoUrl('https://youtube.com.evil.test/x'),
      isFalse,
    );
    expect(
      LocalRepository.isYouTubeVideoUrl('http://youtube.com/watch?v=abc'),
      isFalse,
    );
  });

  test('resumo online aparece no histórico após reabrir o banco', () async {
    final directory = await Directory.systemTemp.createTemp(
      'jv-online-history-',
    );
    final file = '${directory.path}${Platform.pathSeparator}study.db';
    try {
      final repo = LocalRepository(databasePath: file);
      await repo.open();
      await repo.recordOnlineSession(125, 3, 5);
      expect(await repo.onlineStudySeconds(), 125);
      await repo.db.close();

      final reopened = LocalRepository(databasePath: file);
      await reopened.open();
      final sessions = await reopened.onlineHistory();
      expect(sessions, hasLength(1));
      expect(sessions.single.correct, 3);
      expect(sessions.single.total, 5);
      expect(sessions.single.percent, 60);
      expect(sessions.single.usedSeconds, 125);
      await reopened.db.close();
    } finally {
      await directory.delete(recursive: true);
    }
  });

  test('backup SQLite preserva estudos e preferências', () async {
    final directory = await Directory.systemTemp.createTemp('jv-backup-test-');
    try {
      final repo = LocalRepository(
        databasePath: '${directory.path}/original.db',
      );
      await repo.open();
      await repo.saveDailyGoalMinutes(90);
      final bytes = await repo.exportStudyBackup();
      await repo.saveDailyGoalMinutes(120);
      // A valid SQLite file with the desktop schema must also be rejected.
      final invalid = await openDatabase('${directory.path}/desktop.db');
      await invalid.execute(
        'CREATE TABLE questions(id INTEGER PRIMARY KEY, subject_id INTEGER, option_a TEXT, answer_index INTEGER)',
      );
      await invalid.execute('CREATE TABLE exams(id INTEGER PRIMARY KEY)');
      await invalid.execute('CREATE TABLE exam_items(id INTEGER PRIMARY KEY)');
      await invalid.execute('CREATE TABLE study_slots(id INTEGER PRIMARY KEY)');
      await invalid.execute(
        'CREATE TABLE review_schedule(id INTEGER PRIMARY KEY)',
      );
      await invalid.execute('PRAGMA user_version=6');
      await invalid.close();
      await expectLater(
        repo.restoreStudyBackup(
          await File('${directory.path}/desktop.db').readAsBytes(),
        ),
        throwsFormatException,
      );
      expect(await repo.dailyGoalMinutes(), 120);
      await expectLater(
        repo.restoreStudyBackup(Uint8List.fromList([1, 2, 3])),
        throwsFormatException,
      );
      expect(await repo.dailyGoalMinutes(), 120);
      await repo.restoreStudyBackup(bytes);
      expect(await repo.dailyGoalMinutes(), 90);
      final target = File('${directory.path}/copy.db');
      await target.writeAsBytes(bytes);
      final copy = LocalRepository(databasePath: target.path);
      await copy.open();
      expect(await copy.dailyGoalMinutes(), 90);
      expect((await copy.questions()), isNotEmpty);
      await copy.db.close();
      await repo.db.close();
    } finally {
      await directory.delete(recursive: true);
    }
  });

  test(
    'dificuldade cadastrada filtra somente questões aprovadas do nível',
    () async {
      final directory = await Directory.systemTemp.createTemp('jv-level-test-');
      final file = '${directory.path}${Platform.pathSeparator}study.db';
      try {
        final repo = LocalRepository(databasePath: file);
        await repo.open();
        await repo.addAuthorial(
          subject: 'Banco de Dados',
          topic: 'SQL',
          statement: 'Qual comando consulta linhas?',
          options: ['SELECT', 'DROP', 'DELETE', 'ALTER'],
          answer: 0,
          difficulty: 2,
        );
        final pending = (await repo.questions(verifiedOnly: false)).last;
        expect(
          await repo.eligibleQuestions(mode: 'normal', difficulty: 2),
          isEmpty,
        );
        await repo.reviewAuthorial(pending.id, 0, true);
        final medium = await repo.eligibleQuestions(
          mode: 'normal',
          subject: 'Banco de Dados',
          difficulty: 2,
        );
        expect(medium.map((q) => q.id), contains(pending.id));
        expect(
          await repo.eligibleQuestions(mode: 'normal', difficulty: 3),
          isEmpty,
        );
        await repo.db.close();
      } finally {
        await directory.delete(recursive: true);
      }
    },
  );

  test(
    'importação autorizada preserva dados, evita duplicatas e exige revisão',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'jv-import-test-',
      );
      final file = '${directory.path}${Platform.pathSeparator}study.db';
      try {
        final repo = LocalRepository(databasePath: file);
        await repo.open();
        final before = (await repo.questions(verifiedOnly: false)).length;
        const document =
            '{"license":"Autoral","questions":[{"subject":"Engenharia de Software","topic":"Testes","statement":"Qual teste verifica uma unidade isolada?","options":["Unidade","Sistema","Aceitação","Carga"],"answerIndex":0,"explanation":"Unidade isolada.","source":"Autoral","sourceRef":"autoral-teste-1"}]}';
        expect(await repo.importQuestionsJson(document), 1);
        expect(await repo.importQuestionsJson(document), 0);
        expect((await repo.questions(verifiedOnly: false)).length, before + 1);
        expect((await repo.questions()).length, before);
        await repo.recordOnlineSession(125, 3, 5);
        expect(await repo.onlineStudySeconds(), 125);
        expect(await repo.todayStudySeconds(), greaterThanOrEqualTo(125));
        expect(
          () => repo.importQuestionsJson(
            document.replaceFirst('Autoral', 'Quest API'),
          ),
          throwsFormatException,
        );
        await repo.db.close();
      } finally {
        await directory.delete(recursive: true);
      }
    },
  );

  test('estudo de caso usa escala 100 e preserva pesos escolhidos', () async {
    final directory = await Directory.systemTemp.createTemp('jv-essay-test-');
    final file = '${directory.path}${Platform.pathSeparator}study.db';
    try {
      final repo = LocalRepository(databasePath: file);
      await repo.open();
      expect(await repo.essayWeights(), [3, 2, 1, 1]);
      expect(LocalRepository.essayEstimate([5, 5, 5, 5], [3, 2, 1, 1]), 100);
      expect(LocalRepository.essayEstimate([0, 0, 0, 0], [3, 2, 1, 1]), 0);
      await repo.saveEssayWeights([4, 2, 1, 1]);
      await repo.saveEssay(
        'Caso de testes',
        'Solução fundamentada',
        [4, 3, 4, 5],
        [4, 2, 1, 1],
      );
      await repo.db.close();
      final reopened = LocalRepository(databasePath: file);
      await reopened.open();
      expect(await reopened.essayWeights(), [4, 2, 1, 1]);
      expect(
        (await reopened.essayAttempts()).single['response'],
        'Solução fundamentada',
      );
      await reopened.db.close();
    } finally {
      await directory.delete(recursive: true);
    }
  });

  test('migração do banco anterior conserva questões e histórico', () async {
    final directory = await Directory.systemTemp.createTemp(
      'jv-migration-test-',
    );
    final file = '${directory.path}${Platform.pathSeparator}legacy.db';
    try {
      final old = LocalRepository(databasePath: file);
      await old.open();
      final exam = await old.startExam(
        count: 1,
        minutes: 5,
        mode: 'normal',
        repeat: true,
      );
      await old.finishExam(exam.id);
      final questionCount = (await old.questions()).length;
      await old.db.execute('ALTER TABLE questions DROP COLUMN video_url');
      await old.db.execute(
        'ALTER TABLE online_sessions DROP COLUMN started_at',
      );
      await old.db.execute('PRAGMA user_version=1');
      await old.db.close();

      final updated = LocalRepository(databasePath: file);
      await updated.open();
      expect((await updated.questions()).length, questionCount);
      expect((await updated.history()).length, 1);
      final columns = await updated.db.rawQuery('PRAGMA table_info(questions)');
      expect(columns.any((row) => row['name'] == 'video_url'), isTrue);
      expect(await updated.favoriteQuestionIds(), isEmpty);
      expect(await updated.dailyGoalMinutes(), 60);
      expect(
        await updated.toggleFavorite((await updated.questions()).first.id),
        isTrue,
      );
      expect((await updated.history()).length, 1);
      await updated.db.close();
    } finally {
      await directory.delete(recursive: true);
    }
  });
}
