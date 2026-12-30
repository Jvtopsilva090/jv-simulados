import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'beta_client.dart';

class BetaScreen extends StatefulWidget {
  const BetaScreen({super.key, this.callback, this.onConsumed});
  final Uri? callback;
  final VoidCallback? onConsumed;
  @override
  State<BetaScreen> createState() => _BetaScreenState();
}

class _BetaScreenState extends State<BetaScreen> {
  final client = BetaClient();
  bool resetting = false;
  bool? googleEnabled;
  @override
  void initState() {
    super.initState();
    if (widget.callback != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => consume());
    } else {
      run(() async {
        final value = await client.restore();
        if (client.configured) {
          try {
            final settings = await client.authSettings();
            if (mounted) setState(() => googleEnabled = (settings['external'] as Map?)?['google'] == true);
          } catch (_) { /* Offline study remains available. */ }
        }
        if (mounted) { setState(() => signed = value); }
      });
    }
  }

  @override
  void didUpdateWidget(covariant BetaScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.callback != null && widget.callback != oldWidget.callback) {
      WidgetsBinding.instance.addPostFrameCallback((_) => consume());
    }
  }

  void consume() {
    final uri = widget.callback;
    if (uri == null || !mounted) return;
    widget.onConsumed?.call();
    run(() async {
      await client.loadConfiguration();
      await client.completeGoogle(uri);
      if (mounted) {
        setState(() {
          signed = true;
          resetting = uri.queryParameters['flow'] == 'recovery';
        });
      }
    });
  }

  Future<void> google() async {
    final uri = await client.googleAuthorization(
      'br.com.jvsimulados.beta://login',
    );
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      throw StateError('Não foi possível abrir o navegador.');
    }
  }

  final email = TextEditingController(), password = TextEditingController();
  final projectUrl = TextEditingController(), projectKey = TextEditingController();
  bool signed = false, busy = false;
  String topic = 'Redes', message = '';
  Map<String, dynamic>? exam;
  List<int> answers = [];
  List<dynamic>? history;
  @override
  void dispose() {
    client.close();
    projectUrl.dispose(); projectKey.dispose();
    email.dispose();
    password.dispose();
    super.dispose();
  }

  Future<void> run(Future<void> Function() action) async {
    if (busy) return;
    setState(() {
      busy = true;
      message = '';
    });
    try {
      await action();
    } catch (e) {
      if (mounted) {
        setState(() => message = e.toString().replaceFirst('Bad state: ', ''));
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(20),
    children: [
      Text('Beta privada', style: Theme.of(context).textTheme.headlineMedium),
      const Text(
        'Área de testes com questões autorais. Seu banco e histórico locais permanecem disponíveis.',
      ),
      const SizedBox(height: 16),
      if (!client.configured)
        Column(children: [
          const Text('Informe a URL e a chave publicável do projeto dedicado ao Simulados.'),
          TextField(controller: projectUrl, decoration: const InputDecoration(labelText: 'URL HTTPS do projeto')),
          TextField(controller: projectKey, obscureText: true, decoration: const InputDecoration(labelText: 'Chave publicável')),
          FilledButton(onPressed: busy ? null : () => run(() async {
            await client.configure(projectUrl.text, projectKey.text);
            if (mounted) setState(() { message = 'Configuração salva.'; projectKey.clear(); });
          }), child: const Text('Salvar servidor')),
        ])
      else if (!signed) ...[
        FilledButton(
          onPressed: busy || googleEnabled != true ? null : () => run(google),
          child: const Text('Entrar com Google'),
        ),
        if (googleEnabled == false) const Text('Google ainda não está habilitado no Supabase.'),
        const Text('Use uma conta de teste autorizada por e-mail.'),
        TextField(
          controller: email,
          decoration: const InputDecoration(labelText: 'E-mail convidado'),
          keyboardType: TextInputType.emailAddress,
        ),
        TextField(
          controller: password,
          obscureText: true,
          decoration: const InputDecoration(labelText: 'Senha'),
        ),
        FilledButton(
          onPressed: busy
              ? null
              : () => run(() async {
                  await client.login(email.text.trim(), password.text);
                  if (mounted) {
                    setState(() {
                      signed = true;
                      password.clear();
                    });
                  }
                }),
          child: const Text('Entrar'),
        ),
        TextButton(
          onPressed: busy
              ? null
              : () => run(() async {
                  if (!email.text.contains('@')) {
                    throw StateError('Informe seu e-mail.');
                  }
                  await client.recover(
                    email.text.trim(),
                    'br.com.jvsimulados.beta://login?flow=recovery',
                  );
                  if (mounted) {
                    setState(
                      () => message =
                          'Se a conta existir, confira o e-mail de recuperação.',
                    );
                  }
                }),
          child: const Text('Recuperar senha'),
        ),
      ] else if (resetting) ...[
        TextField(
          controller: password,
          obscureText: true,
          decoration: const InputDecoration(labelText: 'Nova senha'),
        ),
        FilledButton(
          onPressed: busy
              ? null
              : () => run(() async {
                  await client.setPassword(password.text);
                  if (mounted) {
                    setState(() {
                      resetting = false;
                      password.clear();
                      message = 'Senha alterada.';
                    });
                  }
                }),
          child: const Text('Salvar nova senha'),
        ),
      ] else ...[
        DropdownButton<String>(
          value: topic,
          items: [
            'Redes',
            'Banco de dados',
          ].map((t) => DropdownMenuItem(value: t, child: Text(t))).toList(),
          onChanged: busy || exam != null
              ? null
              : (t) => setState(() => topic = t!),
        ),
        if (exam == null)
          FilledButton(
            onPressed: busy
                ? null
                : () => run(() async {
                    final data = await client.start(topic, 2);
                    if (mounted) {
                      setState(() {
                        exam = data;
                        answers = List.filled(
                          (data['questions'] as List).length,
                          -1,
                        );
                      });
                    }
                  }),
            child: const Text('Iniciar simulado beta'),
          ),
        if (exam != null) ...[
          for (final (i, q) in (exam!['questions'] as List).indexed) ...[
            Text('${i + 1}. ${q['statement']}'),
            for (final (j, opt) in (q['options'] as List).indexed)
              ListTile(
                leading: Icon(
                  answers[i] == j
                      ? Icons.radio_button_checked
                      : Icons.radio_button_off,
                ),
                title: Text(opt.toString()),
                onTap: busy ? null : () => setState(() => answers[i] = j),
              ),
          ],
          FilledButton(
            onPressed: busy || answers.contains(-1)
                ? null
                : () => run(() async {
                    final result = await client.finish(
                      exam!['id'] as String,
                      answers,
                    );
                    if (mounted) {
                      setState(() {
                        final explanations = (result['resolution'] as List)
                            .map((q) => q['explanation'])
                            .join(' ');
                        message = "Acertos: ${result['score']}. $explanations";
                        exam = null;
                      });
                    }
                  }),
            child: const Text('Corrigir'),
          ),
        ],
        TextButton(
          onPressed: busy
              ? null
              : () => run(() async {
                  final rows = await client.history();
                  if (mounted) setState(() => history = rows);
                }),
          child: const Text('Consultar histórico beta'),
        ),
        if (history != null)
          for (final h in history!)
            Text("${h['topic']} · Acertos: ${h['score'] ?? 'em andamento'}"),
        TextButton(
          onPressed: busy
              ? null
              : () => run(() async {
                  await client.logout();
                  if (mounted) {
                    setState(() {
                      signed = false;
                      exam = null;
                      history = null;
                    });
                  }
                }),
          child: const Text('Sair da beta'),
        ),
      ],
      if (busy) const LinearProgressIndicator(),
      if (message.isNotEmpty)
        Padding(padding: const EdgeInsets.all(12), child: Text(message)),
    ],
  );
}
