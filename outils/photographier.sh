#!/bin/sh
# Photographie tous les écrans, un par un, dans un iPhone simulé.
# Usage : photographier.sh APPLICATION DOSSIER TYPE_D_IPHONE TAILLE_DU_TEXTE [ÉCRAN...]
set -eu
application=$1 dossier=$2
. outils/iphone.sh
ouvrir_iphone "$3" "$4"
# Le pliant est fermé : seul son petit écran est allumé.
ecran_allume=
[ "$3" = iPhone-Duo ] && ecran_allume=--display=1
shift 4
mkdir -p "$dossier"
xcrun simctl terminate "$iphone" fr.numetikab.client 2> /dev/null || true
xcrun simctl install "$iphone" "$application"
boite=$(xcrun simctl get_app_container "$iphone" fr.numetikab.client data)/tmp
mkdir -p "$boite"

[ $# -gt 0 ] || set -- $(sed -n '/^public enum Vitrine/,/^ *\/\/\/ La porte/ s/^ *case //p' Paquets/Ecrans/Sources/Ecrans/Vitrine.swift | tr -d ,)

# L'application reste ouverte. On lui écrit le nom d'un écran, elle répond quand il est posé (App/SeancePhoto.swift).
ouvrir() {
  rm -f "$boite/voulu" "$boite/montre"
  xcrun simctl launch "$iphone" fr.numetikab.client -seance > /dev/null
  froid=oui
}
demander() {
  printf %s "$1" > "$boite/suivant"
  mv "$boite/suivant" "$boite/voulu"
  for _ in $(seq 1 300); do
    [ "$(cat "$boite/montre" 2> /dev/null)" = "$1" ] && return 0
    sleep 0.2
  done
  return 1
}

photo() {
  dit=$(xcrun simctl io "$iphone" screenshot $ecran_allume "$dossier/$1.png" 2>&1) && return 0
  echo "$dit"
  return 1
}

ouvrir
manques=0
for ecran in "$@"; do
  if ! demander "$ecran"; then
    echo "pas montré : $ecran"
    manques=$((manques + 1))
    xcrun simctl terminate "$iphone" fr.numetikab.client 2> /dev/null || true
    ouvrir
    continue
  fi
  # Juste ouverte sur un Mac chargé, elle répond avant d'avoir fini de se dessiner.
  [ -z "$froid" ] || sleep 4
  froid=
  photo avant
  # Deux photos de suite identiques : plus rien ne bouge.
  for _ in 1 2 3 4 5 6 7 8; do
    sleep 0.3
    photo "$ecran"
    if cmp -s "$dossier/avant.png" "$dossier/$ecran.png"; then break; fi
    cp "$dossier/$ecran.png" "$dossier/avant.png"
  done
done
xcrun simctl terminate "$iphone" fr.numetikab.client 2> /dev/null || true
rm -f "$dossier/avant.png"
en_jpeg "$dossier"
ls "$dossier" | wc -l
[ "$manques" -eq 0 ] || python3 outils/fermetures.py "$dossier" "$application"
[ "$manques" -eq 0 ]
