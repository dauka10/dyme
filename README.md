# Dyme: NFC focus + goal evaluation (iOS)

**Working on this with the team? Start with [CONTRIBUTING.md](CONTRIBUTING.md).**

```
project.yml                 XcodeGen spec → `xcodegen generate` creates Dyme.xcodeproj
Packages/DymeCore/          Pure Swift package (no UI frameworks), tested on macOS
  Evaluation/               EvaluationEngine, config, relevance scorer, ReadingTracker, ScoreHistory
  Storage/                  App Group SignalLog (JSONL per day) + ScoreStore (calendar) + GoalStore
  NFC/TagProtocol.swift     Signed dyme://tag/v1/<id>?s=<hmac> payloads, pairing
  Session/                  FocusSessionController (tap → shield → tap → record)
  Scholarly/                DOI/arXiv/PMID/OpenAlex ID extraction, OpenAlex + Crossref clients, PaperVerifier
  Storage/ReadingInbox      Shared reading list + stored PDFs (share extension → app)
  EvaluationSystem.swift    record signal → re-score day → save to calendar
App/                        SwiftUI app: Today, Calendar, Reader (PDFKit), Setup
Shared/                     Code compiled into the app + extensions (selections, monitor event names)
Extensions/
  ShieldConfiguration/      Custom shield UI (shows the goal)
  ShieldAction/             Shield buttons → shieldEncounter signals; only the sticker unlocks
  ShareToDyme/              Share sheet "Send to Dyme": PDF / URL / text → verify → reading inbox
  DeviceActivityMonitor/    Usage thresholds → aligned/detour usage signals
docs/OPPORTUNITIES.md       Benefits, "slits", dead ends, MVP shortlist
```

## Run
```sh
brew install xcodegen && xcodegen generate
(cd Packages/DymeCore && swift test)                 # engine tests
cp Config/Local.example.xcconfig Config/Local.xcconfig   # your team ID for device builds
open Dyme.xcodeproj
```
Screen Time shielding and NFC only work on a **physical device**. Distribution needs Apple's
**Family Controls (Distribution)** entitlement for the app *and each extension*. Request it early.

## Scoring (progress-only by default)
score = 100 · weighted(focus 35%, reading 30%, aligned apps 20%, shield resistance 15%)
Each component saturates (`1 − e^(−x/k)`). Reading credit = minutes × pace plausibility × goal relevance × scholarly trust.
`PenaltyMode.gentle/.strict` subtract up to 15/40 points for detours, for A/B testing the original "penalise" idea.

## Paper verification (OpenAlex)
Order, cheapest first: cache → OpenAlex **singleton** lookup by DOI/arXiv/PMID/W-id (**$0**) → if OpenAlex fails or
hasn't indexed it yet: Crossref (DOIs) or the arXiv API (arXiv IDs) → OpenAlex title search (**$0.001**, accepted only at ≥0.85 title similarity). Retracted/withdrawn works (OpenAlex `is_retracted`, Crossref `updated-by`, arXiv
"withdrawn" comments), retraction notices and misses count as *unverified* (×0.7 reading credit). Works keyless; optional key: copy
`Config/Secrets.example.xcconfig` → `Config/Secrets.xcconfig`. OpenAlex's rule is "one app, one key": every install
shares the key's $1/day budget, so put a proxy in front before scaling.

## CI / TestFlight
GitHub Actions runs tests + a simulator build on every push and PR; tags `v*` ship to TestFlight.
Setup and secrets: [docs/SHIPPING.md](docs/SHIPPING.md).
Тестовое изменение от Мади
