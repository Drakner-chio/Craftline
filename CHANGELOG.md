# Changelog

## 0.2.0-beta8 – 2026-12-08

- Preis-Schnappschuss für foreverline.de um Gegenstands-Details erweitert: Seltenheit (`q`), Gegenstandsstufe (`lvl`), benötigte Stufe (`req`), Klasse und Unterklasse (`cls`, `sub`) und bei Ausrüstung der Platz (`slot`, z. B. `INVTYPE_CHEST`). Damit kann die Shop-Seite nach Seltenheit filtern und Waffen, Rüstung und Taschen einsortieren. Die bisherigen Felder bleiben unverändert.

## 0.2.0-beta7 – 2026-12-07

- Alte Rezeptdefinitionen aus 0.1/0.2-beta2 (Schlüssel `e<Rezept-ID>`, auf die kein Charakter mehr verweist) werden beim Laden entfernt – macht `Craftline.lua` deutlich kleiner
- Preis-Schnappschuss: nur noch Mats und Gegenstände von Rezepten, die ein bekannter Charakter kann; Preise in ganzen Kupfer (Händlerpreise kamen teils mit Nachkomma)

## 0.2.0-beta6 – 2026-12-07

- **Preis-Schnappschuss für foreverline.de:** Craftline speichert für alle Mats aller bekannten Rezepte und alle hergestellten Gegenstände Name, Icon, Auktions- und Händlerpreis und den Zeitpunkt des Preises in `CraftlineDB.items` (Format `[itemID] = { n, i, ah, v, t }`), dazu die Client-Sprache in `CraftlineDB.locale`. Aktualisiert beim Öffnen des Shops (höchstens alle 10 Minuten) und beim Ausloggen; hat Auctionator gerade keinen Preis, bleibt der alte. Nur lokal, wird nicht mit der Gruppe geteilt.

## 0.2.0-beta5 – 2026-12-06

- **Neue Produktbilder:** kein helles Bildfeld mehr. Das Icon steht in Originalgröße auf der Karte, mit weichem Lichtschein und dünnem Rahmen in der Seltenheitsfarbe (Verbreitet und Schlecht in ruhigem Grau). Produktseite und „Kunden bestellten auch“ genauso.

## 0.2.0-beta4 – 2026-12-06

Neue Filter in der Seitenleiste (scrollt mit dem Mausrad):
- **Seltenheit** (mehrere wählbar, Namen und Farben aus dem Spiel)
- **Benötigte Stufe** von–bis, dazu „Bis meine Stufe“
- **Typ** passend zur Ansicht, z. B. Stoff/Leder/Kette/Platte oder Waffenarten
- **Mat-Kosten bis** (z. B. „5g“)
- **Mats in den Taschen**: nur, wofür du alle Mats hast (Taschen und Bank)
- **Filter zurücksetzen** (Kategorie und Suche bleiben)
- **Crafter**: nur was ein bestimmter Spieler herstellen kann (mit Anzahl, • = gerade in der Gruppe)
- **Platz**: Kopf, Schultern, Brust (Roben zählen dazu), Hände … in Körper-Reihenfolge
- **Kann ich tragen**: Waffen- und Rüstungsarten deiner Klasse (Kette/Platte ab Stufe 40) und Gegenstände bis zu deiner Stufe
- Kann ein Spieler etwas mit Main und Twink herstellen, steht er nur einmal da (mit dem Charakter, auf dem er gerade spielt) – vorher doppelt und „+1“ auf der Karte

## 0.2.0-beta3 – 2026-12-05

- Größere Bilder: Karten 84 statt 56 Pixel, Produktfenster 168 statt 110
- Kopfleiste: Untertitel unter dem Logo überschneidet das Suchfeld nicht mehr
- **ESC:** schließt zuerst die Produktseite, beim nächsten Mal den Shop
- **Shift + Linksklick** auf einen Gegenstand oder ein Rezept (Berufsfenster, Taschen …) setzt bei offenem Shop den Namen in die Shop-Suche
- Mats im Produktfenster: eigene Anzahl direkt hinter dem Namen, Preis in eigener Spalte (überlappte vorher)

## 0.2.0-beta2 – 2026-12-05

- **Bilder und Namen der Gegenstände:** Craftline las im modernen Client das falsche Feld (`productItemID` statt `outputItemID`) und hielt jedes Rezept für eine Verzauberung ohne Gegenstand – deshalb Rezeptsymbole (blaues Siegel, „W“) und Rezeptnamen wie „Bronze verhütten“ statt Bild und Name des Gegenstands. Jetzt mit Item-Bild, Item-Name und richtiger Kategorie. Beim nächsten Öffnen des Berufsfensters werden die alten Einträge ersetzt.
- „Kannst du selbst herstellen“ ohne Namen, wenn es der aktuelle Charakter ist
- Mouseover in Kategorieleiste und Kopfleiste verdeckt den Text nicht mehr
- **Besser lesbar:** Craftlines Fenster sind jetzt immer deckend (vorher übernahmen sie die Transparenz von EllesmereUI/ElvUI); Gold- und Blau-Buttons mit klarer dunkler Schrift ohne Umrandung
- Fenster liegen jetzt über Aktionsleisten, Wegpunkten und Einheitenfenstern (Ebene HIGH, Produktfenster darüber, Rezension ganz oben); ein Klick holt ein Fenster nach vorn
- Häkchen bei den Filtern und das Minus beim Produkt als Spielgrafik bzw. normales Zeichen (WoWs Schrift kannte die Zeichen nicht und zeigte „?“)

## 0.2.0 – 2026-12-05

Neuer Look im Stil eines Online-Shops (eigene Farben, keine fremden Marken).

- **Kopfleiste** mit Logo, großem Suchfeld, „Hallo, <Name> – Meine Bestellungen“, Aufträge, Crafter und **Warenkorb** mit Anzahl
- **Kategorieleiste** unter der Kopfleiste
- **Produktkarten** mit hellem Bildfeld, Sternen, Preis, Lieferzeile und „Bestseller“-Band
- **Filter** links: Berufe, Kundenbewertung (4 Sterne & mehr), Verfügbarkeit (Nur Express, Nur meine); Ergebniszeile „1–8 von N Ergebnissen für …“; Sortierung nach Bestseller, Bewertung, Mat-Kosten, Name
- **Produktseite** mit großem Bild, Bewertung, Bestseller-Rang, Crafter-Auswahl, Mats und **Kaufbox** (Preis, Lieferung, Menge, Mats-Modus, Trinkgeld, Notiz, „In den Warenkorb“, „Jetzt bestellen“)
- **„Kunden, die das bestellt haben, bestellten auch“**
- **Warenkorb** mit Zwischensumme und „Zur Kasse gehen“ (macht aus jeder Zeile eine Bestellung)
- **Lieferstatus-Leiste** bei Meine Bestellungen: Bestellt → Angenommen → Hergestellt → Erhalten
- „Prime“ heißt jetzt **Express** (Crafter ist gerade in deiner Gruppe)

## 0.1.0-beta2 – 2026-12-05

- **Fehler behoben:** `Attempt to register unknown event "TRADE_SKILL_UPDATE"`. WoW Forever nutzt das moderne Berufsfenster; der Fehler brach die Anmeldung der Ereignisse ab, dadurch liefen weder Scan noch Gruppen-Abgleich. Craftline meldet jetzt nur Ereignisse an, die der Client kennt.
- **Berufe lesen im modernen Client** über `C_TradeSkillUI` (gelernte Rezepte, Mats, Verzauberungen ohne Gegenstand). Fremde (verlinkte), Gilden- und NPC-Berufsfenster werden nicht gelesen.
- Gegenstände, Zauber und Taschenanzahl über `C_Item`/`C_Spell` (mit Rückfall auf die alten Funktionen)
- **Neu: „Nur meine“** im Shop – nur was deine eigenen Charaktere (inkl. Twinks) herstellen können
- Im Produktfenster steht, wenn du es selbst herstellen kannst
- Der Shop funktioniert auch ohne Gruppe mit allem, was Craftline sich gemerkt hat; Bestellungen ohne Gruppe werden beim nächsten Gruppen-Abgleich verschickt
- Neuer Beruf: Inschriftenkunde

## 0.1.0 – 2026-12-05

Erste Version.

- **Shop** mit allen Rezepten, die die Gruppe zusammen herstellen kann: Icons, Kategorien, Berufe, Suche, Sortierung nach Name, Bestseller oder Mat-Kosten
- **Express:** Crafter, die gerade in der Gruppe sind; Filter „Nur Express“
- **Produktseite:** Crafter wählen (oder „irgendwer“ = Wunschliste), Mats mit Auctionator-Preisen und Taschen-Check, „Ich bringe die Mats“ oder „Crafter kauft die Mats“, Menge, Trinkgeld, Notiz
- **Meine Bestellungen:** Status, stornieren, Erhalt bestätigen, Sterne und Rezension
- **Aufträge (Verkäuferseite):** annehmen, ablehnen, Mats erhalten, hergestellt, übergeben; fehlende Mats und Einkaufsliste
- **Crafter:** alle Spieler mit Charakteren, Berufen und Rezeptanzahl; Twinks werden gemerkt
- **Abgleich nur in der Gruppe**, mit allen, die gerade dabei sind; Rezepte und Bestellungen bleiben gespeichert
- Gold und Gegenstände wechseln wie immer über das Handelsfenster
- Look wie Syncline/Sideline/Paceline (EllesmereUI, ElvUI, RestedXP-Theme), Minimap-Button, Addon-Menü, Einstellungsseite
