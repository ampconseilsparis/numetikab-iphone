#!/bin/sh
# Fabrique l'application pour un vrai iPhone, sans signature : celui qui l'installe la signe avec son certificat. ipa.sh DOSSIER
set -eu
mkdir -p "$1"
xcodebuild build -quiet -project NumetiKab.xcodeproj -scheme NumetiKab -configuration Release \
  -destination 'generic/platform=iOS' -derivedDataPath vrai CURRENT_PROJECT_VERSION="${GITHUB_RUN_NUMBER:-1}" \
  CODE_SIGNING_ALLOWED=NO COMPILER_INDEX_STORE_ENABLE=NO SWIFT_SUPPRESS_WARNINGS=NO
app=vrai/Build/Products/Release-iphoneos/NumetiKab.app
sh outils/sans_verification.sh "$app" vrai

# Tout ce qu'il faut est dedans : la fenêtre « Partager », la société inventée, et du code pour un vrai iPhone.
test -d "$app"/PlugIns/*.appex
test -f "$app/Exemples/scenario/scenario.json"
xcrun vtool -show-build "$app/NumetiKab" | grep -E "platform|minos"
xcrun vtool -show-build "$app/NumetiKab" | grep -q "platform IOS$"
plutil -extract CFBundleIdentifier raw "$app/Info.plist"
echo "version $(plutil -extract CFBundleShortVersionString raw "$app/Info.plist") ($(plutil -extract CFBundleVersion raw "$app/Info.plist"))"

rm -rf Payload && mkdir Payload && cp -R "$app" Payload/
zip -qry "$1/NumetiKab.ipa" Payload && rm -rf Payload
ls -lh "$1/NumetiKab.ipa"
