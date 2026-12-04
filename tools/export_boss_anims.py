#!/usr/bin/env python3
"""
MVZ2 Unity -> HeapsPort Ch2-Ch7 Boss Animation Exporter (release-0.7)

Parses all Unity .anim clips under Assets/Animation/Entities/Bosses/ for:
  - slenderman
  - nightmareaper
  - seija
  - wither
  - the_giant
  - red_dragon
  - locked_chest
  - kraken
  - kraken_tentacle

Exports:
  - HeapsPort/res/exported/boss_anims.json

Exact AnimClipJson schema compatible with mvz2.data.UnityAssetData.UnityAnimClip:
  {
    "<boss_id>": {
      "<clip_name>": {
        "name": String,
        "subpath": String,
        "sampleRate": Float,
        "stopTime": Float,
        "loopTime": Bool,
        "positionCurves": [{ "path": String, "keys": [{ "t": Float, "x": Float, "y": Float, "z": Float }] }],
        "eulerCurves":    [{ "path": String, "keys": [{ "t": Float, "x": Float, "y": Float, "z": Float }] }],
        "scaleCurves":    [{ "path": String, "keys": [{ "t": Float, "x": Float, "y": Float, "z": Float }] }],
        "floatCurves":    [{ "path": String, "attribute": String, "keys": [{ "t": Float, "v": Float }] }]
      }
    }
  }

Python 3 stdlib only. Strictly read-only on Assets/ and zero edits to any .hx file.
"""

from __future__ import annotations

import json
import math
import os
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
BOSS_ANIM_ROOT = ROOT / "Assets" / "Animation" / "Entities" / "Bosses"
EXPORT_DIR = ROOT / "HeapsPort" / "res" / "exported"

TARGET_BOSSES = [
    "slenderman",
    "nightmareaper",
    "seija",
    "wither",
    "the_giant",
    "red_dragon",
    "locked_chest",
    "kraken",
    "kraken_tentacle",
]

CURVE_SPLIT_RE = re.compile(r"\r?\n  - (?:serializedVersion:\s*\d+\r?\n\s+)?curve:\r?\n")


def extract_yaml_section(txt: str, start_key: str, next_keys: list[str]) -> str:
    m = re.search(r"^  " + re.escape(start_key) + r":(.*)$", txt, re.MULTILINE)
    if not m:
        return ""
    inline = m.group(1).strip()
    if inline == "[]":
        return "[]"
    start = m.end()
    end = len(txt)
    for nk in next_keys:
        nm = re.search(r"^  " + re.escape(nk) + r":", txt[start:], re.MULTILINE)
        if nm:
            end = min(end, start + nm.start())
    return txt[start:end]


def parse_vec3_curves(section_text: str) -> list[dict]:
    curves: list[dict] = []
    if not section_text or section_text.strip() == "[]":
        return curves
    blocks = CURVE_SPLIT_RE.split("\n" + section_text)
    for blk in blocks[1:]:
        path_m = re.search(r"^\s+path:\s*(.*)$", blk, re.MULTILINE)
        path = path_m.group(1).strip() if path_m else ""
        keys = []
        for km in re.finditer(
            r"time:\s*([-0-9.eE]+)\r?\n\s+value:\s*\{x:\s*([-0-9.eE]+),\s*y:\s*([-0-9.eE]+),\s*z:\s*([-0-9.eE]+)\}",
            blk,
        ):
            keys.append(
                {
                    "t": round(float(km.group(1)), 5),
                    "x": round(float(km.group(2)), 5),
                    "y": round(float(km.group(3)), 5),
                    "z": round(float(km.group(4)), 5),
                }
            )
        if keys:
            curves.append({"path": path, "keys": keys})
    return curves


def parse_quat_to_euler_curves(section_text: str) -> list[dict]:
    """Convert Unity m_RotationCurves (quaternion x,y,z,w) into eulerCurves (deg) if present."""
    curves: list[dict] = []
    if not section_text or section_text.strip() == "[]":
        return curves
    blocks = CURVE_SPLIT_RE.split("\n" + section_text)
    for blk in blocks[1:]:
        path_m = re.search(r"^\s+path:\s*(.*)$", blk, re.MULTILINE)
        path = path_m.group(1).strip() if path_m else ""
        keys = []
        for km in re.finditer(
            r"time:\s*([-0-9.eE]+)\r?\n\s+value:\s*\{x:\s*([-0-9.eE]+),\s*y:\s*([-0-9.eE]+),\s*z:\s*([-0-9.eE]+),\s*w:\s*([-0-9.eE]+)\}",
            blk,
        ):
            t = float(km.group(1))
            qx, qy, qz, qw = float(km.group(2)), float(km.group(3)), float(km.group(4)), float(km.group(5))
            # ZXY / XYZ approximate Euler degrees (Z is primary 2D rotation)
            sinr = 2.0 * (qw * qx + qy * qz)
            cosr = 1.0 - 2.0 * (qx * qx + qy * qy)
            rx = math.degrees(math.atan2(sinr, cosr))
            sinp = max(-1.0, min(1.0, 2.0 * (qw * qy - qz * qx)))
            ry = math.degrees(math.asin(sinp))
            siny = 2.0 * (qw * qz + qx * qy)
            cosy = 1.0 - 2.0 * (qy * qy + qz * qz)
            rz = math.degrees(math.atan2(siny, cosy))
            keys.append(
                {
                    "t": round(t, 5),
                    "x": round(rx, 4),
                    "y": round(ry, 4),
                    "z": round(rz, 4),
                }
            )
        if keys:
            curves.append({"path": path, "keys": keys})
    return curves


def parse_float_curves(section_text: str) -> list[dict]:
    curves: list[dict] = []
    if not section_text or section_text.strip() == "[]":
        return curves
    blocks = CURVE_SPLIT_RE.split("\n" + section_text)
    for blk in blocks[1:]:
        path_m = re.search(r"^\s+path:\s*(.*)$", blk, re.MULTILINE)
        attr_m = re.search(r"^\s+attribute:\s*(.*)$", blk, re.MULTILINE)
        path = path_m.group(1).strip() if path_m else ""
        attr = attr_m.group(1).strip() if attr_m else ""
        keys = []
        for km in re.finditer(r"time:\s*([-0-9.eE]+)\r?\n\s+value:\s*([-0-9.eE]+)", blk):
            keys.append(
                {
                    "t": round(float(km.group(1)), 5),
                    "v": round(float(km.group(2)), 5),
                }
            )
        if keys:
            curves.append({"path": path, "attribute": attr, "keys": keys})
    return curves


def parse_anim_clip(anim_path: Path, subpath: str) -> dict:
    txt = anim_path.read_text(encoding="utf-8", errors="ignore")
    name_m = re.search(r"^\s+m_Name:\s*(.+)$", txt, re.MULTILINE)
    sr_m = re.search(r"^\s+m_SampleRate:\s*([0-9.]+)", txt, re.MULTILINE)
    stop_m = re.search(r"^\s+m_StopTime:\s*([0-9.]+)", txt, re.MULTILINE)
    loop_m = re.search(r"^\s+m_LoopTime:\s*(\d+)", txt, re.MULTILINE)

    rot_sec = extract_yaml_section(txt, "m_RotationCurves", ["m_CompressedRotationCurves", "m_EulerCurves", "m_PositionCurves"])
    euler_sec = extract_yaml_section(txt, "m_EulerCurves", ["m_PositionCurves", "m_ScaleCurves", "m_FloatCurves"])
    pos_sec = extract_yaml_section(txt, "m_PositionCurves", ["m_ScaleCurves", "m_FloatCurves", "m_PPtrCurves"])
    scale_sec = extract_yaml_section(txt, "m_ScaleCurves", ["m_FloatCurves", "m_PPtrCurves", "m_SampleRate"])
    float_sec = extract_yaml_section(txt, "m_FloatCurves", ["m_PPtrCurves", "m_SampleRate"])

    euler_curves = parse_vec3_curves(euler_sec)
    if not euler_curves:
        euler_curves = parse_quat_to_euler_curves(rot_sec)

    return {
        "name": name_m.group(1).strip() if name_m else anim_path.stem,
        "subpath": subpath,
        "sampleRate": float(sr_m.group(1)) if sr_m else 60.0,
        "stopTime": round(float(stop_m.group(1)), 5) if stop_m else 1.0,
        "loopTime": (int(loop_m.group(1)) == 1) if loop_m else False,
        "positionCurves": parse_vec3_curves(pos_sec),
        "eulerCurves": euler_curves,
        "scaleCurves": parse_vec3_curves(scale_sec),
        "floatCurves": parse_float_curves(float_sec),
    }


def main() -> int:
    print("============================================================")
    print("  MVZ2 Unity -> HeapsPort Ch2-Ch7 Boss Animation Exporter")
    print("============================================================")

    boss_anims: dict[str, dict[str, dict]] = {}
    total_clips = 0
    total_pos = 0
    total_euler = 0
    total_scale = 0
    total_float = 0
    empty_clips = []

    for boss_id in TARGET_BOSSES:
        bdir = BOSS_ANIM_ROOT / boss_id
        if not bdir.exists():
            print(f"  [WARN] Missing directory: {bdir}")
            continue
        clips_map: dict[str, dict] = {}
        for af in sorted(bdir.rglob("*.anim")):
            subpath = af.relative_to(bdir).with_suffix("").as_posix()
            clip = parse_anim_clip(af, subpath)
            key = af.stem if af.stem not in clips_map else subpath
            clips_map[key] = clip
            total_clips += 1
            np = len(clip["positionCurves"])
            ne = len(clip["eulerCurves"])
            ns = len(clip["scaleCurves"])
            nf = len(clip["floatCurves"])
            total_pos += np
            total_euler += ne
            total_scale += ns
            total_float += nf
            if np + ne + ns + nf == 0:
                empty_clips.append(f"{boss_id}/{key}")
        boss_anims[boss_id] = clips_map
        print(f"  {boss_id:16s}: {len(clips_map):3d} clips")

    EXPORT_DIR.mkdir(parents=True, exist_ok=True)
    out_path = EXPORT_DIR / "boss_anims.json"
    tmp_path = EXPORT_DIR / "boss_anims.json.tmp"
    # Compact-ish JSON (no huge whitespace bloat, still clean UTF-8 valid JSON)
    tmp_path.write_text(json.dumps(boss_anims, separators=(",", ":"), ensure_ascii=False), encoding="utf-8")
    os.replace(tmp_path, out_path)

    size_kb = out_path.stat().st_size // 1024
    print(f"\nExported {total_clips} clips across {len(boss_anims)} bosses -> res/exported/boss_anims.json ({size_kb} KB)")
    print(f"  Total curves: pos={total_pos}, euler={total_euler}, scale={total_scale}, float={total_float}")
    print(f"  Zero-curve (rest/empty) clips: {len(empty_clips)} {empty_clips[:10]}")
    print("DONE!")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
