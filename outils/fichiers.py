"""Pose des fichiers dans « Sur mon iPhone », là où l'application Fichiers les montre : python3 outils/fichiers.py IPHONE FICHIER..."""
import pathlib
import plistlib
import shutil
import sys

iphone, fichiers = sys.argv[1], sys.argv[2:]
ensembles = pathlib.Path.home() / "Library/Developer/CoreSimulator/Devices" / iphone / "data/Containers/Shared/AppGroup"
for fiche in ensembles.glob("*/.com.apple.mobile_container_manager.metadata.plist"):
    if plistlib.loads(fiche.read_bytes()).get("MCMMetadataIdentifier") == "group.com.apple.FileProvider.LocalStorage":
        ici = fiche.parent / "File Provider Storage"
        ici.mkdir(exist_ok=True)
        for f in fichiers:
            shutil.copy(f, ici)
        break
else:
    sys.exit("L'application Fichiers n'a pas de place dans cet iPhone.")
