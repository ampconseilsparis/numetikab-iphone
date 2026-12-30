# Un iPhone simulé, prêt à montrer l'application. Se charge par « . outils/iphone.sh ».
# ouvrir_iphone TYPE TAILLE_DU_TEXTE : l'allume et met son numéro dans $iphone.
ouvrir_iphone() {
  iphone=$(python3 outils/iphone.py "$1")
  xcrun simctl ui "$iphone" content_size "$2"
  # Un clavier neuf cache ses touches sous une leçon.
  xcrun simctl spawn "$iphone" defaults write com.apple.keyboard.preferences DidShowContinuousPathIntroduction -bool true
  xcrun simctl status_bar "$iphone" override --time 14:02 --operatorName "" --batteryState charged --batteryLevel 100 --cellularBars 4 --wifiBars 3
}

# en_jpeg DOSSIER : les photos d'un essai sont en PNG, bien trop lourdes à garder.
en_jpeg() {
  for f in "$1"/*.png; do
    [ -f "$f" ] || continue
    sips -s format jpeg -s formatOptions 88 "$f" --out "${f%.png}.jpg" > /dev/null
    rm "$f"
  done
}
