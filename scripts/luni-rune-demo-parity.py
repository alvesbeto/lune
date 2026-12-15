#!/usr/bin/env python3
"""Inventory every PNG under Rune demo/ and compare Luni GPU snaps to committed references.

Unlike scripts/luni-kit-gallery-compare.py (Luni vs *live* Rune kit-gallery), this script uses
images in ../rune/demo as the reference — especially kit/side-*.png middle columns (Rune goldens).
"""
from __future__ import annotations

import argparse
import json
import os
import re
import subprocess
import sys
from pathlib import Path

try:
    import numpy as np
    from PIL import Image
except ImportError:
    print("needs: pip install pillow numpy", file=sys.stderr)
    sys.exit(2)

ROOT = Path(__file__).resolve().parents[1]
RUNE_ROOT = Path(os.environ.get("RUNE_ROOT", ROOT.parent / "rune"))
RUNE_DEMO = Path(os.environ.get("RUNE_DEMO", RUNE_ROOT / "demo"))
LUNI = Path(os.environ.get("LUNI_KIT_GALLERY", ROOT / "bin/kit_gallery"))
RUNE_KG = Path(os.environ.get("RUNE_KIT_GALLERY", RUNE_ROOT / "target/release/kit-gallery"))
OUT = ROOT / "perf" / "rune-demo-parity"
IMAGE_MAP = OUT / "image-map.json"
INVENTORY = OUT / "inventory.json"
BASELINE = OUT / "baseline.json"

SIDE_RE = re.compile(r"^side-(.+)-(dark|light)\.png$")


def load_rgb(path: Path) -> np.ndarray:
    return np.asarray(Image.open(path).convert("RGB"))


def side_column_width(img_w: int) -> int:
    return (img_w - 16) // 3


def extract_side_column(side_path: Path, column: int) -> np.ndarray:
    """column 0=web, 1=rune (golden), 2=diff heat."""
    im = Image.open(side_path).convert("RGB")
    w, h = im.size
    cw = side_column_width(w)
    x0 = column * (cw + 8)
    return np.asarray(im.crop((x0, 0, x0 + cw, h)))


def metrics(ref: np.ndarray, live: np.ndarray) -> dict:
    h, w = min(ref.shape[0], live.shape[0]), min(ref.shape[1], live.shape[1])
    a = ref[:h, :w].astype(np.int16)
    b = live[:h, :w].astype(np.int16)
    d = np.abs(a - b)
    return {
        "similarity": round(100.0 * (1.0 - d.mean() / 255.0), 2),
        "off_pct": round(100.0 * float((d.max(axis=2) > 24).mean()), 2),
        "w": w,
        "h": h,
    }


def luni_scenes() -> set[str]:
    proc = subprocess.run(
        [str(LUNI), "--list-scenes"],
        cwd=ROOT,
        capture_output=True,
        text=True,
        check=True,
    )
    return {ln.strip() for ln in proc.stdout.splitlines() if ln.strip()}


def snap_luni(scene: str, size: str, scale: str, dark: bool, path: Path) -> None:
    if not os.environ.get("DISPLAY"):
        raise RuntimeError("DISPLAY required for Luni GPU snap")
    args = [
        str(LUNI),
        "--scene",
        scene,
        "--size",
        size,
        "--scale",
        scale,
        "--frames",
        "1",
        "--snap",
        str(path),
    ]
    if dark:
        args.append("--dark")
    else:
        args.append("--light")
    proc = subprocess.run(args, cwd=ROOT, capture_output=True, text=True, check=True)
    out = (proc.stdout or "") + (proc.stderr or "")
    if "renderer=opengl-glx" not in out:
        raise RuntimeError("Luni snap did not use opengl-glx:\n" + out)


def snap_rune(scene: str, size: str, scale: str, scheme: str, path: Path) -> None:
    env = os.environ.copy()
    env.setdefault("WGPU_BACKEND", "gl")
    env.setdefault("VK_ICD_FILENAMES", "/usr/share/vulkan/icd.d/lvp_icd.json")
    subprocess.run(
        [
            str(RUNE_KG),
            "--scene",
            scene,
            "--theme",
            scheme,
            "--size",
            size,
            "--scale",
            scale,
            "--snap",
            str(path),
        ],
        cwd=RUNE_ROOT,
        env=env,
        check=True,
        capture_output=True,
    )


def classify_png(rel: str) -> str:
    parts = Path(rel).parts
    if not parts:
        return "other"
    top = parts[0]
    name = Path(rel).name
    if top == "kit" and name.startswith("side-"):
        return "kit_side"
    if top == "kit":
        return "kit_still"
    return top  # fx, text, opencode, motion, light, lab, or root file


def build_inventory() -> list[dict]:
    rows: list[dict] = []
    for path in sorted(RUNE_DEMO.rglob("*.png")):
        rel = str(path.relative_to(RUNE_DEMO)).replace("\\", "/")
        kind = classify_png(rel)
        row: dict = {"path": rel, "kind": kind, "bytes": path.stat().st_size}
        m = SIDE_RE.match(Path(rel).name)
        if m:
            row["story"] = m.group(1)
            row["scheme"] = m.group(2)
        rows.append(row)
    return rows


def load_image_map() -> dict:
    if IMAGE_MAP.is_file():
        return json.loads(IMAGE_MAP.read_text())
    return {}


def compare_mapped_still(spec: dict, rel: str, ref_img: np.ndarray, out_dir: Path) -> dict:
    scene = spec["luni_scene"]
    size = spec["size"]
    scale = spec.get("scale", "1")
    dark = spec.get("theme", "dark") == "dark"
    rune_id = spec.get("rune_id", scene)
    scheme = "dark" if dark else "light"
    luni_png = out_dir / "luni.png"
    rune_png = out_dir / "rune_live.png"
    snap_luni(scene, size, scale, dark, luni_png)
    if RUNE_KG.is_file():
        snap_rune(rune_id, size, scale, scheme, rune_png)
        rune_live = load_rgb(rune_png)
        vs_live = metrics(ref_img, rune_live)
    else:
        vs_live = None
    luni_img = load_rgb(luni_png)
    vs_demo = metrics(ref_img, luni_img)
    entry = {
        "path": rel,
        "kind": "kit_still",
        "luni_scene": scene,
        "size": size,
        "scale": scale,
        "theme": scheme,
        "scheme": scheme,
        "luni_vs_demo": vs_demo,
    }
    if vs_live:
        entry["demo_vs_rune_live"] = vs_live
        entry["luni_vs_rune_live"] = metrics(luni_img, rune_live)
    return entry


def compare_side(rel: str, story: str, scheme: str, side_path: Path, out_dir: Path) -> dict:
    ref_rune = extract_side_column(side_path, 1)
    ref_web = extract_side_column(side_path, 0)
    h, cw = ref_rune.shape[0], ref_rune.shape[1]
    size = f"{cw // 2}x{h // 2}"
    scale = "2"
    dark = scheme == "dark"
    luni_png = out_dir / "luni.png"
    rune_png = out_dir / "rune_live.png"
    snap_luni(story, size, scale, dark, luni_png)
    luni_img = load_rgb(luni_png)
    entry: dict = {
        "path": rel,
        "kind": "kit_side",
        "story": story,
        "scheme": scheme,
        "size": size,
        "scale": scale,
        "luni_vs_demo_rune_col": metrics(ref_rune, luni_img),
        "demo_rune_col_vs_web_col": metrics(ref_web, ref_rune),
    }
    if RUNE_KG.is_file():
        snap_rune(story, size, scale, scheme, rune_png)
        rune_live = load_rgb(rune_png)
        entry["demo_rune_col_vs_rune_live"] = metrics(ref_rune, rune_live)
        entry["luni_vs_rune_live"] = metrics(luni_img, rune_live)
    return entry


def entry_similarity(entry: dict) -> float | None:
    if "luni_vs_demo_rune_col" in entry:
        return float(entry["luni_vs_demo_rune_col"]["similarity"])
    if "luni_vs_demo" in entry:
        return float(entry["luni_vs_demo"]["similarity"])
    return None


def entry_off_pct(entry: dict) -> float | None:
    if "luni_vs_demo_rune_col" in entry:
        return float(entry["luni_vs_demo_rune_col"]["off_pct"])
    if "luni_vs_demo" in entry:
        return float(entry["luni_vs_demo"]["off_pct"])
    return None


def gate_key(entry: dict) -> str:
    return entry["path"]


def is_dark_gate_target(entry: dict, gate_cfg: dict) -> bool:
    paths = gate_cfg.get("paths")
    if paths:
        return entry["path"] in paths
    if entry.get("scheme") == "light":
        return False
    if entry.get("theme") == "light":
        return False
    if entry["path"].endswith("-light.png"):
        return False
    return bool(gate_cfg.get("dark_only", True))


def load_baseline() -> dict:
    if not BASELINE.is_file():
        return {}
    return json.loads(BASELINE.read_text())


def gate_failures(report: list[dict], baseline: dict, gate_cfg: dict) -> list[str]:
    errs: list[str] = []
    thr = baseline.get("thresholds", gate_cfg)
    per = baseline.get("per_path", {})
    min_sim = float(thr.get("min_similarity_pct", gate_cfg.get("min_similarity_pct", 98.0)))
    max_off = float(thr.get("max_off_pct", gate_cfg.get("max_off_pct", 8.0)))
    for entry in report:
        if not is_dark_gate_target(entry, gate_cfg):
            continue
        path = gate_key(entry)
        sim = entry_similarity(entry)
        off = entry_off_pct(entry)
        if sim is None:
            continue
        floor = per.get(path, {}).get("min_similarity_pct", min_sim)
        ceil = per.get(path, {}).get("max_off_pct", max_off)
        if sim < float(floor):
            errs.append(f"{path}: similarity {sim}% < floor {floor}%")
        if off is not None and off > float(ceil):
            errs.append(f"{path}: off {off}% > ceiling {ceil}%")
    return errs


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--inventory-only", action="store_true")
    ap.add_argument("--compare", action="store_true", help="run GPU snaps (default if neither flag)")
    ap.add_argument("--only", default="", help="filter by substring on demo path")
    ap.add_argument(
        "--gate",
        action="store_true",
        help="exit 1 when dark mapped entries regress vs baseline.json (default floor 98%%)",
    )
    ap.add_argument(
        "--update-baseline",
        action="store_true",
        help="write per-path floors (similarity - 0.1, off + 0.5) from this run",
    )
    args = ap.parse_args()
    do_compare = args.compare or not args.inventory_only

    if not RUNE_DEMO.is_dir():
        print("missing RUNE_DEMO:", RUNE_DEMO, file=sys.stderr)
        sys.exit(1)

    inventory = build_inventory()
    OUT.mkdir(parents=True, exist_ok=True)
    INVENTORY.write_text(json.dumps({"count": len(inventory), "images": inventory}, indent=2) + "\n")
    print(f"inventory: {len(inventory)} PNGs under {RUNE_DEMO}")

    by_kind: dict[str, int] = {}
    for row in inventory:
        by_kind[row["kind"]] = by_kind.get(row["kind"], 0) + 1
    for k, n in sorted(by_kind.items(), key=lambda x: -x[1]):
        print(f"  {k}: {n}")

    if not do_compare:
        print("wrote", INVENTORY)
        return

    if not LUNI.is_file():
        print("missing Luni kit_gallery:", LUNI, file=sys.stderr)
        sys.exit(1)

    available = luni_scenes()
    only = args.only.strip()
    image_map = load_image_map()
    still_map: dict = image_map.get("kit_stills", {})
    side_stories = set(image_map.get("kit_gallery_from_side", {}).get("stories", []))

    report: list[dict] = []
    skipped: list[dict] = []

    for row in inventory:
        rel = row["path"]
        if only and only not in rel:
            continue
        kind = row["kind"]
        demo_path = RUNE_DEMO / rel
        safe = rel.replace("/", "__")
        out_dir = OUT / "snaps" / safe
        out_dir.mkdir(parents=True, exist_ok=True)

        if kind == "kit_side":
            story, scheme = row["story"], row["scheme"]
            if story not in side_stories:
                skipped.append({"path": rel, "reason": "story not in image-map side list"})
                continue
            if story not in available:
                skipped.append({"path": rel, "reason": f"Luni has no --scene {story!r}"})
                continue
            try:
                report.append(compare_side(rel, story, scheme, demo_path, out_dir))
            except subprocess.CalledProcessError as e:
                skipped.append({"path": rel, "reason": f"snap failed: {e}"})
            continue

        if kind == "kit_still" and rel in still_map:
            scene = still_map[rel]["luni_scene"]
            if scene not in available:
                skipped.append({"path": rel, "reason": f"Luni has no --scene {scene!r}"})
                continue
            try:
                ref = load_rgb(demo_path)
                report.append(compare_mapped_still(still_map[rel], rel, ref, out_dir))
            except subprocess.CalledProcessError as e:
                skipped.append({"path": rel, "reason": f"snap failed: {e}"})
            continue

        skipped.append({"path": rel, "reason": f"no Luni mapping ({kind})"})

    summary = {
        "demo_root": str(RUNE_DEMO),
        "inventory_count": len(inventory),
        "compared": len(report),
        "skipped": len(skipped),
        "by_kind": by_kind,
    }
    (OUT / "report.json").write_text(
        json.dumps({"summary": summary, "compared": report, "skipped": skipped}, indent=2) + "\n"
    )
    print(f"compared {len(report)} / {len(inventory)} images; skipped {len(skipped)}")
    for entry in report:
        path = entry["path"]
        if "luni_vs_demo_rune_col" in entry:
            m = entry["luni_vs_demo_rune_col"]
            print(f"{path}: Luni vs demo Rune col sim={m['similarity']}% off={m['off_pct']}%")
        elif "luni_vs_demo" in entry:
            m = entry["luni_vs_demo"]
            live = entry.get("luni_vs_rune_live", {})
            extra = ""
            if live:
                extra = f" (luni vs live Rune {live.get('similarity')}%)"
            print(f"{path}: Luni vs demo still sim={m['similarity']}%{extra}")
    print("wrote", OUT / "report.json")

    gate_cfg = image_map.get("gate", {"min_similarity_pct": 98.0, "max_off_pct": 8.0, "dark_only": True})

    if args.update_baseline and report:
        base = load_baseline() or {
            "version": 1,
            "metric": "luni_gpu_vs_rune_demo_png",
            "reference": str(RUNE_DEMO),
        }
        per_path: dict = {}
        min_gate = float(gate_cfg.get("min_similarity_pct", 98.0))
        for entry in report:
            if not is_dark_gate_target(entry, gate_cfg):
                continue
            sim = entry_similarity(entry)
            off = entry_off_pct(entry)
            if sim is None:
                continue
            per_path[gate_key(entry)] = {
                "min_similarity_pct": round(float(sim) - 0.1, 2),
                "max_off_pct": round((off or 0.0) + 0.5, 2),
            }
        base["per_path"] = per_path
        base["thresholds"] = {
            "min_similarity_pct": min_gate,
            "max_off_pct": float(gate_cfg.get("max_off_pct", 8.0)),
        }
        base["gated_count"] = len(per_path)
        BASELINE.write_text(json.dumps(base, indent=2) + "\n")
        print("updated", BASELINE)

    if args.gate:
        baseline = load_baseline()
        if not baseline:
            print("missing baseline:", BASELINE, file=sys.stderr)
            print("run: python3 scripts/luni-rune-demo-parity.py --compare --update-baseline", file=sys.stderr)
            sys.exit(1)
        failures = gate_failures(report, baseline, gate_cfg)
        if failures:
            for msg in failures:
                print("GATE FAIL:", msg, file=sys.stderr)
            sys.exit(1)
        gated = sum(1 for e in report if is_dark_gate_target(e, gate_cfg))
        print(f"GATE PASS: Luni vs rune/demo ({gated} dark references, floor {gate_cfg.get('min_similarity_pct', 98)}%)")


if __name__ == "__main__":
    main()