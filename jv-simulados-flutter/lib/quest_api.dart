import 'dart:convert';
import 'dart:math';
import 'dart:async';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:html/parser.dart' as html_parser;
import 'package:http/http.dart' as http;

class QuestPaymentRequired extends StateError {
  QuestPaymentRequired()
    : super(
        'A Quest API recusou a consulta de cota (HTTP 402). Confira a assinatura e os créditos no painel.',
      );
}

class QuestRouteNotFound extends StateError {
  QuestRouteNotFound() : super('Recurso Quest não encontrado (HTTP 404).');
}

class QuestQuestion {
  const QuestQuestion({
    required this.id,
    required this.statement,
    required this.options,
    required this.answer,
    required this.subject,
    required this.topic,
    required this.bank,
    required this.year,
    required this.organization,
    required this.role,
    required this.attribution,
    this.local = false,
    this.aiAuthorial = false,
    this.explanation = '',
    this.difficulty,
  });

  final String id,
      statement,
      subject,
      topic,
      bank,
      year,
      organization,
      role,
      attribution;
  final List<String> options;
  final int answer;
  final bool local;
  final bool aiAuthorial;
  final String explanation;
  final int? difficulty;

  Map<String, Object> toSnapshot() => {
    'id': id,
    'statement': statement,
    'options': options,
    'answer': answer,
    'subject': subject,
    'topic': topic,
    'bank': bank,
    'year': year,
    'organization': organization,
    'role': role,
    'attribution': attribution,
    'local': local,
    'aiAuthorial': aiAuthorial,
    'explanation': explanation,
    'difficulty': difficulty ?? 0,
  };

  factory QuestQuestion.fromSnapshot(Map<String, dynamic> row) {
    final options = List<String>.from(row['options'] as List);
    final answer = row['answer'] as int;
    if (options.length < 2 ||
        answer < -1 ||
        answer >= options.length ||
        (row['id'] as String).isEmpty ||
        (row['statement'] as String).isEmpty) {
      throw const FormatException('Questão salva inválida.');
    }
    return QuestQuestion(
      id: row['id'] as String,
      statement: row['statement'] as String,
      options: options,
      answer: answer,
      subject: row['subject'] as String,
      topic: row['topic'] as String,
      bank: row['bank'] as String,
      year: row['year'] as String,
      organization: row['organization'] as String,
      role: row['role'] as String,
      attribution: row['attribution'] as String,
      local: row['local'] == true,
      aiAuthorial: row['aiAuthorial'] == true && row['local'] == true,
      explanation: row['explanation'] as String? ?? '',
      difficulty: row['difficulty'] as int?,
    );
  }

  static String _plain(Object? value) =>
      html_parser.parseFragment(value?.toString() ?? '').text?.trim() ?? '';

  static bool _hasUnsupportedMedia(String html) =>
      html_parser
          .parseFragment(html)
          .querySelector('img, svg, math, .ql-formula, video, audio, iframe') !=
      null;

  static QuestQuestion fromJson(Map<String, dynamic> row) {
    final id = row['id']?.toString().trim() ?? '';
    if (id.isEmpty || row['anulada'] == true) {
      throw const FormatException('Questão sem ID ou anulada');
    }
    final attachments = row['anexos'];
    if (attachments is List && attachments.isNotEmpty) {
      throw const FormatException('Questão com anexo não suportado');
    }
    final rawStatement = row['enunciado']?.toString() ?? '';
    final associated = row['textos_associados'];
    if (_hasUnsupportedMedia(rawStatement) ||
        (associated is List &&
            associated.any((text) => _hasUnsupportedMedia(text.toString())))) {
      throw const FormatException('Enunciado com mídia não suportada');
    }
    final choices = row['alternativas'];
    if (choices is! List || choices.length < 2 || choices.length > 10) {
      throw const FormatException('Alternativas ausentes');
    }
    final options = <String>[], labels = <String>[];
    for (final entry in choices) {
      if (entry is! Map) throw const FormatException('Alternativa inválida');
      final choice = Map<String, dynamic>.from(entry);
      final media = choice['imagens'];
      final raw = choice['texto']?.toString() ?? '';
      if ((media is List && media.isNotEmpty) || _hasUnsupportedMedia(raw)) {
        throw const FormatException('Alternativa com mídia não suportada');
      }
      options.add(_plain(raw));
      labels.add(choice['letra']?.toString() ?? '');
    }
    final provided = row['gabarito']?.toString().trim();
    final answer = provided == null || provided.isEmpty ? -1 : labels.indexOf(provided);
    if ((provided != null && provided.isNotEmpty && answer < 0) || options.any((text) => text.isEmpty)) {
      throw const FormatException('Gabarito ou alternativa inválida');
    }
    final prefix = associated is List
        ? associated.map(_plain).where((text) => text.isNotEmpty).join('\n')
        : '';
    final statement = [
      prefix,
      _plain(rawStatement),
    ].where((text) => text.isNotEmpty).join('\n\n');
    if (statement.isEmpty) throw const FormatException('Enunciado vazio');
    final classification = row['classificacao'] is Map
        ? Map<String, dynamic>.from(row['classificacao'] as Map)
        : <String, dynamic>{};
    final exams = row['provas'];
    final exam = exams is List && exams.isNotEmpty && exams.first is Map
        ? Map<String, dynamic>.from(exams.first as Map)
        : <String, dynamic>{};
    return QuestQuestion(
      id: id,
      statement: statement,
      options: options,
      answer: answer,
      subject: classification['materia']?.toString() ?? '',
      topic: classification['assunto']?.toString() ?? '',
      bank: exam['banca']?.toString() ?? '',
      year: exam['ano']?.toString() ?? '',
      organization: exam['orgao']?.toString() ?? '',
      role: exam['cargo']?.toString() ?? '',
      difficulty: row['dificuldade'] is num
          ? (row['dificuldade'] as num).toInt()
          : null,
      explanation: _plain(
        row['explicacao'] ?? row['comentario'] ?? row['comentario_gabarito'],
      ),
      attribution:
          [
                row['fonte'],
                row['autoria'],
                row['referencia'],
                row['url'],
                row['licenca'],
              ]
              .where(
                (value) => value != null && value.toString().trim().isNotEmpty,
              )
              .map((value) => _plain(value))
              .join(' · '),
    );
  }
}

class QuestQuota {
  const QuestQuota({
    required this.remaining,
    required this.used,
    required this.unlimited,
  });
  final int remaining, used;
  final bool unlimited;
}

class QuestQuote {
  const QuestQuote({
    required this.count,
    required this.unitCost,
    required this.remaining,
    required this.unlimited,
  });
  final int count, unitCost, remaining;
  final bool unlimited;
  int get maximumCost => count * unitCost;
}

class QuestPage {
  const QuestPage({
    required this.questions,
    required this.skipped,
    required this.hasMore,
    required this.nextCursor,
  });
  final List<QuestQuestion> questions;
  final int skipped;
  final bool hasMore;
  final String? nextCursor;
}

class QuestApiClient {
  QuestApiClient({
    http.Client? client,
    FlutterSecureStorage? storage,
    Future<String?> Function()? readKey,
    Duration? requestSpacing,
  }) : _client = client ?? http.Client(),
       _storage = storage ?? const FlutterSecureStorage(),
       _readKeyOverride = readKey,
       _persistentCursors = client == null,
       _requestSpacing =
           requestSpacing ??
           (client == null
               ? const Duration(milliseconds: 1200)
               : Duration.zero);

  static const _keyName = 'quest_api_key';
  static final Stopwatch _clock = Stopwatch()..start();
  static Future<void> _requestQueue = Future<void>.value();
  static int _nextAllowedMs = 0;
  final http.Client _client;
  final FlutterSecureStorage _storage;
  final Future<String?> Function()? _readKeyOverride;
  final Duration _requestSpacing;
  final bool _persistentCursors;
  final Map<String, String> _testCursors = {};

  Future<void> _pace() {
    if (_requestSpacing == Duration.zero) return Future<void>.value();
    final next = _requestQueue.then((_) async {
      final waitMs = _nextAllowedMs - _clock.elapsedMilliseconds;
      if (waitMs > 0) {
        await Future<void>.delayed(Duration(milliseconds: waitMs));
      }
      _nextAllowedMs =
          _clock.elapsedMilliseconds + _requestSpacing.inMilliseconds;
    });
    _requestQueue = next;
    return next;
  }

  Future<bool> hasKey() async => ((await _readKey()) ?? '').isNotEmpty;
  Future<String?> _readKey() =>
      _readKeyOverride?.call() ?? _storage.read(key: _keyName);

  Future<void> testKey(String value) async {
    final key = value.trim();
    if (key.length < 12 || key.contains(RegExp(r'\s'))) {
      throw ArgumentError('Chave inválida.');
    }
    final result = await _get('/quota', const {}, key);
    if (result is! Map) throw const FormatException('Cota inválida.');
  }

  Future<void> saveKey(String value) async {
    final key = value.trim();
    if (key.length < 12 || key.contains(RegExp(r'\s'))) {
      throw ArgumentError('Informe uma chave válida da Quest API.');
    }
    final data = await _get('/quota', const {}, key);
    if (data is! Map) throw const FormatException('Cota inválida.');
    // Rotating a key must preserve the device's protected study records.
    await _storage.write(key: _keyName, value: key);
  }

  Future<void> removeKey() async {
    await _storage.delete(key: _keyName);
  }

  void close() => _client.close();

  Future<dynamic> _get(
    String route, [
    Map<String, String> query = const {},
    String? candidate,
  ]) async {
    final key = candidate ?? await _readKey();
    if (key == null || key.isEmpty) {
      throw StateError('Configure a chave da Quest API no celular.');
    }
    final uri = Uri.https('api.quest.api.br', route, query);
    late http.Response response;
    for (var attempt = 0; attempt < 2; attempt++) {
      await _pace();
      final request = http.Request('GET', uri)
        ..followRedirects = false
        ..headers.addAll({'X-API-Key': key, 'Accept': 'application/json'});
      try {
        final streamed = await _client.send(request).timeout(const Duration(seconds: 25));
        response = await http.Response.fromStream(streamed).timeout(const Duration(seconds: 25));
      } on TimeoutException {
        throw StateError('A Quest API demorou a responder. Verifique a conexão e tente novamente.');
      } on http.ClientException {
        throw StateError('Sem conexão com a Quest API. Verifique a rede e tente novamente.');
      }
      if (response.statusCode != 429 ||
          route == '/v2/questoes' ||
          attempt == 1) {
        break;
      }
      final seconds = int.tryParse(response.headers['retry-after'] ?? '') ?? 2;
      await Future<void>.delayed(Duration(seconds: seconds.clamp(1, 10)));
    }
    if (response.statusCode != 200) {
      if (response.statusCode == 404) throw QuestRouteNotFound();
      final body = response.body.trimLeft();
      if (response.statusCode == 403 &&
          !body.startsWith('{') &&
          !body.startsWith('[')) {
        throw StateError(
          'Acesso à Quest API bloqueado pelo servidor ou pela rede (HTTP 403). Verifique a conexão e tente novamente.',
        );
      }
      final message = switch (response.statusCode) {
        401 => 'Chave inválida ou revogada.',
        402 =>
          'A Quest API recusou a cota ou assinatura (HTTP 402). Consulte o painel.',
        403 => 'Seu plano não permite este recurso.',
        429 =>
          'Limite de requisições atingido. Aguarde ${response.headers['retry-after'] ?? 'alguns'} segundos e tente novamente.',
        503 => 'Serviço temporariamente indisponível.',
        _ => 'Quest API respondeu HTTP ${response.statusCode}.',
      };
      if (response.statusCode == 402 && route == '/quota') {
        throw QuestPaymentRequired();
      }
      throw StateError(message);
    }
    final decoded = jsonDecode(utf8.decode(response.bodyBytes));
    if (decoded is! Map || !decoded.containsKey('data')) {
      throw const FormatException('Resposta inválida da Quest API.');
    }
    return decoded['data'];
  }

  Future<QuestQuota> quota() async {
    final data = await _get('/quota');
    if (data is! Map) throw const FormatException('Cota inválida.');
    return QuestQuota(
      remaining: (data['remaining'] as num?)?.toInt() ?? 0,
      used: (data['used'] as num?)?.toInt() ?? 0,
      unlimited: data['unlimited'] == true,
    );
  }

  /// Fetch only when correcting. A missing answer is never treated as a wrong response.
  Future<int> answerFor(QuestQuestion question) async {
    if (question.answer >= 0) return question.answer;
    final data = await _get('/v2/questoes/${Uri.encodeComponent(question.id)}/gabarito');
    if (data is! Map || data['questao_id']?.toString() != question.id) {
      throw const FormatException('Gabarito não corresponde à questão.');
    }
    final label = data['gabarito']?.toString().trim().toUpperCase() ?? '';
    final index = label.length == 1 ? label.codeUnitAt(0) - 65 : -1;
    // Certo/errado uses C/E, which are labels rather than positions.
    final trueFalse = question.options.length == 2 &&
        question.options[0].toLowerCase() == 'certo' &&
        question.options[1].toLowerCase() == 'errado';
    final resolved = trueFalse && label == 'C' ? 0
        : trueFalse && label == 'E' ? 1 : index;
    if (resolved < 0 || resolved >= question.options.length) {
      throw const FormatException('Gabarito ainda indisponível ou inválido.');
    }
    return resolved;
  }


  Future<QuestQuestion> withAnswer(QuestQuestion question) async {
    final answer = await answerFor(question);
    return QuestQuestion.fromSnapshot({...question.toSnapshot(), 'answer': answer});
  }

  Future<List<String>> banks(String search) => _filter('bancas', search);
  Future<List<String>> matters(String search) => _filter('materias', search);
  Future<List<String>> topics(String subject, String search) {
    if (subject.isEmpty) throw ArgumentError('Selecione uma matéria oficial.');
    return _filter('assuntos', search, subject: subject);
  }

  Future<List<String>> _filter(
    String type,
    String search, {
    String? subject,
  }) async {
    final query = <String, String>{'q': search.trim()};
    query['per_page'] = '20';
    if (subject != null) query['materia'] = subject;
    dynamic data;
    try {
      data = await _get('/v2/filtros/questoes/$type', query);
    } on QuestRouteNotFound {
      data = await _get('/v2/filtros/$type', query);
    }
    if (data is! Map || data['items'] is! List) {
      throw const FormatException('Filtro oficial inválido.');
    }
    return (data['items'] as List).map((value) =>
      value is Map ? value['value']?.toString() ?? '' : value.toString()
    ).where((value) => value.isNotEmpty).toList();
  }

  Future<QuestQuote> quote(int wanted) async {
    final balance = await quota();
    final pricing = await _get('/billing/pricing');
    if (pricing is! Map) throw const FormatException('Preço inválido.');
    final question = (pricing['questionCredits'] as num?)?.toInt() ?? 0;
    final multiplier = (pricing['answerMultiplier'] as num?)?.toInt() ?? 0;
    final unit = question * multiplier;
    if (unit < 1) {
      throw const FormatException('Preço por questão indisponível.');
    }
    if (!balance.unlimited && balance.remaining < unit) {
      throw StateError('Cota insuficiente para uma questão com gabarito.');
    }
    final count = balance.unlimited
        ? wanted.clamp(1, 70)
        : min(wanted.clamp(1, 70), balance.remaining ~/ unit);
    return QuestQuote(
      count: count,
      unitCost: unit,
      remaining: balance.remaining,
      unlimited: balance.unlimited,
    );
  }

  Future<QuestPage> search({
    required String bank,
    required QuestQuote quote,
    String? matter,
    String? topic,
    String? year,
    String? cursor,
    int? difficulty,
  }) async {
    if (quote.count < 1 || quote.count > 20) {
      throw ArgumentError('Cada página deve conter de 1 a 20 questões.');
    }
    if (difficulty != null && (difficulty < 1 || difficulty > 5)) {
      throw ArgumentError('Dificuldade deve ficar entre 1 e 5.');
    }
    if (bank.trim().isEmpty && (matter == null || matter.trim().isEmpty)) {
      throw ArgumentError('Selecione uma matéria ou banca oficial.');
    }
    final currentQuote = await this.quote(quote.count);
    if (currentQuote.count != quote.count ||
        currentQuote.unitCost != quote.unitCost) {
      throw StateError('Saldo ou preço mudou. Confira o custo novamente.');
    }
    final query = <String, String>{
      if (bank.trim().isNotEmpty) 'banca': bank,
      'tem_gabarito': 'true',
      'include_gabarito': 'false',
      'anulada': 'false',
      'per_page': '${quote.count}',
      'include_total': 'false',
      if (difficulty != null) 'dificuldade': '$difficulty',
    };
    if (matter != null && matter.isNotEmpty) query['materia'] = matter;
    if (topic != null && topic.isNotEmpty) query['assunto'] = topic;
    if (year != null && year.isNotEmpty) query['ano'] = year;
    if (cursor != null && cursor.isNotEmpty) query['after_id'] = cursor;
    final data = await _get('/v2/questoes', query);
    if (data is! Map || data['items'] is! List) {
      throw const FormatException('Página de questões inválida.');
    }
    final questions = <QuestQuestion>[];
    var skipped = 0;
    for (final item in data['items'] as List) {
      try {
        if (item is! Map) throw const FormatException('Questão inválida');
        questions.add(QuestQuestion.fromJson(Map<String, dynamic>.from(item)));
      } on FormatException {
        skipped++;
      }
    }
    return QuestPage(
      questions: questions,
      skipped: skipped,
      hasMore: data['has_more'] == true,
      nextCursor: data['next_cursor']?.toString(),
    );
  }

  Future<QuestPage> searchExam({
    required String matter,
    required QuestQuote quote,
    String? topic,
    int? difficulty,
  }) async {
    final questions = <QuestQuestion>[];
    final ids = <String>{};
    var skipped = 0;
    final cursorKey =
        'quest_cursor_v1_${base64Url.encode(utf8.encode(jsonEncode([matter, topic, difficulty])))}';
    String? cursor = _persistentCursors
        ? await _storage.read(key: cursorKey)
        : _testCursors[cursorKey];
    var hasMore = true;
    var received = 0;
    while (received < quote.count && hasMore) {
      final page = await search(
        bank: '',
        matter: matter,
        topic: topic,
        difficulty: difficulty,
        cursor: cursor,
        quote: QuestQuote(
          count: min(20, quote.count - received),
          unitCost: quote.unitCost,
          remaining: quote.remaining,
          unlimited: quote.unlimited,
        ),
      );
      received += page.questions.length + page.skipped;
      skipped += page.skipped;
      for (final q in page.questions) {
        if (ids.add(q.id)) {
          questions.add(q);
        }
      }
      hasMore =
          page.hasMore &&
          page.nextCursor != null &&
          page.nextCursor != cursor &&
          page.questions.length + page.skipped > 0;
      cursor = page.nextCursor;
    }
    if (cursor != null || received > 0) {
      if (hasMore && cursor != null) {
        if (_persistentCursors) {
          await _storage.write(key: cursorKey, value: cursor);
        } else {
          _testCursors[cursorKey] = cursor;
        }
      } else {
        if (_persistentCursors) {
          await _storage.delete(key: cursorKey);
        } else {
          _testCursors.remove(cursorKey);
        }
      }
    }
    return QuestPage(
      questions: questions,
      skipped: skipped,
      hasMore: hasMore,
      nextCursor: cursor,
    );
  }
}
