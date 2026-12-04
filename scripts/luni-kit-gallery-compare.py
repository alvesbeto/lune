#!/usr/bin/env python3
"""Snap Luni + Rune kit-gallery scenes and report RGB similarity (Rune kit-diff metric)."""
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

SCENES = [
    ("ui-switch--basic", "720x300"),
    ("ui-checkbox--basic", "720x300"),
    ("components-progress--basic", "720x360"),
    ("ui-segmented-control--basic", "720x300"),
    ("ui-badge--basic", "720x300"),
    ("ui-button--playground", "720x300"),
    ("ui-accordion--basic", "720x400"),
    ("ui-text-input--playground", "720x360"),
]


def snap_rune(scene: str, size: str, path: Path) -> None:
    env = os.environ.copy()
    # Linux CI/agents often lack a Vulkan GPU; GLES lavapipe works reliably.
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
    # GLX pbuffer + TLuniGlUberRenderer (not luni_ref). Needs DISPLAY; pair with Rune WGPU_BACKEND=gl.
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
    if "renderer=opengl-glx" not in out:
        raise RuntimeError(
            "Luni snap did not use GPU (opengl-glx); got stdout/stderr:\n" + out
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


def compare(web: Path, rune: Path, out_dir: Path) -> dict:
    a = np.asarray(Image.open(web).convert("RGB"))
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
    ap.add_argument("--only", default="", help="comma-separated scene ids")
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

    OUT.mkdir(parents=True, exist_ok=True)
    report = []
    for scene, size in SCENES:
        if only and scene not in only:
            continue
        d = OUT / scene
        d.mkdir(parents=True, exist_ok=True)
        luni_png = d / "luni.png"
        rune_png = d / "rune.png"
        snap_luni(scene, size, luni_png)
        snap_rune(scene, size, rune_png)
        metrics = compare(luni_png, rune_png, d)
        entry = {"scene": scene, "size": size, **metrics}
        report.append(entry)
        print(
            f"{scene}: content_sim={entry['similarity']}% off={entry['off_pct']}% "
            f"(frame={entry.get('frame_similarity', entry['similarity'])}% "
            f"crop={entry.get('content_w')}x{entry.get('content_h')})"
        )

    (OUT / "report.json").write_text(json.dumps(report, indent=2) + "\n")
    print("wrote", OUT / "report.json")

    if args.update_baseline and report:
        base = load_baseline() or {"version": 1, "metric": "rgb_compare_vs_rune_kit_gallery"}
        per: dict = {}
        for entry in report:
            per[entry["scene"]] = {
                "min_similarity_pct": round(float(entry["similarity"]) - 0.3, 2),
                "max_off_pct": round(float(entry["off_pct"]) + 0.5, 2),
            }
        base["per_scene"] = per
        base.setdefault("thresholds", {"min_similarity_pct": 97.0, "max_off_pct": 8.0})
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
        print(f"GATE PASS: kit-gallery RGB parity vs Rune ({len(report)} scenes)")


if __name__ == "__main__":
    main()