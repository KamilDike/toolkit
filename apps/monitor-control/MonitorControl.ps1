#Requires -Version 5.1
[CmdletBinding(DefaultParameterSetName = 'Window')]
param(
    [Parameter(Mandatory, ParameterSetName = 'List')]
    [switch]$List,

    [Parameter(Mandatory, ParameterSetName = 'Profile')]
    [ValidateSet('Save', 'Apply')]
    [string]$ProfileAction,

    [Parameter(Mandatory, ParameterSetName = 'Profile')]
    [ValidateSet('Singleplayer', 'DynamicGaming', 'Desktop')]
    [string]$ProfileName,

    [Parameter(Mandatory, ParameterSetName = 'Brightness')]
    [ValidateRange(0, 100)]
    [int]$BrightnessPercent
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
if ($PSVersionTable.PSEdition -ne 'Desktop') {
    throw 'Run this script with Windows PowerShell (powershell.exe).'
}

if (-not ('Toolkit.DisplayControls' -as [type])) {
    Add-Type -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Runtime.InteropServices;
using System.Text;

namespace Toolkit
{
    public sealed class DisplayControls : IDisposable
    {
        [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
        private struct PhysicalMonitor
        {
            public IntPtr Handle;
            [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)]
            public string Description;
        }

        private delegate bool MonitorCallback(IntPtr monitor, IntPtr dc, IntPtr rect, IntPtr data);

        [DllImport("user32.dll")]
        private static extern bool EnumDisplayMonitors(IntPtr dc, IntPtr rect, MonitorCallback callback, IntPtr data);
        [DllImport("user32.dll")]
        private static extern IntPtr MonitorFromPoint(long point, uint flags);
        [DllImport("dxva2.dll")]
        private static extern bool GetNumberOfPhysicalMonitorsFromHMONITOR(IntPtr monitor, out uint count);
        [DllImport("dxva2.dll")]
        private static extern bool GetPhysicalMonitorsFromHMONITOR(IntPtr monitor, uint count, [Out] PhysicalMonitor[] items);
        [DllImport("dxva2.dll")]
        private static extern bool DestroyPhysicalMonitor(IntPtr monitor);
        [DllImport("dxva2.dll")]
        private static extern bool GetCapabilitiesStringLength(IntPtr monitor, out uint length);
        [DllImport("dxva2.dll", CharSet = CharSet.Ansi)]
        private static extern bool CapabilitiesRequestAndCapabilitiesReply(IntPtr monitor, StringBuilder value, uint length);
        [DllImport("dxva2.dll", SetLastError = true)]
        private static extern bool GetVCPFeatureAndVCPFeatureReply(IntPtr monitor, byte code, IntPtr type, out uint current, out uint maximum);
        [DllImport("dxva2.dll", SetLastError = true)]
        private static extern bool SetVCPFeature(IntPtr monitor, byte code, uint value);

        private PhysicalMonitor monitor;
        public string Description { get { return monitor.Description; } }
        public bool IsPrimary { get; private set; }

        private DisplayControls(PhysicalMonitor monitor, bool isPrimary)
        {
            this.monitor = monitor;
            IsPrimary = isPrimary;
        }

        public static DisplayControls[] OpenConnected()
        {
            var displays = new List<DisplayControls>();
            var primary = MonitorFromPoint(0, 1); // MONITOR_DEFAULTTOPRIMARY
            EnumDisplayMonitors(IntPtr.Zero, IntPtr.Zero, (monitor, dc, rect, data) =>
            {
                uint count;
                if (!GetNumberOfPhysicalMonitorsFromHMONITOR(monitor, out count) || count == 0)
                    return true;

                var physicalMonitors = new PhysicalMonitor[count];
                if (GetPhysicalMonitorsFromHMONITOR(monitor, count, physicalMonitors))
                    foreach (var physical in physicalMonitors)
                        displays.Add(new DisplayControls(physical, monitor == primary));
                return true;
            }, IntPtr.Zero);
            return displays.ToArray();
        }

        public string ReadCapabilities()
        {
            uint length;
            if (!GetCapabilitiesStringLength(monitor.Handle, out length) || length == 0 || length > 65536)
                return "";

            var result = new StringBuilder((int)length);
            return CapabilitiesRequestAndCapabilitiesReply(monitor.Handle, result, length)
                ? result.ToString() : "";
        }

        public uint[] Read(byte code)
        {
            uint current, maximum;
            return GetVCPFeatureAndVCPFeatureReply(monitor.Handle, code, IntPtr.Zero, out current, out maximum)
                ? new[] { current, maximum } : null;
        }

        public void Write(byte code, uint value)
        {
            if (!SetVCPFeature(monitor.Handle, code, value))
                throw new Win32Exception(Marshal.GetLastWin32Error());
        }

        public void Dispose()
        {
            if (monitor.Handle == IntPtr.Zero)
                return;
            DestroyPhysicalMonitor(monitor.Handle);
            monitor.Handle = IntPtr.Zero;
        }
    }
}
'@
}

$settings = @(
    @{ Code = 0x10; Name = 'Brightness' }
    @{ Code = 0x12; Name = 'Contrast' }
    @{ Code = 0x14; Name = 'Color preset' }
    @{ Code = 0x16; Name = 'Red gain' }
    @{ Code = 0x18; Name = 'Green gain' }
    @{ Code = 0x1A; Name = 'Blue gain' }
)
$colorPresets = @{
    1 = 'sRGB'; 2 = 'Native'; 3 = '4000 K'; 4 = '5000 K'; 5 = '6500 K'
    6 = '7500 K'; 7 = '8200 K'; 8 = '9300 K'; 9 = '10000 K'; 10 = '11500 K'
    11 = 'User 1'; 12 = 'User 2'; 13 = 'User 3'
}

function Get-ColorLabel([int]$Value) {
    if ($colorPresets.ContainsKey($Value)) { return $colorPresets[$Value] }
    return ('Preset 0x{0:X2}' -f $Value)
}

function Get-MonitorSettings($Monitor, [switch]$IncludeGamma) {
    $presetMatch = [regex]::Match($Monitor.Capabilities, '(?i)\bvcp\(.*?\b14\(([\da-f\s]+)\)')
    $allowedPresets = @()
    if ($presetMatch.Success) {
        $allowedPresets = @($presetMatch.Groups[1].Value.Trim() -split '\s+' | ForEach-Object {
            [Convert]::ToInt32($_, 16)
        })
    }
    foreach ($setting in $settings) {
        $value = $Monitor.Native.Read($setting.Code)
        if ($null -eq $value) { continue }
        [pscustomobject]@{
            Code    = $setting.Code
            Name    = $setting.Name
            Current = [int]$value[0]
            Maximum = [int]$value[1]
            Presets = $allowedPresets
        }
    }
    if ($IncludeGamma -and $Monitor.Model -eq 'CQ32G4VE') {
        $gamma = $Monitor.Native.Read(0x72)
        if ($null -ne $gamma -and $gamma[1] -eq 4 -and $gamma[0] -le 4) {
            # This model reports the OSD gamma selection as an index, not a decimal gamma.
            [pscustomobject]@{
                Code    = 0x72
                Name    = 'Gamma'
                Current = [int]$gamma[0]
                Maximum = [int]$gamma[1]
                Presets = @()
            }
        }
    }
}

function Get-ProfileValues($Monitor) {
    $currentSettings = @(Get-MonitorSettings $Monitor -IncludeGamma:($ProfileName -eq 'Singleplayer'))
    $preset = $currentSettings | Where-Object Code -eq 0x14 | Select-Object -First 1
    $values = [ordered]@{}
    if ($null -ne $preset -and $preset.Current -in $preset.Presets) {
        $values['Color preset'] = $preset.Current
        if ($preset.Current -in 11, 12, 13) {
            foreach ($gain in $currentSettings | Where-Object { $_.Code -in 0x16, 0x18, 0x1A -and $_.Maximum -gt 0 }) {
                $values[$gain.Name] = $gain.Current
            }
        }
    }
    foreach ($range in $currentSettings | Where-Object { $_.Code -in 0x10, 0x12 -and $_.Maximum -gt 0 }) {
        $values[$range.Name] = $range.Current
    }
    $gamma = $currentSettings | Where-Object Code -eq 0x72 | Select-Object -First 1
    if ($null -ne $gamma) { $values['Gamma'] = $gamma.Current }
    if ($values.Count -eq 0) { throw 'No profile settings are readable on the primary monitor. Check DDC/CI.' }
    return $values
}

function Set-ProfileValues($Monitor, $Values) {
    $knownSettings = @(Get-MonitorSettings $Monitor -IncludeGamma:($ProfileName -eq 'Singleplayer'))
    $order = 'Color preset', 'Gamma', 'Red gain', 'Green gain', 'Blue gain', 'Contrast', 'Brightness'
    $targets = @(
        foreach ($name in $order) {
            if (-not $Values.Contains($name)) { continue }
            $setting = $knownSettings | Where-Object Name -eq $name | Select-Object -First 1
            $value = $Values[$name]
            if ($null -eq $setting -or $value -isnot [ValueType] -or $value -lt 0 -or $value -ne [Math]::Floor($value)) {
                throw "Invalid or unavailable monitor setting: $name."
            }
            if ($setting.Code -eq 0x14) {
                if ($value -notin $setting.Presets) { throw 'The monitor does not advertise this color preset.' }
            } elseif ($value -gt $setting.Maximum) {
                throw "$name is outside the range reported by the monitor."
            }
            [pscustomobject]@{ Code = $setting.Code; Name = $name; Value = [uint32]$value }
        }
    )
    if ($targets.Count -eq 0) { throw 'The profile contains no supported settings.' }
    foreach ($target in $targets) {
        $current = $Monitor.Native.Read($target.Code)
        if ($null -ne $current -and $current[0] -eq $target.Value) { continue }
        try {
            $Monitor.Native.Write($target.Code, $target.Value)
        } catch {
            throw ('Could not change {0}. {1}' -f $target.Name, $_.Exception.GetBaseException().Message)
        }
        # Some displays report the old value while the new setting takes effect.
        $wait = [Diagnostics.Stopwatch]::StartNew()
        do {
            Start-Sleep -Milliseconds 250
            $current = $Monitor.Native.Read($target.Code)
        } until (($null -ne $current -and $current[0] -eq $target.Value) -or $wait.ElapsedMilliseconds -ge 3000)
    }
    foreach ($target in $targets) {
        $actual = $Monitor.Native.Read($target.Code)
        if ($null -eq $actual -or $actual[0] -ne $target.Value) {
            throw "Could not verify $($target.Name) on the monitor."
        }
    }
}

function Invoke-MonitorProfile($Monitor) {
    $folder = Join-Path $env:LOCALAPPDATA 'KamilDike\Toolkit\profiles'
    $path = Join-Path $folder ($ProfileName + '.json')
    if ($ProfileAction -eq 'Save') {
        $snapshot = [ordered]@{ Version = 1; Monitor = $Monitor.Model; Settings = (Get-ProfileValues $Monitor) }
        [void][IO.Directory]::CreateDirectory($folder)
        $temporary = Join-Path $folder ([IO.Path]::GetRandomFileName())
        try {
            [IO.File]::WriteAllText($temporary, ($snapshot | ConvertTo-Json -Depth 4))
            if ([IO.File]::Exists($path)) {
                [IO.File]::Replace($temporary, $path, [NullString]::Value)
            } else {
                [IO.File]::Move($temporary, $path)
            }
        } finally {
            if ([IO.File]::Exists($temporary)) { [IO.File]::Delete($temporary) }
        }
        return
    }

    if (-not [IO.File]::Exists($path)) { throw 'Save the current settings to this profile first.' }
    $profile = Get-Content -Raw -LiteralPath $path | ConvertFrom-Json
    if ($profile.Version -ne 1 -or $profile.Monitor -ne $Monitor.Model) {
        throw 'This profile belongs to another monitor or uses an unsupported format.'
    }
    $values = [ordered]@{}
    foreach ($property in $profile.Settings.PSObject.Properties) {
        $values[$property.Name] = $property.Value
    }
    $previous = Get-ProfileValues $Monitor
    try {
        Set-ProfileValues $Monitor $values
    } catch {
        $failure = $_.Exception.GetBaseException().Message
        try {
            Set-ProfileValues $Monitor $previous
        } catch {
            throw "$failure The previous settings could not be fully restored."
        }
        throw "$failure The previous settings were restored."
    }
}

$nativeDisplays = [Toolkit.DisplayControls]::OpenConnected()
try {
    if ($nativeDisplays.Count -eq 0) { throw 'No physical monitors found.' }

    $monitors = @(
        for ($index = 0; $index -lt $nativeDisplays.Count; $index++) {
            $display = $nativeDisplays[$index]
            $capabilities = $display.ReadCapabilities()
            $model = [regex]::Match($capabilities, '(?i)\bmodel\(([^()]*)\)')
            $name = if ($model.Success) { $model.Groups[1].Value } else { $display.Description }
            [pscustomobject]@{
                Label        = '{0}. {1}' -f ($index + 1), $name
                Model        = $name
                Native       = $display
                Capabilities = $capabilities
            }
        }
    )

    if ($PSCmdlet.ParameterSetName -in 'Profile', 'Brightness') {
        $primary = $monitors | Where-Object { $_.Native.IsPrimary } | Select-Object -First 1
        if ($null -eq $primary) { throw 'No primary monitor is available.' }
        if ($PSCmdlet.ParameterSetName -eq 'Brightness') {
            $brightness = $primary.Native.Read(0x10)
            if ($null -eq $brightness -or $brightness[1] -eq 0) { throw 'Brightness is unavailable on the primary monitor.' }
            $value = [int][Math]::Round($brightness[1] * $BrightnessPercent / 100)
            Set-ProfileValues $primary ([ordered]@{Brightness = $value})
        } else {
            Invoke-MonitorProfile $primary
        }
        return
    }

    if ($List) {
        foreach ($monitor in $monitors) {
            foreach ($setting in Get-MonitorSettings $monitor) {
                $current = if ($setting.Code -eq 0x14) { Get-ColorLabel $setting.Current } else { $setting.Current }
                [pscustomobject]@{ Monitor = $monitor.Label; Setting = $setting.Name; Value = $current }
            }
        }
        return
    }

    Add-Type -AssemblyName System.Windows.Forms
    Add-Type -AssemblyName System.Drawing
    [System.Windows.Forms.Application]::EnableVisualStyles()

    $form = New-Object System.Windows.Forms.Form
    $form.Text = 'Toolkit Monitor Control'
    $form.Font = New-Object System.Drawing.Font('Segoe UI', 10)
    $form.AutoSize = $true
    $form.AutoSizeMode = 'GrowAndShrink'
    $form.StartPosition = 'CenterScreen'
    $form.FormBorderStyle = 'FixedDialog'
    $form.MaximizeBox = $false

    $layout = New-Object System.Windows.Forms.FlowLayoutPanel
    $layout.AutoSize = $true
    $layout.AutoSizeMode = 'GrowAndShrink'
    $layout.FlowDirection = 'TopDown'
    $layout.WrapContents = $false
    $layout.Padding = New-Object System.Windows.Forms.Padding(12)
    $form.Controls.Add($layout)

    $header = New-Object System.Windows.Forms.FlowLayoutPanel
    $header.AutoSize = $true
    $header.WrapContents = $false
    $layout.Controls.Add($header)
    $picker = New-Object System.Windows.Forms.ComboBox
    $picker.AccessibleName = 'Monitor'
    $picker.DropDownStyle = 'DropDownList'
    $picker.Width = 290
    $picker.DisplayMember = 'Label'
    foreach ($monitor in $monitors) { [void]$picker.Items.Add($monitor) }
    $picker.SelectedIndex = 0
    $header.Controls.Add($picker)
    $refresh = New-Object System.Windows.Forms.Button
    $refresh.Text = 'Refresh'
    $refresh.AutoSize = $true
    $header.Controls.Add($refresh)

    $rows = New-Object System.Windows.Forms.FlowLayoutPanel
    $rows.AutoSize = $true
    $rows.AutoSizeMode = 'GrowAndShrink'
    $rows.FlowDirection = 'TopDown'
    $rows.WrapContents = $false
    $layout.Controls.Add($rows)
    $status = New-Object System.Windows.Forms.Label
    $status.AutoSize = $true
    $status.MaximumSize = New-Object System.Drawing.Size(440, 0)
    $layout.Controls.Add($status)

    function Update-Rows {
        for ($index = $rows.Controls.Count - 1; $index -ge 0; $index--) {
            $rows.Controls[$index].Dispose()
        }
        $monitor = $picker.SelectedItem
        if ($null -eq $monitor) { return }
        $available = @(Get-MonitorSettings $monitor)
        $status.Text = if ($available.Count -eq 0) { 'No settings available. Check DDC/CI in the monitor menu.' } else { '' }

        foreach ($setting in $available) {
            $row = New-Object System.Windows.Forms.FlowLayoutPanel
            $row.AutoSize = $true
            $row.WrapContents = $false
            $rows.Controls.Add($row)

            $label = New-Object System.Windows.Forms.Label
            $label.Text = $setting.Name
            $label.Width = 115
            $label.TextAlign = 'MiddleLeft'
            $row.Controls.Add($label)

            $apply = New-Object System.Windows.Forms.Button
            $apply.Text = 'Apply'
            $apply.AutoSize = $true
            $apply.AccessibleName = 'Apply ' + $setting.Name

            if ($setting.Code -eq 0x14) {
                $editor = New-Object System.Windows.Forms.ComboBox
                $editor.DropDownStyle = 'DropDownList'
                $choices = @($setting.Presets + $setting.Current | Sort-Object -Unique)
                foreach ($choice in $choices) { [void]$editor.Items.Add((Get-ColorLabel $choice)) }
                $editor.SelectedIndex = [array]::IndexOf($choices, $setting.Current)
                $apply.Enabled = $setting.Presets.Count -gt 0
            } else {
                $editor = New-Object System.Windows.Forms.NumericUpDown
                $editor.Maximum = [Math]::Max($setting.Maximum, $setting.Current)
                $editor.Value = $setting.Current
                $choices = @()
                $apply.Enabled = $setting.Maximum -gt 0
            }
            $editor.AccessibleName = $setting.Name
            $editor.Width = 170
            $row.Controls.Add($editor)
            $row.Controls.Add($apply)
            $apply.Tag = @{ Monitor = $monitor; Setting = $setting; Editor = $editor; Choices = $choices }
            $apply.Add_Click({
                param($sender, $eventArgs)
                $target = $sender.Tag
                $setting = $target.Setting
                if ($setting.Code -eq 0x14) {
                    $value = $target.Choices[$target.Editor.SelectedIndex]
                    if ($value -notin $setting.Presets) {
                        $status.Text = 'Choose a color preset advertised by the monitor.'
                        return
                    }
                } else {
                    $value = [int]$target.Editor.Value
                    if ($value -gt $setting.Maximum) {
                        $status.Text = 'The value is outside the range reported by the monitor.'
                        return
                    }
                }
                try {
                    $target.Monitor.Native.Write($setting.Code, $value)
                    $reply = $target.Monitor.Native.Read($setting.Code)
                    if ($setting.Code -eq 0x14) { Update-Rows }
                    $status.Text = if ($null -ne $reply -and $reply[0] -eq $value) {
                        $setting.Name + ' updated.'
                    } else {
                        $setting.Name + ' could not be verified. Refresh to see the current value.'
                    }
                } catch {
                    $status.Text = 'Could not change ' + $setting.Name + '. ' + $_.Exception.GetBaseException().Message
                }
            })
        }
    }

    $picker.Add_SelectedIndexChanged({ Update-Rows })
    $refresh.Add_Click({ Update-Rows })
    Update-Rows
    try { [void]$form.ShowDialog() } finally { $form.Dispose() }
} finally {
    foreach ($display in $nativeDisplays) { $display.Dispose() }
}
