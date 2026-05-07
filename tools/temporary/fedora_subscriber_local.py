import argparse
import importlib
import time

import paho.mqtt.client as mqtt


def load_kem(variant: str):
    candidates = []
    if variant == "512":
        candidates = ["ml_kem_512", "kyber512"]
    elif variant == "768":
        candidates = ["ml_kem_768", "kyber768"]
    elif variant == "1024":
        candidates = ["ml_kem_1024", "kyber1024"]

    for name in candidates:
        try:
            return importlib.import_module(f"pqcrypto.kem.{name}")
        except Exception:
            continue

    raise RuntimeError("No compatible pqcrypto KEM module found")


def main():
    parser = argparse.ArgumentParser(description="Temporary ML-KEM subscriber (Fedora local)")
    parser.add_argument("--broker", default="127.0.0.1", help="MQTT broker host")
    parser.add_argument("--port", type=int, default=1883, help="MQTT broker port")
    parser.add_argument("--username", default="", help="MQTT username")
    parser.add_argument("--password", default="", help="MQTT password")
    parser.add_argument("--variant", choices=["512", "768", "1024"], default="512")
    parser.add_argument("--topic-pubkey", default="pqc/handshake/pubkey")
    parser.add_argument("--topic-ciphertext", default="pqc/handshake/ciphertext")
    parser.add_argument("--csv-out", default="encaps_metrics_local.csv")
    args = parser.parse_args()

    kem = load_kem(args.variant)
    csv_file = open(args.csv_out, "a", encoding="utf-8")
    if csv_file.tell() == 0:
        csv_file.write("iter,variant,encaps_us\n")

    def on_connect(client, userdata, flags, reason_code, properties=None):
        client.subscribe(args.topic_pubkey, qos=1)

    def on_message(client, userdata, msg):
        payload = msg.payload
        if len(payload) < 4:
            return
        iter_id = int.from_bytes(payload[0:4], "little")
        pubkey = payload[4:]

        t0 = time.perf_counter_ns()
        ct, _ss = kem.encrypt(pubkey)
        t1 = time.perf_counter_ns()

        encaps_us = (t1 - t0) / 1000.0
        resp = iter_id.to_bytes(4, "little") + ct
        client.publish(args.topic_ciphertext, resp, qos=1, retain=False)

        line = f"{iter_id},{args.variant},{int(encaps_us)}\n"
        csv_file.write(line)
        csv_file.flush()
        print(line.strip())

    client = mqtt.Client(protocol=mqtt.MQTTv5)
    if args.username:
        client.username_pw_set(args.username, args.password)

    client.on_connect = on_connect
    client.on_message = on_message

    client.connect(args.broker, args.port, keepalive=60)
    client.loop_forever()


if __name__ == "__main__":
    main()
