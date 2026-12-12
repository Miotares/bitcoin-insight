# AGENTS.md – Bitcoin Insight (App-Repo)

Anweisungen für alle Coding-Agenten (Claude Code, Codex, Cursor, Copilot usw.) in diesem Repo.
Merlin entwickelt Bitcoin Insight allein und schreibt Deutsch, also antworte auf Deutsch. Code, Bezeichner, Commit-Messages und App-Texte sind Englisch.
Liegt das Repo in Merlins Projektordner, beschreibt `../AGENTS.md` den Ordner drumherum (Website, Tools, Worktrees, Aufräumregeln). Cloud-Sessions sehen nur dieses Repo, deshalb stehen alle Regeln für den App-Code hier.

**Zu Beginn jeder Aufgabe `docs/projektwissen.md` ganz lesen. Nach der Arbeit dort eintragen, was Merlin grundsätzlich entschieden hat oder was du Dauerhaftes gelernt hast** (Regeln oben in der Datei).

## Was Bitcoin Insight ist
- Native iOS-App für Bitcoin-Netzwerkstatistiken und Watch-only-Wallets, live im App Store (App-ID `6753660088`). Kein Konto, keine Analytics, kein Tracking, nie private Schlüssel.
- Tabs: Dashboard (Preis in 19 Währungen, Blockhöhe, Mempool, Fees, Difficulty, Hashrate, Halving, Lightning, Supply, Moscow Time, jede Kachel mit Detail-Chart), Explore (optional, Block-Explorer mit Live-Feed), Wallet (optional, xpub/ypub/zpub und Einzeladressen), Settings.
- Geld verdient die App nur mit einem Einmalkauf (`miotares.BitcoinWidgets.widgets.lifetime`), der die Home- und Lock-Screen-Widgets freischaltet. Alles andere ist gratis.
- Das Repo ist **öffentlich** (MIT). Alles, was hier landet, kann jeder lesen.

## Aufbau
- `BitcoinWidgets.xcodeproj`, Schemes `BitcoinWidgets` (App + Tests) und `InsightWidgetsExtension`. Einzige Abhängigkeit: swift-secp256k1 (P256K) 0.24.0, nötig für Xcode 27.1.
- `BitcoinWidgets/` = App-Target (historischer Name, bleibt so: Bundle-ID und Keychain hängen daran). `Models/`, `Services/`, `ViewModels/`, `Views/` (Charts unter `Views/Charts/`), `DesignSystem/` (`Theme.swift`, `CardStyle.swift`), `Utilities/Formatters.swift`.
- `InsightWidgets/` = Widget-Extension (WidgetKit, liest Supabase über `NetworkClient`, Daten der App über die App Group).
- `Shared/` = Code für beide Targets (`BitcoinConsensus`, `FiatCurrency`, `BackendConfig`, `AppGroup`, `HTTPClient`).
- `BitcoinInsightTests/` = Unit-Tests (Swift Testing).
- `supabase/migrations/` = kanonische Referenz des Backends, `supabase/functions/` = Edge Functions.
- `PRIVACY.md` = Datenschutzerklärung, in Settings verlinkt und Pflicht für den In-App-Kauf.
- Swift 5 mit `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`, SwiftUI, async/await + Combine, Swift Charts, StoreKit 2. MVVM.
- Identifiers: Bundle `miotares.BitcoinWidgets` (+ `.InsightWidgets`), App Group `group.miotares.BitcoinWidgets`, Deep Links `bitcoininsight://<route>`.

## Dokumente in `docs/`
| Datei | Wann lesen |
|---|---|
| `docs/projektwissen.md` | **immer zu Beginn**: Entscheidungen, Designgründe, Verworfenes |

Neues dauerhaftes Wissen oder ein neuer Prozess kommt als `docs/<bereich>-<thema>.md` (klein, mit Bindestrichen, Inhalt auf Deutsch) und bekommt hier eine Zeile. Einmalige Pläne, Audits und Reviews gehören nicht ins Repo.

## Harte Regeln (Merlin)
Diese Regeln hat Merlin festgelegt. Agenten kürzen, fassen zusammen oder überschreiben sie nie. Ändern darf sie nur Merlin oder ein Agent auf Merlins ausdrücklichen Wunsch.

**Privacy**
- xpubs, Adressen und andere Wallet-Daten gehen nie an das eigene Backend oder an Dritte, nur an mempool.space (Blockstream Esplora nur als Fallback, solange mempool.space nicht erreichbar ist). Deshalb gibt es keinen Background-Refresh von Wallets.
- Wallets liegen nur im Keychain (Update atomar), Einstellungen in UserDefaults.
- Jede neue Datenquelle oder Netzwerkanfrage: `PRIVACY.md` und `PrivacyInfo.xcprivacy` in **beiden** Targets im selben Commit anpassen.
- Hide Balances und Wallet-Lock gelten nur für die Sitzung (nie gespeichert) und sperren bei echtem `.background`. Face ID startet nur per Tap, nie automatisch. Den Lock abschalten verlangt Authentifizierung.

**Design („editorial flat“)**
- Flache Flächen über `cardSurface()`, kein Glass, kein Schatten, kein Rahmen. Farben nur Bitcoin-Orange und semantisch Grün/Rot. Hintergrund reines Schwarz, auch in Sheets. Native Large Titles, 20 pt Content-Inset. Tokens stehen in `DesignSystem/Theme.swift`.
- Animationen dezent.

**Zahlen und Texte**
- Zahlen, Währungen und Einheiten nur über die locale-aware Helfer in `Utilities/Formatters.swift` (Widgets: `WidgetFormat`). Kein `String(format:)`, keine hartcodierten Trennzeichen.
- Keine Gedankenstriche (— –) und keine Mittelpunkte (·) in UI-Texten.
- Moscow Time ist immer sats pro US-Dollar und folgt nie der gewählten Währung.

**Versionen**
- App, Widget und Tests haben immer dieselbe `MARKETING_VERSION` und `CURRENT_PROJECT_VERSION`, sonst lehnt App Store Connect ab. Deployment Target iOS 17.6 für alle Targets.
- Die Build-Nummer wird bei **jedem** Build für einen Upload hochgezählt.

**Premium**
- Der Premium-Status ist „sticky“: zurückgesetzt wird nur bei einer ausdrücklichen Revocation. Er wird in die App Group gespiegelt, damit die Widgets ihn sehen.

**Zusammenarbeit**
- Schlank bleiben: Bestehendes wiederverwenden, keine Abstraktion auf Vorrat, toter Code und ungenutzte Strings kommen raus.
- Nichts vorschlagen, was in `docs/projektwissen.md` unter „Verworfen“ steht.
- Erst umsetzen, wenn Merlin zugestimmt hat. Bei Unklarheit fragen statt raten.

## Texte und Lokalisierung
- String Catalogs: `BitcoinWidgets/Localizable.xcstrings`, `InsightWidgets/Localizable.xcstrings`, `BitcoinWidgets/InfoPlist.xcstrings`. Sprachen: en (Quelle) plus de, es, fr, pt-BR, it, ja, ko, zh-Hans, zh-Hant.
- Jeder neue UI-Text kommt im selben Commit in alle 9 Sprachen.
- View-Komponenten nehmen `LocalizedStringKey`, Model- und Fehlertexte `String(localized:)`, Zahlen und Einheiten `Text(verbatim:)`. Chart-Bereiche („1Y“, „All“) und Fee-Serien („Fast“, „Slow“) sind manuelle Catalog-Keys.
- Begriffe wie in den Store-Texten: Mempool, Hashrate und Halving bleiben in europäischen Sprachen englisch, CJK laut Store-Glossar. „Moscow Time“ und „Coinbase“ nie übersetzen. Deutsch duzen, Französisch siezen.

## Backend (Supabase)
- Nur öffentliche Markt- und Netzwerkdaten, keine Nutzerdaten. App und Widgets lesen mit dem anon key. Alle Tabellen haben RLS mit reinem SELECT, geschrieben wird nur über `SECURITY DEFINER`-Funktionen per pg_cron.
- Jede Änderung am Schema kommt als neue, nummerierte Datei nach `supabase/migrations/`. Danach die Security-Advisors prüfen.
- Die Produktionsdatenbank wird nur mit Merlins OK geändert.
- `fees_history` nur über die RPC `fees_history_series` lesen (PostgREST schneidet bei 1000 Zeilen ab).

## Bauen und testen
```bash
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
xcodebuild test -project BitcoinWidgets.xcodeproj -scheme BitcoinWidgets -configuration Debug \
  -destination 'platform=iOS Simulator,id=<UDID>' -derivedDataPath build/dd
```
- Simulator per UDID wählen (`xcrun simctl list devices`), es gibt zwei „iPhone 17 Pro“.
- Immer mit `-derivedDataPath` im eigenen Worktree oder unter `/private/tmp/bitcoin-insight-*` bauen, nie in den globalen DerivedData-Ordner.
- `xcodebuild` und Xcode schreiben die `.xcstrings` um. Diesen Churn nicht mitcommitten, wenn er nicht zur Änderung gehört.
- Nur `xcodebuild` zählt. SourceKit-Meldungen wie „Cannot find type … in scope“ sind meist Fehlalarm.
- Kauf im Simulator testen: `BitcoinWidgets/Products.storekit`.

## Prüfen vor und nach jedem Commit
- Vor dem Commit: `xcodebuild` meldet BUILD SUCCEEDED, die Tests laufen, neue Texte sind in allen Sprachen.
- Danach ein kurzes Review des eigenen Diffs (`git show`) aus mehreren Blickwinkeln: Sicherheit und Privacy, Lebenszyklus (Hintergrund, Neustart, Widgets), UX, App-Store-Regeln. Gefundenes in einem Folge-Commit beheben und Merlin in einem Satz sagen, was geprüft wurde.
- Commit-Stil: kurze Betreffzeile `Bereich: was`, im Body das Warum und eine Zeile `Verified: …`.

## Git, Branches, Releases
- `main` ist der Arbeitsbranch und liegt in Merlins Projektordner unter `BitcoinInsight/`.
- Neue Arbeit auf einem eigenen Branch. Lokal als Worktree unter `../Worktrees/<name>` (`git worktree add ../Worktrees/<name> -b <branch> main`), in Cloud-Sessions als Branch mit PR. Nach dem Merge Worktree mit `git worktree remove` und Branch löschen.
- Committen auf `main`, Pushen, Mergen und Tags nur mit Merlins OK.
- Jede App-Store-Version bekommt den annotierten Tag `vX.Y.Z` auf dem hochgeladenen Commit. Tags gehen nur vom Mac aus (der Cloud-Proxy blockt Tag-Pushes).
- Hochgeladen wird von Merlin selbst über Xcode und App Store Connect.

## Sicherheit
- Keine Geheimnisse in Code, Commits, Logs oder Chat. Der Supabase anon key ist öffentlich gedacht, der service_role key und alle Zugänge zu App Store Connect bleiben außerhalb des Repos. Taucht etwas davon im Diff auf: nicht committen und Merlin sofort sagen.
- `.mcp.json` und `.claude/` sind gitignored und bleiben es.
- Nie `rm`, `cp` oder `mv` auf einen Pfad aus einer ungeprüften Variable, immer `"${VAR:?}"`.
- Wallets in Screenshots, Tests und Beispielen nur mit bekannten öffentlichen Adressen, nie mit Merlins eigenen.
