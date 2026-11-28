# MacTools

A tiny native macOS menu-bar toolkit (formerly SwitchOS):

- **Option–Tab** switches between windows of the current application.
- Hold **Shift** to move backward, or press **Escape** to cancel.
- **Keep Mac Awake While Open** prevents idle system sleep while ongoing work runs.
- **Restart Audio…** restarts the macOS Core Audio service when sound stops working.

MacTools has no dock icon, settings window, analytics, network access, or third-party dependencies. It lives in the menu bar and needs Accessibility permission so it can capture the shortcuts and focus windows.
The normal macOS **Command–Tab** application switcher is left completely untouched.

The stay-awake toggle verifies its assertion with macOS and lets the display turn off to save power. It turns itself off when the system sleeps. Closing the lid, choosing Sleep, low battery, and thermal protection still force sleep.

To reset audio, click the MacTools menu bar icon, then **Restart Audio…** and approve the macOS administrator prompt. Sound and microphone input briefly stop while macOS relaunches Core Audio. Wait a few seconds before testing playback. This may fix a stuck audio service; it does not reinstall third-party drivers. Cancelling the prompt leaves audio unchanged.

Do not run intensive work with the MacBook inside a bag or with blocked vents. MacTools does not control the fans or thermal protection.

## Build and run

```sh
./scripts/build-app.sh
open .build/MacTools.app
```

On first launch, allow MacTools in **System Settings → Privacy & Security → Accessibility**. The menu shows **Shortcut ready** when the keyboard hook is registered; it retries automatically after you grant access.

Keep the app at a stable location, such as `/Applications/MacTools.app`. If a rebuilt app stops responding despite an enabled Accessibility entry, remove that entry and add the current app again. Ad-hoc signed builds may need renewed approval after rebuilding. Set `MACTOOLS_SIGN_IDENTITY` to a stable code-signing identity when available.

To launch it automatically, add `.build/MacTools.app` under **System Settings → General → Login Items**.

## Development

The Swift package is organized by feature:

- `App/` — app lifecycle and menu-bar integration.
- `WindowSwitcher/` — keyboard shortcuts and window selection.
- `StayAwake/` — idle sleep prevention.
- `Audio/` — audio service recovery.

Run the tests from this directory:

```sh
swift test
```
