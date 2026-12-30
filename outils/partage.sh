#!/bin/sh
# Le premier jour : l'adresse, le code, le visage. Puis une photo et un PDF partagés avec NumetiKab, depuis Photos et Fichiers. Dans un iPhone simulé, et filmé.
# Usage : partage.sh PRODUITS DOSSIER
set -eu
produits=$1 dossier=$2
. outils/iphone.sh
ouvrir_iphone iPhone-17 large
mkdir -p "$dossier"
boite=$(cd "$dossier" && pwd)

# Ce que le client a dans son iPhone : la photo d'une facture, et le relevé que sa banque lui a envoyé.
xcrun simctl addmedia "$iphone" Essais/papiers/IMG_0412.jpg
python3 outils/fichiers.py "$iphone" Essais/papiers/Releve_decembre_2026.pdf

xcrun simctl io "$iphone" recordVideo --codec=h264 --force "$dossier/film.mp4" 2> /dev/null &
film=$!
resultat=0
TEST_RUNNER_BOITE=$boite xcodebuild test-without-building -xctestrun "$(ls "$produits"/*.xctestrun)" -destination "id=$iphone" \
  -only-testing:Parcours/Entree -only-testing:Parcours/Partage > "$dossier/journal.txt" 2>&1 || resultat=$?
kill -INT "$film" 2> /dev/null || true
wait "$film" || true
en_jpeg "$dossier"
grep -E "error:|Test Case|TEST " "$dossier/journal.txt" | cut -c1-6000 || true
if [ "$resultat" -ne 0 ]; then
  python3 outils/fermetures.py "$dossier" "$produits/Debug-iphonesimulator/NumetiKab.app"
  xcrun simctl spawn "$iphone" log show --last 8m --style compact --predicate 'process == "Partage" AND messageType IN {"error", "fault"}' | tail -30 | cut -c1-400
fi
exit "$resultat"
