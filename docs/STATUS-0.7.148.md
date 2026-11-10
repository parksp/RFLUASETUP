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
