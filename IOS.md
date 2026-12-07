# Voc Wizard unter IOS

IOSSimulator:

pwsh -f build_apps.ps1 -BuildIosSimulator
open -a devicehub
    Ein Gerät anlegen und starten
find . -iname "*.app"
    Ausgabe z.B.:
./apps/voc_wizard_child/build/ios/iphoneos/Runner.app
./apps/voc_wizard_child/build/ios/Debug-iphonesimulator/Runner.app
./apps/voc_wizard_child/build/ios/Release-iphoneos/Runner.app
./apps/voc_wizard_child/build/ios/iphonesimulator/Runner.app
./apps/voc_wizard_parent/build/ios/iphoneos/Runner.app
./apps/voc_wizard_parent/build/ios/Debug-iphonesimulator/Runner.app
./apps/voc_wizard_parent/build/ios/Release-iphoneos/Runner.app
./apps/voc_wizard_parent/build/ios/iphonesimulator/Runner.app

Für das installieren der App im simulierten Gerät können folgende Befehle verwendet werden:
- wenn nur ein simuliertes Gerät gestartet wurde:
    xcrun simctl install booted ./apps/voc_wizard_parent/build/ios/iphonesimulator/Runner.app
    booted ist ein Synonym für das gerade laufende Gerät, alternativ kann auch der vergebene Gerätename verwendet werden

- wenn zwei simulierte Geräte gestartet wurden, kann auf jedem dieser Geräte eine App installiert werden:
    xcrun simctl install 'iPhone 15' ./apps/voc_wizard_parent/build/ios/iphonesimulator/Runner.app
    xcrun simctl install 'iPhone 18 Pro' ./apps/voc_wizard_child/build/ios/iphonesimulator/Runner.app
    Die Kommunikation zwischen den beiden Instanzen funktionert. Den Kopplungscode kann man mit Copy&Paste zwischen den
    Geräten übertragen.

