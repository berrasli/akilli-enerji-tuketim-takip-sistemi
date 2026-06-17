import argparse
import json
import random
import time
from datetime import datetime, timezone

from awscrt import io, mqtt
from awsiot import mqtt_connection_builder


def build_payload(device_id):
    power_kw = round(random.uniform(0.8, 5.2), 2)
    voltage = round(random.uniform(215, 230), 1)
    current = round((power_kw * 1000) / voltage, 2)
    consumption_kwh = round(power_kw / 60, 3)  # 1 dakikalık örnek tüketim

    return {
        "device_id": device_id,
        "timestamp": datetime.now(timezone.utc).isoformat(timespec="seconds"),
        "location": "Kampus A Blok",
        "voltage": voltage,
        "current": current,
        "power_kw": power_kw,
        "consumption_kwh": consumption_kwh,
        "temperature": round(random.uniform(24, 38), 1),
    }


def main():
    parser = argparse.ArgumentParser(description="AWS IoT Core enerji cihazı simülatörü")
    parser.add_argument("--endpoint", required=True, help="AWS IoT endpoint")
    parser.add_argument("--cert", required=True, help="Cihaz sertifikası .crt")
    parser.add_argument("--key", required=True, help="Private key .key")
    parser.add_argument("--root-ca", required=True, help="Amazon Root CA dosyası")
    parser.add_argument("--device-id", default="energy-device-01")
    parser.add_argument("--count", type=int, default=20)
    parser.add_argument("--interval", type=int, default=5)
    args = parser.parse_args()

    event_loop_group = io.EventLoopGroup(1)
    host_resolver = io.DefaultHostResolver(event_loop_group)
    client_bootstrap = io.ClientBootstrap(event_loop_group, host_resolver)

    mqtt_connection = mqtt_connection_builder.mtls_from_path(
        endpoint=args.endpoint,
        cert_filepath=args.cert,
        pri_key_filepath=args.key,
        client_bootstrap=client_bootstrap,
        ca_filepath=args.root_ca,
        client_id=args.device_id,
        clean_session=False,
        keep_alive_secs=30,
    )

    print("IoT Core bağlantısı kuruluyor...")
    mqtt_connection.connect().result()
    print("Bağlandı.")

    topic = f"energy/{args.device_id}/telemetry"
    for i in range(args.count):
        payload = build_payload(args.device_id)
        mqtt_connection.publish(
            topic=topic,
            payload=json.dumps(payload),
            qos=mqtt.QoS.AT_LEAST_ONCE,
        )
        print(f"{i + 1}. veri gönderildi:", payload)
        time.sleep(args.interval)

    mqtt_connection.disconnect().result()
    print("Simülasyon tamamlandı.")


if __name__ == "__main__":
    main()
