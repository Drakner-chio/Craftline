# Craftline

WoW-Forever-Addon: ein **Shop für die Berufe eurer Gruppe**. Alle Rezepte, die ihr zusammen herstellen könnt, mit Icons, Kategorien und Suche, dazu Bestellungen, Mat-Preise aus deinem **Auktionshaus-Addon** und eine Seite für Crafter. Craftline merkt sich die Rezepte jedes Charakters, auch der **Twinks**, und gleicht alles mit den Spielern ab, die gerade mit dir in der Gruppe sind.

Sieht aus wie Syncline, Sideline und Paceline und übernimmt den Look von **EllesmereUI**, **ElvUI** oder dem **RestedXP-Theme**. Minimap-Button, Eintrag im Addon-Menü der Minimap und eine Einstellungsseite (*Optionen → AddOns → Craftline*).

Preise kommen aus einem dieser Addons, falls installiert: **Auctionator**, **TradeSkillMaster**, **Auctioneer**, **AHAtlas** oder **Hammerprice** (Reihenfolge in den Einstellungen wählbar). Ohne Auktionshaus-Addon merkt sich Craftline zumindest die Händlerpreise der Mats, sobald du einen Händler öffnest.

## So geht's

1. Jeder öffnet einmal pro Charakter seine Berufsfenster (und nach neuen Rezepten wieder). Craftline liest die Rezepte und merkt sie sich.
2. In der Gruppe tauschen alle mit Craftline ihre Rezepte und Bestellungen aus. Wer später dazukommt, bekommt den Stand beim Beitreten.
3. Im **Shop** etwas aussuchen, Crafter wählen, bestellen. Übergabe und Bezahlen laufen wie immer über das Handelsfenster.

## Was es kann

**Shop** – Karten mit Icon, Name, Crafter und Mat-Kosten. Kategorien (Waffen, Rüstung, Verbrauchbares, Verzauberungen, Taschen, Handwerkswaren …), Berufe, Suche, Sortierung nach Name, Bestseller oder Mat-Kosten. **Express** = der Crafter ist gerade in der Gruppe.

**Produktseite** – Crafter wählen (mit Sternen) oder „irgendwer, der es kann“ als Wunsch an alle. Mats mit Auktionspreis (oder Händlerpreis, wenn günstiger) und was du davon schon hast. Wähle **„Ich bringe die Mats“** oder **„Crafter kauft die Mats“**, Menge, Trinkgeld und eine Notiz.

**Meine Bestellungen** – Status jeder Bestellung (bestellt → angenommen → hergestellt → erhalten), stornieren, Erhalt bestätigen, 1–5 Sterne und eine kurze Rezension.

**Aufträge** – Bestellungen an dich und Wünsche an alle, die du herstellen kannst. Annehmen, ablehnen, Mats erhalten, hergestellt, übergeben. Craftline zeigt, welche Mats dir fehlen, und führt eine Einkaufsliste.

**Crafter** – alle Spieler mit ihren Charakteren, Berufen und Rezepten. Twinks stehen beim Spieler; ihre Rezepte bleiben im Shop, auch wenn er gerade seinen Main spielt. Spalte **Abklingzeiten**: lange Berufs-Abklingzeiten (Transmutieren, Mondstoff, Salzstreuer … alles ab einer Stunde) – bereit oder wie lange noch, für alle Charaktere der Gruppe.

**Abklingzeit-Meldungen** – ist eine lange Abklingzeit eines deiner Charaktere wieder bereit, gibt es Chatzeile, Ton und Schlachtzugswarnung, auch für Twinks (beim nächsten Login, wenn es in der Zwischenzeit passiert ist). Abschaltbar in den Einstellungen. Auf der Produktseite steht bei jedem Crafter, ob seine Abklingzeit für das Item bereit ist. Datenformat: `docs/cooldowns.md`.

**Handwerksverfügungen** – alle 149 Verfügungen von WoW Forever (Geselle, Experte, Fachmann) mit dem gewünschten Gegenstand, gruppiert nach dem Gebiet des Kunden (z. B. alles bei Hastings im Gebirgspass der Totenwinde). Pro Verfügung: AH-Preis der Verfügung, des Gegenstands und der Mats (falls die Gruppe ihn herstellen kann), zusammen und pro Gebiet. Filter nach Rang, Beruf, „nur was wir herstellen“, „nur meine“, Abgeschlossenes ausblenden. Jede Verfügung geht seit dem 8.12.2026 nur einmal pro Charakter: Craftline merkt sich pro Charakter, welche schon abgeschlossen sind, für wen sie noch offen sind und welche man schon hat (Taschen, Bank, Quest) – in der Liste und im Tooltip jeder Verfügung, auch im AH, damit man keine kauft, die man nicht mehr brauchen kann. Kartenpunkt zum Kunden; unbekannte Kunden lernt Craftline beim Annehmen oder Abgeben. Datenquellen: `docs/writs.md`.

**Sammellisten** – was die Gruppe sammeln will, z. B. die Mats für die T0.5-Questreihe. Mehrere Listen mit Grund, pro Zeile Menge und Grund. Craftline zählt, wie viel jeder schon hat (Taschen und Bank aller Charaktere), zeigt Auktionspreis, Mat-Kosten und wer es herstellen kann, und was der Rest noch kostet. Herstellbares lässt sich direkt beim Crafter bestellen. Eintragen per Name/Item-ID, Shift-Klick auf einen Gegenstand oder „Auf eine Sammelliste“ im Shop. Die Listen werden mit der Gruppe abgeglichen; jeder kann eintragen und ändern. **Pro Spieler**: Mengen gelten pro Spieler, man kreuzt an, wer die Sachen braucht, und die Liste rechnet zusammen. **Als Text** importieren und teilen (eine Zeile pro Gegenstand: Item-ID, Menge, Grund), Beispiel: `docs/lists/t05-teil-2-4.txt` (T0.5-Questreihe, Teil 2–4). Listen aus dem Discord-Bot kommen über die Foreverline-App ins Spiel.

## Befehle
- `/craftline` oder `/crl` – Shop öffnen/schließen
- `/crl <Suchtext>` – im Shop suchen
- Bei offenem Shop: **Shift + Linksklick** auf einen Gegenstand oder ein Rezept (z. B. im Berufsfenster) sucht ihn im Shop
- `/crl bestellungen` · `/crl auftraege` · `/crl crafter`
- `/crl cd` – Abklingzeiten aller eigenen Charaktere
- `/crl sync` – Gruppe nach Neuem fragen
- `/crl minimap` · `/crl look` · `/crl optionen` · `/crl version`

## Entwicklung
- Tests: `pip install lupa` und `python3 tests/run_tests.py` (laufen auch per GitHub Action)
- Paket bauen: `python3 tools/package.py`
- Release: Actions → Release → Version eingeben (beta/alpha = Testversion)

MIT-Lizenz.
