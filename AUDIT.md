# Code-Audit immich-photo-widget, 29.12.2026, Stand 8939903

## Urteil
Das Repo ist wartbar, und kein Fund muss vor 0.2.0 behoben sein. Alle sieben Funde vom letzten Mal sind erledigt, die Bestandsliste ist weiter leer, und das Hintergrundbild benutzt die Bausteine des Widgets, statt sie zu kopieren. Schlechter geworden ist die Größe: Vier zentrale Dateien sind stark gewachsen und tragen wieder mehrere Aufgaben, eine davon steht 51 Zeilen vor der erlaubten Grenze. Am meisten lohnen sich die Funde 1 bis 3.

## Kennzahlen
| | letztes Audit (6e73bcb) | jetzt (8939903) |
|---|---|---|
| Quelldateien | 149 (davon 64 im Widget selbst) | 290 (davon 102 im Widget selbst, 4 nur im Hintergrundbild) |
| Einträge in der Bestandsliste | 0 | 0 |
| größte Datei (Zeilen) | 799 (`tests/unit/tst_large.qml`); größte im Widget: 571 (`contents/ui/ImmichApi.js`) | 749 (`contents/ui/PhotoFeed.qml`) |
| längste Funktion im Widget (Zeilen) | 46 (`nextBatch` in `PhotoSource.js`) | 56 (dieselbe) |

Die Strukturprüfung meldet keinen Verstoß (290 Dateien). Die Kopien des Design-Systems Kante sind nicht mitgezählt.

## Funde

### 1. Fehler der eigenen Datenbank verschwinden spurlos
Behoben: #90
Das Widget merkt sich in einer kleinen Datenbank die Fotos für die Zeit ohne Server, das Foto des Tages und die Auswahl für das Hintergrundbild. Schlägt dort etwas fehl, wird der Fehler abgefangen und nirgends vermerkt. Die Stelle meldet zwar „hat nicht geklappt“ zurück, aber keiner der vier Aufrufer fragt danach. Das gilt auch für Programmierfehler in diesen Teilen. Alle anderen Fehler landen im Systemprotokoll.

Teurer wird: jede Fehlersuche bei „ohne Internet bleibt das Widget leer“ und jede Änderung an den gespeicherten Daten.

Vorschlag: Die Stelle schreibt eine feste Zeile ohne Adressen und Namen ins Systemprotokoll, höchstens einmal je Stunde wie bei den anderen Fehlern. Aufwand: klein. Risiko: gering; das Verhalten bei beschädigter Datenbank hat Tests. Neu ist nur die Protokollzeile.

Beleg: `contents/ui/Database.js:8-16`; Aufrufer `contents/ui/PhotoStore.js:52`, `contents/ui/DailyStore.js:22`, `contents/ui/ChoiceStore.js:30`, `:42`; Protokoll der anderen Fehler: `contents/ui/ErrorLog.qml:20-29`.

### 2. „Gilt der gespeicherte Schlüssel noch?“ ist auf drei Einstellungsseiten getrennt gebaut
Die Seiten „Verbindung“ und „Fotos“ des Widgets und die Seite des Hintergrundbilds stellen dem Server dieselbe Frage und deuten die Antwort jede für sich. Sie weichen schon voneinander ab. Antwortet Immich, kennt aber die Abfrage des Schlüssels nicht, sagt das Widget „antwortet gerade nicht“, das Hintergrundbild „kein funktionierender Immich-Server“. Bei einem abgelehnten Schlüssel sagt das Widget, der gespeicherte gelte nicht mehr. Das Hintergrundbild bittet, ihn noch einmal zu kopieren.

Teurer wird: jede neue Antwort des Servers und jede Verbesserung dieser Sätze, weil sie dreimal zu ändern ist.

Vorschlag: ein gemeinsamer Baustein „Stand der Verbindung“, der fragt, veraltete Antworten verwirft und Stand, Satz und fehlende Rechte liefert. Welcher Satz überall gilt, ist vorher zu entscheiden. Aufwand: mittel. Risiko: gering bis mittel; alle drei Seiten haben Tests, die genannten Abweichungen prüft keiner gezielt.

Beleg: `contents/ui/configConnection.qml:119-150`; `contents/ui/configPhotos.qml:35-56`; `wallpaper/contents/ui/config.qml:119-153`; Ursache der ersten Abweichung: `contents/ui/ErrorTexts.qml:79-88`.

### 3. Die Fotoliste ist wieder die größte Datei und steht kurz vor der Grenze
Nach dem letzten Umbau hatte sie 608 Zeilen, jetzt sind es 749 von erlaubten 800. Sie entscheidet, wann geladen und nach Fehlern neu versucht wird. Sie setzt die geladenen Teile zur Liste zusammen, und sie prüft vor dem Zeigen, ob ein einzelnes Foto noch gezeigt werden darf. Seit dem letzten Bericht wurde sie in 16 Commits geändert, öfter als jede andere der großen Dateien.

Teurer wird: fast jede neue Funktion rund um Fotos. Eine der nächsten lässt die automatische Prüfung scheitern, mitten in einer anderen Aufgabe.

Vorschlag: Das Zusammensetzen der Liste (ersetzen, anhängen, kürzen, Albumnamen nachtragen) und die Prüfung einzelner Fotos kommen in je einen eigenen Baustein. Aufwand: mittel. Risiko: mittel; es gibt viele Tests, einige greifen auf Innenteile zu.

Beleg: `contents/ui/PhotoFeed.qml:200-258` und `:576-661` (laden), `:349-397` (einzelnes Foto), `:684-749` (Liste zusammensetzen).

### 4. Die Tabelle der Fotoquellen steckt in der Datei, die beim Server liest
Diese Datei wuchs seit dem letzten Bericht von 324 auf 649 Zeilen. Vorn steht, welche Quellen es gibt und welche Einstellungen zu ihnen gehören. Dahinter stehen das Lesen vom Server, die Jahreszeiten und die Suche nach Neuem in geteilten Alben. Sieben Dateien der Oberfläche und der Merkzettel für das Hintergrundbild brauchen nur den vorderen Teil, hängen aber am ganzen.

Teurer wird: jede neue Quelle und jede Anpassung an eine neue Immich-Version, weil man jeweils das andere mitlesen muss.

Vorschlag: Tabelle und Auswahlregeln ziehen unverändert in eine eigene Datei; die Suche nach Neuem kann danach ebenso heraus. Aufwand: klein bis mittel. Risiko: gering, es wird nur verschoben, und Tests sind vorhanden.

Beleg: `contents/ui/PhotoSource.js:14-215` (Tabelle und Auswahl), `:375-461` (Jahreszeiten), `:519-579` (Neues); Nutzer nur des vorderen Teils z. B. `contents/ui/SourceCards.qml:6`, `contents/ui/SettingsPage.qml:5`, `contents/ui/ChoiceStore.js:3`.

### 5. Die Ansichten entscheiden auch, welches Foto als Nächstes kommt
Die Diaschau wuchs von 291 auf 483 Zeilen. Der größte Teil zeigt nichts an, sondern führt den Platz in der Liste, schiebt neue Fotos ein und findet nach dem Löschen den richtigen Nachfolger. Das Foto des Tages ist ähnlich gebaut: Die Ansicht wählt es selbst aus und liest und schreibt dafür in den Datenspeicher. Nach `RULES.md` soll die Oberfläche das nicht direkt tun.

Teurer wird: jede neue Regel für die Reihenfolge. Sie lässt sich nur zusammen mit Bildern, Überblendung und Wartezeiten testen.

Vorschlag: je ein Baustein ohne Anzeige, „Gang durch die Liste“ und „Foto des Tages“; die Ansichten zeigen nur, was diese nennen. Aufwand: groß, je Ansicht ein PR. Risiko: mittel; viele Tests, aber das Verhalten hängt an der Reihenfolge.

Beleg: `contents/ui/SlideshowView.qml:45-68`, `:169-264`, `:292-395`; `contents/ui/DailyPhotoView.qml:4`, `:33-114`, `:129-156`.

### 6. Die Einrichtung trägt die Sonderfälle des Hintergrundbilds mit
Seit das Hintergrundbild dieselbe Einrichtung benutzt, wuchs sie von 392 auf 577 Zeilen. Mehrere Schalter wählen, ob eine Auswahl sofort oder am Ende gespeichert wird, ob ein vorhandener Schlüssel angeboten wird und ob schon einmal eingerichtet wurde. Das Zurücknehmen beim Abbrechen steht dagegen außerhalb, auf der Seite des Hintergrundbilds.

Teurer wird: jede Änderung am Ablauf der Einrichtung, weil sie für beide Fälle durchdacht werden muss.

Vorschlag: Ein eigener Baustein „Auswahl während der Einrichtung“ merkt sich, was gewählt wurde, speichert es sofort oder am Ende und nimmt es zurück. Aufwand: mittel. Risiko: mittel; beide Wege haben Tests, auch das Abbrechen.

Beleg: `contents/ui/SetupView.qml:38-73`, `:249-274`, `:317-331`, `:566-574`; `wallpaper/contents/ui/config.qml:75-87`, `:155-174`.

### 7. Das Hintergrundbild regelt den erneuerten Schlüssel in seiner Anzeige
Lehnt der Server den Schlüssel ab, sieht das Hintergrundbild in der KDE-Brieftasche nach, ob das Widget einen neuen gespeichert hat. Dieser Ablauf mit drei Merkern und zwei Zeitgebern steht zwischen Bild und Beschriftung und macht rund 100 der 245 Zeilen aus. Der erste Schritt dazu liegt schon im gemeinsamen Baustein für den Zustand.

Teurer wird: jede Änderung am Umgang mit Schlüssel und Brieftasche. Soll auch ein zweites Widget einen neuen Schlüssel von selbst finden, wäre der Ablauf noch einmal zu bauen.

Vorschlag: Der Ablauf zieht in einen eigenen Baustein neben dem Zustand; die Anzeige fragt nur, ob der Satz schon gesagt werden darf. Aufwand: klein bis mittel. Risiko: gering, dafür gibt es eine eigene Testdatei.

Beleg: `wallpaper/contents/ui/WallpaperPhotos.qml:40-41`, `:65-174`; `contents/ui/WidgetState.qml:73-105`; Tests: `tests/wallpaper/tst_renewed.qml`.

### 8. Das Hintergrundbild hat vier Einstellungen, die niemand setzen kann
Behoben: #91
Anzahl der Fotos, Mischen, Abstand der Suche nach neuen Fotos und Uhrzeit für das Foto des Tages sind angelegt, aber auf seiner Einstellungsseite nicht zu sehen. Wer „Alle Fotos“ ausschaltet, bekommt deshalb fest 30, ohne dass es dort steht. Dieselbe Seite zählt außerdem die Einstellungen der Fotoauswahl von Hand auf, obwohl die Tabelle der Quellen sie liefert.

Teurer wird: jede neue Einstellung und jede neue Quelle mit Auswahl. Fehlt sie in der Aufzählung, nimmt „Abbrechen“ sie nicht zurück, und kein Test verlangt sie dort.

Vorschlag: die vier Einstellungen entweder zeigen oder durch feste Werte an einer Stelle ersetzen, und die Aufzählung aus der Tabelle nehmen. Aufwand: klein. Risiko: gering; ein Test, der gleiche Einstellungen bei beiden verlangt, ist anzupassen.

Beleg: `wallpaper/contents/config/main.xml:24`, `:27`, `:60`, `:74`; `wallpaper/contents/ui/config.qml:34-35`, `:45`, `:48`, `:83-84`; Tabelle: `contents/ui/PhotoSource.js:192-204`; Test: `tests/test_wallpaper.py:42-48`.

### 9. Eine Beschreibung des gewünschten Aufbaus fehlt weiterhin
Das Repo besteht inzwischen aus zwei Programmen, einem Packskript, das sich die gemeinsamen Dateien selbst zusammensucht, und 102 Dateien des Widgets in einem einzigen Ordner. Welcher Baustein welchen benutzen darf, steht nur verstreut in den Köpfen der Dateien.

Teurer wird: jeder Einstieg und jede Entscheidung, wohin etwas Neues gehört. Auch die Funde 3 bis 7 brauchen diese Antwort.

Vorschlag: `ARCHITECTURE.md` anlegen, bevor die Funde 3 bis 7 umgebaut werden; die Skizzen in den Dateiköpfen sind eine gute Vorlage. Aufwand: klein. Risiko: keins, es ist nur Text; die erste Fassung bestätigst du.

Beleg: `agent.md` (Abschnitt „Repository“, „still missing“); `RULES.md` (Abschnitt „Repository“); `scripts/package-wallpaper.py:42-54`.

### Geprüft und in Ordnung
- Die Bestandsliste ist leer, dort gibt es nichts zu bewerten.
- Mit einer einfachen Namenssuche fand sich im Widget keine Funktion, die nichts aufruft.
- Mit dem Server sprechen nur sechs Dateien, keine davon ist eine Anzeige.
- Die beiden nachgebauten Immich-Server (Tests und Demo) ähneln sich, dienen aber verschiedenen Zwecken: Der eine spielt Fehler und alte Versionen, der andere zeigt schöne Bilder.
- Die Voreinstellungen von Widget und Hintergrundbild vergleicht jetzt ein Test. Übrig gebliebene Texte, beim letzten Mal einer, meldet ebenfalls ein Test.
- Ausgeführt wurde nur die Strukturprüfung, weil der Rechner belastet war. Die Tests wurden gelesen, nicht gestartet; im laufenden Plasma wurde nichts geprüft.

## Sicherheit
Entfällt, weil Widget und Hintergrundbild keine Verbindungen von anderen Geräten annehmen, sondern nur selbst welche aufbauen.

## Seit dem letzten Audit
Behoben sind alle sieben Funde vom 24.12.2026:
1. Verbinden mit dem Server zweimal gebaut: #66 (die Frage nach dem gespeicherten Schlüssel ist noch dreifach, siehe Fund 2)
2. Fotoliste führt Buch über Herzen und Angaben: #65 (die Datei ist seither aus anderen Gründen gewachsen, siehe Fund 3)
3. Neue Fehlerart an vielen Stellen: #62
4. Einrichtung regelt auch das Scrollen: #68
5. Adressregeln mitten im Serverteil: #67
6. Quelle mit eigener Auswahl getrennt eingebaut: #71
7. Zwei Testdateien an der Längengrenze: #63

Von den Funden dieses Berichts behebt der Eigentümer 1 und 8 vor 0.2.0, die übrigen danach (29.12.2026).

Offen: keiner. Abgelehnt: keiner.
