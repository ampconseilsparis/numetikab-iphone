#!/bin/sh
# Joue un essai dans un iPhone simulé, et le filme. Sans rien préciser : le parcours d'un client.
# Usage : filmer.sh PRODUITS DOSSIER [ESSAI]
set -eu
produits=$1 dossier=$2 lequel=${3:-Parcours/testDuPremierEcranAuxQuittances}
. outils/iphone.sh
ouvrir_iphone iPhone-17 large
mkdir -p "$dossier"

ouverte() { xcrun simctl spawn "$iphone" launchctl list | grep -q 'UIKitApplication:fr.numetikab.client\['; }

xcodebuild test-without-building -xctestrun "$(ls "$produits"/*.xctestrun)" -destination "id=$iphone" "-only-testing:Parcours/$lequel" > "$dossier/journal.txt" 2>&1 &
essai=$!
# Le film commence quand l'application s'ouvre, et finit quand elle se ferme.
until ouverte || ! kill -0 "$essai" 2> /dev/null; do sleep 0.2; done
xcrun simctl io "$iphone" recordVideo --codec=h264 --force "$dossier/film.mp4" 2> /dev/null &
film=$!
while ouverte; do sleep 0.3; done
kill -INT "$film" 2> /dev/null || true
wait "$film" || true

resultat=0
wait "$essai" || resultat=$?
grep -E "error:|Test Case|TEST " "$dossier/journal.txt" | cut -c1-6000 || true
if [ "$resultat" -ne 0 ]; then
  python3 outils/fermetures.py "$dossier" "$produits/Debug-iphonesimulator/NumetiKab.app"
  # Ce que l'iPhone a noté de la fin de l'application, même quand le Mac n'en garde pas de rapport.
  xcrun simctl spawn "$iphone" log show --last 10m --style compact \
    --predicate 'eventMessage CONTAINS "fr.numetikab.client" AND (eventMessage CONTAINS[c] "exited" OR eventMessage CONTAINS[c] "terminat")' | tail -15 | cut -c1-700
fi
exit "$resultat"
