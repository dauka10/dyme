# Productivity / Focus App — Monetization & Feasibility Review

*Date: 12 Dec 2026 · Authors: Daulet (founder) + Claude (review)*

> **Update, 15 Dec 2026: families, not schools.** After tracker feedback (Kanat, Aidar), schools are dropped.
> The buyer is the **parent**, with a **family subscription**; the users are their children and the parents themselves.
> The product centers on **verifying** a day's progress, with blocking as a lever. Locks for kids use parent-approved
> Screen Time access instead of NFC/QR. Full decision, sources and open questions: [`docs/FAMILY.md`](../docs/FAMILY.md).
> The sections below are kept as the original record; Idea 3, the ranking and the next steps are updated.

## 1. The product in one paragraph

A mobile app that rates how well your day moves you toward a goal you set, like a chess engine evaluating moves. It does three things:
- tracks focus and progress toward daily goals,
- blocks short-video scrolling,
- reminds you of your goal when you drift away from it.

Most competitors sell *blocking*. This product's edge is *evaluating progress*, so the revenue model should charge for that evaluation, not for the blocker.

## 2. Market context (verified, Dec 2026)

| Competitor | Model | Price signal |
|---|---|---|
| Opal | Freemium subscription + lifetime | $99.99/yr, $19.99/mo, $399 lifetime; students up to 50% off |
| one sec | Low-cost subscription | ~$2.99/mo or $19.99/yr (US) |
| ScreenZen | Free, donations only | $0 (sets the price floor) |
| Autonomous Key / Brick-style devices | One-time hardware purchase | ~$9+ one-time |

**Retention data (Trends.vc):** after the first year, 44.1% of annual subscribers stay, versus 17.0% of monthly and 3.4% of weekly. → Push annual plans and avoid weekly ones.

**Takeaway:** a plain blocker competes with free (ScreenZen, iOS Screen Time). Money should come from the parts competitors don't do: the goal evaluation, the family plan (was: the schools channel), and local pricing.

---

## 3. Decisions by idea

### Idea 1 — Paid "day review" (chess-style analysis) — ✅ KEEP

**Daulet's position:** good, and add a **7-day free trial that includes the full evaluation**, so users see the paid analysis before paying.

**Claude's opinion:** agree. The trial is the right hook, because the value of a "game review" is only clear once you've seen your own.
- Free tier: daily score (e.g. 6.4/10) and a streak.
- Paid tier: full breakdown: the "blunders" (when you drifted and to what), the "best move" you missed, how the score changed during the day, and weekly trends.
- Use the **stores' built-in introductory offers** (StoreKit 2 / Play Billing, or RevenueCat) for the 7-day trial, not a custom trial system. They're more reliable and follow store rules.
- Default the paywall to the **annual** plan (see the retention data).

**Technical constraints:**
- iOS Screen Time data largely **cannot leave the device**. Developers report that data shown in the `DeviceActivityReport` extension never reaches the main app. → Compute the rating **on the device**, or base it on goal check-ins rather than raw usage data sent to a server.
- Blocking needs **native code**: Swift extensions (iOS) and Kotlin (Android). React/Vite alone can't do it.
- **Apple must grant the Family Controls (Distribution) entitlement**, separately for the main app *and every extension*. Developers report waiting weeks. **Request it as early as possible**; no amount of coding speeds it up.

**Claude Code fit:** high. The rating engine, review screens, Supabase backend and paywall are all within its strengths. It can't do the Apple approval or test Screen Time on a real device for you; that must be done on a physical iPhone.

---

### Idea 2 — Commitment deposit with a bonus — ⚠️ KEEP, BUT REDESIGN

**Daulet's position:** don't make it a bet. The user deposits money. If they hit their goals with a **rating ≥ 8.0 for 25 days in a row**, they get the deposit back with a bonus, e.g. **1.25×**. **Hard cap: 1.5×.**

**Claude's opinion:** the motivation mechanic is strong and the cap is smart. As specified, though, it has three problems:

1. **Who pays the extra 0.25×?**
   - If it comes from users who failed and lost their deposits → that's a pooled bet, the same structure rejected in Idea 6.
   - If it comes from company money → every success costs 25% of the deposit, and the people who deposit are mostly those already confident they'll win.
2. **The score can be gamed.** Users set their own goals and the app scores them → people set easy goals to reach 8.0. A cash payout makes this much worse.
3. **Store and legal risk.**
   - Apple Guideline **5.3.4**: real-money gaming apps need licenses in every location they're used and must be geo-restricted there.
   - Guideline **5.3.3**: apps may not initiate fund transfers in the app.
   - In a 2026 forum case, App Review classified an app as gambling **even though the prizes were funded entirely by the platform**.
   - Holding user deposits and paying a return may count as a regulated financial activity. **Kazakhstan rules: unknown, needs a lawyer.**
   - It conflicts with Idea 3, where users are minors.

**Proposed redesign (keeps Daulet's numbers):**
- Cash returned: **at most 1.0×**, i.e. the user gets their own deposit back.
- Bonus: the 0.25×–0.5× is paid as **subscription credit** (free months of Pro), not cash. The 1.5× cap stays as a cap on total value.
- Result: no cash profit to withdraw → the gambling question mostly goes away, and the bonus costs almost nothing (unused server capacity).
- Anti-gaming: goal difficulty sets how much the day can count; or goals must be confirmed by something verifiable (session time, NFC check-in, a teacher or tutor).
- 18+ only for any money deposit. Get a legal opinion before launch.

**Claude Code fit:** the code (deposit ledger, 25-day streak logic, payouts) is trivial. All the risk is in the business and legal design.

---

### Idea 3 — Schools (B2B), lesson-time blocking — ❌ DROPPED (15 Dec 2026)

**Why dropped:** both trackers see parents, not schools, as the buyers ("schools are not an audience at all"), and few
students are self-motivated. The parent-approved lock (`.child` authorization) solves "kids will just switch it off"
without stickers. Replaced by the family plan: [`docs/FAMILY.md`](../docs/FAMILY.md). Original analysis kept below for the record.

**Daulet's position:** good, and schools **worldwide** could buy it to stop mindless scrolling during lessons. Students **can't switch it off** because unlocking requires **scanning an NFC sticker** (e.g. one placed at the teacher's desk).

**Claude's opinion:** the best revenue channel. Schools have budgets and the problem is real. The NFC idea is a smart answer to "students will just disable it" and it's physical, which fits Daulet's hardware background. Hardening points:

1. **NFC stops unlocking, not uninstalling.** As far as I know, on a student's *own* iPhone with individual Screen Time authorization, the student can revoke the permission in Settings or delete the app. NFC protects the in-app unlock, not that exit.
   - Mitigation A: the teacher dashboard shows **"protection off"** for any student who revokes or uninstalls, so it becomes a discipline issue the school already handles.
   - Mitigation B: for school-owned iPads/Android devices, integrate with the school's **device-management (MDM)** system, where removal really can be locked.
2. **NFC tags can be cloned.** A cheap NTAG with a static ID can be copied with a phone. Use **NTAG 424 DNA** tags with **SUN** (a cryptographic code that changes on every tap), and validate it in the app or on the server. A screenshot or copied tag then won't unlock.
3. **Scope the unlock:** a tag scan unlocks only for a set window (e.g. until the bell). Rotate tag keys each term.
4. **Competitors:** locking pouches (Yondr), simple phone collection, and NFC-based consumer blockers like Brick. Your edge over all of them: blocking **plus** goal/focus reports for teachers.
5. **"Worldwide" = children's privacy law in every country** (COPPA in the US, GDPR in the EU, Kazakhstan's personal data law). Collect the minimum: focus on/off status, not what students watch.

**Go-to-market:**
- Phase 1: free pilot at your own school for 1 term; measure fewer phone incidents per lesson.
- Phase 2: other Almaty specialized schools and tutoring centers, priced **per student per year** and paid by invoice/Kaspi.
- Phase 3: international, once you have a case study and privacy compliance.

**Payment note:** as far as I know, Apple Guideline **3.1.3(c)** lets services sold directly to organizations for their students (classroom tools are an example) be paid for outside the App Store. Check the current wording before relying on it.

**Claude Code fit:** high for the teacher/admin dashboard (React + Supabase), NFC reading (Core NFC / Android NFC), and signature checking. Medium for MDM integration, which is vendor-specific and needs real school devices to test.

---

### Idea 4 — Paid "accountability mentors" marketplace — ❌ DROPPED

**Daulet:** not great. **Claude:** agree. It's a marketplace with a two-sided cold-start problem: you need mentors and users at once. Not a fit for a small team.

### Idea 5 — Sponsored learning content instead of the block screen — ❌ DROPPED

**Daulet:** not great. **Claude:** agree. Ads on the block screen hurt trust in a product that is selling *less* distraction.

### Idea 6 — Friend challenge pools with a commission — ❌ DROPPED

**Daulet:** friends can do this without the app, and taking a commission creates legal risk for the company.
**Claude:** agree. A commission on pooled stakes is the textbook definition of running a betting operation.

### Idea 7 — Regional pricing + Kaspi — ✅ KEEP

**Daulet's position:** great.

**Claude's opinion:** agree, with one platform catch:
- **Individual users (B2C):** digital subscriptions bought inside the app generally must use Apple/Google payments. Google's billing-choice program currently lists specific markets (UK and European Economic Area from 30 Jun 2026, plus the US, Australia, Japan and others). **Kazakhstan was not in the lists I found.** → Use **App Store / Play country price tiers** to set a low KZ price (far below Opal's $99.99/yr).
- ~~Schools and tutoring centers (B2B): Kaspi by invoice~~ Schools are dropped (15 Dec 2026). The family plan is sold through
  App Store subscriptions with Family Sharing and a KZ price tier. Kaspi stays relevant only if a direct, non-app sale appears.

---

## 4. Final ranking

*Updated 15 Dec 2026.*

| Rank | Idea | Revenue potential | Risk | Build difficulty |
|---|---|---|---|---|
| 1 | **Family plan: verified day rating + parent-approved locks** ([FAMILY.md](../docs/FAMILY.md)) | High (parents pay; trackers would pay up to ~2× $100/yr) | Medium (children's privacy, store review) | Medium |
| 2 | **1. Paid day review + 7-day trial** (now inside the family/personal plans) | Medium | Low | Medium (iOS entitlement) |
| 3 | **7. Regional pricing** (store tiers; Kaspi only for direct sales) | Multiplies 1 | Low | Low |
| 4 | **2. Deposit**, parents only, 18+ | Medium (retention booster) | High if cash bonus kept | Low code, high legal |
| — | 3 (schools), 4, 5, 6 | Dropped | — | — |

## 5. Next steps (in order)

1. **This week:** submit Apple's Family Controls (Distribution) request for the main app *and* each planned extension (Shield, DeviceActivityMonitor, DeviceActivityReport).
2. Build the family MVP: parent + child set goals → the child's phone verifies the day (rating) → parent-approved lock
   (`.child` authorization) → the parent sees the rating. Test on real parent and child Apple accounts.
3. **Two-week TestFlight with 5 families**; measure: days rated per week, the child's rating trend, and whether the parent opens the app.
4. Competitor-review research and unit economics (CLAUDE.md track 6) **before** choosing prices or spending on ads.
5. Paywall: Dyme Family (annual default, Family Sharing on) + Dyme Personal; 7-day trial; KZ price tier.
6. Before building Idea 2 with any cash component: get a legal opinion on Kazakhstan rules and App Store 5.3.

## 6. Open questions

- Android vs iOS first? (Android allows more control over blocking but has its own Play policy reviews for accessibility/usage permissions; verify before choosing.)
- How exactly is the 0–10 rating computed, and which inputs can be verified rather than self-reported?
- ~~Who at a school buys?~~ Schools dropped. New: can a child revoke parent-approved access in Settings? (Verify on a real child account.)
- May the parent's phone show reasons containing the child's Screen Time minutes, or only the rating? (See docs/FAMILY.md.)

---

### Sources
- Trends.vc — Screen-time blocking apps (retention data, ScreenZen donations): https://trends.vc/screen-time-blocking-apps-forced-versus-opt-in-the-licence-fence-lifetime-pricing/
- Opal pricing: https://www.autonomous.ai/en-CZ/ourblog/opal-app-review
- one sec / ScreenZen pricing: https://makerstack.co/reviews/opal-review/
- Opal business model (subscriptions, not data): https://techcrunch.com/?p=2100122
- Family Controls entitlement per extension: https://developer.apple.com/forums/thread/783656
- DeviceActivityReport data sandboxing: https://developer.apple.com/forums/tags/family-controls?page=3
- Apple Guideline 5.3.3 / 5.3.4: https://developer.apple.com/forums/thread/747996 , https://developer.apple.com/forums/thread/660501
- Platform-funded prizes flagged as gambling: https://developer.apple.com/forums/thread/825845
- Google Play billing choice program markets: https://support.google.com/googleplay/android-developer/answer/17161464