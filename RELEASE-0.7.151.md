# RFLUASETUP 0.7.151 BETA — RPM Setup

## 한국어

메인 메뉴에 RPM SETUP 바로가기를 추가했습니다. 기존 Full Setup → Profiles → Governor Settings의 Full Headspeed만 빠르게 확인하고 편집할 수 있습니다.

- PROFILE 1~3을 먼저 조회하며 NEXT에서 4~6을 조회합니다. PREV로 돌아올 때는 조회값과 변경값을 유지합니다.
- 현재 활성 프로파일은 녹색, 선택한 게이지는 주황색으로 표시됩니다.
- 상단 STEP 버튼은 1 / 5 / 10 / 50 / 100 RPM 단위를 순환하며 모든 게이지의 롤러 조절에 적용됩니다.
- 가로 게이지 터치·드래그 및 숫자 직접 입력을 지원합니다. RANGE는 3000 / 4000 / 5000 / 6000 / 7000 RPM을 선택하고 초과 값에는 자동 확장됩니다.
- SAVE를 눌렀을 때만 두 페이지의 변경된 Full Headspeed를 저장합니다. 다른 Governor 설정을 유지하고 활성 프로파일을 복원하도록 구현했습니다.

모의 FC 읽기·쓰기 및 오류 처리 검사를 통과했고 작성자가 실제 조종기 화면을 확인했습니다. 모든 기체/조종기 조합에서 비행 검증을 완료한 것은 아닙니다. DISARM 상태에서 모터 전원과 블레이드를 분리하고 READ FC / SAVE 중 프로파일 스위치를 움직이지 마세요. 비행 전에 PC Configurator에서 설정을 확인하십시오.

## English

New Home RPM SETUP shortcut to Governor Full Headspeed from Full Setup → Profiles → Governor Settings.

- Read PID profiles 1–3 initially and load profiles 4–6 on NEXT. Cached values and staged edits are retained when switching pages.
- Green highlights the active PID profile; orange highlights the selected gauge.
- A shared STEP button cycles 1 / 5 / 10 / 50 / 100 RPM for roller adjustments.
- Wide touch/drag gauges and direct numeric keypad; selectable 3000 / 4000 / 5000 / 6000 / 7000 RPM range with automatic expansion for greater values.
- SAVE commits only changed Full Headspeed values across both pages. Other Governor parameters are preserved and the original active profile is restored.

Simulated FC read/write and error-handling tests passed, and the author confirmed the revised transmitter interface. Complete flight and compatibility validation remain outstanding. Disarm, disconnect motor power, remove blades, keep the profile switch unchanged during READ FC/SAVE, and verify settings against the PC Configurator before flying.

## Installation / 설치

Back up the SD card and FC settings before installing. Copy the complete `SD-CARD/SCRIPTS` folder to the transmitter SD card. Verify the footer `0.7.151 RPM QUICK READ`. See INSTALL-EN.txt or 설치방법.txt.

설치 전 SD 카드와 FC 설정을 백업하세요. `SD-CARD/SCRIPTS` 폴더 전체를 조종기 SD 카드에 복사하고 하단 `0.7.151 RPM QUICK READ`를 확인하세요.
