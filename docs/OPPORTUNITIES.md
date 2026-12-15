# Dyme: Benefits, Slits, Dead Ends

> **15 Dec 2026:** Dyme now targets **families** (parents buy a family plan, for their children and themselves), not schools or universities. Sections about institutions (1.3, the B2B2C line in 1.4) are kept as research only. See [FAMILY.md](FAMILY.md).

Status: research draft, December 2026. Sources are listed inline and in the appendix. Anything not confirmed by a primary or near-primary source is marked **(unverified)**. Apple Developer Forum threads are developer reports, not official policy. Treat them as strong hints only.

Dyme recap: an NFC tap starts or ends a Focus Session. The session shields "Detour" apps via FamilyControls, ManagedSettings and DeviceActivity, with ShieldConfiguration and ShieldAction extensions. A progress-only Evaluation engine scores each day against a user goal and stores the score in a calendar.

---

## 1. Benefits

### 1.1 For users (students, researchers, knowledge workers)
- **Physical commitment device:** the tap is a deliberate act. It is harder to undo on a whim than a toggle, much like Brick, the NFC puck that reviewers credit with cutting their screen time ([Tom's Guide](https://www.tomsguide.com/phones/brick-review), [Irish Times](https://www.irishtimes.com/technology/consumer-tech/review/2025/11/13/brick-review-this-simple-device-helped-me-halve-my-screen-time)).
- **Place-anchored habits:** stickers on a desk, library carrel or lab bench tie "work mode" to a location (cue-based habit formation).
- **Goal-relative scoring:** the score measures progress toward *your* goal (e.g. "finish thesis"), not generic screen-time guilt.
- **Progress-only, no penalties:** no lost points, so a bad day does not pull you into an abstinence-violation spiral.
- **Calendar of streak-free progress:** a visible record of aligned days without fragile streak mechanics.
- **Fewer self-interruptions:** in Gloria Mark's field study, interrupted work took about 23 minutes to resume, and about 44% of interruptions were self-initiated ([Gallup interview](https://news.gallup.com/businessjournal/23146/too-many-interruptions-work.aspx)).
- **Reading time for papers:** an in-app reader turns "I read 3 papers" into a measured signal.
- **Low friction:** one tap instead of configuring Focus modes or Screen Time each time.
- **Selective blocking:** only the Detour apps are shielded. Messaging, maps, 2FA and so on stay available.
- **Honest self-knowledge:** an on-device report shows time spent in Detour apps against aligned work.
- **Research workflow hub:** one place to import, read, verify (DOI) and log papers.
- **Lock Screen and Dynamic Island timer:** an ambient, glanceable signal that a session is running.
- **Works offline:** NFC, shielding and on-device ML need no network.
- **Privacy by design:** usage data stays on the device, which is a selling point for privacy-conscious academics.

### 1.2 Wellbeing
- Less doomscrolling and less exposure to the infinite feed.
- Better sleep hygiene when an "evening session" shields Detour apps, with optional HealthKit sleep context.
- A sense of agency: the user chooses when to tap, so control feels self-authored rather than imposed.
- A positive reinforcement loop (self-determination theory: competence and autonomy) instead of shame.
- Mindful transitions: the tap ritual is a micro-pause between contexts.
- Can log State of Mind (HealthKit, iOS 18+) to link mood with focus, with the user's consent ([WWDC24 10109](https://developer.apple.com/videos/play/wwdc2024/10109/)).
- Less phone-checking anxiety (FOMO), because the boundary is explicit and temporary.
- Caveat on evidence: the "mere presence of a phone drains cognition" result (Ward et al., 2017) [failed a preregistered replication](https://pubmed.ncbi.nlm.nih.gov/36007374/). Do not market that claim.

### 1.3 Institutions and universities
- **Library and study-space programs:** stickers in carrels, with branded "focus zones".
- **Student-success and retention initiatives:** a cheap, scalable digital-wellbeing intervention.
- **Exam-period campaigns:** finals-week focus challenges (opt-in, aggregate only, see the CloudKit note).
- **Supervisor-student alignment:** goal-relative progress reports that the *student* chooses to share (exported by the user, not Screen Time data).
- **Research-integrity tooling:** DOI-verified reading logs for literature reviews.
- **Counselling and wellbeing services:** a non-clinical self-help tool to refer students to.
- **Grant and pilot friendliness:** a privacy-preserving design makes ethics review (IRB) easier.
- **Managed-device fleets:** on supervised iPads, schools can add MDM-only capabilities (e.g. content filters, see Slits).
- **Corporate L&D (learning and development):** deep-work programs for knowledge workers.

### 1.4 Business
- **Hardware plus subscription:** NFC stickers are cheap to make and keep their price, and they lock in users. Brick sells a $59 puck. Unpluq sells a tag plus a subscription ([pausegadget comparison](https://pausegadget.com/brick-vs-unpluq-vs-bloom/)).
- **Differentiator:** competitors such as Brick, Unpluq and Opal block apps. None scores *goal-aligned progress* with an owned reading signal.
- **B2B2C channel:** universities and libraries buy sticker packs and seats.
- **Academic niche:** a reader, DOI verification and reference-manager import give researchers a clear reason to pick Dyme.
- **Low server costs:** scoring runs on-device, and Foundation Models has no inference cost ([Apple Newsroom](https://www.apple.com/newsroom/2025/09/apples-foundation-models-framework-unlocks-new-intelligent-app-experiences/)).
- **Privacy marketing:** "Your screen time never leaves your phone" is a credible claim because the platform enforces it.
- **Viral object:** a physical sticker is visible and giftable, which works as word of mouth.
- **Expansion surfaces:** widgets, Watch, Mac and a browser extension each add retention touchpoints.
- **Data moat (derived, compliant):** aggregate, user-consented reading metadata, never Screen Time data.

### 1.5 Technical advantages of the iOS-native approach
- **System-level shielding:** ManagedSettings shields are enforced by the OS and are hard to bypass, unlike VPN or overlay hacks.
- **Opaque tokens:** users get privacy guarantees and we carry less liability.
- **No server needed for blocking:** DeviceActivity schedules and thresholds run even when the app is killed.
- **Custom shield UI:** a ShieldConfiguration extension shows on-brand, motivational shield screens.
- **Shield button handling:** a ShieldAction extension handles the shield's buttons (e.g. "Close" or "Unlock 1 minute").
- **Background NFC:** on iPhone XS and later, a universal-link tag can launch Dyme without opening the app first ([Apple docs](https://developer.apple.com/documentation/corenfc/adding-support-for-background-tag-reading)).
- **App Intents:** one intent powers Shortcuts, Siri, Spotlight, widgets, Controls and the Action button.
- **On-device LLM:** Foundation Models runs offline at no cost per call (iOS 26, Apple Intelligence devices).
- **SwiftUI everywhere:** the app, widgets, Live Activities, Watch and the Mac share code.
- **Opaque App Store distribution:** the Family Controls *distribution* entitlement is a moat. It is gated by Apple ([forum DTS answer](https://developer.apple.com/forums/thread/815372)).
- **Individual authorization:** since iOS 16, a person can authorize Screen Time for themselves, with no Family Sharing parent needed (unverified exact version; widely documented as iOS 16).

---

## 2. Slits

Legitimate gaps where Dyme can get signals or capabilities despite platform limits.

Legend: **Risk** = App Store / Play policy risk (Low/Med/High). **Effort** = S (days), M (1-3 weeks), L (more than 3 weeks).

### 2.1 Table

| # | Slit | What it unlocks | Signal / score it feeds | Risk | Effort |
|---|------|-----------------|-------------------------|------|--------|
| 1 | **In-app PDF reader (PDFKit)** | Full ownership of reading: page dwell, scroll velocity, pages read, highlights, annotations | `readingMinutes`, `pagesRead`, `deepReadRatio` (dwell is within plausible words-per-minute bounds), highlights count | Low | M |
| 2 | **arXiv / DOI / URL importer** into the reader | Paste or share a DOI or arXiv ID, fetch open-access PDF and metadata | Verified "paper read" events, plus a goal-relevance score | Low | S-M |
| 3 | **Paper verification APIs**: OpenAlex, Crossref, Semantic Scholar | Confirms that a DOI exists and gets title, abstract, concepts and citations ([OpenAlex docs](https://developers.openalex.org/api-reference/works/get-a-single-work)) | Paper-authenticity flag, topic vector for relevance | Low | S |
| 4 | **In-app research browser (WKWebView)** | A browser we own: URL, time on page, scroll, text (our own view) | Aligned-web-reading minutes, relevance of each page | Low (must not mimic Safari or bypass shields) | M |
| 5 | **Safari Web Extension (iOS)** | With per-site or all-sites user permission, sees URLs and DOM of pages in Safari ([Apple: website access](https://developer.apple.com/documentation/safariservices/adjusting-website-access-permissions)) | Aligned-web minutes, auto-capture of papers read in Safari, optional in-page "nudge" overlay on Detour sites | Med (must disclose data use; many users won't grant "all websites") | M-L |
| 6 | **WebDomain shielding** (`ShieldSettings.webDomains`, `webDomainCategories`) | Shields Detour *websites* in Safari, not only apps ([Apple docs](https://developer.apple.com/documentation/managedsettings/shieldsettings/webdomains-swift.property)) | Session integrity (sites covered), events from a ShieldConfiguration extension | Low | S |
| 7 | **DeviceActivityMonitor threshold events** | Callbacks when time in selected (opaque) apps or domains crosses N minutes, or when an interval starts or ends | Coarse "Detour minutes exceeded" flags, session start/end bookkeeping | Low (on-device only) | M |
| 8 | **DeviceActivityReport extension** | Renders real per-app usage *inside* our UI, in a sandbox that can't export it ([forum](https://developer.apple.com/forums/thread/818297)) | On-device display of the score's context ("aligned vs Detour time"). Cannot feed back into stored scores | Low | M |
| 9 | **ShieldConfiguration + ShieldAction extensions** | Custom shield copy and buttons, counts of shield hits (as far as the extension can persist them) | `resistedTemptations` count (positive framing: "you chose focus 7 times") | Low | S |
| 10 | **Background NFC tag reading + universal link** | Tap to start a session without opening the app first. Tag ID/payload arrives as `NSUserActivity` ([Apple](https://developer.apple.com/documentation/corenfc/adding-support-for-background-tag-reading)) | Session start/end, *location context* (which sticker: desk, library, lab) | Low | S |
| 11 | **Signed NDEF payload** (HMAC/Ed25519 in the URL record) | Tamper-resistant tags. Ties a tag to a user or institution | Trust weight of the session ("institution-verified focus zone") | Low | S |
| 12 | **App Clip invoked by NFC** | First tap on a library sticker launches a lightweight clip without installing the app (unverified for this flow, but App Clips support NFC invocation) | Acquisition funnel, institution attribution | Low | M |
| 13 | **App Intents + Shortcuts personal automations** ("App is opened" / "App is closed", Run Immediately since iOS 17) | User-built trigger when a specific app opens. one sec uses this pattern ([one sec setup](https://feedback.one-sec.app/help/articles/3470183), [Cassinelli](https://matthewcassinelli.com/sirishortcuts/automations)) | Intent-level "Detour opened" event *with app identity* (the user chose the app). Pause or mindful-delay screen | Med (Apple tolerates it, but setup is manual, one automation per app) | S-M |
| 14 | **Focus Filters (`SetFocusFilterIntent`)** | Dyme reacts when the user's system Focus (e.g. "Work") turns on: auto-start a session, filter content ([Apple](https://developer.apple.com/documentation/appintents/setfocusfilterintent)) | Session auto-start, aligned-context flag | Low (known iOS 18 beta bugs) | S |
| 15 | **Focus status (`INFocusStatusCenter`)** | Read whether *any* Focus is on (boolean only, with permission) (unverified detail: requires Communication Notifications capability) | Context flag for scoring | Low | S |
| 16 | **Live Activities + Dynamic Island** | Session timer on the Lock Screen and Island. Up to 8 h active ([forum DTS](https://developer.apple.com/forums/thread/797676)) | Engagement, session adherence | Low | S |
| 17 | **Widgets (Home, Lock Screen, StandBy) + Control Center controls (iOS 18)** | Glanceable score, one-tap start/stop via intent | Retention. Manual session start (lower trust weight than NFC) | Low | S |
| 18 | **Action button / Siri / Spotlight** via App Intents | Hardware or voice start/stop | Session events | Low | S |
| 19 | **AlarmKit (iOS 26)** | Prominent session-end or break alarms that break through silent mode (unverified API scope) | Session completion | Low | S |
| 20 | **Share Extension: "Send to Dyme"** | From any app (Safari, Mail, Scholar web, Kindle notes), send URL, PDF or text into Dyme | Reading queue, "captured research" events, relevance classification | Low | S-M |
| 21 | **Action Extension** | "Open in Dyme Reader" or "Log as read" directly in the share sheet, in place (operates on the provided item) | Same as #20, plus faster reading starts | Low | S |
| 22 | **Files / document picker with security-scoped bookmarks** | User grants a folder or file (e.g. `thesis.docx` in iCloud Drive). Dyme can read modification dates and size or word count of *that* file | `writingProgress` (words added today). A strong aligned-work signal | Low | M |
| 23 | **Writing-tool APIs**: Google Drive/Docs revisions, GitHub commits, Notion API, Overleaf (no official API, unverified, Git bridge only) | OAuth-scoped activity on the user's own documents and repos | `writingProgress`, `codeCommits`, `notesCreated` | Low | M each |
| 24 | **Reference managers**: Zotero Web API v3 (items, annotations via `itemType=annotation`), Mendeley API, Readwise API | Import library, annotations and highlights ([Zotero](https://www.zotero.org/support/dev/web_api/v3/basics)) | Papers added, highlights per day, "annotated reading" | Low | M |
| 25 | **On-device ML: Foundation Models / Core ML / NaturalLanguage embeddings** | Classify a page, paper or share-sheet item against the goal, all offline. Can also generate a short comprehension check | `relevanceScore` (0-1) that multiplies reading minutes. Quiz-based "deep read" bonus | Low (Apple Intelligence devices only, iPhone 15 Pro and later, unverified list) | M |
| 26 | **HealthKit: sleep, mindful minutes, State of Mind** | Read sleep duration, write mindful minutes for sessions, log mood ([WWDC24](https://developer.apple.com/videos/play/wwdc2024/10109/)) | Context (no penalty): "well-rested bonus", wellbeing trend, mood vs focus correlation | Low (HealthKit data may not go to ads or data brokers) | M |
| 27 | **EventKit Calendar** | Read focus blocks and lectures. Write completed sessions as events (full access or write-only access, iOS 17+) | Planned vs done, auto-schedule DeviceActivity intervals | Low | S-M |
| 28 | **Core Motion (phone stationary / face-down)** during a session | Detects the phone *not being handled* while the app is active or a session is running (limited in background, unverified for long background periods) | `untouchedMinutes` bonus | Low | M |
| 29 | **Core Location region monitoring / iBeacon** | Arrive at library, lab or office, then prompt or auto-arm a session | Context, location weighting | Med (location justification needed) | M |
| 30 | **VisionKit DataScanner (ISBN) + Open Library / Crossref** | Log *physical* books. OCR of a page as a "reading proof" | Offline reading minutes (self-report with verification) | Low | S-M |
| 31 | **PencilKit / PDF annotations** | Handwritten notes in our reader | Active-reading signal | Low | S |
| 32 | **Sign in with Apple** | Private-relay identity, no password, institution-agnostic | Account for sync and B2B seats (not a signal) | Low | S |
| 33 | **CloudKit sync of *derived* scores** | Multi-device calendar, opt-in leaderboard or institution dashboards | Daily score sync | **Med-High** (compliance unclear: forum asked whether abstracted scores from DeviceActivity may leave the device, and Apple gave no ruling ([thread](https://developer.apple.com/forums/thread/837242)). Safe only for scores derived from *our own* signals: reader, NFC, intents) | M |
| 34 | **Journaling Suggestions framework** (iOS 17.2+) | User-picked moments (workouts, places, media) shared into Dyme reflections (unverified relevance) | Reflection / wellbeing notes | Low | S |
| 35 | **Apple Watch app + complications** | Wrist timer, haptic break cues, start/stop via intent | Session adherence | Low | M |
| 36 | **macOS companion (Mac Catalyst / native)** | On the Mac, frontmost app via `NSWorkspace`. Screen Time APIs on macOS are partial (unverified) | Desktop aligned-app minutes (Mac apps not opaque-tokenized) | Low-Med | L |
| 37 | **Desktop browser extension (Chrome/Firefox/Safari macOS)** | Full URL and time on site on laptops, where most thesis work happens | Aligned-web minutes, paper detection | Low-Med (store review, disclosure) | M |
| 38 | **MDM / supervised devices (institution-owned iPads)** | `NEFilterDataProvider` content filters and app restrictions, *only* on supervised devices ([forum DTS](https://developer.apple.com/forums/thread/815372)) | Institution-grade web filtering in study labs | Low for MDM route, n/a for consumer | L |
| 39 | **Android: UsageStatsManager** (`PACKAGE_USAGE_STATS`, user grants in Settings) | Per-app foreground time with package names, which is *more* than iOS gives ([Android ref](https://developer.android.com/reference/android/app/usage/UsageStatsManager)) | Detour minutes by app (Android only) | Med (Play policy for usage access needs checking, unverified) | M |
| 40 | **Android: AccessibilityService (non-accessibility-tool path)** | App-launch detection and blocking overlays | Blocking on Android | **High** (declaration and prominent disclosure required. Wellbeing use is reviewed strictly ([Play policy](https://support.google.com/googleplay/android-developer/answer/10964491))) | M |
| 41 | **Android: Health Connect + NFC foreground dispatch / HCE** | Sleep and mindfulness. Same NFC sticker flow | Same as #10 and #26 | Low | M |
| 42 | **Local notifications on session milestones** (from the app or Monitor extension) | Positive nudges ("45 min aligned!"). Reliability from extensions is mixed ([forum](https://developer.apple.com/forums/thread/767136)) | Engagement | Low | S |
| 43 | **Self-report check-ins** (end-of-session "what did you do?") | Fills gaps where no API sees the work (e.g. lab bench, handwriting) | Self-reported aligned minutes, weighted lower than measured signals | Low | S |

### 2.2 Notes

1. **The reader is the core slit.** It is the only place where we see *content plus behaviour* with no platform restrictions. Combine PDFKit page-change notifications, visible-rect dwell time, and a pace sanity check (about 100-400 wpm for technical text, unverified bounds, calibrate per user) to separate deep reading from skimming. A progress-only design means skimming earns *less*, never negative.
2. **Trust weighting.** Not all signals are equal. A suggested hierarchy: NFC-verified session plus measured reader activity > Share/Action-extension captures > intent or widget starts > self-report. The score stays positive. Weight only changes how much is *added*.
3. **Opaque-token workaround via Shortcuts (#13).** The user explicitly names the app in their own automation, so Dyme learns "Instagram opened" without breaking token opacity. It is manual (one automation per app), and users can delete it at any time. Treat it as an optional "power user" signal, never as a requirement.
4. **DeviceActivity extensions are leaky in only one direction.** The Report extension can *read* App Group data but cannot write or make network calls ([forum 818297](https://developer.apple.com/forums/thread/818297)). The Monitor extension is less restricted, but reports conflict on App Group writes and network calls (there is a reported ~6 MB memory limit) ([forum 767136](https://developer.apple.com/forums/thread/767136)). Write only minimal flags (e.g. `thresholdHit: Date`) from the Monitor and test on current iOS. Some iOS 26 threads report premature or unreliable `eventDidReachThreshold` callbacks ([forum 840907](https://developer.apple.com/forums/thread/840907)).
5. **WebDomain tokens:** you cannot construct `WebDomainToken`s from URLs. They come from `FamilyActivityPicker` ([forum 735923](https://developer.apple.com/forums/thread/735923)). Shielding Safari itself as an app via bundle ID reportedly returned nil for one developer ([forum 726226](https://developer.apple.com/forums/thread/726226)).
6. **Safari Web Extension (#5):** it is our best cross-site URL signal on iOS, but the user must grant host access. "Always for all websites" is possible but is an explicit user choice ([forum 701660](https://developer.apple.com/forums/thread/701660)). Request narrow scopes first (scholar domains, arXiv, publisher sites). Process content locally and disclose clearly in the privacy label.
7. **CloudKit (#33):** keep two buckets. (a) *Dyme-owned signals* (reader, NFC, intents, HealthKit with consent, Zotero): fine to sync, subject to HealthKit rules. (b) *Anything derived from DeviceActivity/FamilyControls*: keep on-device unless App Review explicitly confirms. Apple DTS pointed developers to App Review appointments for this question ([thread 837242](https://developer.apple.com/forums/thread/837242)). The Family Controls entitlement request also asks whether usage data is shared beyond the user ([forum 791393](https://developer.apple.com/forums/thread/791393)).
8. **Live Activities:** about 8 h of active updates, then up to 4 h of stale Lock Screen display. For long sessions, end and restart the activity, or show "8h+" ([forum 797676](https://developer.apple.com/forums/thread/797676)).
9. **Background NFC:** universal links only, not custom schemes. It needs the phone unlocked once after boot and is inactive while the camera or Wallet is in use ([Apple Tech Talk 702](https://developer.apple.com/videos/play/tech-talks/702)). Put the signature in the URL query so the payload is self-contained.
10. **Foundation Models:** availability depends on the device and on the user enabling Apple Intelligence. Fall back to `NLEmbedding` sentence similarity (NaturalLanguage framework) against the goal text on older devices.
11. **Google Scholar has no official API.** Use OpenAlex, Crossref and Semantic Scholar for verification (see Dead ends).
12. **Android parity:** Android gives *more* usage visibility (UsageStatsManager) but *weaker* blocking without Accessibility. Brick's Android version reportedly relies on the accessibility service ([Tom's Guide](https://www.tomsguide.com/phones/brick-review)). Plan Android as "usage-aware plus soft blocking" first.

---

## 3. Dead ends

Things that look possible but are not allowed or not technically possible.

- **Reading Instagram's, TikTok's or YouTube's UI on iOS** (detecting Reels vs DMs). No API exists. Apps are sandboxed. Blocking only Reels on iOS is impossible.
- **Exporting Screen Time / DeviceActivityReport data** to our server, App Group or analytics. Blocked by sandbox design ([forum 818297](https://developer.apple.com/forums/thread/818297), [forum 809823](https://developer.apple.com/forums/thread/809823)).
- **Resolving ApplicationTokens to bundle IDs or names** outside Apple-rendered views (`Label(token)`). Tokens are opaque by design.
- **Constructing WebDomainTokens from arbitrary URLs.** They are picker-only ([forum 735923](https://developer.apple.com/forums/thread/735923)).
- **Reading Safari history or Screen Time "web history"** from an app. No public API. Screen Time's website limits (Content and Privacy Restrictions) are user settings with no developer API (unverified absence, but no API is documented).
- **Network content filter (`NEFilterDataProvider`) on consumer, unsupervised iPhones.** It requires supervision or MDM, even with the Family Controls entitlement ([forum 815372](https://developer.apple.com/forums/thread/815372), [forum 827228](https://developer.apple.com/forums/thread/827228)).
- **VPN / DNS "sinkhole" tricks to infer app usage.** A local VPN used for tracking rather than networking risks rejection under App Review 5.4 (unverified as applied to this case). NEDNSSettingsManager can do DNS-level blocking but gives no app-level attribution.
- **Counting unlocks or screen-on events.** No public API. Private Darwin notifications (e.g. lock state) lead to rejection.
- **Opening the main app from a ShieldAction extension.** Not supported. The extension can only return `.close`, `.defer` or `.none` (unverified completeness). Use a local notification as the bridge.
- **Silent Shortcuts setup.** Apps cannot create personal automations programmatically. The user must build them.
- **Google Scholar scraping.** No API, and its terms prohibit automated access (unverified ToS wording). Use OpenAlex, Crossref and Semantic Scholar.
- **Android AccessibilityService flagged as `isAccessibilityTool=true`** for a wellbeing app. That flag is reserved for disability-serving apps ([Play policy](https://support.google.com/googleplay/android-developer/answer/10964491)).
- **Claiming phone presence drains cognition** in marketing. It failed replication ([Acta Psychologica 2022](https://pubmed.ncbi.nlm.nih.gov/36007374/)).
- **Uploading HealthKit data for advertising or brokers.** Prohibited by App Review 5.1.3 (unverified section number, but the rule is well known).

---

## 4. Priority shortlist (MVP top 8)

1. **Background NFC + signed universal-link NDEF (#10, #11):** the core interaction. Effort S.
2. **WebDomain + app shielding with custom Shield extensions (#6, #9):** closes the "just use Safari" loophole and gives a positive "resisted" count. Effort S.
3. **In-app PDF / arXiv / DOI reader (#1, #2, #3):** the owned reading signal, our main differentiator. Effort M.
4. **Share Extension "Send to Dyme" (#20):** pulls any paper or link into the owned reader. Effort S-M.
5. **On-device relevance classification (#25, with NLEmbedding fallback):** makes the score goal-relative. Effort M.
6. **Live Activity + widgets/controls via App Intents (#16, #17, #18):** session visibility and retention, using one intent layer. Effort S.
7. **DeviceActivityMonitor intervals/thresholds + DeviceActivityReport view (#7, #8):** on-device context without exporting data. Effort M.
8. **Zotero import (#24):** captures researchers' existing libraries and annotations. Effort M.

Next wave: Safari Web Extension (#5), Files-based writing progress (#22), HealthKit context (#26), EventKit (#27), Shortcuts power-user automations (#13), CloudKit sync of Dyme-owned signals only (#33).

---

## Appendix: Sources

- Apple, Background tag reading: https://developer.apple.com/documentation/corenfc/adding-support-for-background-tag-reading
- Apple Tech Talk 702 (NFC): https://developer.apple.com/videos/play/tech-talks/702
- Apple, ShieldSettings.webDomains: https://developer.apple.com/documentation/managedsettings/shieldsettings/webdomains-swift.property
- Apple, webDomainCategories: https://developer.apple.com/documentation/managedsettings/shieldsettings/webdomaincategories-swift.property
- Apple, SetFocusFilterIntent: https://developer.apple.com/documentation/appintents/setfocusfilterintent
- Apple WWDC22 Meet Focus filters: https://developer.apple.com/videos/play/wwdc2022/10121
- Apple WWDC24 Wellbeing APIs in HealthKit: https://developer.apple.com/videos/play/wwdc2024/10109/
- Apple, Safari extension website access: https://developer.apple.com/documentation/safariservices/adjusting-website-access-permissions
- Apple Newsroom, Foundation Models: https://www.apple.com/newsroom/2025/09/apples-foundation-models-framework-unlocks-new-intelligent-app-experiences/
- Apple, App Review Guidelines: https://developer.apple.com/app-store/review/guidelines/
- Apple Shortcuts guide, personal automation: https://support.apple.com/guide/shortcuts/apd690170742/ios
- Forums, DeviceActivityReport sandbox: https://developer.apple.com/forums/thread/818297 , https://developer.apple.com/forums/thread/809823 , https://developer.apple.com/forums/thread/817516
- Forums, DeviceActivityMonitor limits and reliability: https://developer.apple.com/forums/thread/767136 , https://developer.apple.com/forums/thread/840907 , https://developer.apple.com/forums/thread/737741
- Forums, Abstracted score leaderboard / DPLA: https://developer.apple.com/forums/thread/837242
- Forums, Family Controls usage data sharing question: https://developer.apple.com/forums/thread/791393
- Forums, WebDomain tokens from URL list: https://developer.apple.com/forums/thread/735923 ; Safari shielding: https://developer.apple.com/forums/thread/726226
- Forums, NEFilterDataProvider requires supervision: https://developer.apple.com/forums/thread/815372 , https://developer.apple.com/forums/thread/827228
- Forums, Live Activity duration: https://developer.apple.com/forums/thread/797676
- Forums, Safari extension all-websites permission: https://developer.apple.com/forums/thread/701660
- one sec setup (App-opened automations): https://feedback.one-sec.app/help/articles/3470183
- Matthew Cassinelli, automations run immediately: https://matthewcassinelli.com/sirishortcuts/automations
- Google Play AccessibilityService policy: https://support.google.com/googleplay/android-developer/answer/10964491
- Android UsageStatsManager: https://developer.android.com/reference/android/app/usage/UsageStatsManager
- OpenAlex get a work: https://developers.openalex.org/api-reference/works/get-a-single-work
- Zotero Web API v3: https://www.zotero.org/support/dev/web_api/v3/basics
- Gloria Mark interview (Gallup): https://news.gallup.com/businessjournal/23146/too-many-interruptions-work.aspx
- Ward et al. 2017: https://journals.uchicago.edu/doi/10.1086/691462 ; replication failure: https://pubmed.ncbi.nlm.nih.gov/36007374/
- Brick review (Tom's Guide): https://www.tomsguide.com/phones/brick-review ; Brick vs Unpluq vs Bloom: https://pausegadget.com/brick-vs-unpluq-vs-bloom/
