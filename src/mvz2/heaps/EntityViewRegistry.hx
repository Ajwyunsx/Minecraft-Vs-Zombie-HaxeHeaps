package mvz2.heaps;

import h2d.Bitmap;
import h2d.Graphics;
import h2d.Object;
import h2d.Tile;
import h3d.Vector;
import mvz2.data.UnityAssetData.EntityVisualEntry;
import mvz2.data.UnityAssetData.EntityVisualPart;
import mvz2.data.UnityAssetData.UnityAnimClip;
import mvz2.heaps.shaders.EntityShader;

typedef ArticulatedPart = {
	name:String,
	lowerName:String,
	bm:Bitmap,
	baseX:Float,
	baseY:Float,
	baseScaleX:Float,
	baseScaleY:Float,
	baseRot:Float,
	baseOrder:Int,
	baseR:Float,
	baseG:Float,
	baseB:Float,
	baseAlpha:Float,
	spritePath:String,
	sliceIdx:Int,
	flipX:Bool,
	flipY:Bool,
	currentSlice:Int
};

/**
 * Live articulated visual instance assembled by `EntityViewRegistry` for any of the 411
 * MVZ2 entities/armors/variants or 9 Ch2-Ch7 Boss rigs (`boss_anims.json`).
 */
class EntityRigInstance {
	public final entityId:String;
	public final bossKey:Null<String>;
	public final entry:Null<EntityVisualEntry>;
	public final category:String;
	public final root:Object;
	public final animRoot:Object;
	public final parts:Array<ArticulatedPart> = [];
	public final partsByLowerName:Map<String, Array<ArticulatedPart>> = new Map();

	public var statusOverlay:Null<Graphics> = null;
	public var armorRoot:Null<Object> = null;
	public var attachedArmorId:String = "";
	public var shader:Null<EntityShader> = null;

	public var activeClip:Null<UnityAnimClip> = null;
	public var clipName:String = "";
	public var clipTime:Float = 0.0;
	public var clipLoop:Bool = true;
	public var clipSpeed:Float = 1.0;

	public var width:Float = 64.0;
	public var height:Float = 64.0;
	public var facingSign:Float = 1.0;
	public var phaseSeed:Float = 0.0;

	final registry:EntityViewRegistry;

	public function new(registry:EntityViewRegistry, entityId:String, bossKey:Null<String>, entry:Null<EntityVisualEntry>, parent:Object, ?shader:EntityShader) {
		this.registry = registry;
		this.entityId = entityId;
		this.bossKey = bossKey;
		this.entry = entry;
		this.category = entry != null ? entry.category : "";
		this.shader = shader;
		if (entry != null) {
			this.width = entry.width > 0 ? entry.width : 64.0;
			this.height = entry.height > 0 ? entry.height : 64.0;
		}
		this.root = new Object(parent);
		this.animRoot = new Object(root);
	}

	/** Convenience wrapper around `registry.playBossAnim(this, ...)`. */
	public function playBossAnim(bossId:String, clipName:String, ?loop:Bool, speed:Float = 1.0):Bool {
		return registry.playBossAnim(this, bossId, clipName, loop, speed);
	}

	/** Stops any active `UnityAnimClip` and returns parts to rest pose for procedural animation. */
	public function stopBossAnim():Void {
		registry.stopBossAnim(this);
	}

	/** Advances active `UnityAnimClip` or procedural fallback animation. */
	public function update(dt:Float, timeSec:Float, stateKind:String = "idle", isMoving:Bool = false, isAttacking:Bool = false, facingRight:Bool = false):Void {
		registry.updateRig(this, dt, timeSec, stateKind, isMoving, isAttacking, facingRight);
	}

	public function isClipFinished():Bool {
		if (activeClip == null || clipLoop) return false;
		return clipTime >= activeClip.stopTime;
	}

	public function setPartVisible(partName:String, visible:Bool):Void {
		var list = partsByLowerName.get(partName.toLowerCase());
		if (list == null) return;
		for (p in list) p.bm.visible = visible;
	}

	public function dispose():Void {
		root.remove();
		parts.resize(0);
		partsByLowerName.clear();
		activeClip = null;
	}
}

/**
 * Data-driven 1:1 articulated entity & boss visual renderer backed by:
 *   - `res/exported/entity_visuals.json` (all 411 entities, armors, and model variants)
 *   - `res/exported/sprites_extra.json` + `sprites.json` (1,150+ sheets / exact Unity pivots)
 *   - `res/exported/boss_anims.json` (187 keyframed clips across all 9 Ch2-Ch7 boss rigs:
 *     `slenderman`, `nightmareaper`, `seija`, `wither`, `the_giant`, `red_dragon`,
 *     `locked_chest`, `kraken`, `kraken_tentacle`)
 *
 * Also supplies 2D articulated composite rigs cropped from real Minecraft UV sheets for
 * the 3D-mesh bosses (`wither`, `red_dragon`, `kraken`) and one-line status visual effects
 * (`applyVisualStatus` / `applyRigStatus`) for Ch2-Ch7 mechanics.
 */
class EntityViewRegistry {
	static inline final DEG_TO_RAD:Float = 0.017453292519943295;

	final assets:AssetBank;
	var seedCounter:Int = 1;

	public function new(assets:AssetBank) {
		this.assets = assets;
	}

	/** Returns true if `entityId` has an entry in `entity_visuals.json` or a dedicated boss rig. */
	public function hasVisual(entityId:String):Bool {
		if (entityId == null || entityId.length == 0) return false;
		if (assets.getEntityVisual(entityId) != null) return true;
		return normalizeBossKey(entityId) != null;
	}

	/** Returns the parsed `EntityVisualEntry` for an entity or armor ID. */
	public inline function getVisualDef(entityId:String):Null<EntityVisualEntry> {
		return assets.getEntityVisual(entityId);
	}

	/** Returns the parsed `EntityVisualEntry` for an armor ID (`mvz2:leather_cap`, etc.). */
	public inline function getArmorVisual(armorId:String):Null<EntityVisualEntry> {
		return assets.getEntityVisual(armorId);
	}

	/**
	 * Assembles a live `EntityRigInstance` with exact back-to-front `sortingOrder`, local transforms,
	 * flips, colors, alpha, and optional `EntityShader` lighting.
	 */
	public function createRig(entityId:String, parent:Object, ?shader:EntityShader):EntityRigInstance {
		var canonical = normalizeEntityId(entityId);
		var bossKey = normalizeBossKey(canonical);
		var entry = assets.getEntityVisual(canonical);

		var rig = new EntityRigInstance(this, canonical, bossKey, entry, parent, shader);
		rig.phaseSeed = (seedCounter++) * 1.6180339;

		// Dedicated articulated composite rigs for the 3D-mesh bosses whose entity_visuals entry has parts=[]
		if (bossKey == "wither" && (entry == null || entry.parts.length == 0)) {
			buildWitherCompositeRig(rig);
		} else if (bossKey == "red_dragon" && (entry == null || entry.parts.length == 0)) {
			buildRedDragonCompositeRig(rig);
		} else if (bossKey == "kraken" && (entry == null || entry.parts.length == 0)) {
			buildKrakenCompositeRig(rig);
		} else if (bossKey == "kraken_tentacle" && (entry == null || entry.parts.length == 0)) {
			buildKrakenTentacleRig(rig);
		} else if (entry != null && entry.parts.length > 0) {
			buildFromVisualParts(rig, entry);
		} else if (entry != null && entry.sprite != null && entry.sprite.length > 0) {
			buildSingleSpriteRig(rig, entry);
		} else {
			// Safe fallback placeholder so missing visuals never crash rendering
			var fallback = Tile.fromColor(0xD870E0, 36, 36);
			fallback.setCenterRatio(0.5, 1.0);
			addRigPart(rig, "Body", fallback, 0, 0, 1, 1, 0, 0, 1, 1, 1, 1, "", -1, false, false);
		}

		// Auto-start idle clip for Ch2-Ch7 bosses if available
		if (bossKey != null) {
			var idleCandidates = ['${bossKey}_idle', "idle"];
			for (cn in idleCandidates) {
				if (playBossAnim(rig, bossKey, cn, true)) break;
			}
		}

		return rig;
	}

	/**
	 * Attaches an armor visual from `entity_visuals.json` (all 15 `armors.xml` armors) onto `rig.animRoot`.
	 * Replaces any previously attached armor cleanly.
	 */
	public function attachArmor(rig:EntityRigInstance, armorId:String, ?shader:EntityShader):Null<Object> {
		if (rig == null) return null;
		if (rig.armorRoot != null) {
			rig.armorRoot.remove();
			rig.armorRoot = null;
			rig.attachedArmorId = "";
		}
		if (armorId == null || armorId.length == 0) return null;

		var entry = assets.getEntityVisual(armorId);
		if (entry == null) return null;

		var container = new Object(rig.animRoot);
		var useShader = shader != null ? shader : rig.shader;
		if (entry.parts.length > 0) {
			var sorted = sortPartsByOrder(entry.parts);
			for (p in sorted) {
				var tile = assets.getSpriteSlice(p.sprite, p.slice);
				if (tile == null) continue;
				var bm = new Bitmap(tile, container);
				bm.setPosition(p.x, p.y);
				bm.scaleX = p.scaleX * (p.flipX ? -1.0 : 1.0);
				bm.scaleY = p.scaleY * (p.flipY ? -1.0 : 1.0);
				bm.rotation = p.rot * DEG_TO_RAD;
				var rgb = parseHexRgb(p.color);
				bm.color.set(rgb.r, rgb.g, rgb.b, p.alpha);
				if (useShader != null) bm.addShader(useShader);
			}
		} else if (entry.sprite != null && entry.sprite.length > 0) {
			var tile = assets.getSpriteSlice(entry.sprite, entry.slice);
			if (tile != null) {
				var bm = new Bitmap(tile, container);
				bm.setPosition(entry.xOffset, entry.yOffset);
				var sc = entry.scale > 0 ? entry.scale : 1.0;
				bm.setScale(sc);
				if (useShader != null) bm.addShader(useShader);
			}
		}
		rig.armorRoot = container;
		rig.attachedArmorId = armorId;
		return container;
	}

	/**
	 * Starts or switches a `UnityAnimClip` from `boss_anims.json` (or Wave 1 `frankenstein_*` clips)
	 * on `rig`. Preserves playback time if the same clip is already playing (unless non-looping & finished).
	 */
	public function playBossAnim(rig:EntityRigInstance, bossId:String, clipName:String, ?loop:Bool, speed:Float = 1.0):Bool {
		if (rig == null || clipName == null || clipName.length == 0) return false;
		var useBoss = (bossId != null && bossId.length > 0) ? bossId : (rig.bossKey != null ? rig.bossKey : rig.entityId);
		var clip = assets.getBossAnimClip(useBoss, clipName);
		if (clip == null) return false;

		var wantLoop = loop != null ? loop : clip.loopTime;
		if (rig.activeClip == clip && (wantLoop || rig.clipTime < clip.stopTime)) {
			rig.clipLoop = wantLoop;
			rig.clipSpeed = speed;
			return true;
		}
		rig.activeClip = clip;
		rig.clipName = clip.name;
		rig.clipTime = 0.0;
		rig.clipLoop = wantLoop;
		rig.clipSpeed = speed;
		return true;
	}

	/** Stops `UnityAnimClip` playback and resets parts to their exact JSON rest pose. */
	public function stopBossAnim(rig:EntityRigInstance):Void {
		if (rig == null) return;
		rig.activeClip = null;
		rig.clipName = "";
		rig.clipTime = 0.0;
		resetRigToRestPose(rig);
	}

	/**
	 * Advances rig animation for one frame:
	 *   - Evaluates active `UnityAnimClip` (`positionCurves`, `eulerCurves`, `scaleCurves`, `floatCurves`)
	 *     across root & matching bones when playing a boss animation clip.
	 *   - Runs tailored category-aware procedural bob/sway/walk/attack motion for non-boss articulated
	 *     entities (and subtly layers breathing on bosses when a clip only animates a subset of bones).
	 */
	public function updateRig(
		rig:EntityRigInstance,
		dt:Float,
		timeSec:Float,
		stateKind:String = "idle",
		isMoving:Bool = false,
		isAttacking:Bool = false,
		facingRight:Bool = false
	):Void {
		if (rig == null) return;
		var safeDt = dt < 0 ? 0 : (dt > 0.1 ? 0.1 : dt);
		rig.facingSign = facingRight ? -1.0 : 1.0;

		// Reset transforms to clean rest pose before applying clip/procedural deltas
		resetRigToRestPose(rig);

		var appliedClip = false;
		if (rig.activeClip != null) {
			rig.clipTime += safeDt * rig.clipSpeed;
			applyUnityClip(rig, rig.activeClip, rig.clipTime, rig.clipLoop);
			appliedClip = true;
		}

		// Procedural fallback / polish for non-boss entities or idle bosses with no root movement curve
		if (!appliedClip) {
			applyProceduralMotion(rig, timeSec, stateKind, isMoving, isAttacking);
		} else if (rig.bossKey != null && rig.activeClip.positionCurves.length == 0 && rig.activeClip.eulerCurves.length == 0) {
			applyBossSubtleIdle(rig, timeSec);
		}
	}

	/**
	 * One-line Ch2-Ch7 status visual helper applicable to ANY `h2d.Object` (both `EntityRigInstance.root`
	 * and existing Wave 1 `EntityView` roots).
	 * Composes chilled, frozen, asleep, petrified (including `EntityShader.grayscale`), charmed,
	 * shield shimmer, and hurt flash cleanly and reversibly onto all child `Bitmap` nodes.
	 */
	public function applyVisualStatus(
		root:Object,
		chilled:Bool = false,
		frozen:Bool = false,
		asleep:Bool = false,
		petrified:Bool = false,
		charmed:Bool = false,
		shieldRatio:Float = 0.0,
		hurtFlash:Float = 0.0
	):Void {
		if (root == null) return;

		var r = 1.0;
		var g = 1.0;
		var b = 1.0;

		if (chilled) {
			r *= 0.62;
			g *= 0.86;
			b *= 1.0;
		}
		if (frozen) {
			r *= 0.52;
			g *= 0.90;
			b *= 1.0;
		}
		if (asleep) {
			r *= 0.72;
			g *= 0.74;
			b *= 0.92;
		}
		if (petrified) {
			r *= 0.62;
			g *= 0.62;
			b *= 0.64;
		}
		if (charmed) {
			r *= 1.0;
			g *= 0.60;
			b *= 0.88;
		}

		var sh = clampF(shieldRatio, 0.0, 1.0);
		var hf = clampF(hurtFlash, 0.0, 1.0);

		var addR = 0.0;
		var addG = 0.0;
		var addB = 0.0;
		var addA = 0.0;

		if (frozen) {
			addR += 0.06;
			addG += 0.16;
			addB += 0.24;
			addA = Math.max(addA, 0.35);
		}
		if (sh > 0.01) {
			addR += 0.08 * sh;
			addG += 0.20 * sh;
			addB += 0.26 * sh;
			addA = Math.max(addA, 0.40 * sh);
		}
		if (charmed) {
			addR += 0.14;
			addG += 0.02;
			addB += 0.12;
			addA = Math.max(addA, 0.35);
		}
		if (hf > 0.01) {
			addR = Math.min(1.0, addR + 0.85 * hf);
			addG = Math.min(1.0, addG + 0.22 * hf);
			addB = Math.min(1.0, addB + 0.22 * hf);
			addA = Math.max(addA, 0.75 * hf);
		}

		applyStatusRecursive(root, r, g, b, petrified ? 1.0 : 0.0, addR, addG, addB, addA);
	}

	/**
	 * Full status visual pass for an `EntityRigInstance`: applies tint/shader status via `applyVisualStatus`
	 * AND renders crisp translucent status overlays (ice cube for frozen, energy dome for shield,
	 * floating Zs for asleep, rose heart shimmer for charmed, stone frost for petrified).
	 */
	public function applyRigStatus(
		rig:EntityRigInstance,
		chilled:Bool = false,
		frozen:Bool = false,
		asleep:Bool = false,
		petrified:Bool = false,
		charmed:Bool = false,
		shieldRatio:Float = 0.0,
		hurtFlash:Float = 0.0,
		timeSec:Float = 0.0
	):Void {
		if (rig == null) return;
		applyVisualStatus(rig.animRoot, chilled, frozen, asleep, petrified, charmed, shieldRatio, hurtFlash);
		// Preserve per-part base RGB tint from entity_visuals.json on top of composed status tint
		for (p in rig.parts) {
			p.bm.color.r *= p.baseR;
			p.bm.color.g *= p.baseG;
			p.bm.color.b *= p.baseB;
		}

		var needOverlay = frozen || asleep || charmed || shieldRatio > 0.01;
		if (!needOverlay) {
			if (rig.statusOverlay != null) {
				rig.statusOverlay.clear();
				rig.statusOverlay.visible = false;
			}
			return;
		}

		if (rig.statusOverlay == null) {
			rig.statusOverlay = new Graphics(rig.root);
		}
		var g = rig.statusOverlay;
		g.clear();
		g.visible = true;

		var w = Math.max(36.0, Math.min(180.0, rig.width));
		var h = Math.max(36.0, Math.min(180.0, rig.height));

		// Translucent frosted ice crystal encasing frozen entities
		if (frozen) {
			var pad = 6.0;
			g.beginFill(0x7FE4FF, 0.28);
			g.lineStyle(2.0, 0xD8F8FF, 0.78);
			g.drawRoundedRect(-w * 0.5 - pad, -h - pad * 0.5, w + pad * 2.0, h + pad, 6.0);
			g.endFill();
			// Crisp diagonal specular glint across ice face
			g.lineStyle(2.0, 0xFFFFFF, 0.45);
			g.moveTo(-w * 0.35, -h * 0.82);
			g.lineTo(w * 0.22, -h * 0.32);
		}

		// Protective cyan-gold barrier arc when shieldRatio > 0
		if (shieldRatio > 0.01) {
			var sh = clampF(shieldRatio, 0.0, 1.0);
			var pulse = 0.85 + 0.15 * Math.sin(timeSec * 5.0);
			var rad = Math.max(w, h) * 0.54;
			g.beginFill(0x55E0FF, 0.10 * sh * pulse);
			g.lineStyle(2.2, 0x8CF6FF, (0.45 + 0.45 * sh) * pulse);
			g.drawCircle(0, -h * 0.48, rad);
			g.endFill();
		}

		// Floating sleepy "Z" pips above sleeping entities (Dream/Sleepenser)
		if (asleep) {
			var bob = Math.sin(timeSec * 2.4) * 4.0;
			for (i in 0...2) {
				var p = ((timeSec * 0.65 + i * 0.5) % 1.0);
				var zx = 10.0 + p * 16.0;
				var zy = -h - 4.0 - p * 22.0 + bob * 0.3;
				var sz = 5.0 + p * 3.5;
				var a = Math.sin(p * Math.PI) * 0.88;
				g.lineStyle(1.8, 0xC8D4FF, a);
				g.moveTo(zx - sz * 0.5, zy - sz * 0.5);
				g.lineTo(zx + sz * 0.5, zy - sz * 0.5);
				g.lineTo(zx - sz * 0.5, zy + sz * 0.5);
				g.lineTo(zx + sz * 0.5, zy + sz * 0.5);
			}
		}

		// Pulsing hypnotic rose-magenta heart orb above charmed enemies
		if (charmed) {
			var cy = -h - 10.0 + Math.sin(timeSec * 4.2) * 3.5;
			var sc = 0.85 + 0.18 * Math.sin(timeSec * 6.0);
			g.beginFill(0xFF62B8, 0.85);
			g.lineStyle(1.2, 0xFFD4EC, 0.9);
			g.drawCircle(-3.2 * sc, cy - 2.0 * sc, 3.6 * sc);
			g.drawCircle(3.2 * sc, cy - 2.0 * sc, 3.6 * sc);
			g.moveTo(-6.2 * sc, cy - 0.5 * sc);
			g.lineTo(0, cy + 6.5 * sc);
			g.lineTo(6.2 * sc, cy - 0.5 * sc);
			g.endFill();
		}
	}

	public function disposeRig(rig:EntityRigInstance):Void {
		if (rig != null) rig.dispose();
	}

	/** Normalizes any MVZ2 boss entity ID into its `boss_anims.json` key (or null if not a boss). */
	public static function normalizeBossKey(entityId:String):Null<String> {
		if (entityId == null || entityId.length == 0) return null;
		var s = entityId.indexOf(":") >= 0 ? entityId.substr(entityId.indexOf(":") + 1) : entityId;
		return switch (s.toLowerCase()) {
			case "slenderman": "slenderman";
			case "nightmareaper": "nightmareaper";
			case "seija": "seija";
			case "wither": "wither";
			case "the_giant", "giant": "the_giant";
			case "red_dragon": "red_dragon";
			case "locked_chest": "locked_chest";
			case "kraken": "kraken";
			case "kraken_tentacle": "kraken_tentacle";
			case "frankenstein": "frankenstein";
			default: null;
		};
	}

	// =========================================================================
	// Rig Builders
	// =========================================================================

	function buildFromVisualParts(rig:EntityRigInstance, entry:EntityVisualEntry):Void {
		var sorted = sortPartsByOrder(entry.parts);
		var scale = entry.scale > 0 ? entry.scale : 1.0;
		for (p in sorted) {
			var tile = assets.getSpriteSlice(p.sprite, p.slice);
			if (tile == null) continue;
			var rgb = parseHexRgb(p.color);
			addRigPart(
				rig, p.name, tile,
				p.x * scale, p.y * scale,
				p.scaleX * scale, p.scaleY * scale,
				p.rot * DEG_TO_RAD, p.order,
				rgb.r, rgb.g, rgb.b, p.alpha,
				p.sprite, p.slice, p.flipX, p.flipY
			);
		}
	}

	function buildSingleSpriteRig(rig:EntityRigInstance, entry:EntityVisualEntry):Void {
		var tile = assets.getSpriteSlice(entry.sprite, entry.slice);
		if (tile == null) {
			tile = Tile.fromColor(0xD870E0, 36, 36);
			tile.setCenterRatio(0.5, 1.0);
		}
		var sc = entry.scale > 0 ? entry.scale : 1.0;
		addRigPart(
			rig, "Body", tile,
			entry.xOffset, entry.yOffset,
			sc, sc, 0.0, 0,
			1.0, 1.0, 1.0, 1.0,
			entry.sprite, entry.slice, false, false
		);
	}

	/** Articulated 2D composite rig for Ch3 Boss Wither (cropped from real `wither.png` UV faces + `wither_skull.png`). */
	function buildWitherCompositeRig(rig:EntityRigInstance):Void {
		var sheet = assets.getSpriteTile("entity/boss/wither.png");
		if (sheet != null) {
			var shoulder = sheet.sub(6, 32, 76, 16, -38, -8);
			var spine = sheet.sub(0, 48, 24, 24, -12, -12);
			var centerFace = sheet.sub(16, 16, 16, 16, -8, -8);
			var sideFace = sheet.sub(76, 12, 12, 12, -6, -6);

			addRigPart(rig, "Tail", spine, 0, -44, 1.6, 2.0, 0, 0, 1, 1, 1, 1, "entity/boss/wither.png", -1, false, false);
			addRigPart(rig, "Body", shoulder, 0, -88, 1.65, 1.75, 0, 10, 1, 1, 1, 1, "entity/boss/wither.png", -1, false, false);
			addRigPart(rig, "LeftHead", sideFace, -44, -108, 2.6, 2.6, 0, 20, 1, 1, 1, 1, "entity/boss/wither.png", -1, false, false);
			addRigPart(rig, "RightHead", sideFace, 44, -108, 2.6, 2.6, 0, 22, 1, 1, 1, 1, "entity/boss/wither.png", -1, false, false);
			addRigPart(rig, "CenterHead", centerFace, 0, -124, 2.8, 2.8, 0, 30, 1, 1, 1, 1, "entity/boss/wither.png", -1, false, false);
		} else {
			var skull = assets.getSpriteTile("entity/boss/wither_skull.png");
			if (skull != null) {
				var c = skull.clone();
				c.setCenterRatio(0.5, 0.5);
				addRigPart(rig, "CenterHead", c, 0, -96, 1.5, 1.5, 0, 30, 1, 1, 1, 1, "entity/boss/wither_skull.png", -1, false, false);
			}
		}
		var armor = assets.getSpriteTile("entity/boss/wither_armor_white.png");
		if (armor != null) {
			var ac = armor.sub(0, 0, Math.min(armor.width, 64), Math.min(armor.height, 64), -32, -32);
			var p = addRigPart(rig, "Armor", ac, 0, -86, 2.0, 2.2, 0, 40, 0.72, 0.88, 1.0, 0.38, "entity/boss/wither_armor_white.png", -1, false, false);
			p.bm.blendMode = Add;
			p.bm.visible = false;
		}
	}

	/** Articulated 2D composite rig for Ch5 Boss Red Dragon (real 4 wings, scaled torso, tail, and head from `red_dragon.png`). */
	function buildRedDragonCompositeRig(rig:EntityRigInstance):Void {
		var sheet = assets.getSpriteTile("entity/boss/red_dragon.png");
		if (sheet == null) return;

		var wingR = sheet.sub(0, 198, 57, 58, -52, -52);
		var wingL = sheet.sub(114, 198, 56, 58, -4, -52);
		var torso = sheet.sub(64, 0, 48, 64, -24, -32);
		var tailSeg = sheet.sub(0, 64, 64, 24, -4, -12);
		var snout = sheet.sub(112, 30, 64, 32, -32, -16);
		var eyes = sheet.sub(14, 107, 20, 4, -10, -2);

		addRigPart(rig, "RightWing", wingR, 24, -150, 2.6, 2.6, 0.12, 0, 0.90, 0.85, 0.85, 1, "entity/boss/red_dragon.png", -1, false, false);
		addRigPart(rig, "Tail", tailSeg, 68, -110, 2.2, 1.5, 0.16, 10, 1, 1, 1, 1, "entity/boss/red_dragon.png", -1, false, false);
		addRigPart(rig, "Body", torso, 0, -124, 2.3, 2.0, -0.25, 20, 1, 1, 1, 1, "entity/boss/red_dragon.png", -1, false, false);
		addRigPart(rig, "LeftWing", wingL, -16, -158, 2.7, 2.7, -0.14, 30, 1, 1, 1, 1, "entity/boss/red_dragon.png", -1, false, false);
		addRigPart(rig, "Head", snout, -82, -164, 1.9, 1.9, 0.05, 40, 1, 1, 1, 1, "entity/boss/red_dragon.png", -1, false, false);
		addRigPart(rig, "Eyes", eyes, -92, -172, 2.0, 2.0, 0.0, 50, 1, 0.95, 0.4, 1, "entity/boss/red_dragon.png", -1, false, false);
	}

	/** Articulated 2D composite rig for Ch7 Boss Kraken (steel dome, riveted hull, jaws, and dedicated optical/core sprites). */
	function buildKrakenCompositeRig(rig:EntityRigInstance):Void {
		var sheet = assets.getSpriteTile("entity/boss/kraken.png");
		if (sheet != null) {
			var rearHull = sheet.sub(66, 4, 66, 64, -33, -32);
			var lowerHull = sheet.sub(64, 128, 128, 64, -64, -32);
			var dome = sheet.sub(0, 4, 66, 64, -33, -32);
			var jaw = sheet.sub(256, 128, 36, 48, -18, -24);

			addRigPart(rig, "HullBack", rearHull, 14, -148, 2.5, 2.3, 0, 0, 0.85, 0.90, 0.95, 1, "entity/boss/kraken.png", -1, false, false);
			addRigPart(rig, "Body", lowerHull, 0, -76, 1.95, 1.85, 0, 10, 1, 1, 1, 1, "entity/boss/kraken.png", -1, false, false);
			addRigPart(rig, "Head", dome, -10, -156, 2.45, 2.35, 0, 20, 1, 1, 1, 1, "entity/boss/kraken.png", -1, false, false);
			addRigPart(rig, "LeftMouth", jaw, -56, -54, 1.75, 1.75, 0.20, 30, 1, 1, 1, 1, "entity/boss/kraken.png", -1, false, false);
			addRigPart(rig, "RightMouth", jaw, 36, -54, 1.75, 1.75, -0.20, 32, 1, 1, 1, 1, "entity/boss/kraken.png", -1, true, false);
		}
		var core = assets.getSpriteTile("entity/boss/kraken_core.png");
		if (core != null) {
			var c = core.clone();
			c.setCenterRatio(0.5, 0.5);
			addRigPart(rig, "Core", c, -10, -104, 1.35, 1.35, 0, 40, 1, 1, 1, 1, "entity/boss/kraken_core.png", -1, false, false);
		}
		var eyeBlue = assets.getSpriteTile("entity/boss/kraken_eye_blue.png");
		if (eyeBlue != null) {
			var eb = eyeBlue.clone();
			eb.setCenterRatio(0.5, 0.5);
			addRigPart(rig, "EyeBlue", eb, 34, -124, 1.25, 1.25, 0, 45, 1, 1, 1, 1, "entity/boss/kraken_eye_blue.png", -1, false, false);
		}
		var eyeGreen = assets.getSpriteTile("entity/boss/kraken_eye_green.png");
		if (eyeGreen != null) {
			var eg = eyeGreen.clone();
			eg.setCenterRatio(0.5, 0.5);
			addRigPart(rig, "EyeGreen", eg, -54, -124, 1.25, 1.25, 0, 46, 1, 1, 1, 1, "entity/boss/kraken_eye_green.png", -1, false, false);
		}
		var laserEye = assets.getSpriteTile("entity/boss/kraken_eyeball_red.png");
		if (laserEye != null) {
			var le = laserEye.clone();
			le.setCenterRatio(0.5, 0.5);
			addRigPart(rig, "LaserEye", le, -10, -162, 1.15, 1.15, 0, 50, 1, 1, 1, 1, "entity/boss/kraken_eyeball_red.png", -1, false, false);
		}
	}

	/** Articulated tentacle rig for `mvz2:kraken_tentacle` with optional weapon heads. */
	function buildKrakenTentacleRig(rig:EntityRigInstance):Void {
		var tent = assets.getSpriteTile("entity/boss/kraken_tentacle.png");
		if (tent != null) {
			var segH = Math.max(16.0, tent.height * 0.25);
			for (i in 0...4) {
				var sub = tent.sub(0, i * segH, tent.width, segH, -tent.width * 0.5, -segH * 0.5);
				addRigPart(rig, 'segment${i + 1}', sub, 0, -18.0 - i * 24.0, 1.1, 1.1, 0, i * 10, 1, 1, 1, 1, "entity/boss/kraken_tentacle.png", -1, false, false);
			}
		}
		var gatlin = assets.getSpriteTile("entity/boss/kraken_gatlin.png");
		if (gatlin != null) {
			var g = gatlin.clone();
			g.setCenterRatio(0.5, 0.5);
			var p = addRigPart(rig, "Gatlin", g, -6, -104, 1.0, 1.0, 0, 50, 1, 1, 1, 1, "entity/boss/kraken_gatlin.png", -1, false, false);
			p.bm.visible = false;
		}
	}

	function addRigPart(
		rig:EntityRigInstance,
		name:String,
		tile:Tile,
		x:Float,
		y:Float,
		scaleX:Float,
		scaleY:Float,
		rotRad:Float,
		order:Int,
		r:Float,
		g:Float,
		b:Float,
		alpha:Float,
		spritePath:String,
		sliceIdx:Int,
		flipX:Bool,
		flipY:Bool
	):ArticulatedPart {
		var bm = new Bitmap(tile, rig.animRoot);
		bm.setPosition(x, y);
		var sx = scaleX * (flipX ? -1.0 : 1.0);
		var sy = scaleY * (flipY ? -1.0 : 1.0);
		bm.scaleX = sx;
		bm.scaleY = sy;
		bm.rotation = rotRad;
		bm.color.set(r, g, b, alpha);
		if (rig.shader != null) bm.addShader(rig.shader);

		var low = name.toLowerCase();
		var part:ArticulatedPart = {
			name: name,
			lowerName: low,
			bm: bm,
			baseX: x,
			baseY: y,
			baseScaleX: sx,
			baseScaleY: sy,
			baseRot: rotRad,
			baseOrder: order,
			baseR: r,
			baseG: g,
			baseB: b,
			baseAlpha: alpha,
			spritePath: spritePath,
			sliceIdx: sliceIdx,
			flipX: flipX,
			flipY: flipY,
			currentSlice: sliceIdx
		};
		rig.parts.push(part);
		var bucket = rig.partsByLowerName.get(low);
		if (bucket == null) {
			bucket = [];
			rig.partsByLowerName.set(low, bucket);
		}
		bucket.push(part);
		return part;
	}

	// =========================================================================
	// UnityAnimClip Evaluation & Procedural Fallbacks
	// =========================================================================

	function resetRigToRestPose(rig:EntityRigInstance):Void {
		rig.animRoot.setPosition(0, 0);
		rig.animRoot.scaleX = rig.facingSign;
		rig.animRoot.scaleY = 1.0;
		rig.animRoot.rotation = 0.0;
		for (p in rig.parts) {
			p.bm.setPosition(p.baseX, p.baseY);
			p.bm.scaleX = p.baseScaleX;
			p.bm.scaleY = p.baseScaleY;
			p.bm.rotation = p.baseRot;
			p.bm.color.set(p.baseR, p.baseG, p.baseB, p.baseAlpha);
		}
	}

	function applyUnityClip(rig:EntityRigInstance, clip:UnityAnimClip, timeSec:Float, loop:Bool):Void {
		var wt = clip.wrapTimeLoop(timeSec, loop);

		// 1. Position curves (delta from t=0 converted Unity meters -> Heaps px, Y inverted)
		for (c in clip.positionCurves) {
			if (c.keys.length == 0) continue;
			var cur = UnityAnimClip.evalVec3Keys(c.keys, wt);
			var ref0 = c.keys[0];
			var dx = (cur.x - ref0.x) * 100.0;
			var dy = -(cur.y - ref0.y) * 100.0;

			if (isRootCurvePath(c.path)) {
				rig.animRoot.x += dx;
				rig.animRoot.y += dy;
			} else {
				var targets = findCurveTargets(rig, c.path);
				for (p in targets) {
					p.bm.x += dx;
					p.bm.y += dy;
				}
			}
		}

		// 2. Euler Z rotation curves (delta from t=0, Unity CCW -> Heaps CW)
		for (c in clip.eulerCurves) {
			if (c.keys.length == 0) continue;
			var cur = UnityAnimClip.evalVec3Keys(c.keys, wt);
			var ref0 = c.keys[0];
			var dRot = -(cur.z - ref0.z) * DEG_TO_RAD;

			if (isRootCurvePath(c.path)) {
				rig.animRoot.rotation += dRot;
			} else {
				var targets = findCurveTargets(rig, c.path);
				for (p in targets) {
					p.bm.rotation += dRot;
				}
			}
		}

		// 3. Scale curves (ratio relative to t=0)
		for (c in clip.scaleCurves) {
			if (c.keys.length == 0) continue;
			var cur = UnityAnimClip.evalVec3Keys(c.keys, wt);
			var ref0 = c.keys[0];
			var rx = Math.abs(ref0.x) > 0.001 ? (cur.x / ref0.x) : cur.x;
			var ry = Math.abs(ref0.y) > 0.001 ? (cur.y / ref0.y) : cur.y;

			if (isRootCurvePath(c.path)) {
				rig.animRoot.scaleX *= rx;
				rig.animRoot.scaleY *= ry;
			} else {
				var targets = findCurveTargets(rig, c.path);
				for (p in targets) {
					p.bm.scaleX *= rx;
					p.bm.scaleY *= ry;
				}
			}
		}

		// 4. Float curves (m_IsActive visibility, m_Color channels, sprite slice index swaps)
		for (c in clip.floatCurves) {
			if (c.keys.length == 0) continue;
			var val = UnityAnimClip.evalFloatKeys(c.keys, wt);
			var targets = findCurveTargets(rig, c.path);
			if (targets.length == 0) continue;
			switch (c.attribute) {
				case "m_IsActive":
					var vis = val >= 0.5;
					for (p in targets) p.bm.visible = vis;
				case "m_Color.r":
					for (p in targets) p.bm.color.r = clampF(val, 0.0, 1.0);
				case "m_Color.g":
					for (p in targets) p.bm.color.g = clampF(val, 0.0, 1.0);
				case "m_Color.b":
					for (p in targets) p.bm.color.b = clampF(val, 0.0, 1.0);
				case "m_Color.a":
					for (p in targets) p.bm.color.a = clampF(val, 0.0, 1.0);
				case "index":
					var idx = Math.round(val);
					for (p in targets) {
						if (p.spritePath.length > 0 && idx != p.currentSlice) {
							var nextTile = assets.getSpriteSlice(p.spritePath, idx);
							if (nextTile != null) {
								p.bm.tile = nextTile;
								p.currentSlice = idx;
							}
						}
					}
				default:
			}
		}
	}

	function applyProceduralMotion(rig:EntityRigInstance, timeSec:Float, stateKind:String, isMoving:Bool, isAttacking:Bool):Void {
		var t = timeSec + rig.phaseSeed;
		switch (rig.category) {
			case "contraption":
				var breathe = Math.sin(t * 3.2);
				rig.animRoot.scaleY = 1.0 + breathe * 0.035;
				rig.animRoot.scaleX = rig.facingSign * (1.0 - breathe * 0.02);
				if (isAttacking || stateKind == "attack") {
					var kick = Math.sin(t * 16.0);
					rig.animRoot.x -= kick * 3.5 * rig.facingSign;
					rig.animRoot.rotation = -kick * 0.06;
				}
			case "enemy":
				if (stateKind == "dead" || stateKind == "die") {
					rig.animRoot.rotation = 1.35 * rig.facingSign;
					rig.animRoot.y = 6.0;
				} else if (isAttacking || stateKind == "attack") {
					var lunge = Math.sin(t * 11.0);
					rig.animRoot.rotation = -0.14 * lunge * rig.facingSign;
					rig.animRoot.x -= Math.max(0.0, lunge) * 5.0 * rig.facingSign;
				} else if (isMoving || stateKind == "walk" || stateKind == "move") {
					var stride = Math.sin(t * 7.2);
					rig.animRoot.y = -Math.abs(stride) * 3.5;
					rig.animRoot.rotation = stride * 0.055;
				} else {
					var idle = Math.sin(t * 2.6);
					rig.animRoot.scaleY = 1.0 + idle * 0.025;
				}
			case "boss":
				applyBossSubtleIdle(rig, timeSec);
				if (isAttacking || stateKind == "attack") {
					rig.animRoot.x -= Math.sin(t * 12.0) * 6.0 * rig.facingSign;
				}
			case "pickup":
				rig.animRoot.y = Math.sin(t * 4.2) * 5.0;
				rig.animRoot.rotation = Math.sin(t * 2.4) * 0.07;
			case "cart":
				if (isMoving) {
					rig.animRoot.y = -Math.abs(Math.sin(t * 24.0)) * 2.5;
				}
			case "projectile":
				rig.animRoot.y = Math.sin(t * 14.0) * 1.2;
			default:
				if (isMoving) {
					rig.animRoot.y = -Math.abs(Math.sin(t * 6.5)) * 2.0;
				}
		}
	}

	function applyBossSubtleIdle(rig:EntityRigInstance, timeSec:Float):Void {
		var t = timeSec + rig.phaseSeed;
		rig.animRoot.y += Math.sin(t * 2.2) * 4.5;
		// Animate wings / tentacles / heads gently if present on composite or JSON boss rigs
		for (p in rig.parts) {
			if (p.lowerName.indexOf("wing") >= 0) {
				var sign = p.lowerName.indexOf("left") >= 0 ? -1.0 : 1.0;
				p.bm.rotation += Math.sin(t * 5.0) * 0.22 * sign;
			} else if (p.lowerName.indexOf("tentacle") >= 0 || StringTools.startsWith(p.lowerName, "segment")) {
				p.bm.rotation += Math.sin(t * 3.4 + p.baseOrder * 0.15) * 0.14;
			} else if (p.lowerName == "lefthead" || p.lowerName == "righthead") {
				var sign = p.lowerName == "lefthead" ? -1.0 : 1.0;
				p.bm.y += Math.sin(t * 3.0 + sign) * 3.5;
			}
		}
	}

	// =========================================================================
	// Internal Curve Matching, Status Recursion & Parsing Utilities
	// =========================================================================

	static function isRootCurvePath(path:String):Bool {
		if (path == null || path.length == 0) return true;
		var low = path.toLowerCase();
		return low == "root"
			|| low == "root/center"
			|| low == "root/center/main"
			|| low == "root/center/main/all"
			|| low == "root/center/main/chest"
			|| low == "root/center/main/kraken"
			|| low == "root/center/main/wither";
	}

	static function findCurveTargets(rig:EntityRigInstance, path:String):Array<ArticulatedPart> {
		if (path == null || path.length == 0) return [];
		var slash = path.lastIndexOf("/");
		var leaf = (slash >= 0 ? path.substr(slash + 1) : path).toLowerCase();
		var direct = rig.partsByLowerName.get(leaf);
		if (direct != null && direct.length > 0) return direct;

		// Try parent segment name if leaf is generic "Sprite" or "Model"
		if (slash > 0 && (leaf == "sprite" || leaf == "model" || leaf == "renderer")) {
			var prev = path.substr(0, slash);
			var pSlash = prev.lastIndexOf("/");
			var parentLeaf = (pSlash >= 0 ? prev.substr(pSlash + 1) : prev).toLowerCase();
			var pDirect = rig.partsByLowerName.get(parentLeaf);
			if (pDirect != null && pDirect.length > 0) return pDirect;
		}

		// Soft substring match for composite bones (e.g., "LeftWingParent" -> "LeftWing")
		var out:Array<ArticulatedPart> = [];
		for (p in rig.parts) {
			if (p.lowerName.length >= 3 && (leaf.indexOf(p.lowerName) >= 0 || p.lowerName.indexOf(leaf) >= 0)) {
				out.push(p);
			}
		}
		return out;
	}

	static function applyStatusRecursive(
		obj:Object,
		r:Float,
		g:Float,
		b:Float,
		gray:Float,
		addR:Float,
		addG:Float,
		addB:Float,
		addA:Float
	):Void {
		if (Std.isOfType(obj, Bitmap)) {
			var bm:Bitmap = cast obj;
			bm.color.r = r;
			bm.color.g = g;
			bm.color.b = b;
			var es = bm.getShader(EntityShader);
			if (es != null) {
				es.grayscale = gray;
				es.colorOffset.set(addR, addG, addB, addA);
				bm.colorAdd = null;
			} else if (addA > 0.005) {
				if (bm.colorAdd == null) bm.colorAdd = new Vector(addR * addA, addG * addA, addB * addA)
				else bm.colorAdd.set(addR * addA, addG * addA, addB * addA);
			} else {
				bm.colorAdd = null;
			}
		}
		for (i in 0...obj.numChildren) {
			applyStatusRecursive(obj.getChildAt(i), r, g, b, gray, addR, addG, addB, addA);
		}
	}

	static function sortPartsByOrder(parts:Array<EntityVisualPart>):Array<EntityVisualPart> {
		var indexed:Array<{idx:Int, part:EntityVisualPart}> = [];
		for (i in 0...parts.length) indexed.push({idx: i, part: parts[i]});
		indexed.sort((a, b) -> {
			var diff = a.part.order - b.part.order;
			return diff != 0 ? diff : (a.idx - b.idx);
		});
		return [for (item in indexed) item.part];
	}

	static function normalizeEntityId(id:String):String {
		if (id == null || id.length == 0) return "";
		return id.indexOf(":") >= 0 ? id : 'mvz2:$id';
	}

	static function parseHexRgb(hex:String):{r:Float, g:Float, b:Float} {
		if (hex == null || hex.length < 6) return {r: 1.0, g: 1.0, b: 1.0};
		var s = StringTools.startsWith(hex, "#") ? hex.substr(1) : hex;
		if (s.length < 6) return {r: 1.0, g: 1.0, b: 1.0};
		var val = Std.parseInt("0x" + s.substr(0, 6));
		if (val == null) return {r: 1.0, g: 1.0, b: 1.0};
		return {
			r: ((val >> 16) & 0xFF) / 255.0,
			g: ((val >> 8) & 0xFF) / 255.0,
			b: (val & 0xFF) / 255.0
		};
	}

	static inline function clampF(v:Float, lo:Float, hi:Float):Float {
		return v < lo ? lo : (v > hi ? hi : v);
	}
}
