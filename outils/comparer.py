"""Un écran qui a bougé sans qu'on l'ait voulu arrête le contrôle.
Usage, sur un Mac : comparer.py PHOTOS REFERENCE [LISTE]
LISTE reçoit le nom des écrans qui ont bougé : iOS pose parfois un message par-dessus, ils se photographient une seconde fois.
REFERENCE/autre : le même écran quand iOS écrit la date d'une autre façon, « 18 janv. 2027 » ou « 18/01/2027 ». Les deux vont.
On compare la couleur moyenne de petits carrés : la façon de réduire ou de compresser une photo n'y change rien."""
import os
import struct
import subprocess
import sys
import tempfile
from concurrent.futures import ProcessPoolExecutor

LARGEUR = 134  # carrés sur la largeur : trois points de l'iPhone par carré
ECART = 20  # sur 255 : la compression seule reste en dessous
CARRES = 2  # un chiffre changé dans une pastille en touche au moins deux


def carres(image):
    """La couleur moyenne de chaque petit carré, du bas vers le haut de l'image."""
    with tempfile.TemporaryDirectory() as dossier:
        sortie = os.path.join(dossier, "image.bmp")
        subprocess.run(["sips", "-s", "format", "bmp", image, "--out", sortie], check=True, stdout=subprocess.DEVNULL)
        with open(sortie, "rb") as fichier:
            octets = fichier.read()
    debut, largeur, hauteur = struct.unpack_from("<I4xii", octets, 10)
    par_point = struct.unpack_from("<H", octets, 28)[0] // 8
    ligne = (largeur * par_point + 3) // 4 * 4
    cote = largeur // LARGEUR
    moyennes = []
    for haut in range(0, abs(hauteur) - cote + 1, cote):
        rangees = [octets[debut + n * ligne : debut + n * ligne + largeur * par_point] for n in range(haut, haut + cote)]
        somme = [sum(colonne) for colonne in zip(*rangees)]
        for couleur in range(3):
            canal = somme[couleur::par_point]
            moyennes.append([sum(canal[k : k + cote]) / cote**2 for k in range(0, LARGEUR * cote, cote)])
    return moyennes


def bouges(avant, apres):
    """Combien de carrés ont changé de couleur."""
    if len(avant) != len(apres):
        return len(avant) * LARGEUR
    return sum(
        any(abs(a - b) > ECART for a, b in zip(points, autres))
        for n in range(0, len(avant), 3)
        for points, autres in zip(zip(*avant[n : n + 3]), zip(*apres[n : n + 3]))
    )


def compter(images):
    """Depuis celle de ses références qui lui ressemble le plus."""
    photo, *references = map(carres, images)
    return min(bouges(reference, photo) for reference in references)


def main():
    photos, reference = sys.argv[1:3]
    connus = {n for n in os.listdir(reference) if n.endswith(".jpg")}
    vus = {n for n in os.listdir(photos) if n.endswith(".jpg")}
    problemes = [n[:-4] + " : pas de référence" for n in sorted(vus - connus)] + [n[:-4] + " : pas photographié" for n in sorted(connus - vus)]
    communs = sorted(vus & connus)
    dossiers = (photos, reference, os.path.join(reference, "autre"))
    images = [[i for i in (os.path.join(dossier, nom) for dossier in dossiers) if os.path.exists(i)] for nom in communs]
    with ProcessPoolExecutor() as plusieurs:
        nombres = list(plusieurs.map(compter, images))
    bouge = [nom[:-4] for nom, nombre in zip(communs, nombres) if nombre >= CARRES]
    problemes += [f"{nom[:-4]} : {nombre} petits carrés ont changé" for nom, nombre in zip(communs, nombres) if nombre >= CARRES]
    print("\n".join(problemes) or f"{len(vus)} écrans, rien n'a bougé")
    if len(sys.argv) > 3:
        with open(sys.argv[3], "w", encoding="utf-8") as liste:
            print(*bouge, file=liste)
    return bool(problemes)


if __name__ == "__main__":
    sys.exit(main())
