# QA-Runde 1 (Probelauf), Immich Photo Widget, 29.12.2026, Stand 9207869

## Kurz
Renate (71, Neuling) hat das Widget mit einem Zettel eingerichtet, ein Foto groß angesehen und eines ausgeblendet und zurückgeholt. Nichts blieb unerreichbar. Am meisten stört, dass das Foto unter dem offenen Menü weiterwechselt: Dann blendet man leicht das falsche aus.

## Die wichtigsten Funde
1. Das Foto wechselt bei offenem Rechtsklick-Menü (Q1-01).
2. In der großen Ansicht ist nicht zu sehen, wie man ein Foto ausblendet (Q1-02).
3. Der Schritt „Schlüssel“ setzt voraus, dass man den Schlüssel selbst anlegt (Q1-03).
4. Zurückholen bleibt ohne Antwort (Q1-04).

## Aufgaben
| Aufgabe | Persona | Ausgang |
|---|---|---|
| A1 Fotos erscheinen lassen | Renate | erreicht |
| A2 Groß ansehen, wann und wo, zurück | Renate | erreicht; nur Monat, kein Tag |
| A3 Ausblenden und zurückholen | Renate | mit Umweg: „Rückgängig“ war weg, Rechtsklick-Menü gefunden |

## Funde
Belege: Bilder und `actions.log` unter `~/.cache/claude/immich-photo-widget-qa/runde-1/`, `renate/` und `nachpruefung/`.

### Q1-01 Das Foto wechselt, während das Rechtsklick-Menü offen ist
- **Art, Stufe:** Fehler, hoch
- **Wo:** Renate, A3
- **Getan / Gesehen / Erwartet:** Rechtsklick und gelesen; das Foto wechselte, der Eintrag zum Lieblingsfoto änderte sich. Erwartet: Es bleibt stehen.
- **Beleg:** `renate/shot-010` bis `013`; `nachpruefung/shot-002` bis `009` (drei Fotos unter einem Menü)
- **Nachgeprüft:** ja
- **Einordnung:** Herz und Ausblenden gelten dem Foto, das beim Klick auf den Eintrag zu sehen ist, nicht dem, auf das man rechts geklickt hat.
- **Status:** gewählt (29.12.2026); behoben mit #82

### Q1-02 In der großen Ansicht ist das Ausblenden nicht zu sehen
- **Art, Stufe:** vorhanden, aber nicht auffindbar; mittel
- **Wo:** Renate, A3
- **Getan / Gesehen / Erwartet:** Knöpfe angesehen, Rechtsklick; nichts geschah. Erwartet: dasselbe Menü wie im Widget.
- **Beleg:** `renate/shot-019` bis `021`; `nachpruefung/shot-015`, `016`
- **Nachgeprüft:** ja
- **Einordnung:** Es geht nur mit der Taste Entf, das steht nirgends auf dem Bildschirm. Bei zwei Hochformaten verweist das Widget fürs Ausblenden gerade auf die große Ansicht.
- **Status:** gewählt (29.12.2026); behoben mit #83

### Q1-03 Der Schritt „Schlüssel“ passt nicht, wenn man den Schlüssel schon hat
- **Art, Stufe:** unverständlich, mittel
- **Wo:** Renate, A1
- **Getan / Gesehen / Erwartet:** Las „Erstelle in Immich einen Schlüssel …“ und „Nicht verschlüsselt, im eigenen Netz üblich.“; dachte, sie müsse einen anlegen und habe etwas falsch gemacht. Erwartet: „Tippe den Schlüssel von deinem Zettel ein“.
- **Beleg:** `renate/shot-003`, `004`; `nachpruefung/shot-001`
- **Nachgeprüft:** ja
- **Einordnung:** Die Anleitung kennt nur den Fall, dass man den Server selbst verwaltet. Hängt an der offenen Frage in #3, wer das Widget einrichtet.
- **Status:** gewählt (29.12.2026); behoben mit #83

### Q1-04 „Versteckte Fotos wieder zeigen“ bestätigt nichts
- **Art, Stufe:** Reibung, mittel
- **Wo:** Renate, A3
- **Getan / Gesehen / Erwartet:** Eintrag gewählt; keine Meldung. Erwartet: ein Satz, dass die Fotos wieder da sind.
- **Beleg:** `renate/shot-016` bis `019`
- **Nachgeprüft:** am Code: Der Eintrag leert nur die Liste, eine Meldung gibt es dafür nicht.
- **Status:** gewählt (29.12.2026); behoben mit #83

### Q1-05 „Rückgängig“ ist nach 8 Sekunden weg, ohne Hinweis auf den späteren Weg
- **Art, Stufe:** Reibung, niedrig
- **Wo:** Renate, A3
- **Getan / Gesehen / Erwartet:** Nach gut 20 Sekunden war die Meldung weg. Erwartet: mehr Zeit oder ein Satz, wo man das Foto wiederfindet.
- **Beleg:** `renate/shot-013`, `014`
- **Nachgeprüft:** am Code: 8 Sekunden, länger nur mit der Maus darauf.
- **Status:** gewählt (29.12.2026); behoben mit #83

### Q1-06 Kleine Schrift bei Bildunterschrift und Skizze
- **Art, Stufe:** Reibung, niedrig
- **Wo:** Renate, A1
- **Getan / Gesehen / Erwartet:** Ort, Monat und Namen sowie die Skizze im Schritt „Schlüssel“ sind klein. Erwartet: mit Lesebrille gut lesbar.
- **Beleg:** `renate/shot-003`, `006`; `nachpruefung/shot-001`
- **Nachgeprüft:** ja, es ist die kleine Schrift von Plasma.
- **Status:** abgelehnt (29.12.2026): eingestellte kleine Schrift von Plasma

## Nicht bestätigt
- Unterschrift „Norwegen“ unter den Ballons (`renate/shot-010`): einmal gesehen, in der Nachprüfung nicht wieder. Vermutlich mitten im Überblenden aufgenommen.

## Nicht getestet
Alben, Menschen, Themen, Einstellungen, Hintergrundbild, Ausfall des Servers, falscher Schlüssel, Tastatur und Bildschirmleser. Theo und Ingrid kommen in Runde 2.

## Vorfälle (Testumgebung)
- Alle Bilder dieser Runde haben Rot und Blau vertauscht: ein Fehler von `scripts/qa_desk.py`, nicht des Widgets. Keiner der Funde hängt an Farben.
- Das Rechtsklick-Menü fehlt in `./qa tree`. Vor Ingrids Aufgaben zu klären.
