import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'quest_api.dart';

/// Private, device-bound recovery of one active Quest session.
class QuestDraftStore {
  QuestDraftStore({this.storage = const FlutterSecureStorage()});
  final FlutterSecureStorage storage;
  static const _key = 'quest_active_exam_v1';
  Future<void> _queue = Future<void>.value();

  Future<bool> exists() async => (await storage.read(key: _key)) != null;

  Future<Map<String, dynamic>?> read() async {
    await _queue;
    final value = await storage.read(key: _key);
    if (value == null) return null;
    final decoded = jsonDecode(value);
    if (decoded is! Map<String, dynamic> || decoded['version'] != 1) {
      throw const FormatException('Progresso online incompatível.');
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

  Future<void> clear() => _enqueue(() => storage.delete(key: _key));
}
