# Setting up NFC stickers

> **15 Dec 2026:** schools are no longer a target, and stickers/QR leave the main flow (CLAUDE.md track 4). Kids' locks will use parent-approved Screen Time access instead. This guide is kept until the sticker code is removed. See [FAMILY.md](FAMILY.md).

Dyme reads two kinds of sticker:

| | Personal sticker | Classroom sticker |
|---|---|---|
| Chip | NTAG213/215/216 (any cheap NFC sticker) | **NTAG 424 DNA** (NFC Forum Type 4) |
| What's on it | A signed `dyme://tag/v1/<id>?s=…` URL written by the app | A URL the chip **rewrites on every tap** (SUN): `dyme://sun?picc_data=…&cmac=…` |
| Can it be copied? | Yes: anyone can clone the URL onto another sticker. Fine for self-control. | No: each tap makes a new signed code, and a reused code is rejected |
| Setup | Setup → **Pair a new sticker**, hold a blank sticker to the phone | Configure once with a tool (below), then enter the class **setup code** on each phone |

## Personal sticker (2 minutes)

1. Buy blank NTAG213 stickers (anti-metal ones if they go on a metal desk).
2. Run Dyme on a physical iPhone → Setup → **Pair a new sticker** → hold the sticker to the top of the phone.
3. Today → **Scan sticker to focus**: tap once to start a session (detours shielded), tap again to end it.

## Classroom sticker (NTAG 424 DNA with SUN)

### 1. Buy
- NTAG 424 DNA stickers or cards. Sold by NFC shops as "NTAG 424 DNA" (not "NTAG 424 DNA TT" unless you want tamper loops).
- Anti-metal variants for metal desks. Order a few extra for testing.

### 2. Get a configuration tool
Writing SUN settings and keys takes the chip's authenticated commands, which ordinary "NFC writer" apps don't support. Options:
- **NXP TagXplorer** (desktop) with a **USB PC/SC NFC reader** (e.g. ACR1252U). This is NXP's reference tool for 424 DNA.
- **NXP TagWriter** (Android) has NTAG 424 DNA options in recent versions. *Unverified*: check that your version can set SDM/SUN mirroring and change keys before you rely on it.
- Later, Dyme can configure the stickers itself (a teacher "provision" screen). Not in the MVP because it needs real tags to test.

### 3. Generate keys (once per school per term)
```sh
openssl rand -hex 16   # K0 – app master key (only the admin keeps this)
openssl rand -hex 16   # K1 – SDM meta-read key (decrypts the UID + counter)
openssl rand -hex 16   # K2 – SDM file-read key (signs each tap)
```
Store K0 in a password manager. Anyone with K0 can rewrite the stickers.

### 4. Configure each sticker
In the tool, on the NDEF file (file 02):
1. **NDEF URL** (URI record):
   `dyme://sun?picc_data=00000000000000000000000000000000&cmac=0000000000000000`
   (32 zeros, then 16 zeros. The chip overwrites them on every read.)
2. **Secure Dynamic Messaging: ON**
   - UID mirroring: **ON**, SDM read counter mirroring: **ON**
   - **Encrypted PICC data** at the offset of the 32 zeros after `picc_data=`
   - PICC data key (SDMMetaRead) = **key 1**
   - SDM file-read key (SDMFileRead) = **key 2**
   - **SDMMACInputOffset = SDMMACOffset** = the offset of the 16 zeros after `cmac=` (the MAC covers an empty input, which is what Dyme checks)
   - Encrypted file data: **OFF**
3. **Change keys**: key 0 → K0, key 1 → K1, key 2 → K2 (factory keys are all zeros).
4. **Access rights**: NDEF file *write* and *change settings* = key 0 only; *read* = free. Students can't rewrite or reconfigure the sticker.
5. Read the sticker with any NFC app twice: `picc_data` and `cmac` should change every time.

### 5. Put the keys on the phones
The setup code is `dyme424:<K1>:<K2>` (never include K0):
```
dyme424:00112233445566778899AABBCCDDEEFF:FFEEDDCCBBAA99887766554433221100
```
On each phone: Dyme → Setup → **Classroom stickers** → paste the code → Save. It's stored in the iOS Keychain.

Bench test with factory tags: SUN with all-zero keys gives the code `dyme424:` + 32 zeros + `:` + 32 zeros. Never deploy with zero keys.

### 6. Test on a physical iPhone (XS or later)
1. Today → **Scan sticker to focus** → tap the classroom sticker → "Focus on".
2. Scan again → "Session ended".
3. Replay test: read the sticker with another NFC app, copy the URL, scan the sticker in Dyme, then open the copied URL (e.g. paste it in Notes and tap it). Dyme must say the code was already used.
4. Wrong-class test: save a different setup code → scanning must fail.

### 7. Place
At the teacher's desk, under a laminated sleeve, label "Dyme: tap to unlock". One sticker per room. Rotate keys (steps 3–5) each term.

## Known limits (MVP)
- **Counters are per phone.** A student who reads the sticker with another app and keeps the URL could use it *once* on a phone that hasn't seen a newer tap. Fix in phase 2: verify on the server with one counter per sticker for the whole school, and scope each unlock to a window (e.g. until the bell).
- **Keys live on the phones.** A jailbroken phone could extract K1/K2. Acceptable for a one-school pilot. Server-side verification removes it.
- **Uninstall / revoke.** NFC protects the in-app unlock, not deleting the app or revoking Screen Time in Settings. The teacher dashboard should show "protection off" (CLAUDE.md, Idea 3).
- **Background reading.** iOS background tag reading reliably opens apps for **universal links** (`https://your-domain/...`), and probably not for `dyme://`. For the MVP, use the in-app **Scan** button. Once you own a domain, switch the template to `https://<domain>/t?picc_data=…&cmac=…` and add Associated Domains. Dyme already accepts any URL that carries the two parameters.

Reference: NXP AN12196 (NTAG 424 DNA features and hints). Dyme's verifier is tested against its published SUN example.
