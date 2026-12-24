# Changelog

## [Unreleased]

## [0.1.0] — 2026-12-24

### English

The first version: photos from your own Immich server on the Plasma desktop, set up in three steps and usable without technical knowledge.

#### New
- Set up right in the widget: address, key, photos. Each step says what is missing, and the key is checked before it is kept.
- The key goes to KWallet, never into a file.
- Slideshow with a soft fade, or one photo a day.
- Choose what to show: recent photos, favorites, random ones, albums or people. Albums and people are picked by their picture.
- On the photo: date and place, and the people; both can be switched off.
- Buttons on the photo: back, pause, next, favorite, large view. The right-click menu also has "Don't show this photo again".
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
- Knöpfe auf dem Foto: Zurück, Pause, Weiter, Herz, große Ansicht. Im Rechtsklick-Menü gibt es auch „Dieses Foto nicht mehr zeigen“.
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
