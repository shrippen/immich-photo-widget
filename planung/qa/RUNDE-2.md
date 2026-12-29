# QA-Runde 2, Immich Photo Widget, 29.12.2026, Stand 3f7ac02

## Kurz
Theo (geübt) und Ingrid (blind, nur Tastatur) haben das Widget eingerichtet; Renate hat zwei Aufgaben wiederholt und beide ohne Umweg geschafft. Nur das Neue im gemeinsamen Album fand niemand. Am meisten stört, dass Fotos wechseln, während man mit der Tastatur im Widget ist, und dass „Neueste“ still mitläuft.

## Die wichtigsten Funde
1. Mit der Tastatur trifft das Herz leicht das falsche Foto (Q2-01).
2. „Neueste“ bleibt angehakt, wenn man etwas anderes wählt (Q2-02).
3. Nach „Fertig“ und in der großen Ansicht sagt der Bildschirmleser nichts (Q2-03).
4. Nach einem neuen Schlüssel steht das Hintergrundbild noch Minuten still (Q2-04).
5. „Einstellungen öffnen“ führt nach „Zugang abgelehnt“ nicht zum Schlüssel (Q2-05).
6. Neues im gemeinsamen Album ist nicht zu finden (Q2-06).
7. Der Schritt „Schlüssel“ verunsichert weiter (Q2-07).
8. Der Hintergrund übernimmt nichts vom Widget (Q2-08).

## Aufgaben
| Aufgabe | Persona | Ausgang |
|---|---|---|
| A1 (noch einmal) | Renate | erreicht |
| A3 (noch einmal) | Renate | erreicht, ohne den Umweg aus Runde 1 |
| A5 | Theo | erreicht |
| A6 | Theo | mit Umweg: „Neueste“ blieb an |
| A7 | Theo | erreicht |
| A8 | Theo | mit Umweg: alles neu eingerichtet |
| A9 | Theo | nicht gefunden |
| K2 | Theo | erreicht; Auswahl und Rahmen blieben |
| A10 | Ingrid | erreicht, nur mit der Tastatur |
| A11 | Ingrid | mit Umweg: Das Foto wechselte, bevor sie es anhielt |
| F1 | Ingrid | Menü und Einstellungen probiert |

## Funde
Belege: Bilder und `actions.log` unter `~/.cache/claude/immich-photo-widget-qa/runde-2/`.

### Q2-01 Mit der Tastatur trifft das Herz leicht das falsche Foto
- **Art, Stufe:** Fehler, hoch
- **Wo:** Ingrid, A11
- **Getan / Gesehen / Erwartet:** Mit Tab bis zum Herz gegangen; inzwischen wechselte das Foto ohne Ansage, der Knopf hieß plötzlich „Nicht mehr als Lieblingsfoto“. Erwartet: Das Foto bleibt stehen, solange sie im Widget ist.
- **Beleg:** `ingrid/shot-005`, `006`; `nachpruefung/shot-002`, `003`
- **Nachgeprüft:** ja
- **Einordnung:** Wie Q1-01, nur mit der Tastatur statt mit dem Menü.
- **Status:** gewählt (29.12.2026); behoben mit #84

### Q2-02 „Neueste“ bleibt angehakt, wenn man etwas anderes wählt
- **Art, Stufe:** unverständlich, hoch
- **Wo:** Theo, A6 (Widget) und A8 (Hintergrund)
- **Getan / Gesehen / Erwartet:** „Menschen“ gewählt, „Fertig“; als Erstes kam ein Foto mit niemandem davon. Erwartet: nur Mara und Theo.
- **Beleg:** `theo/shot-012` bis `019`, `055`
- **Nachgeprüft:** ja, an Theos Bildern
- **Einordnung:** Die Vorauswahl ist beim Wählen schon weggescrollt.
- **Status:** gewählt (29.12.2026); behoben mit #86

### Q2-03 Nach „Fertig“ und in der großen Ansicht sagt der Bildschirmleser nichts
- **Art, Stufe:** Fehler, mittel
- **Wo:** Ingrid, A10 und A11
- **Getan / Gesehen / Erwartet:** „Fertig“ und „Groß ansehen“ mit Enter; kein Element meldete sich, erst nach Tab. Erwartet: eine Ansage und der Fokus an der neuen Stelle.
- **Beleg:** `ingrid/shot-005`, `008`; `nachpruefung/shot-002`, `004`
- **Nachgeprüft:** ja
- **Einordnung:** In der großen Ansicht wirken die Tasten, nur gesagt wird nichts.
- **Status:** gewählt (29.12.2026); behoben mit #84

### Q2-04 Nach einem neuen Schlüssel steht das Hintergrundbild noch Minuten still
- **Art, Stufe:** Reibung, mittel
- **Wo:** Theo, K2
- **Getan / Gesehen / Erwartet:** Neuen Schlüssel im Widget eingetragen; der Hintergrund blieb stehen, auch nach „Nächstes Foto“. Erwartet: Er läuft sofort weiter.
- **Beleg:** `theo/shot-063` bis `074`; `nachpruefung-hintergrund/shot-003` bis `011`
- **Nachgeprüft:** ja: weiter nach 160 Sekunden, möglich sind bis zu 5 Minuten
- **Einordnung:** Der Hinweis steht mitten auf dem Hintergrund und lag hier genau hinter dem Widget.
- **Status:** gewählt (29.12.2026); behoben mit #85

### Q2-05 „Einstellungen öffnen“ führt nach „Zugang abgelehnt“ nicht zum Schlüssel
- **Art, Stufe:** greift nicht ineinander, mittel
- **Wo:** Theo, K2
- **Getan / Gesehen / Erwartet:** Knopf gedrückt; es öffnete sich „Fotos“ mit „Bitte in den Einstellungen neu verbinden“. Erwartet: das Feld für den Schlüssel.
- **Beleg:** `theo/shot-064` bis `067`
- **Nachgeprüft:** ja
- **Einordnung:** Ob Plasma eine bestimmte Seite öffnen lässt, ist nicht geprüft; sonst hilft auf „Fotos“ ein Knopf dorthin.
- **Status:** gewählt (29.12.2026); behoben mit #85

### Q2-06 Neues im gemeinsamen Album ist nicht zu finden
- **Art, Stufe:** vorhanden, aber nicht auffindbar; mittel
- **Wo:** Theo, A9
- **Getan / Gesehen / Erwartet:** Menü, Alben und Verbindung durchsucht, nichts gefunden. Erwartet: eine Markierung am Album.
- **Beleg:** `theo/shot-042` bis `050`
- **Nachgeprüft:** ja, am Code
- **Einordnung:** Der Aufkleber „Neu“ erscheint nur, wenn das geteilte Album ausgewählt ist. Das steht nirgends, und die Albenkachel sagt nicht, dass es geteilt ist.
- **Status:** gewählt (29.12.2026); behoben mit #86

### Q2-07 Der Schritt „Schlüssel“ verunsichert weiter
- **Art, Stufe:** unverständlich, mittel
- **Wo:** Renate, A1
- **Getan / Gesehen / Erwartet:** Las „Nicht verschlüsselt, im eigenen Netz üblich.“ und hielt die blauen Zeilen der Skizze für Knöpfe. Erwartet: nur das Feld.
- **Beleg:** `renate/shot-005`
- **Nachgeprüft:** ja
- **Einordnung:** Der neue Satz aus Q1-03 half, sie kam ohne Umweg durch. Der Hinweis fiel in beiden Runden auf.
- **Status:** gewählt (29.12.2026); behoben mit #86

### Q2-08 Der Hintergrund übernimmt nichts vom Widget
- **Art, Stufe:** fehlt in der Oberfläche, mittel
- **Wo:** Theo, A8
- **Getan / Gesehen / Erwartet:** Adresse, Schlüssel und Auswahl noch einmal eingegeben. Erwartet: „Dieselben Fotos wie im Widget“.
- **Beleg:** `theo/shot-054` bis `062`
- **Nachgeprüft:** ja, an Theos Bildern
- **Einordnung:** Neue Funktion.
- **Status:** gewählt (29.12.2026); behoben mit #89

### Q2-09 „Pause“ wird zu „Weiter“ und heißt damit wie der nächste Schritt
- **Art, Stufe:** unverständlich, niedrig
- **Wo:** Ingrid, A11
- **Getan / Gesehen / Erwartet:** Angehalten; der Knopf hieß „Weiter“, daneben „Nächstes Foto“. Erwartet: „Fortsetzen“.
- **Beleg:** `ingrid/shot-006`
- **Nachgeprüft:** ja
- **Einordnung:** Nur ein Wort im Deutschen; die anderen Sprachen sind zu prüfen.
- **Status:** gewählt (29.12.2026); behoben mit #84

### Q2-10 Dem Widget ist nicht anzusehen, dass es angehalten ist
- **Art, Stufe:** Reibung, niedrig
- **Wo:** Theo, A7
- **Getan / Gesehen / Erwartet:** In der großen Ansicht angehalten und das vergessen; erst mit der Maus darauf zu sehen. Erwartet: ein Zeichen.
- **Beleg:** `theo/shot-040`, `041`
- **Nachgeprüft:** ja, an Theos Bildern
- **Status:** gewählt (29.12.2026); behoben mit #87

### Q2-11 Die Fotoauswahl ist eng
- **Art, Stufe:** Reibung, niedrig
- **Wo:** Theo, A5 und A8
- **Getan / Gesehen / Erwartet:** Im Widget zwei Rollbereiche ineinander, Gesichter abgeschnitten, „Fertig“ ohne Grund grau. Beim Hintergrund ein flacher Streifen im leeren Fenster.
- **Beleg:** `theo/shot-012` bis `016`, `055`
- **Nachgeprüft:** ja, an Theos Bildern
- **Status:** gewählt (29.12.2026); behoben mit #86

### Q2-12 Ausblenden im Widget geht nur per Rechtsklick
- **Art, Stufe:** Reibung, niedrig
- **Wo:** Renate, A3
- **Getan / Gesehen / Erwartet:** Suchte einen Knopf neben dem Herz und fand den Rechtsklick.
- **Beleg:** `renate/shot-007`, `008`
- **Nachgeprüft:** ja
- **Einordnung:** In der großen Ansicht gibt es den Knopf seit Q1-02.
- **Status:** abgelehnt (29.12.2026): In der großen Ansicht gibt es den Knopf.

### Q2-13 Man sieht nicht, welche Fotos versteckt sind
- **Art, Stufe:** fehlt in der Oberfläche, niedrig
- **Wo:** Renate, A3
- **Getan / Gesehen / Erwartet:** Holte zurück, ohne zu sehen, was. Erwartet: das eine auswählen.
- **Beleg:** `renate/shot-011` bis `013`
- **Nachgeprüft:** ja, am Code: Es kommen immer alle zurück.
- **Einordnung:** Neue Funktion.
- **Status:** gewählt (29.12.2026); behoben mit #88

### Q2-14 Man sieht nicht, woher ein Foto kommt
- **Art, Stufe:** fehlt in der Oberfläche, niedrig
- **Wo:** Theo, A6
- **Getan / Gesehen / Erwartet:** Die Zeile nennt Ort, Monat und Menschen, nicht das Album. Erwartet: „warum“ dieses Foto.
- **Beleg:** `theo/shot-027` bis `032`
- **Nachgeprüft:** ja, an Theos Bildern
- **Einordnung:** Neue Funktion.
- **Status:** gewählt (29.12.2026); behoben mit #87

### Q2-15 Tab bleibt am letzten Knopf stehen
- **Art, Stufe:** Reibung, niedrig
- **Wo:** Ingrid, A10 und A11
- **Getan / Gesehen / Erwartet:** Tab am letzten Knopf bewirkte nichts mehr. Erwartet: weiter oder von vorn.
- **Beleg:** `nachpruefung`, `actions.log`
- **Nachgeprüft:** ja
- **Einordnung:** Zurück geht es mit Umschalt+Tab. Plasma gibt es vor: Tab geht zum nächsten Widget weiter und bleibt am Ende der Arbeitsfläche stehen, auch beim Taschenrechner von KDE.
- **Status:** gewählt (29.12.2026); nichts zu beheben, siehe Einordnung

## Nachtest (29.12.2026, Stand 8939903)
Neue Testpersonen haben die geänderten Stellen gespielt. Alle zehn Aufgaben erreicht, nur A9 mit Umweg.

| Aufgabe | Persona | Ausgang |
|---|---|---|
| A1, A2 | Renate | erreicht |
| A3, zwei Fotos verstecken, eines zurückholen | Renate | erreicht |
| A6, gleich beim Einrichten | Theo | erreicht |
| A8 | Theo | erreicht, mit einem Klick |
| A9 | Theo | mit Umweg: geteiltes Album für einen Moment ausgewählt |
| K2, Widget und Hintergrund | Theo | erreicht, Schlüssel nur einmal eingetragen |
| A10, A11 | Ingrid | erreicht |
| Foto verstecken und zurückholen | Ingrid | erreicht, nur mit der Tastatur |

**Behoben mit #89:** Nach „Fortsetzen“ mit der Tastatur stand das Foto noch minutenlang still (Folge von Q2-01).

Neue Beobachtungen, offen für die nächste Version:

### Q2-16 In der großen Ansicht weckt der erste Klick nur die Knöpfe
- **Art, Stufe:** Reibung, niedrig
- **Wo:** Renate, A2
- **Getan / Gesehen / Erwartet:** Zeiger auf dem X liegen gelassen, die Knöpfe blendeten aus; der Klick blendete sie nur ein. Erwartet: Er schließt.
- **Beleg:** `renate/shot-011` bis `014`
- **Nachgeprüft:** am Code
- **Status:** offen

### Q2-17 „Rückgängig“ ist mit der Tastatur kaum zu erreichen
- **Art, Stufe:** Reibung, niedrig
- **Wo:** Ingrid, Foto verstecken
- **Getan / Gesehen / Erwartet:** Der Knopf verschwand, bevor sie ihn mit Tab erreichte, und der Satz nennt nur den Rechtsklick. Erwartet: Er wartet, und der Satz nennt auch die Menütaste.
- **Beleg:** `ingrid/shot-008`, `015`
- **Nachgeprüft:** nein
- **Status:** offen

### Q2-18 Wie Alben und Menschen zusammenwirken, bleibt unklar
- **Art, Stufe:** unverständlich, niedrig
- **Wo:** Theo, A6
- **Getan / Gesehen / Erwartet:** „Nur Fotos aus deinen Alben.“ klang nach „beides zugleich“; den Satz über die Runden verstand er nicht. Erwartet: „alles aus Reisen, dazu alle mit Mara oder Theo“.
- **Beleg:** `theo/shot-004` bis `012`
- **Nachgeprüft:** ja, an Theos Bildern
- **Status:** offen

Bilder: `~/.cache/claude/immich-photo-widget-qa/runde-2-nachtest/`. Kein Fund: „Anwenden“ bleibt beim Wechsel des Hintergrund-Typs grau; das macht Plasma bei jedem Typ so.

## Nicht bestätigt
- Schlüsselfeld ohne Namen (Ingrid): Das Feld ist mit „Gib deinen Schlüssel ein.“ verknüpft; das QA-Werkzeug liest solche Verknüpfungen nicht.
- Das Mausrad bewegt die Einstellungen nicht (Theo): nicht nachgestellt, vielleicht das Werkzeug.
- Umschalt+F10 öffnet kein Menü (Ingrid): nachgestellt, die Menütaste geht aber; vermutlich Plasma, nicht geprüft.

## Nicht getestet
- Aufgabe A4 (Server nicht erreichbar) und K1.
- Eine echte Sprachausgabe, ein echter Immich-Server.

## Vorfälle (Testumgebung)
Keine. Theo und Ingrid haben etwas mehr Aktionen gebraucht als vorgesehen.
