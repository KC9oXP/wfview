Test release of wfview with Yaesu FT-991A support. This is an unofficial build from KC9oXP's fork, not a release from the wfview project.

## Downloads

| System | File |
|---|---|
| Windows 10/11, installer | `wfview-3.0-ft991a-beta3-win64-setup.exe` |
| Windows 10/11, portable: unzip and run `wfview.exe` | `wfview-3.0-ft991a-beta3-win64-portable.zip` |
| Debian 12, Ubuntu 22.04 and newer | `wfview-ft991a_3.0~ft991a.beta3_amd64.deb` |
| Other 64-bit Linux | `wfview-3.0-ft991a-beta3-x86_64.AppImage` |

The files are not signed, so Windows may warn you before running them. The Windows installer and the .deb install next to a normal wfview, but share its settings.

## What's new since alpha 1

- Rebuilt on the current wfview 3.0 source with far fewer changes.
- IF shift control, and filter width that matches the mode.
- Memories, split, tuner and FM tone commands for the FT-991A.
- A spectrum and waterfall drawn from the receive audio. The radio doesn't send its scope data over USB.
- ALC and SWR reach TCI programs even when wfview isn't showing those meters.

## Tested on a real FT-991A (Windows)

Connecting, receive audio, IF shift, the waterfall, transmit, and ALC over TCI.

Still to be tested on the radio: split, tuner, FM tone, memories and changing the filter width. The Linux packages and the Windows installer have only been checked to install and start, not with a radio.

## Setting up

- If `%APPDATA%\wfview\wfview\rigs` (Windows) holds an older `FT-991A.rig`, move it out, or it replaces the new one.
- If DATA-U audio stops near 1500 Hz, set radio menus 064 (OTHER DISP) and 065 (OTHER SHIFT) to +1500 Hz.
- For data modes, keep the transmit level low enough that ALC only just moves.
