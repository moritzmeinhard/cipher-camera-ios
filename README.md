# Cipher

Eine native iPhone-App zur lokalen Analyse klassischer Verschlüsselungen und Textkodierungen aus Fotos und Texteingaben. Eine plausible Lesart ist ein Anhaltspunkt, kein Beweis und kein Mittel zur Identifikation von Personen.

## Start

1. ZIP entpacken und `CipherCamera.xcodeproj` in Xcode öffnen. Das gemeinsame Schema heißt `CipherCamera`. Es gibt keine Paketabhängigkeiten und keinen Generator für das Projekt.
2. Einen iPhone-Simulator wählen und mit ⌘R starten. Getestete Werkzeugversionen sind Xcode 27.2 und Swift 6.4.2. Das Deployment Target ist iOS 17, die Kameraoberfläche behält beim Drehen ihr Layout. Symbole und Beschriftungen drehen mit, die Aufnahme unterstützt Querformat.
3. Auf dem iPhone öffnet Cipher direkt die Live-Kamera, sobald die Systemfreigabe erteilt wurde. Im Simulator ein Foto importieren oder Text eingeben. Die Vorschau füllt den Bildbereich randlos und zeigt ein Drittelraster, aber keinen Zielrahmen. Auf Geräten mit Blitz schaltet das Blitzsymbol den Fotoblitz beim Auslösen ein oder aus.
4. Für ein eigenes Bild „Foto“ wählen. „Text“ öffnet den Editor mit der üblichen iOS-Einfügefunktion. Keine Zwischenablage wird automatisch gelesen.
5. Die Auswertung zeigt das plausibelste Ergebnis, den Weg und den Ausgangstext. „Ändern“ und „Erneut prüfen“ starten die Analyse der Korrektur. Öffne über die Miniatur das Originalfoto. Unter „Zuschneiden“ einen Rahmen um die relevante Stelle ziehen und „Erneut prüfen“ wählen. Du kannst das Bild auch in 90-Grad-Schritten drehen. Das Original bleibt unverändert. Bei Abweichungen zwischen Analyse- und OCR-Text lässt sich die unbearbeitete Auslese der letzten Prüfung anzeigen und zurückholen.

## Kostenlos auf dem eigenen iPhone testen

1. In Xcode unter **Settings → Apple Accounts** mit dem eigenen Apple Account anmelden.
2. Das entsperrte iPhone per USB verbinden, dem Mac vertrauen und die Kopplung im Device Hub starten.
3. Auf dem iPhone unter **Einstellungen → Datenschutz & Sicherheit → Entwicklermodus** aktivieren. Nach dem Neustart entsperren und bestätigen. [Apple zum Entwicklermodus](https://developer.apple.com/documentation/xcode/enabling-developer-mode-on-a-device)
4. Im App-Target `CipherCamera` unter **Signing & Capabilities** das eigene **Personal Team** auswählen und **Automatically manage signing** aktivieren. Falls angeboten, **Set Up Signing** verwenden. Bei einer Kollision eine eigene eindeutige Bundle-ID eintragen. Lokale Signiereinstellungen nicht committen.
5. Das iPhone als Ziel auswählen und mit ⌘R starten. Der sichtbare App-Name lautet **Cipher**. [Apple zur Geräteinstallation](https://developer.apple.com/documentation/xcode/running-your-app-on-simulated-or-physical-devices)

Das kostenlose Profil läuft nach sieben Tagen ab. Dann mit Xcode erneut bauen und installieren. [Apple zum Personal Team](https://developer.apple.com/help/account/basics/about-your-developer-account/)

## Automatischer Suchraum

Alle passenden Verfahren werden pro Eingabe einmal geprüft. Es gibt keine Verkettung. Die Analyse verarbeitet höchstens 4.096 UTF-8-Bytes und zeigt maximal fünf sprachlich nahe Vorschläge. Die 25 manuellen Cäsar-Lesarten sind nur zugänglich, wenn Cäsar eine plausible Lesart liefert.

| Verfahren | Genaue Variante |
| --- | --- |
| Cäsar | A–Z und a–z, 1 bis 25 Schritte zurück. ROT13 ist genau einmal enthalten. |
| Atbash | Spiegelung von A–Z und a–z. |
| Affine | Ab fünf Buchstaben. A = 0, Verschlüsselung y = (a × x + b) mod 26. Alle invertierbaren a und b von 0 bis 25, ohne die bereits geprüften Cäsar- und Atbash-Fälle. 285 zusätzliche Schlüsselpaare. |
| Rail Fence | Ab fünf Buchstaben. Klassischer Zickzack ab der obersten Zeile, 2 bis 6 Zeilen, weniger Zeilen als Zeichen. Leerraum wird entfernt. |
| Bacon | Moderne 26er-Variante aus A/B in Fünfergruppen, AAAAA = A. Leerraum ignoriert. |
| Polybius | Ziffernpaare 11 bis 55 mit Ziffern 1–5, zuerst Zeile, dann Spalte. A–Z zeilenweise, I/J zusammen, Ausgabe I. |
| Tap Code | Zwei durch Leerraum getrennte Punktgruppen je Buchstabe, je 1–5 Punkte. Zeile vor Spalte, C/K zusammen, Ausgabe C. |
| Morse | Internationales A–Z und 0–9, Punkt und Bindestrich, Leerraum zwischen Zeichen. |
| A1Z26 | 1–26, getrennt durch Leerraum, Komma oder Bindestrich. |
| Hex | Ganze Bytepaare, optional Leerraum zwischen Bytegruppen, lesbarer UTF-8-Text. |
| Binär- und Dezimal-ASCII | 7 oder 8 Bits je Gruppe oder durch Leerraum bzw. Kommas getrennte Dezimalzahlen. |
| Base64 | Standardalphabet, kanonische Schreibweise einschließlich erforderlichem Padding, ohne innere Leerzeichen. Rückkodierung muss identisch sein. Lesbarer UTF-8-Text. |

Bei Morse, Tap, A1Z26 und Polybius trennen Schrägstriche oder Zeilenumbrüche die Wörter. Ein- und Ausgabe werden nicht automatisch hintereinander erneut dekodiert. Bei den Buchstabenverfahren bleiben Umlaute außerhalb des A–Z-Alphabets unverändert.

## Was die Ausgabe bedeutet

Eine kleine selbst erstellte deutsche und englische Wortliste und häufige Buchstabenfolgen ordnen die Kandidaten. Für zusammengezogene Wörter kann die Heuristik eine vollständige Aufteilung in bekannte Wörter erkennen. Es gibt keine Wahrscheinlichkeiten. Bei fast gleichem Rang, mehreren unklaren Formaten, zu wenig Text oder einem schon lesbaren Ausgangstext bleibt die App zurückhaltend. Eine eindeutige formale Umwandlung ohne sprachliche Bestätigung wird separat als „Nur das Format passt“ markiert. Unbekannte Eigennamen, andere Sprachen, sehr kurze Texte und OCR-Fehler können Treffer verhindern oder falsche Lesarten begünstigen.

Über „Mit Schlüssel entschlüsseln“ lassen sich Vigenère, Beaufort, Spaltentransposition, Playfair, Bifid und Autokey mit einem bekannten Schlüssel prüfen. Gibt es nach Eingabe des Schlüssels eine deutlich lesbarere Lesart, nennt Cipher das Verfahren als Hinweis. Bei Gleichstand gibt es keinen Hinweis. Der ausgewählte Versuch wird nicht automatisch ersetzt, und Bifid erfordert eine angegebene Periode. Schlüssel werden nicht im Verlauf abgelegt.

Keine freie monoalphabetische Substitution, kein Pigpen, keine Bildsymbolerkennung und keine allgemeine Transpositionssuche. Keine moderne Kryptografie, Passwörter, Hashes oder Zugriffe auf andere Systeme. Nur eigene oder zur Analyse freigegebene Texte verwenden.

## Technik und Datenschutz

- `Capture/` umfasst AVFoundation und Apple Vision mit ausgeschalteter Sprachkorrektur. Das Foto bleibt unverändert. Vision erhält eine ausgerichtete Arbeitskopie; eine optionale Ausschnittprüfung wird getrennt vom Original verarbeitet.
- `Session.swift` verwaltet Aufnahme, Import, OCR, manuelle Eingabe und Abbruch. Texteingaben überspringen die Bilderkennung. Das lokale Vision-Modell vergleicht Original, kontrastverstärkte und bei Bedarf perspektivisch entzerrte Auslesungen. Eine separate Bildanalyse erkennt Morsezeichen anhand ihrer Form und Abstände. Auffällige visuelle Lücken zwischen Ziffern erzeugen begrenzte Varianten, keine geratenen Trennzeichen. Ciphertext wird dabei nicht sprachlich korrigiert.
- `Core/` enthält die begrenzten Verfahren und die Sprachbewertung. `Interface/` enthält die SwiftUI-Ansichten.
- Kein Konto, Server, Analyse-SDK, keine Netzwerkanfragen und kein LLM. Nur auf ausdrückliches Speichern legt Cipher Originalfoto, Klartext, Ausgangstext und Methode zusammen im lokalen Verlauf ab. Verlaufseinträge sind vom Gerätebackup ausgeschlossen und einzeln löschbar. Der iOS-Fotopicker kann iCloud-Inhalte beziehen; für Tests ohne Netz lokale Fotos verwenden.
- „Neue Aufnahme“ verwirft den aktuellen Fall. Das ist keine Garantie für sicheres Löschen von Arbeitsspeicher, Betriebssystem-Caches oder Tastaturdaten.
- Das eigene synthetische Beispielfoto und das Icon liegen fertig bei. Optional erzeugt `swift Tools/Artwork.swift` beide Dateien aus dem Projektordner neu. Je nach macOS und installierten Systemschriften kann die Darstellung leicht abweichen.

## Tests

Mit ⌘U auf einem iPhone-Simulator ausführen. Alternativ einen vorhandenen Simulatornamen einsetzen und im entpackten Ordner ausführen.

```sh
xcodebuild -project CipherCamera.xcodeproj -scheme CipherCamera \
  -destination 'platform=iOS Simulator,name=iPhone 18 Pro' \
  -parallel-testing-enabled NO test
```

Der Fototest erwartet als Klartext „DAS VERSTECK IST AM BRUNNEN“ auf zwei Zeilen. Der UI-Test prüft den Weg vom Auslöser zur Auswertung ohne weitere Methodenwahl. Die Screenshots werden im lokalen Xcode-Testbericht abgelegt. OCR kann sich zwischen Betriebssystemversionen ändern. Auf einem realen iPhone zusätzlich Kameraerlaubnis und Ablehnung, Fokus, Belichtung, Bildausrichtung, Wiedereinstieg aus dem Hintergrund, VoiceOver und lokale Fotoauswahl mit eigenen Rätseln prüfen.

## Lizenz

Eigener Quellcode, Dokumentation und selbst gezeichnete Motive stehen unter der MIT-Lizenz in `LICENSE`. Apple-Frameworks, Systemschriften und Systemsymbole gehören zur Plattform und werden nicht als eigene Ressourcen weiterlizenziert.

**Zusätzliche klassische Methoden:** Skytale (2–12 Spalten, ohne unbekannten Schlüssel), ROT47 und Rückwärtsschrift. Die manuelle Prüfung zeigt zur erkannten Methode passende Varianten oder eine neutrale Verfahrensauswahl.
