# Working on Dyme as a team

Short version: **never commit to `main` directly.** Make a branch, push it, open a pull request (PR),
let CI go green, get one review, then merge.

---

## 1. One-time setup (each teammate)

**You need:** a Mac with **Xcode 26**, Homebrew, and a GitHub account that the owner has invited.

```sh
# 1. Accept the invite: check your email or github.com/notifications.

# 2. Tools
brew install git gh xcodegen
gh auth login                       # pick GitHub.com → HTTPS → log in with browser

# 3. Get the code
gh repo clone dauka10/dyme
cd dyme

# 4. Your personal config (gitignored, never committed)
cp Config/Local.example.xcconfig Config/Local.xcconfig        # set DEVELOPMENT_TEAM, maybe DYME_BUNDLE_ID
cp Config/Secrets.example.xcconfig Config/Secrets.xcconfig    # optional: OpenAlex key

# 5. Check that everything works
(cd Packages/DymeCore && swift test)     # should print "Executed 43 tests, with 0 failures"
open Dyme.xcodeproj                      # ⌘R on an iPhone simulator
```

**To see the app with sample data:** in Xcode, open *Product → Scheme → Edit Scheme → Run → Arguments* and
add `-demo YES`.
NFC and Screen Time blocking only work on a **real iPhone** with a paid Apple team, not in the simulator.

---

## 2. Everyday workflow

```sh
# Start from the latest main
git switch main
git pull

# Make a branch named after what you're doing
git switch -c feat/calendar-week-view      # or fix/..., docs/..., chore/...

# ...edit code...

# Check it before you push
(cd Packages/DymeCore && swift test)

# Commit small, focused changes
git add -A
git commit -m "Add week view to calendar"

# Push and open a pull request
git push -u origin HEAD
gh pr create --fill                        # or open the link git prints
```

Then on GitHub:
1. **CI runs automatically** on your PR (tests + simulator build, ~1 min). A ❌ means fix it and push again;
   the PR updates itself.
2. **Ask a teammate to review** (the *Reviewers* box on the right).
3. When it's ✅ and approved, click **Squash and merge**, then **Delete branch**.
4. Locally: `git switch main && git pull`.

**Your branch is behind main?** Bring main in:
```sh
git switch your-branch
git fetch origin
git merge origin/main        # fix any conflicts, then commit and push
```

---

## 3. Rules that keep us out of trouble

| Do | Don't |
|---|---|
| Edit `project.yml`, then run `xcodegen generate` and commit **both** | Hand-edit `Dyme.xcodeproj` or change targets/settings in Xcode's UI (the next `xcodegen generate` wipes it) |
| Put your team ID / bundle ID in `Config/Local.xcconfig` | Change `DEVELOPMENT_TEAM` or bundle IDs in shared files |
| Keep API keys in `Config/Secrets.xcconfig` or GitHub Secrets | Commit keys, `.p8` files, or `.env` files |
| Add tests in `Packages/DymeCore/Tests` for logic changes | Put scoring/verification logic in views (it belongs in `DymeCore`) |
| Keep PRs small (one feature or fix) | Mix unrelated changes in one PR |

**New Swift file?** Put it in the right folder (`App/`, `Shared/`, `Extensions/<name>/`, or
`Packages/DymeCore/Sources/...`) and run `xcodegen generate`. XcodeGen picks it up by folder.

**Merge conflict in `Dyme.xcodeproj/project.pbxproj`?** Don't resolve it by hand:
```sh
git checkout --theirs Dyme.xcodeproj/project.pbxproj   # take either side, it doesn't matter
xcodegen generate                                      # rebuild it from project.yml
git add Dyme.xcodeproj && git commit
```
(Resolve conflicts in `project.yml` normally. That file is the source of truth.)

CI fails with *"Dyme.xcodeproj is out of date"*? Run `xcodegen generate` and commit the result.
Use the XcodeGen version pinned in `.github/workflows/ci.yml` (currently 2.45.4); check yours with
`xcodegen --version`.

---

## 4. Where things live

```
App/                    SwiftUI screens (Today, Calendar, Read, Setup) + services (NFC, shields)
Extensions/             Shield UI, shield buttons, usage monitor, "Send to Dyme" share sheet
Shared/                 Code compiled into the app AND the extensions
Packages/DymeCore/      Pure logic + tests: scoring engine, NFC tags, paper verification, storage
docs/                   OPPORTUNITIES.md (product research), SHIPPING.md (TestFlight setup)
project.yml             Xcode project definition (edit this, not the .xcodeproj)
Config/                 Build settings; *.example files show the per-person files to create
```

---

## 5. Releasing (owner / maintainers)

```sh
git switch main && git pull
git tag v0.2.0
git push origin v0.2.0        # builds and uploads to TestFlight
```
One-time setup is in [docs/SHIPPING.md](docs/SHIPPING.md).

---

## 6. For the repo owner: adding people and protecting `main`

**Invite teammates:** repo → *Settings → Collaborators → Add people*, or
```sh
gh api -X PUT repos/dauka10/dyme/collaborators/THEIR_USERNAME -f permission=push
```
On a personal account every collaborator gets full write access. For roles (e.g. read-only for a
designer), move the repo to a free **GitHub organization** (*Settings → General → Transfer*).

**Protect `main`:** *Settings → Branches → Add rule* for `main`: require a PR, 1 approval and the
**CI / test-and-build** check. Branch protection on **private** repos needs GitHub Pro, Team or an
organization plan. On the free personal plan, rely on everyone following section 2.

**Cost:** CI uses macOS minutes, billed at 10× on private repos (free plan ≈ 200 macOS min/month,
about 1 min per CI run). Check *Settings → Billing*.
