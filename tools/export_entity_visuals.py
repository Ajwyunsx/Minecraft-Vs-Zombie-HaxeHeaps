#!/usr/bin/env python3
"""
MVZ2 Unity -> HeapsPort Entity Visuals Exporter (release-0.7)

Parses:
  - Assets/GameContent/Assets/mvz2/metas/entities.xml
  - Assets/GameContent/Assets/mvz2/metas/models.xml
  - Assets/GameContent/Assets/mvz2/metas/armors.xml
  - Assets/GameContent/Assets/mvz2/models/**/*.prefab (with full recursive Prefab Variant,
    nested PrefabInstance, stripped-parent transform, and m_Modifications resolution!)
  - HeapsPort/res/exported/sprites.json + sprites_extra.json

Exports:
  - HeapsPort/res/exported/entity_visuals.json

Schema per entry (keyed by "mvz2:<entity_id>" or "mvz2:<armor_id>"):
  {
    "sprite": "<relPath under res/sprites/>",
    "slice": <int >= 0 for multi-slice sheet, or -1 for full image>,
    "scale": <float>,
    "width": <float>,
    "height": <float>,
    "xOffset": <float>,
    "yOffset": <float>,
    "category": "contraption|enemy|boss|obstacle|projectile|pickup|cart|effect|armor",
    "name": "<Chinese display name if available>",
    "parts": [
      {
        "name": "<GameObject name>",
        "sprite": "<relPath under res/sprites/>",
        "slice": <int or -1>,
        "x": <float Heaps px (unityX * 100)>,
        "y": <float Heaps px (-unityY * 100)>,
        "scaleX": <float>,
        "scaleY": <float>,
        "rot": <float Heaps CW degrees>,
        "order": <int Unity sortingOrder>,
        "flipX": <bool>,
        "flipY": <bool>,
        "color": "#RRGGBB",
        "alpha": <float>
      }
    ]
  }

Python 3 stdlib only. Strictly read-only on Assets/ and zero edits to any .hx file.
"""

from __future__ import annotations

import copy
import json
import math
import os
import re
import xml.etree.ElementTree as ET
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
ASSETS_DIR = ROOT / "Assets"
MVZ2_DIR = ASSETS_DIR / "GameContent" / "Assets" / "mvz2"
RES_DIR = ROOT / "HeapsPort" / "res"
EXPORT_DIR = RES_DIR / "exported"
SPRITES_DIR = RES_DIR / "sprites"


def load_sprite_manifests() -> tuple[dict[str, tuple[str, dict]], dict[str, dict]]:
    """
    Load sprites.json + sprites_extra.json, indexing only sprites that actually exist on disk
    under HeapsPort/res/sprites/.
    Returns:
      - guid_to_sprite: guid -> (rel_path, sheet_dict)
      - rel_to_sheet: rel_path -> sheet_dict
    """
    rel_to_sheet: dict[str, dict] = {}
    guid_to_sprite: dict[str, tuple[str, dict]] = {}

    # Load sprites.json first (covers Wave 1 protected paths like entity/frankenstein.png, fx/thunder_bolt.png)
    sp_path = EXPORT_DIR / "sprites.json"
    if sp_path.exists():
        sp_data = json.loads(sp_path.read_text(encoding="utf-8"))
        for rel, info in sp_data.items():
            if (SPRITES_DIR / rel).exists():
                rel_to_sheet[rel] = info
                g = info.get("guid", "")
                if g:
                    guid_to_sprite[g] = (rel, info)

    # Load sprites_extra.json second (prefer canonical Unity subpaths where present on disk)
    ex_path = EXPORT_DIR / "sprites_extra.json"
    if ex_path.exists():
        ex_data = json.loads(ex_path.read_text(encoding="utf-8"))
        for rel, info in ex_data.items():
            if (SPRITES_DIR / rel).exists():
                rel_to_sheet[rel] = info
                g = info.get("guid", "")
                if g:
                    guid_to_sprite[g] = (rel, info)

    # Also index Wave 1 protected sprites already on disk under HeapsPort/res/sprites/
    # (read-only .png.meta lookup from Assets/ — never modifies those files!)
    from port_all_assets import parse_sprite_meta

    wave1_existing_map = [
        ("entity/boss/frankenstein.png", "entity/frankenstein.png"),
        ("entity/boss/frankenstein_jump_trail.png", "entity/frankenstein_jump_trail.png"),
        ("entity/projectile/bullet.png", "entity/bullet.png"),
        ("entity/projectile/missile.png", "entity/missile.png"),
        ("entity/effect/thunder_bolt.png", "fx/thunder_bolt.png"),
        ("entity/effect/rain.png", "fx/rain.png"),
        ("entity/effect/gun_fire.png", "entity/gun_fire.png"),
        ("entity/pickup/dream_key.png", "entity/dream_key.png"),
    ]
    for unity_rel, heaps_rel in wave1_existing_map:
        dst_img = SPRITES_DIR / heaps_rel
        src_img = MVZ2_DIR / "sprites" / unity_rel
        src_meta = Path(str(src_img) + ".meta")
        if dst_img.exists() and src_img.exists() and src_meta.exists():
            info = parse_sprite_meta(src_meta, src_img)
            rel_to_sheet[heaps_rel] = info
            g = info.get("guid", "")
            if g:
                guid_to_sprite[g] = (heaps_rel, info)

    return guid_to_sprite, rel_to_sheet


def resolve_sprite_ref(
    guid: str,
    file_id: str,
    guid_to_sprite: dict[str, tuple[str, dict]],
) -> tuple[str, int, float, float] | None:
    """
    Resolve Unity (guid, fileID) to (relPath, sliceIndex, sliceW, sliceH).
    Returns sliceIndex = -1 for full single-image sprites, or >= 0 for multi-slice sheets.
    """
    entry = guid_to_sprite.get(guid)
    if not entry:
        return None
    rel, sheet = entry
    slices = sheet.get("slices", [])
    w = float(sheet.get("width", 0))
    h = float(sheet.get("height", 0))

    if len(slices) <= 1:
        if len(slices) == 1:
            s0 = slices[0]
            if s0["x"] == 0 and s0["y"] == 0 and s0["w"] == w and s0["h"] == h:
                return rel, -1, float(s0["w"]), float(s0["h"])
            return rel, 0, float(s0["w"]), float(s0["h"])
        return rel, -1, w, h

    # Multi-slice: map fileID -> slice name -> slice index
    file_ids = sheet.get("fileIds", {})
    target_name = file_ids.get(str(file_id))
    if target_name:
        for idx, sl in enumerate(slices):
            if sl.get("name") == target_name:
                return rel, idx, float(sl["w"]), float(sl["h"])

    # Fallback: classic Unity fileID formula 21300000 + 2*idx
    try:
        fid_int = int(file_id)
        if fid_int >= 21300000 and (fid_int - 21300000) % 2 == 0:
            guess_idx = (fid_int - 21300000) // 2
            if 0 <= guess_idx < len(slices):
                sl = slices[guess_idx]
                return rel, guess_idx, float(sl["w"]), float(sl["h"])
    except ValueError:
        pass

    sl0 = slices[0]
    return rel, 0, float(sl0["w"]), float(sl0["h"])


def build_prefab_guid_index() -> tuple[dict[str, Path], dict[Path, str]]:
    """Index all .prefab.meta GUIDs across Assets/ so nested prefabs and variants resolve 100%."""
    guid_to_path: dict[str, Path] = {}
    path_to_guid: dict[Path, str] = {}
    for meta in ASSETS_DIR.rglob("*.prefab.meta"):
        if not meta.is_file():
            continue
        head = meta.read_text(encoding="utf-8", errors="ignore")[:300]
        m = re.search(r"guid:\s*([0-9a-fA-F]+)", head)
        if m:
            prefab_path = meta.with_suffix("")
            if prefab_path.exists():
                guid_to_path[m.group(1)] = prefab_path
                path_to_guid[prefab_path.resolve()] = m.group(1)
    return guid_to_path, path_to_guid


def quat_z_deg(qx: float, qy: float, qz: float, qw: float) -> float:
    """Extract 2D Z rotation in degrees from quaternion."""
    siny_cosp = 2.0 * (qw * qz + qx * qy)
    cosy_cosp = 1.0 - 2.0 * (qy * qy + qz * qz)
    return math.degrees(math.atan2(siny_cosp, cosy_cosp))


def parse_raw_prefab(prefab_path: Path, my_guid: str) -> dict:
    """Parse direct YAML documents from a single Unity .prefab file."""
    txt = prefab_path.read_text(encoding="utf-8", errors="ignore")
    doc_pattern = re.compile(r"^--- !u!(\d+) &(-?\d+)([^\r\n]*)$", re.MULTILINE)
    matches = list(doc_pattern.finditer(txt))

    game_objects: dict[str, dict] = {}
    transforms: dict[str, dict] = {}
    sprite_renderers: dict[str, dict] = {}
    prefab_instances: dict[str, dict] = {}
    stripped_transforms: dict[str, dict] = {}
    particle_sprites: list[tuple[str, str]] = []

    for idx, m in enumerate(matches):
        cid = m.group(1)
        fid = m.group(2)
        flags = m.group(3).strip()
        start = m.end()
        end = matches[idx + 1].start() if idx + 1 < len(matches) else len(txt)
        body = txt[start:end]

        is_stripped = "stripped" in flags

        if is_stripped:
            if cid == "4":
                cso_m = re.search(r"m_CorrespondingSourceObject:\s*\{fileID:\s*(-?\d+),\s*guid:\s*([0-9a-fA-F]+)", body)
                pi_m = re.search(r"m_PrefabInstance:\s*\{fileID:\s*(-?\d+)", body)
                if cso_m and pi_m:
                    stripped_transforms[fid] = {
                        "src_fid": cso_m.group(1),
                        "src_guid": cso_m.group(2),
                        "pi_fid": pi_m.group(1),
                    }
            continue

        if cid == "1":  # GameObject
            nm = re.search(r"^\s+m_Name:\s*(.*)$", body, re.MULTILINE)
            act = re.search(r"^\s+m_IsActive:\s*(\d+)", body, re.MULTILINE)
            game_objects[fid] = {
                "orig_key": (fid, my_guid),
                "name": nm.group(1).strip() if nm else "",
                "active": (int(act.group(1)) == 1) if act else True,
            }
        elif cid == "4":  # Transform
            go_m = re.search(r"m_GameObject:\s*\{fileID:\s*(-?\d+)", body)
            pos_m = re.search(r"m_LocalPosition:\s*\{x:\s*([-0-9.eE]+),\s*y:\s*([-0-9.eE]+),\s*z:\s*([-0-9.eE]+)\}", body)
            scl_m = re.search(r"m_LocalScale:\s*\{x:\s*([-0-9.eE]+),\s*y:\s*([-0-9.eE]+),\s*z:\s*([-0-9.eE]+)\}", body)
            rot_m = re.search(
                r"m_LocalRotation:\s*\{x:\s*([-0-9.eE]+),\s*y:\s*([-0-9.eE]+),\s*z:\s*([-0-9.eE]+),\s*w:\s*([-0-9.eE]+)\}",
                body,
            )
            eul_m = re.search(r"m_LocalEulerAnglesHint:\s*\{x:\s*([-0-9.eE]+),\s*y:\s*([-0-9.eE]+),\s*z:\s*([-0-9.eE]+)\}", body)
            fat_m = re.search(r"m_Father:\s*\{fileID:\s*(-?\d+)", body)

            euler_z = 0.0
            if eul_m and abs(float(eul_m.group(3))) > 1e-4:
                euler_z = float(eul_m.group(3))
            elif rot_m:
                euler_z = quat_z_deg(float(rot_m.group(1)), float(rot_m.group(2)), float(rot_m.group(3)), float(rot_m.group(4)))

            transforms[fid] = {
                "orig_key": (fid, my_guid),
                "go_id": go_m.group(1) if go_m else "0",
                "father": fat_m.group(1) if fat_m else "0",
                "pos": [float(pos_m.group(1)), float(pos_m.group(2)), float(pos_m.group(3))] if pos_m else [0.0, 0.0, 0.0],
                "scale": [float(scl_m.group(1)), float(scl_m.group(2)), float(scl_m.group(3))] if scl_m else [1.0, 1.0, 1.0],
                "euler_z": euler_z,
                "quat": [float(rot_m.group(k)) for k in (1, 2, 3, 4)] if rot_m else [0.0, 0.0, 0.0, 1.0],
                "euler_explicit": bool(eul_m and abs(float(eul_m.group(3))) > 1e-4),
            }
        elif cid == "212":  # SpriteRenderer
            go_m = re.search(r"m_GameObject:\s*\{fileID:\s*(-?\d+)", body)
            en_m = re.search(r"^\s+m_Enabled:\s*(\d+)", body, re.MULTILINE)
            spr_m = re.search(r"m_Sprite:\s*\{fileID:\s*(-?\d+)(?:,\s*guid:\s*([0-9a-fA-F]+))?", body)
            ord_m = re.search(r"m_SortingOrder:\s*(-?\d+)", body)
            fx_m = re.search(r"m_FlipX:\s*(\d+)", body)
            fy_m = re.search(r"m_FlipY:\s*(\d+)", body)
            col_m = re.search(
                r"m_Color:\s*\{r:\s*([-0-9.eE]+),\s*g:\s*([-0-9.eE]+),\s*b:\s*([-0-9.eE]+),\s*a:\s*([-0-9.eE]+)\}",
                body,
            )
            sprite_renderers[fid] = {
                "orig_key": (fid, my_guid),
                "go_id": go_m.group(1) if go_m else "0",
                "enabled": (int(en_m.group(1)) == 1) if en_m else True,
                "sprite_fid": spr_m.group(1) if spr_m else "0",
                "sprite_guid": spr_m.group(2) if (spr_m and spr_m.group(2)) else "",
                "order": int(ord_m.group(1)) if ord_m else 0,
                "flip_x": (int(fx_m.group(1)) == 1) if fx_m else False,
                "flip_y": (int(fy_m.group(1)) == 1) if fy_m else False,
                "color": [float(col_m.group(k)) for k in (1, 2, 3, 4)] if col_m else [1.0, 1.0, 1.0, 1.0],
            }
        elif cid == "198":  # ParticleSystem (collect UVModule sprites as fallback for particle-only effects)
            for pm in re.finditer(r"sprite:\s*\{fileID:\s*(-?\d+),\s*guid:\s*([0-9a-fA-F]+)", body):
                particle_sprites.append((pm.group(2), pm.group(1)))
        elif cid == "1001":  # PrefabInstance
            parent_m = re.search(r"m_TransformParent:\s*\{fileID:\s*(-?\d+)", body)
            src_m = re.search(r"m_SourcePrefab:\s*\{fileID:\s*-?\d+,\s*guid:\s*([0-9a-fA-F]+)", body)
            mods: list[dict] = []
            for mm in re.finditer(
                r"-\s+target:\s*\{fileID:\s*(-?\d+),\s*guid:\s*([0-9a-fA-F]+)[^\r\n]*\}\r?\n"
                r"\s+propertyPath:\s*([^\r\n]+)\r?\n"
                r"\s+value:\s*([^\r\n]*)\r?\n"
                r"\s+objectReference:\s*\{([^\r\n]*)\}",
                body,
            ):
                obj_ref = mm.group(5)
                ofid_m = re.search(r"fileID:\s*(-?\d+)", obj_ref)
                oguid_m = re.search(r"guid:\s*([0-9a-fA-F]+)", obj_ref)
                mods.append(
                    {
                        "target_key": (mm.group(1), mm.group(2)),
                        "path": mm.group(3).strip(),
                        "value": mm.group(4).strip(),
                        "obj_fid": ofid_m.group(1) if ofid_m else "0",
                        "obj_guid": oguid_m.group(1) if oguid_m else "",
                    }
                )
            removed_gos: set[tuple[str, str]] = set()
            rgo_sec = re.search(r"m_RemovedGameObjects:([\s\S]*?)(?:\r?\n    m_|\r?\n  m_|\Z)", body)
            if rgo_sec:
                for rm in re.finditer(r"fileID:\s*(-?\d+),\s*guid:\s*([0-9a-fA-F]+)", rgo_sec.group(1)):
                    removed_gos.add((rm.group(1), rm.group(2)))
            prefab_instances[fid] = {
                "parent_tf": parent_m.group(1) if parent_m else "0",
                "src_guid": src_m.group(1) if src_m else "",
                "mods": mods,
                "removed_gos": removed_gos,
            }

    return {
        "game_objects": game_objects,
        "transforms": transforms,
        "sprite_renderers": sprite_renderers,
        "prefab_instances": prefab_instances,
        "stripped_transforms": stripped_transforms,
        "particle_sprites": particle_sprites,
    }


class PrefabResolver:
    def __init__(self, guid_to_path: dict[str, Path], path_to_guid: dict[Path, str]):
        self.guid_to_path = guid_to_path
        self.path_to_guid = path_to_guid
        self.raw_cache: dict[Path, dict] = {}
        self.resolved_cache: dict[Path, dict] = {}

    def get_raw(self, path: Path) -> dict:
        rp = path.resolve()
        if rp not in self.raw_cache:
            my_guid = self.path_to_guid.get(rp, "")
            self.raw_cache[rp] = parse_raw_prefab(rp, my_guid)
        return self.raw_cache[rp]

    def resolve(self, path: Path, depth: int = 0) -> dict:
        """
        Recursively expand all PrefabInstances and apply m_Modifications into a flat
        unified scene graph of {game_objects, transforms, sprite_renderers, particle_sprites}
        where every object uses unique synthetic IDs and remembers its orig_key=(orig_fid, orig_guid).
        """
        rp = path.resolve()
        if rp in self.resolved_cache:
            return self.resolved_cache[rp]

        raw = self.get_raw(rp)
        # Local IDs prefixed with "L:"
        gos: dict[str, dict] = {}
        tfs: dict[str, dict] = {}
        srs: dict[str, dict] = {}
        particle_sprites: list[tuple[str, str]] = list(raw["particle_sprites"])

        # Track stripped transform fid -> resolved synthetic tf id
        stripped_to_synth: dict[str, str] = {}

        # First expand all PrefabInstances so stripped transform parents are known
        pi_roots: dict[str, list[str]] = {}
        pi_parent_raw: dict[str, str] = {}

        if depth < 10:
            for pi_fid, pi in raw["prefab_instances"].items():
                src_path = self.guid_to_path.get(pi["src_guid"])
                if not src_path or not src_path.exists():
                    # Still harvest UVModule sprite overrides if any
                    for mod in pi["mods"]:
                        if "UVModule.sprites" in mod["path"] and mod["obj_guid"]:
                            particle_sprites.append((mod["obj_guid"], mod["obj_fid"]))
                    continue

                child = copy.deepcopy(self.resolve(src_path, depth + 1))
                prefix = f"PI{pi_fid}:"

                # Index cloned objects by orig_key so m_Modifications can patch them
                go_by_orig: dict[tuple[str, str], dict] = {}
                tf_by_orig: dict[tuple[str, str], tuple[str, dict]] = {}
                sr_by_orig: dict[tuple[str, str], dict] = {}

                removed_go_keys = pi["removed_gos"]
                removed_go_synth_ids: set[str] = set()

                for old_id, go in child["game_objects"].items():
                    new_id = prefix + old_id
                    if go["orig_key"] in removed_go_keys:
                        removed_go_synth_ids.add(new_id)
                        continue
                    gos[new_id] = go
                    go_by_orig[go["orig_key"]] = go

                root_tfs: list[str] = []
                for old_id, tf in child["transforms"].items():
                    new_id = prefix + old_id
                    new_go = prefix + tf["go_id"]
                    if new_go in removed_go_synth_ids:
                        continue
                    tf["go_id"] = new_go
                    if tf["father"] and tf["father"] != "0":
                        tf["father"] = prefix + tf["father"]
                    else:
                        tf["father"] = "0"
                        root_tfs.append(new_id)
                    tfs[new_id] = tf
                    tf_by_orig[tf["orig_key"]] = (new_id, tf)

                for old_id, sr in child["sprite_renderers"].items():
                    new_id = prefix + old_id
                    new_go = prefix + sr["go_id"]
                    if new_go in removed_go_synth_ids:
                        continue
                    sr["go_id"] = new_go
                    srs[new_id] = sr
                    sr_by_orig[sr["orig_key"]] = sr

                particle_sprites.extend(child["particle_sprites"])

                # Apply m_Modifications to cloned objects
                quat_modified: set[str] = set()
                euler_modified: set[str] = set()
                for mod in pi["mods"]:
                    tkey = mod["target_key"]
                    mpath = mod["path"]
                    val = mod["value"]

                    if "UVModule.sprites" in mpath and mod["obj_guid"]:
                        particle_sprites.append((mod["obj_guid"], mod["obj_fid"]))

                    if tkey in go_by_orig:
                        go = go_by_orig[tkey]
                        if mpath == "m_Name":
                            go["name"] = val
                        elif mpath == "m_IsActive":
                            go["active"] = val == "1"

                    if tkey in tf_by_orig:
                        tf_id, tf = tf_by_orig[tkey]
                        try:
                            if mpath == "m_LocalPosition.x":
                                tf["pos"][0] = float(val)
                            elif mpath == "m_LocalPosition.y":
                                tf["pos"][1] = float(val)
                            elif mpath == "m_LocalPosition.z":
                                tf["pos"][2] = float(val)
                            elif mpath == "m_LocalScale.x":
                                tf["scale"][0] = float(val)
                            elif mpath == "m_LocalScale.y":
                                tf["scale"][1] = float(val)
                            elif mpath == "m_LocalScale.z":
                                tf["scale"][2] = float(val)
                            elif mpath == "m_LocalEulerAnglesHint.z":
                                tf["euler_z"] = float(val)
                                euler_modified.add(tf_id)
                            elif mpath == "m_LocalRotation.x":
                                tf["quat"][0] = float(val); quat_modified.add(tf_id)
                            elif mpath == "m_LocalRotation.y":
                                tf["quat"][1] = float(val); quat_modified.add(tf_id)
                            elif mpath == "m_LocalRotation.z":
                                tf["quat"][2] = float(val); quat_modified.add(tf_id)
                            elif mpath == "m_LocalRotation.w":
                                tf["quat"][3] = float(val); quat_modified.add(tf_id)
                        except ValueError:
                            pass

                    if tkey in sr_by_orig:
                        sr = sr_by_orig[tkey]
                        try:
                            if mpath == "m_Sprite":
                                sr["sprite_fid"] = mod["obj_fid"]
                                sr["sprite_guid"] = mod["obj_guid"]
                            elif mpath == "m_Enabled":
                                sr["enabled"] = val == "1"
                            elif mpath == "m_SortingOrder":
                                sr["order"] = int(float(val))
                            elif mpath == "m_FlipX":
                                sr["flip_x"] = val == "1"
                            elif mpath == "m_FlipY":
                                sr["flip_y"] = val == "1"
                            elif mpath == "m_Color.r":
                                sr["color"][0] = float(val)
                            elif mpath == "m_Color.g":
                                sr["color"][1] = float(val)
                            elif mpath == "m_Color.b":
                                sr["color"][2] = float(val)
                            elif mpath == "m_Color.a":
                                sr["color"][3] = float(val)
                        except ValueError:
                            pass

                for tf_id in quat_modified - euler_modified:
                    q = tfs[tf_id]["quat"]
                    tfs[tf_id]["euler_z"] = quat_z_deg(q[0], q[1], q[2], q[3])

                # Map stripped transforms belonging to this PrefabInstance
                for sfid, sinfo in raw["stripped_transforms"].items():
                    if sinfo["pi_fid"] == pi_fid:
                        sk = (sinfo["src_fid"], sinfo["src_guid"])
                        if sk in tf_by_orig:
                            stripped_to_synth[sfid] = tf_by_orig[sk][0]

                pi_roots[pi_fid] = root_tfs
                pi_parent_raw[pi_fid] = pi["parent_tf"]

        def map_local_parent(raw_fid: str) -> str:
            if not raw_fid or raw_fid == "0":
                return "0"
            if raw_fid in stripped_to_synth:
                return stripped_to_synth[raw_fid]
            if raw_fid in raw["transforms"]:
                return "L:" + raw_fid
            return "0"

        # Add local GameObjects, Transforms, SpriteRenderers
        for fid, go in raw["game_objects"].items():
            gos["L:" + fid] = copy.deepcopy(go)
        for fid, tf in raw["transforms"].items():
            tf_c = copy.deepcopy(tf)
            tf_c["go_id"] = "L:" + tf_c["go_id"]
            tf_c["father"] = map_local_parent(tf_c["father"])
            tfs["L:" + fid] = tf_c
        for fid, sr in raw["sprite_renderers"].items():
            sr_c = copy.deepcopy(sr)
            sr_c["go_id"] = "L:" + sr_c["go_id"]
            srs["L:" + fid] = sr_c

        # Wire PrefabInstance root transforms to their parent transforms
        for pi_fid, root_list in pi_roots.items():
            parent_synth = map_local_parent(pi_parent_raw[pi_fid])
            if parent_synth != "0":
                for rtf_id in root_list:
                    tfs[rtf_id]["father"] = parent_synth

        result = {
            "game_objects": gos,
            "transforms": tfs,
            "sprite_renderers": srs,
            "particle_sprites": particle_sprites,
        }
        self.resolved_cache[rp] = result
        return result


IGNORED_HELPER_SPRITES = {
    "fx/shadow.png",
    "level/shadow.png",
    "fx/light_circle.png",
    "shading/circle.png",
    "shading/box.png",
    "shading/gradient_square.png",
}


def extract_visual_parts(
    resolved: dict,
    guid_to_sprite: dict[str, tuple[str, dict]],
) -> tuple[list[dict], list[tuple[str, int, float, float]]]:
    """
    Traverse resolved transform tree, accumulate 2D world transforms for all active SpriteRenderers,
    and return (parts_list, fallback_particle_sprites).
    """
    gos = resolved["game_objects"]
    tfs = resolved["transforms"]
    srs = resolved["sprite_renderers"]

    # Map go_id -> list of SpriteRenderers
    go_srs: dict[str, list[dict]] = {}
    for sr in srs.values():
        go_srs.setdefault(sr["go_id"], []).append(sr)

    # Build children map
    children: dict[str, list[str]] = {}
    roots: list[str] = []
    for tf_id, tf in tfs.items():
        fat = tf["father"]
        if fat == "0" or fat not in tfs:
            roots.append(tf_id)
        else:
            children.setdefault(fat, []).append(tf_id)

    parts: list[dict] = []
    order_seq = 0

    def walk(tf_id: str, p_active: bool, px: float, py: float, psx: float, psy: float, prot: float, depth: int):
        nonlocal order_seq
        if depth > 40:
            return
        tf = tfs[tf_id]
        go = gos.get(tf["go_id"], {"name": "", "active": True})
        active = p_active and go["active"]
        if not active:
            return

        # Skip known utility/FX helper subtrees by GameObject name
        lname = go["name"].lower()
        if lname in ("shadow", "collider", "colliders", "modelcollider", "hitbox", "underwater", "risefromdirt", "fireburn"):
            return

        lx, ly = tf["pos"][0], tf["pos"][1]
        lsx, lsy = tf["scale"][0], tf["scale"][1]
        lrot = tf["euler_z"]

        rad = math.radians(prot)
        c, s = math.cos(rad), math.sin(rad)
        wx = px + (lx * psx) * c - (ly * psy) * s
        wy = py + (lx * psx) * s + (ly * psy) * c
        sx = psx * lsx
        sy = psy * lsy
        rot = prot + lrot

        for sr in go_srs.get(tf["go_id"], []):
            if not sr["enabled"]:
                continue
            col = sr["color"]
            if col[3] <= 0.001:
                continue
            if not sr["sprite_guid"]:
                continue
            res_sp = resolve_sprite_ref(sr["sprite_guid"], sr["sprite_fid"], guid_to_sprite)
            if not res_sp:
                continue
            sp_rel, sl_idx, sl_w, sl_h = res_sp
            if sp_rel in IGNORED_HELPER_SPRITES:
                continue

            r_i = max(0, min(255, int(round(col[0] * 255))))
            g_i = max(0, min(255, int(round(col[1] * 255))))
            b_i = max(0, min(255, int(round(col[2] * 255))))
            parts.append(
                {
                    "name": go["name"],
                    "sprite": sp_rel,
                    "slice": sl_idx,
                    "x": round(wx * 100.0, 2),
                    "y": round(-wy * 100.0, 2),
                    "scaleX": round(sx, 4),
                    "scaleY": round(sy, 4),
                    "rot": round(-rot, 2),
                    "order": sr["order"],
                    "flipX": sr["flip_x"],
                    "flipY": sr["flip_y"],
                    "color": f"#{r_i:02X}{g_i:02X}{b_i:02X}",
                    "alpha": round(col[3], 4),
                    "_area": sl_w * sl_h * abs(sx * sy),
                    "_seq": order_seq,
                }
            )
            order_seq += 1

        for ch_id in children.get(tf_id, []):
            walk(ch_id, active, wx, wy, sx, sy, rot, depth + 1)

    for r_id in roots:
        walk(r_id, True, 0.0, 0.0, 1.0, 1.0, 0.0, 0)

    parts.sort(key=lambda p: (p["order"], p["_seq"]))

    particle_fallbacks: list[tuple[str, int, float, float]] = []
    for pguid, pfid in resolved["particle_sprites"]:
        res_sp = resolve_sprite_ref(pguid, pfid, guid_to_sprite)
        if res_sp and res_sp[0] not in IGNORED_HELPER_SPRITES:
            particle_fallbacks.append(res_sp)

    return parts, particle_fallbacks


def choose_primary_part(parts: list[dict]) -> dict | None:
    if not parts:
        return None
    # Prefer non-shading entity sprites with largest visible area (slight boost for Head/Body/Main)
    def score(p: dict) -> float:
        s = p.get("_area", 1.0)
        sp = p["sprite"]
        if sp.startswith("entity/"):
            s *= 3.0
        nm = p["name"].lower()
        if any(k in nm for k in ("head", "body", "main", "base", "torso", "core")):
            s *= 1.5
        if any(k in nm for k in ("light", "glow", "flash", "eyelight", "trail", "mask")):
            s *= 0.15
        return s

    return max(parts, key=score)


def fallback_sprite_by_id(
    entity_id: str,
    model_name: str,
    category: str,
    rel_to_sheet: dict[str, dict],
) -> tuple[str, int, float, float] | None:
    """Fallback lookup for 3D FBX models (red_dragon, kraken) or runtime dynamic effects."""
    cat_dirs = {
        "contraption": ["entity/contraption", "mobile_blueprint", "entity"],
        "enemy": ["entity/enemy", "entity/boss", "mobile_blueprint", "entity"],
        "boss": ["entity/boss", "entity/enemy", "mobile_blueprint", "entity"],
        "projectile": ["entity/projectile", "entity/effect", "entity"],
        "pickup": ["entity/pickup", "starshards", "entity"],
        "cart": ["entity/cart", "entity"],
        "obstacle": ["entity/obstacle", "entity/contraption", "entity"],
        "effect": ["entity/effect", "fx", "entity"],
        "armor": ["entity/armor", "entity"],
    }
    search_dirs = cat_dirs.get(category, ["entity", "entity/effect", "fx", "mobile_blueprint"])
    candidates = [entity_id]
    if model_name and model_name != entity_id:
        candidates.append(model_name)
    # Strip trailing suffixes like _red, .default
    for c in list(candidates):
        if "." in c:
            candidates.append(c.split(".")[0])
            candidates.append(c.split(".")[-1])

    for cand in candidates:
        for d in search_dirs:
            rel = f"{d}/{cand}.png"
            if rel in rel_to_sheet:
                sh = rel_to_sheet[rel]
                slices = sh.get("slices", [])
                sl = 0 if len(slices) > 1 else -1
                sw = float(slices[0]["w"]) if slices else float(sh.get("width", 64))
                shh = float(slices[0]["h"]) if slices else float(sh.get("height", 64))
                return rel, sl, sw, shh

    # Hardcoded semantic fallbacks for 3D FBX/mesh enemies & pure-code LineRenderer/shader effects
    special_map = {
        "rolling_hay_bale": "entity/enemy/hay_block_model.png",
        "rolling_wood": "entity/enemy/oak_wood_model.png",
        "rolling_stone": "entity/contraption/giant_stone.png",
        "kraken_land_tentacle": "entity/boss/kraken_tentacle.png",
        "gem_effect": "entity/pickup/emerald.png",
        "broken_armor": "fx/fragment.png",
        "mummy_gas": "fx/smoke.png",
        "weakness_gas": "fx/smoke.png",
        "heal_particles": "fx/evocation_star.png",
        "petrify_laser": "fx/flash.png",
        "amethyst_pylon_laser": "fx/flash.png",
        "dark_matter_particles": "fx/smoke.png",
        "nightmare_watching_basic": "entity/effect/nightmare_watching_basic.png",
        "electric_arc": "fx/critical_spark.png",
        "magnetic_line": "fx/flash.png",
        "nightmareaper_timer": "entity/boss/nightmareaper.png",
        "floating_text": "fx/pow.png",
        "nightmare_darkness": "entity/effect/nightmareaper_shadow.png",
        "seija_faint_effect": "entity/boss/seija_doll.png",
        "nuke_flash": "fx/flash.png",
    }
    sp_rel = special_map.get(entity_id)
    if sp_rel and sp_rel in rel_to_sheet:
        sh = rel_to_sheet[sp_rel]
        slices = sh.get("slices", [])
        sl = 0 if len(slices) > 1 else -1
        sw = float(slices[0]["w"]) if slices else float(sh.get("width", 32))
        shh = float(slices[0]["h"]) if slices else float(sh.get("height", 32))
        return sp_rel, sl, sw, shh

    return None


def parse_entities_xml() -> list[dict]:
    """Parse all entities from entities.xml with template inheritance for category & scale."""
    root = ET.parse(MVZ2_DIR / "metas" / "entities.xml").getroot()

    # Build template inheritance map
    templates: dict[str, dict] = {}
    t_elem = root.find("templates")
    if t_elem is not None:
        for ch in t_elem:
            props = {}
            pnode = ch.find("properties")
            if pnode is not None:
                for p in pnode:
                    props[p.attrib.get("name", "")] = dict(p.attrib)
            templates[ch.tag] = {
                "parent": ch.attrib.get("parent", ""),
                "type_num": ch.attrib.get("type", ""),
                "props": props,
            }

    type_num_to_cat = {
        "1": "contraption",
        "2": "enemy",
        "3": "obstacle",
        "4": "boss",
        "5": "cart",
        "6": "pickup",
        "7": "projectile",
        "8": "effect",
    }

    def resolve_template_chain(tname: str) -> tuple[str, dict]:
        merged: dict = {}
        cat = "effect"
        chain = []
        cur = tname
        guard = 0
        while cur and cur in templates and guard < 12:
            chain.append(cur)
            cur = templates[cur]["parent"]
            guard += 1
        chain.reverse()
        for tn in chain:
            info = templates[tn]
            if info["type_num"] in type_num_to_cat:
                cat = type_num_to_cat[info["type_num"]]
            elif tn in ("contraption", "enemy", "obstacle", "boss", "cart", "pickup", "projectile", "effect"):
                cat = tn
            merged.update(info["props"])
        return cat, merged

    entities: list[dict] = []
    for e in root.iter("entity"):
        eid = e.attrib.get("id", "")
        if not eid:
            continue
        tname = e.attrib.get("template", "entity")
        cat, props = resolve_template_chain(tname)

        pnode = e.find("properties")
        if pnode is not None:
            for p in pnode:
                props[p.attrib.get("name", "")] = dict(p.attrib)

        # Model ID override
        model_id = eid
        mid_prop = props.get("mvz2:modelId")
        if mid_prop and "value" in mid_prop:
            raw_mid = mid_prop["value"]
            if raw_mid.startswith("mvz2:"):
                raw_mid = raw_mid[len("mvz2:") :]
            if raw_mid.startswith("entity."):
                raw_mid = raw_mid[len("entity.") :]
            model_id = raw_mid

        # Scale from displayScale / scale
        scale = 1.0
        for sk in ("mvz2:displayScale", "mvz2:scale"):
            sp = props.get(sk)
            if sp and "x" in sp:
                try:
                    sx = float(sp["x"])
                    sy = float(sp.get("y", sx))
                    scale *= (abs(sx) + abs(sy)) * 0.5
                except ValueError:
                    pass

        # Bounds size fallback
        sz_w, sz_h = 0.0, 0.0
        sz = props.get("mvz2:size")
        if sz and "x" in sz and "y" in sz:
            try:
                sz_w = float(sz["x"])
                sz_h = float(sz["y"])
            except ValueError:
                pass

        entities.append(
            {
                "id": eid,
                "name": e.attrib.get("name", ""),
                "category": cat,
                "model_id": model_id,
                "scale": round(scale, 4),
                "size_w": sz_w,
                "size_h": sz_h,
            }
        )

    return entities


def parse_models_xml() -> dict[tuple[str, str], dict]:
    root = ET.parse(MVZ2_DIR / "metas" / "models.xml").getroot()
    out: dict[tuple[str, str], dict] = {}
    for m in root.findall("model"):
        mtype = m.attrib.get("type", "")
        mname = m.attrib.get("name", "")
        mpath = m.attrib.get("path", "")
        rel = mpath.replace("mvz2:", "") + ".prefab"
        out[(mtype, mname)] = {
            "path": MVZ2_DIR / "models" / rel,
            "width": float(m.attrib.get("width", 64)),
            "height": float(m.attrib.get("height", 64)),
            "xOffset": float(m.attrib.get("xOffset", 0)),
            "yOffset": float(m.attrib.get("yOffset", 0)),
        }
    return out


def parse_armors_xml() -> list[dict]:
    root = ET.parse(MVZ2_DIR / "metas" / "armors.xml").getroot()
    armors: list[dict] = []
    for entry in root.findall(".//entries/entry"):
        aid = entry.attrib.get("id", "")
        if aid:
            armors.append({"id": aid, "armor_type": entry.attrib.get("type", "")})
    return armors


def main() -> int:
    print("============================================================")
    print("  MVZ2 Unity -> HeapsPort Entity Visuals Exporter")
    print("============================================================")

    guid_to_sprite, rel_to_sheet = load_sprite_manifests()
    print(f"[1/4] Loaded sprite manifests: {len(rel_to_sheet)} existing sprites, {len(guid_to_sprite)} GUIDs")

    prefab_guid_to_path, prefab_path_to_guid = build_prefab_guid_index()
    print(f"[2/4] Indexed {len(prefab_guid_to_path)} Unity .prefab GUIDs across Assets/")

    resolver = PrefabResolver(prefab_guid_to_path, prefab_path_to_guid)
    entities = parse_entities_xml()
    models = parse_models_xml()
    armors = parse_armors_xml()
    print(f"[3/4] Parsed {len(entities)} entities, {len(models)} models, {len(armors)} armors")

    visuals: dict[str, dict] = {}
    stats = {
        "from_prefab_parts": 0,
        "from_particle_fallback": 0,
        "from_name_fallback": 0,
        "unresolved": [],
        "by_category": {},
    }

    def build_entry(
        key_id: str,
        model_type: str,
        model_name: str,
        category: str,
        display_name: str,
        scale: float,
        size_w: float,
        size_h: float,
    ) -> dict:
        m_info = models.get((model_type, model_name))
        width = m_info["width"] if m_info else (size_w if size_w > 0 else 64.0)
        height = m_info["height"] if m_info else (size_h if size_h > 0 else 64.0)
        x_off = m_info["xOffset"] if m_info else 0.0
        y_off = m_info["yOffset"] if m_info else 0.0

        parts: list[dict] = []
        particle_fbs: list[tuple[str, int, float, float]] = []

        if m_info and m_info["path"].exists():
            resolved = resolver.resolve(m_info["path"])
            parts, particle_fbs = extract_visual_parts(resolved, guid_to_sprite)

        primary_sprite = ""
        primary_slice = -1

        if parts:
            prim = choose_primary_part(parts)
            assert prim is not None
            primary_sprite = prim["sprite"]
            primary_slice = prim["slice"]
            stats["from_prefab_parts"] += 1
        elif category != "effect":
            # Non-effect 3D FBX/Mesh models (wither, red_dragon, kraken, rolling_*): prefer real entity sprite over aura particles!
            fb = fallback_sprite_by_id(key_id, model_name, category, rel_to_sheet)
            if fb:
                primary_sprite, primary_slice, fw, fh = fb
                if not m_info and size_w <= 0:
                    width, height = fw, fh
                stats["from_name_fallback"] += 1
            elif particle_fbs:
                primary_sprite, primary_slice, pw, ph = particle_fbs[0]
                if not m_info and size_w <= 0:
                    width, height = pw, ph
                stats["from_particle_fallback"] += 1
            else:
                stats["unresolved"].append(f"mvz2:{key_id} (cat={category}, model={model_name})")
        elif particle_fbs:
            primary_sprite, primary_slice, pw, ph = particle_fbs[0]
            if not m_info and size_w <= 0:
                width, height = pw, ph
            stats["from_particle_fallback"] += 1
        else:
            fb = fallback_sprite_by_id(key_id, model_name, category, rel_to_sheet)
            if fb:
                primary_sprite, primary_slice, fw, fh = fb
                if not m_info and size_w <= 0:
                    width, height = fw, fh
                stats["from_name_fallback"] += 1
            else:
                stats["unresolved"].append(f"mvz2:{key_id} (cat={category}, model={model_name})")

        # Strip internal sorting keys from exported parts
        clean_parts = [
            {k: v for k, v in p.items() if not k.startswith("_")}
            for p in parts
        ]

        stats["by_category"][category] = stats["by_category"].get(category, 0) + 1
        return {
            "sprite": primary_sprite,
            "slice": primary_slice,
            "scale": scale,
            "width": width,
            "height": height,
            "xOffset": x_off,
            "yOffset": y_off,
            "category": category,
            "name": display_name,
            "parts": clean_parts,
        }

    # Export all 359 entities from entities.xml
    for ent in entities:
        visuals[f"mvz2:{ent['id']}"] = build_entry(
            key_id=ent["id"],
            model_type="entity",
            model_name=ent["model_id"],
            category=ent["category"],
            display_name=ent["name"],
            scale=ent["scale"],
            size_w=ent["size_w"],
            size_h=ent["size_h"],
        )

    # Export all 15 armors from armors.xml + any remaining armor models (e.g. boat_item)
    armor_ids_seen = set()
    for arm in armors:
        aid = arm["id"]
        armor_ids_seen.add(aid)
        visuals[f"mvz2:{aid}"] = build_entry(
            key_id=aid,
            model_type="armor",
            model_name=aid,
            category="armor",
            display_name="",
            scale=1.0,
            size_w=32.0,
            size_h=32.0,
        )
    for (mtype, mname), _ in sorted(models.items()):
        if mtype == "armor" and mname not in armor_ids_seen and f"mvz2:{mname}" not in visuals:
            visuals[f"mvz2:{mname}"] = build_entry(
                key_id=mname,
                model_type="armor",
                model_name=mname,
                category="armor",
                display_name="",
                scale=1.0,
                size_w=32.0,
                size_h=32.0,
            )

    # Export extra standalone entity model variants (e.g., starshard.halloween, undead_flying_object_blue, pink_wither, etc.)
    extra_models_added = 0
    for (mtype, mname), _ in sorted(models.items()):
        if mtype == "entity" and f"mvz2:{mname}" not in visuals:
            visuals[f"mvz2:{mname}"] = build_entry(
                key_id=mname,
                model_type="entity",
                model_name=mname,
                category="model_variant",
                display_name="",
                scale=1.0,
                size_w=64.0,
                size_h=64.0,
            )
            extra_models_added += 1

    # Write output atomically
    EXPORT_DIR.mkdir(parents=True, exist_ok=True)
    out_path = EXPORT_DIR / "entity_visuals.json"
    tmp_path = EXPORT_DIR / "entity_visuals.json.tmp"
    tmp_path.write_text(json.dumps(visuals, indent=2, ensure_ascii=False), encoding="utf-8")
    os.replace(tmp_path, out_path)

    # Verify EVERY referenced sprite path exists on disk
    missing_disk = []
    for k, v in visuals.items():
        if v["sprite"] and not (SPRITES_DIR / v["sprite"]).exists():
            missing_disk.append((k, v["sprite"]))
        for p in v["parts"]:
            if p["sprite"] and not (SPRITES_DIR / p["sprite"]).exists():
                missing_disk.append((k, p["sprite"]))

    print(f"[4/4] Exported {len(visuals)} entries ({len(entities)} entities + {len(armors) + 1} armors + {extra_models_added} model variants) -> res/exported/entity_visuals.json")
    print(
        f"  Resolution breakdown: {stats['from_prefab_parts']} from prefab SpriteRenderers | "
        f"{stats['from_particle_fallback']} from ParticleSystem sprites | "
        f"{stats['from_name_fallback']} from naming/blueprint fallback | "
        f"{len(stats['unresolved'])} unresolved"
    )
    print(f"  By category: {stats['by_category']}")
    print(f"  Missing sprite paths on disk: {len(missing_disk)}")
    if stats["unresolved"]:
        print("  Unresolved entries:")
        for u in stats["unresolved"][:30]:
            print(f"    - {u}")
    if missing_disk:
        print("  Missing on disk:")
        for m in missing_disk[:20]:
            print(f"    - {m}")
        return 1
    print("DONE!")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
