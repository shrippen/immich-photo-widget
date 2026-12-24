# Code-Audit immich-photo-widget, 24.12.2026, Stand 6e73bcb

## Urteil
Das Repo ist wartbar, und nichts in diesem Bericht muss vor der ersten Version behoben sein. Es ist besser abgesichert als beim letzten Audit: Alle neun Funde von damals sind behoben, die Einstellungsseiten haben jetzt Tests, und alle hier ausgeführten Tests laufen fehlerfrei. Zugleich ist das Widget stark gewachsen. Einige Dateien haben dabei eine zweite Aufgabe bekommen, und das Verbinden mit dem Server gibt es zweimal. Am meisten lohnen sich die Funde 1 und 2, weil dort die nächsten Änderungen ansetzen.

## Kennzahlen
| | letztes Audit (a78626a) | jetzt (6e73bcb) |
|---|---|---|
| Quelldateien | 30 (davon 13 im Widget selbst) | 149 (davon 64 im Widget selbst, ohne `contents/config`) |
| Einträge in der Bestandsliste | 0 | 0 |
| größte Datei (Zeilen) | 535 (`tools/structure-check.py`); größte im Widget: 384 (`configDisplay.qml`) | 799 (`tests/unit/tst_large.qml`); größte im Widget: 571 (`contents/ui/ImmichApi.js`) |
| längste Funktion im Widget (Zeilen) | 46 (`nextBatch` in `PhotoSource.js`) | 46 (dieselbe) |

Die Strukturprüfung meldet keinen Verstoß. Die Kopien des Design-Systems Kante sind nicht mitgezählt.

## Funde

### 1. Das Verbinden mit dem Server ist zweimal gebaut
Behoben: #66
Die Einrichtung im Widget und die Einstellungsseite „Verbindung“ gehen denselben Weg: Adresse suchen, Schlüssel prüfen und speichern, neue Adresse übernehmen, Zähler für den neuen Schlüssel erhöhen, veraltete Antworten verwerfen, Fehler in einen Satz übersetzen. Jede Seite hat dafür eigenen Code, und die Abläufe weichen schon leicht voneinander ab. Die Einstellungsseite behandelt Adressen mit „https://“ gesondert, die Einrichtung nicht.

Teurer wird: jede Änderung am Verbinden, etwa eine weitere Art der Anmeldung oder eine neue Rückfrage bei unsicheren Adressen. Sie ist zweimal zu bauen und zweimal zu testen.

Vorschlag: Der Baustein zwischen Oberfläche und Server bekommt eine gemeinsame Aufgabe „verbinden“, die den ganzen Ablauf führt; die beiden Seiten zeigen nur noch Stand und Ergebnis. Aufwand: mittel. Risiko: gering bis mittel, beide Wege haben viele Tests.

Beleg: `contents/ui/configConnection.qml:176-227`; `contents/ui/SetupView.qml:131-190`; gemeinsamer Ort: `contents/ui/ServerLink.qml:47-130`.

### 2. Die Fotoliste führt auch Buch über Herzen und Angaben zu jedem Foto
Behoben: #65
Beim letzten Audit hatte diese Datei 217 Zeilen und eine Aufgabe: Fotos laden und auffrischen. Heute sind es 462 Zeilen. Dazugekommen ist, welches Foto ein Herz hat, welche Änderung gerade läuft und was über Datum, Ort und Menschen bekannt ist, samt eigenem Wiederholen nach Fehlern. Die Datei gehört zu den am häufigsten geänderten des Widgets.

Teurer wird: „Fotos ohne Internet“, das gerade entsteht, und jede neue Angabe zu einem Foto. Wer am Laden arbeitet, muss die Herzen mitlesen und umgekehrt.

Vorschlag: Herzen und Angaben kommen in einen eigenen Baustein, dem die Fotoliste nur meldet, was sie geladen hat. Am besten geschieht das nach der laufenden Arbeit an „Fotos ohne Internet“, sonst stören sich beide. Aufwand: mittel. Risiko: mittel; die Tests sind gut, wenige greifen auf Innenteile zu und müssten angepasst werden.

Beleg: `contents/ui/PhotoFeed.qml:55-65`, `:107-113`, `:253-353`, `:402-410`; Zugriff der Tests auf Innenteile: `tests/unit/FeedCase.qml:42`, `tests/unit/tst_photoActions.qml:137`.

### 3. Eine neue Fehlerart ist an vielen Stellen einzutragen, und Vergessenes fällt nicht auf
Behoben: #62
Überschrift, Satz, Symbol und die Texte für die Einstellungen stehen für jede Fehlerart in getrennten Listen. Fehlt in einer davon ein Eintrag, erscheint still ein allgemeiner Text wie „Serverproblem“ oder „Das Widget versucht es von selbst wieder“. Das kann falsch sein, und kein Test prüft, ob jede Fehlerart überall einen Eintrag hat. Ein Satz steht außerdem in der Einrichtung noch einmal in eigener Fassung, weil dort der Knopf anders heißt.

Teurer wird: jede neue Funktion, die eigene Fehler kennt, zum Beispiel „Fotos ohne Internet“.

Vorschlag: eine Tabelle mit einer Zeile je Fehlerart, wie es sie für die Fotoquellen schon gibt, und ein Test, der jede Fehlerart darin verlangt. Aufwand: klein bis mittel. Risiko: gering, es ändern sich keine Texte.

Beleg: `contents/ui/ErrorKinds.js:5-24`; `contents/ui/ErrorTexts.qml:9-168`; `contents/ui/SetupView.qml:182-184`.

### 4. Die Einrichtung regelt den Ablauf und zugleich das Scrollen
Behoben: #68
Die Datei führt durch die drei Schritte und speichert das Ergebnis. Daneben enthält sie rund 80 Zeilen, die das Bild so verschieben, dass Eingabefeld und Meldung sichtbar bleiben. Für die Einstellungsseiten gibt es dafür schon einen eigenen Baustein mit derselben Grundrechnung.

Teurer wird: ein weiterer Schritt in der Einrichtung und jede Korrektur am Scrollen, die in zwei Dateien nötig ist.

Vorschlag: Der vorhandene Scroll-Baustein lernt, auch eine Meldung im Bild zu halten, und die Einrichtung benutzt ihn. Aufwand: mittel. Risiko: mittel; es gibt Tests, aber das Verhalten hängt an Feinheiten der Reihenfolge.

Beleg: `contents/ui/SetupView.qml:277-355`; `contents/ui/FocusReveal.qml:13-35`.

### 5. Regeln für Adressen stehen mitten im Teil, der mit dem Server spricht
Behoben: #67
Die größte Datei des Widgets enthält zwei Dinge. Das eine sind die Anfragen an Immich. Das andere sind rund 130 Zeilen Regeln, die nur Text prüfen: Ist die Adresse im eigenen Netz, darf der Schlüssel dorthin, wie zeigt man sie an? Diese Regeln schützen den Schlüssel, sind dort aber schwer zu finden. Das Weglassen von „https://“ für die Anzeige steht zusätzlich in zwei Oberflächen-Dateien.

Teurer wird: jede Anpassung an eine neue Immich-Version und jede Prüfung der Schutzregeln, weil man jeweils das andere mitlesen muss.

Vorschlag: Die Adressregeln ziehen unverändert in eine eigene Datei, samt der Anzeigeform. Aufwand: klein bis mittel. Risiko: gering, die Regeln sind gut getestet.

Beleg: `contents/ui/ImmichApi.js:36-171`; `contents/ui/configConnection.qml:230-232`; `contents/ui/SetupKeyStep.qml:66`.

### 6. Eine Fotoquelle mit eigener Auswahl ist in Einstellungen und Einrichtung getrennt eingebaut
Behoben: #NR
Seit dem letzten Audit gibt es eine Tabelle der Quellen. Für Quellen ohne Auswahl reicht sie fast aus. Für solche mit Auswahl, wie Alben und Menschen, sind die Listen aber auf beiden Seiten einzeln eingebaut, und die zugehörigen Einstellungen sind an mehreren Stellen von Hand aufgezählt.

Teurer wird: „Themen“, „Quellen mischen“ und jede weitere Quelle, bei der man etwas auswählt.

Vorschlag: ein gemeinsamer Baustein „Quelle und Auswahl“, den beide Seiten zeigen. Er wird erst gebaut, wenn die nächste solche Quelle an der Reihe ist. Aufwand: mittel. Risiko: gering, beide Seiten haben Tests.

Beleg: `contents/ui/configPhotos.qml:14-16`, `:48-88`; `contents/ui/SetupPhotosStep.qml:54-103`; `contents/ui/SetupView.qml:38-44`; `contents/ui/SettingsPage.qml:48`.

### 7. Zwei Testdateien stoßen an die erlaubte Länge
Behoben: #63
Eine Datei darf höchstens 800 Zeilen haben. Die Tests der großen Ansicht haben 799, die der Einrichtung 786. Der nächste Test dort lässt die automatische Prüfung scheitern, mitten in einer anderen Aufgabe.

Teurer wird: jede Fehlerbehebung an der großen Ansicht oder der Einrichtung, weil jede einen neuen Test verlangt.

Vorschlag: beide Dateien nach Themen teilen, etwa Tasten, Meldungen und Bildstreifen. Aufwand: klein. Risiko: gering, es ändern sich nur Tests.

Beleg: `tests/unit/tst_large.qml` (799 Zeilen), `tests/unit/tst_setup.qml` (786 Zeilen).

### Geprüft und in Ordnung
- Die Bestandsliste ist leer, dort gibt es nichts zu bewerten.
- Im Widget wurde keine Funktion gefunden, die nichts aufruft.
- Alle 164 benutzten Texte sind in allen neun Sprachen übersetzt. Einer ist übrig geblieben und wird nirgends mehr benutzt („Favorite“, `translate/translations.json:94`).
- Die Standardwerte der 20 Einstellungen stehen weiterhin an drei Stellen und stimmen heute überein. Ein Test prüft Namen und Art, aber nicht die Werte.
- Ausgeführt wurden die 16 Paketprüfungen und alle Oberflächen-Tests in `tests/unit` (4377 bestanden, keiner fehlgeschlagen; die Zahl enthält Vor- und Nachbereitung je Testdatei). Nicht ausgeführt wurde der Test mit zwei Bildschirmen (`tests/screens`). Im laufenden Plasma wurde nichts geprüft.

## Sicherheit
Entfällt, weil das Widget keine Verbindungen annimmt, sondern nur selbst welche aufbaut.

## Seit dem letzten Audit
Behoben sind alle neun Funde vom 23.12.2026:
1. Auswahl der Alben und Menschen doppelt gebaut: #14
2. Jede Einstellung an fünf Stellen: #15 (heute drei Stellen in zwei Dateien, wie vorgeschlagen)
3. Regel für kaputte Fotos in beiden Ansichten: #11
4. Hauptdatei regelt Schlüssel und Fotoliste: #16
5. Neue Fotoquelle an vielen Stellen: #20 (Tabelle vorhanden; was bei Quellen mit Auswahl neu dazukam, steht in Fund 6)
6. Übersetzung kennt nur „eins“ und „viele“: #18
7. Einstellungsseiten sprechen selbst mit dem Server: #17
8. Fehlerursache wird nirgends ausgegeben: #19
9. Tests der Fotoliste hängen am Innenleben: #12

Offen: keiner. Abgelehnt: keiner.

`ARCHITECTURE.md`, die Beschreibung des gewünschten Aufbaus, fehlt weiterhin. Die Schichten wurden deshalb nur gegen `RULES.md` geprüft; dabei fiel keine Umgehung auf.
