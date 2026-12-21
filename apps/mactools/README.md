# MacTools

A tiny native macOS menu-bar toolkit (formerly SwitchOS):

- **Option–Tab** switches between windows of the current application.
- Hold **Shift** to move backward, or press **Escape** to cancel.
- **Keep Mac Awake** keeps work running with the lid open or closed.
- **Restart Audio…** restarts the macOS Core Audio service when sound stops working.
- **Displays…** adjusts external monitor brightness and switches inputs on the AOC 24G2.
- **Local Ports…** lists local sockets and lets you stop processes you own.
- **AI Usage…** tracks Codex usage across ChatGPT accounts.
- **Favorite Scripts** runs saved scripts in Terminal with one click.

MacTools lives in the menu bar and has no Dock icon, analytics, or third-party dependencies. AI Usage uses the installed Codex CLI to connect to ChatGPT. The window switcher needs Accessibility permission to capture its shortcut and focus windows.
The normal macOS **Command–Tab** application switcher is left completely untouched.

## Choose which tools to load

Open the MacTools menu and select **Open Configuration…**. This creates `~/Library/Application Support/MacTools/config.json` with all tools enabled on first use. Edit the list, save the file, then quit and reopen MacTools. For example, to run only Local Ports:

```json
{
  "enabledFeatures": ["localPorts"]
}
```

The available values are `windowSwitcher`, `stayAwake`, `audioReset`, `localPorts`, `aiUsage`, `favoriteScripts`, and `displays`. An empty list disables every tool. A missing file enables all tools. If MacTools can’t load the file, it leaves the tools disabled and keeps **Open Configuration…** available so you can repair it.

If **Keep Mac Awake** is on, turn it off before removing `stayAwake` to restore normal sleep. The setting is system-wide and persists after MacTools quits.

When launching MacTools from Terminal, set `MACTOOLS_CONFIG` to the absolute path of a different JSON file to use that configuration. The `mactools` command reads the same file and requires `favoriteScripts` for `favorite add`.

## Use the tools

Open **Displays…** to adjust the backlight of a DDC/CI monitor. Install [m1ddc](https://github.com/waydabber/m1ddc) in `/opt/homebrew/bin` or `/usr/local/bin` first. For a test build, set `MACTOOLS_M1DDC` to an absolute path when launching MacTools from Terminal. If you already have a configuration file, add `displays` to `enabledFeatures` and reopen MacTools.

On the AOC 24G2, enable **Extra → DDC/CI** in the monitor menu. **Input** shows the active source and lets you switch between HDMI 1, HDMI 2, and DisplayPort. Keep the monitor’s input button within reach when switching away from the Mac.

Select **Utilities → Keep Mac Awake** and approve the macOS administrator prompt to disable system sleep with the lid open or closed. The setting applies on battery and external power and stays on after MacTools quits. Select the checked item again and approve the prompt to restore normal sleep. From Terminal, you can also restore it with `sudo pmset -a disablesleep 0`. Run `pmset -g` to check the setting. A `SleepDisabled 1` entry means the override is active.

To reset audio, choose **Utilities → Restart Audio…** in the MacTools menu and approve the macOS administrator prompt. Sound and microphone input briefly stop while macOS relaunches Core Audio. Wait a few seconds before testing playback. This may fix a stuck audio service; it does not reinstall third-party drivers. Cancelling the prompt leaves audio unchanged.

Do not run intensive work with the MacBook inside a bag or with blocked vents. MacTools does not control the fans or thermal protection.

Open **Local Ports…** to see TCP listeners and unconnected UDP sockets visible to your account. The **Project** column uses the process’s working directory to identify a Git checkout or package, for example `Forma / apps/web`. Select a row to see its working directory when macOS makes it available. Choose **Stop Process…** and confirm to send SIGTERM to its process. This can stop services on other ports owned by that process. Use **Refresh** or **Command–R** to check again.

Open **AI Usage… → Settings → Add Account…** to sign in to each ChatGPT account you want to monitor. If sign-in is blocked, enable device code authorization in that account’s ChatGPT Security settings. In the browser, check that you’re signed in to the intended account before entering the code. MacTools displays the accounts together and refreshes every five minutes. Use **Refresh** or **Command–R** to check immediately.

Codex manages the sign-in and stores each account’s credentials under its own private directory in `~/Library/Application Support/MacTools/AIUsage`. Removing an account deletes that directory. The monitor uses separate sign-ins from Codex Desktop and your terminal.

Choose **Favorite Scripts → Add Script…** to save an executable script. If needed, add a shebang such as `#!/bin/zsh` and make it executable with `chmod +x path/to/script`. Click its name under **Favorite Scripts** to run it in a new Terminal session from the script’s folder. On the first run, macOS may ask to let MacTools control Terminal. **Remove Favorite** removes the shortcut.

For long-running scripts, check **Show Start and Stop in the menu** when adding or editing a favorite, or use `mactools favorite add ./scripts/dev.sh --toggle`. A checkmark and **Stop** appear when you reopen the menu while the job runs. Stop sends SIGTERM to the Terminal job and its process group. Quitting MacTools leaves the job running. Only launches made with the toggle are tracked. Stop the job before removing the shortcut or switching back with `--once`.

To add a favorite from Terminal, put a symlink to `scripts/mactools` in a directory on your `PATH` after building the app. For example, on a Mac with Homebrew on Apple silicon, run the following from the MacTools directory:

```sh
ln -s "$PWD/scripts/mactools" /opt/homebrew/bin/mactools
```

Then run `mactools favorite add ./scripts/dev.sh` from the directory containing the script’s relative path. The command saves the favorite without running it. Open **Favorite Scripts** to see it.

Add an optional SF Symbol icon and description from Terminal:

```sh
mactools favorite add ./scripts/dev.sh --icon hammer --description "Start the development server"
```

In the menu, choose **Add Script…**, select the file, and fill in either field. Scripts use a terminal icon by default. Hover over the saved script to see its description and path. To edit an existing favorite, select the same file again. From Terminal, re-run the command with the fields you want to update. Pass an empty string, such as `--description ""`, to clear a field.

## Build and run

```sh
./scripts/build-app.sh
open .build/MacTools.app
```

If the window switcher is enabled, allow MacTools in **System Settings → Privacy & Security → Accessibility**. MacTools retries automatically after you grant access. Use **Utilities → Option–Tab Window Switching** in the MacTools menu to turn the shortcut on or off. MacTools remembers your choice after quitting.

Keep the app at a stable location, such as `/Applications/MacTools.app`. If a rebuilt app stops responding despite an enabled Accessibility entry, remove that entry and add the current app again. Ad-hoc signed builds may need renewed approval after rebuilding. Set `MACTOOLS_SIGN_IDENTITY` to a stable code-signing identity when available.

Choose **Launch at Login** in the MacTools menu to open the current copy when you sign in. Select it again to turn it off. This takes effect at your next login and manages `~/Library/LaunchAgents/local.MacTools.login.plist`. If you added MacTools separately in **System Settings → General → Login Items**, remove that entry there.

## Development

The Swift package is organized by feature:

- `App/` — app lifecycle and menu-bar integration.
- `WindowSwitcher/` — keyboard shortcuts and window selection.
- `StayAwake/` — the system-wide sleep toggle.
- `Audio/` — audio service recovery.
- `Displays/` — external display brightness and input selection.
- `LocalPorts/` — socket discovery and process termination.
- `AIUsage/` — isolated account sign-in and Codex usage monitoring.
- `FavoriteScripts/` — saved scripts and Terminal launches.

Run the tests from this directory:

```sh
swift test
```

To regenerate the app and menu bar icons:

```sh
mkdir -p .build
swift scripts/generate-icon.swift .build/AppIcon.iconset Sources/MacTools/Resources/MenuBarIcon.pdf
iconutil -c icns .build/AppIcon.iconset -o Resources/AppIcon.icns
```
