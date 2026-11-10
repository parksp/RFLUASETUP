# PC CLI TXT import (official firmware workflow)

Copy the complete Rotorflight `diff all` or `dump all` CLI output into a UTF-8 TXT file here.

Radio path: `/LOGS/RFBACKUP/IMPORT/`

Example USB path: `F:\LOGS\RFBACKUP\IMPORT\Protoss380_diff.txt`

Include the version/board/mcu_id header, all PID and rate profiles, and the final `save` line. Copy the output, not terminal control characters or unrelated commands.

Open RFLuaSetup → GYRO BACKUP → Import PC CLI TXT and select the TXT file. The importer validates and copies it into the saved-backup library. It does not send any settings to the FC. Your original file is kept.

This stock-workflow build does not install or require a modified FC firmware. PWM restore is currently a read-only preview; real restore writes are locked pending a stock-firmware bench test. Other settings can be viewed and extracted as TXT.
