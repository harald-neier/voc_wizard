# Voc Wizard unter Linux (Ubuntu 24.04, x64)

## Abhängigkeiten

```bash
sudo apt install -y clang cmake ninja-build pkg-config libgtk-3-dev libsecret-1-dev libsqlite3-dev libstdc++-12-dev espeak-ng gnome-keyring libsecret-tools dbus-x11 lld-18 xdg-desktop-portal xdg-desktop-portal-gtk
```

Flutter 3.38.9 und PowerShell 7 vorausgesetzt:

```bash
pwsh -File ./build_apps.ps1 -BuildLinux
```

Die tar.gz-Archive enthalten das vollständige Flutter-Bundle einschließlich icon.png (noch keine Desktop-Integration). Mit tar -xzf in separate Verzeichnisse entpacken; ausführbare Dateien und Bibliotheken zusammenlassen. Linux-Dateisystem verwenden.

## WSL und sichere Speicherung

Flutter Secure Storage benötigt einen laufenden Secret-Service mit entsperrtem Keyring in der D-Bus-Sitzung. Kein Klartext-Fallback. Bei Fehlern zunächst `secret-tool` und die Sitzung prüfen. WSL-NAT kann die automatische WLAN-Erkennung und eingehende Verbindungen verhindern. Lokale Tests sind kein Ersatz für Tests auf nativem Linux.

## Sprachausgabe

Linux verwendet eSpeak NG offline. Verfügbare Stimmen: `espeak-ng --voices`. Test: `espeak-ng -v de "Hallo"`. Nicht jede Lernsprache hat zwingend eine Stimme. Linux bietet Speichern statt Teilen von Dateien; Kopplung per manuellem Code.

## Hinweise zur getesteten Umgebung

- Flutter 3.38.9 zeigte unter WSLg eine deutlich bessere
  Reaktionsgeschwindigkeit als Flutter 3.50.1.
- Der Dateiauswahldialog benötigt einen funktionierenden XDG Desktop Portal.
- Für eingehende WLAN-Verbindungen unter WSL empfiehlt sich
  networkingMode=mirrored.
- Bei Portkonflikten auf TCP-Port 42037 kann ein WSL-Neustart helfen.
- Für Verbindungen von WSL zum Windows-Elternserver kann im
  Kopplungscode die IP-Adresse durch 127.0.0.1 ersetzt werden.
  Der Schlüssel bleibt dabei unverändert.
