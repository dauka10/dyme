# Open questions

Everything we've flagged but not settled. When you answer one, write the answer and the date under it, the source or
test that settled it, and update the doc it points to. Track numbers refer to `CLAUDE.md`.

Status: **open** · **testing** · **decided**

---

## A. Blocks the family launch

### A1. Can a child remove parent-approved access in Settings?
**Status:** open · **Owner:** track 4 · **Answer by:** testing on a real child Apple account in a Family Sharing group

Apple's WWDC21 session says that after a parent approves (`.child` authorization), the app can't be deleted without the parent
and the child can't sign out of iCloud. WWDC22 says "parents and individual users" can deauthorize, but it doesn't say
whether a child can. Until this is tested, **don't advertise "can't be switched off"**. Details: `docs/FAMILY.md`.

### A2. What may the parent's phone show about the child?
**Status:** open · **Owner:** tracks 3 + 5 · **Answer by:** reading Apple's Screen Time API terms and guidelines, then asking Apple (DTS / App Review) if it's still unclear

Is the parent's phone limited to the rating and band? Or may it also show reasons that contain Screen Time-derived
minutes ("135 min of detours")? The usage minutes come from DeviceActivity thresholds on the child's phone. Until this is
answered, the parent sees only the rating, the band, and reasons from our own signals (goals met, focus sessions, sleep).
See `docs/OPPORTUNITIES.md` row 33.

### A3. Which ages does parent approval cover?
**Status:** open · **Owner:** track 4 · **Answer by:** Apple's Family Sharing documentation, plus a test with a teen account

`.child` authorization needs the child's iCloud account to be a *child* in Family Sharing. Which ages count as a child
depends on the country. Does it work for 13–17-year-olds in Kazakhstan, the US and the EU? That decides who the product can serve.

### A4. Children's privacy law and App Store rules
**Status:** open · **Owner:** owner (Daulet) + a lawyer · **Answer by:** legal review before launch

- Laws: COPPA (US), GDPR rules for minors (EU), Kazakhstan's personal data law. What parental consent do we need, and what may we store?
- App Store Review Guidelines on kids' data and parental-control apps (sections 1.3 and 5.1): what applies to us?
- We haven't verified any of this. The repo rule until then: collect the minimum, and data stays on the device.

### A5. Family Controls (Distribution) entitlement
**Status:** open · **Owner:** owner · **Answer by:** Apple's approval

The entitlement must be requested for the app *and every extension*, and developers report waits of weeks. Has it been
submitted? Nothing ships to families without it.

---

## B. Product decisions

### B1. One number or two on the Main tab?
**Status:** open · **Owner:** track 1 (design), approval by owner

The app shows the old day score (0–10, focus and reading) and the new rating (around 1000, moving every day). Merge them into one
hero number, or rename one so a parent and a child understand both?

### B2. Penalties, or progress only?
**Status:** open · **Owner:** tracks 3 + 6 · **Answer by:** the 5-family pilot, then an A/B test

Research in `docs/` says penalties drive churn, but the founding idea is to penalise doomscrolling. For children in particular:
should the rating ever go down, or only rise more slowly? The engine supports both (`BehaviorConfig.penaltyScale`).

### B3. "Earn screen time": the core family loop?
**Status:** testing (hypothesis) · **Owner:** tracks 3 + 4 · **Answer by:** the 5-family TestFlight pilot

Verified progress unlocks game or video time (for example, focus goal met → 30 minutes of games). It joins "verification, not blocking"
with "few kids are self-motivated". Do families actually want it? See `docs/FAMILY.md`.

### B4. Are stickers and QR codes gone for good?
**Status:** open · **Owner:** owner · **Answer by:** the team's decision after the pilot

Track 4 removes them from the interface but keeps the code in `DymeCore/NFC` and `DymeCore/QR`. Delete that code, or keep an
optional "strict mode" for adults who want a physical commitment?

### B5. Do Groups (the friends leaderboard) stay?
**Status:** open · **Owner:** owner + track 1

Groups use the CloudKit *public* database, which is not for children. Keep them for adults only, rebuild them as a private
family leaderboard, or drop them?

### B6. Keep the chess metaphor?
**Status:** open · **Owner:** track 2 · **Answer by:** showing it to 3 parents and 3 teens

A rating, "blunder ??" and "best move" may appeal to teens and feel cold to parents.

### B7. Prices and plan structure
**Status:** open · **Owner:** track 6, approval by owner

The trackers say $100/year is low, with willingness up to about 2×. What are the prices for Dyme Family and Dyme Personal, and the
Kazakhstan price tier? **Turning on Family Sharing for a subscription can't be undone**, so the owner must approve
before anyone switches it on in App Store Connect.

### B8. The deposit idea (Idea 2)
**Status:** open · **Owner:** owner + a lawyer

Parents only and 18+. Is it legal in Kazakhstan, and acceptable under App Store rule 5.3? Do we still want it in a family product?

### B9. iOS first, or Android too?
**Status:** open (carried over from the business review) · **Owner:** owner

Android allows more control over blocking but has its own policy review. Many families have mixed devices: does a parent on
Android need to see an iPhone child's rating?

---

## C. Engine

### C1. Who labels the calibration cases?
**Status:** open · **Owner:** track 3

The 100 hand-judged cases were written by the same agent that tuned the engine, so the 90/100 agreement overstates
real-world fit. The next labels should come from parents (and the "Was this fair?" button), with the multi-model panel
used only to find candidate bugs.

### C2. The 10 open disagreements
**Status:** open · **Owner:** track 3, product calls by owner

Full table in `docs/BEHAVIOR_ENGINE.md`. The ones that need a product decision, not a code fix:
- Is a half-done goal with 2 h of TikTok a negative day, or neutral? (case 18)
- Should "too much leisure" be measured against this person's normal week instead of a fixed 120 minutes? (cases 10, 29)
- How should an "aligned" tag on a feed app earn trust? Today one rule blocks both the loophole (case 95) and a legitimate job search (case 73).
- Should we ask the user what their YouTube is for, or keep weighting all long-form video at half? (case 7)
- Should focus be scored by quality (pickups, longest unbroken block) and not just minutes? (case 22)

### C3. Changing goals re-scores yesterday
**Status:** open · **Owner:** track 3

Until noon, the app re-scores yesterday to pick up last night's sleep, and it uses *today's* goals. If a family changes
goals in the morning, yesterday's verdict changes too. Store the goals with each day's verdict instead?

---

## D. Platform behaviour not yet verified

### D1. Apple Health on a real iPhone
**Status:** open · **Owner:** whoever first builds to a device

`HealthService` was only built and run in the simulator, which has no Health data. Two things to check:
- the HealthKit capability must be enabled on the App ID
- whether hours with heart-rate samples are a good proxy for hours the watch was worn

### D2. Screen Time shielding on the Mac
**Status:** open · **Owner:** track 5

Do Family Controls and ManagedSettings work for us on macOS? Test before promising Mac blocking. Tracking the
frontmost app with `NSWorkspace` is unaffected.

### D3. DeviceActivity thresholds firing reliably
**Status:** open (carried over from `docs/OPPORTUNITIES.md`) · **Owner:** track 4

Developers report that usage thresholds sometimes fire early or not at all on some iOS 26 builds. The rating depends on them.

---

## E. Team

### E1. Who owns which track?
**Status:** open · **Owner:** owner

The six tracks in `CLAUDE.md` have blank "Owner" lines.

### E2. What Kanat meant about parents
**Status:** open · **Owner:** owner

His note reads "хотят чтобы их дети зависимы" (literally "want their kids dependent"). We read it as "don't want their kids hooked
on phones". Confirm with him.
