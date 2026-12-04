package mvz2.heaps;

import h2d.Bitmap;
import h2d.Graphics;
import h2d.Layers;
import h2d.Object;
import h2d.Tile;
import mvz2.vanilla.VanillaIDs;
import mvz2.vanilla.stages.AreaMechanics;
import mvz2.vanilla.stages.AreaMechanics.AreaRuntimeState;
import pvzengine.level.Entity;
import pvzengine.level.EntityTypes;
import pvzengine.level.LevelEngine;
import pvzengine.tools.Vec3;

typedef RainDrop = {
	bm:Bitmap,
	x:Float,
	y:Float,
	speed:Float
};

/**
 * 1:1 MVZ2 Level Renderer across ALL 8 Areas / 7 Chapters + Prologue:
 *   - Data-driven AreaRenderer (Day, Halloween/Cloudy, Dream/Nightmare + PoolShader + Darkness, Castle sloped roof + Candles,
 *     Mausoleum + VolumeLight, Ship scrolling sky/clouds, Palace + RodLights + VolumeLight, Mountain river + waterfall + bridge)
 *   - ChapterEffects wired directly to `engine.onSpawnEffect` for all 24 Ch2-Ch7 & Boss VFX
 *   - Shared EntityViewRegistry rendering all 411 Ch1-Ch7 entities, armors & 9 Boss rigs
 *   - Seija `engine.reverseMode` (`ReverseShader`) & Nightmare `engine.darknessLevel` (`NightmareDarknessShader`)
 *   - XML-driven 2D Lightmap + static area lights + Stage 1-11 Thunderstorm weather preserved 100% intact
 */
class LevelRenderer {
	public static inline final VIEW_WIDTH:Int = 1024;
	public static inline final VIEW_HEIGHT:Int = 600;
	public static inline final CAMERA_LAWN_X:Float = 20.0;
	public static inline final CAMERA_PREVIEW_X:Float = 365.0;

	public final lighting:LightingPass;
	public final particles:UnityParticleSystem;
	public final areaRenderer:AreaRenderer;
	public final chapterEffects:ChapterEffects;
	public final entityRegistry:EntityViewRegistry;
	public var areaRuntimeState:Null<AreaRuntimeState> = null;
	public var cameraX:Float = CAMERA_LAWN_X;
	public var hideCarts:Bool = false;

	final engine:LevelEngine;
	final assets:AssetBank;
	final worldLayer:Object;
	final bgContainer:Object;
	final gridOverlay:Graphics;
	final shadowLayer:Object;
	final entityLayer:Layers;
	final ghostLayer:Object;
	final fgAreaContainer:Object;
	final rainLayer:Object;
	final rainDrops:Array<RainDrop> = [];

	final views:Map<Int, EntityView> = new Map();
	final activeIdsCache:Map<Int, Bool> = new Map();
	final toDeleteCache:Array<Int> = [];
	final previewEntities:Array<Entity> = [];
	var gridOverlayHasContent:Bool = false;
	var ghostObj:Null<Object> = null;
	var ghostId:String = "";
	var currentAreaId:String = VanillaIDs.AREA_DAY;
	var currentPreset:String = "default";
	var defaultAreaState:AreaRuntimeState = new AreaRuntimeState(AreaMechanics.AREA_DAY);
	var emberTimer:Float = 0.0;
	var sparkTimer:Float = 0.0;
	var rainSfxTimer:Float = 0.0;
	var reverseBlend:Float = 0.0;
	var darknessDiscActive:Bool = false;

	public function new(engine:LevelEngine, assets:AssetBank, parent:Object) {
		this.engine = engine;
		this.assets = assets;
		this.lighting = new LightingPass(assets.fxLightCircle);
		this.entityRegistry = new EntityViewRegistry(assets);

		worldLayer = new Object(parent);

		// Layered scene order:
		//   1. bgContainer (AreaRenderer skies, grounds, water pools, rivers, bridges)
		//   2. gridOverlay (tile hover highlights)
		//   3. entityLayer (depth-sorted contraptions, enemies, bosses, projectiles, pickups)
		//   4. ghostLayer (placement preview ghost)
		//   5. particles (Wave 1 UnityParticleSystem) & chapterEffects (Wave 2 24 Ch2-Ch7/Boss VFX)
		//   6. fgAreaContainer (AreaRenderer house covers, gates, pillbox, VolumeLight, NightmareDarkness)
		//   7. rainLayer (Ch1 thunderstorm foreground rain streaks)
		bgContainer = new Object(worldLayer);
		gridOverlay = new Graphics(worldLayer);
		shadowLayer = new Object(worldLayer);
		entityLayer = new Layers(worldLayer);
		ghostLayer = new Object(worldLayer);
		particles = new UnityParticleSystem(assets, lighting, worldLayer);
		chapterEffects = new ChapterEffects(worldLayer, lighting, assets, VIEW_WIDTH, VIEW_HEIGHT);
		fgAreaContainer = new Object(worldLayer);
		areaRenderer = new AreaRenderer(assets, lighting, bgContainer, fgAreaContainer);

		rainLayer = new Object(worldLayer);
		rainLayer.visible = false;
		if (assets.fxRain != null) {
			for (_ in 0...56) {
				var bm = new Bitmap(assets.fxRain, rainLayer);
				bm.rotation = 0.175;
				bm.scaleX = 0.65 + Math.random() * 0.35;
				bm.scaleY = 0.75 + Math.random() * 0.45;
				bm.color.set(0.80, 0.90, 1.0, 0.34 + Math.random() * 0.24);
				var rx = Math.random() * (VIEW_WIDTH + 140) - 40;
				var ry = Math.random() * (VIEW_HEIGHT + 120) - 60;
				bm.setPosition(rx, ry);
				rainDrops.push({bm: bm, x: rx, y: ry, speed: 740.0 + Math.random() * 280.0});
			}
		}

		// Auto-bind LevelEngine Wave 2 effect callback to ChapterEffects
		engine.onSpawnEffect = spawnChapterEffect;
	}

	public inline function screenToWorldX(sx:Float):Float return sx + cameraX;
	public inline function screenToWorldZ(sy:Float):Float return VIEW_HEIGHT - sy;
	public inline function worldToScreenX(wx:Float):Float return wx - cameraX;
	public inline function worldToScreenY(wz:Float, wy:Float = 0):Float return VIEW_HEIGHT - (wz + wy);

	public function setVisible(v:Bool):Void {
		worldLayer.visible = v;
	}

	/**
	 * Switches active area backdrop, shaders, lighting, and presets for ANY of the 8 MVZ2 areas / 10 IDs.
	 * Fully backwards-compatible with 1-arg Wave 1 calls (`renderer.setArea(areaId)`).
	 */
	public function setArea(areaId:String, isNightmare:Bool = false, ?preset:String):Void {
		var canonical = AreaMechanics.normalizeAreaId(areaId);
		currentAreaId = canonical;

		var resolvedPreset = preset;
		if (resolvedPreset == null || resolvedPreset.length == 0) {
			var stageId = engine.stage != null ? engine.stage.id.full : "";
			if (canonical == AreaMechanics.AREA_HALLOWEEN && (stageId == VanillaIDs.STAGE_HALLOWEEN_11 || stageId == VanillaIDs.STAGE_HALLOWEEN_6)) {
				resolvedPreset = "cloudy";
			} else if (canonical == AreaMechanics.AREA_SHIP && stageId == VanillaIDs.STAGE_SHIP_11) {
				resolvedPreset = "cloudy";
			} else if (canonical == AreaMechanics.AREA_NIGHTMARE || isNightmare) {
				resolvedPreset = "nightmare";
			} else {
				resolvedPreset = "default";
			}
		}
		currentPreset = resolvedPreset;

		defaultAreaState = new AreaRuntimeState(canonical);
		defaultAreaState.nightmareMode = isNightmare || canonical == AreaMechanics.AREA_NIGHTMARE || resolvedPreset == "nightmare";
		if (canonical == AreaMechanics.AREA_MOUNTAIN) {
			defaultAreaState.waterFlowVelocityX = AreaMechanics.MOUNTAIN_WATER_FLOW_X;
		}

		areaRenderer.setArea(canonical, defaultAreaState.nightmareMode, resolvedPreset);
	}

	/** Live-toggles Dream <-> Nightmare visual preset without resetting entities. */
	public function setNightmareMode(enabled:Bool):Void {
		defaultAreaState.nightmareMode = enabled;
		areaRenderer.setNightmare(enabled);
	}

	/** Routes `LevelEngine.onSpawnEffect` (world X, Z + optional data) into `ChapterEffects` in screen space! */
	public function spawnChapterEffect(effectId:String, worldX:Float, worldZ:Float, ?data:Dynamic):Void {
		if (effectId == null || effectId.length == 0) return;
		var elev = engine.getGroundY(worldX, worldZ);
		var sx = worldToScreenX(worldX);
		var sy = worldToScreenY(worldZ, elev);

		var opts:Dynamic = data;
		if (data != null) {
			// If caller passed world target coords (`tx`/`targetX` + `tz`/`targetZ`), convert to screen space cleanly
			var hasTx = Reflect.hasField(data, "tx") || Reflect.hasField(data, "targetX");
			var hasTz = Reflect.hasField(data, "tz") || Reflect.hasField(data, "targetZ");
			if (hasTx || hasTz) {
				var copy:Dynamic = {};
				for (f in Reflect.fields(data)) {
					Reflect.setField(copy, f, Reflect.field(data, f));
				}
				var rawTx:Dynamic = Reflect.hasField(data, "tx") ? Reflect.field(data, "tx") : Reflect.field(data, "targetX");
				if (rawTx != null) {
					var ftx = Std.parseFloat(Std.string(rawTx));
					if (!Math.isNaN(ftx)) Reflect.setField(copy, "tx", worldToScreenX(ftx));
				}
				if (hasTz) {
					var rawTz:Dynamic = Reflect.hasField(data, "tz") ? Reflect.field(data, "tz") : Reflect.field(data, "targetZ");
					var rawTy:Dynamic = Reflect.field(data, "ty");
					var ftz = rawTz != null ? Std.parseFloat(Std.string(rawTz)) : worldZ;
					var fty = rawTy != null ? Std.parseFloat(Std.string(rawTy)) : 0.0;
					if (!Math.isNaN(ftz)) {
						Reflect.setField(copy, "ty", worldToScreenY(ftz, Math.isNaN(fty) ? 0.0 : fty));
					}
				}
				opts = copy;
			}
		}

		chapterEffects.spawnEffect(effectId, sx, sy, opts);
	}

	/** Spawns visual preview enemies standing on the right road during Blueprint Choosing (supports all 8 areas!). */
	public function spawnPreviewZombies(?areaId:String):Void {
		clearPreviewZombies();
		var rawArea = (areaId != null && areaId.length > 0)
			? areaId
			: (engine.areaId != null && engine.areaId.length > 0 ? engine.areaId : (engine.area != null ? engine.area.id.full : VanillaIDs.AREA_DAY));
		var canonical = AreaMechanics.normalizeAreaId(rawArea);

		var previewSpec:Array<{id:String, x:Float, lane:Int}> = switch (canonical) {
			case AreaMechanics.AREA_HALLOWEEN: [
				{id: VanillaIDs.ZOMBIE, x: 1125.0, lane: 0},
				{id: VanillaIDs.SKELETON, x: 1185.0, lane: 1},
				{id: VanillaIDs.GHOST, x: 1140.0, lane: 2},
				{id: VanillaIDs.IRON_ZOMBIE, x: 1215.0, lane: 3},
				{id: VanillaIDs.FLAG_ZOMBIE, x: 1265.0, lane: 2},
				{id: VanillaIDs.SKELETON, x: 1160.0, lane: 4}
			];
			case AreaMechanics.AREA_DREAM, AreaMechanics.AREA_NIGHTMARE: [
				{id: VanillaIDs.ZOMBIE, x: 1125.0, lane: 0},
				{id: VanillaIDs.SPIDER, x: 1180.0, lane: 1},
				{id: VanillaIDs.GHAST, x: 1150.0, lane: 2},
				{id: VanillaIDs.MOTHER_TERROR, x: 1220.0, lane: 3},
				{id: VanillaIDs.FLAG_ZOMBIE, x: 1265.0, lane: 4},
				{id: VanillaIDs.IRON_ZOMBIE, x: 1165.0, lane: 5}
			];
			case AreaMechanics.AREA_CASTLE: [
				{id: VanillaIDs.ZOMBIE, x: 1125.0, lane: 0},
				{id: VanillaIDs.BERSERKER, x: 1185.0, lane: 1},
				{id: VanillaIDs.MESMERIZER, x: 1145.0, lane: 2},
				{id: VanillaIDs.DULLAHAN, x: 1220.0, lane: 3},
				{id: VanillaIDs.FLAG_ZOMBIE, x: 1265.0, lane: 2},
				{id: VanillaIDs.SKELETON, x: 1160.0, lane: 4}
			];
			case AreaMechanics.AREA_MAUSOLEUM, AreaMechanics.AREA_MAUSOLEUM_MINIGAME: [
				{id: VanillaIDs.SKELETON_WARRIOR, x: 1130.0, lane: 0},
				{id: VanillaIDs.SKELETON_MAGE, x: 1185.0, lane: 1},
				{id: VanillaIDs.TALISMAN_ZOMBIE, x: 1150.0, lane: 2},
				{id: VanillaIDs.FLAG_ZOMBIE, x: 1255.0, lane: 2},
				{id: VanillaIDs.IRON_ZOMBIE, x: 1205.0, lane: 3}
			];
			case AreaMechanics.AREA_SHIP: [
				{id: VanillaIDs.ZOMBIE, x: 1125.0, lane: 0},
				{id: VanillaIDs.CANNONEER_ZOMBIE, x: 1185.0, lane: 1},
				{id: VanillaIDs.UNDEAD_FLYING_OBJECT, x: 1150.0, lane: 2},
				{id: VanillaIDs.POP_CAPTAIN, x: 1220.0, lane: 3},
				{id: VanillaIDs.FLAG_ZOMBIE, x: 1265.0, lane: 2},
				{id: VanillaIDs.ZOMBIE_CLOUD, x: 1165.0, lane: 4}
			];
			case AreaMechanics.AREA_PALACE: [
				{id: VanillaIDs.ZOMBIE, x: 1125.0, lane: 0},
				{id: VanillaIDs.HACKER, x: 1185.0, lane: 1},
				{id: VanillaIDs.NETHER_HUNTER, x: 1145.0, lane: 2},
				{id: VanillaIDs.NETHER_MAGE, x: 1220.0, lane: 3},
				{id: VanillaIDs.ZOMBIE_CAT, x: 1170.0, lane: 4},
				{id: VanillaIDs.FLAG_ZOMBIE, x: 1265.0, lane: 5}
			];
			case AreaMechanics.AREA_MOUNTAIN: [
				{id: VanillaIDs.DROWNED, x: 1125.0, lane: 0},
				{id: VanillaIDs.HOOKSHOT_DROWNED, x: 1185.0, lane: 1},
				{id: VanillaIDs.BUBBLE_GUN_GURGLE, x: 1150.0, lane: 2},
				{id: VanillaIDs.CREAKING, x: 1220.0, lane: 3},
				{id: VanillaIDs.AXOLOTL_SUIT, x: 1175.0, lane: 4},
				{id: VanillaIDs.FLAG_ZOMBIE, x: 1265.0, lane: 5}
			];
			default: [
				{id: VanillaIDs.ZOMBIE, x: 1125.0, lane: 0},
				{id: VanillaIDs.LEATHER_ZOMBIE, x: 1185.0, lane: 1},
				{id: VanillaIDs.ZOMBIE, x: 1140.0, lane: 2},
				{id: VanillaIDs.IRON_ZOMBIE, x: 1215.0, lane: 3},
				{id: VanillaIDs.FLAG_ZOMBIE, x: 1265.0, lane: 2},
				{id: VanillaIDs.LEATHER_ZOMBIE, x: 1160.0, lane: 4}
			];
		};

		var fakeId = -100;
		var maxLane:Int = engine.maxLaneCount > 0 ? engine.maxLaneCount : 1;
		for (spec in previewSpec) {
			var def = engine.getEntityDefinition(spec.id);
			if (def == null) def = engine.getEntityDefinition(VanillaIDs.ZOMBIE);
			if (def == null) continue;
			var lane:Int = spec.lane < maxLane ? spec.lane : (maxLane - 1);
			var z = engine.getEntityLaneZ(lane);
			var gy = engine.getGroundY(spec.x, z);
			var e = new Entity(fakeId--, engine, def, new Vec3(spec.x, gy, z), 999 + (-fakeId));
			e.init();
			e.state = Entity.STATE_IDLE;
			previewEntities.push(e);
		}
	}

	public function clearPreviewZombies():Void {
		for (pe in previewEntities) {
			var v = views.get(pe.id);
			if (v != null) {
				v.dispose();
				views.remove(pe.id);
			}
		}
		previewEntities.resize(0);
	}

	function getContraptionTile(id:String):Tile {
		var vis = assets.getEntityVisual(id);
		if (vis != null && vis.sprite != null && vis.sprite.length > 0) {
			var t = assets.getSpriteSlice(vis.sprite, vis.slice);
			if (t != null) return t;
		}
		return assets.getContraptionIcon(id);
	}

	public function spawnVfx(ev:VfxEvent):Void {
		var sx = worldToScreenX(ev.x);
		var sy = worldToScreenY(ev.z, ev.y);
		var gy = worldToScreenY(ev.z, engine.getGroundY(ev.x, ev.z));

		switch (ev.kind) {
			case "explosion":
				particles.spawnExplosion(sx, sy, gy, ev.radius);
			case "dirt_rise":
				particles.spawnDirtRise(sx, sy, gy);
			case "evoke":
				particles.spawnEvoke(sx, sy, gy);
			case "broken_armor":
				var tile = ev.extra == VanillaIDs.IRON_HELMET ? assets.ironHelmetFrames[2] : assets.leatherCapFrames[2];
				particles.spawnBrokenArmor(sx, sy, gy, tile);
			case "piston_palm":
				particles.spawnBrokenArmor(sx, sy, gy, assets.punchtonFrames[1]);
			case "magichest_smoke":
				particles.spawnDustPuff(sx, sy, gy, 1.0, 0.8, 1.0);
			case "armor_crack":
				var tile = ev.extra == VanillaIDs.IRON_HELMET ? assets.ironHelmetFrames[1] : assets.leatherCapFrames[1];
				particles.spawnDigChips(sx, sy, gy, tile);
			case "gore":
				var fatal = (ev.extra == "fatal" || ev.extra == "skeleton_fatal");
				var headTile = ev.extra == "skeleton_fatal" ? assets.skeletonHead : (fatal && ev.radius <= 20 ? assets.zombieHead : null);
				particles.spawnGore(sx, sy, gy, fatal, headTile);
			case "fragment":
				var idStr = ev.extra != null ? ev.extra : VanillaIDs.DISPENSER;
				particles.spawnSpriteFragments(sx, sy, gy, getContraptionTile(idStr));
				particles.spawnDustPuff(sx, gy - 12, gy, 0.78, 0.72, 0.64);
			case "dig_chip":
				var idStr = ev.extra != null ? ev.extra : VanillaIDs.OBSIDIAN;
				particles.spawnDigChips(sx, sy, gy, getContraptionTile(idStr));
			case "muzzle_flash":
				particles.spawnMuzzleFlash(sx, sy, gy);
			case "hit":
				particles.spawnHitSparks(sx, sy, gy, 1.0, 0.92, 0.65);
			case "plant":
				particles.spawnDustPuff(sx, gy - 8, gy, 0.78, 0.90, 0.62);
			case "dig":
				if (ev.extra != null) {
					particles.spawnSpriteFragments(sx, sy, gy, getContraptionTile(ev.extra));
				}
				particles.spawnDustPuff(sx, gy - 10, gy, 0.72, 0.62, 0.50);
			case "redstone":
				particles.spawnHitSparks(sx, sy, gy, 1.0, 0.25, 0.20);
			case "thunder_bolt":
				particles.spawnThunderBolt(sx, gy);
			case "electric_arc":
				var dx = sx - 120.0;
				var dy = sy;
				if (ev.extra != null) {
					var parts = ev.extra.split(",");
					if (parts.length >= 3) {
						var tx = Std.parseFloat(parts[0]);
						var ty = Std.parseFloat(parts[1]);
						var tz = Std.parseFloat(parts[2]);
						if (!Math.isNaN(tx) && !Math.isNaN(ty) && !Math.isNaN(tz)) {
							dx = worldToScreenX(tx);
							dy = worldToScreenY(tz, ty);
						}
					}
				}
				particles.spawnElectricArc(sx, sy, dx, dy, 0.65);
			case "boss_jump_trail":
				particles.spawnBossJumpTrail(sx, sy, gy, ev.extra == "1");
			case "boss_head_drop":
				particles.spawnBossHeadDrop(sx, sy, gy, ev.extra == "1");
			case "boss_shell_case":
				particles.spawnBossShellCase(sx, sy, gy);
			case "shake":
				var ticks = ev.extra != null ? Std.parseInt(ev.extra) : 15;
				var dur = (ticks != null && ticks > 0 ? ticks : 15) / 30.0;
				particles.triggerScreenShake(ev.radius > 0 ? ev.radius : 8.0, dur);
			case "nightmare_portal", "scythe_slash", "slender_static", "seija_reverse_wave",
				"wither_explosion", "wither_beam", "giant_slam", "giant_eye_beam",
				"dragon_breath", "dragon_fireball", "cannon_blast", "water_splash",
				"ink_splatter", "tentacle_ripple", "lightning_chain", "lock_chain",
				"ice_crystal", "charm_heart", "sleep_zzz", "petrify_dust",
				"starshard_burst", "evoke_ring", "heal_plus", "fire_burn":
				chapterEffects.spawnEffect(ev.kind, sx, sy, {radius: ev.radius, color: ev.color});
			default:
				particles.spawnHitSparks(sx, sy, gy, 1.0, 1.0, 1.0);
		}
	}

	public function renderLighting(engine3d:h3d.Engine):Void {
		lighting.render(engine3d);
	}

	public function update(dt:Float, timeSec:Float, selectedSeed:Int, digMode:Bool, starshardMode:Bool, mouseX:Float, mouseY:Float, allowGridHover:Bool):Void {
		// Auto-sync area if engine.areaId changed externally (e.g., StageRegistry / Endless / Arcade transitions)
		if (engine.areaId != null && engine.areaId.length > 0) {
			var normEngineArea = AreaMechanics.normalizeAreaId(engine.areaId);
			if (normEngineArea != currentAreaId) {
				setArea(normEngineArea);
			}
		}

		// Sync Stage 1-11 / 1-6 cloudy preset dynamically on Halloween
		if (currentAreaId == AreaMechanics.AREA_HALLOWEEN) {
			var stageId = engine.stage != null ? engine.stage.id.full : "";
			var wantPreset = (stageId == VanillaIDs.STAGE_HALLOWEEN_11 || stageId == VanillaIDs.STAGE_HALLOWEEN_6) ? "cloudy" : "default";
			if (wantPreset != currentPreset) {
				currentPreset = wantPreset;
				areaRenderer.setPreset(wantPreset);
			}
		}

		// Update LightingPass base Day/Night blend, then apply Ch1 thunderstorm & thunder flash overlays
		lighting.update(dt);

		if (engine.stormActive) {
			var darkMult = 1.0 - Math.min(1.0, engine.stormDarkTicks / 30.0) * 0.5;
			lighting.globalLight.set(
				lighting.globalLight.x * darkMult,
				lighting.globalLight.y * darkMult,
				lighting.globalLight.z * darkMult,
				1.0
			);
		}
		if (engine.thunderTicks > 0) {
			var flash = Math.min(1.0, engine.thunderTicks / 30.0);
			for (color in [lighting.globalLight, lighting.backgroundLight]) {
				color.set(color.x + (1 - color.x) * flash, color.y + (1 - color.y) * flash, color.z + (1 - color.z) * flash, 1);
			}
		}

		// Seija ReverseShader integration (`engine.reverseMode`)
		var targetRev = engine.reverseMode ? 1.0 : 0.0;
		reverseBlend += (targetRev - reverseBlend) * Math.min(1.0, dt * 6.0);
		if (reverseBlend > 0.005) {
			areaRenderer.setReverseEffect(reverseBlend, engine.reverseMode, engine.reverseMode);
		} else if (reverseBlend > 0.0) {
			reverseBlend = 0.0;
			areaRenderer.setReverseEffect(0.0, false, false);
		}

		// Nightmareaper darkness blackout disc (`engine.darknessLevel`)
		if (engine.darknessLevel > 0.005) {
			darknessDiscActive = true;
			areaRenderer.setNightmareDarknessDisc(true, Math.min(1.3, engine.darknessLevel), 0.22);
		} else if (darknessDiscActive) {
			darknessDiscActive = false;
			areaRenderer.setNightmareDarknessDisc(false);
		}

		// Update foreground Rain weather streaks & ambient rain sound when stormActive
		rainLayer.visible = engine.stormActive && rainDrops.length > 0;
		if (rainLayer.visible) {
			for (d in rainDrops) {
				d.x -= d.speed * 0.175 * dt;
				d.y += d.speed * dt;
				if (d.y > VIEW_HEIGHT + 50 || d.x < -50) {
					d.y = -40.0 - Math.random() * 80.0;
					d.x = Math.random() * (VIEW_WIDTH + 180) - 20.0;
				}
				d.bm.setPosition(d.x, d.y);
			}
			if (!engine.paused && engine.state == Playing) {
				rainSfxTimer -= dt;
				if (rainSfxTimer <= 0.0) {
					engine.playSound("rain");
					rainSfxTimer = 4.2;
				}
			}
		} else {
			rainSfxTimer = 0.0;
		}

		// 1. Collect static area lights + dynamic 2D point lights
		lighting.beginFrame();
		areaRenderer.emitAreaLights(cameraX, timeSec);

		emberTimer += dt;
		var emitEmber = false;
		if (emberTimer >= 0.22) {
			emberTimer = 0.0;
			emitEmber = true;
		}
		sparkTimer += dt;
		var emitSpark = false;
		if (sparkTimer >= 0.14) {
			sparkTimer = 0.0;
			emitSpark = true;
		}

		for (e in engine.entities) {
			if (e.removed) continue;
			var id = e.definition.id.full;
			var sx = worldToScreenX(e.position.x);
			var sy = worldToScreenY(e.position.z, e.position.y + 24);
			var gy = worldToScreenY(e.position.z, e.groundY);

			// Boss electric death sparks & Steel/Shock/Punch aura lights
			if (e.type == EntityTypes.BOSS) {
				if (e.bossSparks) {
					lighting.addPointLight(sx, sy - 64, 180, 160, 0.40, 0.88, 1.0, 0.75 + 0.30 * Math.abs(Math.sin(timeSec * 24.0)));
					if (emitSpark) {
						particles.spawnElectricSparks(sx + (Math.random() - 0.5) * 44, sy - 30 - Math.random() * 110, gy, 4);
					}
				} else if (!e.isDead && (e.state == Entity.STATE_BOSS_SHOCK || (e.state == Entity.STATE_BOSS_PUNCH && e.bossSubState == 0))) {
					lighting.addPointLight(sx - 24, sy - 76, 210, 175, 0.35, 0.85, 1.0, 0.90);
					if (emitSpark) {
						particles.spawnElectricSparks(sx - 40, sy - 88, gy, 3);
					}
				} else if (!e.isDead && e.obsidianArmor) {
					lighting.addPointLight(sx, sy - 76, 130, 120, 0.30, 0.75, 1.0, 0.45 + 0.12 * Math.sin(timeSec * 8.0));
				}
			}

			if (e.isDead) continue;

			if (e.properties.getBool("mvz2:isLightSource", false)) {
				var lr = e.properties.getVec3("mvz2:lightRange", new Vec3(80, 80, 80));
				var lc = LightingPass.parseHexColor(e.properties.getString("mvz2:lightColor", "#FFAA00"));
				var flicker = 0.88 + 0.12 * Math.sin(timeSec * 8.0 + e.id) + e.glowAmount * 0.45;
				lighting.addPointLight(sx, sy, Math.max(68.0, lr.x * 0.65), Math.max(60.0, lr.z * 0.60), lc.r, lc.g, lc.b, flicker);
				if (id == VanillaIDs.FURNACE && emitEmber && Math.random() < 0.45) {
					particles.spawnFurnaceEmber(sx, sy - 6, gy);
				}
			} else if (id == VanillaIDs.MINE_TNT && e.isArmed) {
				var pulse = 0.4 + 0.6 * Math.abs(Math.sin(timeSec * 6.0));
				lighting.addPointLight(sx, sy + 8, 72, 62, 1.0, 0.18, 0.08, pulse * 0.72);
			} else if (id == VanillaIDs.TNT) {
				if (e.tntCharged) {
					var cPulse = 0.55 + 0.45 * Math.abs(Math.sin(timeSec * 20.0));
					lighting.addPointLight(sx, sy, 145, 125, 0.25, 0.85, 1.0, cPulse * 1.15);
					if (emitSpark && Math.random() < 0.75) {
						particles.spawnElectricSparks(sx, sy - 8, gy, 3);
					}
				} else {
					var pulse = 0.5 + 0.5 * Math.abs(Math.sin(timeSec * 14.0));
					lighting.addPointLight(sx, sy, 105, 92, 1.0, 0.42, 0.12, pulse * 0.95);
				}
			} else if (id == VanillaIDs.REDSTONE && !e.isCollected) {
				lighting.addPointLight(sx, sy, 68, 60, 1.0, 0.22, 0.18, 0.55);
			} else if (id == "mvz2:bullet") {
				lighting.addPointLight(sx, sy - 20, 62, 54, 1.0, 0.78, 0.25, 0.75);
			} else if (id == "mvz2:missile") {
				lighting.addPointLight(sx, sy - 20, 96, 82, 1.0, 0.55, 0.20, 0.95);
				if (emitSpark && Math.random() < 0.65) {
					particles.spawnDustPuff(sx + 18, sy - 20, gy, 0.85, 0.75, 0.65);
				}
			}

			if (e.type == EntityTypes.PLANT && e.shockedTicks > 0 && emitSpark && Math.random() < 0.35) {
				particles.spawnElectricSparks(sx, sy - 10, gy, 2);
			}

			if (e.evoked) {
				lighting.addPointLight(sx, sy, 110, 95, 1.0, 0.88, 0.35, 0.85);
			}
		}

		for (fl in particles.flashLights) {
			var ratio = fl.life / fl.maxLife;
			var rad = fl.radius * (0.7 + 0.3 * ratio);
			lighting.addPointLight(fl.x, fl.y, rad, rad * 0.85, fl.r, fl.g, fl.b, ratio * 1.4);
		}
		for (cfl in chapterEffects.flashLights) {
			var ratio = cfl.life / Math.max(0.01, cfl.maxLife);
			var rad = cfl.radius * (0.7 + 0.3 * ratio);
			lighting.addPointLight(cfl.x, cfl.y, rad, rad * 0.85, cfl.r, cfl.g, cfl.b, ratio * 1.25);
		}

		// Sync AreaRenderer (background/foreground shaders, pools, rivers, clouds, shafts, darkness) & particles
		var activeAreaState = areaRuntimeState != null ? areaRuntimeState : defaultAreaState;
		if (areaRuntimeState == null) {
			defaultAreaState.poolWave = (timeSec * 2.2) % 6.2831853;
		}
		areaRenderer.update(dt, timeSec, cameraX, activeAreaState);
		lighting.applyToParticle(particles.particleLightShader);

		// 2. Sync real + preview entities, hover overlay, Wave 1 particles & Wave 2 ChapterEffects
		syncEntities(timeSec);
		if (allowGridHover) {
			drawGridOverlayAndGhost(selectedSeed, digMode, starshardMode, mouseX, mouseY);
		} else {
			if (gridOverlayHasContent) {
				gridOverlay.clear();
				gridOverlayHasContent = false;
			}
			if (ghostObj != null) ghostObj.visible = false;
		}
		particles.update(dt);
		chapterEffects.update(dt);

		// 3. Apply combined explosion, boss & chapter-effect screen shake
		var shakeAmp = 0.0;
		if (particles.screenShakeTime > 0) {
			shakeAmp = Math.max(shakeAmp, particles.screenShakeAmp * (particles.screenShakeTime / Math.max(0.05, particles.screenShakeMaxTime)));
		}
		if (chapterEffects.screenShakeTime > 0) {
			shakeAmp = Math.max(shakeAmp, chapterEffects.screenShakeAmp * (chapterEffects.screenShakeTime / Math.max(0.05, chapterEffects.screenShakeMaxTime)));
		}
		if (shakeAmp > 0.05) {
			worldLayer.x = (Math.random() - 0.5) * 2.0 * shakeAmp;
			worldLayer.y = (Math.random() - 0.5) * 2.0 * shakeAmp;
		} else {
			worldLayer.x = 0;
			worldLayer.y = 0;
		}
	}

	function syncEntities(timeSec:Float):Void {
		activeIdsCache.clear();

		inline function syncOne(e:Entity):Void {
			activeIdsCache.set(e.id, true);
			var v = views.get(e.id);
			if (v == null) {
				v = new EntityView(e, assets, lighting, entityLayer, entityRegistry, shadowLayer);
				views.set(e.id, v);
			}
			v.sync(cameraX, VIEW_HEIGHT, timeSec);
			var sortOrder = switch (e.type) {
				case EntityTypes.PICKUP: 2000;
				case EntityTypes.PROJECTILE: Std.int(VIEW_HEIGHT - e.position.z) + 50;
				case EntityTypes.BOSS: Std.int(VIEW_HEIGHT - e.position.z) + 10;
				default:
					var base = Std.int(VIEW_HEIGHT - e.position.z);
					if (e.isCarrier) base - 4 else if (e.isProtector) base + 3 else base;
			};
			if (sortOrder != v.lastSortOrder) {
				v.lastSortOrder = sortOrder;
				entityLayer.add(v.root, sortOrder);
			}
		}

		for (e in engine.entities) {
			if (e.removed) continue;
			if (hideCarts && e.type == EntityTypes.CART) continue;
			syncOne(e);
		}
		for (pe in previewEntities) {
			syncOne(pe);
		}

		toDeleteCache.resize(0);
		for (id => v in views) {
			if (!activeIdsCache.exists(id)) {
				v.dispose();
				toDeleteCache.push(id);
			}
		}
		for (id in toDeleteCache) views.remove(id);
	}

	function buildGhostPreview(id:String):Object {
		// Use Wave 1 handcrafted assembly for Prologue/Ch1 contraptions, EntityViewRegistry for all Ch2-Ch7 contraptions!
		if (VanillaIDs.CH1_CONTRAPTIONS.indexOf(id) >= 0) {
			return assets.buildContraptionPreview(id, ghostLayer, 56.0);
		}
		if (entityRegistry.hasVisual(id)) {
			var rig = entityRegistry.createRig(id, ghostLayer);
			return rig.root;
		}
		return assets.buildContraptionPreview(id, ghostLayer, 56.0);
	}

	function drawGridOverlayAndGhost(selectedSeed:Int, digMode:Bool, starshardMode:Bool, mouseX:Float, mouseY:Float):Void {
		var triggerMode = engine.isTriggerMode;
		if (selectedSeed < 0 && !digMode && !starshardMode && !triggerMode) {
			if (gridOverlayHasContent) {
				gridOverlay.clear();
				gridOverlayHasContent = false;
			}
			if (ghostObj != null) ghostObj.visible = false;
			return;
		}
		if (gridOverlayHasContent) {
			gridOverlay.clear();
			gridOverlayHasContent = false;
		}
		if (ghostObj != null) ghostObj.visible = false;

		var wx = screenToWorldX(mouseX);
		var wz = screenToWorldZ(mouseY);
		var col = engine.getColumn(wx);
		var lane = engine.getLane(wz);
		var grid = engine.getGrid(col, lane);
		if (grid == null) return;

		var elev = grid.elevation;
		var gx = worldToScreenX(engine.getColumnX(col));
		var gy = worldToScreenY(engine.getLaneZ(lane) + engine.gridHeight, elev);
		var gw = engine.gridWidth;
		var gh = engine.gridHeight;

		if (triggerMode) {
			var topPlant = grid.getTopContraption();
			var canTrig = topPlant != null && topPlant.triggerReady && topPlant.triggerCooldown <= 0;
			var color = canTrig ? 0xFFDD44 : 0xFFFFFF;
			gridOverlay.beginFill(color, canTrig ? 0.30 : 0.10);
			gridOverlay.lineStyle(2, color, canTrig ? 0.95 : 0.55);
			gridOverlay.drawRect(gx, gy, gw, gh);
			gridOverlay.endFill();
			gridOverlayHasContent = true;
			return;
		}

		if (starshardMode) {
			var hasPlant = grid.getTopContraption() != null;
			var color = hasPlant ? 0xFFDD44 : 0xFFFFFF;
			gridOverlay.beginFill(color, hasPlant ? 0.32 : 0.12);
			gridOverlay.lineStyle(2, color, 0.95);
			gridOverlay.drawRect(gx, gy, gw, gh);
			gridOverlay.endFill();
			gridOverlayHasContent = true;
			return;
		}

		if (digMode) {
			var hasPlant = grid.getTopContraption() != null;
			var color = hasPlant ? 0xFF4444 : 0xFFFFFF;
			gridOverlay.beginFill(color, hasPlant ? 0.30 : 0.12);
			gridOverlay.lineStyle(2, color, 0.85);
			gridOverlay.drawRect(gx, gy, gw, gh);
			gridOverlay.endFill();
			gridOverlayHasContent = true;
			return;
		}

		if (selectedSeed >= 0 && selectedSeed < engine.seedPacks.length) {
			var pack = engine.seedPacks[selectedSeed];
			var ok = pack.canUse() && grid.canPlace(pack.entityDef);
			var color = ok ? 0x66FF88 : 0xFF4444;

			gridOverlay.beginFill(0xFFFFFF, 0.08);
			gridOverlay.drawRect(worldToScreenX(engine.gridLeftX), gy, engine.maxColumnCount * gw, gh);
			gridOverlay.endFill();

			gridOverlay.beginFill(color, 0.25);
			gridOverlay.lineStyle(2, color, 0.9);
			gridOverlay.drawRect(gx, gy, gw, gh);
			gridOverlay.endFill();
			gridOverlayHasContent = true;

			var id = pack.entityDef.id.full;
			if (ghostId != id || ghostObj == null) {
				if (ghostObj != null) ghostObj.remove();
				ghostId = id;
				ghostObj = buildGhostPreview(id);
			}
			ghostObj.visible = true;
			var pos = engine.getEntityGridPosition(col, lane);
			var isRegistryGhost = VanillaIDs.CH1_CONTRAPTIONS.indexOf(id) < 0 && entityRegistry.hasVisual(id);
			ghostObj.x = worldToScreenX(pos.x);
			ghostObj.y = worldToScreenY(pos.z, elev) - (isRegistryGhost ? 0 : 26);
			ghostObj.alpha = ok ? 0.55 : 0.25;
		}
	}

	public function reset():Void {
		clearPreviewZombies();
		for (v in views) v.dispose();
		views.clear();
		particles.clear();
		chapterEffects.clear();
		rainLayer.visible = false;
		rainSfxTimer = 0.0;
		reverseBlend = 0.0;
		darknessDiscActive = false;
		areaRenderer.setReverseEffect(0.0, false, false);
		areaRenderer.setNightmareDarknessDisc(false);
	}
}
