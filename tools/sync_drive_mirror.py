#!/usr/bin/env python3
"""
Build-time Drive mirror helper (NOT run at game runtime).
Syncs canonical Drive linked JSONs and P1 pack assets (Black Plague + Classic S1)
into a local mirror directory outside git so convert_drive_data.py can run offline & idempotently.
"""
import argparse
import concurrent.futures
import json
import os
import subprocess
import sys
from pathlib import Path

DRIVE_FOLDERS = {
    # All canonical linked JSONs
    "linked": "1bgc9FQVVOj58B7GkQB0fyUbFZBuA70SH",
    "linked/map-json": "1XiDIcBkXlcCSJ0EuBjJaV6QHktZITCgQ",
    "linked/missions": "1L6jvbYUGoTWOaS-XWzXFPyt3486srH4m",
    # P1 assets: maps, standees, tokens (repaired), equipment, spawn
    "assets/maps/fan": "1I5vrawF8zBHU3vsZ8CQihs9vbDSZogDn",
    "assets/maps/cls": "1UXacmR4dKqjTZ0mhRDluHv42hH_HUsBz",
    "assets/sprites/survivors/fantasy": "1BeA_piNtb_x3ndW9472qofctn--eN36B",
    "assets/sprites/survivors/classic": "1f9ZachZ_KA-HXxThLqEMpWDm84B3bzTz",
    "assets/sprites/zombies/fantasy": "1_ZF7YpGbe_COajNPkmQyC_2CDx5qf3Iu",
    "assets/sprites/zombies/classic": "16FqVqLzJuSh2GgAdcCYu2FupRTU5cQ3L",
    "assets/tokens/fan_bp": "1T0fKjdMEIP39KxOQGcrvtPIFOsxhgaVI",
    "assets/tokens/cls_s1": "15Dy_yAJqElg5whnb1wrHDAS3Qp4zZBhc",
    "assets/equipment/fantasy": "1MiNil_GZjOmxcgAUF3gypN0ZzgruTHyG",
    "assets/equipment/classic": "15IW3qnlZV645sgsCb5O_zA9AElxEZXxd",
    "assets/spawn/fantasy-black-plague": "1Ic5VuKXCvKIgQzI8mz2D9rYjy3K6SkcI",
    "assets/spawn/classic-s1": "1gPtHF1M_rSkNqRB1iEPmrjUS1ocYALSM",
}

# Filter prefixes for shared series folders so we only pull P1 (BP + S1) map tiles in Step 1
FOLDER_FILTERS = {
    "assets/maps/fan": lambda name: name.lower().startswith("map_fan_bp_"),
    "assets/maps/cls": lambda name: name.lower().startswith("map_cls_s1_"),
}


def gdrive_ls(folder_id: str) -> list[dict]:
    out = subprocess.check_output(
        ["gdrive", "--json", "readonly", "ls", folder_id],
        text=True,
    )
    return json.loads(out)


def download_one(item: tuple[str, Path]) -> tuple[str, bool, str]:
    file_id, dest = item
    if dest.exists() and dest.stat().st_size > 0:
        return (str(dest), True, "cached")
    dest.parent.mkdir(parents=True, exist_ok=True)
    tmp = dest.with_suffix(dest.suffix + ".part")
    try:
        subprocess.run(
            ["gdrive", "readonly", "download", file_id, "-o", str(tmp)],
            check=True,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.PIPE,
            text=True,
        )
        tmp.replace(dest)
        return (str(dest), True, "downloaded")
    except subprocess.CalledProcessError as exc:
        if tmp.exists():
            tmp.unlink()
        return (str(dest), False, exc.stderr.strip()[:120])


def sync_character_id_cards(mirror_root: Path, tasks: list[tuple[str, Path]]) -> None:
    """Locate BP (6) & S1 (6) survivor ID cards from Survivors/Zombicid Fantasy & Survivors/Zombicide."""
    # Black Plague 6 core survivors: Clovis, Nelly, Baldric, Samson, Ann, Silas
    # Classic S1 6 core survivors: Amy, Doug, Josh, Ned, Phil, Wanda
    targets = {
        "fan_bp": {
            "folder_id": "1Y4Yg5bl4iMwB4oMpc2ami8pS12tK_lI6",
            "slugs": {"clovis", "nelly", "baldric", "samson", "ann", "silas"},
        },
        "cls_s1": {
            "folder_id": "1IsYjD9D-c_ngtXPxyaIksVZ2blHhTNhM",
            "slugs": {"amy", "doug", "josh", "ned", "phil", "wanda"},
        },
    }
    for pack_id, cfg in targets.items():
        # Walk up to 2 levels under each series folder to find *_id* / ID card images
        top_items = gdrive_ls(cfg["folder_id"])
        subfolders = [x for x in top_items if x.get("mimeType") == "application/vnd.google-apps.folder"]
        files = [x for x in top_items if x.get("mimeType") != "application/vnd.google-apps.folder"]
        for sf in subfolders:
            sf_name = sf["name"].lower()
            if any(k in sf_name for k in ("black plague", "season 1", "core", "id", "card", "bp", "s1")):
                for item in gdrive_ls(sf["id"]):
                    if item.get("mimeType") == "application/vnd.google-apps.folder":
                        for subitem in gdrive_ls(item["id"]):
                            if subitem.get("mimeType") != "application/vnd.google-apps.folder":
                                files.append(subitem)
                    else:
                        files.append(item)
        for f in files:
            fname = f["name"]
            low = fname.lower()
            if not any(low.endswith(ext) for ext in (".png", ".jpg", ".jpeg", ".webp")):
                continue
            if any(s in low for s in cfg["slugs"]):
                if "id" in low or "card" in low or "front" in low or not any(x in low for x in ("standee", "full", "back")):
                    dest = mirror_root / "assets" / "id_cards" / pack_id / fname
                    tasks.append((f["id"], dest))


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument(
        "--out",
        default="/home/antigravity/.cache/zombicide_drive_mirror",
        help="Local Drive mirror root directory",
    )
    parser.add_argument("--workers", type=int, default=8)
    args = parser.parse_args()
    mirror_root = Path(args.out)
    mirror_root.mkdir(parents=True, exist_ok=True)

    tasks: list[tuple[str, Path]] = []
    for rel_dir, folder_id in DRIVE_FOLDERS.items():
        items = gdrive_ls(folder_id)
        pred = FOLDER_FILTERS.get(rel_dir)
        for it in items:
            if it.get("mimeType") == "application/vnd.google-apps.folder":
                if rel_dir.startswith("assets/tokens/"):
                    sub_name = it["name"]
                    for sub_it in gdrive_ls(it["id"]):
                        if sub_it.get("mimeType") != "application/vnd.google-apps.folder":
                            tasks.append((sub_it["id"], mirror_root / rel_dir / sub_name / sub_it["name"]))
                continue
            name = it["name"]
            if pred and not pred(name):
                continue
            tasks.append((it["id"], mirror_root / rel_dir / name))

    sync_character_id_cards(mirror_root, tasks)
    seen_dests = set()
    dedup_tasks = []
    for fid, dest in tasks:
        if dest not in seen_dests:
            seen_dests.add(dest)
            dedup_tasks.append((fid, dest))
    tasks = dedup_tasks
    print(f"Queued {len(tasks)} unique files for sync into {mirror_root}")

    ok = 0
    cached = 0
    failed = []
    with concurrent.futures.ThreadPoolExecutor(max_workers=args.workers) as pool:
        for path_str, success, status in pool.map(download_one, tasks):
            if success:
                ok += 1
                if status == "cached":
                    cached += 1
            else:
                failed.append((path_str, status))

    print(f"Sync complete: {ok}/{len(tasks)} ok ({cached} cached, {ok - cached} downloaded), {len(failed)} failed")
    for p, err in failed[:10]:
        print(f"  FAIL: {p} -> {err}", file=sys.stderr)
    return 0 if not failed else 1


if __name__ == "__main__":
    sys.exit(main())
