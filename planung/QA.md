# Aufgaben für QA-Runden

Ablauf: Skill `qa-personas`. Personas: `planung/PERSONAS.md`. Der Tester bekommt nur die Spalte
„Aufgabe“, dazu den Zettel unten. Ein Lastenheft gibt es nicht; „Bezug“ nennt den Abschnitt in
`README.md` oder das Issue.

Sitzung: `scripts/qa-session.sh start <ordner> de --placed` (Widget liegt leer auf der
Arbeitsfläche) oder ohne `--placed` (Widget und Hintergrundbild sind nur installiert). Echtes Plasma,
gezeichnete Fotos: zehn Stück in drei Alben, „Sommer in Graufeld“ ist geteilt.

**Zettel von Mara:** Adresse der Fotos: `fotos.lan:2283`, Schlüssel: die erste Zeile von
`scripts/qa-key.txt`.

Ausgang je Aufgabe: **erreicht**, **mit Umweg** (welcher), **nicht gefunden**, **nicht prüfbar**
(warum).

## Abdeckung

| Id | Persona | Aufgabe | Bezug | Endzustand (prüft der Overseer) |
|---|---|---|---|---|
| A1 | Renate | Auf deinem Bildschirm liegt ein neues Kästchen, und Mara hat dir einen Zettel gegeben. Sorg dafür, dass darin die Fotos der Familie erscheinen. | Configuration, #3 | Fotos laufen |
| A2 | Renate | Ein Foto gefällt dir besonders. Sieh es dir groß an, finde heraus, wann und wo es entstanden ist, und komm wieder zurück. | Large view | große Ansicht war offen und ist zu |
| A3 | Renate | Ein Foto magst du nicht. Sorg dafür, dass es nie wieder kommt. Dann überlegst du es dir anders. | Buttons and right-click menu | Foto erst ausgeblendet, dann wieder da |
| A4 | Renate | Maras Fotos sind plötzlich nicht erreichbar (`./qa server off`, warte eine Minute). Was siehst du, und was tust du? Danach geht es wieder (`./qa server on`). | Without a connection | Tester nennt den Hinweis in eigenen Worten |
| A5 | Theo | Leg dir das Foto-Widget auf die Arbeitsfläche und richte es ein. | Installation, Configuration | Widget verbunden |
| A6 | Theo | Zeig nur Fotos, auf denen Mara oder Theo sind, dazu alle von euren Reisen. | Mix sources | Einstellung stimmt |
| A7 | Theo | Zeig nur Fotos, die nicht älter als ein Jahr sind, jede Minute ein neues, und in einem anderen Rahmen. | Period and season, Frames | Einstellung stimmt |
| A8 | Theo | Mach dieselben Fotos zum Hintergrund deiner Arbeitsfläche. | Photo wallpaper | Hintergrundbild zeigt Fotos |
| A9 | Theo | Finde heraus, was im gemeinsamen Album neu ist. | New in a shared album | Aufkleber „Neu“ gesehen |
| A10 | Ingrid | Richte das Kästchen mit dem Zettel ein, nur mit der Tastatur. | #3 | Fotos laufen |
| A11 | Ingrid | Finde heraus, wer auf dem Foto ist, das gerade gezeigt wird, halte es an und markiere es als Lieblingsfoto. | On the photo | Herz auf dem Server gesetzt |

## Kette

| Id | Persona | Aufgabe | Bezug | Endzustand |
|---|---|---|---|---|
| K1 | Renate | Richte das Kästchen ein, zeig nur Fotos aus Graufeld und mach es so groß, dass du sie ohne Brille erkennst. | Configuration, Any size | Album gewählt, Widget größer |
| K2 | Theo | Mara hat dir einen neuen Schlüssel gegeben, weil der alte weg ist. Trag ihn ein; Auswahl und Rahmen sollen bleiben. | #42 | neuer Schlüssel, Auswahl gleich |

Vor K2 `./qa server newkey`: Danach gilt nur der zweite Schlüssel aus `scripts/qa-key.txt`.

Themen sind hier nicht prüfbar: Immich ordnet alle Fotos nach Ähnlichkeit, und bei zehn Stück
kommen auch die unpassenden.

## Frei

| Id | Persona | Aufgabe |
|---|---|---|
| F1 | jede | Zehn Minuten: Was würdest du als Nächstes versuchen? |

## Runden

- Runde 1 (Probelauf, 29.12.2026): Renate A1, A2, A3. Bericht `planung/qa/RUNDE-1.md`.
- Runde 2 (29.12.2026): Theo A5 bis A9 und K2, Ingrid A10, A11, F1; Renate noch einmal A1 und A3.
  Bericht `planung/qa/RUNDE-2.md`.
