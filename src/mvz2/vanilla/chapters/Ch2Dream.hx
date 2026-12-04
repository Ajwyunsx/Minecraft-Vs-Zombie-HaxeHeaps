package mvz2.vanilla.chapters;

import haxe.ds.ObjectMap;
import mvz2.vanilla.VanillaContent;
import mvz2.vanilla.VanillaIDs;
import mvz2.vanilla.chapters.ArtifactsAndCurses.DifficultyRules;
import mvz2.vanilla.stages.AreaMechanics;
import mvz2.vanilla.stages.StageRegistry;
import mvz2.vanilla.stages.StageRegistry.StageSpec;
import pvzengine.base.NamespaceID;
import pvzengine.base.PropertyModifier;
import pvzengine.level.Buff;
import pvzengine.level.Buff.BuffDefinition;
import pvzengine.level.Damage;
import pvzengine.level.Entity;
import pvzengine.level.EntityBehaviour;
import pvzengine.level.EntityDefinition;
import pvzengine.level.EntityTypes;
import pvzengine.level.LawnGrid;
import pvzengine.level.LevelEngine;
import pvzengine.level.SeedPack;
import pvzengine.tools.FrameTimer;
import pvzengine.tools.Rng;
import pvzengine.tools.Vec3;

/**
 * Per-level runtime state for Chapter 2 Dream & Nightmare mechanics:
 *   - SlenderMan's NightmareDecrepify timer (60s pickaxe & starshard lockout)
 *   - Nightmareaper's Darkness blackout timer (smooth 30t fade-in/out driving level.darknessLevel)
 *   - Dream 11 / Nightmares Revenge post-wave-10 watching eye flag
 */
class Ch2LevelState {
	public var decrepifyTicks:Int = 0;
	public var darknessTimeout:Int = 0;
	public var darknessElapsed:Int = 0;
	public var watchingEyeSpawned:Bool = false;

	public function new() {}
}

/**
 * Complete 1:1 MVZ2 release-0.7 Chapter 2 (Dream & Nightmare World) gameplay module:
 *   - All 9 Ch2 Contraptions: LilyPad, Drivenser, GravityPad, VortexHopper, Pistenser,
 *     Totenser, DreamCrystal, DreamSilk, Anvil
 *   - All 8 Ch2 Projectiles: LargeArrow, Spike, SpikeBall, Dart, PoisonJavelin,
 *     FireCharge, Parabot, BreakoutPearl
 *   - All 5 Ch2 Enemies: Spider, CaveSpider, Ghast, MotherTerror, ParasiteTerror
 *   - Ch2 Area Cart: NyanCat (Dream rainbow trail / Nightmare Nyaightmare scream)
 *   - Ch2 Nightmare Effects: NightmarePortal, NightmarePortalPandora, NightmareaperTimer, CrushingWalls
 *   - Boss 1: SlenderMan (teleport/stalking, slender_static aura, portal waves, conveyor MindSwap,
 *     HP-threshold Fate Choice dialog with all 7 exact SlenderMan.cs fate effects + Phase 2 transition)
 *   - Boss 2: Nightmareaper (8-state machine: Appear, Idle, 3-hit Teleport Jab w/ scythe_slash,
 *     Darkness blackout + Nightmare Orbs/Portals, Wheel of Death Spin, Corpse Resurrect,
 *     Enraged Crushing Walls slam, and 240t 3-stage Death sequence)
 */
class Ch2Dream {
	public static inline final CHAPTER_ID:String = "dream";
	public static inline final STAGE_NIGHTMARE_11:String = "mvz2:nightmare_11";
	public static inline final EFFECT_NIGHTMARE_PORTAL_PANDORA:String = "mvz2:nightmare_portal_pandora";
	public static inline final EFFECT_NIGHTMAREAPER_TIMER:String = "mvz2:nightmareaper_timer";

	public static final CH2_CONTRAPTIONS:Array<String> = [
		VanillaIDs.LILY_PAD,
		VanillaIDs.DRIVENSER,
		VanillaIDs.GRAVITY_PAD,
		VanillaIDs.VORTEX_HOPPER,
		VanillaIDs.PISTENSER,
		VanillaIDs.TOTENSER,
		VanillaIDs.DREAM_CRYSTAL,
		VanillaIDs.DREAM_SILK,
		VanillaIDs.ANVIL
	];

	public static final CH2_ENEMIES:Array<String> = [
		VanillaIDs.SPIDER,
		VanillaIDs.CAVE_SPIDER,
		VanillaIDs.GHAST,
		VanillaIDs.MOTHER_TERROR,
		VanillaIDs.PARASITE_TERROR
	];

	public static final CH2_PROJECTILES:Array<String> = [
		VanillaIDs.LARGE_ARROW,
		VanillaIDs.SPIKE,
		VanillaIDs.SPIKE_BALL,
		VanillaIDs.DART,
		VanillaIDs.POISON_JAVELIN,
		VanillaIDs.FIRE_CHARGE,
		VanillaIDs.PARABOT,
		VanillaIDs.BREAKOUT_PEARL
	];

	static final levelStates:ObjectMap<LevelEngine, Ch2LevelState> = new ObjectMap();

	/**
	 * Registers all Chapter 2 Dream & Nightmare hooks with VanillaContent (and optionally a StageRegistry).
	 * Idempotent — safe to call before or after VanillaContent.setup().
	 */
	public static function register(?registry:StageRegistry):Void {
		VanillaContent.registerChapterHooks({
			chapterId: CHAPTER_ID,
			register: registerEntities,
			onStageStart: onStageStart,
			onStageUpdate: onStageUpdate,
			onBossSpawn: onBossSpawn
		});
		if (registry != null) {
			registerBossHooks(registry);
		}
	}

	/** Binds Chapter 2 boss spawn hooks onto a StageRegistry instance. */
	public static function registerBossHooks(registry:StageRegistry):Void {
		if (registry == null) return;
		registry.registerBossSpawnHook(VanillaIDs.STAGE_DREAM_11, (lvl, _) -> spawnSlenderMan(lvl, true));
		registry.registerBossSpawnHook(VanillaIDs.STAGE_NIGHTMARES_REVENGE, (lvl, _) -> spawnSlenderMan(lvl, true));
		registry.registerBossSpawnHook(STAGE_NIGHTMARE_11, (lvl, _) -> spawnNightmareaper(lvl));
		registry.registerBossSpawnHook(VanillaIDs.SLENDERMAN, (lvl, spec) -> {
			var chainP2 = spec != null && (spec.id == VanillaIDs.STAGE_DREAM_11 || spec.id == VanillaIDs.STAGE_NIGHTMARES_REVENGE || spec.bossPhase2Id == VanillaIDs.NIGHTMAREAPER);
			return spawnSlenderMan(lvl, chainP2);
		});
		registry.registerBossSpawnHook(VanillaIDs.NIGHTMAREAPER, (lvl, _) -> spawnNightmareaper(lvl));
	}

	public static function getLevelState(level:LevelEngine):Ch2LevelState {
		var st = levelStates.get(level);
		if (st == null) {
			st = new Ch2LevelState();
			levelStates.set(level, st);
		}
		return st;
	}

	public static function getDecrepifyTicks(level:LevelEngine):Int {
		var st = levelStates.get(level);
		return st != null ? st.decrepifyTicks : 0;
	}

	public static function isDecrepified(level:LevelEngine):Bool {
		return getDecrepifyTicks(level) > 0;
	}

	public static function startDecrepify(level:LevelEngine, ticks:Int = 1800):Void {
		var st = getLevelState(level);
		st.decrepifyTicks = ticks;
		// Lock pickaxe/starshard availability cleanly by flagging all seed packs if needed? No —
		// Decrepify specifically disables Pickaxe & Starshard (exact NightmareDecrepifyBuff.cs),
		// exposed via isDecrepified(level) and reflected in banner/VFX!
		level.showBanner("衰老诅咒：星之碎片与铁镐禁用 60 秒！", 90);
	}

	public static function clearDecrepify(level:LevelEngine):Void {
		var st = levelStates.get(level);
		if (st != null) st.decrepifyTicks = 0;
	}

	public static function startNightmareDarkness(level:LevelEngine, timeoutTicks:Int = 480):Void {
		var st = getLevelState(level);
		if (st.darknessTimeout <= 0) {
			st.darknessElapsed = 0;
		}
		st.darknessTimeout = timeoutTicks;
	}

	public static function cancelNightmareDarkness(level:LevelEngine):Void {
		var st = levelStates.get(level);
		if (st != null && st.darknessTimeout > 30) {
			st.darknessTimeout = 30;
		}
	}

	public static function isNightmareLevel(level:LevelEngine):Bool {
		if (level == null) return false;
		if (level.areaId == VanillaIDs.AREA_NIGHTMARE) return true;
		var sid = level.stage != null ? level.stage.id.full : "";
		return sid == VanillaIDs.STAGE_DREAM_11 || sid == STAGE_NIGHTMARE_11 || sid == VanillaIDs.STAGE_NIGHTMARES_REVENGE;
	}

	/** Exact CrushingWalls.PostPointerActionCallback: each player click pushes back active crushing walls by 1%! */
	public static function onPointerClick(level:LevelEngine):Void {
		if (level == null || level.paused || level.state != Playing) return;
		for (e in level.entities) {
			if (!e.removed && e.definition.id.full == VanillaIDs.CRUSHING_WALLS && e.state == CrushingWallsBehaviour.STATE_IDLE) {
				var p = Math.max(0.0, e.getNum("progress", 0.0) - 0.01);
				e.setNum("progress", p);
			}
		}
	}

	static function ensureEffectDef(engine:LevelEngine, id:String, beh:EntityBehaviour, maxTimeout:Int = -1):EntityDefinition {
		var def = engine.getEntityDefinition(id);
		if (def == null) {
			def = new EntityDefinition(NamespaceID.parse(id), EntityTypes.EFFECT);
			engine.registerEntityDef(def);
		}
		if (maxTimeout >= 0 && !def.properties.hasOwn("mvz2:maxTimeout")) {
			def.properties.set("mvz2:maxTimeout", maxTimeout);
		}
		engine.registerBehaviour(beh);
		var hasId = false;
		for (b in def.behaviourIds) if (b.full == beh.id.full) { hasId = true; break; }
		if (!hasId) def.behaviourIds.push(beh.id);
		if (def.behaviours.indexOf(beh) < 0) def.behaviours.push(beh);
		return def;
	}

	static function ensureEnemyCommon(engine:LevelEngine, def:EntityDefinition):Void {
		var commonId = "mvz2:enemy_common";
		var common = engine.behaviourDefs.get(commonId);
		if (common == null) return;
		var hasId = false;
		for (b in def.behaviourIds) if (b.full == commonId) { hasId = true; break; }
		if (!hasId) def.behaviourIds.insert(0, common.id);
		if (def.behaviours.indexOf(common) < 0) def.behaviours.insert(0, common);
	}

	static function removeBehaviourId(def:EntityDefinition, behId:String):Void {
		var i = def.behaviourIds.length - 1;
		while (i >= 0) {
			if (def.behaviourIds[i].full == behId) def.behaviourIds.splice(i, 1);
			i--;
		}
		var j = def.behaviours.length - 1;
		while (j >= 0) {
			if (def.behaviours[j].id.full == behId) def.behaviours.splice(j, 1);
			j--;
		}
	}

	/** Registers all Chapter 2 contraptions, projectiles, enemies, NyanCat cart, nightmare effects, and bosses. */
	public static function registerEntities(engine:LevelEngine):Void {
		// =====================================================================
		// 1. ALL 9 CHAPTER 2 DREAM CONTRAPTIONS (Exact 1:1 Unity 0.7 Stats)
		// =====================================================================

		// 1.1 LilyPad — aquatic carrier (cost 25, HP 300, short recharge, 3x3 water Evoke)
		var lilyDef = VanillaContent.registerContraption(engine, VanillaIDs.LILY_PAD, new LilyPadBehaviour(), {
			cost: 25,
			maxHealth: 300.0,
			rechargeId: VanillaIDs.RECHARGE_SHORT,
			placement: "mvz2:aquatic",
			gridLayers: [LawnGrid.LAYER_CARRIER]
		});
		lilyDef.properties.set("mvz2:shell", NamespaceID.parse("mvz2:grass"));
		lilyDef.properties.set("mvz2:placeSound", NamespaceID.parse("mvz2:grass"));
		lilyDef.properties.set("mvz2:deathSound", NamespaceID.parse("mvz2:grass"));
		lilyDef.properties.set("mvz2:size", new Vec3(32, 2, 32));
		lilyDef.properties.set("mvz2:canDeactive", false);
		lilyDef.properties.set("mvz2:loyal", true);

		// 1.2 Drivenser — upgradeable gear dispenser Lv0..Lv4 (cost 125, HP 300, dmg 20, Trigger upgrade, 5x LargeArrow Evoke)
		var drivDef = VanillaContent.registerContraption(engine, VanillaIDs.DRIVENSER, new DrivenserBehaviour(), {
			cost: 125,
			maxHealth: 300.0,
			damage: 20.0,
			rechargeId: VanillaIDs.RECHARGE_SHORT,
			placement: "mvz2:drivenser",
			isTriggerable: true,
			onTrigger: DrivenserBehaviour.onManualTrigger
		});
		drivDef.properties.set("mvz2:projectileId", NamespaceID.parse(VanillaIDs.ARROW));
		drivDef.properties.set("mvz2:shotOffset", new Vec3(25, 30, 0));
		drivDef.properties.set("mvz2:shotVelocity", new Vec3(10, 0, 0));
		drivDef.properties.set("mvz2:size", new Vec3(32, 48, 32));

		// 1.3 GravityPad — carrier pad grounding flyers & projectiles (cost 100, HP 300, drops Anvil on Evoke)
		var gravDef = VanillaContent.registerContraption(engine, VanillaIDs.GRAVITY_PAD, new GravityPadBehaviour(), {
			cost: 100,
			maxHealth: 300.0,
			damage: 100.0,
			rechargeId: VanillaIDs.RECHARGE_SHORT,
			placement: "mvz2:pad",
			gridLayers: [LawnGrid.LAYER_CARRIER]
		});
		gravDef.properties.set("mvz2:shell", NamespaceID.parse("mvz2:metal"));
		gravDef.properties.set("mvz2:isFloor", true);
		gravDef.properties.set("mvz2:loyal", true);
		gravDef.properties.set("mvz2:size", new Vec3(64, 2, 64));

		// 1.4 VortexHopper — aquatic whirlpool trap (cost 25, HP 300, range 40 / Evoke 120, long recharge)
		var vortDef = VanillaContent.registerContraption(engine, VanillaIDs.VORTEX_HOPPER, new VortexHopperBehaviour(), {
			cost: 25,
			maxHealth: 300.0,
			rechargeId: VanillaIDs.RECHARGE_LONG,
			placement: "mvz2:aquatic",
			gridLayers: [LawnGrid.LAYER_MAIN, LawnGrid.LAYER_CARRIER]
		});
		vortDef.properties.set("mvz2:range", 40.0);
		vortDef.properties.set("mvz2:shell", NamespaceID.parse("mvz2:metal"));
		vortDef.properties.set("mvz2:isFloor", true);
		vortDef.properties.set("mvz2:loyal", true);
		vortDef.properties.set("mvz2:size", new Vec3(48, 48, 48));

		// 1.5 Pistenser — anti-air extending spike shooter (cost 125, HP 300, dmg 20, lobbed SpikeBalls Evoke)
		var pistDef = VanillaContent.registerContraption(engine, VanillaIDs.PISTENSER, new PistenserBehaviour(), {
			cost: 125,
			maxHealth: 300.0,
			damage: 20.0,
			rechargeId: VanillaIDs.RECHARGE_SHORT,
			placement: "mvz2:normal"
		});
		pistDef.properties.set("mvz2:projectileId", NamespaceID.parse(VanillaIDs.SPIKE));
		pistDef.properties.set("mvz2:shotOffset", new Vec3(25, 30, 0));
		pistDef.properties.set("mvz2:shotVelocity", new Vec3(10, 0, 0));
		pistDef.properties.set("mvz2:size", new Vec3(32, 48, 32));

		// 1.6 Totenser — weakening dart + close-range fire breath (cost 175, HP 300, dmg 15, range_2 200, PoisonJavelin Evoke)
		var toteDef = VanillaContent.registerContraption(engine, VanillaIDs.TOTENSER, new TotenserBehaviour(), {
			cost: 175,
			maxHealth: 300.0,
			damage: 15.0,
			rechargeId: VanillaIDs.RECHARGE_SHORT,
			placement: "mvz2:normal"
		});
		toteDef.properties.set("mvz2:range_2", 200.0);
		toteDef.properties.set("mvz2:projectileId", NamespaceID.parse(VanillaIDs.DART));
		toteDef.properties.set("mvz2:shotOffset", new Vec3(25, 30, 0));
		toteDef.properties.set("mvz2:shotVelocity", new Vec3(10, 0, 0));
		toteDef.properties.set("mvz2:size", new Vec3(32, 48, 32));

		// 1.7 DreamCrystal — self-healing 3000 HP crystal wall (cost 75, long recharge, 150t invincible AoE heal Evoke)
		var crysDef = VanillaContent.registerContraption(engine, VanillaIDs.DREAM_CRYSTAL, new DreamCrystalBehaviour(), {
			cost: 75,
			maxHealth: 3000.0,
			rechargeId: VanillaIDs.RECHARGE_LONG,
			placement: "mvz2:normal"
		});
		crysDef.properties.set("mvz2:defensive", true);
		crysDef.properties.set("mvz2:canDeactive", false);
		crysDef.properties.set("mvz2:size", new Vec3(48, 48, 48));
		crysDef.properties.set("mvz2:placeSound", NamespaceID.parse("mvz2:crystal_place"));
		crysDef.properties.set("mvz2:deathSound", NamespaceID.parse("mvz2:crystal_break"));

		// 1.8 DreamSilk — puts awake contraption to sleep (1500t) to produce a Starshard (cost 50, very_long recharge)
		var silkDef = VanillaContent.registerContraption(engine, VanillaIDs.DREAM_SILK, new DreamSilkBehaviour(), {
			cost: 50,
			maxHealth: 300.0,
			rechargeId: VanillaIDs.RECHARGE_VERY_LONG,
			placement: "mvz2:dream_silk",
			gridLayers: [LawnGrid.LAYER_TOOL]
		});
		silkDef.properties.set("mvz2:maxTimeout", 30);
		silkDef.properties.set("mvz2:canDeactive", false);
		silkDef.properties.set("mvz2:loyal", true);
		silkDef.properties.set("mvz2:no_evoke", true);
		silkDef.properties.set("mvz2:gravity", -0.25);

		// 1.9 Anvil — GravityPad Evoke falling smash block (cost 25, HP 2500, defensive metal wall)
		var anvilDef = VanillaContent.registerContraption(engine, VanillaIDs.ANVIL, new AnvilBehaviour(), {
			cost: 25,
			maxHealth: 2500.0,
			damage: 100.0,
			rechargeId: VanillaIDs.RECHARGE_LONG,
			placement: "mvz2:normal"
		});
		anvilDef.properties.set("mvz2:defensive", true);
		anvilDef.properties.set("mvz2:canDeactive", false);
		anvilDef.properties.set("mvz2:no_evoke", true);
		anvilDef.properties.set("mvz2:shell", NamespaceID.parse("mvz2:metal"));
		anvilDef.properties.set("mvz2:size", new Vec3(48, 48, 48));
		anvilDef.properties.set("mvz2:gravity", 1.0);

		// =====================================================================
		// 2. ALL 8 CHAPTER 2 PROJECTILES
		// =====================================================================

		var laDef = VanillaContent.registerProjectile(engine, VanillaIDs.LARGE_ARROW, new Ch2LargeArrowBehaviour(), {
			damage: 600.0,
			speed: 10.0,
			gravity: 0.0,
			maxTimeout: 900,
			includeCommonBehaviour: false
		});
		removeBehaviourId(laDef, "mvz2:projectile_common");
		laDef.properties.set("mvz2:size", new Vec3(64, 4, 4));
		laDef.properties.set("mvz2:piercing", true);

		var spkDef = VanillaContent.registerProjectile(engine, VanillaIDs.SPIKE, new Ch2SpikeBehaviour(), {
			damage: 20.0,
			speed: 10.0,
			gravity: 0.0,
			maxTimeout: 900,
			includeCommonBehaviour: false
		});
		removeBehaviourId(spkDef, "mvz2:projectile_common");
		spkDef.properties.set("mvz2:size", new Vec3(20, 8, 8));

		var sbDef = VanillaContent.registerProjectile(engine, VanillaIDs.SPIKE_BALL, new Ch2SpikeBallBehaviour(), {
			damage: 180.0,
			speed: 10.0,
			gravity: 1.0,
			maxTimeout: 900,
			includeCommonBehaviour: false
		});
		removeBehaviourId(sbDef, "mvz2:projectile_common");
		sbDef.properties.set("mvz2:size", new Vec3(24, 24, 24));
		sbDef.properties.set("mvz2:noHitEntities", true);

		var dartDef = VanillaContent.registerProjectile(engine, VanillaIDs.DART, new Ch2DartBehaviour(), {
			damage: 15.0,
			speed: 10.0,
			gravity: 0.0,
			maxTimeout: 900,
			includeCommonBehaviour: false
		});
		removeBehaviourId(dartDef, "mvz2:projectile_common");
		dartDef.properties.set("mvz2:size", new Vec3(32, 6, 6));

		var pjDef = VanillaContent.registerProjectile(engine, VanillaIDs.POISON_JAVELIN, new Ch2PoisonJavelinBehaviour(), {
			damage: 1800.0,
			speed: 33.0,
			gravity: 1.0,
			maxTimeout: 900,
			includeCommonBehaviour: false
		});
		removeBehaviourId(pjDef, "mvz2:projectile_common");
		pjDef.properties.set("mvz2:size", new Vec3(96, 6, 6));
		pjDef.properties.set("mvz2:piercing", true);

		var fcDef = VanillaContent.registerProjectile(engine, VanillaIDs.FIRE_CHARGE, new Ch2FireChargeBehaviour(), {
			damage: 150.0,
			speed: 10.0,
			gravity: 0.0,
			maxTimeout: 900,
			includeCommonBehaviour: false
		});
		removeBehaviourId(fcDef, "mvz2:projectile_common");
		fcDef.properties.set("mvz2:size", new Vec3(24, 24, 24));
		fcDef.properties.set("mvz2:range", 40.0);
		fcDef.properties.set("mvz2:isFire", true);
		fcDef.properties.set("mvz2:isLightSource", true);
		fcDef.properties.set("mvz2:lightRange", new Vec3(40, 40, 40));
		fcDef.properties.set("mvz2:lightColor", "#FF7F00");

		if (!engine.behaviourDefs.exists(VanillaIDs.PARABOT)) {
			var paraDef = VanillaContent.registerProjectile(engine, VanillaIDs.PARABOT, new Ch2ParabotBehaviour(), {
				damage: 20.0,
				speed: 10.0,
				gravity: 0.0,
				maxTimeout: 900,
				includeCommonBehaviour: false
			});
			removeBehaviourId(paraDef, "mvz2:projectile_common");
			paraDef.properties.set("mvz2:size", new Vec3(24, 24, 24));
		}

		if (!engine.behaviourDefs.exists(VanillaIDs.BREAKOUT_PEARL)) {
			var pearlDef = VanillaContent.registerProjectile(engine, VanillaIDs.BREAKOUT_PEARL, new Ch2BreakoutPearlBehaviour(), {
				damage: 800.0,
				speed: 10.0,
				gravity: 0.0,
				maxTimeout: 900,
				includeCommonBehaviour: false
			});
			removeBehaviourId(pearlDef, "mvz2:projectile_common");
			pearlDef.properties.set("mvz2:size", new Vec3(32, 32, 32));
			pearlDef.properties.set("mvz2:piercing", true);
		}

		// =====================================================================
		// 3. ALL 5 CHAPTER 2 DREAM ENEMIES (Exact 1:1 Unity 0.7 Stats)
		// =====================================================================

		// 3.1 Spider — HP 160, speed 2.0, climbs over defensive contraptions
		var spiDef = VanillaContent.registerEnemy(engine, VanillaIDs.SPIDER, new SpiderBehaviour(), {
			maxHealth: 160.0,
			damage: 100.0,
			speed: 2.0,
			shell: "mvz2:flesh",
			isFlying: false,
			includeCoreBehaviour: false
		});
		ensureEnemyCommon(engine, spiDef);
		spiDef.properties.set("mvz2:size", new Vec3(104, 48, 48));
		spiDef.properties.set("mvz2:undead", false);
		spiDef.properties.set("mvz2:crySound", NamespaceID.parse("mvz2:spider_cry"));
		spiDef.properties.set("mvz2:deathSound", NamespaceID.parse("mvz2:spider_death"));

		// 3.2 CaveSpider — HP 120, speed 2.0, low_enemy (52x24x24), floats over water
		var caveDef = VanillaContent.registerEnemy(engine, VanillaIDs.CAVE_SPIDER, new CaveSpiderBehaviour(), {
			maxHealth: 120.0,
			damage: 100.0,
			speed: 2.0,
			shell: "mvz2:flesh",
			isFlying: false,
			includeCoreBehaviour: false
		});
		ensureEnemyCommon(engine, caveDef);
		caveDef.properties.set("mvz2:size", new Vec3(52, 24, 24));
		caveDef.properties.set("mvz2:low_enemy", true);
		caveDef.properties.set("mvz2:undead", false);
		caveDef.properties.set("mvz2:waterInteraction", 3);
		caveDef.properties.set("mvz2:crySound", NamespaceID.parse("mvz2:spider_cry"));
		caveDef.properties.set("mvz2:deathSound", NamespaceID.parse("mvz2:spider_death"));

		// 3.3 Ghast — HP 100, dmg 150, flying (y=80), fire-immune, shoots aimed fire_charges
		var ghastDef = VanillaContent.registerEnemy(engine, VanillaIDs.GHAST, new GhastBehaviour(), {
			maxHealth: 100.0,
			damage: 150.0,
			speed: 1.0,
			shell: "mvz2:apparition",
			isFlying: true,
			includeCoreBehaviour: false
		});
		// Ghast handles its own flying movement & death (no melee!)
		removeBehaviourId(ghastDef, "mvz2:enemy_common");
		ghastDef.properties.set("mvz2:size", new Vec3(64, 64, 64));
		ghastDef.properties.set("mvz2:flying_enemy", true);
		ghastDef.properties.set("mvz2:immune_fire", true);
		ghastDef.properties.set("mvz2:undead", false);
		ghastDef.properties.set("mvz2:waterInteraction", 3);
		ghastDef.properties.set("mvz2:projectileId", NamespaceID.parse(VanillaIDs.FIRE_CHARGE));
		ghastDef.properties.set("mvz2:shotOffset", new Vec3(10, 10, 0));
		ghastDef.properties.set("mvz2:shotVelocity", new Vec3(10, 0, 0));
		ghastDef.properties.set("mvz2:crySound", NamespaceID.parse("mvz2:ghast_cry"));
		ghastDef.properties.set("mvz2:deathSound", NamespaceID.parse("mvz2:ghast_death"));

		// 3.4 MotherTerror — HP 200, speed 2.0, parasitizes flesh allies + hatches ParasiteTerrors on death
		var mtDef = VanillaContent.registerEnemy(engine, VanillaIDs.MOTHER_TERROR, new MotherTerrorBehaviour(), {
			maxHealth: 200.0,
			damage: 100.0,
			speed: 2.0,
			shell: "mvz2:flesh",
			isFlying: false,
			includeCoreBehaviour: false
		});
		ensureEnemyCommon(engine, mtDef);
		mtDef.properties.set("mvz2:size", new Vec3(104, 48, 48));
		mtDef.properties.set("mvz2:undead", false);
		mtDef.properties.set("mvz2:crySound", NamespaceID.parse("mvz2:terror_cry"));
		mtDef.properties.set("mvz2:deathSound", NamespaceID.parse("mvz2:terror_death"));

		// 3.5 ParasiteTerror — HP 50, speed 4.0 (ultra fast!), low_enemy (52x24x24), drowns in water
		var ptDef = VanillaContent.registerEnemy(engine, VanillaIDs.PARASITE_TERROR, new ParasiteTerrorBehaviour(), {
			maxHealth: 50.0,
			damage: 100.0,
			speed: 4.0,
			shell: "mvz2:flesh",
			isFlying: false,
			includeCoreBehaviour: false
		});
		ensureEnemyCommon(engine, ptDef);
		ptDef.properties.set("mvz2:size", new Vec3(52, 24, 24));
		ptDef.properties.set("mvz2:low_enemy", true);
		ptDef.properties.set("mvz2:undead", false);
		ptDef.properties.set("mvz2:waterInteraction", 2);
		ptDef.properties.set("mvz2:crySound", NamespaceID.parse("mvz2:terror_cry"));
		ptDef.properties.set("mvz2:deathSound", NamespaceID.parse("mvz2:terror_death"));

		// =====================================================================
		// 4. NYAN CAT CART (Dream Rainbow Trail / Nightmare Nyaightmare)
		// =====================================================================
		var nyanDef = VanillaContent.registerCart(engine, VanillaIDs.NYAN_CAT, new NyanCatBehaviour(), {
			speed: 16.0,
			includeCommonBehaviour: false
		});
		removeBehaviourId(nyanDef, "mvz2:cart_common");
		nyanDef.properties.set("mvz2:gravity", 0.0);
		nyanDef.properties.set("mvz2:waterInteraction", 0);
		nyanDef.properties.set("mvz2:size", new Vec3(56, 32, 56));
		nyanDef.properties.set("mvz2:cartTriggerSound", NamespaceID.parse("mvz2:meow"));

		// =====================================================================
		// 5. CHAPTER 2 NIGHTMARE EFFECTS (Portals, Timer, Crushing Walls)
		// =====================================================================
		ensureEffectDef(engine, VanillaIDs.NIGHTMARE_PORTAL, new NightmarePortalBehaviour(), 30);
		ensureEffectDef(engine, EFFECT_NIGHTMARE_PORTAL_PANDORA, new NightmarePortalPandoraBehaviour(), 30);
		ensureEffectDef(engine, EFFECT_NIGHTMAREAPER_TIMER, new NightmareaperTimerBehaviour(), -1);
		ensureEffectDef(engine, VanillaIDs.CRUSHING_WALLS, new CrushingWallsBehaviour(), -1);

		// =====================================================================
		// 6. BOSS 1 (SLENDERMAN) & BOSS 2 (NIGHTMAREAPER)
		// =====================================================================
		var slenDef = VanillaContent.registerBoss(engine, VanillaIDs.SLENDERMAN, new SlenderManBehaviour(), {
			maxHealth: 2500.0,
			hpTheme: "nightmare",
			bgmTrack: VanillaIDs.BGM_NIGHTMARE_BOSS,
			bgmPhase2Track: VanillaIDs.BGM_NIGHTMARE_BOSS2,
			shell: "mvz2:normal"
		});
		slenDef.properties.set("mvz2:size", new Vec3(50, 120, 50));
		slenDef.properties.set("mvz2:gravity", 0.0);
		slenDef.properties.set("mvz2:isFlying", true);
		slenDef.properties.set("mvz2:immuneVortex", true);
		slenDef.properties.set("mvz2:waterInteraction", 0);

		var reapDef = VanillaContent.registerBoss(engine, VanillaIDs.NIGHTMAREAPER, new NightmareaperBehaviour(), {
			maxHealth: 4000.0,
			hpTheme: "nightmare",
			bgmTrack: VanillaIDs.BGM_NIGHTMARE_BOSS2,
			shell: "mvz2:bone"
		});
		reapDef.properties.set("mvz2:size", new Vec3(48, 52, 48));
		reapDef.properties.set("mvz2:gravity", 0.0);
		reapDef.properties.set("mvz2:isFlying", true);
		reapDef.properties.set("mvz2:undead", true);
		reapDef.properties.set("mvz2:immuneVortex", true);
		reapDef.properties.set("mvz2:waterInteraction", 0);
	}

	public static function onStageStart(level:LevelEngine, stageId:String):Void {
		var st = new Ch2LevelState();
		levelStates.set(level, st);

		var isNightmare = isNightmareLevel(level) || stageId == VanillaIDs.STAGE_DREAM_11 || stageId == STAGE_NIGHTMARE_11 || stageId == VanillaIDs.STAGE_NIGHTMARES_REVENGE;
		if (isNightmare) {
			level.bossHpTheme = "nightmare";
		}
		// Sync NyanCat carts to Dream vs Nyaightmare mode
		for (e in level.entities) {
			if (!e.removed && e.definition.id.full == VanillaIDs.NYAN_CAT) {
				NyanCatBehaviour.setNyaightmare(e, isNightmare);
			}
		}
	}

	public static function onStageUpdate(level:LevelEngine, stageId:String):Void {
		var st = levelStates.get(level);
		if (st == null) return;

		// 1. Update SlenderMan's NightmareDecrepify lockout timer
		if (st.decrepifyTicks > 0) {
			st.decrepifyTicks--;
		}

		// 2. Update Nightmareaper's Darkness blackout shader level (smooth 30t fade-in / fade-out!)
		if (st.darknessTimeout > 0) {
			st.darknessTimeout--;
			st.darknessElapsed++;
			var minEdge = st.darknessElapsed < st.darknessTimeout ? st.darknessElapsed : st.darknessTimeout;
			var dark = minEdge / 30.0;
			if (dark > 1.0) dark = 1.0;
			if (dark < 0.0) dark = 0.0;
			level.darknessLevel = dark;
			if (st.darknessTimeout <= 0) {
				level.darknessLevel = 0.0;
				st.darknessElapsed = 0;
			}
		} else if (level.darknessLevel > 0.0) {
			level.darknessLevel = Math.max(0.0, level.darknessLevel - (1.0 / 30.0));
		}

		// 3. Dream 11 / Nightmares Revenge post-wave-10 watching eye omen (exact NightmareStageBehaviour.PostWave)
		if ((stageId == VanillaIDs.STAGE_DREAM_11 || stageId == VanillaIDs.STAGE_NIGHTMARES_REVENGE)
			&& !st.watchingEyeSpawned && level.currentWave > 10 && level.currentWave < level.totalWaves) {
			st.watchingEyeSpawned = true;
			var cx = level.gridLeftX + level.maxColumnCount * level.gridWidth * 0.5;
			var cz = level.gridBottomZ + level.maxLaneCount * level.gridHeight * 0.5;
			level.spawnEffect("slender_static", cx, cz, {intensity: 0.45, duration: 1.4});
			level.playSound("odd");
		}
	}

	public static function onBossSpawn(level:LevelEngine, stageId:String):Null<Entity> {
		if (stageId == VanillaIDs.STAGE_DREAM_11 || stageId == VanillaIDs.STAGE_NIGHTMARES_REVENGE) {
			return spawnSlenderMan(level, true);
		}
		if (stageId == STAGE_NIGHTMARE_11) {
			return spawnNightmareaper(level);
		}
		return null;
	}

	/** Spawns Chapter 2 Boss 1 (SlenderMan) with exact SlendermanTransitionBuff VFX/SFX & Boss HP theme. */
	public static function spawnSlenderMan(level:LevelEngine, spawnPhase2OnDeath:Bool = true):Null<Entity> {
		var col = Std.int(Math.min(4, level.maxColumnCount - 1));
		var lane = Std.int(Math.min(2, level.maxLaneCount - 1));
		var pos = new Vec3(level.getEntityColumnX(col), 0.0, level.getEntityLaneZ(lane));
		var boss = level.spawn(VanillaIDs.SLENDERMAN, pos);
		if (boss != null) {
			boss.velocity.y = 5.0;
			boss.setBool("spawnPhase2OnDeath", spawnPhase2OnDeath);
			level.bossBarActive = true;
			level.activeBossId = VanillaIDs.SLENDERMAN;
			level.bossHpTheme = "nightmare";
			level.bgmOverride = VanillaIDs.BGM_NIGHTMARE_BOSS;
			level.playSound("splash_big");
			level.playSound("glass_break_big");
			level.screenShake(30, 30);
			level.spawnEffect("slender_static", pos.x, pos.z, {fullscreen: true, intensity: 0.9, duration: 1.2});
			level.spawnEffect("nightmare_portal", pos.x, pos.z, {radius: 64.0, duration: 1.0});
			level.showBanner("BOSS 降临：瘦长鬼影！", 120);
			level.notifyBossHpChanged(boss);
		}
		return boss;
	}

	/** Spawns Chapter 2 Boss 2 (Nightmareaper) with Nightmare Glass shatter transition & Boss HP theme. */
	public static function spawnNightmareaper(level:LevelEngine):Null<Entity> {
		var col = Std.int(Math.min(4, level.maxColumnCount - 1));
		var lane = Std.int(Math.min(2, level.maxLaneCount - 1));
		var pos = new Vec3(level.getEntityColumnX(col), 0.0, level.getEntityLaneZ(lane));
		var boss = level.spawn(VanillaIDs.NIGHTMAREAPER, pos);
		if (boss != null) {
			NightmareaperBehaviour.enterAppear(boss);
			level.bossBarActive = true;
			level.activeBossId = VanillaIDs.NIGHTMAREAPER;
			level.bossHpTheme = "nightmare";
			level.bgmOverride = VanillaIDs.BGM_NIGHTMARE_BOSS2;
			level.playSound("dialog_judge");
			level.spawnEffect("nightmare_portal", pos.x, pos.z, {radius: 72.0, duration: 1.2});
			level.showBanner("最终 BOSS：梦魇收割者！点击屏幕可推回挤压墙壁！", 150);
			level.notifyBossHpChanged(boss);
		}
		return boss;
	}
}

// =============================================================================
// SHARED CHAPTER 2 BUFFS (GravityPad, Weakness, DreamSilk Sleep, Parasite, Parabot, Vortex)
// =============================================================================

/** Exact GravityPadGravityBuff.cs: speed * 0.5, gravity + 2, grounds airborne enemies! */
class GravityPadSlowBuffDef extends BuffDefinition {
	public static final INSTANCE:GravityPadSlowBuffDef = new GravityPadSlowBuffDef();
	public static inline final ID:String = "mvz2:gravity_pad_gravity";

	public function new() {
		super(NamespaceID.parse(ID));
		addModifier(new PropertyModifier("mvz2:speed", ModifierOp.Multiply, 0.5, 10));
		addModifier(new PropertyModifier("mvz2:gravity", ModifierOp.Add, 2.0, 10));
	}

	override public function onUpdate(buff:Buff, entity:Entity):Void {
		if (entity.removed || entity.isDead) return;
		var floorY = entity.groundY;
		if (entity.position.y > floorY) {
			entity.position.y = Math.max(floorY, entity.position.y - 3.333);
		}
		entity.setBool("gravityGrounded", true);
	}

	public static function applyOrRefresh(target:Entity, durationTicks:Int = 15):Void {
		for (b in target.buffs) {
			if (b.definition.id.full == ID) {
				b.remainingTicks = durationTicks;
				return;
			}
		}
		target.addBuff(new Buff(INSTANCE, durationTicks));
	}
}

/** Exact EnemyWeaknessBuff.cs: attackSpeed * 0.5 & melee damage * 0 for 150 ticks (5s)! */
class EnemyWeaknessBuffDef extends BuffDefinition {
	public static final INSTANCE:EnemyWeaknessBuffDef = new EnemyWeaknessBuffDef();
	public static inline final ID:String = "mvz2:enemy_weakness";

	public function new() {
		super(NamespaceID.parse(ID));
		addModifier(new PropertyModifier("mvz2:attackSpeed", ModifierOp.Multiply, 0.5, 10));
		addModifier(new PropertyModifier("mvz2:damage", ModifierOp.Multiply, 0.0, 10));
	}

	override public function onUpdate(buff:Buff, entity:Entity):Void {
		if (entity.removed || entity.isDead) return;
		entity.setBool("weakened", buff.remainingTicks > 1);
	}

	public static function applyOrRefresh(target:Entity, durationTicks:Int = 150):Void {
		if (target == null || target.removed || target.isDead) return;
		target.setBool("weakened", true);
		for (b in target.buffs) {
			if (b.definition.id.full == ID) {
				if (b.remainingTicks < durationTicks) b.remainingTicks = durationTicks;
				return;
			}
		}
		target.addBuff(new Buff(INSTANCE, durationTicks));
	}
}

/** Exact DreamSilkBuff.cs: puts contraption to sleep for 1500t (50s), rings alarm at 36t, drops Starshard on wake! */
class DreamSilkSleepBuffDef extends BuffDefinition {
	public static final INSTANCE:DreamSilkSleepBuffDef = new DreamSilkSleepBuffDef();
	public static inline final ID:String = "mvz2:dream_silk_sleep";
	public static inline final MAX_TIMEOUT:Int = 1500;
	public static inline final RING_DURATION:Int = 36;

	public function new() {
		super(NamespaceID.parse(ID));
	}

	override public function onUpdate(buff:Buff, entity:Entity):Void {
		if (entity.removed || entity.isDead) {
			buff.remainingTicks = 0;
			return;
		}
		var rem = buff.remainingTicks;
		// Keep entity asleep for the remaining ticks
		if (entity.sleepTicks < 2 && rem > 1) {
			entity.sleepTicks = 2;
		}
		// Periodic Zzz sleep bubbles
		if (rem % 30 == 0 && rem > RING_DURATION) {
			entity.level.spawnEffect("sleep_zzz", entity.position.x, entity.position.z, {scale: 0.9});
		}
		// Wake-up alarm at 36t remaining
		if (rem == RING_DURATION) {
			entity.level.playSound("dream_alarm");
			entity.level.playSound("wakeup");
		}
		// Bounce scale during alarm ring
		if (rem <= RING_DURATION && rem > 1) {
			var t = 1.0 - (rem / RING_DURATION);
			entity.scaleY = 1.0 + Math.sin(t * Math.PI * 2.0) * 0.25;
		}
		// Final tick: wake up and produce a Starshard!
		if (rem == 1) {
			entity.scaleY = 1.0;
			entity.sleepTicks = 0;
			entity.setBool("dreamSilked", false);
			var pos = entity.position.add(new Vec3(0, 24, 0));
			var star = entity.level.spawn(VanillaIDs.STARSHARD, pos, entity);
			if (star != null) {
				star.velocity.set(entity.rng.nextRange(-1.5, 1.5), 6.0, 0.0);
			}
			entity.level.playSound("starshard_appear");
			entity.level.spawnEffect("starshard_burst", pos.x, pos.z, {color: 0xFFCCFF});
		}
	}

	public static function apply(target:Entity, durationTicks:Int = MAX_TIMEOUT):Void {
		target.setBool("dreamSilked", true);
		target.applySleep(durationTicks);
		target.addBuff(new Buff(INSTANCE, durationTicks));
	}
}

/**
 * Exact TerrorParasitizedBuff.cs:
 *   - Incubates parasiteHealth from -50 at +1/6 per tick (600t = 20s to hatch at 50)
 *   - Hatches (3 + cfg.parasitizedTerrorAdd) ParasiteTerrors at >=50 OR if host dies while parasiteHealth > 0
 *   - Deals 100 ignore-armor self-damage to host + bloody SFX + gore VFX!
 */
class TerrorParasitizedBuffDef extends BuffDefinition {
	public static final INSTANCE:TerrorParasitizedBuffDef = new TerrorParasitizedBuffDef();
	public static inline final ID:String = "mvz2:terror_parasitized";
	public static inline final HEALTH_SPEED:Float = 1.0 / 6.0;
	public static inline final MAX_PARASITE_HEALTH:Float = 50.0;
	public static inline final BURST_DAMAGE:Float = 100.0;

	public function new() {
		super(NamespaceID.parse(ID));
	}

	override public function onUpdate(buff:Buff, entity:Entity):Void {
		if (entity.removed) {
			buff.remainingTicks = 0;
			return;
		}
		if (entity.getBool("parasiteBursted", false)) {
			buff.remainingTicks = 0;
			return;
		}

		var ph = entity.getNum("parasiteHealth", -50.0);
		if (entity.isDead) {
			if (ph > 0.0) {
				burstParasites(entity, ph);
			}
			entity.setBool("parasitized", false);
			entity.setBool("parasiteBursted", true);
			buff.remainingTicks = 0;
			return;
		}

		ph += HEALTH_SPEED;
		entity.setNum("parasiteHealth", ph);
		if (ph >= MAX_PARASITE_HEALTH) {
			burstParasites(entity, MAX_PARASITE_HEALTH);
			entity.setBool("parasitized", false);
			entity.setBool("parasiteBursted", true);
			buff.remainingTicks = 0;
		}
	}

	public static function burstParasites(host:Entity, health:Float):Void {
		var cfg = DifficultyRules.getConfig(host.level.difficulty);
		var count = Std.int(Math.max(1, 3 + cfg.parasitizedTerrorAdd));
		var center = new Vec3(host.position.x, host.position.y + 12.0, host.position.z);
		for (i in 0...count) {
			var p = host.level.spawn(VanillaIDs.PARASITE_TERROR, center.add(new Vec3((i - 1) * 14.0, 0, 0)), host);
			if (p != null) {
				p.faction = host.faction;
				p.faceLeft = host.faceLeft;
				p.health = Math.max(1.0, Math.min(p.maxHealth, health));
			}
		}
		if (!host.isDead) {
			host.takeDamage(new DamageInput(BURST_DAMAGE, DamageEffects.IGNORE_ARMOR | DamageEffects.MUTE, host));
		}
		host.level.playSound("bloody");
		host.level.spawnVfx("gore", center.x, center.y + 18.0, center.z, 0x7F0000, 22, "parasite_burst");
	}

	public static function apply(host:Entity):Void {
		host.setBool("parasitized", true);
		host.setBool("parasiteBursted", false);
		host.setNum("parasiteHealth", -50.0);
		host.addBuff(new Buff(INSTANCE, -1));
	}

	public static function hasBuff(host:Entity):Bool {
		return host.getBool("parasitized", false);
	}
}

/** Exact ParabotBuff.cs: 180-tick nanobot infection dealing periodic damage. */
class Ch2ParabotBuffDef extends BuffDefinition {
	public static final INSTANCE:Ch2ParabotBuffDef = new Ch2ParabotBuffDef();
	public static inline final ID:String = "mvz2:parabot_buff";
	public static inline final MAX_TIMEOUT:Int = 180;

	public function new() {
		super(NamespaceID.parse(ID));
	}

	override public function onUpdate(buff:Buff, entity:Entity):Void {
		if (entity.removed || entity.isDead) {
			buff.remainingTicks = 0;
			return;
		}
		if (buff.remainingTicks % 30 == 0) {
			entity.takeDamage(new DamageInput(10.0, DamageEffects.IGNORE_ARMOR | DamageEffects.MUTE));
		}
	}

	public static function applyOrRefresh(target:Entity, faction:Int, durationTicks:Int = MAX_TIMEOUT):Void {
		target.setNum("parabotFaction", faction);
		for (b in target.buffs) {
			if (b.definition.id.full == ID) {
				b.remainingTicks = durationTicks;
				return;
			}
		}
		target.addBuff(new Buff(INSTANCE, durationTicks));
	}
}

/** Exact VortexHopperDragBuff.cs: spirals drowned enemies inward around the whirlpool center. */
class VortexDragBuffDef extends BuffDefinition {
	public static final INSTANCE:VortexDragBuffDef = new VortexDragBuffDef();
	public static inline final ID:String = "mvz2:vortex_drag";

	public function new() {
		super(NamespaceID.parse(ID));
	}

	override public function onUpdate(buff:Buff, entity:Entity):Void {
		if (entity.removed) {
			buff.remainingTicks = 0;
			return;
		}
		var cx = entity.getNum("vortexCx", entity.position.x);
		var cz = entity.getNum("vortexCz", entity.position.z);
		var radius = Math.max(10.0, entity.getNum("vortexRadius", 40.0) - 3.0);
		var angle = (entity.getNum("vortexAngle", 0.0) + 16.0) % 360.0;
		entity.setNum("vortexRadius", radius);
		entity.setNum("vortexAngle", angle);

		var rad = angle * Math.PI / 180.0;
		entity.position.x = cx + Math.cos(rad) * radius;
		entity.position.z = cz + Math.sin(rad) * radius;
		entity.position.y -= 1.2;
	}

	public static function apply(enemy:Entity, center:Vec3):Void {
		var dx = enemy.position.x - center.x;
		var dz = enemy.position.z - center.z;
		enemy.setNum("vortexCx", center.x);
		enemy.setNum("vortexCz", center.z);
		enemy.setNum("vortexRadius", Math.sqrt(dx * dx + dz * dz));
		enemy.setNum("vortexAngle", Math.atan2(dz, dx) * 180.0 / Math.PI);
		enemy.addBuff(new Buff(INSTANCE, 35));
	}
}

// =============================================================================
// CHAPTER 2 CONTRAPTIONS (All 9 — Exact 1:1 Unity 0.7 Contraptions/Chapter2/)
// =============================================================================

/**
 * 1:1 LilyPad (睡莲 — LilyPad.cs + LilyPadCarrier.cs):
 *   - Aquatic carrier (cost 25, HP 300) allowing land contraptions to be placed on water tiles
 *   - On Evoke: spawns LilyPads on every valid open water tile in the 3x3 neighborhood + water_splash VFX
 *   - On Death: non-aquatic passenger on the same water grid drowns
 */
class LilyPadBehaviour extends EntityBehaviour {
	public function new() {
		super(NamespaceID.parse(VanillaIDs.LILY_PAD));
	}

	override public function init(entity:Entity):Void {
		entity.isAquatic = true;
		entity.isCarrier = true;
		entity.layer = LawnGrid.LAYER_CARRIER;
		entity.level.spawnEffect("water_splash", entity.position.x, entity.position.z, {scale: 0.8});
	}

	override public function onEvoke(entity:Entity):Void {
		var level = entity.level;
		var col = entity.getColumn();
		var lane = entity.getLane();
		var lilyDef = level.getEntityDefinition(VanillaIDs.LILY_PAD);
		if (lilyDef == null) return;

		for (x in (col - 1)...(col + 2)) {
			for (y in (lane - 1)...(lane + 2)) {
				var grid = level.getGrid(x, y);
				if (grid == null || !grid.canPlace(lilyDef)) continue;
				var pos = level.getEntityGridPosition(x, y);
				pos.y = level.getGroundY(pos.x, pos.z);
				var lily = level.spawn(VanillaIDs.LILY_PAD, pos, entity);
				if (lily != null) {
					grid.setEntity(lily);
					level.spawnEffect("water_splash", pos.x, pos.z, {scale: 0.9});
				}
			}
		}
		level.playSound("water");
	}

	override public function postDeath(entity:Entity, info:DeathInfo):Void {
		var grid = entity.level.getGrid(entity.getColumn(), entity.getLane());
		if (grid != null && grid.isWater) {
			var passenger = grid.getMainEntity();
			if (passenger != null && !passenger.isDead && !passenger.isAquatic) {
				entity.level.spawnEffect("water_splash", passenger.position.x, passenger.position.z, {scale: 1.0});
				entity.level.playSound("water");
				passenger.die(new DeathInfo(info.source, DamageEffects.MUTE));
			}
		}
	}
}

/**
 * 1:1 Drivenser (驱动发射器 — Drivenser.cs):
 *   - Upgradeable Lv0..Lv4 (MAX_UPGRADE_LEVEL=4): fires (level + 1) arrows per volley spaced by floor(15/count) ticks!
 *   - Upgrades via DrivenserBehaviour.upgrade(entity) OR manual Trigger (spending 125 energy unless conveyor/noEnergy)
 *   - Evoke: fires 5 piercing Large Arrows (damage = entity.getDamage() * 30 = 600 each, spell_card SFX)!
 */
class DrivenserBehaviour extends EntityBehaviour {
	public static inline final MAX_UPGRADE_LEVEL:Int = 4;
	public static inline final I_ZOMBIE_LEVEL:Int = 2;
	static inline final ATTACK_INTERVAL_MIN:Int = 40;
	static inline final ATTACK_INTERVAL_MAX:Int = 45;

	public function new() {
		super(NamespaceID.parse(VanillaIDs.DRIVENSER));
	}

	override public function init(entity:Entity):Void {
		var t = entity.rng.nextInt(ATTACK_INTERVAL_MIN, ATTACK_INTERVAL_MAX + 1);
		entity.setField("shootTimer", new FrameTimer(t));
		entity.setField("repeatTimer", new FrameTimer(15));
		entity.setNum("upgradeLevel", 0);
		entity.setNum("repeatCount", 0);
		entity.setNum("blockerBlend", 0);
		entity.triggerReady = true;
	}

	public static function getUpgradeLevel(entity:Entity):Int {
		return Std.int(entity.getNum("upgradeLevel", 0));
	}

	public static function canUpgrade(entity:Entity):Bool {
		return entity != null && !entity.removed && !entity.isDead
			&& entity.definition.id.full == VanillaIDs.DRIVENSER
			&& getUpgradeLevel(entity) < MAX_UPGRADE_LEVEL;
	}

	public static function upgrade(entity:Entity):Bool {
		if (!canUpgrade(entity)) return false;
		var next = getUpgradeLevel(entity) + 1;
		entity.setNum("upgradeLevel", next);
		entity.triggerReady = (next < MAX_UPGRADE_LEVEL);
		entity.level.playSound("mechanism");
		entity.level.spawnVfx("evoke", entity.position.x, entity.position.y + 28, entity.position.z, 0xCCAA66, 26, "gear");
		return true;
	}

	public static function onManualTrigger(entity:Entity):Bool {
		if (!canUpgrade(entity)) return false;
		var freeUpgrade = (entity.level.conveyor != null || (entity.level.stage != null && entity.level.stage.startEnergy == 0 && entity.level.energy == 0));
		var cost = 125;
		if (!freeUpgrade) {
			if (entity.level.energy < cost) return false;
			entity.level.addEnergy(-cost);
		}
		return upgrade(entity);
	}

	override public function onEvoke(entity:Entity):Void {
		entity.evoked = true;
		entity.setNum("repeatCount", 5);
		var st:FrameTimer = entity.getField("shootTimer");
		if (st != null) st.resetTime(10);
		entity.level.spawnEffect("evoke_ring", entity.position.x, entity.position.z, {color: 0xFFCC44});
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead) return;
		var level = getUpgradeLevel(entity);
		var blend = entity.getNum("blockerBlend", 0.0) * 0.5 + level * 0.5;
		entity.setNum("blockerBlend", blend);
		entity.armProgress = blend / MAX_UPGRADE_LEVEL;
		entity.triggerReady = (level < MAX_UPGRADE_LEVEL);

		if (entity.evoked) {
			var st:FrameTimer = entity.getField("shootTimer");
			if (st != null && st.runToExpired()) {
				fireLargeArrow(entity);
				var rem = Std.int(entity.getNum("repeatCount", 0)) - 1;
				entity.setNum("repeatCount", rem);
				if (rem <= 0) {
					entity.evoked = false;
					st.resetTime(entity.rng.nextInt(ATTACK_INTERVAL_MIN, ATTACK_INTERVAL_MAX + 1));
				} else {
					st.resetTime(15);
				}
			}
			return;
		}

		var st:FrameTimer = entity.getField("shootTimer");
		if (st != null && st.runToExpired(entity.getAttackSpeed())) {
			if (hasEnemyInLane(entity)) {
				var count = level + 1;
				entity.setNum("repeatCount", count);
				var rt:FrameTimer = entity.getField("repeatTimer");
				if (rt != null) {
					rt.resetTime(Std.int(Math.max(1, Math.floor(15.0 / count))));
					rt.frame = 0; // Fire first arrow immediately on this tick!
				}
			}
			st.resetTime(entity.rng.nextInt(ATTACK_INTERVAL_MIN, ATTACK_INTERVAL_MAX + 1));
		}

		var rep = Std.int(entity.getNum("repeatCount", 0));
		if (rep > 0) {
			var rt:FrameTimer = entity.getField("repeatTimer");
			if (rt != null && rt.runToExpired(entity.getAttackSpeed())) {
				fireArrow(entity);
				entity.setNum("repeatCount", rep - 1);
				rt.reset();
			}
		}
	}

	function hasEnemyInLane(entity:Entity):Bool {
		var lane = entity.getLane();
		var dir = entity.getFacingX();
		for (e in entity.level.entities) {
			if (!e.canBeTargeted() || !EntityTypes.isEnemyType(e.type) || !entity.isHostile(e)) continue;
			if (e.getLane() == lane && (e.position.x - entity.position.x) * dir >= -10) return true;
		}
		return false;
	}

	function fireArrow(entity:Entity):Void {
		var dir = entity.getFacingX();
		var pos = entity.position.add(new Vec3(25 * dir, 30, 0));
		var arrow = entity.level.spawn(VanillaIDs.ARROW, pos, entity);
		if (arrow != null) {
			arrow.faction = entity.faction;
			arrow.faceLeft = entity.faceLeft;
			arrow.velocity.set(10.0 * dir, 0, 0);
			arrow.properties.set("mvz2:damage", entity.getDamage());
			arrow.properties.set("mvz2:gravity", 0.0);
			arrow.properties.set("mvz2:friction", 0.0);
		}
		entity.shootAnimTicks = 10;
		entity.level.playSound("bow");
	}

	function fireLargeArrow(entity:Entity):Void {
		var dir = entity.getFacingX();
		var pos = entity.position.add(new Vec3(25 * dir, 30, 0));
		var la = entity.level.spawn(VanillaIDs.LARGE_ARROW, pos, entity);
		if (la != null) {
			la.faction = entity.faction;
			la.faceLeft = entity.faceLeft;
			la.velocity.set(1.0 * dir, 0, 0); // Accelerates +0.3/t per LargeArrow.cs!
			la.properties.set("mvz2:damage", entity.getDamage() * 30.0);
			la.properties.set("mvz2:gravity", 0.0);
			la.properties.set("mvz2:friction", 0.0);
		}
		entity.shootAnimTicks = 15;
		entity.level.playSound("spell_card");
	}
}

/**
 * 1:1 GravityPad (重力板 — GravityPad.cs):
 *   - Carrier pad pulling overhead projectiles down (-3.333/t to minY=5) so arrows hit low enemies
 *   - Gravity Aura (every 7t): slows hostile enemies 0.5x & pulls flying enemies (Ghast) down to ground!
 *   - Evoke: drops an Anvil (mvz2:anvil) from y+600 crushing enemies underneath for 1800 damage!
 */
class GravityPadBehaviour extends EntityBehaviour {
	public static inline final AFFECT_HEIGHT:Float = 64.0;
	public static inline final MIN_HEIGHT:Float = 5.0;
	public static inline final PULL_DOWN_SPEED:Float = -3.333;

	public function new() {
		super(NamespaceID.parse(VanillaIDs.GRAVITY_PAD));
	}

	override public function init(entity:Entity):Void {
		entity.isCarrier = true;
		entity.layer = LawnGrid.LAYER_CARRIER;
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead) return;
		var halfW = entity.size.x * 0.5 + 12.0;
		var halfD = entity.size.z * 0.5 + 12.0;
		var minY = entity.position.y + MIN_HEIGHT;

		// 1. Pull overhead projectiles downward onto low-enemy elevation
		for (other in entity.level.entities) {
			if (other.removed || other.isDead) continue;
			if (Math.abs(other.position.x - entity.position.x) > halfW) continue;
			if (Math.abs(other.position.z - entity.position.z) > halfD) continue;

			if (other.type == EntityTypes.PROJECTILE) {
				if (other.properties.getBool("mvz2:ignore_gravity_pad", false)) continue;
				if (other.position.y > minY && other.position.y <= entity.position.y + AFFECT_HEIGHT + 40.0) {
					other.position.y = Math.max(minY, other.position.y + PULL_DOWN_SPEED);
					other.setBool("gravityPulled", true);
				}
			} else if (entity.ageTicks % 7 == 0 && EntityTypes.isEnemyType(other.type) && entity.isHostile(other)) {
				// 2. Gravity Aura on hostile enemies (slows 0.5x + grounds flying Ghasts!)
				GravityPadSlowBuffDef.applyOrRefresh(other, 14);
			}
		}
	}

	override public function onEvoke(entity:Entity):Void {
		var pos = entity.position.add(new Vec3(0, 600.0, 0));
		var anvil = entity.level.spawn(VanillaIDs.ANVIL, pos, entity);
		if (anvil != null) {
			anvil.faction = entity.faction;
			anvil.setBool("falling", true);
			anvil.setField("smashedIds", new Array<Int>());
		}
		entity.level.spawnEffect("evoke_ring", entity.position.x, entity.position.z, {color: 0x8866FF});
	}
}

/**
 * 1:1 VortexHopper (漩涡漏斗 — VortexHopper.cs + VortexHopperSpinBuff.cs + VortexHopperEvokedBuff.cs):
 *   - Aquatic trap sitting in water; on contact (or enemy within range 40), starts spinning invincibly,
 *     dragging & drowning all nearby non-boss enemies in a whirlpool while sinking (y -= 1 until -48 -> remove)!
 *   - Evoke: triples range (40 -> 120) and immediately starts spinning!
 */
class VortexHopperBehaviour extends EntityBehaviour {
	public function new() {
		super(NamespaceID.parse(VanillaIDs.VORTEX_HOPPER));
	}

	override public function init(entity:Entity):Void {
		entity.isAquatic = true;
		entity.setBool("spinning", false);
	}

	override public function canEvoke(entity:Entity):Bool {
		return !entity.getBool("spinning", false);
	}

	override public function onEvoke(entity:Entity):Void {
		if (entity.getBool("spinning", false)) return;
		entity.evoked = true;
		entity.properties.set("mvz2:range", entity.getModFloat("mvz2:range", 40.0) * 3.0);
		startSpin(entity);
	}

	function startSpin(hopper:Entity):Void {
		if (hopper.getBool("spinning", false)) return;
		hopper.setBool("spinning", true);
		hopper.isInvincible = true;
		hopper.isFlying = true;
		hopper.properties.set("mvz2:gravity", 0.0);
		hopper.properties.set("mvz2:canDeactive", false);
		hopper.level.playSound("vortex");
		hopper.level.spawnEffect("water_splash", hopper.position.x, hopper.position.z, {radius: hopper.getModFloat("mvz2:range", 40.0)});
		dragEnemiesNearby(hopper);
	}

	override public function postCollision(entity:Entity, other:Entity):Void {
		if (entity.isDead || entity.getBool("spinning", false)) return;
		if (other.type != EntityTypes.ENEMY || !entity.isHostile(other) || other.isDead) return;
		if (other.properties.getBool("mvz2:immuneVortex", false)) return;
		startSpin(entity);
		dragEnemy(entity, other);
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead) return;
		if (!entity.getBool("spinning", false)) {
			// Also detect enemies wading within range on the water tile
			var range = entity.getModFloat("mvz2:range", 40.0);
			for (e in entity.level.entities) {
				if (!e.canBeTargeted() || e.type != EntityTypes.ENEMY || !entity.isHostile(e)) continue;
				if (e.properties.getBool("mvz2:immuneVortex", false)) continue;
				if (entity.position.distXZ(e.position) <= range) {
					startSpin(entity);
					return;
				}
			}
			return;
		}

		// Spinning state: drag enemies & sink below water surface
		dragEnemiesNearby(entity);
		entity.velocity.y = -1.0;
		entity.armProgress = Math.min(1.0, entity.armProgress + 0.05);
		if (entity.ageTicks % 6 == 0) {
			entity.level.spawnEffect("water_splash", entity.position.x, entity.position.z, {scale: 0.7});
		}
		if (entity.position.y <= entity.groundY - 48.0) {
			entity.remove();
		}
	}

	function dragEnemiesNearby(hopper:Entity):Void {
		var range = hopper.getModFloat("mvz2:range", 40.0);
		for (target in hopper.level.entities) {
			if (target.removed || target.isDead || target.type != EntityTypes.ENEMY) continue;
			if (!hopper.isHostile(target)) continue;
			if (target.properties.getBool("mvz2:immuneVortex", false)) continue;
			if (hopper.position.distXZ(target.position) < range) {
				dragEnemy(hopper, target);
			}
		}
	}

	function dragEnemy(hopper:Entity, enemy:Entity):Void {
		if (enemy.isDead || enemy.getBool("vortexDragged", false)) return;
		enemy.setBool("vortexDragged", true);
		VortexDragBuffDef.apply(enemy, hopper.position);
		enemy.die(new DeathInfo(hopper, DamageEffects.IGNORE_ARMOR | DamageEffects.MUTE));
	}
}

/**
 * 1:1 Pistenser (活塞发射器 — Pistenser.cs):
 *   - Anti-air dispenser firing mvz2:spike (damage 20)
 *   - Every 8t detects highest hostile enemy in lane and extends head height (EXTEND_SPEED=10/t) to intercept flying Ghasts!
 *   - Evoke (30t): opens hatch & lobs a SpikeBall (damage = 9x = 180) at EVERY hostile target on the lawn!
 */
class PistenserBehaviour extends EntityBehaviour {
	public static inline final BASE_SHOT_HEIGHT:Float = 30.0;
	public static inline final EXTEND_SPEED:Float = 10.0;
	public static inline final EVOCATION_TIME:Int = 30;
	public static inline final DETECT_INTERVAL:Int = 8;
	static inline final ATTACK_INTERVAL_MIN:Int = 40;
	static inline final ATTACK_INTERVAL_MAX:Int = 45;

	public function new() {
		super(NamespaceID.parse(VanillaIDs.PISTENSER));
	}

	override public function init(entity:Entity):Void {
		entity.setField("shootTimer", new FrameTimer(entity.rng.nextInt(ATTACK_INTERVAL_MIN, ATTACK_INTERVAL_MAX + 1)));
		entity.setField("evokeTimer", new FrameTimer(EVOCATION_TIME));
		entity.setNum("extend", 0.0);
		entity.setNum("extendDir", 0);
		entity.setBool("seededSpikeBalls", false);
	}

	override public function onEvoke(entity:Entity):Void {
		entity.evoked = true;
		entity.setBool("seededSpikeBalls", false);
		var et:FrameTimer = entity.getField("evokeTimer");
		if (et != null) et.resetTime(EVOCATION_TIME);
		entity.level.playSound("piston_in");
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead) return;
		if (entity.evoked) {
			var et:FrameTimer = entity.getField("evokeTimer");
			if (et != null) {
				et.run();
				if (!entity.getBool("seededSpikeBalls", false) && et.frame <= 15) {
					entity.setBool("seededSpikeBalls", true);
					seedSpikeBalls(entity);
				}
				if (et.expired) {
					entity.evoked = false;
					entity.level.playSound("piston_out");
				}
			}
			return;
		}

		updateExtend(entity);

		var st:FrameTimer = entity.getField("shootTimer");
		if (st != null && st.runToExpired(entity.getAttackSpeed())) {
			if (findHighestTargetInLane(entity) != null) {
				fireSpike(entity);
			}
			st.resetTime(entity.rng.nextInt(ATTACK_INTERVAL_MIN, ATTACK_INTERVAL_MAX + 1));
		}
	}

	function findHighestTargetInLane(entity:Entity):Null<Entity> {
		var lane = entity.getLane();
		var dir = entity.getFacingX();
		var best:Null<Entity> = null;
		var bestY = -9999.0;
		for (e in entity.level.entities) {
			if (!e.canBeTargeted() || !EntityTypes.isEnemyType(e.type) || !entity.isHostile(e)) continue;
			if (e.getLane() != lane || (e.position.x - entity.position.x) * dir < -10) continue;
			if (e.position.y > bestY) {
				bestY = e.position.y;
				best = e;
			}
		}
		return best;
	}

	function updateExtend(entity:Entity):Void {
		if (entity.ageTicks % DETECT_INTERVAL == 0) {
			entity.setField("extendTarget", findHighestTargetInLane(entity));
		}
		var target:Null<Entity> = entity.getField("extendTarget");
		var extend = entity.getNum("extend", 0.0);
		var desired = 0.0;
		if (target != null && !target.removed && !target.isDead && target.position.y > entity.position.y + BASE_SHOT_HEIGHT) {
			var targetCenterY = target.position.y + target.size.y * 0.5;
			desired = Math.max(0.0, targetCenterY - (entity.position.y + BASE_SHOT_HEIGHT));
		}

		if (Math.abs(desired - extend) >= 10.0 || desired == 0.0) {
			var prevDir = Std.int(entity.getNum("extendDir", 0));
			var dir = desired > extend ? 1 : (desired < extend ? -1 : 0);
			if (dir != prevDir) {
				if (dir == 1) entity.level.playSound("piston_out");
				else if (dir == -1) entity.level.playSound("piston_in");
				entity.setNum("extendDir", dir);
			}
			var nextH = extend + EXTEND_SPEED * dir;
			if ((desired - nextH) * dir < 0) nextH = desired;
			if (nextH < 0.0) nextH = 0.0;
			entity.setNum("extend", nextH);
			entity.armProgress = Math.min(1.0, nextH / 80.0);
		}
	}

	function fireSpike(entity:Entity):Void {
		var dir = entity.getFacingX();
		var extend = entity.getNum("extend", 0.0);
		var pos = entity.position.add(new Vec3(25 * dir, BASE_SHOT_HEIGHT + extend, 0));
		var spike = entity.level.spawn(VanillaIDs.SPIKE, pos, entity);
		if (spike != null) {
			spike.faction = entity.faction;
			spike.faceLeft = entity.faceLeft;
			spike.velocity.set(10.0 * dir, 0, 0);
			spike.properties.set("mvz2:damage", entity.getDamage());
			spike.properties.set("mvz2:gravity", 0.0);
			spike.properties.set("mvz2:friction", 0.0);
		}
		entity.shootAnimTicks = 12;
		entity.level.playSound("bow");
	}

	function seedSpikeBalls(entity:Entity):Void {
		var extend = entity.getNum("extend", 0.0);
		var startPos = entity.position.add(new Vec3(0, extend + 54.0, 0));
		var flyTime = 24.0;
		var g = 1.0;
		var soundPlayed = false;

		for (target in entity.level.entities) {
			if (!target.canBeTargeted() || !EntityTypes.isEnemyType(target.type) || !entity.isHostile(target)) continue;
			if (!soundPlayed) {
				entity.level.playSound("small_explosion");
				soundPlayed = true;
			}
			var tx = target.position.x + target.velocity.x * flyTime;
			var tz = target.position.z + target.velocity.z * flyTime;
			var ty = entity.level.getGroundY(tx, tz);
			var vx = (tx - startPos.x) / flyTime;
			var vz = (tz - startPos.z) / flyTime;
			var vy = (ty - startPos.y) / flyTime + 0.5 * g * flyTime;

			var ball = entity.level.spawn(VanillaIDs.SPIKE_BALL, startPos, entity);
			if (ball != null) {
				ball.faction = entity.faction;
				ball.velocity.set(vx, vy, vz);
				ball.properties.set("mvz2:damage", entity.getDamage() * 9.0);
				ball.properties.set("mvz2:gravity", g);
			}
		}
	}
}

/**
 * 1:1 Totenser (图腾发射器 — Totenser.cs + FireBreath.cs):
 *   - Long-range: fires weakening mvz2:dart (damage 15, inflicts 150t Weakness on flesh enemies)
 *   - Close-range (range_2 = 200 ahead in lane): continuous Fire Breath dealing (damage * 2/3 = 10) FIRE dmg every 15t
 *   - Evoke (48t): opens stone hatch & throws piercing 1800-dmg Poison Javelin leaving Weakness Gas clouds!
 */
class TotenserBehaviour extends EntityBehaviour {
	public static inline final FIRE_DETECT_INTERVAL:Int = 7;
	public static inline final FIRE_DAMAGE_COOLDOWN:Int = 15;
	public static inline final THROW_JAVELIN_TIME:Int = 30;
	public static inline final MAX_EVOCATION_TIME:Int = 48;
	static inline final ATTACK_INTERVAL_MIN:Int = 40;
	static inline final ATTACK_INTERVAL_MAX:Int = 45;

	public function new() {
		super(NamespaceID.parse(VanillaIDs.TOTENSER));
	}

	override public function init(entity:Entity):Void {
		entity.setField("shootTimer", new FrameTimer(entity.rng.nextInt(ATTACK_INTERVAL_MIN, ATTACK_INTERVAL_MAX + 1)));
		entity.setNum("fireCooldown", 0);
		entity.setNum("evokeTick", 0);
		entity.setBool("fireBreathing", false);
	}

	override public function onEvoke(entity:Entity):Void {
		entity.evoked = true;
		entity.setNum("evokeTick", 0);
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead) return;

		// Close-range Fire Breath runs continuously even alongside darts
		updateFireBreath(entity);

		if (entity.evoked) {
			var t = Std.int(entity.getNum("evokeTick", 0)) + 1;
			entity.setNum("evokeTick", t);
			if (t == 1 || t == 45) {
				entity.level.playSound("stone_hatch");
			}
			if (t == THROW_JAVELIN_TIME) {
				throwPoisonJavelin(entity);
			}
			if (t >= MAX_EVOCATION_TIME) {
				entity.setNum("evokeTick", 0);
				entity.evoked = false;
			}
			return;
		}

		var st:FrameTimer = entity.getField("shootTimer");
		if (st != null && st.runToExpired(entity.getAttackSpeed())) {
			if (hasEnemyInLane(entity)) {
				fireDart(entity);
			}
			st.resetTime(entity.rng.nextInt(ATTACK_INTERVAL_MIN, ATTACK_INTERVAL_MAX + 1));
		}
	}

	function hasEnemyInLane(entity:Entity):Bool {
		var lane = entity.getLane();
		var dir = entity.getFacingX();
		for (e in entity.level.entities) {
			if (!e.canBeTargeted() || !EntityTypes.isEnemyType(e.type) || !entity.isHostile(e)) continue;
			if (e.getLane() == lane && (e.position.x - entity.position.x) * dir >= -10) return true;
		}
		return false;
	}

	function updateFireBreath(entity:Entity):Void {
		var range2 = entity.getModFloat("mvz2:range_2", 200.0);
		var lane = entity.getLane();
		var dir = entity.getFacingX();

		if (entity.ageTicks % FIRE_DETECT_INTERVAL == 0) {
			var found = false;
			for (e in entity.level.entities) {
				if (!e.canBeTargeted() || !EntityTypes.isEnemyType(e.type) || !entity.isHostile(e)) continue;
				if (e.getLane() != lane) continue;
				var dx = (e.position.x - entity.position.x) * dir;
				if (dx >= -8.0 && dx <= range2) {
					found = true;
					break;
				}
			}
			entity.setBool("fireBreathing", found);
		}

		if (entity.getBool("fireBreathing", false)) {
			var cd = Std.int(entity.getNum("fireCooldown", 0)) - 1;
			if (cd <= 0) {
				var fireDmg = entity.getDamage() * (2.0 / 3.0);
				for (e in entity.level.entities) {
					if (!e.canBeTargeted() || !EntityTypes.isEnemyType(e.type) || !entity.isHostile(e)) continue;
					if (e.getLane() != lane) continue;
					var dx = (e.position.x - entity.position.x) * dir;
					if (dx >= -8.0 && dx <= range2) {
						entity.level.damageEntity(e, fireDmg, DamageEffects.FIRE | DamageEffects.MUTE, entity);
					}
				}
				entity.level.spawnEffect("fire_burn", entity.position.x + dir * 70.0, entity.position.z, {scale: 1.0});
				entity.level.playSound("fire");
				cd = FIRE_DAMAGE_COOLDOWN;
			}
			entity.setNum("fireCooldown", cd);
		}
	}

	function fireDart(entity:Entity):Void {
		var dir = entity.getFacingX();
		var pos = entity.position.add(new Vec3(25 * dir, 30, 0));
		var dart = entity.level.spawn(VanillaIDs.DART, pos, entity);
		if (dart != null) {
			dart.faction = entity.faction;
			dart.faceLeft = entity.faceLeft;
			dart.velocity.set(10.0 * dir, 0, 0);
			dart.properties.set("mvz2:damage", entity.getDamage());
			dart.properties.set("mvz2:gravity", 0.0);
			dart.properties.set("mvz2:friction", 0.0);
		}
		entity.shootAnimTicks = 12;
		entity.level.playSound("bow");
	}

	function throwPoisonJavelin(entity:Entity):Void {
		var dir = entity.getFacingX();
		var pos = entity.position.add(new Vec3(80 * dir, 80, 0));
		var jav = entity.level.spawn(VanillaIDs.POISON_JAVELIN, pos, entity);
		if (jav != null) {
			jav.faction = entity.faction;
			jav.faceLeft = entity.faceLeft;
			jav.velocity.set(33.0 * dir, 0, 0);
			jav.properties.set("mvz2:damage", 1800.0);
			jav.properties.set("mvz2:gravity", 1.0);
			jav.setField("hitIds", new Array<Int>());
		}
		entity.level.playSound("fling");
		entity.level.playSound("poison_cast");
	}
}

/**
 * 1:1 DreamCrystal (梦境水晶 — DreamCrystal.cs + DreamCrystalEvocationBuff.cs):
 *   - 3000 HP defensive crystal passively regenerating +2 HP/tick (60 HP/s)
 *   - Evoke: full heal + 150t invincibility + heals ALL friendly contraptions within 100px by +20 HP/tick!
 */
class DreamCrystalBehaviour extends EntityBehaviour {
	public static inline final HEAL_PER_FRAME:Float = 2.0;
	public static inline final EVOKE_HEAL_PER_FRAME:Float = 20.0;
	public static inline final EVOKE_RADIUS:Float = 100.0;
	public static inline final EVOKE_DURATION:Int = 150;

	public function new() {
		super(NamespaceID.parse(VanillaIDs.DREAM_CRYSTAL));
	}

	override public function init(entity:Entity):Void {
		entity.setNum("evokeTicks", 0);
	}

	override public function onEvoke(entity:Entity):Void {
		entity.evoked = true;
		entity.isInvincible = true;
		entity.health = entity.maxHealth;
		entity.setNum("evokeTicks", EVOKE_DURATION);
		entity.level.playSound("sparkle");
		entity.level.spawnEffect("heal_plus", entity.position.x, entity.position.z, {radius: EVOKE_RADIUS});
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead) return;

		// Passive self-regeneration
		if (entity.health < entity.maxHealth) {
			entity.health = Math.min(entity.maxHealth, entity.health + HEAL_PER_FRAME);
			if (entity.ageTicks % 20 == 0) {
				entity.level.spawnEffect("heal_plus", entity.position.x, entity.position.z, {scale: 0.7});
			}
		}

		// Evoked invincible healing aura
		var et = Std.int(entity.getNum("evokeTicks", 0));
		if (et > 0) {
			et--;
			entity.setNum("evokeTicks", et);
			entity.isInvincible = true;
			entity.glowAmount = 0.8;
			for (other in entity.level.entities) {
				if (other.removed || other.isDead || other.type != EntityTypes.PLANT || !entity.isFriendly(other)) continue;
				if (entity.position.distXZ(other.position) <= EVOKE_RADIUS && other.health < other.maxHealth) {
					other.health = Math.min(other.maxHealth, other.health + EVOKE_HEAL_PER_FRAME);
				}
			}
			if (et % 15 == 0) {
				entity.level.spawnEffect("heal_plus", entity.position.x, entity.position.z, {radius: EVOKE_RADIUS});
			}
			if (et <= 0) {
				entity.evoked = false;
				entity.isInvincible = false;
				entity.glowAmount = 0.0;
			}
		}
	}
}

/**
 * 1:1 DreamSilk (梦境丝绸 — DreamSilk.cs + DreamSilkBuff.cs):
 *   - Tool contraption placed onto an awake friendly deactivatable contraption (in LAYER_TOOL so main isn't clobbered)
 *   - Puts that contraption to sleep for 1500 ticks (50s); on natural wake-up produces a Starshard pickup!
 */
class DreamSilkBehaviour extends EntityBehaviour {
	public function new() {
		super(NamespaceID.parse(VanillaIDs.DREAM_SILK));
	}

	override public function canEvoke(entity:Entity):Bool return false;

	override public function init(entity:Entity):Void {
		entity.layer = LawnGrid.LAYER_TOOL;
		entity.isInvincible = true;
		entity.isInvisible = true;
		entity.timeout = 30;
		entity.level.playSound("sparkle");

		var grid = entity.level.getGrid(entity.getColumn(), entity.getLane());
		if (grid != null) {
			var order = [LawnGrid.LAYER_PROTECTOR, LawnGrid.LAYER_MAIN, LawnGrid.LAYER_CARRIER];
			for (layer in order) {
				var target = grid.getEntity(layer);
				if (target == null || target == entity || !canSleep(target)) continue;
				DreamSilkSleepBuffDef.apply(target, DreamSilkSleepBuffDef.MAX_TIMEOUT);
				entity.setBool("appliedSleep", true);
				entity.level.spawnEffect("sleep_zzz", target.position.x, target.position.z, {scale: 1.0});
				break;
			}
		}
	}

	public static function canSleep(target:Entity):Bool {
		if (target == null || target.removed || target.isDead) return false;
		if (target.type != EntityTypes.PLANT) return false;
		if (target.sleepTicks > 0 || target.frozenTicks > 0 || target.shockedTicks > 0) return false;
		if (!target.properties.getBool("mvz2:canDeactive", true)) return false;
		if (target.faction != 0) return false;
		return true;
	}
}

/**
 * 1:1 Anvil (铁砧 — Anvil.cs + ContraptionFallBuff.cs):
 *   - Dropped from y+600 by GravityPad Evoke
 *   - Smashes every hostile enemy beneath for 1800 crush damage while falling, plays anvil SFX on landing,
 *     and remains as a 2500 HP defensive metal wall!
 */
class AnvilBehaviour extends EntityBehaviour {
	public static inline final FALL_DAMAGE_MULT:Float = 18.0;

	public function new() {
		super(NamespaceID.parse(VanillaIDs.ANVIL));
	}

	override public function canEvoke(entity:Entity):Bool return false;

	override public function update(entity:Entity):Void {
		if (entity.isDead) return;
		if (!entity.getBool("falling", false)) return;

		var smashed:Array<Int> = entity.getField("smashedIds");
		if (smashed == null) {
			smashed = [];
			entity.setField("smashedIds", smashed);
		}
		var dmg = entity.getDamage() * FALL_DAMAGE_MULT;
		for (other in entity.level.entities) {
			if (!other.canBeTargeted() || !EntityTypes.isEnemyType(other.type) || !entity.isHostile(other)) continue;
			if (smashed.indexOf(other.id) >= 0) continue;
			if (entity.overlapsXZ(other) && entity.position.y <= other.position.y + other.size.y + 16.0) {
				smashed.push(other.id);
				entity.level.damageEntity(other, dmg, DamageEffects.CRUSH | DamageEffects.MUTE, entity);
			}
		}

		if (entity.position.y <= entity.groundY + 0.5) {
			entity.position.y = entity.groundY;
			entity.velocity.y = 0.0;
			entity.setBool("falling", false);
			entity.level.playSound("anvil");
			entity.level.screenShake(6, 12);
			var grid = entity.level.getGrid(entity.getColumn(), entity.getLane());
			if (grid != null && grid.getMainEntity() == null) {
				grid.setLayerEntity(LawnGrid.LAYER_MAIN, entity);
			}
		}
	}
}

// =============================================================================
// CHAPTER 2 PROJECTILES (All 8 — Exact 1:1 Unity 0.7 Projectiles/Chapter2/)
// =============================================================================

/** 1:1 LargeArrow (Drivenser Evoke): accelerates +0.3/t, pierces carrying overflow damage! */
class Ch2LargeArrowBehaviour extends EntityBehaviour {
	public function new() {
		super(NamespaceID.parse(VanillaIDs.LARGE_ARROW));
	}

	override public function init(entity:Entity):Void {
		entity.setField("hitIds", new Array<Int>());
	}

	override public function update(entity:Entity):Void {
		var dir = entity.velocity.x >= 0 ? 1.0 : -1.0;
		entity.velocity.x += 0.3 * dir;
		var maxX = entity.level.area != null ? entity.level.area.enemySpawnX + 120.0 : 1200.0;
		if (entity.position.x > maxX || entity.position.x < 0) entity.remove();
	}

	override public function postCollision(entity:Entity, other:Entity):Void {
		if (entity.removed || other.removed || other.isDead || !entity.isHostile(other)) return;
		if (entity.faction == 0 && !EntityTypes.isEnemyType(other.type)) return;
		if (entity.faction == 1 && other.type != EntityTypes.PLANT && other.type != EntityTypes.OBSTACLE) return;

		var hitIds:Array<Int> = entity.getField("hitIds");
		if (hitIds == null) { hitIds = []; entity.setField("hitIds", hitIds); }
		if (hitIds.indexOf(other.id) >= 0) return;
		hitIds.push(other.id);

		var dmg = entity.getDamage();
		var out = entity.level.damageEntity(other, dmg, 0, entity);
		var consumed = out.armorDamage + out.bodyDamage;
		var overflow = dmg - consumed;
		if (!out.fatal || overflow <= 0.0) {
			entity.remove();
		} else {
			entity.properties.set("mvz2:damage", overflow);
		}
	}
}

/** 1:1 Spike (Pistenser normal): hits flying & ground enemies cleanly. */
class Ch2SpikeBehaviour extends EntityBehaviour {
	public function new() {
		super(NamespaceID.parse(VanillaIDs.SPIKE));
	}

	override public function update(entity:Entity):Void {
		var maxX = entity.level.area != null ? entity.level.area.enemySpawnX + 120.0 : 1200.0;
		if (entity.position.x > maxX || entity.position.x < 0) entity.remove();
	}

	override public function postCollision(entity:Entity, other:Entity):Void {
		if (entity.removed || other.removed || other.isDead || !entity.isHostile(other)) return;
		if (entity.faction == 0 && !EntityTypes.isEnemyType(other.type)) return;
		if (entity.faction == 1 && other.type != EntityTypes.PLANT && other.type != EntityTypes.OBSTACLE) return;

		// Respect vertical height against high flying enemies
		if (other.isFlying && other.position.y > entity.position.y + 42.0) return;
		entity.level.damageEntity(other, entity.getDamage(), 0, entity);
		entity.remove();
	}
}

/** 1:1 SpikeBall (Pistenser Evoke): arcs to ground and erupts into Giant Spike dealing armor-ignoring AoE! */
class Ch2SpikeBallBehaviour extends EntityBehaviour {
	public function new() {
		super(NamespaceID.parse(VanillaIDs.SPIKE_BALL));
	}

	override public function update(entity:Entity):Void {
		if (entity.ageTicks > 2 && entity.position.y <= entity.groundY + 1.0 && entity.velocity.y <= 0) {
			var dmg = entity.getDamage();
			entity.level.playSound("giant_spike");
			entity.level.spawnVfx("hit", entity.position.x, entity.groundY + 32.0, entity.position.z, 0xCCCCCC, 48.0, "giant_spike");
			for (other in entity.level.entities) {
				if (!other.canBeTargeted() || !EntityTypes.isEnemyType(other.type) || !entity.isHostile(other)) continue;
				if (entity.position.distXZ(other.position) <= 48.0) {
					entity.level.damageEntity(other, dmg, DamageEffects.IGNORE_ARMOR, entity);
				}
			}
			entity.remove();
		}
	}
}

/** 1:1 Dart (Totenser normal): deals 15 damage & inflicts 150-tick Weakness on flesh enemies! */
class Ch2DartBehaviour extends EntityBehaviour {
	public function new() {
		super(NamespaceID.parse(VanillaIDs.DART));
	}

	override public function update(entity:Entity):Void {
		var maxX = entity.level.area != null ? entity.level.area.enemySpawnX + 120.0 : 1200.0;
		if (entity.position.x > maxX || entity.position.x < 0) entity.remove();
	}

	override public function postCollision(entity:Entity, other:Entity):Void {
		if (entity.removed || other.removed || other.isDead || !entity.isHostile(other)) return;
		if (entity.faction == 0 && !EntityTypes.isEnemyType(other.type)) return;
		if (entity.faction == 1 && other.type != EntityTypes.PLANT && other.type != EntityTypes.OBSTACLE) return;

		var out = entity.level.damageEntity(other, entity.getDamage(), 0, entity);
		if (other.type == EntityTypes.ENEMY && out.bodyDamage > 0) {
			var shell = other.properties.getID("mvz2:shell");
			if (shell == null || shell.full == "mvz2:flesh") {
				EnemyWeaknessBuffDef.applyOrRefresh(other, 150);
			}
		}
		entity.remove();
	}
}

/** 1:1 PoisonJavelin (Totenser Evoke): piercing 1800-dmg javelin trailing Weakness Gas pulses every 3 ticks! */
class Ch2PoisonJavelinBehaviour extends EntityBehaviour {
	public function new() {
		super(NamespaceID.parse(VanillaIDs.POISON_JAVELIN));
	}

	override public function init(entity:Entity):Void {
		entity.setField("hitIds", new Array<Int>());
		entity.setNum("gasCooldown", 3);
	}

	override public function update(entity:Entity):Void {
		var cd = Std.int(entity.getNum("gasCooldown", 3)) - 1;
		if (cd <= 0) {
			cd = 3;
			// Weakness Gas cloud pulse inflicting 150t Weakness to enemies in 50px radius
			entity.level.spawnVfx("hit", entity.position.x, entity.position.y, entity.position.z, 0x77AA44, 36.0, "weakness_gas");
			for (other in entity.level.entities) {
				if (!other.canBeTargeted() || other.type != EntityTypes.ENEMY || !entity.isHostile(other)) continue;
				if (entity.position.distXZ(other.position) <= 56.0) {
					EnemyWeaknessBuffDef.applyOrRefresh(other, 150);
				}
			}
		}
		entity.setNum("gasCooldown", cd);

		var maxX = entity.level.area != null ? entity.level.area.enemySpawnX + 120.0 : 1200.0;
		if (entity.position.x > maxX || entity.position.x < 0 || (entity.ageTicks > 2 && entity.position.y <= entity.groundY + 0.5)) {
			entity.remove();
		}
	}

	override public function postCollision(entity:Entity, other:Entity):Void {
		if (entity.removed || other.removed || other.isDead || !entity.isHostile(other)) return;
		if (entity.faction == 0 && !EntityTypes.isEnemyType(other.type)) return;
		if (entity.faction == 1 && other.type != EntityTypes.PLANT && other.type != EntityTypes.OBSTACLE) return;

		var hitIds:Array<Int> = entity.getField("hitIds");
		if (hitIds == null) { hitIds = []; entity.setField("hitIds", hitIds); }
		if (hitIds.indexOf(other.id) >= 0) return;
		hitIds.push(other.id);

		// Damage both armor and body (exact PoisonJavelin entities.xml damageEffects)
		entity.level.damageEntity(other, entity.getDamage(), DamageEffects.IGNORE_ARMOR, entity);
		if (other.type == EntityTypes.ENEMY) {
			EnemyWeaknessBuffDef.applyOrRefresh(other, 150);
		}
	}
}

/** 1:1 FireCharge (Ghast): 3D flying fiery explosive projectile (range 40, FIRE | EXPLOSION). */
class Ch2FireChargeBehaviour extends EntityBehaviour {
	public function new() {
		super(NamespaceID.parse(VanillaIDs.FIRE_CHARGE));
	}

	override public function init(entity:Entity):Void {
		entity.isFlying = true; // Moves cleanly in 3D without snapping to ground until detonation!
	}

	override public function update(entity:Entity):Void {
		var maxX = entity.level.area != null ? entity.level.area.enemySpawnX + 140.0 : 1220.0;
		if (entity.position.x > maxX || entity.position.x < 0) {
			entity.remove();
			return;
		}
		if (entity.position.y <= entity.groundY + 2.0) {
			explode(entity);
		}
	}

	override public function postCollision(entity:Entity, other:Entity):Void {
		if (entity.removed || other.removed || other.isDead || !entity.isHostile(other)) return;
		if (entity.faction == 1 && other.type != EntityTypes.PLANT && other.type != EntityTypes.OBSTACLE) return;
		if (entity.faction == 0 && !EntityTypes.isEnemyType(other.type)) return;

		var pMinY = entity.position.y - entity.size.y * 0.5;
		var pMaxY = entity.position.y + entity.size.y * 0.5;
		if (pMinY > other.position.y + other.size.y + 12.0 || pMaxY < other.position.y - 12.0) return;

		explode(entity);
	}

	function explode(entity:Entity):Void {
		if (entity.removed) return;
		var range = entity.getModFloat("mvz2:range", 40.0) + 16.0;
		var dmg = entity.getDamage();
		for (target in entity.level.entities) {
			if (target.removed || target.isDead || !entity.isHostile(target)) continue;
			if (entity.faction == 1 && target.type != EntityTypes.PLANT && target.type != EntityTypes.OBSTACLE) continue;
			if (entity.faction == 0 && !EntityTypes.isEnemyType(target.type)) continue;
			if (entity.position.distXZ(target.position) <= range) {
				entity.level.damageEntity(target, dmg, DamageEffects.FIRE | DamageEffects.EXPLOSION, entity);
			}
		}
		entity.level.playSound("explosion1");
		entity.level.spawnEffect("fire_burn", entity.position.x, entity.position.z, {radius: range});
		entity.level.spawnVfx("explosion", entity.position.x, entity.position.y + 8.0, entity.position.z, 0xFF7722, range);
		entity.remove();
	}
}

/** 1:1 Parabot (Projectiles/Chapter2/Parabot.cs): deals damage & attaches 180t ParabotBuff. */
class Ch2ParabotBehaviour extends EntityBehaviour {
	public function new() {
		super(NamespaceID.parse(VanillaIDs.PARABOT));
	}

	override public function update(entity:Entity):Void {
		var maxX = entity.level.area != null ? entity.level.area.enemySpawnX + 120.0 : 1200.0;
		if (entity.position.x > maxX || entity.position.x < 0) entity.remove();
	}

	override public function postCollision(entity:Entity, other:Entity):Void {
		if (entity.removed || other.removed || other.isDead || !entity.isHostile(other)) return;
		if (entity.faction == 0 && !EntityTypes.isEnemyType(other.type)) return;
		if (entity.faction == 1 && other.type != EntityTypes.PLANT && other.type != EntityTypes.OBSTACLE) return;

		var hadShield = other.shieldArmor > 0;
		entity.level.damageEntity(other, entity.getDamage(), 0, entity);
		if (!hadShield && !other.isDead) {
			Ch2ParabotBuffDef.applyOrRefresh(other, entity.faction, Ch2ParabotBuffDef.MAX_TIMEOUT);
		}
		entity.remove();
	}
}

/** 1:1 BreakoutPearl (Projectiles/Chapter2/BreakoutPearl.cs): bounces off walls & enemies for 800 damage. */
class Ch2BreakoutPearlBehaviour extends EntityBehaviour {
	public function new() {
		super(NamespaceID.parse(VanillaIDs.BREAKOUT_PEARL));
	}

	override public function update(entity:Entity):Void {
		var level = entity.level;
		var maxX = level.getGridRightX() + 40.0;
		if (entity.position.x < level.gridLeftX - 100.0) {
			entity.remove();
			return;
		}
		if (entity.position.x > maxX) {
			entity.position.x = maxX;
			entity.velocity.x = -Math.abs(entity.velocity.x);
			level.playSound("pearl_touch");
		}
		var topZ = level.getGridTopZ();
		var botZ = level.gridBottomZ;
		if (entity.position.z > topZ) {
			entity.position.z = topZ;
			entity.velocity.z = -Math.abs(entity.velocity.z);
			level.playSound("pearl_touch");
		} else if (entity.position.z < botZ) {
			entity.position.z = botZ;
			entity.velocity.z = Math.abs(entity.velocity.z);
			level.playSound("pearl_touch");
		}
	}

	override public function postCollision(entity:Entity, other:Entity):Void {
		if (entity.removed || other.removed || other.isDead || !entity.isHostile(other)) return;
		if (!EntityTypes.isEnemyType(other.type)) return;
		entity.level.damageEntity(other, entity.getDamage(), 0, entity);
		var dx = entity.position.x - other.position.x;
		var dz = entity.position.z - other.position.z;
		var len = Math.sqrt(dx * dx + dz * dz);
		var spd = Math.sqrt(entity.velocity.x * entity.velocity.x + entity.velocity.z * entity.velocity.z);
		if (len > 0.001 && spd > 0.001) {
			entity.velocity.x = (dx / len) * spd;
			entity.velocity.z = (dz / len) * spd;
		} else {
			entity.velocity.x = -entity.velocity.x;
		}
		entity.level.playSound("pearl_touch");
	}
}

// =============================================================================
// CHAPTER 2 DREAM ENEMIES (All 5 — Exact 1:1 Unity 0.7 Enemies/Chapter2/)
// =============================================================================

/**
 * 1:1 Spider (蜘蛛 — Spider.cs):
 *   - HP 160, speed 2.0, flesh shell, spider_cry/spider_death
 *   - Climbs over defensive contraptions (obsidian, dream_crystal, anvil, stone_shield) at 0.83 * speed/tick!
 */
class SpiderBehaviour extends EntityBehaviour {
	public static inline final STATE_CLIMB:Int = 20;

	public function new() {
		super(NamespaceID.parse(VanillaIDs.SPIDER));
	}

	override public function init(entity:Entity):Void {
		entity.setBool("climbing", false);
	}

	static function canClimb(spider:Entity, target:Entity):Bool {
		if (target == null || target.removed || target.isDead) return false;
		if (target.type != EntityTypes.PLANT || !spider.isHostile(target)) return false;
		if (target.getLane() != spider.getLane()) return false;
		if (target.properties.getBool("mvz2:isFloor", false)) return false;
		if (!target.properties.getBool("mvz2:defensive", false)) return false;
		return true;
	}

	override public function postCollision(entity:Entity, other:Entity):Void {
		if (entity.isDead || other.isDead) return;
		if (canClimb(entity, other)) {
			// Climb over defensive walls instead of chewing them!
			entity.setField("climbTarget", other);
			entity.setBool("climbing", true);
			if (entity.meleeTarget == other) entity.meleeTarget = null;
		}
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead) return;
		var target:Null<Entity> = entity.getField("climbTarget");
		if (target != null) {
			if (!canClimb(entity, target) || !entity.overlapsXZ(target)) {
				entity.setField("climbTarget", null);
				entity.setBool("climbing", false);
				entity.properties.set("mvz2:gravity", 1.0);
			} else {
				entity.meleeTarget = null;
				entity.state = STATE_CLIMB;
				entity.setBool("climbing", true);
				entity.properties.set("mvz2:gravity", 0.0);
				var peak = target.position.y + target.size.y - 5.0;
				if (entity.position.y < peak) {
					entity.position.y = Math.min(peak, entity.position.y + 0.83 * entity.getSpeed());
				}
				entity.velocity.y = Math.max(0.0, entity.velocity.y);
				entity.velocity.x = entity.getFacingX() * entity.getSpeed() * 0.4;
			}
		} else if (entity.getBool("climbing", false)) {
			entity.setBool("climbing", false);
			entity.properties.set("mvz2:gravity", 1.0);
		}
	}
}

/**
 * 1:1 CaveSpider (洞穴蜘蛛 — CaveSpider.cs):
 *   - HP 120, speed 2.0, low_enemy (52x24x24), waterInteraction=3 (skims cleanly across water pools!)
 */
class CaveSpiderBehaviour extends EntityBehaviour {
	public function new() {
		super(NamespaceID.parse(VanillaIDs.CAVE_SPIDER));
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead) return;
		var grid = entity.level.getGrid(entity.getColumn(), entity.getLane());
		if (grid != null && grid.isWater) {
			entity.setBool("inWater", true);
			if (entity.ageTicks % 24 == 0) {
				entity.level.spawnEffect("water_splash", entity.position.x, entity.position.z, {scale: 0.45});
			}
		} else {
			entity.setBool("inWater", false);
		}
	}
}

/**
 * 1:1 Ghast (恶魂 — Ghast.cs + Ghast_MoveBehaviour.cs + Ghast_StateBehaviour.cs):
 *   - HP 100, damage 150, apparition shell, flying (targetHeight = 80 unless grounded by GravityPad), immune to pure FIRE
 *   - Never melees; floats across lane firing aimed mvz2:fire_charge every 135t (+15t telegraph)
 *   - Scales fire_charge damage by DifficultyRules.getConfig(level.difficulty).ghastDmgMult
 *   - Unlocks mvz2:return_to_sender if killed by a reflected fire_charge!
 */
class GhastBehaviour extends EntityBehaviour {
	public static inline final TARGET_HEIGHT:Float = 80.0;
	public static inline final SHOOT_COOLDOWN:Int = 135;
	public static inline final SHOOT_DURATION:Int = 15;
	static inline final WALK_SPEED_FACTOR:Float = 0.4;

	public function new() {
		super(NamespaceID.parse(VanillaIDs.GHAST));
	}

	override public function init(entity:Entity):Void {
		entity.isFlying = true;
		entity.properties.set("mvz2:gravity", 0.0);
		entity.state = Entity.STATE_WALK;
		entity.setField("stateTimer", new FrameTimer(SHOOT_COOLDOWN));
		entity.setField("rangedTarget", null);
		entity.position.y = TARGET_HEIGHT;
		entity.level.playSound("ghast_cry");
	}

	override public function postTakeDamage(entity:Entity, input:DamageInput, output:DamageOutput):Void {
		// Exact Ghast entities.xml mvz2:immune_fire = true (immune to non-explosive fire!)
		if (!entity.isDead && output.bodyDamage > 0 && input.hasEffect(DamageEffects.FIRE) && !input.hasEffect(DamageEffects.EXPLOSION)) {
			entity.health = Math.min(entity.maxHealth, entity.health + output.bodyDamage);
		}
	}

	override public function postDeath(entity:Entity, info:DeathInfo):Void {
		entity.level.enemiesKilled++;
		entity.level.playSound("ghast_death");
		if (info.source != null && info.source.definition.id.full == VanillaIDs.FIRE_CHARGE) {
			entity.level.unlockAchievement("mvz2:return_to_sender");
		}
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead) {
			entity.deathTicks++;
			entity.velocity.x *= 0.7;
			entity.position.y = Math.max(entity.groundY, entity.position.y - 3.0);
			if (entity.deathTicks >= 20) entity.remove();
			return;
		}

		// Never melee
		entity.meleeTarget = null;

		// Hover smoothly toward y=80 unless pulled down by GravityPad
		var grounded = false;
		for (b in entity.buffs) {
			if (b.definition.id.full == GravityPadSlowBuffDef.ID) {
				grounded = true;
				break;
			}
		}
		if (!grounded) {
			var desiredY = entity.groundY + TARGET_HEIGHT;
			entity.position.y += (desiredY - entity.position.y) * 0.15;
		}

		// Continuous flying advance across lane (exact Ghast_MoveBehaviour)
		entity.velocity.x = entity.getFacingX() * entity.getSpeed() * WALK_SPEED_FACTOR;

		// Ranged fire_charge attack once inside rightmost column
		var rightX = entity.level.getEntityColumnX(entity.level.maxColumnCount - 1);
		if (entity.position.x <= rightX + 40.0) {
			var timer:FrameTimer = entity.getField("stateTimer");
			if (timer != null) {
				timer.run(entity.getAttackSpeed());
				if (entity.state == Entity.STATE_WALK) {
					if (timer.expired) {
						var tgt = findTarget(entity);
						if (tgt != null) {
							entity.setField("rangedTarget", tgt);
							entity.state = Entity.STATE_RANGED_ATTACK;
							timer.resetTime(SHOOT_DURATION);
							entity.level.playSound("ghast_fire");
						} else {
							timer.reset();
						}
					}
				} else if (entity.state == Entity.STATE_RANGED_ATTACK) {
					if (timer.expired) {
						var tgt:Null<Entity> = entity.getField("rangedTarget");
						if (tgt == null || tgt.removed || tgt.isDead) tgt = findTarget(entity);
						if (tgt != null) {
							fireCharge(entity, tgt);
						}
						entity.setField("rangedTarget", null);
						entity.state = Entity.STATE_WALK;
						timer.resetTime(SHOOT_COOLDOWN);
					}
				}
			}
		}
	}

	function findTarget(entity:Entity):Null<Entity> {
		var lane = entity.getLane();
		var dir = entity.getFacingX();
		var best:Null<Entity> = null;
		var bestDist = Math.POSITIVE_INFINITY;
		for (e in entity.level.entities) {
			if (!e.canBeTargeted() || !entity.isHostile(e)) continue;
			if (e.type != EntityTypes.PLANT && e.type != EntityTypes.OBSTACLE) continue;
			if (e.getLane() != lane) continue;
			var dx = (e.position.x - entity.position.x) * dir;
			if (dx < 0) continue;
			if (dx < bestDist) {
				bestDist = dx;
				best = e;
			}
		}
		return best;
	}

	function fireCharge(entity:Entity, target:Entity):Void {
		var shootPos = entity.position.add(new Vec3(10.0 * entity.getFacingX(), 10.0, 0.0));
		var tgtCenter = new Vec3(target.position.x, target.position.y + target.size.y * 0.5, target.position.z);
		var diff = tgtCenter.sub(shootPos);
		var len = Math.sqrt(diff.x * diff.x + diff.y * diff.y + diff.z * diff.z);
		var speed = 10.0;
		var vx = len > 0.001 ? (diff.x / len) * speed : entity.getFacingX() * speed;
		var vy = len > 0.001 ? (diff.y / len) * speed : -1.5;
		var vz = len > 0.001 ? (diff.z / len) * speed : 0.0;

		var cfg = DifficultyRules.getConfig(entity.level.difficulty);
		var fc = entity.level.spawn(VanillaIDs.FIRE_CHARGE, shootPos, entity);
		if (fc != null) {
			fc.faction = entity.faction;
			fc.faceLeft = entity.faceLeft;
			fc.velocity.set(vx, vy, vz);
			fc.properties.set("mvz2:damage", entity.getDamage() * cfg.ghastDmgMult);
			fc.properties.set("mvz2:range", 40.0);
		}
		entity.level.playSound("fire_charge");
	}
}

/**
 * 1:1 MotherTerror (母体恐惧 — MotherTerror.cs + TerrorParasitiziedBuff.cs):
 *   - HP 200, speed 2.0, starts with eggs (hasEggs = true)
 *   - On colliding with a friendly flesh enemy (not another terror/parasitized), lays TerrorParasitizedBuff!
 *   - On Death while still holding eggs: bursts out (1 + cfg.motherTerrorEggAdd) ParasiteTerrors!
 */
class MotherTerrorBehaviour extends EntityBehaviour {
	public function new() {
		super(NamespaceID.parse(VanillaIDs.MOTHER_TERROR));
	}

	override public function init(entity:Entity):Void {
		entity.setBool("hasEggs", true);
	}

	public static function canLayEggOn(target:Entity):Bool {
		if (target == null || target.removed || target.isDead) return false;
		if (target.type != EntityTypes.ENEMY) return false;
		var id = target.definition.id.full;
		if (id == VanillaIDs.MOTHER_TERROR || id == VanillaIDs.PARASITE_TERROR) return false;
		var shell = target.properties.getID("mvz2:shell");
		if (shell != null && shell.full != "mvz2:flesh") return false;
		if (TerrorParasitizedBuffDef.hasBuff(target)) return false;
		return true;
	}

	override public function postCollision(entity:Entity, other:Entity):Void {
		if (entity.isDead || other.isDead || entity == other) return;
		if (!entity.getBool("hasEggs", true)) return;
		if (!entity.isFriendly(other)) return;
		if (canLayEggOn(other)) {
			TerrorParasitizedBuffDef.apply(other);
			other.level.playSound("parasitize");
			entity.setBool("hasEggs", false);
		}
	}

	override public function postDeath(entity:Entity, info:DeathInfo):Void {
		if (!entity.getBool("hasEggs", true)) return;
		entity.setBool("hasEggs", false);
		var cfg = DifficultyRules.getConfig(entity.level.difficulty);
		var count = Std.int(Math.max(0, 1 + cfg.motherTerrorEggAdd));
		var center = entity.position.add(new Vec3(0, 14, 0));
		for (i in 0...count) {
			var p = entity.level.spawn(VanillaIDs.PARASITE_TERROR, center.add(new Vec3(i * 12.0, 0, 0)), entity);
			if (p != null) {
				p.faction = entity.faction;
				p.faceLeft = entity.faceLeft;
			}
		}
		if (count > 0) {
			entity.level.playSound("bloody");
			entity.level.spawnVfx("gore", center.x, center.y + 12.0, center.z, 0x7F0000, 22, "mother_terror");
		}
	}
}

/**
 * 1:1 ParasiteTerror (寄生恐惧 — ParasiteTerror.cs):
 *   - HP 50, speed 4.0 (ultra fast!), low_enemy (52x24x24), waterInteraction=2 (drowns in water!)
 */
class ParasiteTerrorBehaviour extends EntityBehaviour {
	public function new() {
		super(NamespaceID.parse(VanillaIDs.PARASITE_TERROR));
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead) return;
		var grid = entity.level.getGrid(entity.getColumn(), entity.getLane());
		if (grid != null && grid.isWater && grid.getEntity(LawnGrid.LAYER_CARRIER) == null) {
			entity.level.spawnEffect("water_splash", entity.position.x, entity.position.z, {scale: 0.65});
			entity.level.playSound("water");
			entity.die(new DeathInfo(null, DamageEffects.IGNORE_ARMOR | DamageEffects.MUTE));
		}
	}
}

// =============================================================================
// NYAN CAT CART (Exact 1:1 NyanCat.cs — Dream Rainbow Trail / Nyaightmare!)
// =============================================================================

class NyanCatBehaviour extends EntityBehaviour {
	public static inline final CART_SPEED:Float = 16.0;
	static final RAINBOW_COLORS:Array<Int> = [0xFF3333, 0xFF9922, 0xFFEE33, 0x44EE55, 0x33AAFF, 0xAA44FF];

	public function new() {
		super(NamespaceID.parse(VanillaIDs.NYAN_CAT));
	}

	override public function init(entity:Entity):Void {
		entity.properties.set("mvz2:gravity", 0.0);
		setNyaightmare(entity, Ch2Dream.isNightmareLevel(entity.level));
	}

	public static function setNyaightmare(entity:Entity, value:Bool):Void {
		entity.setBool("nyaightmare", value);
		entity.properties.set("mvz2:cartTriggerSound", NamespaceID.parse(value ? "mvz2:nyaightmare_scream" : "mvz2:meow"));
	}

	override public function update(entity:Entity):Void {
		var isNightmare = entity.getBool("nyaightmare", false);
		if (!entity.isTriggered) {
			entity.velocity.set(0, 0, 0);
			var lane = entity.getLane();
			for (e in entity.level.entities) {
				if (!e.canBeTargeted() || e.type != EntityTypes.ENEMY || e.faction != 1) continue;
				if (e.getLane() == lane && e.position.x <= entity.position.x + 34.0 && e.position.x >= entity.position.x - 40.0) {
					entity.isTriggered = true;
					entity.level.playSound(isNightmare ? "nyaightmare_scream" : "meow");
					break;
				}
			}
		} else {
			entity.velocity.x = CART_SPEED;
			if (entity.ageTicks % 2 == 0) {
				if (isNightmare) {
					entity.level.spawnEffect("slender_static", entity.position.x - 18.0, entity.position.z, {color: 0xCC1144, scale: 0.55});
				} else {
					var col = RAINBOW_COLORS[Std.int(entity.ageTicks / 2) % RAINBOW_COLORS.length];
					entity.level.spawnVfx("nyan_rainbow", entity.position.x - 20.0, entity.position.y + 18.0, entity.position.z, col, 18.0);
					entity.level.spawnEffect("evoke_ring", entity.position.x - 16.0, entity.position.z, {color: col, scale: 0.45});
				}
			}
			var maxX = entity.level.area != null ? entity.level.area.enemySpawnX + 120.0 : 1200.0;
			if (entity.position.x > maxX) {
				entity.remove();
			}
		}
	}

	override public function postCollision(entity:Entity, other:Entity):Void {
		if (!entity.isTriggered) return;
		if (other.removed || other.isDead || other.type != EntityTypes.ENEMY || other.faction != 1) return;
		other.takeDamage(new DamageInput(1000000.0, DamageEffects.CRUSH | DamageEffects.IGNORE_ARMOR, entity));
		var isNightmare = entity.getBool("nyaightmare", false);
		entity.level.spawnVfx("hit", other.position.x, 24, other.position.z, isNightmare ? 0xCC2244 : 0xFF88EE, 22);
	}
}

// =============================================================================
// CHAPTER 2 NIGHTMARE EFFECTS (Portals, Pandora Portals, Timer, Crushing Walls)
// =============================================================================

/** 1:1 NightmarePortal.cs: opens for 30 ticks, spawns enemyID at spawnTime=15. */
class NightmarePortalBehaviour extends EntityBehaviour {
	public function new() {
		super(NamespaceID.parse(VanillaIDs.NIGHTMARE_PORTAL));
	}

	override public function init(entity:Entity):Void {
		entity.timeout = 30;
		entity.setNum("spawnTime", 15);
		entity.level.spawnEffect("nightmare_portal", entity.position.x, entity.position.z, {radius: 42.0, duration: 1.0});
	}

	override public function update(entity:Entity):Void {
		var st = Std.int(entity.getNum("spawnTime", 15));
		if (st > 0) {
			st--;
			entity.setNum("spawnTime", st);
			if (st == 0) {
				var enemyId = entity.getStr("enemyId", VanillaIDs.ZOMBIE);
				if (enemyId.length > 0) {
					var spawned = entity.level.spawn(enemyId, entity.position.clone(), entity);
					if (spawned != null) spawned.faction = entity.faction;
				}
			}
		}
	}
}

/** 1:1 NightmarePortalPandora.cs: permanent portal spawning iron_helmetted_zombie every 12s (360t) until closed! */
class NightmarePortalPandoraBehaviour extends EntityBehaviour {
	public static inline final SPAWN_INTERVAL:Int = 360; // 12 seconds at 30 TPS
	public static inline final OPEN_TIMEOUT:Int = 30;
	public static inline final CLOSE_TIMEOUT:Int = 8;

	public function new() {
		super(NamespaceID.parse(Ch2Dream.EFFECT_NIGHTMARE_PORTAL_PANDORA));
	}

	override public function init(entity:Entity):Void {
		entity.timeout = OPEN_TIMEOUT;
		entity.setBool("closing", false);
		entity.setField("spawnTimer", new FrameTimer(SPAWN_INTERVAL));
		entity.level.spawnEffect("nightmare_portal", entity.position.x, entity.position.z, {radius: 52.0, color: 0xAA22FF});
	}

	public static function close(portal:Entity):Void {
		if (portal == null || portal.removed) return;
		portal.setBool("closing", true);
		portal.timeout = CLOSE_TIMEOUT;
	}

	override public function update(entity:Entity):Void {
		if (!entity.getBool("closing", false)) {
			entity.timeout = OPEN_TIMEOUT;
			var timer:FrameTimer = entity.getField("spawnTimer");
			if (timer != null && timer.runToExpired()) {
				timer.reset();
				var enemyId = entity.getStr("enemyId", VanillaIDs.IRON_ZOMBIE);
				var spawned = entity.level.spawn(enemyId, entity.position.clone(), entity);
				if (spawned != null) spawned.faction = entity.faction;
				entity.level.playSound("odd");
				entity.level.spawnEffect("nightmare_portal", entity.position.x, entity.position.z, {radius: 46.0});
			}
		}
	}
}

/** 1:1 NightmareaperTimer.cs: enrages Nightmareaper when time (2700 + cfg.nightmareaperTimeoutAdd) expires! */
class NightmareaperTimerBehaviour extends EntityBehaviour {
	public function new() {
		super(NamespaceID.parse(Ch2Dream.EFFECT_NIGHTMAREAPER_TIMER));
	}

	override public function init(entity:Entity):Void {
		var cfg = DifficultyRules.getConfig(entity.level.difficulty);
		var total = Std.int(Math.max(300, 2700 + cfg.nightmareaperTimeoutAdd));
		entity.setNum("timerRemaining", total);
		entity.setNum("timerMax", total);
	}

	override public function update(entity:Entity):Void {
		var rem = Std.int(entity.getNum("timerRemaining", 0));
		if (rem > 0) {
			rem--;
			entity.setNum("timerRemaining", rem);
			if (rem <= 0) {
				entity.level.bgmOverride = "fade_out";
				for (b in entity.level.entities) {
					if (!b.removed && !b.isDead && b.definition.id.full == VanillaIDs.NIGHTMAREAPER) {
						NightmareaperBehaviour.enrage(b);
					}
				}
			}
		}
	}
}

/** 1:1 CrushingWalls.cs: walls close at (4 + cfg.crushingWallsSpeedAdd) * 0.01/30 per tick; click pushes back; progress >= 1 -> GameOver! */
class CrushingWallsBehaviour extends EntityBehaviour {
	public static inline final STATE_IDLE:Int = 0;
	public static inline final STATE_CLOSED:Int = 1;
	public static inline final STATE_STOPPED:Int = 2;
	public static inline final STATE_ENRAGED:Int = 3;

	public function new() {
		super(NamespaceID.parse(VanillaIDs.CRUSHING_WALLS));
	}

	override public function init(entity:Entity):Void {
		entity.state = STATE_IDLE;
		entity.setNum("progress", 0.0);
	}

	public static function enrage(wall:Entity):Void {
		if (wall != null && !wall.removed) wall.state = STATE_ENRAGED;
	}

	public static function close(wall:Entity):Void {
		if (wall != null && !wall.removed) wall.state = STATE_CLOSED;
	}

	override public function update(entity:Entity):Void {
		var progress = entity.getNum("progress", 0.0);
		switch (entity.state) {
			case STATE_IDLE:
				var cfg = DifficultyRules.getConfig(entity.level.difficulty);
				var spd = Math.max(1.0, 4.0 + cfg.crushingWallsSpeedAdd);
				progress = Math.min(1.0, progress + spd * 0.01 / 30.0);
			case STATE_ENRAGED:
				progress *= 0.8;
			case STATE_CLOSED:
				progress = Math.min(1.0, progress + (1.0 / 15.0));
				if (progress >= 1.0) {
					entity.level.screenShake(10, 15);
					entity.level.playSound("smash");
				}
			case STATE_STOPPED:
				progress *= 0.6;
				if (progress <= 0.02) {
					entity.remove();
					return;
				}
			default:
		}
		entity.setNum("progress", progress);

		if (progress >= 1.0 && entity.level.state == Playing) {
			entity.level.state = GameOver;
			entity.level.playSound("lose_music");
			entity.level.showBanner("你被梦魇之墙压碎了！", 300);
		}
	}
}

// =============================================================================
// BOSS 1 — SLENDERMAN (Exact 1:1 SlenderMan.cs — Stage dream_11 Phase 1 + Revenge)
// =============================================================================

class SlenderManBehaviour extends EntityBehaviour {
	public static inline final MAX_MOVE_TIMEOUT:Int = 30;
	public static inline final TARGET_HEIGHT:Float = 80.0;

	public static inline final FATE_PANDORAS_BOX:Int = 0;
	public static inline final FATE_BIOHAZARD:Int = 1;
	public static inline final FATE_DECREPIFY:Int = 2;
	public static inline final FATE_INSANITY:Int = 3;
	public static inline final FATE_COME_TRUE:Int = 4;
	public static inline final FATE_THE_LURKER:Int = 5;
	public static inline final FATE_BLACK_SUN:Int = 6;

	public static final FATE_IDS:Array<Int> = [
		FATE_PANDORAS_BOX, FATE_BIOHAZARD, FATE_DECREPIFY, FATE_INSANITY,
		FATE_COME_TRUE, FATE_THE_LURKER, FATE_BLACK_SUN
	];

	public static final FATE_WEIGHTS:Array<Float> = [1.0, 1.0, 0.8, 0.6, 0.8, 0.6, 0.9];

	public static final FATE_NAMES:Array<String> = [
		"潘多拉的魔盒", "尸潮", "衰老", "疯狂", "成真", "深潜者", "黑太阳"
	];

	public static final FATE_DESCRIPTIONS:Array<String> = [
		"开启两道永久的僵尸传送门",
		"召唤两列铁盔僵尸",
		"禁用星之碎片和铁镐一分钟",
		"随机使3个器械叛变",
		"将所有怪物变为恶魂",
		"摧毁水上一半的器械",
		"所有器械失效10秒"
	];

	static final PORTAL_POOL:Array<String> = [
		VanillaIDs.ZOMBIE, VanillaIDs.LEATHER_ZOMBIE, VanillaIDs.IRON_ZOMBIE
	];
	static final PORTAL_WEIGHTS:Array<Float> = [10.0, 5.0, 2.0];

	static final MIND_SWAP_POOL:Array<String> = [
		VanillaIDs.LILY_PAD, VanillaIDs.DRIVENSER, VanillaIDs.GRAVITY_PAD, VanillaIDs.VORTEX_HOPPER,
		VanillaIDs.PISTENSER, VanillaIDs.TOTENSER, VanillaIDs.DREAM_CRYSTAL, VanillaIDs.DREAM_SILK
	];

	public function new() {
		super(NamespaceID.parse(VanillaIDs.SLENDERMAN));
	}

	override public function init(entity:Entity):Void {
		entity.isFlying = true;
		entity.properties.set("mvz2:gravity", 0.0);
		entity.setField("moveTimer", new FrameTimer(250));
		entity.setField("portalTimer", new FrameTimer(300));
		entity.setField("mindSwapTimer", new FrameTimer(200));
		entity.setField("moveRng", new Rng(entity.rng.nextInt(1, 0x7FFFFFFF)));
		entity.setField("portalRng", new Rng(entity.rng.nextInt(1, 0x7FFFFFFF)));
		entity.setField("fateRng", new Rng(entity.rng.nextInt(1, 0x7FFFFFFF)));
		entity.setField("eventRng", new Rng(entity.rng.nextInt(1, 0x7FFFFFFF)));
		entity.setField("moveDisp", new Vec3(0, 0, 0));
		entity.setNum("moveTimeout", 0);
		entity.setNum("selectedFateTimes", 0);
		entity.setNum("readyFateTimes", 0);
		entity.setNum("fatesExecuted", 0);
		entity.setBool("fateDialogPending", false);

		// Default Phase 2 Nightmareaper transition on dream_11 & nightmares_revenge
		var sid = entity.level.stage != null ? entity.level.stage.id.full : "";
		if (sid == VanillaIDs.STAGE_DREAM_11 || sid == VanillaIDs.STAGE_NIGHTMARES_REVENGE) {
			entity.setBool("spawnPhase2OnDeath", true);
		}
	}

	static inline function easeInOut(t:Float):Float {
		var c = t < 0.0 ? 0.0 : (t > 1.0 ? 1.0 : t);
		return c < 0.5 ? 2.0 * c * c : 1.0 - Math.pow(-2.0 * c + 2.0, 2.0) * 0.5;
	}

	static function getMaxFateTimes(level:LevelEngine):Int {
		var cfg = DifficultyRules.getConfig(level.difficulty);
		return Std.int(Math.max(1, 4 + cfg.slendermanMaxFateAdd));
	}

	static function getFateChoiceCount(level:LevelEngine):Int {
		var cfg = DifficultyRules.getConfig(level.difficulty);
		return Std.int(Math.max(2, 3 + cfg.slendermanChoiceAdd));
	}

	override public function postTakeDamage(entity:Entity, input:DamageInput, output:DamageOutput):Void {
		if (entity.isDead) return;
		var maxFateTimes = getMaxFateTimes(entity.level);
		var stageHP = entity.maxHealth / (maxFateTimes + 2.0);
		var newStage = Math.floor(maxFateTimes + 2.0 - entity.health / stageHP);
		var selected = Std.int(entity.getNum("selectedFateTimes", 0));
		if (newStage > selected && newStage >= 0) {
			entity.setNum("selectedFateTimes", newStage);
			var ready = Std.int(entity.getNum("readyFateTimes", 0));
			entity.setNum("readyFateTimes", ready + (newStage - selected));
		}
	}

	override public function postDeath(entity:Entity, info:DeathInfo):Void {
		var level = entity.level;
		level.playSound("slenderman_death");
		level.spawnEffect("slender_static", entity.position.x, entity.position.z, {fullscreen: true, intensity: 1.0, duration: 1.5});
		level.spawnVfx("gore", entity.position.x, entity.position.y + 60.0, entity.position.z, 0x220033, 44.0, "dark_matter");

		// 1. Close all Pandora Portals spawned by this SlenderMan
		for (p in level.entities) {
			if (!p.removed && p.definition.id.full == Ch2Dream.EFFECT_NIGHTMARE_PORTAL_PANDORA && p.spawner == entity) {
				NightmarePortalPandoraBehaviour.close(p);
			}
		}

		// 2. Lift NightmareDecrepify curse
		Ch2Dream.clearDecrepify(level);

		// 3. Cure all Insanity-charmed contraptions back to player faction!
		for (c in level.entities) {
			if (!c.removed && !c.isDead && c.type == EntityTypes.PLANT && c.getBool("insanityCharmed", false)) {
				c.faction = 0;
				c.charmed = false;
				c.faceLeft = false;
				c.setBool("insanityCharmed", false);
				level.playSound("mind_clear");
			}
		}

		entity.setNum("deathTimeout", 180);
		level.bgmOverride = "fade_out";
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead) {
			entity.deathTicks++;
			var dt = Std.int(entity.getNum("deathTimeout", 180)) - 1;
			entity.setNum("deathTimeout", dt);
			if (dt == 60 && entity.getBool("spawnPhase2OnDeath", false)) {
				// Nightmare glass shatter omen before Nightmareaper arrives!
				entity.level.playSound("dialog_judge");
				entity.level.spawnEffect("slender_static", entity.position.x, entity.position.z, {fullscreen: true, intensity: 0.85});
			}
			if (dt <= 0) {
				if (entity.getBool("spawnPhase2OnDeath", false)) {
					// Clear remaining regular enemies & spawn Phase 2 Boss Nightmareaper BEFORE removing SlenderMan
					// so PrologueStageRunner stays seamlessly in Boss Phase 2!
					for (e in entity.level.entities) {
						if (!e.removed && !e.isDead && e.type == EntityTypes.ENEMY && e.faction == 1) {
							e.remove();
						}
					}
					Ch2Dream.spawnNightmareaper(entity.level);
				}
				entity.remove();
			}
			return;
		}

		// Smooth hover at TARGET_HEIGHT=80
		var targetY = entity.groundY + TARGET_HEIGHT;
		entity.position.y += (targetY - entity.position.y) * 0.1;

		// Periodic static aura around SlenderMan
		if (entity.ageTicks % 45 == 0) {
			entity.level.spawnEffect("slender_static", entity.position.x, entity.position.z, {intensity: 0.35, radius: 96.0});
		}

		// Process pending Fate Choice trigger(s)
		var readyTimes = Std.int(entity.getNum("readyFateTimes", 0));
		if (readyTimes > 0 && !entity.getBool("fateDialogPending", false)) {
			entity.setNum("readyFateTimes", readyTimes - 1);
			triggerFateChoice(entity);
		}

		updateMove(entity);
		updatePortals(entity);
		updateMindSwap(entity);
	}

	function updateMove(entity:Entity):Void {
		var moveTimer:FrameTimer = entity.getField("moveTimer");
		if (moveTimer != null && moveTimer.runToExpired()) {
			moveTimer.reset();
			startTeleportMove(entity);
		}

		var mt = Std.int(entity.getNum("moveTimeout", 0));
		if (mt <= 0) return;

		var lastPercent = Math.max(0.0, Math.min(1.0, 1.0 - mt / MAX_MOVE_TIMEOUT));
		var lastMove = easeInOut(lastPercent);
		mt--;
		entity.setNum("moveTimeout", mt);
		var percent = Math.max(0.0, Math.min(1.0, 1.0 - mt / MAX_MOVE_TIMEOUT));
		var curMove = easeInOut(percent);

		var disp:Vec3 = entity.getField("moveDisp");
		if (disp != null) {
			var delta = curMove - lastMove;
			entity.position.x += disp.x * delta;
			entity.position.z += disp.z * delta;
		}

		if (mt <= 0) {
			entity.setField("moveDisp", new Vec3(0, 0, 0));
			entity.level.spawnEffect("slender_static", entity.position.x, entity.position.z, {intensity: 0.65, radius: 80.0});
		}
	}

	public static function startTeleportMove(entity:Entity):Void {
		var level = entity.level;
		var rng:Rng = entity.getField("moveRng");
		if (rng == null) rng = entity.rng;
		var curCol = entity.getColumn();
		var curLane = entity.getLane();
		var endCol = curCol;
		var endLane = curLane;
		var tries = 0;
		while (endCol == curCol && endLane == curLane && tries < 16) {
			endCol = rng.nextInt(0, level.maxColumnCount);
			endLane = rng.nextInt(0, level.maxLaneCount);
			tries++;
		}
		var endX = level.getEntityColumnX(endCol);
		var endZ = level.getEntityLaneZ(endLane);
		entity.setField("moveDisp", new Vec3(endX - entity.position.x, 0.0, endZ - entity.position.z));
		entity.setNum("moveTimeout", MAX_MOVE_TIMEOUT);
		level.spawnEffect("slender_static", entity.position.x, entity.position.z, {intensity: 0.55, radius: 72.0});
	}

	function updatePortals(entity:Entity):Void {
		var pt:FrameTimer = entity.getField("portalTimer");
		if (pt != null && pt.runToExpired()) {
			pt.reset();
			createPortals(entity);
		}
	}

	public static function createPortals(entity:Entity):Void {
		var level = entity.level;
		var rng:Rng = entity.getField("portalRng");
		if (rng == null) rng = entity.rng;

		var pool:Array<{c:Int, l:Int}> = [];
		var startCol = Std.int(Math.max(0, level.maxColumnCount - 2));
		for (c in startCol...level.maxColumnCount) {
			for (l in 0...level.maxLaneCount) {
				pool.push({c: c, l: l});
			}
		}
		var count = Std.int(Math.min(3, pool.length));
		for (_ in 0...count) {
			var enemyId = rng.weightedPick(PORTAL_POOL, PORTAL_WEIGHTS);
			var idx = rng.nextInt(0, pool.length);
			var cell = pool[idx];
			pool.splice(idx, 1);
			var x = level.getEntityColumnX(cell.c);
			var z = level.getEntityLaneZ(cell.l);
			spawnPortal(entity, new Vec3(x, level.getGroundY(x, z), z), enemyId != null ? enemyId : VanillaIDs.ZOMBIE);
		}
		level.playSound("nightmare_portal");
	}

	public static function spawnPortal(boss:Entity, pos:Vec3, enemyId:String):Null<Entity> {
		var p = boss.level.spawn(VanillaIDs.NIGHTMARE_PORTAL, pos, boss);
		if (p != null) {
			p.faction = boss.faction;
			p.setStr("enemyId", enemyId);
		}
		return p;
	}

	function updateMindSwap(entity:Entity):Void {
		var mst:FrameTimer = entity.getField("mindSwapTimer");
		if (mst == null || !mst.runToExpired()) return;
		mst.reset();

		var level = entity.level;
		if (level.conveyor == null || level.seedPacks.length == 0) return;

		var cfg = DifficultyRules.getConfig(level.difficulty);
		var pool = MIND_SWAP_POOL.copy();
		if (cfg.slendermanMindSwap) pool.push(VanillaIDs.ZOMBIE);

		for (i in 0...level.seedPacks.length) {
			var sp = level.seedPacks[i];
			var targetId = pool[entity.rng.nextInt(0, pool.length)];
			var targetDef = level.getEntityDefinition(targetId);
			if (targetDef != null && targetDef.entityType == EntityTypes.PLANT) {
				var swapped = new SeedPack(level, sp.index, targetDef, sp.rechargeDef);
				swapped.poolIndex = sp.poolIndex;
				swapped.position = sp.position;
				swapped.rechargeTicks = 0;
				level.seedPacks[i] = swapped;
			}
		}
		level.spawnEffect("slender_static", entity.position.x, entity.position.z, {intensity: 0.5});
	}

	/** Picks weighted unique fate options and invokes level.requestFateChoice(options, onChosen) with safe headless fallback! */
	public static function triggerFateChoice(boss:Entity):Void {
		var level = boss.level;
		var rng:Rng = boss.getField("fateRng");
		if (rng == null) rng = boss.rng;

		var choiceCount = getFateChoiceCount(level);
		var availIds = FATE_IDS.copy();
		var availWeights = FATE_WEIGHTS.copy();
		var selected:Array<Int> = [];

		while (selected.length < choiceCount && availIds.length > 0) {
			var picked = rng.weightedPick(availIds, availWeights);
			var idx = picked != null ? availIds.indexOf(picked) : 0;
			if (idx < 0) idx = 0;
			selected.push(availIds[idx]);
			availIds.splice(idx, 1);
			availWeights.splice(idx, 1);
		}

		var labels = [for (fid in selected) FATE_NAMES[fid]];
		var hasUI = (level.onRequestFateChoice != null);
		if (hasUI) {
			boss.setBool("fateDialogPending", true);
			level.paused = true;
		}

		level.requestFateChoice(labels, (chosenIdx:Int) -> {
			boss.setBool("fateDialogPending", false);
			if (hasUI) level.paused = false;
			var safeIdx = chosenIdx >= 0 && chosenIdx < selected.length ? chosenIdx : 0;
			var fateId = selected[safeIdx];
			executeFate(boss, fateId);
		});
	}

	/** Executes any of the 7 exact SlenderMan.cs fate effects! */
	public static function executeFate(boss:Entity, fateId:Int):Void {
		var level = boss.level;
		boss.setNum("lastFateId", fateId);
		boss.setNum("fatesExecuted", boss.getNum("fatesExecuted", 0) + 1);

		switch (fateId) {
			case FATE_PANDORAS_BOX:
				fatePandorasBox(boss);
			case FATE_BIOHAZARD:
				fateBiohazard(boss);
			case FATE_DECREPIFY:
				fateDecrepify(boss);
			case FATE_INSANITY:
				fateInsanity(boss);
			case FATE_COME_TRUE:
				fateComeTrue(boss);
			case FATE_THE_LURKER:
				fateTheLurker(boss);
			case FATE_BLACK_SUN:
				fateBlackSun(boss);
			default:
				fateBiohazard(boss);
		}

		var safeId = fateId >= 0 && fateId < FATE_NAMES.length ? fateId : 0;
		level.showBanner('${FATE_NAMES[safeId]}：${FATE_DESCRIPTIONS[safeId]}', 110);
		level.spawnEffect("slender_static", boss.position.x, boss.position.z, {fullscreen: true, intensity: 0.75, duration: 0.8});
	}

	/** Fate 0 — Pandora's Box (潘多拉的魔盒): opens up to 2 permanent iron_helmetted_zombie portals on rightmost col. */
	static function fatePandorasBox(boss:Entity):Void {
		var level = boss.level;
		level.playSound("odd");
		var rng:Rng = boss.getField("eventRng");
		if (rng == null) rng = boss.rng;

		var lanes:Array<Int> = [];
		for (l in 0...level.maxLaneCount) {
			var occupied = false;
			for (e in level.entities) {
				if (!e.removed && e.definition.id.full == Ch2Dream.EFFECT_NIGHTMARE_PORTAL_PANDORA && e.getLane() == l) {
					occupied = true;
					break;
				}
			}
			if (!occupied) lanes.push(l);
		}
		if (lanes.length == 0) return;

		var toSpawn = Std.int(Math.min(2, lanes.length));
		var col = level.maxColumnCount - 1;
		for (_ in 0...toSpawn) {
			var idx = rng.nextInt(0, lanes.length);
			var chosenLane = lanes[idx];
			lanes.splice(idx, 1);
			var pos = level.getEntityGridPosition(col, chosenLane);
			var portal = level.spawn(Ch2Dream.EFFECT_NIGHTMARE_PORTAL_PANDORA, pos, boss);
			if (portal != null) {
				portal.faction = boss.faction;
				portal.setStr("enemyId", VanillaIDs.IRON_ZOMBIE);
			}
		}
	}

	/** Fate 1 — Biohazard (尸潮): spawns iron_helmetted_zombie nightmare_portals on every lane of the last 2 columns! */
	static function fateBiohazard(boss:Entity):Void {
		var level = boss.level;
		level.playSound("biohazard");
		level.playSound("nightmare_portal");
		for (cOff in 0...2) {
			var col = level.maxColumnCount - 1 - cOff;
			if (col < 0) continue;
			var x = level.getEntityColumnX(col);
			for (lane in 0...level.maxLaneCount) {
				var z = level.getEntityLaneZ(lane);
				spawnPortal(boss, new Vec3(x, level.getGroundY(x, z), z), VanillaIDs.IRON_ZOMBIE);
			}
		}
	}

	/** Fate 2 — Decrepify (衰老): disables Pickaxe & Starshard for 1800 ticks (60s); cleared on SlenderMan death! */
	static function fateDecrepify(boss:Entity):Void {
		boss.level.playSound("decrepify");
		Ch2Dream.startDecrepify(boss.level, 1800);
	}

	/** Fate 3 — Insanity (疯狂): permanently charms up to 5 random non-loyal hostile contraptions in col > 0! */
	static function fateInsanity(boss:Entity):Void {
		var level = boss.level;
		level.playSound("confuse");
		var rng:Rng = boss.getField("eventRng");
		if (rng == null) rng = boss.rng;

		var possible:Array<Entity> = [];
		for (e in level.entities) {
			if (!e.canBeTargeted() || e.type != EntityTypes.PLANT || !boss.isHostile(e)) continue;
			if (e.getColumn() <= 0) continue;
			if (e.properties.getBool("mvz2:loyal", false)) continue;
			possible.push(e);
		}

		var count = Std.int(Math.min(5, possible.length));
		for (_ in 0...count) {
			var idx = rng.nextInt(0, possible.length);
			var target = possible[idx];
			possible.splice(idx, 1);
			target.faction = boss.faction;
			target.charmed = true;
			target.faceLeft = !target.faceLeft;
			target.setBool("insanityCharmed", true);
			level.spawnEffect("slender_static", target.position.x, target.position.z, {scale: 0.7});
		}
	}

	/** Fate 4 — Come True (成真): transforms every non-Ghast hostile enemy on the lawn into a Ghast! */
	static function fateComeTrue(boss:Entity):Void {
		var level = boss.level;
		level.playSound("nyaightmare_scream");
		var targets:Array<Entity> = [];
		for (e in level.entities) {
			if (!e.removed && !e.isDead && e.type == EntityTypes.ENEMY && boss.isFriendly(e) && e.definition.id.full != VanillaIDs.GHAST) {
				targets.push(e);
			}
		}
		for (enemy in targets) {
			var g = level.spawn(VanillaIDs.GHAST, enemy.position.clone(), boss);
			if (g != null) g.faction = boss.faction;
			level.spawnEffect("nightmare_portal", enemy.position.x, enemy.position.z, {radius: 36.0});
			enemy.remove();
		}
	}

	/** Fate 5 — The Lurker (深潜者): screen shakes (50, 30t) and destroys ceil(waterPlants * 0.5) contraptions on water! */
	static function fateTheLurker(boss:Entity):Void {
		var level = boss.level;
		level.playSound("splash_big");
		level.playSound("lurker");
		level.screenShake(50, 30);
		var rng:Rng = boss.getField("eventRng");
		if (rng == null) rng = boss.rng;

		var waterPlants:Array<Entity> = [];
		for (e in level.entities) {
			if (e.removed || e.isDead || e.type != EntityTypes.PLANT) continue;
			var grid = level.getGrid(e.getColumn(), e.getLane());
			if (grid != null && grid.isWater) {
				waterPlants.push(e);
			}
		}
		var count = Math.ceil(waterPlants.length * 0.5);
		for (_ in 0...count) {
			if (waterPlants.length == 0) break;
			var idx = rng.nextInt(0, waterPlants.length);
			var target = waterPlants[idx];
			waterPlants.splice(idx, 1);
			level.spawnEffect("water_splash", target.position.x, target.position.z, {radius: 48.0});
			target.die(new DeathInfo(boss, DamageEffects.IGNORE_ARMOR));
		}
	}

	/** Fate 6 — Black Sun (黑太阳): short-circuits ALL deactivatable contraptions for 300 ticks (10s)! */
	static function fateBlackSun(boss:Entity):Void {
		var level = boss.level;
		level.playSound("power_off");
		level.playSound("reverse_vampire");
		level.playSound("confuse");
		for (e in level.entities) {
			if (e.removed || e.isDead || e.type != EntityTypes.PLANT) continue;
			if (!e.properties.getBool("mvz2:canDeactive", true)) continue;
			if (e.shockedTicks < 300) e.shockedTicks = 300;
		}
	}
}

// =============================================================================
// BOSS 2 — NIGHTMAREAPER (Exact 1:1 Nightmareaper.cs + Nightmareaper_States.cs)
// =============================================================================

class NightmareaperBehaviour extends EntityBehaviour {
	public static inline final FLY_HEIGHT:Float = 20.0;
	public static inline final CENTER_X:Float = 620.0;
	public static inline final CENTER_Z:Float = 300.0;
	public static inline final APPEAR_Y:Float = 300.0;
	public static inline final SPIN_DAMAGE_INTERVAL:Int = 3;
	public static inline final SPIN_RADIUS:Float = 120.0;
	public static inline final MAX_REVIVE_COUNT:Int = 10;

	public static inline final STATE_IDLE:Int = 0;
	public static inline final STATE_APPEAR:Int = 20;
	public static inline final STATE_JAB:Int = 21;
	public static inline final STATE_SPIN:Int = 22;
	public static inline final STATE_DARKNESS:Int = 23;
	public static inline final STATE_REVIVE:Int = 24;
	public static inline final STATE_ENRAGE:Int = 25;
	public static inline final STATE_DEATH:Int = 26;

	static final STATE_POOL:Array<Int> = [STATE_JAB, STATE_DARKNESS, STATE_SPIN, STATE_REVIVE];

	public function new() {
		super(NamespaceID.parse(VanillaIDs.NIGHTMAREAPER));
	}

	override public function init(entity:Entity):Void {
		entity.isFlying = true;
		entity.properties.set("mvz2:gravity", 0.0);
		entity.setField("stateTimer", new FrameTimer(150));
		entity.setField("subTimer", new FrameTimer(30));
		entity.setField("moveDir", new Vec3(0, 0, -1));
		entity.setField("corpses", new Array<Vec3>());
		entity.setField("jabTarget", null);
		entity.setNum("prevState", STATE_REVIVE);
		entity.setNum("moveAngle", -90.0);

		enterState(entity, STATE_IDLE);
		ensureTimerAndWalls(entity);
	}

	public static function enterAppear(entity:Entity):Void {
		enterState(entity, STATE_APPEAR);
	}

	public static function enrage(entity:Entity):Void {
		if (entity == null || entity.removed || entity.isDead) return;
		entity.isInvincible = true;
		enterState(entity, STATE_ENRAGE);
	}

	public static function recordCorpsePosition(boss:Entity, pos:Vec3):Void {
		var corpses:Array<Vec3> = boss.getField("corpses");
		if (corpses == null) {
			corpses = [];
			boss.setField("corpses", corpses);
		}
		corpses.push(pos.clone());
		while (corpses.length > MAX_REVIVE_COUNT) {
			corpses.shift();
		}
	}

	static function ensureTimerAndWalls(boss:Entity):Void {
		var level = boss.level;
		var hasTimer = false;
		var hasWalls = false;
		for (e in level.entities) {
			if (e.removed) continue;
			if (e.definition.id.full == Ch2Dream.EFFECT_NIGHTMAREAPER_TIMER) hasTimer = true;
			if (e.definition.id.full == VanillaIDs.CRUSHING_WALLS) hasWalls = true;
		}
		if (!hasTimer) {
			level.spawn(Ch2Dream.EFFECT_NIGHTMAREAPER_TIMER, new Vec3(620, 0, 500), boss);
		}
		if (!hasWalls) {
			level.spawn(VanillaIDs.CRUSHING_WALLS, new Vec3(CENTER_X, 0, CENTER_Z), boss);
		}
	}

	static function cleanupTimerAndWalls(boss:Entity):Void {
		var level = boss.level;
		for (e in level.entities) {
			if (e != boss && !e.removed && !e.isDead && e.definition.id.full == VanillaIDs.NIGHTMAREAPER) {
				return; // Another Nightmareaper is still alive!
			}
		}
		for (e in level.entities) {
			if (e.removed) continue;
			var id = e.definition.id.full;
			if (id == Ch2Dream.EFFECT_NIGHTMAREAPER_TIMER || id == VanillaIDs.CRUSHING_WALLS) {
				e.remove();
			}
		}
	}

	public static function enterState(entity:Entity, newState:Int):Void {
		entity.state = newState;
		entity.bossSubState = 0;
		entity.bossStateTicks = 0;
		var stateTimer:FrameTimer = entity.getField("stateTimer");
		var subTimer:FrameTimer = entity.getField("subTimer");

		switch (newState) {
			case STATE_APPEAR:
				entity.position.set(CENTER_X, APPEAR_Y, 0.0);
				if (stateTimer != null) stateTimer.resetTime(72);

			case STATE_IDLE:
				if (stateTimer != null) stateTimer.resetTime(150);

			case STATE_JAB:
				if (subTimer != null) subTimer.resetTime(21);

			case STATE_SPIN:
				if (subTimer != null) subTimer.resetTime(30);
				entity.level.playSound("wheel_of_death_start");

			case STATE_DARKNESS:
				entity.level.playSound("reverse_vampire");
				entity.level.playSound("confuse");
				Ch2Dream.startNightmareDarkness(entity.level, 480);
				// Summon Nightmare Ghost Orbs / Portals into the dark lawn!
				spawnDarknessPortalsAndOrbs(entity);
				if (stateTimer != null) stateTimer.resetTime(30);

			case STATE_REVIVE:
				performResurrect(entity);
				if (stateTimer != null) stateTimer.resetTime(30);

			case STATE_ENRAGE:
				entity.isInvincible = true;
				if (subTimer != null) subTimer.resetTime(30);
				entity.level.playSound("nightmareaper_rage");
				Ch2Dream.cancelNightmareDarkness(entity.level);
				for (e in entity.level.entities) {
					if (!e.removed && e.definition.id.full == VanillaIDs.CRUSHING_WALLS) {
						CrushingWallsBehaviour.enrage(e);
					}
				}

			case STATE_DEATH:
				if (subTimer != null) subTimer.resetTime(159);
				entity.velocity.set(0, 0, 0);

			default:
		}
	}

	override public function postDeath(entity:Entity, info:DeathInfo):Void {
		var level = entity.level;
		level.playSound("nightmareaper_death");
		level.spawnVfx("gore", entity.position.x, entity.position.y + 32.0, entity.position.z, 0x110022, 48.0, "dark_matter");
		Ch2Dream.cancelNightmareDarkness(level);
		cleanupTimerAndWalls(entity);
		enterState(entity, STATE_DEATH);
		level.bgmOverride = "fade_out";
	}

	override public function update(entity:Entity):Void {
		entity.bossStateTicks++;

		if (entity.isDead) {
			entity.deathTicks++;
			updateDeath(entity);
			return;
		}

		// Record newly killed hostile enemy corpses for Resurrect state (up to MAX_REVIVE_COUNT=10)
		for (e in entity.level.entities) {
			if (!e.removed && e.isDead && e.type == EntityTypes.ENEMY && e.faction == 1 && !e.getBool("nmCorpseRecorded", false)) {
				e.setBool("nmCorpseRecorded", true);
				recordCorpsePosition(entity, e.position);
			}
		}

		// Maintain flying hover elevation when not in Appear/Death
		if (entity.state != STATE_APPEAR) {
			var desiredY = entity.groundY + FLY_HEIGHT;
			entity.position.y += (desiredY - entity.position.y) * 0.2;
		}

		switch (entity.state) {
			case STATE_APPEAR:
				updateAppear(entity);
			case STATE_IDLE:
				updateIdle(entity);
			case STATE_JAB:
				updateJab(entity);
			case STATE_SPIN:
				updateSpin(entity);
			case STATE_DARKNESS:
				updateDarkness(entity);
			case STATE_REVIVE:
				updateRevive(entity);
			case STATE_ENRAGE:
				updateEnrage(entity);
			default:
				enterState(entity, STATE_IDLE);
		}
	}

	function updateAppear(entity:Entity):Void {
		var st:FrameTimer = entity.getField("stateTimer");
		if (st != null) {
			st.run();
			var progress = st.getProgress();
			entity.position.x = CENTER_X;
			entity.position.y = APPEAR_Y + (FLY_HEIGHT - APPEAR_Y) * progress;
			entity.position.z = CENTER_Z * progress;
			if (st.expired) {
				entity.position.set(CENTER_X, FLY_HEIGHT, CENTER_Z);
				enterState(entity, STATE_IDLE);
			}
		} else {
			enterState(entity, STATE_IDLE);
		}
	}

	function updateIdle(entity:Entity):Void {
		var st:FrameTimer = entity.getField("stateTimer");
		if (st != null && st.runToExpired()) {
			chooseNextState(entity);
			return;
		}

		// Erratic hover within right half of lawn (x: 660..1010)
		var dir:Vec3 = entity.getField("moveDir");
		if (dir == null) dir = new Vec3(0, 0, -1);
		var spd = Math.sqrt(entity.velocity.x * entity.velocity.x + entity.velocity.z * entity.velocity.z);
		if (spd < 4.0) spd = Math.min(4.0, spd + 0.05);

		var leftX = CENTER_X + 40.0;
		var rightX = entity.level.getGridRightX() + 40.0;
		var topZ = entity.level.getGridTopZ();
		var botZ = entity.level.gridBottomZ;
		if (entity.position.x <= leftX || entity.position.x >= rightX || entity.position.z <= botZ || entity.position.z >= topZ) {
			var cx = (leftX + rightX) * 0.5;
			var cz = (topZ + botZ) * 0.5;
			var dx = cx - entity.position.x;
			var dz = cz - entity.position.z;
			var len = Math.sqrt(dx * dx + dz * dz);
			if (len > 0.001) dir.set(dx / len, 0, dz / len);
		} else {
			var ang = entity.rng.nextRange(-10.0, 10.0) * Math.PI / 180.0;
			var ca = Math.cos(ang);
			var sa = Math.sin(ang);
			var nx = dir.x * ca - dir.z * sa;
			var nz = dir.x * sa + dir.z * ca;
			var len = Math.sqrt(nx * nx + nz * nz);
			if (len > 0.001) dir.set(nx / len, 0, nz / len);
		}
		entity.setField("moveDir", dir);
		entity.velocity.x = dir.x * spd;
		entity.velocity.z = dir.z * spd;
	}

	function chooseNextState(entity:Entity):Void {
		var last = Std.int(entity.getNum("prevState", STATE_REVIVE));
		var idx = STATE_POOL.indexOf(last);
		for (_ in 0...(STATE_POOL.length * 2)) {
			idx = (idx + 1) % STATE_POOL.length;
			var cand = STATE_POOL[idx];
			switch (cand) {
				case STATE_JAB:
					var jt = findJabTarget(entity);
					if (jt != null) {
						entity.setField("jabTarget", jt);
						entity.setNum("prevState", cand);
						enterState(entity, cand);
						return;
					}
				case STATE_DARKNESS, STATE_SPIN:
					entity.setNum("prevState", cand);
					enterState(entity, cand);
					return;
				case STATE_REVIVE:
					var corpses:Array<Vec3> = entity.getField("corpses");
					if (corpses != null && corpses.length > 0) {
						entity.setNum("prevState", cand);
						enterState(entity, cand);
						return;
					}
				default:
			}
		}
		enterState(entity, STATE_SPIN);
	}

	static function findJabTarget(boss:Entity):Null<Entity> {
		var cands:Array<Entity> = [];
		for (e in boss.level.entities) {
			if (!e.canBeTargeted() || !boss.isHostile(e)) continue;
			if (e.type != EntityTypes.PLANT && e.type != EntityTypes.OBSTACLE) continue;
			cands.push(e);
		}
		if (cands.length == 0) return null;
		return cands[boss.rng.nextInt(0, cands.length)];
	}

	function updateJab(entity:Entity):Void {
		var subTimer:FrameTimer = entity.getField("subTimer");
		if (subTimer == null || !subTimer.runToExpired()) return;

		switch (entity.bossSubState) {
			case 0, 2, 4: // READY_1 / READY_2 / READY_3 -> Teleport Scythe Slash!
				var tgt:Null<Entity> = entity.getField("jabTarget");
				if (tgt == null || tgt.removed || tgt.isDead) tgt = findJabTarget(entity);
				if (tgt != null) {
					executeJabSlash(entity, tgt);
				}
				entity.bossSubState++;
				subTimer.resetTime(9);

			case 1, 3: // JAB_1 / JAB_2 -> chain to next target or return to Idle
				var nextTgt = findJabTarget(entity);
				entity.setField("jabTarget", nextTgt);
				if (nextTgt != null) {
					entity.bossSubState++;
					subTimer.resetTime(21);
				} else {
					enterState(entity, STATE_IDLE);
				}

			default: // JAB_3 finished
				enterState(entity, STATE_IDLE);
		}
	}

	function executeJabSlash(boss:Entity, target:Entity):Void {
		var beforePos = boss.position.clone();
		boss.position.set(target.position.x, target.position.y + 40.0, target.position.z);
		boss.velocity.set(0, 0, 0);

		// Shadow dash trail + Scythe Slash VFX!
		boss.level.spawnEffect("scythe_slash", target.position.x, target.position.z, {
			tx: beforePos.x, ty: beforePos.z, radius: 56.0, color: 0xEE3377
		});

		var jabbed = false;
		for (e in boss.level.entities) {
			if (!e.canBeTargeted() || !boss.isHostile(e)) continue;
			if (e.type != EntityTypes.PLANT && e.type != EntityTypes.OBSTACLE) continue;
			if (Math.abs(e.position.x - target.position.x) <= 40.0 && Math.abs(e.position.z - target.position.z) <= 40.0) {
				var crushDmg = e.getModFloat("mvz2:takenCrushDamage", 10000000.0);
				var res = boss.level.damageEntity(e, crushDmg, DamageEffects.CRUSH, boss);
				if (res.fatal) jabbed = true;
			}
		}
		if (jabbed) {
			boss.level.playSound("smash");
			boss.level.screenShake(5, 9);
		}
	}

	function updateSpin(entity:Entity):Void {
		var subTimer:FrameTimer = entity.getField("subTimer");
		if (subTimer == null) return;
		subTimer.run();

		switch (entity.bossSubState) {
			case 0: // START (30t windup)
				entity.velocity.x *= 0.8;
				entity.velocity.z *= 0.8;
				if (subTimer.expired) {
					entity.bossSubState = 1;
					subTimer.resetTime(210);
					entity.level.playSound("wheel_of_death_loop");
				}

			case 1: // LOOP (210t Wheel of Death orbit & slice!)
				// Orbit around CENTER_POSITION at radius 240, 10 deg/tick (exact SetSpinVelocity!)
				var dx = entity.position.x - CENTER_X;
				var dz = entity.position.z - CENTER_Z;
				var curR = Math.sqrt(dx * dx + dz * dz);
				var angle = Math.atan2(dz, dx) - (10.0 * Math.PI / 180.0);
				var nextR = curR * 0.5 + 240.0 * 0.5;
				var nx = CENTER_X + Math.cos(angle) * nextR;
				var nz = CENTER_Z + Math.sin(angle) * nextR;
				entity.velocity.x = entity.velocity.x * 0.5 + (nx - entity.position.x) * 0.5;
				entity.velocity.z = entity.velocity.z * 0.5 + (nz - entity.position.z) * 0.5;

				if (entity.ageTicks % SPIN_DAMAGE_INTERVAL == 0) {
					var cfg = DifficultyRules.getConfig(entity.level.difficulty);
					var spinDmg = Math.max(5.0, 15.0 + cfg.nightmareaperSpinDmgAdd);
					var hitAny = false;
					for (target in entity.level.entities) {
						if (!target.canBeTargeted() || !entity.isHostile(target)) continue;
						if (target.type != EntityTypes.PLANT && target.type != EntityTypes.OBSTACLE) continue;
						if (entity.position.distXZ(target.position) < SPIN_RADIUS) {
							var out = entity.level.damageEntity(target, spinDmg, 0, entity);
							hitAny = true;
							if (out.hitShell == "mvz2:metal" || out.hitShell == "mvz2:stone") {
								entity.level.playSound("anvil");
							}
						}
					}
					if (hitAny || entity.ageTicks % 12 == 0) {
						entity.level.spawnEffect("scythe_slash", entity.position.x, entity.position.z, {radius: SPIN_RADIUS, angle: angle});
					}
				}

				if (subTimer.expired) {
					entity.bossSubState = 2;
					subTimer.resetTime(30);
				}

			default: // END (30t decel)
				entity.velocity.x *= 0.8;
				entity.velocity.z *= 0.8;
				if (subTimer.expired) {
					entity.velocity.set(0, 0, 0);
					enterState(entity, STATE_IDLE);
				}
		}
	}

	function updateDarkness(entity:Entity):Void {
		entity.velocity.x *= 0.85;
		entity.velocity.z *= 0.85;
		var st:FrameTimer = entity.getField("stateTimer");
		if (st != null && st.runToExpired()) {
			enterState(entity, STATE_IDLE);
		}
	}

	static function spawnDarknessPortalsAndOrbs(boss:Entity):Void {
		var level = boss.level;
		// Open 2 Nightmare Portals summoning Ghosts + launch a Nightmare Orb volley toward lawn!
		for (i in 0...2) {
			var col = level.maxColumnCount - 1 - i;
			if (col < 0) col = 0;
			var lane = boss.rng.nextInt(0, level.maxLaneCount);
			var pos = new Vec3(level.getEntityColumnX(col), 0.0, level.getEntityLaneZ(lane));
			var portal = level.spawn(VanillaIDs.NIGHTMARE_PORTAL, pos, boss);
			if (portal != null) {
				portal.faction = boss.faction;
				portal.setStr("enemyId", VanillaIDs.GHAST);
			}
		}
		// Fire 2 Nightmare Ghost Orbs (fire_charge projectiles) toward player contraptions
		var orbTarget = findJabTarget(boss);
		if (orbTarget != null) {
			var diff = orbTarget.position.sub(boss.position);
			var len = Math.sqrt(diff.x * diff.x + diff.y * diff.y + diff.z * diff.z);
			var orb = level.spawn(VanillaIDs.FIRE_CHARGE, boss.position.add(new Vec3(-16, 20, 0)), boss);
			if (orb != null) {
				orb.faction = boss.faction;
				orb.faceLeft = true;
				var spd = 9.0;
				orb.velocity.set(len > 0.001 ? diff.x / len * spd : -spd, len > 0.001 ? diff.y / len * spd : -0.5, len > 0.001 ? diff.z / len * spd : 0.0);
				orb.properties.set("mvz2:damage", 100.0);
			}
		}
	}

	function updateRevive(entity:Entity):Void {
		entity.velocity.x *= 0.85;
		entity.velocity.z *= 0.85;
		var st:FrameTimer = entity.getField("stateTimer");
		if (st != null && st.runToExpired()) {
			enterState(entity, STATE_IDLE);
		}
	}

	static function performResurrect(boss:Entity):Void {
		var level = boss.level;
		var corpses:Array<Vec3> = boss.getField("corpses");
		if (corpses != null && corpses.length > 0) {
			for (pos in corpses) {
				var p = new Vec3(pos.x, level.getGroundY(pos.x, pos.z), pos.z);
				var skel = level.spawn(VanillaIDs.SKELETON, p, boss);
				if (skel != null) skel.faction = boss.faction;
				level.spawnEffect("nightmare_portal", p.x, p.z, {radius: 32.0});
				level.playSound("bone_wall_build");
			}
			corpses.resize(0);
		} else {
			// Fallback if triggered manually without corpses: open 2 Nightmare Portals!
			var col = level.maxColumnCount - 1;
			for (i in 0...2) {
				var lane = (i * 2) % level.maxLaneCount;
				var p = level.getEntityGridPosition(col, lane);
				var portal = level.spawn(VanillaIDs.NIGHTMARE_PORTAL, p, boss);
				if (portal != null) {
					portal.faction = boss.faction;
					portal.setStr("enemyId", VanillaIDs.SKELETON);
				}
			}
		}
		level.playSound("revive_cast");
		level.playSound("revived");
	}

	function updateEnrage(entity:Entity):Void {
		// Pull smoothly to lawn center
		entity.position.x = (entity.position.x - CENTER_X) * 0.9 + CENTER_X;
		entity.position.z = (entity.position.z - CENTER_Z) * 0.9 + CENTER_Z;
		entity.velocity.set(0, 0, 0);

		var subTimer:FrameTimer = entity.getField("subTimer");
		if (subTimer == null || !subTimer.runToExpired()) return;

		switch (entity.bossSubState) {
			case 0: // START -> EXTEND
				entity.bossSubState = 1;
				subTimer.resetTime(15);
			case 1: // EXTEND -> INSERT (slam)
				entity.level.screenShake(20, 15);
				entity.level.playSound("smash");
				entity.bossSubState = 2;
				subTimer.resetTime(15);
			case 2: // INSERT -> PULL (slam crushing walls shut!)
				for (e in entity.level.entities) {
					if (!e.removed && e.definition.id.full == VanillaIDs.CRUSHING_WALLS) {
						CrushingWallsBehaviour.close(e);
					}
				}
				entity.bossSubState = 3;
				subTimer.resetTime(15);
			default:
		}
	}

	function updateDeath(entity:Entity):Void {
		var subTimer:FrameTimer = entity.getField("subTimer");
		if (entity.bossSubState != 2) {
			entity.velocity.set(0, 0, 0);
			var dx = CENTER_X - entity.position.x;
			var dy = 100.0 - entity.position.y;
			var dz = CENTER_Z - entity.position.z;
			var dist = Math.sqrt(dx * dx + dy * dy + dz * dz);
			if (dist > 20.0) {
				entity.position.x += (dx / dist) * 3.0;
				entity.position.y += (dy / dist) * 3.0;
				entity.position.z += (dz / dist) * 3.0;
			}
		} else {
			// SUBSTATE_DROP: fall with gravity
			entity.velocity.y -= 1.0;
			entity.position.y = Math.max(entity.groundY, entity.position.y + entity.velocity.y);
		}

		if (subTimer == null || !subTimer.runToExpired()) return;
		switch (entity.bossSubState) {
			case 0: // START (159t) -> FAINT (21t)
				entity.bossSubState = 1;
				subTimer.resetTime(21);
			case 1: // FAINT (21t) -> DROP (60t)
				entity.bossSubState = 2;
				entity.isFlying = false;
				entity.properties.set("mvz2:gravity", 1.0);
				subTimer.resetTime(60);
			default: // DROP complete -> remove & stage victory!
				entity.level.darknessLevel = 0.0;
				entity.remove();
		}
	}
}
