"""Toutes les phrases sont dans Textes.swift et Paroles.swift, et elles s'écrivent comme on parle.

    python outils/phrases.py
"""
import pathlib
import re
import sys

RACINE = pathlib.Path(__file__).resolve().parent.parent
PHRASES = {'Textes.swift', 'Textes+Gestion.swift', 'Textes+Accueil.swift', 'Textes+Pochettes.swift', 'Paroles.swift', 'Paroles+Gestion.swift', 'Raccourcis.swift'}
INTERDITS = {'→': 'une flèche', '·': 'un point médian', '—': 'un tiret long', '…,': 'des points de suspension suivis d’une virgule'}
EMOJI = re.compile('[\U0001F000-\U0001FAFF\u2600-\u27BF]')
CHAINE = re.compile(r'"((?:[^"\\]|\\.)*)"')
# Une phrase : deux mots séparés par une espace, avec une lettre accentuée, une apostrophe ou une majuscule au début.
PHRASE = re.compile(r'^[A-ZÀ-Ý][a-zà-ÿ’]+ [a-zà-ÿ’]|[a-zà-ÿ][’\'][a-zà-ÿ]|[éèêàùçôîû]')


def chaines(texte):
    for n, ligne in enumerate(texte.splitlines(), 1):
        if ligne.lstrip().startswith('//'):
            continue
        for m in CHAINE.finditer(re.sub(r'\s//.*$', '', ligne)):
            yield n, re.sub(r'\\\((?:[^()]|\([^()]*\))*\)', 'X', m.group(1))


def main():
    fautes = []
    for f in sorted(RACINE.rglob('*.swift')):
        ou = f.relative_to(RACINE).as_posix()
        if '/Tests/' in ou or '/.build/' in ou:
            continue
        for n, s in chaines(f.read_text(encoding='utf-8')):
            for signe, nom in INTERDITS.items():
                if signe in s:
                    fautes.append(f'{ou}:{n} : {nom} dans « {s} »')
            if EMOJI.search(s):
                fautes.append(f'{ou}:{n} : un emoji dans « {s} »')
            if f.name in PHRASES:
                if re.search(r"[a-zA-ZÀ-ÿ]'[a-zA-ZÀ-ÿ]", s):
                    fautes.append(f'{ou}:{n} : une apostrophe droite dans « {s} »')
            elif PHRASE.search(s) and '/Noyau/' not in ou:
                fautes.append(f'{ou}:{n} : cette phrase va dans Textes.swift : « {s} »')
    print('\n'.join(fautes) or 'Phrases : tout est à sa place.')
    sys.exit(bool(fautes))


if __name__ == '__main__':
    main()
