# PadPower

Gamepad-taugliches Paladin-Addon für **WoW Forever** (Interface 16001), gebaut für den Steam Deck.
Segen, Aura, Siegel und Zorn der Gerechtigkeit liegen auf je einem Button, den man per
Tastenbelegung auf Gamepad-Tasten legen kann – ohne Maus.

## Funktionen

- **Einstellungsmenü per Controller:** Taste „menu“ (oder `/padp menu`) öffnet eine Tabelle.
  Steuerkreuz bewegt, A wählt, B schließt, LB/RB wechselt zwischen den Seiten
  „Segen“ (Klassen × Segen, plus du selbst), „Gruppe“ (eigener Segen pro Mitspieler,
  hat Vorrang vor der Klasse; „Kl.“ = wie Klasse) und „Tank“ (Aura, Siegel, Zorn-Warnung).
  Nur außerhalb des Kampfes; beim Pull schließt es sich automatisch.
- **Alles-Taste:** jeder Druck erledigt das Nächste, was fehlt: Zorn → Aura → Segen
  (du zuerst, dann die Gruppe) → Siegel. Vor dem Pull einfach mehrmals drücken.
  Im Kampf wirkt sie nur noch das Siegel.
  Ist alles erledigt, startet ein zweiter Druck innerhalb von 3 Sekunden das **Auffrischen**:
  Zorn und alle Segen werden der Reihe nach neu gewirkt (kürzeste Restzeit zuerst).
- **Segen-Taste:** segnet bei jedem Druck das nächste Gruppenmitglied, dem dein Segen fehlt
  oder bald ausläuft. Kein Anvisieren nötig. Im Kampf geht sie die Gruppe reihum durch
  (jeder Druck = nächster Spieler mit seinem zugewiesenen Segen). Wem beim Pull ein Segen
  fehlte, kommt zuerst dran, Tote werden übersprungen. Ob jemand den Segen schon hat, kann
  das Addon im Kampf nicht sehen. Geänderte Zuweisungen gelten ab dem nächsten Kampf.
- **Zorn / Aura / Siegel:** je eine Taste; fehlender Zorn bzw. fehlende Aura leuchtet rot.
- **Segen-Übersicht** unter dem HUD: wer welchen Segen noch wie lange hat
  (grün = ok, gelb = läuft bald aus, rot = fehlt, grau = tot/offline, „weit“ = außer
  Reichweite). Fehlende stehen oben. Im Schlachtzug eine Zeile pro Klasse mit
  „gesegnet/gesamt“ und der kürzesten Restzeit. Im Kampf gilt der Stand vom Pull,
  die Restzeiten laufen weiter herunter; was du im Kampf segnest, wird sofort nachgetragen.
  Fällt ein Segen im Kampf weg (z. B. gebannt), erkennt PadPower das trotzdem: Es merkt sich
  vor dem Kampf die Kennung jedes Segen-Buffs und fragt im Kampf ab, ob er noch da ist.
  Solche Live-Angaben sind mit `*` markiert. Ein/aus: `/padp liste` oder Menü „Tank“.
- **Spec-Erkennung:** Heilig, Schutz oder Vergeltung wird aus den Talenten erkannt
  (oder fest gewählt: Menü „Tank“ → „Spec“, `/padp spec`). Zorn-Warnung und Zorn-Button
  gibt es nur in Schutz; dein eigener Segen ohne Zuweisung richtet sich nach der Spec
  (Schutz: Refugium, Heilig: Weisheit, Vergeltung: Macht).
- **Heilig (WoW Forever): Oath of Light und Light's Vigil** – zwei eigene Buttons, nur in
  Heilig und sobald du das Talent hast:
  - **Eid** zeigt, wer deinen Eid hat und wie lange noch (rot = niemand / läuft aus).
    Die Taste wirkt ihn auf den Tank, deinen Fokus oder dein Ziel (Menü „Tank“ → „Eid-Ziel“,
    oder fest per `/padp eid NAME`). Fehlt der Eid, kommt er auch in der Alles-Taste dran.
  - **Wacht** zeigt „bereit“, die Abklingzeit, oder „→ Schock“, solange sie gelegt ist und auf
    deinen Heiligen Schock wartet. Die Taste legt sie auf den Eid-Träger oder dein Ziel
    (Menü „Tank“ → „Wacht-Ziel“).
- **Keine Rettung auf Tanks:** steht eine Klasse auf Segen der Rettung, bekommen Tanks
  (Gruppenrolle Tank oder Haupttank im Schlachtzug) automatisch einen anderen Segen.
  Eine eigene Zuweisung pro Spieler gilt trotzdem.
- **Minimal-Look:** runde (oder eckige) Symbole mit weichem Schatten, Status als kleiner
  Punkt (rot = fehlt und pulsiert, gelb = zu weit, blau = Kampf-Rotation, grün = aktiv).
- **Verschieben per Touch:** Menü „Layout“ → „Verschieben“ oder `/padp move`. Dann liegt eine
  große Fläche über dem HUD: Finger drauf und ziehen, kurz antippen beendet den Modus.
  Alternativ feste Positionen (unten, Mitte, oben, links, rechts) im Menü oder per `/padp pos`.
- **Menü-Seite „Layout“** (komplett per Gamepad): Größe, Abstand, Skalierung, Anordnung
  (Zeile, Spalte, Raster), Position der Übersicht (unten, links, rechts), Form,
  Beschriftung, Deckkraft, Sichtbarkeit (immer / nur in Gruppe), im Kampf ausblenden
  und Abdunkeln, wenn nichts zu tun ist. Ausgeblendete Buttons reagieren weiter auf
  ihre Tasten. Layout-Änderungen im Kampf greifen nach dem Kampf.
- **Zuweisen-Taste:** Spieler anvisieren, Taste drücken → Segen für dessen Klasse wechselt.
  Ohne Ziel gilt es für dich selbst.
- Buttons per Touchscreen bedienbar.

## Installation

**WoWDeck (Steam Deck):** Decky → WoWDeck → „From a link“ → `https://github.com/PatrickLaabs/PadPower` eintragen.

Oder neueste ZIP herunterladen:
https://github.com/PatrickLaabs/PadPower/releases/latest/download/PadPower.zip

Im Desktop-Modus nach `Interface/AddOns` der WoW-Forever-Installation entpacken,
sodass `Interface/AddOns/PadPower/PadPower.toc` existiert.

## Tasten belegen

- Spielmenü → Tastenbelegung → AddOns → PadPower, oder
- per Chat: `/padp bind segen SHIFT-PADDUP`
  (Aktionen: `menu`, `alles`, `segen`, `zorn`, `aura`, `siegel`, `zuweisen`, `eid`, `wacht`)

## Befehle

| Befehl | Wirkung |
| --- | --- |
| `/padp status` | Zuweisungen anzeigen |
| `/padp set KLASSE SEGEN` | z. B. `/padp set WARRIOR MIGHT` (KINGS, MIGHT, WISDOM, SANC, LIGHT, SALV) |
| `/padp self SEGEN` | eigenen Segen festlegen |
| `/padp aura NAME` / `/padp seal NAME` | Zauber wie im Zauberbuch |
| `/padp tank on\|off` | Warnung bei fehlendem Zorn |
| `/padp refresh SEK` | ab welcher Restzeit neu gesegnet wird |
| `/padp liste` | Segen-Übersicht ein/aus |
| `/padp spec auto\|holy\|prot\|ret` | Spec festlegen oder automatisch erkennen |
| `/padp bind AKTION TASTE` / `unbind` / `binds` | Gamepad-Tasten verwalten |
| `/padp move` / `lock` | HUD verschieben (ziehen, antippen = fertig) / beenden |
| `/padp pos bottom\|center\|top\|left\|right` | feste Position |
| `/padp eid NAME\|auto` | Oath of Light fest auf einen Spieler |
| `/padp scale ZAHL` / `reset` | Fenster |

## Release erstellen

```sh
git tag v0.1.0
git push origin v0.1.0
```

Der Workflow `.github/workflows/release.yml` trägt die Version in die TOC ein,
baut `PadPower.zip` und hängt sie an das GitHub-Release.

## Bekannte Grenzen

- Zauber-IDs stammen aus Classic; falls Forever andere nutzt, wird auf englische Namen zurückgegriffen.
- Der moderne Client verbirgt Buff-Daten teils vor Addons – die Zorn-Warnung kann dann falsch anschlagen.
