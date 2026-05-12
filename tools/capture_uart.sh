#!/usr/bin/env bash
set -euo pipefail

if [ $# -lt 4 ]; then
    echo "Usage: $0 <port> <scenario:s1|s2> <variant:512|768|1024> <pie:pieon|pieoff> [baud]"
    exit 1
fi

PORT="$1"
SCENARIO="$2"
VARIANT="$3"
PIE_ARG="${4:-}"
BAUD_ARG="${5:-}"

case "$PIE_ARG" in
    pieon|pieoff)
        PIE_TAG="$PIE_ARG"
        BAUD="${BAUD_ARG:-921600}"
        ;;
    pie|on)
        PIE_TAG="pieon"
        BAUD="${BAUD_ARG:-921600}"
        ;;
    nopie|off)
        PIE_TAG="pieoff"
        BAUD="${BAUD_ARG:-921600}"
        ;;
    *)
        if [[ "$PIE_ARG" =~ ^[0-9]+$ ]]; then
            PIE_TAG="pieoff"
            BAUD="$PIE_ARG"
            echo "PIE flag missing, defaulting to pieoff" >&2
        else
            echo "Invalid pie flag: $PIE_ARG (use pieon or pieoff)"
            exit 1
        fi
        ;;
esac

case "$SCENARIO" in
    s1|s2) ;;
    *)
        echo "Invalid scenario: $SCENARIO (use s1 or s2)"
        exit 1
        ;;
 esac

case "$VARIANT" in
    512|768|1024) ;;
    *)
        echo "Invalid variant: $VARIANT (use 512, 768, or 1024)"
        exit 1
        ;;
 esac

if [ -z "${IDF_PATH:-}" ] && [ -f "$HOME/esp/esp-idf/export.sh" ]; then
    # Best-effort ESP-IDF environment setup.
    # shellcheck source=/dev/null
    source "$HOME/esp/esp-idf/export.sh" >/dev/null 2>&1
fi

TS="$(date +"%Y%m%d_%H%M%S")"
RAW_DIR="data/raw"
CSV_DIR="data/csv"
RAW_LOG="$RAW_DIR/${SCENARIO}_${VARIANT}_${PIE_TAG}_${TS}.log"
CSV_OUT="$CSV_DIR/${SCENARIO}_${VARIANT}_${PIE_TAG}_${TS}.csv"

mkdir -p "$RAW_DIR" "$CSV_DIR"

echo "Capturing UART to: $RAW_LOG"
echo "Filtered CSV to:  $CSV_OUT"
echo "Stop capture with Ctrl+] in monitor or Ctrl+C here."

idf.py -p "$PORT" -b "$BAUD" monitor \
    | sed -u 's/\x1b\[[0-9;]*m//g' \
    | tee "$RAW_LOG" \
    | awk -v s="$SCENARIO" 'BEGIN{pattern="^" s ","} /^scenario,/ {print; fflush(); next} $0 ~ pattern {print; fflush()}' \
    > "$CSV_OUT"
