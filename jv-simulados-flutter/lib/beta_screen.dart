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
  @override
  void initState() {
    super.initState();
    if (widget.callback != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => consume());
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
      await client.completeGoogle(uri);
      if (mounted) setState(() => signed = true);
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
  bool signed = false, busy = false;
  String topic = 'Redes', message = '';
  Map<String, dynamic>? exam;
  List<int> answers = [];
  List<dynamic>? history;
  @override
  void dispose() {
    client.close();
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
        const Text(
          'Configure o servidor beta na compilação para habilitar o acesso.',
        )
      else if (!signed) ...[
        FilledButton(
          onPressed: busy ? null : () => run(google),
          child: const Text('Entrar com Google'),
        ),
        const Text('Ou use a conta de teste convidada'),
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
              : () => setState(() {
                  client.logout();
                  signed = false;
                  exam = null;
                  history = null;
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
