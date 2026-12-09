# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project

SuksiVaaka ("ski scale") measures clamping force (puristusvoima) with a load cell. Two parts:

- **Firmware** (`src/main.cpp`, PlatformIO/Arduino) for a DFRobot FireBeetle 2 ESP32-E. Two boards exist: one ESP32-D0WD-V3 with **4 MB flash** and one real N16R2 (ESP32-D0WDR2-V3, 16 MB flash, 2 MB PSRAM). The build targets 4 MB so it runs on both; a 16 MB image boot-loops on the 4 MB board (`Detected size(4096k) smaller than the size in the binary image header`). Check with `esptool.py flash_id`. `huge_app.csv` (3 MB app, no OTA) is used because the BLE stack nearly fills the default 1.25 MB app partition. Reads an HX711, logs to serial and serves the value over BLE. There is no display (the OLED was removed on purpose).
- **iOS app** (`ios/`, SwiftUI + CoreBluetooth, iOS 17+) that connects over BLE, shows force in kg (with peak hold) and runs tare and calibration.

UI strings and comments are in Finnish.

## Commands

Firmware (single env `firebeetle2_esp32e`; `pio` is at `~/.platformio/penv/bin/pio` if not on PATH):

- Build: `pio run`; flash: `pio run -t upload`; serial: `pio device monitor` (115200). Board shows up as `/dev/cu.wchusbserial*` (CH340); `platformio.ini` matches that pattern.
- No tests exist (`test/` is the PlatformIO placeholder).

iOS (run from `ios/`):

- Build for simulator: `xcodebuild -project SuksiVaaka.xcodeproj -scheme SuksiVaaka -destination 'generic/platform=iOS Simulator' build`
- BLE does not work in the simulator; test on a real iPhone (set a signing team in Xcode first).
- The project uses a file-system-synchronized group: new `.swift` files in `ios/SuksiVaaka/` are picked up without editing `project.pbxproj`. Info.plist is generated from `INFOPLIST_KEY_*` build settings (Bluetooth usage text lives there).

## BLE protocol

Defined in both `src/main.cpp` and `ios/SuksiVaaka/BLEProtocol.swift`; change both together. Device name `SuksiVaaka`, service `7d0e1000-5a1b-4c8e-9f3a-2b6d8c4e1a00`:

- `...1001` measurement (read/notify): 12 bytes little-endian: `int32 raw` (tare-subtracted), `float32 kg`, `float32 factor` (0 = uncalibrated). Sent about every 0.5 s.
- `...1002` command (write): UTF-8 `t` (tare) or `c <kg>` (calibrate with known load; comma or point accepted).
- `...1003` response (read/notify): UTF-8 starting with `OK` or `VIRHE:`. The app relies on these prefixes.

The same commands also work over serial.

## Firmware architecture

- BLE callbacks run in the Bluedroid task, so `onWrite` only queues the command under a `portMUX`; `loop()` runs it (`handleCommand`), keeping all HX711 access on one task.
- Calibration factor (raw counts per kg) is stored in NVS via `Preferences` (namespace `suksivaaka`, key `factor`). The device tares at boot, so start it unloaded.
- `get_value(5)` blocks about 0.5 s (HX711 at 10 SPS). Calls are guarded with `wait_ready_timeout`, so a disconnected HX711 shows an error instead of hanging.

## Hardware

- Wiring: HX711 DOUT → D3 (GPIO26), SCK → D2 (GPIO25). **Power the HX711 from 3.3 V**: ESP32 GPIOs are not 5 V tolerant.
- Load cell: DAYSENSOR DYLY-101 S-type, 100 kg, 1.9985 mV/V, 4-wire full bridge. Load must go axially through the threaded holes.
- Expected factor ≈ 2^23 × 1.9985 mV/V × V_exc / 20 mV / 100 kg. That is about 34,000 counts/kg at 4.08 V excitation (old Uno setup), lower at 3.3 V. A factor orders of magnitude smaller means a wiring fault.
- Past fault: HX711 GND not connected to MCU GND, so the module grounded through I/O protection diodes (E− sat about 0.7 V above GND) and raw readings ignored load. Check E− vs MCU GND = 0 V when readings look dead.
