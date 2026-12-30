# Un iPhone simulé, prêt à montrer l'application. Se charge par « . outils/iphone.sh ».
# ouvrir_iphone TYPE TAILLE_DU_TEXTE : le crée, l'allume, et met son numéro dans $iphone.
# IOS=26.0 choisit la version d'iOS. Sans elle, la plus récente.
ouvrir_iphone() {
  systeme=$(xcrun simctl list runtimes -j | python3 -c '
import json, os, sys
la = [r for r in json.load(sys.stdin)["runtimes"] if r["isAvailable"] and "iOS" in r["identifier"] and r["version"].startswith(os.environ.get("IOS", ""))]
print(max(la, key=lambda r: [int(n) for n in r["version"].split(".")])["identifier"])')
  iphone=$(xcrun simctl create NumetiKab "com.apple.CoreSimulator.SimDeviceType.$1" "$systeme")
  xcrun simctl bootstatus "$iphone" -b > /dev/null
  xcrun simctl ui "$iphone" content_size "$2"
  xcrun simctl status_bar "$iphone" override --time 14:02 --batteryState charged --batteryLevel 100 --cellularBars 4 --wifiBars 3
}
