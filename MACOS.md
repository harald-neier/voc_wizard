# Voc Wizard unter macOS

Flutter 3.50.1, Xcode, CocoaPods und PowerShell 7 vorausgesetzt.

```bash
pwsh -File ./build_apps.ps1 -BuildMacOS
```

Die beiden ZIP-Dateien enthalten jeweils ein macOS-App-Bundle. Mit Finder entpacken und getrennt starten. Die Architektur entspricht dem Build-Runner; mit `file "Voc Wizard.app/Contents/MacOS/Voc Wizard"` prüfen. Die Test-Builds sind nicht Developer-ID-signiert oder notarisiert. Gatekeeper und Keychain können daher die Ausführung bzw. sichere Speicherung einschränken. Keine globalen Sicherheitsmechanismen deaktivieren. Bei Problemen lokal aus dem vertrauenswürdigen Quellcode bauen und mit Xcode prüfen.

Die Sandbox bleibt aktiv. Netzwerkzugriff (Client und Server), ausgewählte Dateien (Lesen/Schreiben), Kamera und Keychain werden konfiguriert. Bei Nachfrage lokalen Netzwerkzugriff erlauben. Die Kamera ist optional; der Kopplungscode kann manuell eingegeben werden.

## Funktionstests

- Beide Apps starten, getrennte Datenbanken und Keychain-Einträge prüfen.
- CSV und Sicherungen importieren/exportieren, auch nach Neustart.
- Deutsch und Englisch vorlesen, Lernmodi und Fortschritte prüfen.
- Registrierung, QR-Code und manuelle Kopplung mit Android testen.
- Automatische Synchronisierung und Neustart prüfen.

GitHub Actions: Build macOS, manuell starten. Beide ZIP-Dateien stehen als Artefakte bereit. Kein automatischer Release-Upload.
