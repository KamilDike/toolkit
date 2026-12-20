# Toolkit

Personal tools and reusable configuration for setting up a development machine.

| Path | Purpose |
| --- | --- |
| `configs/zed/` | Zed editor configuration |
| `apps/mactools/` | Native macOS menu-bar utilities |
| `apps/monitor-control/` | DDC/CI monitor controls for Windows |

## Zed

Review `configs/zed/settings.json`, then copy it to `~/.config/zed/settings.json` on macOS or Linux. Back up any existing settings first. Install the Material Icon Theme extension if needed.

## MacTools

See [MacTools](apps/mactools/README.md) for build, usage, and testing instructions.

## Monitor Control

Run the Toolkit tray app from the repository root on Windows.

```powershell
powershell.exe -NoProfile -STA -ExecutionPolicy RemoteSigned -File .\apps\monitor-control\Toolkit.ps1
```

Click the **Toolkit** icon by the clock to open Monitor Control. Right-click it to access the menu or exit Toolkit. Windows may place the icon behind the taskbar overflow arrow. To launch Toolkit when you sign in, put a shortcut to the command in the Windows Startup folder (`shell:startup`).

The tray menu has two profiles for the primary monitor. Adjust the image, then use **Zapisz aktualne jako** to save **Dynamic Gaming** or **Immersion**. Select a saved profile by name to apply it. Saving to an existing slot replaces that snapshot. Profiles include the brightness, contrast, and a supported color preset. RGB gain is saved when a user preset is active. On the AOC CQ32G4VE, **Immersion** also stores the monitor's gamma setting. Profiles are stored per Windows user under `%LOCALAPPDATA%\KamilDike\Toolkit\profiles`. Immersion reuses the saved Singleplayer profile.

Use **Automatyczna jasnosc** in the tray menu to turn on scheduled brightness. **Ustawienia** lets you set two transition times and brightness levels. The defaults are 40% from 08:00 and 25% from 20:00, in local time. Toolkit applies the current level at startup and when a period changes. A manually selected profile takes precedence until the next transition while Toolkit is running. The schedule controls the primary monitor's brightness and is stored in `%LOCALAPPDATA%\KamilDike\Toolkit\brightness-schedule.json`.

To open Monitor Control directly, run this command.

```powershell
powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File .\apps\monitor-control\MonitorControl.ps1
```

Select a monitor to view and change its brightness, contrast, color preset, and RGB gain where supported. Changes are sent when you click **Apply**. Some monitors require a user color preset before allowing RGB changes. Add `-List` to print the current values without opening a window. If no settings appear, check that DDC/CI is enabled in the monitor menu.
