"""Pourquoi l'application s'est fermée toute seule : python3 outils/fermetures.py DOSSIER APPLICATION

Le Mac garde un rapport de chaque fermeture. Ceux de NumetiKab vont dans DOSSIER, et l'essentiel s'écrit ici :
l'erreur, puis ce que faisait le fil fautif. APPLICATION sert à retrouver les lignes de notre code.
Si c'est un autre programme du Mac qui est tombé, l'iPhone simulé avec lui, son nom s'écrit aussi.
"""
import json
import pathlib
import shutil
import subprocess
import sys

RAPPORTS = pathlib.Path.home() / "Library/Logs/DiagnosticReports"
DU_MAC = pathlib.Path("/Library/Logs/DiagnosticReports")


def lancer(*mots, entree=None):
    return subprocess.run(["xcrun", *mots], input=entree, text=True, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL).stdout.splitlines()


def en_clair(noms):
    lignes = lancer("swift-demangle", "--simplified", "--compact", entree="\n".join(noms) + "\n")
    return lignes if len(lignes) == len(noms) else noms


def raconter(rapport, application):
    corps = json.loads(rapport.read_text(errors="replace").partition("\n")[2])
    erreur, fin = corps.get("exception", {}), corps.get("termination", {})
    mots = [erreur.get("type"), erreur.get("signal"), erreur.get("subtype"), fin.get("indicator"), *fin.get("reasons", [])]
    yield f"{rapport.name} : " + ", ".join(m for m in mots if m)
    for qui, dits in corps.get("asi", {}).items():
        yield f"  {qui} : " + " | ".join(dits)
    images, fil = corps["usedImages"], corps["threads"][corps.get("faultingThread", 0)]
    yield f"  Fil : {fil.get('queue') or fil.get('name') or 'sans nom'}"
    appels = fil["frames"][:60]
    for appel, nom in zip(appels, en_clair([a.get("symbol", "?") for a in appels])):
        image, ou = images[appel["imageIndex"]], ""
        chez_nous = next(iter(application.rglob(image["name"])), None) if image.get("name", "").startswith("NumetiKab") else None
        if chez_nous:
            adresse = hex(image["base"] + appel["imageOffset"])
            ou = " ".join(lancer("atos", "-arch", image["arch"], "-o", str(chez_nous), "-l", hex(image["base"]), adresse))
        yield f"    {image.get('name', '?')}  {ou or nom}"


if __name__ == "__main__":
    dossier, application = pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2])
    rapports = sorted(RAPPORTS.glob("NumetiKab*.ips"))
    for rapport in rapports:
        dossier.mkdir(parents=True, exist_ok=True)
        shutil.copy(rapport, dossier)
        try:
            print("\n".join(raconter(rapport, application)), flush=True)
        except (KeyError, IndexError, ValueError) as e:
            print(f"{rapport.name} : illisible, {e!r}")
    print(f"{len(rapports)} fermeture(s)")
    autres = sorted(r.name for ou in (RAPPORTS, DU_MAC) if ou.is_dir() for r in ou.glob("*.ips") if r not in rapports)
    if autres:
        print("Et d'autres programmes du Mac : " + ", ".join(autres))
