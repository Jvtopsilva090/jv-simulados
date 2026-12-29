import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jv_simulados_flutter/main.dart';
import 'package:jv_simulados_flutter/local_repository.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;
  testWidgets('entrada mobile navega e captura telas de demonstração', (tester) async {
    FlutterSecureStorage.setMockInitialValues({});
    final capture = Platform.environment['JV_CAPTURE_DIR'];
    if (capture != null) {
      final fonts = Platform.environment['JV_MATERIAL_FONT']!;
      final loader = FontLoader('MaterialIcons')..addFont(Future.value(
        ByteData.sublistView(File(fonts).readAsBytesSync())));
      await loader.load();
      final roboto = FontLoader('Roboto')..addFont(Future.value(
        ByteData.sublistView(File(Platform.environment['JV_ROBOTO_FONT']!).readAsBytesSync())));
      await roboto.load();
    }
    late Directory dir;
    late LocalRepository repo;
    await tester.runAsync(() async {
      dir = await Directory.systemTemp.createTemp('jv-capture-');
      repo = LocalRepository(databasePath: '${dir.path}/study.db');
      await repo.open();
      final question = (await repo.questions()).first;
      await repo.recordMixedLocalAnswers({
        question.id: ((question.answer + 1) % question.options.length, false),
      });
    });
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(() { tester.view.resetPhysicalSize(); tester.view.resetDevicePixelRatio(); });
    final boundary = GlobalKey();
    await tester.pumpWidget(MaterialApp(
      theme: jvDarkTheme,
      home: RepaintBoundary(key: boundary, child: AppHome(light: false,
        onThemeChanged: (_) {}, repository: repo, checkRemoteUpdates: false)),
    ));
    for (var i=0;i<20;i++) {
      await tester.runAsync(() async { await Future<void>.delayed(const Duration(milliseconds: 80)); });
      await tester.pump(const Duration(milliseconds: 100));
      if (find.byType(NavigationBar).evaluate().isNotEmpty) break;
    }
    await tester.pumpAndSettle();
    expect(find.byType(NavigationBar), findsOneWidget);
    Future<void> shot(String name) async {
      if (capture == null) return;
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        final render = boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final image = await render.toImage(pixelRatio: 1);
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        await File('$capture/$name.png').writeAsBytes(bytes!.buffer.asUint8List());
        image.dispose();
      });
    }
    await shot('01-inicio');
    await tester.tap(find.byTooltip('Open navigation menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Revisão').last);
    await tester.pumpAndSettle();
    expect(find.text('Revisão espaçada'), findsOneWidget);
    await shot('04-revisao');
    await tester.tap(find.byTooltip('Open navigation menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Discursiva').last);
    await tester.pumpAndSettle();
    for (var i = 0; i < 12; i++) {
      await tester.runAsync(() async { await Future<void>.delayed(const Duration(milliseconds: 80)); });
      await tester.pump(const Duration(milliseconds: 80));
    }
    expect(find.text('Estudos discursivos'), findsOneWidget);
    await shot('02-discursivas');
    await tester.scrollUntilVisible(find.text('Caso prático'), 400, scrollable: find.byType(Scrollable).first);
    await tester.ensureVisible(find.text('Caso prático'));
    await tester.pumpAndSettle();
    await shot('03-caso-pratico');
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(() async { await repo.db.close(); await dir.delete(recursive: true); });
    await tester.pump(const Duration(seconds: 20));
  });
}
