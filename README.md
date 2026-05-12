# ML-KEM (FIPS 203) on ESP32-S3

This project runs ML-KEM (PQClean, clean C) on ESP32-S3 using ESP-IDF v5.4 with two scenarios:

- Scenario 1: MQTT v5.0 handshake (KeyGen + Decaps on ESP32, Encaps on subscriber)
- Scenario 2: Local compute benchmark (KeyGen/Encaps/Decaps all on ESP32)

Raw metrics are printed as CSV over UART.

## Hardware wiring (CP2102 + INA219)

Goal: keep the ESP32-S3 power path flowing through INA219 so energy is measured.

Power path (example with 5V):

```
5V source -> INA219 VIN+
INA219 VIN- -> ESP32 5V (or VBUS) pin
GND (source, INA219, ESP32) all tied together
```

INA219 logic (I2C):

```
ESP32 3V3 -> INA219 VCC
ESP32 GPIO8 (SDA) -> INA219 SDA
ESP32 GPIO9 (SCL) -> INA219 SCL
ESP32 GND -> INA219 GND
```

CP2102 6-pin UART (check your board labels):

```
CP2102 TXD -> ESP32 RX0 (GPIO44 on most ESP32-S3 devkits)
CP2102 RXD -> ESP32 TX0 (GPIO43 on most ESP32-S3 devkits)
CP2102 GND -> ESP32 GND
Optional auto-reset (only if your board supports it):
CP2102 DTR -> ESP32 IO0 (BOOT)
CP2102 RTS -> ESP32 EN (RESET)
If you only have DTR:
CP2102 DTR -> ESP32 IO0 (BOOT)
RTS not connected (use manual RESET during flashing)
```

Notes:

- Use only one power source. If you power the board via CP2102 5V, route it through INA219 VIN+ and VIN-.
- Avoid powering the board from USB-C while measuring energy (USB-C bypasses INA219).
- If DTR is wired but RTS is not, press RESET once during flashing (manual reset).
- If neither DTR nor RTS is wired, use BOOT + RESET buttons during flashing.

## Build and flash (step by step)

1. Set target:
   - `idf.py set-target esp32s3`
2. Configure:
   - `idf.py menuconfig`
     - `ML-KEM App` menu
       - Select scenario and ML-KEM variant
       - Set Wi-Fi SSID/PASSWORD (Scenario 1 only)
       - Set MQTT broker URI and credentials (Scenario 1 only)
       - Set INA219 settings (I2C pins and sample period)
3. Build:
   - `idf.py build`
4. Flash:
   - `idf.py -p /dev/ttyUSB0 flash`
   - DTR only: press RESET once when flashing starts (after the command is running).
   - No DTR/RTS: hold BOOT, tap RESET, then release BOOT when flashing starts.
5. Monitor:
   - `idf.py -p /dev/ttyUSB0 -b 921600 monitor`

## Configuration quick reference (menuconfig)

All settings are in `ML-KEM App`:

- Scenario selection: `Scenario`
- Variant selection: `ML-KEM variant`
- Iterations: `Iterations per run`
- UART baudrate: `CSV UART baudrate`
- Wi-Fi: `Wi-Fi SSID`, `Wi-Fi password`
- MQTT: `MQTT broker URI`, `MQTT username`, `MQTT password`, `MQTT QoS`
- Topics: `MQTT topic (pubkey)`, `MQTT topic (ciphertext)`
- Auth per-iteration: `Reconnect MQTT each iteration`
- INA219: I2C port/pins, address, shunt value, ADC mode, sample period, I2C frequency
- FreeRTOS tick rate (for energy resolution): `Component config -> FreeRTOS -> Tick rate (Hz)`

## Scenario selection

### Scenario 1 (MQTT handshake)

1. Choose `Scenario 1 (MQTT handshake)` in menuconfig.
2. Set broker URI, username, password, topics, and QoS.
3. Set `Reconnect MQTT each iteration` to enable auth per iteration.

### Scenario 2 (local compute)

1. Choose `Scenario 2 (local compute)` in menuconfig.
2. No MQTT required.

## Scenario 2 metrics (CSV columns)

The Scenario 2 CSV header is:

```
scenario,variant,iter,op,cycles,time_us,energy_uj,heap_free,heap_min,stack_hwm_bytes
```

Meaning of each column and how it is measured:

- `scenario`: Always `s2` for Scenario 2 output.
- `variant`: ML-KEM variant string (e.g., `ML-KEM-512`).
- `iter`: Iteration index (0 to `CONFIG_MLKEM_ITERATIONS - 1`).
- `op`: Operation name, one of `keygen`, `encaps`, `decaps`.
- `cycles`: CPU cycle count for the operation; measured by `esp_cpu_get_cycle_count()` before and after the call.
- `time_us`: Elapsed time in microseconds for the operation; measured by `esp_timer_get_time()` before and after.
- `energy_uj`: Energy in microjoules for the operation window; computed by sampling INA219 power and integrating over time between `energy_sampler_start()` and `energy_sampler_stop()`.
- `heap_free`: Current free heap (bytes) at log time; from `esp_get_free_heap_size()`.
- `heap_min`: Minimum free heap (bytes) seen since boot; from `esp_get_minimum_free_heap_size()`.
- `stack_hwm_bytes`: Stack high-water mark (bytes) for the current task; from `uxTaskGetStackHighWaterMark()`.

## UART CSV output

UART baudrate is configured in menuconfig under `ML-KEM App -> CSV UART baudrate`.
The CSV headers are printed at the start of each run. Scenario 1 rows start with `s1`,
Scenario 2 rows start with `s2`.

## Mosquitto (Fedora)

Example config: see [tools/fedora_mosquitto.conf](tools/fedora_mosquitto.conf).
Create password file:

```
mosquitto_passwd -c /etc/mosquitto/pwfile <username>
```

## Subscriber (Windows or Fedora)

See [tools/windows_subscriber.py](tools/windows_subscriber.py). It subscribes to the pubkey topic, performs Encapsulation, then publishes ciphertext.
It works on both Windows and Fedora (same Python script).

Recommended dependencies:

```
pip install paho-mqtt pqcrypto
```

If `pqcrypto` exposes Kyber names instead of ML-KEM names, the script falls back to `kyber512/768/1024`.

For single-laptop testing (broker + subscriber on Fedora), you can also use
[tools/temporary/fedora_subscriber_local.py](tools/temporary/fedora_subscriber_local.py). It writes encapsulation
timings to a CSV file (set with `--csv-out`) and prints one CSV line per message.

## Capture raw CSV data (step by step)

Output folders (created automatically by the script):

- `data/raw/` : full UART log (sanitized)
- `data/csv/` : filtered CSV rows only

File naming pattern:

```
data/raw/<s1|s2>_<variant>_<pieon|pieoff>_YYYYMMDD_HHMMSS.log
data/csv/<s1|s2>_<variant>_<pieon|pieoff>_YYYYMMDD_HHMMSS.csv
```

Recommended capture script:

```
bash tools/capture_uart.sh /dev/ttyUSB0 s2 512 pieoff
```

### Scenario 1 (MQTT handshake)

1. Start broker (Fedora example):
   - `sudo mosquitto -c /etc/mosquitto/mosquitto.conf`
2. Start subscriber (same laptop if needed):
   - `python3 tools/temporary/fedora_subscriber_local.py --broker 127.0.0.1 --port 1883 --username <user> --password <pass> --variant 512`
3. Build and flash the ESP32-S3 (see steps above).
4. Capture UART CSV:
   - `bash tools/capture_uart.sh /dev/ttyUSB0 s1 512 pieoff`

Notes:

- The subscriber also prints `iter,variant,encaps_us` and saves to a CSV file (set with `--csv-out`).

### Scenario 2 (local compute)

1. Build and flash the ESP32-S3 (see steps above).
2. Capture UART CSV:
   - `bash tools/capture_uart.sh /dev/ttyUSB0 s2 512 pieoff`

If you see task watchdog warnings, increase `INA219 sample period (ms)` in menuconfig (for example 10 ms).
For better energy resolution, set FreeRTOS tick rate to 1000 Hz in menuconfig.

## Notes

- Scenario 1 connects once and performs 100 handshake iterations on the same MQTT session.
- If `Reconnect MQTT each iteration` is enabled, Scenario 1 will reconnect before each iteration (auth per iter) and the connect time is excluded from the CSV window.
- Energy per iteration is integrated by sampling INA219 during the measured window.
- CPU utilization for scenario 1 is approximated as (keygen_us + decaps_us) / handshake_us.
