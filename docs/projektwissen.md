# Projektwissen

Dauerhaftes Wissen über Bitcoin Insight: Grundsatz- und Designentscheidungen, warum etwas so gebaut ist, was verworfen wurde. Jeder Agent liest diese Datei zu Beginn ganz.

## Regeln für diese Datei
- **Hinein gehört** nur, was in drei Monaten noch gilt: Entscheidungen von Merlin, Gründe für ein Design, technische Grenzen, Verworfenes.
- **Nicht hinein:** Zwischenstände, Build-Nummern, Branch-Stände, To-dos, alles, was Code oder Git ohnehin zeigen. Regeln stehen in `AGENTS.md` und werden hier weder wiederholt noch aufgeweicht.
- **Ein Eintrag** ist ein Stichpunkt mit höchstens zwei Zeilen und endet mit `(JJJJ-MM-TT, Wer)`. Wer ist das Werkzeug (`Claude`, `Codex`, `Cursor` …) oder `Merlin`.
- **Pflegen statt anhängen:** Ändert sich etwas, wird der alte Eintrag ersetzt (neues Datum, neuer Wer). Überholtes wird gelöscht.
- **Nach der Arbeit** kurz prüfen: Hat Merlin etwas Grundsätzliches entschieden oder hast du etwas Dauerhaftes gelernt? Nur dann eintragen, im selben Commit wie die Arbeit.
- Das Repo ist öffentlich: keine Geheimnisse, keine privaten Daten.

## Produkt und Geschäftsmodell
- Premium ist ein einmaliger Lifetime-Kauf und schaltet nur die Widgets frei. Alles andere bleibt gratis. (2026-06-13, Merlin)
- Explore-Tab ohne Verlauf: Suchen werden nicht gespeichert, der Live-Block-Feed läuft nur bei aktivem Tab und App im Vordergrund. (2026-06-24, Merlin)
- Moscow Time ist immer sats pro US-Dollar, weil der Begriff so definiert ist. Sie folgt nie der gewählten Währung. (2026-12-07, Merlin)

## Bedienung und Design
- „Editorial flat“: flache Karten, nur Orange plus Grün/Rot, reines Schwarz. Deshalb wurden die Wallet-Farben entfernt; das Feld `colorHex` bleibt nur fürs Decoding alter Daten. (2026-06-13, Merlin)
- Fees-Chart zeigt Bucket-Mittelwerte mit Glättung statt Rohdaten, sonst entsteht ein Sägezahn. (2026-10-23, Claude)
- Lock-Screen-Widgets zeigen einen Wert, höchstens eine Zusatzzeile oder Sparkline. Stil pro Widget unter „Widget bearbeiten“: Prägnant (großer Wert, Standard, weil die alte Schrift zu klein war) oder Minimal (kleine Schrift). (2026-12-13, Merlin)
- Preis-Widgets haben eine Währung pro Widget (Standard: App-Währung) und eine abschaltbare 24h-Änderung. Die Änderung kommt für alle Währungen aus der USD-24h-Kurve, ohne neue Anfrage. (2026-12-13, Merlin)

## Daten und Technik
- Datenquellen: mempool.space primär, Blockstream Esplora nur als Wallet-Fallback, CoinGecko nur als letzter Preis-Fallback und für die 24h-Kurve, eigenes Supabase für Verläufe und Widgets. (2026-12-06, Claude)
- Währungen, die mempool.space nicht liefert, rechnet die App aus Live-USD mal FX-Verhältnis aus `price_history`. CoinGecko ist dafür zu unzuverlässig. (2026-06-24, Claude)
- `price_history` kommt aus Bitstamp-Tagesschlusskursen in USD mal EZB-Kursen. Die Lizenz von Bitstamp für kommerzielle Weitergabe ist noch nicht bestätigt. (2026-06-23, Claude)
- swift-secp256k1 muss auf 0.24.0 stehen, ältere Versionen bauen nicht mit Xcode 27.1. (2026-10-25, Claude)
- Widget-Optionen (App Intents) im iOS-26-Simulator nur mit Team-signiertem Build testen: Ad-hoc-signiert lehnt linkd die Extension ab („requiresValidBundle“), die gewählte Option kommt nie an und das Widget zeigt den Standard. Auf Geräten und mit iOS-27-Simulatoren tritt das nicht auf. (2026-12-13, Claude)
- Bewusst nicht gemacht: Umbenennung von `BitcoinWidgets` in `BitcoinInsight` (Bundle-ID und Keychain hängen daran) und Umstieg auf `@Observable`. (2026-12-06, Merlin)

## Verworfen (nicht erneut vorschlagen)
- „Connect your Node“ (eigene Node anbinden). (2026-06, Merlin)
- Wallet-Farben. (2026-06-13, Merlin)
- DEBUG-Schalter, der Premium erzwingt. (2026-06-16, Merlin)
