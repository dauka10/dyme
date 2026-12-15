# Dyme for families

Status: decided 15 Dec 2026 after tracker feedback. **Replaces the schools plan** (Idea 3 in `claude/CLAUDE.md`).

## What the trackers said

**Kanat**
- QR codes make it complicated. He wants a simple lock that is switched on easily but can't be switched off easily.
- The buyers are **parents** (they don't want their children hooked on their phones), office workers, and some
  schoolchildren. Few schoolchildren are self-motivated.
- $100 a year is too little: he would pay that, or even double.
- Read competitors' reviews: people say what's good and bad, so build to those reviews.
- Schools are not an audience at all.

**Aidar**
- Millennials are an audience too: they like tracking their day.
- Post the idea and the project on Threads so it can go viral.
- Work out costs and revenue carefully: promote it, but don't go into the red.
- The promotion channel is parents, especially mothers.
- Build the app around **verification, not blocking**.

## Decision

| | Before | Now |
|---|---|---|
| Who pays | Schools (per student) + individuals | **Parents**, with a **family subscription** |
| Who uses it | Students in class | **Children/teens** on their own iPhone, and **the parents themselves** (millennials, office workers) |
| Center of the product | Blocking, unlocked by an NFC sticker or QR code | **Verification**: the rating proves progress from evidence. Blocking is a lever, not the product |
| Lock for kids | NFC sticker at the teacher's desk | **Parent-approved Screen Time access**: the child can't remove it alone |
| Schools | Strongest channel | **Dropped** (classroom stickers leave the UI) |

## How it works on iPhone (checked against Apple's documentation)

| Fact | Consequence | Source |
|---|---|---|
| A child's device can authorize Dyme with `.child`: a parent in Family Sharing must approve, and the child's iCloud account must be a child in that family. After approval, the app **can't be deleted without the guardian's approval**, and the child can't sign out of iCloud. | This is Kanat's "can't switch it off easily" lock, with no QR code or sticker. | WWDC21 "Meet the Screen Time API" (developer.apple.com/videos/play/wwdc2021/10123) |
| Adults use `.individual` (iOS 16+). They can revoke access in Settings at any time, and app deletion isn't restricted. | For adults the lock can only add **friction** (hold to unlock, a waiting time), never prevent. | WWDC22 "What's new in Screen Time API" (…/wwdc2022/110336) |
| Apple's material says that *parents and individual users* can deauthorize. It does not say whether a child can. | **Unverified:** test on a real child account before promising "can't be switched off". | same |
| An auto-renewable subscription can be **shared with up to five family members**. Turning Family Sharing on in App Store Connect **can't be undone**. Whether a purchase is shared depends on the subscriber's settings and on whether it was bought before sharing was enabled. Access must be checked per family member. | Decide the plan structure *before* flipping the switch. Keep a separate personal product with sharing off. | developer.apple.com/app-store/subscriptions |
| Screen Time data stays on the device it was measured on. | The parent's phone can show the child's **rating and band**. Whether reasons containing Screen Time minutes may be sent to the parent is an **open question**. Until it is answered, send only the rating, the band, and reasons that come from our own signals (goals met, focus sessions, sleep). | `docs/OPPORTUNITIES.md` row 33 |

## The family loop to test (a hypothesis, not yet decided)

1. Parent and child set 2–3 goals **together**: homework focus, bedtime, movement, a limit on games/video.
2. The child's phone verifies the day (BehaviorEngine). The child sees the rating and its reasons; the parent sees the rating.
3. **Verified progress earns screen time.** For example, if the focus goal is met, games unlock for 30 minutes. Blocking becomes
   the consequence of an unverified day, not the default state. This joins Aidar's "verification, not blocking" to
   Kanat's "few kids are self-motivated".
4. The parent uses Dyme for their own day too. This is the millennial audience, and it is the reason the parent opens the app every day.

Test it with **5 families** for two weeks on TestFlight before building the full parent dashboard.

## Pricing (hypothesis for Track 6 to test)

- The trackers say $100/year is low for this, with willingness up to about 2×. Don't pick a number until the competitor
  review and unit economics (Track 6) are done.
- Structure: **Dyme Family** (annual default, Family Sharing on, up to 5 members) and **Dyme Personal** (sharing off,
  the existing `dyme.pro.*` products). Keep the 7-day free trial. Use a regional price for Kazakhstan through the store's price tiers.
- The deposit idea (Idea 2) becomes a parent-only feature at most: 18+, and it still needs a legal review.

## Growth (from Aidar's notes)

- **Channel:** parents, especially mothers: parent communities, Instagram, Threads, school parent chats (we target the parents, not the school).
- **Launch:** build in public on Threads (the problem, the rating screenshots, early family stories).
- **Competitor reviews:** collect App Store reviews of parental-control and screen-time apps. Tag the 1–2★ complaints and the
  5★ praise, and turn them into a ranked feature list. Kanat's point: build to what reviewers already say.
- **Unit economics before ads:** acquisition cost, trial → paid conversion, Apple's commission, refunds, churn. Set a
  monthly ad budget cap so we never spend into the red.

## Children: privacy and store rules (to check before launch, not yet verified)

- Children's data laws: COPPA (US), GDPR rules for minors (EU), Kazakhstan's personal data law. Collect the minimum, with parent consent.
- Read the App Store Review Guidelines on kids' data and parental-control apps (sections 1.3 and 5.1) before submitting.
- The Groups leaderboard uses the CloudKit **public** database, so it is not for children. Family data goes through private sharing only.

## What changes in the repo

See the tracks in the root `CLAUDE.md`. In short:
- Track 4 replaces QR/stickers with parent-approved locks (kids) and simple locks with friction (adults).
- Track 5 builds the parent ↔ child link first, then the watch and the Mac.
- Track 3 adds child profiles and the earn-screen-time rule.
- Track 6 (new) owns pricing, competitor reviews, unit economics and the Threads launch.
