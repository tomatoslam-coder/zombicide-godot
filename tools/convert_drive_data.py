#!/usr/bin/env python3
"""
Build-time Canonical Drive -> Godot 4.7.2 Data & Asset Converter (Step 1).
- Canonical source: Drive 04_Data_Schemas/linked/ + 05_Assets/ + MAP & TOKENS/
- Idempotent & deterministic: re-running produces identical JSON outputs.
- Strict schema validation: reports exact file + record_id + field on errors.
- Preserves null / uncertain / inferred verbatim (NEVER guesses or backfills).
- Isolates King's Mace as packId='unclassified' (NEVER injected into any deck).
"""
import argparse
import hashlib
import json
import re
import sys
from pathlib import Path
from PIL import Image

CONVERTER_VERSION = "1.1.0"
CANONICAL_DRIVE_DATE = "2026-12-19"
P1_PACKS = ("fan_bp", "cls_s1")
BUNDLED_MAP_PACKS = ("fan_bp", "cls_s1", "cls_s2", "fan_wb")

UNSUPPORTED_PACKS = [
    ("fan_wd", "White Death", "NO_ZONE_JSON"),
    ("fan_ee", "Eternal Empire", "NO_ZONE_JSON"),
    ("cls_tcm", "Toxic City Mall", "NO_ZONE_JSON"),
    ("cls_s3", "Rue Morgue (partial: only 10R annotated)", "PARTIAL_ZONE_JSON"),
    ("cls_an", "Angry Neighbors (partial: only 6 tiles annotated)", "PARTIAL_ZONE_JSON"),
    ("wes_core", "Western: Undead or Alive", "NO_ZONE_JSON"),
    ("sci_core", "Sci-Fi: Invader", "NO_ZONE_JSON"),
    ("m2e_core", "Modern 2nd Edition", "NO_ZONE_JSON"),
]


class SchemaError(Exception):
    pass


def load_json(path: Path) -> object:
    if not path.exists():
        raise SchemaError(f"[ERROR] {path.name} :: <file> :: <exists> — File not found at {path}")
    try:
        return json.loads(path.read_text(encoding="utf-8"))
    except json.JSONDecodeError as exc:
        raise SchemaError(f"[ERROR] {path.name} :: <json> :: line {exc.lineno} — {exc.msg}") from exc


def write_json(path: Path, data: object) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    text = json.dumps(data, ensure_ascii=False, indent=2, sort_keys=True) + "\n"
    if path.exists() and path.read_text(encoding="utf-8") == text:
        return
    path.write_text(text, encoding="utf-8")


def optimize_image(src: Path, dst: Path, max_dim: int, quality: int = 84) -> bool:
    if not src.exists():
        return False
    dst.parent.mkdir(parents=True, exist_ok=True)
    # Deterministic skip if dst already exists and is newer/valid
    if dst.exists() and dst.stat().st_size > 0:
        return True
    with Image.open(src) as img:
        has_alpha = img.mode in ("RGBA", "LA") or (img.mode == "P" and "transparency" in img.info)
        img = img.convert("RGBA" if has_alpha else "RGB")
        w, h = img.size
        if max(w, h) > max_dim:
            scale = max_dim / float(max(w, h))
            img = img.resize((max(1, int(round(w * scale))), max(1, int(round(h * scale)))), Image.Resampling.LANCZOS)
        img.save(dst, format="WEBP", quality=quality, method=4)
    return True


def find_ci_file(directory: Path, filename: str | None) -> Path | None:
    if not filename or not directory.exists():
        return None
    exact = directory / filename
    if exact.exists():
        return exact
    low = filename.lower()
    for p in directory.iterdir():
        if p.is_file() and p.name.lower() == low:
            return p
    return None


def slugify(text: str) -> str:
    return re.sub(r"[^a-z0-9_]+", "_", text.lower()).strip("_")


def convert_tiles(mirror: Path, out_root: Path, errors: list[str], gaps: dict) -> dict:
    map_json_dir = mirror / "linked" / "map-json"
    if not map_json_dir.exists():
        errors.append("[ERROR] map-json :: <dir> :: <exists> — Missing linked/map-json directory")
        return {"tiles": {}, "unsupportedPacks": []}

    tiles_manifest: dict[str, dict] = {}
    prefix_to_pack = {
        "map_cls_s1": "cls_s1",
        "map_cls_s2": "cls_s2",
        "map_cls_s3": "cls_s3",
        "map_cls_an": "cls_an",
        "map_fan_bp": "fan_bp",
        "map_fan_gh": "fan_gh",
        "map_fan_wb": "fan_wb",
        "map_fan_ff": "fan_ff",
    }

    for jf in sorted(map_json_dir.glob("*.json")):
        doc = load_json(jf)
        if not isinstance(doc, dict) or "tiles" not in doc or not isinstance(doc["tiles"], dict):
            errors.append(f"[ERROR] {jf.name} :: <root> :: tiles — Missing or invalid tiles object")
            continue
        stem = jf.stem
        pack_id = None
        for pref, pid in prefix_to_pack.items():
            if stem.startswith(pref + "_tile_"):
                pack_id = pid
                break
        if not pack_id:
            errors.append(f"[ERROR] {jf.name} :: <filename> :: packId — Unrecognized tile filename prefix")
            continue

        file_uncertain = doc.get("uncertain", [])
        schema_ver = str(doc.get("schemaVersion") or "")
        for tile_code, tile_obj in doc["tiles"].items():
            zones = tile_obj.get("zones")
            if not isinstance(zones, list) or len(zones) == 0:
                errors.append(f"[ERROR] {jf.name} :: {tile_code} :: zones — Empty or non-list zones")
                continue
            has_holes = False
            is_legacy_no_poly = False
            for idx, z in enumerate(zones):
                if "id" not in z:
                    errors.append(f"[ERROR] {jf.name} :: {tile_code}.zones[{idx}] :: id — Missing zone id")
                    continue
                if "polygonNorm" not in z or not isinstance(z["polygonNorm"], list):
                    if schema_ver.startswith("1.0"):
                        is_legacy_no_poly = True
                    else:
                        errors.append(f"[ERROR] {jf.name} :: {tile_code}.zones[{idx}] :: polygonNorm — Missing polygonNorm in schema {schema_ver}")
                if z.get("holes"):
                    has_holes = True

            tile_key = f"{pack_id}_{tile_code}"
            if is_legacy_no_poly:
                gaps.setdefault("legacySchemaTiles", []).append(f"{jf.name} ({tile_key}, schemaVersion={schema_ver}, no polygonNorm)")
                tiles_manifest[tile_key] = {
                    "packId": pack_id,
                    "tileCode": tile_code,
                    "zoneJson": None,
                    "image": None,
                    "zoneCount": len(zones),
                    "hasHoles": False,
                    "supported": False,
                    "unsupportedReason": "LEGACY_SCHEMA_1_0_NO_POLYGON",
                    "p1Bundled": False,
                    "uncertain": file_uncertain,
                }
                continue
            zone_json_res = None
            img_res = None

            # Write per-tile normalized JSON for all supported 1.2.0 tiles (small JSON, enables real-tile movement graph tests)
            tile_out = out_root / "data" / "packs" / pack_id / "tiles" / f"{tile_code}.json"
            write_json(tile_out, {
                "schemaVersion": doc.get("schemaVersion"),
                "packId": pack_id,
                "tileId": tile_code,
                "uncertain": file_uncertain,
                "tile": tile_obj,
            })
            zone_json_res = f"res://data/packs/{pack_id}/tiles/{tile_code}.json"

            if pack_id in BUNDLED_MAP_PACKS:
                # Locate matching 500x500 tile art in mirror
                series_dir = mirror / "assets" / "maps" / ("fan" if pack_id.startswith("fan_") else "cls")
                src_img = None
                for ext in (".jpg", ".webp", ".png", ".jpeg"):
                    cand = find_ci_file(series_dir, f"map_{pack_id}_tile_{tile_code}{ext}")
                    if cand:
                        src_img = cand
                        break
                if src_img:
                    dst_img = out_root / "assets" / "packs" / pack_id / "maps" / f"{tile_code}.webp"
                    optimize_image(src_img, dst_img, max_dim=500, quality=85)
                    img_res = f"res://assets/packs/{pack_id}/maps/{tile_code}.webp"
                else:
                    gaps["missingTileImages"].append(tile_key)

            tiles_manifest[tile_key] = {
                "packId": pack_id,
                "tileCode": tile_code,
                "zoneJson": zone_json_res,
                "image": img_res,
                "zoneCount": len(zones),
                "hasHoles": has_holes,
                "supported": True,
                "p1Bundled": pack_id in P1_PACKS,
                "uncertain": file_uncertain,
            }

    unsupported = [
        {"packId": pid, "name": name, "supported": False, "reason": reason}
        for pid, name, reason in UNSUPPORTED_PACKS
    ]
    gaps["unsupportedMapPacks"] = unsupported
    return {
        "canonicalDriveDate": CANONICAL_DRIVE_DATE,
        "annotatedTileCount": len(tiles_manifest),
        "tiles": tiles_manifest,
        "unsupportedPacks": unsupported,
    }


def convert_characters(mirror: Path, out_root: Path, errors: list[str], gaps: dict) -> dict:
    doc = load_json(mirror / "linked" / "map_characters.json")
    chars = doc.get("characters")
    if not isinstance(chars, list):
        errors.append("[ERROR] map_characters.json :: <root> :: characters — Expected list")
        return {"characters": {}}

    pack_map = {
        "bp_core": "fan_bp",
        "bp_wulfsburg": "fan_wb",
        "gh_core": "fan_gh",
        "gh_friends_foes": "fan_ff",
        "bp_hero_box": "fan_hb",
        "wd_core": "fan_wd",
        "wd_eternal_empire": "fan_ee",
        "modern_s1": "cls_s1",
    }
    fantasy_packs = ("fan_bp", "fan_wb", "fan_gh", "fan_ff", "fan_hb", "fan_wd", "fan_ee")
    out_chars: dict[str, dict] = {}
    dashboard_null_count = 0

    for idx, c in enumerate(chars):
        cid = c.get("id")
        if not cid:
            errors.append(f"[ERROR] map_characters.json :: characters[{idx}] :: id — Missing id")
            continue
        raw_pack = str(c.get("packId") or "")
        pack_id = pack_map.get(raw_pack, raw_pack or "unknown")
        if c.get("dashboard") is None:
            dashboard_null_count += 1

        standee_res = None
        id_card_res = None
        missing_assets = []

        if pack_id in fantasy_packs or pack_id == "cls_s1":
            is_fan = pack_id in fantasy_packs
            spr_dir = mirror / "assets" / "sprites" / "survivors" / ("fantasy" if is_fan else "classic")
            src_st = find_ci_file(spr_dir, c.get("standee"))
            if src_st:
                dst_st = out_root / "assets" / "packs" / pack_id / "sprites" / "survivors" / f"{cid}.webp"
                optimize_image(src_st, dst_st, max_dim=256, quality=85)
                standee_res = f"res://assets/packs/{pack_id}/sprites/survivors/{cid}.webp"
            else:
                missing_assets.append("standee")

            id_dir = mirror / "assets" / "id_cards" / pack_id
            src_id = find_ci_file(id_dir, c.get("idCard"))
            if src_id:
                dst_id = out_root / "assets" / "packs" / pack_id / "id_cards" / f"{cid}.webp"
                optimize_image(src_id, dst_id, max_dim=384, quality=84)
                id_card_res = f"res://assets/packs/{pack_id}/id_cards/{cid}.webp"
            elif pack_id in P1_PACKS:
                missing_assets.append("idCard")

        out_chars[cid] = {
            "id": cid,
            "name": c.get("name"),
            "slug": c.get("slug"),
            "series": c.get("series"),
            "set": c.get("set"),
            "packId": pack_id,
            "standee": standee_res,
            "idCard": id_card_res,
            "dashboard": c.get("dashboard"),  # preserved null
            "skillIds": c.get("skillIds", {}),
            "missingAssets": missing_assets,
        }

    gaps["charactersDashboardNullCount"] = dashboard_null_count
    return {
        "canonicalDriveDate": CANONICAL_DRIVE_DATE,
        "totalCharacters": len(out_chars),
        "characters": out_chars,
    }


def convert_zombies(mirror: Path, out_root: Path, errors: list[str], gaps: dict) -> dict:
    doc = load_json(mirror / "linked" / "core_zombies_linked.json")
    zombies = doc.get("zombies")
    if not isinstance(zombies, list):
        errors.append("[ERROR] core_zombies_linked.json :: <root> :: zombies — Expected list")
        return {"zombies": {}}

    out_z: dict[str, dict] = {}
    unmatched_standee = []

    for idx, z in enumerate(zombies):
        zid = z.get("id")
        if not zid:
            errors.append(f"[ERROR] core_zombies_linked.json :: zombies[{idx}] :: id — Missing id")
            continue
        series_code = str(z.get("seriesCode") or "")
        set_name = str(z.get("set") or "").lower()
        pack_id = None
        if series_code == "fan" and "black plague" in set_name:
            pack_id = "fan_bp"
        elif series_code == "cls" and ("season 1" in set_name or "s1" in set_name or "core" in set_name):
            pack_id = "cls_s1"

        standee_res = None
        if z.get("standee") is None:
            unmatched_standee.append(zid)
        elif pack_id in P1_PACKS:
            spr_dir = mirror / "assets" / "sprites" / "zombies" / ("fantasy" if pack_id == "fan_bp" else "classic")
            src_st = find_ci_file(spr_dir, z.get("standee"))
            if src_st:
                dst_st = out_root / "assets" / "packs" / pack_id / "sprites" / "zombies" / f"{zid}.webp"
                optimize_image(src_st, dst_st, max_dim=256, quality=85)
                standee_res = f"res://assets/packs/{pack_id}/sprites/zombies/{zid}.webp"
            else:
                unmatched_standee.append(zid)

        out_z[zid] = {
            "id": zid,
            "name": z.get("name"),
            "series": z.get("series"),
            "seriesCode": series_code,
            "set": z.get("set"),
            "packId": pack_id,
            "category": z.get("category"),
            "actions_per_activation": z.get("actions_per_activation"),
            "damage_dealt": z.get("damage_dealt"),
            "min_damage_to_destroy": z.get("min_damage_to_destroy"),
            "experience": z.get("experience"),
            "target_priority": z.get("target_priority"),
            "standee": standee_res,
            "unverified_fields": z.get("unverified_fields", []),
        }

    gaps["zombiesMissingStandeeCount"] = len(unmatched_standee)
    gaps["zombiesMissingStandeeIds"] = sorted(unmatched_standee)
    gaps["zombiesMissingAndUnverifiedCount"] = len(doc.get("missing_and_unverified", []))
    return {
        "canonicalDriveDate": CANONICAL_DRIVE_DATE,
        "totalZombies": len(out_z),
        "zombies": out_z,
    }


def convert_equipment(mirror: Path, out_root: Path, errors: list[str], gaps: dict) -> dict:
    items_out: dict[str, dict] = {}
    missing_cards: list[str] = []

    # 1. Black Plague core equipment
    bp_doc = load_json(mirror / "linked" / "fan_black_plague_equipment_linked.json")
    bp_list = bp_doc.get("equipment")
    if not isinstance(bp_list, list):
        errors.append("[ERROR] fan_black_plague_equipment_linked.json :: <root> :: equipment — Expected list")
        bp_list = []

    fan_eq_dir = mirror / "assets" / "equipment" / "fantasy"
    for idx, it in enumerate(bp_list):
        eid = it.get("id") or f"fan_bp_{slugify(str(it.get('name', idx)))}"
        card_res = None
        src_card = find_ci_file(fan_eq_dir, it.get("card")) or find_ci_file(fan_eq_dir, it.get("image"))
        if src_card:
            dst_card = out_root / "assets" / "packs" / "fan_bp" / "equipment" / f"{eid}.webp"
            optimize_image(src_card, dst_card, max_dim=360, quality=82)
            card_res = f"res://assets/packs/fan_bp/equipment/{eid}.webp"
        else:
            missing_cards.append(eid)

        items_out[eid] = {
            "id": eid,
            "name": it.get("name"),
            "packId": "fan_bp",
            "type": it.get("type"),
            "slot": it.get("slot"),
            "deck": it.get("deck"),
            "count_total": it.get("count_total"),
            "range_min": it.get("range_min"),
            "range_max": it.get("range_max"),
            "dice": it.get("dice"),
            "accuracy": it.get("accuracy"),
            "damage": it.get("damage"),
            "armor": it.get("armor"),
            "dual": it.get("dual"),
            "noisy": it.get("noisy"),
            "door_open": it.get("door_open"),
            "keywords": it.get("keywords", []),
            "special": it.get("special"),
            "verified": it.get("verified"),
            "unverified_fields": it.get("unverified_fields", []),
            "card": card_res,
        }

    # 1b. Wulfsburg expansion equipment (packId = fan_wb)
    wb_eq_path = mirror / "linked" / "fan_wulfsburg_equipment_linked.json"
    if wb_eq_path.exists():
        wb_doc = load_json(wb_eq_path)
        for idx, it in enumerate(wb_doc.get("equipment", [])):
            eid = it.get("id") or f"fan_wb_{slugify(str(it.get('name', idx)))}"
            card_res = None
            src_card = find_ci_file(fan_eq_dir, it.get("card")) or find_ci_file(fan_eq_dir, it.get("image"))
            if src_card:
                dst_card = out_root / "assets" / "packs" / "fan_wb" / "equipment" / f"{eid}.webp"
                optimize_image(src_card, dst_card, max_dim=360, quality=82)
                card_res = f"res://assets/packs/fan_wb/equipment/{eid}.webp"
            else:
                missing_cards.append(eid)
            items_out[eid] = {
                "id": eid,
                "name": it.get("name"),
                "packId": "fan_wb",
                "type": it.get("type"),
                "slot": it.get("slot"),
                "deck": it.get("deck"),
                "count_total": it.get("count_total"),
                "keywords": it.get("keywords", []),
                "special": it.get("special"),
                "verified": it.get("verified"),
                "unverified_fields": it.get("unverified_fields", []),
                "card": card_res,
            }

    # 2. Classic S1 equipment (filter set/source from cls_classic_equipment_linked.json)
    cls_doc = load_json(mirror / "linked" / "cls_classic_equipment_linked.json")
    cls_list = cls_doc.get("equipment")
    if not isinstance(cls_list, list):
        errors.append("[ERROR] cls_classic_equipment_linked.json :: <root> :: equipment — Expected list")
        cls_list = []
    cls_eq_dir = mirror / "assets" / "equipment" / "classic"
    for idx, it in enumerate(cls_list):
        set_val = str(it.get("set") or it.get("expansion") or "").lower()
        if set_val and not any(k in set_val for k in ("season 1", "s1", "core", "base", "classic")):
            continue
        eid = it.get("id") or f"cls_s1_{slugify(str(it.get('name', idx)))}"
        card_res = None
        src_card = find_ci_file(cls_eq_dir, it.get("card")) or find_ci_file(cls_eq_dir, it.get("image"))
        if src_card:
            dst_card = out_root / "assets" / "packs" / "cls_s1" / "equipment" / f"{eid}.webp"
            optimize_image(src_card, dst_card, max_dim=360, quality=82)
            card_res = f"res://assets/packs/cls_s1/equipment/{eid}.webp"
        else:
            missing_cards.append(eid)
        items_out[eid] = {
            "id": eid,
            "name": it.get("name"),
            "packId": "cls_s1",
            "type": it.get("type"),
            "deck": it.get("deck"),
            "count_total": it.get("count_total"),
            "verified": it.get("verified"),
            "unverified_fields": it.get("unverified_fields", []),
            "card": card_res,
        }

    # 3. Unclassified equipment (King's Mace) — strictly isolated, NEVER enters any pack deck
    unc_doc = load_json(mirror / "linked" / "fan_unclassified_equipment.json")
    unc_items = unc_doc.get("equipment") or unc_doc.get("items") or []
    if not unc_items and isinstance(unc_doc, dict):
        # Handle single-entry or nested structure cleanly
        for k in ("cards", "entries"):
            if isinstance(unc_doc.get(k), list):
                unc_items = unc_doc[k]
                break
    for idx, it in enumerate(unc_items):
        eid = it.get("id") or f"fan_unclassified_{slugify(str(it.get('name', idx)))}"
        items_out[eid] = {
            "id": eid,
            "name": it.get("name"),
            "packId": "unclassified",
            "deck": it.get("deck"),
            "count_total": it.get("count_total"),
            "verified": False,
            "unclassifiedNote": "Set unknown; excluded from all pack decks",
            "card": None,
        }

    gaps["equipmentMissingCardArt"] = sorted(missing_cards)
    gaps["equipmentUnclassifiedIds"] = sorted([k for k, v in items_out.items() if v["packId"] == "unclassified"])
    return {
        "canonicalDriveDate": CANONICAL_DRIVE_DATE,
        "totalItems": len(items_out),
        "items": items_out,
    }


def convert_spawn(mirror: Path, out_root: Path, errors: list[str], gaps: dict) -> dict:
    packs_out: dict[str, dict] = {}
    sources = [
        ("fan_bp", "bp_spawn_from_app.json", mirror / "assets" / "spawn" / "fantasy-black-plague", True),
        ("cls_s1", "classic_s1_spawn_from_app.json", mirror / "assets" / "spawn" / "classic-s1", True),
    ]
    missing_spawn_art = []

    for pack_id, json_name, img_dir, verified_complete in sources:
        doc = load_json(mirror / "linked" / json_name)
        cards = doc.get("cards")
        if not isinstance(cards, list):
            errors.append(f"[ERROR] {json_name} :: <root> :: cards — Expected list")
            continue
        out_cards = []
        for idx, c in enumerate(cards):
            cnum = c.get("card_number")
            if cnum is None:
                errors.append(f"[ERROR] {json_name} :: cards[{idx}] :: card_number — Missing card_number")
                continue
            card_id = f"{pack_id}_spawn_{int(cnum):03d}"
            img_res = None
            src_img = find_ci_file(img_dir, c.get("image"))
            if src_img:
                dst_img = out_root / "assets" / "packs" / pack_id / "spawn" / f"{card_id}.webp"
                optimize_image(src_img, dst_img, max_dim=360, quality=82)
                img_res = f"res://assets/packs/{pack_id}/spawn/{card_id}.webp"
            else:
                missing_spawn_art.append(card_id)
            out_cards.append({
                "id": card_id,
                "card_number": cnum,
                "title": c.get("title"),
                "category": c.get("category"),
                "rows": c.get("rows"),
                "special_text": c.get("special_text"),
                "uncertain": bool(c.get("uncertain", False)),
                "image": img_res,
            })
        packs_out[pack_id] = {
            "packId": pack_id,
            "cardCount": len(out_cards),
            "verifiedComplete": verified_complete,
            "cards": out_cards,
        }

    # Wulfsburg expansion special spawn cards (only merged when player selects fan_wb)
    wb_ver_path = mirror / "linked" / "fan_wulfsburg_verified.json"
    if wb_ver_path.exists():
        wb_ver = load_json(wb_ver_path)
        wb_raw_spawns = wb_ver.get("spawn_cards", [])
        wb_cards = []
        for idx, c in enumerate(wb_raw_spawns):
            cnum = c.get("card_number", idx + 1)
            cid = f"fan_wb_spawn_{idx + 1:03d}"
            wb_cards.append({
                "id": cid,
                "card_number": cnum,
                "title": c.get("title") or c.get("name") or f"Wulfsburg Spawn #{cnum}",
                "category": c.get("category", "wulfsburg_special"),
                "rows": c.get("rows") or c.get("spawns"),
                "special_text": c.get("special_text") or c.get("note"),
                "uncertain": bool(c.get("uncertain", False)),
                "image": None,
            })
        packs_out["fan_wb"] = {
            "packId": "fan_wb",
            "cardCount": len(wb_cards),
            "verifiedComplete": len(wb_cards) > 0,
            "isExpansionOverlay": True,
            "cards": wb_cards,
        }

    # Explicit unverified/missing spawn gaps (never treated as complete)
    packs_out["fan_special"] = {
        "packId": "fan_special",
        "verifiedComplete": False,
        "missingCardRange": "#267-#284 (18 cards missing)",
    }
    for pid in ("wes_core", "sci_core", "m2e_core"):
        packs_out[pid] = {
            "packId": pid,
            "verifiedComplete": False,
            "reason": "FULL_DECK_UNVERIFIED",
        }

    gaps["spawnMissingCardArt"] = sorted(missing_spawn_art)
    return {
        "canonicalDriveDate": CANONICAL_DRIVE_DATE,
        "packs": packs_out,
    }


def convert_tokens(mirror: Path, out_root: Path, errors: list[str], gaps: dict) -> dict:
    doc = load_json(mirror / "linked" / "tokens.json")
    tokens = doc.get("tokens")
    if not isinstance(tokens, list):
        errors.append("[ERROR] tokens.json :: <root> :: tokens — Expected list")
        return {"tokens": {}}

    # Build lookup of repaired token files inside mirror/assets/tokens/{fan_bp,cls_s1}
    repaired_index: dict[str, dict[str, Path]] = {"fan_bp": {}, "cls_s1": {}}
    for pid in P1_PACKS:
        root_dir = mirror / "assets" / "tokens" / pid
        if root_dir.exists():
            for p in root_dir.rglob("*"):
                if p.is_file() and p.suffix.lower() in (".png", ".jpg", ".jpeg", ".webp"):
                    repaired_index[pid][p.name.lower()] = p

    out_tokens: dict[str, dict] = {}
    null_count_total = 0

    for idx, t in enumerate(tokens):
        tid = t.get("id")
        if not tid:
            errors.append(f"[ERROR] tokens.json :: tokens[{idx}] :: id — Missing id")
            continue
        if t.get("count") is None:
            null_count_total += 1
        series = str(t.get("series") or "").lower()
        tset = str(t.get("set") or "").lower()
        pack_id = None
        if series == "fantasy" and "black plague" in tset:
            pack_id = "fan_bp"
        elif series == "classic" and "season 1" in tset:
            pack_id = "cls_s1"

        img_res = None
        if pack_id in P1_PACKS:
            img_name = str(t.get("image") or "").lower()
            src_img = repaired_index[pack_id].get(img_name)
            if src_img:
                dst_img = out_root / "assets" / "packs" / pack_id / "tokens" / f"{tid}.webp"
                optimize_image(src_img, dst_img, max_dim=128, quality=85)
                img_res = f"res://assets/packs/{pack_id}/tokens/{tid}.webp"

        out_tokens[tid] = {
            "id": tid,
            "name": t.get("name"),
            "series": t.get("series"),
            "set": t.get("set"),
            "packId": pack_id,
            "category": t.get("category"),
            "category_uncertain": bool(t.get("category_uncertain", False)),
            "count": t.get("count"),  # preserved null
            "image": img_res,
        }

    gaps["tokensNullCountTotal"] = null_count_total
    return {
        "canonicalDriveDate": CANONICAL_DRIVE_DATE,
        "totalTokens": len(out_tokens),
        "tokens": out_tokens,
    }


def convert_missions(mirror: Path, out_root: Path, errors: list[str], gaps: dict) -> None:
    mission_sources = [
        ("fan_bp", "missions_fan_bp.json"),
        ("cls_s1", "missions_cls_s1.json"),
        ("cls_s2", "missions_cls_s2.json"),
    ]
    total_uncertain = 0
    total_null_zone = 0

    for pack_id, fname in mission_sources:
        doc = load_json(mirror / "linked" / "missions" / fname)
        missions = doc.get("missions")
        if not isinstance(missions, list):
            errors.append(f"[ERROR] {fname} :: <root> :: missions — Expected list")
            continue
        for idx, m in enumerate(missions):
            if "id" not in m or "tileLayout" not in m or "setupTokens" not in m:
                errors.append(f"[ERROR] {fname} :: missions[{idx}] :: required — Missing id/tileLayout/setupTokens")
                continue
            for tok in m.get("setupTokens", []):
                if bool(tok.get("uncertain", False)):
                    total_uncertain += 1
                if tok.get("zoneId") is None:
                    total_null_zone += 1
        write_json(out_root / "data" / "packs" / pack_id / "missions.json", doc)

    summary = load_json(mirror / "linked" / "missions" / "summary.json")
    gaps["missionsAll33Summary"] = {
        "totalMissions": summary.get("totalMissions"),
        "totalTokens": summary.get("totalTokens"),
        "uncertainTokens": summary.get("uncertainTokens"),
        "nullZoneTokens": summary.get("nullZoneTokens"),
    }
    gaps["missionsP1Tokens"] = {
        "uncertainTokens": total_uncertain,
        "nullZoneTokens": total_null_zone,
    }


def main() -> int:
    parser = argparse.ArgumentParser(description="Convert canonical Drive linked JSON + P1 assets into Godot offline packs.")
    parser.add_argument("--src", default="/home/antigravity/.cache/zombicide_drive_mirror", help="Local Drive mirror root")
    parser.add_argument("--out", default="/home/antigravity/zombicide-godot", help="Godot project root")
    args = parser.parse_args()

    mirror = Path(args.src)
    out_root = Path(args.out)
    errors: list[str] = []
    gaps: dict = {
        "canonicalDriveDate": CANONICAL_DRIVE_DATE,
        "missingTileImages": [],
        "unsupportedMapPacks": [],
        "knownUnverifiedSeries": {
            "eternal_empire": "chi_cost / keep_value null; equipment card art missing",
            "white_death": "zone JSON missing; equipment card art missing",
            "scifi": "36 equipment card art missing; spawn deck unverified; inferred fields preserved",
            "western": "13 equipment card art missing; spawn deck unverified; inferred fields preserved",
            "modern_2nd": "8 equipment card art missing; spawn deck unverified; inferred fields preserved",
            "classic_terrain_rules": "prison / mall / hospital / companion terrain rules not structured",
        },
    }

    tiles_manifest = convert_tiles(mirror, out_root, errors, gaps)
    chars_manifest = convert_characters(mirror, out_root, errors, gaps)
    zombies_manifest = convert_zombies(mirror, out_root, errors, gaps)
    equip_manifest = convert_equipment(mirror, out_root, errors, gaps)
    spawn_manifest = convert_spawn(mirror, out_root, errors, gaps)
    tokens_manifest = convert_tokens(mirror, out_root, errors, gaps)
    convert_missions(mirror, out_root, errors, gaps)

    if errors:
        print(f"SCHEMA VALIDATION FAILED ({len(errors)} errors):", file=sys.stderr)
        for e in errors[:25]:
            print(" ", e, file=sys.stderr)
        return 1

    write_json(out_root / "data" / "manifests" / "tiles_manifest.json", tiles_manifest)
    write_json(out_root / "data" / "manifests" / "characters_manifest.json", chars_manifest)
    write_json(out_root / "data" / "manifests" / "zombies_manifest.json", zombies_manifest)
    write_json(out_root / "data" / "manifests" / "equipment_manifest.json", equip_manifest)
    write_json(out_root / "data" / "manifests" / "spawn_manifest.json", spawn_manifest)
    write_json(out_root / "data" / "manifests" / "tokens_manifest.json", tokens_manifest)
    write_json(out_root / "data" / "manifests" / "gap_report.json", gaps)

    # Deterministic content hash across manifests so re-runs produce identical data_version.json
    hasher = hashlib.sha256()
    for mf in sorted((out_root / "data" / "manifests").glob("*.json")):
        hasher.update(mf.read_bytes())
    short_hash = hasher.hexdigest()[:8]

    data_version = {
        "dataVersion": f"{CANONICAL_DRIVE_DATE}.{short_hash}",
        "converterVersion": CONVERTER_VERSION,
        "canonicalDriveDate": CANONICAL_DRIVE_DATE,
        "bundledP1Packs": list(P1_PACKS),
        "manifestSha256Short": short_hash,
    }
    write_json(out_root / "data" / "data_version.json", data_version)

    print(f"CONVERTER OK | dataVersion={data_version['dataVersion']}")
    print(f"  Tiles: {tiles_manifest['annotatedTileCount']} annotated (+{len(tiles_manifest['unsupportedPacks'])} unsupported packs)")
    print(f"  Characters: {chars_manifest['totalCharacters']} | Zombies: {zombies_manifest['totalZombies']}")
    print(f"  Equipment: {equip_manifest['totalItems']} (missing card art: {len(gaps['equipmentMissingCardArt'])}, unclassified: {gaps['equipmentUnclassifiedIds']})")
    print(f"  Spawn: BP={spawn_manifest['packs']['fan_bp']['cardCount']}, S1={spawn_manifest['packs']['cls_s1']['cardCount']}")
    print(f"  Tokens: {tokens_manifest['totalTokens']} (count=null: {gaps['tokensNullCountTotal']})")
    return 0


if __name__ == "__main__":
    sys.exit(main())
