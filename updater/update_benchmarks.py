#!/usr/bin/env python3
"""Fetch top Mythic+ DPS benchmarks from the Warcraft Logs API and write
them into the addon's Data.lua.

Usage:
    1. Create an API client at https://www.warcraftlogs.com/api/clients
       (any redirect URL works, you only need the client credentials flow).
    2. Copy config.example.json to config.json and fill in client_id/secret.
    3. Run:  python update_benchmarks.py
       The first run (zone_id = null) lists the available Mythic+ zones so
       you can pick the current season's zone id and put it in config.json.
    4. Run again. Data.lua is regenerated; /reload in game to pick it up.

Uses only the Python standard library - no pip installs needed.
"""

import base64
import json
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path

TOKEN_URL = "https://www.warcraftlogs.com/oauth/token"
API_URL = "https://www.warcraftlogs.com/api/v2/client"

SCRIPT_DIR = Path(__file__).resolve().parent

# specID -> (WCL className, WCL specName, role)
SPECS = {
    62: ("Mage", "Arcane", "dps"),
    63: ("Mage", "Fire", "dps"),
    64: ("Mage", "Frost", "dps"),
    65: ("Paladin", "Holy", "healer"),
    66: ("Paladin", "Protection", "tank"),
    70: ("Paladin", "Retribution", "dps"),
    71: ("Warrior", "Arms", "dps"),
    72: ("Warrior", "Fury", "dps"),
    73: ("Warrior", "Protection", "tank"),
    102: ("Druid", "Balance", "dps"),
    103: ("Druid", "Feral", "dps"),
    104: ("Druid", "Guardian", "tank"),
    105: ("Druid", "Restoration", "healer"),
    250: ("DeathKnight", "Blood", "tank"),
    251: ("DeathKnight", "Frost", "dps"),
    252: ("DeathKnight", "Unholy", "dps"),
    253: ("Hunter", "BeastMastery", "dps"),
    254: ("Hunter", "Marksmanship", "dps"),
    255: ("Hunter", "Survival", "dps"),
    256: ("Priest", "Discipline", "healer"),
    257: ("Priest", "Holy", "healer"),
    258: ("Priest", "Shadow", "dps"),
    259: ("Rogue", "Assassination", "dps"),
    260: ("Rogue", "Outlaw", "dps"),
    261: ("Rogue", "Subtlety", "dps"),
    262: ("Shaman", "Elemental", "dps"),
    263: ("Shaman", "Enhancement", "dps"),
    264: ("Shaman", "Restoration", "healer"),
    265: ("Warlock", "Affliction", "dps"),
    266: ("Warlock", "Demonology", "dps"),
    267: ("Warlock", "Destruction", "dps"),
    268: ("Monk", "Brewmaster", "tank"),
    269: ("Monk", "Windwalker", "dps"),
    270: ("Monk", "Mistweaver", "healer"),
    577: ("DemonHunter", "Havoc", "dps"),
    581: ("DemonHunter", "Vengeance", "tank"),
    1467: ("Evoker", "Devastation", "dps"),
    1468: ("Evoker", "Preservation", "healer"),
    1473: ("Evoker", "Augmentation", "dps"),
}

# WCL encounter (dungeon) name -> in-game challengeMapID (C_ChallengeMode).
# Extend this dict (or the "dungeon_map_ids" key in config.json) when a new
# season adds dungeons. Wowpedia's "MapChallengeMode" table lists the ids.
CHALLENGE_MAP_IDS = {
    "Atal'Dazar": 244,
    "Waycrest Manor": 248,
    "The MOTHERLODE!!": 247,
    "Siege of Boralus": 353,
    "Operation: Mechagon - Workshop": 370,
    "Mists of Tirna Scithe": 375,
    "The Necrotic Wake": 376,
    "Halls of Atonement": 378,
    "Theater of Pain": 382,
    "Tazavesh: Streets of Wonder": 391,
    "Tazavesh: So'leah's Gambit": 392,
    "Grim Batol": 456,
    "Ruby Life Pools": 399,
    "The Nokhud Offensive": 400,
    "The Azure Vault": 401,
    "Algeth'ar Academy": 402,
    "Uldaman: Legacy of Tyr": 403,
    "Neltharus": 404,
    "Brackenhide Hollow": 405,
    "Halls of Infusion": 406,
    "Priory of the Sacred Flame": 499,
    "The Rookery": 500,
    "The Stonevault": 501,
    "City of Threads": 502,
    "Ara-Kara, City of Echoes": 503,
    "Darkflame Cleft": 504,
    "The Dawnbreaker": 505,
    "Cinderbrew Meadery": 506,
    "Operation: Floodgate": 525,
}


def load_config():
    path = SCRIPT_DIR / "config.json"
    if not path.exists():
        sys.exit("config.json not found. Copy config.example.json to config.json "
                 "and fill in your Warcraft Logs client_id/client_secret.")
    with open(path, encoding="utf-8") as f:
        return json.load(f)


def get_token(client_id, client_secret):
    creds = base64.b64encode(f"{client_id}:{client_secret}".encode()).decode()
    req = urllib.request.Request(
        TOKEN_URL,
        data=urllib.parse.urlencode({"grant_type": "client_credentials"}).encode(),
        headers={"Authorization": f"Basic {creds}"},
    )
    with urllib.request.urlopen(req) as resp:
        return json.load(resp)["access_token"]


def gql(token, query, variables=None, retries=3):
    body = json.dumps({"query": query, "variables": variables or {}}).encode()
    req = urllib.request.Request(
        API_URL,
        data=body,
        headers={"Authorization": f"Bearer {token}", "Content-Type": "application/json"},
    )
    for attempt in range(retries):
        try:
            with urllib.request.urlopen(req) as resp:
                payload = json.load(resp)
            if "errors" in payload:
                raise RuntimeError(payload["errors"])
            return payload["data"]
        except urllib.error.HTTPError as e:
            if e.code == 429 and attempt < retries - 1:
                print("  rate limited, sleeping 60s...")
                time.sleep(60)
            else:
                raise
    raise RuntimeError("out of retries")


def list_zones(token):
    data = gql(token, "{ worldData { zones { id name expansion { name } } } }")
    print("\nAvailable zones (pick the current Mythic+ season and set zone_id in config.json):\n")
    for zone in data["worldData"]["zones"]:
        name = zone["name"]
        if "mythic+" in name.lower() or "dungeon" in name.lower():
            print(f"  id={zone['id']:>4}  {zone['expansion']['name']}: {name}")


def fetch_encounters(token, zone_id):
    data = gql(token, """
        query($zoneId: Int!) {
          worldData { zone(id: $zoneId) {
            name
            encounters { id name }
            brackets { type min max bucket }
          } }
        }""", {"zoneId": zone_id})
    zone = data["worldData"]["zone"]
    if zone is None:
        sys.exit(f"Zone {zone_id} not found on Warcraft Logs.")
    print(f"Zone: {zone['name']}")
    if zone.get("brackets"):
        print(f"  brackets: {zone['brackets']}  "
              "(use these to map the 'brackets' config entries to key levels)")
    return zone


def fetch_spec_ranking(token, encounter_id, class_name, spec_name, bracket):
    query = """
        query($encounterId: Int!, $className: String!, $specName: String!, $bracket: Int) {
          worldData { encounter(id: $encounterId) {
            characterRankings(className: $className, specName: $specName,
                              bracket: $bracket, metric: dps)
          } }
        }"""
    variables = {
        "encounterId": encounter_id,
        "className": class_name,
        "specName": spec_name,
        "bracket": bracket if bracket else None,
    }
    data = gql(token, query, variables)
    blob = data["worldData"]["encounter"]["characterRankings"]
    rankings = (blob or {}).get("rankings") or []
    if not rankings:
        return None
    amounts = [r["amount"] for r in rankings if r.get("amount")]
    if not amounts:
        return None
    return {"top": round(max(amounts)), "avg100": round(sum(amounts) / len(amounts))}


def write_lua(output_path, zone_name, results):
    lines = [
        "-- ============================================================================",
        "-- CompetitiveDetails benchmark data",
        "-- GENERATED FILE - do not edit by hand. Regenerate with:",
        "--     python updater/update_benchmarks.py",
        f"-- Source: Warcraft Logs zone '{zone_name}'",
        "-- ============================================================================",
        "",
        "CompetitiveDetails_Benchmarks = {",
        f'    generatedAt = "{time.strftime("%Y-%m-%d")}",',
        f'    source = "Warcraft Logs - {zone_name}",',
        "    sample = false,",
        "",
        "    data = {",
    ]
    for map_id in sorted(results):
        dungeon = results[map_id]
        lines.append(f"        [{map_id}] = {{")
        lines.append(f'            name = "{dungeon["name"]}",')
        lines.append("            specs = {")
        for spec_id in sorted(dungeon["specs"]):
            brackets = dungeon["specs"][spec_id]
            class_name, spec_name, _ = SPECS[spec_id]
            parts = []
            for key_level in sorted(brackets):
                b = brackets[key_level]
                parts.append(f"[{key_level}] = {{ top = {b['top']}, avg100 = {b['avg100']} }}")
            lines.append(f"                [{spec_id}] = {{ {', '.join(parts)} }}, "
                         f"-- {spec_name} {class_name}")
        lines.append("            },")
        lines.append("        },")
    lines += ["    },", "}", ""]

    output_path.parent.mkdir(parents=True, exist_ok=True)
    output_path.write_text("\n".join(lines), encoding="utf-8")
    print(f"\nWrote {output_path}")


def main():
    config = load_config()
    token = get_token(config["client_id"], config["client_secret"])

    if not config.get("zone_id"):
        list_zones(token)
        return

    zone = fetch_encounters(token, config["zone_id"])

    name_to_map_id = dict(CHALLENGE_MAP_IDS)
    name_to_map_id.update(config.get("dungeon_map_ids", {}))

    spec_filter = config.get("specs", "dps")
    if spec_filter == "all":
        spec_ids = list(SPECS)
    elif spec_filter == "dps":
        spec_ids = [s for s, (_, _, role) in SPECS.items() if role == "dps"]
    else:
        spec_ids = [int(s) for s in spec_filter]

    # bracket 0 = overall (no bracket filter); stored under key level 0
    brackets = config.get("brackets", [0])

    results = {}
    for encounter in zone["encounters"]:
        map_id = name_to_map_id.get(encounter["name"])
        if map_id is None:
            print(f"SKIPPING '{encounter['name']}': no challengeMapID mapping. "
                  f"Add it to dungeon_map_ids in config.json.")
            continue

        print(f"\n{encounter['name']} (challengeMapID {map_id})")
        dungeon = results.setdefault(map_id, {"name": encounter["name"], "specs": {}})

        for spec_id in spec_ids:
            class_name, spec_name, _ = SPECS[spec_id]
            for bracket in brackets:
                try:
                    stats = fetch_spec_ranking(token, encounter["id"],
                                               class_name, spec_name, bracket)
                except Exception as e:
                    print(f"  {class_name}/{spec_name} bracket {bracket}: ERROR {e}")
                    continue
                if stats:
                    dungeon["specs"].setdefault(spec_id, {})[bracket] = stats
                    print(f"  {class_name:<12} {spec_name:<14} bracket {bracket}: "
                          f"top {stats['top']:,}  avg100 {stats['avg100']:,}")
                else:
                    print(f"  {class_name:<12} {spec_name:<14} bracket {bracket}: no rankings")
                time.sleep(0.3)  # be gentle with the API's rate limit

    output = (SCRIPT_DIR / config.get("output", "../CompetitiveDetails/Data.lua")).resolve()
    write_lua(output, zone["name"], results)
    print("Done. /reload (or restart WoW) to load the new data in game.")


if __name__ == "__main__":
    main()
