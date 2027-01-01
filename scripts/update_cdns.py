#!/usr/bin/env python3
"""
Scans *.voidviral.org CDN nodes, keeps live non-throttled US/new-cluster nodes,
and updates cdns.json only when the active node list actually changes.
"""

import concurrent.futures
import datetime
import json
import pathlib
import socket
import subprocess
import sys
import urllib.request

ROOT_DIR = pathlib.Path(__file__).resolve().parent.parent
CDNS_JSON_PATH = ROOT_DIR / "cdns.json"

# Known slow/blocked European & Moscow prefixes that should NOT be auto-added as fast US/bypass presets
EXCLUDED_PREFIXES = (
    "176.58.",     # Main EU cluster (throttled to ~21 KB/s in Thailand during peak)
    "185.190.",    # Dead NL cluster
    "146.255.",    # Dead Moscow cluster
)

# Color / gemstone / shade dictionary for discovering *.voidviral.org US nodes + geo keywords
CANDIDATE_WORDS = sorted(set([
    "green", "blue", "red", "orange", "yellow", "white", "black", "purple", "violet",
    "pink", "cyan", "magenta", "gold", "silver", "gray", "grey", "brown", "indigo",
    "teal", "lime", "navy", "maroon", "olive", "coral", "amber", "ivory", "crimson",
    "scarlet", "azure", "turquoise", "emerald", "ruby", "sapphire", "pearl", "bronze",
    "jade", "onyx", "topaz", "mint", "peach", "plum", "khaki", "beige", "lavender",
    "lilac", "salmon", "ochre", "sienna", "burgundy", "charcoal", "copper", "cream",
    "ebony", "fuchsia", "garnet", "hazel", "lemon", "mahogany", "malachite", "mauve",
    "mustard", "opal", "orchid", "periwinkle", "quartz", "rose", "rust", "sand",
    "sepia", "slate", "tan", "taupe", "ultramarine", "vermilion", "viridian", "wheat",
    "wine", "amethyst", "aquamarine", "beryl", "citrine", "diamond", "jasper",
    "obsidian", "peridot", "spinel", "tourmaline", "zircon", "caramel", "cherry",
    "chocolate", "cinnamon", "denim", "flint", "forest", "ice", "kelly", "linen",
    "melon", "moss", "raspberry", "royal", "sage", "sky", "smoke", "snow", "steel",
    "strawberry", "tangerine", "vanilla", "cerulean", "chartreuse", "cerise",
    "saffron", "carmine", "auburn", "russet", "terracotta", "apricot", "blush",
    "canary", "celadon", "chestnut", "claret", "magnolia", "mango", "mulberry",
    "myrtle", "persimmon", "pistachio", "puce", "pumpkin", "sangria", "thistle",
    "umber", "wisteria", "cardinal", "celeste", "champagne", "cinnabar", "lapis",
    "olive", "pine", "redwood", "rosewood", "shamrock", "sunset", "tangelo",
    # Geo hints in case Asian or new regional clusters appear
    "asia", "sg", "singapore", "tokyo", "jp", "hk", "hongkong", "seoul", "kr",
    "th", "bkk", "au", "sydney", "in", "mumbai", "us", "eu", "la", "ny", "miami",
]))

COLOR_KEY_MAP = {
    "green": "green",
    "emerald": "green",
    "jade": "green",
    "mint": "green",
    "lime": "green",
    "olive": "green",
    "sage": "green",
    "forest": "green",
    "blue": "blue",
    "azure": "blue",
    "cyan": "blue",
    "teal": "blue",
    "sky": "blue",
    "navy": "blue",
    "sapphire": "blue",
    "cobalt": "blue",
    "red": "red",
    "crimson": "red",
    "scarlet": "red",
    "vermilion": "red",
    "maroon": "red",
    "ruby": "red",
    "burgundy": "red",
    "cherry": "red",
    "rose": "red",
    "orange": "orange",
    "amber": "orange",
    "coral": "orange",
    "gold": "orange",
    "peach": "orange",
    "tangerine": "orange",
    "yellow": "orange",
    "indigo": "purple",
    "lilac": "purple",
    "purple": "purple",
    "violet": "purple",
    "lavender": "purple",
    "plum": "purple",
    "orchid": "purple",
    "amethyst": "purple",
    "magenta": "purple",
    "pink": "purple",
}


def load_existing_json():
    if not CDNS_JSON_PATH.exists():
        return None
    try:
        return json.loads(CDNS_JSON_PATH.read_text(encoding="utf-8"))
    except Exception:
        return None


def fetch_crt_subdomains():
    names = set()
    try:
        req = urllib.request.Request(
            "https://crt.sh/?q=%25.voidviral.org&output=json",
            headers={"User-Agent": "RezkaCDNSwitcher-Scanner/1.0"},
        )
        with urllib.request.urlopen(req, timeout=8) as r:
            for item in json.loads(r.read().decode("utf-8", errors="ignore")):
                for line in str(item.get("name_value", "")).splitlines():
                    h = line.strip().lower().lstrip("*.")
                    if h.endswith(".voidviral.org") and h.count(".") == 2:
                        names.add(h)
    except Exception as exc:
        print(f"[info] crt.sh skipped: {exc}", file=sys.stderr)
    return names


def resolve_ipv4(host):
    try:
        ips = sorted({info[4][0] for info in socket.getaddrinfo(host, 443, socket.AF_INET)})
        return host, ips[0] if ips else None
    except Exception:
        return host, None


def probe_https(host_ip):
    host, ip = host_ip
    # Retry once on transient network blip
    for _ in range(2):
        res = subprocess.run(
            [
                "curl", "-4", "-s", "-I", "-m", "4",
                "-o", "/dev/null",
                "-w", "%{http_code} %{time_connect}",
                f"https://{host}/",
            ],
            capture_output=True,
            text=True,
        )
        parts = res.stdout.strip().split()
        if len(parts) == 2 and parts[0] != "000":
            code = int(parts[0])
            tcp_ms = int(float(parts[1]) * 1000)
            if 100 <= code < 600:
                return host, ip, True, tcp_ms
    return host, ip, False, None


def lookup_regions(ips):
    if not ips:
        return {}
    mapping = {}
    try:
        req = urllib.request.Request(
            "http://ip-api.com/batch?fields=query,countryCode,city",
            data=json.dumps(ips[:100]).encode("utf-8"),
            headers={"Content-Type": "application/json"},
        )
        with urllib.request.urlopen(req, timeout=8) as r:
            for item in json.loads(r.read().decode("utf-8", errors="ignore")):
                cc = item.get("countryCode", "")
                city = item.get("city", "")
                if cc == "US":
                    mapping[item["query"]] = "США"
                elif cc == "SG":
                    mapping[item["query"]] = "Сингапур"
                elif cc == "JP":
                    mapping[item["query"]] = "Япония"
                elif cc == "HK":
                    mapping[item["query"]] = "Гонконг"
                elif cc == "NL":
                    mapping[item["query"]] = "Нидерланды"
                elif cc == "DE":
                    mapping[item["query"]] = "Германия"
                elif cc:
                    mapping[item["query"]] = f"{cc} {city}".strip()
    except Exception as exc:
        print(f"[info] geo lookup skipped: {exc}", file=sys.stderr)
    return mapping


def main():
    existing = load_existing_json()
    existing_hosts = {n["host"].lower() for n in (existing or {}).get("nodes", []) if "host" in n}

    candidates = {f"{w}.voidviral.org" for w in CANDIDATE_WORDS}
    candidates |= existing_hosts
    candidates |= fetch_crt_subdomains()

    resolved = []
    with concurrent.futures.ThreadPoolExecutor(max_workers=50) as ex:
        for host, ip in ex.map(resolve_ipv4, sorted(candidates)):
            if not ip:
                continue
            if any(ip.startswith(prefix) for prefix in EXCLUDED_PREFIXES):
                continue
            resolved.append((host, ip))

    print(f"[info] Candidate non-throttled hosts resolved: {len(resolved)}")

    live = []
    with concurrent.futures.ThreadPoolExecutor(max_workers=16) as ex:
        for host, ip, ok, tcp_ms in ex.map(probe_https, resolved):
            status = f"OK ({tcp_ms}ms)" if ok else "DOWN"
            print(f"  {host:<26} {ip:<16} {status}")
            if ok:
                live.append((host, ip))

    if not live:
        print("[warn] 0 live nodes responded — preserving existing cdns.json to prevent accidental wipe.", file=sys.stderr)
        return 0

    regions = lookup_regions(sorted({ip for _, ip in live}))

    # Stable alphabetical order by host so git diff only triggers when nodes are added/removed
    live.sort(key=lambda pair: pair[0])

    nodes_payload = []
    for host, ip in live:
        short = host.split(".")[0].capitalize()
        region = regions.get(ip, "Зарубежный")
        color_key = COLOR_KEY_MAP.get(host.split(".")[0].lower(), "blue")
        nodes_payload.append({
            "host": host,
            "name": f"{short} CDN",
            "shortName": short,
            "region": region,
            "colorKey": color_key,
        })

    old_nodes = (existing or {}).get("nodes", [])
    if old_nodes == nodes_payload:
        print(f"[info] No changes in live CDN list ({len(nodes_payload)} nodes).")
        return 0

    output = {
        "version": 1,
        "updated_at": datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
        "nodes": nodes_payload,
    }
    CDNS_JSON_PATH.write_text(json.dumps(output, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"[info] Updated cdns.json with {len(nodes_payload)} live nodes.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
