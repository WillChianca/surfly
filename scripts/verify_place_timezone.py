"""Read-only regression probe for Figueira da Foz's resolved forecast timezone.

The geocoding result is a CITY reference, never an app beach/catalogue entry.
Apple Maps beach discovery must additionally be tested on iOS.
"""
from datetime import datetime, timezone
import json
from pathlib import Path
from urllib.parse import urlencode
from urllib.request import urlopen


def get(url, params):
    with urlopen(url + "?" + urlencode(params), timeout=25) as response:
        return json.load(response)


if __name__ == "__main__":
    places = get("https://geocoding-api.open-meteo.com/v1/search", {
        "name": "Figueira da Foz", "count": 5, "language": "pt", "format": "json"
    })
    place = next(p for p in places["results"] if p["country_code"] == "PT")
    weather = get("https://api.open-meteo.com/v1/forecast", {
        "latitude": place["latitude"], "longitude": place["longitude"],
        "timezone": "auto", "current": "temperature_2m", "forecast_days": 1,
    })
    assert place["timezone"] == weather["timezone"] == "Europe/Lisbon"
    result = {"retrieved_at_utc": datetime.now(timezone.utc).isoformat(), "city": place["name"],
              "coordinate_source": "Open-Meteo geocoding", "timezone": weather["timezone"], "status": "PASS"}
    output = Path(__file__).resolve().parents[1] / "tmp" / "timezone-verification.json"
    output.parent.mkdir(exist_ok=True)
    output.write_text(json.dumps(result, indent=2), encoding="utf-8")
    print(json.dumps(result, indent=2))
