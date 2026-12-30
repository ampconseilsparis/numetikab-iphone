#!/bin/sh
# Pendant une animation, SwiftUI dessine parfois une liste hors du fil principal. Swift y pose une vérification qui ferme l'application :
# nos paquets s'en passent (SE-0423). Ici, on s'assure qu'elle n'est revenue nulle part. sans_verification.sh APPLICATION FABRICATION
set -eu
verification='swift_task_isCurrentExecutor\|swift_task_reportUnexpectedExecutor'

# Chaque fonction de ce fichier qui la pose.
qui() {
  otool -tV "$1" | awk -v fichier="$(basename "$1")" '
    /^[^ \t0-9].*:$/ { fonction = $0; sub(/:$/, "", fonction) }
    /swift_task_isCurrentExecutor|swift_task_reportUnexpectedExecutor|_checkExpectedExecutor/ { if (!(fonction in dit)) { dit[fonction]; print fichier, fonction } }' \
    | xcrun swift-demangle --simplified | cut -c1-300 | sort -u
}

for f in "$1/NumetiKab" "$1/NumetiKab.debug.dylib" "$1/PlugIns"/*.appex/*; do
  [ -f "$f" ] && file "$f" | grep -q Mach-O || continue
  n=$(nm -u "$f" 2>/dev/null | grep -c "$verification" || true)
  echo "$(basename "$f") : $n"
  [ "$n" -eq 0 ] || qui "$f"
done

liste=$(mktemp)
find "$2/Build/Intermediates.noindex" -name '*.o' > "$liste"
echo "$(wc -l < "$liste" | tr -d ' ') fichiers à nous"
[ -s "$liste" ]
# Swift la garde quand un objet disparaît (« deinit »). Les nôtres vivent aussi longtemps que l'application, et SwiftUI n'y touche pas en dessinant.
restent=$(while read -r o; do
  [ "$(nm -u "$o" 2>/dev/null | grep -c "$verification" || true)" -eq 0 ] || qui "$o"
done < "$liste")
echo "$restent"
if echo "$restent" | grep -vE '\.deinit$| outlined ' | grep -q .; then exit 1; fi
