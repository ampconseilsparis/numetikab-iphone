#!/bin/sh
# Photographie tous les écrans, un par un, dans un iPhone simulé.
# Usage : photographier.sh APPLICATION DOSSIER TYPE_D_IPHONE TAILLE_DU_TEXTE [ÉCRAN...]
set -eu
application=$1 dossier=$2
. outils/iphone.sh
ouvrir_iphone "$3" "$4"
shift 4
mkdir -p "$dossier"
xcrun simctl install "$iphone" "$application"

[ $# -gt 0 ] || set -- $(sed -n '/^public enum Vitrine/,/^ *\/\/\/ La porte/ s/^ *case //p' Paquets/Ecrans/Sources/Ecrans/Vitrine.swift | tr -d ,)
# La toute première ouverture est lente : elle ne compte pas.
xcrun simctl launch "$iphone" fr.numetikab.client -ecran "$1" > /dev/null
sleep 8
xcrun simctl terminate "$iphone" fr.numetikab.client 2> /dev/null || true

for ecran in "$@"; do
  xcrun simctl launch "$iphone" fr.numetikab.client -ecran "$ecran" > /dev/null
  sleep 1.6
  xcrun simctl io "$iphone" screenshot "$dossier/avant.png" 2> /dev/null
  # Deux photos de suite identiques : l'écran est posé.
  for _ in 1 2 3 4 5 6 7 8; do
    sleep 0.35
    xcrun simctl io "$iphone" screenshot "$dossier/$ecran.png" 2> /dev/null
    if cmp -s "$dossier/avant.png" "$dossier/$ecran.png"; then break; fi
    cp "$dossier/$ecran.png" "$dossier/avant.png"
  done
  xcrun simctl terminate "$iphone" fr.numetikab.client 2> /dev/null || echo "arrêté tout seul : $ecran"
done
rm -f "$dossier/avant.png"
for f in "$dossier"/*.png; do
  sips -s format jpeg -s formatOptions 88 "$f" --out "${f%.png}.jpg" > /dev/null
  rm "$f"
done
ls "$dossier" | wc -l
