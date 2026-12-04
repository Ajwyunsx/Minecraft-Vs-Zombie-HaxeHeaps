package mvz2.vanilla.chapters;

import mvz2.vanilla.VanillaContent;
import mvz2.vanilla.VanillaIDs;
import mvz2.vanilla.stages.StageRegistry;
import pvzengine.base.NamespaceID;
import pvzengine.base.PropertyModifier;
import pvzengine.level.Buff;
import pvzengine.level.Damage;
import pvzengine.level.Entity;
import pvzengine.level.EntityBehaviour;
import pvzengine.level.EntityDefinition;
import pvzengine.level.EntityTypes;
import pvzengine.level.LawnGrid;
import pvzengine.level.LevelEngine;
import pvzengine.level.SeedPack;
import pvzengine.tools.Vec3;

typedef PsychicShackleRecord = {
	id:Int,
	col:Int,
	lane:Int,
	x:Float,
	z:Float,
	requiredEntityId:String,
	remainingTicks:Int
};

typedef BrokenTileRecord = {
	col:Int,
	lane:Int,
	remainingTicks:Int,
	radiation:Bool,
	origVoid:Bool
};

typedef PalaceLevelState = {
	shackles:Array<PsychicShackleRecord>,
	brokenTiles:Array<BrokenTileRecord>,
	nextShackleId:Int
};

/**
 * Wave 3 — Chapter 6: Palace of the Earth Spirits (地灵殿 / Palace)
 * Complete 1:1 MVZ2 release-0.7 implementation:
 *   1. All 9 Palace Contraptions + Snipenser (10 total):
 *      - Transfenser (Shooter/Aimer transform via Trigger, Spectral Arrows, Glowing Laser & Mega Glowing Laser Evoke)
 *      - Gravelpult (Flint/Gravel catapult lob ignoring shields, GravelOnFace 5s stun, Lawn-wide Gravel Evoke)
 *      - CursedCandle (Melee-triggered Curse DoT + Death Explosion; Evoke doubles blast damage & radius to Nuke tier)
 *      - StoneEye (Front-lane Slowing Gaze Aura freezing Skeleton Statues; Petrify Laser / Ultimate Petrify Beam Evoke)
 *      - BrickCannon (Upgrade from Gravelpult; Trigger launches CannonMissile 1800 AoE; Evoke instant Danger Missile w/ 36 fire charges)
 *      - CoolingCell (Instant tool cooling contraption's matching SeedPack by 900 ticks + extinguishing Hellfire)
 *      - AmethystPylon (Pointy head pricks LockedChest; 1x..4x Light Amplification piercing laser; Master Spark Evoke + 30s overload)
 *      - Nuke (Trigger/Fire-ignited 280-radius 1800 nuclear blast + BrokenTile; Evoked lawn-wide instakill + 3x3 BrokenTiles)
 *      - NetherReactorCore (Diagonal + Orthogonal formation reactor producing Starshards; Evoke summons 4 allied Nether guardians)
 *      - Snipenser (Directional rapid/spread upgrade contraption used in Heavy Weapon minigame & upgrades)
 *   2. All 11 Palace Enemies:
 *      - ShadowCell (Flies at y=20, 100 DPS if grounded, splits into 2 SmallShadowCells on adjacent lanes on death)
 *      - SkeletonStatue (Speed 3, freezes under StoneEye gaze, collapses into reviving rubble on first death)
 *      - Hacker (512 HP Wither Skeleton; stops on lawn to hack & short-circuit backline contraptions for 32s)
 *      - ZombieCat (9 lives / 8 self-revivals, 50%/100% chance to spawn WispFly on true death)
 *      - WispFly (Flying fire-immune light-source fly that self-destructs on melee contact)
 *      - NetherHunter (Ranged flaming-arrow archer)
 *      - NetherMage (Ranged Fire/Frost/Lightning elemental caster)
 *      - LockedChestBalloon (Floating balloon carrying zombie/boss; popping drops passenger & stuns LockedChest 10s)
 *      - RollingHayBale (Crushes contraptions & carts; instakilled by Fire or Wind)
 *      - RollingWood (Crushes contraptions & carts; instakilled by Fire)
 *      - RollingStone (Crushes contraptions & carts; instakilled by Impact/Crush/Explosion)
 *   3. Area Cart:
 *      - CorpseCart (Lane-clearing cart spawning friendly Zombies every 0.5s while rolling)
 *   4. Chapter 6 Projectiles & Pickups:
 *      - SpectralArrow, Flint, Gravel, CannonMissile, LockedChestTrash, ExplosiveSoul, LockedChestPickup
 *   5. Bosses:
 *      - LockedChest (Stage palace_11 + locked_chests_revenge): 18000 HP, 2 Phases (75% shift),
 *        Blueprint Locking (SeedPack.lock + lock_chain VFX), PsychicShackle Chain/Bind + Key/Unlock counterplay,
 *        Charge, HighJump Smash + PointyHead prick counterplay, SpitTrash -> Cough -> SpecialAttack/Release,
 *        Camera Petrify, SpitZombieBlueprints, PayToWin Extortion (FiveSmashes / Hyperbeam / FourSouls),
 *        5 Phase-2 Jokes (Bombard, ChooseYourFate Biohazard, SummonWither -> PinkWither, Giantize 8x, FireBreath),
 *        BossResistance, Boss HP theme "locked_chest", up to 3 revives, Tired state, and full death sequence!
 *      - PinkWither (Cameo summoned by LockedChest SummonWither joke)
 */
class Ch6Palace {
	public static inline final CHAPTER_ID = "palace";
	public static inline final BOSS_HP_THEME = "locked_chest";
	public static inline final LOCK_TICKS:Int = 900; // BlueprintLockBuff.LOCK_TIME_SECONDS = 30s @ 30 TPS
	public static inline final BROKEN_TILE_TICKS:Int = 5400; // BrokenTileBuff.MAX_TIMEOUT_SECONDS = 180s

	static var registered:Bool = false;
	static final levelStates:Map<Int, PalaceLevelState> = new Map();
	static final levelIdMap:Array<{level:LevelEngine, id:Int}> = [];
	static var nextLevelKey:Int = 1;

	/** Entry point: registers Chapter 6 Palace hooks on VanillaContent. */
	public static function register():Void {
		if (!registered) {
			registered = true;
		}
		VanillaContent.registerChapterHooks({
			chapterId: CHAPTER_ID,
			register: registerEntities,
			onStageStart: onStageStart,
			onStageUpdate: onStageUpdate,
			onBossSpawn: onBossSpawn
		});
	}

	/** Optional convenience binding onto a specific StageRegistry instance's bossSpawnHooks map. */
	public static function registerStageHooks(registry:StageRegistry):Void {
		if (registry == null) return;
		var hook = function(level:LevelEngine, spec:StageSpec):Null<Entity> {
			return spawnLockedChestForStage(level, spec != null ? spec.id : VanillaIDs.STAGE_PALACE_11);
		};
		registry.registerBossSpawnHook(VanillaIDs.STAGE_PALACE_11, hook);
		registry.registerBossSpawnHook(VanillaIDs.STAGE_LOCKED_CHESTS_REVENGE, hook);
		registry.registerBossSpawnHook(VanillaIDs.LOCKED_CHEST, hook);
	}

	public static function getLevelState(level:LevelEngine):PalaceLevelState {
		var lid = -1;
		for (pair in levelIdMap) {
			if (pair.level == level) {
				lid = pair.id;
				break;
			}
		}
		if (lid < 0) {
			lid = nextLevelKey++;
			levelIdMap.push({level: level, id: lid});
		}
		var st = levelStates.get(lid);
		if (st == null) {
			st = {
				shackles: [],
				brokenTiles: [],
				nextShackleId: 1
			};
			levelStates.set(lid, st);
		}
		return st;
	}

	static function resetLevelState(level:LevelEngine):Void {
		var st = getLevelState(level);
		st.shackles.resize(0);
		st.brokenTiles.resize(0);
		st.nextShackleId = 1;
	}

	static function onStageStart(level:LevelEngine, stageId:String):Void {
		resetLevelState(level);
	}

	static function onStageUpdate(level:LevelEngine, stageId:String):Void {
		updateLevelHazards(level);
	}

	static function onBossSpawn(level:LevelEngine, stageId:String):Null<Entity> {
		if (stageId == VanillaIDs.STAGE_PALACE_11 || stageId == VanillaIDs.STAGE_LOCKED_CHESTS_REVENGE || stageId == VanillaIDs.LOCKED_CHEST) {
			return spawnLockedChestForStage(level, stageId);
		}
		return null;
	}

	public static function spawnLockedChestForStage(level:LevelEngine, stageId:String):Null<Entity> {
		if (level == null) return null;
		if (level.getEntityDefinition(VanillaIDs.LOCKED_CHEST) == null) {
			registerEntities(level);
			level.bindBehavioursToDefinitions();
		}
		var col = Std.int(Math.min(7, level.maxColumnCount - 1));
		var lane = Std.int(Math.min(3, Math.floor(level.maxLaneCount * 0.5)));
		var pos = level.getEntityGridPosition(col, lane);
		var isAdventure = (stageId == VanillaIDs.STAGE_PALACE_11);
		var boss = LockedChestBehaviour.smashAppear(level, new Vec3(pos.x, pos.y + 420.0, pos.z), null, false, 0, isAdventure);
		if (boss != null) {
			level.bossBarActive = true;
			level.activeBossId = VanillaIDs.LOCKED_CHEST;
			level.bossHpTheme = BOSS_HP_THEME;
			level.bgmOverride = VanillaIDs.BGM_PALACE_BOSS;
			level.notifyBossHpChanged(boss);
		}
		return boss;
	}

	/** Registers all Chapter 6 contraptions, enemies, cart, projectiles, pickup, and bosses on LevelEngine. */
	public static function registerEntities(engine:LevelEngine):Void {
		if (engine == null) return;

		// ---- 1. Chapter 6 Projectiles (6) ----
		registerCustomProjectile(engine, VanillaIDs.SPECTRAL_ARROW, new Ch6SpectralArrowBehaviour(), 20.0, 10.0, 0.0, 900);
		registerCustomProjectile(engine, VanillaIDs.FLINT, new Ch6FlintBehaviour(), 20.0, 10.0, 1.0, 300);
		registerCustomProjectile(engine, VanillaIDs.GRAVEL, new Ch6GravelBehaviour(), 40.0, 10.0, 1.0, 300);
		registerCustomProjectile(engine, VanillaIDs.CANNON_MISSILE, new Ch6CannonMissileBehaviour(), 1800.0, 30.0, 0.0, 180);
		registerCustomProjectile(engine, VanillaIDs.LOCKED_CHEST_TRASH, new Ch6LockedChestTrashBehaviour(), 35.0, 12.0, 1.0, 240);
		registerCustomProjectile(engine, VanillaIDs.EXPLOSIVE_SOUL, new Ch6ExplosiveSoulBehaviour(), 100.0, 10.0, 0.0, 240);

		// ---- 2. Chapter 6 Pickups (1) ----
		VanillaContent.registerPickup(engine, VanillaIDs.LOCKED_CHEST_PICKUP, new Ch6LockedChestPickupBehaviour(), {
			maxTimeout: 150,
			includeCommonBehaviour: false
		});

		// ---- 3. All 9 Palace Contraptions + Snipenser (10 total) ----
		var transDef = VanillaContent.registerContraption(engine, VanillaIDs.TRANSFENSER, new Ch6TransfenserBehaviour(), {
			cost: 175,
			maxHealth: 300.0,
			damage: 20.0,
			rechargeId: VanillaIDs.RECHARGE_SHORT,
			isTriggerable: true,
			onTrigger: Ch6TransfenserBehaviour.onTrigger
		});
		transDef.properties.set("mvz2:projectileId", NamespaceID.parse(VanillaIDs.SPECTRAL_ARROW));
		transDef.properties.set("mvz2:isLightSource", true);
		transDef.properties.set("mvz2:lightRange", new Vec3(256, 256, 256));
		transDef.properties.set("mvz2:shotOffset", new Vec3(25, 30, 0));
		transDef.properties.set("mvz2:shotVelocity", new Vec3(10, 0, 0));

		var gravDef = VanillaContent.registerContraption(engine, VanillaIDs.GRAVELPULT, new Ch6GravelpultBehaviour(), {
			cost: 100,
			maxHealth: 300.0,
			damage: 20.0,
			rechargeId: VanillaIDs.RECHARGE_SHORT
		});
		gravDef.properties.set("mvz2:projectileId", NamespaceID.parse(VanillaIDs.FLINT));
		gravDef.properties.set("mvz2:shotOffset", new Vec3(-10, 35, 0));
		gravDef.properties.set("mvz2:range", 80000.0);

		var candleDef = VanillaContent.registerContraption(engine, VanillaIDs.CURSED_CANDLE, new Ch6CursedCandleBehaviour(), {
			cost: 75,
			maxHealth: 300.0,
			damage: 20.0,
			rechargeId: VanillaIDs.RECHARGE_LONG
		});
		candleDef.properties.set("mvz2:range", 120.0);
		candleDef.properties.set("mvz2:isFire", true);
		candleDef.properties.set("mvz2:isLightSource", true);
		candleDef.properties.set("mvz2:lightRange", new Vec3(80, 80, 80));
		candleDef.properties.set("mvz2:canDeactive", false);

		var eyeDef = VanillaContent.registerContraption(engine, VanillaIDs.STONE_EYE, new Ch6StoneEyeBehaviour(), {
			cost: 125,
			maxHealth: 2000.0,
			rechargeId: VanillaIDs.RECHARGE_LONG
		});
		eyeDef.properties.set("mvz2:range", 80.0);
		eyeDef.properties.set("mvz2:defensive", true);

		var cannonDef = VanillaContent.registerContraption(engine, VanillaIDs.BRICK_CANNON, new Ch6BrickCannonBehaviour(), {
			cost: 500,
			maxHealth: 300.0,
			damage: 1800.0,
			rechargeId: VanillaIDs.RECHARGE_VERY_LONG,
			placement: "mvz2:brick_cannon",
			upgradeFrom: VanillaIDs.GRAVELPULT,
			isTriggerable: true,
			onTrigger: Ch6BrickCannonBehaviour.onTrigger
		});
		cannonDef.properties.set("mvz2:range", 120.0);
		cannonDef.properties.set("mvz2:projectileId", NamespaceID.parse(VanillaIDs.CANNON_MISSILE));
		cannonDef.properties.set("mvz2:shotOffset", new Vec3(-40, 100, 5));
		cannonDef.properties.set("mvz2:shotVelocity", new Vec3(0, 30, 0));

		var coolDef = VanillaContent.registerContraption(engine, VanillaIDs.COOLING_CELL, new Ch6CoolingCellBehaviour(), {
			cost: 75,
			maxHealth: 300.0,
			rechargeId: VanillaIDs.RECHARGE_LONG,
			placement: "mvz2:cooling_cell"
		});
		coolDef.properties.set("mvz2:maxTimeout", 30);
		coolDef.properties.set("mvz2:invincible", true);
		coolDef.properties.set("mvz2:invisible", true);
		coolDef.properties.set("mvz2:no_evoke", true);

		var pylonDef = VanillaContent.registerContraption(engine, VanillaIDs.AMETHYST_PYLON, new Ch6AmethystPylonBehaviour(), {
			cost: 125,
			maxHealth: 300.0,
			damage: 10.0,
			rechargeId: VanillaIDs.RECHARGE_SHORT
		});
		pylonDef.properties.set("mvz2:range", 80000.0);
		pylonDef.properties.set("mvz2:blocksJump", true);
		pylonDef.properties.set("mvz2:has_pointy_head", true);
		pylonDef.properties.set("mvz2:shotOffset", new Vec3(25, 52, 0));

		var nukeDef = VanillaContent.registerContraption(engine, VanillaIDs.NUKE, new Ch6NukeBehaviour(), {
			cost: 125,
			maxHealth: 300.0,
			damage: 1800.0,
			rechargeId: VanillaIDs.RECHARGE_VERY_LONG,
			isTriggerable: true,
			onTrigger: Ch6NukeBehaviour.onTrigger
		});
		nukeDef.properties.set("mvz2:range", 280.0);
		nukeDef.properties.set("mvz2:dynamite", true);
		nukeDef.properties.set("mvz2:instantTrigger", true);
		nukeDef.properties.set("mvz2:canDeactive", false);

		var coreDef = VanillaContent.registerContraption(engine, VanillaIDs.NETHER_REACTOR_CORE, new Ch6NetherReactorCoreBehaviour(), {
			cost: 125,
			maxHealth: 300.0,
			rechargeId: VanillaIDs.RECHARGE_VERY_LONG
		});
		coreDef.properties.set("mvz2:lightRange", new Vec3(256, 256, 256));
		coreDef.properties.set("mvz2:loyal", true);

		var snipDef = VanillaContent.registerContraption(engine, VanillaIDs.SNIPENSER, new Ch6SnipenserBehaviour(), {
			cost: 100,
			maxHealth: 300.0,
			damage: 80.0,
			rechargeId: VanillaIDs.RECHARGE_VERY_LONG,
			placement: "mvz2:upgrade",
			upgradeFrom: VanillaIDs.DISPENSER
		});
		snipDef.properties.set("mvz2:shotOffset", new Vec3(25, 30, 0));
		snipDef.properties.set("mvz2:shotVelocity", new Vec3(20, 0, 0));
		snipDef.properties.set("mvz2:projectileId", NamespaceID.parse(VanillaIDs.ARROW));

		// ---- 4. All 11 Palace Enemies ----
		var shadowDef = VanillaContent.registerEnemy(engine, VanillaIDs.SHADOW_CELL, new Ch6ShadowCellBehaviour(), {
			maxHealth: 600.0,
			damage: 100.0,
			speed: 1.0,
			shell: "mvz2:shadow",
			isFlying: true
		});
		shadowDef.properties.set("mvz2:size", new Vec3(48, 48, 48));
		shadowDef.properties.set("mvz2:deathSound", NamespaceID.parse("mvz2:juicy"));
		ensureEnemyCommon(engine, shadowDef);

		var statueDef = VanillaContent.registerEnemy(engine, VanillaIDs.SKELETON_STATUE, new Ch6SkeletonStatueBehaviour(), {
			maxHealth: 200.0,
			damage: 100.0,
			speed: 3.0,
			shell: "mvz2:stone"
		});
		statueDef.properties.set("mvz2:deathSound", NamespaceID.parse("mvz2:stone"));
		ensureEnemyCommon(engine, statueDef);

		var hackerDef = VanillaContent.registerEnemy(engine, VanillaIDs.HACKER, new Ch6HackerBehaviour(), {
			maxHealth: 512.0,
			damage: 100.0,
			speed: 1.0,
			shell: "mvz2:wither_bone"
		});
		hackerDef.properties.set("mvz2:size", new Vec3(38, 103, 38));
		hackerDef.properties.set("mvz2:deathSound", NamespaceID.parse("mvz2:wither_skeleton_death"));
		ensureEnemyCommon(engine, hackerDef);

		var catDef = VanillaContent.registerEnemy(engine, VanillaIDs.ZOMBIE_CAT, new Ch6ZombieCatBehaviour(), {
			maxHealth: 100.0,
			damage: 100.0,
			speed: 1.0,
			shell: "mvz2:flesh"
		});
		catDef.properties.set("mvz2:size", new Vec3(48, 34, 24));
		catDef.properties.set("mvz2:deathSound", NamespaceID.parse("mvz2:zombie_cat_death"));
		ensureEnemyCommon(engine, catDef);

		var flyDef = VanillaContent.registerEnemy(engine, VanillaIDs.WISP_FLY, new Ch6WispFlyBehaviour(), {
			maxHealth: 100.0,
			damage: 100.0,
			speed: 2.0,
			shell: "mvz2:flesh",
			isFlying: true
		});
		flyDef.properties.set("mvz2:size", new Vec3(24, 24, 24));
		flyDef.properties.set("mvz2:isFire", true);
		flyDef.properties.set("mvz2:immune_fire", true);
		flyDef.properties.set("mvz2:isLightSource", true);
		flyDef.properties.set("mvz2:lightRange", new Vec3(48, 48, 48));
		flyDef.properties.set("mvz2:deathSound", NamespaceID.parse("mvz2:fire"));
		ensureEnemyCommon(engine, flyDef);

		var hunterDef = VanillaContent.registerEnemy(engine, VanillaIDs.NETHER_HUNTER, new Ch6NetherHunterBehaviour(), {
			maxHealth: 200.0,
			damage: 100.0,
			speed: 1.0,
			shell: "mvz2:wither_bone"
		});
		hunterDef.properties.set("mvz2:shotOffset", new Vec3(10, 50, 0));
		hunterDef.properties.set("mvz2:shotVelocity", new Vec3(15, 0, 0));
		hunterDef.properties.set("mvz2:deathSound", NamespaceID.parse("mvz2:wither_skeleton_death"));
		ensureEnemyCommon(engine, hunterDef);

		var mageDef = VanillaContent.registerEnemy(engine, VanillaIDs.NETHER_MAGE, new Ch6NetherMageBehaviour(), {
			maxHealth: 200.0,
			damage: 100.0,
			speed: 1.0,
			shell: "mvz2:wither_bone"
		});
		mageDef.properties.set("mvz2:shotOffset", new Vec3(10, 54, 0));
		mageDef.properties.set("mvz2:shotVelocity", new Vec3(15, 0, 0));
		mageDef.properties.set("mvz2:deathSound", NamespaceID.parse("mvz2:wither_skeleton_death"));
		ensureEnemyCommon(engine, mageDef);

		var balloonDef = VanillaContent.registerEnemy(engine, VanillaIDs.LOCKED_CHEST_BALLOON, new Ch6BalloonBehaviour(), {
			maxHealth: 1.0,
			damage: 0.0,
			speed: 2.0,
			shell: "mvz2:leather",
			isFlying: true,
			includeCoreBehaviour: false
		});
		balloonDef.properties.set("mvz2:harmless", true);
		balloonDef.properties.set("mvz2:remove_when_enter_house", true);
		balloonDef.properties.set("mvz2:deathSound", NamespaceID.parse("mvz2:balloon_pop"));
		stripBehaviourId(balloonDef, "mvz2:enemy_common");

		var hayDef = VanillaContent.registerEnemy(engine, VanillaIDs.ROLLING_HAY_BALE, new Ch6RollingGiantBlockBehaviour(VanillaIDs.ROLLING_HAY_BALE, true, false, true), {
			maxHealth: 3000.0,
			damage: 1000000.0,
			speed: 2.0,
			shell: "mvz2:grass",
			includeCoreBehaviour: false
		});
		setupRollingProps(hayDef, "mvz2:grass");

		var woodDef = VanillaContent.registerEnemy(engine, VanillaIDs.ROLLING_WOOD, new Ch6RollingGiantBlockBehaviour(VanillaIDs.ROLLING_WOOD, true, false, false), {
			maxHealth: 3000.0,
			damage: 1000000.0,
			speed: 2.0,
			shell: "mvz2:wood",
			includeCoreBehaviour: false
		});
		setupRollingProps(woodDef, "mvz2:wood");

		var stoneDef = VanillaContent.registerEnemy(engine, VanillaIDs.ROLLING_STONE, new Ch6RollingGiantBlockBehaviour(VanillaIDs.ROLLING_STONE, false, true, false), {
			maxHealth: 3000.0,
			damage: 1000000.0,
			speed: 2.0,
			shell: "mvz2:stone",
			includeCoreBehaviour: false
		});
		setupRollingProps(stoneDef, "mvz2:stone");

		// ---- 5. Chapter 6 Area Cart: CorpseCart ----
		var cartDef = VanillaContent.registerCart(engine, VanillaIDs.CORPSE_CART, new Ch6CorpseCartBehaviour(), {
			speed: 16.0,
			includeCommonBehaviour: true
		});
		ensureCartCommon(engine, cartDef);

		// ---- 6. Bosses: LockedChest + PinkWither ----
		var bossDef = VanillaContent.registerBoss(engine, VanillaIDs.LOCKED_CHEST, new LockedChestBehaviour(), {
			maxHealth: 18000.0,
			hpTheme: BOSS_HP_THEME,
			bgmTrack: VanillaIDs.BGM_PALACE_BOSS,
			bgmPhase2Track: VanillaIDs.BGM_PALACE_BOSS,
			shell: "mvz2:wood"
		});
		bossDef.properties.set("mvz2:gravity", 2.0);
		bossDef.properties.set("mvz2:damage", 100.0);
		bossDef.properties.set("mvz2:size", new Vec3(48, 56, 72));
		bossDef.properties.set("mvz2:shotOffset", new Vec3(0, 30, 0));

		var pinkDef = VanillaContent.registerBoss(engine, VanillaIDs.PINK_WITHER, new Ch6PinkWitherBehaviour(), {
			maxHealth: 12000.0,
			hpTheme: "wither",
			shell: "mvz2:wither_bone"
		});
		pinkDef.properties.set("mvz2:gravity", 0.0);
		pinkDef.properties.set("mvz2:invincible", true);
		pinkDef.properties.set("mvz2:invisible", true);
		pinkDef.properties.set("mvz2:dont_count_boss_hp", true);
	}

	static function registerCustomProjectile(
		engine:LevelEngine,
		id:String,
		beh:EntityBehaviour,
		damage:Float,
		speed:Float,
		gravity:Float,
		maxTimeout:Int
	):EntityDefinition {
		var def = VanillaContent.registerProjectile(engine, id, beh, {
			damage: damage,
			speed: speed,
			gravity: gravity,
			maxTimeout: maxTimeout,
			includeCommonBehaviour: false
		});
		stripBehaviourId(def, "mvz2:projectile_common");
		return def;
	}

	static function setupRollingProps(def:EntityDefinition, soundId:String):Void {
		def.properties.set("mvz2:size", new Vec3(100, 100, 40));
		def.properties.set("mvz2:harmless", true);
		def.properties.set("mvz2:remove_when_enter_house", true);
		def.properties.set("mvz2:deathSound", NamespaceID.parse(soundId));
		stripBehaviourId(def, "mvz2:enemy_common");
	}

	static function stripBehaviourId(def:EntityDefinition, behFullId:String):Void {
		var i = def.behaviourIds.length - 1;
		while (i >= 0) {
			if (def.behaviourIds[i].full == behFullId) def.behaviourIds.splice(i, 1);
			i--;
		}
		var j = def.behaviours.length - 1;
		while (j >= 0) {
			if (def.behaviours[j].id.full == behFullId) def.behaviours.splice(j, 1);
			j--;
		}
	}

	static function ensureEnemyCommon(engine:LevelEngine, def:EntityDefinition):Void {
		var core = engine.behaviourDefs.get("mvz2:enemy_common");
		if (core == null) return;
		var hasId = false;
		for (bid in def.behaviourIds) {
			if (bid.full == "mvz2:enemy_common") {
				hasId = true;
				break;
			}
		}
		if (!hasId) def.behaviourIds.unshift(core.id);
		if (def.behaviours.indexOf(core) < 0) def.behaviours.unshift(core);
	}

	static function ensureCartCommon(engine:LevelEngine, def:EntityDefinition):Void {
		var core = engine.behaviourDefs.get("mvz2:cart_common");
		if (core == null) return;
		var hasId = false;
		for (bid in def.behaviourIds) {
			if (bid.full == "mvz2:cart_common") {
				hasId = true;
				break;
			}
		}
		if (!hasId) def.behaviourIds.unshift(core.id);
		if (def.behaviours.indexOf(core) < 0) def.behaviours.unshift(core);
	}

	// =========================================================================
	// SHARED CHAPTER 6 STATUS & HAZARD HELPERS
	// =========================================================================

	public static inline function getEnemySpawnX(level:LevelEngine):Float {
		return level.area != null ? level.area.enemySpawnX : 1080.0;
	}

	public static inline function getLawnCenterX(level:LevelEngine):Float {
		return level.gridLeftX + level.maxColumnCount * level.gridWidth * 0.5;
	}

	public static inline function getLawnCenterZ(level:LevelEngine):Float {
		return level.gridBottomZ + level.maxLaneCount * level.gridHeight * 0.5;
	}

	public static function getLobVelocityByTime(start:Vec3, target:Vec3, ticks:Int, gravity:Float):Vec3 {
		var t = ticks > 1 ? (ticks : Float) : 1.0;
		var vx = (target.x - start.x) / t;
		var vz = (target.z - start.z) / t;
		var vy = (target.y - start.y) / t + 0.5 * gravity * t;
		return new Vec3(vx, vy, vz);
	}

	/** Applies TransfenserGlowingBuff (1.5x damage taken + yellow light source) for `ticks`. */
	public static function inflictGlowing(target:Entity, ticks:Int):Void {
		if (target == null || target.removed || target.isDead || ticks <= 0) return;
		var cur = Std.int(target.getNum("glowingTicks", 0));
		if (ticks > cur) target.setNum("glowingTicks", ticks);
		target.glowAmount = 1.0;

		for (b in target.buffs) {
			if (b.definition.id.full == "mvz2:transfenser_glowing") {
				if (b.remainingTicks < ticks) b.remainingTicks = ticks;
				return;
			}
		}
		target.setNum("glowLastHp", target.health);
		target.addBuff(new Buff(TransfenserGlowingBuffDef.INSTANCE, ticks));
	}

	/** Applies GravelOnFace stun (5s AI freeze) to an enemy. */
	public static function inflictGravelOnFace(target:Entity, ticks:Int = 150):Void {
		if (target == null || target.removed || target.isDead) return;
		if (target.type != EntityTypes.ENEMY) return;
		if (!target.properties.getBool("mvz2:canDeactive", true)) return;
		target.applyPetrify(ticks);
		target.setNum("gravelOnFaceTicks", Math.max(target.getNum("gravelOnFaceTicks", 0), ticks));
		target.level.playSound("butter");
		target.level.spawnEffect("petrify_dust", target.position.x, target.position.z, {color: 0xC8B89A, radius: 28});
	}

	/** Applies CursedCandleBuff (20 fire DoT/sec + 900/1800 death explosion against same faction). */
	public static function inflictCursedCandle(target:Entity, fireDamage:Float, explosionDamage:Float, explosionRange:Float, evoked:Bool):Void {
		if (target == null || target.removed || target.isDead) return;
		target.setNum("cursedFireDmg", fireDamage);
		target.setNum("cursedExpDmg", target.getNum("cursedExpDmg", 0) + explosionDamage);
		target.setNum("cursedExpRange", Math.max(target.getNum("cursedExpRange", 0), explosionRange));
		target.setBool("cursedEvoked", target.getBool("cursedEvoked", false) || evoked);
		target.setBool("cursedExploded", false);
		target.setNum("cursedTickTimer", 30);

		for (b in target.buffs) {
			if (b.definition.id.full == "mvz2:cursed_candle_buff") return;
		}
		target.addBuff(new Buff(CursedCandleBuffDef.INSTANCE, -1));
	}

	/** Marks a tile broken for 180s (Nuke / LockedChest FiveSmashes), destroying entities on it. */
	public static function breakTile(level:LevelEngine, col:Int, lane:Int, ?source:Entity, radiation:Bool = false):Void {
		var grid = level.getGrid(col, lane);
		if (grid == null) return;
		var toKill:Array<Entity> = [];
		for (layerKey in [LawnGrid.LAYER_MAIN, LawnGrid.LAYER_CARRIER, LawnGrid.LAYER_PROTECTOR, LawnGrid.LAYER_UPGRADE]) {
			var ent = grid.getEntity(layerKey);
			if (ent != null && ent != source && !ent.removed && toKill.indexOf(ent) < 0) {
				toKill.push(ent);
			}
		}
		for (ent in toKill) {
			ent.die(new DeathInfo(source, DamageEffects.EXPLOSION | DamageEffects.IGNORE_ARMOR));
			ent.remove();
		}

		var st = getLevelState(level);
		for (rec in st.brokenTiles) {
			if (rec.col == col && rec.lane == lane) {
				rec.remainingTicks = BROKEN_TILE_TICKS;
				rec.radiation = rec.radiation || radiation;
				grid.isVoid = true;
				return;
			}
		}
		st.brokenTiles.push({
			col: col,
			lane: lane,
			remainingTicks: BROKEN_TILE_TICKS,
			radiation: radiation,
			origVoid: grid.isVoid
		});
		grid.isVoid = true;
	}

	public static function isTileBroken(level:LevelEngine, col:Int, lane:Int):Bool {
		var st = getLevelState(level);
		for (rec in st.brokenTiles) {
			if (rec.col == col && rec.lane == lane && rec.remainingTicks > 0) return true;
		}
		return false;
	}

	/** Spawns a PsychicShackle on (col, lane) binding contraptions in 200x200 until requiredEntityId is placed or unlocked. */
	public static function spawnPsychicShackle(level:LevelEngine, col:Int, lane:Int, requiredEntityId:String):PsychicShackleRecord {
		var st = getLevelState(level);
		var pos = level.getEntityGridPosition(col, lane);
		var rec:PsychicShackleRecord = {
			id: st.nextShackleId++,
			col: col,
			lane: lane,
			x: pos.x,
			z: pos.z,
			requiredEntityId: requiredEntityId,
			remainingTicks: 900
		};
		st.shackles.push(rec);
		level.spawnEffect("lock_chain", pos.x, pos.z, {radius: 100.0, color: 0xAA66FF});
		return rec;
	}

	/** Counterplay helper: unlocks all locked SeedPacks & breaks PsychicShackles (e.g., via Starshard/Key unlock). */
	public static function unlockAllChains(level:LevelEngine, ?spendStarshard:Bool = false):Int {
		if (level == null) return 0;
		if (spendStarshard) {
			if (level.starshards <= 0) return 0;
			level.addStarshard(-1);
		}
		var broken = 0;
		for (sp in level.seedPacks) {
			if (sp.isLocked()) {
				sp.lockedTicks = 0;
				broken++;
			}
		}
		var st = getLevelState(level);
		while (st.shackles.length > 0) {
			var sh = st.shackles.pop();
			level.spawnEffect("lock_chain", sh.x, sh.z, {radius: 70.0, color: 0xFFDD66});
			broken++;
		}
		if (broken > 0) {
			level.playSound("chains_break");
			var boss = level.getActiveBoss();
			if (boss != null && boss.definition.id.full == VanillaIDs.LOCKED_CHEST && spendStarshard) {
				LockedChestBehaviour.stun(boss, 5.0);
			}
		}
		return broken;
	}

	/** Ticks active Palace hazards (PsychicShackles & BrokenTiles). Called automatically in onStageUpdate and boss updates. */
	public static function updateLevelHazards(level:LevelEngine):Void {
		var st = getLevelState(level);
		var lastTick = level.tickCount;
		// Guard against double-updating on the same tick
		var key = "palaceHazardTick";
		for (e in level.entities) {
			if (e.customData.exists(key) && Std.int(e.getNum(key, -1)) == lastTick) return;
		}
		if (level.entities.length > 0) {
			level.entities[0].setNum(key, lastTick);
		}

		// 1. Update PsychicShackles (disable contraptions in 200x200 box; break if requiredEntityId placed on tile!)
		var si = st.shackles.length - 1;
		while (si >= 0) {
			var sh = st.shackles[si];
			var unlocked = false;
			var grid = level.getGrid(sh.col, sh.lane);
			if (grid != null) {
				var mainEnt = grid.getMainEntity();
				if (mainEnt != null && mainEnt.definition.id.full == sh.requiredEntityId) {
					unlocked = true;
				}
			}
			sh.remainingTicks--;
			if (unlocked || sh.remainingTicks <= 0) {
				level.playSound("chains_break");
				level.spawnEffect("lock_chain", sh.x, sh.z, {radius: 64.0, color: 0xFFDD66});
				st.shackles.splice(si, 1);
			} else {
				for (e in level.entities) {
					if (e.removed || e.isDead || e.type != EntityTypes.PLANT) continue;
					if (!e.properties.getBool("mvz2:canDeactive", true)) continue;
					if (Math.abs(e.position.x - sh.x) <= 100.0 && Math.abs(e.position.z - sh.z) <= 100.0) {
						if (e.shockedTicks < 6) e.shockedTicks = 6;
					}
				}
			}
			si--;
		}

		// 2. Update BrokenTiles (restore tile after 180s = 5400 ticks)
		var bi = st.brokenTiles.length - 1;
		while (bi >= 0) {
			var bt = st.brokenTiles[bi];
			bt.remainingTicks--;
			if (bt.remainingTicks <= 0) {
				var g = level.getGrid(bt.col, bt.lane);
				if (g != null) g.isVoid = bt.origVoid;
				st.brokenTiles.splice(bi, 1);
			}
			bi--;
		}
	}

	/** Helper: AoE explosion damaging targets matching filter. */
	public static function explodeAoE(
		level:LevelEngine,
		center:Vec3,
		radius:Float,
		damage:Float,
		effects:Int,
		?source:Entity,
		targetFaction:Int = 1,
		includePlants:Bool = false
	):Int {
		var hit = 0;
		var snap = level.entities.copy();
		for (other in snap) {
			if (other.removed || other.isDead || other.isInvincible) continue;
			if (other.faction != targetFaction) continue;
			if (!includePlants && !EntityTypes.isEnemyType(other.type)) continue;
			if (includePlants && other.type != EntityTypes.PLANT && other.type != EntityTypes.OBSTACLE && !EntityTypes.isEnemyType(other.type)) continue;
			if (center.distXZ(other.position) <= radius) {
				level.damageEntity(other, damage, effects, source);
				hit++;
			}
		}
		return hit;
	}
}

// =============================================================================
// CHAPTER 6 SHARED BUFFS (TransfenserGlowing, CursedCandle)
// =============================================================================

class TransfenserGlowingBuffDef extends BuffDefinition {
	public static final INSTANCE = new TransfenserGlowingBuffDef();

	public function new() {
		super(NamespaceID.parse("mvz2:transfenser_glowing"));
		addModifier(new PropertyModifier("mvz2:isLightSource", Set, true));
		addModifier(new PropertyModifier("mvz2:lightRange", Set, new Vec3(256, 256, 256)));
	}

	override public function onUpdate(buff:Buff, entity:Entity):Void {
		if (entity.removed || entity.isDead) {
			buff.remainingTicks = 0;
			return;
		}
		var rem = Std.int(entity.getNum("glowingTicks", 0)) - 1;
		entity.setNum("glowingTicks", rem > 0 ? rem : 0);
		entity.glowAmount = rem > 0 ? 0.85 : 0.0;

		// Exact 1.5x damage amplification: whenever HP drops while glowing, apply +50% bonus damage!
		var lastHp = entity.getNum("glowLastHp", entity.health);
		if (entity.health < lastHp) {
			var loss = lastHp - entity.health;
			var bonus = loss * 0.5;
			if (bonus > 0.01 && !entity.isDead) {
				entity.takeDamage(new DamageInput(bonus, DamageEffects.MUTE | DamageEffects.NO_DAMAGE_BLINK | DamageEffects.IGNORE_ARMOR, null));
			}
		}
		entity.setNum("glowLastHp", entity.health);
	}
}

class CursedCandleBuffDef extends BuffDefinition {
	public static final INSTANCE = new CursedCandleBuffDef();

	public function new() {
		super(NamespaceID.parse("mvz2:cursed_candle_buff"));
	}

	override public function onUpdate(buff:Buff, entity:Entity):Void {
		if (entity.removed) return;

		if (entity.isDead) {
			detonateIfPending(entity);
			buff.remainingTicks = 0;
			return;
		}

		var t = Std.int(entity.getNum("cursedTickTimer", 30)) - 1;
		if (t <= 0) {
			t = 30;
			var fireDmg = entity.getNum("cursedFireDmg", 20.0);
			entity.level.spawnEffect("fire_burn", entity.position.x, entity.position.z, {color: 0x33FF44, radius: 24.0});
			entity.takeDamage(new DamageInput(fireDmg, DamageEffects.FIRE | DamageEffects.IGNORE_ARMOR, null));
			if (entity.isDead) {
				detonateIfPending(entity);
				buff.remainingTicks = 0;
				return;
			}
		}
		entity.setNum("cursedTickTimer", t);
	}

	public static function detonateIfPending(entity:Entity):Void {
		if (entity.getBool("cursedExploded", false)) return;
		var dmg = entity.getNum("cursedExpDmg", 0.0);
		var range = entity.getNum("cursedExpRange", 0.0);
		if (dmg <= 0 || range <= 0) return;
		entity.setBool("cursedExploded", true);
		var evoked = entity.getBool("cursedEvoked", false);
		var center = entity.position.clone();

		// Exact CursedCandleBuff.cs: ExplodeAgainstFriendly (damages entities of the cursed enemy's own faction!)
		Ch6Palace.explodeAoE(
			entity.level,
			center,
			range,
			dmg,
			DamageEffects.EXPLOSION | DamageEffects.MUTE,
			entity,
			entity.faction,
			entity.faction == 0
		);
		if (evoked) {
			entity.level.playSound("nukeblast");
			entity.level.spawnEffect("wither_explosion", center.x, center.z, {color: 0x22FF55, radius: range});
			entity.level.screenShake(10, 45);
		} else {
			entity.level.playSound("explosion1");
			entity.level.spawnVfx("explosion", center.x, 24, center.z, 0x33FF55, range);
			entity.level.screenShake(10, 15);
		}
		entity.remove();
	}
}

// =============================================================================
// 1. ALL 9 PALACE CONTRAPTIONS + SNIPENSER (10)
// =============================================================================

/**
 * 1. Transfenser (变形发射器) — exact Transfenser.cs
 *    - Shooter Mode: fires SpectralArrows every 40..45t (inflicts Glowing 150t)
 *    - Trigger: transforms (30t + mech_setup) <-> Aimer Mode
 *    - Aimer Mode: full-lane glowing laser every 3t (inflicts Glowing + 0.15x DPS)
 *    - Evoke: Shooter -> 120t rapid 2x-speed SpectralArrows; Aimer -> MegaGlowingLaser (10x dmg + 30s Glowing)
 */
class Ch6TransfenserBehaviour extends EntityBehaviour {
	public static inline final MODE_SHOOTER = 0;
	public static inline final MODE_TO_AIMER = 1;
	public static inline final MODE_AIMER = 2;
	public static inline final MODE_TO_SHOOTER = 3;

	public function new() {
		super(NamespaceID.parse(VanillaIDs.TRANSFENSER));
	}

	override public function init(entity:Entity):Void {
		entity.setNum("mode", MODE_SHOOTER);
		entity.setNum("shootTimer", entity.rng.nextInt(40, 46));
		entity.setNum("transformTimer", 0);
		entity.setNum("evokeTimer", 0);
		entity.triggerReady = true;
	}

	public static function onTrigger(entity:Entity):Bool {
		var mode = Std.int(entity.getNum("mode", MODE_SHOOTER));
		if (mode == MODE_TO_AIMER || mode == MODE_TO_SHOOTER || entity.evoked) return false;
		entity.setNum("mode", mode == MODE_SHOOTER ? MODE_TO_AIMER : MODE_TO_SHOOTER);
		entity.setNum("transformTimer", 30);
		entity.level.playSound("mech_setup");
		return true;
	}

	override public function canEvoke(entity:Entity):Bool {
		var mode = Std.int(entity.getNum("mode", MODE_SHOOTER));
		return mode != MODE_TO_AIMER && mode != MODE_TO_SHOOTER;
	}

	override public function onEvoke(entity:Entity):Void {
		var mode = Std.int(entity.getNum("mode", MODE_SHOOTER));
		if (mode == MODE_AIMER) {
			// Exact MegaGlowingLaser.cs: 10x damage + 30s (900t) Glowing across entire lane!
			var dmg = entity.getDamage() * 10.0;
			var myLane = entity.getLane();
			var dir = entity.getFacingX();
			for (other in entity.level.entities.copy()) {
				if (other.removed || other.isDead || !entity.isHostile(other) || !EntityTypes.isEnemyType(other.type)) continue;
				if (other.getLane() != myLane) continue;
				if ((other.position.x - entity.position.x) * dir < -10.0) continue;
				Ch6Palace.inflictGlowing(other, 900);
				entity.level.damageEntity(other, dmg, DamageEffects.MUTE, entity);
			}
			entity.level.playSound("scifi_laser");
			entity.level.spawnEffect("wither_beam", entity.position.x + 12 * dir, entity.position.z, {
				tx: entity.position.x + 900 * dir,
				ty: entity.position.z,
				color: 0xFFEE44,
				radius: 40.0
			});
		} else {
			entity.evoked = true;
			entity.setNum("evokeTimer", 120);
		}
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead) return;
		var mode = Std.int(entity.getNum("mode", MODE_SHOOTER));

		if (entity.evoked) {
			var et = Std.int(entity.getNum("evokeTimer", 0)) - 1;
			entity.setNum("evokeTimer", et);
			if (et % 2 == 0) {
				var p = fireSpectralArrow(entity);
				if (p != null) p.velocity.x *= 2.0;
			}
			if (et <= 0) {
				entity.evoked = false;
				entity.setNum("shootTimer", 42);
			}
			return;
		}

		if (mode == MODE_TO_AIMER || mode == MODE_TO_SHOOTER) {
			var tt = Std.int(entity.getNum("transformTimer", 0)) - 1;
			entity.setNum("transformTimer", tt);
			if (tt <= 0) {
				entity.setNum("mode", mode == MODE_TO_AIMER ? MODE_AIMER : MODE_SHOOTER);
				entity.triggerReady = true;
			}
			return;
		}

		if (mode == MODE_AIMER) {
			// Exact Transfenser.AimerUpdate: every 3 ticks, glow + light DPS across lane
			if (entity.ageTicks % 3 == 0) {
				var myLane = entity.getLane();
				var dir = entity.getFacingX();
				var dmg = entity.getDamage() * 3.0 * 0.15 / 30.0;
				var hitAny = false;
				for (other in entity.level.entities.copy()) {
					if (other.removed || other.isDead || !entity.isHostile(other) || !EntityTypes.isEnemyType(other.type)) continue;
					if (other.getLane() != myLane) continue;
					if ((other.position.x - entity.position.x) * dir < -10.0) continue;
					Ch6Palace.inflictGlowing(other, 10);
					entity.level.damageEntity(other, dmg, DamageEffects.MUTE | DamageEffects.NO_DAMAGE_BLINK, entity);
					hitAny = true;
				}
				if (hitAny && entity.ageTicks % 15 == 0) {
					entity.level.spawnEffect("wither_beam", entity.position.x + 12 * dir, entity.position.z, {
						tx: entity.position.x + 800 * dir,
						ty: entity.position.z,
						color: 0xFFFF66,
						radius: 14.0,
						duration: 0.25
					});
				}
			}
			return;
		}

		// Shooter Mode
		var st = entity.getNum("shootTimer", 42) - entity.getAttackSpeed();
		if (st <= 0) {
			if (hasEnemyInLane(entity)) {
				fireSpectralArrow(entity);
			}
			st = entity.rng.nextInt(40, 46);
		}
		entity.setNum("shootTimer", st);
	}

	function hasEnemyInLane(entity:Entity):Bool {
		var myLane = entity.getLane();
		var dir = entity.getFacingX();
		var maxX = Ch6Palace.getEnemySpawnX(entity.level) + 20.0;
		for (e in entity.level.entities) {
			if (!e.canBeTargeted() || !EntityTypes.isEnemyType(e.type) || !entity.isHostile(e)) continue;
			if (e.getLane() == myLane && (e.position.x - entity.position.x) * dir >= -10.0 && e.position.x <= maxX) {
				return true;
			}
		}
		return false;
	}

	function fireSpectralArrow(entity:Entity):Null<Entity> {
		var dir = entity.getFacingX();
		var pos = entity.position.add(new Vec3(25 * dir, 30, 0));
		var arrow = entity.level.spawn(VanillaIDs.SPECTRAL_ARROW, pos, entity);
		if (arrow != null) {
			arrow.faction = entity.faction;
			arrow.faceLeft = entity.faceLeft;
			arrow.velocity.set(10.0 * dir, 0, 0);
			arrow.properties.set("mvz2:damage", entity.getDamage());
			arrow.properties.set("mvz2:gravity", 0.0);
		}
		entity.shootAnimTicks = 12;
		entity.level.playSound("bow");
		return arrow;
	}
}

/**
 * 2. Gravelpult (沙砾投手) — exact Gravelpult.cs + CatapultBehaviour.cs + Gravelpult_Evoke.cs
 *    - Lobs Flint (75%, 20 dmg) or Gravel (25%, 40 dmg + 5s GravelOnFace stun), ignoring shields!
 *    - Evoke: lobs 40-dmg Gravel boulder at EVERY hostile enemy on the lawn!
 */
class Ch6GravelpultBehaviour extends EntityBehaviour {
	static inline final STATE_IDLE = 0;
	static inline final STATE_ATTACK = 1;
	static inline final STATE_THROWN = 2;

	public function new() {
		super(NamespaceID.parse(VanillaIDs.GRAVELPULT));
	}

	override public function init(entity:Entity):Void {
		entity.setNum("catState", STATE_IDLE);
		entity.setNum("catTimer", entity.rng.nextInt(50, 61));
		rollNextGravel(entity);
	}

	static function rollNextGravel(entity:Entity):Void {
		entity.setBool("throwsGravel", entity.rng.nextInt(0, 100) < 25);
	}

	override public function onEvoke(entity:Entity):Void {
		var dmg = entity.getDamage() * 2.0;
		var start = entity.position.add(new Vec3(-10 * entity.getFacingX(), 35, 0));
		for (target in entity.level.entities.copy()) {
			if (!target.canBeTargeted() || !EntityTypes.isEnemyType(target.type) || !entity.isHostile(target)) continue;
			var proj = entity.level.spawn(VanillaIDs.GRAVEL, start.clone(), entity);
			if (proj != null) {
				proj.faction = entity.faction;
				proj.properties.set("mvz2:damage", dmg);
				proj.properties.set("mvz2:gravity", 2.0);
				proj.setNum("lockedTargetId", target.id);
				var aim = new Vec3(target.position.x + target.velocity.x * 30.0, target.position.y + target.size.y * 0.5, target.position.z);
				proj.velocity = Ch6Palace.getLobVelocityByTime(start, aim, 30, 2.0);
			}
		}
		entity.level.playSound("launch");
		entity.level.spawnEffect("evoke_ring", entity.position.x, entity.position.z, {color: 0xCCBB99, radius: 56});
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead) return;
		var st = Std.int(entity.getNum("catState", STATE_IDLE));
		var timer = entity.getNum("catTimer", 55) - entity.getAttackSpeed();

		if (timer <= 0) {
			switch (st) {
				case STATE_IDLE:
					var target = findTarget(entity);
					if (target != null) {
						entity.setNum("catState", STATE_ATTACK);
						entity.setNum("targetId", target.id);
						timer = 8.0; // 0.25s windup
					} else {
						timer = entity.rng.nextInt(50, 61);
					}
				case STATE_ATTACK:
					throwProjectile(entity);
					entity.setNum("catState", STATE_THROWN);
					timer = 22.0; // 0.75s restore
				default:
					entity.setNum("catState", STATE_IDLE);
					rollNextGravel(entity);
					timer = entity.rng.nextInt(50, 61);
			}
		}
		entity.setNum("catTimer", timer);
	}

	function findTarget(entity:Entity):Null<Entity> {
		var myLane = entity.getLane();
		var dir = entity.getFacingX();
		var best:Null<Entity> = null;
		var bestDist = 1e9;
		for (e in entity.level.entities) {
			if (!e.canBeTargeted() || !EntityTypes.isEnemyType(e.type) || !entity.isHostile(e)) continue;
			if (e.getLane() != myLane) continue;
			var dist = (e.position.x - entity.position.x) * dir;
			if (dist >= -10.0 && dist < bestDist) {
				bestDist = dist;
				best = e;
			}
		}
		return best;
	}

	function throwProjectile(entity:Entity):Void {
		var throwsGravel = entity.getBool("throwsGravel", false);
		var projId = throwsGravel ? VanillaIDs.GRAVEL : VanillaIDs.FLINT;
		var dmg = throwsGravel ? entity.getDamage() * 2.0 : entity.getDamage();
		var dir = entity.getFacingX();
		var start = entity.position.add(new Vec3(-10 * dir, 35, 0));

		var targetId = Std.int(entity.getNum("targetId", -1));
		var target:Null<Entity> = null;
		for (e in entity.level.entities) {
			if (e.id == targetId && e.canBeTargeted()) {
				target = e;
				break;
			}
		}
		if (target == null) target = findTarget(entity);

		var aim = target != null
			? new Vec3(target.position.x + target.velocity.x * 30.0, target.position.y + target.size.y * 0.5, target.position.z)
			: new Vec3(entity.position.x + 320.0 * dir, 0.0, entity.position.z);

		var proj = entity.level.spawn(projId, start, entity);
		if (proj != null) {
			proj.faction = entity.faction;
			proj.properties.set("mvz2:damage", dmg);
			proj.properties.set("mvz2:gravity", 1.0);
			if (target != null) proj.setNum("lockedTargetId", target.id);
			proj.velocity = Ch6Palace.getLobVelocityByTime(start, aim, 30, 1.0);
		}
		entity.shootAnimTicks = 12;
		entity.level.playSound("throw");
	}
}

/**
 * 3. CursedCandle (诅咒蜡烛) — exact CursedCandle.cs + CursedCandleBuff.cs
 *    - When bitten/attacked by a hostile enemy, curses that enemy (20 fire DoT/sec + 900 death blast in 120px) & vanishes!
 *    - Evoke: turns into Birthday Candle -> doubles blast damage (1800) & radius (240px) with Nuke explosion!
 */
class Ch6CursedCandleBehaviour extends EntityBehaviour {
	public static inline final EXPLOSION_DAMAGE_MULTIPLIER = 45.0;

	public function new() {
		super(NamespaceID.parse(VanillaIDs.CURSED_CANDLE));
	}

	override public function onEvoke(entity:Entity):Void {
		entity.evoked = true;
		entity.level.playSound("happy_birthday");
		entity.level.spawnEffect("evoke_ring", entity.position.x, entity.position.z, {color: 0x33FF55, radius: 44});
	}

	override public function postTakeDamage(entity:Entity, input:DamageInput, output:DamageOutput):Void {
		if (entity.removed || entity.isDead) return;
		if (input.source != null && input.hasEffect(DamageEffects.ENEMY_MELEE)) {
			curseAttacker(entity, input.source);
		}
	}

	override public function postCollision(entity:Entity, other:Entity):Void {
		if (entity.removed || entity.isDead || other.removed || other.isDead) return;
		if (!entity.isHostile(other) || !EntityTypes.isEnemyType(other.type)) return;
		if (other.meleeTarget == entity || other.overlapsXZ(entity)) {
			curseAttacker(entity, other);
		}
	}

	function curseAttacker(candle:Entity, attacker:Entity):Void {
		if (candle.removed || attacker.removed || attacker.isDead || !candle.isHostile(attacker)) return;
		var mult = candle.evoked ? 2.0 : 1.0;
		var fireDmg = candle.getDamage();
		var expDmg = fireDmg * EXPLOSION_DAMAGE_MULTIPLIER * mult;
		var expRange = candle.getModFloat("mvz2:range", 120.0) * mult;
		Ch6Palace.inflictCursedCandle(attacker, fireDmg, expDmg, expRange, candle.evoked);
		candle.level.spawnEffect("fire_burn", attacker.position.x, attacker.position.z, {color: 0x33FF44, radius: 34});
		candle.level.playSound("odd");
		candle.level.playSound("biohazard");
		candle.remove();
	}
}

/**
 * 4. StoneEye (石眼) — exact StoneEye.cs + StoneEye_Evoke.cs + PetrifyLaser.cs
 *    - Passive Gaze Aura: slows enemies within [x+20, x+120] in same lane (0.5x speed/attackSpeed) & freezes SkeletonStatues!
 *    - Evoke: fires PetrifyLaser petrifying non-boss enemies in lane for 10s (300t); if Charged, fires Ultimate Petrify Beam across all lanes!
 */
class Ch6StoneEyeBehaviour extends EntityBehaviour {
	public function new() {
		super(NamespaceID.parse(VanillaIDs.STONE_EYE));
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead) return;
		if (entity.ageTicks % 2 == 0) {
			var myLane = entity.getLane();
			var dir = entity.getFacingX();
			var realRange = entity.getModFloat("mvz2:range", 80.0) + 40.0;
			for (other in entity.level.entities) {
				if (!other.canBeTargeted() || !EntityTypes.isEnemyType(other.type) || !entity.isHostile(other)) continue;
				if (other.getLane() != myLane) continue;
				var dx = (other.position.x - entity.position.x) * dir;
				if (dx >= 10.0 && dx <= realRange) {
					other.applyChill(8);
					other.setNum("stoneEyeSlowTicks", 8);
				}
			}
		}
	}

	override public function onEvoke(entity:Entity):Void {
		var ultimate = entity.getBool("charged", false);
		if (ultimate) entity.setBool("charged", false);
		var myLane = entity.getLane();
		var dir = entity.getFacingX();
		var hitAny = false;
		for (other in entity.level.entities) {
			if (!other.canBeTargeted() || !EntityTypes.isEnemyType(other.type) || !entity.isHostile(other)) continue;
			if (!ultimate) {
				if (other.getLane() != myLane) continue;
				if (other.type == EntityTypes.BOSS) continue;
				if (!other.properties.getBool("mvz2:canDeactive", true)) continue;
				if ((other.position.x - entity.position.x) * dir < 0.0) continue;
			}
			other.applyPetrify(300); // 10 seconds
			entity.level.spawnEffect("petrify_dust", other.position.x, other.position.z, {color: 0xAAAAAA, radius: 36});
			hitAny = true;
		}
		entity.level.playSound("scifi_laser");
		if (hitAny) {
			entity.level.playSound("petrified");
		}
		entity.level.spawnEffect("wither_beam", entity.position.x + 20 * dir, entity.position.z, {
			tx: entity.position.x + 880 * dir,
			ty: entity.position.z,
			color: ultimate ? 0xCCCCCC : 0x88AA99,
			radius: ultimate ? 120.0 : 32.0
		});
	}
}

/**
 * 5. BrickCannon (石砖加农炮) — exact BrickCannon.cs + BrickCannon_Trigger.cs + BrickCannon_Evoke.cs
 *    - Upgrade over Gravelpult; starts unloaded -> 5s initial reload (30s subsequent) -> Trigger fires CannonMissile!
 *    - Evoke: ReloadImmediate + Danger Missile (36 radial fire charges on detonation)!
 */
class Ch6BrickCannonBehaviour extends EntityBehaviour {
	public static inline final STATE_IDLE = 0;
	public static inline final STATE_RELOAD = 1;
	public static inline final STATE_LAUNCH = 2;

	public function new() {
		super(NamespaceID.parse(VanillaIDs.BRICK_CANNON));
	}

	override public function init(entity:Entity):Void {
		entity.setNum("bcState", STATE_IDLE);
		entity.setNum("bcSubState", 0);
		entity.setNum("bcTimer", 150); // 5s start reload
		entity.setBool("noMissile", true);
		entity.setBool("danger", false);
		entity.triggerReady = false;
	}

	public static function launchAt(entity:Entity, targetX:Float, targetZ:Float):Bool {
		if (entity == null || entity.removed || entity.isDead) return false;
		if (Std.int(entity.getNum("bcState", STATE_IDLE)) != STATE_IDLE) return false;
		if (entity.getBool("noMissile", true)) return false;
		entity.setNum("bcState", STATE_LAUNCH);
		entity.setNum("bcSubState", 0);
		entity.setNum("bcTimer", 40); // 1.333s launch windup
		entity.setNum("targetX", targetX);
		entity.setNum("targetZ", targetZ);
		entity.triggerReady = false;
		return true;
	}

	public static function onTrigger(entity:Entity):Bool {
		if (Std.int(entity.getNum("bcState", STATE_IDLE)) != STATE_IDLE || entity.getBool("noMissile", true)) return false;
		// Auto-select best hostile enemy cluster on lawn if triggered via Trigger tool
		var tx = entity.position.x + 400.0 * entity.getFacingX();
		var tz = entity.position.z;
		var bestScore = -1;
		for (e in entity.level.entities) {
			if (!e.canBeTargeted() || !EntityTypes.isEnemyType(e.type) || !entity.isHostile(e)) continue;
			var score = 0;
			for (other in entity.level.entities) {
				if (other.canBeTargeted() && EntityTypes.isEnemyType(other.type) && entity.isHostile(other) && e.position.distXZ(other.position) <= 120.0) {
					score++;
				}
			}
			if (score > bestScore) {
				bestScore = score;
				tx = e.position.x;
				tz = e.position.z;
			}
		}
		return launchAt(entity, tx, tz);
	}

	override public function canEvoke(entity:Entity):Bool {
		return Std.int(entity.getNum("bcState", STATE_IDLE)) != STATE_LAUNCH && !entity.getBool("danger", false);
	}

	override public function onEvoke(entity:Entity):Void {
		entity.setBool("danger", true);
		if (entity.getBool("noMissile", true) && Std.int(entity.getNum("bcState", STATE_IDLE)) == STATE_IDLE) {
			entity.setNum("bcTimer", 0);
		}
		entity.level.playSound("reverse_vampire");
		entity.level.spawnEffect("evoke_ring", entity.position.x, entity.position.z, {color: 0xFF4422, radius: 52});
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead) return;
		var st = Std.int(entity.getNum("bcState", STATE_IDLE));
		var sub = Std.int(entity.getNum("bcSubState", 0));
		var timer = entity.getNum("bcTimer", 0) - entity.getAttackSpeed();

		switch (st) {
			case STATE_IDLE:
				if (entity.getBool("noMissile", true)) {
					if (timer <= 0) {
						entity.setNum("bcState", STATE_RELOAD);
						entity.setNum("bcSubState", 0);
						timer = 30.0; // 1s pop
					}
				} else {
					entity.triggerReady = true;
				}
			case STATE_RELOAD:
				if (timer <= 0) {
					if (sub == 0) {
						entity.level.playSound("gun_reload");
						entity.setBool("noMissile", false);
						entity.setNum("bcSubState", 1);
						timer = 15.0; // 0.5s finish
					} else {
						entity.setNum("bcState", STATE_IDLE);
						entity.setNum("bcSubState", 0);
						entity.triggerReady = true;
					}
				}
			case STATE_LAUNCH:
				if (timer <= 0) {
					if (sub == 0) {
						spawnMissile(entity);
						entity.setBool("noMissile", true);
						entity.setBool("danger", false);
						entity.setNum("bcSubState", 1);
						timer = 30.0; // 1s recovery
					} else {
						entity.setNum("bcState", STATE_IDLE);
						entity.setNum("bcSubState", 0);
						timer = 900.0; // 30s reload
					}
				}
		}
		entity.setNum("bcTimer", timer);
	}

	function spawnMissile(entity:Entity):Void {
		var start = entity.position.add(new Vec3(-40 * entity.getFacingX(), 100, 5));
		var missile = entity.level.spawn(VanillaIDs.CANNON_MISSILE, start, entity);
		if (missile != null) {
			missile.faction = entity.faction;
			missile.properties.set("mvz2:damage", entity.getDamage());
			missile.properties.set("mvz2:range", entity.getModFloat("mvz2:range", 120.0));
			missile.velocity.set(0, 30.0, 0);
			missile.setNum("targetX", entity.getNum("targetX", entity.position.x + 320.0));
			missile.setNum("targetZ", entity.getNum("targetZ", entity.position.z));
			missile.setBool("danger", entity.getBool("danger", false));
		}
		entity.level.playSound("launch");
	}
}

/**
 * 6. CoolingCell (冷却单元) — exact CoolingCell.cs
 *    - Instant tool: reduces matching contraption's SeedPack recharge by 900 ticks (30s) & extinguishes non-cursed Hellfire!
 */
class Ch6CoolingCellBehaviour extends EntityBehaviour {
	public static inline final RECHARGE_VALUE:Int = 900;

	public function new() {
		super(NamespaceID.parse(VanillaIDs.COOLING_CELL));
	}

	override public function init(entity:Entity):Void {
		entity.isInvincible = true;
		entity.isInvisible = true;
		entity.timeout = 30;
		entity.level.playSound("fizz");
		entity.level.spawnEffect("ice_crystal", entity.position.x, entity.position.z, {color: 0x88EEFF, radius: 36});

		var col = entity.getColumn();
		var lane = entity.getLane();
		var grid = entity.level.getGrid(col, lane);
		var cooled = false;
		if (grid != null) {
			for (layerKey in [LawnGrid.LAYER_PROTECTOR, LawnGrid.LAYER_MAIN, LawnGrid.LAYER_CARRIER]) {
				var target = grid.getEntity(layerKey);
				if (target == null || target == entity || target.removed || target.isDead || target.type != EntityTypes.PLANT) continue;
				if (target.definition.id.full == VanillaIDs.HELLFIRE && !target.getBool("cursed", false)) {
					target.setBool("extinguished", true);
					target.properties.set("mvz2:isLightSource", false);
				}
				if (!cooled) {
					var targetId = target.definition.id.full;
					var pack = findTargetSeedPack(entity.level, targetId);
					if (pack != null) {
						pack.rechargeTicks = Std.int(Math.max(0, pack.rechargeTicks - RECHARGE_VALUE));
						cooled = true;
					}
				}
			}
		}
		// Fallback if spawned directly without grid entity: cool highest recharging SeedPack
		if (!cooled) {
			var best:Null<SeedPack> = null;
			for (sp in entity.level.seedPacks) {
				if (sp.rechargeTicks > 0 && (best == null || sp.rechargeTicks > best.rechargeTicks)) {
					best = sp;
				}
			}
			if (best != null) {
				best.rechargeTicks = Std.int(Math.max(0, best.rechargeTicks - RECHARGE_VALUE));
			}
		}
	}

	static function findTargetSeedPack(level:LevelEngine, entityId:String):Null<SeedPack> {
		var best:Null<SeedPack> = null;
		for (sp in level.seedPacks) {
			if (sp.entityDef.id.full == entityId && sp.rechargeTicks > 0) {
				if (best == null || sp.rechargeTicks > best.rechargeTicks) best = sp;
			}
		}
		return best;
	}
}

/**
 * 7. AmethystPylon (紫晶塔) — exact AmethystPylon.cs + AmethystPylon_Lit.cs + AmethystPylon_Evoke.cs + MasterSpark.cs
 *    - Pointy head (pricks LockedChest during HighJump Smash for 600 dmg!)
 *    - Illuminated by up to 3 light sources (incl. daylight) -> 1x..4x laser damage!
 *    - Attack: 65t cooldown + 25t charge -> piercing lane laser!
 *    - Evoke: MasterSpark rainbow beam (30t windup + 60t continuous beam across 3 lanes + 15t shrink -> 30s short-circuit overload!)
 */
class Ch6AmethystPylonBehaviour extends EntityBehaviour {
	static inline final STATE_IDLE = 0;
	static inline final STATE_ATTACK = 1;

	public function new() {
		super(NamespaceID.parse(VanillaIDs.AMETHYST_PYLON));
	}

	override public function init(entity:Entity):Void {
		entity.setNum("pyState", STATE_IDLE);
		entity.setNum("pyTimer", 65);
		entity.setNum("litCheckTimer", 7);
		entity.setNum("damageMult", 1.0);
		entity.setNum("sparkTimer", 0);
	}

	override public function onEvoke(entity:Entity):Void {
		entity.evoked = true;
		entity.setNum("sparkTimer", 105); // 30t expand + 60t beam + 15t shrink
		entity.setBool("sparkBlastSfx", false);
		entity.level.playSound("touhou_laser");
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead) return;

		// 1. Light Amplification check every 7 ticks (exact AmethystPylon_Lit.cs)
		var lt = Std.int(entity.getNum("litCheckTimer", 7)) - 1;
		if (lt <= 0) {
			lt = 7;
			var count = entity.level.isDay() ? 1 : 0;
			for (other in entity.level.entities) {
				if (count >= 3) break;
				if (other == entity || other.removed || other.isDead) continue;
				if (!other.properties.getBool("mvz2:isLightSource", false)) continue;
				var lr = other.properties.getVec3("mvz2:lightRange", new Vec3(80, 80, 80));
				if (Math.abs(other.position.x - entity.position.x) <= lr.x * 0.5 && Math.abs(other.position.z - entity.position.z) <= lr.z * 0.5) {
					count++;
				}
			}
			entity.setNum("lightCount", count);
			entity.setNum("damageMult", 1.0 + count);
		}
		entity.setNum("litCheckTimer", lt);

		// 2. Evoked MasterSpark beam
		if (entity.evoked) {
			var sp = Std.int(entity.getNum("sparkTimer", 0)) - 1;
			entity.setNum("sparkTimer", sp);
			var elapsed = 105 - sp;
			if (elapsed >= 30 && sp > 15) {
				if (!entity.getBool("sparkBlastSfx", false)) {
					entity.setBool("sparkBlastSfx", true);
					entity.level.playSound("master_spark");
				}
				var dir = entity.getFacingX();
				var dmg = entity.getDamage();
				for (other in entity.level.entities.copy()) {
					if (!other.canBeTargeted() || !EntityTypes.isEnemyType(other.type) || !entity.isHostile(other)) continue;
					if ((other.position.x - entity.position.x) * dir < -10.0) continue;
					if (Math.abs(other.position.z - entity.position.z) <= entity.level.gridHeight * 1.4) {
						entity.level.damageEntity(other, dmg, DamageEffects.MUTE, entity);
					}
				}
				if (elapsed % 6 == 0) {
					entity.level.screenShake(2, 6);
					entity.level.spawnEffect("wither_beam", entity.position.x + 25 * dir, entity.position.z, {
						tx: entity.position.x + 900 * dir,
						ty: entity.position.z,
						color: 0xFF66FF,
						radius: 72.0,
						duration: 0.25
					});
				}
			}
			if (sp <= 0) {
				entity.evoked = false;
				entity.shockedTicks = 900; // 30s overload!
				entity.level.playSound("power_off");
			}
			return;
		}

		// 3. Normal piercing laser cycle
		var st = Std.int(entity.getNum("pyState", STATE_IDLE));
		var timer = entity.getNum("pyTimer", 65) - entity.getAttackSpeed();
		if (timer <= 0) {
			if (st == STATE_IDLE) {
				if (hasTargetInLane(entity)) {
					entity.setNum("pyState", STATE_ATTACK);
					timer = 25.0;
					entity.level.playSound("bolt_charge");
				} else {
					timer = 7.0;
				}
			} else {
				if (hasTargetInLane(entity)) {
					fireLaser(entity);
				}
				entity.setNum("pyState", STATE_IDLE);
				timer = 65.0;
			}
		}
		entity.setNum("pyTimer", timer);
	}

	function hasTargetInLane(entity:Entity):Bool {
		var myLane = entity.getLane();
		var dir = entity.getFacingX();
		for (e in entity.level.entities) {
			if (!e.canBeTargeted() || !EntityTypes.isEnemyType(e.type) || !entity.isHostile(e)) continue;
			if (e.getLane() == myLane && (e.position.x - entity.position.x) * dir >= -10.0) return true;
		}
		return false;
	}

	function fireLaser(entity:Entity):Void {
		var myLane = entity.getLane();
		var dir = entity.getFacingX();
		var dmg = entity.getDamage() * entity.getNum("damageMult", 1.0);
		for (other in entity.level.entities.copy()) {
			if (!other.canBeTargeted() || !EntityTypes.isEnemyType(other.type) || !entity.isHostile(other)) continue;
			if (other.getLane() != myLane) continue;
			if ((other.position.x - entity.position.x) * dir < -10.0) continue;
			entity.level.damageEntity(other, dmg, DamageEffects.NONE, entity);
		}
		entity.level.playSound("lightbeam");
		entity.level.spawnEffect("wither_beam", entity.position.x + 25 * dir, entity.position.z, {
			tx: entity.position.x + 880 * dir,
			ty: entity.position.z,
			color: 0xCC55FF,
			radius: 22.0 + entity.getNum("lightCount", 0) * 8.0
		});
	}
}

/**
 * 8. Nuke (核弹) — exact Nuke.cs
 *    - Trigger / Fire death ignites 36t fuse -> 280-radius 1800 nuclear explosion + breaks its own tile (180s)!
 *    - Evoke: instant-kills ALL non-immune enemies across ENTIRE lawn (1800 to bosses) + breaks 3x3 tiles!
 */
class Ch6NukeBehaviour extends EntityBehaviour {
	public function new() {
		super(NamespaceID.parse(VanillaIDs.NUKE));
	}

	override public function init(entity:Entity):Void {
		entity.setBool("ignited", false);
		entity.setBool("detonated", false);
		entity.setNum("fuseTimer", 36);
		entity.triggerReady = true;
	}

	public static function onTrigger(entity:Entity):Bool {
		if (entity.getBool("ignited", false) || entity.getBool("detonated", false)) return false;
		ignite(entity);
		return true;
	}

	public static function ignite(entity:Entity):Void {
		entity.setBool("ignited", true);
		entity.setNum("fuseTimer", 36);
		entity.triggerReady = false;
		entity.level.playSound("fuse");
	}

	override public function onEvoke(entity:Entity):Void {
		entity.evoked = true;
		detonate(entity);
	}

	override public function postTakeDamage(entity:Entity, input:DamageInput, output:DamageOutput):Void {
		if (input.hasEffect(DamageEffects.FIRE) && !entity.getBool("detonated", false)) {
			detonate(entity);
		}
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead || entity.getBool("detonated", false)) return;
		if (!entity.getBool("ignited", false)) return;
		var ft = Std.int(entity.getNum("fuseTimer", 36)) - 1;
		entity.setNum("fuseTimer", ft);
		entity.armProgress = 1.0 - (ft / 36.0);
		if (ft <= 0) {
			detonate(entity);
		}
	}

	public static function detonate(entity:Entity):Void {
		if (entity.getBool("detonated", false)) return;
		entity.setBool("detonated", true);
		var center = entity.position.clone();
		var dmg = entity.getModFloat("mvz2:damage", 1800.0);
		var range = entity.getModFloat("mvz2:range", 280.0);
		var col = entity.getColumn();
		var lane = entity.getLane();
		var hostileFaction = entity.faction == 0 ? 1 : 0;

		if (entity.evoked) {
			for (other in entity.level.entities.copy()) {
				if (other.removed || other.isDead || other.isInvincible || other.faction != hostileFaction) continue;
				if (!EntityTypes.isEnemyType(other.type)) continue;
				if (other.type == EntityTypes.BOSS || other.properties.getBool("mvz2:immune_instakill", false)) {
					entity.level.damageEntity(other, dmg, DamageEffects.EXPLOSION | DamageEffects.MUTE, entity);
				} else {
					other.die(new DeathInfo(entity, DamageEffects.EXPLOSION | DamageEffects.IGNORE_ARMOR | DamageEffects.MUTE));
					other.remove();
				}
			}
			for (dx in -1...2) {
				for (dy in -1...2) {
					Ch6Palace.breakTile(entity.level, col + dx, lane + dy, entity, true);
				}
			}
		} else {
			Ch6Palace.explodeAoE(
				entity.level,
				center,
				range,
				dmg,
				DamageEffects.EXPLOSION | DamageEffects.IGNORE_ARMOR | DamageEffects.MUTE,
				entity,
				hostileFaction,
				false
			);
			Ch6Palace.breakTile(entity.level, col, lane, entity, true);
		}

		entity.level.playSound("nukeblast");
		entity.level.screenShake(10, 60);
		entity.level.spawnEffect("wither_explosion", center.x, center.z, {
			color: 0x22DD33,
			radius: entity.evoked ? 420.0 : range
		});
		entity.die(new DeathInfo(entity, DamageEffects.EXPLOSION));
		entity.remove();
	}
}

/**
 * 9. NetherReactorCore (下界反应核) — exact NetherReactorCore.cs + NetherReactorCore_Evoke.cs
 *    - Checks 4 diagonal neighbors (all same ID1) + 4 orthogonal neighbors (all same ID2 != ID1) every 30t!
 *    - When valid: lights up & continuously produces Starshards (6s..90s scaled by neighbor cost/recharge quality).
 *    - Evoke: spawns 4 allied guardians (right=Berserker, up=NetherHunter, left=Mesmerizer, down=NetherMage) + 120px blast VFX!
 */
class Ch6NetherReactorCoreBehaviour extends EntityBehaviour {
	static final DIAG_OFFSETS = [[-1, -1], [1, -1], [-1, 1], [1, 1]];
	static final STRAIGHT_OFFSETS = [[-1, 0], [0, -1], [1, 0], [0, 1]];

	public function new() {
		super(NamespaceID.parse(VanillaIDs.NETHER_REACTOR_CORE));
	}

	override public function init(entity:Entity):Void {
		entity.setNum("checkTimer", 30);
		entity.setNum("prodTimer", 2700.0); // 90s base
		entity.setNum("speedMult", 1.0);
		entity.setBool("working", false);
	}

	override public function onEvoke(entity:Entity):Void {
		var col = entity.getColumn();
		var lane = entity.getLane();
		var spawns:Array<{dx:Int, dy:Int, id:String}> = [
			{dx: 1, dy: 0, id: VanillaIDs.BERSERKER},
			{dx: 0, dy: -1, id: VanillaIDs.NETHER_HUNTER},
			{dx: -1, dy: 0, id: VanillaIDs.MESMERIZER},
			{dx: 0, dy: 1, id: VanillaIDs.NETHER_MAGE}
		];
		for (sp in spawns) {
			var tc = Std.int(Math.max(0, Math.min(entity.level.maxColumnCount - 1, col + sp.dx)));
			var tl = Std.int(Math.max(0, Math.min(entity.level.maxLaneCount - 1, lane + sp.dy)));
			var pos = entity.level.getEntityGridPosition(tc, tl);
			var eid = entity.level.getEntityDefinition(sp.id) != null ? sp.id : VanillaIDs.NETHER_HUNTER;
			var guard = entity.level.spawn(eid, pos, entity);
			if (guard != null) {
				if (entity.faction == 0) guard.applyCharm();
				else {
					guard.faction = entity.faction;
					guard.faceLeft = entity.faceLeft;
				}
			}
		}
		entity.level.playSound("explosion1");
		entity.level.playSound("wither_spawn");
		entity.level.screenShake(10, 15);
		entity.level.spawnEffect("evoke_ring", entity.position.x, entity.position.z, {color: 0xFF3333, radius: 120.0});
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead) return;
		var ct = Std.int(entity.getNum("checkTimer", 30)) - 1;
		if (ct <= 0) {
			ct = 30;
			checkFormation(entity);
		}
		entity.setNum("checkTimer", ct);

		if (entity.getBool("working", false)) {
			var mult = entity.getNum("speedMult", 1.0);
			var pt = entity.getNum("prodTimer", 2700.0) - (entity.getProduceSpeed() * mult);
			if (pt <= 0) {
				pt = 2700.0;
				var ss = entity.level.spawn(VanillaIDs.STARSHARD, entity.position.add(new Vec3(0, 24, 0)), entity);
				if (ss != null) {
					ss.velocity.set(entity.rng.nextRange(-1.5, 1.5), 5.0, 0);
				}
				entity.level.playSound("starshard_appear");
				entity.level.spawnEffect("starshard_burst", entity.position.x, entity.position.z, {color: 0xFFDD44, radius: 42});
			}
			entity.setNum("prodTimer", pt);
		}
	}

	function checkFormation(entity:Entity):Void {
		var diagId = getUniformNeighborId(entity, DIAG_OFFSETS);
		var straightId = getUniformNeighborId(entity, STRAIGHT_OFFSETS);
		if (diagId != null && straightId != null && diagId != straightId) {
			var mult = calcSpeedMult(entity.level, diagId, straightId);
			entity.setNum("speedMult", mult);
			if (!entity.getBool("working", false)) {
				entity.level.playSound("iron_curtain");
				entity.level.spawnEffect("evoke_ring", entity.position.x, entity.position.z, {color: 0xFF2222, radius: 64});
			}
			entity.setBool("working", true);
			entity.properties.set("mvz2:isLightSource", true);
		} else {
			entity.setNum("speedMult", 1.0);
			entity.setBool("working", false);
			entity.properties.set("mvz2:isLightSource", false);
		}
	}

	function getUniformNeighborId(entity:Entity, offsets:Array<Array<Int>>):Null<String> {
		var col = entity.getColumn();
		var lane = entity.getLane();
		var foundId:Null<String> = null;
		var seen:Array<Int> = [];
		for (off in offsets) {
			var g = entity.level.getGrid(col + off[0], lane + off[1]);
			if (g == null) return null;
			var m = g.getMainEntity();
			if (m == null || seen.indexOf(m.id) >= 0) return null;
			var mid = m.definition.id.full;
			if (foundId == null) foundId = mid;
			else if (foundId != mid) return null;
			seen.push(m.id);
		}
		return foundId;
	}

	function calcSpeedMult(level:LevelEngine, id1:String, id2:String):Float {
		var d1 = level.getEntityDefinition(id1);
		var d2 = level.getEntityDefinition(id2);
		if (d1 == null || d2 == null) return 1.0;
		var q1 = Math.pow(Math.max(1.0, d1.getCost()) / 25.0, 1.3) * (getRechargeQuality(d1) + 1.0) * 0.5;
		var q2 = Math.pow(Math.max(1.0, d2.getCost()) / 25.0, 1.3) * (getRechargeQuality(d2) + 1.0) * 0.5;
		var t = Math.min(1.0, Math.max(0.0, Math.ceil(q1 * q2) / 2250.0));
		var maxMult = 90.0 / 6.0; // min_produce_time=6s, max_produce_time=90s -> up to 15x!
		return 1.0 + (maxMult - 1.0) * t;
	}

	static function getRechargeQuality(def:EntityDefinition):Float {
		var r = def.getRechargeId();
		if (r == null) return 1.0;
		return switch (r.path) {
			case "very_long": 4.0;
			case "long": 2.0;
			default: 1.0;
		};
	}
}

/**
 * 10. Snipenser (狙击发射器) — exact Snipenser.cs (used in Heavy Weapon palace_6 & upgrade!)
 *     - Fires high-velocity 80-dmg arrows aimed at target angle (or auto-aims nearest enemy), supporting Rapid & Spread upgrades!
 */
class Ch6SnipenserBehaviour extends EntityBehaviour {
	public static inline final MAX_RAPID_LEVEL = 4;
	public static inline final MAX_SPREAD_LEVEL = 4;

	public function new() {
		super(NamespaceID.parse(VanillaIDs.SNIPENSER));
	}

	override public function init(entity:Entity):Void {
		entity.setNum("shootTimer", 10);
		entity.setNum("rapidLevel", 0);
		entity.setNum("spreadLevel", 0);
		entity.setNum("aimAngle", 0.0);
	}

	public static function upgradeRapid(entity:Entity):Bool {
		var cur = Std.int(entity.getNum("rapidLevel", 0));
		if (cur >= MAX_RAPID_LEVEL) return false;
		entity.setNum("rapidLevel", cur + 1);
		return true;
	}

	public static function upgradeSpread(entity:Entity):Bool {
		var cur = Std.int(entity.getNum("spreadLevel", 0));
		if (cur >= MAX_SPREAD_LEVEL) return false;
		entity.setNum("spreadLevel", cur + 1);
		return true;
	}

	override public function onEvoke(entity:Entity):Void {
		entity.evoked = true;
		entity.setNum("evokeBurst", 10);
		entity.level.playSound("starshard_use");
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead) return;
		// When HeavyWeaponRunner drives this Snipenser, avoid double-firing normal timer
		if (entity.getField("heavyWeaponSnipenser") == true) return;

		if (entity.evoked) {
			var b = Std.int(entity.getNum("evokeBurst", 0));
			if (b > 0) {
				if (entity.ageTicks % 3 == 0) {
					aimAtNearestEnemy(entity);
					fireVolley(entity, Std.int(entity.getNum("spreadLevel", 0)) + 3);
					entity.setNum("evokeBurst", b - 1);
				}
			} else {
				entity.evoked = false;
			}
			return;
		}

		var rapid = Std.int(entity.getNum("rapidLevel", 0));
		var effSpeed = entity.getAttackSpeed() * (1.0 + rapid * 0.25);
		var st = entity.getNum("shootTimer", 10) - effSpeed;
		if (st <= 0) {
			if (aimAtNearestEnemy(entity)) {
				fireVolley(entity, Std.int(entity.getNum("spreadLevel", 0)) + 1);
				st = 10.0;
			} else {
				st = 4.0;
			}
		}
		entity.setNum("shootTimer", st);
	}

	function aimAtNearestEnemy(entity:Entity):Bool {
		var best:Null<Entity> = null;
		var bestDist = 1e9;
		for (e in entity.level.entities) {
			if (!e.canBeTargeted() || !EntityTypes.isEnemyType(e.type) || !entity.isHostile(e)) continue;
			var d = entity.position.distXZ(e.position);
			if (d < bestDist) {
				bestDist = d;
				best = e;
			}
		}
		if (best == null) return false;
		var ang = Math.atan2(best.position.z - entity.position.z, best.position.x - entity.position.x);
		entity.setNum("aimAngle", ang);
		return true;
	}

	function fireVolley(entity:Entity, count:Int):Void {
		var baseAng = entity.getNum("aimAngle", 0.0);
		var step = 5.0 * Math.PI / 180.0;
		var startOff = -step * (count - 1) * 0.5;
		var speed = 20.0;
		var startPos = entity.position.add(new Vec3(25 * Math.cos(baseAng), 30, 25 * Math.sin(baseAng)));
		for (i in 0...count) {
			var a = baseAng + startOff + i * step;
			var arrow = entity.level.spawn(VanillaIDs.ARROW, startPos.clone(), entity);
			if (arrow != null) {
				arrow.faction = entity.faction;
				arrow.velocity.set(Math.cos(a) * speed, 0, Math.sin(a) * speed);
				arrow.properties.set("mvz2:damage", entity.getDamage());
				arrow.properties.set("mvz2:gravity", 0.0);
			}
		}
		entity.shootAnimTicks = 8;
		entity.level.playSound("bow");
	}
}

// =============================================================================
// 2. ALL 11 PALACE ENEMIES
// =============================================================================

/** 1. ShadowCell (暗影细胞) — exact ShadowCell.cs + SmallShadowCellBuff.cs */
class Ch6ShadowCellBehaviour extends EntityBehaviour {
	public function new() {
		super(NamespaceID.parse(VanillaIDs.SHADOW_CELL));
	}

	override public function init(entity:Entity):Void {
		entity.isFlying = true;
		if (entity.position.y < 20.0) entity.position.y = 20.0;
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead) return;
		// Smooth lane shift for split SmallShadowCells
		if (entity.getBool("shiftingLane", false)) {
			var tz = entity.getNum("targetLaneZ", entity.position.z);
			var dz = tz - entity.position.z;
			if (Math.abs(dz) <= 10.0) {
				entity.position.z = tz;
				entity.setBool("shiftingLane", false);
			} else {
				entity.position.z += (dz > 0 ? 10.0 : -10.0);
			}
		}
		// Ground damage if grounded (exact GROUND_DAMAGE_PER_SECOND = 100)
		if (!entity.isFlying && entity.position.y <= entity.groundY + 1.0) {
			entity.takeDamage(new DamageInput(100.0 / 30.0, DamageEffects.MUTE | DamageEffects.IGNORE_ARMOR, entity));
		}
	}

	override public function postDeath(entity:Entity, info:DeathInfo):Void {
		if (!entity.getBool("smallShadowCell", false)) {
			var lane = entity.getLane();
			var maxL = entity.level.maxLaneCount - 1;
			for (i in 0...2) {
				var offset = i * 2 - 1;
				var nextLane = Std.int(Math.max(0, Math.min(maxL, lane + offset)));
				var child = entity.level.spawn(VanillaIDs.SHADOW_CELL, entity.position.clone(), entity);
				if (child != null) {
					child.faction = entity.faction;
					child.faceLeft = entity.faceLeft;
					child.setBool("smallShadowCell", true);
					child.scaleX = 0.8;
					child.scaleY = 0.8;
					child.maxHealth = entity.maxHealth * 0.5;
					child.health = child.maxHealth;
					child.setBool("shiftingLane", true);
					child.setNum("targetLaneZ", entity.level.getEntityLaneZ(nextLane));
				}
			}
		}
		entity.level.spawnVfx("gore", entity.position.x, entity.position.y + 24, entity.position.z, 0x111111, 20);
		entity.remove();
	}
}

/** 2. SkeletonStatue (骷髅雕像) — exact SkeletonStatue.cs + SkeletonStatue_Death.cs + SkeletonStatue_StateBehaviour.cs */
class Ch6SkeletonStatueBehaviour extends EntityBehaviour {
	public function new() {
		super(NamespaceID.parse(VanillaIDs.SKELETON_STATUE));
	}

	override public function init(entity:Entity):Void {
		entity.setBool("reviving", false);
		entity.setNum("collapseCount", 0);
		entity.setNum("reviveTimer", 150.0);
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead) return;

		// Decrement StoneEye gaze marker; if active, FREEZE completely!
		var gaze = Std.int(entity.getNum("stoneEyeSlowTicks", 0));
		if (gaze > 0) {
			entity.setNum("stoneEyeSlowTicks", gaze - 1);
			entity.velocity.x = 0;
			entity.meleeTarget = null;
			entity.state = Entity.STATE_IDLE;
		}

		if (entity.getBool("reviving", false)) {
			entity.velocity.x = 0;
			entity.meleeTarget = null;
			entity.state = Entity.STATE_IDLE;
			entity.scaleY = 0.3;
			var rt = entity.getNum("reviveTimer", 150.0) - entity.getAttackSpeed();
			if (rt <= 0) {
				entity.setBool("reviving", false);
				entity.scaleY = 1.0;
				entity.health = entity.maxHealth;
				entity.level.playSound("revived");
				entity.level.spawnEffect("heal_plus", entity.position.x, entity.position.z, {color: 0xCCCCCC, radius: 28});
			} else {
				entity.setNum("reviveTimer", rt);
			}
		} else {
			entity.scaleY = 1.0;
		}
	}

	override public function postTakeDamage(entity:Entity, input:DamageInput, output:DamageOutput):Void {
		if (entity.health > 0 || entity.isDead) return;
		if ((input.effects & (DamageEffects.EXPLOSION | DamageEffects.CRUSH)) != 0) return;
		if (!entity.getBool("reviving", false)) {
			var count = Std.int(entity.getNum("collapseCount", 0));
			entity.setNum("collapseCount", count + 1);
			entity.setBool("reviving", true);
			entity.setNum("reviveTimer", 150.0 + count * 60.0); // 5s + 2s per prior collapse
			entity.health = entity.maxHealth;
			entity.scaleY = 0.3;
			entity.velocity.x = 0;
			entity.meleeTarget = null;
			entity.level.playSound("stone1");
			entity.level.spawnVfx("fragment", entity.position.x, 24, entity.position.z, 0xAAAAAA, 24);
		}
	}

	override public function postDeath(entity:Entity, info:DeathInfo):Void {
		entity.level.spawnVfx("fragment", entity.position.x, 24, entity.position.z, 0xAAAAAA, 30);
		entity.remove();
	}
}

/** 3. Hacker (黑客) — exact Hacker.cs + Hacker_StateBehaviour.cs */
class Ch6HackerBehaviour extends EntityBehaviour {
	public static inline final HACK_CHARGE_TICKS = 240; // 8s
	public static inline final HACK_SHOCK_TICKS = 960; // 32s

	public function new() {
		super(NamespaceID.parse(VanillaIDs.HACKER));
	}

	override public function init(entity:Entity):Void {
		entity.setNum("hackTimer", HACK_CHARGE_TICKS);
		entity.setBool("isHacking", false);
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead) return;
		var onLawn = entity.position.x <= entity.level.getEntityColumnX(entity.level.maxColumnCount - 1);
		var target = onLawn ? findHackTarget(entity) : null;
		if (target != null && entity.meleeTarget == null) {
			entity.setBool("isHacking", true);
			entity.velocity.x = 0;
			entity.state = Entity.STATE_RANGED_ATTACK;
			var ht = entity.getNum("hackTimer", HACK_CHARGE_TICKS) - entity.getAttackSpeed();
			if (ht <= 0) {
				hackTarget(entity, target);
				ht = HACK_CHARGE_TICKS;
			}
			entity.setNum("hackTimer", ht);
		} else {
			entity.setBool("isHacking", false);
			entity.setNum("hackTimer", HACK_CHARGE_TICKS);
		}
	}

	function findHackTarget(enemy:Entity):Null<Entity> {
		var myLane = enemy.getLane();
		var dir = enemy.getFacingX();
		var myCol = enemy.getColumn();
		var best:Null<Entity> = null;
		var bestScore = -1e9;
		for (e in enemy.level.entities) {
			if (e.removed || e.isDead || e.type != EntityTypes.PLANT || !enemy.isHostile(e)) continue;
			if (e.getLane() != myLane) continue;
			if (!e.properties.getBool("mvz2:canDeactive", true)) continue;
			if (e.shockedTicks > 0) continue;
			if ((e.position.x - enemy.position.x) * dir < 0.0) continue;
			// Exact Hacker.cs: targets farthest contraption ahead (highest (col - myCol)*facingX*100)
			var score = (e.getColumn() - myCol) * dir * 100.0;
			if (e.isProtector) score += 1.0;
			else if (e.isCarrier) score -= 1.0;
			if (score > bestScore) {
				bestScore = score;
				best = e;
			}
		}
		return best;
	}

	public static function hackTarget(hacker:Entity, target:Entity):Void {
		target.shockedTicks = Std.int(Math.max(target.shockedTicks, HACK_SHOCK_TICKS));
		hacker.level.playSound("data_stream");
		target.level.playSound("power_off");
		hacker.level.spawnEffect("lightning_chain", hacker.position.x, hacker.position.z, {
			tx: target.position.x,
			ty: target.position.z,
			color: 0x22FF44,
			radius: 30
		});
	}
}

/** 4. ZombieCat (僵尸猫) — exact ZombieCat.cs + EnemySelfRevivalBehaviour.cs (9 lives = 8 revives + WispFly on death) */
class Ch6ZombieCatBehaviour extends EntityBehaviour {
	public static inline final INITIAL_REVIVES = 8;

	public function new() {
		super(NamespaceID.parse(VanillaIDs.ZOMBIE_CAT));
	}

	override public function init(entity:Entity):Void {
		entity.setNum("reviveTimes", INITIAL_REVIVES);
	}

	override public function postTakeDamage(entity:Entity, input:DamageInput, output:DamageOutput):Void {
		if (entity.health > 0 || entity.isDead) return;
		if ((input.effects & (DamageEffects.CRUSH | DamageEffects.EXPLOSION)) != 0) return;
		var left = Std.int(entity.getNum("reviveTimes", 0));
		if (left > 0) {
			entity.setNum("reviveTimes", left - 1);
			entity.health = entity.maxHealth;
			entity.level.playSound("revived");
			entity.level.spawnEffect("heal_plus", entity.position.x, entity.position.z, {color: 0x66FF88, radius: 24});
		}
	}

	override public function postDeath(entity:Entity, info:DeathInfo):Void {
		var isHard = (entity.level.difficulty == "hard" || entity.level.difficulty == "mvz2:hard");
		var shouldSpawn = isHard || entity.rng.nextFloat() < 0.5;
		if (shouldSpawn) {
			var fly = entity.level.spawn(VanillaIDs.WISP_FLY, entity.position.add(new Vec3(0, 20, 0)), entity);
			if (fly != null) {
				fly.faction = entity.faction;
				fly.faceLeft = entity.faceLeft;
			}
		}
	}
}

/** 5. WispFly (鬼火苍蝇) — exact WispFly.cs + WispFly_SelfDestruct.cs */
class Ch6WispFlyBehaviour extends EntityBehaviour {
	public function new() {
		super(NamespaceID.parse(VanillaIDs.WISP_FLY));
	}

	override public function init(entity:Entity):Void {
		entity.isFlying = true;
		if (entity.position.y < 20.0) entity.position.y = 20.0;
	}

	override public function postTakeDamage(entity:Entity, input:DamageInput, output:DamageOutput):Void {
		// Immune to fire damage!
		if (input.hasEffect(DamageEffects.FIRE) && output.bodyDamage > 0 && !entity.isDead) {
			entity.health = Math.min(entity.maxHealth, entity.health + output.bodyDamage);
		}
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead) return;
		if (entity.meleeTarget != null && !entity.meleeTarget.removed && !entity.meleeTarget.isDead && entity.isHostile(entity.meleeTarget)) {
			selfDestruct(entity);
		}
	}

	override public function postCollision(entity:Entity, other:Entity):Void {
		if (entity.isDead || entity.removed || other.isDead || other.removed) return;
		if (!entity.isHostile(other)) return;
		if (other.type != EntityTypes.PLANT && other.type != EntityTypes.OBSTACLE) return;
		selfDestruct(entity);
	}

	public static function selfDestruct(entity:Entity):Void {
		if (entity.isDead || entity.removed) return;
		var mult = (entity.level.difficulty == "hard" || entity.level.difficulty == "mvz2:hard") ? 1.5 : 1.0;
		var dmg = entity.getDamage() * mult;
		var targetFaction = entity.faction == 0 ? 1 : 0;
		Ch6Palace.explodeAoE(entity.level, entity.position, 28.0, dmg, DamageEffects.FIRE, entity, targetFaction, true);
		entity.level.spawnEffect("fire_burn", entity.position.x, entity.position.z, {color: 0x33FF55, radius: 28});
		entity.level.playSound("fire");
		entity.die(new DeathInfo(entity, DamageEffects.FIRE));
		entity.remove();
	}

	override public function postDeath(entity:Entity, info:DeathInfo):Void {
		entity.level.spawnEffect("fire_burn", entity.position.x, entity.position.z, {color: 0x33FF55, radius: 22});
		entity.remove();
	}
}

/** 6. NetherHunter (下界猎手) — flaming-arrow skeletal archer */
class Ch6NetherHunterBehaviour extends EntityBehaviour {
	public function new() {
		super(NamespaceID.parse(VanillaIDs.NETHER_HUNTER));
	}

	override public function init(entity:Entity):Void {
		entity.setNum("shootTimer", 45.0);
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead) return;
		var onLawn = entity.position.x <= entity.level.getEntityColumnX(entity.level.maxColumnCount - 1);
		if (onLawn && hasTargetInLane(entity)) {
			entity.velocity.x = 0;
			entity.meleeTarget = null;
			entity.state = Entity.STATE_RANGED_ATTACK;
			var st = entity.getNum("shootTimer", 45.0) - entity.getAttackSpeed();
			if (st <= 0) {
				fireFlamingArrow(entity);
				st = 45.0;
			}
			entity.setNum("shootTimer", st);
		}
	}

	function hasTargetInLane(entity:Entity):Bool {
		var myLane = entity.getLane();
		var dir = entity.getFacingX();
		for (e in entity.level.entities) {
			if (!e.canBeTargeted() || !entity.isHostile(e)) continue;
			var validType = entity.faction == 0 ? EntityTypes.isEnemyType(e.type) : (e.type == EntityTypes.PLANT || e.type == EntityTypes.OBSTACLE);
			if (!validType) continue;
			if (e.getLane() == myLane && (e.position.x - entity.position.x) * dir >= 0.0) return true;
		}
		return false;
	}

	function fireFlamingArrow(entity:Entity):Void {
		var dir = entity.getFacingX();
		var pos = entity.position.add(new Vec3(10 * dir, 50, 0));
		var projId = entity.level.getEntityDefinition(VanillaIDs.SOULFIRE_BALL) != null ? VanillaIDs.SOULFIRE_BALL : VanillaIDs.ARROW;
		var p = entity.level.spawn(projId, pos, entity);
		if (p != null) {
			p.faction = entity.faction;
			p.faceLeft = entity.faceLeft;
			p.velocity.set(15.0 * dir, 0, 0);
			p.properties.set("mvz2:damage", 40.0);
			p.properties.set("mvz2:gravity", 0.0);
		}
		entity.level.playSound("bow");
	}
}

/** 7. NetherMage (下界法师) — exact SkeletonMage.cs Fire/Frost/Lightning caster */
class Ch6NetherMageBehaviour extends EntityBehaviour {
	public static inline final VARIANT_FIRE = 1;
	public static inline final VARIANT_FROST = 2;
	public static inline final VARIANT_LIGHTNING = 3;

	public function new() {
		super(NamespaceID.parse(VanillaIDs.NETHER_MAGE));
	}

	override public function init(entity:Entity):Void {
		entity.setNum("mageVariant", entity.rng.nextInt(1, 4));
		entity.setNum("castTimer", 30.0);
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead) return;
		var onLawn = entity.position.x <= entity.level.getEntityColumnX(entity.level.maxColumnCount - 1);
		if (onLawn && hasTargetInLane(entity)) {
			entity.velocity.x = 0;
			entity.meleeTarget = null;
			entity.state = Entity.STATE_RANGED_ATTACK;
			var ct = entity.getNum("castTimer", 30.0) - entity.getAttackSpeed();
			if (ct <= 0) {
				castBolt(entity);
				ct = 30.0;
			}
			entity.setNum("castTimer", ct);
		}
	}

	function hasTargetInLane(entity:Entity):Bool {
		var myLane = entity.getLane();
		var dir = entity.getFacingX();
		for (e in entity.level.entities) {
			if (!e.canBeTargeted() || !entity.isHostile(e)) continue;
			var validType = entity.faction == 0 ? EntityTypes.isEnemyType(e.type) : (e.type == EntityTypes.PLANT || e.type == EntityTypes.OBSTACLE);
			if (!validType) continue;
			if (e.getLane() == myLane && (e.position.x - entity.position.x) * dir >= 0.0) return true;
		}
		return false;
	}

	function castBolt(entity:Entity):Void {
		var variant = Std.int(entity.getNum("mageVariant", VARIANT_FIRE));
		var dir = entity.getFacingX();
		var pos = entity.position.add(new Vec3(10 * dir, 54, 0));
		switch (variant) {
			case VARIANT_FROST:
				var pid = entity.level.getEntityDefinition(VanillaIDs.SNOWBALL) != null ? VanillaIDs.SNOWBALL : VanillaIDs.ARROW;
				var p = entity.level.spawn(pid, pos, entity);
				if (p != null) {
					p.faction = entity.faction;
					p.faceLeft = entity.faceLeft;
					p.velocity.set(15.0 * dir, 0, 0);
					p.properties.set("mvz2:damage", entity.getDamage() * 0.2);
					p.properties.set("mvz2:gravity", 0.0);
				}
				entity.level.playSound("snow");
			case VARIANT_LIGHTNING:
				for (i in 0...3) {
					var p = entity.level.spawn(VanillaIDs.ARROW, pos.add(new Vec3(i * 12 * dir, 0, 0)), entity);
					if (p != null) {
						p.faction = entity.faction;
						p.faceLeft = entity.faceLeft;
						p.velocity.set(6.0 * dir, 0, 0);
						p.properties.set("mvz2:damage", entity.getDamage() * 0.2);
						p.properties.set("mvz2:gravity", 0.0);
					}
				}
				entity.level.playSound("shock");
			default:
				var pid = entity.level.getEntityDefinition(VanillaIDs.SOULFIRE_BALL) != null ? VanillaIDs.SOULFIRE_BALL : VanillaIDs.ARROW;
				var p = entity.level.spawn(pid, pos, entity);
				if (p != null) {
					p.faction = entity.faction;
					p.faceLeft = entity.faceLeft;
					p.velocity.set(15.0 * dir, 0, 0);
					p.properties.set("mvz2:damage", entity.getDamage() * 0.8);
					p.properties.set("mvz2:gravity", 0.0);
				}
				entity.level.playSound("fire");
		}
	}
}

/** 8. LockedChestBalloon (上锁箱子的气球) — exact Balloon.cs */
class Ch6BalloonBehaviour extends EntityBehaviour {
	public function new() {
		super(NamespaceID.parse(VanillaIDs.LOCKED_CHEST_BALLOON));
	}

	override public function init(entity:Entity):Void {
		entity.isFlying = true;
		entity.position.y = 120.0;
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead) return;
		entity.velocity.x = entity.getFacingX() * entity.getSpeed() * 0.4;
		entity.position.y = 120.0;

		var passenger = getPassenger(entity);
		if (passenger != null && !passenger.removed && !passenger.isDead) {
			passenger.position.x = entity.position.x;
			passenger.position.y = entity.position.y - 40.0;
			passenger.position.z = entity.position.z - 3.0;
			passenger.velocity.y = 0;
		}

		// Harmless / remove_when_enter_house
		if (entity.position.x <= entity.level.gridLeftX - 80.0 || entity.position.x >= Ch6Palace.getEnemySpawnX(entity.level) + 120.0) {
			entity.remove();
		}
	}

	static function getPassenger(balloon:Entity):Null<Entity> {
		var pid = Std.int(balloon.getNum("passengerId", -1));
		if (pid >= 0) {
			for (e in balloon.level.entities) {
				if (e.id == pid) return e;
			}
		}
		return balloon.spawner;
	}

	override public function postDeath(entity:Entity, info:DeathInfo):Void {
		var passenger = getPassenger(entity);
		if (passenger != null && !passenger.removed && !passenger.isDead) {
			if (passenger.definition.id.full == VanillaIDs.LOCKED_CHEST) {
				LockedChestBehaviour.stun(passenger, 10.0);
			}
		}
		entity.level.playSound("balloon_pop");
		entity.remove();
	}
}

/** 9-11. RollingHayBale / RollingWood / RollingStone — exact RollingGiantBlock.cs + CrushCarts.cs + InstakillBy* */
class Ch6RollingGiantBlockBehaviour extends EntityBehaviour {
	final instakillByFire:Bool;
	final instakillByImpact:Bool;
	final instakillByWind:Bool;

	public function new(id:String, instakillByFire:Bool, instakillByImpact:Bool, instakillByWind:Bool) {
		super(NamespaceID.parse(id));
		this.instakillByFire = instakillByFire;
		this.instakillByImpact = instakillByImpact;
		this.instakillByWind = instakillByWind;
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead) return;
		entity.meleeTarget = null;
		entity.velocity.x = entity.getFacingX() * entity.getSpeed() * 0.4;
		var rot = (entity.getNum("rotation", 0.0) + entity.velocity.x) % 360.0;
		entity.setNum("rotation", rot);

		// Blown by wind (instakillByWind)
		if (instakillByWind && entity.getBool("blownByWind", false)) {
			entity.die(new DeathInfo(entity, DamageEffects.IGNORE_ARMOR));
			entity.remove();
			return;
		}

		// Harmless to house (remove_when_enter_house)
		if (entity.position.x <= entity.level.gridLeftX - 80.0 || entity.position.x >= Ch6Palace.getEnemySpawnX(entity.level) + 140.0) {
			entity.remove();
		}
	}

	override public function postCollision(entity:Entity, other:Entity):Void {
		if (entity.isDead || entity.removed || other.isDead || other.removed) return;
		if (!entity.isHostile(other)) return;
		if (other.type == EntityTypes.PLANT || other.type == EntityTypes.OBSTACLE) {
			other.takeDamage(new DamageInput(1000000.0, DamageEffects.CRUSH | DamageEffects.IGNORE_ARMOR, entity));
			entity.level.playSound("smash");
		} else if (other.type == EntityTypes.CART) {
			// Exact CrushCarts.cs
			other.die(new DeathInfo(entity, DamageEffects.CRUSH));
			other.remove();
			entity.level.playSound("smash");
		}
	}

	override public function postTakeDamage(entity:Entity, input:DamageInput, output:DamageOutput):Void {
		if (entity.isDead) return;
		if (instakillByFire && input.hasEffect(DamageEffects.FIRE)) {
			entity.health = 0;
		} else if (instakillByImpact && (input.hasEffect(DamageEffects.CRUSH) || input.hasEffect(DamageEffects.EXPLOSION))) {
			entity.health = 0;
		}
	}

	override public function postDeath(entity:Entity, info:DeathInfo):Void {
		entity.level.spawnVfx("fragment", entity.position.x, 36, entity.position.z, 0xCCAA77, 36);
		entity.remove();
	}
}

// =============================================================================
// 3. AREA CART: CorpseCart (exact CorpseCart.cs)
// =============================================================================

class Ch6CorpseCartBehaviour extends EntityBehaviour {
	public static inline final RELEASE_INTERVAL_TICKS = 15; // 0.5s @ 30 TPS

	public function new() {
		super(NamespaceID.parse(VanillaIDs.CORPSE_CART));
	}

	override public function init(entity:Entity):Void {
		entity.setNum("releaseTimer", RELEASE_INTERVAL_TICKS);
	}

	override public function update(entity:Entity):Void {
		if (!entity.isTriggered || entity.removed) return;
		var rt = Std.int(entity.getNum("releaseTimer", RELEASE_INTERVAL_TICKS)) - 1;
		if (rt <= 0) {
			rt = RELEASE_INTERVAL_TICKS;
			if (entity.level.getEntityDefinition(VanillaIDs.ZOMBIE) != null) {
				var z = entity.level.spawn(VanillaIDs.ZOMBIE, entity.position.clone(), entity);
				if (z != null) {
					z.applyCharm(); // Friendly faction=0, marches rightward fighting enemies!
				}
			}
		}
		entity.setNum("releaseTimer", rt);
	}
}

// =============================================================================
// 4. CHAPTER 6 PROJECTILES & LOCKED CHEST PICKUP
// =============================================================================

class Ch6SpectralArrowBehaviour extends EntityBehaviour {
	public function new() {
		super(NamespaceID.parse(VanillaIDs.SPECTRAL_ARROW));
	}

	override public function update(entity:Entity):Void {
		var maxX = Ch6Palace.getEnemySpawnX(entity.level) + 120.0;
		if (entity.position.x > maxX || entity.position.x < 0) entity.remove();
	}

	override public function postCollision(entity:Entity, other:Entity):Void {
		if (entity.removed || other.removed || other.isDead || !entity.isHostile(other)) return;
		if (entity.faction == 0 && !EntityTypes.isEnemyType(other.type)) return;
		if (entity.faction == 1 && other.type != EntityTypes.PLANT && other.type != EntityTypes.OBSTACLE) return;
		entity.level.damageEntity(other, entity.getDamage(), DamageEffects.NONE, entity);
		Ch6Palace.inflictGlowing(other, 150);
		entity.remove();
	}
}

class Ch6FlintBehaviour extends EntityBehaviour {
	public function new() {
		super(NamespaceID.parse(VanillaIDs.FLINT));
	}

	override public function update(entity:Entity):Void {
		if (entity.position.y <= entity.groundY + 0.5 && entity.velocity.y <= 0 && entity.ageTicks > 3) {
			entity.remove();
		}
	}

	override public function postCollision(entity:Entity, other:Entity):Void {
		if (entity.removed || other.removed || other.isDead || !entity.isHostile(other)) return;
		if (entity.faction == 0 && !EntityTypes.isEnemyType(other.type)) return;
		if (entity.faction == 1 && other.type != EntityTypes.PLANT && other.type != EntityTypes.OBSTACLE) return;
		// Lobbed projectiles ignore shieldArmor!
		var savedShield = other.shieldArmor;
		other.shieldArmor = 0;
		entity.level.damageEntity(other, entity.getDamage(), DamageEffects.NONE, entity);
		other.shieldArmor = savedShield;
		entity.remove();
	}
}

class Ch6GravelBehaviour extends EntityBehaviour {
	public function new() {
		super(NamespaceID.parse(VanillaIDs.GRAVEL));
	}

	override public function update(entity:Entity):Void {
		if (entity.position.y <= entity.groundY + 0.5 && entity.velocity.y <= 0 && entity.ageTicks > 3) {
			entity.level.playSound("butter");
			entity.remove();
		}
	}

	override public function postCollision(entity:Entity, other:Entity):Void {
		if (entity.removed || other.removed || other.isDead || !entity.isHostile(other)) return;
		if (entity.faction == 0 && !EntityTypes.isEnemyType(other.type)) return;
		if (entity.faction == 1 && other.type != EntityTypes.PLANT && other.type != EntityTypes.OBSTACLE) return;
		var savedShield = other.shieldArmor;
		other.shieldArmor = 0;
		entity.level.damageEntity(other, entity.getDamage(), DamageEffects.MUTE, entity);
		other.shieldArmor = savedShield;
		Ch6Palace.inflictGravelOnFace(other, 150);
		entity.remove();
	}
}

class Ch6CannonMissileBehaviour extends EntityBehaviour {
	public function new() {
		super(NamespaceID.parse(VanillaIDs.CANNON_MISSILE));
	}

	override public function init(entity:Entity):Void {
		entity.setBool("falling", false);
		entity.setNum("phaseTimer", 30); // 1s rise, then 1s dive
		entity.isFlying = true;
	}

	override public function update(entity:Entity):Void {
		var falling = entity.getBool("falling", false);
		if (!falling) {
			var t = Std.int(entity.getNum("phaseTimer", 30)) - 1;
			entity.setNum("phaseTimer", t);
			if (t <= 0) {
				entity.setBool("falling", true);
				var spd = Math.max(20.0, Math.abs(entity.velocity.y));
				entity.velocity.set(0, -spd, 0);
				var tx = entity.getNum("targetX", entity.position.x);
				var tz = entity.getNum("targetZ", entity.position.z);
				var gy = entity.level.getGroundY(tx, tz);
				entity.position.set(tx, gy + spd * 30.0, tz);
			}
		} else {
			if (entity.position.y <= entity.groundY + 10.0) {
				detonate(entity);
			}
		}
	}

	function detonate(entity:Entity):Void {
		var center = entity.position.clone();
		var dmg = entity.getDamage();
		var range = entity.getModFloat("mvz2:range", 120.0);
		var targetFaction = entity.faction == 0 ? 1 : 0;
		Ch6Palace.explodeAoE(
			entity.level,
			center,
			range,
			dmg,
			DamageEffects.EXPLOSION | DamageEffects.MUTE,
			entity,
			targetFaction,
			targetFaction == 0
		);
		entity.level.playSound("doom");
		entity.level.screenShake(10, 12);
		entity.level.spawnEffect("cannon_blast", center.x, center.z, {radius: range, color: 0xFF8833});

		// Danger (Evoked) Missile: bursts 36 radial fire charges (10 deg apart, 7.5% dmg each = 135)!
		if (entity.getBool("danger", false)) {
			var fireProj = entity.level.getEntityDefinition(VanillaIDs.SOULFIRE_BALL) != null ? VanillaIDs.SOULFIRE_BALL : VanillaIDs.ARROW;
			var subDmg = dmg * 0.075;
			for (i in 0...36) {
				var rad = (i * 10.0) * Math.PI / 180.0;
				var fc = entity.level.spawn(fireProj, new Vec3(center.x, 24.0, center.z), entity);
				if (fc != null) {
					fc.faction = entity.faction;
					fc.velocity.set(Math.cos(rad) * 10.0, 0, Math.sin(rad) * 10.0);
					fc.properties.set("mvz2:damage", subDmg);
					fc.properties.set("mvz2:gravity", 0.0);
				}
			}
		}
		entity.remove();
	}
}

class Ch6LockedChestTrashBehaviour extends EntityBehaviour {
	public function new() {
		super(NamespaceID.parse(VanillaIDs.LOCKED_CHEST_TRASH));
	}

	override public function update(entity:Entity):Void {
		if (entity.position.y <= entity.groundY + 0.5 && entity.velocity.y <= 0 && entity.ageTicks > 3) {
			explodeTiny(entity);
		}
	}

	override public function postCollision(entity:Entity, other:Entity):Void {
		if (entity.removed || other.removed || other.isDead || !entity.isHostile(other)) return;
		if (entity.faction == 1 && other.type != EntityTypes.PLANT && other.type != EntityTypes.OBSTACLE) return;
		if (entity.faction == 0 && !EntityTypes.isEnemyType(other.type)) return;
		entity.level.damageEntity(other, entity.getDamage(), DamageEffects.EXPLOSION, entity);
		explodeTiny(entity);
	}

	function explodeTiny(entity:Entity):Void {
		entity.level.playSound("small_explosion");
		entity.level.spawnVfx("explosion", entity.position.x, entity.position.y + 10, entity.position.z, 0xFF9944, 24);
		entity.remove();
	}
}

class Ch6ExplosiveSoulBehaviour extends EntityBehaviour {
	public function new() {
		super(NamespaceID.parse(VanillaIDs.EXPLOSIVE_SOUL));
	}

	override public function update(entity:Entity):Void {
		entity.velocity.x += entity.getFacingX();
		var maxX = Ch6Palace.getEnemySpawnX(entity.level) + 120.0;
		if (entity.position.x < 0 || entity.position.x > maxX || entity.ageTicks > 180) {
			explode(entity);
		}
	}

	override public function postCollision(entity:Entity, other:Entity):Void {
		if (entity.removed || other.removed || other.isDead || !entity.isHostile(other)) return;
		if (entity.faction == 1 && other.type != EntityTypes.PLANT && other.type != EntityTypes.OBSTACLE) return;
		if (entity.faction == 0 && !EntityTypes.isEnemyType(other.type)) return;
		explode(entity);
	}

	function explode(entity:Entity):Void {
		if (entity.removed) return;
		var targetFaction = entity.faction == 0 ? 1 : 0;
		var range = entity.getModFloat("mvz2:range", 200.0);
		Ch6Palace.explodeAoE(entity.level, entity.position, range, entity.getDamage(), DamageEffects.EXPLOSION, entity, targetFaction, targetFaction == 0);
		entity.level.playSound("explosion1");
		entity.level.spawnEffect("wither_explosion", entity.position.x, entity.position.z, {color: 0x55CCFF, radius: range});
		entity.remove();
	}
}

/** LockedChestPickup (上锁的箱子掉落物) — exact LockedChestPickup.cs (Boss ambush & up-to-3 revives!) */
class Ch6LockedChestPickupBehaviour extends EntityBehaviour {
	public function new() {
		super(NamespaceID.parse(VanillaIDs.LOCKED_CHEST_PICKUP));
	}

	override public function init(entity:Entity):Void {
		entity.setNum("pickupState", 0);
		entity.setNum("stateTimer", 30);
		entity.timeout = 150;
	}

	override public function update(entity:Entity):Void {
		if (entity.removed) return;
		var variant = Std.int(entity.getNum("variant", 0));

		if (!entity.isCollected) {
			if (variant > 0) {
				// On revival drop: if ignored for 150t (5s), permanently destroys LockedChest!
				if (entity.timeout <= 2) {
					LockedChestBehaviour.reallyDestroy(entity);
				}
			} else if (entity.ageTicks >= 300) {
				entity.isCollected = true;
			}
			return;
		}

		// Collected -> Shake (60t) -> Launch (30t) -> SmashAppear!
		var st = Std.int(entity.getNum("pickupState", 0));
		var timer = Std.int(entity.getNum("stateTimer", 30)) - 1;
		if (timer <= 0) {
			if (st == 0) {
				entity.setNum("pickupState", 1);
				entity.level.bgmOverride = VanillaIDs.BGM_PALACE_BOSS;
				timer = 60;
			} else if (st == 1) {
				entity.setNum("pickupState", 2);
				entity.level.playSound("launch");
				entity.velocity.y = 60.0;
				timer = 30;
			} else {
				var col = Std.int(Math.min(7, entity.level.maxColumnCount - 1));
				var lane = Std.int(Math.min(3, Math.floor(entity.level.maxLaneCount * 0.5)));
				var pos = entity.level.getEntityGridPosition(col, lane);
				LockedChestBehaviour.smashAppear(entity.level, new Vec3(pos.x, pos.y + 420.0, pos.z), entity, variant > 0, variant, true);
				entity.remove();
				return;
			}
		}
		entity.setNum("stateTimer", timer);
	}
}

// =============================================================================
// 5. BOSSES: LockedChest (上锁的箱子) + PinkWither (粉红凋灵)
// =============================================================================

class Ch6PinkWitherBehaviour extends EntityBehaviour {
	public function new() {
		super(NamespaceID.parse(VanillaIDs.PINK_WITHER));
	}

	override public function init(entity:Entity):Void {
		entity.isFlying = true;
		entity.isInvincible = true;
		entity.isInvisible = true;
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead) return;
		if (entity.ageTicks % 100 == 1) {
			entity.level.playSound("wither_cry");
		}
		entity.velocity.y += 0.1;
		if (entity.position.y > 800.0) {
			entity.remove();
		}
	}
}

/**
 * Exact 1:1 MVZ2 0.7 LockedChest Boss (LockedChest.cs + LockedChest_States.cs):
 *   - 18000 HP, wood shell, gravity=2, BossResistance, HP theme "locked_chest", BGM "palace_boss"
 *   - Phase 1 (100%..75% HP): Jump, Charge (3x crush), HighJump Smash (+PointyHead prick 600 dmg),
 *     Lock (Blueprint Locking: SeedPack.lock(900) x2 + lock_chain VFX), CrushingLock (PsychicShackle Chain/Bind + Key contraption counterplay)
 *   - Phase 2 (<75% HP, chains_break + 5s stun):
 *     5 HP-Threshold Jokes (Bombard 200px Nuke, ChooseYourFate -> Biohazard wave, SummonWither -> PinkWither, Giantize 8x Slam, FireBreath)
 *     + SpitTrash -> Cough (drops counterplay blueprints) -> SpecialAttack/Release (RollingStone/HayBale/Wood or Balloon+IronZombie)
 *     + Camera Petrify + SpitZombieBlueprints + PayToWin Ransom (FiveSmashes / Hyperbeam / FourSouls)
 *   - Up to MAX_REVIVE_TIMES=3 revives via LockedChestPickup (at 10% HP) -> TiredState ("Stop!") -> ReallyDestroy!
 */
class LockedChestBehaviour extends EntityBehaviour {
	// Exact state constants matching LockedChest.cs
	public static inline final STATE_IDLE = 0;
	public static inline final STATE_STUNNED = 1;
	public static inline final STATE_DEATH = 2;
	public static inline final STATE_JUMP = 10;
	public static inline final STATE_CHARGE = 11;
	public static inline final STATE_SMASH = 12;
	public static inline final STATE_LOCK = 13;
	public static inline final STATE_CRUSHING_LOCK = 14;
	public static inline final STATE_SPIT_TRASH = 15;
	public static inline final STATE_COUGH = 16;
	public static inline final STATE_SPECIAL_ATTACK = 17;
	public static inline final STATE_RELEASE_SPECIAL_ATTACK = 18;
	public static inline final STATE_CAMERA = 19;
	public static inline final STATE_SPIT_ZOMBIE_BLUEPRINTS = 20;
	public static inline final STATE_PAY_TO_WIN = 21;
	public static inline final STATE_FIVE_SMASHES = 22;
	public static inline final STATE_HYPERBEAM = 23;
	public static inline final STATE_FOUR_SOULS = 24;
	public static inline final STATE_BOMBARD = 25;
	public static inline final STATE_SUMMON_WITHER = 26;
	public static inline final STATE_GIANTIZE = 27;
	public static inline final STATE_FIREBREATH = 28;
	public static inline final STATE_TIRED = 29;

	public static inline final PHASE_1 = 0;
	public static inline final PHASE_2 = 1;
	public static inline final PHASE_2_THRESHOLD = 0.75;
	public static inline final MAX_REVIVE_TIMES = 3;
	public static inline final REVIVAL_HEALTH_PERCENTAGE = 0.1;
	public static inline final LOCK_BLUEPRINT_COUNT = 2;
	public static inline final ULTIMATE_SMASH_TIMES = 5;
	public static inline final JOKE_COUNT = 5;

	static final STATE_POOL_PHASE_1:Array<Int> = [
		STATE_JUMP, STATE_JUMP, STATE_JUMP, STATE_CHARGE,
		STATE_JUMP, STATE_JUMP, STATE_JUMP, STATE_SMASH,
		STATE_JUMP, STATE_JUMP, STATE_JUMP, STATE_LOCK,
		STATE_JUMP, STATE_JUMP, STATE_JUMP, STATE_CRUSHING_LOCK
	];

	static final STATE_POOL_PHASE_2:Array<Int> = [
		STATE_JUMP, STATE_JUMP, STATE_JUMP, STATE_CHARGE,
		STATE_JUMP, STATE_JUMP, STATE_JUMP, STATE_SMASH,
		STATE_JUMP, STATE_JUMP, STATE_JUMP, STATE_CHARGE,
		STATE_JUMP, STATE_JUMP, STATE_JUMP, STATE_SPIT_TRASH,
		STATE_CAMERA, STATE_JUMP, STATE_JUMP, STATE_JUMP,
		STATE_SPIT_ZOMBIE_BLUEPRINTS, STATE_JUMP, STATE_JUMP, STATE_JUMP,
		STATE_PAY_TO_WIN
	];

	public function new() {
		super(NamespaceID.parse(VanillaIDs.LOCKED_CHEST));
	}

	override public function init(boss:Entity):Void {
		boss.setNum("phase", PHASE_1);
		boss.setNum("lcState", STATE_IDLE);
		boss.setNum("lcSubState", 0);
		boss.setNum("lcTimer", 15);
		boss.setNum("poolIndex", 0);
		boss.setNum("nextJoke", 0);
		boss.setNum("revivedTimes", 0);
		boss.setNum("coughType", 0);
		boss.setBool("haveBeenPricked", false);
		boss.setBool("allowRevive", false);
		boss.bossSubState = 0;
		boss.bossStateTicks = 0;
	}

	public static function smashAppear(
		level:LevelEngine,
		position:Vec3,
		?spawner:Entity,
		revival:Bool = false,
		revivedTimes:Int = 0,
		allowRevive:Bool = true
	):Null<Entity> {
		var boss = level.spawn(VanillaIDs.LOCKED_CHEST, position, spawner);
		if (boss == null) return null;
		boss.setBool("allowRevive", allowRevive);
		if (revival) {
			boss.setBool("haveBeenPricked", true);
			boss.setNum("nextJoke", JOKE_COUNT);
			boss.setNum("phase", PHASE_2);
			boss.setNum("revivedTimes", revivedTimes);
			boss.health = boss.maxHealth * REVIVAL_HEALTH_PERCENTAGE;
		}
		boss.setNum("jumpTargetX", position.x);
		boss.setNum("jumpTargetZ", position.z);
		enterState(boss, STATE_SMASH, 2); // HighJump FALL
		level.notifyBossHpChanged(boss);
		return boss;
	}

	public static function forceState(boss:Entity, state:Int):Void {
		if (boss == null || boss.removed) return;
		enterState(boss, state, 0);
	}

	public static function stun(boss:Entity, seconds:Float):Void {
		if (boss == null || boss.removed || boss.isDead) return;
		enterState(boss, STATE_STUNNED, 0);
		boss.setNum("lcTimer", Std.int(Math.round(seconds * 30.0)));
		boss.level.playSound("stunned");
	}

	static function enterState(boss:Entity, state:Int, subState:Int = 0):Void {
		boss.isInvincible = false;
		boss.scaleX = 1.0;
		boss.scaleY = 1.0;
		boss.properties.set("mvz2:gravity", 2.0);
		boss.setNum("lcState", state);
		boss.setNum("lcSubState", subState);
		boss.bossSubState = state;
		boss.bossStateTicks = 0;

		switch (state) {
			case STATE_IDLE:
				boss.setNum("lcTimer", 15);
			case STATE_JUMP:
				var tx = boss.getNum("jumpTargetX", boss.position.x);
				var tz = boss.getNum("jumpTargetZ", boss.position.z);
				var ty = boss.level.getGroundY(tx, tz);
				boss.velocity = Ch6Palace.getLobVelocityByTime(boss.position, new Vec3(tx, ty, tz), 15, 2.0);
				boss.faceLeft = tx < boss.position.x;
				boss.setNum("lcTimer", 15);
			case STATE_CHARGE:
				boss.setNum("lcTimer", 30);
			case STATE_SMASH:
				boss.setNum("lcTimer", 30);
			case STATE_LOCK, STATE_CRUSHING_LOCK, STATE_CAMERA:
				boss.setNum("lcTimer", 30);
			case STATE_SPIT_TRASH, STATE_SPIT_ZOMBIE_BLUEPRINTS, STATE_RELEASE_SPECIAL_ATTACK:
				boss.setNum("lcTimer", 30);
				boss.level.playSound("chest_open");
				updateFlipX(boss);
			case STATE_COUGH:
				boss.setNum("lcTimer", 15);
				var ct = boss.rng.nextInt(0, 4);
				if (ct == 3 && boss.getLane() == 0) ct = 0;
				boss.setNum("coughType", ct);
				coughBlueprint(boss, true);
			case STATE_SPECIAL_ATTACK, STATE_PAY_TO_WIN:
				boss.level.playSound("locked_chest_giggles");
				updateFlipX(boss);
				boss.velocity.set(0, 10.0, 0);
			case STATE_FIVE_SMASHES:
				boss.setNum("lcTimer", 15);
				boss.setNum("remSmashes", ULTIMATE_SMASH_TIMES - 1);
			case STATE_HYPERBEAM, STATE_FOUR_SOULS:
				boss.setNum("lcTimer", 15);
				updateFlipX(boss);
			case STATE_BOMBARD, STATE_SUMMON_WITHER, STATE_GIANTIZE:
				boss.isInvincible = true;
				boss.faceLeft = true;
				boss.level.playSound("locked_chest_giggles");
				boss.velocity.set(0, 10.0, 0);
			case STATE_FIREBREATH:
				boss.isInvincible = true;
				boss.faceLeft = true;
				boss.level.playSound("chest_open");
				boss.setNum("lcTimer", 15);
			case STATE_STUNNED:
				boss.setNum("lcTimer", 150);
			case STATE_TIRED:
				boss.isInvincible = true;
				boss.setNum("lcTimer", 60);
			case STATE_DEATH:
				boss.setNum("lcTimer", 60);
				boss.level.playSound("locked_chest_ouch");
			default:
				boss.setNum("lcTimer", 15);
		}
	}

	static inline function updateFlipX(boss:Entity):Void {
		boss.faceLeft = boss.position.x >= Ch6Palace.getLawnCenterX(boss.level);
	}

	static inline function isOnGround(boss:Entity):Bool {
		return boss.position.y <= boss.groundY + 0.5 && boss.velocity.y <= 0.0;
	}

	override public function postCollision(entity:Entity, other:Entity):Void {
		if (entity.isDead || entity.removed || other.isDead || other.removed) return;
		var st = Std.int(entity.getNum("lcState", STATE_IDLE));
		var sub = Std.int(entity.getNum("lcSubState", 0));
		// Exact Pointy-Head Counterplay: landing on AmethystPylon pricks LockedChest for 600 dmg!
		if (st == STATE_SMASH && sub == 2 && other.properties.getBool("mvz2:has_pointy_head", false) && other.position.y < entity.position.y) {
			prickHighJump(entity, other);
		}
	}

	public static function prickHighJump(boss:Entity, source:Entity):Void {
		boss.setNum("lcSubState", 4); // PRICKED
		boss.setNum("lcTimer", 30);
		boss.setBool("haveBeenPricked", true);
		boss.properties.set("mvz2:gravity", 0.0);
		boss.velocity.set(0, 0, 0);
		boss.position.y = source.position.y + source.size.y;
		boss.level.playSound("shield_hit1");
		boss.level.playSound("locked_chest_ouch");
		boss.level.spawnVfx("hit", boss.position.x, boss.position.y, boss.position.z, 0xCC55FF, 32);
		boss.takeDamage(new DamageInput(600.0, DamageEffects.NONE, source));
	}

	override public function postDeath(entity:Entity, info:DeathInfo):Void {
		entity.petrifiedTicks = 0;
		entity.frozenTicks = 0;
		entity.sleepTicks = 0;
		if (Std.int(entity.getNum("lcState", STATE_IDLE)) != STATE_DEATH) {
			enterState(entity, STATE_DEATH, 0);
		}
	}

	override public function update(boss:Entity):Void {
		if (boss.removed) return;
		Ch6Palace.updateLevelHazards(boss.level);
		boss.bossStateTicks++;

		// Phase 2 transition at < 75% HP!
		if (!boss.isDead && Std.int(boss.getNum("phase", PHASE_1)) == PHASE_1 && boss.health / boss.maxHealth < PHASE_2_THRESHOLD) {
			boss.setNum("phase", PHASE_2);
			boss.setNum("poolIndex", 1);
			boss.level.playSound("chains_break");
			boss.level.spawnEffect("lock_chain", boss.position.x, boss.position.z, {radius: 80, color: 0xFFDD44});
			stun(boss, 5.0);
			return;
		}

		if (boss.isDead && Std.int(boss.getNum("lcState", STATE_IDLE)) != STATE_DEATH) {
			enterState(boss, STATE_DEATH, 0);
		}

		var st = Std.int(boss.getNum("lcState", STATE_IDLE));
		var sub = Std.int(boss.getNum("lcSubState", 0));
		var timer = Std.int(boss.getNum("lcTimer", 0)) - 1;
		boss.setNum("lcTimer", timer);

		switch (st) {
			case STATE_IDLE:
				updateIdle(boss, timer);
			case STATE_JUMP:
				updateJump(boss, sub, timer);
			case STATE_CHARGE:
				updateCharge(boss, sub, timer);
			case STATE_SMASH:
				updateSmash(boss, sub, timer);
			case STATE_LOCK:
				updateLock(boss, sub, timer);
			case STATE_CRUSHING_LOCK:
				updateCrushingLock(boss, sub, timer);
			case STATE_SPIT_TRASH:
				updateSpitTrash(boss, sub, timer);
			case STATE_COUGH:
				updateCough(boss, sub, timer);
			case STATE_SPECIAL_ATTACK:
				updateSpecialAttack(boss, sub);
			case STATE_RELEASE_SPECIAL_ATTACK:
				updateReleaseSpecial(boss, sub, timer);
			case STATE_CAMERA:
				updateCamera(boss, sub, timer);
			case STATE_SPIT_ZOMBIE_BLUEPRINTS:
				updateSpitZombieBlueprints(boss, sub, timer);
			case STATE_PAY_TO_WIN:
				updatePayToWin(boss, sub);
			case STATE_FIVE_SMASHES:
				updateFiveSmashes(boss, sub, timer);
			case STATE_HYPERBEAM:
				updateHyperbeam(boss, sub, timer);
			case STATE_FOUR_SOULS:
				updateFourSouls(boss, sub, timer);
			case STATE_BOMBARD:
				updateBombard(boss, sub, timer);
			case STATE_SUMMON_WITHER:
				updateSummonWither(boss, sub, timer);
			case STATE_GIANTIZE:
				updateGiantize(boss, sub, timer);
			case STATE_FIREBREATH:
				updateFireBreath(boss, sub, timer);
			case STATE_STUNNED:
				if (timer <= 0) enterState(boss, STATE_IDLE);
			case STATE_TIRED:
				updateTired(boss, sub, timer);
			case STATE_DEATH:
				updateDeath(boss, sub, timer);
			default:
				enterState(boss, STATE_IDLE);
		}
	}

	function updateIdle(boss:Entity, timer:Int):Void {
		if (Std.int(boss.getNum("revivedTimes", 0)) >= MAX_REVIVE_TIMES) {
			enterState(boss, STATE_TIRED);
			return;
		}
		if (shouldTriggerNextJoke(boss)) {
			triggerNextJoke(boss);
			return;
		}
		if (timer > 0) return;

		var phase = Std.int(boss.getNum("phase", PHASE_1));
		var pool = phase == PHASE_1 ? STATE_POOL_PHASE_1 : STATE_POOL_PHASE_2;
		var idx = Std.int(boss.getNum("poolIndex", 0)) % pool.length;
		var chosen = -1;
		for (step in 0...pool.length) {
			var probe = (idx + step) % pool.length;
			var cand = pool[probe];
			if (canEnterState(boss, cand)) {
				chosen = cand;
				boss.setNum("poolIndex", (probe + 1) % pool.length);
				break;
			}
		}
		if (chosen < 0) {
			boss.setNum("lcTimer", 15);
			return;
		}
		switchToState(boss, chosen);
	}

	function canEnterState(boss:Entity, st:Int):Bool {
		return switch (st) {
			case STATE_SMASH, STATE_SPIT_TRASH, STATE_CAMERA, STATE_PAY_TO_WIN:
				hasAnyHostileTarget(boss);
			case STATE_LOCK:
				boss.level.seedPacks.length > 0;
			case STATE_CRUSHING_LOCK:
				findBestCrushingLockGrid(boss) != null;
			default: true;
		};
	}

	function switchToState(boss:Entity, st:Int):Void {
		switch (st) {
			case STATE_SPIT_TRASH, STATE_PAY_TO_WIN, STATE_BOMBARD, STATE_SUMMON_WITHER, STATE_GIANTIZE, STATE_FIREBREATH:
				var col = Std.int(Math.min(8, boss.level.maxColumnCount - 1));
				var lane = Std.int(Math.min(2, boss.level.maxLaneCount - 1));
				jumpTo(boss, boss.level.getEntityGridPosition(col, lane), st);
			case STATE_JUMP:
				jumpTo(boss, pickRandomJumpTarget(boss, 0), STATE_IDLE);
			default:
				enterState(boss, st);
		}
	}

	function jumpTo(boss:Entity, target:Vec3, nextState:Int):Void {
		boss.setNum("jumpTargetX", target.x);
		boss.setNum("jumpTargetZ", target.z);
		boss.setNum("nextJumpState", nextState);
		enterState(boss, STATE_JUMP);
	}

	function pickRandomJumpTarget(boss:Entity, extraColDist:Int):Vec3 {
		var col = boss.getColumn();
		var lane = boss.getLane();
		var maxCol = boss.level.maxColumnCount - 1;
		var maxLane = boss.level.maxLaneCount - 1;
		var dirX = boss.getFacingX() >= 0 ? 1 : -1;
		if (col <= 1) dirX = 1;
		else if (col >= maxCol - 1) dirX = -1;

		var laneChoices:Array<Int> = [];
		for (off in [-2, -1, 1, 2]) {
			var nl = lane + off;
			if (nl >= 0 && nl <= maxLane) laneChoices.push(off);
		}
		var loff = laneChoices.length > 0 ? laneChoices[boss.rng.nextInt(0, laneChoices.length)] : 0;
		var coff = dirX * (3 - Std.int(Math.abs(loff)) + extraColDist);
		var tc = Std.int(Math.max(0, Math.min(maxCol, col + coff)));
		var tl = Std.int(Math.max(0, Math.min(maxLane, lane + loff)));
		return boss.level.getEntityGridPosition(tc, tl);
	}

	function updateJump(boss:Entity, sub:Int, timer:Int):Void {
		if (sub == 0) {
			if (isOnGround(boss) && boss.bossStateTicks >= 4) {
				boss.velocity.set(0, 0, 0);
				boss.level.playSound("wood1");
				boss.setNum("lcSubState", 1);
				boss.setNum("lcTimer", 5);
			}
		} else if (timer <= 0) {
			var next = Std.int(boss.getNum("nextJumpState", STATE_IDLE));
			boss.setNum("nextJumpState", STATE_IDLE);
			enterState(boss, next);
		}
	}

	function updateCharge(boss:Entity, sub:Int, timer:Int):Void {
		switch (sub) {
			case 0: // Shake
				if (timer <= 0) {
					var t = pickRandomJumpTarget(boss, 3);
					boss.velocity = Ch6Palace.getLobVelocityByTime(boss.position, t, 15, 2.0);
					boss.faceLeft = t.x < boss.position.x;
					boss.setNum("lcSubState", 1);
				}
			case 1, 2: // Charge hops 1 & 2
				if (isOnGround(boss) && boss.bossStateTicks >= 34) {
					boss.level.playSound("wood1");
					chargeCrush(boss);
					var t = pickRandomJumpTarget(boss, 3);
					boss.velocity = Ch6Palace.getLobVelocityByTime(boss.position, t, 15, 2.0);
					boss.faceLeft = t.x < boss.position.x;
					boss.setNum("lcSubState", sub + 1);
				}
			case 3: // Charge hop 3
				if (isOnGround(boss)) {
					boss.velocity.set(0, 0, 0);
					boss.level.playSound("wood1");
					chargeCrush(boss);
					boss.setNum("lcSubState", 4);
					boss.setNum("lcTimer", 5);
				}
			default:
				if (timer <= 0) enterState(boss, STATE_IDLE);
		}
	}

	function chargeCrush(boss:Entity):Void {
		var targetFaction = boss.faction == 0 ? 1 : 0;
		var hit = Ch6Palace.explodeAoE(boss.level, boss.position, 52.0, 300.0, DamageEffects.CRUSH | DamageEffects.IGNORE_ARMOR, boss, targetFaction, true);
		if (hit > 0) boss.level.playSound("smash");
	}

	function updateSmash(boss:Entity, sub:Int, timer:Int):Void {
		switch (sub) {
			case 0: // Shake
				if (timer <= 0) {
					var target = findSmashTargetPos(boss);
					boss.setNum("jumpTargetX", target.x);
					boss.setNum("jumpTargetZ", target.z);
					boss.setNum("lcSubState", 1);
					boss.setNum("lcTimer", 30);
					boss.level.playSound("launch");
				}
			case 1: // Skyward jump
				boss.velocity.set(0, 40.0, 0);
				if (timer <= 0) boss.setNum("lcSubState", 2);
			case 2: // Fall onto target
				var tx = boss.getNum("jumpTargetX", boss.position.x);
				var tz = boss.getNum("jumpTargetZ", boss.position.z);
				boss.velocity.set((tx - boss.position.x) * 0.4, -45.0, (tz - boss.position.z) * 0.4);
				if (isOnGround(boss)) {
					boss.velocity.set(0, 0, 0);
					// Check pointy head directly underneath first
					for (other in boss.level.entities) {
						if (!other.removed && !other.isDead && boss.isHostile(other) && other.properties.getBool("mvz2:has_pointy_head", false) && boss.position.distXZ(other.position) <= 44.0) {
							prickHighJump(boss, other);
							return;
						}
					}
					var targetFaction = boss.faction == 0 ? 1 : 0;
					Ch6Palace.explodeAoE(boss.level, boss.position, 100.0, 1800.0, DamageEffects.EXPLOSION | DamageEffects.IGNORE_ARMOR, boss, targetFaction, true);
					boss.level.playSound("smash");
					boss.level.screenShake(10, 15);
					boss.level.spawnEffect("giant_slam", boss.position.x, boss.position.z, {radius: 100.0, color: 0xAA8866});
					boss.setNum("lcSubState", 3);
					boss.setNum("lcTimer", 30);
				}
			case 3, 4: // Land recovery or Pricked recovery
				boss.velocity.set(0, 0, 0);
				if (timer <= 0) enterState(boss, STATE_IDLE);
		}
	}

	function findSmashTargetPos(boss:Entity):Vec3 {
		var pricked = boss.getBool("haveBeenPricked", false);
		var pointy:Array<Entity> = [];
		var normal:Array<Entity> = [];
		for (e in boss.level.entities) {
			if (!e.canBeTargeted() || !boss.isHostile(e)) continue;
			if (e.type != EntityTypes.PLANT && e.type != EntityTypes.OBSTACLE) continue;
			if (e.properties.getBool("mvz2:has_pointy_head", false)) pointy.push(e);
			else normal.push(e);
		}
		var pick:Null<Entity> = null;
		if (!pricked && pointy.length > 0) pick = pointy[boss.rng.nextInt(0, pointy.length)];
		else if (normal.length > 0) pick = normal[boss.rng.nextInt(0, normal.length)];
		else if (pointy.length > 0) pick = pointy[boss.rng.nextInt(0, pointy.length)];
		return pick != null ? pick.position.clone() : boss.position.clone();
	}

	/** Exact LockState: locks LOCK_BLUEPRINT_COUNT (2) random unlocked SeedPacks for 30s (900t) + lock_chain VFX! */
	function updateLock(boss:Entity, sub:Int, timer:Int):Void {
		if (sub == 0) {
			if (timer <= 0) {
				lockRandomBlueprints(boss, LOCK_BLUEPRINT_COUNT);
				boss.level.spawnEffect("lock_chain", boss.position.x, boss.position.z, {radius: 90.0, color: 0xAA66FF});
				boss.level.screenShake(10, 15);
				boss.level.playSound("locked");
				boss.setNum("lcSubState", 1);
				boss.setNum("lcTimer", 30);
			}
		} else if (timer <= 0) {
			enterState(boss, STATE_IDLE);
		}
	}

	public static function lockRandomBlueprints(boss:Entity, count:Int = LOCK_BLUEPRINT_COUNT):Int {
		var unlocked:Array<SeedPack> = [];
		for (sp in boss.level.seedPacks) {
			if (!sp.isLocked()) unlocked.push(sp);
		}
		var n = Std.int(Math.min(count, unlocked.length));
		for (_ in 0...n) {
			var idx = boss.rng.nextInt(0, unlocked.length);
			var pack = unlocked[idx];
			unlocked.splice(idx, 1);
			pack.lock(Ch6Palace.LOCK_TICKS);
		}
		return n;
	}

	/** Exact CrushingLockState: instakills highest-neighbor grid & spawns PsychicShackle chain/bind! */
	function updateCrushingLock(boss:Entity, sub:Int, timer:Int):Void {
		if (sub == 0) {
			if (timer <= 0) {
				var g = findBestCrushingLockGrid(boss);
				if (g != null) {
					var m = g.getMainEntity();
					if (m != null) {
						m.die(new DeathInfo(boss, DamageEffects.CRUSH | DamageEffects.IGNORE_ARMOR));
						m.remove();
					}
					var reqId = pickRequiredContraptionId(boss);
					Ch6Palace.spawnPsychicShackle(boss.level, g.column, g.lane, reqId);
				}
				boss.level.spawnEffect("lock_chain", boss.position.x, boss.position.z, {radius: 96.0, color: 0xCC44FF});
				boss.level.screenShake(10, 15);
				boss.level.playSound("locked");
				boss.level.playSound("smash");
				boss.setNum("lcSubState", 1);
				boss.setNum("lcTimer", 30);
			}
		} else if (timer <= 0) {
			enterState(boss, STATE_IDLE);
		}
	}

	function findBestCrushingLockGrid(boss:Entity):Null<LawnGrid> {
		var best:Null<LawnGrid> = null;
		var bestNeighbors = -1;
		for (g in boss.level.grids) {
			var m = g.getMainEntity();
			if (m == null || m.type != EntityTypes.PLANT || !m.properties.getBool("mvz2:canDeactive", true)) continue;
			var count = 0;
			for (dx in -1...2) {
				for (dy in -1...2) {
					if (dx == 0 && dy == 0) continue;
					var ng = boss.level.getGrid(g.column + dx, g.lane + dy);
					if (ng != null && ng.getMainEntity() != null) count++;
				}
			}
			if (count > bestNeighbors) {
				bestNeighbors = count;
				best = g;
			}
		}
		return best;
	}

	function pickRequiredContraptionId(boss:Entity):String {
		var pool:Array<String> = [];
		for (sp in boss.level.seedPacks) {
			if (!sp.isLocked() && !sp.entityDef.properties.getBool("mvz2:upgradeBlueprint", false)) {
				pool.push(sp.entityDef.id.full);
			}
		}
		if (pool.length == 0) return VanillaIDs.DISPENSER;
		return pool[boss.rng.nextInt(0, pool.length)];
	}

	function updateSpitTrash(boss:Entity, sub:Int, timer:Int):Void {
		if (sub == 0) {
			if (timer <= 0) {
				boss.setNum("lcSubState", 1);
				boss.setNum("lcTimer", 150); // 5s trash spray
			}
		} else {
			if (boss.ageTicks % 5 == 0) {
				var dir = boss.getFacingX();
				var trash = boss.level.spawn(VanillaIDs.LOCKED_CHEST_TRASH, boss.position.add(new Vec3(0, 30, 0)), boss);
				if (trash != null) {
					trash.faction = boss.faction;
					trash.properties.set("mvz2:damage", boss.getDamage() * 0.35);
					trash.velocity.set((boss.rng.nextFloat() * 10.0 + 10.0) * dir, boss.rng.nextFloat() * 10.0 + 10.0, boss.rng.nextRange(-2.5, 2.5));
				}
				boss.level.playSound("bow");
			}
			if (timer <= 0) enterState(boss, STATE_COUGH);
		}
	}

	static function coughBlueprint(boss:Entity, first:Bool):Void {
		var ct = Std.int(boss.getNum("coughType", 0));
		var counterIds = [VanillaIDs.PUNCHTON, VanillaIDs.WOODEN_FAN, VanillaIDs.SOUL_FURNACE, VanillaIDs.PISTENSER];
		var bpId = first ? counterIds[ct % counterIds.length] : VanillaIDs.DISPENSER;
		var bp = boss.level.spawn(VanillaIDs.BLUEPRINT_PICKUP, boss.position.add(new Vec3(0, 30, 0)), boss);
		if (bp != null) {
			bp.setStr("blueprintId", bpId);
			bp.velocity.set((boss.rng.nextFloat() * 10.0 + 10.0) * boss.getFacingX(), boss.rng.nextFloat() * 5.0 + 5.0, boss.rng.nextRange(-6.0, 6.0));
		}
		boss.level.playSound("locked_chest_cough");
	}

	function updateCough(boss:Entity, sub:Int, timer:Int):Void {
		if (timer > 0) return;
		if (sub < 2) {
			coughBlueprint(boss, false);
			boss.setNum("lcSubState", sub + 1);
			boss.setNum("lcTimer", 15);
		} else {
			enterState(boss, hasAnyHostileTarget(boss) ? STATE_SPECIAL_ATTACK : STATE_IDLE);
		}
	}

	function updateSpecialAttack(boss:Entity, sub:Int):Void {
		if (!isOnGround(boss)) return;
		if (sub < 2) {
			boss.velocity.set(0, 10.0, 0);
			boss.level.playSound("wood1");
			boss.setNum("lcSubState", sub + 1);
		} else {
			enterState(boss, STATE_RELEASE_SPECIAL_ATTACK);
		}
	}

	function updateReleaseSpecial(boss:Entity, sub:Int, timer:Int):Void {
		if (timer > 0) return;
		switch (sub) {
			case 0:
				var ct = Std.int(boss.getNum("coughType", 0));
				switch (ct) {
					case 3: // Balloon + Iron Helmetted Zombie
						var zid = boss.level.getEntityDefinition(VanillaIDs.IRON_ZOMBIE) != null ? VanillaIDs.IRON_ZOMBIE : VanillaIDs.ZOMBIE;
						var z = boss.level.spawn(zid, boss.position.clone(), boss);
						var b = boss.level.spawn(VanillaIDs.LOCKED_CHEST_BALLOON, boss.position.add(new Vec3(0, 120, 0)), z);
						if (b != null && z != null) {
							b.setNum("passengerId", z.id);
							boss.level.playSound("balloon_inflate");
						}
					case 1:
						boss.level.spawn(VanillaIDs.ROLLING_HAY_BALE, boss.position.clone(), boss);
						boss.level.playSound("dragon_breath");
					case 2:
						boss.level.spawn(VanillaIDs.ROLLING_WOOD, boss.position.clone(), boss);
						boss.level.playSound("dragon_breath");
					default:
						boss.level.spawn(VanillaIDs.ROLLING_STONE, boss.position.clone(), boss);
						boss.level.playSound("dragon_breath");
				}
				boss.setNum("lcSubState", 1);
				boss.setNum("lcTimer", 15);
			case 1:
				boss.level.playSound("chest_close");
				boss.setNum("lcSubState", 2);
				boss.setNum("lcTimer", 15);
			default:
				enterState(boss, STATE_IDLE);
		}
	}

	function updateCamera(boss:Entity, sub:Int, timer:Int):Void {
		if (timer > 0) return;
		switch (sub) {
			case 0:
				boss.level.playSound("chest_open");
				var cx = boss.position.x + boss.getFacingX() * 240.0;
				var cz = boss.position.z;
				for (e in boss.level.entities) {
					if (!e.canBeTargeted() || e.type != EntityTypes.PLANT || !boss.isHostile(e)) continue;
					if (!e.properties.getBool("mvz2:canDeactive", true)) continue;
					if (Math.abs(e.position.x - cx) <= 80.0 && Math.abs(e.position.z - cz) <= 120.0) {
						e.applyPetrify(180);
					}
				}
				boss.level.spawnEffect("petrify_dust", cx, cz, {radius: 120.0, color: 0xDDDDDD});
				boss.setNum("lcSubState", 1);
				boss.setNum("lcTimer", 30);
			case 1:
				boss.level.playSound("chest_close");
				boss.setNum("lcSubState", 2);
				boss.setNum("lcTimer", 30);
			default:
				enterState(boss, STATE_IDLE);
		}
	}

	function updateSpitZombieBlueprints(boss:Entity, sub:Int, timer:Int):Void {
		if (sub == 0) {
			if (timer <= 0) {
				boss.setNum("lcSubState", 1);
				boss.setNum("lcTimer", 30);
			}
		} else if (sub == 1) {
			if (boss.ageTicks % 6 == 0) {
				var zid = boss.level.getEntityDefinition(VanillaIDs.IRON_ZOMBIE) != null ? VanillaIDs.IRON_ZOMBIE : VanillaIDs.ZOMBIE;
				var lane = boss.rng.nextInt(0, boss.level.maxLaneCount);
				var col = Std.int(Math.max(4, boss.level.maxColumnCount - 1 - boss.rng.nextInt(0, 3)));
				var pos = boss.level.getEntityGridPosition(col, lane);
				boss.level.spawn(zid, pos, boss);
				boss.level.playSound("bow");
			}
			if (timer <= 0) {
				boss.level.playSound("chest_close");
				boss.setNum("lcSubState", 2);
				boss.setNum("lcTimer", 15);
			}
		} else if (timer <= 0) {
			enterState(boss, STATE_IDLE);
		}
	}

	function updatePayToWin(boss:Entity, sub:Int):Void {
		if (!isOnGround(boss)) return;
		if (sub < 2) {
			boss.velocity.set(0, 10.0, 0);
			boss.level.playSound("wood1");
			boss.setNum("lcSubState", sub + 1);
			return;
		}
		var ults = [STATE_FIVE_SMASHES, STATE_HYPERBEAM, STATE_FOUR_SOULS];
		var ult = ults[boss.rng.nextInt(0, ults.length)];
		var starCost = (boss.level.difficulty == "hard" || boss.level.difficulty == "mvz2:hard") ? 2 : 1;
		var moneyCost = 2000;
		var opts:Array<String> = [];
		var actions:Array<Int> = [];
		if (boss.level.money >= moneyCost) {
			opts.push('支付${moneyCost}宝石');
			actions.push(0);
		}
		if (boss.level.starshards >= starCost) {
			opts.push('支付${starCost}星之碎片');
			actions.push(1);
		}
		opts.push("拒绝");
		actions.push(2);

		boss.level.requestFateChoice(opts, function(chosenIdx:Int) {
			var act = (chosenIdx >= 0 && chosenIdx < actions.length) ? actions[chosenIdx] : 2;
			if (act == 0 && boss.level.money >= moneyCost) {
				boss.level.addMoney(-moneyCost);
				boss.level.playSound("cash_register");
				enterState(boss, STATE_IDLE);
			} else if (act == 1 && boss.level.starshards >= starCost) {
				boss.level.addStarshard(-starCost);
				boss.level.playSound("starshard_use");
				enterState(boss, STATE_IDLE);
			} else {
				boss.level.playSound("locked_chest_giggles");
				enterState(boss, ult);
			}
		});
	}

	function updateFiveSmashes(boss:Entity, sub:Int, timer:Int):Void {
		switch (sub) {
			case 0:
				if (timer <= 0) {
					var t = findSmashTargetPos(boss);
					boss.setNum("jumpTargetX", t.x);
					boss.setNum("jumpTargetZ", t.z);
					boss.setNum("lcSubState", 1);
					boss.setNum("lcTimer", 15);
					boss.level.playSound("launch");
				}
			case 1:
				boss.velocity.set(0, 50.0, 0);
				if (timer <= 0) boss.setNum("lcSubState", 2);
			case 2:
				var tx = boss.getNum("jumpTargetX", boss.position.x);
				var tz = boss.getNum("jumpTargetZ", boss.position.z);
				boss.velocity.set((tx - boss.position.x) * 0.5, -50.0, (tz - boss.position.z) * 0.5);
				if (isOnGround(boss)) {
					boss.velocity.set(0, 0, 0);
					Ch6Palace.breakTile(boss.level, boss.getColumn(), boss.getLane(), boss, false);
					boss.level.playSound("smash");
					boss.level.screenShake(10, 15);
					boss.level.spawnEffect("giant_slam", boss.position.x, boss.position.z, {radius: 90.0});
					var rem = Std.int(boss.getNum("remSmashes", 0));
					if (rem > 0) {
						boss.setNum("remSmashes", rem - 1);
						var t = findSmashTargetPos(boss);
						boss.setNum("jumpTargetX", t.x);
						boss.setNum("jumpTargetZ", t.z);
						boss.setNum("lcSubState", 1);
						boss.setNum("lcTimer", 15);
						boss.level.playSound("launch");
					} else {
						boss.setNum("lcSubState", 3);
						boss.setNum("lcTimer", 30);
					}
				}
			default:
				if (timer <= 0) enterState(boss, STATE_IDLE);
		}
	}

	function updateHyperbeam(boss:Entity, sub:Int, timer:Int):Void {
		switch (sub) {
			case 0:
				if (timer <= 0) {
					boss.level.playSound("chest_open");
					boss.setNum("lcSubState", 1);
					boss.setNum("lcTimer", 15);
				}
			case 1:
				if (timer <= 0) {
					boss.level.playSound("master_spark");
					boss.setNum("lcSubState", 2);
					boss.setNum("lcTimer", 45);
				}
			default:
				var dir = boss.getFacingX();
				var myLane = boss.getLane();
				for (e in boss.level.entities.copy()) {
					if (!e.canBeTargeted() || e.type != EntityTypes.PLANT || !boss.isHostile(e)) continue;
					if (Math.abs(e.getLane() - myLane) <= 1 && (e.position.x - boss.position.x) * dir >= 0) {
						boss.level.damageEntity(e, 40.0, DamageEffects.MUTE, boss);
					}
				}
				if (timer % 8 == 0) {
					boss.level.spawnEffect("wither_beam", boss.position.x, boss.position.z, {
						tx: boss.position.x + 880 * dir,
						ty: boss.position.z,
						color: 0xFF55FF,
						radius: 72.0
					});
				}
				if (timer <= 0) stun(boss, 10.0);
		}
	}

	function updateFourSouls(boss:Entity, sub:Int, timer:Int):Void {
		if (timer > 0) return;
		switch (sub) {
			case 0:
				boss.level.playSound("chest_open");
				boss.setNum("lcSubState", 1);
				boss.setNum("lcTimer", 15);
			case 1:
				for (_ in 0...4) {
					var soul = boss.level.spawn(VanillaIDs.EXPLOSIVE_SOUL, boss.position.add(new Vec3(0, 30, 0)), boss);
					if (soul != null) {
						soul.faction = boss.faction;
						soul.faceLeft = boss.faceLeft;
						soul.properties.set("mvz2:damage", boss.getDamage());
						soul.velocity.set((boss.rng.nextFloat() * 10.0 + 10.0) * -boss.getFacingX(), 0, boss.rng.nextRange(-4.0, 4.0));
					}
				}
				boss.level.playSound("nyaightmare_scream");
				boss.level.playSound("fire_charge");
				boss.setNum("lcSubState", 2);
				boss.setNum("lcTimer", 30);
			case 2:
				boss.level.playSound("chest_close");
				boss.setNum("lcSubState", 3);
				boss.setNum("lcTimer", 15);
			default:
				enterState(boss, STATE_IDLE);
		}
	}

	// ---- Phase 2 HP-Threshold Jokes (5) ----

	function shouldTriggerNextJoke(boss:Entity):Bool {
		var joke = Std.int(boss.getNum("nextJoke", 0));
		if (joke >= JOKE_COUNT) return false;
		var phase2Hp = boss.maxHealth * PHASE_2_THRESHOLD;
		var threshold = phase2Hp - phase2Hp * (joke + 1) / (JOKE_COUNT + 2);
		return boss.health < threshold;
	}

	function triggerNextJoke(boss:Entity):Void {
		var joke = Std.int(boss.getNum("nextJoke", 0));
		boss.setNum("nextJoke", joke + 1);
		switch (joke) {
			case 0: switchToState(boss, STATE_BOMBARD);
			case 1: doChooseYourFateJoke(boss);
			case 2: switchToState(boss, STATE_SUMMON_WITHER);
			case 3: switchToState(boss, STATE_GIANTIZE);
			case 4: switchToState(boss, STATE_FIREBREATH);
		}
	}

	function doChooseYourFateJoke(boss:Entity):Void {
		boss.level.requestFateChoice(["潘多拉的魔盒", "尸潮", "黑太阳"], function(_:Int) {
			boss.level.showBanner("哦不好意思，你选什么都没用！", 90);
			boss.level.playSound("biohazard");
			var zid = boss.level.getEntityDefinition(VanillaIDs.IRON_ZOMBIE) != null ? VanillaIDs.IRON_ZOMBIE : VanillaIDs.ZOMBIE;
			var maxC = boss.level.maxColumnCount;
			for (c in [maxC - 1, maxC - 2]) {
				for (l in 0...boss.level.maxLaneCount) {
					if (c >= 0) boss.level.spawn(zid, boss.level.getEntityGridPosition(c, l), boss);
				}
			}
		});
	}

	function updateBombard(boss:Entity, sub:Int, timer:Int):Void {
		switch (sub) {
			case 0, 1:
				if (isOnGround(boss)) {
					boss.velocity.set(0, 10.0, 0);
					boss.level.playSound("wood1");
					boss.setNum("lcSubState", sub + 1);
				}
			case 2:
				if (isOnGround(boss)) {
					boss.level.showBanner("炸弹已经在路上了！", 90);
					boss.setNum("lcSubState", 3);
					boss.setNum("lcTimer", 60);
				}
			case 3:
				if (timer <= 0) {
					boss.level.playSound("locked_chest_giggles");
					boss.level.showBanner("我就是炸弹！", 60);
					var cx = Ch6Palace.getLawnCenterX(boss.level);
					var cz = Ch6Palace.getLawnCenterZ(boss.level);
					boss.velocity = Ch6Palace.getLobVelocityByTime(boss.position, new Vec3(cx, 0, cz), 15, 2.0);
					boss.setNum("lcSubState", 4);
				}
			default:
				if (isOnGround(boss) && boss.bossStateTicks >= 80) {
					boss.velocity.set(0, 0, 0);
					var targetFaction = boss.faction == 0 ? 1 : 0;
					Ch6Palace.explodeAoE(boss.level, boss.position, 200.0, boss.getDamage() * 18.0, DamageEffects.EXPLOSION | DamageEffects.IGNORE_ARMOR, boss, targetFaction, true);
					boss.level.playSound("nukeblast");
					boss.level.screenShake(12, 45);
					boss.level.spawnEffect("wither_explosion", boss.position.x, boss.position.z, {radius: 200.0, color: 0x33FF44});
					enterState(boss, STATE_IDLE);
				}
		}
	}

	function updateSummonWither(boss:Entity, sub:Int, timer:Int):Void {
		switch (sub) {
			case 0, 1:
				if (isOnGround(boss)) {
					boss.velocity.set(0, 10.0, 0);
					boss.level.playSound("wood1");
					boss.setNum("lcSubState", sub + 1);
				}
			case 2:
				if (isOnGround(boss)) {
					boss.level.playSound("soul_sand");
					boss.setNum("lcSubState", 3);
					boss.setNum("lcTimer", 45);
				}
			case 3:
				if (timer <= 0) {
					var pos = boss.position.add(new Vec3(boss.getFacingX() * 80.0, 40.0, 0));
					boss.level.spawn(VanillaIDs.PINK_WITHER, pos, boss);
					boss.level.playSound("wither_spawn");
					boss.setNum("lcSubState", 4);
					boss.setNum("lcTimer", 45);
				}
			default:
				if (timer <= 0) {
					boss.level.playSound("pop");
					enterState(boss, STATE_IDLE);
				}
		}
	}

	function updateGiantize(boss:Entity, sub:Int, timer:Int):Void {
		switch (sub) {
			case 0, 1:
				if (isOnGround(boss)) {
					boss.velocity.set(0, 10.0, 0);
					boss.level.playSound("wood1");
					boss.setNum("lcSubState", sub + 1);
				}
			case 2:
				if (isOnGround(boss)) {
					boss.level.playSound("grow_big");
					boss.setNum("lcSubState", 3);
					boss.setNum("lcTimer", 20);
				}
			case 3:
				var p = 1.0 - (Math.max(0, timer) / 20.0);
				boss.scaleX = 1.0 + p * 7.0;
				boss.scaleY = 1.0 + p * 7.0;
				if (timer <= 0) {
					boss.level.playSound("launch");
					boss.setNum("lcSubState", 4);
					boss.setNum("lcTimer", 20);
				}
			case 4:
				boss.velocity.set(0, 60.0, 0);
				if (timer <= 0) boss.setNum("lcSubState", 5);
			case 5:
				var tx = boss.level.getEntityColumnX(Std.int(Math.min(7, boss.level.maxColumnCount - 1)));
				var tz = boss.level.getEntityLaneZ(Std.int(Math.min(3, boss.level.maxLaneCount - 1)));
				boss.velocity.set((tx - boss.position.x) * 0.5, -80.0, (tz - boss.position.z) * 0.5);
				if (isOnGround(boss)) {
					boss.velocity.set(0, 0, 0);
					var targetFaction = boss.faction == 0 ? 1 : 0;
					Ch6Palace.explodeAoE(boss.level, boss.position, 220.0, 1800.0, DamageEffects.CRUSH | DamageEffects.IGNORE_ARMOR, boss, targetFaction, true);
					boss.level.playSound("doom");
					boss.level.screenShake(45, 30);
					boss.level.spawnEffect("giant_slam", boss.position.x, boss.position.z, {radius: 220.0});
					boss.setNum("lcSubState", 6);
					boss.setNum("lcTimer", 20);
				}
			default:
				var p = Math.max(0, timer) / 20.0;
				boss.scaleX = 1.0 + p * 7.0;
				boss.scaleY = 1.0 + p * 7.0;
				if (timer == 19) boss.level.playSound("shrink");
				if (timer <= 0) enterState(boss, STATE_IDLE);
		}
	}

	function updateFireBreath(boss:Entity, sub:Int, timer:Int):Void {
		switch (sub) {
			case 0:
				if (timer <= 0) {
					boss.level.playSound("dragon_breath");
					boss.setNum("lcSubState", 1);
					boss.setNum("lcTimer", 45);
				}
			case 1:
				if (timer % 6 == 0) {
					var dir = boss.getFacingX();
					boss.level.spawnEffect("dragon_breath", boss.position.x, boss.position.z, {
						tx: boss.position.x + 560 * dir,
						ty: boss.position.z,
						color: 0xFF5511,
						radius: 90.0
					});
					var targetFaction = boss.faction == 0 ? 1 : 0;
					Ch6Palace.explodeAoE(boss.level, boss.position.add(new Vec3(180 * dir, 0, 0)), 180.0, 30.0, DamageEffects.FIRE, boss, targetFaction, true);
				}
				if (timer <= 0) {
					boss.level.playSound("locked_chest_ouch");
					boss.velocity.set(0, 10.0, 0);
					boss.setNum("lcSubState", 2);
				}
			case 2, 3:
				if (isOnGround(boss)) {
					boss.level.playSound("wood1");
					boss.velocity.set(0, 10.0, 0);
					boss.setNum("lcSubState", sub + 1);
				}
			default:
				if (isOnGround(boss)) enterState(boss, STATE_IDLE);
		}
	}

	function updateTired(boss:Entity, sub:Int, timer:Int):Void {
		if (timer > 0) return;
		if (sub == 0) {
			boss.level.playSound("pop");
			boss.level.showBanner("停手吧！不玩了！", 90);
			boss.setNum("lcSubState", 1);
			boss.setNum("lcTimer", 60);
		} else {
			reallyDestroy(boss);
		}
	}

	function updateDeath(boss:Entity, sub:Int, timer:Int):Void {
		switch (sub) {
			case 0: // 2s twitching hops
				boss.faceLeft = !boss.faceLeft;
				if (isOnGround(boss)) boss.velocity.set(0, 10.0, 0);
				if (timer <= 0) {
					boss.setNum("lcSubState", 1);
					boss.setNum("lcTimer", 30);
				}
			case 1: // 1s calm
				if (timer <= 0) {
					boss.level.playSound("locked_chest_death");
					boss.setNum("lcSubState", 2);
					boss.setNum("lcTimer", 45);
				}
			case 2: // 1.5s open
				if (timer <= 0) {
					boss.setNum("lcSubState", 3);
					boss.setNum("lcTimer", 15);
				}
			default: // 0.5s close -> drop revive pickup or ReallyDestroy!
				if (timer <= 0) {
					var revived = Std.int(boss.getNum("revivedTimes", 0));
					if (boss.getBool("allowRevive", false) && revived < MAX_REVIVE_TIMES) {
						var drop = boss.level.spawn(VanillaIDs.LOCKED_CHEST_PICKUP, boss.position.clone(), boss);
						if (drop != null) {
							drop.setNum("variant", revived + 1);
						}
						boss.remove();
					} else {
						reallyDestroy(boss);
					}
				}
		}
	}

	public static function reallyDestroy(entity:Entity):Void {
		if (entity.removed) return;
		entity.level.spawnEffect("cannon_blast", entity.position.x, entity.position.z, {radius: 120.0, color: 0xFFCC44});
		entity.level.spawnEffect("starshard_burst", entity.position.x, entity.position.z, {radius: 90.0, color: 0x66EEFF});
		entity.level.playSound("explosion1");
		entity.level.playSound("wood1");
		entity.level.screenShake(15, 10);
		entity.remove();
	}

	function hasAnyHostileTarget(boss:Entity):Bool {
		for (e in boss.level.entities) {
			if (e.canBeTargeted() && !e.isInvincible && boss.isHostile(e) && (e.type == EntityTypes.PLANT || e.type == EntityTypes.OBSTACLE)) {
				return true;
			}
		}
		return false;
	}
}
