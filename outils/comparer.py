"""Un écran qui a bougé sans qu'on l'ait voulu arrête le contrôle.
Usage, sur un Mac : comparer.py PHOTOS REFERENCE [LISTE]
LISTE reçoit le nom des écrans qui ont bougé : iOS pose parfois un message par-dessus, ils se photographient une seconde fois.
Chaque photo est ramenée à la largeur de sa référence, puis comparée point par point."""
import os
import struct
import subprocess
import sys
import tempfile

LARGEUR = 402
ECART = 48  # sur 255 : en dessous, c'est la compression de l'image
POINTS = 60  # un mot changé en touche déjà une centaine


def points(image, dossier):
    """Les couleurs d'une image, ramenée à la bonne largeur."""
    sortie = os.path.join(dossier, "image.bmp")
    subprocess.run(["sips", "--resampleWidth", str(LARGEUR), "-s", "format", "bmp", image, "--out", sortie], check=True, stdout=subprocess.DEVNULL)
    with open(sortie, "rb") as fichier:
        octets = fichier.read()
    debut, largeur, hauteur = struct.unpack_from("<I4xii", octets, 10)
    par_point = struct.unpack_from("<H", octets, 28)[0] // 8
    ligne = (largeur * par_point + 3) // 4 * 4
    rangees = [octets[debut + n * ligne : debut + n * ligne + largeur * par_point] for n in range(abs(hauteur))]
    return largeur, abs(hauteur), par_point, b"".join(rangees)


def bouges(avant, apres):
    """Combien de points ont changé de couleur."""
    if avant[:3] != apres[:3]:
        return avant[0] * avant[1]
    pas = avant[2]
    return len({n // pas for n, (a, b) in enumerate(zip(avant[3], apres[3])) if abs(a - b) > ECART})


def main():
    photos, reference = sys.argv[1:3]
    bouge = []
    connus = {n for n in os.listdir(reference) if n.endswith(".jpg")}
    vus = {n for n in os.listdir(photos) if n.endswith(".jpg")}
    problemes = [n[:-4] + " : pas de référence" for n in sorted(vus - connus)] + [n[:-4] + " : pas photographié" for n in sorted(connus - vus)]
    with tempfile.TemporaryDirectory() as dossier:
        for nom in sorted(vus & connus):
            nombre = bouges(points(os.path.join(reference, nom), dossier), points(os.path.join(photos, nom), dossier))
            if nombre > POINTS:
                problemes.append(f"{nom[:-4]} : {nombre} points ont bougé")
                bouge.append(nom[:-4])
    print("\n".join(problemes) or f"{len(vus)} écrans, rien n'a bougé")
    if len(sys.argv) > 3:
        with open(sys.argv[3], "w", encoding="utf-8") as liste:
            print(*bouge, file=liste)
    return bool(problemes)


sys.exit(main())
