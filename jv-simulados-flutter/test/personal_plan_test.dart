import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:jv_simulados_flutter/local_repository.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;
  test(
    'plano pessoal guarda progresso e preserva cronograma anterior',
    () async {
      final dir = await Directory.systemTemp.createTemp('jv-plan-');
      final repo = LocalRepository(databasePath: '${dir.path}/study.db');
      try {
        await repo.open();
        expect(await repo.personalPlan(), isNull);
        expect(await repo.weekSlots(0), isEmpty);
        await repo.savePersonalPlan({
          'name': 'TI',
          'start': '2026-12-21',
          'weeks': 3,
          'minutes': 60,
          'days': [1, 4],
          'topics': [
            {'subject': 'Redes', 'topic': 'TCP'},
          ],
        });
        final slots = await repo.weekSlots(0);
        expect(slots.length, 2);
        expect(slots.first.date, DateTime(2026, 12, 21));
        await repo.updateSlot(slots.first, 'Redes', 'TCP', 35);
        expect((await repo.weekSlots(0)).first.completedMinutes, 35);
        await repo.setPlanMode('legacy');
        expect((await repo.weekSlots(0)), isEmpty);
        await repo.setPlanMode('personal');
        expect((await repo.weekSlots(0)).first.completedMinutes, 35);
      } finally {
        await repo.db.close();
        await dir.delete(recursive: true);
      }
    },
  );
}
