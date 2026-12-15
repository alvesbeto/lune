#!/usr/bin/env python3
"""Snap Luni (OpenGL GLX) + Rune (WGPU GL) kit-gallery scenes; RGB parity on content bbox.

This compares two *live* binaries. It does NOT use committed stills under ../rune/demo/.
For goldens in rune/demo (115 PNGs, kit/side-* columns, example stills), run:
  python3 scripts/luni-rune-demo-parity.py --compare
"""
from __future__ import annotations

import argparse
import json
import os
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
RUNE = Path(os.environ.get("RUNE_KIT_GALLERY", ROOT.parent / "rune/target/release/kit-gallery"))
LUNI = Path(os.environ.get("LUNI_KIT_GALLERY", ROOT / "bin/kit_gallery"))
OUT = ROOT / "perf" / "kit-gallery-parity"
BASELINE = OUT / "baseline.json"
SCENES_MANIFEST = OUT / "scenes.json"


def list_scenes(binary: Path) -> set[str]:
    proc = subprocess.run(
        [str(binary), "--list-scenes"],
        cwd=ROOT,
        capture_output=True,
        text=True,
        check=True,
    )
    return {ln.strip() for ln in proc.stdout.splitlines() if ln.strip()}


def load_scene_specs() -> list[dict]:
    data = json.loads(SCENES_MANIFEST.read_text())
    default = data.get("default_size", "720x480")
    specs: list[dict] = []
    for entry in data["scenes"]:
        spec = dict(entry)
        spec.setdefault("size", default)
        spec.setdefault("rune_id", spec["id"])
        spec.setdefault("luni_id", spec["id"])
        specs.append(spec)
    return specs


def snap_rune(scene: str, size: str, path: Path) -> None:
    env = os.environ.copy()
    env.setdefault("WGPU_BACKEND", "gl")
    env.setdefault("VK_ICD_FILENAMES", "/usr/share/vulkan/icd.d/lvp_icd.json")
    subprocess.run(
        [
            str(RUNE),
            "--scene",
            scene,
            "--theme",
            "dark",
            "--size",
            size,
            "--scale",
            "1",
            "--snap",
            str(path),
        ],
        cwd=RUNE.parent.parent.parent,
        env=env,
        check=True,
        capture_output=True,
    )


def snap_luni(scene: str, size: str, path: Path) -> None:
    env = os.environ.copy()
    if not env.get("DISPLAY"):
        raise RuntimeError("DISPLAY is required for Luni GPU snap (OpenGL GLX pbuffer)")
    proc = subprocess.run(
        [
            str(LUNI),
            "--scene",
            scene,
            "--dark",
            "--size",
            size,
            "--scale",
            "1",
            "--frames",
            "1",
            "--snap",
            str(path),
        ],
        cwd=ROOT,
        check=True,
        capture_output=True,
        text=True,
        env=env,
    )
    out = (proc.stdout or "") + (proc.stderr or "")
    if "renderer=opengl-glx" not in out and "renderer=opengl-glx-pbuffer" not in out:
        raise RuntimeError(
            "Luni snap did not use GPU (expected opengl-glx); output:\n" + out
        )


def content_bbox(*imgs: np.ndarray, margin: int = 6) -> tuple[int, int, int, int]:
    """Union bounding box of pixels that differ from each image's top-left (story chrome)."""
    union = None
    for im in imgs:
        bg = im[0, 0, :].astype(np.int16)
        mask = np.any(np.abs(im.astype(np.int16) - bg) > 10, axis=2)
        union = mask if union is None else (union | mask)
    ys, xs = np.where(union)
    if len(xs) == 0:
        h, w = imgs[0].shape[:2]
        return 0, 0, w, h
    x0 = max(0, int(xs.min()) - margin)
    y0 = max(0, int(ys.min()) - margin)
    x1 = min(imgs[0].shape[1], int(xs.max()) + margin + 1)
    y1 = min(imgs[0].shape[0], int(ys.max()) + margin + 1)
    return x0, y0, x1, y1


def compare(luni: Path, rune: Path, out_dir: Path) -> dict:
    a = np.asarray(Image.open(luni).convert("RGB"))
    b = np.asarray(Image.open(rune).convert("RGB"))
    h, w = min(a.shape[0], b.shape[0]), min(a.shape[1], b.shape[1])
    a, b = a[:h, :w], b[:h, :w]
    x0, y0, x1, y1 = content_bbox(a, b)
    ca = a[y0:y1, x0:x1].astype(np.int16)
    cb = b[y0:y1, x0:x1].astype(np.int16)
    d = np.abs(ca - cb)
    similarity = 100.0 * (1.0 - d.mean() / 255.0)
    off = 100.0 * float((d.max(axis=2) > 24).mean())
    full_d = np.abs(a.astype(np.int16) - b.astype(np.int16))
    frame_sim = 100.0 * (1.0 - full_d.mean() / 255.0)
    heat = np.clip(d.max(axis=2) * 4, 0, 255).astype(np.uint8)
    diff = np.stack([heat, np.zeros_like(heat), np.zeros_like(heat)], axis=2)
    Image.fromarray(diff).save(out_dir / "diff.png")
    cw, ch = x1 - x0, y1 - y0
    gap = 8
    side = np.full((ch, cw * 2 + gap, 3), 32, np.uint8)
    side[:, :cw] = ca.astype(np.uint8)
    side[:, cw + gap :] = cb.astype(np.uint8)
    Image.fromarray(side).save(out_dir / "side.png")
    return {
        "similarity": round(similarity, 2),
        "off_pct": round(off, 2),
        "frame_similarity": round(frame_sim, 2),
        "content_w": cw,
        "content_h": ch,
        "w": w,
        "h": h,
    }


def load_baseline() -> dict:
    if not BASELINE.is_file():
        return {}
    return json.loads(BASELINE.read_text())


def gate_failures(report: list[dict], baseline: dict) -> list[str]:
    errs: list[str] = []
    global_thr = baseline.get("thresholds", {})
    per = baseline.get("per_scene", {})
    g_sim = global_thr.get("min_similarity_pct")
    g_off = global_thr.get("max_off_pct")
    for entry in report:
        scene = entry["scene"]
        thr = {**global_thr, **per.get(scene, {})}
        min_sim = thr.get("min_similarity_pct", g_sim)
        max_off = thr.get("max_off_pct", g_off)
        if min_sim is not None and entry["similarity"] < float(min_sim):
            errs.append(
                f"{scene}: similarity {entry['similarity']}% < floor {min_sim}%"
            )
        if max_off is not None and entry["off_pct"] > float(max_off):
            errs.append(f"{scene}: off {entry['off_pct']}% > ceiling {max_off}%")
    return errs


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--only", default="", help="comma-separated scene ids (Luni id)")
    ap.add_argument(
        "--gate",
        action="store_true",
        help="exit 1 when metrics regress vs perf/kit-gallery-parity/baseline.json",
    )
    ap.add_argument(
        "--update-baseline",
        action="store_true",
        help="write per-scene floors from this run (similarity -0.3, off +0.5)",
    )
    args = ap.parse_args()
    only = {s.strip() for s in args.only.split(",") if s.strip()}

    if not LUNI.is_file():
        print("missing Luni binary:", LUNI, file=sys.stderr)
        sys.exit(1)
    if not RUNE.is_file():
        print("missing Rune kit-gallery:", RUNE, file=sys.stderr)
        sys.exit(1)
    if not SCENES_MANIFEST.is_file():
        print("missing scenes manifest:", SCENES_MANIFEST, file=sys.stderr)
        sys.exit(1)

    luni_scenes = list_scenes(LUNI)
    rune_scenes = list_scenes(RUNE)
    specs = load_scene_specs()

    OUT.mkdir(parents=True, exist_ok=True)
    report = []
    skipped = []
    for spec in specs:
        luni_id = spec["luni_id"]
        rune_id = spec["rune_id"]
        size = spec["size"]
        if only and luni_id not in only:
            continue
        if luni_id not in luni_scenes:
            skipped.append(f"{luni_id}: missing in Luni --list-scenes")
            continue
        if rune_id not in rune_scenes:
            skipped.append(f"{luni_id}: Rune scene {rune_id!r} not found")
            continue

        d = OUT / luni_id
        d.mkdir(parents=True, exist_ok=True)
        luni_png = d / "luni.png"
        rune_png = d / "rune.png"
        snap_luni(luni_id, size, luni_png)
        snap_rune(rune_id, size, rune_png)
        metrics = compare(luni_png, rune_png, d)
        entry = {
            "scene": luni_id,
            "rune_scene": rune_id,
            "size": size,
            **metrics,
        }
        report.append(entry)
        print(
            f"{luni_id}: content_sim={entry['similarity']}% off={entry['off_pct']}% "
            f"(frame={entry.get('frame_similarity', entry['similarity'])}% "
            f"crop={entry.get('content_w')}x{entry.get('content_h')})"
        )

    for msg in skipped:
        print("skip:", msg, file=sys.stderr)

    if not report:
        print("no scenes compared", file=sys.stderr)
        sys.exit(1)

    meta = {
        "luni_renderer": "opengl-glx-pbuffer",
        "rune_renderer": "wgpu-gles-gl",
        "manifest": str(SCENES_MANIFEST.relative_to(ROOT)),
        "skipped": skipped,
    }
    (OUT / "report.json").write_text(
        json.dumps({"meta": meta, "scenes": report}, indent=2) + "\n"
    )
    print("wrote", OUT / "report.json")

    if args.update_baseline and report:
        base = load_baseline() or {
            "version": 1,
            "metric": "rgb_compare_gpu_vs_gpu",
            "luni_renderer": "opengl-glx-pbuffer",
            "rune_renderer": "wgpu-gles-gl",
        }
        per: dict = {}
        for entry in report:
            per[entry["scene"]] = {
                "min_similarity_pct": round(float(entry["similarity"]) - 0.3, 2),
                "max_off_pct": round(float(entry["off_pct"]) + 0.5, 2),
            }
        base["per_scene"] = per
        base.setdefault("thresholds", {"min_similarity_pct": 97.0, "max_off_pct": 8.0})
        base["scene_count"] = len(per)
        base["manifest"] = "perf/kit-gallery-parity/scenes.json"
        BASELINE.write_text(json.dumps(base, indent=2) + "\n")
        print("updated", BASELINE)

    if args.gate:
        baseline = load_baseline()
        if not baseline:
            print("missing baseline:", BASELINE, file=sys.stderr)
            sys.exit(1)
        failures = gate_failures(report, baseline)
        if failures:
            for msg in failures:
                print("GATE FAIL:", msg, file=sys.stderr)
            sys.exit(1)
        print(f"GATE PASS: kit-gallery GPU RGB parity ({len(report)} scenes)")


if __name__ == "__main__":
    main()