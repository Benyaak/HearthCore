#!/usr/bin/env python3
"""Generate the Load-on-Demand World of Warcraft: Forever BiS database for HearthCore.

Data sources (all public, MIT-compatible / official game DB2 metadata):
  1. wowsims/forever (MIT): assets/database/db.json & leftover_db.json
     - Verified World of Warcraft: Forever items (levels 1-60+), stats, weapon DPS/speed,
       item effects, zones, NPCs, factions, and acquisition sources.
  2. wago.tools (optional enrichment): latest wowf (1.60.x) build ID + QuestSort.db2
     - Resolves negative quest zone IDs (class quests, profession quests, seasonal).
  3. scripts/bis_overrides.json:
     - Curated proc bonuses for iconic non-stat procs, quest reqLevel overrides, and blacklist.

Outputs into HearthCore_BiS_Data/:
  - Meta.lua
  - Items_Armor.lua
  - Items_Accessories.lua
  - Items_Weapons.lua
"""

from __future__ import annotations

import argparse
import csv
from collections import Counter
import datetime as dt
import io
import json
import os
import re
import sys
import urllib.error
import urllib.request
from typing import Any

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CACHE_DIR = os.path.join(ROOT, ".cache", "bis_data")
OUT_DIR = os.path.join(ROOT, "HearthCore_BiS_Data")
OVERRIDES_PATH = os.path.join(ROOT, "scripts", "bis_overrides.json")

USER_AGENT = "HearthCore-BiS-Generator/1.0"
WOWSIMS_BASE = "https://raw.githubusercontent.com/wowsims/forever/master/assets/database"
WAGO_BUILDS_URL = "https://wago.tools/api/builds"

# Static fallback for Classic/Forever QuestSort IDs (negative zoneIds in QuestSource)
FALLBACK_QUEST_SORTS: dict[int, str] = {
    -1: "Epic",
    -21: "REUSE",
    -22: "Seasonal",
    -23: "REUSE",
    -24: "Herbalism",
    -25: "Battlegrounds",
    -41: "Day of the Dead",
    -61: "Warlock",
    -81: "Warrior",
    -82: "Shaman",
    -101: "Fishing",
    -121: "Blacksmithing",
    -141: "Paladin",
    -161: "Mage",
    -162: "Rogue",
    -181: "Alchemy",
    -182: "Leatherworking",
    -201: "Engineering",
    -221: "Treasure Map",
    -241: "Tournament",
    -261: "Hunter",
    -262: "Priest",
    -263: "Druid",
    -264: "Tailoring",
    -284: "Special",
    -304: "Cooking",
    -324: "First Aid",
    -344: "Legendary",
    -364: "Darkmoon Faire",
    -365: "Ahn'Qiraj War",
    -366: "Lunar Festival",
    -367: "Reputation",
    -368: "Invasion",
    -369: "Midsummer",
    -370: "Brewfest",
}

PROFESSIONS: dict[int, str] = {
    1: "Alchemy",
    2: "Blacksmithing",
    3: "Enchanting",
    4: "Engineering",
    5: "Herbalism",
    6: "Inscription",
    8: "Leatherworking",
    9: "Mining",
    10: "Skinning",
    11: "Tailoring",
}

REP_LEVELS: dict[int, str] = {
    4: "Neutral",
    5: "Friendly",
    6: "Honored",
    7: "Revered",
    8: "Exalted",
}

# PseudoStat enum (proto/common.proto) -> approximate Stat enum equivalents for scoring
# At level 60 in WoW Forever: ~10 Hit/Expertise rating = 1%, ~14 Crit rating = 1%, ~10 Haste rating = 1%, ~12 Dodge/Parry/Block = 1%
PSEUDO_TO_STAT: dict[int, tuple[int, float]] = {
    4: (25, 12.0),   # DodgePercent -> DodgeRating
    5: (26, 12.0),   # ParryPercent -> ParryRating
    12: (17, 10.0),  # MeleeHitPercent -> HitRating
    13: (17, 10.0),  # SpellHitPercent -> HitRating
    14: (18, 14.0),  # MeleeCritPercent -> CritRating
    15: (18, 14.0),  # SpellCritPercent -> CritRating
    16: (23, 5.0),   # BlockPercent -> BlockRating
    20: (19, 10.0),  # MeleeHastePercent -> HasteRating
    21: (19, 10.0),  # RangedHastePercent -> HasteRating
    22: (19, 10.0),  # SpellHastePercent -> HasteRating
    24: (17, 10.0),  # RangedHitPercent -> HitRating
    25: (18, 14.0),  # RangedCritPercent -> CritRating
    27: (21, 10.0),  # ExpertisePercent -> ExpertiseRating
}

# Patterns that indicate unobtainable / internal / test items if any sneak in
BAD_NAME_RE = re.compile(r"^\s*(\[?(TMP|DNT|PH|NYI|TEST)\]?|Monster\s*-|DEPRECATED)", re.IGNORECASE)

# Unambiguous Alliance vs Horde PvP rank / battleground title prefixes when DB omits factionRestriction
PVP_ALLIANCE_RE = re.compile(
    r"\b(Grand Marshal|Field Marshal|Marshal|Lieutenant Commander|Commander|"
    r"Knight-Captain|Knight-Lieutenant|Knight|Sergeant Major|Master Sergeant|"
    r"Corporal|Private|Stormpike|Highlander|Silverwing|Sentinel|Lorekeeper|"
    r"Caretaker|Insignia of the Alliance)\b",
    re.IGNORECASE,
)
PVP_HORDE_RE = re.compile(
    r"\b(High Warlord|Warlord|General|Champion|Centurion|Legionnaire|Blood Guard|"
    r"Stone Guard|First Sergeant|Senior Sergeant|Scout|Grunt|Frostwolf|"
    r"Defiler|Warsong|Outrider|Advisor|Insignia of the Horde)\b",
    re.IGNORECASE,
)

# Source type IDs used by HearthCore_BiS
SRC_DUNGEON = 1
SRC_RAID = 2
SRC_WORLD = 3
SRC_QUEST = 4
SRC_CRAFTED = 5
SRC_VENDOR = 6
SRC_REP = 7
SRC_PVP = 8


def fetch_cached(url: str, cache_name: str, refresh: bool = False, timeout: int = 30) -> bytes:
    os.makedirs(CACHE_DIR, exist_ok=True)
    cache_path = os.path.join(CACHE_DIR, cache_name)
    if not refresh and os.path.isfile(cache_path):
        with open(cache_path, "rb") as handle:
            return handle.read()

    req = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
    with urllib.request.urlopen(req, timeout=timeout) as resp:
        raw = resp.read()
    with open(cache_path, "wb") as handle:
        handle.write(raw)
    return raw


def fetch_wago_metadata(refresh: bool = False) -> tuple[str, dict[int, str], dict[int, str]]:
    """Return (wowf_build_version, quest_sorts, area_names) from wago.tools with safe fallback."""
    quest_sorts = dict(FALLBACK_QUEST_SORTS)
    area_names: dict[int, str] = {}
    wowf_build = "1.60.1"

    try:
        builds_raw = fetch_cached(WAGO_BUILDS_URL, "wago_builds.json", refresh=refresh, timeout=15)
        builds = json.loads(builds_raw.decode("utf-8"))
        wowf_entries = builds.get("wowf") or []
        if wowf_entries:
            version = wowf_entries[0].get("version", "")
            if not re.fullmatch(r"[0-9]+(?:\.[0-9]+){2,4}", version):
                raise ValueError("Invalid build version")
            wowf_build = version
    except Exception as exc:
        print(f"Warning: could not fetch wago.tools builds ({exc}); using fallback metadata.", file=sys.stderr)
        return wowf_build, quest_sorts, area_names

    try:
        qs_url = f"https://wago.tools/db2/QuestSort/csv?build={wowf_build}"
        qs_raw = fetch_cached(qs_url, f"QuestSort_{wowf_build}.csv", refresh=refresh, timeout=20)
        for row in csv.DictReader(io.StringIO(qs_raw.decode("utf-8", errors="replace"))):
            qid = int(row["ID"])
            name = (row.get("SortName_lang") or "").strip()
            if name:
                quest_sorts[-qid] = name
    except Exception as exc:
        print(f"Warning: could not fetch QuestSort.db2 ({exc}); using fallback map.", file=sys.stderr)

    try:
        area_url = f"https://wago.tools/db2/AreaTable/csv?build={wowf_build}"
        area_raw = fetch_cached(area_url, f"AreaTable_{wowf_build}.csv", refresh=refresh, timeout=25)
        for row in csv.DictReader(io.StringIO(area_raw.decode("utf-8", errors="replace"))):
            aid = int(row["ID"])
            name = (row.get("AreaName_lang") or "").strip()
            if name:
                area_names[aid] = name
    except Exception as exc:
        print(f"Warning: could not fetch AreaTable.db2 ({exc}); relying on wowsims zones.", file=sys.stderr)

    return wowf_build, quest_sorts, area_names


def lua_quote(text: str) -> str:
    escaped = (
        text.replace("\\", "\\\\")
        .replace('"', '\\"')
        .replace("\r", "")
        .replace("\n", "\\n")
    )
    return f'"{escaped}"'


def fmt_num(val: float) -> str:
    if abs(val - round(val)) < 1e-6:
        return str(int(round(val)))
    return f"{val:.2f}".rstrip("0").rstrip(".")


def compute_effect_stats(item: dict[str, Any]) -> dict[int, float]:
    """Convert timed on-use / proc itemEffects with explicit stat buffs into average stat equivalents."""
    bonus: dict[int, float] = {}
    for eff in item.get("itemEffects") or []:
        buff_name = eff.get("buffName") or ""
        if buff_name.startswith("Drink"):
            continue
        sc = (eff.get("scalingOptions") or {}).get("0") or {}
        eff_stats = sc.get("stats") or {}
        if not eff_stats:
            continue
        dur_ms = eff.get("effectDurationMs") or 0
        if dur_ms <= 0:
            continue

        uptime = 0.0
        on_use = eff.get("onUse")
        proc = eff.get("proc")
        if on_use:
            cd_ms = on_use.get("cooldownMs") or 0
            if cd_ms <= 0 or cd_ms > 300000:
                continue
            # Slight 1.15x factor for controlled on-use burst alignment
            uptime = min(0.85, (dur_ms / cd_ms) * 1.15)
        elif proc:
            ppm = proc.get("ppm") or 0
            chance = proc.get("procChance") or 0
            icd_ms = proc.get("icdMs") or 0
            if ppm > 0:
                uptime = min(0.85, (ppm * (dur_ms / 1000.0)) / 60.0)
            elif chance > 0:
                eff_ppm = min(20.0 * chance, 60000.0 / max(icd_ms, 3000.0))
                uptime = min(0.85, (eff_ppm * (dur_ms / 1000.0)) / 60.0)

        if uptime <= 0:
            continue

        for sk_str, sval in eff_stats.items():
            sk = int(sk_str)
            # Ignore resistance-only procs when averaging combat value unless explicitly significant
            if sk in (32, 33, 34, 35, 36):
                continue
            avg_val = round(float(sval) * uptime, 1)
            if abs(avg_val) >= 0.5:
                bonus[sk] = round(bonus.get(sk, 0.0) + avg_val, 1)
    return bonus


def extract_stats(item: dict[str, Any]) -> dict[int, float]:
    sc = (item.get("scalingOptions") or {}).get("0") or {}
    raw_stats = sc.get("stats") or item.get("stats") or {}
    stats: dict[int, float] = {}

    if isinstance(raw_stats, dict):
        for k, v in raw_stats.items():
            fv = float(v)
            if abs(fv) >= 0.01:
                stats[int(k)] = round(fv, 2)
    elif isinstance(raw_stats, list):
        for idx, v in enumerate(raw_stats):
            fv = float(v)
            if abs(fv) >= 0.01:
                stats[idx] = round(fv, 2)

    # Fold pseudoStats (percent hit/crit/dodge/parry/block/haste/expertise) into rating equivalents
    raw_pseudo = item.get("pseudoStats") or sc.get("pseudoStats")
    if isinstance(raw_pseudo, list):
        for idx, v in enumerate(raw_pseudo):
            fv = float(v)
            if abs(fv) >= 0.01 and idx in PSEUDO_TO_STAT:
                stat_id, mult = PSEUDO_TO_STAT[idx]
                stats[stat_id] = round(stats.get(stat_id, 0.0) + fv * mult, 1)
    elif isinstance(raw_pseudo, dict):
        for k, v in raw_pseudo.items():
            idx = int(k)
            fv = float(v)
            if abs(fv) >= 0.01 and idx in PSEUDO_TO_STAT:
                stat_id, mult = PSEUDO_TO_STAT[idx]
                stats[stat_id] = round(stats.get(stat_id, 0.0) + fv * mult, 1)

    # Fold uptime-weighted combat proc / on-use stat buffs
    eff_bonus = compute_effect_stats(item)
    for sk, sv in eff_bonus.items():
        stats[sk] = round(stats.get(sk, 0.0) + sv, 1)

    return stats


def normalize_sources(
    item: dict[str, Any],
    zone_lookup: dict[int, str],
    npc_lookup: dict[int, str],
    quest_sorts: dict[int, str],
    faction_lookup: dict[int, str],
) -> list[dict[str, Any]]:
    raw_sources = item.get("sources") or []
    normalized: list[dict[str, Any]] = []
    seen_keys: set[tuple[Any, ...]] = set()

    def add_src(entry: dict[str, Any]) -> None:
        key = tuple(sorted(entry.items()))
        if key not in seen_keys:
            seen_keys.add(key)
            normalized.append(entry)

    # Sort priority: Raid/Dungeon drops, Quests, Crafted, Rep, PvP, World drops, Vendors
    for src in raw_sources:
        if "drop" in src:
            d = src["drop"]
            diff = int(d.get("difficulty") or 0)
            stype = SRC_RAID if diff == 2 else (SRC_DUNGEON if diff == 1 else SRC_WORLD)
            entry: dict[str, Any] = {"t": stype}
            npc_id = int(d.get("npcId") or 0)
            zone_id = int(d.get("zoneId") or 0)
            other = (d.get("otherName") or "").strip()
            cat = (d.get("category") or "").strip()
            if npc_id and npc_id in npc_lookup:
                entry["n"] = npc_id
            elif other:
                entry["o"] = other
            elif cat:
                entry["o"] = cat
            if zone_id and zone_id in zone_lookup:
                entry["z"] = zone_id
            add_src(entry)

        elif "quest" in src:
            q = src["quest"]
            entry = {"t": SRC_QUEST}
            qname = (q.get("name") or "").strip()
            if qname:
                entry["q"] = qname
            zone_id = int(q.get("zoneId") or 0)
            if zone_id:
                if zone_id in zone_lookup or zone_id in quest_sorts:
                    entry["z"] = zone_id
            fac = int(q.get("faction") or 0)
            if fac in (1, 2):
                entry["f"] = fac
            add_src(entry)

        elif "crafted" in src:
            c = src["crafted"]
            prof = int(c.get("profession") or 0)
            entry = {"t": SRC_CRAFTED}
            if prof in PROFESSIONS:
                entry["p"] = prof
            add_src(entry)

        elif "rep" in src:
            r = src["rep"]
            entry = {"t": SRC_REP}
            rf = int(r.get("repFactionId") or 0)
            rl = int(r.get("repLevel") or 0)
            fac = int(r.get("factionId") or 0)
            if rf in faction_lookup:
                entry["rf"] = rf
            if rl in REP_LEVELS:
                entry["rl"] = rl
            if fac in (1, 2):
                entry["f"] = fac
            add_src(entry)

        elif "pvp" in src:
            entry = {"t": SRC_PVP}
            add_src(entry)

        elif "soldBy" in src:
            v = src["soldBy"]
            entry = {"t": SRC_VENDOR}
            npc_id = int(v.get("npcId") or 0)
            npc_name = (v.get("npcName") or "").strip()
            zone_id = int(v.get("zoneId") or 0)
            fac = int(v.get("faction") or 0)
            if npc_id and npc_id in npc_lookup:
                entry["n"] = npc_id
            elif npc_name:
                entry["v"] = npc_name
            if zone_id and zone_id in zone_lookup:
                entry["z"] = zone_id
            if fac in (1, 2):
                entry["f"] = fac
            add_src(entry)

    # Keep priority order and cap to at most 4 sources per item (keeping both factions if split)
    priority = {
        SRC_RAID: 1,
        SRC_DUNGEON: 2,
        SRC_QUEST: 3,
        SRC_CRAFTED: 4,
        SRC_REP: 5,
        SRC_PVP: 6,
        SRC_VENDOR: 7,
        SRC_WORLD: 8,
    }
    normalized.sort(key=lambda e: (priority.get(e["t"], 99), e.get("f", 0)))

    # Keep up to 2 Alliance, 2 Horde, or 3 total if neutral so both factions always see their quest/vendor
    kept: list[dict[str, Any]] = []
    counts = {0: 0, 1: 0, 2: 0}
    for e in normalized:
        fac = e.get("f", 0)
        limit = 2 if fac in (1, 2) else 3
        if counts[fac] < limit and len(kept) < 4:
            kept.append(e)
            counts[fac] += 1

    if not kept:
        kept.append({"t": SRC_WORLD, "o": "World Drop (BoE)"})

    return kept


def serialize_lua_table_compact(obj: dict[str, Any], shared=None) -> str:
    """Emit a compact single-line Lua table representation for an item record."""
    parts: list[str] = []
    # Fixed key ordering for deterministic diffs
    scalar_order = ("id", "n", "q", "il", "rl", "re", "p", "a", "w", "h", "r", "dps", "spd", "u", "f", "pr", "fx")
    for k in scalar_order:
        if k not in obj or obj[k] is None:
            continue
        v = obj[k]
        if isinstance(v, str):
            parts.append(f"{k} = {lua_quote(v)}")
        elif isinstance(v, float):
            parts.append(f"{k} = {fmt_num(v)}")
        else:
            parts.append(f"{k} = {v}")

    if obj.get("cl"):
        cl_str = ", ".join(str(c) for c in obj["cl"])
        parts.append(f"cl = {{ {cl_str} }}")

    if obj.get("st"):
        st_parts = [f"[{sk}] = {fmt_num(sv)}" for sk, sv in sorted(obj["st"].items())]
        parts.append("st = { " + ", ".join(st_parts) + " }")

    if obj.get("pb"):
        pb_parts = [f"{pk} = {fmt_num(pv)}" for pk, pv in sorted(obj["pb"].items())]
        parts.append("pb = { " + ", ".join(pb_parts) + " }")

    if obj.get("s"):
        src_strs: list[str] = []
        for s in obj["s"]:
            sp: list[str] = []
            for sk in ("t", "n", "z", "q", "p", "v", "o", "rf", "rl", "f"):
                if sk in s and s[sk] is not None:
                    sv = s[sk]
                    if isinstance(sv, str):
                        sp.append(f"{sk} = {lua_quote(sv)}")
                    else:
                        sp.append(f"{sk} = {sv}")
            src_strs.append("{ " + ", ".join(sp) + " }")
        parts.append("s = { " + ", ".join(src_strs) + " }")

    if shared is not None:
        for i, part in enumerate(parts):
            if part.startswith(("s = {", "st = {", "cl = {")):
                key, value = part.split(" = ", 1)
                if isinstance(shared, Counter):
                    shared[value] += 1
                elif value in shared:
                    parts[i] = f"{key} = pool[{shared[value]}]"
    return "{ " + ", ".join(parts) + " }"


def write_lua_file(path: str, lines: list[str]) -> None:
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8", newline="\n") as handle:
        handle.write("\n".join(lines).rstrip() + "\n")


def main() -> int:
    parser = argparse.ArgumentParser(description="Generate HearthCore_BiS_Data from WoW: Forever sources.")
    parser.add_argument("--refresh", action="store_true", help="Ignore local cache and re-download upstream data.")
    args = parser.parse_args()

    print("Fetching wowsims/forever item databases...")
    db = json.loads(fetch_cached(f"{WOWSIMS_BASE}/db.json", "wowsims_db.json", refresh=args.refresh).decode("utf-8"))
    ldb = json.loads(
        fetch_cached(f"{WOWSIMS_BASE}/leftover_db.json", "wowsims_leftover_db.json", refresh=args.refresh).decode(
            "utf-8"
        )
    )

    print("Fetching wago.tools wowf build & QuestSort/AreaTable metadata...")
    wowf_build, quest_sorts, area_names = fetch_wago_metadata(refresh=args.refresh)

    overrides: dict[str, Any] = {}
    if os.path.isfile(OVERRIDES_PATH):
        with open(OVERRIDES_PATH, "r", encoding="utf-8") as handle:
            overrides = json.load(handle)

    blacklist = set(int(x) for x in (overrides.get("blacklistItemIds") or []))
    req_overrides = {int(k): int(v) for k, v in (overrides.get("reqLevelOverrides") or {}).items()}
    proc_bonuses = {int(k): v for k, v in (overrides.get("procBonusScores") or {}).items()}

    # Build lookup tables from db + leftover_db + wago AreaTable/QuestSort
    zone_lookup: dict[int, str] = {}
    for z in db.get("zones") or []:
        zid = int(z["id"])
        zname = (z.get("name") or "").strip()
        if zname:
            zone_lookup[zid] = zname
    for aid, aname in area_names.items():
        zone_lookup.setdefault(aid, aname)
    for qsid, qsname in quest_sorts.items():
        zone_lookup.setdefault(qsid, qsname)

    npc_lookup: dict[int, str] = {}
    for n in db.get("npcs") or []:
        nid = int(n["id"])
        nname = (n.get("name") or "").strip()
        if nname:
            npc_lookup[nid] = nname

    faction_lookup: dict[int, str] = {}
    for src_db in (db, ldb):
        for f in src_db.get("factions") or []:
            fid = int(f["id"])
            fname = (f.get("name") or "").strip()
            if fname:
                faction_lookup[fid] = fname

    # Merge items (db.json takes precedence over leftover_db.json)
    merged_raw: dict[int, dict[str, Any]] = {}
    for raw in ldb.get("items") or []:
        merged_raw[int(raw["id"])] = raw
    for raw in db.get("items") or []:
        merged_raw[int(raw["id"])] = raw

    # Identify endgame Epic/Legendary (name, slot) pairs so scaled-down reqLvl<=1 test clones are excluded
    endgame_epics: set[tuple[str, int]] = set()
    for raw in merged_raw.values():
        sc0 = (raw.get("scalingOptions") or {}).get("0") or {}
        if int(raw.get("quality") or 0) >= 4 and (
            int(raw.get("reqLvl") or 0) >= 50 or int(sc0.get("ilvl") or 0) >= 60
        ):
            rname = (raw.get("name") or "").strip()
            rslot = int(raw.get("type") or 0)
            if rname and rslot:
                endgame_epics.add((rname, rslot))

    by_slot: dict[int, list[dict[str, Any]]] = {slot: [] for slot in range(1, 15)}
    used_zones: set[int] = set()
    used_npcs: set[int] = set()
    used_factions: set[int] = set()

    skipped_no_slot = 0
    skipped_empty_rand = 0
    skipped_quality = 0
    kept_total = 0

    for iid in sorted(merged_raw.keys()):
        if iid in blacklist:
            continue
        raw = merged_raw[iid]
        slot = int(raw.get("type") or 0)
        if slot not in by_slot:
            skipped_no_slot += 1
            continue

        name = (raw.get("name") or "").strip()
        if not name or BAD_NAME_RE.match(name):
            continue

        quality = int(raw.get("quality") or 0)
        sc = (raw.get("scalingOptions") or {}).get("0") or {}
        ilvl = int(sc.get("ilvl") or raw.get("ilvl") or 0)
        req_lvl = int(raw.get("reqLvl") or 0)
        req_estimated = False

        # Skip scaled-down reqLvl<=1 clones of level-60 Epic/Legendary items (internal PTR/scaling duplicates)
        if quality >= 4 and req_lvl <= 1 and ilvl <= 50 and (name, slot) in endgame_epics:
            skipped_quality += 1
            continue

        if iid in req_overrides:
            req_lvl = req_overrides[iid]
        elif req_lvl == 0 or (req_lvl == 1 and ilvl >= 12):
            if ilvl <= 5:
                req_lvl = 1
            else:
                req_lvl = max(1, min(60, ilvl - 5))
            req_estimated = True

        # Filter out white/grey vendor items above early starter levels unless they have meaningful stats
        if quality < 1:
            skipped_quality += 1
            continue

        stats = extract_stats(raw)
        dps = float(sc.get("unroundedDps") or 0.0)
        if dps <= 0.0:
            dmin = float(sc.get("weaponDamageMin") or raw.get("weaponDamageMin") or 0.0)
            dmax = float(sc.get("weaponDamageMax") or raw.get("weaponDamageMax") or 0.0)
            wspd = float(raw.get("weaponSpeed") or 0.0)
            if dmax > 0 and wspd > 0:
                dps = ((dmin + dmax) / 2.0) / wspd
        spd = float(raw.get("weaponSpeed") or 0.0)

        proc_override = proc_bonuses.get(iid)
        has_combat_stats = any(k not in (27, 32, 33, 34, 35, 36) for k in stats.keys())
        has_armor = (stats.get(27) or 0) > 0 or (stats.get(28) or 0) > 0
        has_weapon_dps = dps > 0.0

        # Skip pure blank random-enchant templates (e.g., "of the Bear" templates with 0 fixed stats and 0 DPS)
        if raw.get("randomSuffixOptions") and not has_combat_stats and not has_weapon_dps and not proc_override:
            skipped_empty_rand += 1
            continue

        # Skip quality-1 white items above level 15 unless they have actual combat stats or weapon DPS
        if quality == 1 and req_lvl > 15 and not has_combat_stats:
            skipped_quality += 1
            continue

        # Skip items with zero stats, zero armor, zero DPS, and no proc bonus (cosmetics/RP items)
        if not has_combat_stats and not has_armor and not has_weapon_dps and not proc_override:
            skipped_empty_rand += 1
            continue

        sources = normalize_sources(raw, zone_lookup, npc_lookup, quest_sorts, faction_lookup)
        for s in sources:
            if "z" in s:
                used_zones.add(s["z"])
            if "n" in s:
                used_npcs.add(s["n"])
            if "rf" in s:
                used_factions.add(s["rf"])

        record: dict[str, Any] = {
            "id": iid,
            "n": name,
            "q": quality,
            "il": ilvl,
            "rl": req_lvl,
            "p": int(raw.get("phase") or 1),
        }
        if req_estimated:
            record["re"] = 1

        armor_type = int(raw.get("armorType") or 0)
        weapon_type = int(raw.get("weaponType") or 0)
        hand_type = int(raw.get("handType") or 0)
        ranged_type = int(raw.get("rangedWeaponType") or 0)
        if armor_type:
            record["a"] = armor_type
        if weapon_type:
            record["w"] = weapon_type
        if hand_type:
            record["h"] = hand_type
        if ranged_type:
            record["r"] = ranged_type
        if dps > 0:
            record["dps"] = round(dps, 1)
        if spd > 0:
            record["spd"] = round(spd, 2)
        if raw.get("unique"):
            record["u"] = 1

        fac_rest = int(raw.get("factionRestriction") or 0)
        if fac_rest == 0 and any(s["t"] == SRC_PVP for s in sources):
            is_ally = bool(PVP_ALLIANCE_RE.search(name))
            is_horde = bool(PVP_HORDE_RE.search(name))
            if is_ally and not is_horde:
                fac_rest = 1
            elif is_horde and not is_ally:
                fac_rest = 2
        if fac_rest in (1, 2):
            record["f"] = fac_rest

        class_allow = [int(c) for c in (raw.get("classAllowlist") or []) if int(c) > 0]
        if class_allow:
            record["cl"] = sorted(set(class_allow))

        req_prof = int(raw.get("requiredProfession") or 0)
        if req_prof in PROFESSIONS:
            record["pr"] = req_prof

        if stats:
            record["st"] = stats

        if proc_override:
            pb: dict[str, float] = {}
            for role_key in ("melee", "tank", "caster", "healer"):
                if role_key in proc_override:
                    pb[role_key] = float(proc_override[role_key])
            if pb:
                record["pb"] = pb
            if proc_override.get("note"):
                record["fx"] = str(proc_override["note"])

        record["s"] = sources
        by_slot[slot].append(record)
        kept_total += 1

    now_iso = dt.datetime.now(dt.timezone.utc).strftime("%Y-%m-%d %H:%M UTC")
    header = [
        "-- Auto-generated by scripts/generate_bis_data.py -- DO NOT EDIT BY HAND",
        f"-- Generated: {now_iso} | WoW Forever Build: {wowf_build} | Source: wowsims/forever (MIT)",
        "",
    ]

    # 1. Write Meta.lua
    meta_lines = list(header)
    meta_lines.extend(
        [
            "HearthCoreBiSData = HearthCoreBiSData or {}",
            "HearthCoreBiSData.meta = {",
            f"    generatedAt = {lua_quote(now_iso)},",
            f"    wowfBuild = {lua_quote(wowf_build)},",
            f"    itemCount = {kept_total},",
            "}",
            "",
            "HearthCoreBiSData.bySlot = HearthCoreBiSData.bySlot or {}",
            "",
            "HearthCoreBiSData.professions = {",
        ]
    )
    for pid, pname in sorted(PROFESSIONS.items()):
        meta_lines.append(f"    [{pid}] = {lua_quote(pname)},")
    meta_lines.append("}")
    meta_lines.append("")
    meta_lines.append("HearthCoreBiSData.repLevels = {")
    for rid, rname in sorted(REP_LEVELS.items()):
        meta_lines.append(f"    [{rid}] = {lua_quote(rname)},")
    meta_lines.append("}")
    meta_lines.append("")
    meta_lines.append("HearthCoreBiSData.factions = {")
    for fid in sorted(used_factions):
        if fid in faction_lookup:
            meta_lines.append(f"    [{fid}] = {lua_quote(faction_lookup[fid])},")
    meta_lines.append("}")
    meta_lines.append("")
    meta_lines.append("HearthCoreBiSData.zones = {")
    for zid in sorted(used_zones):
        if zid in zone_lookup:
            meta_lines.append(f"    [{zid}] = {lua_quote(zone_lookup[zid])},")
    meta_lines.append("}")
    meta_lines.append("")
    meta_lines.append("HearthCoreBiSData.npcs = {")
    for nid in sorted(used_npcs):
        if nid in npc_lookup:
            meta_lines.append(f"    [{nid}] = {lua_quote(npc_lookup[nid])},")
    meta_lines.append("}")

    # Immutable nested tables can be shared across items and shards.
    counts = Counter()
    for records in by_slot.values():
        for record in records:
            serialize_lua_table_compact(record, counts)
    shared = {value: i for i, value in enumerate((v for v in counts if counts[v] > 1), 1)}
    meta_lines.append("HearthCoreBiSData.pool = {")
    meta_lines.extend("    " + value + "," for value in shared)
    meta_lines.append("}")
    write_lua_file(os.path.join(OUT_DIR, "Meta.lua"), meta_lines)

    # 2. Write item shards split by slot group
    shards = [
        ("Items_Armor.lua", [1, 2, 3, 4, 5, 6, 7, 8, 9, 10]),
        ("Items_Accessories.lua", [11, 12]),
        ("Items_Weapons.lua", [13, 14]),
    ]
    for filename, slot_ids in shards:
        lines = list(header)
        lines.append("local bySlot = HearthCoreBiSData.bySlot")
        lines.append("local pool = HearthCoreBiSData.pool")
        lines.append("")
        for sid in slot_ids:
            lines.append(f"bySlot[{sid}] = {{")
            for rec in by_slot[sid]:
                lines.append(f"    {serialize_lua_table_compact(rec, shared)},")
            lines.append("}")
            lines.append("")
        if filename == shards[-1][0]:
            lines.append("HearthCoreBiSData.pool = nil")
        write_lua_file(os.path.join(OUT_DIR, filename), lines)

    print(
        f"Generated {kept_total} WoW: Forever items across 14 slots into {OUT_DIR} "
        f"(skipped: no_slot={skipped_no_slot}, empty_rand={skipped_empty_rand}, low_quality={skipped_quality})."
    )
    print(f"Lookup tables: {len(used_zones)} zones, {len(used_npcs)} NPCs, {len(used_factions)} factions.")
    for sid in range(1, 15):
        print(f"  Slot {sid:2d}: {len(by_slot[sid]):4d} items")
    return 0


if __name__ == "__main__":
    sys.exit(main())
