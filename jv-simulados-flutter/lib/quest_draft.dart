import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'quest_api.dart';
import 'models.dart';

/// Timing metadata only. Question content still requires API authentication.
class QuestDraftTiming {
  const QuestDraftTiming(this.started, this.deadline);
  final DateTime started;
  final DateTime deadline;

  int elapsed(DateTime now) => (now.isBefore(deadline) ? now : deadline)
      .difference(started)
      .inSeconds
      .clamp(0, deadline.difference(started).inSeconds);

  int today(DateTime now) => studySecondsToday(started, deadline, now);
}

/// Private, device-bound recovery of one active Quest session.
class QuestDraftStore {
  QuestDraftStore({this.storage = const FlutterSecureStorage()});
  static final instance = QuestDraftStore();
  final FlutterSecureStorage storage;
  static const _key = 'quest_active_exam_v1';
  static const historyKey = 'quest_exam_history_v1';
  Future<void> _queue = Future<void>.value();

  Future<bool> exists() async => (await storage.read(key: _key)) != null;

  Future<QuestDraftTiming?> activeTiming() async {
    final data = await read();
    if (data == null) return null;
    final started = DateTime.tryParse(data['started'] as String? ?? '');
    final minutes = data['minutes'];
    final now = DateTime.now();
    if (started == null ||
        minutes is! int ||
        minutes < 1 ||
        minutes > 180 ||
        started.isAfter(now) ||
        now.difference(started) > const Duration(days: 30)) {
      return null;
    }
    return QuestDraftTiming(started, started.add(Duration(minutes: minutes)));
  }

  Future<Map<String, dynamic>?> read() async {
    await _queue;
    final value = await storage.read(key: _key);
    if (value == null) return null;
    final decoded = jsonDecode(value);
    if (decoded is! Map<String, dynamic> || decoded['version'] != 1) {
      throw const FormatException('Progresso online incompatível.');
    }
    if ((decoded['questions'] as List? ?? const []).any(
      (q) => q is! Map || q['local'] != true,
    )) {
      throw const FormatException(
        'Sessões externas antigas não podem ser recuperadas.',
      );
    }
    return decoded;
  }

  Future<void> _enqueue(Future<void> Function() operation) {
    final next = _queue.then((_) => operation());
    _queue = next.catchError((Object _) {});
    return next;
  }

  Future<void> save(
    List<QuestQuestion> questions,
    Map<String, int> answers,
    Set<String> marked,
    DateTime started,
    int minutes,
    int index,
  ) {
    if (questions.any((q) => !q.local)) return Future<void>.value();
    final value = jsonEncode({
      'version': 1,
      'questions': questions.map((q) => q.toSnapshot()).toList(),
      'answers': Map<String, int>.from(answers),
      'marked': marked.toList(),
      'started': started.toIso8601String(),
      'minutes': minutes,
      'index': index,
    });
    return _enqueue(() => storage.write(key: _key, value: value));
  }

  static const pendingKey = 'quest_pending_correction_v1';
  Future<void> savePending(
    List<QuestQuestion> questions,
    Map<String, int> answers,
    Set<String> marked,
    DateTime started,
    int minutes,
  ) => _enqueue(() async {
    final previous = await storage.read(key: pendingKey);
    if (previous != null && (jsonDecode(previous) as Map)['started'] != started.toIso8601String()) {
      throw StateError('Resolva a correção pendente anterior antes de entregar outro simulado.');
    }
    // External content never enters this record. Only IDs, option count and labels.
    final rows = questions
        .map(
          (q) => q.local
              ? {'local': true, 'snapshot': q.toSnapshot()}
              : {
                  'local': false,
                  'id': q.id,
                  'count': q.options.length,
                  'trueFalse':
                      q.options.length == 2 &&
                      q.options[0].toLowerCase() == 'certo' &&
                      q.options[1].toLowerCase() == 'errado',
                },
        )
        .toList();
    await storage.write(
      key: pendingKey,
      value: jsonEncode({
        'questions': rows,
        'answers': answers,
        'marked': marked.toList(),
        'started': started.toIso8601String(),
        'minutes': minutes,
        'finished': previous == null ? DateTime.now().toIso8601String() : (jsonDecode(previous) as Map)['finished'],
      }),
    );
  });
  Future<Map<String, dynamic>?> pending() async {
    await _queue;
    final raw = await storage.read(key: pendingKey);
    return raw == null ? null : jsonDecode(raw) as Map<String, dynamic>;
  }

  Future<void> clearPending() =>
      _enqueue(() => storage.delete(key: pendingKey));

  Future<void> clear() => _enqueue(() => storage.delete(key: _key));

  Future<List<Map<String, dynamic>>> history() async {
    var recent = <Map<String, dynamic>>[];
    await _enqueue(() async {
      final raw = await storage.read(key: historyKey);
      if (raw == null) return;
      final rows = jsonDecode(raw) as List;
      recent = rows
          .map((row) => Map<String, dynamic>.from(row as Map))
          .where((row) {
            final date = DateTime.tryParse(row['started'] as String? ?? '');
            return date != null &&
                (row['questions'] as List? ?? const []).isNotEmpty &&
                DateTime.now().difference(date) <= const Duration(days: 30);
          })
          .take(10)
          .toList();
      if (recent.length != rows.length) {
        await storage.write(key: historyKey, value: jsonEncode(recent));
      }
    });
    return recent;
  }

  Future<void> saveCompleted(
    List<QuestQuestion> questions,
    Map<String, int> answers,
    DateTime started,
    int seconds, {
    Set<String> marked = const {},
  }) => _enqueue(() async {
    final raw = await storage.read(key: historyKey);
    final rows = raw == null ? <dynamic>[] : jsonDecode(raw) as List;
    final id = started.toIso8601String();
    rows.removeWhere((row) {
      if (row is! Map) return true;
      final date = DateTime.tryParse(row['started'] as String? ?? '');
      return row['started'] == id ||
          date == null ||
          DateTime.now().difference(date) > const Duration(days: 30);
    });
    rows.insert(0, {
      'started': id,
      'seconds': seconds,
      'questions': questions.map((q) => q.toSnapshot()).toList(),
      'answers': Map<String, int>.from(answers),
      'marked': marked.toList(),
    });
    await storage.write(
      key: historyKey,
      value: jsonEncode(rows.take(10).toList()),
    );
  });
}
