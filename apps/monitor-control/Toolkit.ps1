#Requires -Version 5.1
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
if ($PSVersionTable.PSEdition -ne 'Desktop') {
    throw 'Run this script with Windows PowerShell (powershell.exe).'
}

$firstInstance = $false
$mutex = New-Object System.Threading.Mutex($true, 'Local\KamilDike.Toolkit.Tray', [ref]$firstInstance)
if (-not $firstInstance) {
    $mutex.Dispose()
    return
}

try {
    Add-Type -AssemblyName System.Windows.Forms
    Add-Type -AssemblyName System.Drawing
    if (-not ('Toolkit.TrayWindows' -as [type])) {
        Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;

namespace Toolkit
{
    public static class TrayWindows
    {
        [DllImport("user32.dll")]
        public static extern bool DestroyIcon(IntPtr icon);
        [DllImport("user32.dll", CharSet = CharSet.Unicode)]
        private static extern IntPtr FindWindow(string className, string title);
        [DllImport("user32.dll")]
        private static extern bool IsIconic(IntPtr window);
        [DllImport("user32.dll")]
        private static extern bool IsWindowVisible(IntPtr window);
        [DllImport("user32.dll")]
        private static extern bool ShowWindowAsync(IntPtr window, int command);
        [DllImport("user32.dll")]
        private static extern bool SetForegroundWindow(IntPtr window);

        public static bool ShowMonitorControl()
        {
            var window = FindWindow(null, "Toolkit Monitor Control");
            if (window == IntPtr.Zero)
                return false;
            if (IsIconic(window))
                ShowWindowAsync(window, 9); // SW_RESTORE
            else if (!IsWindowVisible(window))
                ShowWindowAsync(window, 5); // SW_SHOW
            SetForegroundWindow(window);
            return true;
        }
    }
}
'@
    }

    function New-MonitorIcon {
        $bitmap = New-Object System.Drawing.Bitmap(32, 32)
        $graphics = [System.Drawing.Graphics]::FromImage($bitmap)
        $handle = [IntPtr]::Zero
        try {
            $graphics.FillRectangle([System.Drawing.Brushes]::RoyalBlue, 2, 3, 28, 21)
            $graphics.FillRectangle([System.Drawing.Brushes]::White, 5, 6, 22, 15)
            $graphics.FillRectangle([System.Drawing.Brushes]::RoyalBlue, 14, 24, 4, 3)
            $graphics.FillRectangle([System.Drawing.Brushes]::RoyalBlue, 9, 27, 14, 3)
            $handle = $bitmap.GetHicon()
            return [System.Drawing.Icon]::FromHandle($handle).Clone()
        } finally {
            if ($handle -ne [IntPtr]::Zero) { [void][Toolkit.TrayWindows]::DestroyIcon($handle) }
            $graphics.Dispose()
            $bitmap.Dispose()
        }
    }

    [System.Windows.Forms.Application]::EnableVisualStyles()
    $panel = @{ Process = $null }
    $tray = New-Object System.Windows.Forms.NotifyIcon
    $menu = New-Object System.Windows.Forms.ContextMenuStrip
    $context = New-Object System.Windows.Forms.ApplicationContext
    $icon = New-MonitorIcon
    $panelPath = Join-Path $PSScriptRoot 'MonitorControl.ps1'
    $profileFolder = Join-Path $env:LOCALAPPDATA 'KamilDike\Toolkit\profiles'
    $profileLabels = [ordered]@{
        DynamicGaming = 'Dynamic Gaming'
        Singleplayer  = 'Immersion'
    }
    $profileItems = @{}
    $profileJob = @{ Process = $null; Action = ''; Name = '' }
    $profileTimer = New-Object System.Windows.Forms.Timer
    $profileTimer.Interval = 250
    $schedulePath = Join-Path (Split-Path -Parent $profileFolder) 'brightness-schedule.json'
    $scheduleState = @{
        Values = [pscustomobject]@{
            Enabled = $false
            DayStart = 8 * 60
            DayBrightness = 40
            NightStart = 20 * 60
            NightBrightness = 25
        }
        Completed = ''
        RetryAfter = [datetime]::MinValue
    }
    if ([IO.File]::Exists($schedulePath)) {
        try {
            $saved = Get-Content -Raw -LiteralPath $schedulePath | ConvertFrom-Json
            if ($saved.Enabled -is [bool] -and $saved.DayStart -in (0..1439) -and
                $saved.NightStart -in (0..1439) -and $saved.DayStart -ne $saved.NightStart -and
                $saved.DayBrightness -in (0..100) -and $saved.NightBrightness -in (0..100)) {
                $scheduleState.Values = $saved
            }
        } catch {
            # Use the disabled defaults if the saved schedule cannot be loaded.
        }
    }
    $scheduleTimer = New-Object System.Windows.Forms.Timer
    $scheduleTimer.Interval = 15000

    function Get-BrightnessPeriod([datetime]$Now, $Values) {
        $day = $Now.Date.AddMinutes($Values.DayStart)
        $night = $Now.Date.AddMinutes($Values.NightStart)
        if ($day -gt $Now) { $day = $day.AddDays(-1) }
        if ($night -gt $Now) { $night = $night.AddDays(-1) }
        if ($day -gt $night) {
            return @{ Key = $day.ToString('yyyyMMddHHmm') + ':' + $Values.DayBrightness; Brightness = $Values.DayBrightness }
        }
        return @{ Key = $night.ToString('yyyyMMddHHmm') + ':' + $Values.NightBrightness; Brightness = $Values.NightBrightness }
    }

    function Save-BrightnessSchedule($Values) {
        try {
            $folder = Split-Path -Parent $schedulePath
            [void][IO.Directory]::CreateDirectory($folder)
            $temporary = Join-Path $folder ([IO.Path]::GetRandomFileName())
            try {
                [IO.File]::WriteAllText($temporary, ($Values | ConvertTo-Json))
                if ([IO.File]::Exists($schedulePath)) {
                    [IO.File]::Replace($temporary, $schedulePath, [NullString]::Value)
                } else {
                    [IO.File]::Move($temporary, $schedulePath)
                }
            } finally {
                if ([IO.File]::Exists($temporary)) { [IO.File]::Delete($temporary) }
            }
            $scheduleState.Values = $Values
            $scheduleState.Completed = ''
            $scheduleState.RetryAfter = [datetime]::MinValue
            $enableSchedule.Checked = $Values.Enabled
            Update-ScheduledBrightness
        } catch {
            [void][System.Windows.Forms.MessageBox]::Show($_.Exception.Message, 'Toolkit')
        }
    }

    function Edit-BrightnessSchedule {
        $dialog = New-Object System.Windows.Forms.Form
        $dialog.Text = 'Automatyczna jasnosc'
        $dialog.ClientSize = New-Object System.Drawing.Size(336, 138)
        $dialog.StartPosition = 'CenterScreen'
        $dialog.FormBorderStyle = 'FixedDialog'
        $dialog.MaximizeBox = $false
        $dialog.MinimizeBox = $false
        $values = $scheduleState.Values
        $editors = @{}
        try {
            foreach ($row in @(
                @{Name = 'Day'; Label = 'Dzien od'; Y = 16},
                @{Name = 'Night'; Label = 'Wieczor od'; Y = 52}
            )) {
                $label = New-Object System.Windows.Forms.Label
                $label.Text = $row.Label
                $label.AutoSize = $true
                $label.Location = New-Object System.Drawing.Point(12, $row.Y)
                $dialog.Controls.Add($label)
                $time = New-Object System.Windows.Forms.DateTimePicker
                $time.AccessibleName = $row.Label
                $time.Format = 'Custom'
                $time.CustomFormat = 'HH:mm'
                $time.ShowUpDown = $true
                $time.SetBounds(95, $row.Y, 82, 24)
                $time.Value = [datetime]::Today.AddMinutes($values.($row.Name + 'Start'))
                $dialog.Controls.Add($time)
                $brightness = New-Object System.Windows.Forms.NumericUpDown
                $brightness.AccessibleName = 'Jasnosc ' + $row.Label
                $brightness.SetBounds(195, $row.Y, 62, 24)
                $brightness.Value = $values.($row.Name + 'Brightness')
                $dialog.Controls.Add($brightness)
                $percent = New-Object System.Windows.Forms.Label
                $percent.Text = '%'
                $percent.AutoSize = $true
                $percent.Location = New-Object System.Drawing.Point(263, $row.Y)
                $dialog.Controls.Add($percent)
                $editors[$row.Name] = @{ Time = $time; Brightness = $brightness }
            }
            $save = New-Object System.Windows.Forms.Button
            $save.Text = 'Zapisz'
            $save.SetBounds(163, 101, 75, 24)
            $dialog.Controls.Add($save)
            $cancel = New-Object System.Windows.Forms.Button
            $cancel.Text = 'Anuluj'
            $cancel.DialogResult = 'Cancel'
            $cancel.SetBounds(249, 101, 75, 24)
            $dialog.Controls.Add($cancel)
            $dialog.AcceptButton = $save
            $dialog.CancelButton = $cancel
            $save.Add_Click({
                if ($editors.Day.Time.Value.ToString('HH:mm') -eq $editors.Night.Time.Value.ToString('HH:mm')) {
                    [void][System.Windows.Forms.MessageBox]::Show($dialog, 'Ustaw dwie rozne godziny.', 'Toolkit')
                    return
                }
                $dialog.DialogResult = 'OK'
            })
            if ($dialog.ShowDialog() -eq 'OK') {
                Save-BrightnessSchedule ([pscustomobject]@{
                    Enabled = $values.Enabled
                    DayStart = $editors.Day.Time.Value.Hour * 60 + $editors.Day.Time.Value.Minute
                    DayBrightness = [int]$editors.Day.Brightness.Value
                    NightStart = $editors.Night.Time.Value.Hour * 60 + $editors.Night.Time.Value.Minute
                    NightBrightness = [int]$editors.Night.Brightness.Value
                })
            }
        } finally { $dialog.Dispose() }
    }

    function Open-MonitorControl {
        try {
            if ([Toolkit.TrayWindows]::ShowMonitorControl()) { return }
            if ($null -ne $panel.Process) {
                if (-not $panel.Process.HasExited) { return }
                $panel.Process.Dispose()
                $panel.Process = $null
            }

            $launch = New-Object System.Diagnostics.ProcessStartInfo
            $launch.FileName = Join-Path $PSHOME 'powershell.exe'
            $launch.Arguments = '-NoProfile -STA -ExecutionPolicy RemoteSigned -File "{0}"' -f $panelPath
            $launch.UseShellExecute = $false
            $launch.CreateNoWindow = $true
            $panel.Process = [System.Diagnostics.Process]::Start($launch)
        } catch {
            [void][System.Windows.Forms.MessageBox]::Show($_.Exception.Message, 'Toolkit')
        }
    }

    function Update-ProfileMenu {
        $idle = $null -eq $profileJob.Process
        $saveMenu.Enabled = $idle
        foreach ($name in $profileLabels.Keys) {
            $saved = [IO.File]::Exists((Join-Path $profileFolder ($name + '.json')))
            $profileItems[$name].Enabled = $idle -and $saved
        }
    }

    function Start-MonitorJob([string]$Action, [string]$Name, [string]$Arguments) {
        if ($null -ne $profileJob.Process) { return }
        try {
            $launch = New-Object System.Diagnostics.ProcessStartInfo
            $launch.FileName = Join-Path $PSHOME 'powershell.exe'
            $launch.Arguments = '-NoProfile -ExecutionPolicy RemoteSigned -File "{0}" {1}' -f $panelPath, $Arguments
            $launch.UseShellExecute = $false
            $launch.CreateNoWindow = $true
            $launch.RedirectStandardError = $true
            $profileJob.Process = [System.Diagnostics.Process]::Start($launch)
            $profileJob.Action = $Action
            $profileJob.Name = $Name
            $profileJob.ErrorRead = $profileJob.Process.StandardError.ReadToEndAsync()
            Update-ProfileMenu
            $profileTimer.Start()
        } catch {
            if ($Action -eq 'Schedule') {
                $scheduleState.RetryAfter = [datetime]::Now.AddMinutes(2)
            } else {
                [void][System.Windows.Forms.MessageBox]::Show($_.Exception.Message, 'Toolkit')
            }
        }
    }

    function Start-ProfileAction([string]$Action, [string]$Name) {
        Start-MonitorJob $Action $Name ('-ProfileAction {0} -ProfileName {1}' -f $Action, $Name)
    }

    function Update-ScheduledBrightness {
        if (-not $scheduleState.Values.Enabled -or $null -ne $profileJob.Process) { return }
        $now = [datetime]::Now
        if ($now -lt $scheduleState.RetryAfter) { return }
        $period = Get-BrightnessPeriod $now $scheduleState.Values
        if ($scheduleState.Completed -ne $period.Key) {
            Start-MonitorJob 'Schedule' $period.Key ('-BrightnessPercent {0}' -f [int]$period.Brightness)
        }
    }

    $scheduleTimer.Add_Tick({ Update-ScheduledBrightness })

    $profileTimer.Add_Tick({
        $process = $profileJob.Process
        if (-not $process.HasExited) { return }
        $profileTimer.Stop()
        $message = $profileJob.ErrorRead.GetAwaiter().GetResult().Trim()
        $success = $process.ExitCode -eq 0
        $process.Dispose()
        $profileJob.Process = $null
        Update-ProfileMenu
        if ($profileJob.Action -eq 'Schedule') {
            if ($success) {
                $scheduleState.Completed = $profileJob.Name
            } else {
                $scheduleState.RetryAfter = [datetime]::Now.AddMinutes(2)
            }
            return
        }
        if ($success) {
            $label = $profileLabels[$profileJob.Name]
            $description = if ($profileJob.Action -eq 'Save') { "Zapisano profil $label." } else { "Aktywny profil: $label." }
            $tray.ShowBalloonTip(3000, 'Toolkit', $description, 'Info')
        } else {
            if (-not $message) { $message = 'The monitor profile could not be processed.' }
            [void][System.Windows.Forms.MessageBox]::Show($message, 'Toolkit')
        }
    })

    try {
        $tray.Text = 'Toolkit'
        $tray.Icon = $icon
        $tray.ContextMenuStrip = $menu
        $open = $menu.Items.Add('Monitor Control')
        [void]$menu.Items.Add((New-Object System.Windows.Forms.ToolStripSeparator))
        foreach ($name in $profileLabels.Keys) {
            $item = $menu.Items.Add($profileLabels[$name])
            $item.Tag = $name
            $item.Add_Click({ param($sender, $eventArgs) Start-ProfileAction 'Apply' $sender.Tag })
            $profileItems[$name] = $item
        }
        $saveMenu = New-Object System.Windows.Forms.ToolStripMenuItem('Zapisz aktualne jako')
        [void]$menu.Items.Add($saveMenu)
        foreach ($name in $profileLabels.Keys) {
            $item = $saveMenu.DropDownItems.Add($profileLabels[$name])
            $item.Tag = $name
            $item.Add_Click({ param($sender, $eventArgs) Start-ProfileAction 'Save' $sender.Tag })
        }
        $scheduleMenu = New-Object System.Windows.Forms.ToolStripMenuItem('Automatyczna jasnosc')
        [void]$menu.Items.Add($scheduleMenu)
        $enableSchedule = $scheduleMenu.DropDownItems.Add('Wlaczona')
        $enableSchedule.Checked = $scheduleState.Values.Enabled
        $enableSchedule.Add_Click({
            $updated = $scheduleState.Values.PSObject.Copy()
            $updated.Enabled = -not $updated.Enabled
            Save-BrightnessSchedule $updated
        })
        $editSchedule = $scheduleMenu.DropDownItems.Add('Ustawienia...')
        $editSchedule.Add_Click({ Edit-BrightnessSchedule })
        [void]$menu.Items.Add((New-Object System.Windows.Forms.ToolStripSeparator))
        $quit = $menu.Items.Add('Exit Toolkit')
        $open.Add_Click({ Open-MonitorControl })
        $quit.Add_Click({ $context.ExitThread() })
        $menu.Add_Opening({ Update-ProfileMenu })
        Update-ProfileMenu
        $tray.Add_MouseClick({
            param($sender, $eventArgs)
            if ($eventArgs.Button -eq [System.Windows.Forms.MouseButtons]::Left) { Open-MonitorControl }
        })
        $tray.Visible = $true
        $scheduleTimer.Start()
        Update-ScheduledBrightness
        [System.Windows.Forms.Application]::Run($context)
    } finally {
        $scheduleTimer.Dispose()
        $profileTimer.Dispose()
        if ($null -ne $profileJob.Process) { $profileJob.Process.Dispose() }
        $tray.Visible = $false
        $tray.Dispose()
        $menu.Dispose()
        $context.Dispose()
        $icon.Dispose()
        if ($null -ne $panel.Process) { $panel.Process.Dispose() }
    }
} finally {
    $mutex.ReleaseMutex()
    $mutex.Dispose()
}
