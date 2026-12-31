#!/usr/bin/env python3
"""Render cpu/memory/gpu usage as three concentric rings for waybar.

Waybar's custom module gets a tiny PNG (via image-path) plus a tooltip. The PNG
is rendered from an SVG and written to the path supplied by --out every run;
the module config reloads that file on each update.
"""

import argparse
import glob
import json
import math
import os
import shutil
import subprocess
import sys
import time
from collections import defaultdict
from pathlib import Path


def clamp(value, low=0.0, high=100.0):
    return max(low, min(high, value))


def read_state(path):
    try:
        return json.loads(path.read_text())
    except (OSError, ValueError):
        return {}


def write_state(path, state):
    try:
        path.parent.mkdir(parents=True, exist_ok=True)
        tmp = path.with_name(path.name + ".tmp")
        tmp.write_text(json.dumps(state, separators=(",", ":")))
        os.replace(tmp, path)
    except OSError:
        pass


def cpu_usage(state, now):
    try:
        with open("/proc/stat", "r", encoding="utf-8") as f:
            fields = [int(part) for part in f.readline().split()[1:]]
    except (OSError, ValueError):
        return None

    total = sum(fields)
    idle = fields[3] + (fields[4] if len(fields) > 4 else 0)
    previous = state.get("cpu")
    usage = None
    if previous:
        elapsed = now - previous.get("t", 0)
        total_delta = total - previous.get("total", total)
        idle_delta = idle - previous.get("idle", idle)
        if 0 < elapsed < 15 and total_delta > 0:
            usage = clamp(100.0 * (total_delta - idle_delta) / total_delta)
    state["cpu"] = {"t": now, "total": total, "idle": idle}
    return usage


def memory_usage():
    values = {}
    try:
        with open("/proc/meminfo", "r", encoding="utf-8") as f:
            for line in f:
                key, _, rest = line.partition(":")
                values[key] = int(rest.strip().split()[0])
    except (OSError, ValueError, IndexError):
        return None

    total = values.get("MemTotal", 0)
    available = values.get("MemAvailable", values.get("MemFree", 0))
    if total <= 0:
        return None
    return clamp(100.0 * (total - available) / total)


def nvidia_usage():
    smi = shutil.which("nvidia-smi")
    if not smi:
        return None, False
    try:
        result = subprocess.run(
            [smi, "--query-gpu=utilization.gpu", "--format=csv,noheader,nounits"],
            capture_output=True,
            text=True,
            timeout=1.5,
        )
    except (OSError, subprocess.SubprocessError):
        return None, False
    if result.returncode != 0:
        return None, False
    values = []
    for line in result.stdout.splitlines():
        try:
            values.append(float(line.strip().split(",")[0]))
        except ValueError:
            continue
    if not values:
        return None, True
    return clamp(max(values)), True


def sysfs_gpu_usage():
    values = []
    for path in glob.glob("/sys/class/drm/card[0-9]*/device/gpu_busy_percent"):
        try:
            values.append(float(Path(path).read_text().strip()))
        except (OSError, ValueError):
            continue
    if not values:
        return None
    return clamp(max(values))


def drm_fdinfo_sample():
    clients = {}
    capacities = {}
    proc = Path("/proc")
    for pid_dir in proc.iterdir():
        if not pid_dir.name.isdigit():
            continue
        fdinfo = pid_dir / "fdinfo"
        try:
            entries = list(fdinfo.iterdir())
        except OSError:
            continue
        for entry in entries:
            try:
                text = entry.read_text(encoding="utf-8", errors="ignore")
            except OSError:
                continue
            client_id = None
            engines = {}
            for line in text.splitlines():
                if line.startswith("drm-client-id:"):
                    client_id = line.split(":", 1)[1].strip()
                elif line.startswith("drm-engine-capacity-"):
                    key, _, value = line.partition(":")
                    cls = key[len("drm-engine-capacity-"):].strip()
                    try:
                        capacities[cls] = max(1, int(value.strip().split()[0]))
                    except (ValueError, IndexError):
                        pass
                elif line.startswith("drm-engine-"):
                    key, _, value = line.partition(":")
                    cls = key[len("drm-engine-"):].strip()
                    try:
                        engines[cls] = int(value.strip().split()[0])
                    except (ValueError, IndexError):
                        pass
            if engines:
                # Every fdinfo for the same DRM client reports the same counters.
                clients[client_id or f"{pid_dir.name}:{entry.name}"] = engines
    return clients, capacities


def fdinfo_gpu_usage(state, now):
    clients, capacities = drm_fdinfo_sample()
    previous = state.get("gpu")
    usage = None

    if clients and previous and previous.get("clients"):
        elapsed = now - previous.get("t", 0)
        if 0 < elapsed < 15:
            deltas = defaultdict(float)
            for client_id, engines in clients.items():
                old_engines = previous["clients"].get(client_id)
                if not old_engines:
                    continue
                for cls, value in engines.items():
                    old_value = old_engines.get(cls)
                    if old_value is None:
                        continue
                    delta = value - old_value
                    if delta >= 0:
                        deltas[cls] += delta

            for cls, delta in deltas.items():
                capacity = capacities.get(cls, 1)
                pct = delta / (elapsed * 1_000_000_000) / capacity * 100
                usage = pct if usage is None else max(usage, pct)
            if usage is not None:
                usage = clamp(usage)

    state["gpu"] = {"t": now, "clients": clients, "caps": capacities}
    return usage


def has_drm_card():
    return bool(glob.glob("/sys/class/drm/card[0-9]*"))


def gpu_usage(state, now):
    usage, nvidia_present = nvidia_usage()
    if nvidia_present:
        return (usage if usage is not None else 0.0), True

    usage = sysfs_gpu_usage()
    if usage is not None:
        return usage, True

    usage = fdinfo_gpu_usage(state, now)
    return (usage if usage is not None else 0.0), has_drm_card()


def svg_rings(rings, track_color):
    size = 32
    center = size / 2
    radii = [13.5, 9.5, 5.5] if len(rings) == 3 else [13.5, 7.5]
    stroke = 2.4
    parts = [
        f'<svg xmlns="http://www.w3.org/2000/svg" width="{size}" height="{size}" '
        f'viewBox="0 0 {size} {size}">'
    ]
    for (pct, color), radius in zip(rings, radii):
        circumference = 2 * math.pi * radius
        parts.append(
            f'<circle cx="{center}" cy="{center}" r="{radius}" fill="none" '
            f'stroke="{track_color}" stroke-opacity="0.38" stroke-width="{stroke}"/>'
        )
        if pct > 0:
            dash = circumference * clamp(pct) / 100
            parts.append(
                f'<circle cx="{center}" cy="{center}" r="{radius}" fill="none" '
                f'stroke="{color}" stroke-width="{stroke}" '
                f'stroke-dasharray="{dash:.2f} {circumference:.2f}" '
                f'transform="rotate(-90 {center} {center})"/>'
            )
    parts.append("</svg>")
    return "".join(parts)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--out", default="~/.cache/waybar/waybar-sysmon.png")
    parser.add_argument("--state", default="~/.cache/waybar/waybar-sysmon-state.json")
    parser.add_argument("--cpu-color", default="#e0af68")
    parser.add_argument("--mem-color", default="#7aa2f7")
    parser.add_argument("--gpu-color", default="#bb9af7")
    parser.add_argument("--track-color", default="#565f89")
    args = parser.parse_args()

    out = Path(os.path.expanduser(args.out))
    state_path = Path(os.path.expanduser(args.state))
    now = time.time()
    state = read_state(state_path)

    cpu = cpu_usage(state, now)
    mem = memory_usage()
    gpu, gpu_present = gpu_usage(state, now)
    write_state(state_path, state)

    rings = []
    tooltip = []
    if cpu is not None:
        rings.append((cpu, args.cpu_color))
        tooltip.append(f"cpu  {cpu:5.1f}%")
    if mem is not None:
        rings.append((mem, args.mem_color))
        tooltip.append(f"mem  {mem:5.1f}%")
    if gpu_present:
        rings.append((gpu if gpu is not None else 0.0, args.gpu_color))
        tooltip.append(f"gpu  {(gpu or 0.0):5.1f}%")
    tooltip.append("click: btop")

    try:
        out.parent.mkdir(parents=True, exist_ok=True)
        svg_path = out.with_suffix(".svg")
        svg_path.write_text(svg_rings(rings, args.track_color), encoding="utf-8")
        tmp = out.with_suffix(".tmp.png")
        converter = shutil.which("rsvg-convert")
        if converter:
            subprocess.run(
                [converter, "-w", "64", "-h", "64", "-o", str(tmp), str(svg_path)],
                check=True,
                timeout=2,
            )
            os.replace(tmp, out)
        else:
            # gdk-pixbuf sniffs content, so an SVG under a .png name still works
            # on systems whose SVG loader is installed.
            os.replace(svg_path, out)
    except (OSError, subprocess.SubprocessError) as error:
        print(f"waybar-sysmon: could not render icon: {error}", file=sys.stderr)

    print(json.dumps({"text": "", "tooltip": "\n".join(tooltip), "class": "normal"}))


if __name__ == "__main__":
    main()
