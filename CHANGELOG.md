# Changelog

## 3.0.1: Android, critical fix (replaces 3.0.0)

- **Fixes the bug that made 3.0.0 unable to see any card as in stock.** The store sends
  the text `"$undefined"` in `isDisabled` when a card is available; the app read that as
  "out of stock". Only a real `true` now means out of stock. **If you installed 3.0.0,
  install 3.0.1 over it.** It's signed with the same key, so it updates in place, and
  your sign-in and settings are kept.

## 2.2.1: Critical fix: in-stock cards were read as out of stock

- **Bug (all versions before this one, Python and Android):** the store sends the
  text `"$undefined"` (React's marker for "no value") in `isDisabled` when a card is
  **available**, and the real boolean `true` only when it is out of stock. The watcher
  tested the value for truthiness, so `"$undefined"` counted as disabled and an
  in-stock card was reported as out of stock. **No restock of any card could ever be
  detected or alerted.** Now only a real `true` means out of stock.
- The daily "alive" message lists each card and its state (and marks ignored cards),
  instead of a bare "N in stock".
- The Android app has the same fix: see 3.0.1 below. **Do not use the 3.0.0 app file.**

## 2.2.0: Always-on Azure server, alert retries, daily heartbeat

- **Azure server** (`deploy/azure/`, guide in `docs/azure-server.md`):
  `create-vm.sh` makes one small VM (default Central India, B2ats_v2, 30 GB
  Standard HDD) that installs the watcher on first boot; `finish-setup.sh`
  copies your settings and sign-in and installs the service; `prices.py`
  compares VM prices per region first. The guide covers cost, what to do when
  the sign-in expires, and rebuilding everything from a fresh clone.
- **Alerts are retried** (3 attempts) for ntfy and email, so one network
  hiccup can't swallow a restock alert.
- **Daily "alive" push** (ntfy, quiet, 09:00 by default): checks OK/failed and
  the last result. If it stops arriving, the watcher or server is down.
  Config: `"heartbeat": {"enabled": true, "hour": 9, "timezone": "Asia/Kolkata"}`
  (own timezone, independent of the machine's clock).
- **Existing VM route** (`deploy/azure/use-existing-vm.sh`, `provision-vm.sh`):
  adds the watcher to a VM you already have as a separate user and service,
  through Azure's run command (no SSH key needed to start). Nothing that
  already runs on the VM is touched.
- **Quick retries for temporary errors**: the store's own 503s and short network
  drops are retried after 20 s and 60 s before a check counts as failed. Only
  5xx and network errors are retried. A calmer alert after 6 failed checks
  (`trouble_after_failures`) says whether it's Microsoft's errors or the
  server's connection, and a "store is back" push follows when it clears.
- systemd service never stops restarting after crashes; `push-session.sh`
  uses the Azure VM key automatically.

## 3.0.0: Android app

- First stable **Android app** release: native, **58 KB**, no libraries.
  Checks the store itself every 10 minutes with exact alarms, has its own
  notifications, and supports in-app Microsoft sign-in.
- Signed with a dedicated release key (future updates install over it).
- The app reschedules itself when opened if its alarm went missing (e.g.
  after a force-stop or a "phone cleaner").
- Size & battery report: ~0.3% battery a day, ~6 MB data a day, longest
  overnight gap 15 min (see `android/README.md`).

## 3.0.0-alpha2: Android in-app sign-in and settings

- **Sign in with Microsoft inside the app**: no computer or `session.json`
  needed. The WebView is only loaded on the sign-in screen.
- **Settings**: check interval, cards to watch or ignore, store region.
- **Quick retry**: after a failed check (Microsoft 503s, brief network
  drops), one retry a minute later, then back to the normal interval.
- Overnight test (M3) passed on a Realme: checks every ~10 min, longest gap
  15 min, ~0.3% battery a day. ~58 KB.

## 3.0.0-alpha1: Android app (in progress)

- **Native Android app** in `android/`: checks the store itself and shows its
  own notifications (no server, ntfy or Python). Plain Java, no libraries,
  **~53 KB**.
- Exact alarms every 10 minutes that may fire in Doze. Nothing runs between
  checks, and it restarts after a reboot or app update.
- Sign-in by importing the desktop `session.json`. Refreshed cookies are
  kept.
- On-phone diagnostics: every check with the gap since the previous one,
  result and data used.

## 2.1.1: Lite by default

- **Fix (macOS):** the long-running watcher no longer keeps a hidden
  Edge/Chrome open. On macOS that hidden browser took over the Dock icon:
  clicking Edge showed the menu bar but no window. Whenever `session.json`
  exists (`login` always writes it), `auth: auto` now uses it, so `run` and
  `check` use lite mode with no browser. The browser profile is only used
  briefly by `login` and `export-session`.
- Signed-out alert on a desktop now suggests `export-session` first.

## 2.1.0: Lite mode

- **Browserless "lite" fetcher**: checks the store with plain HTTP requests
  carrying the cookies from `session.json`. Uses only the Python standard
  library: no Playwright, no Chromium. About 0.7 s and 140 KB per check.
- Lite mode saves cookies Microsoft refreshes back to `session.json` (same
  format, so browser mode can still read it) and reloads the file when a
  fresh copy arrives.
- New `fetcher` setting: `auto` (browser with a local profile, lite with
  `session.json`), `browser`, or `lite`.
- `./setup.sh --lite`: install without Playwright or a browser, for servers
  and phones.
- `--version` flag. `check` and `run` print the version, sign-in mode and
  fetcher.
- Lite requests identify themselves as `Rewards_Watcher/<version>`.

## 2.0.0: Keep it running

- **Server mode**: portable `session.json` sign-in, `export-session`,
  `deploy/push-session.sh`, systemd service via `deploy/install-service.sh`,
  Linux installer.
- **macOS background agent**: `deploy/macos-agent.sh` (starts at login,
  restarts on crash, survives closing the terminal).

## 1.0.0: Initial release

- Restock watcher for the Microsoft Rewards gift card store.
- Alerts: ntfy (phone), email (SMTP), Mac notifications, WhatsApp (CallMeBot).
- Restock history, setup wizard, one-command installer.
