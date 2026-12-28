import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jv_simulados_flutter/discursive_screen.dart';
import 'package:jv_simulados_flutter/local_repository.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  for (final width in [360.0, 390.0, 412.0]) {
    for (final scale in [1.3, 2.0]) {
      for (final dark in [false, true]) {
        testWidgets('discursiva $width escala $scale escuro $dark', (tester) async {
          late Directory dir;
          late LocalRepository repo;
          await tester.runAsync(() async {
            dir = await Directory.systemTemp.createTemp('jv-ui-');
            repo = LocalRepository(databasePath: '${dir.path}/study.db');
            await repo.open();
          });
          tester.view.devicePixelRatio = 1;
          tester.view.physicalSize = Size(width, 800);
          addTearDown(() { tester.view.resetPhysicalSize(); tester.view.resetDevicePixelRatio(); });
          await tester.pumpWidget(MaterialApp(
            theme: ThemeData(brightness: dark ? Brightness.dark : Brightness.light, useMaterial3: true),
            home: Builder(builder: (context) => MediaQuery(
              data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
              child: Scaffold(appBar: AppBar(title: const Text('J.V. Simulados')),
                body: DiscursiveScreen(repo: repo)),
            )),
          ));
          await tester.runAsync(() async { await Future<void>.delayed(const Duration(milliseconds: 150)); });
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);

          await tester.scrollUntilVisible(find.text('Editar enunciado'), 400, scrollable: find.byType(Scrollable).first); await tester.ensureVisible(find.text('Editar enunciado')); await tester.pumpAndSettle();
          await tester.tap(find.text('Editar enunciado'));
          await tester.pumpAndSettle();
          expect(find.text('Enunciado do caso'), findsOneWidget);
          await tester.scrollUntilVisible(find.byType(TextField).last, 350, scrollable: find.byType(Scrollable).first); await tester.ensureVisible(find.byType(TextField).last); await tester.pumpAndSettle();
          await tester.enterText(find.byType(TextField).last, 'Resposta de estudo com justificativa.');
          await tester.pump();
          await tester.scrollUntilVisible(find.text('Configurar pesos'), 350, scrollable: find.byType(Scrollable).first); await tester.ensureVisible(find.text('Configurar pesos')); await tester.pumpAndSettle();
          await tester.tap(find.text('Configurar pesos'));
          await tester.pumpAndSettle();
          expect(find.text('Peso 3'), findsOneWidget);
          expect(tester.takeException(), isNull);
          await tester.runAsync(() async {
            await Future<void>.delayed(const Duration(milliseconds: 150));
            await repo.db.close();
            await dir.delete(recursive: true);
          });
        });
      }
    }
  }
}
