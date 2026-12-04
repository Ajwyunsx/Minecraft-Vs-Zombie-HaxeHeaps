package mvz2.vanilla.chapters;

import mvz2.vanilla.Behaviours;
import mvz2.vanilla.VanillaContent;
import mvz2.vanilla.VanillaIDs;
import mvz2.vanilla.chapters.ArtifactsAndCurses.DifficultyRules;
import mvz2.vanilla.stages.AreaMechanics;
import mvz2.vanilla.stages.StageRegistry;
import pvzengine.base.NamespaceID;
import pvzengine.level.Damage;
import pvzengine.level.Entity;
import pvzengine.level.EntityBehaviour;
import pvzengine.level.EntityDefinition;
import pvzengine.level.EntityTypes;
import pvzengine.level.LawnGrid;
import pvzengine.level.LevelEngine;
import pvzengine.tools.FrameTimer;
import pvzengine.tools.Vec3;

typedef ThrownContraptionTrack = {
	entity:Entity,
	ejectorFaction:Int,
	damageMultiplier:Float,
	origFriction:Float,
	origGravity:Float,
	airTicks:Int,
	hitIds:Array<Int>
};

typedef AbsorbedContraptionTrack = {
	entity:Entity,
	kraken:Entity,
	speed:Float
};

typedef TimeBombWaveTrack = {
	col:Int,
	lane:Int,
	dir:Int,
	damage:Float,
	range:Float,
	faction:Int,
	source:Null<Entity>,
	delay:Int
};

typedef BurningTileTrack = {
	col:Int,
	lane:Int,
	faction:Int,
	damagePerTick:Float,
	remainingTicks:Int,
	source:Null<Entity>
};

typedef MountainRuntimeState = {
	lastTick:Int,
	waterFlowVelocityX:Float,
	targetWaterFlowX:Float,
	wave11Shook:Bool,
	stoneDropTimer:Int,
	nitoriSupportActive:Bool,
	nitoriTimer:Int,
	thrown:Array<ThrownContraptionTrack>,
	absorbed:Array<AbsorbedContraptionTrack>,
	bombWaves:Array<TimeBombWaveTrack>,
	burningTiles:Array<BurningTileTrack>
};

/**
 * Complete 1:1 Haxe port of MVZ2 release-0.7 Chapter 7: Youkai Mountain (妖怪之山).
 *
 * Includes:
 *   - All 9 Chapter 7 Contraptions + Nesting TNT stages + Special/Minigame/Boss blocks (15 total):
 *       Maplewheel, Ejector, Teleporter, Onbashira, Cattail MK II, Freezenser, Autotrap,
 *       Nesting TNT (Large/Medium/Small), Loan Sign, Time Bomb, Giant Stone, Giant Ice, Giant Magma Block
 *   - All 10 Chapter 7 Enemies:
 *       Drowned, Leather-Capped Drowned, Iron-Helmetted Drowned, Hookshot Drowned,
 *       Bubble Gun Gurgle, Bubble, Axolotl Suit, Axolotl Suit Pilot, Creaking, Zombinator
 *   - Pool Cleaner Cart (aquatic + land lane-clearing cart)
 *   - All Ch7 Projectiles & Boss Effects:
 *       Air Slash, Frozen Orb, Ice Bolt, Chilled Arrow support, Meowmere Projectile, Hookshot,
 *       Homing Spike, Kraken Reflection/Light Bullets, Kraken Death Ray, Kraken Land Tentacle,
 *       Kraken Drainage Splash, Waterfall
 *   - Final Boss: Kraken + KrakenTentacle (3-Phase state machine, Weakspot/Ejector & Absorb/Dynamite
 *       counterplay, Ink Blackout, Whirlpool/Drainage river flow surge, BossResistance, HP theme "kraken",
 *       full death sequence unlocking `game_completed`)
 */
class Ch7Mountain {
	public static inline final CHAPTER_ID:String = "mountain";
	public static inline final EFFECT_DRAINAGE_SPLASH:String = "mvz2:kraken_drainage_splash";

	static final levelStates:Map<Int, MountainRuntimeState> = new Map();
	static var nextLevelStateKey:Int = 1;
	static final levelKeyMap:Array<{level:LevelEngine, key:Int}> = [];

	/** Registers Chapter 7 hooks into VanillaContent (idempotent). */
	public static function register():Void {
		VanillaContent.registerChapterHooks({
			chapterId: CHAPTER_ID,
			register: registerEntities,
			onStageStart: onStageStart,
			onStageUpdate: onStageUpdate,
			onBossSpawn: onBossSpawn
		});
	}

	/** Optional explicit StageRegistry boss hook registration for mountain_11, krakens_revenge, and kraken. */
	public static function registerStageHooks(registry:StageRegistry):Void {
		if (registry == null) return;
		var hook = function(level:LevelEngine, spec:StageSpec):Null<Entity> {
			return spawnKrakenBoss(level, spec != null ? spec.id : VanillaIDs.STAGE_MOUNTAIN_11);
		};
		registry.registerBossSpawnHook(VanillaIDs.STAGE_MOUNTAIN_11, hook);
		registry.registerBossSpawnHook(VanillaIDs.STAGE_KRAKENS_REVENGE, hook);
		registry.registerBossSpawnHook(VanillaIDs.KRAKEN, hook);
	}

	public static function getRuntimeState(level:LevelEngine):MountainRuntimeState {
		var key = -1;
		var i = levelKeyMap.length - 1;
		while (i >= 0) {
			if (levelKeyMap[i].level == level) {
				key = levelKeyMap[i].key;
				break;
			}
			i--;
		}
		if (key < 0) {
			key = nextLevelStateKey++;
			if (levelKeyMap.length > 32) {
				var old = levelKeyMap.shift();
				if (old != null) levelStates.remove(old.key);
			}
			levelKeyMap.push({level: level, key: key});
		}
		var st = levelStates.get(key);
		if (st == null) {
			st = createRuntimeState();
			levelStates.set(key, st);
		}
		return st;
	}

	static function createRuntimeState():MountainRuntimeState {
		return {
			lastTick: -1,
			waterFlowVelocityX: AreaMechanics.MOUNTAIN_WATER_FLOW_X,
			targetWaterFlowX: AreaMechanics.MOUNTAIN_WATER_FLOW_X,
			wave11Shook: false,
			stoneDropTimer: 540,
			nitoriSupportActive: false,
			nitoriTimer: 150,
			thrown: [],
			absorbed: [],
			bombWaves: [],
			burningTiles: []
		};
	}

	public static function resetRuntimeState(level:LevelEngine):MountainRuntimeState {
		var st = getRuntimeState(level);
		st.lastTick = -1;
		st.waterFlowVelocityX = AreaMechanics.MOUNTAIN_WATER_FLOW_X;
		st.targetWaterFlowX = AreaMechanics.MOUNTAIN_WATER_FLOW_X;
		st.wave11Shook = false;
		st.stoneDropTimer = 540;
		st.nitoriSupportActive = false;
		st.nitoriTimer = 150;
		st.thrown.resize(0);
		st.absorbed.resize(0);
		st.bombWaves.resize(0);
		st.burningTiles.resize(0);
		return st;
	}

	/** Current effective Mountain river water flow velocity X (shifts during Kraken Whirlpool / Drainage). */
	public static function getWaterFlowVelocityX(level:LevelEngine):Float {
		return getRuntimeState(level).waterFlowVelocityX;
	}

	public static function setTargetWaterFlowX(level:LevelEngine, targetX:Float):Void {
		getRuntimeState(level).targetWaterFlowX = targetX;
	}

	// =========================================================================
	// ENTITY REGISTRATION (ALL CH7 CONTRAPTIONS, ENEMIES, CART, PROJECTILES, BOSS)
	// =========================================================================

	public static function registerEntities(engine:LevelEngine):Void {
		// Ensure shared core behaviours exist on standalone LevelEngine instances
		if (!engine.behaviourDefs.exists("mvz2:enemy_common")) {
			engine.registerBehaviour(new EnemyCoreBehaviour());
		}
		if (!engine.behaviourDefs.exists("mvz2:projectile_common")) {
			engine.registerBehaviour(new ProjectileCommonBehaviour());
		}
		if (!engine.behaviourDefs.exists("mvz2:cart_common")) {
			engine.registerBehaviour(new CartCommonBehaviour());
		}
		if (!engine.behaviourDefs.exists("mvz2:pickup_common")) {
			engine.registerBehaviour(new PickupMotionBehaviour("mvz2:pickup_common"));
		}

		// Ensure key pickup definitions exist for standalone tests (starshard / blueprint_pickup / lily_pad)
		ensurePickupDef(engine, VanillaIDs.STARSHARD);
		ensurePickupDef(engine, VanillaIDs.BLUEPRINT_PICKUP);

		// ---- 1. ALL Ch7 Mountain Contraptions (15) ----

		var mw = VanillaContent.registerContraption(engine, VanillaIDs.MAPLEWHEEL, new MaplewheelBehaviour(), {
			cost: 125,
			maxHealth: 300.0,
			damage: 20.0,
			rechargeId: VanillaIDs.RECHARGE_SHORT,
			placement: "mvz2:normal"
		});
		setDefaultProp(mw, "mvz2:shell", NamespaceID.parse("mvz2:wood"));
		setDefaultProp(mw, "mvz2:projectileId", NamespaceID.parse(VanillaIDs.AIR_SLASH));
		setDefaultProp(mw, "mvz2:shotVelocity", new Vec3(15, 0, 0));
		setDefaultProp(mw, "mvz2:shotOffset", new Vec3(0, 30, 0));

		var ej = VanillaContent.registerContraption(engine, VanillaIDs.EJECTOR, new EjectorBehaviour(), {
			cost: 25,
			maxHealth: 300.0,
			damage: 100.0,
			rechargeId: VanillaIDs.RECHARGE_LONG,
			gridLayers: [LawnGrid.LAYER_PROTECTOR],
			isTriggerable: true,
			onTrigger: EjectorBehaviour.triggerEjector
		});
		setDefaultProp(ej, "mvz2:shell", NamespaceID.parse("mvz2:metal"));
		setDefaultProp(ej, "mvz2:loyal", true);
		setDefaultProp(ej, "mvz2:canDeactive", false);

		var tp = VanillaContent.registerContraption(engine, VanillaIDs.TELEPORTER, new TeleporterBehaviour(), {
			cost: 125,
			maxHealth: 300.0,
			rechargeId: VanillaIDs.RECHARGE_VERY_LONG,
			isTriggerable: true,
			onTrigger: TeleporterBehaviour.triggerTeleporter
		});
		setDefaultProp(tp, "mvz2:shell", NamespaceID.parse("mvz2:metal"));
		setDefaultProp(tp, "mvz2:loyal", true);
		setDefaultProp(tp, "mvz2:canDeactive", false);

		var onb = VanillaContent.registerContraption(engine, VanillaIDs.ONBASHIRA, new OnbashiraBehaviour(), {
			cost: 100,
			maxHealth: 2000.0,
			damage: 100.0,
			rechargeId: VanillaIDs.RECHARGE_LONG,
			placement: "mvz2:amphibious",
			gridLayers: [LawnGrid.LAYER_MAIN, LawnGrid.LAYER_CARRIER]
		});
		setDefaultProp(onb, "mvz2:shell", NamespaceID.parse("mvz2:wood"));
		setDefaultProp(onb, "mvz2:anchored_contraption", true);
		setDefaultProp(onb, "mvz2:defensive", true);
		setDefaultProp(onb, "mvz2:blocksJump", true);
		setDefaultProp(onb, "mvz2:canDeactive", false);
		setDefaultProp(onb, "mvz2:force_against_kraken", 1);
		setDefaultProp(onb, "mvz2:ejector_damage_override", 1800.0);
		setDefaultProp(onb, "mvz2:waterInteraction", 3);

		var cat = VanillaContent.registerContraption(engine, VanillaIDs.CAT_TL_MK_II, new Ch7CattailMKIIBehaviour(), {
			cost: 225,
			maxHealth: 300.0,
			damage: 20.0,
			rechargeId: VanillaIDs.RECHARGE_VERY_LONG,
			placement: "mvz2:cattail",
			upgradeFrom: VanillaIDs.LILY_PAD,
			gridLayers: [LawnGrid.LAYER_MAIN, LawnGrid.LAYER_CARRIER]
		});
		setDefaultProp(cat, "mvz2:shell", NamespaceID.parse("mvz2:metal"));
		setDefaultProp(cat, "mvz2:projectileId", NamespaceID.parse(VanillaIDs.SPIKE));
		setDefaultProp(cat, "mvz2:shotVelocity", new Vec3(20, 0, 0));
		setDefaultProp(cat, "mvz2:shotOffset", new Vec3(-20, 30, 0));
		setDefaultProp(cat, "mvz2:waterInteraction", 0);

		var frz = VanillaContent.registerContraption(engine, VanillaIDs.FREEZENSER, new FreezenserBehaviour(), {
			cost: 175,
			maxHealth: 300.0,
			damage: 20.0,
			rechargeId: VanillaIDs.RECHARGE_SHORT,
			placement: "mvz2:normal"
		});
		setDefaultProp(frz, "mvz2:shell", NamespaceID.parse("mvz2:ice"));
		setDefaultProp(frz, "mvz2:is_frost", true);
		setDefaultProp(frz, "mvz2:projectileId", NamespaceID.parse(VanillaIDs.ARROW));
		setDefaultProp(frz, "mvz2:shotVelocity", new Vec3(10, 0, 0));
		setDefaultProp(frz, "mvz2:shotOffset", new Vec3(25, 30, 0));

		var trap = VanillaContent.registerContraption(engine, VanillaIDs.AUTOTRAP, new AutotrapBehaviour(), {
			cost: 75,
			maxHealth: 300.0,
			damage: 100.0,
			rechargeId: VanillaIDs.RECHARGE_LONG,
			placement: "mvz2:amphibious"
		});
		setDefaultProp(trap, "mvz2:shell", NamespaceID.parse("mvz2:metal"));
		setDefaultProp(trap, "mvz2:range", 200.0);
		setDefaultProp(trap, "mvz2:isFloor", true);
		setDefaultProp(trap, "mvz2:waterInteraction", 3);

		var nestingBeh = new NestingTNTBehaviour();
		var ntLarge = VanillaContent.registerContraption(engine, VanillaIDs.NESTING_TNT, nestingBeh, {
			cost: 200,
			maxHealth: 300.0,
			damage: 600.0,
			rechargeId: VanillaIDs.RECHARGE_VERY_LONG,
			placement: "mvz2:amphibious",
			isTriggerable: true,
			onTrigger: NestingTNTBehaviour.triggerDetonate
		});
		setDefaultProp(ntLarge, "mvz2:dynamite", true);
		setDefaultProp(ntLarge, "mvz2:range", 120.0);
		setDefaultProp(ntLarge, "mvz2:canDeactive", false);
		setDefaultProp(ntLarge, "mvz2:waterInteraction", 3);

		var ntMed = VanillaContent.registerContraption(engine, VanillaIDs.NESTING_TNT_MEDIUM, nestingBeh, {
			cost: 125,
			maxHealth: 300.0,
			damage: 600.0,
			rechargeId: VanillaIDs.RECHARGE_VERY_LONG,
			placement: "mvz2:amphibious",
			isTriggerable: true,
			onTrigger: NestingTNTBehaviour.triggerDetonate
		});
		setDefaultProp(ntMed, "mvz2:dynamite", true);
		setDefaultProp(ntMed, "mvz2:range", 120.0);
		setDefaultProp(ntMed, "mvz2:canDeactive", false);
		setDefaultProp(ntMed, "mvz2:waterInteraction", 3);

		var ntSmall = VanillaContent.registerContraption(engine, VanillaIDs.NESTING_TNT_SMALL, nestingBeh, {
			cost: 50,
			maxHealth: 300.0,
			damage: 600.0,
			rechargeId: VanillaIDs.RECHARGE_VERY_LONG,
			placement: "mvz2:amphibious",
			isTriggerable: true,
			onTrigger: NestingTNTBehaviour.triggerDetonate
		});
		setDefaultProp(ntSmall, "mvz2:dynamite", true);
		setDefaultProp(ntSmall, "mvz2:range", 120.0);
		setDefaultProp(ntSmall, "mvz2:canDeactive", false);
		setDefaultProp(ntSmall, "mvz2:waterInteraction", 3);

		var loan = VanillaContent.registerContraption(engine, VanillaIDs.LOAN_SIGN, new LoanSignBehaviour(), {
			cost: 0,
			maxHealth: 300.0,
			rechargeId: VanillaIDs.RECHARGE_VERY_LONG,
			placement: "mvz2:normal"
		});
		setDefaultProp(loan, "mvz2:shell", NamespaceID.parse("mvz2:wood"));
		setDefaultProp(loan, "mvz2:loyal", true);
		setDefaultProp(loan, "mvz2:canDeactive", false);

		var tb = VanillaContent.registerContraption(engine, VanillaIDs.TIME_BOMB, new Ch7TimeBombBehaviour(), {
			cost: 50,
			maxHealth: 1000.0,
			damage: 18000.0,
			rechargeId: VanillaIDs.RECHARGE_VERY_LONG,
			placement: "mvz2:amphibious"
		});
		setDefaultProp(tb, "mvz2:shell", NamespaceID.parse("mvz2:metal"));
		setDefaultProp(tb, "mvz2:dynamite", true);
		setDefaultProp(tb, "mvz2:range", 30.0);
		setDefaultProp(tb, "mvz2:canDeactive", false);
		setDefaultProp(tb, "mvz2:no_evoke", true);
		setDefaultProp(tb, "mvz2:force_against_kraken", 2);
		setDefaultProp(tb, "mvz2:waterInteraction", 3);

		var giantBeh = new GiantBlockBehaviour();
		var gStone = VanillaContent.registerContraption(engine, VanillaIDs.GIANT_STONE, giantBeh, {
			cost: 50,
			maxHealth: 8000.0,
			damage: 100.0,
			rechargeId: VanillaIDs.RECHARGE_LONG,
			placement: "mvz2:amphibious"
		});
		setDefaultProp(gStone, "mvz2:shell", NamespaceID.parse("mvz2:stone"));
		setDefaultProp(gStone, "mvz2:defensive", true);
		setDefaultProp(gStone, "mvz2:canDeactive", false);
		setDefaultProp(gStone, "mvz2:no_evoke", true);
		setDefaultProp(gStone, "mvz2:force_against_kraken", 2);
		setDefaultProp(gStone, "mvz2:ejector_damage_override", 1200.0);
		setDefaultProp(gStone, "mvz2:size", new Vec3(58, 58, 58));
		setDefaultProp(gStone, "mvz2:waterInteraction", 3);

		var gIce = VanillaContent.registerContraption(engine, VanillaIDs.GIANT_ICE, giantBeh, {
			cost: 50,
			maxHealth: 2000.0,
			damage: 100.0,
			rechargeId: VanillaIDs.RECHARGE_LONG,
			placement: "mvz2:amphibious"
		});
		setDefaultProp(gIce, "mvz2:shell", NamespaceID.parse("mvz2:ice"));
		setDefaultProp(gIce, "mvz2:is_frost", true);
		setDefaultProp(gIce, "mvz2:defensive", true);
		setDefaultProp(gIce, "mvz2:canDeactive", false);
		setDefaultProp(gIce, "mvz2:no_evoke", true);
		setDefaultProp(gIce, "mvz2:force_against_kraken", 1);
		setDefaultProp(gIce, "mvz2:ejector_damage_override", 400.0);
		setDefaultProp(gIce, "mvz2:size", new Vec3(58, 58, 58));
		setDefaultProp(gIce, "mvz2:waterInteraction", 3);

		var gMagma = VanillaContent.registerContraption(engine, VanillaIDs.GIANT_MAGMA_BLOCK, giantBeh, {
			cost: 50,
			maxHealth: 2000.0,
			damage: 100.0,
			rechargeId: VanillaIDs.RECHARGE_LONG,
			placement: "mvz2:amphibious"
		});
		setDefaultProp(gMagma, "mvz2:shell", NamespaceID.parse("mvz2:netherrack"));
		setDefaultProp(gMagma, "mvz2:isFire", true);
		setDefaultProp(gMagma, "mvz2:defensive", true);
		setDefaultProp(gMagma, "mvz2:canDeactive", false);
		setDefaultProp(gMagma, "mvz2:no_evoke", true);
		setDefaultProp(gMagma, "mvz2:force_against_kraken", 1);
		setDefaultProp(gMagma, "mvz2:ejector_damage_override", 900.0);
		setDefaultProp(gMagma, "mvz2:size", new Vec3(58, 58, 58));
		setDefaultProp(gMagma, "mvz2:waterInteraction", 3);

		// ---- 2. ALL Ch7 Mountain Enemies (10) ----

		var drownedBeh = new DrownedBehaviour();
		var dr = registerCh7Enemy(engine, VanillaIDs.DROWNED, drownedBeh, {
			maxHealth: 200.0,
			damage: 100.0,
			speed: 1.0,
			shell: "mvz2:flesh"
		});
		setDefaultProp(dr, "mvz2:waterInteraction", 3);
		setDefaultProp(dr, "mvz2:deathSound", NamespaceID.parse("mvz2:drowned_death"));

		var ldr = registerCh7Enemy(engine, VanillaIDs.LEATHER_DROWNED, drownedBeh, {
			maxHealth: 200.0,
			damage: 100.0,
			speed: 1.0,
			startingArmor: VanillaIDs.LEATHER_CAP,
			shell: "mvz2:flesh"
		});
		setDefaultProp(ldr, "mvz2:waterInteraction", 3);
		setDefaultProp(ldr, "mvz2:deathSound", NamespaceID.parse("mvz2:drowned_death"));

		var idr = registerCh7Enemy(engine, VanillaIDs.IRON_DROWNED, drownedBeh, {
			maxHealth: 200.0,
			damage: 100.0,
			speed: 1.0,
			startingArmor: VanillaIDs.IRON_HELMET,
			shell: "mvz2:flesh"
		});
		setDefaultProp(idr, "mvz2:waterInteraction", 3);
		setDefaultProp(idr, "mvz2:deathSound", NamespaceID.parse("mvz2:drowned_death"));

		var hdr = registerCh7Enemy(engine, VanillaIDs.HOOKSHOT_DROWNED, new HookshotDrownedBehaviour(), {
			maxHealth: 200.0,
			damage: 100.0,
			speed: 1.0,
			startingArmor: VanillaIDs.MOUNTAINEERING_HELMET,
			shell: "mvz2:flesh"
		});
		setDefaultProp(hdr, "mvz2:waterInteraction", 3);
		setDefaultProp(hdr, "mvz2:deathSound", NamespaceID.parse("mvz2:drowned_death"));

		var gurgle = registerCh7Enemy(engine, VanillaIDs.BUBBLE_GUN_GURGLE, new BubbleGunGurgleBehaviour(), {
			maxHealth: 200.0,
			damage: 100.0,
			speed: 1.0,
			shell: "mvz2:flesh"
		});
		setDefaultProp(gurgle, "mvz2:size", new Vec3(16, 54, 16));
		setDefaultProp(gurgle, "mvz2:mass", -1.0);
		setDefaultProp(gurgle, "mvz2:waterInteraction", 3);
		setDefaultProp(gurgle, "mvz2:deathSound", NamespaceID.parse("mvz2:drowned_death"));

		// Bubble does NOT use EnemyCoreBehaviour (flies harmlessly, carries friendly enemies, pops on frost)
		var bub = VanillaContent.registerEnemy(engine, VanillaIDs.BUBBLE, new BubbleBehaviour(), {
			maxHealth: 100.0,
			damage: 0.0,
			speed: 2.0,
			shell: "mvz2:bubble",
			isFlying: true,
			includeCoreBehaviour: false
		});
		removeBehaviourId(bub, "mvz2:enemy_common");
		setDefaultProp(bub, "mvz2:size", new Vec3(80, 80, 60));
		setDefaultProp(bub, "mvz2:mass", -2.0);
		setDefaultProp(bub, "mvz2:maxTimeout", 300);
		setDefaultProp(bub, "mvz2:harmless", true);
		setDefaultProp(bub, "mvz2:deathSound", NamespaceID.parse("mvz2:bubble_death"));

		// AxolotlSuit crushes contraptions directly (no melee eating), becomes immobile when empty
		var suit = VanillaContent.registerEnemy(engine, VanillaIDs.AXOLOTL_SUIT, new AxolotlSuitBehaviour(), {
			maxHealth: 1200.0,
			damage: 100.0,
			speed: 2.0,
			shell: "mvz2:metal",
			includeCoreBehaviour: false
		});
		removeBehaviourId(suit, "mvz2:enemy_common");
		setDefaultProp(suit, "mvz2:size", new Vec3(64, 120, 40));
		setDefaultProp(suit, "mvz2:mass", 2.0);
		setDefaultProp(suit, "mvz2:waterInteraction", 3);
		setDefaultProp(suit, "mvz2:immune_slowing", true);
		setDefaultProp(suit, "mvz2:blocksJump", true);
		setDefaultProp(suit, "mvz2:deathSound", NamespaceID.parse("mvz2:large_explosion"));

		var pilot = registerCh7Enemy(engine, VanillaIDs.AXOLOTL_SUIT_PILOT, new AxolotlSuitPilotBehaviour(), {
			maxHealth: 200.0,
			damage: 100.0,
			speed: 1.0,
			shell: "mvz2:flesh"
		});
		setDefaultProp(pilot, "mvz2:waterInteraction", 3);
		setDefaultProp(pilot, "mvz2:deathSound", NamespaceID.parse("mvz2:drowned_death"));

		var crk = registerCh7Enemy(engine, VanillaIDs.CREAKING, new CreakingBehaviour(), {
			maxHealth: 6000.0,
			damage: 100.0,
			speed: 2.0,
			shell: "mvz2:wood"
		});
		setDefaultProp(crk, "mvz2:size", new Vec3(60, 132, 40));
		setDefaultProp(crk, "mvz2:waterInteraction", 3);
		setDefaultProp(crk, "mvz2:immune_slowing", true);
		setDefaultProp(crk, "mvz2:immune_instakill", true);
		setDefaultProp(crk, "mvz2:notActiveEnemy", true);
		setDefaultProp(crk, "mvz2:deathSound", NamespaceID.parse("mvz2:creaking_death"));

		var zmb = registerCh7Enemy(engine, VanillaIDs.ZOMBINATOR, new ZombinatorBehaviour(), {
			maxHealth: 600.0,
			damage: 100.0,
			speed: 1.0,
			shell: "mvz2:flesh"
		});
		setDefaultProp(zmb, "mvz2:mass", 2.0);
		setDefaultProp(zmb, "mvz2:immune_lightning", true);

		// ---- 3. Ch7 Cart: PoolCleaner (Aquatic + Land) ----

		var pc = VanillaContent.registerCart(engine, VanillaIDs.POOL_CLEANER, new PoolCleanerBehaviour(), {
			speed: 16.0,
			includeCommonBehaviour: false
		});
		removeBehaviourId(pc, "mvz2:cart_common");
		setDefaultProp(pc, "mvz2:waterInteraction", 3);
		setDefaultProp(pc, "mvz2:airInteraction", 2);
		setDefaultProp(pc, "mvz2:cartTriggerSound", NamespaceID.parse("mvz2:pool_cleaner"));

		// ---- 4. Ch7 Projectiles & Boss Effects ----

		// Prepend ChillArrowBehaviour on mvz2:arrow so Freezenser chilled arrows apply chill before ProjectileCommon removes them
		var chillArrowBeh = new ChillArrowBehaviour();
		engine.registerBehaviour(chillArrowBeh);
		var arrowDef = engine.getEntityDefinition(VanillaIDs.ARROW);
		if (arrowDef == null) {
			arrowDef = VanillaContent.registerProjectile(engine, VanillaIDs.ARROW, null, {
				damage: 20.0,
				speed: 10.0,
				gravity: 0.0
			});
		}
		prependBehaviourId(arrowDef, chillArrowBeh.id);

		VanillaContent.registerProjectile(engine, VanillaIDs.AIR_SLASH, new AirSlashBehaviour(), {
			damage: 20.0,
			speed: 15.0,
			gravity: 0.0,
			includeCommonBehaviour: true
		});

		var frzOrb = VanillaContent.registerProjectile(engine, VanillaIDs.FROZEN_ORB, new FrozenOrbBehaviour(), {
			damage: 200.0,
			speed: 10.0,
			gravity: 0.0,
			maxTimeout: 60,
			includeCommonBehaviour: false
		});
		removeBehaviourId(frzOrb, "mvz2:projectile_common");
		setDefaultProp(frzOrb, "mvz2:size", new Vec3(64, 64, 64));
		setDefaultProp(frzOrb, "mvz2:is_frost", true);
		setDefaultProp(frzOrb, "mvz2:piercing", true);

		var iceBolt = VanillaContent.registerProjectile(engine, VanillaIDs.ICE_BOLT, new IceBoltBehaviour(), {
			damage: 20.0,
			speed: 20.0,
			gravity: 0.0,
			includeCommonBehaviour: false
		});
		removeBehaviourId(iceBolt, "mvz2:projectile_common");
		setDefaultProp(iceBolt, "mvz2:is_frost", true);

		var meow = VanillaContent.registerProjectile(engine, VanillaIDs.MEOWMERE_PROJECTILE, new MeowmereProjectileBehaviour(), {
			damage: 80.0,
			speed: 20.0,
			gravity: 1.0,
			maxTimeout: 150,
			includeCommonBehaviour: false
		});
		removeBehaviourId(meow, "mvz2:projectile_common");
		setDefaultProp(meow, "mvz2:size", new Vec3(24, 24, 24));
		setDefaultProp(meow, "mvz2:piercing", true);

		var hook = VanillaContent.registerProjectile(engine, VanillaIDs.HOOKSHOT, new HookshotBehaviour(), {
			damage: 0.0,
			speed: 10.0,
			gravity: 0.0,
			maxTimeout: 300,
			includeCommonBehaviour: false
		});
		removeBehaviourId(hook, "mvz2:projectile_common");
		setDefaultProp(hook, "mvz2:size", new Vec3(32, 32, 32));

		var spikeDef = VanillaContent.registerProjectile(engine, VanillaIDs.SPIKE, new HomingSpikeBehaviour(), {
			damage: 20.0,
			speed: 20.0,
			gravity: 0.0,
			includeCommonBehaviour: true
		});
		prependBehaviourId(spikeDef, NamespaceID.parse(VanillaIDs.SPIKE));

		var rBullet = VanillaContent.registerProjectile(engine, VanillaIDs.REFLECTION_BULLET, new KrakenBulletBehaviour(VanillaIDs.REFLECTION_BULLET), {
			damage: 30.0,
			speed: 20.0,
			gravity: 0.0,
			maxTimeout: 180,
			includeCommonBehaviour: false
		});
		removeBehaviourId(rBullet, "mvz2:projectile_common");

		if (!engine.behaviourDefs.exists(VanillaIDs.LIGHT_BULLET)) {
			var lBullet = VanillaContent.registerProjectile(engine, VanillaIDs.LIGHT_BULLET, new KrakenBulletBehaviour(VanillaIDs.LIGHT_BULLET), {
				damage: 30.0,
				speed: 20.0,
				gravity: 0.0,
				maxTimeout: 180,
				includeCommonBehaviour: false
			});
			removeBehaviourId(lBullet, "mvz2:projectile_common");
		}

		// Ensure Frankenstein bullet/missile definitions exist for KrakenTentacle weapon attacks in standalone tests
		if (engine.getEntityDefinition(VanillaIDs.BULLET) == null) {
			VanillaContent.registerProjectile(engine, VanillaIDs.BULLET, null, {damage: 3.0, speed: 20.0, gravity: 0.0});
		}
		if (engine.getEntityDefinition(VanillaIDs.MISSILE) == null) {
			VanillaContent.registerProjectile(engine, VanillaIDs.MISSILE, null, {damage: 100.0, speed: 20.0, gravity: 0.0});
		}

		// Boss & Mountain Effects
		registerEffect(engine, VanillaIDs.KRAKEN_DEATH_RAY, new KrakenDeathRayBehaviour(), 150);
		registerEffect(engine, VanillaIDs.KRAKEN_LAND_TENTACLE, new KrakenLandTentacleBehaviour(), -1);
		registerEffect(engine, EFFECT_DRAINAGE_SPLASH, new KrakenDrainageSplashBehaviour(), 180);
		registerEffect(engine, VanillaIDs.WATERFALL, new WaterfallBehaviour(), -1);

		// ---- 5. Bosses: Kraken + KrakenTentacle ----

		var krakenDef = VanillaContent.registerBoss(engine, VanillaIDs.KRAKEN, new KrakenBehaviour(), {
			maxHealth: 99999.0,
			hpTheme: "kraken",
			bgmTrack: VanillaIDs.BGM_MOUNTAIN_BOSS,
			bgmPhase2Track: VanillaIDs.BGM_MOUNTAIN_BOSS,
			shell: "mvz2:metal"
		});
		setDefaultProp(krakenDef, "mvz2:size", new Vec3(280, 160, 280));
		setDefaultProp(krakenDef, "mvz2:damage", 100.0);
		setDefaultProp(krakenDef, "mvz2:waterInteraction", 0);
		setDefaultProp(krakenDef, "mvz2:immune_instakill", true);

		var tentacleDef = VanillaContent.registerBoss(engine, VanillaIDs.KRAKEN_TENTACLE, new KrakenTentacleBehaviour(), {
			maxHealth: 1800.0,
			hpTheme: "kraken",
			bgmTrack: VanillaIDs.BGM_MOUNTAIN_BOSS,
			bgmPhase2Track: VanillaIDs.BGM_MOUNTAIN_BOSS,
			shell: "mvz2:metal"
		});
		setDefaultProp(tentacleDef, "mvz2:size", new Vec3(70, 240, 70));
		setDefaultProp(tentacleDef, "mvz2:damage", 100.0);
		setDefaultProp(tentacleDef, "mvz2:dont_count_boss_hp", true);
		setDefaultProp(tentacleDef, "mvz2:waterInteraction", 0);
		setDefaultProp(tentacleDef, "mvz2:immune_instakill", true);
	}

	static function registerCh7Enemy(engine:LevelEngine, id:String, beh:EntityBehaviour, spec:EnemyRegistration):EntityDefinition {
		var def = VanillaContent.registerEnemy(engine, id, beh, spec);
		// Ensure EnemyCoreBehaviour ("mvz2:enemy_common") is attached even on bare LevelEngine without entities.xml
		var coreId = NamespaceID.parse("mvz2:enemy_common");
		var hasCore = false;
		for (bid in def.behaviourIds) {
			if (bid.full == coreId.full) {
				hasCore = true;
				break;
			}
		}
		if (!hasCore) def.behaviourIds.insert(0, coreId);
		var coreBeh = engine.behaviourDefs.get(coreId.full);
		if (coreBeh != null && def.behaviours.indexOf(coreBeh) < 0) {
			def.behaviours.insert(0, coreBeh);
		}
		return def;
	}

	static function registerEffect(engine:LevelEngine, id:String, beh:EntityBehaviour, maxTimeout:Int):EntityDefinition {
		var def = engine.getEntityDefinition(id);
		if (def == null) {
			def = new EntityDefinition(NamespaceID.parse(id), EntityTypes.EFFECT);
			engine.registerEntityDef(def);
		}
		if (maxTimeout > 0) setDefaultProp(def, "mvz2:maxTimeout", maxTimeout);
		engine.registerBehaviour(beh);
		var hasId = false;
		for (bid in def.behaviourIds) if (bid.full == beh.id.full) { hasId = true; break; }
		if (!hasId) def.behaviourIds.push(beh.id);
		if (def.behaviours.indexOf(beh) < 0) def.behaviours.push(beh);
		return def;
	}

	static function ensurePickupDef(engine:LevelEngine, id:String):Void {
		if (engine.getEntityDefinition(id) == null) {
			VanillaContent.registerPickup(engine, id, null, {maxTimeout: 450});
		}
	}

	static function setDefaultProp(def:EntityDefinition, key:String, val:Dynamic):Void {
		if (def.properties.getRaw(key) == null) {
			def.properties.set(key, val);
		}
	}

	static function removeBehaviourId(def:EntityDefinition, fullId:String):Void {
		var i = def.behaviourIds.length - 1;
		while (i >= 0) {
			if (def.behaviourIds[i].full == fullId) def.behaviourIds.splice(i, 1);
			i--;
		}
		var j = def.behaviours.length - 1;
		while (j >= 0) {
			if (def.behaviours[j].id.full == fullId) def.behaviours.splice(j, 1);
			j--;
		}
	}

	static function prependBehaviourId(def:EntityDefinition, nid:NamespaceID):Void {
		removeBehaviourId(def, nid.full);
		def.behaviourIds.insert(0, nid);
	}

	// =========================================================================
	// CHAPTER STAGE LIFECYCLE HOOKS & WORLD SYSTEMS
	// =========================================================================

	public static function onStageStart(level:LevelEngine, stageId:String):Void {
		var st = resetRuntimeState(level);
		if (level.areaId == VanillaIDs.AREA_MOUNTAIN || StringTools.startsWith(stageId, "mvz2:mountain") || stageId == VanillaIDs.STAGE_KRAKENS_REVENGE || stageId == VanillaIDs.STAGE_PRIMAL_FORCE) {
			st.waterFlowVelocityX = AreaMechanics.MOUNTAIN_WATER_FLOW_X;
			st.targetWaterFlowX = AreaMechanics.MOUNTAIN_WATER_FLOW_X;
		}
	}

	public static function onStageUpdate(level:LevelEngine, stageId:String):Void {
		tickLevelSystems(level);

		// KrakenStageBehaviour.PostWave(11): mech_setup rumble at Wave 11
		var isKrakenStage = (stageId == VanillaIDs.STAGE_MOUNTAIN_11 || stageId == VanillaIDs.STAGE_KRAKENS_REVENGE);
		if (isKrakenStage) {
			var st = getRuntimeState(level);
			if (level.currentWave >= 11 && !st.wave11Shook) {
				st.wave11Shook = true;
				level.screenShake(5, 60);
				level.playSound("mech_setup");
			}

			// Active Kraken battle helpers: periodic Giant Stone drops + Nitori Lily Pad support
			var kraken = findActiveKraken(level);
			if (kraken != null && !kraken.isDead) {
				var phase = Std.int(kraken.getNum("phase", KrakenBehaviour.PHASE_1));
				// Nitori gives Lily Pads once Kraken enters Phase 2 in adventure conveyor mode
				if (stageId == VanillaIDs.STAGE_MOUNTAIN_11 && phase >= KrakenBehaviour.PHASE_2) {
					if (!st.nitoriSupportActive) {
						st.nitoriSupportActive = true;
						st.nitoriTimer = 120;
						level.showBanner("荷取支援：正在投放睡莲！", 120);
					}
					st.nitoriTimer--;
					if (st.nitoriTimer <= 0) {
						var lilyCount = level.findEntities(e -> !e.isDead && e.definition.id.full == VanillaIDs.LILY_PAD).length;
						var t = Math.max(0.0, Math.min(1.0, lilyCount / 16.0));
						var speedMult = 2.0 + (0.5 - 2.0) * t;
						st.nitoriTimer = Std.int(Math.max(60, Math.round(150.0 / speedMult)));
						var waterLane = level.rng.nextInt(1, Std.int(Math.max(2, level.maxLaneCount - 1)));
						var p = level.getEntityGridPosition(0, waterLane);
						var bp = level.spawn(VanillaIDs.BLUEPRINT_PICKUP, p);
						if (bp != null) {
							bp.setStr("contentId", VanillaIDs.LILY_PAD);
							bp.velocity.set(level.rng.nextRange(10.0, 20.0), 10.0, 0.0);
							level.playSound("throw");
						}
					}
				}

				// Periodic Giant Stone drop during Kraken Phase 2+ so Ejector has ammo
				if (phase >= KrakenBehaviour.PHASE_2) {
					st.stoneDropTimer--;
					if (st.stoneDropTimer <= 0) {
						var cfg = DifficultyRules.getConfig(level.difficulty);
						var count = Std.int(Math.max(1, 2 + cfg.mountainBossDropStoneAdd));
						AreaMechanics.dropGiantStones(level, 1, 5, 1, Std.int(Math.max(1, level.maxLaneCount - 2)), count);
						st.stoneDropTimer = 600;
					}
				}
			}
		}
	}

	public static function onBossSpawn(level:LevelEngine, stageId:String):Null<Entity> {
		if (stageId == VanillaIDs.STAGE_MOUNTAIN_11 || stageId == VanillaIDs.STAGE_KRAKENS_REVENGE || stageId == VanillaIDs.KRAKEN) {
			return spawnKrakenBoss(level, stageId);
		}
		return null;
	}

	/** Spawns the Chapter 7 Kraken boss (and its 2 initial Phase-1 KrakenTentacles) with authentic setup. */
	public static function spawnKrakenBoss(level:LevelEngine, stageId:String = VanillaIDs.STAGE_MOUNTAIN_11):Null<Entity> {
		if (level.getEntityDefinition(VanillaIDs.KRAKEN) == null) return null;
		var col = Std.int(Math.max(0, level.maxColumnCount - 2));
		var x = level.getEntityColumnX(col);
		var z = KrakenBehaviour.getAdjustZ(level);
		var y = level.getGroundY(x, z);
		var boss = level.spawn(VanillaIDs.KRAKEN, new Vec3(x, y, z));
		if (boss != null) {
			var isRevenge = (stageId == VanillaIDs.STAGE_KRAKENS_REVENGE);
			boss.setBool("bossRevenge", isRevenge);
			boss.setStr("stageId", stageId);
			level.bossBarActive = true;
			level.activeBossId = VanillaIDs.KRAKEN;
			level.bossHpTheme = "kraken";
			level.bgmOverride = VanillaIDs.BGM_MOUNTAIN_BOSS;
			level.playSound("earthquake");
			level.screenShake(10, 30);
			level.spawnEffect("tentacle_ripple", x, z, {radius: 140.0, color: 0x3399CC});
			level.notifyBossHpChanged(boss);
		}
		return boss;
	}

	/**
	 * Tick-deduplicated world systems (Ejector parabolic flight & landings, Kraken Absorb pull,
	 * TimeBomb lane explosions, Magma burning tiles, river flow interpolation).
	 * Safe to invoke from both StageUpdate and behaviours.
	 */
	public static function tickLevelSystems(level:LevelEngine):Void {
		if (level == null || level.paused || level.state != Playing) return;
		var st = getRuntimeState(level);
		if (st.lastTick == level.tickCount) return;
		st.lastTick = level.tickCount;

		// 1. Smoothly approach target Mountain river flow velocity
		var df = st.targetWaterFlowX - st.waterFlowVelocityX;
		if (Math.abs(df) <= 0.25) {
			st.waterFlowVelocityX = st.targetWaterFlowX;
		} else {
			st.waterFlowVelocityX += df * 0.15;
		}

		// 2. Gently recover temporary ink darkness if no Kraken is actively blacking out
		if (level.darknessLevel > 0.0 && level.areaId == VanillaIDs.AREA_MOUNTAIN) {
			var kraken = findActiveKraken(level);
			if (kraken == null || kraken.isDead || kraken.getNum("inkTicks", 0) <= 0) {
				level.darknessLevel = Math.max(0.0, level.darknessLevel - 0.015);
			}
		}

		// 3. Tick Ejector-thrown contraptions
		updateThrownContraptions(level, st);

		// 4. Tick Kraken-absorbed contraptions
		updateAbsorbedContraptions(level, st);

		// 5. Tick TimeBomb spreading row explosions
		updateTimeBombWaves(level, st);

		// 6. Tick GiantMagmaBlock burning 3x3 tiles
		updateBurningTiles(level, st);
	}

	public static function findActiveKraken(level:LevelEngine):Null<Entity> {
		for (e in level.entities) {
			if (!e.removed && e.definition.id.full == VanillaIDs.KRAKEN) return e;
		}
		return null;
	}

	public static function isWaterAt(level:LevelEngine, x:Float, z:Float):Bool {
		var col = level.getColumn(x);
		var lane = level.getLane(z + level.gridHeight * 0.5);
		var g = level.getGrid(col, lane);
		if (g != null) return g.isWater;
		return AreaMechanics.isWaterTerrain(level.areaId, col, lane);
	}

	public static function isWaterGrid(level:LevelEngine, col:Int, lane:Int):Bool {
		var g = level.getGrid(col, lane);
		if (g != null) return g.isWater;
		return AreaMechanics.isWaterTerrain(level.areaId, col, lane);
	}

	public static function isDynamite(e:Entity):Bool {
		if (e == null) return false;
		if (e.properties.getBool("mvz2:dynamite", false)) return true;
		var id = e.definition.id.full;
		return id == VanillaIDs.TNT || id == VanillaIDs.MINE_TNT || id == VanillaIDs.TIME_BOMB ||
			id == VanillaIDs.NESTING_TNT || id == VanillaIDs.NESTING_TNT_MEDIUM || id == VanillaIDs.NESTING_TNT_SMALL ||
			id == VanillaIDs.GUNPOWDER_BARREL || id == VanillaIDs.NUKE;
	}

	public static function getForceAgainstKraken(e:Entity):Int {
		if (e == null) return 0;
		var prop = e.properties.getInt("mvz2:force_against_kraken", 0);
		if (prop > 0) return prop;
		return switch (e.definition.id.full) {
			case VanillaIDs.GIANT_STONE | VanillaIDs.TIME_BOMB: 2;
			case VanillaIDs.ONBASHIRA | VanillaIDs.GIANT_ICE | VanillaIDs.GIANT_MAGMA_BLOCK: 1;
			default: 0;
		};
	}

	// ---- World System Updaters ----

	public static function trackThrownContraption(level:LevelEngine, entity:Entity, faction:Int, damageMult:Float):Void {
		var st = getRuntimeState(level);
		var origFric = entity.properties.getFloat("mvz2:friction", 0.2);
		var origGrav = entity.properties.getFloat("mvz2:gravity", 1.0);
		entity.properties.set("mvz2:friction", 0.0);
		entity.properties.set("mvz2:gravity", 1.0);
		entity.setBool("thrownByEjector", true);
		st.thrown.push({
			entity: entity,
			ejectorFaction: faction,
			damageMultiplier: damageMult,
			origFriction: origFric,
			origGravity: origGrav,
			airTicks: 0,
			hitIds: []
		});
	}

	static function updateThrownContraptions(level:LevelEngine, st:MountainRuntimeState):Void {
		var i = st.thrown.length - 1;
		while (i >= 0) {
			var t = st.thrown[i];
			var ent = t.entity;
			if (ent == null || ent.removed || ent.isDead) {
				if (ent != null) ent.setBool("thrownByEjector", false);
				st.thrown.splice(i, 1);
				i--;
				continue;
			}
			t.airTicks++;

			// Mid-air collision with hostile enemies & Kraken
			var smashDmg = calculateEjectorSmashDamage(ent) * t.damageMultiplier;
			for (other in level.entities) {
				if (other == ent || other.removed || other.isDead) continue;
				if (other.faction == t.ejectorFaction) continue;
				if (!EntityTypes.isEnemyType(other.type)) continue;
				if (t.hitIds.indexOf(other.id) >= 0) continue;

				var hitRadius = (ent.size.x + other.size.x) * 0.5 + 12.0;
				var hitDepth = (ent.size.z + other.size.z) * 0.5 + 12.0;
				if (Math.abs(ent.position.x - other.position.x) <= hitRadius && Math.abs(ent.position.z - other.position.z) <= hitDepth) {
					t.hitIds.push(other.id);
					if (other.definition.id.full == VanillaIDs.KRAKEN) {
						KrakenBehaviour.onThrownContraptionHit(other, ent, smashDmg);
					} else {
						level.damageEntity(other, smashDmg, DamageEffects.CRUSH, ent);
						level.playSound("punch");
						level.spawnVfx("hit", other.position.x, other.position.y + 32, other.position.z, 0xFFDD88, 28);
					}
					if (ent.removed || ent.isDead) break;
				}
			}

			if (ent.removed || ent.isDead) {
				ent.setBool("thrownByEjector", false);
				st.thrown.splice(i, 1);
				i--;
				continue;
			}

			// Check ground contact (airTicks >= 2 prevents triggering on launch frame)
			var floorY = level.getGroundY(ent.position.x, ent.position.z);
			if (t.airTicks >= 2 && ent.position.y <= floorY + 0.5) {
				ent.position.y = floorY;
				ent.velocity.set(0, 0, 0);
				ent.properties.set("mvz2:friction", t.origFriction);
				ent.properties.set("mvz2:gravity", t.origGravity);
				ent.setBool("thrownByEjector", false);

				var col = level.getColumn(ent.position.x);
				var lane = level.getLane(ent.position.z + level.gridHeight * 0.5);
				var grid = level.getGrid(col, lane);
				if (grid != null) {
					ent.position.x = level.getEntityColumnX(col);
					ent.position.z = level.getEntityLaneZ(lane);
					// Clear conflicting main entity if any
					var existing = grid.getMainEntity();
					if (existing != null && existing != ent) {
						existing.die(new DeathInfo(ent, DamageEffects.CRUSH));
						existing.remove();
					}
					grid.setEntity(ent);
				}

				triggerEjectorLandingEffects(level, ent, t.ejectorFaction, t.damageMultiplier);

				if (grid == null && !ent.removed && !ent.isDead) {
					ent.die(new DeathInfo(ent, DamageEffects.CRUSH));
					ent.remove();
				}
				st.thrown.splice(i, 1);
			}
			i--;
		}
	}

	public static function calculateEjectorSmashDamage(entity:Entity):Float {
		var overrideDmg = entity.properties.getFloat("mvz2:ejector_damage_override", -1.0);
		if (overrideDmg >= 0) return overrideDmg;
		var vol = entity.size.x * entity.size.y * entity.size.z;
		var shell = entity.properties.getID("mvz2:shell");
		var density = if (shell != null) {
			switch (shell.path) {
				case "metal": 2.0;
				case "stone", "netherrack": 1.5;
				case "ice": 1.0;
				case "wood": 0.8;
				default: 1.0;
			}
		} else 1.0;
		return Math.max(200.0, vol * 0.005 * density);
	}

	/** Exact EjectorGlobalCallbacks.cs landing effects: IceLand, NetherrackLand, LightningLand, CloudLand, ExplosiveLand! */
	public static function triggerEjectorLandingEffects(level:LevelEngine, entity:Entity, faction:Int, damageMult:Float):Void {
		var shell = entity.properties.getID("mvz2:shell");
		var shellPath = shell != null ? shell.path : "";
		var center = entity.position.clone();

		if (shellPath == "ice" || entity.definition.id.full == VanillaIDs.GIANT_ICE) {
			// Exact IceLand: 18 radial ice_bolts + 120-radius 300t freeze & chill!
			triggerIceShatter(level, entity, faction, damageMult);
		} else if (shellPath == "netherrack" || entity.definition.id.full == VanillaIDs.GIANT_MAGMA_BLOCK) {
			// Exact NetherrackLand: 3x3 burning ground + fiery explosion (DamageEffects.FIRE thaws freeze/chill!)
			triggerMagmaLand(level, entity, faction, damageMult);
		} else if (shellPath == "lightning" || entity.definition.id.full == VanillaIDs.LIGHTNING_ORB) {
			// Exact LightningLand: 200 lightning damage in 200 radius!
			var dmg = 200.0 * damageMult;
			for (other in level.entities) {
				if (other.removed || other.isDead || other.faction == faction || !EntityTypes.isEnemyType(other.type)) continue;
				if (center.distXZ(other.position) <= 200.0) {
					level.damageEntity(other, dmg, Entity.DAMAGE_EFFECT_LIGHTNING | Entity.DAMAGE_EFFECT_STUNS_FRANKENSTEIN, entity);
				}
			}
			level.playSound("thunder1");
			level.playSound("tesla_attack");
			level.spawnEffect("lightning_chain", center.x, center.z, {radius: 200.0, color: 0x66EEFF});
		} else if (shellPath == "cloud" || entity.definition.id.full == VanillaIDs.ELASTIC_CLOUD) {
			// CloudLand knockback burst in 120 radius
			for (other in level.entities) {
				if (other.removed || other.isDead || other.faction == faction || !EntityTypes.isEnemyType(other.type)) continue;
				if (center.distXZ(other.position) <= 120.0) {
					other.velocity.x += 12.0;
					other.velocity.y += 10.0;
				}
			}
			level.spawnEffect("evoke_ring", center.x, center.z, {radius: 120.0, color: 0xFFFFFF});
		}

		// Explosive contraptions detonate immediately on landing!
		if (isDynamite(entity) && !entity.isDead && !entity.removed) {
			var id = entity.definition.id.full;
			if (id == VanillaIDs.TIME_BOMB) {
				Ch7TimeBombBehaviour.detonate(entity);
			} else if (id == VanillaIDs.NESTING_TNT || id == VanillaIDs.NESTING_TNT_MEDIUM || id == VanillaIDs.NESTING_TNT_SMALL) {
				NestingTNTBehaviour.detonate(entity);
			} else {
				var radius = entity.getModFloat("mvz2:range", 120.0);
				var dmg = entity.getModFloat("mvz2:damage", 1800.0);
				for (other in level.entities) {
					if (other.removed || other.isDead || other.faction == faction || !EntityTypes.isEnemyType(other.type)) continue;
					if (center.distXZ(other.position) <= radius) {
						level.damageEntity(other, dmg, DamageEffects.EXPLOSION | DamageEffects.IGNORE_ARMOR, entity);
					}
				}
				level.playSound("explosion1");
				level.spawnVfx("explosion", center.x, center.y + 18, center.z, 0xFF6622, radius);
				entity.die(new DeathInfo(entity, DamageEffects.EXPLOSION));
				entity.remove();
			}
		}
	}

	public static function triggerIceShatter(level:LevelEngine, entity:Entity, faction:Int, damageMult:Float = 1.0):Void {
		level.playSound("frozen_orb");
		var center = entity.position.clone();
		var count = 18;
		for (k in 0...count) {
			var rad = (k * (360.0 / count)) * Math.PI / 180.0;
			var dx = Math.cos(rad);
			var dz = Math.sin(rad);
			var spawnPos = new Vec3(center.x + dx * 28.0, center.y + 24.0, center.z + dz * 28.0);
			var bolt = level.spawn(VanillaIDs.ICE_BOLT, spawnPos, entity);
			if (bolt != null) {
				bolt.faction = faction;
				bolt.velocity.set(dx * 20.0, 0.0, dz * 20.0);
				bolt.properties.set("mvz2:damage", 20.0 * damageMult);
				bolt.properties.set("mvz2:gravity", 0.0);
				bolt.properties.set("mvz2:friction", 0.0);
			}
		}
		for (other in level.entities) {
			if (other.removed || other.isDead || other.faction == faction || !EntityTypes.isEnemyType(other.type)) continue;
			if (center.distXZ(other.position) <= 120.0) {
				other.applyFreeze(300);
				other.applyChill(300);
			}
		}
		level.spawnEffect("ice_crystal", center.x, center.z, {radius: 120.0, color: 0x88DDFF});
	}

	public static function triggerMagmaLand(level:LevelEngine, entity:Entity, faction:Int, damageMult:Float = 1.0):Void {
		var st = getRuntimeState(level);
		var center = entity.position.clone();
		var col = entity.getColumn();
		var lane = entity.getLane();
		var dotDmg = Math.max(1.0, entity.getDamage() * damageMult * 0.01);
		for (c in (col - 1)...(col + 2)) {
			for (l in (lane - 1)...(lane + 2)) {
				var g = level.getGrid(c, l);
				if (g == null) continue;
				st.burningTiles.push({
					col: c,
					lane: l,
					faction: faction,
					damagePerTick: dotDmg,
					remainingTicks: 180,
					source: entity
				});
				var gp = level.getEntityGridPosition(c, l);
				level.spawnEffect("fire_burn", gp.x, gp.z, {radius: 44.0, color: 0xFF4411});
			}
		}
		// Immediate fire burst (thaws any frozen/chilled enemies via DamageEffects.FIRE!)
		for (other in level.entities) {
			if (other.removed || other.isDead || other.faction == faction || !EntityTypes.isEnemyType(other.type)) continue;
			if (center.distXZ(other.position) <= 120.0) {
				level.damageEntity(other, 180.0 * damageMult, DamageEffects.FIRE | DamageEffects.EXPLOSION, entity);
			}
		}
		level.screenShake(10, 15);
		level.playSound("explosion1");
		level.spawnVfx("explosion", center.x, center.y + 18, center.z, 0xFF3300, 120.0);
	}

	public static function trackAbsorbedContraption(level:LevelEngine, entity:Entity, kraken:Entity):Void {
		var st = getRuntimeState(level);
		for (a in st.absorbed) if (a.entity == entity) return;
		if (entity.occupiedGrid != null) {
			entity.occupiedGrid.clearEntity(entity);
			entity.occupiedGrid = null;
		}
		entity.isInvincible = true;
		entity.shockedTicks = 180;
		st.absorbed.push({entity: entity, kraken: kraken, speed: 2.0});
	}

	static function updateAbsorbedContraptions(level:LevelEngine, st:MountainRuntimeState):Void {
		var i = st.absorbed.length - 1;
		while (i >= 0) {
			var item = st.absorbed[i];
			var ent = item.entity;
			var kraken = item.kraken;
			if (ent == null || ent.removed || ent.isDead) {
				st.absorbed.splice(i, 1);
				i--;
				continue;
			}
			if (kraken == null || kraken.removed || kraken.isDead) {
				ent.isInvincible = false;
				ent.die(new DeathInfo(kraken, DamageEffects.CRUSH));
				ent.remove();
				st.absorbed.splice(i, 1);
				i--;
				continue;
			}
			var mouth = KrakenBehaviour.getMouthPosition(kraken);
			var dx = mouth.x - ent.position.x;
			var dy = mouth.y - ent.position.y;
			var dz = mouth.z - ent.position.z;
			var dist = Math.sqrt(dx * dx + dy * dy + dz * dz);
			item.speed = Math.min(20.0, item.speed + 1.0);
			if (dist <= 22.0) {
				var wasDyn = isDynamite(ent);
				ent.isInvincible = false;
				ent.die(new DeathInfo(kraken, DamageEffects.MUTE));
				ent.remove();
				if (wasDyn) {
					kraken.setBool("absorbedDynamite", true);
					level.playSound("fuse");
				}
				st.absorbed.splice(i, 1);
			} else {
				var step = Math.min(dist, item.speed);
				ent.position.x += (dx / dist) * step;
				ent.position.y += (dy / dist) * step;
				ent.position.z += (dz / dist) * step;
			}
			i--;
		}
	}

	public static function queueTimeBombWave(level:LevelEngine, col:Int, lane:Int, dir:Int, damage:Float, range:Float, faction:Int, source:Null<Entity>):Void {
		var st = getRuntimeState(level);
		st.bombWaves.push({
			col: col,
			lane: lane,
			dir: dir,
			damage: damage,
			range: range,
			faction: faction,
			source: source,
			delay: 2
		});
	}

	static function updateTimeBombWaves(level:LevelEngine, st:MountainRuntimeState):Void {
		var i = st.bombWaves.length - 1;
		while (i >= 0) {
			var w = st.bombWaves[i];
			w.delay--;
			if (w.delay <= 0) {
				st.bombWaves.splice(i, 1);
				var grid = level.getGrid(w.col, w.lane);
				if (grid != null) {
					var pos = level.getEntityGridPosition(w.col, w.lane);
					Ch7TimeBombBehaviour.explodeSingle(level, pos, w.range, w.damage, w.faction, w.source);
					var nextCol = w.col + w.dir;
					if (nextCol >= 0 && nextCol < level.maxColumnCount) {
						queueTimeBombWave(level, nextCol, w.lane, w.dir, w.damage, w.range, w.faction, w.source);
					}
				}
			}
			i--;
		}
	}

	static function updateBurningTiles(level:LevelEngine, st:MountainRuntimeState):Void {
		var i = st.burningTiles.length - 1;
		while (i >= 0) {
			var b = st.burningTiles[i];
			b.remainingTicks--;
			var pos = level.getEntityGridPosition(b.col, b.lane);
			for (other in level.entities) {
				if (other.removed || other.isDead || other.faction == b.faction || !EntityTypes.isEnemyType(other.type)) continue;
				if (other.getLane() == b.lane && Math.abs(other.position.x - pos.x) <= 44.0) {
					level.damageEntity(other, b.damagePerTick, DamageEffects.FIRE | DamageEffects.MUTE, b.source);
				}
			}
			if (b.remainingTicks <= 0) {
				st.burningTiles.splice(i, 1);
			}
			i--;
		}
	}
}

// =========================================================================
// 1. CHAPTER 7 CONTRAPTION BEHAVIOURS
// =========================================================================

/** Exact Maplewheel.cs + Maplewheel_Evoke.cs + WhirlwindAttackBuff.cs */
class MaplewheelBehaviour extends EntityBehaviour {
	static inline final ATTACK_MIN:Int = 40;
	static inline final ATTACK_MAX:Int = 45;
	public static inline final MAX_DAMAGE_UP:Float = 180.0;
	public static inline final MAX_SPIN_SPEED:Float = 5.0;
	public static inline final SPIN_FADE:Float = 1.0 / 6.0;
	public static inline final EVOKE_DMG_MULT:Float = 2.5;
	public static inline final EVOKE_INTERVAL:Int = 6; // 0.2s @ 30 TPS

	public function new() {
		super(NamespaceID.parse(VanillaIDs.MAPLEWHEEL));
	}

	override public function init(entity:Entity):Void {
		entity.setField("shootTimer", new FrameTimer(entity.rng.nextInt(ATTACK_MIN, ATTACK_MAX + 1)));
		entity.setNum("spinSpeed", 0.0);
		entity.setNum("whirlwindLeft", 0.0);
		entity.setNum("whirlwindTick", 0.0);
		entity.setNum("blownTick", 0.0);
	}

	override public function onEvoke(entity:Entity):Void {
		var count = 0;
		for (e in entity.level.entities) {
			if (!e.removed && !e.isDead && e.definition.id.full == VanillaIDs.MAPLEWHEEL && e.faction == entity.faction) {
				count++;
			}
		}
		if (count < 1) count = 1;
		entity.evoked = true;
		entity.setNum("whirlwindLeft", count);
		entity.setNum("whirlwindTick", EVOKE_INTERVAL);
		entity.setNum("whirlwindDmg", entity.getDamage() * EVOKE_DMG_MULT);
		entity.level.playSound("whirlwind_attack_start");
		entity.level.spawnEffect("evoke_ring", entity.position.x, entity.position.z, {radius: 120.0, color: 0xFF8844});
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead) return;

		// Wind synergy (Ship area or Gale Leaf artifact keeps wheel spinning!)
		var minSpin = (entity.level.areaId == VanillaIDs.AREA_SHIP || entity.level.equippedArtifacts.indexOf(VanillaIDs.ART_GALE_LEAF) >= 0) ? 1.0 : 0.0;
		var spin = Math.max(entity.getNum("spinSpeed", 0.0) - SPIN_FADE, minSpin);
		entity.setNum("spinSpeed", spin);

		// Evoke: WhirlwindAttackBuff strikes ALL enemies on lawn `count` times!
		var wwLeft = Std.int(entity.getNum("whirlwindLeft", 0));
		if (wwLeft > 0) {
			var wt = Std.int(entity.getNum("whirlwindTick", 0)) - 1;
			if (wt <= 0) {
				wwLeft--;
				entity.setNum("whirlwindLeft", wwLeft);
				entity.setNum("whirlwindTick", EVOKE_INTERVAL);
				var dmg = entity.getNum("whirlwindDmg", entity.getDamage() * EVOKE_DMG_MULT);
				var hitAny = false;
				for (other in entity.level.entities) {
					if (other.removed || other.isDead || !EntityTypes.isEnemyType(other.type) || !entity.isHostile(other)) continue;
					entity.level.damageEntity(other, dmg, DamageEffects.NONE, entity);
					entity.level.spawnEffect("scythe_slash", other.position.x, other.position.z, {radius: 42.0, color: 0xFFAA44});
					hitAny = true;
				}
				// Spin all Maplewheels on lawn
				for (mw in entity.level.entities) {
					if (!mw.removed && !mw.isDead && mw.definition.id.full == VanillaIDs.MAPLEWHEEL) {
						mw.setNum("spinSpeed", MAX_SPIN_SPEED);
					}
				}
				if (hitAny) {
					entity.level.playSound("whirlwind_attack");
					entity.level.screenShake(3, 5);
				}
				if (wwLeft <= 0) entity.evoked = false;
			} else {
				entity.setNum("whirlwindTick", wt);
			}
		}

		// Passive check: buff any friendly AirSlash passing across this Maplewheel!
		for (p in entity.level.entities) {
			if (p.removed || p.type != EntityTypes.PROJECTILE || !entity.isFriendly(p)) continue;
			if (p.definition.id.full != VanillaIDs.AIR_SLASH) continue;
			if (p.spawner == entity && p.ageTicks < 6) continue;
			if (Math.abs(p.position.x - entity.position.x) <= 26.0 && Math.abs(p.position.z - entity.position.z) <= 32.0) {
				var buffedKey = 'buffedBy_${entity.id}';
				if (!p.getBool(buffedKey, false)) {
					p.setBool(buffedKey, true);
					var curUp = p.getNum("airSlashBonus", 0.0);
					if (curUp < MAX_DAMAGE_UP) {
						var nextUp = Math.min(MAX_DAMAGE_UP, curUp + entity.getDamage());
						p.setNum("airSlashBonus", nextUp);
						p.properties.set("mvz2:damage", p.getDamage() + (nextUp - curUp));
					}
					entity.setNum("spinSpeed", MAX_SPIN_SPEED);
					entity.level.spawnVfx("muzzle_flash", entity.position.x, 32, entity.position.z, 0xFFCC66, 18);
				}
			}
		}

		// Normal lane shooting
		var timer:FrameTimer = entity.getField("shootTimer");
		if (timer == null) return;
		if (timer.runToExpired(entity.getAttackSpeed())) {
			if (hasEnemyInLane(entity)) {
				shootAirSlash(entity);
			}
			timer.resetTime(entity.rng.nextInt(ATTACK_MIN, ATTACK_MAX + 1));
		}
	}

	function hasEnemyInLane(entity:Entity):Bool {
		var lane = entity.getLane();
		for (e in entity.level.entities) {
			if (!e.canBeTargeted() || !EntityTypes.isEnemyType(e.type) || !entity.isHostile(e)) continue;
			if (e.definition.id.full == VanillaIDs.KRAKEN) {
				if (Math.abs(e.position.z - entity.position.z) <= e.size.z * 0.5 + 24.0) return true;
			}
			if (e.getLane() == lane && e.position.x >= entity.position.x - 10.0) return true;
		}
		return false;
	}

	public static function shootAirSlash(entity:Entity):Null<Entity> {
		var pos = entity.position.add(new Vec3(12, 30, 0));
		var slash = entity.level.spawn(VanillaIDs.AIR_SLASH, pos, entity);
		if (slash != null) {
			slash.faction = entity.faction;
			slash.velocity.set(15.0 * entity.getFacingX(), 0.0, 0.0);
			slash.properties.set("mvz2:damage", entity.getDamage());
			slash.properties.set("mvz2:gravity", 0.0);
			slash.properties.set("mvz2:friction", 0.0);
		}
		entity.setNum("spinSpeed", MAX_SPIN_SPEED);
		entity.shootAnimTicks = 12;
		entity.level.playSound("bow");
		return slash;
	}
}

/** Exact Ejector.cs + Ejector_Trigger.cs + Ejector_Evoke.cs */
class EjectorBehaviour extends EntityBehaviour {
	public static inline final MAX_HEIGHT:Float = 280.0;
	public static inline final COOLDOWN_TICKS:Int = 900; // 30s @ 30 TPS
	public static inline final LIGHT_GREEN:Int = 0;
	public static inline final LIGHT_YELLOW:Int = 1;
	public static inline final LIGHT_RED:Int = 2;

	public function new() {
		super(NamespaceID.parse(VanillaIDs.EJECTOR));
	}

	override public function init(entity:Entity):Void {
		entity.triggerReady = true;
		entity.triggerCooldown = 0;
		entity.setNum("light", LIGHT_GREEN);
		entity.onTriggerCallback = triggerEjector;
	}

	override public function update(entity:Entity):Void {
		Ch7Mountain.tickLevelSystems(entity.level);
		if (entity.isDead) return;
		var prevCd = entity.triggerCooldown;
		// Additional attackSpeed scaling on top of Entity's base decrement
		if (entity.triggerCooldown > 0 && entity.getAttackSpeed() > 1.0) {
			var extra = Std.int(Math.floor(entity.getAttackSpeed() - 1.0));
			entity.triggerCooldown = Std.int(Math.max(0, entity.triggerCooldown - extra));
			if (entity.triggerCooldown == 0) entity.triggerReady = true;
		}
		if (prevCd > 0 && entity.triggerCooldown == 0) {
			entity.level.playSound("hydraulic");
		}
		var light = if (entity.triggerCooldown <= 0) LIGHT_GREEN else if (entity.triggerCooldown <= 90) LIGHT_YELLOW else LIGHT_RED;
		entity.setNum("light", light);
	}

	override public function canEvoke(entity:Entity):Bool {
		var grid = entity.occupiedGrid != null ? entity.occupiedGrid : entity.level.getGrid(entity.getColumn(), entity.getLane());
		if ((grid == null || grid.getMainEntity() != null) && entity.triggerCooldown <= 0) return false;
		return true;
	}

	override public function onEvoke(entity:Entity):Void {
		entity.triggerCooldown = 0;
		entity.triggerReady = true;
		entity.setNum("light", LIGHT_GREEN);
		var grid = entity.occupiedGrid != null ? entity.occupiedGrid : entity.level.getGrid(entity.getColumn(), entity.getLane());
		if (grid != null && grid.getMainEntity() == null) {
			var tnt = entity.level.spawn(VanillaIDs.TNT, entity.position.clone(), entity);
			if (tnt != null) {
				grid.setEntity(tnt);
				entity.level.playSound("gun_reload");
			}
		}
	}

	public static function triggerEjector(ejector:Entity):Bool {
		if (ejector == null || ejector.removed || ejector.isDead) return false;
		if (ejector.triggerCooldown > 0) {
			ejector.level.playSound("buzzer");
			return false;
		}
		var grid = ejector.occupiedGrid != null ? ejector.occupiedGrid : ejector.level.getGrid(ejector.getColumn(), ejector.getLane());
		if (grid == null) {
			ejector.level.playSound("buzzer");
			return false;
		}
		var thrown = grid.getMainEntity();
		if (thrown == null || thrown == ejector) {
			ejector.level.playSound("buzzer");
			return false;
		}

		// Resolve target grid: explicit customData targetCol/targetLane, else best boss/enemy tile, else col+3
		var targetCol = Std.int(ejector.getNum("targetCol", -1));
		var targetLane = Std.int(ejector.getNum("targetLane", -1));
		var targetGrid:Null<LawnGrid> = (targetCol >= 0 && targetLane >= 0) ? ejector.level.getGrid(targetCol, targetLane) : null;
		if (targetGrid == null) {
			targetGrid = pickAutoTargetGrid(ejector);
		}
		if (targetGrid == null) {
			var fallbackCol = Std.int(Math.min(ejector.level.maxColumnCount - 1, ejector.getColumn() + 3));
			targetGrid = ejector.level.getGrid(fallbackCol, ejector.getLane());
		}
		if (targetGrid == null) return false;

		launchToGrid(ejector, thrown, targetGrid);
		ejector.triggerCooldown = COOLDOWN_TICKS;
		ejector.triggerReady = false;
		ejector.setNum("light", LIGHT_RED);
		return true;
	}

	public static function launchToGrid(ejector:Entity, thrown:Entity, targetGrid:LawnGrid):Void {
		var level = ejector.level;
		if (thrown.occupiedGrid != null) {
			thrown.occupiedGrid.clearEntity(thrown);
			thrown.occupiedGrid = null;
		}
		var start = thrown.position.clone();
		var end = level.getEntityGridPosition(targetGrid.column, targetGrid.lane);
		end.y = level.getGroundY(end.x, end.z);
		var g = 1.0;
		var peakY = Math.max(ejector.position.y + MAX_HEIGHT, Math.max(start.y, end.y) + 40.0);
		var vy = Math.sqrt(2.0 * g * Math.max(1.0, peakY - start.y));
		var tUp = vy / g;
		var tDown = Math.sqrt(2.0 * g * Math.max(1.0, peakY - end.y)) / g;
		var totalT = Math.max(1.0, tUp + tDown);
		thrown.velocity.set((end.x - start.x) / totalT, vy, (end.z - start.z) / totalT);

		var dmgMult = ejector.getDamage() / 100.0;
		Ch7Mountain.trackThrownContraption(level, thrown, ejector.faction, dmgMult);
		level.playSound("launch");
		level.spawnEffect("evoke_ring", ejector.position.x, ejector.position.z, {radius: 44.0, color: 0xFFCC44});
	}

	static function pickAutoTargetGrid(ejector:Entity):Null<LawnGrid> {
		var level = ejector.level;
		// Prefer exposed Kraken first!
		var kraken = Ch7Mountain.findActiveKraken(level);
		if (kraken != null && !kraken.isDead && !kraken.isInvincible) {
			return level.getGrid(kraken.getColumn(), kraken.getLane());
		}
		// Next, nearest hostile enemy in same lane, or any lane
		var best:Null<Entity> = null;
		var bestDist = 1e9;
		for (e in level.entities) {
			if (!e.canBeTargeted() || !EntityTypes.isEnemyType(e.type) || !ejector.isHostile(e)) continue;
			var d = ejector.position.distXZ(e.position) + (e.getLane() == ejector.getLane() ? 0.0 : 400.0);
			if (d < bestDist) {
				bestDist = d;
				best = e;
			}
		}
		if (best != null) {
			var c = Std.int(Math.max(0, Math.min(level.maxColumnCount - 1, best.getColumn())));
			var l = Std.int(Math.max(0, Math.min(level.maxLaneCount - 1, best.getLane())));
			return level.getGrid(c, l);
		}
		return null;
	}
}

/** Exact Teleporter.cs + Teleporter_Trigger.cs + Teleporter_Evoke.cs */
class TeleporterBehaviour extends EntityBehaviour {
	public function new() {
		super(NamespaceID.parse(VanillaIDs.TELEPORTER));
	}

	override public function init(entity:Entity):Void {
		entity.triggerReady = true;
		entity.onTriggerCallback = triggerTeleporter;
	}

	override public function canEvoke(entity:Entity):Bool {
		// Disabled in Primal Force (mountain_6 / primal_force) per Unity stages.xml!
		var sid = entity.level.stage != null ? entity.level.stage.id.full : "";
		if (sid == VanillaIDs.STAGE_MOUNTAIN_6 || sid == VanillaIDs.STAGE_PRIMAL_FORCE) return false;
		return true;
	}

	override public function onEvoke(entity:Entity):Void {
		// Exact Teleporter_Evoke.cs: teleports 3x3 default Teleporter Team (checkerboard of Furnaces, auto-LilyPad on water!)
		var level = entity.level;
		var centerCol = Std.int(entity.getNum("evokeCol", entity.getColumn()));
		var centerLane = Std.int(entity.getNum("evokeLane", entity.getLane()));
		var idx = 0;
		for (dy in -1...2) {
			for (dx in -1...2) {
				var curIdx = idx++;
				if (curIdx % 2 == 0) continue; // Exact CreateDefaultTeleporterTeam: 4 cardinal Furnaces!
				var c = centerCol + dx;
				var l = centerLane + dy;
				var grid = level.getGrid(c, l);
				if (grid == null) continue;
				if (grid.isWater && grid.getEntity(LawnGrid.LAYER_CARRIER) == null && level.getEntityDefinition(VanillaIDs.LILY_PAD) != null) {
					var lp = level.spawn(VanillaIDs.LILY_PAD, level.getEntityGridPosition(c, l), entity);
					if (lp != null) grid.setEntity(lp);
				}
				if (grid.getMainEntity() == null && level.getEntityDefinition(VanillaIDs.FURNACE) != null) {
					var f = level.spawn(VanillaIDs.FURNACE, level.getEntityGridPosition(c, l), entity);
					if (f != null) {
						grid.setEntity(f);
						level.spawnEffect("evoke_ring", f.position.x, f.position.z, {radius: 36.0, color: 0x44EEFF});
					}
				}
			}
		}
		level.playSound("teleport_up");
		level.playSound("chrono_sphere");
	}

	public static function triggerTeleporter(teleporter:Entity):Bool {
		if (teleporter == null || teleporter.removed || teleporter.isDead) return false;
		var level = teleporter.level;
		var myCol = Std.int(Math.max(0, Math.min(level.maxColumnCount - 1, teleporter.getColumn())));
		var myLane = Std.int(Math.max(0, Math.min(level.maxLaneCount - 1, teleporter.getLane())));
		var myGrid = level.getGrid(myCol, myLane);

		var tCol = Std.int(teleporter.getNum("targetCol", -1));
		var tLane = Std.int(teleporter.getNum("targetLane", -1));
		var targetGrid:Null<LawnGrid> = (tCol >= 0 && tLane >= 0) ? level.getGrid(tCol, tLane) : null;

		// Auto-pick another tile with a swappable contraption if no cursor target was provided
		if (targetGrid == null || targetGrid == myGrid) {
			for (g in level.grids) {
				if (g == myGrid) continue;
				var m = g.getMainEntity();
				if (m != null && m != teleporter && m.type == EntityTypes.PLANT && !m.properties.getBool("mvz2:no_teleporter", false)) {
					targetGrid = g;
					break;
				}
			}
		}
		if (targetGrid == null || myGrid == null) return false;

		var targetEnt = targetGrid.getMainEntity();
		myGrid.clearEntity(teleporter);
		if (targetEnt != null) targetGrid.clearEntity(targetEnt);

		// Swap positions & grid bindings cleanly
		var destPos = level.getEntityGridPosition(targetGrid.column, targetGrid.lane);
		destPos.y = level.getGroundY(destPos.x, destPos.z);
		teleporter.position.set(destPos.x, destPos.y, destPos.z);
		targetGrid.setEntity(teleporter);

		if (targetEnt != null && !targetEnt.removed && !targetEnt.isDead) {
			var srcPos = level.getEntityGridPosition(myGrid.column, myGrid.lane);
			srcPos.y = level.getGroundY(srcPos.x, srcPos.z);
			targetEnt.position.set(srcPos.x, srcPos.y, srcPos.z);
			myGrid.setEntity(targetEnt);
			level.spawnEffect("evoke_ring", srcPos.x, srcPos.z, {radius: 40.0, color: 0x44DDFF});
		}

		level.playSound("teleport_up");
		level.spawnEffect("evoke_ring", destPos.x, destPos.z, {radius: 40.0, color: 0x44DDFF});
		return true;
	}
}

/** Exact Onbashira.cs + Onbashira_Evoke.cs + ContraptionFallBuff.cs */
class OnbashiraBehaviour extends EntityBehaviour {
	public static inline final STARTING_HEIGHT:Float = 800.0;
	public static inline final STARTING_FALL_SPEED:Float = 50.0;
	public static inline final FALL_DMG_MULT:Float = 18.0;

	public function new() {
		super(NamespaceID.parse(VanillaIDs.ONBASHIRA));
	}

	override public function init(entity:Entity):Void {
		entity.position.y += STARTING_HEIGHT;
		entity.velocity.y -= STARTING_FALL_SPEED;
		entity.setBool("falling", true);
		entity.setField("fallHitIds", new Array<Int>());
	}

	override public function onEvoke(entity:Entity):Void {
		// Drops an entire column of Onbashiras across all lanes!
		var level = entity.level;
		var col = entity.getColumn();
		var maxL = level.maxLaneCount;
		for (lane in 0...maxL) {
			var grid = level.getGrid(col, lane);
			if (grid == null) continue;
			var pos = level.getEntityGridPosition(col, lane);
			var laneDist = Std.int(Math.min(lane, maxL - 1 - lane));
			pos.y += 400.0 + 400.0 * laneDist;
			var drop = level.spawn(VanillaIDs.ONBASHIRA, pos, entity);
			if (drop != null) {
				drop.faction = entity.faction;
			}
		}
		level.playSound("smash");
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead) return;
		if (entity.getBool("falling", false)) {
			var hitIds:Array<Int> = entity.getField("fallHitIds");
			if (hitIds == null) {
				hitIds = [];
				entity.setField("fallHitIds", hitIds);
			}
			var dmg = entity.getDamage() * FALL_DMG_MULT;
			for (other in entity.level.entities) {
				if (other == entity || other.removed || other.isDead || !entity.isHostile(other)) continue;
				if (!EntityTypes.isEnemyType(other.type)) continue;
				if (hitIds.indexOf(other.id) >= 0) continue;
				if (entity.overlapsXZ(other) && Math.abs(entity.position.y - other.position.y) <= 120.0) {
					hitIds.push(other.id);
					if (other.definition.id.full == VanillaIDs.KRAKEN) {
						KrakenBehaviour.onThrownContraptionHit(other, entity, dmg);
					} else {
						entity.level.damageEntity(other, dmg, DamageEffects.CRUSH, entity);
					}
				}
			}

			var floorY = entity.level.getGroundY(entity.position.x, entity.position.z);
			if (entity.position.y <= floorY + 1.0) {
				entity.position.y = floorY;
				entity.velocity.y = 0.0;
				entity.setBool("falling", false);
				var g = entity.level.getGrid(entity.getColumn(), entity.getLane());
				if (g != null) {
					var existing = g.getMainEntity();
					if (existing != null && existing != entity) {
						existing.die(new DeathInfo(entity, DamageEffects.CRUSH));
						existing.remove();
					}
					g.setEntity(entity);
				}
				if (Ch7Mountain.isWaterAt(entity.level, entity.position.x, entity.position.z)) {
					entity.level.playSound("splash_big");
					entity.level.spawnEffect("water_splash", entity.position.x, entity.position.z, {radius: 70.0});
				} else {
					entity.level.playSound("smash");
					entity.level.screenShake(10, 15);
					entity.level.spawnEffect("giant_slam", entity.position.x, entity.position.z, {radius: 80.0});
				}
			}
		}
	}
}

/** Exact CattailMKII.cs + CattailMKII_Carrier.cs + CattailMKII_Evoke.cs */
class Ch7CattailMKIIBehaviour extends EntityBehaviour {
	static inline final STATE_IDLE:Int = 0;
	static inline final STATE_SHOOT_1:Int = 1;
	static inline final STATE_SHOOT_2:Int = 2;
	static inline final IDLE_FRAMES:Int = 23;
	static inline final SHOOT_1_FRAMES:Int = 10;
	static inline final SHOOT_2_FRAMES:Int = 12;
	static inline final PRIOR_STRIKE_HEIGHT:Float = 40.0;

	public function new() {
		super(NamespaceID.parse(VanillaIDs.CAT_TL_MK_II));
	}

	override public function init(entity:Entity):Void {
		entity.isAquatic = true;
		entity.isCarrier = true;
		entity.isUpgrade = true;
		entity.upgradeBaseId = VanillaIDs.LILY_PAD;
		entity.setNum("catState", STATE_IDLE);
		entity.setField("stateTimer", new FrameTimer(IDLE_FRAMES));
	}

	override public function onEvoke(entity:Entity):Void {
		// Exact CattailMKII_Evoke: fires 9 bouncing explosive Meowmere projectiles radially!
		var count = 9;
		var dmg = entity.getDamage() * 4.0;
		var center = entity.position.add(new Vec3(0, 24, 0));
		for (i in 0...count) {
			var rad = (i * (360.0 / count)) * Math.PI / 180.0;
			var vx = Math.cos(rad) * 20.0;
			var vz = Math.sin(rad) * 20.0;
			var proj = entity.level.spawn(VanillaIDs.MEOWMERE_PROJECTILE, center, entity);
			if (proj != null) {
				proj.faction = entity.faction;
				proj.velocity.set(vx, 10.0, vz);
				proj.properties.set("mvz2:damage", dmg);
				proj.properties.set("mvz2:gravity", 1.0);
				proj.properties.set("mvz2:friction", 0.0);
			}
		}
		entity.level.playSound("meowmere");
		entity.level.spawnEffect("starshard_burst", center.x, center.z, {radius: 90.0, color: 0xFF88DD});
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead) return;

		// DestroyOutsideWaterBehaviour
		if (!Ch7Mountain.isWaterAt(entity.level, entity.position.x, entity.position.z)) {
			entity.die(new DeathInfo(entity, DamageEffects.MUTE));
			entity.remove();
			return;
		}

		var timer:FrameTimer = entity.getField("stateTimer");
		if (timer == null) {
			timer = new FrameTimer(IDLE_FRAMES);
			entity.setField("stateTimer", timer);
		}
		var st = Std.int(entity.getNum("catState", STATE_IDLE));
		var spd = entity.getAttackSpeed();

		switch (st) {
			case STATE_IDLE:
				if (timer.runToExpired(spd)) {
					var target = findBestTarget(entity);
					if (target != null) {
						entity.setField("lockedTarget", target);
						entity.setNum("catState", STATE_SHOOT_1);
						timer.resetTime(SHOOT_1_FRAMES);
					} else {
						timer.reset();
					}
				}
			case STATE_SHOOT_1:
				if (timer.runToExpired(spd)) {
					fireHomingSpike(entity);
					entity.setNum("catState", STATE_SHOOT_2);
					timer.resetTime(SHOOT_2_FRAMES);
				}
			case STATE_SHOOT_2:
				if (timer.runToExpired(spd)) {
					fireHomingSpike(entity);
					entity.setNum("catState", STATE_IDLE);
					timer.resetTime(IDLE_FRAMES);
				}
			default:
				entity.setNum("catState", STATE_IDLE);
		}
	}

	public static function findBestTarget(entity:Entity):Null<Entity> {
		var best:Null<Entity> = null;
		var bestScore = 1e12;
		for (other in entity.level.entities) {
			if (!other.canBeTargeted() || !EntityTypes.isEnemyType(other.type) || !entity.isHostile(other)) continue;
			var relY = other.position.y - other.groundY;
			var score = entity.position.distXZ(other.position);
			if (relY >= PRIOR_STRIKE_HEIGHT || other.isFlying) score -= 10000.0;
			if (score < bestScore) {
				bestScore = score;
				best = other;
			}
		}
		return best;
	}

	function fireHomingSpike(entity:Entity):Void {
		var target:Null<Entity> = entity.getField("lockedTarget");
		if (target == null || target.removed || target.isDead) {
			target = findBestTarget(entity);
			entity.setField("lockedTarget", target);
		}
		var pos = entity.position.add(new Vec3(-20 * entity.getFacingX(), 30, 0));
		var spike = entity.level.spawn(VanillaIDs.SPIKE, pos, entity);
		if (spike != null) {
			spike.faction = entity.faction;
			spike.properties.set("mvz2:damage", entity.getDamage());
			spike.properties.set("mvz2:gravity", 0.0);
			spike.properties.set("mvz2:friction", 0.0);
			spike.setBool("homing", true);
			spike.setNum("homingSpeed", 20.0);
			spike.setField("homingTarget", target);
			if (target != null) {
				var dx = target.position.x - pos.x;
				var dz = target.position.z - pos.z;
				var d = Math.max(1.0, Math.sqrt(dx * dx + dz * dz));
				spike.velocity.set((dx / d) * 20.0, 0.0, (dz / d) * 20.0);
			} else {
				spike.velocity.set(20.0 * entity.getFacingX(), 0.0, 0.0);
			}
		}
		entity.shootAnimTicks = 8;
		entity.level.playSound("bow");
	}
}

/** Exact Freezenser.cs: fires chilled arrows & evokes FrozenOrb! */
class FreezenserBehaviour extends EntityBehaviour {
	static inline final ATTACK_MIN:Int = 40;
	static inline final ATTACK_MAX:Int = 45;

	public function new() {
		super(NamespaceID.parse(VanillaIDs.FREEZENSER));
	}

	override public function init(entity:Entity):Void {
		entity.setField("shootTimer", new FrameTimer(entity.rng.nextInt(ATTACK_MIN, ATTACK_MAX + 1)));
	}

	override public function onEvoke(entity:Entity):Void {
		var pos = entity.position.add(new Vec3(25 * entity.getFacingX(), 30, 0));
		var orb = entity.level.spawn(VanillaIDs.FROZEN_ORB, pos, entity);
		if (orb != null) {
			orb.faction = entity.faction;
			orb.velocity.set(10.0 * entity.getFacingX(), 0.0, 0.0);
			orb.properties.set("mvz2:damage", entity.getDamage() * 10.0);
			orb.properties.set("mvz2:gravity", 0.0);
			orb.properties.set("mvz2:friction", 0.0);
			orb.timeout = 60;
		}
		entity.level.playSound("coldcast");
		entity.level.spawnEffect("ice_crystal", pos.x, pos.z, {radius: 64.0, color: 0x88EEFF});
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead) return;
		var timer:FrameTimer = entity.getField("shootTimer");
		if (timer == null) return;
		if (timer.runToExpired(entity.getAttackSpeed())) {
			if (hasEnemyInLane(entity)) {
				shootChilledArrow(entity);
			}
			timer.resetTime(entity.rng.nextInt(ATTACK_MIN, ATTACK_MAX + 1));
		}
	}

	function hasEnemyInLane(entity:Entity):Bool {
		var lane = entity.getLane();
		for (e in entity.level.entities) {
			if (!e.canBeTargeted() || !EntityTypes.isEnemyType(e.type) || !entity.isHostile(e)) continue;
			if (e.definition.id.full == VanillaIDs.KRAKEN) {
				if (Math.abs(e.position.z - entity.position.z) <= e.size.z * 0.5 + 24.0) return true;
			}
			if (e.getLane() == lane && e.position.x >= entity.position.x - 10.0) return true;
		}
		return false;
	}

	function shootChilledArrow(entity:Entity):Void {
		var pos = entity.position.add(new Vec3(25 * entity.getFacingX(), 30, 0));
		var arrow = entity.level.spawn(VanillaIDs.ARROW, pos, entity);
		if (arrow != null) {
			arrow.faction = entity.faction;
			arrow.velocity.set(10.0 * entity.getFacingX(), 0.0, 0.0);
			arrow.properties.set("mvz2:damage", entity.getDamage());
			arrow.properties.set("mvz2:gravity", 0.0);
			arrow.properties.set("mvz2:friction", 0.0);
			arrow.setBool("chilled", true);
		}
		entity.shootAnimTicks = 12;
		entity.level.playSound("snow");
	}
}

/** Exact Autotrap.cs + Autotrap_Evoke.cs */
class AutotrapBehaviour extends EntityBehaviour {
	public static inline final STATE_OPEN:Int = 0;
	public static inline final STATE_CLOSING:Int = 1;
	public static inline final STATE_CLOSED:Int = 2;
	public static inline final STATE_OPENING:Int = 3;

	public function new() {
		super(NamespaceID.parse(VanillaIDs.AUTOTRAP));
	}

	override public function init(entity:Entity):Void {
		entity.setNum("trapState", STATE_OPEN);
		entity.setField("stateTimer", new FrameTimer(2));
	}

	override public function onEvoke(entity:Entity):Void {
		var st = Std.int(entity.getNum("trapState", STATE_OPEN));
		if (st == STATE_CLOSED) {
			var target:Null<Entity> = entity.getField("trappedTarget");
			if (target != null && !target.removed && !target.isDead) {
				instakillTarget(entity, target);
			}
			chargedExplode(entity);
		} else {
			entity.evoked = true;
			entity.level.playSound("tesla_attack");
			entity.level.spawnEffect("lightning_chain", entity.position.x, entity.position.z, {radius: 60.0, color: 0x66EEFF});
		}
	}

	override public function postCollision(entity:Entity, other:Entity):Void {
		if (entity.isDead || entity.removed) return;
		if (Std.int(entity.getNum("trapState", STATE_OPEN)) != STATE_OPEN) return;
		if (!isValidTarget(entity, other)) return;
		startClosing(entity);
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead) return;
		var timer:FrameTimer = entity.getField("stateTimer");
		if (timer == null) {
			timer = new FrameTimer(2);
			entity.setField("stateTimer", timer);
		}
		var st = Std.int(entity.getNum("trapState", STATE_OPEN));
		switch (st) {
			case STATE_OPEN:
				// Also poll overlap in case enemy walked right onto tile
				var t = findTarget(entity);
				if (t != null) startClosing(entity);

			case STATE_CLOSING:
				if (timer.runToExpired()) {
					startClosed(entity, timer);
				}

			case STATE_CLOSED:
				var target:Null<Entity> = entity.getField("trappedTarget");
				if (target != null && !target.removed && !target.isDead) {
					target.position.x += (entity.position.x - target.position.x) * 0.5;
					target.position.z += (entity.position.z - target.position.z) * 0.5;
					target.velocity.set(0, 0, 0);
				}
				if (timer.runToExpired(entity.getAttackSpeed())) {
					if (target == null || target.removed || target.isDead || !isValidTarget(entity, target)) {
						startOpening(entity, timer);
					} else {
						var contDmg = entity.getDamage() * 0.05;
						entity.level.damageEntity(target, contDmg, DamageEffects.NONE, entity);
						timer.reset();
					}
				}

			case STATE_OPENING:
				if (timer.runToExpired()) {
					entity.setNum("trapState", STATE_OPEN);
				}
		}
	}

	function startClosing(entity:Entity):Void {
		entity.setNum("trapState", STATE_CLOSING);
		var timer:FrameTimer = entity.getField("stateTimer");
		if (timer != null) timer.resetTime(2);
		entity.level.playSound("trap_close");
	}

	function startClosed(entity:Entity, timer:FrameTimer):Void {
		var target = findTarget(entity);
		entity.setField("trappedTarget", target);
		if (target != null && !target.removed && !target.isDead) {
			if (entity.evoked) {
				instakillTarget(entity, target);
				chargedExplode(entity);
				entity.evoked = false;
			} else {
				entity.level.damageEntity(target, entity.getDamage() * 0.2, DamageEffects.NONE, entity);
			}
		}
		entity.setNum("trapState", STATE_CLOSED);
		timer.resetTime(15); // 0.5s continuous tearing interval
	}

	function startOpening(entity:Entity, timer:FrameTimer):Void {
		entity.setNum("trapState", STATE_OPENING);
		entity.setField("trappedTarget", null);
		timer.resetTime(2);
		entity.level.playSound("trap_open");
	}

	function findTarget(entity:Entity):Null<Entity> {
		for (other in entity.level.entities) {
			if (!isValidTarget(entity, other)) continue;
			if (entity.overlapsXZ(other)) return other;
		}
		return null;
	}

	function isValidTarget(trap:Entity, other:Entity):Bool {
		return other.canBeTargeted() && other.type == EntityTypes.ENEMY && trap.isHostile(other) && !other.isFlying;
	}

	function instakillTarget(trap:Entity, target:Entity):Void {
		if (!target.properties.getBool("mvz2:immune_instakill", false)) {
			target.die(new DeathInfo(trap, DamageEffects.EXPLOSION | DamageEffects.IGNORE_ARMOR));
			target.remove();
		} else {
			trap.level.damageEntity(target, 1800.0, DamageEffects.EXPLOSION | DamageEffects.IGNORE_ARMOR, trap);
		}
		trap.level.screenShake(10, 15);
		trap.level.spawnVfx("explosion", trap.position.x, trap.position.y + 16, trap.position.z, 0xFF6622, 40.0);
		trap.level.playSound("explosion1");
	}

	function chargedExplode(trap:Entity):Void {
		var radius = trap.getModFloat("mvz2:range", 200.0);
		var dmg = trap.getDamage() * 18.0;
		var center = trap.position;
		for (other in trap.level.entities) {
			if (other.removed || other.isDead || !EntityTypes.isEnemyType(other.type) || !trap.isHostile(other)) continue;
			if (center.distXZ(other.position) <= radius) {
				trap.level.damageEntity(other, dmg, Entity.DAMAGE_EFFECT_LIGHTNING | Entity.DAMAGE_EFFECT_STUNS_FRANKENSTEIN, trap);
			}
		}
		trap.level.playSound("thunder1");
		trap.level.spawnEffect("lightning_chain", center.x, center.z, {radius: radius, color: 0x66EEFF});
	}
}

/** Exact NestingTNT.cs + NestingTNT_Evoke.cs (handles Large -> Medium -> Small stages) */
class NestingTNTBehaviour extends EntityBehaviour {
	static inline final IGNITE_FUSE:Int = 15;

	public function new() {
		super(NamespaceID.parse(VanillaIDs.NESTING_TNT));
	}

	override public function init(entity:Entity):Void {
		entity.triggerReady = true;
		entity.setBool("ignited", false);
		entity.setNum("fuse", IGNITE_FUSE);
		entity.onTriggerCallback = triggerDetonate;
	}

	override public function onEvoke(entity:Entity):Void {
		spawnBlueprintPickup(entity, VanillaIDs.NESTING_TNT);
		entity.level.playSound("potion");
		entity.level.spawnEffect("evoke_ring", entity.position.x, entity.position.z, {radius: 48.0, color: 0xFF5533});
	}

	override public function postTakeDamage(entity:Entity, input:DamageInput, output:DamageOutput):Void {
		if (input.hasEffect(DamageEffects.FIRE) && entity.health <= 0 && !entity.isDead) {
			detonate(entity);
		}
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead) return;
		if (entity.getBool("ignited", false)) {
			var fuse = Std.int(entity.getNum("fuse", 0)) - 1;
			entity.setNum("fuse", fuse);
			entity.armProgress = 1.0 - (fuse / IGNITE_FUSE);
			if (fuse <= 0) {
				detonate(entity);
			}
		}
	}

	public static function triggerDetonate(entity:Entity):Bool {
		if (entity == null || entity.removed || entity.isDead) return false;
		detonate(entity);
		return true;
	}

	public static function detonate(entity:Entity):Void {
		if (entity.removed || entity.isDead) return;
		var level = entity.level;
		var center = entity.position.clone();
		var range = entity.getModFloat("mvz2:range", 120.0);
		var dmg = entity.getModFloat("mvz2:damage", 600.0);

		for (other in level.entities) {
			if (other.removed || other.isDead || !EntityTypes.isEnemyType(other.type) || !entity.isHostile(other)) continue;
			if (center.distXZ(other.position) <= range) {
				level.damageEntity(other, dmg, DamageEffects.EXPLOSION | DamageEffects.MUTE, entity);
				if (!other.isDead && other.type == EntityTypes.ENEMY) {
					other.velocity.y += 12.0;
				}
			}
		}

		level.playSound("explosion1");
		level.screenShake(10, 15);
		level.spawnVfx("explosion", center.x, center.y + 20, center.z, 0xFF6622, range);

		// Spawn next nested TNT stage blueprint pickup!
		var nextId = switch (entity.definition.id.full) {
			case VanillaIDs.NESTING_TNT: VanillaIDs.NESTING_TNT_MEDIUM;
			case VanillaIDs.NESTING_TNT_MEDIUM: VanillaIDs.NESTING_TNT_SMALL;
			default: "";
		};
		if (nextId.length > 0) {
			spawnBlueprintPickup(entity, nextId);
		}

		entity.die(new DeathInfo(entity, DamageEffects.EXPLOSION));
		entity.remove();
	}

	static function spawnBlueprintPickup(entity:Entity, contentId:String):Void {
		var bp = entity.level.spawn(VanillaIDs.BLUEPRINT_PICKUP, entity.position.add(new Vec3(0, 24, 0)), entity);
		if (bp != null) {
			bp.setStr("contentId", contentId);
			bp.velocity.set(entity.rng.nextRange(-2.5, 2.5), 6.5, 0.0);
		}
	}
}

/** Exact LoanSign.cs + LoanSign_Evoke.cs */
class LoanSignBehaviour extends EntityBehaviour {
	public static inline final LEND_COUNT:Int = 2;
	public static inline final MAX_REPAY_COUNT:Int = 2;
	public static inline final MAX_CREAKING_TICKS:Int = 3600; // 120s
	public static inline final MIN_CREAKING_TICKS:Int = 450; // 15s

	public function new() {
		super(NamespaceID.parse(VanillaIDs.LOAN_SIGN));
	}

	override public function init(entity:Entity):Void {
		entity.setNum("repaidCount", 0);
		entity.setNum("curMaxTicks", MAX_CREAKING_TICKS);
		entity.setField("creakingTimer", new FrameTimer(MAX_CREAKING_TICKS));

		// Immediately lends 2 Starshards!
		for (i in 0...LEND_COUNT) {
			var ss = entity.level.spawn(VanillaIDs.STARSHARD, entity.position.add(new Vec3((i - 0.5) * 18.0, 24.0, 0)), entity);
			if (ss != null) {
				ss.velocity.set(entity.rng.nextRange(-2.0, 2.0), 6.0, 0.0);
			}
		}
		entity.level.spawnEffect("starshard_burst", entity.position.x, entity.position.z, {radius: 48.0, color: 0xFFDD44});
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead) return;
		var timer:FrameTimer = entity.getField("creakingTimer");
		if (timer == null) return;
		if (entity.level.countAliveEnemies() > 0 || entity.level.currentWave > 0) {
			if (timer.runToExpired()) {
				var curMax = entity.getNum("curMaxTicks", MAX_CREAKING_TICKS);
				var nextMax = Std.int(Math.max(MIN_CREAKING_TICKS, Math.min(MAX_CREAKING_TICKS, curMax * 0.5)));
				entity.setNum("curMaxTicks", nextMax);
				timer.resetTime(nextMax);
				var lane = entity.rng.nextInt(0, entity.level.maxLaneCount);
				spawnCreaking(entity, lane);
			}
		}
	}

	override public function onEvoke(entity:Entity):Void {
		var repaid = Std.int(entity.getNum("repaidCount", 0)) + 1;
		entity.setNum("repaidCount", repaid);
		entity.setNum("curMaxTicks", MAX_CREAKING_TICKS);
		var timer:FrameTimer = entity.getField("creakingTimer");
		if (timer != null) timer.resetTime(MAX_CREAKING_TICKS);

		// Banish all Creakings spawned by this LoanSign!
		for (e in entity.level.entities) {
			if (!e.removed && !e.isDead && e.definition.id.full == VanillaIDs.CREAKING && e.spawner == entity) {
				CreakingBehaviour.disappear(e);
			}
		}

		if (repaid >= MAX_REPAY_COUNT) {
			entity.level.spawnEffect("evoke_ring", entity.position.x, entity.position.z, {radius: 56.0, color: 0x88FFAA});
			entity.remove();
		}
	}

	override public function postDeath(entity:Entity, info:DeathInfo):Void {
		var repaid = Std.int(entity.getNum("repaidCount", 0));
		if (repaid < MAX_REPAY_COUNT) {
			for (lane in 0...entity.level.maxLaneCount) {
				spawnCreaking(entity, lane);
			}
		}
	}

	public static function spawnCreaking(source:Entity, lane:Int):Null<Entity> {
		var level = source.level;
		if (level.getEntityDefinition(VanillaIDs.CREAKING) == null) return null;
		var x = level.area != null ? level.area.enemySpawnX : 1080.0;
		var z = level.getEntityLaneZ(lane);
		var y = level.getGroundY(x, z);
		var crk = level.spawn(VanillaIDs.CREAKING, new Vec3(x, y, z), source);
		level.playSound("creaking_spawn");
		level.spawnEffect("nightmare_portal", x, z, {radius: 44.0, color: 0xFF7722});
		return crk;
	}
}

/** Exact TimeBomb.cs + TimeBombExplosionBuff.cs */
class Ch7TimeBombBehaviour extends EntityBehaviour {
	public static inline final EXPLOSION_TICKS:Int = 300; // 10s @ 30 TPS

	public function new() {
		super(NamespaceID.parse(VanillaIDs.TIME_BOMB));
	}

	override public function init(entity:Entity):Void {
		entity.setField("explosionTimer", new FrameTimer(EXPLOSION_TICKS));
	}

	override public function canEvoke(entity:Entity):Bool return false;

	override public function update(entity:Entity):Void {
		Ch7Mountain.tickLevelSystems(entity.level);
		if (entity.isDead || entity.removed) return;
		var timer:FrameTimer = entity.getField("explosionTimer");
		if (timer == null) return;
		timer.run();
		if (timer.passedInterval(30)) {
			entity.level.playSound("time_bomb_tick");
		}
		if (timer.frame == 40 || timer.frame == 20) {
			entity.level.playSound("parabot_tick");
		}
		entity.armProgress = timer.getProgress();
		if (timer.expired) {
			detonate(entity);
		}
	}

	override public function postTakeDamage(entity:Entity, input:DamageInput, output:DamageOutput):Void {
		if (input.hasEffect(DamageEffects.FIRE) && entity.health <= 0 && !entity.isDead) {
			detonate(entity);
		}
	}

	public static function detonate(entity:Entity):Void {
		if (entity.removed || entity.isDead) return;
		var level = entity.level;
		var pos = entity.position.clone();
		var range = entity.getModFloat("mvz2:range", 30.0);
		var dmg = entity.getModFloat("mvz2:damage", 18000.0);
		var fac = entity.faction;
		var col = entity.getColumn();
		var lane = entity.getLane();

		explodeSingle(level, pos, range, dmg, fac, entity);
		if (col - 1 >= 0) Ch7Mountain.queueTimeBombWave(level, col - 1, lane, -1, dmg, range, fac, entity);
		if (col + 1 < level.maxColumnCount) Ch7Mountain.queueTimeBombWave(level, col + 1, lane, 1, dmg, range, fac, entity);

		level.playSound("time_bomb_explosion");
		level.screenShake(10, 15);
		entity.die(new DeathInfo(entity, DamageEffects.EXPLOSION));
		entity.remove();
	}

	public static function explodeSingle(level:LevelEngine, pos:Vec3, range:Float, dmg:Float, faction:Int, source:Null<Entity>):Void {
		var hitR = Math.max(48.0, range + 24.0);
		for (other in level.entities) {
			if (other.removed || other.isDead || other == source) continue;
			if (other.faction == faction) continue;
			if (other.type != EntityTypes.PLANT && !EntityTypes.isEnemyType(other.type) && other.type != EntityTypes.OBSTACLE) continue;
			if (pos.distXZ(other.position) <= hitR) {
				level.damageEntity(other, dmg, DamageEffects.EXPLOSION | DamageEffects.MUTE, source);
			}
		}
		level.spawnVfx("explosion", pos.x, pos.y + 18, pos.z, 0xFF6622, range * 2.0);
	}
}

/** Exact GiantStone.cs + GiantIce + GiantMagmaBlock (Primal Force & Kraken ammo blocks) */
class GiantBlockBehaviour extends EntityBehaviour {
	public function new() {
		super(NamespaceID.parse(VanillaIDs.GIANT_STONE));
	}

	override public function canEvoke(entity:Entity):Bool return false;

	override public function init(entity:Entity):Void {
		if (entity.position.y > entity.groundY + 10.0) {
			entity.setBool("falling", true);
			entity.setField("fallHitIds", new Array<Int>());
		}
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead) return;
		if (entity.getBool("falling", false)) {
			var hitIds:Array<Int> = entity.getField("fallHitIds");
			if (hitIds == null) {
				hitIds = [];
				entity.setField("fallHitIds", hitIds);
			}
			for (other in entity.level.entities) {
				if (other == entity || other.removed || other.isDead || !entity.isHostile(other) || !EntityTypes.isEnemyType(other.type)) continue;
				if (hitIds.indexOf(other.id) >= 0) continue;
				if (entity.overlapsXZ(other) && Math.abs(entity.position.y - other.position.y) <= 80.0) {
					hitIds.push(other.id);
					entity.level.damageEntity(other, entity.getDamage() * 18.0, DamageEffects.CRUSH, entity);
				}
			}
			var floorY = entity.level.getGroundY(entity.position.x, entity.position.z);
			if (entity.position.y <= floorY + 1.0) {
				entity.position.y = floorY;
				entity.velocity.y = 0.0;
				entity.setBool("falling", false);
				var g = entity.level.getGrid(entity.getColumn(), entity.getLane());
				if (g != null && g.getMainEntity() == null) g.setEntity(entity);
				if (Ch7Mountain.isWaterAt(entity.level, entity.position.x, entity.position.z)) {
					entity.level.playSound("splash_big");
					entity.level.spawnEffect("water_splash", entity.position.x, entity.position.z, {radius: 64.0});
				} else {
					entity.level.playSound("giant_stone_land");
					entity.level.screenShake(3, 5);
				}
			}
		}
	}

	override public function postTakeDamage(entity:Entity, input:DamageInput, output:DamageOutput):Void {
		// Frost / Fire melee contact aura for GiantIce & GiantMagmaBlock
		if (input.source != null && !input.source.removed && !input.source.isDead && entity.isHostile(input.source)) {
			if (entity.definition.id.full == VanillaIDs.GIANT_ICE && input.hasEffect(DamageEffects.ENEMY_MELEE)) {
				input.source.applyChill(120);
			} else if (entity.definition.id.full == VanillaIDs.GIANT_MAGMA_BLOCK && input.hasEffect(DamageEffects.ENEMY_MELEE)) {
				entity.level.damageEntity(input.source, 2.0, DamageEffects.FIRE | DamageEffects.MUTE, entity);
			}
		}
	}

	override public function postDeath(entity:Entity, info:DeathInfo):Void {
		if (entity.definition.id.full == VanillaIDs.GIANT_ICE) {
			Ch7Mountain.triggerIceShatter(entity.level, entity, entity.faction, 1.0);
		} else if (entity.definition.id.full == VanillaIDs.GIANT_MAGMA_BLOCK) {
			Ch7Mountain.triggerMagmaLand(entity.level, entity, entity.faction, 1.0);
		}
	}
}

// =========================================================================
// 2. CHAPTER 7 ENEMY BEHAVIOURS
// =========================================================================

/** Aquatic Drowned common swimmer + Mountain river current drift helper */
class DrownedBehaviour extends EntityBehaviour {
	public function new(id:String = VanillaIDs.DROWNED) {
		super(NamespaceID.parse(id));
	}

	override public function init(entity:Entity):Void {
		entity.isAquatic = true;
		entity.setBool("inWater", false);
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead) return;
		var inW = Ch7Mountain.isWaterAt(entity.level, entity.position.x, entity.position.z) && entity.position.y <= entity.groundY + 2.0;
		var wasInW = entity.getBool("inWater", false);
		if (inW != wasInW) {
			entity.setBool("inWater", inW);
			entity.level.spawnEffect("water_splash", entity.position.x, entity.position.z, {radius: 36.0});
			entity.level.playSound(inW ? "splash_big" : "water");
		}
		// Subtle river flow drift on Mountain water lanes (amplified during Kraken Whirlpool / Drainage surges!)
		if (inW && entity.level.areaId == VanillaIDs.AREA_MOUNTAIN && entity.meleeTarget == null) {
			var flow = Ch7Mountain.getWaterFlowVelocityX(entity.level);
			// Only apply flow surge delta beyond calm baseline so Drowneds always advance steadily
			var surgeDelta = flow - AreaMechanics.MOUNTAIN_WATER_FLOW_X;
			if (Math.abs(surgeDelta) > 0.5) {
				entity.position.x += surgeDelta * 0.04;
			}
		}
	}
}

/** Exact HookshotDrowned.cs + HookshotUserBuff.cs */
class HookshotDrownedBehaviour extends DrownedBehaviour {
	static inline final COOLDOWN_TICKS:Int = 300; // 10s
	static inline final DETECT_TICKS:Int = 30; // 1s
	public static inline final HOOKSHOT_SPEED:Float = 10.0;

	public function new() {
		super(VanillaIDs.HOOKSHOT_DROWNED);
	}

	override public function init(entity:Entity):Void {
		super.init(entity);
		entity.setBool("hasHookshot", true);
		entity.setField("hookTimer", new FrameTimer(90)); // First hook ready early
	}

	override public function update(entity:Entity):Void {
		super.update(entity);
		if (entity.isDead || !entity.getBool("hasHookshot", true)) return;
		if (entity.state != Entity.STATE_WALK) return;

		// Wait while an active hookshot projectile is out
		var activeHook:Null<Entity> = entity.getField("activeHook");
		if (activeHook != null && !activeHook.removed) return;

		var timer:FrameTimer = entity.getField("hookTimer");
		if (timer == null) return;
		if (timer.runToExpired(entity.getAttackSpeed())) {
			var target = findHookTarget(entity);
			if (target != null) {
				fireHookshot(entity, target);
				timer.resetTime(COOLDOWN_TICKS);
			} else {
				timer.resetTime(DETECT_TICKS);
			}
		}
	}

	function findHookTarget(entity:Entity):Null<Entity> {
		var lane = entity.getLane();
		var dir = entity.getFacingX();
		var best:Null<Entity> = null;
		var bestDist = 1e9;
		for (other in entity.level.entities) {
			if (!other.canBeTargeted() || !entity.isHostile(other)) continue;
			if (other.type != EntityTypes.PLANT && other.type != EntityTypes.OBSTACLE) continue;
			if (other.properties.getBool("mvz2:isFloor", false)) continue;
			if (other.getLane() != lane) continue;
			var dx = (other.position.x - entity.position.x) * dir;
			if (dx <= 20.0) continue;
			if (dx < bestDist) {
				bestDist = dx;
				best = other;
			}
		}
		return best;
	}

	function fireHookshot(entity:Entity, target:Entity):Void {
		var origin = entity.position.add(new Vec3(32.0 * entity.getFacingX(), 48.0, 0.0));
		var hook = entity.level.spawn(VanillaIDs.HOOKSHOT, origin, entity);
		if (hook != null) {
			hook.faction = entity.faction;
			var dx = target.position.x - origin.x;
			var dz = target.position.z - origin.z;
			var d = Math.max(1.0, Math.sqrt(dx * dx + dz * dz));
			hook.velocity.set((dx / d) * HOOKSHOT_SPEED, 0.0, (dz / d) * HOOKSHOT_SPEED);
			hook.setField("owner", entity);
			hook.setField("lockedTarget", target);
			entity.setField("activeHook", hook);
			entity.level.playSound("hookshot_set");
		}
	}
}

/** Exact BubbleGunGurgle.cs + BubbleGunUserBuff.cs */
class BubbleGunGurgleBehaviour extends DrownedBehaviour {
	static inline final FIRE_COOLDOWN:Int = 180; // 6s

	public function new() {
		super(VanillaIDs.BUBBLE_GUN_GURGLE);
	}

	override public function init(entity:Entity):Void {
		super.init(entity);
		entity.setBool("hasBubbleGun", true);
		entity.setField("bubbleTimer", new FrameTimer(90));
	}

	override public function update(entity:Entity):Void {
		super.update(entity);
		if (entity.isDead || !entity.getBool("hasBubbleGun", true)) return;
		if (entity.state != Entity.STATE_WALK) return;

		var timer:FrameTimer = entity.getField("bubbleTimer");
		if (timer != null && timer.runToExpired(entity.getAttackSpeed())) {
			timer.resetTime(FIRE_COOLDOWN);
			var spawnPos = entity.position.add(new Vec3(30.0 * entity.getFacingX(), 20.0, 0.0));
			var bubble = entity.level.spawn(VanillaIDs.BUBBLE, spawnPos, entity);
			if (bubble != null) {
				bubble.faction = entity.faction;
				bubble.faceLeft = entity.faceLeft;
				bubble.velocity.set(entity.getFacingX() * 2.0, 0.0, 0.0);
				entity.level.playSound("bubble_spawn");
			}
		}
	}
}

/** Exact Bubble.cs + Bubble_Carry.cs */
class BubbleBehaviour extends EntityBehaviour {
	static inline final TARGET_HEIGHT:Float = 20.0;
	static inline final SLOW_RADIUS:Float = 80.0;
	static inline final SLOW_TICKS:Int = 300; // 10s

	public function new() {
		super(NamespaceID.parse(VanillaIDs.BUBBLE));
	}

	override public function init(entity:Entity):Void {
		entity.isFlying = true;
		entity.properties.set("mvz2:gravity", 0.0);
		if (entity.timeout <= 0) entity.timeout = 300;
		entity.position.y = Math.max(entity.position.y, TARGET_HEIGHT);
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead) {
			entity.remove();
			return;
		}
		// Pop immediately if chilled/frozen -> chill all nearby friendly enemies for 10s!
		if (entity.chilledTicks > 0 || entity.frozenTicks > 0) {
			entity.setBool("frostedPop", true);
			entity.die(new DeathInfo(entity, DamageEffects.NONE));
			entity.remove();
			return;
		}

		// Float smoothly at y = 20 & move forward
		entity.position.y += (TARGET_HEIGHT - entity.position.y) * 0.2;
		entity.velocity.x = entity.getFacingX() * entity.getSpeed() * EnemyCoreBehaviour.WALK_SPEED_FACTOR;

		// Carry attached enemy or pick up a friendly light enemy
		var carried:Null<Entity> = entity.getField("carriedEnemy");
		if (carried != null && !carried.removed && !carried.isDead) {
			carried.position.set(entity.position.x, entity.position.y + 8.0, entity.position.z);
			carried.velocity.set(0, 0, 0);
			carried.meleeTarget = null;
		} else {
			entity.setField("carriedEnemy", null);
			for (other in entity.level.entities) {
				if (other == entity || other.removed || other.isDead) continue;
				if (other.type != EntityTypes.ENEMY || !entity.isFriendly(other)) continue;
				if (other.definition.id.full == VanillaIDs.BUBBLE) continue;
				if (other.properties.getBool("mvz2:cannot_be_carried_by_other_enemy", false)) continue;
				if (other.properties.getFloat("mvz2:mass", 0.0) > 0.0) continue;
				if (entity.overlapsXZ(other)) {
					entity.setField("carriedEnemy", other);
					break;
				}
			}
		}

		// Remove if leaving left edge (harmless!)
		if (entity.position.x < entity.level.gridLeftX - 80.0 || entity.position.x > entity.level.area.enemySpawnX + 120.0) {
			entity.remove();
		}
	}

	override public function postDeath(entity:Entity, info:DeathInfo):Void {
		entity.setField("carriedEnemy", null);
		entity.level.playSound("bubble_death");
		entity.level.spawnEffect("water_splash", entity.position.x, entity.position.z, {radius: 40.0, color: 0x66CCFF});
		if (entity.getBool("frostedPop", false)) {
			entity.level.playSound("glass_break1");
			entity.level.spawnEffect("ice_crystal", entity.position.x, entity.position.z, {radius: SLOW_RADIUS, color: 0x88EEFF});
			for (other in entity.level.entities) {
				if (other == entity || other.removed || other.isDead) continue;
				if (other.type == EntityTypes.ENEMY && entity.isFriendly(other) && entity.position.distXZ(other.position) <= SLOW_RADIUS) {
					other.applyChill(SLOW_TICKS);
				}
			}
		}
		entity.remove();
	}
}

/** Exact AxolotlSuit.cs + AxolotlSuit_VehicleCrush.cs + AxolotlSuit_DeathEffects.cs */
class AxolotlSuitBehaviour extends EntityBehaviour {
	static inline final ENTER_TICKS:Int = 15; // 0.5s

	public function new() {
		super(NamespaceID.parse(VanillaIDs.AXOLOTL_SUIT));
	}

	override public function init(entity:Entity):Void {
		entity.isAquatic = true;
		if (!entity.customData.exists("empty")) entity.setBool("empty", false);
		if (!entity.customData.exists("pilotHpRatio")) entity.setNum("pilotHpRatio", 1.0);
		entity.setBool("beingEntered", false);
		entity.setNum("enterTicks", 0);
		if (!entity.getBool("empty", false)) {
			entity.level.playSound("axolotl_suit_appear");
		}
		if (entity.position.y > entity.groundY + 10.0) {
			entity.setBool("skyDrop", true);
		}
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead) {
			entity.remove();
			return;
		}
		// Immune to slow/chill per entities.xml
		if (entity.chilledTicks > 0) entity.chilledTicks = 0;

		// Detect sky drop impact
		if (entity.getBool("skyDrop", false) && entity.position.y <= entity.groundY + 1.0) {
			entity.setBool("skyDrop", false);
			entity.level.screenShake(3, 10);
			entity.level.playSound("axolotl_suit_smash");
			entity.level.spawnEffect("giant_slam", entity.position.x, entity.position.z, {radius: 64.0});
		}

		// Being entered animation pause
		if (entity.getBool("beingEntered", false)) {
			var t = Std.int(entity.getNum("enterTicks", ENTER_TICKS)) - 1;
			entity.setNum("enterTicks", t);
			entity.velocity.x = 0.0;
			if (t <= 0) entity.setBool("beingEntered", false);
			return;
		}

		// Empty suit stands still waiting for a pilot
		if (entity.getBool("empty", false)) {
			entity.velocity.x = 0.0;
			entity.state = Entity.STATE_IDLE;
			return;
		}

		// Piloted suit marches relentlessly and crushes contraptions!
		entity.state = Entity.STATE_WALK;
		entity.velocity.x = entity.getFacingX() * entity.getSpeed() * EnemyCoreBehaviour.WALK_SPEED_FACTOR;
	}

	override public function postCollision(entity:Entity, other:Entity):Void {
		if (entity.isDead || other.isDead || other.removed) return;
		if (!entity.isHostile(other)) return;
		if (other.type != EntityTypes.PLANT && other.type != EntityTypes.OBSTACLE) return;
		if (entity.getBool("empty", false)) return;
		if (other.isInvincible) return;

		// Vehicle crush! (Spikes / SpikeBlock / DiamondSpikes puncture suit & deal heavy damage back)
		var oid = other.definition.id.full;
		if (oid == VanillaIDs.SPIKE_BLOCK || oid == VanillaIDs.DIAMOND_SPIKES) {
			entity.level.damageEntity(entity, oid == VanillaIDs.DIAMOND_SPIKES ? 600.0 : 300.0, DamageEffects.CRUSH, other);
			other.takeDamage(new DamageInput(150.0, DamageEffects.CRUSH, entity));
			return;
		}
		other.takeDamage(new DamageInput(1000000.0, DamageEffects.CRUSH | DamageEffects.IGNORE_ARMOR, entity));
		entity.level.playSound("axolotl_suit_smash");
	}

	override public function postDeath(entity:Entity, info:DeathInfo):Void {
		entity.level.enemiesKilled++;
		entity.level.playSound("large_explosion");
		entity.level.spawnVfx("explosion", entity.position.x, entity.position.y + 40, entity.position.z, 0xFF8833, 64.0);

		if (!entity.getBool("empty", false) && (info.effects & DamageEffects.CRUSH) == 0) {
			var pilotPos = entity.position.add(new Vec3(0, 32, 0));
			var pilot = entity.level.spawn(VanillaIDs.AXOLOTL_SUIT_PILOT, pilotPos, entity);
			if (pilot != null) {
				pilot.faction = entity.faction;
				pilot.faceLeft = entity.faceLeft;
				pilot.velocity.set(-entity.getFacingX() * 8.0, 6.0, 0.0);
				var ratio = Math.max(0.1, Math.min(1.0, entity.getNum("pilotHpRatio", 1.0)));
				pilot.health = pilot.maxHealth * ratio;
			}
		}
		entity.remove();
	}
}

/** Exact AxolotlSuitPilot.cs */
class AxolotlSuitPilotBehaviour extends DrownedBehaviour {
	static inline final RECALL_TICKS:Int = 300; // 10s
	static inline final CAST_TICKS:Int = 30; // 1s

	public function new() {
		super(VanillaIDs.AXOLOTL_SUIT_PILOT);
	}

	override public function init(entity:Entity):Void {
		super.init(entity);
		entity.setBool("hasRemote", true);
		entity.setBool("casting", false);
		entity.setField("recallTimer", new FrameTimer(RECALL_TICKS));
	}

	override public function update(entity:Entity):Void {
		super.update(entity);
		if (entity.isDead) return;

		var timer:FrameTimer = entity.getField("recallTimer");
		if (timer == null) return;

		if (entity.getBool("casting", false)) {
			entity.velocity.x = 0.0;
			if (timer.runToExpired()) {
				entity.setBool("casting", false);
				timer.resetTime(RECALL_TICKS);
			}
			return;
		}

		// Board any nearby empty friendly AxolotlSuit!
		for (other in entity.level.entities) {
			if (other.removed || other.isDead || other.definition.id.full != VanillaIDs.AXOLOTL_SUIT) continue;
			if (!entity.isFriendly(other) || !other.getBool("empty", false)) continue;
			if (other.position.y > other.groundY + 12.0) continue;
			if (entity.position.distXZ(other.position) <= 56.0) {
				other.setBool("empty", false);
				other.setBool("beingEntered", true);
				other.setNum("enterTicks", 15);
				other.setNum("pilotHpRatio", entity.maxHealth > 0 ? entity.health / entity.maxHealth : 1.0);
				entity.level.playSound("axolotl_suit_enter");
				entity.level.playSound("axolotl_suit_appear");
				entity.remove();
				return;
			}
		}

		// Otherwise call down an empty AxolotlSuit from the sky!
		if (entity.getBool("hasRemote", true) && timer.runToExpired(entity.getAttackSpeed())) {
			entity.setBool("casting", true);
			timer.resetTime(CAST_TICKS);
			entity.level.playSound("summon_axolotl_suit");
			var dropPos = new Vec3(entity.position.x + entity.getFacingX() * 16.0, 800.0, entity.position.z);
			var suit = entity.level.spawn(VanillaIDs.AXOLOTL_SUIT, dropPos, entity);
			if (suit != null) {
				suit.faction = entity.faction;
				suit.faceLeft = entity.faceLeft;
				suit.setBool("empty", true);
				suit.setBool("skyDrop", true);
			}
		}
	}
}

/** Exact Creaking.cs: LoanSign debt collector — immune to regular attacks, vulnerable only to Carts / Loan repayment */
class CreakingBehaviour extends EntityBehaviour {
	public function new() {
		super(NamespaceID.parse(VanillaIDs.CREAKING));
	}

	override public function init(entity:Entity):Void {
		entity.isAquatic = true;
		entity.level.playSound("creaking_activate");
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead) {
			entity.remove();
			return;
		}
		if (entity.chilledTicks > 0) entity.chilledTicks = 0;
		if (entity.frozenTicks > 0) entity.frozenTicks = 0;
	}

	override public function postTakeDamage(entity:Entity, input:DamageInput, output:DamageOutput):Void {
		// Exact Creaking.PreTakeDamage: only self-damage or CARTs can harm Creaking!
		var allowed = (input.source == entity) || (input.source != null && input.source.type == EntityTypes.CART) || input.hasEffect(DamageEffects.CRUSH);
		if (!allowed && output.bodyDamage > 0) {
			entity.health = Math.min(entity.maxHealth, entity.health + output.bodyDamage);
			output.bodyDamage = 0;
			output.fatal = false;
		}
	}

	public static function disappear(entity:Entity):Void {
		if (entity == null || entity.removed) return;
		entity.level.playSound("creaking_death");
		entity.level.spawnVfx("fragment", entity.position.x, entity.position.y + 48, entity.position.z, 0x886644, 36);
		entity.remove();
	}
}

/** Exact Zombinator.cs: 3-phase Terminator Zombie (200 flesh -> 400 metal 2x -> 600 metal 4x!) */
class ZombinatorBehaviour extends EntityBehaviour {
	public static inline final PHASE_1:Int = 0;
	public static inline final PHASE_2:Int = 1;
	public static inline final PHASE_3:Int = 2;

	public function new() {
		super(NamespaceID.parse(VanillaIDs.ZOMBINATOR));
	}

	override public function init(entity:Entity):Void {
		switchPhase(entity, PHASE_1);
	}

	override public function postTakeDamage(entity:Entity, input:DamageInput, output:DamageOutput):Void {
		if (entity.health > 0 || entity.isDead) return;
		// Carts / crush bypass revival!
		if (input.hasEffect(DamageEffects.CRUSH)) return;
		var phase = Std.int(entity.getNum("phase", PHASE_1));
		if (phase < PHASE_3) {
			switchPhase(entity, phase + 1);
			entity.health = entity.maxHealth;
			output.fatal = false;
			entity.level.playSound("large_explosion");
			entity.level.spawnVfx("explosion", entity.position.x, entity.position.y + 36, entity.position.z, 0xFF5522, 40.0);
		}
	}

	override public function postDeath(entity:Entity, info:DeathInfo):Void {
		entity.level.playSound("large_explosion");
		entity.level.spawnVfx("explosion", entity.position.x, entity.position.y + 36, entity.position.z, 0xFF5522, 40.0);
		entity.remove();
	}

	public static function switchPhase(entity:Entity, phase:Int):Void {
		entity.setNum("phase", phase);
		switch (phase) {
			case PHASE_1:
				entity.maxHealth = 200.0;
				entity.health = 200.0;
				entity.properties.set("mvz2:speed", 1.0);
				entity.properties.set("mvz2:shell", NamespaceID.parse("mvz2:flesh"));
				entity.properties.set("mvz2:undead", true);
			case PHASE_2:
				entity.maxHealth = 400.0;
				entity.properties.set("mvz2:speed", 2.0);
				entity.properties.set("mvz2:shell", NamespaceID.parse("mvz2:metal"));
				entity.properties.set("mvz2:undead", false);
			default:
				entity.maxHealth = 600.0;
				entity.properties.set("mvz2:speed", 4.0);
				entity.properties.set("mvz2:shell", NamespaceID.parse("mvz2:metal"));
				entity.properties.set("mvz2:undead", false);
		}
	}
}

// =========================================================================
// 3. CHAPTER 7 CART: POOL CLEANER (AQUATIC + LAND LANE-CLEAR)
// =========================================================================

class PoolCleanerBehaviour extends EntityBehaviour {
	static inline final CART_SPEED:Float = 16.0;

	public function new() {
		super(NamespaceID.parse(VanillaIDs.POOL_CLEANER));
	}

	override public function init(entity:Entity):Void {
		entity.isAquatic = true;
	}

	override public function update(entity:Entity):Void {
		if (!entity.isTriggered) {
			entity.velocity.set(0, 0, 0);
			var lane = entity.getLane();
			for (e in entity.level.entities) {
				if (!e.canBeTargeted() || e.type != EntityTypes.ENEMY || e.faction != 1) continue;
				if (e.properties.getBool("mvz2:harmless", false)) continue;
				if (e.getLane() == lane && e.position.x <= entity.position.x + 34.0 && e.position.x >= entity.position.x - 40.0) {
					triggerCart(entity);
					break;
				}
			}
		} else {
			entity.velocity.x = CART_SPEED;
			// Skim splash VFX on river lanes
			if (entity.ageTicks % 4 == 0 && Ch7Mountain.isWaterAt(entity.level, entity.position.x, entity.position.z)) {
				entity.level.spawnEffect("water_splash", entity.position.x, entity.position.z, {radius: 34.0});
			}
			// Also sweep enemies in lane directly so aquatic/high-speed enemies never slip past
			var lane = entity.getLane();
			for (other in entity.level.entities) {
				if (other.removed || other.isDead || other.type != EntityTypes.ENEMY || other.faction != 1) continue;
				if (other.getLane() == lane && Math.abs(other.position.x - entity.position.x) <= 44.0) {
					crushEnemy(entity, other);
				}
			}
			if (entity.position.x > entity.level.area.enemySpawnX + 120.0) {
				entity.remove();
			}
		}
	}

	override public function postCollision(entity:Entity, other:Entity):Void {
		if (!entity.isTriggered) return;
		if (other.removed || other.isDead || other.type != EntityTypes.ENEMY || other.faction != 1) return;
		crushEnemy(entity, other);
	}

	public static function triggerCart(entity:Entity):Void {
		if (entity.isTriggered) return;
		entity.isTriggered = true;
		entity.level.playSound("pool_cleaner");
		if (Ch7Mountain.isWaterAt(entity.level, entity.position.x, entity.position.z)) {
			entity.level.spawnEffect("water_splash", entity.position.x, entity.position.z, {radius: 48.0});
		}
	}

	function crushEnemy(cart:Entity, enemy:Entity):Void {
		enemy.takeDamage(new DamageInput(1000000.0, DamageEffects.CRUSH | DamageEffects.IGNORE_ARMOR | DamageEffects.MUTE, cart));
		cart.level.spawnVfx("hit", enemy.position.x, 24, enemy.position.z, 0x88DDFF, 22);
	}
}

// =========================================================================
// 4. CHAPTER 7 PROJECTILES & BOSS EFFECTS
// =========================================================================

class ChillArrowBehaviour extends EntityBehaviour {
	public function new() {
		super(NamespaceID.parse("mvz2:chill_arrow"));
	}

	override public function postCollision(entity:Entity, other:Entity):Void {
		if (!entity.getBool("chilled", false)) return;
		if (entity.removed || other.removed || other.isDead) return;
		if (!entity.isHostile(other) || !EntityTypes.isEnemyType(other.type)) return;
		other.applyChill(300);
		entity.level.spawnEffect("ice_crystal", other.position.x, other.position.z, {radius: 28.0, color: 0x88DDFF});
	}
}

class AirSlashBehaviour extends EntityBehaviour {
	public function new() {
		super(NamespaceID.parse(VanillaIDs.AIR_SLASH));
	}

	override public function update(entity:Entity):Void {
		// Drifts slightly on water if low, stays level in air
		if (entity.position.x > entity.level.area.enemySpawnX + 120.0 || entity.position.x < 0.0) {
			entity.remove();
		}
	}
}

/** Exact FrozenOrb.cs: pierces, sprays ice_bolts every tick, freezes & chills targets, 16-bolt IceBlast! */
class FrozenOrbBehaviour extends EntityBehaviour {
	public function new() {
		super(NamespaceID.parse(VanillaIDs.FROZEN_ORB));
	}

	override public function init(entity:Entity):Void {
		entity.setField("hitIds", new Array<Int>());
		if (entity.timeout <= 0) entity.timeout = 60;
	}

	override public function update(entity:Entity):Void {
		if (entity.removed) return;
		if (entity.position.x > entity.level.area.enemySpawnX + 120.0 || entity.position.x < 0.0) {
			iceBlast(entity);
			entity.remove();
			return;
		}
		// Spray an ice_bolt every 2 ticks (keeps entity count clean while saturating the lawn!)
		if (entity.ageTicks % 2 == 0) {
			fireBolt(entity, entity.rng.nextRange(0.0, 360.0));
		}
		if (entity.ageTicks % 6 == 0) {
			entity.level.playSound("frozen_orb");
		}
		// Expire blast on final tick
		if (entity.timeout == 1) {
			iceBlast(entity);
		}
	}

	override public function postCollision(entity:Entity, other:Entity):Void {
		if (entity.removed || other.removed || other.isDead) return;
		if (!entity.isHostile(other) || !EntityTypes.isEnemyType(other.type)) return;
		var hitIds:Array<Int> = entity.getField("hitIds");
		if (hitIds == null) {
			hitIds = [];
			entity.setField("hitIds", hitIds);
		}
		if (hitIds.indexOf(other.id) >= 0) return;
		hitIds.push(other.id);

		entity.level.damageEntity(other, entity.getDamage(), DamageEffects.NONE, entity);
		other.applyFreeze(300);
		other.applyChill(300);
		entity.level.spawnEffect("ice_crystal", other.position.x, other.position.z, {radius: 48.0, color: 0x88EEFF});
		iceBlast(entity);
	}

	function fireBolt(orb:Entity, angleDeg:Float):Void {
		var rad = angleDeg * Math.PI / 180.0;
		var velRad = (angleDeg + 30.0) * Math.PI / 180.0;
		var pos = new Vec3(orb.position.x + Math.cos(rad) * 32.0, orb.position.y, orb.position.z + Math.sin(rad) * 32.0);
		var bolt = orb.level.spawn(VanillaIDs.ICE_BOLT, pos, orb);
		if (bolt != null) {
			bolt.faction = orb.faction;
			bolt.velocity.set(Math.cos(velRad) * 20.0, 0.0, Math.sin(velRad) * 20.0);
			bolt.properties.set("mvz2:damage", orb.getDamage() * 0.25);
			bolt.properties.set("mvz2:gravity", 0.0);
			bolt.properties.set("mvz2:friction", 0.0);
		}
	}

	function iceBlast(orb:Entity):Void {
		var count = 16;
		var off = orb.rng.nextRange(0.0, 30.0);
		for (i in 0...count) {
			fireBolt(orb, i * (360.0 / count) + off);
		}
	}
}

class IceBoltBehaviour extends EntityBehaviour {
	public function new() {
		super(NamespaceID.parse(VanillaIDs.ICE_BOLT));
	}

	override public function update(entity:Entity):Void {
		var maxX = entity.level.area != null ? entity.level.area.enemySpawnX + 120.0 : 1200.0;
		var minZ = entity.level.gridBottomZ - 80.0;
		var maxZ = entity.level.getGridTopZ() + 80.0;
		if (entity.position.x > maxX || entity.position.x < 0.0 || entity.position.z < minZ || entity.position.z > maxZ) {
			entity.remove();
		}
	}

	override public function postCollision(entity:Entity, other:Entity):Void {
		if (entity.removed || other.removed || other.isDead) return;
		if (!entity.isHostile(other) || !EntityTypes.isEnemyType(other.type)) return;
		entity.level.damageEntity(other, entity.getDamage(), DamageEffects.NONE, entity);
		other.applyChill(300);
		entity.level.spawnEffect("ice_crystal", other.position.x, other.position.z, {radius: 24.0, color: 0x88DDFF});
		entity.remove();
	}
}

/** Exact MeowmereProjectile.cs: bounces off lawn boundaries & ground, exploding on every bounce! */
class MeowmereProjectileBehaviour extends EntityBehaviour {
	static inline final RADIUS_MIN:Float = 40.0;
	static inline final RADIUS_MAX:Float = 80.0;

	public function new() {
		super(NamespaceID.parse(VanillaIDs.MEOWMERE_PROJECTILE));
	}

	override public function init(entity:Entity):Void {
		if (entity.timeout <= 0) entity.timeout = 150;
		entity.setNum("maxTo", entity.timeout);
		entity.setNum("prevVy", entity.velocity.y);
	}

	override public function update(entity:Entity):Void {
		if (entity.removed) return;
		var left = entity.level.gridLeftX;
		var right = entity.level.getGridRightX();
		var down = entity.level.gridBottomZ;
		var up = entity.level.getGridTopZ();
		var bounces = 0;

		if (entity.position.x < left) {
			entity.position.x = left;
			entity.velocity.x = Math.abs(entity.velocity.x);
			bounces++;
		} else if (entity.position.x > right) {
			entity.position.x = right;
			entity.velocity.x = -Math.abs(entity.velocity.x);
			bounces++;
		}
		if (entity.position.z < down) {
			entity.position.z = down;
			entity.velocity.z = Math.abs(entity.velocity.z);
			bounces++;
		} else if (entity.position.z > up) {
			entity.position.z = up;
			entity.velocity.z = -Math.abs(entity.velocity.z);
			bounces++;
		}

		// Ground bounce check (Entity.update zeros vy upon hitting floorY)
		var floorY = Math.max(0.0, entity.groundY);
		var prevVy = entity.getNum("prevVy", 0.0);
		if (entity.position.y <= floorY + 0.5 && prevVy < -0.5) {
			entity.velocity.y = Math.min(18.0, Math.abs(prevVy) + 1.0);
			bounces++;
		}
		entity.setNum("prevVy", entity.velocity.y);

		for (_ in 0...bounces) {
			onBounce(entity);
		}
	}

	override public function postCollision(entity:Entity, other:Entity):Void {
		if (entity.removed || other.removed || other.isDead) return;
		if (!entity.isHostile(other) || !EntityTypes.isEnemyType(other.type)) return;
		entity.level.damageEntity(other, entity.getDamage(), DamageEffects.NONE, entity);
	}

	function onBounce(entity:Entity):Void {
		var maxTo = Math.max(1.0, entity.getNum("maxTo", 150.0));
		var t = 1.0 - (entity.timeout / maxTo);
		var radius = RADIUS_MIN + (RADIUS_MAX - RADIUS_MIN) * Math.max(0.0, Math.min(1.0, t));
		for (other in entity.level.entities) {
			if (other.removed || other.isDead || !entity.isHostile(other) || !EntityTypes.isEnemyType(other.type)) continue;
			if (entity.position.distXZ(other.position) <= radius) {
				entity.level.damageEntity(other, entity.getDamage(), DamageEffects.EXPLOSION, entity);
			}
		}
		entity.level.playSound("meowmere");
		entity.level.spawnEffect("starshard_burst", entity.position.x, entity.position.z, {radius: radius, color: 0xFF88FF});
	}
}

/** Exact Hookshot.cs: catches contraption, drags un-anchored contraption 1 col or pulls Drowned to anchored target, returns! */
class HookshotBehaviour extends EntityBehaviour {
	static inline final STATE_IDLE:Int = 0;
	static inline final STATE_CAUGHT:Int = 1;
	static inline final STATE_RETURNING:Int = 2;

	public function new() {
		super(NamespaceID.parse(VanillaIDs.HOOKSHOT));
	}

	override public function init(entity:Entity):Void {
		entity.setNum("hookState", STATE_IDLE);
		entity.setNum("catchTicks", 15);
		entity.level.playSound("hookshot_fire");
	}

	override public function update(entity:Entity):Void {
		if (entity.removed) return;
		var owner:Null<Entity> = entity.getField("owner");
		if (owner == null || owner.removed || owner.isDead) {
			entity.remove();
			return;
		}
		var st = Std.int(entity.getNum("hookState", STATE_IDLE));
		switch (st) {
			case STATE_IDLE:
				if (entity.position.x < entity.level.gridLeftX - 40.0 || entity.position.x > entity.level.area.enemySpawnX + 80.0) {
					entity.setNum("hookState", STATE_RETURNING);
				}

			case STATE_CAUGHT:
				var target:Null<Entity> = entity.getField("caughtTarget");
				if (target == null || target.removed || target.isDead) {
					entity.setNum("hookState", STATE_RETURNING);
					return;
				}
				entity.position.set(target.position.x, target.position.y + 24.0, target.position.z);
				entity.velocity.set(0, 0, 0);

				if (target.properties.getBool("mvz2:anchored_contraption", false)) {
					// Pull HookshotDrowned toward the anchored contraption!
					var dir = target.position.x >= owner.position.x ? 1.0 : -1.0;
					owner.position.x += dir * 3.0;
				} else {
					// Slide target smoothly toward its new tile X
					var goalX = entity.getNum("dragTargetX", target.position.x);
					target.position.x += (goalX - target.position.x) * 0.25;
				}
				var rem = Std.int(entity.getNum("catchTicks", 0)) - 1;
				entity.setNum("catchTicks", rem);
				if (rem <= 0 || Math.abs(owner.position.x - target.position.x) <= 24.0) {
					entity.setNum("hookState", STATE_RETURNING);
				}

			case STATE_RETURNING:
				var ox = owner.position.x;
				var oz = owner.position.z;
				var dx = ox - entity.position.x;
				var dz = oz - entity.position.z;
				var dist = Math.sqrt(dx * dx + dz * dz);
				if (dist <= 18.0) {
					entity.remove();
				} else {
					entity.velocity.set((dx / dist) * 10.0, 0.0, (dz / dist) * 10.0);
				}
		}
	}

	override public function postCollision(entity:Entity, other:Entity):Void {
		if (entity.removed || other.removed || other.isDead) return;
		if (Std.int(entity.getNum("hookState", STATE_IDLE)) != STATE_IDLE) return;
		if (!entity.isHostile(other)) return;
		if (other.type != EntityTypes.PLANT && other.type != EntityTypes.OBSTACLE) return;
		if (other.properties.getBool("mvz2:isFloor", false)) return;

		entity.setNum("hookState", STATE_CAUGHT);
		entity.setNum("catchTicks", 15);
		entity.setField("caughtTarget", other);
		entity.level.playSound("hookshot_target");

		var owner:Null<Entity> = entity.getField("owner");
		if (!other.properties.getBool("mvz2:anchored_contraption", false) && owner != null) {
			var dir = owner.position.x >= other.position.x ? 1 : -1;
			var nextCol = other.getColumn() + dir;
			var lane = other.getLane();
			if (nextCol < 0 || nextCol >= entity.level.maxColumnCount) {
				other.die(new DeathInfo(entity, DamageEffects.CRUSH));
				other.remove();
			} else {
				var nextGrid = entity.level.getGrid(nextCol, lane);
				if (nextGrid != null && nextGrid.getMainEntity() == null) {
					if (other.occupiedGrid != null) other.occupiedGrid.clearEntity(other);
					nextGrid.setEntity(other);
					entity.setNum("dragTargetX", entity.level.getEntityColumnX(nextCol));
				} else {
					entity.setNum("dragTargetX", other.position.x);
				}
			}
		}
	}
}

/** Homing steering behaviour for Cattail MK II Spikes (only active when customData.homing == true) */
class HomingSpikeBehaviour extends EntityBehaviour {
	public function new() {
		super(NamespaceID.parse(VanillaIDs.SPIKE));
	}

	override public function update(entity:Entity):Void {
		if (entity.removed || !entity.getBool("homing", false)) return;
		var target:Null<Entity> = entity.getField("homingTarget");
		if (target == null || target.removed || target.isDead || !entity.isHostile(target)) {
			target = Ch7CattailMKIIBehaviour.findBestTarget(entity);
			entity.setField("homingTarget", target);
		}
		if (target != null) {
			var spd = entity.getNum("homingSpeed", 20.0);
			var dx = target.position.x - entity.position.x;
			var dz = target.position.z - entity.position.z;
			var d = Math.max(1.0, Math.sqrt(dx * dx + dz * dz));
			entity.velocity.set((dx / d) * spd, 0.0, (dz / d) * spd);
		}
	}
}

/** Kraken Blue Eye barrage bullet / light bullet (2D XZ angled projectile) */
class KrakenBulletBehaviour extends EntityBehaviour {
	public function new(id:String) {
		super(NamespaceID.parse(id));
	}

	override public function update(entity:Entity):Void {
		var maxX = entity.level.area != null ? entity.level.area.enemySpawnX + 120.0 : 1200.0;
		var minZ = entity.level.gridBottomZ - 80.0;
		var maxZ = entity.level.getGridTopZ() + 80.0;
		if (entity.position.x < entity.level.gridLeftX - 80.0 || entity.position.x > maxX || entity.position.z < minZ || entity.position.z > maxZ) {
			entity.remove();
		}
	}

	override public function postCollision(entity:Entity, other:Entity):Void {
		if (entity.removed || other.removed || other.isDead) return;
		if (!entity.isHostile(other)) return;
		if (entity.faction == 1 && other.type != EntityTypes.PLANT && other.type != EntityTypes.OBSTACLE) return;
		if (entity.faction == 0 && !EntityTypes.isEnemyType(other.type)) return;
		entity.level.damageEntity(other, entity.getDamage(), DamageEffects.NONE, entity);
		entity.remove();
	}
}

/** Exact KrakenDeathRay.cs: 6000 total damage laser sweeping down a lane at 70 dmg/tick */
class KrakenDeathRayBehaviour extends EntityBehaviour {
	static inline final DAMAGE_PER_FRAME:Float = 70.0;

	public function new() {
		super(NamespaceID.parse(VanillaIDs.KRAKEN_DEATH_RAY));
	}

	override public function init(entity:Entity):Void {
		if (entity.timeout <= 0) entity.timeout = 90;
		entity.setNum("remainingDmg", entity.getModFloat("mvz2:damage", 6000.0));
	}

	override public function update(entity:Entity):Void {
		if (entity.removed) return;
		var owner:Null<Entity> = entity.spawner;
		if (owner == null || owner.removed || owner.isDead) {
			entity.remove();
			return;
		}
		var rem = entity.getNum("remainingDmg", 0.0);
		if (rem <= 0) {
			entity.remove();
			return;
		}
		var lane = Std.int(entity.getNum("targetLane", entity.getLane()));
		var z = entity.level.getEntityLaneZ(lane);
		// Find rightmost hostile plant/obstacle in lane ahead of Kraken
		var target:Null<Entity> = null;
		var bestX = -1e9;
		for (other in entity.level.entities) {
			if (other.removed || other.isDead || !owner.isHostile(other)) continue;
			if (other.type != EntityTypes.PLANT && other.type != EntityTypes.OBSTACLE) continue;
			if (other.getLane() != lane || other.position.x > entity.position.x) continue;
			if (other.position.x > bestX) {
				bestX = other.position.x;
				target = other;
			}
		}
		if (target != null) {
			var dmg = Math.min(rem, DAMAGE_PER_FRAME);
			entity.level.damageEntity(target, dmg, DamageEffects.MUTE, entity);
			entity.setNum("remainingDmg", rem - dmg);
			if (entity.ageTicks % 6 == 0) {
				entity.level.spawnEffect("giant_eye_beam", entity.position.x, z, {tx: target.position.x, ty: z, color: 0xFF2222});
			}
		} else if (entity.ageTicks % 10 == 0) {
			entity.level.spawnEffect("giant_eye_beam", entity.position.x, z, {tx: entity.level.gridLeftX, ty: z, color: 0xFF2222});
		}
		entity.level.screenShake(5, 1);
	}
}

/** Exact KrakenDrainageSplash.cs: continuous water geyser damage in front columns */
class KrakenDrainageSplashBehaviour extends EntityBehaviour {
	public function new() {
		super(NamespaceID.parse(Ch7Mountain.EFFECT_DRAINAGE_SPLASH));
	}

	override public function update(entity:Entity):Void {
		if (entity.removed) return;
		if (entity.ageTicks % 15 == 0) {
			var dmg = entity.getModFloat("mvz2:damage", 20.0);
			for (other in entity.level.entities) {
				if (other.removed || other.isDead || !entity.isHostile(other)) continue;
				if (other.type != EntityTypes.PLANT && other.type != EntityTypes.OBSTACLE) continue;
				if (entity.position.distXZ(other.position) <= 44.0) {
					entity.level.damageEntity(other, dmg, DamageEffects.NONE, entity);
				}
			}
			entity.level.spawnEffect("water_splash", entity.position.x, entity.position.z, {radius: 52.0});
		}
	}
}

/** Exact KrakenLandTentacle.cs: erupts along grass lanes 0 & maxLane-1 in Phase 3, destroys tiles & fires twin gatlings! */
class KrakenLandTentacleBehaviour extends EntityBehaviour {
	static inline final STATE_APPEAR:Int = 0;
	static inline final STATE_IDLE:Int = 1;
	static inline final STATE_DEATH:Int = 2;

	public function new() {
		super(NamespaceID.parse(VanillaIDs.KRAKEN_LAND_TENTACLE));
	}

	override public function init(entity:Entity):Void {
		entity.setNum("ltState", STATE_APPEAR);
		entity.setField("stateTimer", new FrameTimer(45)); // 1.5s appear sweep
		entity.level.spawnEffect("tentacle_ripple", entity.position.x, entity.position.z, {radius: 90.0});
	}

	override public function update(entity:Entity):Void {
		if (entity.removed) return;
		var st = Std.int(entity.getNum("ltState", STATE_APPEAR));
		var timer:FrameTimer = entity.getField("stateTimer");
		switch (st) {
			case STATE_APPEAR:
				if (timer != null && timer.runToExpired()) {
					destroyLaneEntities(entity);
					entity.setNum("ltState", STATE_IDLE);
					entity.level.playSound("kraken_hatch_open");
				}
			case STATE_IDLE:
				// Periodically clear any newly placed contraptions in this crushed grass lane
				if (entity.ageTicks % 15 == 0) {
					destroyLaneEntities(entity);
				}
			case STATE_DEATH:
				if (timer != null && timer.runToExpired()) {
					entity.level.playSound("large_explosion");
					entity.level.spawnVfx("explosion", entity.position.x, 24, entity.position.z, 0xFF6622, 120.0);
					entity.level.screenShake(10, 15);
					entity.remove();
				}
		}
	}

	override public function postDeath(entity:Entity, info:DeathInfo):Void {
		entity.setNum("ltState", STATE_DEATH);
		var timer:FrameTimer = entity.getField("stateTimer");
		if (timer != null) timer.resetTime(60); else entity.setField("stateTimer", new FrameTimer(60));
	}

	function destroyLaneEntities(entity:Entity):Void {
		var lane = entity.getLane();
		for (col in 0...entity.level.maxColumnCount) {
			var g = entity.level.getGrid(col, lane);
			if (g == null) continue;
			var m = g.getMainEntity();
			if (m != null && !m.isDead) {
				m.die(new DeathInfo(entity, DamageEffects.CRUSH));
				m.remove();
			}
		}
	}

	public static function fireGuns(entity:Entity):Void {
		if (entity == null || entity.removed || entity.isDead) return;
		var faceUp = entity.getBool("faceUp", false);
		var dirZ = faceUp ? 1.0 : -1.0;
		var b = entity.level.spawn(VanillaIDs.BULLET, entity.position.add(new Vec3(-120.0, 28.0, 0.0)), entity);
		if (b != null) {
			b.faction = entity.faction;
			b.velocity.set(entity.rng.nextRange(-6.0, 6.0), 0.0, dirZ * 18.0);
			b.properties.set("mvz2:damage", 6.0);
			b.properties.set("mvz2:gravity", 0.0);
		}
		entity.level.playSound("gun_shot");
	}
}

class WaterfallBehaviour extends EntityBehaviour {
	public function new() {
		super(NamespaceID.parse(VanillaIDs.WATERFALL));
	}

	override public function init(entity:Entity):Void {
		entity.timeout = -1;
	}
}

// =========================================================================
// 5. FINAL BOSS: KRAKEN + KRAKEN TENTACLE (1:1 UNITY STATE MACHINES)
// =========================================================================

/** Exact KrakenTentacle.cs + KrakenTentacle_States.cs */
class KrakenTentacleBehaviour extends EntityBehaviour {
	public static inline final STATE_HIDDEN:Int = 0;
	public static inline final STATE_APPEAR:Int = 1;
	public static inline final STATE_IDLE:Int = 2;
	public static inline final STATE_WEAPON:Int = 3;
	public static inline final STATE_SMASH:Int = 4;
	public static inline final STATE_DISAPPEAR:Int = 5;
	public static inline final STATE_DRILL:Int = 6;
	public static inline final STATE_STUNNED:Int = 7;
	public static inline final STATE_DEATH:Int = 8;

	public static inline final ACTION_GATLIN:Int = 0;
	public static inline final ACTION_CANNON:Int = 1;
	public static inline final ACTION_LASER:Int = 2;
	public static inline final ACTION_SUMMON:Int = 3;
	public static inline final ACTION_SMASH:Int = 4;

	static inline final SUB_OPEN:Int = 0;
	static inline final SUB_FIRE:Int = 1;
	static inline final SUB_CLOSE:Int = 2;

	public function new() {
		super(NamespaceID.parse(VanillaIDs.KRAKEN_TENTACLE));
	}

	override public function init(entity:Entity):Void {
		entity.faction = 1;
		entity.faceLeft = true;
		entity.setNum("tState", STATE_HIDDEN);
		entity.setNum("tSub", 0);
		if (!entity.customData.exists("autoAct")) entity.setBool("autoAct", true);
		if (!entity.customData.exists("nextAction")) entity.setNum("nextAction", ACTION_GATLIN);
		entity.setField("stateTimer", new FrameTimer(90)); // 3s hidden before first emerge
		setInactive(entity, true);
	}

	override public function update(entity:Entity):Void {
		if (entity.removed) return;
		var timer:FrameTimer = entity.getField("stateTimer");
		if (timer == null) {
			timer = new FrameTimer(30);
			entity.setField("stateTimer", timer);
		}
		var st = Std.int(entity.getNum("tState", STATE_HIDDEN));
		if (entity.isDead && st != STATE_DEATH) {
			enterDeath(entity, timer);
			st = STATE_DEATH;
		}

		switch (st) {
			case STATE_HIDDEN:
				entity.setStr("bossAnim", "hidden");
				if (entity.getBool("autoAct", true) && timer.runToExpired()) {
					nextAppear(entity);
				}

			case STATE_APPEAR:
				entity.setStr("bossAnim", "appear");
				if (timer.runToExpired()) {
					enterIdle(entity, timer);
				}

			case STATE_IDLE:
				entity.setStr("bossAnim", "idle");
				if (timer.runToExpired()) {
					var action = Std.int(entity.getNum("nextAction", ACTION_GATLIN));
					if (action == ACTION_SMASH) {
						entity.setNum("tState", STATE_SMASH);
						entity.setNum("tSub", 0);
						timer.resetTime(20); // 2/3s swing windup
					} else {
						entity.setNum("tState", STATE_WEAPON);
						entity.setNum("tSub", SUB_OPEN);
						timer.resetTime(30);
						entity.level.playSound("kraken_hatch_open");
					}
				}

			case STATE_WEAPON:
				entity.setStr("bossAnim", "weapon");
				var sub = Std.int(entity.getNum("tSub", SUB_OPEN));
				var action = Std.int(entity.getNum("nextAction", ACTION_GATLIN));
				switch (sub) {
					case SUB_OPEN:
						if (timer.runToExpired()) {
							entity.setNum("tSub", SUB_FIRE);
							switch (action) {
								case ACTION_GATLIN:
									timer.resetTime(90);
								case ACTION_CANNON:
									fireCannon(entity);
									timer.resetTime(30);
								case ACTION_LASER:
									fireLaser(entity);
									timer.resetTime(30);
								case ACTION_SUMMON:
									summonZombie(entity);
									timer.resetTime(30);
								default:
									timer.resetTime(30);
							}
						}
					case SUB_FIRE:
						if (action == ACTION_GATLIN && entity.ageTicks % 3 == 0) {
							fireGatlin(entity);
						}
						if (timer.runToExpired()) {
							entity.setNum("tSub", SUB_CLOSE);
							entity.level.playSound("kraken_hatch_close");
							timer.resetTime(15);
						}
					case SUB_CLOSE:
						if (timer.runToExpired()) {
							enterDisappear(entity, timer);
						}
				}

			case STATE_SMASH:
				var sub = Std.int(entity.getNum("tSub", 0));
				if (sub == 0) {
					if (timer.runToExpired()) {
						doSmash(entity);
						setInactive(entity, true);
						entity.setNum("tSub", 1);
						timer.resetTime(5);
					}
				} else if (timer.runToExpired()) {
					enterHidden(entity, timer);
				}

			case STATE_DISAPPEAR:
				if (timer.runToExpired()) {
					enterHidden(entity, timer);
				}

			case STATE_DRILL:
				if (timer.runToExpired()) {
					entity.level.spawnEffect("water_splash", entity.position.x, entity.position.z, {radius: 56.0});
					enterHidden(entity, timer);
				}

			case STATE_STUNNED:
				if (timer.runToExpired()) {
					enterDisappear(entity, timer);
				}

			case STATE_DEATH:
				if (timer.runToExpired()) {
					entity.level.spawnVfx("explosion", entity.position.x, entity.position.y + 40, entity.position.z, 0xFF6622, 120.0);
					entity.level.playSound("large_explosion");
					entity.level.screenShake(10, 15);
					entity.remove();
				}
		}
	}

	override public function postDeath(entity:Entity, info:DeathInfo):Void {
		entity.frozenTicks = 0;
		entity.sleepTicks = 0;
		entity.petrifiedTicks = 0;
		entity.chilledTicks = 0;
		if (isHidden(entity)) {
			entity.remove();
			return;
		}
		var timer:FrameTimer = entity.getField("stateTimer");
		if (timer == null) {
			timer = new FrameTimer(30);
			entity.setField("stateTimer", timer);
		}
		enterDeath(entity, timer);
	}

	public static function isHidden(entity:Entity):Bool {
		return Std.int(entity.getNum("tState", STATE_HIDDEN)) == STATE_HIDDEN;
	}

	public static function recall(entity:Entity):Void {
		if (entity == null || entity.removed || entity.isDead) return;
		var st = Std.int(entity.getNum("tState", STATE_HIDDEN));
		if (st == STATE_HIDDEN || st == STATE_DISAPPEAR || st == STATE_DEATH) return;
		var timer:FrameTimer = entity.getField("stateTimer");
		if (timer == null) { timer = new FrameTimer(30); entity.setField("stateTimer", timer); }
		enterDisappear(entity, timer);
	}

	public static function commandAttack(entity:Entity):Void {
		if (entity == null || entity.removed || entity.isDead) return;
		if (isHidden(entity)) nextAppear(entity);
	}

	public static function commandDrill(entity:Entity, targetPos:Vec3):Void {
		if (entity == null || entity.removed || entity.isDead) return;
		entity.position.set(targetPos.x, targetPos.y, targetPos.z);
		entity.setNum("tState", STATE_DRILL);
		var timer:FrameTimer = entity.getField("stateTimer");
		if (timer != null) timer.resetTime(15);
		setInactive(entity, false);
		entity.level.playSound("splash_big");
		entity.level.spawnEffect("tentacle_ripple", targetPos.x, targetPos.z, {radius: 64.0});
		destroyTileContraptions(entity);
	}

	public static function nextAppear(entity:Entity):Void {
		var level = entity.level;
		var curAction = Std.int(entity.getNum("nextAction", ACTION_GATLIN));
		var nextAction = (curAction + 1 + entity.rng.nextInt(0, 4)) % 5;
		entity.setNum("nextAction", nextAction);

		// Pick an unoccupied water grid tile (preferring cols 4..8, lanes 1..4)
		var candidates:Array<LawnGrid> = [];
		var minCol = nextAction == ACTION_SUMMON ? 5 : 2;
		for (lane in 1...Std.int(Math.max(2, level.maxLaneCount - 1))) {
			for (col in minCol...level.maxColumnCount) {
				var g = level.getGrid(col, lane);
				if (g != null && (g.isWater || level.areaId != VanillaIDs.AREA_MOUNTAIN)) {
					candidates.push(g);
				}
			}
		}
		var chosen = candidates.length > 0 ? candidates[entity.rng.nextInt(0, candidates.length)] : level.getGrid(Std.int(Math.max(0, level.maxColumnCount - 2)), 2);
		if (chosen != null) {
			var p = level.getEntityGridPosition(chosen.column, chosen.lane);
			p.y = level.getGroundY(p.x, p.z);
			entity.position.set(p.x, p.y, p.z);
		}
		entity.setNum("tState", STATE_APPEAR);
		var timer:FrameTimer = entity.getField("stateTimer");
		if (timer != null) timer.resetTime(30);
		setInactive(entity, false);
		level.playSound("splash_big");
		level.spawnEffect("tentacle_ripple", entity.position.x, entity.position.z, {radius: 72.0});
		level.spawnEffect("water_splash", entity.position.x, entity.position.z, {radius: 56.0});
		// Grab / crush contraptions occupying its emergence tile!
		destroyTileContraptions(entity);
	}

	static function setInactive(entity:Entity, inactive:Bool):Void {
		entity.isInvincible = inactive;
		entity.isInvisible = inactive;
	}

	static function enterHidden(entity:Entity, timer:FrameTimer):Void {
		entity.setNum("tState", STATE_HIDDEN);
		timer.resetTime(90);
		setInactive(entity, true);
	}

	static function enterIdle(entity:Entity, timer:FrameTimer):Void {
		entity.setNum("tState", STATE_IDLE);
		timer.resetTime(90);
		setInactive(entity, false);
	}

	static function enterDisappear(entity:Entity, timer:FrameTimer):Void {
		entity.setNum("tState", STATE_DISAPPEAR);
		timer.resetTime(30);
		setInactive(entity, true);
		entity.level.playSound("splash_big");
		entity.level.spawnEffect("water_splash", entity.position.x, entity.position.z, {radius: 56.0});
	}

	static function enterDeath(entity:Entity, timer:FrameTimer):Void {
		entity.setNum("tState", STATE_DEATH);
		timer.resetTime(30);
		setInactive(entity, false);
	}

	static function destroyTileContraptions(entity:Entity):Void {
		var g = entity.level.getGrid(entity.getColumn(), entity.getLane());
		if (g == null) return;
		var toKill:Array<Entity> = [];
		for (_l => ent in g.layers) {
			if (ent != null && !ent.removed && !ent.isDead && entity.isHostile(ent)) toKill.push(ent);
		}
		for (ent in toKill) {
			ent.die(new DeathInfo(entity, DamageEffects.CRUSH));
			ent.remove();
		}
	}

	static function fireGatlin(entity:Entity):Void {
		var pos = entity.position.add(new Vec3(-56.0, 35.0, 0.0));
		var b = entity.level.spawn(VanillaIDs.BULLET, pos, entity);
		if (b != null) {
			b.faction = entity.faction;
			b.velocity.set(-20.0, 0.0, entity.rng.nextRange(-1.5, 1.5));
			b.properties.set("mvz2:damage", entity.getDamage() * 0.03);
			b.properties.set("mvz2:gravity", 0.0);
		}
		entity.level.playSound("gun_shot");
	}

	static function fireCannon(entity:Entity):Void {
		var pos = entity.position.add(new Vec3(-56.0, 27.0, 0.0));
		var m = entity.level.spawn(VanillaIDs.MISSILE, pos, entity);
		if (m != null) {
			m.faction = entity.faction;
			m.velocity.set(-16.0, 0.0, 0.0);
			m.properties.set("mvz2:damage", entity.getDamage());
			m.properties.set("mvz2:range", 120.0);
			m.properties.set("mvz2:gravity", 0.0);
		}
		entity.level.playSound("missile");
		entity.level.spawnEffect("cannon_blast", pos.x, pos.z, {radius: 48.0});
	}

	static function fireLaser(entity:Entity):Void {
		var lane = entity.getLane();
		var dmg = entity.getDamage();
		for (other in entity.level.entities) {
			if (other.removed || other.isDead || !entity.isHostile(other)) continue;
			if (other.type != EntityTypes.PLANT && other.type != EntityTypes.OBSTACLE) continue;
			if (other.getLane() == lane && other.position.x <= entity.position.x) {
				entity.level.damageEntity(other, dmg, DamageEffects.NONE, entity);
			}
		}
		entity.level.playSound("scifi_laser");
		entity.level.spawnEffect("giant_eye_beam", entity.position.x, entity.position.z, {tx: entity.level.gridLeftX, ty: entity.position.z, color: 0xCC44FF});
	}

	static function summonZombie(entity:Entity):Void {
		var eid = entity.level.getEntityDefinition(VanillaIDs.IRON_ZOMBIE) != null ? VanillaIDs.IRON_ZOMBIE : VanillaIDs.ZOMBIE;
		var z = entity.level.spawn(eid, entity.position.add(new Vec3(-40.0, 0.0, 0.0)), entity);
		if (z != null) z.faction = entity.faction;
		entity.level.spawnEffect("water_splash", entity.position.x - 40.0, entity.position.z, {radius: 40.0});
	}

	static function doSmash(entity:Entity):Void {
		var smashX = entity.position.x - 100.0;
		var lane = entity.getLane();
		for (other in entity.level.entities) {
			if (other.removed || other.isDead || !entity.isHostile(other)) continue;
			if (other.getLane() != lane) continue;
			if (other.position.x >= entity.position.x - 200.0 && other.position.x <= entity.position.x + 20.0) {
				if (other.type == EntityTypes.PLANT || other.type == EntityTypes.OBSTACLE) {
					other.die(new DeathInfo(entity, DamageEffects.CRUSH));
					other.remove();
				} else {
					entity.level.damageEntity(other, entity.getDamage() * 18.0, DamageEffects.CRUSH, entity);
				}
			}
		}
		entity.level.playSound("smash");
		entity.level.screenShake(10, 15);
		entity.level.spawnEffect("giant_slam", smashX, entity.position.z, {radius: 90.0});
		entity.level.spawnEffect("water_splash", smashX, entity.position.z, {radius: 75.0});
	}
}

/**
 * Exact 1:1 Kraken.cs + Kraken_States.cs:
 *   - Phase 1 (STATE_HIDDEN): 2 autonomous KrakenTentacles; once both destroyed -> emerges into Phase 2!
 *   - Phase 2 (>33.3% HP): LaserEye (DeathRay), Eyes (Blue 5-spread barrage + Green cursed flame + Ink Blackout),
 *       Absorb (Whirlpool suction + Dynamite counterplay -> 600 inner dmg + 10s Stun), Drainage (Flood surge), Roar!
 *   - Phase 3 (<=33.3% HP): Final Emergence (destroys stones, erupts 2 KrakenLandTentacles on grass lanes!),
 *       Eyes, CommandRoar (twin land-tentacle gatlings), TimeBomb spit!
 *   - Unstable / Stunned Weakspot Counterplay: 12000 (9000 Revenge) BYPASS_BOSS_ARMOR critical strike!
 *   - Full 5-stage Death sequence unlocking `game_completed`!
 */
class KrakenBehaviour extends EntityBehaviour {
	public static inline final PHASE_1:Int = 0;
	public static inline final PHASE_2:Int = 1;
	public static inline final PHASE_3:Int = 2;

	public static inline final STATE_HIDDEN:Int = 0;
	public static inline final STATE_APPEAR:Int = 1;
	public static inline final STATE_IDLE:Int = 2;
	public static inline final STATE_EYES:Int = 3;
	public static inline final STATE_ROAR:Int = 4;
	public static inline final STATE_LASER_EYE:Int = 5;
	public static inline final STATE_ABSORB:Int = 6;
	public static inline final STATE_DRAINAGE:Int = 7;
	public static inline final STATE_SWITCH_PHASE_3:Int = 8;
	public static inline final STATE_COMMAND_ROAR:Int = 9;
	public static inline final STATE_TIME_BOMB:Int = 10;
	public static inline final STATE_UNSTABLE:Int = 11;
	public static inline final STATE_STUNNED:Int = 12;
	public static inline final STATE_DEATH:Int = 13;

	public static inline final INNER_EXPLOSION_DAMAGE:Float = 600.0;
	public static inline final WEAKSPOT_DAMAGE:Float = 12000.0;
	public static inline final WEAKSPOT_DAMAGE_REVENGE:Float = 9000.0;
	public static inline final STUN_TICKS:Int = 300; // 10s
	public static inline final PHASE_3_HP_RATIO:Float = 1.0 / 3.0;

	static final PHASE2_POOL:Array<Int> = [STATE_LASER_EYE, STATE_EYES, STATE_ABSORB, STATE_DRAINAGE, STATE_ROAR];
	static final PHASE3_POOL:Array<Int> = [STATE_EYES, STATE_COMMAND_ROAR, STATE_TIME_BOMB];

	public function new() {
		super(NamespaceID.parse(VanillaIDs.KRAKEN));
	}

	override public function init(entity:Entity):Void {
		entity.faction = 1;
		entity.faceLeft = true;
		entity.setNum("phase", PHASE_1);
		entity.setNum("kState", STATE_HIDDEN);
		entity.setNum("kSub", 0);
		entity.setNum("poolIdx", 0);
		entity.setNum("inkTicks", 0);
		entity.setField("stateTimer", new FrameTimer(90));
		entity.setField("tentacles", new Array<Entity>());
		entity.setField("landTentacles", new Array<Entity>());
		setExposed(entity, false);
		resummonTentacles(entity, 2, true);
	}

	override public function update(entity:Entity):Void {
		Ch7Mountain.tickLevelSystems(entity.level);
		if (entity.removed) return;

		var timer:FrameTimer = entity.getField("stateTimer");
		if (timer == null) {
			timer = new FrameTimer(30);
			entity.setField("stateTimer", timer);
		}
		var st = Std.int(entity.getNum("kState", STATE_HIDDEN));

		// Ink blackout fade timer
		var inkT = Std.int(entity.getNum("inkTicks", 0));
		if (inkT > 0) {
			entity.setNum("inkTicks", inkT - 1);
			entity.level.darknessLevel = Math.min(0.68, entity.level.darknessLevel + 0.06);
		}

		// Death check overrides any non-death state
		if (entity.isDead && st != STATE_DEATH) {
			enterDeath(entity, timer);
			st = STATE_DEATH;
		}

		// Full 280x280 multi-lane hitbox intercept for player projectiles (LevelEngine broadphase uses dz<=42!)
		if (!entity.isDead && !entity.isInvincible) {
			interceptMultiLaneProjectiles(entity);
		}

		// Sync bossAnim hint for EntityViewRegistry boss_anims.json playback
		entity.setStr("bossAnim", switch (st) {
			case STATE_HIDDEN: "hidden";
			case STATE_APPEAR: "appear";
			case STATE_IDLE: "idle";
			case STATE_EYES: "eyes";
			case STATE_ROAR | STATE_COMMAND_ROAR: "roar";
			case STATE_LASER_EYE: "laser_eye";
			case STATE_ABSORB | STATE_TIME_BOMB: "absorb";
			case STATE_DRAINAGE: "idle";
			case STATE_SWITCH_PHASE_3: "dive";
			case STATE_UNSTABLE: "unstable";
			case STATE_STUNNED: "stunned";
			case STATE_DEATH: "death";
			default: "idle";
		});

		switch (st) {
			case STATE_HIDDEN:
				updateHidden(entity, timer);
			case STATE_APPEAR:
				updateAppear(entity, timer);
			case STATE_IDLE:
				updateIdle(entity, timer);
			case STATE_EYES:
				updateEyes(entity, timer);
			case STATE_ROAR:
				updateRoar(entity, timer);
			case STATE_LASER_EYE:
				updateLaserEye(entity, timer);
			case STATE_ABSORB:
				updateAbsorb(entity, timer);
			case STATE_DRAINAGE:
				updateDrainage(entity, timer);
			case STATE_SWITCH_PHASE_3:
				updateSwitchPhase3(entity, timer);
			case STATE_COMMAND_ROAR:
				updateCommandRoar(entity, timer);
			case STATE_TIME_BOMB:
				updateTimeBomb(entity, timer);
			case STATE_UNSTABLE:
				updateUnstable(entity, timer);
			case STATE_STUNNED:
				updateStunned(entity, timer);
			case STATE_DEATH:
				updateDeath(entity, timer);
		}
	}

	override public function postDeath(entity:Entity, info:DeathInfo):Void {
		entity.frozenTicks = 0;
		entity.sleepTicks = 0;
		entity.petrifiedTicks = 0;
		entity.chilledTicks = 0;
		var timer:FrameTimer = entity.getField("stateTimer");
		if (timer == null) {
			timer = new FrameTimer(5);
			entity.setField("stateTimer", timer);
		}
		if (Std.int(entity.getNum("kState", STATE_HIDDEN)) != STATE_DEATH) {
			enterDeath(entity, timer);
		}
	}

	// ---- Multi-lane Hitbox & Counterplay ----

	function interceptMultiLaneProjectiles(kraken:Entity):Void {
		var halfX = kraken.size.x * 0.5;
		var halfZ = kraken.size.z * 0.5;
		for (p in kraken.level.entities) {
			if (p.removed || p.type != EntityTypes.PROJECTILE || !kraken.isHostile(p)) continue;
			if (Math.abs(p.position.z - kraken.position.z) <= 42.0) continue; // Already covered by runCollisions
			if (Math.abs(p.position.x - kraken.position.x) <= halfX + p.size.x * 0.5 && Math.abs(p.position.z - kraken.position.z) <= halfZ + p.size.z * 0.5) {
				kraken.level.damageEntity(kraken, p.getDamage(), DamageEffects.NONE, p);
				if (!p.properties.getBool("mvz2:piercing", false)) {
					p.remove();
				}
			}
		}
	}

	/** Called when an Ejector-thrown contraption or falling Onbashira impacts Kraken! */
	public static function onThrownContraptionHit(kraken:Entity, contraption:Entity, smashDmg:Float):Void {
		if (kraken == null || kraken.removed || kraken.isDead || kraken.isInvincible) return;
		var st = Std.int(kraken.getNum("kState", STATE_HIDDEN));
		if (st == STATE_STUNNED && Std.int(kraken.getNum("kSub", 0)) == 0) {
			// WEAK SPOT CRITICAL STRIKE!
			var weakDmg = kraken.getBool("bossRevenge", false) ? WEAKSPOT_DAMAGE_REVENGE : WEAKSPOT_DAMAGE;
			kraken.level.damageEntity(kraken, weakDmg, Entity.DAMAGE_EFFECT_BYPASS_BOSS_ARMOR, contraption);
			kraken.level.playSound("large_explosion");
			kraken.level.playSound("kraken_pain");
			kraken.level.screenShake(15, 30);
			kraken.level.spawnEffect("starshard_burst", kraken.position.x, kraken.position.z, {radius: 140.0, color: 0xFFEE44});
			// Wake Kraken after weakspot strike
			kraken.setNum("kSub", 1);
			var t:FrameTimer = kraken.getField("stateTimer");
			if (t != null) t.resetTime(30);
			return;
		}

		// Regular smash damage + Stun/Unstable force check
		kraken.level.damageEntity(kraken, smashDmg, DamageEffects.CRUSH, contraption);
		var canStun = (st != STATE_APPEAR && st != STATE_DEATH && st != STATE_HIDDEN && st != STATE_STUNNED && st != STATE_SWITCH_PHASE_3);
		if (canStun) {
			var force = Ch7Mountain.getForceAgainstKraken(contraption);
			if (force > 0) {
				if (force > 1 || st == STATE_UNSTABLE) {
					stunKraken(kraken, STUN_TICKS);
					kraken.level.playSound("critical");
					kraken.level.spawnEffect("starshard_burst", contraption.position.x, contraption.position.z, {radius: 90.0, color: 0xFFFF66});
				} else {
					kraken.setNum("kState", STATE_UNSTABLE);
					kraken.setNum("kSub", 0);
					var t:FrameTimer = kraken.getField("stateTimer");
					if (t != null) t.resetTime(30);
					kraken.level.playSound("kraken_pain");
				}
			}
			if (contraption.definition.id.full == VanillaIDs.TIME_BOMB) {
				Ch7TimeBombBehaviour.detonate(contraption);
			}
		}
	}

	public static function stunKraken(kraken:Entity, ticks:Int):Void {
		kraken.setNum("kState", STATE_STUNNED);
		kraken.setNum("kSub", 0);
		setExposed(kraken, true);
		Ch7Mountain.setTargetWaterFlowX(kraken.level, AreaMechanics.MOUNTAIN_WATER_FLOW_X);
		var t:FrameTimer = kraken.getField("stateTimer");
		if (t != null) t.resetTime(ticks); else kraken.setField("stateTimer", new FrameTimer(ticks));
		recallAllTentacles(kraken);
		kraken.level.playSound("kraken_pain");
		kraken.level.playSound("splash_big");
		kraken.level.screenShake(10, 15);
		kraken.level.spawnEffect("water_splash", kraken.position.x, kraken.position.z, {radius: 140.0});
	}

	/** Programmatically force Phase 2 emergence (helpful for testing/Boss transitions). */
	public static function forcePhase2(kraken:Entity):Void {
		if (Std.int(kraken.getNum("phase", PHASE_1)) < PHASE_2) {
			kraken.setNum("phase", PHASE_2);
			kraken.setNum("kState", STATE_APPEAR);
			kraken.setNum("kSub", 0);
			var t:FrameTimer = kraken.getField("stateTimer");
			if (t != null) t.resetTime(15);
		}
	}

	// ---- State Implementations ----

	function updateHidden(entity:Entity, timer:FrameTimer):Void {
		var sub = Std.int(entity.getNum("kSub", 0));
		switch (sub) {
			case 0: // SUBSTATE_HIDDEN: wait until Phase 1 tentacles are killed
				if (allTentaclesDead(entity)) {
					entity.setNum("phase", PHASE_2);
					entity.setNum("kSub", 1);
					timer.resetTime(60); // wait
					recallAllTentacles(entity);
				}
			case 1: // SUBSTATE_WAITING
				if (timer.runToExpired()) {
					entity.setNum("kSub", 2);
					timer.resetTime(60);
					entity.level.playSound("earthquake");
				}
			case 2: // SUBSTATE_SHAKING
				entity.level.screenShake(15, 2);
				if (timer.runToExpired()) {
					entity.setNum("kState", STATE_APPEAR);
					entity.setNum("kSub", 0);
					timer.resetTime(15);
					entity.position.z = getAdjustZ(entity.level);
				}
		}
	}

	function updateAppear(entity:Entity, timer:FrameTimer):Void {
		var sub = Std.int(entity.getNum("kSub", 0));
		if (sub == 0) {
			if (timer.runToExpired()) {
				entity.setNum("kSub", 1);
				timer.resetTime(30);
				entity.level.playSound("splash_big");
				entity.level.screenShake(10, 15);
				entity.level.spawnEffect("water_splash", entity.position.x, entity.position.z, {radius: 160.0});
			}
		} else if (timer.runToExpired()) {
			setExposed(entity, true);
			resummonTentacles(entity, 2, false);
			enterState(entity, STATE_ROAR, timer);
		}
	}

	function updateIdle(entity:Entity, timer:FrameTimer):Void {
		setExposed(entity, true);
		Ch7Mountain.setTargetWaterFlowX(entity.level, AreaMechanics.MOUNTAIN_WATER_FLOW_X);

		// Check Phase 3 transition at <= 33.3% HP!
		var phase = Std.int(entity.getNum("phase", PHASE_2));
		if (phase == PHASE_2 && entity.health <= entity.maxHealth * PHASE_3_HP_RATIO) {
			entity.setNum("phase", PHASE_3);
			recallAllTentacles(entity);
			enterState(entity, STATE_SWITCH_PHASE_3, timer);
			return;
		}

		if (areAllTentaclesHiddenOrDead(entity) && timer.runToExpired()) {
			var pool = phase >= PHASE_3 ? PHASE3_POOL : PHASE2_POOL;
			var idx = Std.int(entity.getNum("poolIdx", 0)) % pool.length;
			var nextState = pool[idx];
			entity.setNum("poolIdx", (idx + 1) % pool.length);
			enterState(entity, nextState, timer);
		}
	}

	function enterState(entity:Entity, nextState:Int, timer:FrameTimer):Void {
		entity.setNum("kState", nextState);
		entity.setNum("kSub", 0);
		switch (nextState) {
			case STATE_IDLE:
				setExposed(entity, true);
				timer.resetTime(90);
			case STATE_EYES:
				setExposed(entity, true);
				timer.resetTime(20);
				entity.level.playSound("kraken_eyes");
			case STATE_ROAR:
				setExposed(entity, true);
				timer.resetTime(5);
			case STATE_LASER_EYE:
				setExposed(entity, true);
				var lane = pickWaterLane(entity);
				entity.setNum("targetLane", lane);
				timer.resetTime(30);
				entity.level.playSound("kraken_laser_ready_roar");
			case STATE_ABSORB:
				setExposed(entity, true);
				entity.setBool("absorbedDynamite", false);
				timer.resetTime(30);
				entity.level.playSound("kraken_absorb_roar");
				// Whirlpool suction shifts river current!
				Ch7Mountain.setTargetWaterFlowX(entity.level, -18.0);
			case STATE_DRAINAGE:
				setExposed(entity, true);
				timer.resetTime(180); // 6s flood surge
				entity.level.playSound("fizz");
				entity.level.playSound("kraken_drainage");
				Ch7Mountain.setTargetWaterFlowX(entity.level, 28.0);
				spawnDrainageSplashes(entity, 180);
			case STATE_SWITCH_PHASE_3:
				entity.isInvincible = true;
				timer.resetTime(15);
			case STATE_COMMAND_ROAR:
				setExposed(entity, true);
				timer.resetTime(5);
			case STATE_TIME_BOMB:
				setExposed(entity, true);
				timer.resetTime(30);
				entity.level.playSound("kraken_absorb_roar");
			default:
				timer.resetTime(30);
		}
	}

	function updateEyes(entity:Entity, timer:FrameTimer):Void {
		var sub = Std.int(entity.getNum("kSub", 0));
		switch (sub) {
			case 0: // Blue Eye Barrage (5-way spread x3) + Ink Blackout burst!
				if (timer.runToExpired()) {
					entity.setNum("kSub", 1);
					timer.resetTime(18);
					entity.level.playSound("kraken_barrage");
					// Trigger Ink Blackout spray!
					entity.setNum("inkTicks", 75);
					entity.level.spawnEffect("ink_splatter", entity.position.x - 160.0, entity.position.z, {radius: 180.0, color: 0x110822});
				}
			case 1:
				if (timer.passedInterval(6)) {
					fireBlueEyeSpread(entity);
				}
				if (timer.runToExpired()) {
					entity.setNum("kSub", 2);
					timer.resetTime(45);
					entity.level.playSound("kraken_cursed_flame");
				}
			case 2: // Green Eye Cursed Flame breath
				if (timer.passedInterval(7)) {
					fireGreenEyeFlame(entity);
				}
				if (timer.runToExpired()) {
					postStateAttack(entity);
					enterState(entity, STATE_IDLE, timer);
				}
		}
	}

	function fireBlueEyeSpread(entity:Entity):Void {
		var origin = entity.position.add(new Vec3(-130.0, 24.0, -40.0));
		var dmg = entity.getDamage() * 0.3;
		for (i in 0...5) {
			var deg = (i - 2) * 10.0;
			var rad = deg * Math.PI / 180.0;
			var vx = -Math.cos(rad) * 20.0;
			var vz = Math.sin(rad) * 20.0;
			var b = entity.level.spawn(VanillaIDs.REFLECTION_BULLET, origin, entity);
			if (b != null) {
				b.faction = entity.faction;
				b.velocity.set(vx, 0.0, vz);
				b.properties.set("mvz2:damage", dmg);
			}
		}
	}

	function fireGreenEyeFlame(entity:Entity):Void {
		var origin = entity.position.add(new Vec3(-130.0, 24.0, 20.0));
		var dmg = entity.getDamage() * 0.15;
		for (other in entity.level.entities) {
			if (other.removed || other.isDead || !entity.isHostile(other) || other.type != EntityTypes.PLANT) continue;
			if (other.position.x < entity.position.x && Math.abs(other.position.z - origin.z) <= 100.0) {
				entity.level.damageEntity(other, dmg, DamageEffects.FIRE | DamageEffects.MUTE, entity);
			}
		}
		entity.level.spawnEffect("dragon_breath", origin.x, origin.z, {radius: 160.0, color: 0x33FF88});
	}

	function updateRoar(entity:Entity, timer:FrameTimer):Void {
		var sub = Std.int(entity.getNum("kSub", 0));
		if (sub == 0) {
			if (timer.runToExpired()) {
				entity.setNum("kSub", 1);
				timer.resetTime(90); // Roar duration
				entity.level.playSound("kraken_roar");
				entity.level.spawnEffect("evoke_ring", entity.position.x, entity.position.z, {radius: 220.0, color: 0x55CCFF});
				// Short-circuit deactivatable contraptions briefly!
				for (other in entity.level.entities) {
					if (other.removed || other.isDead || other.type != EntityTypes.PLANT || !entity.isHostile(other)) continue;
					if (other.properties.getBool("mvz2:canDeactive", true)) {
						other.shockedTicks = Std.int(Math.max(other.shockedTicks, 90));
					}
				}
			}
		} else {
			entity.level.screenShake(16, 1);
			if (timer.runToExpired()) {
				postStateAttack(entity);
				enterState(entity, STATE_IDLE, timer);
			}
		}
	}

	function updateLaserEye(entity:Entity, timer:FrameTimer):Void {
		var sub = Std.int(entity.getNum("kSub", 0));
		var lane = Std.int(entity.getNum("targetLane", 2));
		switch (sub) {
			case 0: // Charge
				if (timer.runToExpired()) {
					entity.setNum("kSub", 1);
					timer.resetTime(45);
					entity.level.playSound("kraken_laser_charge");
				}
			case 1: // Fire DeathRay!
				if (timer.runToExpired()) {
					entity.setNum("kSub", 2);
					timer.resetTime(90);
					var origin = entity.position.add(new Vec3(-160.0, 100.0, -20.0));
					var ray = entity.level.spawn(VanillaIDs.KRAKEN_DEATH_RAY, origin, entity);
					if (ray != null) {
						ray.faction = entity.faction;
						ray.setNum("targetLane", lane);
						ray.properties.set("mvz2:damage", entity.getDamage() * 60.0);
						ray.timeout = 90;
					}
					entity.level.playSound("kraken_death_ray");
				}
			case 2: // Firing
				if (timer.runToExpired()) {
					postStateAttack(entity);
					enterState(entity, STATE_IDLE, timer);
				}
		}
	}

	function updateAbsorb(entity:Entity, timer:FrameTimer):Void {
		var sub = Std.int(entity.getNum("kSub", 0));
		if (sub == 0) {
			if (timer.runToExpired()) {
				entity.setNum("kSub", 1);
				timer.resetTime(90);
				entity.level.playSound("kraken_absorb");
				entity.level.spawnEffect("tentacle_ripple", entity.position.x - 160.0, entity.position.z, {radius: 160.0, color: 0x2266AA});

				// Pull un-anchored contraptions in front 2 columns into Kraken's mouth!
				var bossCol = entity.getColumn();
				var minCol = Std.int(Math.max(0, bossCol - 3));
				var maxCol = Std.int(Math.max(0, bossCol - 1));
				for (c in minCol...(maxCol + 1)) {
					for (l in 1...Std.int(Math.max(2, entity.level.maxLaneCount - 1))) {
						var g = entity.level.getGrid(c, l);
						if (g == null) continue;
						var toPull:Array<Entity> = [];
						for (_layer => ent in g.layers) {
							if (ent == null || ent.removed || ent.isDead || !entity.isHostile(ent)) continue;
							if (ent.properties.getBool("mvz2:anchored_contraption", false)) continue;
							if (ent.properties.getBool("mvz2:water_displacement_immune", false)) continue;
							toPull.push(ent);
						}
						for (ent in toPull) {
							Ch7Mountain.trackAbsorbedContraption(entity.level, ent, entity);
						}
					}
				}
			}
		} else if (timer.runToExpired()) {
			Ch7Mountain.setTargetWaterFlowX(entity.level, AreaMechanics.MOUNTAIN_WATER_FLOW_X);
			if (entity.getBool("absorbedDynamite", false)) {
				// Dynamite exploded inside Kraken!
				entity.setBool("absorbedDynamite", false);
				entity.level.damageEntity(entity, INNER_EXPLOSION_DAMAGE, DamageEffects.EXPLOSION, entity);
				entity.level.playSound("large_explosion");
				entity.level.spawnVfx("explosion", entity.position.x, entity.position.y + 40, entity.position.z, 0xFF6622, 120.0);
				stunKraken(entity, STUN_TICKS);
			} else {
				postStateAttack(entity);
				enterState(entity, STATE_IDLE, timer);
			}
		}
	}

	function updateDrainage(entity:Entity, timer:FrameTimer):Void {
		if (timer.runToExpired()) {
			Ch7Mountain.setTargetWaterFlowX(entity.level, AreaMechanics.MOUNTAIN_WATER_FLOW_X);
			postStateAttack(entity);
			enterState(entity, STATE_IDLE, timer);
		}
	}

	function updateSwitchPhase3(entity:Entity, timer:FrameTimer):Void {
		var sub = Std.int(entity.getNum("kSub", 0));
		switch (sub) {
			case 0: // Dive
				if (timer.runToExpired()) {
					entity.setNum("kSub", 1);
					timer.resetTime(30);
					entity.level.playSound("splash_big");
					entity.level.spawnEffect("water_splash", entity.position.x, entity.position.z, {radius: 160.0});
					// Drill any giant stones in water
					var tents:Array<Entity> = entity.getField("tentacles");
					for (e in entity.level.entities) {
						if (!e.removed && !e.isDead && e.definition.id.full == VanillaIDs.GIANT_STONE && Ch7Mountain.isWaterAt(entity.level, e.position.x, e.position.z)) {
							if (tents != null && tents.length > 0 && !tents[0].removed && !tents[0].isDead) {
								KrakenTentacleBehaviour.commandDrill(tents[0], e.position);
							}
							break;
						}
					}
				}
			case 1: // Erupt Land Tentacles on top & bottom grass lanes!
				if (timer.runToExpired()) {
					entity.setNum("kSub", 2);
					timer.resetTime(45);
					entity.level.playSound("earthquake");
					summonLandTentacles(entity);
				}
			case 2: // Re-emerge into Phase 3!
				entity.level.screenShake(10, 1);
				if (timer.runToExpired()) {
					setExposed(entity, true);
					entity.level.playSound("splash_big");
					entity.level.spawnEffect("water_splash", entity.position.x, entity.position.z, {radius: 160.0});
					postStateAttack(entity);
					enterState(entity, STATE_IDLE, timer);
				}
		}
	}

	function updateCommandRoar(entity:Entity, timer:FrameTimer):Void {
		var sub = Std.int(entity.getNum("kSub", 0));
		if (sub == 0) {
			if (timer.runToExpired()) {
				entity.setNum("kSub", 1);
				timer.resetTime(60);
				entity.level.playSound("kraken_command_roar");
				entity.level.screenShake(6, 30);
			}
		} else {
			if (entity.ageTicks % 6 == 0) {
				var lts:Array<Entity> = entity.getField("landTentacles");
				if (lts != null) {
					for (lt in lts) KrakenLandTentacleBehaviour.fireGuns(lt);
				}
			}
			if (timer.runToExpired()) {
				postStateAttack(entity);
				enterState(entity, STATE_IDLE, timer);
			}
		}
	}

	function updateTimeBomb(entity:Entity, timer:FrameTimer):Void {
		var sub = Std.int(entity.getNum("kSub", 0));
		if (sub == 0) {
			if (timer.runToExpired()) {
				entity.setNum("kSub", 1);
				timer.resetTime(30);
				var targetCol = Std.int(Math.max(1, entity.getColumn() - 3));
				var targetLane = pickWaterLane(entity);
				var dest = entity.level.getEntityGridPosition(targetCol, targetLane);
				dest.y = entity.level.getGroundY(dest.x, dest.z);
				var bomb = entity.level.spawn(VanillaIDs.TIME_BOMB, dest, entity);
				if (bomb != null) {
					bomb.faction = entity.faction;
					var g = entity.level.getGrid(targetCol, targetLane);
					if (g != null && g.getMainEntity() == null) g.setEntity(bomb);
				}
				entity.level.playSound("time_bomb_appears");
			}
		} else if (timer.runToExpired()) {
			postStateAttack(entity);
			enterState(entity, STATE_IDLE, timer);
		}
	}

	function updateUnstable(entity:Entity, timer:FrameTimer):Void {
		if (timer.runToExpired()) {
			entity.level.playSound("splash_big");
			enterState(entity, STATE_IDLE, timer);
		}
	}

	function updateStunned(entity:Entity, timer:FrameTimer):Void {
		var sub = Std.int(entity.getNum("kSub", 0));
		if (sub == 0) {
			if (timer.runToExpired()) {
				entity.setNum("kSub", 1);
				timer.resetTime(30);
				entity.level.playSound("kraken_pain");
			}
		} else if (timer.runToExpired()) {
			enterState(entity, STATE_IDLE, timer);
		}
	}

	function enterDeath(entity:Entity, timer:FrameTimer):Void {
		entity.setNum("kState", STATE_DEATH);
		entity.setNum("kSub", 0);
		setExposed(entity, true);
		Ch7Mountain.setTargetWaterFlowX(entity.level, AreaMechanics.MOUNTAIN_WATER_FLOW_X);
		entity.setNum("inkTicks", 0);
		entity.level.darknessLevel = 0.0;

		killAllTentacles(entity);
		killAllLandTentacles(entity);

		entity.level.playSound("killed");
		entity.level.playSound("large_explosion");
		entity.level.screenShake(15, 15);
		entity.level.spawnEffect("starshard_burst", entity.position.x, entity.position.z, {radius: 180.0, color: 0xFFEE66});
		timer.resetTime(5);
	}

	function updateDeath(entity:Entity, timer:FrameTimer):Void {
		var sub = Std.int(entity.getNum("kSub", 0));
		switch (sub) {
			case 0: // START -> LOOP
				if (timer.runToExpired()) {
					entity.setNum("kSub", 1);
					timer.resetTime(90);
					entity.level.playSound("kraken_death");
				}
			case 1: // LOOP -> FALL
				if (timer.runToExpired()) {
					entity.setNum("kSub", 2);
					timer.resetTime(15);
					entity.level.playSound("large_explosion");
					entity.level.spawnVfx("explosion", entity.position.x, entity.position.y + 40, entity.position.z, 0xFF6622, 240.0);
					entity.level.screenShake(30, 15);
				}
			case 2: // FALL -> FALLEN
				if (timer.runToExpired()) {
					entity.setNum("kSub", 3);
					timer.resetTime(60);
					entity.level.playSound("splash_big");
					entity.level.spawnEffect("water_splash", entity.position.x, entity.position.z, {radius: 200.0});
				}
			case 3: // FALLEN -> SINK
				if (timer.runToExpired()) {
					entity.setNum("kSub", 4);
					timer.resetTime(60);
				}
			default: // SINK -> REMOVE & CAMPAIGN COMPLETION (`game_completed`)!
				if (timer.runToExpired()) {
					var level = entity.level;
					// Clear any remaining support enemies
					for (e in level.entities) {
						if (e != entity && !e.removed && !e.isDead && e.type == EntityTypes.ENEMY && e.faction == 1) {
							e.die(new DeathInfo(entity, DamageEffects.MUTE));
							e.remove();
						}
					}
					level.bossBarActive = false;
					level.activeBossId = "";
					level.bgmOverride = "";
					level.playSound("final_item");
					// Unlock main campaign completion (`mvz2:game_completed` / `game_completed`)!
					level.unlockAchievement("mvz2:game_completed");
					level.unlockAchievement("game_completed");
					level.recordStat("mvz2:boss_defeated", VanillaIDs.KRAKEN, 1);
					entity.remove();
				}
		}
	}

	// ---- Boss Helpers ----

	public static function getAdjustZ(level:LevelEngine):Float {
		var mid = (level.maxLaneCount - 1) * 0.5;
		var topLaneZ = level.getEntityLaneZ(0);
		var botLaneZ = level.getEntityLaneZ(level.maxLaneCount - 1);
		return (topLaneZ + botLaneZ) * 0.5 + (mid * 0.0);
	}

	public static function getMouthPosition(kraken:Entity):Vec3 {
		return kraken.position.add(new Vec3(-130.0 * (kraken.faceLeft ? 1.0 : -1.0), 0.0, -20.0));
	}

	static function setExposed(entity:Entity, exposed:Bool):Void {
		entity.isInvincible = !exposed;
		entity.isInvisible = !exposed;
	}

	static function pickWaterLane(entity:Entity):Int {
		var maxL = entity.level.maxLaneCount;
		if (maxL <= 2) return 0;
		return entity.rng.nextInt(1, maxL - 1);
	}

	function spawnDrainageSplashes(entity:Entity, timeoutTicks:Int):Void {
		var bossCol = entity.getColumn();
		var minCol = Std.int(Math.max(0, bossCol - 2));
		var maxCol = Std.int(Math.max(0, bossCol - 1));
		for (c in minCol...(maxCol + 1)) {
			for (l in 1...Std.int(Math.max(2, entity.level.maxLaneCount - 1))) {
				var p = entity.level.getEntityGridPosition(c, l);
				var sp = entity.level.spawn(Ch7Mountain.EFFECT_DRAINAGE_SPLASH, p, entity);
				if (sp != null) {
					sp.faction = entity.faction;
					sp.timeout = timeoutTicks;
					sp.properties.set("mvz2:damage", entity.getDamage() * 0.2);
				}
			}
		}
	}

	function postStateAttack(entity:Entity):Void {
		// Command living tentacles + summon 3 Drowneds across water lanes!
		var tents:Array<Entity> = entity.getField("tentacles");
		if (tents != null) {
			for (t in tents) KrakenTentacleBehaviour.commandAttack(t);
		}
		var spawnCol = Std.int(Math.max(0, entity.getColumn() - 1));
		var pool = [VanillaIDs.DROWNED, VanillaIDs.LEATHER_DROWNED, VanillaIDs.IRON_DROWNED];
		var weights = [6.0, 3.0, 1.0];
		for (k in 0...3) {
			var lane = pickWaterLane(entity);
			var eid = entity.rng.weightedPick(pool, weights);
			if (eid == null || entity.level.getEntityDefinition(eid) == null) eid = VanillaIDs.DROWNED;
			var p = entity.level.getEntityGridPosition(spawnCol, lane);
			var dr = entity.level.spawn(eid, p, entity);
			if (dr != null) {
				dr.faction = entity.faction;
				entity.level.spawnEffect("water_splash", p.x, p.z, {radius: 36.0});
			}
		}
	}

	function resummonTentacles(entity:Entity, count:Int, autoAct:Bool):Void {
		var tents:Array<Entity> = entity.getField("tentacles");
		if (tents == null) {
			tents = [];
			entity.setField("tentacles", tents);
		}
		for (i in 0...count) {
			var t = entity.level.spawn(VanillaIDs.KRAKEN_TENTACLE, entity.position.clone(), entity);
			if (t != null) {
				t.faction = entity.faction;
				t.setBool("autoAct", autoAct);
				t.setNum("nextAction", i % 5);
				tents.push(t);
			}
		}
	}

	function summonLandTentacles(entity:Entity):Void {
		var lts:Array<Entity> = entity.getField("landTentacles");
		if (lts == null) {
			lts = [];
			entity.setField("landTentacles", lts);
		}
		var col = entity.level.maxColumnCount - 1;
		for (cfg in [{lane: 0, up: false}, {lane: entity.level.maxLaneCount - 1, up: true}]) {
			var pos = entity.level.getEntityGridPosition(col, cfg.lane);
			var lt = entity.level.spawn(VanillaIDs.KRAKEN_LAND_TENTACLE, pos, entity);
			if (lt != null) {
				lt.faction = entity.faction;
				lt.setBool("faceUp", cfg.up);
				lts.push(lt);
			}
		}
	}

	static function recallAllTentacles(entity:Entity):Void {
		var tents:Array<Entity> = entity.getField("tentacles");
		if (tents != null) {
			for (t in tents) KrakenTentacleBehaviour.recall(t);
		}
	}

	static function allTentaclesDead(entity:Entity):Bool {
		var tents:Array<Entity> = entity.getField("tentacles");
		if (tents == null) return true;
		for (t in tents) {
			if (t != null && !t.removed && !t.isDead) return false;
		}
		return true;
	}

	static function areAllTentaclesHiddenOrDead(entity:Entity):Bool {
		var tents:Array<Entity> = entity.getField("tentacles");
		if (tents == null) return true;
		for (t in tents) {
			if (t != null && !t.removed && !t.isDead && !KrakenTentacleBehaviour.isHidden(t)) return false;
		}
		return true;
	}

	static function killAllTentacles(entity:Entity):Void {
		var tents:Array<Entity> = entity.getField("tentacles");
		if (tents != null) {
			for (t in tents) {
				if (t != null && !t.removed && !t.isDead) {
					t.isInvincible = false;
					t.die(new DeathInfo(entity, DamageEffects.EXPLOSION | DamageEffects.IGNORE_ARMOR));
				}
			}
			tents.resize(0);
		}
	}

	static function killAllLandTentacles(entity:Entity):Void {
		var lts:Array<Entity> = entity.getField("landTentacles");
		if (lts != null) {
			for (lt in lts) {
				if (lt != null && !lt.removed && !lt.isDead) {
					lt.die(new DeathInfo(entity, DamageEffects.EXPLOSION));
				}
			}
			lts.resize(0);
		}
	}
}
