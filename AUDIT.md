# Code-Audit immich-photo-widget, 23.12.2026, Stand a78626a

## Urteil
Das Repo ist wartbar. Das Laden und Zeigen der Fotos ist klar aufgeteilt, die Dateien sind klein, und 120 automatische Prüfungen dieses Teils laufen fehlerfrei. Schwächer sind die beiden Einstellungsseiten und die Hauptdatei des Widgets: Dort steht Gleiches mehrfach, und keine Prüfung führt sie aus. Genau dort setzen viele der geplanten Änderungen an (Issues 3 und 5). Deshalb lohnen sich die Funde 1 bis 4 vor den neuen Funktionen. Einen Vergleich gibt es nicht, dies ist das erste Audit.

## Kennzahlen
| | letztes Audit | jetzt |
|---|---|---|
| Quelldateien | | 30 (davon 13 im Widget selbst, ohne `contents/config`) |
| Einträge in der Bestandsliste | | 0 |
| größte Datei (Zeilen) | | 535 (`tools/structure-check.py`, aus dem Regel-Repo übernommen); größte eigene: 384 (`contents/ui/configDisplay.qml`) |
| längste Funktion (Zeilen) | | 46 (`nextBatch` in `contents/ui/PhotoSource.js`) |

Die Strukturprüfung meldet keinen Verstoß. Sie misst Funktionen, aber nicht die Länge verschachtelter Oberflächen-Blöcke.

## Funde

### 1. Die Auswahl der Alben und die der Menschen sind zweimal fast gleich gebaut
Behoben: #14
Liste, Zusammenfassung, Knopf „Laden“ und das An- und Abwählen gibt es je einmal für Alben und für Menschen. Das Zerlegen der gespeicherten Auswahl steht sogar dreimal im Code. Kennungen und Namen liegen außerdem in zwei getrennten Texten, die nur über die Reihenfolge zusammengehören, und das Komma trennt die Einträge. Enthält ein Name selbst ein Komma, verrutscht die Zuordnung: Aus „Oslo, 2024“ wird in der Anzeige „Oslo“. Wählt man danach „Rom“ dazu und „Oslo, 2024“ ab, steht dort „ 2024“ statt „Rom“. Nachgestellt ist das mit den kopierten Code-Zeilen, nicht im laufenden Plasma. Welche Fotos erscheinen, ändert sich dadurch nicht.

Teurer wird: „Alben und Menschen mit Bild wählen“ und „Große Knöpfe, Tastatur, Vorlesen“ (Issue 3), weil jede Änderung zweimal nötig ist; ebenso „Quellen mischen“ (Issue 5).

Vorschlag: ein gemeinsamer Auswahl-Baustein für beide Listen und eine einzige Stelle, die die Auswahl liest und schreibt. Der Fehler mit dem Komma ist ein eigener PR, erst mit Test, dann mit Korrektur. Aufwand: mittel. Risiko: mittel, es gibt für diese Seite keine Tests; sie kommen zuerst.

Beleg: `contents/ui/configDisplay.qml:55-75`, `:138-148` und `:150-160`, `:246-295` und `:298-345`; `contents/ui/main.qml:23-25`.

### 2. Jede Einstellung steht an fünf Stellen
Behoben: #15
Plasma übergibt jeder Einstellungsseite alle 16 Einstellungen samt Standardwert. Beide Seiten zählen sie deshalb vollständig auf, jeweils doppelt (Wert und Standardwert). Dazu kommt die eigentliche Liste der Einstellungen. Eine neue Einstellung oder ein anderer Standardwert muss an allen fünf Stellen von Hand gleich eingetragen werden.

Teurer wird: jede neue Einstellung, etwa „Rahmen zur Wahl“ (Issue 4), „Themen“ und „Pause, wenn niemand hinsieht“ (Issue 5), und jede weitere Seite für „Einfache Einstellungen“ oder „Einrichtung in drei Schritten“ (Issue 3).

Vorschlag: eine gemeinsame Grundseite mit dieser Aufzählung, auf der alle Einstellungsseiten aufbauen; dann sind es drei Stellen in zwei Dateien. Aufwand: klein. Risiko: mittel, es gibt keine Tests, und ob Plasma die Werte weiterhin richtig übergibt, muss im laufenden Plasma geprüft werden.

Beleg: `contents/config/main.xml:7-55`, `contents/ui/configGeneral.qml:15-48`, `contents/ui/configDisplay.qml:15-50`.

### 3. Was bei einem kaputten Foto passiert, ist in beiden Ansichten getrennt festgelegt
Behoben: #11
Diashow und Tagesfoto enthalten dieselbe Regel: bis zu zehn kaputte Fotos überspringen, bei fehlender Verbindung oder falschem Schlüssel warten, danach die passende Meldung setzen. Zähler, Grenze und Wahl der Meldung stehen in beiden Dateien. Die Meldung wird zudem von beiden Ansichten und von der Fotoliste geschrieben.

Teurer wird: „Fotos auch ohne Internet“ (Issue 3), weil sich genau diese Regel ändert; außerdem jede neue Ansicht wie „Zwei Hochformate nebeneinander“ (Issue 4).

Vorschlag: Die Regel zieht in den gemeinsamen Baustein, der ein Foto einblendet; die Ansichten sagen nur noch, welches Foto als nächstes kommt. Aufwand: klein. Risiko: gering, beide Ansichten haben gute Tests.

Beleg: `contents/ui/SlideshowView.qml:16`, `:20`, `:75-90`; `contents/ui/DailyPhotoView.qml:18`, `:21`, `:103-114`; `contents/ui/PhotoFeed.qml:30`, `:89`.

### 4. Die Hauptdatei zeigt das Widget an und regelt zugleich Schlüssel und Fotoliste
Behoben: #16
In der Datei für die sichtbare Oberfläche steht auch, wann der Schlüssel aus der Passwortverwaltung geholt wird, was bei einem Wechsel der Serveradresse gilt und wie aus den Einstellungen eine Fotoliste wird. Dieser Teil lässt sich nur zusammen mit Plasma starten und hat darum keinen Test.

Teurer wird: „Auch als Hintergrundbild“ (Issue 5), denn ein Hintergrundbild ist in Plasma ein eigenes Paket mit eigener Hauptdatei und müsste all das kopieren. Auch „Fotos auch ohne Internet“ (Issue 3) ändert diesen Ablauf.

Vorschlag: ein eigener Baustein, der aus den Einstellungen eine fertige Fotoliste samt Zustand macht; die Hauptdatei zeigt nur noch an. Aufwand: mittel. Risiko: mittel, Tests fehlen; der neue Baustein wäre aber ohne Plasma prüfbar.

Beleg: `contents/ui/main.qml:23-90` (Schlüssel und Liste), `:101-108` (Zustand), `:133` (Kennung der Quelle), `:98-187` (Anzeige).

### 5. Eine neue Fotoquelle muss an vielen Stellen eingetragen werden
Behoben: #20
Welche Quellen es gibt und was sie brauchen, ist verstreut: ihr Filter, ob sie eine Auswahl braucht, welche Meldung ohne Auswahl kommt, ob sie verschwinden kann und wie sie in den Einstellungen heißt. Die Einstellungsseite schreibt die Namen der Quellen und der beiden Ansichten außerdem als freie Texte, obwohl es für die Quellen eine feste Liste gibt. Ein Tippfehler fällt dort nicht auf.

Teurer wird: „Heute vor … Jahren“, „Neues im gemeinsamen Album“, „Themen“ und „Quellen mischen“ (Issue 5). Für das Mischen kommt hinzu, dass überall genau eine Quelle angenommen wird.

Vorschlag: eine Tabelle mit einer Zeile je Quelle, aus der alle Stellen lesen, und ebenso feste Namen für die Ansichten. Das Mischen selbst wird erst gebaut, wenn es an der Reihe ist. Aufwand: mittel. Risiko: gering beim Laden (gute Tests), mittel auf der Einstellungsseite (keine).

Beleg: `contents/ui/PhotoSource.js:10-16`, `:20-31`, `:35-37`, `:105`, `:135-137`; `contents/ui/PhotoFeed.qml:74-79`; `contents/ui/main.qml:74-83`, `:87`, `:89`, `:117`; `contents/ui/configDisplay.qml:81`, `:88-90`, `:171`, `:237-242`.

### 6. Die Übersetzung kennt nur „eins“ und „viele“
Behoben: #18
„1 Album“ und „%1 Alben“ sind zwei unabhängige Texte, zwischen denen der Code selbst wählt. Polnisch, Russisch und Ukrainisch brauchen mehr Formen, je nach Zahl. Das Übersetzungswerkzeug kann solche Formen nicht schreiben und nimmt für unbekannte Sprachen stillschweigend die deutsche Regel an. Auch die Prüfung auf vollständige Übersetzung erkennt nur die einfache Art von Texten.

Teurer wird: „Weitere Sprachen“ und „Datum und Zahlen je Sprache“ (Issue 6), ebenso „Heute vor … Jahren“ (Issue 5), das eine Zahl im Satz hat.

Vorschlag: vor der ersten neuen Sprache Mehrzahlformen in Werkzeug, Prüfung und den zwei Textpaaren einführen und bei einer Sprache ohne eingetragene Regel abbrechen. Aufwand: mittel. Risiko: gering, die Prüfung der Übersetzungen besteht und wird mit erweitert.

Beleg: `contents/ui/configDisplay.qml:258-262`, `:310-314`; `translate/gen.py:11-21`, `:32`, `:46-50`; `tests/test_package.py:16`.

### 7. Die Einstellungsseiten sprechen selbst mit dem Server
Behoben: #17
Die Regeln des Repos verlangen, dass die Oberfläche nie direkt Netzwerk-Code aufruft. Die Fotoansichten halten das beim Laden ein, die Einstellungsseiten nicht: Sie holen den Schlüssel, fragen den Server und deuten die Antwort selbst. Außerdem steht die Liste aller Fehlerarten im Netzwerk-Teil, auch für Fehler, die nichts mit dem Netz zu tun haben, etwa „Passwortverwaltung gesperrt“. Deshalb hängt fast jede Datei der Oberfläche an diesem Teil.

Teurer wird: „Einrichtung in drei Schritten“ und „Alben und Menschen mit Bild wählen“ (Issue 3), weil neue Seiten den Ablauf kopieren müssten. Auch `ARCHITECTURE.md` (Issue 7) müsste sonst gleich mit einer Abweichung beginnen.

Vorschlag: ein Baustein zwischen Seite und Server mit den Aufgaben „verbinden“, „Alben holen“ und „Menschen holen“, dazu eine eigene kleine Datei für die Fehlerarten. Aufwand: mittel. Risiko: mittel, die Abläufe der Seiten haben keine Tests; Server- und Schlüsselteil darunter haben welche.

Beleg: `contents/ui/configGeneral.qml:75-97`; `contents/ui/configDisplay.qml:115-136`, `:269`, `:321`; `contents/ui/ImmichApi.js:6-19`; nur wegen der Fehlerarten und ihrer Einordnung eingebunden in `contents/ui/SlideshowView.qml:5`, `DailyPhotoView.qml:3`, `PhotoFader.qml:3`, `Deadline.qml:3`, `ErrorTexts.qml:3`.

### 8. Die genaue Fehlerursache wird gesammelt, aber nirgends ausgegeben
Behoben: #19
Zu jedem Fehler merkt sich das Programm eine technische Angabe, zum Beispiel die Antwortnummer des Servers. Keine Stelle zeigt oder protokolliert sie. Dass das Widget sie nicht anzeigt, ist richtig; so geht sie aber ganz verloren.

Teurer wird: „Mit einem echten Immich-Server prüfen“ und „Probelauf mit Testpersonen“ (Issue 7). Meldet jemand „Der Fotoserver hat ein Problem“, lässt sich die Ursache nicht nachsehen.

Vorschlag: entscheiden, ob die Angabe an einer Stelle ins Systemprotokoll geht (ohne Schlüssel und Adresse; das wäre eine kleine neue Funktion) oder entfällt. Aufwand: klein. Risiko: gering.

Beleg: geschrieben in `contents/ui/ImmichApi.js:50-62`, `:79`, `:122`, `:139`, `:155`, `contents/ui/PhotoSource.js:173`, `contents/ui/Deadline.qml:32`; gelesen nur, um sie weiterzureichen.

### 9. Einige Tests der Fotoliste hängen an ihrem Innenleben
Behoben: #12
Die Tests für Ausfälle greifen auf interne Teile der Fotoliste zu, lösen deren Uhr von Hand aus und tauschen ihre Quelle aus. Baut man die Liste innen um, schlagen sie fehl, obwohl das Widget richtig arbeitet. Der Helfer, der den nachgebauten Server umschaltet, steht außerdem in zwei Testdateien.

Teurer wird: „Fotos auch ohne Internet“ (Issue 3), „Quellen mischen“ und „Dieses Foto nicht mehr zeigen“ (Issue 5), die alle die Fotoliste ändern.

Vorschlag: Die Zugriffe kommen in einen gemeinsamen Test-Helfer, damit ein Umbau nur eine Stelle trifft. Aufwand: klein. Risiko: gering, es ändern sich nur Tests.

Beleg: `tests/unit/tst_outages.qml:44-48`, `:60`, `:67-68`, `:224-229`; `tests/unit/tst_photoFeed.qml:16-20`, `:65`, `:100`.

### Geprüft und in Ordnung
- Die Fotoliste (`contents/ui/PhotoFeed.qml`) ist die dichteste Datei und wurde in sechs der letzten sieben Änderungen am Widget angefasst. Laden, Auffrischen und erneutes Versuchen hängen dort eng zusammen und sind gut getestet; eine Trennung würde heute mehr kosten als nutzen. Für „Fotos auch ohne Internet“ sollte der Speicher ein eigener Baustein werden und nicht dort hinein.
- Alle 67 Texte sind in allen neun Sprachen vorhanden, keiner ist überflüssig, und die erzeugten Textdateien passen zur Quelle.
- Die Bestandsliste ist leer, dort gibt es nichts zu bewerten.

## Sicherheit
Entfällt, weil das Widget nur selbst Verbindungen aufbaut und keine annimmt.

## Seit dem letzten Audit
Dies ist das erste Audit. Es gibt keine früheren Funde und keine abgelehnten. `ARCHITECTURE.md` fehlt noch (Issue 7), deshalb wurden die Schichten nur gegen `RULES.md` geprüft.
