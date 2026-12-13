# Cipher

**Lokale Analyse klassischer Verschlüsselungen und Codierungen auf dem iPhone.**

Cipher hilft, fotografierte handschriftliche oder gedruckte Zeichen zu untersuchen. Ausgangsfoto, erkannter Text und mögliche Lesarten bleiben getrennt. Das Werkzeug ist für nachvollziehbare Voranalysen gedacht: Ein Ergebnis benennt das Verfahren und zeigt, wo Unsicherheit bleibt.

**Versionsstand:** Der [aktuelle Testzweig](../../tree/update/scan-and-history) enthält die unten beschriebenen Funktionen. Der Hauptzweig enthält die frühere Basisversion. Es gibt keinen App-Store-Download.

## Wie eine Analyse abläuft

1. **Erfassen.** Foto aufnehmen oder importieren. Für bereits transkribierte Zeichen kannst du Text direkt eingeben.
2. **Ausgangsmaterial prüfen.** Vergleiche die erkannte Zeichenfolge mit dem Foto. Störenden Text kannst du über **Originalfoto → Zuschneiden → Erneut prüfen** ausschließen. Das Originalbild wird dabei nicht verändert.
3. **Lesarten vergleichen.** Cipher zeigt, ob lediglich ein Format passt, ob eine Lesart plausibel ist oder ob mehrere Möglichkeiten offenbleiben. Prüfe zweifelhafte Zeichen und Trennungen am Original.
4. **Bekannten Schlüssel einsetzen.** Gib einen vorliegenden Schlüssel ein. Cipher kann ein passendes klassisches Verfahren vorschlagen und erlaubt die manuelle Wahl, wenn der Text keine klare Zuordnung zulässt. Ein lesbares Ergebnis bestätigt weder das Verfahren noch den Schlüssel.

Die Kamera unterstützt Aufnahmen im Hoch- und Querformat. Der Bildausschnitt füllt die Vorschau. Ein Drittelraster hilft bei der Ausrichtung, ohne den analysierten Bildbereich vorzugeben.

## Unterstützte Verfahren im Testzweig

| Gruppe | Beispiele |
| --- | --- |
| Automatische Prüfung | Cäsar/ROT13, Atbash, Affine, Rail Fence, Skytale, Bacon, Polybius, Tap Code, Morse, A1Z26, ROT47 und Rückwärtsschrift |
| Textkodierungen | Binär- und Dezimal-ASCII, Hex und Base64 |
| Mit bekanntem Schlüssel | Vigenère, Beaufort, Spaltentransposition, Playfair, Bifid und Autokey |

Bifid benötigt zusätzlich die Periode. Beim automatischen Vergleich wird eine solche Periode nicht geraten. Der Decoder verarbeitet bis zu 4.096 UTF-8-Bytes und verkettet die Verfahren nicht.

## Grenzen und Datenschutz

- Die Analyse läuft auf dem Gerät. Cipher benötigt kein Konto, hat keinen Analyse-Server und lädt keine Fotos oder Schlüssel hoch. Der iOS-Fotopicker kann bei Bedarf Fotos aus iCloud beziehen.
- Nur ausdrücklich gespeicherte Analysen landen im lokalen Verlauf. Der eingegebene Schlüssel wird nicht im Verlauf abgelegt.
- OCR-Fehler, kurze Texte, unbekannte Eigennamen und nicht unterstützte Varianten können zu falschen oder fehlenden Lesarten führen. Cipher bewertet keine Echtheit, dokumentiert keine Beweismittelkette und liefert keine gerichtsfeste Auswertung.
- Der Umfang beschränkt sich auf klassische Verfahren und Textkodierungen. Cipher bricht keine moderne Verschlüsselung, prüft keine Passwörter und greift nicht auf fremde Systeme zu. Analysiere nur eigenes oder freigegebenes Material.

## Lokal bauen und testen

1. Den [Testzweig](../../tree/update/scan-and-history) auschecken und `CipherCamera.xcodeproj` öffnen. Das Schema heißt `CipherCamera`, die App benötigt iOS 17 oder neuer.
2. Einen iPhone-Simulator wählen und mit **⌘R** starten. Im Simulator funktioniert die Analyse über Fotoimport oder Texteingabe.
3. Für ein eigenes iPhone in Xcode unter **Signing & Capabilities** dein **Personal Team** auswählen, das iPhone per USB verbinden und als Ziel wählen. Aktiviere den [Entwicklermodus nach Apples Anleitung](https://developer.apple.com/documentation/xcode/enabling-developer-mode-on-a-device). Danach **⌘R** drücken. Lokale Signiereinstellungen nicht committen.

Die Tests laufen mit **⌘U**. Sie prüfen unter anderem bekannte Lesarten, mehrdeutige Eingaben, Fotoausschnitte und die Schlüsseleingabe. Die Live-Kamera, Ausrichtung, Schärfe und Blitz auf einem echten Gerät separat prüfen.

## Lizenz

[MIT](LICENSE)
