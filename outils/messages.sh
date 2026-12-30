#!/bin/sh
# Envoie de vrais messages à un iPhone simulé, et regarde ce que l'application en fait.
# Usage : messages.sh PRODUITS DOSSIER
set -eu
produits=$1 dossier=$2
. outils/iphone.sh
ouvrir_iphone iPhone-17 large
mkdir -p "$dossier"
boite=$(cd "$dossier" && pwd)
rm -f "$boite/demande"

TEST_RUNNER_BOITE=$boite xcodebuild test-without-building -xctestrun "$(ls "$produits"/*.xctestrun)" -destination "id=$iphone" \
  -only-testing:Parcours/Messages > "$dossier/journal.txt" 2>&1 &
essai=$!
# L'essai écrit le nom d'un message. On l'envoie, puis on efface le nom : il sait que c'est fait.
while kill -0 "$essai" 2> /dev/null; do
  if [ -f "$boite/demande" ]; then
    nom=$(cat "$boite/demande")
    python3 -c 'import json, sys; json.dump(json.load(open("Exemples/contrat-v1/avis.json", encoding="utf-8"))[sys.argv[1]], open(sys.argv[2], "w"))' "$nom" "$boite/envoi.json"
    # Un Mac chargé la laisse parfois sans réponse : au bout de vingt secondes, on recommence.
    perl -e 'alarm shift; exec @ARGV' 20 xcrun simctl push "$iphone" fr.numetikab.client "$boite/envoi.json" && rm "$boite/demande"
  fi
  sleep 0.2
done
resultat=0
wait "$essai" || resultat=$?
rm -f "$boite/envoi.json" "$boite/demande"
en_jpeg "$dossier"
grep -E "error:|Test Case|TEST " "$dossier/journal.txt" | cut -c1-6000 || true
if [ "$resultat" -ne 0 ]; then
  python3 outils/fermetures.py "$dossier" "$produits/Debug-iphonesimulator/NumetiKab.app"
  # Ce que l'iPhone a répondu à l'application au sujet de ses messages.
  xcrun simctl spawn "$iphone" log show --last 8m --style compact \
    --predicate 'subsystem == "com.apple.UserNotifications" AND eventMessage CONTAINS "numetikab"' | tail -40 | cut -c1-400
fi
exit "$resultat"
