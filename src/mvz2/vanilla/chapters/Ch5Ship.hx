package mvz2.vanilla.chapters;

import mvz2.vanilla.VanillaContent;
import mvz2.vanilla.VanillaIDs;
import mvz2.vanilla.chapters.ArtifactsAndCurses.DifficultyRules;
import mvz2.vanilla.stages.StageRegistry;
import pvzengine.base.NamespaceID;
import pvzengine.level.Buff;
import pvzengine.level.Damage;
import pvzengine.level.Entity;
import pvzengine.level.EntityBehaviour;
import pvzengine.level.EntityDefinition;
import pvzengine.level.EntityTypes;
import pvzengine.level.LawnGrid;
import pvzengine.level.LevelEngine;
import pvzengine.tools.FrameTimer;
import pvzengine.tools.Vec3;

/**
 * Complete 1:1 MVZ2 release-0.7 Chapter 5 (Palanquin Ship) implementation:
 *
 *  1. ALL 9 Chapter 5 Contraptions (exact Unity 0.7 roster from Contraptions/Chapter5 + ship_5 upgrade):
 *     - GunpowderBarrel (+ Gunpowder / FuriousGunpowder twinkling explosive pickups)
 *     - Triplenser (3-lane dispenser + 3-body orbiting Hell Planet evoke)
 *     - FireworkDispenser (anti-air AoE firework launcher + permanent Big Firework evoke)
 *     - Repeatenser (double-shot dispenser + rapid barrage + Large Arrow evoke)
 *     - HighFrequencyPulseDispenser (ship_5 upgrade from Repeatenser: 4-shot + permanent 6-shot evoke)
 *     - Beacon (5-way shuriken shooter + 10-meteor shower evoke converting hostile showers)
 *     - WoodenFan (triggerable lane blower / full-lawn evoke; clears flying mobs, fire, water stains; reflects Tornados & Giant Fireballs)
 *     - ElasticCloud (suspension placement on air/void & deck; bounces enemies & reflects projectiles; evoke jump-slam shockwave)
 *     - JeweledPagoda (ascent + golden laser disabling empty grids in lane -> drops floor(disabled/3) Starshards)
 *
 *  2. ALL 7 Chapter 5 Enemies (exact Unity 0.7 roster from Enemies/Chapter5 + VanillaIDs Ch5):
 *     - UndeadFlyingObject (ALL 5 variants: red, green, blue, rainbow, black)
 *     - ZombieCloud (Normal raindrop -> WaterStain, Thunder lightning absorption + 3s shock, Snow ice absorption + freezing snowflakes)
 *     - CannoneerZombie (Cannon shield 1110 HP firing CannonballZombie every 240t with recoil + Railgun achievement hook)
 *     - CannonballZombie (fast low-flying metal zombie at y=20, light mass)
 *     - PopCaptain (PopCaptainCap 50 HP, alternating SmashDown/SmashUp lane-shift & edge-kill + 3s stun)
 *     - ZombieCow (summoned by Black UFO, drops CowHorn artifact pickup on death)
 *     - ReflectiveBarrierZombie (ReflectiveBarrier shield 710 HP reflecting projectiles as ReflectionBullet)
 *
 *  3. UnzanFist Cart (flying air-immune giant fist lane-clear with punch launch & ufo trigger SFX)
 *
 *  4. RedDragon Boss (Stage ship_11 + red_dragons_revenge):
 *     - 50,000 HP, BossResistance, "red_dragon" HP bar theme, "ship_boss" BGM
 *     - 2 Phases (P2 <= 50% HP) across all 13 states: Appear, Idle, Roar, Jump, Spit, FlapWings,
 *       Eat (with Corpse/Charcoal/Dynamite fueling), FireBreath (with Self-Explode counterplay),
 *       LargeFireball (with WoodenFan reflect -> 5s Stun counterplay), SpitUp (meteor shower),
 *       Fly (aerial swoop + DetonateFireGrids -> TailSwipe), TailSwipe, Stunned,
 *       and full Death -> DeathRoar -> DeathFly -> Ship Deck Break sequence!
 */
class Ch5Ship {
	public static inline final EFFECT_METEOR_SHOWER = "mvz2:beacon_meteor_shower";
	public static inline final EFFECT_GOLDEN_GRID = "mvz2:golden_grid_marker";
	public static inline final EFFECT_WATER_STAIN = "mvz2:water_stain";
	public static inline final EFFECT_PAGODA_LASER = "mvz2:pagoda_laser";

	public static final LANE_CHANGE_BUFF:BuffDefinition = new LaneChangeBuffDef();
	public static final STOLEN_BY_UFO_BUFF:BuffDefinition = new StolenByUFOBuffDef();
	public static final ABSORBED_BY_UFO_BUFF:BuffDefinition = new AbsorbedByUFOBuffDef();

	/** Registers the Chapter 5 (Palanquin Ship) plug-in with VanillaContent. */
	public static function register():Void {
		VanillaContent.registerChapterHooks({
			chapterId: "ship",
			register: registerAll,
			onStageStart: onStageStart,
			onStageUpdate: onStageUpdate,
			onBossSpawn: onBossSpawn
		});
	}

	/** Registers RedDragon spawn hooks onto an explicit StageRegistry instance. */
	public static function registerBossHooks(registry:StageRegistry):Void {
		if (registry == null) return;
		registry.registerBossSpawnHook(VanillaIDs.STAGE_SHIP_11, spawnRedDragonForStage);
		registry.registerBossSpawnHook(VanillaIDs.STAGE_RED_DRAGONS_REVENGE, spawnRedDragonForStage);
		registry.registerBossSpawnHook(VanillaIDs.RED_DRAGON, spawnRedDragonForStage);
	}

	/** Registers all Chapter 5 contraptions, pickups, projectiles, effects, enemies, cart, and RedDragon boss. */
	public static function registerAll(engine:LevelEngine):Void {
		if (engine == null) return;

		// 1. Contraptions (All 9 Ship contraptions)
		VanillaContent.registerContraption(engine, VanillaIDs.GUNPOWDER_BARREL, new GunpowderBarrelBehaviour(), {
			cost: 50,
			maxHealth: 300,
			damage: 150,
			rechargeId: VanillaIDs.RECHARGE_SHORT,
			placement: "normal"
		});
		var gbDef = engine.getEntityDefinition(VanillaIDs.GUNPOWDER_BARREL);
		if (gbDef != null) {
			gbDef.properties.set("mvz2:dynamite", true);
			gbDef.properties.set("mvz2:producer", true);
			gbDef.properties.set("mvz2:range", 120.0);
			gbDef.properties.set("mvz2:shell", NamespaceID.parse("mvz2:wood"));
		}

		VanillaContent.registerContraption(engine, VanillaIDs.TRIPLENSER, new TriplenserBehaviour(), {
			cost: 300,
			maxHealth: 300,
			damage: 20,
			rechargeId: VanillaIDs.RECHARGE_SHORT,
			placement: "normal"
		});

		VanillaContent.registerContraption(engine, VanillaIDs.FIREWORK_DISPENSER, new FireworkDispenserBehaviour(), {
			cost: 100,
			maxHealth: 300,
			damage: 200,
			rechargeId: VanillaIDs.RECHARGE_SHORT,
			placement: "normal"
		});
		var fwDef = engine.getEntityDefinition(VanillaIDs.FIREWORK_DISPENSER);
		if (fwDef != null) {
			fwDef.properties.set("mvz2:range", 120.0);
			fwDef.properties.set("mvz2:projectileId", NamespaceID.parse(VanillaIDs.FIREWORK));
		}

		VanillaContent.registerContraption(engine, VanillaIDs.REPEATENSER, new RepeatenserBehaviour(), {
			cost: 200,
			maxHealth: 300,
			damage: 20,
			rechargeId: VanillaIDs.RECHARGE_SHORT,
			placement: "normal"
		});

		VanillaContent.registerContraption(engine, VanillaIDs.HIGH_FREQUENCY_PULSE_DISPENSER, new ShipHFPDDispenserBehaviour(), {
			cost: 250,
			maxHealth: 300,
			damage: 20,
			rechargeId: VanillaIDs.RECHARGE_VERY_LONG,
			placement: "upgrade",
			upgradeFrom: VanillaIDs.REPEATENSER
		});

		VanillaContent.registerContraption(engine, VanillaIDs.BEACON, new BeaconBehaviour(), {
			cost: 150,
			maxHealth: 300,
			damage: 20,
			rechargeId: VanillaIDs.RECHARGE_SHORT,
			placement: "normal"
		});
		var beaconDef = engine.getEntityDefinition(VanillaIDs.BEACON);
		if (beaconDef != null) {
			beaconDef.properties.set("mvz2:isLightSource", true);
			beaconDef.properties.set("mvz2:lightRange", new Vec3(256, 256, 256));
			beaconDef.properties.set("mvz2:projectileId", NamespaceID.parse(VanillaIDs.SHURIKEN));
		}

		VanillaContent.registerContraption(engine, VanillaIDs.WOODEN_FAN, new WoodenFanBehaviour(), {
			cost: 100,
			maxHealth: 300,
			rechargeId: VanillaIDs.RECHARGE_SHORT,
			placement: "normal",
			isTriggerable: true,
			onTrigger: WoodenFanBehaviour.triggerFan
		});
		var fanDef = engine.getEntityDefinition(VanillaIDs.WOODEN_FAN);
		if (fanDef != null) {
			fanDef.properties.set("mvz2:shell", NamespaceID.parse("mvz2:wood"));
			fanDef.properties.set("mvz2:canDeactive", false);
		}

		VanillaContent.registerContraption(engine, VanillaIDs.ELASTIC_CLOUD, new ElasticCloudBehaviour(), {
			cost: 100,
			maxHealth: 3000,
			rechargeId: VanillaIDs.RECHARGE_LONG,
			placement: "suspension",
			gridLayers: [LawnGrid.LAYER_MAIN]
		});
		var ecDef = engine.getEntityDefinition(VanillaIDs.ELASTIC_CLOUD);
		if (ecDef != null) {
			ecDef.properties.set("mvz2:shell", NamespaceID.parse("mvz2:cloud"));
			ecDef.properties.set("mvz2:defensive", true);
			ecDef.properties.set("mvz2:canDeactive", false);
			ecDef.properties.set("mvz2:airInteraction", 0);
			ecDef.properties.set("mvz2:waterInteraction", 0);
			ecDef.properties.set("mvz2:gravity", 1.0);
		}

		VanillaContent.registerContraption(engine, VanillaIDs.JEWELED_PAGODA, new JeweledPagodaBehaviour(), {
			cost: 200,
			maxHealth: 300,
			rechargeId: VanillaIDs.RECHARGE_SHORT,
			placement: "any"
		});
		var jpDef = engine.getEntityDefinition(VanillaIDs.JEWELED_PAGODA);
		if (jpDef != null) {
			jpDef.properties.set("mvz2:invincible", true);
			jpDef.properties.set("mvz2:no_evoke", true);
			jpDef.properties.set("mvz2:gravity", 0.0);
			jpDef.properties.set("mvz2:isLightSource", true);
			jpDef.properties.set("mvz2:lightRange", new Vec3(256, 256, 256));
		}

		// 2. Pickups (Gunpowder & Furious Gunpowder)
		VanillaContent.registerPickup(engine, VanillaIDs.GUNPOWDER, new GunpowderTwinkleBehaviour(VanillaIDs.GUNPOWDER), {
			energyValue: 50,
			maxTimeout: 300
		});
		var gpDef = engine.getEntityDefinition(VanillaIDs.GUNPOWDER);
		if (gpDef != null) {
			gpDef.properties.set("mvz2:damage", 150.0);
			gpDef.properties.set("mvz2:range", 120.0);
		}
		VanillaContent.registerPickup(engine, VanillaIDs.FURIOUS_GUNPOWDER, new GunpowderTwinkleBehaviour(VanillaIDs.FURIOUS_GUNPOWDER), {
			energyValue: 100,
			maxTimeout: 150
		});
		var fgpDef = engine.getEntityDefinition(VanillaIDs.FURIOUS_GUNPOWDER);
		if (fgpDef != null) {
			fgpDef.properties.set("mvz2:damage", 150.0);
			fgpDef.properties.set("mvz2:range", 120.0);
		}
		// Ensure Blueprint & Artifact pickups exist for Green UFO / ZombieCow drops even without XML
		VanillaContent.registerPickup(engine, VanillaIDs.BLUEPRINT_PICKUP, null, {maxTimeout: 600});
		VanillaContent.registerPickup(engine, VanillaIDs.ARTIFACT_PICKUP, null, {maxTimeout: 600});
		VanillaContent.registerPickup(engine, VanillaIDs.STARSHARD, null, {maxTimeout: 600});
		VanillaContent.registerPickup(engine, VanillaIDs.REDSTONE, null, {energyValue: 25, maxTimeout: 300});

		// 3. Projectiles (All Ch5 projectiles)
		registerCh5Projectile(engine, VanillaIDs.HELL_PLANET_OTHERWORLD, new ShipHellPlanetBehaviour(VanillaIDs.HELL_PLANET_OTHERWORLD), 999, 0, 900, true);
		registerCh5Projectile(engine, VanillaIDs.HELL_PLANET_EARTH, new ShipHellPlanetBehaviour(VanillaIDs.HELL_PLANET_EARTH), 333, 0, 900, true);
		registerCh5Projectile(engine, VanillaIDs.HELL_PLANET_MOON, new ShipHellPlanetBehaviour(VanillaIDs.HELL_PLANET_MOON), 111, 0, 900, true);

		registerCh5Projectile(engine, VanillaIDs.FIREWORK, new ShipFireworkProjectileBehaviour(VanillaIDs.FIREWORK, 120.0, "firework_blast"), 200, 0, 10, true);
		registerCh5Projectile(engine, VanillaIDs.FIREWORK_BIG, new ShipFireworkProjectileBehaviour(VanillaIDs.FIREWORK_BIG, 280.0, "firework_large_blast"), 200, 0, 10, true);
		registerCh5Projectile(engine, VanillaIDs.BEACON_METEOR, new ShipBeaconMeteorProjectileBehaviour(), 900, 0, 300, true);
		registerCh5Projectile(engine, VanillaIDs.FALLING_STAR, new ShipFallingStarProjectileBehaviour(), 80, 0, 300, true);
		registerCh5Projectile(engine, VanillaIDs.EXPLOSIVE_LARGE_FIREBALL, new ShipExplosiveLargeFireballBehaviour(), 1800, 0, 900, true);
		registerCh5Projectile(engine, VanillaIDs.FIRE_CHARGE, new ShipFireChargeProjectileBehaviour(), 100, 0, 600, true);
		registerCh5Projectile(engine, VanillaIDs.LARGE_ARROW, new ShipLargeArrowProjectileBehaviour(), 600, 0, 600, true);
		registerCh5Projectile(engine, VanillaIDs.SHURIKEN, new ShipShurikenProjectileBehaviour(), 20, 0, 600, true);
		registerCh5Projectile(engine, VanillaIDs.REFLECTION_BULLET, new ShipReflectionBulletBehaviour(), 20, 0, 600, true);

		// Ensure basic arrow exists for standalone tests without XML
		if (engine.getEntityDefinition(VanillaIDs.ARROW) == null) {
			VanillaContent.registerProjectile(engine, VanillaIDs.ARROW, null, {damage: 20, gravity: 0, maxTimeout: 600});
		}

		// 4. Interactive Ch5 Effects (Tornado, DragonFireBreath, GridFire, WaterStain, MeteorShower, GoldenGridMarker)
		registerEffectDef(engine, VanillaIDs.TORNADO, new TornadoEffectBehaviour(), 240, new Vec3(64, 120, 64));
		registerEffectDef(engine, VanillaIDs.DRAGON_FIRE_BREATH, new DragonFireBreathBehaviour(), 60, new Vec3(96, 96, 96));
		registerEffectDef(engine, VanillaIDs.GRID_FIRE, new GridFireBehaviour(), 600, new Vec3(80, 80, 80));
		registerEffectDef(engine, EFFECT_WATER_STAIN, new WaterStainBehaviour(), 450, new Vec3(48, 16, 48));
		registerEffectDef(engine, EFFECT_METEOR_SHOWER, new BeaconMeteorShowerBehaviour(), -1, new Vec3(1, 1, 1));
		registerEffectDef(engine, EFFECT_GOLDEN_GRID, new GoldenGridMarkerBehaviour(), -1, new Vec3(1, 1, 1));

		// 5. Chapter 5 Enemies (All 7)
		var ufoDef = VanillaContent.registerEnemy(engine, VanillaIDs.UNDEAD_FLYING_OBJECT, new UndeadFlyingObjectBehaviour(), {
			maxHealth: 100,
			damage: 100,
			speed: 1.0,
			shell: "mvz2:metal",
			isFlying: true,
			includeCoreBehaviour: false
		});
		stripBehaviour(ufoDef, "mvz2:enemy_common");
		ufoDef.properties.set("mvz2:size", new Vec3(80, 56, 56));
		ufoDef.properties.set("mvz2:mass", -2.0);
		ufoDef.properties.set("mvz2:flying_enemy", true);

		var cloudDef = VanillaContent.registerEnemy(engine, VanillaIDs.ZOMBIE_CLOUD, new ZombieCloudBehaviour(), {
			maxHealth: 200,
			damage: 100,
			speed: 1.0,
			shell: "mvz2:cloud",
			isFlying: true,
			includeCoreBehaviour: false
		});
		stripBehaviour(cloudDef, "mvz2:enemy_common");
		cloudDef.properties.set("mvz2:size", new Vec3(64, 44, 64));
		cloudDef.properties.set("mvz2:mass", -2.0);
		cloudDef.properties.set("mvz2:gravity", 0.0);
		cloudDef.properties.set("mvz2:flying_enemy", true);

		var cannoneerDef = VanillaContent.registerEnemy(engine, VanillaIDs.CANNONEER_ZOMBIE, new CannoneerZombieBehaviour(), {
			maxHealth: 200,
			damage: 100,
			speed: 1.0,
			startingShield: VanillaIDs.CANNON_ARMOR,
			shell: "mvz2:flesh",
			includeCoreBehaviour: false
		});
		ensureEnemyCore(engine, cannoneerDef);

		var ballDef = VanillaContent.registerEnemy(engine, VanillaIDs.CANNONBALL_ZOMBIE, new CannonballZombieBehaviour(), {
			maxHealth: 100,
			damage: 100,
			speed: 4.0,
			shell: "mvz2:metal",
			isFlying: true,
			includeCoreBehaviour: false
		});
		ensureEnemyCore(engine, ballDef);
		ballDef.properties.set("mvz2:size", new Vec3(38, 26, 38));
		ballDef.properties.set("mvz2:mass", -1.0);

		var popDef = VanillaContent.registerEnemy(engine, VanillaIDs.POP_CAPTAIN, new PopCaptainBehaviour(), {
			maxHealth: 1100,
			damage: 100,
			speed: 1.5,
			startingArmor: VanillaIDs.POP_CAPTAIN_CAP,
			shell: "mvz2:flesh",
			includeCoreBehaviour: false
		});
		stripBehaviour(popDef, "mvz2:enemy_common");
		popDef.properties.set("mvz2:size", new Vec3(40, 110, 40));
		popDef.properties.set("mvz2:mass", 1.0);
		popDef.properties.set("mvz2:range", 60.0);

		var cowDef = VanillaContent.registerEnemy(engine, VanillaIDs.ZOMBIE_COW, new ZombieCowBehaviour(), {
			maxHealth: 100,
			damage: 100,
			speed: 1.0,
			shell: "mvz2:flesh",
			includeCoreBehaviour: false
		});
		ensureEnemyCore(engine, cowDef);
		cowDef.properties.set("mvz2:size", new Vec3(64, 60, 48));
		cowDef.properties.set("mvz2:deathSound", NamespaceID.parse("mvz2:zombie_cow_death"));

		var refDef = VanillaContent.registerEnemy(engine, VanillaIDs.REFLECTIVE_BARRIER_ZOMBIE, new ShipReflectiveBarrierZombieBehaviour(), {
			maxHealth: 200,
			damage: 100,
			speed: 1.0,
			startingShield: VanillaIDs.REFLECTIVE_BARRIER,
			shell: "mvz2:flesh",
			includeCoreBehaviour: false
		});
		ensureEnemyCore(engine, refDef);

		// 6. UnzanFist Cart (Ship lane-clear giant fist)
		var fistDef = VanillaContent.registerCart(engine, VanillaIDs.UNZAN_FIST, new UnzanFistBehaviour(), {
			speed: 20.0,
			includeCommonBehaviour: false
		});
		stripBehaviour(fistDef, "mvz2:cart_common");
		fistDef.properties.set("mvz2:gravity", 0.0);
		fistDef.properties.set("mvz2:airInteraction", 0);
		fistDef.properties.set("mvz2:waterInteraction", 0);
		fistDef.properties.set("mvz2:cartTriggerSound", NamespaceID.parse("mvz2:ufo"));

		// 7. RedDragon Boss (Stage ship_11 + red_dragons_revenge)
		var dragonDef = VanillaContent.registerBoss(engine, VanillaIDs.RED_DRAGON, new RedDragonBehaviour(), {
			maxHealth: 50000,
			hpTheme: "red_dragon",
			bgmTrack: VanillaIDs.BGM_SHIP_BOSS,
			bgmPhase2Track: VanillaIDs.BGM_SHIP_BOSS,
			shell: "mvz2:flesh"
		});
		dragonDef.properties.set("mvz2:size", new Vec3(240, 210, 210));
		dragonDef.properties.set("mvz2:damage", 100.0);
		dragonDef.properties.set("mvz2:gravity", 1.0);
		dragonDef.properties.set("mvz2:airInteraction", 0);
		dragonDef.properties.set("mvz2:takenCrushDamage", 900.0);
	}

	static function registerCh5Projectile(
		engine:LevelEngine,
		id:String,
		beh:EntityBehaviour,
		damage:Float,
		gravity:Float,
		maxTimeout:Int,
		stripCommon:Bool
	):EntityDefinition {
		var def = VanillaContent.registerProjectile(engine, id, beh, {
			damage: damage,
			gravity: gravity,
			maxTimeout: maxTimeout,
			includeCommonBehaviour: !stripCommon
		});
		if (stripCommon) stripBehaviour(def, "mvz2:projectile_common");
		return def;
	}

	static function registerEffectDef(engine:LevelEngine, id:String, beh:EntityBehaviour, maxTimeout:Int, size:Vec3):EntityDefinition {
		var def = engine.getEntityDefinition(id);
		if (def == null) {
			def = new EntityDefinition(NamespaceID.parse(id), EntityTypes.EFFECT);
			engine.registerEntityDef(def);
		}
		def.properties.set("mvz2:maxTimeout", maxTimeout);
		def.properties.set("mvz2:size", size);
		engine.registerBehaviour(beh);
		var hasId = false;
		for (bid in def.behaviourIds) {
			if (bid.full == beh.id.full) {
				hasId = true;
				break;
			}
		}
		if (!hasId) def.behaviourIds.push(beh.id);
		if (def.behaviours.indexOf(beh) < 0) def.behaviours.push(beh);
		return def;
	}

	public static function stripBehaviour(def:EntityDefinition, behId:String):Void {
		if (def == null) return;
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

	static function ensureEnemyCore(engine:LevelEngine, def:EntityDefinition):Void {
		if (def == null) return;
		var core = engine.behaviourDefs.get("mvz2:enemy_common");
		if (core == null) return;
		var hasId = false;
		for (bid in def.behaviourIds) {
			if (bid.full == "mvz2:enemy_common") {
				hasId = true;
				break;
			}
		}
		if (!hasId) def.behaviourIds.push(core.id);
		if (def.behaviours.indexOf(core) < 0) def.behaviours.push(core);
	}

	static function onStageStart(level:LevelEngine, stageId:String):Void {
		if (stageId == VanillaIDs.STAGE_SHIP_11 || stageId == VanillaIDs.STAGE_RED_DRAGONS_REVENGE) {
			level.bossHpTheme = "red_dragon";
		}
	}

	static function onStageUpdate(level:LevelEngine, stageId:String):Void {
		// Ensure frozen ZombieClouds immediately absorb ice & transform into Snow Clouds even while frozenTicks > 0!
		for (e in level.entities) {
			if (e.removed || e.isDead) continue;
			if (e.definition.id.full == VanillaIDs.ZOMBIE_CLOUD && (e.frozenTicks > 0 || e.chilledTicks > 0)) {
				e.frozenTicks = 0;
				e.chilledTicks = 0;
				ZombieCloudBehaviour.changeVariant(e, ZombieCloudBehaviour.VARIANT_SNOW);
			}
		}
	}

	static function onBossSpawn(level:LevelEngine, stageId:String):Null<Entity> {
		var norm = StageRegistry.normalizeId(stageId);
		if (norm != VanillaIDs.STAGE_SHIP_11 && norm != VanillaIDs.STAGE_RED_DRAGONS_REVENGE && norm != VanillaIDs.RED_DRAGON) {
			return null;
		}
		return spawnRedDragon(level, null);
	}

	public static function spawnRedDragonForStage(level:LevelEngine, spec:StageSpec):Null<Entity> {
		return spawnRedDragon(level, spec);
	}

	/** Spawns RedDragon with its canonical Appear entry, Boss HP bar theme "red_dragon", and "ship_boss" BGM. */
	public static function spawnRedDragon(level:LevelEngine, ?spec:StageSpec):Null<Entity> {
		if (level == null || level.getEntityDefinition(VanillaIDs.RED_DRAGON) == null) return null;
		var midLane = Std.int(Math.floor(level.maxLaneCount * 0.5));
		var startPos = new Vec3(RedDragonBehaviour.APPEAR_START_X, RedDragonBehaviour.APPEAR_START_Y, level.getEntityLaneZ(midLane));
		var boss = level.spawn(VanillaIDs.RED_DRAGON, startPos);
		if (boss != null) {
			RedDragonBehaviour.startAppear(boss);
			level.bossBarActive = true;
			level.activeBossId = VanillaIDs.RED_DRAGON;
			level.bossHpTheme = (spec != null && spec.bossHpTheme.length > 0) ? spec.bossHpTheme : "red_dragon";
			level.bgmOverride = (spec != null && spec.bossBgm.length > 0) ? spec.bossBgm : VanillaIDs.BGM_SHIP_BOSS;
			level.notifyBossHpChanged(boss);
		}
		return boss;
	}

	// =========================================================================
	// SHARED CHAPTER 5 COMBAT / GRID / EFFECT HELPERS
	// =========================================================================

	public static inline function isAirborneOrFlying(e:Entity):Bool {
		return e.isFlying || (e.position.y - e.groundY) >= 40.0;
	}

	public static inline function isAnchored(e:Entity):Bool {
		return e.properties.getBool("mvz2:anchored_contraption", false);
	}

	public static function isGridGoldenDisabled(grid:LawnGrid):Bool {
		if (grid == null) return false;
		var marker = grid.extraLayers.get("mvz2:golden_grid");
		return marker != null && !marker.removed && !marker.isDead;
	}

	public static function disableGridGolden(grid:LawnGrid, source:Entity):Bool {
		if (grid == null) return false;
		if (isGridGoldenDisabled(grid)) return false;
		if (grid.getMainEntity() != null || grid.getEntity(LawnGrid.LAYER_CARRIER) != null || grid.getEntity(LawnGrid.LAYER_PROTECTOR) != null) {
			return false;
		}
		var pos = grid.level.getEntityGridPosition(grid.column, grid.lane);
		var marker = grid.level.spawn(EFFECT_GOLDEN_GRID, pos, source);
		if (marker == null) return false;
		marker.isInvisible = true;
		marker.isInvincible = true;
		grid.setLayerEntity(LawnGrid.LAYER_MAIN, marker);
		grid.extraLayers.set("mvz2:golden_grid", marker);
		grid.level.spawnEffect("evoke_ring", pos.x, pos.z, {color: 0xFFDD44, radius: 34.0});
		return true;
	}

	public static function explodeArea(
		level:LevelEngine,
		source:Entity,
		center:Vec3,
		radius:Float,
		faction:Int,
		damage:Float,
		effects:Int,
		hitFriendly:Bool,
		?filter:Entity->Bool
	):Array<{target:Entity, output:DamageOutput}> {
		var results:Array<{target:Entity, output:DamageOutput}> = [];
		var snap = level.entities.copy();
		for (other in snap) {
			if (other == source || other.removed || other.isDead || other.isInvincible) continue;
			var isHostileTarget = (other.faction != faction);
			if (!hitFriendly && !isHostileTarget) continue;
			if (!EntityTypes.isEnemyType(other.type) && other.type != EntityTypes.PLANT && other.type != EntityTypes.OBSTACLE) continue;
			if (filter != null && !filter(other)) continue;
			var dx = center.x - other.position.x;
			var dz = center.z - other.position.z;
			if (Math.sqrt(dx * dx + dz * dz) <= radius + Math.max(other.size.x, other.size.z) * 0.35) {
				var out = level.damageEntity(other, damage, effects, source);
				results.push({target: other, output: out});
			}
		}
		return results;
	}

	/** Shifts a contraption or enemy to (targetCol, targetLane), or kills contraptions pushed off-deck. */
	public static function shiftEntityToGrid(entity:Entity, targetCol:Int, targetLane:Int, source:Entity):Void {
		if (entity == null || entity.removed || entity.isDead) return;
		var level = entity.level;
		var targetGrid = level.getGrid(targetCol, targetLane);
		if (entity.type == EntityTypes.PLANT) {
			if (isAnchored(entity)) return;
			if (targetGrid == null) {
				entity.die(new DeathInfo(source, DamageEffects.CRUSH | DamageEffects.IGNORE_ARMOR));
				entity.remove();
				return;
			}
			var oldGrid = entity.occupiedGrid;
			if (oldGrid != null) oldGrid.clearEntity(entity);
			// Clear conflicting entity on same layer at target grid
			var existing = targetGrid.getEntity(entity.layer);
			if (existing != null && existing != entity) {
				existing.die(new DeathInfo(source, DamageEffects.CRUSH));
				existing.remove();
			}
			var pos = level.getEntityGridPosition(targetCol, targetLane);
			entity.position.x = pos.x;
			entity.position.z = pos.z;
			entity.position.y = level.getGroundY(pos.x, pos.z);
			targetGrid.setEntity(entity);
		} else if (entity.type == EntityTypes.ENEMY) {
			if (targetGrid != null) {
				entity.position.z = level.getEntityLaneZ(targetLane);
			}
		}
	}

	public static function spawnMeteorShower(
		level:LevelEngine,
		faction:Int,
		damage:Float,
		count:Int,
		variant:Int,
		?spawner:Entity
	):Null<Entity> {
		var shower = level.spawn(EFFECT_METEOR_SHOWER, new Vec3(0, 0, 0), spawner);
		if (shower != null) {
			shower.faction = faction;
			shower.setNum("damage", damage);
			shower.setNum("count", count);
			shower.setNum("variant", variant);
			shower.setNum("state", 0);
			shower.setField("timer", new FrameTimer(90));
		}
		return shower;
	}

	public static function spawnGridFireAtGrid(grid:LawnGrid, source:Entity, damage:Float = 1.0):Null<Entity> {
		if (grid == null) return null;
		var level = grid.level;
		var pos = level.getEntityGridPosition(grid.column, grid.lane);
		for (e in level.entities) {
			if (!e.removed && !e.isDead && e.definition.id.full == VanillaIDs.GRID_FIRE) {
				if (e.getColumn() == grid.column && e.getLane() == grid.lane) {
					e.timeout = 600;
					e.faction = source != null ? source.faction : 1;
					return e;
				}
			}
		}
		var gf = level.spawn(VanillaIDs.GRID_FIRE, pos, source);
		if (gf != null) {
			gf.faction = source != null ? source.faction : 1;
			gf.properties.set("mvz2:damage", damage);
			gf.timeout = 600;
			level.spawnEffect("fire_burn", pos.x, pos.z, {radius: 36.0});
		}
		return gf;
	}

	public static function spawnWaterStainAt(level:LevelEngine, x:Float, z:Float, frozen:Bool, source:Entity):Null<Entity> {
		var col = level.getColumn(x);
		var lane = level.getLane(z + level.gridHeight * 0.5);
		var grid = level.getGrid(col, lane);
		if (grid == null || grid.isVoid || grid.isWater) return null;
		for (e in level.entities) {
			if (!e.removed && !e.isDead && e.definition.id.full == EFFECT_WATER_STAIN) {
				if (Math.abs(e.position.x - x) < 28 && Math.abs(e.position.z - z) < 28) {
					e.timeout = 450;
					if (frozen) {
						e.setBool("frozen", true);
						e.setNum("freezeTicks", 300);
					}
					return e;
				}
			}
		}
		var ws = level.spawn(EFFECT_WATER_STAIN, new Vec3(x, level.getGroundY(x, z), z), source);
		if (ws != null) {
			ws.timeout = 450;
			if (frozen) {
				ws.setBool("frozen", true);
				ws.setNum("freezeTicks", 300);
			}
		}
		return ws;
	}

	public static function getRightBorderX(level:LevelEngine):Float {
		return level.area != null ? level.area.enemySpawnX : 1080.0;
	}
}

// =============================================================================
// CHAPTER 5 SHARED BUFFS (LaneChange, StolenByUFO, AbsorbedByUFO)
// =============================================================================

private class LaneChangeBuffDef extends BuffDefinition {
	public function new() {
		super(NamespaceID.parse("mvz2:ch5_lane_change"));
	}

	override public function onUpdate(buff:Buff, entity:Entity):Void {
		var targetZ = entity.getNum("targetLaneZ", entity.position.z);
		var dz = targetZ - entity.position.z;
		var step = 10.0;
		if (Math.abs(dz) <= step) {
			entity.position.z = targetZ;
			buff.remainingTicks = 1;
		} else {
			entity.position.z += (dz > 0 ? step : -step);
		}
	}
}

private class StolenByUFOBuffDef extends BuffDefinition {
	public static inline final TIMEOUT = 60;
	public static inline final ABSORB_SPEED = 2.0;

	public function new() {
		super(NamespaceID.parse("mvz2:stolen_by_ufo"));
	}

	override public function onUpdate(buff:Buff, entity:Entity):Void {
		var ufoId = Std.int(entity.getNum("abductorUfoId", -1));
		var ufo:Null<Entity> = null;
		for (e in entity.level.entities) {
			if (!e.removed && !e.isDead && e.id == ufoId) {
				ufo = e;
				break;
			}
		}
		if (ufo == null) {
			// UFO destroyed mid-abduction: release contraption safely back onto ground!
			entity.isInvincible = false;
			entity.isFlying = false;
			entity.scaleX = 1.0;
			entity.scaleY = 1.0;
			entity.position.y = entity.groundY;
			entity.velocity.y = 0;
			entity.setBool("stolenByUfo", false);
			buff.remainingTicks = 1;
			return;
		}

		entity.isInvincible = true;
		entity.isFlying = true;
		var dy = ufo.position.y - entity.position.y;
		entity.velocity.y = entity.velocity.y * 0.8 + (dy >= 0 ? 1.0 : -1.0) * ABSORB_SPEED * 0.2;
		var pct = Math.max(0.05, buff.remainingTicks / TIMEOUT);
		entity.scaleX = pct;
		entity.scaleY = pct;

		if (buff.remainingTicks <= 1) {
			ufo.setStr("stolenEntityId", entity.definition.id.full);
			entity.isInvincible = false;
			entity.remove();
		}
	}
}

private class AbsorbedByUFOBuffDef extends BuffDefinition {
	public function new() {
		super(NamespaceID.parse("mvz2:absorbed_by_ufo"));
	}

	override public function onUpdate(buff:Buff, entity:Entity):Void {
		if (entity.isCollected || entity.removed) {
			buff.remainingTicks = 1;
			return;
		}
		var ufoId = Std.int(entity.getNum("absorberUfoId", -1));
		var ufo:Null<Entity> = null;
		for (e in entity.level.entities) {
			if (!e.removed && !e.isDead && e.id == ufoId) {
				ufo = e;
				break;
			}
		}
		if (ufo == null || ufo.getNum("ufoState", 0) != UndeadFlyingObjectBehaviour.STATE_ACT) {
			buff.remainingTicks = 1;
			return;
		}
		var dx = ufo.position.x - entity.position.x;
		var dy = ufo.position.y - entity.position.y;
		var dz = ufo.position.z - entity.position.z;
		var dist = Math.sqrt(dx * dx + dy * dy + dz * dz);
		if (dist <= 24.0) {
			var list:Array<String> = ufo.getField("absorbedPickups");
			if (list == null) {
				list = [];
				ufo.setField("absorbedPickups", list);
			}
			list.push(entity.definition.id.full);
			entity.remove();
			buff.remainingTicks = 1;
		} else {
			var spd = 8.0;
			entity.position.x += (dx / dist) * spd;
			entity.position.y += (dy / dist) * spd;
			entity.position.z += (dz / dist) * spd;
			entity.velocity.set(0, 0, 0);
		}
	}
}

// =============================================================================
// SECTION 1: ALL 9 CHAPTER 5 CONTRAPTIONS + GUNPOWDER PICKUPS
// =============================================================================

/** 1. GunpowderBarrel (火药桶) — produces Gunpowder (+50) / FuriousGunpowder (+100); explodes on death! */
class GunpowderBarrelBehaviour extends EntityBehaviour {
	public static inline final PRODUCTION_TIME_START_MIN = 90;
	public static inline final PRODUCTION_TIME_START_MAX = 360;
	public static inline final PRODUCTION_TIME = 1080;

	public function new() {
		super(NamespaceID.parse(VanillaIDs.GUNPOWDER_BARREL));
	}

	override public function init(entity:Entity):Void {
		entity.setField("prodTimer", new FrameTimer(entity.rng.nextInt(PRODUCTION_TIME_START_MIN, PRODUCTION_TIME_START_MAX)));
		entity.setBool("furious", false);
	}

	override public function canEvoke(entity:Entity):Bool {
		return !entity.getBool("furious", false);
	}

	override public function onEvoke(entity:Entity):Void {
		entity.setBool("furious", true);
		entity.evoked = true;
		entity.glowAmount = 1.0;
		entity.level.playSound("fuse");
		entity.level.spawnEffect("evoke_ring", entity.position.x, entity.position.z, {color: 0xFF6622, radius: 42.0});
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead) return;
		var timer:FrameTimer = entity.getField("prodTimer");
		if (timer == null) return;
		timer.run(entity.getProduceSpeed());

		if (timer.frame < 30) {
			entity.glowAmount = 1.0 - (timer.frame / 30.0);
		} else {
			entity.glowAmount = Math.max(0.0, entity.glowAmount - (1.0 / 30.0));
		}

		if (timer.expired) {
			var isFurious = entity.getBool("furious", false);
			var pickupId = isFurious ? VanillaIDs.FURIOUS_GUNPOWDER : VanillaIDs.GUNPOWDER;
			if (entity.faction == 0) {
				var p = entity.level.spawn(pickupId, entity.position.add(new Vec3(0, 26, 0)), entity);
				if (p != null) {
					p.faction = entity.faction;
					p.velocity.set(entity.rng.nextRange(-2.2, 2.2), entity.rng.nextRange(5.8, 7.8), entity.rng.nextRange(-0.5, 0.5));
					p.properties.set("mvz2:damage", entity.getDamage());
					p.properties.set("mvz2:range", entity.getModFloat("mvz2:range", 120.0));
				}
				entity.level.playSound("throw");
			} else {
				entity.level.addEnergy(isFurious ? -100 : -50);
			}
			timer.resetTime(PRODUCTION_TIME);
		}
	}

	override public function postDeath(entity:Entity, info:DeathInfo):Void {
		var cfg = DifficultyRules.getConfig(entity.level.difficulty);
		var dmg = entity.getDamage() * cfg.gunpowderDmgMult;
		var range = entity.getModFloat("mvz2:range", 120.0);
		Ch5Ship.explodeArea(entity.level, entity, entity.position, range, entity.faction, dmg, DamageEffects.EXPLOSION | DamageEffects.MUTE, true);
		entity.level.playSound("explosion");
		entity.level.spawnEffect("cannon_blast", entity.position.x, entity.position.z, {radius: range});
	}
}

/** Gunpowder / FuriousGunpowder pickup twinkle & uncollected self-detonation (GunpowderTwinkle.cs). */
class GunpowderTwinkleBehaviour extends EntityBehaviour {
	public static inline final TWINKLE_TIMEOUT = 150;

	public function new(id:String) {
		super(NamespaceID.parse(id));
	}

	override public function update(pickup:Entity):Void {
		if (pickup.isCollected || pickup.removed) return;
		if (pickup.timeout > 0 && pickup.timeout <= TWINKLE_TIMEOUT) {
			var pct = 1.0 - (pickup.timeout / TWINKLE_TIMEOUT);
			var x = Math.pow(pct * 5.0, 3.0);
			pickup.glowAmount = (-Math.cos(x) + 1.0) * 0.5;
		}
		if (pickup.timeout == 1) {
			var cfg = DifficultyRules.getConfig(pickup.level.difficulty);
			var dmg = pickup.getModFloat("mvz2:damage", 150.0) * cfg.gunpowderDmgMult;
			var range = pickup.getModFloat("mvz2:range", 120.0);
			Ch5Ship.explodeArea(pickup.level, pickup, pickup.position, range, pickup.faction, dmg, DamageEffects.EXPLOSION | DamageEffects.MUTE, true);
			pickup.level.playSound("explosion");
			pickup.level.spawnEffect("cannon_blast", pickup.position.x, pickup.position.z, {radius: range});
			pickup.remove();
		}
	}
}

/** 2. Triplenser (三头发射器) — fires 3 lanes of arrows; Evoke launches 3-body orbiting Hell Planets! */
class TriplenserBehaviour extends EntityBehaviour {
	static inline final ATTACK_MIN = 40;
	static inline final ATTACK_MAX = 45;
	static inline final MAKE_UP_VEL_INC = 0.2;

	public function new() {
		super(NamespaceID.parse(VanillaIDs.TRIPLENSER));
	}

	override public function init(entity:Entity):Void {
		entity.setField("shootTimer", new FrameTimer(entity.rng.nextInt(ATTACK_MIN, ATTACK_MAX + 1)));
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead) return;
		var timer:FrameTimer = entity.getField("shootTimer");
		if (timer == null) return;
		if (timer.runToExpired(entity.getAttackSpeed())) {
			if (hasEnemyInThreeLanes(entity)) {
				fireTriple(entity);
			}
			timer.resetTime(entity.rng.nextInt(ATTACK_MIN, ATTACK_MAX + 1));
		}
	}

	function hasEnemyInThreeLanes(entity:Entity):Bool {
		var myLane = entity.getLane();
		var maxX = Ch5Ship.getRightBorderX(entity.level) + 20.0;
		for (e in entity.level.entities) {
			if (!e.canBeTargeted() || !EntityTypes.isEnemyType(e.type) || !entity.isHostile(e)) continue;
			var el = e.getLane();
			if (el >= myLane - 1 && el <= myLane + 1 && e.position.x >= entity.position.x - 10 && e.position.x <= maxX) {
				return true;
			}
		}
		return false;
	}

	function fireTriple(entity:Entity):Void {
		var myLane = entity.getLane();
		var maxLane = entity.level.maxLaneCount;
		var makeupCount = 0;
		var offset = entity.properties.getVec3("mvz2:shotOffset", new Vec3(25, 30, 0));
		var shotVel = entity.properties.getVec3("mvz2:shotVelocity", new Vec3(10, 0, 0));
		var pos = entity.position.add(offset);

		for (targetLane in (myLane - 1)...(myLane + 2)) {
			var arrow = entity.level.spawn(VanillaIDs.ARROW, pos, entity);
			if (arrow == null) continue;
			arrow.faction = entity.faction;
			arrow.faceLeft = entity.faceLeft;
			arrow.velocity = new Vec3(shotVel.x * entity.getFacingX(), shotVel.y, shotVel.z);
			arrow.properties.set("mvz2:damage", entity.getDamage());
			arrow.properties.set("mvz2:gravity", 0.0);
			arrow.properties.set("mvz2:friction", 0.0);

			if (targetLane < 0 || targetLane >= maxLane) {
				makeupCount++;
				arrow.velocity.x *= (1.0 + MAKE_UP_VEL_INC * makeupCount);
			} else if (targetLane != myLane) {
				arrow.setNum("targetLaneZ", entity.level.getEntityLaneZ(targetLane));
				arrow.addBuff(new Buff(Ch5Ship.LANE_CHANGE_BUFF, 20));
			}
		}
		entity.shootAnimTicks = 15;
		entity.level.playSound("bow");
	}

	override public function onEvoke(entity:Entity):Void {
		// Exact Triplenser.cs OnEvoke: 3-body Hell Planets (Otherworld -> Earth -> Moon)
		var pos = entity.position.add(new Vec3(25, 30, 0));
		var baseDmg = entity.getDamage();
		var dir = entity.getFacingX();

		var otherworld = entity.level.spawn(VanillaIDs.HELL_PLANET_OTHERWORLD, pos, entity);
		if (otherworld != null) {
			otherworld.faction = entity.faction;
			otherworld.velocity.set(dir * 1.5, 0, 0);
			otherworld.properties.set("mvz2:damage", baseDmg * 50.0);
			otherworld.setNum("orbitDistance", 0);
			otherworld.setNum("orbitSpeed", 0);
		}
		var earth = entity.level.spawn(VanillaIDs.HELL_PLANET_EARTH, pos, entity);
		if (earth != null) {
			earth.faction = entity.faction;
			earth.properties.set("mvz2:damage", baseDmg * 25.0);
			if (otherworld != null) earth.setNum("orbitParentId", otherworld.id);
			earth.setNum("orbitDistance", 72.0);
			earth.setNum("orbitSpeed", 3.0);
		}
		var moon = entity.level.spawn(VanillaIDs.HELL_PLANET_MOON, pos, entity);
		if (moon != null) {
			moon.faction = entity.faction;
			moon.properties.set("mvz2:damage", baseDmg * 12.5);
			if (earth != null) moon.setNum("orbitParentId", earth.id);
			moon.setNum("orbitDistance", 36.0);
			moon.setNum("orbitSpeed", 9.0);
		}
		entity.level.playSound("odd");
		entity.level.playSound("boon");
		entity.level.spawnEffect("evoke_ring", pos.x, pos.z, {color: 0xFF4444, radius: 56.0});
	}
}

/** 3. FireworkDispenser (烟花发射器) — anti-air AoE fireworks every 3s; Evoke permanently upgrades to Big Firework! */
class FireworkDispenserBehaviour extends EntityBehaviour {
	public static inline final TIMER_TICKS = 90; // 3 seconds

	public function new() {
		super(NamespaceID.parse(VanillaIDs.FIREWORK_DISPENSER));
	}

	override public function init(entity:Entity):Void {
		entity.setField("shootTimer", new FrameTimer(TIMER_TICKS));
		entity.setBool("evokedPerm", false);
	}

	override public function canEvoke(entity:Entity):Bool {
		return !entity.getBool("evokedPerm", false);
	}

	override public function onEvoke(entity:Entity):Void {
		entity.setBool("evokedPerm", true);
		entity.evoked = true;
		var curRange = entity.getModFloat("mvz2:range", 120.0);
		entity.properties.set("mvz2:range", curRange + 80.0);
		entity.properties.set("mvz2:projectileId", NamespaceID.parse(VanillaIDs.FIREWORK_BIG));
		entity.level.playSound("firework_large_blast");
		entity.level.playSound("firework_twinkle");
		entity.level.playSound("firework_launch");
		entity.level.spawnEffect("starshard_burst", entity.position.x, entity.position.z, {radius: curRange + 80.0});
		// Immediate celebratory anti-air burst
		launchFirework(entity);
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead) return;
		var timer:FrameTimer = entity.getField("shootTimer");
		if (timer == null) return;
		if (timer.runToExpired(entity.getAttackSpeed())) {
			if (hasFlyingEnemyInRange(entity)) {
				launchFirework(entity);
			}
			timer.resetTime(TIMER_TICKS);
		}
	}

	function hasFlyingEnemyInRange(entity:Entity):Bool {
		var range = entity.getModFloat("mvz2:range", 120.0) + (entity.getBool("evokedPerm", false) ? 80.0 : 0.0);
		for (e in entity.level.entities) {
			if (!e.canBeTargeted() || !EntityTypes.isEnemyType(e.type) || !entity.isHostile(e)) continue;
			if (!Ch5Ship.isAirborneOrFlying(e)) continue;
			if (entity.position.distXZ(e.position) <= range + 40.0) return true;
		}
		return false;
	}

	function launchFirework(entity:Entity):Null<Entity> {
		var isBig = entity.getBool("evokedPerm", false);
		var projId = isBig ? VanillaIDs.FIREWORK_BIG : VanillaIDs.FIREWORK;
		var pos = entity.position.add(new Vec3(0, 48, 0));
		var fw = entity.level.spawn(projId, pos, entity);
		if (fw != null) {
			fw.faction = entity.faction;
			fw.isFlying = true;
			fw.velocity.set(0, 5.0, 0);
			fw.properties.set("mvz2:damage", entity.getDamage());
			fw.properties.set("mvz2:range", isBig ? 280.0 : entity.getModFloat("mvz2:range", 120.0));
			fw.timeout = 10;
		}
		entity.shootAnimTicks = 12;
		entity.level.playSound("firework_launch");
		return fw;
	}
}

/** 4. Repeatenser (连射发射器) — fires 2 arrows per volley; Evoke rapid stream + piercing LargeArrow! */
class RepeatenserBehaviour extends EntityBehaviour {
	static inline final ATTACK_MIN = 40;
	static inline final ATTACK_MAX = 45;
	public static inline final REPEAT_COUNT = 2;

	public function new() {
		super(NamespaceID.parse(VanillaIDs.REPEATENSER));
	}

	override public function init(entity:Entity):Void {
		entity.setField("shootTimer", new FrameTimer(entity.rng.nextInt(ATTACK_MIN, ATTACK_MAX + 1)));
		entity.setField("repeatTimer", new FrameTimer(7));
		entity.setField("evokeTimer", new FrameTimer(120));
		entity.setNum("repeatCount", 0);
	}

	override public function onEvoke(entity:Entity):Void {
		var et:FrameTimer = entity.getField("evokeTimer");
		if (et != null) et.resetTime(120);
		entity.evoked = true;
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead) return;
		if (entity.evoked) {
			var et:FrameTimer = entity.getField("evokeTimer");
			if (et != null) {
				et.run();
				if (et.passedInterval(2)) {
					var a = shootArrow(entity);
					if (a != null) a.velocity.x *= 2.0;
				}
				if (et.expired) {
					shootLargeArrow(entity);
					entity.evoked = false;
					var st:FrameTimer = entity.getField("shootTimer");
					if (st != null) st.reset();
				}
			}
			return;
		}

		var st:FrameTimer = entity.getField("shootTimer");
		if (st != null && st.runToExpired(entity.getAttackSpeed())) {
			if (hasEnemyInLane(entity)) {
				entity.setNum("repeatCount", REPEAT_COUNT);
				var rt:FrameTimer = entity.getField("repeatTimer");
				if (rt != null) {
					rt.resetTime(7);
					rt.frame = 0;
				}
			}
			st.resetTime(entity.rng.nextInt(ATTACK_MIN, ATTACK_MAX + 1));
		}

		var rem = Std.int(entity.getNum("repeatCount", 0));
		if (rem > 0) {
			var rt:FrameTimer = entity.getField("repeatTimer");
			if (rt != null && rt.runToExpired(entity.getAttackSpeed())) {
				shootArrow(entity);
				entity.setNum("repeatCount", rem - 1);
				rt.resetTime(7);
			}
		}
	}

	function hasEnemyInLane(entity:Entity):Bool {
		var lane = entity.getLane();
		var maxX = Ch5Ship.getRightBorderX(entity.level) + 20.0;
		for (e in entity.level.entities) {
			if (!e.canBeTargeted() || !EntityTypes.isEnemyType(e.type) || !entity.isHostile(e)) continue;
			if (e.getLane() == lane && e.position.x >= entity.position.x - 10 && e.position.x <= maxX) return true;
		}
		return false;
	}

	function shootArrow(entity:Entity):Null<Entity> {
		var pos = entity.position.add(new Vec3(25, 30, 0));
		var a = entity.level.spawn(VanillaIDs.ARROW, pos, entity);
		if (a != null) {
			a.faction = entity.faction;
			a.faceLeft = entity.faceLeft;
			a.velocity.set(10.0 * entity.getFacingX(), 0, 0);
			a.properties.set("mvz2:damage", entity.getDamage());
			a.properties.set("mvz2:gravity", 0.0);
			a.properties.set("mvz2:friction", 0.0);
		}
		entity.shootAnimTicks = 10;
		entity.level.playSound("bow");
		return a;
	}

	function shootLargeArrow(entity:Entity):Null<Entity> {
		var pos = entity.position.add(new Vec3(25, 30, 0));
		var la = entity.level.spawn(VanillaIDs.LARGE_ARROW, pos, entity);
		if (la != null) {
			la.faction = entity.faction;
			la.faceLeft = entity.faceLeft;
			la.velocity.set(16.0 * entity.getFacingX(), 0, 0);
			la.properties.set("mvz2:damage", entity.getDamage() * 30.0);
			la.properties.set("mvz2:gravity", 0.0);
		}
		entity.shootAnimTicks = 15;
		entity.level.playSound("spell_card");
		return la;
	}
}

/** 5. HighFrequencyPulseDispenser (高频脉冲发射器 — ship_5 upgrade of Repeatenser): 4-burst -> Evoke permanent 6-burst! */
private class ShipHFPDDispenserBehaviour extends EntityBehaviour {
	static inline final ATTACK_MIN = 40;
	static inline final ATTACK_MAX = 45;
	public static inline final REPEAT_COUNT = 4;
	public static inline final REPEAT_COUNT_UPGRADED = 6;

	public function new() {
		super(NamespaceID.parse(VanillaIDs.HIGH_FREQUENCY_PULSE_DISPENSER));
	}

	override public function init(entity:Entity):Void {
		entity.isUpgrade = true;
		entity.upgradeBaseId = VanillaIDs.REPEATENSER;
		entity.setField("shootTimer", new FrameTimer(entity.rng.nextInt(ATTACK_MIN, ATTACK_MAX + 1)));
		entity.setField("repeatTimer", new FrameTimer(3));
		entity.setNum("repeatCount", 0);
		entity.setBool("upgraded", false);
		entity.setBool("gatlinAlt", false);
	}

	override public function canEvoke(entity:Entity):Bool {
		return !entity.getBool("upgraded", false);
	}

	override public function onEvoke(entity:Entity):Void {
		entity.setBool("upgraded", true);
		entity.evoked = true;
		entity.level.playSound("gun_reload");
		entity.level.playSound("power_up");
		entity.level.playSound("motor");
		entity.level.spawnEffect("evoke_ring", entity.position.x, entity.position.z, {color: 0xFFAA00, radius: 48.0});
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead) return;
		var upgraded = entity.getBool("upgraded", false);
		var burst = upgraded ? REPEAT_COUNT_UPGRADED : REPEAT_COUNT;
		var interval = Std.int(Math.max(2, Math.floor(15.0 / burst)));

		var st:FrameTimer = entity.getField("shootTimer");
		if (st != null && st.runToExpired(entity.getAttackSpeed())) {
			if (hasEnemyInLane(entity)) {
				entity.setNum("repeatCount", burst);
				var rt:FrameTimer = entity.getField("repeatTimer");
				if (rt != null) {
					rt.resetTime(interval);
					rt.frame = 0;
				}
			}
			st.resetTime(entity.rng.nextInt(ATTACK_MIN, ATTACK_MAX + 1));
		}

		var rem = Std.int(entity.getNum("repeatCount", 0));
		if (rem > 0) {
			var rt:FrameTimer = entity.getField("repeatTimer");
			if (rt != null && rt.runToExpired(entity.getAttackSpeed())) {
				entity.setBool("gatlinAlt", !entity.getBool("gatlinAlt", false));
				var pos = entity.position.add(new Vec3(25, 30, 0));
				var a = entity.level.spawn(VanillaIDs.ARROW, pos, entity);
				if (a != null) {
					a.faction = entity.faction;
					a.faceLeft = entity.faceLeft;
					a.velocity.set(12.0 * entity.getFacingX(), 0, 0);
					a.properties.set("mvz2:damage", entity.getDamage());
					a.properties.set("mvz2:gravity", 0.0);
					a.properties.set("mvz2:friction", 0.0);
				}
				entity.shootAnimTicks = 8;
				entity.level.playSound("bow");
				entity.setNum("repeatCount", rem - 1);
				rt.resetTime(interval);
			}
		}
	}

	function hasEnemyInLane(entity:Entity):Bool {
		var lane = entity.getLane();
		var maxX = Ch5Ship.getRightBorderX(entity.level) + 20.0;
		for (e in entity.level.entities) {
			if (!e.canBeTargeted() || !EntityTypes.isEnemyType(e.type) || !entity.isHostile(e)) continue;
			if (e.getLane() == lane && e.position.x >= entity.position.x - 10 && e.position.x <= maxX) return true;
		}
		return false;
	}
}

/** 6. Beacon (信标) — 5-direction shuriken shooter; Evoke converts hostile meteor showers & calls 10 Meteors! */
class BeaconBehaviour extends EntityBehaviour {
	static inline final ATTACK_MIN = 40;
	static inline final ATTACK_MAX = 45;
	public static inline final EVOCATION_DAMAGE_MULT = 45.0;
	public static inline final EVOCATION_METEOR_COUNT = 10;

	static final SHOOT_DIRS:Array<{x:Float, z:Float}> = [
		{x: -1.0, z: 0.0},
		{x: 0.0, z: 1.0},
		{x: 0.0, z: -1.0},
		{x: 0.866025, z: 0.5},
		{x: 0.866025, z: -0.5}
	];

	public function new() {
		super(NamespaceID.parse(VanillaIDs.BEACON));
	}

	override public function init(entity:Entity):Void {
		entity.properties.set("mvz2:isLightSource", true);
		entity.setField("shootTimer", new FrameTimer(entity.rng.nextInt(ATTACK_MIN, ATTACK_MAX + 1)));
		entity.setField("evokeTimer", new FrameTimer(60));
	}

	override public function onEvoke(entity:Entity):Void {
		entity.evoked = true;
		var et:FrameTimer = entity.getField("evokeTimer");
		if (et != null) et.resetTime(60);

		// Convert any hostile active meteor showers to friendly!
		var dmg = entity.getDamage() * EVOCATION_DAMAGE_MULT;
		for (e in entity.level.entities) {
			if (!e.removed && e.definition.id.full == Ch5Ship.EFFECT_METEOR_SHOWER && entity.isHostile(e)) {
				e.faction = entity.faction;
				e.setNum("damage", dmg);
				e.setNum("variant", 0);
			}
		}
		// Spawn 10-meteor friendly shower!
		Ch5Ship.spawnMeteorShower(entity.level, entity.faction, dmg, EVOCATION_METEOR_COUNT, 0, entity);
		entity.level.playSound("tractor_beam");
		entity.level.spawnEffect("evoke_ring", entity.position.x, entity.position.z, {color: 0x66EEFF, radius: 64.0});
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead) return;
		if (entity.evoked) {
			var et:FrameTimer = entity.getField("evokeTimer");
			if (et != null && et.runToExpired()) {
				entity.evoked = false;
			}
			return;
		}
		var st:FrameTimer = entity.getField("shootTimer");
		if (st != null && st.runToExpired(entity.getAttackSpeed())) {
			if (hasHostileEnemyOnLawn(entity)) {
				shootFiveWay(entity);
			}
			st.resetTime(entity.rng.nextInt(ATTACK_MIN, ATTACK_MAX + 1));
		}
	}

	function hasHostileEnemyOnLawn(entity:Entity):Bool {
		for (e in entity.level.entities) {
			if (e.canBeTargeted() && EntityTypes.isEnemyType(e.type) && entity.isHostile(e)) return true;
		}
		return false;
	}

	function shootFiveWay(entity:Entity):Void {
		var pos = entity.position.add(new Vec3(0, 30, 0));
		var facing = entity.getFacingX();
		for (d in SHOOT_DIRS) {
			var sh = entity.level.spawn(VanillaIDs.SHURIKEN, pos, entity);
			if (sh != null) {
				sh.faction = entity.faction;
				sh.velocity.set(d.x * facing * 10.0, 0, d.z * 10.0);
				sh.properties.set("mvz2:damage", entity.getDamage());
				sh.properties.set("mvz2:gravity", 0.0);
			}
		}
		entity.shootAnimTicks = 10;
		entity.level.playSound("throw");
	}
}

/** 7. WoodenFan (木风扇) — Triggerable lane blower (3s); Evoke blows ALL lanes! Clears flying mobs/fire/stains & reflects LargeFireball/Tornado! */
class WoodenFanBehaviour extends EntityBehaviour {
	public static inline final STATE_IDLE = 0;
	public static inline final STATE_READY = 1;
	public static inline final STATE_BLOW = 2;
	public static inline final READY_TICKS = 10;
	public static inline final BLOW_TICKS = 90;
	public static inline final BLOW_AWAY_SPEED = 40.0;
	public static inline final KNOCKBACK_SPEED = 3.0;

	public function new() {
		super(NamespaceID.parse(VanillaIDs.WOODEN_FAN));
	}

	override public function init(entity:Entity):Void {
		entity.triggerReady = true;
		entity.setNum("fanState", STATE_IDLE);
		entity.setField("stateTimer", new FrameTimer(READY_TICKS));
	}

	public static function triggerFan(entity:Entity):Bool {
		if (entity == null || entity.removed || entity.isDead) return false;
		var st = Std.int(entity.getNum("fanState", STATE_IDLE));
		if (st != STATE_IDLE) return false;
		launch(entity);
		return true;
	}

	public static function launch(entity:Entity):Void {
		entity.setNum("fanState", STATE_READY);
		entity.triggerReady = false;
		var t:FrameTimer = entity.getField("stateTimer");
		if (t == null) {
			t = new FrameTimer(READY_TICKS);
			entity.setField("stateTimer", t);
		} else {
			t.resetTime(READY_TICKS);
		}
	}

	override public function onEvoke(entity:Entity):Void {
		entity.evoked = true;
		launch(entity);
		entity.level.spawnEffect("evoke_ring", entity.position.x, entity.position.z, {color: 0xAAFFEE, radius: 70.0});
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead) return;
		var st = Std.int(entity.getNum("fanState", STATE_IDLE));
		if (st == STATE_IDLE) {
			if (entity.getBool("triggerRequested", false)) {
				entity.setBool("triggerRequested", false);
				launch(entity);
			}
			return;
		}

		var timer:FrameTimer = entity.getField("stateTimer");
		if (timer == null) return;

		if (st == STATE_READY) {
			if (timer.runToExpired()) {
				entity.setNum("fanState", STATE_BLOW);
				entity.isInvincible = true;
				timer.resetTime(BLOW_TICKS);
				entity.level.playSound("blow");
				entity.level.spawnEffect("water_splash", entity.position.x + 80, entity.position.z, {color: 0xCCFFFF, radius: entity.evoked ? 180.0 : 60.0});
			}
		} else if (st == STATE_BLOW) {
			applyWindBlow(entity);
			if (timer.runToExpired()) {
				entity.remove();
			}
		}
	}

	function applyWindBlow(fan:Entity):Void {
		var fullLawn = fan.evoked;
		var fanLane = fan.getLane();
		var dir = fan.getFacingX();
		var rightBorder = Ch5Ship.getRightBorderX(fan.level) + 60.0;
		var snap = fan.level.entities.copy();

		for (other in snap) {
			if (other == fan || other.removed || other.isDead) continue;
			if (!fullLawn && other.getLane() != fanLane) continue;
			var oid = other.definition.id.full;

			// 1. Blow/reverse RedDragon's Giant Explosive Fireball!
			if (oid == VanillaIDs.EXPLOSIVE_LARGE_FIREBALL) {
				other.faction = fan.faction;
				other.faceLeft = fan.faceLeft;
				other.velocity.x = dir * 10.0;
				continue;
			}
			// 2. Blow/reverse Tornado!
			if (oid == VanillaIDs.TORNADO) {
				var spd = Math.max(4.0, Math.abs(other.velocity.x));
				other.faction = fan.faction;
				other.velocity.x = dir * spd;
				continue;
			}
			// 3. Extinguish GridFire, DragonFireBreath, WaterStain, MummyGas!
			if (oid == VanillaIDs.GRID_FIRE || oid == VanillaIDs.DRAGON_FIRE_BREATH || oid == Ch5Ship.EFFECT_WATER_STAIN || oid == VanillaIDs.MUMMY_GAS) {
				if (other.timeout < 0 || other.timeout > 15) other.timeout = 15;
				other.velocity.x += dir * 6.0;
				continue;
			}
			// 4. Blow hostile enemies based on mass & airborne state (BlownByWoodenFanBuff.cs)!
			if (other.type == EntityTypes.ENEMY && fan.isHostile(other)) {
				var baseMass = other.properties.getFloat("mvz2:mass", 0.0);
				var airborne = other.isFlying || (other.position.y - other.groundY) > 3.0;
				var effMass = baseMass - (airborne ? 2.0 : 0.0);
				if (effMass <= -1.0) {
					other.setNum("blownTicks", 3);
					other.velocity.x = dir > 0 ? Math.max(other.velocity.x, BLOW_AWAY_SPEED) : Math.min(other.velocity.x, -BLOW_AWAY_SPEED);
					other.position.x += dir * 18.0;
					if (effMass <= -2.0 && ((dir > 0 && other.position.x > rightBorder) || (dir < 0 && other.position.x < 120.0))) {
						other.die(new DeathInfo(fan, DamageEffects.IGNORE_ARMOR | DamageEffects.MUTE));
						other.remove();
					}
				} else if (effMass <= 0.0) {
					other.setNum("blownTicks", 2);
					other.velocity.x = dir > 0 ? Math.max(other.velocity.x, KNOCKBACK_SPEED) : Math.min(other.velocity.x, -KNOCKBACK_SPEED);
					other.position.x += dir * KNOCKBACK_SPEED;
				}
			}
		}
	}
}

/** 8. ElasticCloud (弹性云) — suspension air/deck wall (3000 HP), bounces enemies & reflects projectiles; Evoke slam shockwave! */
class ElasticCloudBehaviour extends EntityBehaviour {
	public static inline final KNOCKBACK_SPEED = 20.0;
	public static inline final BOUNCE_SELF_DAMAGE = 300.0;
	public static inline final PROJ_REFLECT_DAMAGE = 20.0;
	public static inline final COOLDOWN_TICKS = 30;
	public static inline final EVOKE_RADIUS = 200.0;

	public function new() {
		super(NamespaceID.parse(VanillaIDs.ELASTIC_CLOUD));
	}

	override public function init(entity:Entity):Void {
		entity.setField("bounceCds", new Map<Int, Int>());
		entity.setBool("evokeJumping", false);
		entity.properties.set("mvz2:gravity", 1.0);
	}

	override public function canEvoke(entity:Entity):Bool {
		return !entity.getBool("evokeJumping", false);
	}

	override public function onEvoke(entity:Entity):Void {
		entity.setBool("evokeJumping", true);
		entity.evoked = true;
		entity.isInvincible = true;
		entity.properties.set("mvz2:gravity", 3.0);
		entity.velocity.y = 30.0;
		entity.position.y = Math.max(entity.position.y, entity.groundY + 1.0);
		entity.level.playSound("boing");
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead) return;

		// Tick bounce cooldown map
		var cds:Map<Int, Int> = entity.getField("bounceCds");
		if (cds != null) {
			var toDel:Array<Int> = [];
			for (k => v in cds) {
				if (v <= 1) toDel.push(k);
				else cds.set(k, v - 1);
			}
			for (k in toDel) cds.remove(k);
		}

		// Evoke airborne slam landing check
		if (entity.getBool("evokeJumping", false)) {
			if (entity.velocity.y <= 0 && entity.position.y <= entity.groundY + 0.5) {
				entity.position.y = entity.groundY;
				entity.velocity.y = 0;
				entity.setBool("evokeJumping", false);
				entity.evoked = false;
				entity.isInvincible = false;
				entity.properties.set("mvz2:gravity", 1.0);
				doEvokeSlam(entity);
			}
			return;
		}

		// Intercept & bounce hostile projectiles BEFORE runCollisions removes them!
		var facing = entity.getFacingX();
		for (proj in entity.level.entities) {
			if (proj.removed || proj.isDead || proj.type != EntityTypes.PROJECTILE) continue;
			if (!entity.isHostile(proj)) continue;
			if (Math.abs(proj.position.z - entity.position.z) > 42.0) continue;
			var reach = (entity.size.x + proj.size.x) * 0.5 + Math.abs(proj.velocity.x) + 4.0;
			if (Math.abs(proj.position.x - entity.position.x) <= reach) {
				var spd = Math.sqrt(proj.velocity.x * proj.velocity.x + proj.velocity.z * proj.velocity.z);
				if (spd < 6.0) spd = 10.0;
				proj.faction = entity.faction;
				proj.faceLeft = entity.faceLeft;
				proj.velocity.x = facing * spd;
				entity.takeDamage(new DamageInput(PROJ_REFLECT_DAMAGE, DamageEffects.MUTE, entity));
				entity.level.playSound("boing");
				entity.level.spawnEffect("evoke_ring", entity.position.x, entity.position.z, {color: 0xFFFFFF, radius: 32.0});
			}
		}
	}

	override public function postCollision(entity:Entity, other:Entity):Void {
		if (entity.isDead || entity.removed || entity.getBool("evokeJumping", false)) return;
		if (other.type == EntityTypes.ENEMY && entity.isHostile(other) && !other.isDead) {
			tryBounceEnemy(entity, other, false);
		}
	}

	override public function postTakeDamage(entity:Entity, input:DamageInput, output:DamageOutput):Void {
		if (entity.isDead || entity.removed) return;
		if (input.hasEffect(DamageEffects.ENEMY_MELEE) && input.source != null && input.source.type == EntityTypes.ENEMY) {
			// Negate normal bite tick & perform bounce knockback instead
			entity.health = Math.min(entity.maxHealth, entity.health + output.bodyDamage);
			tryBounceEnemy(entity, input.source, false);
		}
	}

	function tryBounceEnemy(cloud:Entity, enemy:Entity, ignoreCd:Bool):Bool {
		if (enemy == null || enemy.removed || enemy.isDead) return false;
		var cds:Map<Int, Int> = cloud.getField("bounceCds");
		if (cds == null) {
			cds = new Map();
			cloud.setField("bounceCds", cds);
		}
		if (!ignoreCd && cds.exists(enemy.id)) return false;

		var dir = cloud.getFacingX();
		enemy.meleeTarget = null;
		enemy.velocity.x += dir * KNOCKBACK_SPEED;
		enemy.position.x += dir * 28.0;
		cds.set(enemy.id, COOLDOWN_TICKS);

		var cfg = DifficultyRules.getConfig(cloud.level.difficulty);
		var selfDmg = BOUNCE_SELF_DAMAGE * cfg.elasticCloudBounceMult;
		cloud.takeDamage(new DamageInput(selfDmg, DamageEffects.MUTE, cloud));
		cloud.level.playSound("boing");
		cloud.level.spawnEffect("evoke_ring", cloud.position.x, cloud.position.z, {color: 0xDDEEFF, radius: 40.0});
		return true;
	}

	function doEvokeSlam(cloud:Entity):Void {
		var dir = cloud.getFacingX();
		for (other in cloud.level.entities) {
			if (other.removed || other.isDead || !cloud.isHostile(other)) continue;
			if (cloud.position.distXZ(other.position) > EVOKE_RADIUS) continue;
			if (other.type == EntityTypes.ENEMY) {
				other.velocity.x += dir * 10.0;
				other.velocity.y += 20.0;
				other.position.x += dir * 24.0;
				other.meleeTarget = null;
			} else if (other.type == EntityTypes.PROJECTILE) {
				var spd = Math.max(10.0, Math.abs(other.velocity.x));
				other.faction = cloud.faction;
				other.faceLeft = cloud.faceLeft;
				other.velocity.x = dir * spd;
			}
		}
		cloud.level.playSound("explosion");
		cloud.level.screenShake(8, 12);
		cloud.level.spawnEffect("cannon_blast", cloud.position.x, cloud.position.z, {radius: EVOKE_RADIUS, color: 0xCCEEFF});
	}
}

/** 9. JeweledPagoda (珠光宝塔) — ascends, sweeps golden laser gilding empty grids in lane -> drops floor(count/3) Starshards! */
class JeweledPagodaBehaviour extends EntityBehaviour {
	public static inline final STATE_ASCENT = 0;
	public static inline final STATE_LASER = 1;
	public static inline final STATE_DISAPPEAR = 2;
	public static inline final TARGET_Y = 64.0;
	public static inline final GRIDS_PER_STARSHARD = 3;

	public function new() {
		super(NamespaceID.parse(VanillaIDs.JEWELED_PAGODA));
	}

	override public function init(entity:Entity):Void {
		entity.isInvincible = true;
		entity.isFlying = true;
		entity.layer = LawnGrid.LAYER_TOOL;
		entity.setNum("pagodaState", STATE_ASCENT);
		entity.setNum("disabledCount", 0);
		entity.setNum("laserCol", 0);
		entity.setField("stateTimer", new FrameTimer(15));
	}

	override public function canEvoke(entity:Entity):Bool {
		return false;
	}

	override public function update(entity:Entity):Void {
		if (entity.removed) return;
		// Free main grid slot if placeContraptionFromSeed happened to occupy it
		if (entity.occupiedGrid != null && entity.occupiedGrid.getMainEntity() == entity) {
			entity.occupiedGrid.clearEntity(entity);
			entity.occupiedGrid = null;
		}

		var st = Std.int(entity.getNum("pagodaState", STATE_ASCENT));
		var timer:FrameTimer = entity.getField("stateTimer");
		if (timer == null) return;

		switch (st) {
			case STATE_ASCENT:
				var targetY = entity.groundY + TARGET_Y;
				entity.position.y = entity.position.y * 0.5 + targetY * 0.5;
				if (timer.runToExpired()) {
					entity.setNum("pagodaState", STATE_LASER);
					entity.setNum("laserCol", 0);
					timer.resetTime(2);
					entity.level.playSound("sweeping_beam");
				}

			case STATE_LASER:
				if (timer.runToExpired()) {
					var col = Std.int(entity.getNum("laserCol", 0));
					var lane = entity.getLane();
					if (col < entity.level.maxColumnCount) {
						var grid = entity.level.getGrid(col, lane);
						if (grid != null && Ch5Ship.disableGridGolden(grid, entity)) {
							entity.setNum("disabledCount", entity.getNum("disabledCount", 0) + 1);
							entity.level.playSound("gold");
						}
						entity.setNum("laserCol", col + 1);
						timer.resetTime(2);
					} else {
						var disabled = Std.int(entity.getNum("disabledCount", 0));
						var shards = Std.int(Math.floor(disabled / GRIDS_PER_STARSHARD));
						for (_ in 0...shards) {
							var sp = entity.level.spawn(VanillaIDs.STARSHARD, entity.position.clone(), entity);
							if (sp != null) {
								sp.velocity.set(entity.rng.nextRange(-2.0, 2.0), 5.0, 0);
							}
						}
						if (shards > 0) {
							entity.level.spawnEffect("starshard_burst", entity.position.x, entity.position.z, {radius: 64.0});
						}
						entity.setNum("pagodaState", STATE_DISAPPEAR);
						timer.resetTime(30);
					}
				}

			case STATE_DISAPPEAR:
				entity.velocity.y += 0.5;
				if (timer.runToExpired()) {
					entity.remove();
				}
		}
	}
}

// =============================================================================
// SECTION 2: CHAPTER 5 PROJECTILES & INTERACTIVE EFFECTS
// =============================================================================

/** 3-body orbiting Hell Planets from Triplenser Evoke (HellPlanet.cs). */
private class ShipHellPlanetBehaviour extends EntityBehaviour {
	public function new(id:String) {
		super(NamespaceID.parse(id));
	}

	override public function init(entity:Entity):Void {
		entity.isFlying = true;
		entity.setNum("orbitAngle", 0);
		entity.setField("hitCd", new Map<Int, Int>());
	}

	override public function update(entity:Entity):Void {
		var cds:Map<Int, Int> = entity.getField("hitCd");
		if (cds != null) {
			var expired:Array<Int> = [];
			for (k => v in cds) {
				if (v <= 1) expired.push(k);
				else cds.set(k, v - 1);
			}
			for (k in expired) cds.remove(k);
		}

		var angle = entity.getNum("orbitAngle", 0) + entity.getNum("orbitSpeed", 0);
		entity.setNum("orbitAngle", angle);

		var parentId = Std.int(entity.getNum("orbitParentId", -1));
		if (parentId > 0) {
			var parent:Null<Entity> = null;
			for (e in entity.level.entities) {
				if (!e.removed && !e.isDead && e.id == parentId) {
					parent = e;
					break;
				}
			}
			if (parent != null) {
				var dist = entity.getNum("orbitDistance", 48.0);
				var rad = angle * Math.PI / 180.0;
				var tx = parent.position.x + Math.cos(rad) * dist;
				var tz = parent.position.z + Math.sin(rad) * dist;
				entity.velocity.set(tx - entity.position.x, parent.position.y - entity.position.y, tz - entity.position.z);
			} else {
				entity.remove();
				return;
			}
		} else if (entity.position.x > Ch5Ship.getRightBorderX(entity.level) + 200 || entity.position.x < -100) {
			entity.remove();
		}
	}

	override public function postCollision(entity:Entity, other:Entity):Void {
		if (entity.removed || other.removed || other.isDead || !entity.isHostile(other)) return;
		if (entity.faction == 0 && !EntityTypes.isEnemyType(other.type)) return;
		if (entity.faction == 1 && other.type != EntityTypes.PLANT && other.type != EntityTypes.OBSTACLE) return;

		var cds:Map<Int, Int> = entity.getField("hitCd");
		if (cds == null) {
			cds = new Map();
			entity.setField("hitCd", cds);
		}
		if (cds.exists(other.id)) return;
		cds.set(other.id, 12);
		entity.level.damageEntity(other, entity.getDamage(), DamageEffects.NONE, entity);
	}
}

/** Anti-air Firework / Big Firework projectile (ProjectileExplodeBehaviour_Firework.cs). */
private class ShipFireworkProjectileBehaviour extends EntityBehaviour {
	final defaultRange:Float;
	final blastSound:String;

	public function new(id:String, defaultRange:Float, blastSound:String) {
		super(NamespaceID.parse(id));
		this.defaultRange = defaultRange;
		this.blastSound = blastSound;
	}

	override public function init(entity:Entity):Void {
		entity.isFlying = true;
		if (entity.timeout <= 0) entity.timeout = 10;
	}

	override public function update(entity:Entity):Void {
		if (entity.timeout == 1) {
			explodeFirework(entity);
		}
	}

	function explodeFirework(entity:Entity):Void {
		var range = entity.getModFloat("mvz2:range", defaultRange);
		var dmg = entity.getDamage();
		Ch5Ship.explodeArea(entity.level, entity, entity.position, range, entity.faction, dmg, DamageEffects.EXPLOSION | DamageEffects.MUTE, false, Ch5Ship.isAirborneOrFlying);
		entity.level.playSound(blastSound);
		entity.level.playSound("firework_twinkle");
		entity.level.spawnEffect("starshard_burst", entity.position.x, entity.position.z, {radius: range});
		entity.remove();
	}
}

/** Beacon / RedDragon falling Meteor projectile (ProjectileExplodeBehaviour_Meteor.cs). */
private class ShipBeaconMeteorProjectileBehaviour extends EntityBehaviour {
	public function new() {
		super(NamespaceID.parse(VanillaIDs.BEACON_METEOR));
	}

	override public function init(entity:Entity):Void {
		entity.isFlying = true;
	}

	override public function update(entity:Entity):Void {
		if (entity.position.y <= entity.groundY + 6.0) {
			var range = entity.getModFloat("mvz2:range", 120.0);
			var dmg = entity.getDamage();
			Ch5Ship.explodeArea(entity.level, entity, entity.position, range, entity.faction, dmg, DamageEffects.EXPLOSION | DamageEffects.FIRE, false);
			entity.level.playSound("meteor_land");
			entity.level.screenShake(10, 15);
			entity.level.spawnEffect("dragon_fireball", entity.position.x, entity.position.z, {radius: range});
			entity.remove();
		}
	}
}

/** Invisible entity driving Beacon & RedDragon meteor showers independently of stage runners. */
class BeaconMeteorShowerBehaviour extends EntityBehaviour {
	public function new() {
		super(NamespaceID.parse(Ch5Ship.EFFECT_METEOR_SHOWER));
	}

	override public function init(entity:Entity):Void {
		entity.isInvisible = true;
		entity.isInvincible = true;
		entity.isFlying = true;
		if (entity.getField("timer") == null) entity.setField("timer", new FrameTimer(90));
	}

	override public function update(entity:Entity):Void {
		var timer:FrameTimer = entity.getField("timer");
		if (timer == null) {
			entity.remove();
			return;
		}
		var state = Std.int(entity.getNum("state", 0));
		if (state == 0) {
			if (timer.runToExpired()) {
				entity.setNum("state", 1);
				timer.resetTime(6);
			}
		} else {
			if (timer.runToExpired()) {
				var count = Std.int(entity.getNum("count", 0));
				if (count <= 0) {
					entity.remove();
					return;
				}
				spawnOneMeteor(entity);
				count--;
				entity.setNum("count", count);
				if (count <= 0) entity.remove();
				else timer.resetTime(6);
			}
		}
	}

	function spawnOneMeteor(shower:Entity):Void {
		var level = shower.level;
		var col = shower.rng.nextInt(0, level.maxColumnCount);
		var lane = shower.rng.nextInt(0, level.maxLaneCount);
		var landX = level.getEntityColumnX(col);
		var landZ = level.getEntityLaneZ(lane);
		var landY = level.getGroundY(landX, landZ);
		var vx = shower.rng.nextRange(-5.0, 5.0);
		var vz = shower.rng.nextRange(-5.0, 5.0);
		var vy = -25.0;
		var startPos = new Vec3(landX - vx * 24.0, landY - vy * 24.0, landZ - vz * 24.0);
		var m = level.spawn(VanillaIDs.BEACON_METEOR, startPos, shower);
		if (m != null) {
			m.faction = shower.faction;
			m.velocity.set(vx, vy, vz);
			m.properties.set("mvz2:damage", shower.getNum("damage", 300.0));
			m.properties.set("mvz2:range", 120.0);
			m.setNum("variant", shower.getNum("variant", 0));
			level.playSound("bomb_falling");
		}
	}
}

/** Piercing Falling Star projectile (FallingStar.cs). */
private class ShipFallingStarProjectileBehaviour extends EntityBehaviour {
	public function new() {
		super(NamespaceID.parse(VanillaIDs.FALLING_STAR));
	}

	override public function init(entity:Entity):Void {
		entity.isFlying = true;
		entity.setField("hitIds", []);
	}

	override public function update(entity:Entity):Void {
		if (entity.position.y <= entity.groundY + 2.0) {
			entity.level.spawnEffect("starshard_burst", entity.position.x, entity.position.z, {radius: 36.0});
			entity.remove();
		}
	}

	override public function postCollision(entity:Entity, other:Entity):Void {
		if (entity.removed || other.removed || other.isDead || !entity.isHostile(other)) return;
		var hits:Array<Int> = entity.getField("hitIds");
		if (hits == null) {
			hits = [];
			entity.setField("hitIds", hits);
		}
		if (hits.indexOf(other.id) >= 0) return;
		hits.push(other.id);
		entity.level.damageEntity(other, entity.getDamage(), DamageEffects.NONE, entity);
	}
}

/** RedDragon Giant Explosive Fireball (ExplosiveLargeFireball.cs) — blown back by WoodenFan to stun RedDragon 5s! */
private class ShipExplosiveLargeFireballBehaviour extends EntityBehaviour {
	public static inline final TRIGGER_TICKS = 300; // 10s base divided by speed
	public static inline final EXPLODE_TICKS = 30;  // 1s arming fuse

	public function new() {
		super(NamespaceID.parse(VanillaIDs.EXPLOSIVE_LARGE_FIREBALL));
	}

	override public function init(entity:Entity):Void {
		entity.isFlying = true;
		entity.setBool("triggered", false);
		if (entity.getField("triggerTimer") == null) {
			entity.setField("triggerTimer", new FrameTimer(TRIGGER_TICKS));
		}
	}

	override public function update(entity:Entity):Void {
		if (entity.removed) return;
		var triggered = entity.getBool("triggered", false);
		var timer:FrameTimer = entity.getField("triggerTimer");
		if (timer != null && timer.runToExpired()) {
			if (!triggered) {
				entity.setBool("triggered", true);
				entity.velocity.set(0, 0, 0);
				entity.level.playSound("fire_charge");
				timer.resetTime(EXPLODE_TICKS);
			} else {
				explodeLargeFireball(entity);
				return;
			}
		}
		// Check direct collision against hostile Boss (e.g. blown back by WoodenFan into RedDragon!)
		for (other in entity.level.entities) {
			if (other.removed || other.isDead || other.type != EntityTypes.BOSS || !entity.isHostile(other)) continue;
			if (entity.position.distXZ(other.position) <= 130.0) {
				explodeLargeFireball(entity);
				return;
			}
		}
		if (entity.position.x < -100 || entity.position.x > Ch5Ship.getRightBorderX(entity.level) + 300) {
			entity.remove();
		}
	}

	public static function explodeLargeFireball(entity:Entity):Void {
		if (entity.removed) return;
		var level = entity.level;
		var range = entity.getModFloat("mvz2:range", 120.0);
		var dmg = entity.getDamage();
		var hits = Ch5Ship.explodeArea(level, entity, entity.position, range, entity.faction, dmg, DamageEffects.FIRE | DamageEffects.EXPLOSION, false);
		for (h in hits) {
			if (h.target.definition.id.full == VanillaIDs.RED_DRAGON && !h.target.isDead) {
				h.target.level.playSound("dragon_hit");
				RedDragonBehaviour.stunDragon(h.target, 5.0);
			}
		}
		// Ignite 3x3 GridFire patch
		var col = entity.getColumn();
		var lane = entity.getLane();
		for (c in (col - 1)...(col + 2)) {
			for (l in (lane - 1)...(lane + 2)) {
				var g = level.getGrid(c, l);
				if (g != null) Ch5Ship.spawnGridFireAtGrid(g, entity, 1.0);
			}
		}
		level.screenShake(20, 30);
		level.playSound("meteor_land");
		level.spawnEffect("dragon_fireball", entity.position.x, entity.position.z, {radius: range});
		entity.remove();
	}
}

/** FireCharge projectile (RedDragon Spit & Ghast). */
private class ShipFireChargeProjectileBehaviour extends EntityBehaviour {
	public function new() {
		super(NamespaceID.parse(VanillaIDs.FIRE_CHARGE));
	}

	override public function init(entity:Entity):Void {
		entity.isFlying = true;
	}

	override public function update(entity:Entity):Void {
		if (entity.position.x < -80 || entity.position.x > Ch5Ship.getRightBorderX(entity.level) + 200) {
			entity.remove();
		}
	}

	override public function postCollision(entity:Entity, other:Entity):Void {
		if (entity.removed || other.removed || other.isDead || !entity.isHostile(other)) return;
		if (entity.faction == 0 && !EntityTypes.isEnemyType(other.type)) return;
		if (entity.faction == 1 && other.type != EntityTypes.PLANT && other.type != EntityTypes.OBSTACLE) return;
		entity.level.damageEntity(other, entity.getDamage(), DamageEffects.FIRE, entity);
		entity.level.spawnEffect("fire_burn", other.position.x, other.position.z, {radius: 28.0});
		entity.remove();
	}
}

/** Piercing Giant Arrow from Repeatenser Evoke (LargeArrow.cs). */
private class ShipLargeArrowProjectileBehaviour extends EntityBehaviour {
	public function new() {
		super(NamespaceID.parse(VanillaIDs.LARGE_ARROW));
	}

	override public function init(entity:Entity):Void {
		entity.isFlying = true;
		entity.setField("hitIds", []);
	}

	override public function update(entity:Entity):Void {
		if (entity.position.x < -80 || entity.position.x > Ch5Ship.getRightBorderX(entity.level) + 180) {
			entity.remove();
		}
	}

	override public function postCollision(entity:Entity, other:Entity):Void {
		if (entity.removed || other.removed || other.isDead || !entity.isHostile(other)) return;
		if (entity.faction == 0 && !EntityTypes.isEnemyType(other.type)) return;
		if (entity.faction == 1 && other.type != EntityTypes.PLANT && other.type != EntityTypes.OBSTACLE) return;
		var hits:Array<Int> = entity.getField("hitIds");
		if (hits == null) {
			hits = [];
			entity.setField("hitIds", hits);
		}
		if (hits.indexOf(other.id) >= 0) return;
		hits.push(other.id);
		entity.level.damageEntity(other, entity.getDamage(), DamageEffects.NONE, entity);
		entity.level.playSound("hit1");
	}
}

/** Beacon 5-way Shuriken projectile. */
private class ShipShurikenProjectileBehaviour extends EntityBehaviour {
	public function new() {
		super(NamespaceID.parse(VanillaIDs.SHURIKEN));
	}

	override public function init(entity:Entity):Void {
		entity.isFlying = true;
	}

	override public function update(entity:Entity):Void {
		var lvl = entity.level;
		if (entity.position.x < -80 || entity.position.x > Ch5Ship.getRightBorderX(lvl) + 140
			|| entity.position.z < lvl.gridBottomZ - 120 || entity.position.z > lvl.getGridTopZ() + 120) {
			entity.remove();
		}
	}

	override public function postCollision(entity:Entity, other:Entity):Void {
		if (entity.removed || other.removed || other.isDead || !entity.isHostile(other)) return;
		if (entity.faction == 0 && !EntityTypes.isEnemyType(other.type)) return;
		if (entity.faction == 1 && other.type != EntityTypes.PLANT && other.type != EntityTypes.OBSTACLE) return;
		entity.level.damageEntity(other, entity.getDamage(), DamageEffects.NONE, entity);
		entity.remove();
	}
}

/** Reflected bullet fired back by ReflectiveBarrierZombie. */
private class ShipReflectionBulletBehaviour extends EntityBehaviour {
	public function new() {
		super(NamespaceID.parse(VanillaIDs.REFLECTION_BULLET));
	}

	override public function init(entity:Entity):Void {
		entity.isFlying = true;
	}

	override public function update(entity:Entity):Void {
		if (entity.position.x < -60 || entity.position.x > Ch5Ship.getRightBorderX(entity.level) + 140) {
			entity.remove();
		}
	}

	override public function postCollision(entity:Entity, other:Entity):Void {
		if (entity.removed || other.removed || other.isDead || !entity.isHostile(other)) return;
		if (entity.faction == 0 && !EntityTypes.isEnemyType(other.type)) return;
		if (entity.faction == 1 && other.type != EntityTypes.PLANT && other.type != EntityTypes.OBSTACLE) return;
		entity.level.damageEntity(other, entity.getDamage(), DamageEffects.NONE, entity);
		entity.remove();
	}
}

/** RedDragon Tornado (Normal & Fire variants, Tornado.cs) — lifts entities; Fire ignites GridFire! */
class TornadoEffectBehaviour extends EntityBehaviour {
	public static inline final VARIANT_NORMAL = 0;
	public static inline final VARIANT_FIRE = 1;

	public function new() {
		super(NamespaceID.parse(VanillaIDs.TORNADO));
	}

	override public function init(entity:Entity):Void {
		entity.isFlying = true;
		entity.isInvincible = true;
	}

	override public function update(entity:Entity):Void {
		var variant = Std.int(entity.getNum("variant", VARIANT_NORMAL));
		if (variant == VARIANT_FIRE) {
			var g = entity.level.getGrid(entity.getColumn(), entity.getLane());
			if (g != null && entity.ageTicks % 6 == 0) {
				Ch5Ship.spawnGridFireAtGrid(g, entity, 1.0);
			}
		}
		// Lift nearby non-anchored entities & convert to Fire Tornado on DragonFireBreath contact
		for (other in entity.level.entities) {
			if (other == entity || other.removed || other.isDead) continue;
			if (entity.position.distXZ(other.position) > 48.0) continue;
			if (variant == VARIANT_NORMAL && other.definition.id.full == VanillaIDs.DRAGON_FIRE_BREATH) {
				entity.setNum("variant", VARIANT_FIRE);
				variant = VARIANT_FIRE;
				continue;
			}
			if ((other.type == EntityTypes.PLANT || other.type == EntityTypes.ENEMY) && !Ch5Ship.isAnchored(other)) {
				other.velocity.y += 1.5;
				if (variant == VARIANT_FIRE && entity.isHostile(other) && entity.ageTicks % 5 == 0) {
					entity.level.damageEntity(other, 8.0, DamageEffects.FIRE | DamageEffects.MUTE, entity);
				}
			}
		}
		if (entity.position.x < 100 || entity.position.x > Ch5Ship.getRightBorderX(entity.level) + 240) {
			entity.remove();
		}
	}
}

/** RedDragon Fire Breath projectile-effect (DragonFireBreath.cs). */
class DragonFireBreathBehaviour extends EntityBehaviour {
	public static inline final VARIANT_ORANGE = 0;
	public static inline final VARIANT_RED = 1;
	public static inline final VARIANT_CYAN = 2;

	public function new() {
		super(NamespaceID.parse(VanillaIDs.DRAGON_FIRE_BREATH));
	}

	override public function init(entity:Entity):Void {
		entity.isFlying = true;
		entity.isInvincible = true;
	}

	override public function update(entity:Entity):Void {
		var dmg = entity.getModFloat("mvz2:damage", 1.0);
		// Damage hostile entities in breath cone
		for (other in entity.level.entities) {
			if (other.removed || other.isDead || !entity.isHostile(other)) continue;
			if (other.type != EntityTypes.PLANT && other.type != EntityTypes.OBSTACLE && !EntityTypes.isEnemyType(other.type)) continue;
			if (entity.position.distXZ(other.position) <= 58.0) {
				entity.level.damageEntity(other, Math.max(1.0, dmg), DamageEffects.FIRE | DamageEffects.MUTE, entity);
			}
		}
		// Ignite ground grids when breath nears floor (relativeY <= 20)
		if (entity.position.y - entity.groundY <= 20.0) {
			var g = entity.level.getGrid(entity.getColumn(), entity.getLane());
			if (g != null) Ch5Ship.spawnGridFireAtGrid(g, entity, Math.max(1.0, dmg));
		}
		if (entity.position.x < 60 || entity.position.y > 700) entity.remove();
	}
}

/** Burning GridFire tile (GridFire.cs) — deals fire DoT, ignites passing arrows, detonated by RedDragon Fly! */
class GridFireBehaviour extends EntityBehaviour {
	public function new() {
		super(NamespaceID.parse(VanillaIDs.GRID_FIRE));
	}

	override public function init(entity:Entity):Void {
		entity.isInvincible = true;
	}

	override public function update(entity:Entity):Void {
		var dmg = entity.getModFloat("mvz2:damage", 1.0);
		for (other in entity.level.entities) {
			if (other == entity || other.removed || other.isDead) continue;
			if (Math.abs(other.position.x - entity.position.x) > 40.0 || Math.abs(other.position.z - entity.position.z) > 40.0) continue;
			// Ignite passing friendly arrows (+20 fire damage!)
			if (other.type == EntityTypes.PROJECTILE && other.definition.id.full == VanillaIDs.ARROW && !other.getBool("fireIgnited", false)) {
				other.setBool("fireIgnited", true);
				other.properties.set("mvz2:damage", other.getDamage() + 20.0);
				entity.level.spawnEffect("fire_burn", other.position.x, other.position.z, {radius: 18.0});
				continue;
			}
			// DoT against hostile entities on the burning tile
			if (entity.isHostile(other) && (other.type == EntityTypes.PLANT || other.type == EntityTypes.ENEMY)) {
				entity.level.damageEntity(other, dmg, DamageEffects.FIRE | DamageEffects.MUTE, entity);
			}
		}
	}
}

/** WaterStain puddle from ZombieCloud (WaterStain.cs) — slides ground enemies faster; freezes to chill contraptions! */
class WaterStainBehaviour extends EntityBehaviour {
	public function new() {
		super(NamespaceID.parse(Ch5Ship.EFFECT_WATER_STAIN));
	}

	override public function init(entity:Entity):Void {
		entity.isInvincible = true;
	}

	override public function update(entity:Entity):Void {
		var frozen = entity.getBool("frozen", false);
		if (frozen) {
			var ft = entity.getNum("freezeTicks", 0) - 1;
			entity.setNum("freezeTicks", ft);
			if (ft <= 0) entity.setBool("frozen", false);
		}
		for (other in entity.level.entities) {
			if (other == entity || other.removed || other.isDead) continue;
			if (Math.abs(other.position.x - entity.position.x) > 36.0 || Math.abs(other.position.z - entity.position.z) > 36.0) continue;
			if (other.type == EntityTypes.ENEMY && !other.isFlying && other.position.y <= other.groundY + 1.0) {
				// Wet/icy slide boost!
				other.position.x += other.getFacingX() * (frozen ? 0.65 : 0.4);
			} else if (frozen && other.type == EntityTypes.PLANT) {
				other.applyChill(30);
			}
		}
	}
}

/** Indestructible invisible marker locking gilded JeweledPagoda tiles. */
class GoldenGridMarkerBehaviour extends EntityBehaviour {
	public function new() {
		super(NamespaceID.parse(Ch5Ship.EFFECT_GOLDEN_GRID));
	}

	override public function init(entity:Entity):Void {
		entity.isInvisible = true;
		entity.isInvincible = true;
	}
}

// =============================================================================
// SECTION 3: ALL 7 CHAPTER 5 ENEMIES
// =============================================================================

/** 1. UndeadFlyingObject (不死飞行物) — ALL 5 Variants: red, green, blue, rainbow, black! */
class UndeadFlyingObjectBehaviour extends EntityBehaviour {
	public static inline final VARIANT_RED = 0;
	public static inline final VARIANT_GREEN = 1;
	public static inline final VARIANT_BLUE = 2;
	public static inline final VARIANT_RAINBOW = 3;
	public static inline final VARIANT_BLACK = 4;

	public static inline final STATE_STAY = 0;
	public static inline final STATE_ACT = 1;
	public static inline final STATE_LEAVE = 2;

	public static inline final FLY_HEIGHT = 80.0;
	public static inline final START_HEIGHT = 600.0;
	public static inline final LEAVE_HEIGHT = 600.0;
	public static inline final EXPLOSION_RADIUS = 24.0;

	static final RED_POOL:Array<String> = [VanillaIDs.ZOMBIE, VanillaIDs.LEATHER_ZOMBIE, VanillaIDs.IRON_ZOMBIE];

	public function new() {
		super(NamespaceID.parse(VanillaIDs.UNDEAD_FLYING_OBJECT));
	}

	public static function variantFromName(name:String):Int {
		return switch (name) {
			case "green": VARIANT_GREEN;
			case "blue": VARIANT_BLUE;
			case "rainbow": VARIANT_RAINBOW;
			case "black": VARIANT_BLACK;
			default: VARIANT_RED;
		};
	}

	public static function variantToName(v:Int):String {
		return switch (v) {
			case VARIANT_GREEN: "green";
			case VARIANT_BLUE: "blue";
			case VARIANT_RAINBOW: "rainbow";
			case VARIANT_BLACK: "black";
			default: "red";
		};
	}

	/** Helper to spawn a specific UFO color variant targeting (col, lane). */
	public static function spawnVariantAt(level:LevelEngine, col:Int, lane:Int, variantName:String):Null<Entity> {
		var pos = level.getEntityGridPosition(col, lane);
		pos.y = START_HEIGHT;
		var ufo = level.spawn(VanillaIDs.UNDEAD_FLYING_OBJECT, pos);
		if (ufo != null) {
			var v = variantFromName(variantName);
			ufo.setNum("variant", v);
			ufo.setField("ufoVariant", variantToName(v));
			ufo.setNum("targetCol", col);
			ufo.setNum("targetLane", lane);
			ufo.setField("stateTimer", new FrameTimer(getStayTime(v)));
		}
		return ufo;
	}

	static function getStayTime(v:Int):Int {
		return switch (v) {
			case VARIANT_GREEN: 240;
			case VARIANT_BLUE: 30;
			case VARIANT_RAINBOW: 150;
			default: 90; // Red & Black
		};
	}

	override public function init(entity:Entity):Void {
		entity.isFlying = true;
		if (entity.position.y < FLY_HEIGHT) entity.position.y = START_HEIGHT;

		// Resolve variant from UFOBlitzRunner field or customData, or pick random eligible color
		var existingName:Null<String> = entity.getField("ufoVariant");
		var v:Int = if (existingName != null && existingName.length > 0) {
			variantFromName(existingName);
		} else if (entity.customData.exists("variant")) {
			Std.int(entity.getNum("variant", VARIANT_RED));
		} else {
			pickRandomVariant(entity);
		};
		entity.setNum("variant", v);
		entity.setField("ufoVariant", variantToName(v));
		entity.setNum("ufoState", STATE_STAY);
		entity.setField("stateTimer", new FrameTimer(getStayTime(v)));

		// Choose sensible target grid if spawned at enemySpawnX
		var col = entity.getColumn();
		var lane = entity.getLane();
		if (col < 0 || col >= entity.level.maxColumnCount) {
			var g = pickTargetGrid(entity, v);
			col = g.col;
			lane = g.lane;
		}
		entity.setNum("targetCol", col);
		entity.setNum("targetLane", lane);
		entity.level.playSound("ufo");
	}

	function pickRandomVariant(entity:Entity):Int {
		var pool = [VARIANT_RED, VARIANT_BLUE];
		var stealables = 0;
		for (e in entity.level.entities) {
			if (!e.removed && !e.isDead && e.type == EntityTypes.PLANT && entity.isHostile(e) && !e.getBool("stolenByUfo", false)) {
				stealables++;
			}
		}
		if (stealables > 3) pool.push(VARIANT_GREEN);
		if (entity.rng.nextFloat() < 0.15) pool.push(VARIANT_RAINBOW);
		return pool[entity.rng.nextInt(0, pool.length)];
	}

	function pickTargetGrid(entity:Entity, variant:Int):{col:Int, lane:Int} {
		var lvl = entity.level;
		if (variant == VARIANT_GREEN) {
			var plants:Array<Entity> = [];
			for (e in lvl.entities) {
				if (!e.removed && !e.isDead && e.type == EntityTypes.PLANT && entity.isHostile(e) && !e.getBool("stolenByUfo", false)) {
					plants.push(e);
				}
			}
			if (plants.length > 0) {
				var pick = plants[entity.rng.nextInt(0, plants.length)];
				return {col: Std.int(Math.max(0, Math.min(lvl.maxColumnCount - 1, pick.getColumn()))), lane: Std.int(Math.max(0, Math.min(lvl.maxLaneCount - 1, pick.getLane())))};
			}
		}
		var minCol = (variant == VARIANT_RED || variant == VARIANT_BLACK) ? Std.int(Math.max(0, lvl.maxColumnCount - 4)) : 0;
		return {
			col: entity.rng.nextInt(minCol, lvl.maxColumnCount),
			lane: entity.rng.nextInt(0, lvl.maxLaneCount)
		};
	}

	function enterMove(entity:Entity):Void {
		var col = Std.int(entity.getNum("targetCol", 5));
		var lane = Std.int(entity.getNum("targetLane", 2));
		var tx = entity.level.getEntityColumnX(col);
		var tz = entity.level.getEntityLaneZ(lane);
		var ty = entity.level.getGroundY(tx, tz) + FLY_HEIGHT;

		var dx = tx - entity.position.x;
		var dz = tz - entity.position.z;
		var dist = Math.sqrt(dx * dx + dz * dz);
		var spd = Math.min(15.0, dist);
		var vx = dist > 0.01 ? (dx / dist) * spd : 0.0;
		var vz = dist > 0.01 ? (dz / dist) * spd : 0.0;
		entity.velocity.x = entity.velocity.x * 0.5 + vx * 0.5;
		entity.velocity.z = entity.velocity.z * 0.5 + vz * 0.5;

		var dy = ty - entity.position.y;
		entity.velocity.y = Math.max(-100.0, Math.min(100.0, dy * 0.3));
	}

	function leaveMove(entity:Entity):Void {
		entity.velocity.x *= 0.85;
		entity.velocity.z *= 0.85;
		entity.velocity.y = Math.min(30.0, Math.max(8.0, (LEAVE_HEIGHT - entity.position.y) * 0.12));
		if (entity.position.y - entity.groundY >= LEAVE_HEIGHT) {
			entity.remove();
		}
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead) {
			entity.remove();
			return;
		}
		// Sync late-set ufoVariant string (e.g. from MinigameRunners.UFOBlitzRunner right after spawn!)
		var fldName:Null<String> = entity.getField("ufoVariant");
		if (fldName != null && fldName.length > 0) {
			var parsed = variantFromName(fldName);
			if (parsed != Std.int(entity.getNum("variant", -1))) {
				entity.setNum("variant", parsed);
				if (Std.int(entity.getNum("ufoState", STATE_STAY)) == STATE_STAY) {
					entity.setField("stateTimer", new FrameTimer(getStayTime(parsed)));
				}
			}
		}

		// Ground impact kills UFO (exact UndeadFlyingObject.cs)
		if (entity.position.y <= entity.groundY + 0.5) {
			entity.die(new DeathInfo(entity, DamageEffects.IGNORE_ARMOR));
			return;
		}

		var variant = Std.int(entity.getNum("variant", VARIANT_RED));
		var ufoState = Std.int(entity.getNum("ufoState", STATE_STAY));
		var timer:FrameTimer = entity.getField("stateTimer");
		if (timer == null) {
			timer = new FrameTimer(getStayTime(variant));
			entity.setField("stateTimer", timer);
		}

		if (ufoState == STATE_LEAVE) {
			leaveMove(entity);
			return;
		}

		var blown = entity.getNum("blownTicks", 0);
		if (blown > 0) {
			entity.setNum("blownTicks", blown - 1);
		} else {
			enterMove(entity);
		}

		switch (variant) {
			case VARIANT_RED:
				updateRedOrBlack(entity, timer, ufoState, false);
			case VARIANT_BLACK:
				updateRedOrBlack(entity, timer, ufoState, true);
			case VARIANT_GREEN:
				updateGreen(entity, timer, ufoState);
			case VARIANT_BLUE:
				updateBlue(entity, timer, ufoState);
			case VARIANT_RAINBOW:
				updateRainbow(entity, timer);
		}
	}

	function updateRedOrBlack(ufo:Entity, timer:FrameTimer, ufoState:Int, isBlack:Bool):Void {
		if (ufoState == STATE_STAY) {
			if (timer.runToExpired()) {
				ufo.setNum("ufoState", STATE_ACT);
				ufo.setBool("released", false);
				timer.resetTime(60);
			}
		} else if (ufoState == STATE_ACT) {
			timer.run();
			if (!ufo.getBool("released", false) && timer.frame <= 30) {
				ufo.setBool("released", true);
				var eid = isBlack ? VanillaIDs.ZOMBIE_COW : RED_POOL[ufo.rng.nextInt(0, RED_POOL.length)];
				if (ufo.level.getEntityDefinition(eid) == null) eid = VanillaIDs.ZOMBIE;
				var spawned = ufo.level.spawn(eid, ufo.position.clone(), ufo);
				if (spawned != null) {
					spawned.faction = ufo.faction;
					ufo.level.spawnEffect("evoke_ring", ufo.position.x, ufo.position.z, {color: isBlack ? 0x333344 : 0xFF4444, radius: 42.0});
				}
			}
			if (timer.expired) {
				ufo.setNum("ufoState", STATE_LEAVE);
			}
		}
	}

	function updateGreen(ufo:Entity, timer:FrameTimer, ufoState:Int):Void {
		if (ufoState == STATE_STAY) {
			if (timer.runToExpired()) {
				var col = Std.int(ufo.getNum("targetCol", ufo.getColumn()));
				var lane = Std.int(ufo.getNum("targetLane", ufo.getLane()));
				var grid = ufo.level.getGrid(col, lane);
				var victim:Null<Entity> = grid != null ? grid.getTopContraption() : null;
				if (victim != null && !victim.isDead && ufo.isHostile(victim) && !victim.getBool("stolenByUfo", false)) {
					victim.setBool("stolenByUfo", true);
					victim.setNum("abductorUfoId", ufo.id);
					victim.addBuff(new Buff(Ch5Ship.STOLEN_BY_UFO_BUFF, StolenByUFOBuffDef.TIMEOUT));
					ufo.setNum("abductTargetId", victim.id);
					ufo.setNum("ufoState", STATE_ACT);
					ufo.level.spawnEffect("evoke_ring", victim.position.x, victim.position.z, {color: 0x44FF66, radius: 40.0});
				} else {
					ufo.setNum("ufoState", STATE_LEAVE);
				}
			}
		} else if (ufoState == STATE_ACT) {
			if (ufo.getStr("stolenEntityId", "").length > 0) {
				ufo.setNum("ufoState", STATE_LEAVE);
				return;
			}
			var tid = Std.int(ufo.getNum("abductTargetId", -1));
			var alive = false;
			for (e in ufo.level.entities) {
				if (!e.removed && !e.isDead && e.id == tid) {
					alive = true;
					break;
				}
			}
			if (!alive) ufo.setNum("ufoState", STATE_LEAVE);
		}
	}

	function updateBlue(ufo:Entity, timer:FrameTimer, ufoState:Int):Void {
		if (ufoState == STATE_STAY) {
			if (timer.runToExpired()) {
				ufo.setNum("ufoState", STATE_ACT);
				timer.resetTime(300);
			}
		} else if (ufoState == STATE_ACT) {
			if (ufo.faction == 1) {
				// Hostile Blue UFO tractor beam absorbs uncollected pickups!
				for (p in ufo.level.entities) {
					if (p.removed || p.type != EntityTypes.PICKUP || p.isCollected) continue;
					if (p.getNum("absorberUfoId", -1) > 0) continue;
					p.setNum("absorberUfoId", ufo.id);
					p.addBuff(new Buff(Ch5Ship.ABSORBED_BY_UFO_BUFF, 120));
				}
			} else {
				// Charmed friendly Blue UFO drops absorbed items & produces Redstone every 1s!
				dropAbsorbedPickups(ufo);
				if (ufo.ageTicks % 30 == 0) {
					ufo.level.spawn(VanillaIDs.REDSTONE, ufo.position.clone(), ufo);
				}
			}
			if (timer.runToExpired()) {
				ufo.setNum("ufoState", STATE_LEAVE);
			}
		}
	}

	function updateRainbow(ufo:Entity, timer:FrameTimer):Void {
		if (timer.runToExpired()) {
			var pool = [VARIANT_RED, VARIANT_GREEN, VARIANT_BLUE];
			for (_ in 0...2) {
				var subV = pool[ufo.rng.nextInt(0, pool.length)];
				var g = pickTargetGrid(ufo, subV);
				var child = ufo.level.spawn(VanillaIDs.UNDEAD_FLYING_OBJECT, ufo.position.clone(), ufo);
				if (child != null) {
					child.faction = ufo.faction;
					child.setNum("variant", subV);
					child.setField("ufoVariant", variantToName(subV));
					child.setNum("targetCol", g.col);
					child.setNum("targetLane", g.lane);
					child.setField("stateTimer", new FrameTimer(getStayTime(subV)));
				}
			}
			ufo.level.spawnEffect("starshard_burst", ufo.position.x, ufo.position.z, {radius: 54.0});
			ufo.remove();
		}
	}

	function dropAbsorbedPickups(ufo:Entity):Void {
		var list:Array<String> = ufo.getField("absorbedPickups");
		if (list == null || list.length == 0) return;
		for (pid in list) {
			var p = ufo.level.spawn(pid, ufo.position.clone(), ufo);
			if (p != null) {
				p.velocity.set(ufo.rng.nextRange(-2.0, 2.0), 4.0, 0);
			}
		}
		list.resize(0);
	}

	override public function postDeath(entity:Entity, info:DeathInfo):Void {
		entity.level.enemiesKilled++;
		var variant = Std.int(entity.getNum("variant", VARIANT_RED));
		if (variant == VARIANT_GREEN) {
			var stolen = entity.getStr("stolenEntityId", "");
			if (stolen.length > 0) {
				var bp = entity.level.spawn(VanillaIDs.BLUEPRINT_PICKUP, entity.position.clone(), entity);
				if (bp != null) bp.setStr("contentId", stolen);
			}
		} else if (variant == VARIANT_BLUE) {
			dropAbsorbedPickups(entity);
		}
		Ch5Ship.explodeArea(entity.level, entity, entity.position, EXPLOSION_RADIUS, entity.faction, entity.getDamage(), DamageEffects.EXPLOSION, false);
		entity.level.playSound("explosion");
		entity.level.spawnEffect("cannon_blast", entity.position.x, entity.position.z, {radius: 32.0});
		entity.remove();
	}
}

/** 2. ZombieCloud (僵尸云) — flies at y=80; Normal (rain -> WaterStain), Thunder (lightning absorb + 3s shock), Snow (ice absorb + frozen stain). */
class ZombieCloudBehaviour extends EntityBehaviour {
	public static inline final VARIANT_NORMAL = 0;
	public static inline final VARIANT_THUNDER = 1;
	public static inline final VARIANT_SNOW = 2;
	public static inline final FLY_HEIGHT = 80.0;
	public static inline final THUNDER_SHOCK_RADIUS = 20.0;

	public function new() {
		super(NamespaceID.parse(VanillaIDs.ZOMBIE_CLOUD));
	}

	override public function init(entity:Entity):Void {
		entity.isFlying = true;
		entity.position.y = entity.groundY + FLY_HEIGHT;
		entity.setNum("variant", VARIANT_NORMAL);
	}

	public static function changeVariant(entity:Entity, newVariant:Int):Void {
		var cur = Std.int(entity.getNum("variant", VARIANT_NORMAL));
		if (cur == newVariant) return;
		entity.setNum("variant", newVariant);
		if (newVariant == VARIANT_THUNDER) {
			entity.level.spawnEffect("lightning_chain", entity.position.x, entity.position.z, {radius: 44.0});
		} else if (newVariant == VARIANT_SNOW) {
			entity.level.spawnEffect("ice_crystal", entity.position.x, entity.position.z, {radius: 44.0});
		}
	}

	override public function postTakeDamage(entity:Entity, input:DamageInput, output:DamageOutput):Void {
		if (entity.isDead) return;
		if (input.hasEffect(Entity.DAMAGE_EFFECT_LIGHTNING)) {
			// Absorb lightning & become Thunder Cloud!
			entity.health = Math.min(entity.maxHealth, entity.health + output.bodyDamage);
			changeVariant(entity, VARIANT_THUNDER);
		}
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead) {
			entity.remove();
			return;
		}
		// Absorb chill/freeze & become Snow Cloud!
		if (entity.chilledTicks > 0 || entity.frozenTicks > 0) {
			entity.chilledTicks = 0;
			entity.frozenTicks = 0;
			changeVariant(entity, VARIANT_SNOW);
		}

		// Hover at FLY_HEIGHT & drift across lawn (unless currently blown by WoodenFan)
		var targetY = entity.groundY + FLY_HEIGHT;
		entity.position.y += (targetY - entity.position.y) * 0.25;
		var blown = entity.getNum("blownTicks", 0);
		if (blown > 0) {
			entity.setNum("blownTicks", blown - 1);
		} else {
			entity.velocity.x = entity.getFacingX() * entity.getSpeed() * 0.4;
		}

		var variant = Std.int(entity.getNum("variant", VARIANT_NORMAL));
		if ((variant == VARIANT_NORMAL || variant == VARIANT_THUNDER) && entity.ageTicks % 8 == 0) {
			var rx = entity.position.x + entity.rng.nextRange(-16.0, 16.0);
			Ch5Ship.spawnWaterStainAt(entity.level, rx, entity.position.z, false, entity);
		}
		if (variant == VARIANT_THUNDER && entity.ageTicks > 0 && entity.ageTicks % 90 == 0) {
			// Strike ground below every 3 seconds!
			Ch5Ship.explodeArea(entity.level, entity, entity.position, THUNDER_SHOCK_RADIUS + 16.0, entity.faction, entity.getDamage(), Entity.DAMAGE_EFFECT_LIGHTNING, false);
			entity.level.playSound("thunder1");
			entity.level.spawnEffect("lightning_chain", entity.position.x, entity.position.z, {radius: 48.0});
		}
		if (variant == VARIANT_SNOW && entity.ageTicks % 8 == 0) {
			var sx = entity.position.x + entity.rng.nextRange(-16.0, 16.0);
			Ch5Ship.spawnWaterStainAt(entity.level, sx, entity.position.z, true, entity);
		}
	}

	override public function postDeath(entity:Entity, info:DeathInfo):Void {
		entity.level.enemiesKilled++;
		entity.level.playSound("zombie_death");
		var v = Std.int(entity.getNum("variant", VARIANT_NORMAL));
		entity.level.spawnEffect(v == VARIANT_SNOW ? "ice_crystal" : "water_splash", entity.position.x, entity.position.z, {radius: 40.0});
		entity.remove();
	}
}

/** 3. CannoneerZombie (炮手僵尸) — carries 1110-HP Cannon shield, fires CannonballZombie every 240t with recoil! */
class CannoneerZombieBehaviour extends EntityBehaviour {
	public static inline final SHOOT_INTERVAL = 240;

	public function new() {
		super(NamespaceID.parse(VanillaIDs.CANNONEER_ZOMBIE));
	}

	override public function init(entity:Entity):Void {
		if (entity.shieldArmor <= 0) entity.setShieldArmor(1110.0);
		entity.setField("cannonTimer", new FrameTimer(SHOOT_INTERVAL));
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead) return;
		if (entity.shieldArmor <= 0) return; // Cannon destroyed
		if (entity.state == Entity.STATE_IDLE || entity.state == Entity.STATE_MELEE_ATTACK) return;

		var timer:FrameTimer = entity.getField("cannonTimer");
		if (timer == null) {
			timer = new FrameTimer(SHOOT_INTERVAL);
			entity.setField("cannonTimer", timer);
		}
		if (timer.runToExpired()) {
			timer.resetTime(SHOOT_INTERVAL);
			var spawnPos = entity.position.add(new Vec3(entity.getFacingX() * 24.0, 20.0, 0));
			var cb = entity.level.spawn(VanillaIDs.CANNONBALL_ZOMBIE, spawnPos, entity);
			if (cb != null) {
				cb.faction = entity.faction;
				cb.faceLeft = entity.faceLeft;
			}
			// Recoil backward
			entity.position.x -= entity.getFacingX() * 14.0;
			entity.level.playSound("small_explosion");
			entity.level.spawnEffect("cannon_blast", spawnPos.x, spawnPos.z, {radius: 28.0});
		}
	}

	override public function postDeath(entity:Entity, info:DeathInfo):Void {
		if (info != null && info.source != null && info.source.definition.id.full == VanillaIDs.TNT && info.source.tntCharged) {
			entity.level.unlockAchievement("mvz2:railgun");
		}
	}
}

/** 4. CannonballZombie (炮弹僵尸) — fast (speed=4) low-flying metal zombie at y=20! */
class CannonballZombieBehaviour extends EntityBehaviour {
	public static inline final FLY_HEIGHT = 20.0;

	public function new() {
		super(NamespaceID.parse(VanillaIDs.CANNONBALL_ZOMBIE));
	}

	override public function init(entity:Entity):Void {
		entity.isFlying = true;
		entity.position.y = entity.groundY + FLY_HEIGHT;
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead) return;
		var targetY = entity.groundY + FLY_HEIGHT;
		entity.position.y += (targetY - entity.position.y) * 0.3;
	}
}

/** 5. PopCaptain (大力船长僵尸) — 1100 HP + 50 cap; alternating SmashDown/SmashUp knocking targets into adjacent lanes + 3s stun! */
class PopCaptainBehaviour extends EntityBehaviour {
	public static inline final STATE_WALK = Entity.STATE_WALK;
	public static inline final STATE_MELEE = Entity.STATE_MELEE_ATTACK;
	public static inline final STATE_SMASH_DOWN = 50;
	public static inline final STATE_SMASH_UP = 51;
	public static inline final STATE_DEAD = Entity.STATE_DEAD;

	public static inline final WINDUP_TICKS = 30;   // 1.0s
	public static inline final RECOVER_TICKS = 75;  // 2.5s
	public static inline final DEATH_TICKS = 75;    // 2.5s
	public static inline final STUN_TICKS = 90;     // 3.0s

	public function new() {
		super(NamespaceID.parse(VanillaIDs.POP_CAPTAIN));
	}

	override public function init(entity:Entity):Void {
		entity.state = STATE_WALK;
		entity.setBool("noAnchor", false);
		entity.setBool("smashUpwards", false);
		entity.setNum("subState", 0);
		entity.setField("subTimer", new FrameTimer(WINDUP_TICKS));
		entity.level.playSound("chains_break");
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead) {
			entity.deathTicks++;
			entity.velocity.x = 0;
			if (entity.deathTicks >= DEATH_TICKS) entity.remove();
			return;
		}

		var noAnchor = entity.getBool("noAnchor", false);

		if (entity.state == STATE_SMASH_DOWN || entity.state == STATE_SMASH_UP) {
			entity.velocity.x = 0;
			var sub = Std.int(entity.getNum("subState", 0));
			var timer:FrameTimer = entity.getField("subTimer");
			if (timer != null && timer.runToExpired(entity.getAttackSpeed())) {
				if (sub == 0) {
					entity.level.playSound("fling");
					doAnchorSmash(entity, entity.state == STATE_SMASH_UP ? -1 : 1);
					entity.setNum("subState", 1);
					timer.resetTime(RECOVER_TICKS);
				} else {
					entity.state = STATE_WALK;
					entity.setNum("subState", 0);
				}
			}
			return;
		}

		var target = findTargetAhead(entity, entity.getModFloat("mvz2:range", 60.0));
		if (target != null) {
			if (!noAnchor) {
				var up = entity.getBool("smashUpwards", false);
				entity.state = up ? STATE_SMASH_UP : STATE_SMASH_DOWN;
				entity.setBool("smashUpwards", !up);
				entity.setNum("subState", 0);
				var timer:FrameTimer = entity.getField("subTimer");
				if (timer != null) timer.resetTime(WINDUP_TICKS);
				entity.velocity.x = 0;
			} else {
				entity.state = STATE_MELEE;
				entity.velocity.x = 0;
				var dmgPerTick = entity.getDamage() * entity.getAttackSpeed() / 30.0;
				target.takeDamage(new DamageInput(dmgPerTick, DamageEffects.MUTE | DamageEffects.ENEMY_MELEE, entity));
			}
		} else {
			entity.state = STATE_WALK;
			entity.velocity.x = entity.getFacingX() * entity.getSpeed() * 0.4;
		}
	}

	function findTargetAhead(captain:Entity, range:Float):Null<Entity> {
		var lane = captain.getLane();
		var dir = captain.getFacingX();
		var best:Null<Entity> = null;
		var bestDist = Math.POSITIVE_INFINITY;
		for (e in captain.level.entities) {
			if (!e.canBeTargeted() || !captain.isHostile(e)) continue;
			if (e.type != EntityTypes.PLANT && e.type != EntityTypes.OBSTACLE && e.type != EntityTypes.ENEMY) continue;
			if (e.getLane() != lane) continue;
			var dx = (e.position.x - captain.position.x) * dir;
			if (dx >= -16.0 && dx <= range + e.size.x * 0.5 && dx < bestDist) {
				bestDist = dx;
				best = e;
			}
		}
		return best;
	}

	function doAnchorSmash(captain:Entity, rowOffset:Int):Void {
		var target = findTargetAhead(captain, 80.0);
		if (target == null) return;
		var out = captain.level.damageEntity(target, captain.getDamage(), DamageEffects.NONE, captain);
		captain.level.spawnEffect("cannon_blast", target.position.x, target.position.z, {radius: 30.0});
		if (out.bodyDamage + out.armorDamage <= 0) return;

		if (!target.removed && !target.isDead) {
			var targetLane = captain.getLane() + rowOffset;
			Ch5Ship.shiftEntityToGrid(target, target.getColumn(), targetLane, captain);
			if (!target.removed && !target.isDead && target.type == EntityTypes.PLANT && target.properties.getBool("mvz2:canDeactive", true)) {
				target.shockedTicks = Std.int(Math.max(target.shockedTicks, STUN_TICKS));
			}
		}
	}

	override public function postDeath(entity:Entity, info:DeathInfo):Void {
		entity.level.enemiesKilled++;
		entity.level.playSound("zombie_death");
	}
}

/** 6. ZombieCow (僵尸牛) — summoned by Black UFO, drops CowHorn artifact pickup on death! */
class ZombieCowBehaviour extends EntityBehaviour {
	public function new() {
		super(NamespaceID.parse(VanillaIDs.ZOMBIE_COW));
	}

	override public function postDeath(entity:Entity, info:DeathInfo):Void {
		var hasPickup = false;
		for (e in entity.level.entities) {
			if (!e.removed && e.definition.id.full == VanillaIDs.ARTIFACT_PICKUP && e.getStr("artifactId", "") == VanillaIDs.ART_COW_HORN) {
				hasPickup = true;
				break;
			}
		}
		if (!hasPickup) {
			var p = entity.level.spawn(VanillaIDs.ARTIFACT_PICKUP, entity.position.clone(), entity);
			if (p != null) {
				p.setStr("artifactId", VanillaIDs.ART_COW_HORN);
				p.velocity.set(0, 5.0, 0);
			}
			entity.level.spawnEffect("starshard_burst", entity.position.x, entity.position.z, {radius: 36.0});
		}
	}
}

/** 7. ReflectiveBarrierZombie (反射壁僵尸) — 710-HP reflective shield bounces projectiles back as ReflectionBullet! */
private class ShipReflectiveBarrierZombieBehaviour extends EntityBehaviour {
	public function new() {
		super(NamespaceID.parse(VanillaIDs.REFLECTIVE_BARRIER_ZOMBIE));
	}

	override public function init(entity:Entity):Void {
		if (entity.shieldArmor <= 0) entity.setShieldArmor(710.0);
	}

	override public function postTakeDamage(entity:Entity, input:DamageInput, output:DamageOutput):Void {
		if (entity.isDead || output.armorDamage <= 0) return;
		if (input.source == null || input.source.type != EntityTypes.PROJECTILE) return;
		if (input.source.definition.id.full == VanillaIDs.REFLECTION_BULLET) return;

		var spawnPos = entity.position.add(new Vec3(entity.getFacingX() * 20.0, 32.0, 0));
		var rb = entity.level.spawn(VanillaIDs.REFLECTION_BULLET, spawnPos, entity);
		if (rb != null) {
			rb.faction = entity.faction;
			rb.faceLeft = entity.faceLeft;
			rb.velocity.set(entity.getFacingX() * 10.0, 0, 0);
			rb.properties.set("mvz2:damage", output.armorDamage);
		}
		entity.level.playSound("reflection");
		entity.level.spawnEffect("evoke_ring", spawnPos.x, spawnPos.z, {color: 0x88CCFF, radius: 24.0});
	}
}

// =============================================================================
// SECTION 4: CHAPTER 5 CART — UnzanFist (云山之拳)
// =============================================================================

/** UnzanFist (云山之拳) — flying air-immune giant fist clearing its entire lane with punch knockback! */
class UnzanFistBehaviour extends EntityBehaviour {
	public static inline final FIST_SPEED = 20.0;

	public function new() {
		super(NamespaceID.parse(VanillaIDs.UNZAN_FIST));
	}

	override public function init(entity:Entity):Void {
		entity.isFlying = true;
		entity.properties.set("mvz2:gravity", 0.0);
		entity.setField("crushedIds", []);
	}

	override public function update(entity:Entity):Void {
		if (!entity.isTriggered) {
			entity.velocity.set(0, 0, 0);
			var lane = entity.getLane();
			for (e in entity.level.entities) {
				if (!e.canBeTargeted() || e.type != EntityTypes.ENEMY || e.faction != 1) continue;
				if (e.getLane() == lane && e.position.x <= entity.position.x + 34 && e.position.x >= entity.position.x - 40) {
					entity.isTriggered = true;
					entity.level.playSound("ufo");
					break;
				}
			}
		} else {
			if (!entity.getBool("playedTriggerSfx", false)) {
				entity.setBool("playedTriggerSfx", true);
				entity.level.playSound("ufo");
			}
			entity.velocity.x = FIST_SPEED;
			if (entity.position.x > Ch5Ship.getRightBorderX(entity.level) + 120.0) {
				entity.remove();
			}
		}
	}

	override public function postCollision(entity:Entity, other:Entity):Void {
		if (!entity.isTriggered || other.removed || other.isDead || other.type != EntityTypes.ENEMY || other.faction != 1) return;
		var crushed:Array<Int> = entity.getField("crushedIds");
		if (crushed == null) {
			crushed = [];
			entity.setField("crushedIds", crushed);
		}
		if (crushed.indexOf(other.id) >= 0) return;
		crushed.push(other.id);

		other.velocity.x += 40.0;
		other.velocity.y += 20.0;
		other.takeDamage(new DamageInput(1000000.0, DamageEffects.CRUSH | DamageEffects.IGNORE_ARMOR, entity));
		entity.level.playSound("punch");
		entity.level.spawnEffect("cannon_blast", other.position.x, other.position.z, {radius: 36.0, color: 0xFFCCEE});
	}
}

// =============================================================================
// SECTION 5: CHAPTER 5 BOSS — RedDragon (红龙)
// =============================================================================

/**
 * Complete 1:1 Unity RedDragon Boss (RedDragon.cs + RedDragon_States.cs):
 *  - 50,000 HP, BossResistance (built-in 600 burst cap / 40 decay), "red_dragon" HP theme, "ship_boss" BGM
 *  - Phase 1 (>50% HP): Spit (3x FireCharge), FlapWings (Normal Tornados), Eat -> FireBreath (+ Self-Explode!), Jump
 *  - Phase 2 (<=50% HP): LargeFireball (+ WoodenFan Reflect 5s Stun!), FlapWings (Fire Tornado), SpitUp (Meteor Shower),
 *                        Fly (Aerial Swoop + DetonateFireGrids -> TailSwipe), Jump
 *  - Full Death Sequence: Death -> DeathRoar -> DeathFly -> SmashShip (Ship Deck Break!) / Fade in Revenge
 */
class RedDragonBehaviour extends EntityBehaviour {
	// Canonical RedDragon states
	public static inline final STATE_IDLE = Entity.STATE_IDLE;
	public static inline final STATE_APPEAR = 100;
	public static inline final STATE_STUNNED = 101;
	public static inline final STATE_DEATH = Entity.STATE_DEAD;
	public static inline final STATE_SPIT = 102;
	public static inline final STATE_JUMP = 103;
	public static inline final STATE_FLAP_WINGS = 104;
	public static inline final STATE_EAT = 105;
	public static inline final STATE_FIRE_BREATH = 106;
	public static inline final STATE_ROAR = 107;
	public static inline final STATE_LARGE_FIREBALL = 108;
	public static inline final STATE_SPIT_UP = 109;
	public static inline final STATE_FLY = 110;
	public static inline final STATE_TAIL_SWIPE = 111;
	public static inline final STATE_DEATH_ROAR = 112;
	public static inline final STATE_DEATH_FLY = 113;

	public static inline final PHASE_1 = 0;
	public static inline final PHASE_2 = 1;

	public static inline final APPEAR_START_X = -1000.0;
	public static inline final APPEAR_START_Y = 160.0;
	public static inline final NECK_LENGTH = 260.0;
	public static inline final FLY_SPEED = 50.0;
	public static inline final EAT_HEAL_PER_ENTITY = 400.0;
	public static inline final FIRE_BREATH_SPEED = 20.0;

	public static inline final EATEN_FLAG_CORPSE = 1;
	public static inline final EATEN_FLAG_CHARCOAL = 2;
	public static inline final EATEN_FLAG_DYNAMITE = 4;

	static final POOL_PHASE_1:Array<Int> = [STATE_SPIT, STATE_FLAP_WINGS, STATE_EAT, STATE_JUMP];
	static final POOL_PHASE_2:Array<Int> = [STATE_LARGE_FIREBALL, STATE_FLAP_WINGS, STATE_SPIT_UP, STATE_FLY, STATE_JUMP];

	public function new() {
		super(NamespaceID.parse(VanillaIDs.RED_DRAGON));
	}

	override public function init(boss:Entity):Void {
		boss.faceLeft = true;
		boss.faction = 1;
		boss.setNum("phase", PHASE_1);
		boss.setNum("poolIdx", 0);
		boss.setNum("eatenFlags", 0);
		boss.setNum("headRotation", 0.0);
		boss.setNum("bodyRotation", 0.0);
		boss.setNum("jumpFinishState", -1);
		boss.setBool("fireInMouth", false);
		boss.setBool("deckBroken", false);
		boss.setField("stateTimer", new FrameTimer(90));
		boss.setField("subTimer", new FrameTimer(60));
		boss.setField("jumpTarget", boss.position.clone());
		boss.setField("eatenList", []);
		enterState(boss, STATE_IDLE);
	}

	/** Starts RedDragon's dramatic sky sweep-in entry (AppearState). */
	public static function startAppear(boss:Entity):Void {
		enterState(boss, STATE_APPEAR);
	}

	/** Forces a specific state (used by transitions & verification tests). */
	public static function forceState(boss:Entity, newState:Int):Void {
		enterState(boss, newState);
	}

	/** Stuns RedDragon (e.g. from reflected ExplosiveLargeFireball or dynamite Self-Explode). */
	public static function stunDragon(boss:Entity, seconds:Float):Void {
		if (boss == null || boss.removed || boss.isDead) return;
		enterState(boss, STATE_STUNNED);
		var subTimer:FrameTimer = boss.getField("subTimer");
		if (subTimer != null) subTimer.resetTime(Std.int(Math.max(15, Math.round(seconds * 30.0))));
		boss.level.playSound("explosion");
		boss.level.playSound("meteor_land");
		boss.level.screenShake(20, 30);
		boss.level.spawnEffect("dragon_fireball", boss.position.x, boss.position.z, {radius: 140.0});
	}

	static function getBorderX(boss:Entity):Float {
		return Ch5Ship.getRightBorderX(boss.level) + 40.0;
	}

	static function getBorderPos(boss:Entity, lane:Int):Vec3 {
		var x = getBorderX(boss);
		var z = boss.level.getEntityLaneZ(lane);
		return new Vec3(x, boss.level.getGroundY(x, z), z);
	}

	static function getNeckDir(boss:Entity):Vec3 {
		var rad = boss.getNum("headRotation", 0.0) * Math.PI / 180.0;
		return new Vec3(Math.cos(rad) * boss.getFacingX(), 0, Math.sin(rad));
	}

	static function getSpitPos(boss:Entity):Vec3 {
		var root = new Vec3(boss.position.x + boss.getFacingX() * 140.0, boss.position.y + 40.0, boss.position.z);
		var dir = getNeckDir(boss);
		return new Vec3(root.x + dir.x * NECK_LENGTH * 0.5, root.y, root.z + dir.z * NECK_LENGTH * 0.5);
	}

	static function getFireVariant(boss:Entity):Int {
		var flags = Std.int(boss.getNum("eatenFlags", 0));
		if ((flags & EATEN_FLAG_CORPSE) != 0) return DragonFireBreathBehaviour.VARIANT_CYAN;
		if ((flags & EATEN_FLAG_CHARCOAL) != 0) return DragonFireBreathBehaviour.VARIANT_RED;
		return DragonFireBreathBehaviour.VARIANT_ORANGE;
	}

	static function enterState(boss:Entity, newState:Int):Void {
		boss.state = newState;
		boss.bossSubState = 0;
		boss.bossStateTicks = 0;
		boss.setBool("fireInMouth", false);
		boss.setNum("headRotation", 0.0);

		var stateTimer:FrameTimer = boss.getField("stateTimer");
		var subTimer:FrameTimer = boss.getField("subTimer");
		if (stateTimer == null) {
			stateTimer = new FrameTimer(90);
			boss.setField("stateTimer", stateTimer);
		}
		if (subTimer == null) {
			subTimer = new FrameTimer(30);
			boss.setField("subTimer", subTimer);
		}

		// Default grounded unless aerial state overrides
		boss.isFlying = false;
		boss.properties.set("mvz2:gravity", 1.0);
		boss.isInvincible = false;

		switch (newState) {
			case STATE_IDLE:
				var p = Std.int(boss.getNum("phase", PHASE_1));
				stateTimer.resetTime(p == PHASE_1 ? 90 : 60);
				boss.velocity.set(0, 0, 0);

			case STATE_APPEAR:
				boss.isInvincible = true;
				boss.isFlying = true;
				boss.properties.set("mvz2:gravity", 0.0);
				boss.setNum("bodyRotation", 180.0);
				var mid = Std.int(Math.floor(boss.level.maxLaneCount * 0.5));
				boss.position.set(APPEAR_START_X, APPEAR_START_Y, boss.level.getEntityLaneZ(mid));
				subTimer.resetTime(60);

			case STATE_ROAR:
				subTimer.resetTime(30);

			case STATE_JUMP:
				subTimer.resetTime(5);

			case STATE_SPIT:
				subTimer.resetTime(30);

			case STATE_FLAP_WINGS:
				subTimer.resetTime(20);
				if (Std.int(boss.getNum("phase", PHASE_1)) == PHASE_2) boss.setBool("fireInMouth", true);

			case STATE_EAT:
				subTimer.resetTime(20);
				boss.setField("eatenList", []);

			case STATE_FIRE_BREATH:
				subTimer.resetTime(30);
				boss.setBool("fireInMouth", true);

			case STATE_LARGE_FIREBALL:
				subTimer.resetTime(30);
				boss.setBool("fireInMouth", true);

			case STATE_SPIT_UP:
				subTimer.resetTime(30);
				boss.setBool("fireInMouth", true);

			case STATE_FLY:
				boss.isFlying = true;
				boss.properties.set("mvz2:gravity", 0.0);
				subTimer.resetTime(40);

			case STATE_TAIL_SWIPE:
				boss.bossSubState = boss.rng.nextInt(0, 2); // 0=CW_READY, 1=CCW_READY
				subTimer.resetTime(20);

			case STATE_STUNNED:
				subTimer.resetTime(60);
				boss.velocity.set(0, 0, 0);

			case STATE_DEATH:
				boss.isInvincible = true;
				boss.velocity.set(0, 0, 0);
				subTimer.resetTime(60);
				boss.level.playSound("dragon_hit");

			case STATE_DEATH_ROAR:
				boss.isInvincible = true;
				subTimer.resetTime(30);

			case STATE_DEATH_FLY:
				boss.isInvincible = true;
				boss.isFlying = true;
				boss.properties.set("mvz2:gravity", 0.0);
				subTimer.resetTime(40);
		}
	}

	static function landCrush(boss:Entity):Void {
		for (e in boss.level.entities) {
			if (!e.canBeTargeted() || !boss.isHostile(e)) continue;
			if (e.type != EntityTypes.PLANT && e.type != EntityTypes.OBSTACLE) continue;
			if (boss.position.distXZ(e.position) <= 120.0) {
				var dmg = e.getModFloat("mvz2:takenCrushDamage", 10000000.0);
				var res = e.takeDamage(new DamageInput(dmg, DamageEffects.CRUSH | DamageEffects.IGNORE_ARMOR, boss));
				if (e.type == EntityTypes.PLANT && res.fatal) boss.level.playSound("smash");
			}
		}
	}

	static function doRoar(boss:Entity):Void {
		boss.level.screenShake(15, 60);
		boss.level.playSound("dragon_growl");
		var p = getSpitPos(boss);
		boss.level.spawnEffect("evoke_ring", p.x, p.z, {color: 0xFF4422, radius: 110.0});
	}

	override public function postDeath(boss:Entity, info:DeathInfo):Void {
		boss.frozenTicks = 0;
		boss.sleepTicks = 0;
		boss.petrifiedTicks = 0;
		enterState(boss, STATE_DEATH);
	}

	override public function update(boss:Entity):Void {
		boss.bossStateTicks++;

		if (boss.isDead) {
			boss.deathTicks++;
			switch (boss.state) {
				case STATE_DEATH: updateDeath(boss);
				case STATE_DEATH_ROAR: updateDeathRoar(boss);
				case STATE_DEATH_FLY: updateDeathFly(boss);
				default: enterState(boss, STATE_DEATH);
			}
			return;
		}

		switch (boss.state) {
			case STATE_APPEAR: updateAppear(boss);
			case STATE_IDLE: updateIdle(boss);
			case STATE_ROAR: updateRoar(boss);
			case STATE_JUMP: updateJump(boss);
			case STATE_SPIT: updateSpit(boss);
			case STATE_FLAP_WINGS: updateFlapWings(boss);
			case STATE_EAT: updateEat(boss);
			case STATE_FIRE_BREATH: updateFireBreath(boss);
			case STATE_LARGE_FIREBALL: updateLargeFireball(boss);
			case STATE_SPIT_UP: updateSpitUp(boss);
			case STATE_FLY: updateFly(boss);
			case STATE_TAIL_SWIPE: updateTailSwipe(boss);
			case STATE_STUNNED: updateStunned(boss);
			default: enterState(boss, STATE_IDLE);
		}
	}

	function updateAppear(boss:Entity):Void {
		var timer:FrameTimer = boss.getField("subTimer");
		if (timer == null) return;
		timer.run();
		switch (boss.bossSubState) {
			case 0: // FLY across sky
				boss.velocity.set(-boss.getFacingX() * FLY_SPEED, 0, 0);
				if (timer.passedInterval(15)) boss.level.playSound("dragon_wings");
				if (timer.expired) {
					boss.bossSubState = 1;
					boss.setNum("bodyRotation", 0.0);
					timer.resetTime(30);
					boss.level.playSound("dragon_growl");
				}
			case 1: // GLIDE down to right border middle lane
				var mid = Std.int(Math.floor(boss.level.maxLaneCount * 0.5));
				var target = getBorderPos(boss, mid);
				var dx = target.x - boss.position.x;
				var dy = target.y - boss.position.y;
				var dz = target.z - boss.position.z;
				var dist = Math.sqrt(dx * dx + dy * dy + dz * dz);
				if (dist <= FLY_SPEED || boss.position.y <= boss.groundY + 10.0) {
					boss.position.set(target.x, target.y, target.z);
					boss.velocity.set(0, 0, 0);
					boss.isFlying = false;
					boss.properties.set("mvz2:gravity", 1.0);
					boss.level.screenShake(20, 30);
					boss.level.playSound("thump");
					boss.bossSubState = 2;
					timer.resetTime(30);
				} else {
					boss.velocity.set((dx / dist) * FLY_SPEED, (dy / dist) * FLY_SPEED, (dz / dist) * FLY_SPEED);
				}
			case 2: // LAND crush
				boss.velocity.set(0, 0, 0);
				landCrush(boss);
				if (timer.expired) {
					enterState(boss, STATE_ROAR);
				}
		}
	}

	function updateIdle(boss:Entity):Void {
		// Phase 2 transition at <= 50% HP!
		if (boss.health <= boss.maxHealth * 0.5 && Std.int(boss.getNum("phase", PHASE_1)) == PHASE_1) {
			boss.setNum("phase", PHASE_2);
			boss.setNum("eatenFlags", 0);
			boss.setNum("poolIdx", 0);
			enterState(boss, STATE_ROAR);
			return;
		}
		var stateTimer:FrameTimer = boss.getField("stateTimer");
		if (stateTimer == null || !stateTimer.runToExpired()) return;

		var phase = Std.int(boss.getNum("phase", PHASE_1));
		var pool = phase == PHASE_1 ? POOL_PHASE_1 : POOL_PHASE_2;
		var idx = Std.int(boss.getNum("poolIdx", 0)) % pool.length;
		var nextState = pool[idx];
		boss.setNum("poolIdx", (idx + 1) % pool.length);
		dispatchState(boss, nextState);
	}

	function hasHostilesInLane(boss:Entity, lane:Int):Bool {
		for (e in boss.level.entities) {
			if (e.canBeTargeted() && boss.isHostile(e) && (e.type == EntityTypes.PLANT || e.type == EntityTypes.OBSTACLE) && e.getLane() == lane) {
				return true;
			}
		}
		return false;
	}

	function findOccupiedLane(boss:Entity):Int {
		var lanes:Array<Int> = [];
		for (e in boss.level.entities) {
			if (e.canBeTargeted() && boss.isHostile(e) && (e.type == EntityTypes.PLANT || e.type == EntityTypes.OBSTACLE)) {
				var l = e.getLane();
				if (lanes.indexOf(l) < 0) lanes.push(l);
			}
		}
		if (lanes.length == 0) return boss.getLane();
		return lanes[boss.rng.nextInt(0, lanes.length)];
	}

	function jumpTo(boss:Entity, targetLane:Int, finishState:Int):Void {
		boss.setField("jumpTarget", getBorderPos(boss, targetLane));
		boss.setNum("jumpFinishState", finishState);
		enterState(boss, STATE_JUMP);
	}

	function dispatchState(boss:Entity, nextState:Int):Void {
		var mid = Std.int(Math.floor(boss.level.maxLaneCount * 0.5));
		switch (nextState) {
			case STATE_SPIT | STATE_FLAP_WINGS | STATE_LARGE_FIREBALL:
				if (hasHostilesInLane(boss, boss.getLane())) {
					enterState(boss, nextState);
				} else {
					var targetLane = findOccupiedLane(boss);
					if (targetLane == boss.getLane()) enterState(boss, nextState);
					else jumpTo(boss, targetLane, nextState);
				}
			case STATE_EAT:
				var actual = hasEatableTargets(boss) ? STATE_EAT : STATE_FIRE_BREATH;
				if (boss.getLane() == mid) enterState(boss, actual);
				else jumpTo(boss, mid, actual);
			case STATE_SPIT_UP:
				if (boss.getLane() == mid) enterState(boss, STATE_SPIT_UP);
				else jumpTo(boss, mid, STATE_SPIT_UP);
			case STATE_JUMP:
				var cur = boss.getLane();
				var maxL = boss.level.maxLaneCount;
				var lane = maxL > 1 ? boss.rng.nextInt(0, maxL - 1) : 0;
				if (maxL > 1 && lane >= cur) lane++;
				jumpTo(boss, lane, STATE_IDLE);
			case STATE_FLY:
				enterState(boss, STATE_FLY);
			default:
				enterState(boss, STATE_IDLE);
		}
	}

	function updateRoar(boss:Entity):Void {
		var timer:FrameTimer = boss.getField("subTimer");
		if (timer == null || !timer.runToExpired()) return;
		switch (boss.bossSubState) {
			case 0:
				doRoar(boss);
				boss.bossSubState = 1;
				timer.resetTime(60);
			case 1:
				boss.bossSubState = 2;
				timer.resetTime(15);
			default:
				enterState(boss, STATE_IDLE);
		}
	}

	function updateJump(boss:Entity):Void {
		var timer:FrameTimer = boss.getField("subTimer");
		if (timer == null) return;
		switch (boss.bossSubState) {
			case 0:
				if (timer.runToExpired()) {
					boss.velocity.y = 7.5;
					boss.position.y = Math.max(boss.position.y, boss.groundY + 1.0);
					boss.bossSubState = 1;
				}
			case 1:
				var target:Vec3 = boss.getField("jumpTarget");
				if (target != null) {
					boss.position.x += (target.x - boss.position.x) * 0.25;
					boss.position.z += (target.z - boss.position.z) * 0.25;
				}
				if (boss.velocity.y <= 0 && boss.position.y <= boss.groundY + 0.5) {
					if (target != null) {
						boss.position.x = target.x;
						boss.position.z = target.z;
					}
					boss.position.y = boss.groundY;
					landCrush(boss);
					boss.level.screenShake(5, 15);
					boss.level.playSound("thump");
					boss.bossSubState = 2;
					timer.resetTime(15);
				}
			default:
				if (timer.runToExpired()) {
					var fin = Std.int(boss.getNum("jumpFinishState", STATE_IDLE));
					boss.setNum("jumpFinishState", -1);
					enterState(boss, fin >= 0 ? fin : STATE_IDLE);
				}
		}
	}

	function updateSpit(boss:Entity):Void {
		var timer:FrameTimer = boss.getField("subTimer");
		if (timer == null || !timer.runToExpired()) return;
		if (boss.bossSubState < 3) {
			shootFireCharge(boss);
			boss.bossSubState++;
			timer.resetTime(6);
		} else if (boss.bossSubState == 3) {
			boss.bossSubState = 4;
			timer.resetTime(15);
		} else {
			enterState(boss, STATE_IDLE);
		}
	}

	function shootFireCharge(boss:Entity):Void {
		var pos = getSpitPos(boss);
		var dir = getNeckDir(boss);
		var fc = boss.level.spawn(VanillaIDs.FIRE_CHARGE, pos, boss);
		if (fc != null) {
			fc.faction = boss.faction;
			fc.faceLeft = boss.faceLeft;
			fc.velocity.set(dir.x * 20.0, 0, dir.z * 20.0);
			fc.properties.set("mvz2:damage", boss.getDamage());
		}
		boss.level.playSound("fire_charge");
		boss.level.spawnEffect("dragon_fireball", pos.x, pos.z, {radius: 26.0});
	}

	function updateFlapWings(boss:Entity):Void {
		var timer:FrameTimer = boss.getField("subTimer");
		if (timer == null || !timer.runToExpired()) return;
		switch (boss.bossSubState) {
			case 0:
				boss.level.playSound("dragon_wings");
				boss.bossSubState = 1;
				timer.resetTime(30);
			case 1:
				boss.level.playSound("dragon_wings");
				boss.bossSubState = 2;
				timer.resetTime(30);
			case 2:
				boss.level.playSound("dragon_growl");
				boss.level.playSound("dragon_wings");
				boss.level.screenShake(10, 15);
				spawnTornados(boss);
				boss.setBool("fireInMouth", false);
				boss.bossSubState = 3;
				timer.resetTime(18);
			default:
				enterState(boss, STATE_IDLE);
		}
	}

	function spawnTornados(boss:Entity):Void {
		var isP2 = Std.int(boss.getNum("phase", PHASE_1)) == PHASE_2;
		var cfg = DifficultyRules.getConfig(boss.level.difficulty);
		var variant = isP2 ? TornadoEffectBehaviour.VARIANT_FIRE : TornadoEffectBehaviour.VARIANT_NORMAL;
		var speed = isP2 ? 4.0 : 2.0;
		var count = isP2 ? 1 : cfg.redDragonTornadoCount;
		var baseLane = boss.getLane();

		for (i in 0...count) {
			var offsetLen = Std.int(Math.floor((i + 1) / 2));
			var offsetDir = (i % 2) * 2 - 1;
			var targetLane = baseLane + offsetDir * offsetLen;
			if (targetLane < 0 || targetLane >= boss.level.maxLaneCount) continue;
			var tx = boss.position.x + boss.getFacingX() * 200.0;
			var tz = boss.level.getEntityLaneZ(targetLane);
			var t = boss.level.spawn(VanillaIDs.TORNADO, new Vec3(tx, boss.level.getGroundY(tx, tz), tz), boss);
			if (t != null) {
				t.faction = boss.faction;
				t.setNum("variant", variant);
				t.velocity.set(boss.getFacingX() * speed, 0, 0);
				if (isP2) boss.level.playSound("refuel");
			}
		}
	}

	function hasEatableTargets(boss:Entity):Bool {
		var biteX = boss.position.x + boss.getFacingX() * 260.0;
		for (e in boss.level.entities) {
			if (e == boss || !e.canBeTargeted() || e.type == EntityTypes.BOSS) continue;
			if (e.type != EntityTypes.PLANT && e.type != EntityTypes.ENEMY) continue;
			if (Math.abs(e.position.x - biteX) <= 140.0) return true;
		}
		return false;
	}

	function updateEat(boss:Entity):Void {
		var timer:FrameTimer = boss.getField("subTimer");
		if (timer == null) return;
		timer.run();
		switch (boss.bossSubState) {
			case 0: // START
				if (timer.expired) {
					boss.level.playSound("fling");
					boss.level.playSound("big_chomp");
					boss.bossSubState = 1;
					timer.resetTime(8);
				}
			case 1: // SWEEP EAT
				var biteX = boss.position.x + boss.getFacingX() * 260.0;
				var sweepZ = boss.position.z + 200.0 * (1.0 - 2.0 * timer.getProgress());
				var eaten:Array<String> = boss.getField("eatenList");
				if (eaten == null) {
					eaten = [];
					boss.setField("eatenList", eaten);
				}
				var snap = boss.level.entities.copy();
				for (e in snap) {
					if (e == boss || e.removed || e.isDead || e.type == EntityTypes.BOSS) continue;
					if (e.type != EntityTypes.PLANT && e.type != EntityTypes.ENEMY) continue;
					if (Math.abs(e.position.x - biteX) <= 96.0 && Math.abs(e.position.z - sweepZ) <= 64.0) {
						eaten.push(e.definition.id.full);
						e.die(new DeathInfo(boss, DamageEffects.IGNORE_ARMOR | DamageEffects.MUTE));
						e.remove();
					}
				}
				if (timer.expired) {
					if (eaten.length > 0) {
						boss.bossSubState = 3; // SWALLOW
						timer.resetTime(30);
					} else {
						boss.bossSubState = 2; // END
						timer.resetTime(15);
					}
				}
			case 3: // SWALLOW & FUEL FLAGS
				if (timer.expired) {
					var eaten:Array<String> = boss.getField("eatenList");
					var flags = Std.int(boss.getNum("eatenFlags", 0));
					if (eaten != null) {
						for (eid in eaten) {
							var def = boss.level.getEntityDefinition(eid);
							if (def != null) {
								var sh = def.properties.getID("mvz2:shell");
								var shFull = sh != null ? sh.full : "mvz2:flesh";
								if (shFull == "mvz2:flesh" && def.properties.getBool("mvz2:undead", def.entityType == EntityTypes.ENEMY)) {
									flags |= EATEN_FLAG_CORPSE;
								}
								if (shFull == "mvz2:wood") flags |= EATEN_FLAG_CHARCOAL;
								if (def.properties.getBool("mvz2:dynamite", false)
									|| eid == VanillaIDs.TNT
									|| eid == VanillaIDs.MINE_TNT
									|| eid == VanillaIDs.GUNPOWDER_BARREL) {
									flags |= EATEN_FLAG_DYNAMITE;
								}
							}
						}
						boss.health = Math.min(boss.maxHealth, boss.health + eaten.length * EAT_HEAL_PER_ENTITY);
						boss.level.notifyBossHpChanged(boss);
						boss.level.spawnEffect("heal_plus", boss.position.x, boss.position.z, {radius: 60.0});
					}
					boss.setNum("eatenFlags", flags);
					boss.setField("eatenList", []);
					boss.level.playSound("gulp");
					boss.bossSubState = 4;
					timer.resetTime(20);
				}
			default: // END -> FireBreath
				if (timer.expired) {
					enterState(boss, STATE_FIRE_BREATH);
				}
		}
	}

	function shouldExplodeOnBreath(boss:Entity):Bool {
		var flags = Std.int(boss.getNum("eatenFlags", 0));
		if ((flags & EATEN_FLAG_DYNAMITE) != 0) return true;
		if ((flags & EATEN_FLAG_CORPSE) != 0 && (flags & EATEN_FLAG_CHARCOAL) != 0) return true;
		return false;
	}

	function selfExplode(boss:Entity):Void {
		boss.setNum("eatenFlags", 0);
		var isRevenge = boss.level.stage != null && boss.level.stage.id.full == VanillaIDs.STAGE_RED_DRAGONS_REVENGE;
		var selfDmg = isRevenge ? 1800.0 : boss.maxHealth * 0.5;
		boss.level.playSound("dragon_hit");
		boss.takeDamage(new DamageInput(selfDmg, Entity.DAMAGE_EFFECT_BYPASS_BOSS_ARMOR | DamageEffects.IGNORE_ARMOR | DamageEffects.EXPLOSION, boss));
		if (!boss.isDead) stunDragon(boss, 2.0);
	}

	function updateFireBreath(boss:Entity):Void {
		var timer:FrameTimer = boss.getField("subTimer");
		if (timer == null) return;
		timer.run();
		switch (boss.bossSubState) {
			case 0: // WINDUP (-30 deg)
				var hr = boss.getNum("headRotation", 0.0);
				boss.setNum("headRotation", hr + (-30.0 - hr) * 0.2);
				if (timer.expired) {
					boss.level.playSound("dragon_growl");
					if (shouldExplodeOnBreath(boss)) {
						selfExplode(boss);
					} else {
						boss.bossSubState = 1;
						timer.resetTime(45);
					}
				}
			case 1: // SWEEP (-30 -> +30 deg)
				var pct = timer.getProgress();
				boss.setNum("headRotation", -30.0 + 60.0 * pct);
				if (timer.passedInterval(6)) {
					var pos = getSpitPos(boss);
					var dir = getNeckDir(boss);
					var fb = boss.level.spawn(VanillaIDs.DRAGON_FIRE_BREATH, new Vec3(pos.x, Math.max(0, pos.y - 24), pos.z), boss);
					if (fb != null) {
						fb.faction = boss.faction;
						fb.properties.set("mvz2:damage", Math.max(1.0, boss.getDamage() * 0.01));
						fb.setNum("variant", getFireVariant(boss));
						fb.velocity.set(dir.x * FIRE_BREATH_SPEED, 0, dir.z * FIRE_BREATH_SPEED);
					}
					boss.level.spawnEffect("dragon_breath", pos.x, pos.z, {angle: Math.PI, radius: 180.0});
				}
				if (timer.expired) {
					boss.setBool("fireInMouth", false);
					boss.bossSubState = 2;
					timer.resetTime(15);
				}
			default: // END
				var hr = boss.getNum("headRotation", 0.0);
				boss.setNum("headRotation", hr * 0.8);
				if (timer.expired) enterState(boss, STATE_IDLE);
		}
	}

	function updateLargeFireball(boss:Entity):Void {
		var timer:FrameTimer = boss.getField("subTimer");
		if (timer == null || !timer.runToExpired()) return;
		switch (boss.bossSubState) {
			case 0:
				var cfg = DifficultyRules.getConfig(boss.level.difficulty);
				var spd = cfg.redDragonGiantFireballSpeedMult;
				var pos = getSpitPos(boss);
				var lf = boss.level.spawn(VanillaIDs.EXPLOSIVE_LARGE_FIREBALL, pos, boss);
				if (lf != null) {
					lf.faction = boss.faction;
					lf.faceLeft = boss.faceLeft;
					lf.velocity.set(boss.getFacingX() * spd, 0, 0);
					lf.properties.set("mvz2:damage", boss.getDamage() * 18.0);
					lf.properties.set("mvz2:range", 120.0);
					lf.setField("triggerTimer", new FrameTimer(Std.int(Math.max(30, Math.round(300.0 / spd)))));
				}
				boss.level.playSound("dragon_breath");
				boss.level.playSound("refuel");
				boss.level.playSound("dragon_growl");
				boss.level.spawnEffect("dragon_fireball", pos.x, pos.z, {radius: 72.0});
				boss.bossSubState = 1;
				timer.resetTime(60);
			case 1:
				boss.setBool("fireInMouth", false);
				boss.bossSubState = 2;
				timer.resetTime(15);
			default:
				enterState(boss, STATE_IDLE);
		}
	}

	function updateSpitUp(boss:Entity):Void {
		var timer:FrameTimer = boss.getField("subTimer");
		if (timer == null) return;
		timer.run();
		switch (boss.bossSubState) {
			case 0:
				if (timer.expired) {
					boss.level.playSound("dragon_growl");
					Ch5Ship.spawnMeteorShower(boss.level, boss.faction, boss.getDamage() * 3.0, 3, 1, boss);
					boss.bossSubState = 1;
					timer.resetTime(60);
				}
			case 1:
				if (timer.passedInterval(6)) {
					var pos = getSpitPos(boss);
					boss.level.spawnEffect("dragon_breath", pos.x, pos.z, {angle: -Math.PI * 0.5, radius: 130.0});
				}
				if (timer.expired) {
					boss.setBool("fireInMouth", false);
					boss.bossSubState = 2;
					timer.resetTime(15);
				}
			default:
				if (timer.expired) enterState(boss, STATE_IDLE);
		}
	}

	function updateFly(boss:Entity):Void {
		var timer:FrameTimer = boss.getField("subTimer");
		if (timer == null) return;
		timer.run();
		switch (boss.bossSubState) {
			case 0: // START takeoff
				if (timer.passedInterval(15)) boss.level.playSound("dragon_wings");
				boss.velocity.set(-boss.getFacingX() * 10.0, 5.0, 0);
				if (timer.expired) {
					boss.bossSubState = 1;
					timer.resetTime(30);
					boss.level.screenShake(10, 15);
					boss.level.playSound("dragon_growl");
				}
			case 1: // HOVER & align with occupied lane
				boss.velocity.set(boss.velocity.x * 0.8, boss.velocity.y * 0.8, 0);
				if (timer.passedInterval(15)) boss.level.playSound("dragon_wings");
				if (timer.expired) {
					var targetLane = findOccupiedLane(boss);
					boss.position.z = boss.level.getEntityLaneZ(targetLane);
					boss.level.playSound("fire_breath_big");
					boss.level.playSound("dragon_growl");
					boss.bossSubState = 2;
					timer.resetTime(45);
				}
			case 2: // GLIDE swoop across lawn breathing fire!
				boss.velocity.set(boss.getFacingX() * FLY_SPEED, 0, 0);
				var col = boss.getColumn();
				var lane = boss.getLane();
				var g = boss.level.getGrid(col, lane);
				if (g != null) Ch5Ship.spawnGridFireAtGrid(g, boss, 1.0);
				if (boss.bossStateTicks % 4 == 0) {
					boss.level.spawnEffect("dragon_breath", boss.position.x, boss.position.z, {angle: Math.PI * 0.65, radius: 140.0});
				}
				if (timer.expired) {
					boss.setNum("bodyRotation", 180.0);
					boss.bossSubState = 3;
				}
			case 3: // GLIDE_BACK to right border middle lane
				var mid = Std.int(Math.floor(boss.level.maxLaneCount * 0.5));
				var target = getBorderPos(boss, mid);
				var dx = target.x - boss.position.x;
				var dy = target.y - boss.position.y;
				var dz = target.z - boss.position.z;
				var dist = Math.sqrt(dx * dx + dy * dy + dz * dz);
				if (dist <= FLY_SPEED || boss.position.y <= boss.groundY + 10.0) {
					boss.position.set(target.x, target.y, target.z);
					boss.velocity.set(0, 0, 0);
					boss.isFlying = false;
					boss.properties.set("mvz2:gravity", 1.0);
					boss.level.screenShake(20, 30);
					boss.level.playSound("meteor_land");
					detonateFireGrids(boss);
					boss.bossSubState = 4;
					timer.resetTime(30);
				} else {
					boss.velocity.set((dx / dist) * FLY_SPEED, (dy / dist) * FLY_SPEED, (dz / dist) * FLY_SPEED);
				}
			default: // LAND -> TailSwipe!
				boss.velocity.set(0, 0, 0);
				landCrush(boss);
				if (timer.expired) {
					enterState(boss, STATE_TAIL_SWIPE);
				}
		}
	}

	function detonateFireGrids(boss:Entity):Void {
		var cfg = DifficultyRules.getConfig(boss.level.difficulty);
		var radius = 80.0 * cfg.redDragonFireRadiusMult;
		var dmg = boss.getDamage() * 3.0;
		var snap = boss.level.entities.copy();
		for (fire in snap) {
			if (fire.removed || fire.definition.id.full != VanillaIDs.GRID_FIRE) continue;
			Ch5Ship.explodeArea(boss.level, fire, fire.position, radius, boss.faction, dmg, DamageEffects.EXPLOSION | DamageEffects.FIRE, false);
			boss.level.playSound("explosion");
			boss.level.playSound("impact");
			boss.level.spawnEffect("fire_burn", fire.position.x, fire.position.z, {radius: radius});
			fire.remove();
		}
	}

	function updateTailSwipe(boss:Entity):Void {
		var timer:FrameTimer = boss.getField("subTimer");
		if (timer == null) return;
		timer.run();
		if (boss.bossSubState == 0 || boss.bossSubState == 1) {
			if (timer.expired) {
				boss.bossSubState += 2; // 2=CW, 3=CCW
				boss.setBool("swiped", false);
				boss.level.playSound("fling");
				timer.resetTime(30);
			}
		} else {
			if (!boss.getBool("swiped", false) && timer.frame <= 27) {
				boss.setBool("swiped", true);
				doTailSwipe(boss, boss.bossSubState == 2 ? -1 : 1);
			}
			if (timer.expired) {
				boss.setNum("bodyRotation", 0.0);
				enterState(boss, STATE_IDLE);
			}
		}
	}

	function doTailSwipe(boss:Entity, laneDir:Int):Void {
		var level = boss.level;
		var bossCol = Std.int(Math.min(level.maxColumnCount - 1, Math.max(0, boss.getColumn())));
		var bossLane = boss.getLane();
		var minCol = Std.int(Math.max(0, bossCol - 6));
		var maxCol = Std.int(Math.min(level.maxColumnCount, bossCol + 1));

		for (col in minCol...maxCol) {
			for (i in -2...3) {
				var lane = bossLane + i * -laneDir;
				var g = level.getGrid(col, lane);
				if (g == null) continue;
				var ent = g.getMainEntity();
				if (ent == null || ent.type != EntityTypes.PLANT || !boss.isHostile(ent)) continue;
				if (Ch5Ship.isAnchored(ent)) break;
				Ch5Ship.shiftEntityToGrid(ent, col, lane + laneDir, boss);
				level.playSound("punch");
			}
		}
	}

	function updateStunned(boss:Entity):Void {
		var timer:FrameTimer = boss.getField("subTimer");
		if (timer == null) return;
		timer.run();
		if (boss.bossSubState == 0) {
			if (boss.bossStateTicks == 25) {
				boss.level.playSound("thump");
				boss.level.screenShake(10, 15);
			}
			if (timer.expired) {
				boss.bossSubState = 1;
				timer.resetTime(60);
			}
		} else if (timer.expired) {
			enterState(boss, STATE_IDLE);
		}
	}

	function updateDeath(boss:Entity):Void {
		var timer:FrameTimer = boss.getField("subTimer");
		if (timer == null) return;
		timer.run();
		switch (boss.bossSubState) {
			case 0: // Collapse
				if (boss.bossStateTicks == 25) {
					boss.level.playSound("thump");
					boss.level.screenShake(10, 15);
				}
				if (timer.expired) {
					var isShipAdventure = boss.level.areaId == VanillaIDs.AREA_SHIP
						&& (boss.level.stage == null || boss.level.stage.id.full == VanillaIDs.STAGE_SHIP_11);
					if (isShipAdventure) {
						boss.bossSubState = 3; // Special deck-break finale!
						timer.resetTime(30);
					} else {
						boss.bossSubState = 1; // Fade out (Boss Revenge)
						timer.resetTime(45);
					}
				}
			case 1: // Fade
				if (timer.expired) {
					boss.bossSubState = 2;
					timer.resetTime(20);
				}
			case 2: // Remove
				if (timer.expired) boss.remove();
			case 3: // Transition to DeathRoar
				if (timer.expired) enterState(boss, STATE_DEATH_ROAR);
		}
	}

	function updateDeathRoar(boss:Entity):Void {
		var timer:FrameTimer = boss.getField("subTimer");
		if (timer == null || !timer.runToExpired()) return;
		switch (boss.bossSubState) {
			case 0:
				doRoar(boss);
				boss.bossSubState = 1;
				timer.resetTime(60);
			case 1:
				boss.bossSubState = 2;
				timer.resetTime(15);
			default:
				enterState(boss, STATE_DEATH_FLY);
		}
	}

	function updateDeathFly(boss:Entity):Void {
		var timer:FrameTimer = boss.getField("subTimer");
		if (timer == null) return;
		timer.run();
		switch (boss.bossSubState) {
			case 0: // Takeoff ascent
				boss.velocity.set(0, 10.0, 0);
				if (timer.passedInterval(15)) boss.level.playSound("dragon_wings");
				if (timer.expired) {
					boss.bossSubState = 1;
					timer.resetTime(60);
					boss.level.playSound("dragon_growl");
				}
			case 1: // Hover ascent
				boss.velocity.set(0, 5.0, 0);
				if (timer.passedInterval(15)) boss.level.playSound("dragon_wings");
				if (timer.expired) {
					boss.bossSubState = 2;
					timer.resetTime(20);
					boss.level.screenShake(10, 15);
					boss.level.playSound("dragon_hit");
					boss.isFlying = false;
					boss.properties.set("mvz2:gravity", 1.0);
				}
			case 2: // Struck mid-air
				if (timer.expired) {
					boss.bossSubState = 3;
					boss.velocity.y = -24.0;
					boss.level.playSound("dragon_end");
				}
			case 3: // Plummet into Palanquin Ship deck!
				if (boss.position.y <= boss.groundY + 1.0) {
					boss.position.y = boss.groundY;
					boss.velocity.set(0, 0, 0);
					smashShipDeck(boss);
					boss.bossSubState = 4;
					timer.resetTime(45);
				}
			default: // Smashed -> final remove
				if (timer.expired) boss.remove();
		}
	}

	function smashShipDeck(boss:Entity):Void {
		var level = boss.level;
		boss.setBool("deckBroken", true);
		level.screenShake(30, 60);
		level.playSound("explosion");
		level.playSound("meteor_land");
		level.spawnEffect("dragon_fireball", boss.position.x, boss.position.z, {radius: 260.0});
		level.spawnEffect("cannon_blast", level.getEntityColumnX(5), level.getEntityLaneZ(2), {radius: 320.0});

		if (level.areaId == VanillaIDs.AREA_SHIP) {
			// Destroy entities & break deck grids cols 2..8 (exact RedDragon_States.SmashShip!)
			var snap = level.entities.copy();
			for (e in snap) {
				if (e == boss || e.removed) continue;
				if (e.getColumn() > 1) {
					var eid = e.definition.id.full;
					if (e.type == EntityTypes.PLANT || e.type == EntityTypes.ENEMY || e.type == EntityTypes.OBSTACLE) {
						e.die(new DeathInfo(boss, DamageEffects.EXPLOSION | DamageEffects.IGNORE_ARMOR));
						e.remove();
					} else if (eid == VanillaIDs.GRID_FIRE || eid == Ch5Ship.EFFECT_WATER_STAIN || eid == Ch5Ship.EFFECT_GOLDEN_GRID) {
						e.remove();
					}
				}
			}
			for (col in 2...level.maxColumnCount) {
				for (lane in 0...level.maxLaneCount) {
					var g = level.getGrid(col, lane);
					if (g != null) {
						g.isVoid = true;
						g.tileType = "air";
						g.extraLayers.remove("mvz2:golden_grid");
					}
				}
			}
		}
	}
}
