Voc Wizard 1.6.1 – Sprachverwaltung
DB-Version 8 ergänzt die lokale Sprachenliste. Eltern: Sprachen verwalten, Sprache in Vokabelverwaltung auswählen, CSV pro Sprache importieren/exportieren. Buchnamen bleiben global eindeutig. Englisch bleibt als Standardsprache erhalten; nur leere weitere Sprachen können gelöscht werden. Fotoimport und Lernen bleiben bis zur nächsten Version auf Englisch beschränkt. Lernprofile und Statistik sind noch nicht vollständig sprachgetrennt. Beide Apps aktualisieren, bevor weitere Sprachen synchronisiert werden. Katalog und Sicherung enthalten Buch-Sprachcodes; frei gewählte Sprachbezeichnungen und leere Sprachen sind lokal und noch nicht Teil des Transfers.
CSV: Buch;Unit;Italienisch;Deutsch;Beispielsatz (alternativ Fremdsprache statt Italienisch). Bestehende Englisch-CSV unverändert.
Flutter-Build und Gerätetest erforderlich.

Voc Wizard 1.6.0 – Technische Sprachgrundlage
Beide Apps als Update installieren; vorher Datensicherung empfohlen. DB-Version 7 ergänzt books.language mit Standard en. IDs, Lernfortschritte, Richtungen und Kopplung bleiben unverändert. Deutsch bleibt Ausgangssprache. Katalog-/Sicherungsformat 2 enthält die Sprachzuordnung; alte Dateien (Format 1) werden als Englisch gelesen. CSV bleibt unverändert. Beide Geräte müssen aktualisiert werden. Noch keine nicht-englischen Lernpakete zulässig; Sprachwahl, fremdsprachige Aussprache und flexible Buchidentitäten folgen später. Buchnamen bleiben global eindeutig. Kein Downgrade auf ältere DB-Version ohne Sicherung.
Test: python tools/test_language_migration.py; Flutter-Tests: flutter test. Auf Geräten vor/nach Update Vokabelzahlen, Lernfortschritt, Profile, Offline-Lernen und WLAN-Sync vergleichen; neues Buch und Vokabel anlegen, Buch umbenennen, CSV und Sicherung prüfen.

Voc Wizard 1.5.0 – Nachträgliche WLAN-Synchronisierung
Beide Apps als Update installieren. Datenbankversion 6 ergänzt nur die Tabelle sync_confirmed; vorhandene Fortschritte und Kopplung bleiben erhalten.
Kind-App: Synchronisierung beim Start, bei Rückkehr in den Vordergrund, alle 60 Sekunden im Vordergrund und beim Lernende. Keine garantierte Hintergrundausführung. Fortschritte werden weiterhin als vollständige kumulative Zustände gesendet, nicht als additive Ereignisse. Bestätigte Zustände werden lokal gespeichert; Änderungen während einer Übertragung bleiben unbestätigt. Zähler zeigt Fortschrittseinträge (Wort/Richtung/Modus), nicht einzelne Antworten. Eltern-App: letzte bestätigte Synchronisierung unter Kinder verwalten. Beide Apps müssen zeitweise gleichzeitig erreichbar sein. Bei gelöschten/geänderten Wörtern oder Fortschrittsresets gelten weiterhin die bisherigen Merge-Einschränkungen. Vor dem Update Sicherung empfohlen.

Gerätetest: Eltern-App schließen, Kind-App offline lernen und neu starten; ausstehende Einträge prüfen. Eltern-App öffnen, Kind-App im Vordergrund lassen; nach automatischer Übertragung Fortschritte vergleichen. Erneut synchronisieren und prüfen, dass Zähler nicht doppelt steigen. Während einer Übertragung weiterlernen und nächste Bestätigung prüfen. Beide App-Versionen müssen 1.5.0 sein, damit die neue Bestätigung funktioniert.

Voc Wizard 1.4.1 – Sprachausgabe
Lautsprecher für Frage und Lösung, automatische Ausgabe konfigurierbar, UK/US, Geschwindigkeit, lokale Einstellungen. Offline nur mit installierter Offline-Stimme. Keine Datenmigration. Android TTS-Service-Abfrage im Build-Skript ergänzt.

Voc Wizard 1.3.0 – Lernzielanzeige
Sicher: drei richtige Antworten in Folge. Ziel: mindestens 90 %. Anzeige pro Lernstoff, Richtung und Modus. Keine Datenmigration.

Voc Wizard 1.2.2 – Große Bewertungsknöpfe
Karteikarten: drei farbige Emoji-Bewertungsknöpfe nebeneinander. Lernlogik unverändert.
Lernen beenden: Ergebnis und anschließend Hauptmenü. Profilverwaltung direkt im Elternmenü; Layout und Datenverwaltung in Einstellungen. Keine Datenbank- oder Synchronisierungsänderungen gegenüber 1.2.0.

In den bisherigen Projektordner entpacken und Dateien überschreiben. Apps auf den Geräten NICHT deinstallieren. APKs als Update installieren (gleiche Paket-ID und Signatur).
PowerShell: powershell -ExecutionPolicy Bypass -File .\build_apps.ps1 -BuildApk
Ergebnis: voc_wizard_parent.apk und voc_wizard_child.apk.
Die R8-Regeln aus dem korrigierten Build-Skript sind enthalten.

Eltern-App: Server startet automatisch und bleibt beim Seitenwechsel aktiv.
Kind-App: Namen eingeben, QR-Code scannen, Registrieren und synchronisieren.
Beide Geräte müssen im selben privaten WLAN sein. Eltern-App geöffnet lassen.
Kinder verwalten: Fortschritt durch Antippen, Umbenennen/Löschen im Menü.
Lernprofile können allen oder einem registrierten Kind zugewiesen werden.
Bei IP-Wechsel automatische Serversuche; bei Bedarf neuen QR-Code scannen. Offline lernen ist nach Einrichtung möglich.
Die zufällige Benutzer-ID wird bei Registrierung vom Server gespeichert.
Der QR-Code enthält einen gemeinsamen WLAN-Zugangsschlüssel; nur vertrauenswürdigen Geräten zeigen.
Datenbankdateien, Schema und Secure-Storage-Schlüssel unverändert gegenüber 1.1.0. Port 42037 und gespeicherter Schlüssel waren bereits in 1.1.0 vorhanden. Bei Bedarf erneut koppeln. Lernstoffauswahl: Bücher aufklappen, ganzes Buch oder Unit auswählen.
Katalog-Merge: Wortlöschungen und Fortschrittsresets werden weiterhin nicht zuverlässig abgeglichen.
Ein Lerngerät pro Kind empfohlen. Nach Löschung eines Kindes muss dessen App zurückgesetzt werden.
Android primäres Ziel; iOS benötigt Mac/Xcode und Signierung.
Kein Flutter SDK in Erstellungsumgebung: Kompilierung und Gerätetest ausstehend.

1.4.1: Neues App-Icon fuer die Kind-App (Android und iOS). Eltern-Icon unveraendert.

1.4.3: Eltern-App mit dunkelblau-goldenem Icon; Kind-App unveraendert. Separate iOS-Icons je Rolle.

Version 1.6.3: Sprachfreigaben pro Kind (DB 9), Sprachfilter im Feedback, Paketversionsanzeige, überarbeitete Gruppenlöschung. Beide Apps aktualisieren. Freigaben steuern die UI; der vollständige Katalog bleibt synchronisiert, damit Lernfortschritte erhalten bleiben. Freigaben sind nicht Teil des bisherigen Backupformats.

Version 1.6.4: Sprachabhängige Sprachausgabe, lokale Einstellungen pro Lernsprache, bestehende englische Einstellungen bleiben erhalten. Keine DB- oder Sync-Änderung. Versionsanzeige korrigiert. Flutter-Build und Gerätetest ausstehend.

Version 1.7.0: Lernprofile nach Sprache gruppiert (sprachübergreifende Profile bleiben möglich), Feedback-Detailrichtung korrigiert, keine Lernstatistik ohne Freigabe, erneute Freigabeprüfung beim Lernstart. Transferformat 3 überträgt Sprachbezeichnungen und sichert explizite Sprachfreigaben einschließlich leerer Freigaben. Alte Sicherungen und Lernpakete (1/2) bleiben lesbar; alte Sicherungen ohne Freigaben verwenden den bisherigen Standard (alle Sprachen). Beide Apps vor Synchronisierung aktualisieren. Keine DB-Migration. Interne Richtungswerte und Wort-IDs unverändert. Fotoimport weiterhin Englisch. Sicherung enthält keine Secure-Storage-Daten (Kopplung, TTS). Flutter-/Gerätetest ausstehend.
