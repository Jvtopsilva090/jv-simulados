/// Explicit subject groups used by the study plan and Quest catalog.
const studySubjects = [
  'Português',
  'Engenharia de Software',
  'Matemática e Raciocínio Lógico',
  'Banco de Dados',
  'Legislação Institucional',
  'Segurança da Informação',
  'Desenvolvimento de Sistemas',
  'Inteligência Artificial e sistemas agentivos',
  'Redes e Sistemas Operacionais',
  'Governança de TI ou Legislação de TI',
];

String normalizeSubject(String value) => value
    .toLowerCase()
    .replaceAll(RegExp(r'[áàâãä]'), 'a')
    .replaceAll(RegExp(r'[éèêë]'), 'e')
    .replaceAll(RegExp(r'[íìîï]'), 'i')
    .replaceAll(RegExp(r'[óòôõö]'), 'o')
    .replaceAll(RegExp(r'[úùûü]'), 'u')
    .replaceAll('ç', 'c')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

List<String> questSubjectsFor(String selected) {
  switch (normalizeSubject(selected)) {
    case 'redes e sistemas operacionais':
      return ['Redes de Computadores', 'Sistemas Operacionais'];
    case 'redes':
    case 'redes de computadores':
      return ['Redes de Computadores'];
    case 'matematica e raciocinio logico':
      return ['Matemática', 'Raciocínio Lógico'];
    case 'portugues':
    case 'lingua portuguesa':
      return ['Língua Portuguesa'];
    case 'desenvolvimento de sistemas':
    case 'engenharia de software':
      return ['Desenvolvimento de Software'];
    case 'inteligencia artificial e sistemas agentivos':
      return ['Inteligência Artificial'];
    case 'governanca de ti ou legislacao de ti':
      return ['Governança de TI', 'Legislação de TI'];
    default:
      return [selected];
  }
}

bool matchesLocalSubject(String selected, String actual, String topic) {
  final name = normalizeSubject(selected), found = normalizeSubject(actual);
  if (name == 'todas' || name == found) return true;
  final allowed = questSubjectsFor(selected).map(normalizeSubject).toSet();
  if (allowed.contains(found)) return true;
  if (found == 'redes e sistemas operacionais') {
    final detail = normalizeSubject(topic);
    if (name == 'redes' || name == 'redes de computadores') {
      return detail.contains('redes');
    }
    if (name == 'sistemas operacionais') {
      return detail.contains('sistemas operacionais');
    }
  }
  return false;
}
