#!/usr/bin/env python3
"""
MVZ2 Unity -> Heaps Asset Exporter
Parses real Unity .meta (GUID + sprite slices), .anim (AnimationClip curves),
and .prefab (Transform / SpriteRenderer / ParticleSystem / PrefabInstance overrides)
into clean JSON manifests for HeapsPort, and stages real MVZ2 FX sprites + burn noise.

Uses Python 3 standard library only (no third-party packages required).
"""

import argparse
import json
import math
import os
import re
import shutil
import struct
import zlib
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
ASSETS_DIR = ROOT / "Assets"
MVZ2_DIR = ASSETS_DIR / "GameContent" / "Assets" / "mvz2"
PORT_DIR = Path(__file__).resolve().parents[1]
EXPORT_DIR = PORT_DIR / "res" / "exported"
FX_SPRITE_DIR = PORT_DIR / "res" / "sprites" / "fx"


def read_png_size(png_path: Path):
    with open(png_path, "rb") as f:
        header = f.read(24)
        if len(header) >= 24 and header[:8] == b"\x89PNG\r\n\x1a\n":
            w, h = struct.unpack(">II", header[16:24])
            return w, h
    return 0, 0


def write_burn_noise_png(dst: Path, size: int = 128):
    """Generate a smooth tileable 2D value-noise grayscale PNG for _BurnNoise in EntityShader."""
    def hash2(ix, iy):
        n = ((ix % 16) * 374761393 + (iy % 16) * 668265263) ^ 0x5BF03635
        n = (n ^ (n >> 13)) * 1274126177
        return ((n ^ (n >> 16)) & 0xFFFF) / 65535.0

    def smooth(t):
        return t * t * (3.0 - 2.0 * t)

    def sample_octave(u, v, freq):
        fx = u * freq
        fy = v * freq
        x0 = int(math.floor(fx))
        y0 = int(math.floor(fy))
        tx = smooth(fx - x0)
        ty = smooth(fy - y0)
        v00 = hash2(x0 % freq, y0 % freq)
        v10 = hash2((x0 + 1) % freq, y0 % freq)
        v01 = hash2(x0 % freq, (y0 + 1) % freq)
        v11 = hash2((x0 + 1) % freq, (y0 + 1) % freq)
        a = v00 + (v10 - v00) * tx
        b = v01 + (v11 - v01) * tx
        return a + (b - a) * ty

    rows = bytearray()
    for y in range(size):
        rows.append(0)  # PNG filter type 0
        v = y / size
        for x in range(size):
            u = x / size
            val = (
                0.50 * sample_octave(u, v, 4)
                + 0.30 * sample_octave(u, v, 8)
                + 0.20 * sample_octave(u, v, 16)
            )
            c = max(0, min(255, int(round(val * 255))))
            rows.extend((c, c, c, 255))

    def chunk(tag: bytes, data: bytes) -> bytes:
        crc = zlib.crc32(tag + data) & 0xFFFFFFFF
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", crc)

    ihdr = struct.pack(">IIBBBBB", size, size, 8, 6, 0, 0, 0)
    idat = zlib.compress(bytes(rows), 9)
    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", idat) + chunk(b"IEND", b"")
    dst.parent.mkdir(parents=True, exist_ok=True)
    dst.write_bytes(png)


def parse_sprite_meta(meta_path: Path, png_path: Path):
    """Extract Unity sprite slices and convert Unity bottom-left Y to Heaps top-left Y."""
    txt = meta_path.read_text(encoding="utf-8", errors="ignore")
    w, h = read_png_size(png_path)
    ppu_m = re.search(r"spritePixelsToUnits:\s*([0-9.]+)", txt)
    ppu = float(ppu_m.group(1)) if ppu_m else 100.0
    guid_m = re.search(r"guid:\s*([0-9a-fA-F]+)", txt)
    guid = guid_m.group(1) if guid_m else ""

    # Map fileID -> sprite name from internalIDToNameTable or fileIDToRecycleName
    file_id_map = {}
    for m in re.finditer(r"213:\s*(-?\d+)\s*\n\s*second:\s*([^\r\n]+)", txt):
        file_id_map[m.group(1)] = m.group(2).strip()
    for m in re.finditer(r"(\d+):\s*([^\r\n]+)", txt):
        if m.group(1).startswith("213"):
            file_id_map[m.group(1)] = m.group(2).strip()

    slices = []
    pat = re.compile(
        r"name:\s*([^\r\n]+)\r?\n"
        r"\s+rect:[\s\S]*?"
        r"x:\s*([-0-9.eE]+)\r?\n"
        r"\s+y:\s*([-0-9.eE]+)\r?\n"
        r"\s+width:\s*([-0-9.eE]+)\r?\n"
        r"\s+height:\s*([-0-9.eE]+)[\s\S]*?"
        r"pivot:\s*\{x:\s*([-0-9.eE]+),\s*y:\s*([-0-9.eE]+)\}",
        re.MULTILINE,
    )
    for m in pat.finditer(txt):
        name = m.group(1).strip()
        ux = float(m.group(2))
        uy = float(m.group(3))
        rw = float(m.group(4))
        rh = float(m.group(5))
        px = float(m.group(6))
        py = float(m.group(7))
        heaps_y = max(0.0, h - uy - rh)
        slices.append({
            "name": name,
            "x": round(ux, 2),
            "y": round(heaps_y, 2),
            "w": round(rw, 2),
            "h": round(rh, 2),
            "pivotX": round(px, 4),
            "pivotY": round(1.0 - py, 4),  # Convert Unity bottom-up pivot to Heaps top-down pivot
        })

    if not slices and w > 0 and h > 0:
        piv_m = re.search(r"spritePivot:\s*\{x:\s*([-0-9.eE]+),\s*y:\s*([-0-9.eE]+)\}", txt)
        px = float(piv_m.group(1)) if piv_m else 0.5
        py = float(piv_m.group(2)) if piv_m else 0.5
        slices.append({
            "name": png_path.stem,
            "x": 0,
            "y": 0,
            "w": w,
            "h": h,
            "pivotX": round(px, 4),
            "pivotY": round(1.0 - py, 4),
        })

    return {
        "guid": guid,
        "width": w,
        "height": h,
        "ppu": ppu,
        "fileIds": file_id_map,
        "slices": slices,
    }


def build_guid_index():
    """Index GUID -> relative path under Assets for sprites & prefabs."""
    guid_to_rel = {}
    for root, _, files in os.walk(MVZ2_DIR / "sprites"):
        for fn in files:
            if fn.endswith(".png.meta"):
                p = Path(root) / fn
                head = p.read_text(encoding="utf-8", errors="ignore")[:300]
                m = re.search(r"guid:\s*([0-9a-fA-F]+)", head)
                if m:
                    rel = p.with_suffix("").relative_to(MVZ2_DIR / "sprites").as_posix()
                    guid_to_rel[m.group(1)] = rel
    return guid_to_rel


def parse_vec3_curves(section_text: str):
    """Parse m_PositionCurves / m_ScaleCurves / m_EulerCurves from a Unity .anim YAML."""
    curves = []
    if not section_text or section_text.strip() == "[]":
        return curves
    blocks = re.split(r"\r?\n  - curve:\r?\n", "\n" + section_text)
    for blk in blocks[1:]:
        path_m = re.search(r"^\s+path:\s*(.*)$", blk, re.MULTILINE)
        path = path_m.group(1).strip() if path_m else ""
        keys = []
        for km in re.finditer(
            r"time:\s*([-0-9.eE]+)\r?\n\s+value:\s*\{x:\s*([-0-9.eE]+),\s*y:\s*([-0-9.eE]+),\s*z:\s*([-0-9.eE]+)\}",
            blk,
        ):
            keys.append({
                "t": round(float(km.group(1)), 5),
                "x": round(float(km.group(2)), 5),
                "y": round(float(km.group(3)), 5),
                "z": round(float(km.group(4)), 5),
            })
        if keys:
            curves.append({"path": path, "keys": keys})
    return curves


def parse_float_curves(section_text: str):
    curves = []
    if not section_text or section_text.strip() == "[]":
        return curves
    blocks = re.split(r"\r?\n  - serializedVersion:\s*\d+\r?\n\s+curve:", "\n" + section_text)
    for blk in blocks[1:]:
        path_m = re.search(r"^\s+path:\s*(.*)$", blk, re.MULTILINE)
        attr_m = re.search(r"^\s+attribute:\s*(.*)$", blk, re.MULTILINE)
        path = path_m.group(1).strip() if path_m else ""
        attr = attr_m.group(1).strip() if attr_m else ""
        keys = []
        for km in re.finditer(r"time:\s*([-0-9.eE]+)\r?\n\s+value:\s*([-0-9.eE]+)", blk):
            keys.append({
                "t": round(float(km.group(1)), 5),
                "v": round(float(km.group(2)), 5),
            })
        if keys:
            curves.append({"path": path, "attribute": attr, "keys": keys})
    return curves


def parse_pptr_curves(section_text: str, guid_to_rel: dict):
    curves = []
    if not section_text or section_text.strip() == "[]":
        return curves
    blocks = re.split(r"\r?\n  - serializedVersion:\s*\d+\r?\n\s+curve:", "\n" + section_text)
    for blk in blocks[1:]:
        path_m = re.search(r"^\s+path:\s*(.*)$", blk, re.MULTILINE)
        attr_m = re.search(r"^\s+attribute:\s*(.*)$", blk, re.MULTILINE)
        path = path_m.group(1).strip() if path_m else ""
        attr = attr_m.group(1).strip() if attr_m else ""
        keys = []
        for km in re.finditer(
            r"time:\s*([-0-9.eE]+)\r?\n\s+value:\s*\{fileID:\s*(-?\d+)(?:,\s*guid:\s*([0-9a-fA-F]+))?",
            blk,
        ):
            guid = km.group(3) or ""
            keys.append({
                "t": round(float(km.group(1)), 5),
                "fileId": km.group(2),
                "spriteAsset": guid_to_rel.get(guid, guid),
            })
        if keys:
            curves.append({"path": path, "attribute": attr, "keys": keys})
    return curves


def extract_yaml_section(txt: str, start_key: str, next_keys):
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


def parse_anim(anim_path: Path, guid_to_rel: dict):
    txt = anim_path.read_text(encoding="utf-8", errors="ignore")
    name_m = re.search(r"^\s+m_Name:\s*(.+)$", txt, re.MULTILINE)
    sr_m = re.search(r"^\s+m_SampleRate:\s*([0-9.]+)", txt, re.MULTILINE)
    stop_m = re.search(r"^\s+m_StopTime:\s*([0-9.]+)", txt, re.MULTILINE)
    loop_m = re.search(r"^\s+m_LoopTime:\s*(\d+)", txt, re.MULTILINE)

    euler_sec = extract_yaml_section(txt, "m_EulerCurves", ["m_PositionCurves", "m_ScaleCurves", "m_FloatCurves"])
    pos_sec = extract_yaml_section(txt, "m_PositionCurves", ["m_ScaleCurves", "m_FloatCurves", "m_PPtrCurves"])
    scale_sec = extract_yaml_section(txt, "m_ScaleCurves", ["m_FloatCurves", "m_PPtrCurves", "m_SampleRate"])
    float_sec = extract_yaml_section(txt, "m_FloatCurves", ["m_PPtrCurves", "m_SampleRate"])
    pptr_sec = extract_yaml_section(txt, "m_PPtrCurves", ["m_SampleRate", "m_WrapMode"])

    return {
        "name": name_m.group(1).strip() if name_m else anim_path.stem,
        "sampleRate": float(sr_m.group(1)) if sr_m else 60.0,
        "stopTime": float(stop_m.group(1)) if stop_m else 1.0,
        "loopTime": (int(loop_m.group(1)) == 1) if loop_m else False,
        "positionCurves": parse_vec3_curves(pos_sec),
        "eulerCurves": parse_vec3_curves(euler_sec),
        "scaleCurves": parse_vec3_curves(scale_sec),
        "floatCurves": parse_float_curves(float_sec),
        "spriteCurves": parse_pptr_curves(pptr_sec, guid_to_rel),
    }


def parse_prefab(prefab_path: Path, guid_to_rel: dict):
    """Parse Unity YAML .prefab into Transform tree + SpriteRenderers + ParticleSystems."""
    txt = prefab_path.read_text(encoding="utf-8", errors="ignore")
    docs = re.split(r"^--- !u!(\d+) &(-?\d+).*$", txt, flags=re.MULTILINE)

    game_objects = {}
    transforms = {}
    sprite_renderers = {}
    particle_overrides = []

    i = 1
    while i + 2 < len(docs):
        class_id = docs[i]
        file_id = docs[i + 1]
        body = docs[i + 2]
        i += 3

        if class_id == "1":  # GameObject
            nm = re.search(r"^\s+m_Name:\s*(.*)$", body, re.MULTILINE)
            act = re.search(r"^\s+m_IsActive:\s*(\d+)", body, re.MULTILINE)
            game_objects[file_id] = {
                "name": nm.group(1).strip() if nm else "",
                "active": (int(act.group(1)) == 1) if act else True,
            }
        elif class_id == "4":  # Transform
            go_m = re.search(r"m_GameObject:\s*\{fileID:\s*(-?\d+)", body)
            pos_m = re.search(r"m_LocalPosition:\s*\{x:\s*([-0-9.eE]+),\s*y:\s*([-0-9.eE]+),\s*z:\s*([-0-9.eE]+)\}", body)
            scl_m = re.search(r"m_LocalScale:\s*\{x:\s*([-0-9.eE]+),\s*y:\s*([-0-9.eE]+),\s*z:\s*([-0-9.eE]+)\}", body)
            eul_m = re.search(r"m_LocalEulerAnglesHint:\s*\{x:\s*([-0-9.eE]+),\s*y:\s*([-0-9.eE]+),\s*z:\s*([-0-9.eE]+)\}", body)
            fat_m = re.search(r"m_Father:\s*\{fileID:\s*(-?\d+)", body)
            transforms[file_id] = {
                "goId": go_m.group(1) if go_m else "0",
                "father": fat_m.group(1) if fat_m else "0",
                "pos": [float(pos_m.group(1)), float(pos_m.group(2)), float(pos_m.group(3))] if pos_m else [0, 0, 0],
                "scale": [float(scl_m.group(1)), float(scl_m.group(2)), float(scl_m.group(3))] if scl_m else [1, 1, 1],
                "eulerZ": float(eul_m.group(3)) if eul_m else 0.0,
            }
        elif class_id == "212":  # SpriteRenderer
            go_m = re.search(r"m_GameObject:\s*\{fileID:\s*(-?\d+)", body)
            spr_m = re.search(r"m_Sprite:\s*\{fileID:\s*(-?\d+)(?:,\s*guid:\s*([0-9a-fA-F]+))?", body)
            ord_m = re.search(r"m_SortingOrder:\s*(-?\d+)", body)
            col_m = re.search(r"m_Color:\s*\{r:\s*([-0-9.eE]+),\s*g:\s*([-0-9.eE]+),\s*b:\s*([-0-9.eE]+),\s*a:\s*([-0-9.eE]+)\}", body)
            if go_m:
                guid = (spr_m.group(2) if spr_m and spr_m.group(2) else "")
                sprite_renderers[go_m.group(1)] = {
                    "spriteAsset": guid_to_rel.get(guid, ""),
                    "fileId": spr_m.group(1) if spr_m else "0",
                    "sortingOrder": int(ord_m.group(1)) if ord_m else 0,
                    "color": [float(col_m.group(k)) for k in (1, 2, 3, 4)] if col_m else [1, 1, 1, 1],
                }
        elif class_id == "1001":  # PrefabInstance (ParticleSystem overrides etc.)
            props = {}
            for pm in re.finditer(r"propertyPath:\s*([^\r\n]+)\r?\n\s+value:\s*([^\r\n]*)", body):
                key = pm.group(1).strip()
                val = pm.group(2).strip()
                if key in (
                    "looping", "lengthInSec", "ShapeModule.radius.value", "ShapeModule.angle",
                    "InitialModule.startLifetime.scalar", "InitialModule.startSpeed.scalar",
                    "InitialModule.startSpeed.minScalar", "InitialModule.startSize.scalar",
                    "InitialModule.startSize.minScalar", "ForceModule.y.scalar",
                    "EmissionModule.rateOverTime.scalar", "EmissionModule.m_Bursts.Array.data[0].countCurve.scalar",
                    "UVModule.sprites.Array.size",
                ):
                    try:
                        props[key] = float(val)
                    except ValueError:
                        props[key] = val
            if props:
                particle_overrides.append(props)

    # Reconstruct full hierarchy paths
    def build_path(tid):
        parts = []
        cur = tid
        guard = 0
        while cur in transforms and guard < 20:
            t = transforms[cur]
            go = game_objects.get(t["goId"])
            if go and go["name"]:
                parts.append(go["name"])
            cur = t["father"]
            guard += 1
        parts.reverse()
        return "/".join(parts)

    nodes = []
    for tid, t in transforms.items():
        go = game_objects.get(t["goId"], {"name": "", "active": True})
        sr = sprite_renderers.get(t["goId"])
        nodes.append({
            "path": build_path(tid),
            "name": go["name"],
            "active": go["active"],
            "pos": t["pos"],
            "scale": t["scale"],
            "eulerZ": t["eulerZ"],
            "sprite": sr,
        })

    return {
        "name": prefab_path.stem,
        "nodes": nodes,
        "particleOverrides": particle_overrides,
    }


def main():
    parser = argparse.ArgumentParser(description="Export MVZ2 Unity assets to HeapsPort JSON + FX textures.")
    parser.add_argument("--all", action="store_true", help="Export all 716 anims and 670 prefabs instead of Prologue set.")
    args = parser.parse_args()

    EXPORT_DIR.mkdir(parents=True, exist_ok=True)
    (EXPORT_DIR / "anims").mkdir(parents=True, exist_ok=True)
    (EXPORT_DIR / "prefabs").mkdir(parents=True, exist_ok=True)
    FX_SPRITE_DIR.mkdir(parents=True, exist_ok=True)

    print("[1/5] Generating tileable burn_noise.png for 1:1 burn.hlsl shader...")
    write_burn_noise_png(FX_SPRITE_DIR / "burn_noise.png", 128)

    print("[2/5] Copying real MVZ2 FX sprites & parsing .png.meta slice rects...")
    fx_sprites = [
        ("entity/effect/explosion.png", "fx/explosion.png"),
        ("entity/effect/pow.png", "fx/pow.png"),
        ("entity/effect/boom.png", "fx/boom.png"),
        ("entity/effect/mine_debris.png", "fx/mine_debris.png"),
        ("entity/effect/flesh_part.png", "fx/flesh_part.png"),
        ("entity/effect/fragment.png", "fx/fragment.png"),
        ("entity/effect/ember.png", "fx/ember.png"),
        ("entity/effect/fire_particle.png", "fx/fire_particle.png"),
        ("entity/effect/smoke.png", "fx/smoke.png"),
        ("entity/effect/filled_smoke.png", "fx/filled_smoke.png"),
        ("entity/effect/flash.png", "fx/flash.png"),
        ("entity/effect/shine_ring.png", "fx/shine_ring.png"),
        ("entity/effect/critical_spark.png", "fx/critical_spark.png"),
        ("entity/effect/evocation_star.png", "fx/evocation_star.png"),
        ("entity/effect/miner.png", "fx/miner.png"),
        ("level/shadow.png", "fx/shadow.png"),
        ("entity/contraption/mine_dirt.png", "entity/mine_dirt.png"),
        ("entity/contraption/pressure_plate.png", "entity/pressure_plate.png"),
        ("ui/level/starshard_slot.png", "ui/starshard_slot.png"),
        ("ui/level/starshard_point.png", "ui/starshard_point.png"),
        ("starshards/default.png", "ui/starshard_icon.png"),
        ("shading/circle.png", "fx/light_circle.png"),
        ("ui/level/card.png", "ui/card.png"),
        ("ui/level/card_curtain.png", "ui/card_curtain.png"),
        ("ui/level/card_recharge_flash.png", "ui/card_recharge_flash.png"),
        ("ui/level/speed_up.png", "ui/speed_up.png"),
        ("ui/level/speed_up_active.png", "ui/speed_up_active.png"),
        ("ui/level/huge_wave.png", "ui/huge_wave.png"),
        ("ui/level/final_wave.png", "ui/final_wave.png"),
        ("ui/level/lose.png", "ui/lose.png"),
        ("ui/level/pause_image_0.png", "ui/pause_image_0.png"),
        ("ui/level/held_target_bubble.png", "ui/held_target_bubble.png"),
        ("ui/level/progress_bar/level_progress_bar.png", "ui/level_progress_bar.png"),
        ("ui/level/progress_bar/level_progress_banner.png", "ui/level_progress_banner.png"),
        ("ui/level/progress_bar/level_progress_flag_pole.png", "ui/level_progress_flag_pole.png"),
        ("ui/level/progress_bar/level_progress_icon.png", "ui/level_progress_icon.png"),
        ("ready_set_build.png", "ui/ready_set_build.png"),
        ("portal.png", "ui/portal.png"),
        ("ui/level/conveyor_belt_part.png", "ui/conveyor_belt_part.png"),
        ("ui/sword.png", "ui/sword.png"),
        ("init/form.png", "ui/form.png"),
        ("init/button.png", "ui/button.png"),
        ("init/button_highlighted.png", "ui/button_highlighted.png"),
        ("init/button_pressed.png", "ui/button_pressed.png"),
        ("init/button_disabled.png", "ui/button_disabled.png"),
        ("init/titlescreen.png", "ui/titlescreen.png"),
        ("init/logo.png", "ui/logo.png"),
        ("level/halloween/halloween.png", "level/halloween.png"),
        ("entity/enemy/skeleton.png", "entity/skeleton.png"),
        ("entity/enemy/bow_texture.png", "entity/bow_texture.png"),
        ("entity/enemy/ghost_tail.png", "entity/ghost_tail.png"),
        ("entity/enemy/ghost_headwear.png", "entity/ghost_headwear.png"),
        ("entity/cart/pumpkin_carriage.png", "entity/pumpkin_carriage.png"),
        ("entity/contraption/small_dispenser.png", "entity/small_dispenser.png"),
        ("entity/contraption/moonlight_sensor.png", "entity/moonlight_sensor.png"),
        ("entity/contraption/glowstone.png", "entity/glowstone.png"),
        ("entity/contraption/tnt.png", "entity/tnt.png"),
        ("entity/projectile/snowball.png", "entity/snowball.png"),
    ]
    sprite_manifest = {}
    for src_rel, dst_rel in fx_sprites:
        src = MVZ2_DIR / "sprites" / src_rel
        dst = PORT_DIR / "res" / "sprites" / dst_rel
        if src.exists():
            dst.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(src, dst)
            meta = src.with_suffix(".png.meta")
            if meta.exists():
                sprite_manifest[dst_rel] = parse_sprite_meta(meta, src)

    # Also export slice metadata for already-staged entity sprites
    entity_metas = [
        ("entity/contraption/dispenser.png", "entity/dispenser.png"),
        ("entity/contraption/furnace.png", "entity/furnace.png"),
        ("entity/contraption/obsidian.png", "entity/obsidian.png"),
        ("entity/contraption/mine_tnt_body.png", "entity/mine_tnt_body.png"),
        ("entity/enemy/zombie.png", "entity/zombie.png"),
        ("entity/armor/leather_cap.png", "entity/leather_cap.png"),
        ("entity/armor/iron_helmet.png", "entity/iron_helmet.png"),
        ("entity/armor/flag.png", "entity/flag.png"),
        ("entity/cart/minecart.png", "entity/minecart.png"),
        ("entity/pickup/redstone.png", "entity/redstone.png"),
        ("entity/projectile/arrow.png", "entity/arrow.png"),
    ]
    for src_rel, dst_rel in entity_metas:
        src = MVZ2_DIR / "sprites" / src_rel
        meta = src.with_suffix(".png.meta")
        if src.exists() and meta.exists():
            sprite_manifest[dst_rel] = parse_sprite_meta(meta, src)

    (EXPORT_DIR / "sprites.json").write_text(json.dumps(sprite_manifest, indent=2), encoding="utf-8")
    print(f"    Exported {len(sprite_manifest)} sprite sheets into res/exported/sprites.json")

    print("[3/5] Indexing Unity GUIDs...")
    guid_to_rel = build_guid_index()
    print(f"    Indexed {len(guid_to_rel)} sprite GUIDs")

    print("[4/5] Exporting Unity AnimationClips (.anim -> JSON)...")
    if args.all:
        anim_files = list((ASSETS_DIR / "Animation").rglob("*.anim"))
    else:
        anim_files = [
            ASSETS_DIR / "Animation/Entities/Contraptions/Dispenser/dispenser_idle.anim",
            ASSETS_DIR / "Animation/Entities/Contraptions/Dispenser/dispenser_shoot.anim",
            ASSETS_DIR / "Animation/Entities/Contraptions/Furnace/furnace_idle.anim",
            ASSETS_DIR / "Animation/Entities/Contraptions/Furnace/furnace_work.anim",
            ASSETS_DIR / "Animation/Entities/Contraptions/MineTNT/mine_tnt_hidden.anim",
            ASSETS_DIR / "Animation/Entities/Contraptions/MineTNT/mine_tnt_idle.anim",
            ASSETS_DIR / "Animation/Entities/Contraptions/MineTNT/mine_tnt_rise.anim",
            ASSETS_DIR / "Animation/Entities/models/humanoid/legs/humanoid_legs_walk.anim",
            ASSETS_DIR / "Animation/Entities/models/humanoid/arms/humanoid_arm_idle.anim",
            ASSETS_DIR / "Animation/Entities/models/humanoid/arms/humanoid_arm_attack.anim",
            ASSETS_DIR / "Animation/Entities/models/humanoid/base/humanoid_die.anim",
            ASSETS_DIR / "Animation/Entities/Effects/MineDebris/mine_debris_idle.anim",
        ]
    anim_count = 0
    for af in anim_files:
        if af.exists():
            data = parse_anim(af, guid_to_rel)
            out_path = EXPORT_DIR / "anims" / f"{af.stem}.json"
            out_path.write_text(json.dumps(data, indent=2), encoding="utf-8")
            anim_count += 1
    print(f"    Exported {anim_count} AnimationClips to res/exported/anims/")

    print("[5/5] Exporting Unity Prefabs (.prefab -> JSON)...")
    if args.all:
        prefab_files = list((MVZ2_DIR / "models").rglob("*.prefab"))
    else:
        prefab_files = [
            MVZ2_DIR / "models/contraption/prologue/dispenser.prefab",
            MVZ2_DIR / "models/contraption/prologue/furnace.prefab",
            MVZ2_DIR / "models/contraption/prologue/obsidian.prefab",
            MVZ2_DIR / "models/contraption/prologue/mine_tnt.prefab",
            MVZ2_DIR / "models/enemy/prologue/zombie.prefab",
            MVZ2_DIR / "models/cart/minecart.prefab",
            MVZ2_DIR / "models/pickup/redstone.prefab",
            MVZ2_DIR / "models/projectile/arrow.prefab",
            MVZ2_DIR / "models/effect/explosion.prefab",
            MVZ2_DIR / "models/effect/pow.prefab",
            MVZ2_DIR / "models/effect/mine_debris.prefab",
            MVZ2_DIR / "models/effect/fragment.prefab",
        ]
    prefab_count = 0
    for pf in prefab_files:
        if pf.exists():
            data = parse_prefab(pf, guid_to_rel)
            out_path = EXPORT_DIR / "prefabs" / f"{pf.stem}.json"
            out_path.write_text(json.dumps(data, indent=2), encoding="utf-8")
            prefab_count += 1
    print(f"    Exported {prefab_count} Prefabs to res/exported/prefabs/")
    print("DONE!")


if __name__ == "__main__":
    main()
