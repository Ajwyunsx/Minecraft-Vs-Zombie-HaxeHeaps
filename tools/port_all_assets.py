#!/usr/bin/env python3
"""
MVZ2 Unity -> HeapsPort Full 1:1 Asset Porter (release-0.7)

Idempotent, Python 3 stdlib-only asset porting pipeline:
1. Copies all missing Unity XML metas (Assets/GameContent/Assets/mvz2/metas -> HeapsPort/res/metas)
2. Copies all missing Unity sprites (Assets/GameContent/Assets/mvz2/sprites -> HeapsPort/res/sprites)
   preserving exact Unity subpaths (zero basename collisions, 1:1 match with Unity XML sprite paths)
   and exports ALL sprite sheet slices & Unity-accurate pivots (respecting SpriteAlignment 0..9)
   into HeapsPort/res/exported/sprites_extra.json (identical schema to sprites.json).
3. Exports Unity mapmodels/*.prefab (node/pin positions & sprites) into HeapsPort/res/exported/mapmodels.json.
4. Copies all missing Unity music -> HeapsPort/res/audio/music/ and SFX -> HeapsPort/res/audio/sfx/
   (stripping `init/` prefix so `mvz2:mainmenu` and `mvz2:click` resolve 1:1, preserving all other subpaths).
5. Scans EVERY copied WAV and every non-protected WAV under HeapsPort/res/audio/, automatically converting
   any 32-bit IEEE float (fmt=3), 24-bit/32-bit/8-bit PCM, WAVE_FORMAT_EXTENSIBLE, or non-canonical chunk
   WAV into clean canonical 16-bit PCM (fmt=1, bits=16) so Heaps OpenAL never crashes or plays silence.
6. Verifies zero corrupt XMLs, images, JSONs, OGGs, MP3s, or WAVs.

STRICT SAFETY GUARDS:
- Never modifies anything under Assets/ (read-only).
- Never edits any .hx file or existing exported/sprites.json / characters.json.
- Never overwrites already-existing metas, sprites, or valid audio files (idempotent).
- Strictly skips Wave 1 Boss protected files:
  gun_shot.wav, shell_case_drop.wav, rain.ogg, frankenstein*, bullet.png, missile.png, thunder_bolt.png, rain.png.
"""

from __future__ import annotations

import array
import json
import os
import re
import shutil
import struct
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
ASSETS_DIR = ROOT / "Assets"
MVZ2_DIR = ASSETS_DIR / "GameContent" / "Assets" / "mvz2"
PORT_DIR = ROOT / "HeapsPort"
RES_DIR = PORT_DIR / "res"
EXPORT_DIR = RES_DIR / "exported"

# Wave 1 Boss files strictly owned by @visual-fixer — NEVER overwrite/touch under HeapsPort/res/!
PROTECTED_EXACT_NAMES = {
    "gun_shot.wav",
    "shell_case_drop.wav",
    "rain.ogg",
    "bullet.png",
    "missile.png",
    "thunder_bolt.png",
    "rain.png",
    "frankenstein_laugh.wav",
    "frankenstein_steel_laugh.wav",
    "frankenstein_jump_trail.png",
    "frankenstein_progress_back.png",
    "frankenstein_progress_bar.png",
}

PROTECTED_EXACT_RELS = {
    "entity/boss/frankenstein.png",
    "entity/frankenstein.png",
}

# Unity SpriteAlignment enum -> (pivotX, pivotY) in Unity bottom-left UV coordinates
UNITY_ALIGNMENT_PIVOT = {
    0: (0.5, 0.5),  # Center
    1: (0.0, 1.0),  # TopLeft
    2: (0.5, 1.0),  # TopCenter
    3: (1.0, 1.0),  # TopRight
    4: (0.0, 0.5),  # LeftCenter
    5: (1.0, 0.5),  # RightCenter
    6: (0.0, 0.0),  # BottomLeft
    7: (0.5, 0.0),  # BottomCenter
    8: (1.0, 0.0),  # BottomRight
}


def is_protected_wave1(path_or_rel: str | Path) -> bool:
    rel_norm = Path(path_or_rel).as_posix().lower()
    name = Path(path_or_rel).name.lower()
    if name in PROTECTED_EXACT_NAMES:
        return True
    if rel_norm in PROTECTED_EXACT_RELS:
        return True
    return False


def read_image_size(img_path: Path) -> tuple[int, int]:
    data = img_path.read_bytes()
    if len(data) >= 24 and data[:8] == b"\x89PNG\r\n\x1a\n":
        w, h = struct.unpack(">II", data[16:24])
        return w, h
    if len(data) >= 4 and data[:2] == b"\xff\xd8":
        i = 2
        while i + 9 < len(data):
            if data[i] != 0xFF:
                break
            marker = data[i + 1]
            if marker in (0xC0, 0xC1, 0xC2):
                h, w = struct.unpack(">HH", data[i + 5 : i + 9])
                return w, h
            if marker in (0xD8, 0xD9):
                i += 2
                continue
            seg_len = struct.unpack(">H", data[i + 2 : i + 4])[0]
            i += 2 + seg_len
    return 0, 0


SLICE_RE = re.compile(
    r"name:\s*([^\r\n]+)\r?\n"
    r"\s+rect:[\s\S]*?"
    r"x:\s*([-0-9.eE]+)\r?\n"
    r"\s+y:\s*([-0-9.eE]+)\r?\n"
    r"\s+width:\s*([-0-9.eE]+)\r?\n"
    r"\s+height:\s*([-0-9.eE]+)\r?\n"
    r"\s+alignment:\s*(\d+)\r?\n"
    r"\s+pivot:\s*\{x:\s*([-0-9.eE]+),\s*y:\s*([-0-9.eE]+)\}"
    r"(?:[\s\S]*?internalID:\s*(-?\d+))?",
    re.MULTILINE,
)


def parse_sprite_meta(meta_path: Path, img_path: Path) -> dict:
    """
    Parse Unity .png.meta / .jpg.meta into the exact same JSON schema as sprites.json:
      { guid, width, height, ppu, fileIds, slices: [{name, x, y, w, h, pivotX, pivotY}] }
    Converts Unity bottom-left Y and bottom-up pivotY to Heaps top-left Y and top-down pivotY,
    honoring Unity's SpriteAlignment (0..8 preset, 9 = custom pivot).
    """
    txt = meta_path.read_text(encoding="utf-8", errors="ignore")
    w, h = read_image_size(img_path)
    ppu_m = re.search(r"spritePixelsToUnits:\s*([0-9.]+)", txt)
    ppu = float(ppu_m.group(1)) if ppu_m else 100.0
    guid_m = re.search(r"guid:\s*([0-9a-fA-F]+)", txt)
    guid = guid_m.group(1) if guid_m else ""

    file_id_map: dict[str, str] = {}
    for m in re.finditer(r"213:\s*(-?\d+)\s*\r?\n\s*second:\s*([^\r\n]+)", txt):
        file_id_map[m.group(1)] = m.group(2).strip()
    for m in re.finditer(r"^\s*(213\d+):\s*([^\r\n]+)", txt, re.MULTILINE):
        file_id_map[m.group(1)] = m.group(2).strip()

    slices: list[dict] = []
    # Split sprites: section per slice entry so optional internalID never bleeds across slices
    sprites_idx = txt.find("sprites:")
    sprites_block = txt[sprites_idx:] if sprites_idx != -1 else txt
    slice_blocks = re.split(r"\r?\n\s*-\s+serializedVersion:\s*\d+\r?\n", sprites_block)
    for blk in slice_blocks[1:] if len(slice_blocks) > 1 else [sprites_block]:
        m = SLICE_RE.search(blk)
        if not m:
            continue
        name = m.group(1).strip()
        ux = float(m.group(2))
        uy = float(m.group(3))
        rw = float(m.group(4))
        rh = float(m.group(5))
        align = int(m.group(6))
        if align in UNITY_ALIGNMENT_PIVOT:
            px, py = UNITY_ALIGNMENT_PIVOT[align]
        else:
            px = float(m.group(7))
            py = float(m.group(8))
        internal_id = m.group(9)
        if internal_id:
            file_id_map[internal_id] = name
        heaps_y = max(0.0, h - uy - rh)
        slices.append(
            {
                "name": name,
                "x": round(ux, 2),
                "y": round(heaps_y, 2),
                "w": round(rw, 2),
                "h": round(rh, 2),
                "pivotX": round(px, 4),
                "pivotY": round(1.0 - py, 4),
            }
        )

    if not slices and w > 0 and h > 0:
        al_m = re.search(r"^\s+alignment:\s*(\d+)", txt, re.MULTILINE)
        piv_m = re.search(r"spritePivot:\s*\{x:\s*([-0-9.eE]+),\s*y:\s*([-0-9.eE]+)\}", txt)
        align = int(al_m.group(1)) if al_m else 9
        if align in UNITY_ALIGNMENT_PIVOT:
            px, py = UNITY_ALIGNMENT_PIVOT[align]
        elif piv_m:
            px, py = float(piv_m.group(1)), float(piv_m.group(2))
        else:
            px, py = 0.5, 0.5
        slices.append(
            {
                "name": img_path.stem,
                "x": 0.0,
                "y": 0.0,
                "w": float(w),
                "h": float(h),
                "pivotX": round(px, 4),
                "pivotY": round(1.0 - py, 4),
            }
        )

    return {
        "guid": guid,
        "width": w,
        "height": h,
        "ppu": ppu,
        "fileIds": file_id_map,
        "slices": slices,
    }


def port_metas() -> dict:
    src_root = MVZ2_DIR / "metas"
    dst_root = RES_DIR / "metas"
    copied = []
    existed = 0
    for src in sorted(src_root.rglob("*.xml")):
        rel = src.relative_to(src_root)
        dst = dst_root / rel
        if dst.exists():
            existed += 1
            continue
        dst.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(src, dst)
        copied.append(rel.as_posix())
    return {"copied": len(copied), "existed": existed, "copied_files": copied}


def port_sprites_and_export_extra() -> dict:
    src_root = MVZ2_DIR / "sprites"
    dst_root = RES_DIR / "sprites"
    sprites_json_path = EXPORT_DIR / "sprites.json"
    existing_manifest_keys: set[str] = set()
    if sprites_json_path.exists():
        existing_manifest_keys = set(json.loads(sprites_json_path.read_text(encoding="utf-8")).keys())

    copied = 0
    existed = 0
    skipped_protected = []
    extra_manifest: dict[str, dict] = {}
    guid_to_rel: dict[str, str] = {}

    for src in sorted(src_root.rglob("*")):
        if not src.is_file() or src.name.endswith(".meta"):
            continue
        if src.suffix.lower() not in (".png", ".jpg", ".jpeg"):
            continue
        rel = src.relative_to(src_root).as_posix()
        meta = Path(str(src) + ".meta")

        # Index GUID for mapmodels export regardless of copy status
        if meta.exists():
            head = meta.read_text(encoding="utf-8", errors="ignore")[:400]
            gm = re.search(r"guid:\s*([0-9a-fA-F]+)", head)
            if gm:
                guid_to_rel[gm.group(1)] = rel

        if is_protected_wave1(rel):
            skipped_protected.append(rel)
            continue

        dst = dst_root / rel
        if not dst.exists():
            dst.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(src, dst)
            copied += 1
        else:
            existed += 1

        # Export slice metadata to sprites_extra.json for all non-protected sprites
        # not already present in sprites.json (skip characters/ which live in characters.json)
        if meta.exists() and rel not in existing_manifest_keys and not rel.startswith("characters/"):
            extra_manifest[rel] = parse_sprite_meta(meta, src)

    # Also ensure flattened aliases exist for UI files (WorldMapUI map backgrounds + ghast enemy icon)
    flat_aliases = [
        ("map/dream/nightmare.png", "map/nightmare.png"),
        ("map/ship/ship.png", "map/ship.png"),
        ("entity/enemy/ghast.png", "entity/ghast.png"),
    ]
    for src_rel, dst_rel in flat_aliases:
        src = src_root / src_rel
        dst = dst_root / dst_rel
        if src.exists() and not dst.exists():
            dst.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(src, dst)
            copied += 1
        meta = Path(str(src) + ".meta")
        if src.exists() and meta.exists() and dst_rel not in existing_manifest_keys:
            extra_manifest[dst_rel] = parse_sprite_meta(meta, src)

    EXPORT_DIR.mkdir(parents=True, exist_ok=True)
    extra_path = EXPORT_DIR / "sprites_extra.json"
    tmp_path = EXPORT_DIR / "sprites_extra.json.tmp"
    tmp_path.write_text(json.dumps(extra_manifest, indent=2, ensure_ascii=False), encoding="utf-8")
    os.replace(tmp_path, extra_path)

    total_slices = sum(len(v["slices"]) for v in extra_manifest.values())
    multi_sheets = sum(1 for v in extra_manifest.values() if len(v["slices"]) > 1)

    return {
        "copied": copied,
        "existed": existed,
        "skipped_protected": skipped_protected,
        "exported_sheets": len(extra_manifest),
        "exported_multi_sheets": multi_sheets,
        "exported_slices": total_slices,
        "guid_to_rel": guid_to_rel,
    }


def export_mapmodels(guid_to_rel: dict[str, str]) -> dict:
    """Export Unity mapmodels/*.prefab (backgrounds + stage buttons + pins + pickups) to exported/mapmodels.json."""
    src_root = MVZ2_DIR / "mapmodels"
    out: dict[str, dict] = {}
    for pf in sorted(src_root.glob("*.prefab")):
        txt = pf.read_text(encoding="utf-8", errors="ignore")
        docs = re.split(r"^--- !u!(\d+) &(-?\d+).*$", txt, flags=re.MULTILINE)
        game_objects: dict[str, str] = {}
        transforms: dict[str, dict] = {}
        sprite_renderers: dict[str, dict] = {}
        instances: list[dict] = []

        i = 1
        while i + 2 < len(docs):
            cid, fid, body = docs[i], docs[i + 1], docs[i + 2]
            i += 3
            if cid == "1":
                nm = re.search(r"^\s+m_Name:\s*(.*)$", body, re.MULTILINE)
                game_objects[fid] = nm.group(1).strip() if nm else ""
            elif cid == "4":
                go_m = re.search(r"m_GameObject:\s*\{fileID:\s*(-?\d+)", body)
                pos_m = re.search(
                    r"m_LocalPosition:\s*\{x:\s*([-0-9.eE]+),\s*y:\s*([-0-9.eE]+),\s*z:\s*([-0-9.eE]+)\}",
                    body,
                )
                if go_m:
                    transforms[go_m.group(1)] = {
                        "pos": [
                            round(float(pos_m.group(1)), 4),
                            round(float(pos_m.group(2)), 4),
                            round(float(pos_m.group(3)), 4),
                        ]
                        if pos_m
                        else [0.0, 0.0, 0.0]
                    }
            elif cid == "212":
                go_m = re.search(r"m_GameObject:\s*\{fileID:\s*(-?\d+)", body)
                spr_m = re.search(r"m_Sprite:\s*\{fileID:\s*(-?\d+)(?:,\s*guid:\s*([0-9a-fA-F]+))?", body)
                ord_m = re.search(r"m_SortingOrder:\s*(-?\d+)", body)
                if go_m and spr_m and spr_m.group(2):
                    sprite_renderers[go_m.group(1)] = {
                        "sprite": guid_to_rel.get(spr_m.group(2), ""),
                        "sortingOrder": int(ord_m.group(1)) if ord_m else 0,
                    }
            elif cid == "1001":
                # Parse PrefabInstance modification entries
                inst: dict = {"name": "", "pos": [0.0, 0.0, 0.0]}
                for mm in re.finditer(
                    r"propertyPath:\s*([^\r\n]+)\r?\n\s+value:\s*([^\r\n]*)\r?\n\s+objectReference:\s*\{([^\r\n]*)\}",
                    body,
                ):
                    key = mm.group(1).strip()
                    val = mm.group(2).strip()
                    obj = mm.group(3).strip()
                    if key == "m_Name" and val:
                        inst["name"] = val
                    elif key == "m_LocalPosition.x":
                        inst["pos"][0] = round(float(val), 4)
                    elif key == "m_LocalPosition.y":
                        inst["pos"][1] = round(float(val), 4)
                    elif key == "m_LocalPosition.z":
                        inst["pos"][2] = round(float(val), 4)
                    elif key == "definitionID.path" and val:
                        inst["definitionId"] = val
                    elif key == "unlockGroup.path" and val:
                        inst["unlockGroup"] = val
                    elif key == "index" and val:
                        try:
                            inst["index"] = int(val)
                        except ValueError:
                            pass
                    elif key == "m_Sprite":
                        gm = re.search(r"guid:\s*([0-9a-fA-F]+)", obj)
                        if gm and gm.group(1) in guid_to_rel:
                            inst["sprite"] = guid_to_rel[gm.group(1)]
                if inst["name"] or "definitionId" in inst or "unlockGroup" in inst:
                    instances.append(inst)

        sprites_list = []
        for go_id, sr in sprite_renderers.items():
            sprites_list.append(
                {
                    "name": game_objects.get(go_id, ""),
                    "pos": transforms.get(go_id, {}).get("pos", [0.0, 0.0, 0.0]),
                    "sprite": sr["sprite"],
                    "sortingOrder": sr["sortingOrder"],
                }
            )
        out[pf.stem] = {"sprites": sprites_list, "instances": instances}

    dst = EXPORT_DIR / "mapmodels.json"
    tmp = EXPORT_DIR / "mapmodels.json.tmp"
    tmp.write_text(json.dumps(out, indent=2, ensure_ascii=False), encoding="utf-8")
    os.replace(tmp, dst)
    return {"mapmodels_exported": len(out)}


def inspect_wav_heaps_compat(path: Path) -> tuple[bool, str, dict]:
    """
    Check if a WAV file is 100% compatible with Heaps format.wav.Reader + WavData:
    - Canonical PCM16 (fmt=1, bits=16)
    - No unsupported chunks before 'fmt '
    - No odd-length chunks before 'data' (format.wav.Reader skips padding!)
    - Data length matches remaining bytes
    """
    data = path.read_bytes()
    if len(data) < 44 or data[:4] != b"RIFF" or data[8:12] != b"WAVE":
        return False, "not RIFF/WAVE", {}

    # First check strict Heaps Reader compatibility
    heaps_ok = True
    heaps_reason = "OK"
    pos = 12
    fmt_info = {}
    fmt_found = False
    while pos + 4 <= len(data):
        cid = data[pos : pos + 4]
        pos += 4
        if cid == b"fmt ":
            fmt_found = True
            break
        if pos + 4 > len(data):
            heaps_ok = False
            heaps_reason = "truncated pre-fmt"
            break
        clen = struct.unpack_from("<I", data, pos)[0]
        pos += 4 + clen
        if cid not in (b"JUNK", b"bext"):
            heaps_ok = False
            heaps_reason = f"unsupported pre-fmt chunk {cid!r}"
            break

    if not fmt_found:
        return False, heaps_reason if not heaps_ok else "no fmt chunk", {}

    if pos + 20 > len(data):
        return False, "truncated fmt chunk", {}
    fmtlen = struct.unpack_from("<I", data, pos)[0]
    pos += 4
    afmt, ch, sr, br, ba, bps = struct.unpack_from("<HHIIHH", data, pos)
    fmt_info = {"fmt": afmt, "channels": ch, "sample_rate": sr, "bits": bps}
    pos += fmtlen

    if afmt != 1 or bps != 16:
        return False, f"non-pcm16 (fmt={afmt}, bits={bps})", fmt_info

    data_found = False
    while pos + 4 <= len(data):
        cid = data[pos : pos + 4]
        pos += 4
        if cid == b"data":
            data_found = True
            break
        if pos + 4 > len(data):
            return False, "truncated chunk before data", fmt_info
        clen = struct.unpack_from("<I", data, pos)[0]
        if clen & 1:
            return False, f"odd-length chunk {cid!r} before data", fmt_info
        pos += 4 + clen

    if not data_found or pos + 4 > len(data):
        return False, "no data chunk", fmt_info
    dlen = struct.unpack_from("<I", data, pos)[0]
    pos += 4
    if pos + dlen > len(data):
        return False, f"truncated data ({len(data) - pos} < {dlen})", fmt_info
    return True, "OK", fmt_info


def convert_wav_to_pcm16(src_path: Path, dst_path: Path) -> str:
    """
    Parse any standard uncompressed WAV (8/16/24/32-bit PCM, 32/64-bit IEEE float,
    or WAVE_FORMAT_EXTENSIBLE) and write a clean canonical 16-bit PCM WAV (fmt=1, bits=16).
    """
    raw = src_path.read_bytes()
    if len(raw) < 12 or raw[:4] != b"RIFF" or raw[8:12] != b"WAVE":
        raise ValueError(f"Not a RIFF/WAVE file: {src_path}")

    pos = 12
    fmt_chunk = None
    data_bytes = None
    while pos + 8 <= len(raw):
        cid = raw[pos : pos + 4]
        csize = struct.unpack_from("<I", raw, pos + 4)[0]
        pos += 8
        chunk_end = min(len(raw), pos + csize)
        if cid == b"fmt ":
            fmt_chunk = raw[pos:chunk_end]
        elif cid == b"data":
            data_bytes = raw[pos:chunk_end]
        pos += csize + (csize & 1)

    if fmt_chunk is None or len(fmt_chunk) < 16 or data_bytes is None:
        raise ValueError(f"Missing fmt or data chunk in {src_path}")

    afmt, channels, sample_rate, _byte_rate, _block_align, bits = struct.unpack_from("<HHIIHH", fmt_chunk, 0)
    if afmt == 0xFFFE and len(fmt_chunk) >= 40:
        # WAVE_FORMAT_EXTENSIBLE: real format tag is first 2 bytes of SubFormat GUID at offset 24
        afmt = struct.unpack_from("<H", fmt_chunk, 24)[0]

    src_desc = f"fmt={afmt},bits={bits}"
    pcm_chunks: list[bytes] = []

    if afmt == 3 and bits == 32:
        # 32-bit IEEE float -> 16-bit signed PCM (chunked for low peak RAM + high speed)
        usable = (len(data_bytes) // 4) * 4
        chunk_bytes = 262144 * 4  # 1 MB per chunk
        for off in range(0, usable, chunk_bytes):
            farr = array.array("f")
            farr.frombytes(data_bytes[off : min(usable, off + chunk_bytes)])
            if sys.byteorder != "little":
                farr.byteswap()
            iarr = array.array(
                "h",
                (
                    0
                    if v != v
                    else (32767 if v >= 1.0 else (-32767 if v <= -1.0 else int(v * 32767.0)))
                    for v in farr
                ),
            )
            if sys.byteorder != "little":
                iarr.byteswap()
            pcm_chunks.append(iarr.tobytes())
    elif afmt == 3 and bits == 64:
        usable = (len(data_bytes) // 8) * 8
        darr = array.array("d")
        darr.frombytes(data_bytes[:usable])
        if sys.byteorder != "little":
            darr.byteswap()
        iarr = array.array(
            "h",
            (
                0
                if v != v
                else (32767 if v >= 1.0 else (-32767 if v <= -1.0 else int(v * 32767.0)))
                for v in darr
            ),
        )
        if sys.byteorder != "little":
            iarr.byteswap()
        pcm_chunks.append(iarr.tobytes())
    elif afmt == 1 and bits == 24:
        usable = (len(data_bytes) // 3) * 3
        b1 = data_bytes[1:usable:3]
        b2 = data_bytes[2:usable:3]
        out_b = bytearray(len(b1) * 2)
        out_b[0::2] = b1
        out_b[1::2] = b2
        pcm_chunks.append(bytes(out_b))
    elif afmt == 1 and bits == 32:
        usable = (len(data_bytes) // 4) * 4
        sarr = array.array("i")
        sarr.frombytes(data_bytes[:usable])
        if sys.byteorder != "little":
            sarr.byteswap()
        iarr = array.array("h", (v >> 16 for v in sarr))
        if sys.byteorder != "little":
            iarr.byteswap()
        pcm_chunks.append(iarr.tobytes())
    elif afmt == 1 and bits == 8:
        iarr = array.array("h", ((b - 128) << 8 for b in data_bytes))
        if sys.byteorder != "little":
            iarr.byteswap()
        pcm_chunks.append(iarr.tobytes())
    elif afmt == 1 and bits == 16:
        # Rewrite with clean canonical header & exact frame alignment
        frame_bytes = channels * 2
        usable = (len(data_bytes) // frame_bytes) * frame_bytes
        pcm_chunks.append(data_bytes[:usable])
    else:
        raise ValueError(f"Unsupported WAV encoding {src_desc} in {src_path}")

    pcm_data = b"".join(pcm_chunks)
    # Ensure complete sample frames
    frame_bytes = channels * 2
    if len(pcm_data) % frame_bytes != 0:
        pcm_data = pcm_data[: (len(pcm_data) // frame_bytes) * frame_bytes]

    byte_rate = sample_rate * channels * 2
    block_align = channels * 2
    header = (
        b"RIFF"
        + struct.pack("<I", 36 + len(pcm_data))
        + b"WAVE"
        + b"fmt "
        + struct.pack("<IHHIIHH", 16, 1, channels, sample_rate, byte_rate, block_align, 16)
        + b"data"
        + struct.pack("<I", len(pcm_data))
    )

    dst_path.parent.mkdir(parents=True, exist_ok=True)
    tmp_path = dst_path.with_suffix(dst_path.suffix + ".tmp")
    with open(tmp_path, "wb") as f:
        f.write(header)
        f.write(pcm_data)
    os.replace(tmp_path, dst_path)
    return src_desc


def port_audio_and_convert_wavs() -> dict:
    music_src = MVZ2_DIR / "music"
    music_dst = RES_DIR / "audio" / "music"
    sfx_src = MVZ2_DIR / "sounds"
    sfx_dst = RES_DIR / "audio" / "sfx"

    music_copied = 0
    music_existed = 0
    sfx_copied = 0
    sfx_existed = 0
    skipped_protected: list[str] = []
    converted_wavs: list[tuple[str, str]] = []

    def copy_or_convert(src: Path, dst: Path, rel_label: str) -> bool:
        """Returns True if newly copied/converted, False if already existed."""
        if dst.exists():
            return False
        dst.parent.mkdir(parents=True, exist_ok=True)
        if src.suffix.lower() == ".wav":
            ok, reason, _ = inspect_wav_heaps_compat(src)
            if not ok:
                src_desc = convert_wav_to_pcm16(src, dst)
                converted_wavs.append((rel_label, f"{src_desc} -> fmt=1,bits=16 ({reason})"))
                return True
        shutil.copy2(src, dst)
        return True

    # 1. Music (strip leading init/ so init/mainmenu.ogg -> mainmenu.ogg)
    for src in sorted(music_src.rglob("*")):
        if not src.is_file() or src.name.endswith(".meta"):
            continue
        if src.suffix.lower() not in (".wav", ".ogg", ".mp3"):
            continue
        rel = src.relative_to(music_src).as_posix()
        if rel.startswith("init/"):
            rel = rel[len("init/") :]
        if is_protected_wave1(rel):
            skipped_protected.append(f"music/{rel}")
            continue
        dst = music_dst / rel
        if copy_or_convert(src, dst, f"music/{rel}"):
            music_copied += 1
        else:
            music_existed += 1

    # 2. SFX (strip leading init/ so init/click.wav -> click.wav; preserve all other subpaths 1:1 with sounds.xml)
    for src in sorted(sfx_src.rglob("*")):
        if not src.is_file() or src.name.endswith(".meta"):
            continue
        if src.suffix.lower() not in (".wav", ".ogg", ".mp3"):
            continue
        rel = src.relative_to(sfx_src).as_posix()
        if rel.startswith("init/"):
            rel = rel[len("init/") :]
        if is_protected_wave1(rel):
            skipped_protected.append(f"sfx/{rel}")
            continue
        dst = sfx_dst / rel
        if copy_or_convert(src, dst, f"sfx/{rel}"):
            sfx_copied += 1
        else:
            sfx_existed += 1

    # 3. Safety audit & auto-convert ALL existing non-protected WAVs under HeapsPort/res/audio/
    existing_converted = 0
    for wav_path in sorted((RES_DIR / "audio").rglob("*.wav")):
        rel = wav_path.relative_to(RES_DIR / "audio").as_posix()
        if is_protected_wave1(rel):
            continue
        ok, reason, _ = inspect_wav_heaps_compat(wav_path)
        if not ok:
            src_desc = convert_wav_to_pcm16(wav_path, wav_path)
            converted_wavs.append((rel, f"existing {src_desc} -> fmt=1,bits=16 ({reason})"))
            existing_converted += 1

    return {
        "music_copied": music_copied,
        "music_existed": music_existed,
        "sfx_copied": sfx_copied,
        "sfx_existed": sfx_existed,
        "skipped_protected": skipped_protected,
        "converted_wavs": converted_wavs,
        "existing_converted": existing_converted,
    }


def verify_all_res() -> dict:
    """Verify zero corrupt XMLs, images, JSONs, WAVs (canonical PCM16), OGGs, and MP3s under HeapsPort/res/."""
    errors: list[str] = []

    xml_count = 0
    for p in sorted((RES_DIR / "metas").rglob("*.xml")):
        xml_count += 1
        try:
            ET.parse(p)
        except Exception as e:
            errors.append(f"XML corrupt: {p.relative_to(RES_DIR).as_posix()} ({e})")

    img_count = 0
    for p in sorted((RES_DIR / "sprites").rglob("*")):
        if not p.is_file():
            continue
        ext = p.suffix.lower()
        if ext not in (".png", ".jpg", ".jpeg"):
            continue
        img_count += 1
        w, h = read_image_size(p)
        b = p.read_bytes()
        if w <= 0 or h <= 0:
            errors.append(f"Image invalid dimensions: {p.relative_to(RES_DIR).as_posix()}")
        elif ext == ".png" and (b[:8] != b"\x89PNG\r\n\x1a\n" or b"IEND" not in b[-20:]):
            errors.append(f"PNG corrupt: {p.relative_to(RES_DIR).as_posix()}")
        elif ext in (".jpg", ".jpeg") and (b[:2] != b"\xff\xd8" or b[-2:] != b"\xff\xd9"):
            errors.append(f"JPG corrupt: {p.relative_to(RES_DIR).as_posix()}")

    json_count = 0
    for p in sorted(EXPORT_DIR.rglob("*.json")):
        json_count += 1
        try:
            json.loads(p.read_text(encoding="utf-8"))
        except Exception as e:
            errors.append(f"JSON corrupt: {p.relative_to(RES_DIR).as_posix()} ({e})")

    wav_count = 0
    ogg_count = 0
    mp3_count = 0
    for p in sorted((RES_DIR / "audio").rglob("*")):
        if not p.is_file():
            continue
        ext = p.suffix.lower()
        rel = p.relative_to(RES_DIR / "audio").as_posix()
        b = p.read_bytes()
        if len(b) < 4:
            errors.append(f"Audio empty/tiny: {rel}")
            continue
        if ext == ".wav":
            wav_count += 1
            ok, reason, _ = inspect_wav_heaps_compat(p)
            if not ok:
                errors.append(f"WAV incompatible: {rel} ({reason})")
        elif ext == ".ogg":
            ogg_count += 1
            if b[:4] != b"OggS":
                errors.append(f"OGG bad header: {rel}")
        elif ext == ".mp3":
            mp3_count += 1
            if b[0] not in (0xFF, ord("I")):
                errors.append(f"MP3 bad header: {rel}")

    return {
        "xml_total": xml_count,
        "img_total": img_count,
        "json_total": json_count,
        "wav_total": wav_count,
        "ogg_total": ogg_count,
        "mp3_total": mp3_count,
        "errors": errors,
    }


def main() -> int:
    print("============================================================")
    print("  MVZ2 Unity -> HeapsPort Full 1:1 Asset Porter")
    print("============================================================")

    print("\n[1/5] Porting missing XML metas...")
    m_res = port_metas()
    print(f"  Copied: {m_res['copied']} | Already existed: {m_res['existed']}")

    print("\n[2/5] Porting missing sprites & exporting res/exported/sprites_extra.json...")
    s_res = port_sprites_and_export_extra()
    print(
        f"  Copied: {s_res['copied']} | Already existed: {s_res['existed']} | "
        f"Skipped Wave-1 protected: {len(s_res['skipped_protected'])}"
    )
    print(
        f"  sprites_extra.json: {s_res['exported_sheets']} sheets "
        f"({s_res['exported_multi_sheets']} multi-slice), {s_res['exported_slices']} total slices"
    )

    print("\n[3/5] Exporting Unity mapmodels/*.prefab -> res/exported/mapmodels.json...")
    mm_res = export_mapmodels(s_res["guid_to_rel"])
    print(f"  Exported {mm_res['mapmodels_exported']} mapmodels")

    print("\n[4/5] Porting missing music & SFX + auto-converting non-PCM16 WAVs...")
    a_res = port_audio_and_convert_wavs()
    print(f"  Music copied: {a_res['music_copied']} (existed: {a_res['music_existed']})")
    print(f"  SFX copied:   {a_res['sfx_copied']} (existed: {a_res['sfx_existed']})")
    print(f"  Skipped Wave-1 protected audio: {len(a_res['skipped_protected'])}")
    print(f"  Converted WAVs -> PCM16: {len(a_res['converted_wavs'])}")
    for rel, desc in a_res["converted_wavs"]:
        print(f"    - {rel}: {desc}")

    print("\n[5/5] Verifying integrity of ALL files in HeapsPort/res/...")
    v_res = verify_all_res()
    print(
        f"  Verified: {v_res['xml_total']} XMLs | {v_res['img_total']} images | "
        f"{v_res['json_total']} JSONs | {v_res['wav_total']} WAVs (100% PCM16) | "
        f"{v_res['ogg_total']} OGGs | {v_res['mp3_total']} MP3s"
    )
    print(f"  Corrupt/incompatible files: {len(v_res['errors'])}")
    for err in v_res["errors"][:30]:
        print(f"    [ERR] {err}")

    if v_res["errors"]:
        return 1
    print("\nDONE! Zero errors.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
