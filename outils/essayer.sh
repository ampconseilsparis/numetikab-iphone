#!/bin/sh
# Rejoue les gestes du client dans un iPhone simulé, sans écran. N'écrit que ce qui a échoué.
set -eu
. outils/iphone.sh
ouvrir_iphone iPhone-17 large
cd Paquets/Ecrans
if xcodebuild test -scheme Ecrans -destination "id=$iphone" -derivedDataPath build \
  CODE_SIGNING_ALLOWED=NO COMPILER_INDEX_STORE_ENABLE=NO SWIFT_SUPPRESS_WARNINGS=NO > essais.txt 2>&1; then
  grep -E "Test run with|Executed [1-9]" essais.txt | tail -2
else
  grep -E "error:|✘|Fatal error|Test run with" essais.txt | cut -c1-900 | head -80
  exit 1
fi
