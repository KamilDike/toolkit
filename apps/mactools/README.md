# MacTools

A tiny native macOS menu-bar toolkit (formerly SwitchOS):

- **Option–Tab** switches between windows of the current application.
- Hold **Shift** to move backward, or press **Escape** to cancel.
- **Keep Mac Awake** keeps work running with the lid open or closed.
- **Restart Audio…** restarts the macOS Core Audio service when sound stops working.
- **Local Ports…** lists local sockets and lets you stop processes you own.
- **AI Usage…** tracks Codex usage across ChatGPT accounts.
- **Favorite Scripts** runs saved scripts in Terminal with one click.

MacTools has no Dock icon, analytics, or third-party dependencies. AI Usage uses the installed Codex CLI to connect to ChatGPT. It lives in the menu bar and needs Accessibility permission so it can capture the shortcuts and focus windows.
The normal macOS **Command–Tab** application switcher is left completely untouched.

Select **Keep Mac Awake** and approve the macOS administrator prompt to disable system sleep with the lid open or closed. The setting applies on battery and external power and stays on after MacTools quits. Select the checked item again and approve the prompt to restore normal sleep. From Terminal, you can also restore it with `sudo pmset -a disablesleep 0`. Run `pmset -g` to check the setting. A `SleepDisabled 1` entry means the override is active.

To reset audio, click the MacTools menu bar icon, then **Restart Audio…** and approve the macOS administrator prompt. Sound and microphone input briefly stop while macOS relaunches Core Audio. Wait a few seconds before testing playback. This may fix a stuck audio service; it does not reinstall third-party drivers. Cancelling the prompt leaves audio unchanged.

Do not run intensive work with the MacBook inside a bag or with blocked vents. MacTools does not control the fans or thermal protection.

Open **Local Ports…** to see TCP listeners and unconnected UDP sockets visible to your account. The **Project** column uses the process’s working directory to identify a Git checkout or package, for example `Forma / apps/web`. Select a row to see its working directory when macOS makes it available. Choose **Stop Process…** and confirm to send SIGTERM to its process. This can stop services on other ports owned by that process. Use **Refresh** or **Command–R** to check again.

Open **AI Usage… → Settings → Add Account…** to sign in to each ChatGPT account you want to monitor. If sign-in is blocked, enable device code authorization in that account’s ChatGPT Security settings. In the browser, check that you’re signed in to the intended account before entering the code. MacTools displays the accounts together and refreshes every five minutes. Use **Refresh** or **Command–R** to check immediately.

Codex manages the sign-in and stores each account’s credentials under its own private directory in `~/Library/Application Support/MacTools/AIUsage`. Removing an account deletes that directory. The monitor uses separate sign-ins from Codex Desktop and your terminal.

Choose **Favorite Scripts → Add Script…** to save an executable script. If needed, add a shebang such as `#!/bin/zsh` and make it executable with `chmod +x path/to/script`. Click its name under **Favorite Scripts** to run it in a new Terminal session from the script’s folder. On the first run, macOS may ask to let MacTools control Terminal. **Remove Favorite** removes the shortcut.

To add a favorite from Terminal, put a symlink to `scripts/mactools` in a directory on your `PATH` after building the app. For example, on a Mac with Homebrew on Apple silicon, run the following from the MacTools directory:

```sh
ln -s "$PWD/scripts/mactools" /opt/homebrew/bin/mactools
```

Then run `mactools favorite add ./scripts/dev.sh` from the directory containing the script’s relative path. The command saves the favorite without running it. Open **Favorite Scripts** to see it.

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
- `StayAwake/` — the system-wide sleep toggle.
- `Audio/` — audio service recovery.
- `LocalPorts/` — socket discovery and process termination.
- `AIUsage/` — isolated account sign-in and Codex usage monitoring.
- `FavoriteScripts/` — saved scripts and Terminal launches.

Run the tests from this directory:

```sh
swift test
```
