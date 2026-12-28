import 'package:flutter_test/flutter_test.dart';
import 'package:jv_simulados_flutter/essay_tutor.dart';
void main(){
  test('valida formatos e níveis sem misturar disciplinas',(){
    for(final level in [1,2,3,4,5]){
      final s=TutorSpec('Banco de Dados','SQL','','caso','discursiva',1,level);
      final q={'subject':'Banco de Dados','topic':'SQL','style':'caso','format':'discursiva','level':level,
        'statement':'Descreva transações em operações bancárias.','options':[],'answerIndex':-1,
        'criteria':[{'name':'Conceitos','points':100}]};
      expect(validateTutorItems(s,{'items':[q]}),hasLength(1));
      expect(()=>validateTutorItems(s,{'items':[{...q,'subject':'Redes'}]}),throwsFormatException);
    }
  });
  test('correção exige resposta e pontuação dentro dos limites',(){
    final criteria=[{'name':'Conceitos','points':100}];
    expect(()=>correctionPrompt('Caso','',criteria,''),throwsFormatException);
    expect(()=>validateTutorFeedback(criteria,{'scores':[{'name':'Conceitos','points':101}]}),throwsFormatException);
  });
}
