# TestFlight: the investor demo (DymeDemo)

The demo build is the `DymeDemo` target: the same app and bundle ID as `Dyme`, with sample days, Pro unlocked, focus
sessions in the Dynamic Island, and **no Screen Time** (no Family Controls entitlement, no Screen Time extensions).
That's why it can go to TestFlight before Apple approves Family Controls (Distribution).
In code, `DEMO_BUILD` / `DemoBuild.isOn` switches the differences.

## Before the first upload (owner, once)
1. Paid Apple Developer membership, active.
2. App Store Connect → My Apps → **+** → New App, with your bundle ID (the `DYME_BUNDLE_ID` you chose).
3. App Store Connect API key + GitHub secrets and the `DYME_BUNDLE_ID` variable: `docs/SHIPPING.md` steps 5–6.

## Upload
```sh
gh workflow run testflight.yml -f scheme=DymeDemo     # or Actions → TestFlight → Run workflow → DymeDemo
gh run watch                                          # ~15–25 min, then 5–30 min of Apple processing
```
Pushing a `v*` tag still builds the full app (`Dyme`), which fails at signing until Family Controls is approved.

Or locally from Xcode: choose the **DymeDemo** scheme → Any iOS Device → Product → Archive → Distribute App →
App Store Connect → Upload.

## Get it to investors
**Internal testing (no review, minutes):** App Store Connect → Users and Access → add the investor with the
*Customer Support* or *Marketing* role → TestFlight → Internal Testing → add them. They get an email from Apple and
install the TestFlight app. Up to 100 people.

**External testing (public link, needs Beta App Review, often about a day):** TestFlight → External Testing → new group
→ add the build → fill in the texts below → submit → once approved, turn on the **public link** and share it.

## Texts to paste into App Store Connect

**Beta App Description**
> Dyme rates your day the way a chess engine rates a game: from evidence, not from how you feel. This demo is filled
> with three weeks of sample days so you can see the rating, its reasons and the day review. Start a focus session to
> see it count down in the Dynamic Island.

**What to Test**
> 1. Main tab: today's rating change and the reasons behind it. Tap "Why this rating?".
> 2. Open the day review (chess-style: best move, blunders).
> 3. Tap "Start focus · 25 min", then go to the Home Screen: the session shows in the Dynamic Island
>    (iPhone 14 Pro or later) or on the Lock Screen. Long-press it and tap End.
> 4. On the Main tab, tap "Spend 1 hour on Instagram". Watch the Dynamic Island: after 15 seconds (standing in for
>    one hour) Dyme rates that hour. Try LinkedIn too, which the demo treats as a goal app.
> 5. Tell us, in one line: would you trust this rating for your own day, or your child's?

**Beta App Review notes**
> This is a demo build for investors and testers. It uses built-in sample data; no account or login is needed.
> Screen Time features are not included in this build. Apple Health is only read on the device if the tester connects it.

**Feedback email:** [a team inbox, not a personal one]
**Privacy policy URL:** host `docs/PRIVACY_POLICY.md` (filled in) on any public page.

## Message to send investors (draft, a person sends it)
> Hi [name], here's Dyme on TestFlight: [link]. Install TestFlight from the App Store first, then open the link.
> It's a demo with sample days; start a focus session and look at the Dynamic Island. Blocking with Screen Time is
> in the full app, which I'll show you live on my phone. 3 minutes is enough.

## Limits
- TestFlight builds expire after 90 days.
- The demo's sample days are created on first launch, counting back from that day.
- CI builds only `Dyme` on pull requests; build `DymeDemo` locally before uploading if you changed the app.
