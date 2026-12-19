import hashlib, json, re, urllib.request
from pathlib import Path

REVISION = '9bdc9e19274f6f8dc80df7e0d58c2108be130f7f'
BASE = 'https://huggingface.co/datasets/maritaca-ai/poscomp'
SUBJECTS = {
 'mathematics':'Matemática e Raciocínio Lógico',
 'analytic_geometry':'Matemática e Raciocínio Lógico', 'mathematical_logic':'Matemática e Raciocínio Lógico',
 'linear_algebra':'Matemática e Raciocínio Lógico', 'discrete_mathematics':'Matemática e Raciocínio Lógico',
 'combinatorics':'Matemática e Raciocínio Lógico', 'calculus':'Matemática e Raciocínio Lógico',
 'probability_statistics':'Matemática e Raciocínio Lógico', 'software_engineering':'Engenharia de Software',
 'database':'Banco de Dados', 'computer_fundamentals':'Fundamentos de Computação',
 'computer_technology':'Tecnologia da Informação', 'computer_networks':'Redes de Computadores',
 'operational_systems':'Sistemas Operacionais', 'data_structures':'Estruturas de Dados',
}
def read(url):
 with urllib.request.urlopen(url, timeout=45) as response: return json.load(response)
def main():
 meta=read('https://huggingface.co/api/datasets/maritaca-ai/poscomp')
 assert meta['sha']==REVISION
 rows=[]
 for offset in (0,100):
  page=read('https://datasets-server.huggingface.co/rows?dataset=maritaca-ai%2Fposcomp&config=default&split=train&offset='+str(offset)+'&length=100')
  rows.extend(item['row'] for item in page['rows'])
 assert len(rows)==140
 questions=[]
 for row in rows:
  if row['has_associated_images'] or row['associated_images'] or row['answer'] not in list('ABCDE') or len(row['alternatives'])!=5: continue
  labels=row['subject']
  if not labels: continue
  subject=SUBJECTS.get(labels[0], 'Fundamentos de Computação')
  options=[re.sub(r'^[A-E][).]\s*','',s.strip()) for s in row['alternatives']]
  if not row['question'].strip() or len(set(options))!=5 or not all(options): continue
  ref=row['id']
  questions.append(dict(subject=subject,topic=labels[0].replace('_',' '),statement=row['question'].strip(),
   options=options,answerIndex='ABCDE'.index(row['answer']),source='POSCOMP · Maritaca AI · CC BY 4.0',
   sourceRef='poscomp:'+ref,source_ref='poscomp:'+ref,board='POSCOMP',year=ref.split('_')[1],
   explanation='Gabarito informado pelo conjunto POSCOMP. Confira a prova original antes de aprovar.'))
 result={'license':'CC BY 4.0 — Maritaca AI, POSCOMP 2022–2023. '+BASE+'/tree/'+REVISION+' — seleção sem imagens, classificação traduzida e alternativas reorganizadas em campos.',
         'questions':questions}
 data=json.dumps(result,ensure_ascii=False,indent=2)+'\n'
 for path in ['jv-simulados/src/main/resources/poscomp.json','jv-simulados-flutter/assets/poscomp.json']:
  Path(path).write_text(data,encoding='utf-8')
 print(len(questions),hashlib.sha256(data.encode()).hexdigest())
if __name__=='__main__': main()
