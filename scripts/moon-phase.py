#!/usr/bin/env python3
"""Small waybar helper: current moon phase emoji + tooltip.

Uses the mean lunar/solar elements plus the main phase-angle terms from Meeus,
which is accurate to a few hours for an emoji.
"""

import json
import math
from datetime import datetime, timezone

SYNODIC_MONTH = 29.530588853
EMOJI = ["🌑", "🌒", "🌓", "🌔", "🌕", "🌖", "🌗", "🌘"]
NAMES = [
    "new moon",
    "waxing crescent",
    "first quarter",
    "waxing gibbous",
    "full moon",
    "waning gibbous",
    "last quarter",
    "waning crescent",
]


def julian_date(dt):
    year, month = dt.year, dt.month
    if month <= 2:
        year -= 1
        month += 12
    a = year // 100
    b = 2 - a + a // 4
    day = dt.day + (dt.hour + dt.minute / 60 + dt.second / 3600) / 24
    return int(365.25 * (year + 4716)) + int(30.6001 * (month + 1)) + day + b - 1524.5


def sin_deg(value):
    return math.sin(math.radians(value))


def moon_state(now):
    t = (julian_date(now) - 2451545.0) / 36525.0
    d = (
        297.8501921
        + 445267.1114034 * t
        - 0.0018819 * t * t
        + t**3 / 545868
        - t**4 / 113065000
    ) % 360
    m = (
        357.5291092
        + 35999.0502909 * t
        - 0.0001536 * t * t
        + t**3 / 24490000
    ) % 360
    mp = (
        134.9633964
        + 477198.8675055 * t
        + 0.0087414 * t * t
        + t**3 / 69699
        - t**4 / 14712000
    ) % 360

    # Phase angle, 0 at full moon and 180 at new moon.
    phase_angle = (
        180
        - d
        - 6.289 * sin_deg(mp)
        + 2.100 * sin_deg(m)
        - 1.274 * sin_deg(2 * d - mp)
        - 0.658 * sin_deg(2 * d)
        - 0.214 * sin_deg(2 * mp)
        - 0.110 * sin_deg(d + mp)
        - 0.059 * sin_deg(2 * d - m)
        - 0.057 * sin_deg(2 * d + mp)
        - 0.037 * sin_deg(2 * m - mp)
        - 0.030 * sin_deg(m + mp)
        + 0.023 * sin_deg(2 * d - m - mp)
        + 0.017 * sin_deg(2 * d + m)
        - 0.016 * sin_deg(2 * m - 2 * d)
        - 0.014 * sin_deg(mp + 2 * d)
        + 0.010 * sin_deg(mp - 2 * d)
    )
    elongation = (180 - phase_angle) % 360
    index = int(elongation / 45 + 0.5) % 8
    illumination = (1 + math.cos(math.radians(phase_angle))) / 2 * 100
    age = elongation / 360 * SYNODIC_MONTH
    return index, age, illumination


def main():
    now = datetime.now(timezone.utc)
    index, age, illumination = moon_state(now)
    text = EMOJI[index]
    tooltip = (
        f"{NAMES[index]}\n"
        f"illumination {illumination:.0f}%\n"
        f"moon age {age:.1f} days\n"
        "click: control center"
    )
    print(json.dumps({"text": text, "tooltip": tooltip, "class": "moon"}))


if __name__ == "__main__":
    main()
