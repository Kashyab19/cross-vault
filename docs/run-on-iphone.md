# Run CrossVault on your iPhone (free Apple ID — no paid account)

You can run the app on your own iPhone for free. The only catch: with a free Apple ID the
app **expires after 7 days** and must be re-run from Xcode to refresh it. That's fine for
personal use.

## One-time setup

1. **Open the project**
   ```
   open "CrossVault.xcodeproj"
   ```
   (Run from the `CrossVault` folder. If the project is missing, run `xcodegen generate` first.)

2. **Add your Apple ID to Xcode**
   Xcode ▸ Settings ▸ Accounts ▸ “+” ▸ Apple ID ▸ sign in with your normal (free) Apple ID.

3. **Set the signing team**
   - In the left sidebar click the blue **CrossVault** project ▸ target **CrossVault** ▸ **Signing & Capabilities** tab.
   - Check **Automatically manage signing**.
   - **Team:** pick your name **(Personal Team)**.
   - If you see a bundle-id conflict error, change **Bundle Identifier** to something unique,
     e.g. `com.<yourname>.crossvault` (note it — see "Re-generating" below).

4. **Plug in your iPhone**
   - Connect via USB and **Trust** the computer when prompted on the phone.
   - First time only: on the phone, **Settings ▸ General ▸ VPN & Device Management ▸**
     your Apple ID ▸ **Trust** (lets your phone run apps you signed).
   - Enable **Developer Mode** if prompted: Settings ▸ Privacy & Security ▸ Developer Mode ▸ On ▸ restart.

## Run it

- In Xcode's top toolbar, set the run destination (the device dropdown) to **your iPhone**.
- Press **⌘R** (or the ▶︎ Run button).
- The app installs and launches on your phone.

## Test the security flow on-device

1. **Create your vault** — set a passphrase (8+ chars).
2. **Save your recovery key** — write down the shown `XXXX-XXXX-…` code, tick the box, Done.
3. **Add a card** — “+”, fill title/bank/number/CVV, Save.
4. **Lock** (top-left), then reopen — it should offer **Face ID** unlock (one glance).
5. **Tap a card** — sensitive fields are masked; the eye / copy buttons require **Face ID**.

## Notes

- **7-day expiry:** when the app stops launching (“unable to verify”), just re-run from Xcode (⌘R).
- **Data stays on the phone** for now (local-only). Cross-device sync is a later step (a free
  encrypted backend like Supabase, or the paid CloudKit route).
- **Face ID on a real phone** works out of the box. (The simulator needs Features ▸ Face ID ▸
  Enrolled to simulate it.)

## Re-generating the Xcode project

The project is generated from `project.yml` via XcodeGen. If you change `project.yml`, run:
```
xcodegen generate
```
If you changed the **Bundle Identifier** in Xcode and don't want it overwritten, also update
`PRODUCT_BUNDLE_IDENTIFIER` in `project.yml` to match.
