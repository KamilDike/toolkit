# Closed-lid server availability on macOS

MacTools now uses the macOS system-wide sleep override for **Keep Mac Awake**. The earlier implementation requested an idle-sleep assertion, which allowed the display to sleep and could still allow system sleep on lid closure, a manual sleep request, or low battery. [MacTools settings](../README.md) · [Apple IOKit documentation](https://developer.apple.com/documentation/iokit/kiopmassertiontypepreventuseridlesystemsleep)

## What could explain the other MacBook

| Mechanism | Evidence to look for |
| --- | --- |
| Apple's closed-display mode | Apple documents using a closed MacBook with an external display, external keyboard and mouse, and power. In this setup, an idle sleep assertion can still matter after lid closure because macOS can already stay awake with the lid closed. Apple's published XNU code handles desktop mode on AC separately from ordinary lid-close sleep. [Apple display guidance](https://support.apple.com/en-us/102501) · [XNU clamshell policy](https://github.com/apple-oss-distributions/xnu/blob/main/iokit/Kernel/IOPMrootDomain.cpp#L4128-L4137) |
| An explicit closed-display feature | Amphetamine is one example of an app with a separate closed-display setting. Its developer documents that plugging in or unplugging external power can disrupt the mode on Apple silicon and describes an optional helper. This establishes a plausible mechanism, with the old app's identity and behavior still to verify. [App Store listing](https://apps.apple.com/us/app/amphetamine/id937984704) · [Developer's Power Protect documentation](https://github.com/x74353/Amphetamine-Power-Protect) |
| A system-wide sleep override | Apple's `pmset` source handles `disablesleep` as a system-wide setting written to disk through a privileged operation. Finding `SleepDisabled` enabled during testing would point to a broader override, possibly from a helper or prior configuration. [Apple's `pmset` source](https://raw.githubusercontent.com/apple-oss-distributions/PowerManagement/main/pmset/pmset.m) |
| Wake for network access | Apple describes brief wakes for supported shared services. A successful connection can coincide with a wake, so compare repeated requests against the sleep log to distinguish continuous availability from intermittent wakes. [Apple sleep and wake settings](https://support.apple.com/en-ie/guide/mac-help/mchle41a6ccd/mac) |

## Compare the other MacBook with its old utility off and on

1. Record the app name and version, Mac model, macOS version, power source, and whether a monitor or dock is connected. Keep power, display connections, and networking the same across both runs. Use a stable, ventilated surface. [Apple temperature guidance](https://support.apple.com/en-us/102336)
2. On the MacBook itself, record the current settings and assertions with the old utility off. Repeat with it on. Watch for a change in `SleepDisabled`, `AppleClamshellCausesSleep`, or an assertion owned by the app or a helper. Registry properties vary by model and build. [Apple's `pmset` manual](https://github.com/apple-oss-distributions/PowerManagement/blob/main/pmset/pmset.1) · [XNU registry reporting](https://github.com/apple-oss-distributions/xnu/blob/main/iokit/Kernel/IOPMrootDomain.cpp#L4153-L4164)

   ```sh
   sw_vers
   sysctl -n hw.model
   pmset -g batt
   pmset -g
   pmset -g custom
   pmset -g assertions
   ioreg -r -n IOPMrootDomain -d 1 | grep -Ei 'Clamshell|SleepDisabled'
   ```

3. From another device, repeatedly request the actual server endpoint before closing the lid, with it closed for several minutes, and after reopening. Record times, response codes, and failures. Use the same endpoint and interval in each run. Extend the test past the configured idle timeout if distinguishing idle sleep from immediate lid-close sleep. Close interactive SSH sessions for both runs because an active terminal can prevent idle sleep when `ttyskeepawake` is enabled. [Apple's `pmset` manual](https://github.com/apple-oss-distributions/PowerManagement/blob/main/pmset/pmset.1)
4. On the MacBook, compare the timestamps with the power log. Look for `Clamshell Sleep`, idle sleep, or brief `DarkWake` entries during the closed interval. A responding server throughout the test and no sleep event in that interval are stronger evidence of continuous operation than an isolated successful request. [Apple's `pmset` manual](https://github.com/apple-oss-distributions/PowerManagement/blob/main/pmset/pmset.1)

   ```sh
   pmset -g log | grep -Ei 'Entering Sleep|DarkWake|Wake from' | tail -n 40
   ```

The read-only comparison can identify which behavior MacTools would need to reproduce before changing its power management. The older MacBook and utility still need to be tested.

## Local lid-close test

On November 28, 2026, a temporary command-line probe used the IOKit code MacTools used at the time and verified its assertion before closing the lid. On battery, macOS logged `Clamshell Sleep` at 10:40:42 and woke on lid opening at 10:42:14 local time. The probe's two-second heartbeat paused for about 92 seconds. The previous assertion therefore did not keep this MacBook awake with the lid closed in this test. The test did not exercise the other MacBook or its server.

## Using a MacBook as a server on AC power

- With the lid open, enable **System Settings → Battery → Options → Prevent automatic sleeping on power adapter when the display is off**. Leave the display timeout at the preferred value. On the test Mac, `pmset -g` already reported `sleep 0` and `displaysleep 10` for AC power at the follow-up check. [Apple sleep settings](https://support.apple.com/en-md/guide/mac-help/mchle41a6ccd/mac) · [Apple's `pmset` manual](https://github.com/apple-oss-distributions/PowerManagement/blob/main/pmset/pmset.1)
- For closed-lid use, Apple documents external power, an external display, and an external keyboard and mouse. Keep the AC idle sleep setting enabled and verify the actual server from another device. The previous physical test was on battery. [Apple display guidance](https://support.apple.com/en-us/102501)
- The test Mac reported `womp 1` on AC. Apple describes Wake for network access in terms of waking for shared resources. Verify continuous reachability against the sleep log before relying on it for a custom server. [Apple network wake guidance](https://support.apple.com/en-gb/guide/mac-help/mh27905/mac)
