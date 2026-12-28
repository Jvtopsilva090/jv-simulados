import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';
import 'quest_api.dart';

const secureIntegrations = FlutterSecureStorage();
const geminiKeyName = 'jv_gemini_key_v1';
String? sessionGemini;
Future<String?> readGeminiKey() async =>
    sessionGemini ?? await secureIntegrations.read(key: geminiKeyName);
Future<void> testGeminiKey(String key) async {
  if (key.trim().length < 12 || key.contains(RegExp(r'\s'))) {
    throw const FormatException('Chave inválida.');
  }
  final client = http.Client();
  try {
    final req =
        http.Request(
            'GET',
            Uri.parse(
              'https://generativelanguage.googleapis.com/v1beta/models/gemini-3.1-flash-lite',
            ),
          )
          ..followRedirects = false
          ..headers['x-goog-api-key'] = key.trim();
    final response = await client
        .send(req)
        .timeout(const Duration(seconds: 20));
    if (response.statusCode != 200) {
      throw StateError(
        'Gemini HTTP ${response.statusCode}. Confira chave e acesso ao modelo.',
      );
    }
  } finally {
    client.close();
  }
}

class IntegrationsScreen extends StatefulWidget {
  const IntegrationsScreen({super.key});
  @override
  State<IntegrationsScreen> createState() => _IntegrationsScreenState();
}

class _IntegrationsScreenState extends State<IntegrationsScreen> {
  final quest = QuestApiClient();
  String message = '';
  bool busy = false;
  bool hasQuest = false, hasGemini = false;
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final q = await quest.hasKey();
      final g = (await readGeminiKey())?.isNotEmpty ?? false;
      if (mounted) {
        setState(() {
          hasQuest = q;
          hasGemini = g;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => message = 'Armazenamento seguro indisponível.');
      }
    }
  }

  @override
  void dispose() {
    quest.close();
    super.dispose();
  }

  Future<void> configure(bool isGemini) async {
    final field = TextEditingController();
    final key = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(isGemini ? 'Chave Gemini' : 'Chave Quest API'),
        content: TextField(
          controller: field,
          obscureText: true,
          decoration: const InputDecoration(labelText: 'Cole sua chave'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, field.text.trim()),
            child: const Text('Testar'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'SAVE:${field.text.trim()}'),
            child: const Text('Testar e salvar'),
          ),
        ],
      ),
    );
    field.dispose();
    if (key == null || !mounted) return;
    final save = key.startsWith('SAVE:');
    final value = save ? key.substring(5) : key;
    setState(() {
      busy = true;
      message = 'Testando conexão…';
    });
    try {
      if (isGemini) {
        await testGeminiKey(value);
        if (save) {
          await secureIntegrations.write(key: geminiKeyName, value: value);
        } else {
          sessionGemini = value;
        }
      } else {
        if (save) {
          await quest.saveKey(value);
        } else {
          await quest.testKey(value);
        }
      }
      if (mounted) {
        setState(
          () => message =
              'Conexão testada em ${DateTime.now().toLocal()}${save ? ' · chave salva' : ''}.',
        );
      }
      await load();
    } catch (e) {
      if (mounted) {
        setState(
          () => message = 'Falha no teste. Confira chave, conexão e cota.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> remove(bool g) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Remover chave?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Remover'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      if (g) {
        await secureIntegrations.delete(key: geminiKeyName);
        sessionGemini = null;
      } else {
        await quest.removeKey();
      }
      await load();
      if (mounted) setState(() => message = 'Chave removida.');
    } catch (e) {
      if (mounted) {
        setState(() => message = 'Não foi possível remover a chave.');
      }
    }
  }

  Widget card(bool g) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            g ? 'Gemini · IA' : 'Quest API · questões licenciadas',
            style: const TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
          ),
          Text((g ? hasGemini : hasQuest) ? 'Chave configurada' : 'Sem chave'),
          Text(
            g
                ? 'Crie uma chave no Google AI Studio. Copie, volte e cole aqui. O nível gratuito pode usar conteúdo para melhorar produtos.'
                : 'Crie sua conta no site da Quest API. Copie a chave do painel, volte e cole aqui. A consulta de cota não busca questões.',
          ),
          Wrap(
            spacing: 8,
            children: [
              TextButton(
                onPressed: () => launchUrl(
                  Uri.parse(
                    g
                        ? 'https://aistudio.google.com/apikey'
                        : 'https://quest.api.br/',
                  ),
                  mode: LaunchMode.externalApplication,
                ),
                child: const Text('Abrir site oficial'),
              ),
              FilledButton(
                onPressed: busy ? null : () => configure(g),
                child: const Text('Configurar / testar'),
              ),
              if (g ? hasGemini : hasQuest)
                TextButton(
                  onPressed: () => remove(g),
                  child: const Text('Remover'),
                ),
            ],
          ),
          TextButton(
            onPressed: () => launchUrl(
              Uri.parse(
                g
                    ? 'https://ai.google.dev/gemini-api/docs/pricing'
                    : 'https://quest.api.br/',
              ),
              mode: LaunchMode.externalApplication,
            ),
            child: const Text('Conferir termos e custos no site'),
          ),
        ],
      ),
    ),
  );
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Integrações / APIs')),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text(
          'Use suas próprias chaves. O estudo offline funciona sem chave.',
        ),
        card(false),
        card(true),
        Text(message),
      ],
    ),
  );
}
