import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:pdf/widgets.dart' as pw;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:app_links/app_links.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:url_launcher/url_launcher.dart';
import 'local_repository.dart';
import 'discursive_screen.dart';
import 'integrations_screen.dart';
import 'beta_screen.dart';
import 'models.dart';
import 'quest_api.dart';
import 'quest_screen.dart';
import 'subject_filter.dart';
import 'quest_history.dart';
import 'quest_draft.dart';
import 'app_update.dart';
import 'personal_plan_dialog.dart';
import 'gemini_review.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const JvApp());
}

const navy = Color(0xff071426),
    panel = Color(0xff102238),
    cyan = Color(0xff25c8e7),
    muted = Color(0xff9db0c7),
    gold = Color(0xffedbd72);
String dateText(DateTime date) =>
    '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';
String durationText(Duration d) =>
    '${d.inMinutes.toString().padLeft(2, '0')}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';
int daysUntil(DateTime target, DateTime now) => DateTime.utc(
  target.year,
  target.month,
  target.day,
).difference(DateTime.utc(now.year, now.month, now.day)).inDays;

final ThemeData jvDarkTheme = ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: navy,
      colorScheme: const ColorScheme.dark(
        primary: cyan,
        secondary: Color(0xff68e3b5),
        surface: panel,
      ),
      cardTheme: CardThemeData(
        color: panel,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: Colors.white.withValues(alpha: .08)),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, 46),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: const Color(0xff182b43),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
      ),
      sliderTheme: const SliderThemeData(
        activeTrackColor: cyan, inactiveTrackColor: Color(0xff38546e),
        thumbColor: cyan, activeTickMarkColor: Color(0xff07576d),
        inactiveTickMarkColor: Color(0xff8ba6bf), trackHeight: 5,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: const Color(0xff0b1b30),
        indicatorColor: const Color(0xff16465b),
        iconTheme: WidgetStateProperty.resolveWith((states) => IconThemeData(
          size: 24, color: states.contains(WidgetState.selected) ? cyan : muted)),
        labelTextStyle: WidgetStateProperty.resolveWith((states) => TextStyle(
          color: states.contains(WidgetState.selected) ? cyan : muted, fontSize: 12,
          fontWeight: states.contains(WidgetState.selected) ? FontWeight.w700 : FontWeight.w500)),
      ),
    );

final ThemeData jvLightTheme = ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xff007eaa)),
      scaffoldBackgroundColor: const Color(0xffedf4fa),
      cardTheme: CardThemeData(
        color: Colors.white,
        elevation: 1,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
      navigationBarTheme: NavigationBarThemeData(
        indicatorColor: const Color(0xffc6e8f4),
        iconTheme: WidgetStateProperty.resolveWith((states) => IconThemeData(size: 24,
          color: states.contains(WidgetState.selected) ? const Color(0xff00546e) : const Color(0xff455b70))),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
      ),
    );

class JvApp extends StatefulWidget {
  const JvApp({super.key});
  @override
  State<JvApp> createState() => _JvAppState();
}

class _JvAppState extends State<JvApp> {
  bool light = false;
  final navigator = GlobalKey<NavigatorState>();
  StreamSubscription<Uri>? links;
  Uri? lastAuthLink;
  @override
  void initState() {
    super.initState();
    final appLinks = AppLinks();
    links = appLinks.uriLinkStream.listen(openAuthLink, onError: (_) {});
    appLinks.getInitialLink().then((uri) { if (uri != null) { openAuthLink(uri); } });
  }
  void openAuthLink(Uri uri) {
    if (uri.scheme != 'br.com.jvsimulados.beta' || uri.host != 'login' || uri == lastAuthLink) return;
    lastAuthLink = uri;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) { navigator.currentState?.push(MaterialPageRoute(builder: (_) => BetaScreen(callback: uri))); }
    });
  }
  @override
  void dispose() { links?.cancel(); super.dispose(); }

  @override
  Widget build(BuildContext context) => MaterialApp(
    navigatorKey: navigator,
    title: 'J.V. Simulados',
    debugShowCheckedModeBanner: false,
    darkTheme: jvDarkTheme,
    themeMode: light ? ThemeMode.light : ThemeMode.dark,
    theme: jvLightTheme,
    home: AppHome(
      light: light,
      onThemeChanged: (value) => setState(() => light = value),
    ),
  );
}

class AppHome extends StatefulWidget {
  const AppHome({super.key, required this.light, required this.onThemeChanged,
    this.repository, this.checkRemoteUpdates = true});
  final LocalRepository? repository;
  final bool checkRemoteUpdates;
  final bool light;
  final ValueChanged<bool> onThemeChanged;
  @override
  State<AppHome> createState() => _AppHomeState();
}

class _AppHomeState extends State<AppHome> with WidgetsBindingObserver {
  Color get background => widget.light ? const Color(0xffedf4fa) : navy;
  Color get surface => widget.light ? Colors.white : panel;
  Color get secondaryText => widget.light ? const Color(0xff485d75) : muted;
  Color get accent => widget.light ? const Color(0xff006a91) : cyan;
  late final LocalRepository repo = widget.repository ?? LocalRepository();
  Timer? timer;
  DateTime today = DateTime.now();
  DateTime examDate = DateTime(2027, 1, 17);
  bool ready = false, busy = false, repeat = false;
  String page = 'Início', mode = 'normal', subject = 'Todas';
  String? error;
  int week = 0, count = 30, minutes = 60, index = 0, studied = 0;
  int difficulty = 0;
  Set<int> usedQuestionIds = {};
  Set<int> favoriteQuestionIds = {};
  bool showFavoritesOnly = false;
  Map<String, dynamic>? personalPlan;
  bool legacyPlan = false, hasExamDate = false;
  int examSeconds = 0;
  int onlineSeconds = 0;
  int todayStudySeconds = 0, dailyGoalMinutes = 60;
  bool questAvailable = false, checkingQuest = false, questExamMode = false;
  final updates = const AppUpdateService();
  DateTime? lastUpdateCheck;
  String? newerVersion;
  UpdateChannel updateChannel = UpdateChannel.beta;
  bool checkingUpdate = false;
  String questStatus = 'Verificando conexão com a Quest API...';
  ExamSession? exam;
  QuestDraftTiming? onlineTiming;
  List<StudyQuestion> mixedLocal = [];
  List<StudyQuestion> bank = [], pending = [];
  int pendingVisible = 30;
  final Set<int> reviewedPending = {};
  int bankVisible = 30;
  List<StudySlot> slots = [];
  List<StudySlot> currentPlanSlots = [];
  List<ReviewItem> reviews = [];
  List<ExamSummary> history = [];
  List<OnlineSessionSummary> onlineHistory = [];
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!widget.checkRemoteUpdates) return;
      final channel = await repo.updateChannel();
      if (!mounted) return;
      updateChannel = channel == 'stable'
          ? UpdateChannel.stable
          : UpdateChannel.beta;
      if (widget.checkRemoteUpdates) await checkUpdates();
    });
    timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      final now = DateTime.now();
      if (dateText(today) != dateText(now)) {
        today = now;
        week = repo.currentWeek(now);
        _refresh();
      } else if (exam != null) {
        if (exam!.remaining == Duration.zero && !busy) {
          _finish(expired: true);
        } else {
          setState(() {});
        }
      } else if (page == 'Início' || page == 'Revisão') {
        setState(() {});
      }
    });
  }

  Future<String?> searchSubjects(List<String> subjects) async {
    String query = '';
    return showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, refresh) => AlertDialog(
          title: const Text('Buscar disciplina'),
          content: SizedBox(
            width: 360,
            height: 360,
            child: Column(
              children: [
                TextField(
                  autofocus: true,
                  decoration: const InputDecoration(labelText: 'Pesquisar'),
                  onChanged: (v) => refresh(() => query = v.toLowerCase()),
                ),
                Expanded(
                  child: ListView(
                    children: [
                      for (final s in subjects)
                        if (s.toLowerCase().contains(query))
                          ListTile(
                            title: Text(s),
                            onTap: () => Navigator.pop(ctx, s),
                          ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancelar'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> changeTheme(bool value) async {
    widget.onThemeChanged(value);
    try {
      await repo.saveLightTheme(value);
    } catch (e) {
      _message('Não foi possível salvar o tema: $e');
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && ready) {
      if (widget.checkRemoteUpdates) checkUpdates();
      today = DateTime.now();
      week = repo.currentWeek();
      _refresh();
    }
  }

  Future<void> checkUpdates({bool manual = false}) async {
    if (!mounted || checkingUpdate) return;
    if (!manual &&
        lastUpdateCheck != null &&
        DateTime.now().difference(lastUpdateCheck!) <
            const Duration(hours: 6)) {
      return;
    }
    checkingUpdate = true;
    lastUpdateCheck = DateTime.now();
    try {
      final version = await updates.check(channel: updateChannel);
      if (!mounted) return;
      setState(() => newerVersion = version);
      if (manual && version == null) {
        _message(
          'Instalada: $androidAppVersion · Nenhuma versão mais recente neste canal.',
        );
      }
      if (manual && version != null) {
        _message('Versão $version disponível. Use Atualizar para instalar.');
      }
    } catch (e) {
      if (mounted && manual) {
        _message(e.toString());
      }
    } finally {
      checkingUpdate = false;
    }
  }

  Future<void> openRelease() async {
    final opened = await launchUrl(
      Uri.parse(releasePage),
      mode: LaunchMode.externalApplication,
    );
    if (!opened && mounted) {
      _message('Não foi possível abrir a página de versões.');
    }
  }

  Future<void> updateSettings() async {
    final action = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Atualizações do aplicativo'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Instalada: $androidAppVersion · Canal: ${updateChannel.name}',
              ),
              ...UpdateChannel.values.map(
                (c) => ListTile(
                  title: Text(c == UpdateChannel.beta ? 'Beta' : 'Estável'),
                  trailing: c == updateChannel ? const Icon(Icons.check) : null,
                  onTap: () => Navigator.pop(context, 'channel:${c.name}'),
                ),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context, 'check'),
                child: const Text('Verificar agora'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, 'install'),
                child: const Text('Baixar e instalar atualização'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, 'open'),
            child: const Text('Página de releases'),
          ),
        ],
      ),
    );
    if (!mounted || action == null) return;
    if (action.startsWith('channel:')) {
      final channel = action.endsWith('stable')
          ? UpdateChannel.stable
          : UpdateChannel.beta;
      await repo.saveUpdateChannel(channel.name);
      if (!mounted) return;
      setState(() {
        updateChannel = channel;
        newerVersion = null;
      });
      await checkUpdates(manual: true);
      return;
    }
    if (action == 'install') {
      try {
        _message('Baixando e verificando o APK…');
        await updates.downloadAndInstall(channel: updateChannel);
      } catch (e) {
        if (mounted) _message('Não foi possível atualizar: $e');
      }
      return;
    }
    if (action == 'open') {
      await openRelease();
      return;
    }
    if (action == 'check') {
      await checkUpdates(manual: true);
      return;
    }
  }

  Future<void> showAbout() async {
    showAboutDialog(
      context: context,
      applicationName: 'J.V. Simulados',
      applicationVersion: 'Android $androidAppVersion',
      applicationIcon: Image.asset('assets/icon.png', width: 42, height: 42),
      children: [
        const Text(
          'Desenvolvimento e créditos do projeto · João Vitor Ferreira da Silva',
        ),
        const SizedBox(height: 12),
        const Text(
          'Termos de uso: ferramenta de estudo. Confira os gabaritos e respeite os direitos de terceiros. A Quest API exige conta e assinatura próprias.',
        ),
        const SizedBox(height: 12),
        const Text(
          'Licenças de conteúdo: MMLU (MIT), POSCOMP (CC BY 4.0). Flutter e demais dependências mantêm suas licenças. Consulte os avisos no repositório.',
        ),
        TextButton(
          onPressed: () => launchUrl(
            Uri.parse('https://github.com/Jvtopsilva090/jv-simulados'),
            mode: LaunchMode.externalApplication,
          ),
          child: const Text('Código, termos e licenças'),
        ),
      ],
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    timer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      await repo.open();
      final light = await repo.lightTheme();
      final savedExamDate = await repo.examDate();
      hasExamDate = await repo.hasExamDate();
      personalPlan = await repo.personalPlan();
      legacyPlan = await repo.legacyPlan();
      if (!mounted) return;
      widget.onThemeChanged(light);
      examDate = savedExamDate;
      week = repo.currentWeek();
      ready = true;
      await _refresh();
    } catch (e) {
      if (mounted) {
        setState(() {
          ready = true;
          error = '$e';
        });
      }
    }
  }

  Future<void> _refresh() async {
    if (!ready || error != null) return;
    try {
      final all = await repo.questions(verifiedOnly: false);
      final verified = await repo.questions();
      final verifiedIds = verified.map((q) => q.id).toSet();
      final current = await repo.activeExam();
      final used = await repo.usedQuestionIds();
      final favorites = await repo.favoriteQuestionIds();
      final s = await repo.weekSlots(week),
          currentSlots = await repo.weekSlots(repo.currentWeek()),
          r = await repo.reviews(),
          h = await repo.history(),
          online = await repo.onlineHistory(),
          m = await repo.studiedMinutes(),
          seconds = await repo.examStudySeconds(),
          onlineTime = await repo.onlineStudySeconds(),
          todayTime = await repo.todayStudySeconds(),
          goal = await repo.dailyGoalMinutes();
      await _refreshOnlineTiming();
      if (!mounted) return;
      setState(() {
        bank = verified;
        usedQuestionIds = used;
        favoriteQuestionIds = favorites;
        pending = all.where((q) => !verifiedIds.contains(q.id)).toList();
        reviewedPending.retainAll(pending.map((q) => q.id).toSet());
        exam = current;
        slots = s;
        currentPlanSlots = currentSlots;
        reviews = r;
        history = h;
        onlineHistory = online;
        studied = m;
        examSeconds = seconds;
        onlineSeconds = onlineTime;
        todayStudySeconds = todayTime;
        dailyGoalMinutes = goal;
      });
    } catch (e) {
      _message('$e');
    }
  }

  Future<void> _refreshOnlineTiming() async {
    try {
      final timing = await QuestDraftStore.instance.activeTiming();
      if (mounted) setState(() => onlineTiming = timing);
    } catch (_) {
      // Secure storage may be unavailable. Keep the rest of the dashboard usable.
      if (mounted) setState(() => onlineTiming = null);
    }
  }

  void _message(String value) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          content: Row(
            children: [
              const Icon(Icons.info_outline),
              const SizedBox(width: 12),
              Expanded(child: Text(value)),
            ],
          ),
          action: SnackBarAction(
            label: 'Fechar',
            onPressed: () =>
                ScaffoldMessenger.of(context).hideCurrentSnackBar(),
          ),
        ),
      );
    }
  }

  Future<void> _action(Future<void> Function() task) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await task();
    } catch (e) {
      _message('$e');
    }
    if (mounted) setState(() => busy = false);
  }

  void _go(String value) {
    setState(() {
      page = value;
      if (value == 'Quest API') questExamMode = false;
    });
    _refresh();
    if (value == 'Simulado' && exam == null) _checkQuestSource();
  }

  Future<void> _checkQuestSource() async {
    if (checkingQuest) return;
    setState(() {
      checkingQuest = true;
      questStatus = 'Verificando conexão com a Quest API...';
    });
    final client = QuestApiClient();
    try {
      if (!await client.hasKey()) {
        if (mounted) {
          setState(() {
            questAvailable = false;
            questStatus = 'Sem chave neste aparelho. Banco local disponível.';
          });
        }
        return;
      }
      await client.quota();
      if (mounted) {
        setState(() {
          questAvailable = true;
          questStatus = 'Online: questões da Quest API para o seu plano.';
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          questAvailable = false;
          questStatus = 'Quest API indisponível: $e. Banco local disponível.';
        });
      }
    } finally {
      client.close();
      if (mounted) setState(() => checkingQuest = false);
    }
  }

  Future<void> _start() => _action(() async {
    if (questAvailable && mode != 'review') {
      final eligible = await repo.eligibleQuestions(
        mode: mode,
        subject: subject,
        week: repo.currentWeek(),
        difficulty: difficulty,
        repeat: repeat,
      );
      eligible.shuffle();
      setState(() {
        mixedLocal = eligible;
        questExamMode = true;
        page = 'Simulado';
      });
      return;
    }
    final value = await repo.startExam(
      count: count,
      minutes: minutes,
      mode: mode,
      subject: subject,
      week: repo.currentWeek(),
      difficulty: difficulty,
      repeat: repeat,
    );
    setState(() {
      exam = value;
      index = 0;
      page = 'Simulado';
    });
  });
  Future<void> _importLocalBank() => _action(() async {
    final file = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: ['json'],
    );
    if (file == null) return;
    final length = file.lengthSync() ?? await file.length();
    if (length != null && length > 10 * 1024 * 1024) {
      throw StateError('O arquivo deve ter até 10 MB.');
    }
    final bytes = await file.readAsBytes();
    if (bytes.length > 10 * 1024 * 1024) {
      throw StateError('O arquivo deve ter até 10 MB.');
    }
    final added = await repo.importQuestionsJson(utf8.decode(bytes));
    await _refresh();
    _message(
      '$added questões importadas. Confira cada gabarito para liberar no simulado.',
    );
  });

  Future<void> _exportBackup() => _action(() async {
    final bytes = await repo.exportStudyBackup();
    final saved = await FilePicker.saveFile(
      fileName:
          'jv-estudos-${DateTime.now().toIso8601String().substring(0, 10)}.db',
      bytes: bytes,
      mimeType: 'application/vnd.sqlite3',
      dialogTitle: 'Salvar backup dos estudos',
    );
    if (saved != null) {
      _message('Backup salvo. A chave da Quest API não está incluída.');
    }
  });

  Future<void> _restoreBackup() => _action(() async {
    final file = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: ['db'],
    );
    if (file == null || !mounted) return;
    final size = file.lengthSync() ?? await file.length();
    if (size != null && size > 50 * 1024 * 1024) {
      throw const FormatException('Backup maior que 50 MB.');
    }
    if (!mounted) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Restaurar backup?'),
        content: const Text(
          'Os estudos atuais serão substituídos. Exporte um backup antes de continuar. A chave da Quest API permanece neste aparelho.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Restaurar'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await repo.restoreStudyBackup(await file.readAsBytes());
    await _refresh();
    _message(
      'Backup restaurado. A cópia anterior foi mantida na pasta de dados do app.',
    );
  });

  Future<void> _restorePreviousBackup() => _action(() async {
    final file = await repo.latestRecoveryBackup();
    if (file == null) {
      _message('Nenhuma cópia anterior disponível.');
      return;
    }
    if (!mounted) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Recuperar dados anteriores?'),
        content: const Text(
          'O banco atual será substituído pela última cópia anterior à restauração.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Recuperar'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await repo.restoreStudyBackup(await file.readAsBytes());
    await _refresh();
    _message('Dados anteriores recuperados.');
  });
  Future<void> _save(int? answer, {bool? marked}) => _action(() async {
    final item = exam!.items[index];
    final updated = await repo.saveAnswer(
      exam!.id,
      item.question.id,
      answer,
      marked ?? item.marked,
    );
    setState(() => exam = updated);
  });
  Future<void> _finish({bool expired = false}) => _action(() async {
    if (!expired) {
      final yes = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text('Entregar simulado?'),
          content: Text('O resultado ficará no histórico.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: Text('Voltar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: Text('Entregar'),
            ),
          ],
        ),
      );
      if (yes != true) return;
    }
    await repo.finishExam(exam!.id);
    setState(() {
      exam = null;
      page = 'Histórico';
    });
    await _refresh();
  });
  Widget card(Widget child) => Card(
    margin: const EdgeInsets.only(bottom: 14),
    child: Padding(padding: const EdgeInsets.all(17), child: child),
  );
  Widget scroll(List<Widget> items) => ListView(
    padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
    children: items,
  );
  Widget title(String name, String detail) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 10, 4, 18),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          name,
          style: const TextStyle(fontSize: 27, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 4),
        Text(detail, style: TextStyle(color: secondaryText)),
      ],
    ),
  );
  Widget statTile(String label, String value, IconData icon) => Container(
    padding: const EdgeInsets.all(17),
    decoration: BoxDecoration(
      color: surface,
      borderRadius: BorderRadius.circular(19),
      border: Border.all(
        color: widget.light
            ? const Color(0xffd2dfeb)
            : Colors.white.withValues(alpha: .08),
      ),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: accent, size: 25),
        const SizedBox(height: 17),
        Text(
          value,
          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 3),
        Text(label, style: TextStyle(color: secondaryText, fontSize: 12)),
      ],
    ),
  );
  @override
  Widget build(BuildContext context) {
    if (!ready) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (error != null) {
      return Scaffold(
        body: Center(child: Text('Erro ao abrir dados locais: $error')),
      );
    }
    const pages = ['Início', 'Simulado', 'Banco', 'Cronograma'];
    return Scaffold(
      drawer: Drawer(
        backgroundColor: background,
        child: SafeArea(
          child: ListView(
            children: [
              Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: widget.light
                        ? const [Color(0xffc7e8fa), Color(0xffe3f2fa)]
                        : const [Color(0xff113e68), Color(0xff0c223a)],
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Image.asset('assets/icon.png', width: 54, height: 54),
                    const SizedBox(height: 12),
                    Text(
                      'J.V. Simulados',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      'Sua plataforma de estudos',
                      style: TextStyle(color: secondaryText),
                    ),
                  ],
                ),
              ),
              for (final entry in const [
                ('Início', Icons.dashboard_outlined),
                ('Simulado', Icons.quiz_outlined),
                ('Banco', Icons.library_books_outlined),
                ('Quest API', Icons.public),
                ('Cronograma', Icons.calendar_month_outlined),
                ('Discursiva', Icons.edit_note_outlined),
                ('Revisão', Icons.replay_outlined),
                ('Histórico', Icons.bar_chart_outlined),
              ])
                ListTile(
                  leading: Icon(
                    entry.$2,
                    color: page == entry.$1 ? accent : secondaryText,
                  ),
                  title: Text(entry.$1),
                  selected: page == entry.$1,
                  onTap: () {
                    Navigator.pop(context);
                    _go(entry.$1);
                  },
                ),
              ListTile(
                leading: Icon(Icons.account_circle_outlined, color: accent),
                title: const Text('Conta beta'),
                onTap: () {
                  Navigator.pop(context);
                  Navigator.of(context).push(MaterialPageRoute(builder: (_) => const BetaScreen()));
                },
              ),
              ListTile(
                leading: Icon(Icons.settings_outlined, color: accent),
                title: const Text('Configurações · Integrações/APIs'),
                onTap: () {
                  Navigator.pop(context);
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const IntegrationsScreen(),
                    ),
                  );
                },
              ),
              ListTile(
                leading: Icon(Icons.system_update_outlined, color: accent),
                title: const Text('Atualizações'),
                subtitle: const Text('Verificar versões e acesso ao GitHub'),
                onTap: () {
                  Navigator.pop(context);
                  updateSettings();
                },
              ),
              ListTile(
                leading: Icon(Icons.info_outline, color: accent),
                title: const Text('Sobre, termos e licenças'),
                onTap: () {
                  Navigator.pop(context);
                  showAbout();
                },
              ),
              Padding(
                padding: EdgeInsets.all(22),
                child: Text(
                  'Android v0.5.60 (66)',
                  style: TextStyle(color: secondaryText),
                ),
              ),
            ],
          ),
        ),
      ),
      appBar: AppBar(
        backgroundColor: background,
        title: Semantics(
          header: true,
          child: Text('J.V. Simulados', maxLines: 1, overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.bold)),
        ),
        actions: [
          PopupMenuButton<String>(
            tooltip: 'Ações do aplicativo',
            icon: const Icon(Icons.more_vert),
            onSelected: (action) {
              if (action == 'update') updateSettings();
              if (action == 'theme') changeTheme(!widget.light);
              if (action == 'refresh') _refresh();
            },
            itemBuilder: (_) => [
              const PopupMenuItem(value: 'update', child: ListTile(leading: Icon(Icons.system_update_outlined), title: Text('Atualizações'))),
              PopupMenuItem(value: 'theme', child: ListTile(leading: Icon(Icons.brightness_6_outlined), title: Text(widget.light ? 'Modo escuro' : 'Modo claro'))),
              const PopupMenuItem(value: 'refresh', child: ListTile(leading: Icon(Icons.refresh), title: Text('Atualizar tela'))),
            ],
          ),
        ],
      ),
      body: Column(
        children: [
          if (newerVersion != null)
            MaterialBanner(
              content: Text('Versão $newerVersion disponível no GitHub.'),
              leading: const Icon(Icons.system_update),
              actions: [
                TextButton(
                  onPressed: () => setState(() => newerVersion = null),
                  child: const Text('Depois'),
                ),
                FilledButton(
                  onPressed: () async {
                    try {
                      _message('Baixando e verificando o APK…');
                      await updates.downloadAndInstall(channel: updateChannel);
                    } catch (e) {
                      if (mounted) _message('Não foi possível atualizar: $e');
                    }
                  },
                  child: const Text('Atualizar'),
                ),
              ],
            ),
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: widget.light
                      ? const [
                          Color(0xffe3f2fc),
                          Color(0xffedf4fa),
                          Color(0xfff5f8fc),
                        ]
                      : const [Color(0xff08192e), navy, Color(0xff061221)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
              ),
              child: SafeArea(
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 260),
                  child: KeyedSubtree(
                    key: ValueKey(page),
                    child: switch (page) {
                      'Simulado' when questExamMode => QuestScreen(
                        key: const ValueKey('mixed-exam'),
                        onDraftChanged: _refreshOnlineTiming,
                        onResultSaved: () {
                          _refresh();
                          _message(
                            'Simulado entregue. Correção disponível no Histórico.',
                          );
                        },
                        planSlots: currentPlanSlots,
                        localQuestions: mixedLocal,
                        onMixedFinished: repo.recordMixedLocalAnswers,
                        onNewExam: () => setState(() {
                          questExamMode = false;
                          mixedLocal = [];
                          page = 'Simulado';
                        }),
                        autoPrepare: true,
                        exactTopics: mode == 'weekly',
                        examMode: true,
                        mixSubjects: mode == 'weekly' || subject == 'Todas',
                        preferredSubject: mode == 'normal' && subject != 'Todas'
                            ? subject
                            : null,
                        requestedCount: count,
                        durationMinutes: minutes,
                        difficulty: difficulty,
                        onLocalFallback: () => setState(() {
                          questAvailable = false;
                          questExamMode = false;
                          questStatus =
                              'Banco local selecionado para este simulado.';
                          page = 'Simulado';
                        }),
                        onResultCounts:
                            (seconds, correct, total, started, wrong, blank) =>
                                repo.recordOnlineSession(
                                  seconds,
                                  correct,
                                  total,
                                  startedAt: started,
                                  wrong: wrong,
                                  blank: blank,
                                ),
                      ),
                      'Simulado' => examPage(),
                      'Banco' => bankPage(),
                      'Quest API' => QuestScreen(
                        onDraftChanged: _refreshOnlineTiming,
                        onResultSaved: () {
                          _refresh();
                          _message(
                            'Simulado entregue. Correção disponível no Histórico.',
                          );
                        },
                        planSlots: currentPlanSlots,
                        autoPrepare: questExamMode,
                        exactTopics: mode == 'weekly' && questExamMode,
                        examMode: questExamMode,
                        mixSubjects:
                            mode != 'review' &&
                            (mode == 'weekly' || subject == 'Todas'),
                        preferredSubject: mode == 'normal' && subject != 'Todas'
                            ? subject
                            : null,
                        requestedCount: count,
                        durationMinutes: minutes,
                        difficulty: difficulty,
                        onLocalFallback: () {
                          setState(() {
                            questAvailable = false;
                            questExamMode = false;
                            questStatus =
                                'Banco local selecionado para este simulado.';
                            page = 'Simulado';
                          });
                        },
                        onResultCounts:
                            (seconds, correct, total, started, wrong, blank) =>
                                repo.recordOnlineSession(
                                  seconds,
                                  correct,
                                  total,
                                  startedAt: started,
                                  wrong: wrong,
                                  blank: blank,
                                ),
                      ),
                      'Cronograma' => schedulePage(),
                      'Discursiva' => DiscursiveScreen(repo: repo),
                      'Revisão' => reviewPage(),
                      'Histórico' => historyPage(),
                      _ => dashboard(),
                    },
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        height: 72,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        selectedIndex: pages.contains(page) ? pages.indexOf(page) : 0,
        onDestinationSelected: (i) => _go(pages[i]),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.dashboard_outlined),
            label: 'Início',
          ),
          NavigationDestination(
            icon: Icon(Icons.quiz_outlined),
            label: 'Simulado',
          ),
          NavigationDestination(
            icon: Icon(Icons.library_books_outlined),
            label: 'Banco',
          ),
          NavigationDestination(
            icon: Icon(Icons.calendar_month_outlined),
            label: 'Plano',
          ),
        ],
      ),
    );
  }

  Widget dashboard() {
    final due = reviews
        .where((r) => r.dueAt == null || !r.dueAt!.isAfter(DateTime.now()))
        .length;
    final activeSeconds = exam == null
        ? 0
        : DateTime.now()
              .difference(exam!.startedAt)
              .inSeconds
              .clamp(0, exam!.deadline.difference(exam!.startedAt).inSeconds);
    final now = DateTime.now();
    final totalStudySeconds =
        examSeconds +
        onlineSeconds +
        activeSeconds +
        (onlineTiming?.elapsed(now) ?? 0);
    final activeToday =
        (exam == null
            ? 0
            : studySecondsToday(exam!.startedAt, exam!.deadline, now)) +
        (onlineTiming?.today(now) ?? 0);
    final goalProgress =
        ((todayStudySeconds + activeToday) /
                ((dailyGoalMinutes == 0 ? 1 : dailyGoalMinutes) * 60))
            .clamp(0.0, 1.0);
    final plan = [...currentPlanSlots]
      ..sort((a, b) {
        final todayDay = DateTime.now().weekday;
        final aDays = (a.day - todayDay + 7) % 7;
        final bDays = (b.day - todayDay + 7) % 7;
        return aDays != bDays
            ? aDays.compareTo(bDays)
            : a.slot.compareTo(b.slot);
      });
    final focused = plan
        .where(
          (slot) =>
              !slot.subject.startsWith('Questões e revisão') &&
              !slot.subject.startsWith('Estudo de caso'),
        )
        .firstOrNull;
    return scroll([
      title('Sua jornada', 'Hoje, ${dateText(today)}'),
      Container(
        margin: const EdgeInsets.only(bottom: 16),
        padding: const EdgeInsets.all(23),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: widget.light
                ? const [
                    Color(0xffc7e8fa),
                    Color(0xffdceefa),
                    Color(0xffe5f3fc),
                  ]
                : const [
                    Color(0xff144d83),
                    Color(0xff0e3b65),
                    Color(0xff102a48),
                  ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(26),
          border: Border.all(color: accent.withValues(alpha: .34)),
          boxShadow: [
            BoxShadow(
              color: accent.withValues(alpha: .11),
              blurRadius: 28,
              offset: const Offset(0, 12),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.bolt, color: gold, size: 20),
                SizedBox(width: 5),
                Text(
                  'CONTAGEM REGRESSIVA',
                  style: TextStyle(
                    color: gold,
                    letterSpacing: 1.4,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.end,
              spacing: 8,
              children: [
                Text(
                  hasExamDate
                      ? '${daysUntil(examDate, today).clamp(0, 9999)}'
                      : '—',
                  style: const TextStyle(
                    fontSize: 64,
                    height: 1,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Padding(
                  padding: EdgeInsets.only(left: 8, bottom: 7),
                  child: Text(
                    'dias para a prova',
                    style: TextStyle(color: secondaryText),
                  ),
                ),
              ],
            ),
            TextButton.icon(
              onPressed: editExamDate,
              icon: const Icon(Icons.event_outlined),
              label: Text(
                hasExamDate
                    ? 'Data da prova · ${dateText(examDate)}'
                    : 'Selecionar data da prova',
              ),
            ),
            TextButton.icon(
              onPressed: editPersonalPlan,
              icon: const Icon(Icons.edit_calendar),
              label: Text(
                personalPlan != null || legacyPlan
                    ? 'Editar seu plano'
                    : 'Colocar seu plano',
              ),
            ),
            const SizedBox(height: 15),
            Text(
              exam == null && onlineTiming == null
                  ? 'Pratique um pouco todos os dias.'
                  : 'Seu simulado está esperando por você.',
              style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: () {
                if (onlineTiming != null && exam == null) {
                  setState(() {
                    questExamMode = true;
                    mixedLocal = [];
                    page = 'Simulado';
                  });
                } else {
                  _go('Simulado');
                }
              },
              icon: const Icon(Icons.play_arrow),
              label: Text(
                exam == null && onlineTiming == null
                    ? 'Iniciar simulado'
                    : 'Continuar simulado',
              ),
            ),
          ],
        ),
      ),
      Row(
        children: [
          Expanded(
            child: statTile(
              'Questões locais',
              '${bank.length}',
              Icons.library_books_outlined,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: statTile(
              'Tempo de treino',
              '${totalStudySeconds ~/ 3600}h ${(totalStudySeconds % 3600) ~/ 60}m ${totalStudySeconds % 60}s',
              Icons.timer_outlined,
            ),
          ),
        ],
      ),
      const SizedBox(height: 12),
      card(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  'Meta diária',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                TextButton.icon(
                  onPressed: editDailyGoal,
                  icon: const Icon(Icons.tune),
                  label: Text('Ajustar'),
                ),
              ],
            ),
            Text(
              '${(todayStudySeconds + activeToday) ~/ 60} de $dailyGoalMinutes minutos hoje',
            ),
            const SizedBox(height: 10),
            LinearProgressIndicator(value: goalProgress),
            const SizedBox(height: 8),
            Text(
              'Inclui cronograma de hoje e simulados concluídos. Sessão local em andamento aparece em tempo real.',
              style: TextStyle(color: secondaryText, fontSize: 12),
            ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      card(
        Text(
          'Plano registrado: ${studied ~/ 60}h ${studied % 60}min · lançado no cronograma. Tempo de treino: simulados locais e Quest API finalizados${exam == null ? '' : ' e sessão em andamento'}.',
          style: TextStyle(color: secondaryText),
        ),
      ),
      const SizedBox(height: 12),
      Row(
        children: [
          Expanded(
            child: statTile(
              'Revisões pendentes',
              '${reviews.length}',
              Icons.replay_outlined,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: statTile(
              'Simulados feitos',
              '${history.length + onlineHistory.length}',
              Icons.analytics_outlined,
            ),
          ),
        ],
      ),
      const SizedBox(height: 17),
      Text(
        'Acesso rápido',
        style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
      ),
      const SizedBox(height: 10),
      card(
        Column(
          children: [
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: CircleAvatar(
                backgroundColor: Color(0xff113e62),
                child: Icon(Icons.public, color: accent),
              ),
              title: Text('Questões de bancas reais'),
              subtitle: Text('Buscar na Quest API com custo visível'),
              trailing: const Icon(Icons.arrow_forward_ios, size: 16),
              onTap: () => _go('Quest API'),
            ),
            const Divider(),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: CircleAvatar(
                backgroundColor: Color(0xff2d3451),
                child: Icon(Icons.replay_outlined, color: gold),
              ),
              title: Text('Revisão de erros'),
              subtitle: Text('${reviews.length} pendentes · $due para hoje'),
              trailing: const Icon(Icons.arrow_forward_ios, size: 16),
              onTap: () => _go('Revisão'),
            ),
            const Divider(),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: CircleAvatar(
                backgroundColor: Color(0xff173f44),
                child: Icon(Icons.bar_chart_outlined, color: Color(0xff6be4b3)),
              ),
              title: Text('Histórico e evolução'),
              subtitle: Text('Veja como você está avançando'),
              trailing: const Icon(Icons.arrow_forward_ios, size: 16),
              onTap: () => _go('Histórico'),
            ),
          ],
        ),
      ),
      if (focused != null)
        card(
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Meu conteúdo ativo',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              Text('${focused.subject} · ${focused.topic}'),
              const SizedBox(height: 8),
              Text(
                'A Quest API busca a matéria oficial correspondente ao seu cronograma. O custo aparece antes da consulta.',
                style: TextStyle(color: secondaryText),
              ),
              TextButton.icon(
                onPressed: () => setState(() {
                  subject = focused.subject;
                  mode = 'normal';
                  questExamMode = false;
                  page = 'Simulado';
                }),
                icon: const Icon(Icons.auto_awesome),
                label: Text('Configurar simulado deste conteúdo'),
              ),
            ],
          ),
        ),
      card(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              personalPlan?['name'] as String? ??
                  (legacyPlan
                      ? 'Semana ${week + 1} de 11'
                      : 'Seu plano ainda não foi criado'),
              style: const TextStyle(fontSize: 20),
            ),
            const SizedBox(height: 10),
            LinearProgressIndicator(
              value: slots.isEmpty
                  ? 0
                  : slots.where((s) => s.completedMinutes > 0).length /
                        slots.length,
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: () => _go('Cronograma'),
              child: Text('Abrir cronograma →'),
            ),
          ],
        ),
      ),
      Center(
        child: Text(
          'Seus dados locais permanecem neste aparelho',
          style: TextStyle(color: secondaryText, fontSize: 12),
        ),
      ),
    ]);
  }

  Widget examPage() {
    if (exam == null) {
      final subjects = [
        'Todas',
        ...{
          ...bank.map((q) => q.subject),
          ...studySubjects,
          ...personalSubjects,
        }.toList()..sort(),
      ];
      final reviewIds = reviews.map((r) => r.question.id).toSet();
      final available = bank.where((q) {
        if (difficulty > 0 && q.difficulty != difficulty) return false;
        if (mode == 'review') return reviewIds.contains(q.id);
        if (!repeat && usedQuestionIds.contains(q.id)) return false;
        if (mode == 'weekly') {
          return currentPlanSlots.any(
            (s) =>
                s.subject.trim().toLowerCase() ==
                    q.subject.trim().toLowerCase() &&
                s.topic.trim().toLowerCase() == q.topic.trim().toLowerCase(),
          );
        }
        return matchesLocalSubject(subject, q.subject, q.topic);
      }).length;
      final onlineExam = questAvailable && mode != 'review';
      final weeklyCounts = mode == 'weekly'
          ? weeklySlotCounts(
              currentPlanSlots,
              bank,
              used: usedQuestionIds,
              repeat: repeat,
              difficulty: difficulty,
            )
          : <int, int>{};
      final maxCount = onlineExam ? 70 : available.clamp(1, 70);
      return scroll([
        title('Novo simulado', 'Escolha o treino e responda no seu ritmo.'),
        card(
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Fonte automática',
                style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              Text(questStatus, style: TextStyle(color: secondaryText)),
              const SizedBox(height: 8),
              Text(
                mode == 'review'
                    ? 'Revisão usa as questões locais marcadas ou erradas.'
                    : questAvailable
                    ? 'Ao começar, o app busca automaticamente questões da Quest API para a disciplina escolhida. Em Todas, mistura matérias do plano. O custo segue os créditos por questão recebida.'
                    : 'Sem conexão válida, o simulado usa o banco local.',
                style: TextStyle(color: secondaryText),
              ),
              TextButton.icon(
                onPressed: checkingQuest ? null : _checkQuestSource,
                icon: const Icon(Icons.refresh),
                label: Text('Verificar conexão'),
              ),
            ],
          ),
        ),
        card(
          Column(
            children: [
              DropdownButtonFormField<String>(
                initialValue: mode,
                decoration: const InputDecoration(labelText: 'Modo'),
                items: const [
                  DropdownMenuItem(
                    value: 'normal',
                    child: Text('Treino geral'),
                  ),
                  DropdownMenuItem(
                    value: 'weekly',
                    child: Text('Semana atual'),
                  ),
                  DropdownMenuItem(
                    value: 'review',
                    child: Text('Revisão de erros'),
                  ),
                ],
                onChanged: (v) => setState(() {
                  mode = v!;
                  subject = 'Todas';
                  count = 30;
                }),
              ),
              if (mode == 'normal') ...[
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  key: ValueKey('subject-$mode-$subject'),
                  initialValue: subjects.contains(subject) ? subject : 'Todas',
                  decoration: const InputDecoration(labelText: 'Disciplina'),
                  items: subjects
                      .map(
                        (v) => DropdownMenuItem(
                          value: v,
                          child: Text(v, overflow: TextOverflow.ellipsis),
                        ),
                      )
                      .toList(),
                  onChanged: (v) => setState(() {
                    subject = v!;
                    final filtered = bank
                        .where(
                          (q) =>
                              matchesLocalSubject(subject, q.subject, q.topic),
                        )
                        .length;
                    count = count.clamp(
                      1,
                      questAvailable ? 70 : filtered.clamp(1, 70),
                    );
                  }),
                ),
                TextButton.icon(
                  onPressed: () async {
                    final choice = await searchSubjects(subjects);
                    if (mounted && choice != null) {
                      setState(() => subject = choice);
                    }
                  },
                  icon: const Icon(Icons.search),
                  label: const Text('Buscar disciplina'),
                ),
                const SizedBox(height: 8),
                Text(
                  subject == 'Todas'
                      ? 'Todas as disciplinas do banco local.'
                      : 'Somente questões de $subject.',
                  style: TextStyle(color: secondaryText, fontSize: 12),
                ),
              ],
              if (mode == 'weekly') ...[
                const SizedBox(height: 12),
                Text(
                  'Assuntos da semana atual',
                  style: TextStyle(fontWeight: FontWeight.bold, color: accent),
                ),
                Text(
                  'Banco local com os filtros selecionados',
                  style: TextStyle(color: secondaryText, fontSize: 12),
                ),
                for (final slot in currentPlanSlots)
                  Builder(
                    builder: (context) {
                      final matches = weeklyCounts[slot.id] ?? 0;
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 3),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text('${slot.subject} · ${slot.topic}'),
                            ),
                            Text(
                              '$matches',
                              style: TextStyle(
                                color: matches == 0 ? Colors.orange : accent,
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                TextButton(
                  onPressed: () => _go('Cronograma'),
                  child: const Text('Ajustar assuntos no cronograma'),
                ),
              ],
              const SizedBox(height: 12),
              DropdownButtonFormField<int>(
                initialValue: difficulty,
                decoration: const InputDecoration(labelText: 'Dificuldade'),
                items: const [
                  DropdownMenuItem(value: 0, child: Text('Todas')),
                  DropdownMenuItem(value: 1, child: Text('1 · Básico')),
                  DropdownMenuItem(value: 2, child: Text('2 · Intermediário')),
                  DropdownMenuItem(value: 3, child: Text('3 · Avançado')),
                  DropdownMenuItem(value: 4, child: Text('4 · Complexo')),
                  DropdownMenuItem(value: 5, child: Text('5 · Especialista')),
                ],
                onChanged: (v) => setState(() {
                  difficulty = v ?? 0;
                }),
              ),
              if (difficulty > 0)
                Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: Text(
                    'O nível filtra as questões da fonte selecionada.',
                  ),
                ),
              const SizedBox(height: 16),
              Text(
                onlineExam
                    ? 'Questões: ${count.clamp(1, maxCount)} (busca online paginada)'
                    : 'Questões: ${count.clamp(1, maxCount)} de $available disponíveis',
              ),
              Slider(
                value: count.clamp(1, maxCount).toDouble(),
                min: 1,
                max: maxCount.toDouble(),
                onChanged: available == 0 && !onlineExam
                    ? null
                    : (v) => setState(() => count = v.round()),
              ),
              Text('Duração: $minutes minutos'),
              Slider(
                value: minutes.toDouble(),
                min: 5,
                max: 120,
                divisions: 23,
                onChanged: (v) => setState(() => minutes = v.round()),
              ),
              SwitchListTile(
                title: Text('Permitir questões já usadas'),
                value: repeat,
                onChanged: (v) => setState(() => repeat = v),
              ),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed:
                      busy || checkingQuest || (available == 0 && !onlineExam)
                      ? null
                      : () {
                          count = count.clamp(1, maxCount);
                          _start();
                        },
                  child: Text(
                    onlineExam
                        ? 'Começar simulado integrado'
                        : 'Começar simulado local',
                  ),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: EdgeInsets.all(8),
          child: Text(
            'O cronômetro continua se você sair do aplicativo. Seu simulado poderá ser retomado.',
            style: TextStyle(color: secondaryText),
          ),
        ),
      ]);
    }
    final e = exam!, item = e.items[index];
    return scroll([
      title(
        'Simulado em andamento',
        'Questão ${index + 1} de ${e.items.length} · ${e.answered} respondidas',
      ),
      card(
        Row(
          children: [
            Icon(Icons.timer_outlined, color: accent),
            const SizedBox(width: 8),
            Text(
              durationText(e.remaining),
              style: const TextStyle(fontSize: 27, fontWeight: FontWeight.bold),
            ),
            const Spacer(),
            TextButton(
              onPressed: busy ? null : () => _finish(),
              child: Text('Entregar'),
            ),
          ],
        ),
      ),
      card(
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: List.generate(e.items.length, (i) {
            final q = e.items[i];
            return InkWell(
              onTap: () => setState(() => index = i),
              child: CircleAvatar(
                radius: 19,
                backgroundColor: i == index
                    ? cyan
                    : q.marked
                    ? Colors.amber.shade800
                    : q.selected != null
                    ? const Color(0xff146851)
                    : const Color(0xff263a55),
                child: Text(
                  '${i + 1}',
                  style: TextStyle(color: i == index ? navy : Colors.white),
                ),
              ),
            );
          }),
        ),
      ),
      card(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${item.question.subject} · ${item.question.topic}',
              style: TextStyle(color: accent),
            ),
            const SizedBox(height: 12),
            Text(
              item.question.statement,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 16),
            ...List.generate(
              item.question.options.length,
              (i) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: SizedBox(
                  width: double.infinity,
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      alignment: Alignment.centerLeft,
                      padding: const EdgeInsets.all(13),
                      backgroundColor: item.selected == i
                          ? const Color(0xff164e5c)
                          : null,
                    ),
                    onPressed: busy ? null : () => _save(i),
                    child: Text(
                      '${String.fromCharCode(65 + i)}. ${item.question.options[i]}',
                    ),
                  ),
                ),
              ),
            ),
            Row(
              children: [
                TextButton(
                  onPressed: item.selected == null || busy
                      ? null
                      : () => _save(null),
                  child: Text('Limpar'),
                ),
                const Spacer(),
                FilterChip(
                  label: Text('Revisar'),
                  selected: item.marked,
                  onSelected: busy
                      ? null
                      : (v) => _save(item.selected, marked: v),
                ),
              ],
            ),
          ],
        ),
      ),
      Row(
        children: [
          OutlinedButton(
            onPressed: index == 0 ? null : () => setState(() => index--),
            child: Text('Anterior'),
          ),
          const Spacer(),
          FilledButton(
            onPressed: index == e.items.length - 1
                ? null
                : () => setState(() => index++),
            child: Text('Próxima'),
          ),
        ],
      ),
    ]);
  }

  Widget bankPage() => scroll([
    title(
      'Banco de questões',
      '${bank.length} verificadas · ${pending.length} pendentes',
    ),
    Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: widget.light
              ? const [Color(0xffd4eaf8), Color(0xffe3f2fa)]
              : const [Color(0xff173d64), Color(0xff11344d)],
        ),
        borderRadius: BorderRadius.circular(20),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.all(15),
        leading: CircleAvatar(
          backgroundColor: Color(0xff235c76),
          child: Icon(Icons.public, color: accent),
        ),
        title: Text(
          'Questões de bancas reais',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        subtitle: Text('Conecte a Quest API e confira o custo antes da busca.'),
        trailing: const Icon(Icons.arrow_forward_ios, size: 16),
        onTap: () => _go('Quest API'),
      ),
    ),
    card(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Questões demonstrativas são autorais. Confira o gabarito e a explicação antes de estudar.',
            style: TextStyle(color: secondaryText),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: addQuestion,
            icon: const Icon(Icons.add),
            label: Text('Adicionar questão'),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: busy ? null : _importLocalBank,
            icon: const Icon(Icons.file_upload_outlined),
            label: Text('Importar banco JSON autorizado'),
          ),
          OutlinedButton.icon(
            onPressed: busy
                ? null
                : () => _action(() async {
                    final document = await rootBundle.loadString(
                      'assets/poscomp.json',
                    );
                    final added = await repo.importQuestionsJson(document);
                    await _refresh();
                    _message(
                      '$added questões POSCOMP adicionadas para conferência.',
                    );
                  }),
            icon: const Icon(Icons.library_books_outlined),
            label: Text('Adicionar pacote POSCOMP'),
          ),
          for (final number in [1, 2])
            OutlinedButton.icon(
              onPressed: busy
                  ? null
                  : () => _action(() async {
                      final document = await rootBundle.loadString(
                        'assets/mmlu-$number.json',
                      );
                      final added = await repo.importQuestionsJson(document);
                      await _refresh();
                      _message(
                        '$added questões MMLU adicionadas para conferência.',
                      );
                    }),
              icon: const Icon(Icons.library_books_outlined),
              label: Text('Adicionar pacote MMLU $number'),
            ),
          OutlinedButton.icon(
            onPressed: busy ? null : _exportBackup,
            icon: const Icon(Icons.backup_outlined),
            label: const Text('Exportar backup dos estudos'),
          ),
          OutlinedButton.icon(
            onPressed: busy ? null : _restoreBackup,
            icon: const Icon(Icons.restore),
            label: const Text('Restaurar backup dos estudos'),
          ),
          TextButton.icon(
            onPressed: busy ? null : _restorePreviousBackup,
            icon: const Icon(Icons.history),
            label: const Text('Recuperar última cópia anterior'),
          ),
          Text(
            'Importações ficam pendentes até você conferir o gabarito. A Quest API não permite cópia offline.',
            style: TextStyle(color: secondaryText, fontSize: 12),
          ),
        ],
      ),
    ),
    SwitchListTile.adaptive(
      title: Text('Mostrar somente favoritas'),
      subtitle: Text('${favoriteQuestionIds.length} questões favoritas'),
      value: showFavoritesOnly,
      onChanged: (value) => setState(() => showFavoritesOnly = value),
    ),
    if (pending.isNotEmpty)
      Text('Aguardando conferência', style: TextStyle(fontSize: 19)),
    if (reviewedPending.isNotEmpty)
      FilledButton(
        onPressed: busy ? null : _approveReviewed,
        child: Text('Aprovar conferidas (${reviewedPending.length})'),
      ),
    ...pending
        .take(pendingVisible)
        .map(
          (q) => card(
            CheckboxListTile(
              value: reviewedPending.contains(q.id),
              onChanged: (value) => setState(() {
                if (value == true) {
                  reviewedPending.add(q.id);
                } else {
                  reviewedPending.remove(q.id);
                }
              }),
              title: Text(q.statement),
              subtitle: TextButton(
                onPressed: () => reviewQuestion(q),
                child: const Text('Abrir e conferir gabarito'),
              ),
            ),
          ),
        ),
    if (pending.length > pendingVisible)
      TextButton(
        onPressed: () => setState(() => pendingVisible += 30),
        child: Text(
          'Mostrar mais pendentes (${pending.length - pendingVisible})',
        ),
      ),
    ...bank
        .where((q) => !showFavoritesOnly || favoriteQuestionIds.contains(q.id))
        .take(bankVisible)
        .map(
          (q) => card(
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: Text(
                q.statement,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: Text(
                '${q.subject} · ${q.source}',
                style: TextStyle(color: secondaryText),
              ),
              trailing: IconButton(
                tooltip: favoriteQuestionIds.contains(q.id)
                    ? 'Remover dos favoritos'
                    : 'Adicionar aos favoritos',
                icon: Icon(
                  favoriteQuestionIds.contains(q.id)
                      ? Icons.bookmark
                      : Icons.bookmark_border,
                ),
                onPressed: () => _action(() async {
                  await repo.toggleFavorite(q.id);
                  await _refresh();
                }),
              ),
              children: [
                if (q.source == 'Autoral do usuário' &&
                    q.sourceRef.startsWith('authorial:'))
                  TextButton.icon(
                    onPressed: () => addQuestion(q),
                    icon: const Icon(Icons.edit_outlined),
                    label: const Text('Editar questão'),
                  ),
                ...List.generate(
                  q.options.length,
                  (i) => ListTile(
                    dense: true,
                    leading: Text(String.fromCharCode(65 + i)),
                    title: Text(q.options[i]),
                    trailing: i == q.answer
                        ? const Icon(
                            Icons.check_circle,
                            color: Color(0xff68e3b5),
                          )
                        : null,
                  ),
                ),
                if (q.explanation.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.all(8),
                    child: Text(q.explanation),
                  ),
              ],
            ),
          ),
        ),
    if (bank
            .where(
              (q) => !showFavoritesOnly || favoriteQuestionIds.contains(q.id),
            )
            .length >
        bankVisible)
      TextButton(
        onPressed: () => setState(() => bankVisible += 30),
        child: const Text('Mostrar mais questões'),
      ),
  ]);

  Future<void> editExamDate() async {
    final value = await showDatePicker(
      context: context,
      initialDate: examDate,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100, 12, 31),
      helpText: 'Data da prova',
    );
    if (value == null || !mounted) return;
    await _action(() async {
      await repo.saveExamDate(value);
      if (mounted) {
        setState(() {
          examDate = value;
          hasExamDate = true;
        });
      }
    });
  }

  Future<void> switchPlan(String mode) async {
    await _action(() async {
      await repo.setPlanMode(mode);
      final plan = await repo.personalPlan();
      if (!mounted) return;
      setState(() {
        personalPlan = plan;
        week = repo.currentWeek();
      });
      await _refresh();
    });
  }

  Future<void> editPersonalPlan() async {
    final value = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) =>
          PersonalPlanDialog(initial: personalPlan, client: QuestApiClient()),
    );
    if (value == null || !mounted) return;
    await _action(() async {
      await repo.savePersonalPlan(value);
      if (!mounted) return;
      setState(() {
        personalPlan = value;
        week = repo.currentWeek();
      });
      await _refresh();
    });
  }

  Future<void> editDailyGoal() async {
    final choices = <int>{
      0,
      10,
      15,
      20,
      25,
      30,
      40,
      45,
      50,
      60,
      90,
      120,
      180,
      240,
      360,
      480,
      dailyGoalMinutes,
    }.toList()..sort();
    final value = await showDialog<int>(
      context: context,
      builder: (dialog) => SimpleDialog(
        title: const Text('Meta diária de estudo'),
        children: [
          for (final n in choices)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(dialog, n),
              child: Text(
                n == 0
                    ? 'Sem meta'
                    : n >= 60 && n % 60 == 0
                    ? '${n ~/ 60} h'
                    : '$n min',
              ),
            ),
        ],
      ),
    );
    if (value != null) {
      await _action(() async {
        await repo.saveDailyGoalMinutes(value);
        await _refresh();
      });
    }
  }

  Iterable<String> get personalSubjects =>
      ((personalPlan?['topics'] as List?) ?? const []).map(
        (t) => (t as Map)['subject'] as String,
      );

  int get planWeeks => personalPlan?['weeks'] as int? ?? 11;
  DateTime get planStart => personalPlan == null
      ? DateTime(2026, 11, 2)
      : DateTime.parse(personalPlan!['start'] as String);
  Widget schedulePage() => scroll([
    title('Cronograma', 'Seu planejamento semanal'),
    card(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            personalPlan?['name'] as String? ??
                (legacyPlan ? 'Plano anterior' : 'Monte seu plano'),
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
          ),
          TextButton.icon(
            onPressed: editPersonalPlan,
            icon: const Icon(Icons.edit_calendar),
            label: Text(
              personalPlan == null && !legacyPlan
                  ? 'Colocar seu plano'
                  : 'Editar plano',
            ),
          ),
          const Text(
            'Escolha matérias, assuntos e dias. Registre os minutos em cada bloco.',
          ),
          if (personalPlan != null && legacyPlan)
            TextButton(
              onPressed: () => switchPlan('legacy'),
              child: const Text('Consultar plano anterior'),
            ),
          if (personalPlan == null && legacyPlan)
            FutureBuilder<bool>(
              future: repo.hasSavedPersonalPlan(),
              builder: (context, snapshot) => snapshot.data == true
                  ? TextButton(
                      onPressed: () => switchPlan('personal'),
                      child: const Text('Voltar ao plano pessoal'),
                    )
                  : const SizedBox.shrink(),
            ),
        ],
      ),
    ),
    if (personalPlan != null || legacyPlan) ...[
      card(
        Row(
          children: [
            IconButton(
              onPressed: week == 0
                  ? null
                  : () {
                      setState(() => week--);
                      _refresh();
                    },
              icon: const Icon(Icons.chevron_left),
            ),
            const Spacer(),
            Text('Semana ${week + 1} de $planWeeks'),
            const Spacer(),
            IconButton(
              onPressed: week >= planWeeks - 1
                  ? null
                  : () {
                      setState(() => week++);
                      _refresh();
                    },
              icon: const Icon(Icons.chevron_right),
            ),
          ],
        ),
      ),
      ...slots.map(
        (s) => card(
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: CircleAvatar(child: Text('${s.day}')),
            title: Text(s.subject),
            subtitle: Text(
              '${s.topic}\n${dateText(s.date)} · ${s.completedMinutes} min',
            ),
            isThreeLine: true,
            trailing: const Icon(Icons.edit_outlined),
            onTap: () => editSlot(s),
          ),
        ),
      ),
    ],
  ]);
  Widget reviewPage() {
    final now = DateTime.now();
    final due = reviews.where((r) => r.dueAt == null || !r.dueAt!.isAfter(now)).length;
    final future = reviews.length - due;
    void openQuest([OnlineSessionSummary? session]) {
      Navigator.push(context, MaterialPageRoute<void>(
        builder: (_) => QuestHistoryScreen(initialErrorsOnly: true, session: session),
      )).then((_) { if (mounted) _refresh(); });
    }
    return scroll([
      title('Revisão espaçada', '$due locais para hoje · $future locais futuras'),
      if (reviews.isEmpty && onlineHistory.isEmpty)
        card(const Text('Nenhuma revisão registrada. Erros e marcações aparecem após finalizar um simulado.')),
      if (onlineHistory.isNotEmpty) ...[
        card(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Quest API · histórico de revisão', style: TextStyle(fontWeight: FontWeight.bold)),
          const Text('Abra uma sessão para consultar erros e marcações. Detalhes exigem chave e assinatura válidas.'),
          TextButton.icon(onPressed: () => openQuest(), icon: const Icon(Icons.fact_check_outlined),
            label: const Text('Revisar sessões Quest')),
        ])),
        for (final session in onlineHistory)
          card(ListTile(
            title: Text('Sessão Quest #${session.id} · ${dateText(session.finishedAt.toLocal())}'),
            subtitle: Text(session.wrong == null ? 'Resumo antigo · detalhes a verificar' :
              '${session.wrong} erros · ${session.blank ?? 0} em branco'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => openQuest(session),
          )),
      ],
      if (reviews.isNotEmpty) const Text('Questões locais · hoje e futuras'),
      ...reviews.map((r) => card(ListTile(
        title: Text(r.question.statement, maxLines: 2),
        subtitle: Text('${r.question.subject} · ${r.dueAt == null ? 'Disponível agora' : r.dueAt!.isAfter(now) ? 'Futura: ${dateText(r.dueAt!.toLocal())}' : 'Disponível hoje'}'),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => showReviewDetail(r.question),
      ))),
      if (reviews.isNotEmpty)
        FilledButton(onPressed: () {
          setState(() { mode = 'review'; count = reviews.length.clamp(1, 30); });
          _go('Simulado');
        }, child: const Text('Refazer revisão local agora')),
    ]);
  }
  Future<void> exportResults(String format) => _action(() async {
    final rows = <List<String>>[
      [
        'Tipo',
        'ID',
        'Data',
        'Acertos',
        'Erros',
        'Em branco',
        'Total',
        'Tempo (s)',
      ],
      for (final h in history)
        [
          'Local',
          '${h.id}',
          dateText(h.finishedAt.toLocal()),
          '${h.correct}',
          '${h.wrong}',
          '${h.blank}',
          '${h.total}',
          '${h.usedSeconds}',
        ],
      for (final h in onlineHistory)
        [
          'Quest API',
          '${h.id}',
          dateText(h.finishedAt.toLocal()),
          '${h.correct}',
          '${h.wrong ?? "—"}',
          '${h.blank ?? "—"}',
          '${h.total}',
          '${h.usedSeconds}',
        ],
    ];
    late Uint8List bytes;
    if (format == 'csv') {
      String quote(String value) => '"${value.replaceAll('"', '""')}"';
      bytes = Uint8List.fromList(
        utf8.encode(
          '﻿${rows.map((row) => row.map(quote).join(';')).join('\r\n')}\r\n',
        ),
      );
    } else {
      final document = pw.Document();
      document.addPage(
        pw.MultiPage(
          build: (_) => [
            pw.Header(level: 0, child: pw.Text('J.V. Simulados - Resultados')),
            for (final row in rows.skip(1))
              pw.Padding(
                padding: const pw.EdgeInsets.only(bottom: 12),
                child: pw.Text(
                  '${row[0]} #${row[1]} - ${row[2]} | Acertos: ${row[3]} / ${row[6]} | Erros: ${row[4]} | Em branco: ${row[5]} | Tempo: ${row[7]} s',
                ),
              ),
          ],
        ),
      );
      bytes = await document.save();
    }
    final saved = await FilePicker.saveFile(
      fileName: 'jv-resultados.$format',
      bytes: bytes,
    );
    if (saved != null && mounted) _message('Relatório exportado em $saved');
  });
  Widget historyPage() => scroll([
    title(
      'Histórico',
      '${history.length + onlineHistory.length} simulados concluídos',
    ),
    Wrap(
      spacing: 10,
      children: [
        OutlinedButton.icon(
          onPressed: busy ? null : () => exportResults('csv'),
          icon: const Icon(Icons.table_view),
          label: const Text('Exportar CSV'),
        ),
        OutlinedButton.icon(
          onPressed: busy ? null : () => exportResults('pdf'),
          icon: const Icon(Icons.picture_as_pdf),
          label: const Text('Exportar PDF'),
        ),
      ],
    ),
    if (onlineHistory.isNotEmpty)
      TextButton.icon(
        onPressed: () => Navigator.push(
          context,
          MaterialPageRoute<void>(builder: (_) => const QuestHistoryScreen()),
        ),
        icon: const Icon(Icons.fact_check_outlined),
        label: const Text('Revisar erros online'),
      ),
    if (history.isEmpty && onlineHistory.isEmpty)
      card(Text('Você ainda não entregou um simulado.')),
    ...onlineHistory.map(
      (h) => card(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Quest API · sessão #${h.id}',
              style: const TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
            ),
            Text(
              '${dateText(h.finishedAt.toLocal())} · ${h.percent.toStringAsFixed(0)}% de acerto',
              style: TextStyle(color: accent),
            ),
            const SizedBox(height: 8),
            LinearProgressIndicator(value: h.percent / 100),
            const SizedBox(height: 8),
            Text(
              '${h.correct} certas de ${h.total} · ${durationText(Duration(seconds: h.usedSeconds))} de treino',
            ),
            Text(
              'Correções recentes disponíveis com conexão e assinatura válida.',
              style: TextStyle(color: secondaryText),
            ),
            TextButton(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => QuestHistoryScreen(session: h),
                ),
              ),
              child: const Text('Ver correção'),
            ),
          ],
        ),
      ),
    ),
    ...history.map(
      (h) => card(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Simulado #${h.id}',
              style: const TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
            ),
            Text(
              '${dateText(h.finishedAt.toLocal())} · ${h.percent.toStringAsFixed(0)}% de acerto',
              style: TextStyle(color: accent),
            ),
            const SizedBox(height: 8),
            LinearProgressIndicator(value: h.percent / 100),
            const SizedBox(height: 8),
            Text(
              '${h.correct} certas · ${h.wrong} erradas · ${h.blank} em branco',
            ),
            TextButton(
              onPressed: () => showCorrection(h.id),
              child: Text('Ver correção'),
            ),
          ],
        ),
      ),
    ),
  ]);
  Future<void> showCorrection(int id) async {
    final e = await repo.loadExam(id);
    if (e == null || !mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (c) => Scaffold(
          appBar: AppBar(title: Text('Correção #$id')),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              GeminiBatchReview(
                questions: [
                  for (final q in e.items)
                    (reviewStudyQuestion(q.question), q.selected),
                ],
              ),
              ...e.items
                  .map(
                    (q) => card(
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${q.position + 1}. ${q.question.statement}',
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            'Sua resposta: ${q.selected == null ? 'Em branco' : q.question.options[q.selected!]}',
                            style: TextStyle(
                              color: q.selected == q.correctAnswer
                                  ? const Color(0xff68e3b5)
                                  : Colors.orangeAccent,
                            ),
                          ),
                          Text(
                            'Gabarito: ${q.question.options[q.correctAnswer]}',
                          ),
                          if (q.question.explanation.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 10),
                              child: Text(
                                q.question.explanation,
                                style: TextStyle(color: secondaryText),
                              ),
                            ),
                          studyVideoButton(q.question),
                          if (q.question.explanation.isNotEmpty)
                            const Text('Comentário da fonte cadastrada'),
                          GeminiReviewButton(
                            question: reviewStudyQuestion(q.question),
                            selected: q.selected,
                          ),
                        ],
                      ),
                    ),
                  )
                  ,
            ],
          ),
        ),
      ),
    );
  }

  Uri videoSearch(StudyQuestion q) => Uri.https('www.youtube.com', '/results', {
    'search_query': '${q.subject} ${q.topic} aula explicação concurso',
  });

  Future<void> openStudyVideo(StudyQuestion q, {bool saved = false}) async {
    final uri = saved && q.videoUrl.isNotEmpty
        ? Uri.parse(q.videoUrl)
        : videoSearch(q);
    try {
      if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
        _message('Não foi possível abrir o YouTube. Confira a internet.');
      }
    } catch (_) {
      _message('Não foi possível abrir o YouTube. Confira a internet.');
    }
  }

  Widget studyVideoButton(StudyQuestion q) => Padding(
    padding: const EdgeInsets.only(top: 9),
    child: Wrap(
      spacing: 8,
      children: [
        OutlinedButton.icon(
          onPressed: () => openStudyVideo(q),
          icon: const Icon(Icons.play_circle_outline),
          label: Text('Buscar aulas no YouTube'),
        ),
        if (q.videoUrl.isNotEmpty)
          OutlinedButton.icon(
            onPressed: () => openStudyVideo(q, saved: true),
            icon: const Icon(Icons.link),
            label: Text('Vídeo indicado'),
          ),
      ],
    ),
  );

  Future<void> showReviewDetail(StudyQuestion q) => showDialog<void>(
    context: context,
    builder: (dialog) => AlertDialog(
      title: Text('${q.subject} · ${q.topic}'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              q.statement,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 10),
            ...List.generate(
              q.options.length,
              (i) => Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text('${String.fromCharCode(65 + i)}. ${q.options[i]}'),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Gabarito: ${q.options[q.answer]}',
              style: TextStyle(color: accent),
            ),
            if (q.explanation.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(q.explanation),
            ],
            studyVideoButton(q),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialog),
          child: Text('Fechar'),
        ),
      ],
    ),
  );

  Future<void> editSlot(StudySlot slot) async {
    final a = TextEditingController(text: slot.subject),
        b = TextEditingController(text: slot.topic),
        m = TextEditingController(text: '${slot.completedMinutes}');
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Bloco de estudo'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: a,
                readOnly: slot.id < 0,
                decoration: const InputDecoration(labelText: 'Disciplina'),
              ),
              TextField(
                controller: b,
                readOnly: slot.id < 0,
                decoration: const InputDecoration(labelText: 'Assunto'),
              ),
              TextField(
                controller: m,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Minutos (0 a 240)',
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: Text('Salvar'),
          ),
        ],
      ),
    );
    if (yes == true) {
      await _action(() async {
        await repo.updateSlot(slot, a.text, b.text, int.tryParse(m.text) ?? -1);
        await _refresh();
      });
    }
    a.dispose();
    b.dispose();
    m.dispose();
  }

  Future<void> addQuestion([StudyQuestion? existing]) async {
    final subject = TextEditingController(text: existing?.subject ?? '');
    final topic = TextEditingController(text: existing?.topic ?? '');
    final statement = TextEditingController(text: existing?.statement ?? '');
    final explanation = TextEditingController(
      text: existing?.explanation ?? '',
    );
    final video = TextEditingController(text: existing?.videoUrl ?? '');
    final options = (existing?.options ?? List.filled(4, ''))
        .map((value) => TextEditingController(text: value))
        .toList();
    final removedOptions = <TextEditingController>[];
    var answer = existing?.answer ?? 0;
    var difficulty = existing?.difficulty ?? 0;
    final yes = await showDialog<bool>(
      context: context,
      builder: (dialog) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          title: Text(
            existing == null ? 'Questão autoral' : 'Editar questão autoral',
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final field in [
                  (subject, 'Disciplina'),
                  (topic, 'Assunto'),
                  (statement, 'Enunciado'),
                  (explanation, 'Explicação do gabarito'),
                  (video, 'Link HTTPS do YouTube (opcional)'),
                ])
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: TextField(
                      controller: field.$1,
                      maxLines: field.$1 == statement || field.$1 == explanation
                          ? 3
                          : 1,
                      decoration: InputDecoration(labelText: field.$2),
                    ),
                  ),
                for (var i = 0; i < options.length; i++)
                  Row(
                    key: ObjectKey(options[i]),
                    children: [
                      Expanded(
                        child: TextField(
                          controller: options[i],
                          decoration: InputDecoration(
                            labelText:
                                'Alternativa ${String.fromCharCode(65 + i)}',
                          ),
                        ),
                      ),
                      if (options.length > 2)
                        IconButton(
                          tooltip: 'Remover alternativa',
                          icon: const Icon(Icons.remove_circle_outline),
                          onPressed: () => update(() {
                            removedOptions.add(options.removeAt(i));
                            if (answer == i) {
                              answer = 0;
                            } else if (answer > i) {
                              answer--;
                            }
                          }),
                        ),
                    ],
                  ),
                if (options.length < 10)
                  TextButton.icon(
                    onPressed: () =>
                        update(() => options.add(TextEditingController())),
                    icon: const Icon(Icons.add),
                    label: const Text('Adicionar alternativa'),
                  ),
                DropdownButtonFormField<int>(
                  key: ValueKey('answer-$answer-${options.length}'),
                  initialValue: answer,
                  decoration: const InputDecoration(labelText: 'Gabarito'),
                  items: List.generate(
                    options.length,
                    (i) => DropdownMenuItem(
                      value: i,
                      child: Text(String.fromCharCode(65 + i)),
                    ),
                  ),
                  onChanged: (v) => update(() => answer = v!),
                ),
                DropdownButtonFormField<int>(
                  initialValue: difficulty,
                  decoration: const InputDecoration(labelText: 'Dificuldade'),
                  items: [
                    const DropdownMenuItem(
                      value: 0,
                      child: Text('Não classificada'),
                    ),
                    for (var i = 1; i <= 5; i++)
                      DropdownMenuItem(value: i, child: Text('Nível $i')),
                  ],
                  onChanged: (v) => update(() => difficulty = v ?? 0),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialog, true),
              child: const Text('Salvar'),
            ),
          ],
        ),
      ),
    );
    if (yes == true) {
      await _action(() async {
        await repo.addAuthorial(
          id: existing?.id,
          subject: subject.text,
          topic: topic.text,
          statement: statement.text,
          options: options.map((c) => c.text).toList(),
          answer: answer,
          explanation: explanation.text,
          videoUrl: video.text,
          difficulty: difficulty == 0 ? null : difficulty,
        );
        await _refresh();
        _message('Questão salva. Confira o gabarito para liberá-la.');
      });
    }
    for (final controller in [
      subject,
      topic,
      statement,
      explanation,
      video,
      ...options,
      ...removedOptions,
    ]) {
      controller.dispose();
    }
  }

  Future<void> _approveReviewed() async {
    final ids = Set<int>.of(reviewedPending);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Confirmar aprovação'),
        content: Text(
          'Você conferiu o enunciado e o gabarito das ${ids.length} questões selecionadas?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('Conferi e aprovo'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await _action(() async {
      final count = await repo.approveReviewedQuestions(ids);
      reviewedPending.removeAll(ids);
      await _refresh();
      _message('$count questões aprovadas.');
    });
  }

  Future<void> reviewQuestion(StudyQuestion q) async {
    var answer = q.answer;
    final choice = await showDialog<String>(
      context: context,
      builder: (dialog) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          title: Text('Conferir gabarito'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${q.subject} · ${q.topic}'),
                Text('Origem: ${q.source}'),
                if (q.sourceRef.isNotEmpty)
                  SelectableText('Referência: ${q.sourceRef}'),
                const SizedBox(height: 8),
                Text(q.statement),
                const SizedBox(height: 10),
                ...List.generate(
                  q.options.length,
                  (i) =>
                      Text('${String.fromCharCode(65 + i)}. ${q.options[i]}'),
                ),
                DropdownButtonFormField<int>(
                  initialValue: answer,
                  items: List.generate(
                    q.options.length,
                    (i) => DropdownMenuItem(
                      value: i,
                      child: Text(String.fromCharCode(65 + i)),
                    ),
                  ),
                  onChanged: (v) => update(() => answer = v!),
                ),
              ],
            ),
          ),
          actions: [
            if (q.source == 'Autoral do usuário' &&
                q.sourceRef.startsWith('authorial:'))
              TextButton(
                onPressed: () => Navigator.pop(dialog, 'edit'),
                child: const Text('Editar'),
              ),
            TextButton(
              onPressed: () => Navigator.pop(dialog, 'cancel'),
              child: Text('Cancelar'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialog, 'reject'),
              child: Text('Excluir'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialog, 'approve'),
              child: Text('Aprovar'),
            ),
          ],
        ),
      ),
    );
    if (choice == 'edit') {
      await addQuestion(q);
    } else if (choice == 'approve' || choice == 'reject') {
      await _action(() async {
        await repo.reviewAuthorial(q.id, answer, choice == 'approve');
        await _refresh();
      });
    }
  }
}
