"""Allume un iPhone simulé et écrit son numéro : python3 outils/iphone.py iPhone-17

S'il est déjà allumé, il est repris. IOS=ancien prend le plus vieil iOS que l'application accepte ; sans lui, le plus récent.
"""
import json
import os
import pathlib
import plistlib
import subprocess
import sys


def simctl(*mots):
    return subprocess.run(["xcrun", "simctl", *mots], check=True, text=True, stdout=subprocess.PIPE).stdout.strip()


def liste(*mots):
    return json.loads(simctl("list", *mots, "-j"))


def version(systeme):
    return [int(n) for n in systeme["version"].split(".")]


def en_francais(iphone):
    """Se règle avant de l'allumer : le français, et l'heure sur vingt-quatre heures."""
    fichier = pathlib.Path.home() / "Library/Developer/CoreSimulator/Devices" / iphone / "data/Library/Preferences/.GlobalPreferences.plist"
    fichier.parent.mkdir(parents=True, exist_ok=True)
    reglages = plistlib.loads(fichier.read_bytes()) if fichier.exists() else {}
    reglages.update({"AppleLocale": "fr_FR", "AppleLanguages": ["fr-FR"], "AppleICUForce24HourTime": True})
    fichier.write_bytes(plistlib.dumps(reglages, fmt=plistlib.FMT_BINARY))


def allumer(nom):
    genre = "com.apple.CoreSimulator.SimDeviceType." + nom
    allumes = [a for groupe in liste("devices", "booted")["devices"].values() for a in groupe]
    for a in allumes:
        if a["deviceTypeIdentifier"] == genre:
            return a["udid"]
    for a in allumes:
        simctl("shutdown", a["udid"])
    # Un iOS ne va pas avec tous les iPhone : certains ne sont là que pour le pliant.
    systemes = [s for s in liste("runtimes")["runtimes"]
                if s["isAvailable"] and ".iOS-" in s["identifier"] and version(s)[0] >= 26 and any(d["identifier"] == genre for d in s["supportedDeviceTypes"])]
    if not systemes:
        sys.exit(f"Aucun iOS de ce Mac ne va avec {nom}.")
    systeme = (min if os.environ.get("IOS") == "ancien" else max)(systemes, key=version)
    prets = [a["udid"] for a in liste("devices", "available")["devices"].get(systeme["identifier"], []) if a["deviceTypeIdentifier"] == genre]
    iphone = prets[0] if prets else simctl("create", nom, genre, systeme["identifier"])
    en_francais(iphone)
    simctl("bootstatus", iphone, "-b")
    print(f"{nom}, iOS {systeme['version']}", file=sys.stderr)
    return iphone


if __name__ == "__main__":
    print(allumer(sys.argv[1]))
