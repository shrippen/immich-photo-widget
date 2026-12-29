# Changelog

## [Unreleased]

## [0.2.0] — 2026-12-29

### English

Your photos can be the wallpaper now, several sources mix, and photos stay when the server is away.

#### New
- **Photo wallpaper:** the same photos as the background of your desktop, a package of its own. If a widget of version 0.2.0 is set up already, one click takes over server, key and photos.
- **Mix sources:** choose several, such as people and an album; they go in turns.
- **On this day:** photos of this day in earlier years, with "6 years ago" on the photo.
- **Themes:** beach, snow, mountains, animals or a word of your own, found by Immich's search.
- **Period and season:** only the last twelve months or five years, or only photos that fit the time of year.
- **New in a shared album:** photos that reached the server in the last week come in between, with a "New" sticker.
- **Without a connection:** some of the photos shown lately stay on your computer and are shown while the server is away, after a restart, too.
- **Two upright photos side by side** on a wide widget.
- **Hidden photos** have their own window in the right-click menu: see them and bring single ones back.
- Dutch, Polish, Portuguese (Brazil), Russian and Ukrainian.

#### Improved
- Heads are no longer cut off: photos are cut around the faces Immich knows.
- The widget rests while a window is full screen; from Plasma 6.4 on also while the screen is locked and, if you like, on battery.
- A sign on the photo says that it is paused; the large view names the album.
- A refused key leads right to the field for a new one, and what you chose stays.
- The setup says more clearly how to make a key, and tells which albums are shared.
- By keyboard the photo waits while you are at its buttons, and screen readers hear more of what changed.

#### Fixed
- On Plasma 6.2 and 6.3 the setup hung at the key, because the wallet did not answer.
- Photos cropped or turned in Immich show that way.

#### Note
- "On this day" needs the right `memory.read`, and uncut heads need `face.read` (not on Immich 2). A key from 0.1.0 may lack them: add them in Immich, or make a new key.
- The kept photos lie readable in your home folder, at most 60 and 40 MB for each widget. The README says where.
- Tested so far only with a simulated Immich server, not yet with a real one.

[All changes since 0.1.0](https://github.com/shrippen/immich-photo-widget/compare/v0.1.0...v0.2.0)

### Deutsch

Deine Fotos können jetzt der Hintergrund sein, mehrere Quellen lassen sich mischen, und die Fotos bleiben, wenn der Server weg ist.

#### Neu
- **Foto-Hintergrund:** dieselben Fotos als Hintergrund deiner Arbeitsfläche, ein eigenes Paket. Ist schon ein Widget der Version 0.2.0 eingerichtet, übernimmt ein Klick Server, Schlüssel und Fotos.
- **Quellen mischen:** Wähle mehrere, etwa Menschen und ein Album; sie wechseln sich ab.
- **Heute vor Jahren:** Fotos dieses Tages aus früheren Jahren, mit „Vor 6 Jahren“ auf dem Foto.
- **Themen:** Strand, Schnee, Berge, Tiere oder ein eigenes Wort, gefunden mit der Suche von Immich.
- **Zeitraum und Jahreszeit:** nur die letzten zwölf Monate oder fünf Jahre, oder nur Fotos, die zur Jahreszeit passen.
- **Neu im geteilten Album:** Fotos, die in der letzten Woche auf den Server kamen, erscheinen zwischendurch, mit dem Aufkleber „Neu“.
- **Ohne Verbindung:** Einige der zuletzt gezeigten Fotos bleiben auf deinem Rechner und erscheinen, solange der Server weg ist, auch nach einem Neustart.
- **Zwei Hochformate nebeneinander** in einem breiten Widget.
- **Versteckte Fotos** haben ein eigenes Fenster im Rechtsklick-Menü: ansehen und einzelne zurückholen.
- Niederländisch, Polnisch, Portugiesisch (Brasilien), Russisch und Ukrainisch.

#### Verbessert
- Köpfe werden nicht mehr abgeschnitten: Fotos werden um die Gesichter geschnitten, die Immich kennt.
- Das Widget ruht, solange ein Fenster den ganzen Bildschirm füllt; ab Plasma 6.4 auch bei gesperrtem Bildschirm und auf Wunsch im Akkubetrieb.
- Ein Zeichen auf dem Foto sagt, dass es angehalten ist; die große Ansicht nennt das Album.
- Ein abgelehnter Schlüssel führt direkt zum Feld für einen neuen, und deine Auswahl bleibt.
- Die Einrichtung erklärt klarer, wie du einen Schlüssel erstellst, und sagt, welche Alben geteilt sind.
- Mit der Tastatur wartet das Foto, solange du an seinen Knöpfen bist, und Bildschirmleser hören mehr von dem, was sich ändert.

#### Behoben
- Unter Plasma 6.2 und 6.3 hing die Einrichtung beim Schlüssel, weil die Brieftasche nicht antwortete.
- In Immich zugeschnittene oder gedrehte Fotos erscheinen auch so.

#### Hinweis
- „Heute vor Jahren“ braucht das Recht `memory.read`, ganze Köpfe brauchen `face.read` (nicht bei Immich 2). Einem Schlüssel aus 0.1.0 fehlen sie vielleicht: in Immich ergänzen oder einen neuen erstellen.
- Die behaltenen Fotos liegen lesbar in deinem Benutzerordner, je Widget höchstens 60 und 40 MB. Wo, steht in der README.
- Bisher nur mit einem nachgebauten Immich-Server geprüft, noch nicht mit einem echten.

[Alle Änderungen seit 0.1.0](https://github.com/shrippen/immich-photo-widget/compare/v0.1.0...v0.2.0)

## [0.1.0] — 2026-12-24

### English

The first version: photos from your own Immich server on the Plasma desktop, set up in three steps and usable without technical knowledge.

#### New
- Set up right in the widget: address, key, photos. Each step says what is missing, and the key is checked before it is kept.
- The key goes to KWallet, never into a file.
- Slideshow with a soft fade, or one photo a day.
- Choose what to show: recent photos, favorites, random ones, albums or people. Albums and people are picked by their picture.
- On the photo: date and place, and the people; both can be switched off.
- Buttons on the photo: back, pause, next, favorite, large view. "Don't show this photo again" is in the right-click menu.
- A click shows the photo on the full screen, with a strip to browse.
- Frames: round corners, Plasma frame or passepartout.
- Everything works by keyboard, too, and is named for screen readers.
- When no photo can be shown, one plain sentence says why, with a button that helps.
- German, English, Spanish, Finnish, French, Italian, Japanese, Norwegian, Swedish and Chinese.

#### Note
- Needs Plasma 6.2 or later and an API key from Immich. Made for Immich 2 to 4, but so far tested only with a simulated server, not yet with a real one.
- For WebP pictures it needs `qt6-imageformats` (Fedora: `qt6-qtimageformats`, Debian and Ubuntu: `qt6-image-formats-plugins`); without it, such photos are skipped.
- Without a connection the widget shows the photo it has loaded; after a restart it needs the server.
- It continues Plasma-Immich-Gallery by NotDonnovan under a new id: remove the old widget, set up this one, and delete the old key in Immich, for the old widget kept it readable in a file.

### Deutsch

Die erste Version: Fotos vom eigenen Immich-Server auf dem Plasma-Desktop, in drei Schritten eingerichtet und ohne Technikwissen zu benutzen.

#### Neu
- Einrichten direkt im Widget: Adresse, Schlüssel, Fotos. Jeder Schritt sagt, was fehlt, und der Schlüssel wird geprüft, bevor er gespeichert wird.
- Der Schlüssel liegt in KWallet, nie in einer Datei.
- Diashow mit weicher Überblendung oder ein Foto am Tag.
- Wählen, was zu sehen ist: neue Fotos, Favoriten, zufällige, Alben oder Menschen. Alben und Menschen wählt man nach ihrem Bild.
- Auf dem Foto: Datum und Ort sowie die Menschen, beides lässt sich ausschalten.
- Knöpfe auf dem Foto: Zurück, Pause, Weiter, Herz, große Ansicht. „Dieses Foto nicht mehr zeigen“ steht im Rechtsklick-Menü.
- Ein Klick zeigt das Foto auf dem ganzen Bildschirm, mit einer Leiste zum Blättern.
- Rahmen: runde Ecken, Plasma-Rahmen oder Passepartout.
- Alles geht auch mit der Tastatur und ist für Bildschirmleser benannt.
- Lässt sich kein Foto zeigen, sagt ein einfacher Satz, warum, mit einem Knopf, der hilft.
- Deutsch, Englisch, Spanisch, Finnisch, Französisch, Italienisch, Japanisch, Norwegisch, Schwedisch und Chinesisch.

#### Hinweis
- Braucht Plasma 6.2 oder neuer und einen API-Schlüssel aus Immich. Gemacht für Immich 2 bis 4, bisher aber nur mit einem nachgebauten Server geprüft, noch nicht mit einem echten.
- Für WebP-Bilder braucht es `qt6-imageformats` (Fedora: `qt6-qtimageformats`, Debian und Ubuntu: `qt6-image-formats-plugins`); ohne das Paket werden solche Fotos übersprungen.
- Ohne Verbindung zeigt das Widget das zuletzt geladene Foto; nach einem Neustart braucht es den Server.
- Es setzt Plasma-Immich-Gallery von NotDonnovan unter neuer Kennung fort: altes Widget entfernen, dieses einrichten und den alten Schlüssel in Immich löschen, denn das alte Widget hatte ihn lesbar in einer Datei.
