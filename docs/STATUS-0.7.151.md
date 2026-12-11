# Entry-aware shortcut returns and Easy preview entries

Built through0.145 Profile Fast Back,0.146 Easy Stick Link and0.147 Easy Preview Links from installed0.144.

Home Profile Fast Link: physical RTN and on-screen Back return directly home. From Full Setup Profiles, the same gains screen returns to Profiles. Back label matches origin. Home Rates Fast Link similarly returns home from its initial table; a nested rate curve still returns to the table first. Full Rates table returns to Rates, then Full Setup. Profile/Rates contexts are exposed to the advanced module by host callbacks; editing/number modal handling remains unchanged.

Easy Setup now has seven icon tiles:
1. Board & Sensor Alignment
2. Receiver Setup
3. Stick Helicopter Preview (existing Receiver preview)
4. Servo / Swash Setup
5. 3D Heli Attitude (existing live attitude page)
6. Tail Setup
7. Motor & Gear Ratios

Tiles use three columns with the last tile centered. Small-height layout moves icons/text to fit. Existing servo/tail/motor actions and return-focus indices updated for new numbering. The two previews are read-only; both physical RTN and on-screen Back return to Easy Setup when opened there. Receiver-origin preview still records Receiver as origin. Existing attitude origin contexts are retained.

Validation: test-preview-back-links uses real main and advanced modules with simulated API data. Checks Home Profile/Rates RTN and Back, full Profiles/Rates returns, nested rate curve, Easy seven-entry ordering, both new preview returns, no configuration/EEPROM writes for preview navigation. Integration207 Lua syntax/navigation/RX queue tests passed. Generated seven-tile screen was visually inspected; actual radio navigation still needs user confirmation. Receiver configuration loading is mocked only in the route fixture.

All0.144 signed-angle, home label, dataflash, existing tail fixes and Aircraft Presets behavior remain. No FC accessed or firmware changed.

## 0.7.149 RPM Setup

- Eight home tiles: Full Setup, Easy Setup, Profile Fast Link, Rates Fast Link, RPM Setup, Aircraft Presets, Options, Exit.
- RPM Setup shows Full Headspeed for PID Profiles 1–3. Touch opens the numeric keypad; roller ENTER opens the dial. Edits are staged locally, even in AUTO save mode.
- Reads temporarily select each profile and restore the originally active profile. SAVE reads the current Governor payload of each changed profile, verifies its original headspeed, replaces only its two headspeed bytes, verifies the full payload, restores the active profile, then requests EEPROM save. Other Governor fields and profiles 4–6 remain untouched. Errors stop the operation, attempt active-profile restoration, and report possible unsaved partial writes. Disarm and leave the profile switch unchanged throughout.
- Tests: `test-rpm-setup-07149.cjs` passed with API 12.08 and 12.09; `test-preview-back-links.cjs` passed against 0.7.149. Actual FC/radio testing is still required. No ZIP or GitHub release created.

## 0.7.150 RPM Gauges

- Three horizontal profile rows per page, NEXT/PREV for profiles 4–6. Read/save uses the FC-reported profile count (up to six), restoring the prior active profile.
- Active profile is read from MSP_STATUS and highlighted green without writes. Orange is the selected gauge editor; touch/drag, roller (10/100) and +/- 1/5/10/100 buttons stage changes, and touching the numeric RPM opens the keypad. RANGE offers 3000, 4000, 5000, 6000, 7000 and expands per row if the value exceeds the selected limit. Range adjustment is display-only.
- SAVE writes only changed headspeeds on either page, preserving all other Governor bytes. The actual host/API 12.09 fixture passed six-profile navigation, all edit paths, active-profile detection, 8500 RPM expansion, save/verification/restore, armed refusal and write-error protection. Actual FC/radio test is still required.

## 0.7.151 RPM Quick Read

- Read only profiles 1–3 on entry; NEXT reads 4–6 on demand. Rows populate as each read is verified, and page changes reuse cached values including staged edits. READ FC reloads the current page when that page has no edits. SAVE covers both cached pages. Removed redundant pre-select status reads during the sequential read, retaining disarm and profile verification.
- Replaced the per-row buttons with a single STEP button between ACTIVE PROFILE and help. Tap to cycle 1, 5, 10, 50, 100 RPM; roller and drag use the shared selected step. Each row now has a wider 530-pixel gauge. FULL HEADSPEED [RPM] is displayed once in the heading, with larger fitting numeric values in each row.
- Live status polling is deferred during continuous input to improve responsiveness. Host simulation passed `test-rpm-quick-read-07151.cjs`: lazy reads, cached pages, shared fixed steps, active profile polling, safe multi-profile save and error handling. Physical-radio latency and visual legibility still require testing.
- Author confirmed this version's transmitter interface on 2026-12-12 and approved publication. This is not complete flight or hardware compatibility validation.
