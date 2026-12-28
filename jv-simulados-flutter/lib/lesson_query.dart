String lessonQuery(String subject, String topic, String statement) {
  final text = '$topic $statement'.toLowerCase();
  const concepts = {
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
