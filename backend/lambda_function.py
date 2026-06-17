import json
import os
import time
from decimal import Decimal
from datetime import datetime, timezone

import boto3
from boto3.dynamodb.conditions import Key

TABLE_NAME = os.environ.get("TABLE_NAME", "EnergyReadings")
dynamodb = boto3.resource("dynamodb")
table = dynamodb.Table(TABLE_NAME)


def decimal_default(obj):
    if isinstance(obj, Decimal):
        if obj % 1 == 0:
            return int(obj)
        return float(obj)
    raise TypeError


def response(status_code, data):
    return {
        "statusCode": status_code,
        "headers": {
            "Content-Type": "application/json",
            "Access-Control-Allow-Origin": "*",
            "Access-Control-Allow-Headers": "Content-Type",
            "Access-Control-Allow-Methods": "GET,OPTIONS",
        },
        "body": json.dumps(data, ensure_ascii=False, default=decimal_default),
    }


def now_iso():
    return datetime.now(timezone.utc).isoformat(timespec="seconds")


def save_iot_reading(event):
    device_id = str(event.get("device_id", "energy-device-01"))

    item = {
        "device_id": device_id,
        "timestamp": str(event.get("timestamp") or now_iso()),
        "location": str(event.get("location", "Kampus A Blok")),
        "voltage": Decimal(str(event.get("voltage", 220))),
        "current": Decimal(str(event.get("current", 0))),
        "power_kw": Decimal(str(event.get("power_kw", 0))),
        "consumption_kwh": Decimal(str(event.get("consumption_kwh", 0))),
        "temperature": Decimal(str(event.get("temperature", 25))),
    }

    # Basit durum bilgisi: tüketim yüksekse arayüzde uyarı gösteriyoruz.
    if item["power_kw"] >= Decimal("4.0"):
        item["status"] = "Yüksek tüketim"
    elif item["power_kw"] >= Decimal("2.5"):
        item["status"] = "Orta tüketim"
    else:
        item["status"] = "Normal"

    table.put_item(Item=item)
    return {"saved": True, "item": item}


def list_readings(limit=50):
    result = table.scan(Limit=200)
    items = result.get("Items", [])
    items.sort(key=lambda x: x.get("timestamp", ""), reverse=True)
    return items[:limit]


def get_stats():
    items = list_readings(limit=100)
    if not items:
        return {
            "count": 0,
            "total_kwh": 0,
            "average_power_kw": 0,
            "max_power_kw": 0,
            "latest_status": "Veri yok",
        }

    total_kwh = sum(Decimal(str(x.get("consumption_kwh", 0))) for x in items)
    total_power = sum(Decimal(str(x.get("power_kw", 0))) for x in items)
    max_power = max(Decimal(str(x.get("power_kw", 0))) for x in items)

    return {
        "count": len(items),
        "total_kwh": round(float(total_kwh), 3),
        "average_power_kw": round(float(total_power / len(items)), 3),
        "max_power_kw": round(float(max_power), 3),
        "latest_status": items[0].get("status", "Bilinmiyor"),
        "latest_time": items[0].get("timestamp"),
    }


def handle_api(event):
    method = event.get("requestContext", {}).get("http", {}).get("method", "GET")
    path = event.get("rawPath", "/")

    if method == "OPTIONS":
        return response(200, {"ok": True})

    if method == "GET" and path == "/readings":
        return response(200, {"readings": list_readings()})

    if method == "GET" and path == "/stats":
        return response(200, get_stats())

    return response(404, {"message": "Endpoint bulunamadı"})


def lambda_handler(event, context):
    # API Gateway isteği ise web sitesine veri döndür.
    if "requestContext" in event:
        return handle_api(event)

    # AWS IoT Core topic rule ile gelen MQTT verisi ise DynamoDB'ye kaydet.
    saved = save_iot_reading(event)
    return json.loads(json.dumps(saved, default=decimal_default, ensure_ascii=False))
