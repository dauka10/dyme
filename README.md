# Dyme: NFC focus + goal evaluation (iOS)

```
project.yml                 XcodeGen spec → `xcodegen generate` creates Dyme.xcodeproj
Packages/DymeCore/          Pure Swift package (no UI frameworks), tested on macOS
  Evaluation/               EvaluationEngine, config, relevance scorer, ReadingTracker, ScoreHistory
  Storage/                  App Group SignalLog (JSONL per day) + ScoreStore (calendar) + GoalStore
  NFC/TagProtocol.swift     Signed dyme://tag/v1/<id>?s=<hmac> payloads, pairing
  Session/                  FocusSessionController (tap → shield → tap → record)
  EvaluationSystem.swift    record signal → re-score day → save to calendar
App/                        SwiftUI app: Today, Calendar, Reader (PDFKit), Setup
Shared/                     Code compiled into the app + extensions (selections, monitor event names)
Extensions/
  ShieldConfiguration/      Custom shield UI (shows the goal)
  ShieldAction/             Shield buttons → shieldEncounter signals; only the sticker unlocks
  DeviceActivityMonitor/    Usage thresholds → aligned/detour usage signals
docs/OPPORTUNITIES.md       Benefits, "slits", dead ends, MVP shortlist
```

## Run
```sh
brew install xcodegen && xcodegen generate
(cd Packages/DymeCore && swift test)                 # engine tests
open Dyme.xcodeproj                                  # set DEVELOPMENT_TEAM, run on a real iPhone
```
Screen Time shielding and NFC only work on a **physical device**. Distribution needs Apple's
**Family Controls (Distribution)** entitlement for the app *and each extension*. Request it early.

## Scoring (progress-only by default)
score = 100 · weighted(focus 35%, reading 30%, aligned apps 20%, shield resistance 15%)
Each component saturates (`1 − e^(−x/k)`). Reading credit = minutes × pace plausibility × goal relevance × scholarly trust.
`PenaltyMode.gentle/.strict` subtract up to 15/40 points for detours, for A/B testing the original "penalise" idea.
