# Testing and shipping from GitHub

Two workflows live in `.github/workflows/`:

| Workflow | Runs when | What it does | Needs setup? |
|---|---|---|---|
| `ci.yml` | every push to `main`, every PR, or by hand | DymeCore tests → checks that `Dyme.xcodeproj` matches `project.yml` → builds the app and all 4 extensions for the simulator (unsigned) | No |
| `testflight.yml` | pushing a tag `v*` (e.g. `v0.2.0`), or by hand | Archives a Release build, signs it automatically, uploads it to App Store Connect / TestFlight | Yes, see below |

## Cost warning
On a **private** repo, GitHub bills macOS runner minutes at **10×**. The free plan's 2,000 min/month is
about **200 macOS minutes**, roughly 25–40 CI runs. CI therefore cancels superseded runs, skips docs-only
changes, and runs as a single 30-minute-capped job. Check usage under *Settings → Billing*.

## One-time setup for TestFlight

### 1. Apple Developer Program
Paid membership ($99/yr). Note your **Team ID** (developer.apple.com → Membership details).

### 2. Pick your bundle ID
`com.dyme.focus` may already be taken. Bundle IDs are global. Choose something you own, e.g. `com.yourname.dyme`.
- Locally: edit `DYME_BUNDLE_ID` in `Config/Base.xcconfig`.
- In CI: set the repository **variable** `DYME_BUNDLE_ID` (step 6).

The extensions become `<id>.ShieldConfiguration`, `.ShieldAction`, `.DeviceActivityMonitor` and `.ShareToDyme`,
and the App Group becomes `group.<id>`. All of them are derived from that one setting.

### 3. Family Controls entitlement (the slow part)
Request **Family Controls (Distribution)** for the app **and each Screen Time extension**:
`<id>`, `<id>.ShieldConfiguration`, `<id>.ShieldAction`, `<id>.DeviceActivityMonitor`
(developer.apple.com → Account → request the capability). Approval can take weeks. **Until it's approved,
the TestFlight workflow will fail at signing.** CI is unaffected because it doesn't sign.

### 4. Create the app record
App Store Connect → My Apps → **+** → New App, with bundle ID `<id>`. Uploads are rejected without it.
(If the bundle ID isn't in the list yet, register it at developer.apple.com → Identifiers first, or let
one local Xcode archive with automatic signing create it.)

### 5. App Store Connect API key
App Store Connect → Users and Access → **Integrations → App Store Connect API** → Team Keys → **+**.
- Role: **Admin**. Automatic signing needs it to create certificates and profiles on the runner.
- Download the `.p8` file (only possible once) and note the **Key ID** and the **Issuer ID** (top of the page).

### 6. Add secrets and the variable to GitHub
Settings → Secrets and variables → Actions:

| Kind | Name | Value |
|---|---|---|
| Secret | `ASC_KEY_ID` | Key ID from step 5 |
| Secret | `ASC_ISSUER_ID` | Issuer ID from step 5 |
| Secret | `ASC_KEY_P8_BASE64` | `base64 -i AuthKey_XXXX.p8 \| pbcopy`, then paste |
| Secret | `APPLE_TEAM_ID` | Team ID from step 1 |
| Secret | `OPENALEX_API_KEY` | optional; leave unset to ship keyless |
| Variable | `DYME_BUNDLE_ID` | e.g. `com.yourname.dyme` |

Or from a terminal (prompts for each value; nothing lands in shell history):
```sh
gh secret set ASC_KEY_ID
gh secret set ASC_ISSUER_ID
base64 -i ~/Downloads/AuthKey_XXXX.p8 | gh secret set ASC_KEY_P8_BASE64
gh secret set APPLE_TEAM_ID
gh variable set DYME_BUNDLE_ID --body "com.yourname.dyme"
```

## Investor demo (DymeDemo)
The `DymeDemo` scheme ships without Screen Time, so it signs before Family Controls is approved:
`gh workflow run testflight.yml -f scheme=DymeDemo`. Details and App Store Connect texts: `docs/TESTFLIGHT.md`.

## Shipping a build
```sh
git tag v0.2.0 && git push origin v0.2.0   # version 0.2.0, build number = workflow run number
```
Or: Actions → TestFlight → **Run workflow** (uses `MARKETING_VERSION` from `project.yml`).
When it's green, the build shows up in TestFlight after Apple's processing (5–30 min). The first build for
external testers also needs a short Beta App Review.

## Day-to-day
- Change `project.yml`? Run `xcodegen generate` and commit `Dyme.xcodeproj`, or CI fails the sync check.
  Use the XcodeGen version pinned in `ci.yml` (`XCODEGEN_VERSION`).
- A CI failure uploads `build-log` as an artifact. TestFlight runs always upload `testflight-logs`.
- Optional: Settings → Branches → protect `main` and require the **CI / test-and-build** check before merging.

## Why not Vercel / Xcode Cloud?
Vercel can't build iOS apps (no macOS). Xcode Cloud would also work and gives 25 free compute hours/month
with membership, but it's configured in Xcode/App Store Connect rather than in this repo. GitHub Actions
keeps everything versioned here.
