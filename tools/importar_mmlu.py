"""Build optional, unverified Portuguese MMLU packs from a pinned dataset."""
import hashlib
import json
import re
import time
import urllib.parse
import urllib.request
from pathlib import Path

REVISION = "4e493c96cfb4d25a7592c3c198c339a117bc94cc"
SOURCE = "https://huggingface.co/datasets/marlosb/mmlu-pt"
SUBJECTS = {
    "computer_security": ("Segurança da Informação", "Segurança da computação"),
    "college_computer_science": ("Fundamentos de Computação", "Ciência da computação"),
    "high_school_computer_science": ("Fundamentos de Computação", "Ciência da computação básica"),
    "machine_learning": ("Inteligência Artificial e sistemas agentivos", "Aprendizado de máquina"),
    "formal_logic": ("Matemática e Raciocínio Lógico", "Lógica formal"),
    "logical_fallacies": ("Matemática e Raciocínio Lógico", "Falácias lógicas"),
    "college_mathematics": ("Matemática e Raciocínio Lógico", "Matemática superior"),
    "high_school_mathematics": ("Matemática e Raciocínio Lógico", "Matemática"),
    "high_school_statistics": ("Matemática e Raciocínio Lógico", "Estatística"),
    "professional_accounting": ("Contabilidade", "Contabilidade"),
}

def read(url):
    for attempt in range(4):
        try:
            with urllib.request.urlopen(url, timeout=45) as response:
                return json.load(response)
        except OSError:
            if attempt == 3:
                raise
            time.sleep(2 ** attempt)

def convert(row, config, index):
    subject, topic = SUBJECTS[config]
    question, choices, answer = row.get("question"), row.get("choices"), row.get("answer")
    if isinstance(question,str) and re.search(r"CONDICAO_FALTANDO", question, re.I):
        return None
    if (not isinstance(question, str) or not question.strip() or
        not isinstance(choices, list) or len(choices) != 4 or
        any(not isinstance(c, str) or not c.strip() for c in choices) or
        len(set(c.strip().casefold() for c in choices)) != 4 or type(answer) is not int or not 0 <= answer < 4):
        return None
    return dict(subject=subject, topic=topic, statement=question.strip(),
                options=[c.strip() for c in choices], answerIndex=answer,
                source=f"MMLU · Hendrycks et al. · tradução automática marlosb · MIT · {SOURCE}/tree/{REVISION}",
                sourceRef=f"mmlu-pt:{config}:test:{index}",
                explanation="Resposta do MMLU traduzido automaticamente. Confira o original e a tradução antes de aprovar.")

def main():
    metadata = read("https://huggingface.co/api/datasets/marlosb/mmlu-pt")
    if metadata["sha"] != REVISION:
        raise RuntimeError("A revisão da fonte mudou; confira antes de atualizar o pacote.")
    questions = []
    for config in SUBJECTS:
        offset = 0
        while True:
            query = urllib.parse.urlencode(dict(dataset="marlosb/mmlu-pt", config=config,
                                                split="test", offset=offset, length=100))
            page = read("https://datasets-server.huggingface.co/rows?" + query)
            rows = page["rows"]
            for item in rows:
                question = convert(item["row"], config, item["row_idx"])
                if question:
                    questions.append(question)
            offset += len(rows)
            if not rows or offset >= page["num_rows_total"]:
                break
    license_text = (f"MMLU, Hendrycks et al. (2021), tradução automática marlosb, MIT. "
                    f"{SOURCE}/tree/{REVISION}. Seleção e classificação local; revisão necessária.")
    for number, start in enumerate(range(0, len(questions), 800), 1):
        data = json.dumps(dict(license=license_text, questions=questions[start:start+800]),
                          ensure_ascii=False, indent=2) + "\n"
        for path in [f"jv-simulados/src/main/resources/mmlu-{number}.json",
                     f"jv-simulados-flutter/assets/mmlu-{number}.json"]:
            Path(path).write_text(data, encoding="utf-8")
        print(number, len(questions[start:start+800]), hashlib.sha256(data.encode()).hexdigest())

if __name__ == "__main__":
    main()
