# ML-KEM (FIPS 203) on ESP32-S3

This project runs ML-KEM (PQClean, clean C) on ESP32-S3 using ESP-IDF v5.4 with two scenarios:

- Scenario 1: MQTT v5.0 handshake (KeyGen + Decaps on ESP32, Encaps on Windows)
- Scenario 2: Local compute benchmark (KeyGen/Encaps/Decaps all on ESP32)

Raw metrics are printed as CSV over UART.

## Build

1. Set target:
   - `idf.py set-target esp32s3`
2. Configure:
   - `idf.py menuconfig`
     - `ML-KEM App` menu
       - Select scenario and ML-KEM variant
       - Set Wi-Fi SSID/PASSWORD
         - Set MQTT broker URI and credentials (fill in broker IP here)
       - Set INA219 settings
3. Build and flash:
   - `idf.py build flash monitor`

## UART CSV

UART baudrate is configured in menuconfig under `ML-KEM App -> CSV UART baudrate`.

## Mosquitto (Fedora)

Example config: see `tools/fedora_mosquitto.conf`.
Create password file:

```
mosquitto_passwd -c /etc/mosquitto/pwfile <username>
```

## Windows subscriber

See `tools/windows_subscriber.py`. It subscribes to the pubkey topic, performs Encapsulation, then publishes ciphertext.

Recommended dependencies:

```
pip install paho-mqtt pqcrypto
```

If `pqcrypto` exposes Kyber names instead of ML-KEM names, the script falls back to `kyber512/768/1024`.

## Notes

- Scenario 1 connects once and performs 100 handshake iterations on the same MQTT session.
- If `Reconnect MQTT each iteration` is enabled, Scenario 1 will reconnect before each iteration (auth per iter) and the connect time is excluded from the CSV window.
- Energy per iteration is integrated by sampling INA219 during the measured window.
- CPU utilization for scenario 1 is approximated as (keygen_us + decaps_us) / handshake_us.
