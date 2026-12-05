# Changelog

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
- **Prime:** Crafter, die gerade in der Gruppe sind; Filter „Nur Prime“
- **Produktseite:** Crafter wählen (oder „irgendwer“ = Wunschliste), Mats mit Auctionator-Preisen und Taschen-Check, „Ich bringe die Mats“ oder „Crafter kauft die Mats“, Menge, Trinkgeld, Notiz
- **Meine Bestellungen:** Status, stornieren, Erhalt bestätigen, Sterne und Rezension
- **Aufträge (Verkäuferseite):** annehmen, ablehnen, Mats erhalten, hergestellt, übergeben; fehlende Mats und Einkaufsliste
- **Crafter:** alle Spieler mit Charakteren, Berufen und Rezeptanzahl; Twinks werden gemerkt
- **Abgleich nur in der Gruppe**, mit allen, die gerade dabei sind; Rezepte und Bestellungen bleiben gespeichert
- Gold und Gegenstände wechseln wie immer über das Handelsfenster
- Look wie Syncline/Sideline/Paceline (EllesmereUI, ElvUI, RestedXP-Theme), Minimap-Button, Addon-Menü, Einstellungsseite
