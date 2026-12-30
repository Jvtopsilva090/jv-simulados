String lessonQuery(String subject, String topic, String statement) {
  final text = '$topic $statement'.toLowerCase();
  const concepts = {
    'não funcional': 'requisitos funcionais x não funcionais',
    'confiabilidade': 'confiabilidade requisitos não funcionais',
    'tcp': 'TCP',
    'udp': 'UDP',
    'dns': 'DNS',
    'sql': 'SQL',
    'scrum': 'Scrum',
    'uml': 'UML',
    'solid': 'SOLID',
    'deadlock': 'deadlock',
    'normaliza': 'normalização de bancos de dados',
    'versionamento': 'versionamento de software',
    'testes unit': 'testes unitários',
    'subnet': 'sub-redes',
    'pontua': 'pontuação português',
  };
  final hits = concepts.entries
      .where((e) => text.contains(e.key))
      .take(2)
      .map((e) => e.value)
      .join(' ');
  final fallback =
      topic.trim().isNotEmpty &&
          topic.toLowerCase().trim() != subject.toLowerCase().trim()
      ? topic.trim().split(RegExp(r'[:;>]')).first
      : statement
            .split(RegExp(r'[^a-zA-ZÀ-ÿ]+'))
            .where((w) => w.length > 4)
            .take(5)
            .join(' ');
  final base = hits.isNotEmpty ? hits : fallback;
  return '$base explicação questões concursos';
}

String studyExplanation(
  List<String> options,
  int answer,
  int? selected,
  String statement,
  String source,
) {
  final status = selected == null
      ? 'Em branco.'
      : selected == answer
      ? 'Você acertou.'
      : 'Sua resposta: ${String.fromCharCode(65 + selected)} — ${options[selected]}.';
  final key =
      'Gabarito informado: ${String.fromCharCode(65 + answer)} — ${options[answer]}.';
  final text = '$statement ${options.join(' ')}'.toLowerCase();
  final correct = options[answer].toLowerCase();
  final lesson =
      text.contains('confiabilidade') &&
      text.contains('não funcional') &&
      (correct.contains('não funcional') || correct.contains('qualidade'));
  if (source.trim().isNotEmpty) {
    return '$status $key Comentário da fonte: $source';
  }
  if (lesson) {
    return '$status $key Explicação didática local: confiabilidade é um atributo de qualidade. Identifique se o enunciado descreve uma ação ou uma qualidade do serviço. Funcionalidades descrevem ações do sistema.';
  }
  return '$status $key Justificativa detalhada indisponível para este enunciado.';
}
