#!/bin/sh
# Pendant une animation, SwiftUI dessine parfois une liste hors du fil principal. Swift y pose une vérification qui ferme l'application :
# nos paquets s'en passent (SE-0423). Ici, on s'assure qu'elle n'est revenue nulle part. sans_verification.sh APPLICATION
set -eu
trouve=0
for f in "$1/NumetiKab" "$1/NumetiKab.debug.dylib" "$1/PlugIns"/*.appex/*; do
  [ -f "$f" ] && file "$f" | grep -q Mach-O || continue
  n=$(nm -u "$f" 2>/dev/null | grep -c 'swift_task_isCurrentExecutor\|swift_task_reportUnexpectedExecutor' || true)
  echo "$(basename "$f") : $n"
  trouve=$((trouve + n))
done
[ "$trouve" -eq 0 ]
