package mvz2.vanilla.chapters;

import mvz2.vanilla.VanillaContent;
import mvz2.vanilla.VanillaIDs;
import mvz2.vanilla.chapters.ArtifactsAndCurses.DifficultyRules;
import mvz2.vanilla.stages.AreaMechanics;
import mvz2.vanilla.stages.StageRegistry;
import pvzengine.base.NamespaceID;
import pvzengine.level.Armor.ArmorDefinition;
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
 * Complete 1:1 Haxe port of MVZ2 release-0.7 Chapter 3 (Shining Needle Castle / 辉针城):
 *
 *  1. ALL 9 Chapter 3 Contraptions (Contraptions/Chapter3 + castle_5 DiamondSpikes):
 *     - wooden_dropper (rolling wooden_ball + 30 giant balls Evoke)
 *     - spike_block (floor spikes + vehicle puncture + lane-pull Evoke)
 *     - stone_dropper (cobble / 25% boulder + 30 boulders Evoke)
 *     - stone_shield (4000 HP protector layer + explosion aura + Iron Curtain 150t Evoke)
 *     - diamond_spikes (5400 HP spike_block upgrade + 2x speed + 30 diamond_caltrop ring Evoke)
 *     - golden_apple (charms melee attacker; Evoked transforms attacker into charmed mutant_zombie; counters Wither Eat/Charge for 900 dmg + Stun)
 *     - thunder_drum (manual Trigger lawn-wide Quake knockback/lane-shift + 1800t restore; Evoke 120t 25% maxHP earthquake + Palace/Mountain bonuses)
 *     - tesla_coil (anti-air 200px electric shock + water conduction + Evoke thunder_cloud storm)
 *     - giant_bowl (produces & stores up to 3 starshards every 1800t + Evoke +1 + drops stored starshards on death)
 *
 *  2. ALL 11 Chapter 3 Enemies (Enemies/Chapter3):
 *     - mesmerizer (fires compelling_orb to charm contraptions while alive; castle_7 SeijaMesmerizer link)
 *     - berserker (fast wither skeleton; explodes 300 dmg on death)
 *     - bedserker (10000 HP countdown bomb; 1800 NEUTRAL boss-armor-bypassing explosion that stuns Wither)
 *     - dullahan + skeleton_horse + dullahan_head (mounted horse jumps contraptions unless blocked by blocksJump; drops flying low head; linked charm)
 *     - hell_chariot (1350 HP crushing vehicle; punctured by spikes; spawns anubisand on death)
 *     - anubisand + soulsand (flying summoner dropping blocking soulsand cubes every 180t)
 *     - reverse_satellite (flying castle hazard; activates level.reverseMode + orbits + explodes on crash)
 *     - seija_cursed_doll (invincible orbiting doll magnetizing/deflecting nearby projectiles around Seija)
 *
 *  3. Chapter 3 Cart:
 *     - bowl_chariot (lane-clearing cart that also fires a piercing boulder ahead on trigger)
 *
 *  4. Chapter 3 Projectiles & Effects:
 *     - wooden_ball (slope rolling + Hellfire ignition), cobble, boulder (knockback + 3 cobble shatter),
 *       diamond_caltrop (bouncing persistent piercing floor spikes), compelling_orb, seija_bullet (dark/light speed oscillation),
 *       seija_magic_bomb (arcing ground explosion), wither_skull (explosion + Hard Withered DoT),
 *       thunder_cloud, seija_camera_frame, wither_summoners.
 *
 *  5. Chapter 3 Bosses:
 *     - Seija (Mid-Boss, castle_7, HP 2552, BossResistance_Seija + Nimble Fabric counter, 10-state machine, Reverse Wave + projectile reflection, Cursed Doll, Danmaku, Camera, Hammer, GapBomb, Faint)
 *     - Wither (Final Boss, castle_11 & withers_revenge, HP 12000, Phase 1 flying 3-head skull barrage + Eat w/ GoldenApple counter + Charge w/ interrupt Stun & Wither Beam; Phase 2 ground slam + Dullahan summon + Wither Armor blocking projectiles + Summon Bedserker + 150t death explosion)
 *     - PinkWither (easter-egg ascending pink wither variant)
 */
class Ch3Castle {
	public static inline final CHAPTER_ID = "castle";

	// Extra Effect IDs (matching entities.xml)
	public static inline final EFFECT_THUNDER_CLOUD = "mvz2:thunder_cloud";
	public static inline final EFFECT_SEIJA_CAMERA_FRAME = "mvz2:seija_camera_frame";
	public static inline final EFFECT_WITHER_SUMMONERS = "mvz2:wither_summoners";

	// Shared singleton BuffDefinitions
	public static final IRON_CURTAIN_BUFF:IronCurtainBuffDef = new IronCurtainBuffDef();
	public static final WITHERED_BUFF:WitheredBuffDef = new WitheredBuffDef();
	public static final MESMERIZER_CHARM_BUFF:MesmerizerCharmBuffDef = new MesmerizerCharmBuffDef();

	// =========================================================================
	// REGISTRATION & HOOKS
	// =========================================================================

	/**
	 * Registers all Chapter 3 (Castle) content into VanillaContent.chapterHooks,
	 * and optionally attaches explicit boss spawn hooks to a StageRegistry instance.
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

	/** Explicitly registers Seija, Wither, and PinkWither spawn hooks on a StageRegistry instance. */
	public static function registerBossHooks(registry:StageRegistry):Void {
		if (registry == null) return;
		registry.registerBossSpawnHook(VanillaIDs.STAGE_CASTLE_7, (level, _spec) -> spawnSeija(level));
		registry.registerBossSpawnHook(VanillaIDs.SEIJA, (level, _spec) -> spawnSeija(level));
		registry.registerBossSpawnHook(VanillaIDs.STAGE_CASTLE_11, (level, spec) -> spawnWither(level, spec != null && spec.isBossRevenge));
		registry.registerBossSpawnHook(VanillaIDs.STAGE_WITHERS_REVENGE, (level, _spec) -> spawnWither(level, true));
		registry.registerBossSpawnHook(VanillaIDs.WITHER, (level, spec) -> spawnWither(level, spec != null && spec.isBossRevenge));
		registry.registerBossSpawnHook(VanillaIDs.PINK_WITHER, (level, _spec) -> spawnPinkWither(level));
	}

	/** Registers all Chapter 3 armors (fallback), contraptions, projectiles, effects, enemies, cart, and bosses on LevelEngine. */
	public static function registerEntities(engine:LevelEngine):Void {
		ensureFallbackArmors(engine);
		registerContraptions(engine);
		registerProjectilesAndEffects(engine);
		registerEnemies(engine);
		registerCart(engine);
		registerBosses(engine);
	}

	static function ensureFallbackArmors(engine:LevelEngine):Void {
		ensureArmor(engine, VanillaIDs.MESMERIZER_CROWN, 100.0, "mvz2:metal");
		ensureArmor(engine, VanillaIDs.BERSERKER_HELMET, 100.0, "mvz2:stone");
		ensureArmor(engine, VanillaIDs.BEDSERKER_HELMET, 10000.0, "mvz2:stone");
	}

	static function ensureArmor(engine:LevelEngine, id:String, hp:Float, shell:String):Void {
		if (engine.getArmorDefinition(id) != null) return;
		var a = new ArmorDefinition(NamespaceID.parse(id), NamespaceID.parse("mvz2:helmet"));
		a.properties.set("mvz2:maxHealth", hp);
		a.properties.set("mvz2:shell", NamespaceID.parse(shell));
		engine.registerArmorDef(a);
	}

	static function setPropIfMissing(def:EntityDefinition, key:String, val:Dynamic):Void {
		if (!def.properties.hasOwn(key)) {
			def.properties.set(key, val);
		}
	}

	static function stripBehaviour(def:EntityDefinition, behId:String):Void {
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

	static function ensureBehaviourIdFirst(engine:LevelEngine, def:EntityDefinition, behId:String):Void {
		var b = engine.behaviourDefs.get(behId);
		if (b == null) return;
		var hasId = false;
		for (bid in def.behaviourIds) {
			if (bid.full == behId) {
				hasId = true;
				break;
			}
		}
		if (!hasId) def.behaviourIds.unshift(b.id);
		if (def.behaviours.indexOf(b) < 0) def.behaviours.unshift(b);
	}

	static function registerContraptions(engine:LevelEngine):Void {
		// 1. Wooden Dropper
		var d = VanillaContent.registerContraption(engine, VanillaIDs.WOODEN_DROPPER, new WoodenDropperBehaviour(), {
			cost: 100,
			maxHealth: 300.0,
			damage: 20.0,
			rechargeId: VanillaIDs.RECHARGE_SHORT
		});
		setPropIfMissing(d, "mvz2:projectileId", NamespaceID.parse(VanillaIDs.WOODEN_BALL));
		setPropIfMissing(d, "mvz2:shootSound", NamespaceID.parse("mvz2:click"));
		setPropIfMissing(d, "mvz2:shell", NamespaceID.parse("mvz2:wood"));
		setPropIfMissing(d, "mvz2:placeSound", NamespaceID.parse("mvz2:wood"));
		setPropIfMissing(d, "mvz2:deathSound", NamespaceID.parse("mvz2:wood"));
		setPropIfMissing(d, "mvz2:shotOffset", new Vec3(25, 3, 0));
		setPropIfMissing(d, "mvz2:shotVelocity", new Vec3(10, 0, 0));
		setPropIfMissing(d, "mvz2:size", new Vec3(32, 32, 32));
		setPropIfMissing(d, "mvz2:gravity", 1.0);

		// 2. Spike Block
		d = VanillaContent.registerContraption(engine, VanillaIDs.SPIKE_BLOCK, new SpikeBlockBehaviour(), {
			cost: 75,
			maxHealth: 300.0,
			damage: 20.0,
			rechargeId: VanillaIDs.RECHARGE_SHORT,
			placement: "mvz2:pad",
			gridLayers: [LawnGrid.LAYER_CARRIER, LawnGrid.LAYER_MAIN]
		});
		setPropIfMissing(d, "mvz2:canDeactive", false);
		setPropIfMissing(d, "mvz2:isFloor", true);
		setPropIfMissing(d, "mvz2:shell", NamespaceID.parse("mvz2:metal"));
		setPropIfMissing(d, "mvz2:size", new Vec3(64, 16, 64));
		setPropIfMissing(d, "mvz2:vehicleInteraction", 3);
		setPropIfMissing(d, "mvz2:takenCrushDamage", 10000000.0);
		setPropIfMissing(d, "mvz2:gravity", 1.0);

		// 3. Stone Dropper
		d = VanillaContent.registerContraption(engine, VanillaIDs.STONE_DROPPER, new StoneDropperBehaviour(), {
			cost: 100,
			maxHealth: 300.0,
			damage: 10.0,
			rechargeId: VanillaIDs.RECHARGE_SHORT
		});
		setPropIfMissing(d, "mvz2:projectileId", NamespaceID.parse(VanillaIDs.COBBLE));
		setPropIfMissing(d, "mvz2:shootSound", NamespaceID.parse("mvz2:click"));
		setPropIfMissing(d, "mvz2:shotOffset", new Vec3(25, 3, 0));
		setPropIfMissing(d, "mvz2:shotVelocity", new Vec3(10, 0, 0));
		setPropIfMissing(d, "mvz2:size", new Vec3(32, 32, 32));
		setPropIfMissing(d, "mvz2:gravity", 1.0);

		// 4. Stone Shield (Protector Layer)
		d = VanillaContent.registerContraption(engine, VanillaIDs.STONE_SHIELD, new StoneShieldBehaviour(), {
			cost: 125,
			maxHealth: 4000.0,
			rechargeId: VanillaIDs.RECHARGE_LONG,
			gridLayers: [LawnGrid.LAYER_PROTECTOR]
		});
		setPropIfMissing(d, "mvz2:canDeactive", false);
		setPropIfMissing(d, "mvz2:defensive", true);
		setPropIfMissing(d, "mvz2:size", new Vec3(80, 40, 64));
		setPropIfMissing(d, "mvz2:gravity", 1.0);

		// 5. Diamond Spikes (Castle 5 Upgrade from Spike Block)
		d = VanillaContent.registerContraption(engine, VanillaIDs.DIAMOND_SPIKES, new Ch3DiamondSpikesBehaviour(), {
			cost: 125,
			maxHealth: 5400.0,
			damage: 20.0,
			rechargeId: VanillaIDs.RECHARGE_VERY_LONG,
			placement: "mvz2:upgrade",
			upgradeFrom: VanillaIDs.SPIKE_BLOCK,
			gridLayers: [LawnGrid.LAYER_CARRIER, LawnGrid.LAYER_MAIN]
		});
		setPropIfMissing(d, "mvz2:canDeactive", false);
		setPropIfMissing(d, "mvz2:isFloor", true);
		setPropIfMissing(d, "mvz2:shell", NamespaceID.parse("mvz2:diamond"));
		setPropIfMissing(d, "mvz2:size", new Vec3(64, 16, 64));
		setPropIfMissing(d, "mvz2:takenCrushDamage", 600.0);
		setPropIfMissing(d, "mvz2:vehicleInteraction", 1);
		setPropIfMissing(d, "mvz2:gravity", 1.0);

		// 6. Golden Apple
		d = VanillaContent.registerContraption(engine, VanillaIDs.GOLDEN_APPLE, new GoldenAppleBehaviour(), {
			cost: 75,
			maxHealth: 300.0,
			rechargeId: VanillaIDs.RECHARGE_LONG
		});
		setPropIfMissing(d, "mvz2:nocturnal", true);
		setPropIfMissing(d, "mvz2:canDeactive", false);
		setPropIfMissing(d, "mvz2:loyal", true);
		setPropIfMissing(d, "mvz2:shell", NamespaceID.parse("mvz2:metal"));
		setPropIfMissing(d, "mvz2:size", new Vec3(48, 48, 48));
		setPropIfMissing(d, "mvz2:gravity", 1.0);

		// 7. Thunder Drum (Triggerable!)
		d = VanillaContent.registerContraption(engine, VanillaIDs.THUNDER_DRUM, new ThunderDrumBehaviour(), {
			cost: 150,
			maxHealth: 300.0,
			rechargeId: VanillaIDs.RECHARGE_LONG,
			isTriggerable: true,
			onTrigger: ThunderDrumBehaviour.handleTrigger
		});
		setPropIfMissing(d, "mvz2:canDeactive", false);
		setPropIfMissing(d, "mvz2:loyal", true);
		setPropIfMissing(d, "mvz2:shell", NamespaceID.parse("mvz2:wood"));
		setPropIfMissing(d, "mvz2:size", new Vec3(48, 48, 48));
		setPropIfMissing(d, "mvz2:gravity", 1.0);

		// 8. Tesla Coil
		d = VanillaContent.registerContraption(engine, VanillaIDs.TESLA_COIL, new TeslaCoilBehaviour(), {
			cost: 200,
			maxHealth: 300.0,
			damage: 60.0,
			rechargeId: VanillaIDs.RECHARGE_SHORT
		});
		setPropIfMissing(d, "mvz2:range", 200.0);
		setPropIfMissing(d, "mvz2:blocksJump", true);
		setPropIfMissing(d, "mvz2:shell", NamespaceID.parse("mvz2:metal"));
		setPropIfMissing(d, "mvz2:isLightSource", true);
		setPropIfMissing(d, "mvz2:lightRange", new Vec3(80, 120, 80));
		setPropIfMissing(d, "mvz2:size", new Vec3(36, 100, 36));
		setPropIfMissing(d, "mvz2:gravity", 1.0);

		// 9. Giant Bowl
		d = VanillaContent.registerContraption(engine, VanillaIDs.GIANT_BOWL, new GiantBowlBehaviour(), {
			cost: 150,
			maxHealth: 300.0,
			rechargeId: VanillaIDs.RECHARGE_LONG
		});
		setPropIfMissing(d, "mvz2:canDeactive", false);
		setPropIfMissing(d, "mvz2:loyal", true);
		setPropIfMissing(d, "mvz2:deathSound", NamespaceID.parse("mvz2:pot_break"));
		setPropIfMissing(d, "mvz2:size", new Vec3(60, 40, 60));
		setPropIfMissing(d, "mvz2:gravity", 1.0);
	}

	static function registerProjectilesAndEffects(engine:LevelEngine):Void {
		// Wooden Ball
		var d = VanillaContent.registerProjectile(engine, VanillaIDs.WOODEN_BALL, new WoodenBallBehaviour(), {
			damage: 20.0,
			gravity: 1.0,
			maxTimeout: 900,
			includeCommonBehaviour: false
		});
		stripBehaviour(d, "mvz2:projectile_common");
		setPropIfMissing(d, "mvz2:rolls", true);
		setPropIfMissing(d, "mvz2:killOnGround", false);
		setPropIfMissing(d, "mvz2:size", new Vec3(24, 24, 24));

		// Cobble
		d = VanillaContent.registerProjectile(engine, VanillaIDs.COBBLE, new CobbleBehaviour(), {
			damage: 10.0,
			gravity: 1.0,
			maxTimeout: 900,
			includeCommonBehaviour: false
		});
		stripBehaviour(d, "mvz2:projectile_common");
		setPropIfMissing(d, "mvz2:rolls", true);
		setPropIfMissing(d, "mvz2:killOnGround", false);
		setPropIfMissing(d, "mvz2:size", new Vec3(12, 12, 12));

		// Boulder
		d = VanillaContent.registerProjectile(engine, VanillaIDs.BOULDER, new BoulderBehaviour(), {
			damage: 20.0,
			gravity: 1.0,
			maxTimeout: 900,
			includeCommonBehaviour: false
		});
		stripBehaviour(d, "mvz2:projectile_common");
		setPropIfMissing(d, "mvz2:rolls", true);
		setPropIfMissing(d, "mvz2:killOnGround", false);
		setPropIfMissing(d, "mvz2:size", new Vec3(48, 48, 48));

		// Diamond Caltrop
		d = VanillaContent.registerProjectile(engine, VanillaIDs.DIAMOND_CALTROP, new DiamondCaltropBehaviour(), {
			damage: 100.0,
			gravity: 1.0,
			maxTimeout: 900,
			includeCommonBehaviour: false
		});
		stripBehaviour(d, "mvz2:projectile_common");
		setPropIfMissing(d, "mvz2:friction", 0.1);
		setPropIfMissing(d, "mvz2:piercing", true);
		setPropIfMissing(d, "mvz2:killOnGround", false);
		setPropIfMissing(d, "mvz2:size", new Vec3(16, 16, 16));

		// Compelling Orb (Mesmerizer)
		d = VanillaContent.registerProjectile(engine, VanillaIDs.COMPELLING_ORB, new CompellingOrbBehaviour(), {
			damage: 0.0,
			gravity: 0.0,
			maxTimeout: 900,
			includeCommonBehaviour: false
		});
		stripBehaviour(d, "mvz2:projectile_common");
		setPropIfMissing(d, "mvz2:size", new Vec3(24, 24, 24));
		setPropIfMissing(d, "mvz2:isLightSource", true);
		setPropIfMissing(d, "mvz2:lightRange", new Vec3(40, 40, 40));

		// Seija Bullet (Danmaku)
		d = VanillaContent.registerProjectile(engine, VanillaIDs.SEIJA_BULLET, new SeijaBulletBehaviour(), {
			damage: 50.0,
			gravity: 0.0,
			maxTimeout: 900,
			includeCommonBehaviour: false
		});
		stripBehaviour(d, "mvz2:projectile_common");
		setPropIfMissing(d, "mvz2:size", new Vec3(28, 16, 16));

		// Seija Magic Bomb
		d = VanillaContent.registerProjectile(engine, VanillaIDs.SEIJA_MAGIC_BOMB, new SeijaMagicBombBehaviour(), {
			damage: 100.0,
			gravity: 1.0,
			maxTimeout: 900,
			includeCommonBehaviour: false
		});
		stripBehaviour(d, "mvz2:projectile_common");
		setPropIfMissing(d, "mvz2:range", 120.0);
		setPropIfMissing(d, "mvz2:noHitEntities", true);
		setPropIfMissing(d, "mvz2:size", new Vec3(48, 48, 48));

		// Wither Skull
		d = VanillaContent.registerProjectile(engine, VanillaIDs.WITHER_SKULL, new WitherSkullBehaviour(), {
			damage: 75.0,
			gravity: 0.0,
			maxTimeout: 900,
			includeCommonBehaviour: false
		});
		stripBehaviour(d, "mvz2:projectile_common");
		setPropIfMissing(d, "mvz2:range", 40.0);
		setPropIfMissing(d, "mvz2:size", new Vec3(24, 24, 24));

		// Effect Entity: Thunder Cloud (Tesla Coil Evoke)
		var tcDef = ensureEffectDef(engine, EFFECT_THUNDER_CLOUD);
		var tcBeh = new ThunderCloudBehaviour();
		engine.registerBehaviour(tcBeh);
		attachEffectBehaviour(tcDef, tcBeh);
		setPropIfMissing(tcDef, "mvz2:maxTimeout", 150);
		setPropIfMissing(tcDef, "mvz2:damage", 100.0);
		setPropIfMissing(tcDef, "mvz2:size", new Vec3(400, 40, 400));

		// Effect Entity: Seija Camera Frame
		var scfDef = ensureEffectDef(engine, EFFECT_SEIJA_CAMERA_FRAME);
		var scfBeh = new SeijaCameraFrameBehaviour();
		engine.registerBehaviour(scfBeh);
		attachEffectBehaviour(scfDef, scfBeh);
		setPropIfMissing(scfDef, "mvz2:maxTimeout", 45);
		setPropIfMissing(scfDef, "mvz2:friction", 0.15);
		setPropIfMissing(scfDef, "mvz2:size", new Vec3(160, 800, 240));

		// Effect Entity: Wither Summoners
		var wsDef = ensureEffectDef(engine, EFFECT_WITHER_SUMMONERS);
		var wsBeh = new WitherSummonersBehaviour();
		engine.registerBehaviour(wsBeh);
		attachEffectBehaviour(wsDef, wsBeh);
		setPropIfMissing(wsDef, "mvz2:maxTimeout", 105);
	}

	static function ensureEffectDef(engine:LevelEngine, id:String):EntityDefinition {
		var def = engine.getEntityDefinition(id);
		if (def == null) {
			def = new EntityDefinition(NamespaceID.parse(id), EntityTypes.EFFECT);
			engine.registerEntityDef(def);
		}
		return def;
	}

	static function attachEffectBehaviour(def:EntityDefinition, beh:EntityBehaviour):Void {
		var hasId = false;
		for (bid in def.behaviourIds) {
			if (bid.full == beh.id.full) {
				hasId = true;
				break;
			}
		}
		if (!hasId) def.behaviourIds.push(beh.id);
		if (def.behaviours.indexOf(beh) < 0) def.behaviours.push(beh);
	}

	static function registerCh3Enemy(
		engine:LevelEngine,
		id:String,
		beh:EntityBehaviour,
		spec:EnemyRegistration,
		useEnemyCommon:Bool
	):EntityDefinition {
		spec.includeCoreBehaviour = false;
		var def = VanillaContent.registerEnemy(engine, id, beh, spec);
		if (useEnemyCommon) {
			ensureBehaviourIdFirst(engine, def, "mvz2:enemy_common");
		} else {
			stripBehaviour(def, "mvz2:enemy_common");
		}
		return def;
	}

	static function registerEnemies(engine:LevelEngine):Void {
		// 1. Mesmerizer
		var d = registerCh3Enemy(engine, VanillaIDs.MESMERIZER, new MesmerizerBehaviour(), {
			maxHealth: 200.0,
			damage: 100.0,
			speed: 1.0,
			startingArmor: VanillaIDs.MESMERIZER_CROWN,
			shell: "mvz2:wither_bone"
		}, true);
		setPropIfMissing(d, "mvz2:projectileId", NamespaceID.parse(VanillaIDs.COMPELLING_ORB));
		setPropIfMissing(d, "mvz2:shotOffset", new Vec3(30, 96, 0));
		setPropIfMissing(d, "mvz2:size", new Vec3(38, 103, 38));
		setPropIfMissing(d, "mvz2:deathSound", NamespaceID.parse("mvz2:wither_skeleton_death"));
		setPropIfMissing(d, "mvz2:gravity", 1.0);

		// 2. Berserker
		d = registerCh3Enemy(engine, VanillaIDs.BERSERKER, new BerserkerBehaviour(), {
			maxHealth: 200.0,
			damage: 100.0,
			speed: 2.0,
			startingArmor: VanillaIDs.BERSERKER_HELMET,
			shell: "mvz2:wither_bone"
		}, true);
		setPropIfMissing(d, "mvz2:dynamite", true);
		setPropIfMissing(d, "mvz2:range", 80.0);
		setPropIfMissing(d, "mvz2:size", new Vec3(38, 103, 38));
		setPropIfMissing(d, "mvz2:deathSound", NamespaceID.parse("mvz2:wither_skeleton_death"));
		setPropIfMissing(d, "mvz2:gravity", 1.0);

		// 3. Bedserker (no melee, self-exploding 10000 HP neutral nuke)
		d = registerCh3Enemy(engine, VanillaIDs.BEDSERKER, new BedserkerBehaviour(), {
			maxHealth: 10000.0,
			damage: 100.0,
			speed: 2.0,
			startingArmor: VanillaIDs.BEDSERKER_HELMET,
			shell: "mvz2:wither_bone"
		}, false);
		setPropIfMissing(d, "mvz2:dynamite", true);
		setPropIfMissing(d, "mvz2:range", 80.0);
		setPropIfMissing(d, "mvz2:size", new Vec3(38, 103, 38));
		setPropIfMissing(d, "mvz2:deathSound", NamespaceID.parse("mvz2:wither_skeleton_death"));
		setPropIfMissing(d, "mvz2:gravity", 1.0);

		// 4. Dullahan
		d = registerCh3Enemy(engine, VanillaIDs.DULLAHAN, new DullahanBehaviour(), {
			maxHealth: 300.0,
			damage: 100.0,
			speed: 1.0,
			shell: "mvz2:wither_bone"
		}, true);
		setPropIfMissing(d, "mvz2:size", new Vec3(38, 77, 38));
		setPropIfMissing(d, "mvz2:deathSound", NamespaceID.parse("mvz2:wither_skeleton_death"));
		setPropIfMissing(d, "mvz2:gravity", 1.0);

		// 5. Skeleton Horse
		d = registerCh3Enemy(engine, VanillaIDs.SKELETON_HORSE, new SkeletonHorseBehaviour(), {
			maxHealth: 400.0,
			damage: 100.0,
			speed: 1.0,
			shell: "mvz2:bone"
		}, true);
		setPropIfMissing(d, "mvz2:size", new Vec3(56, 50, 40));
		setPropIfMissing(d, "mvz2:passengerOffset", new Vec3(10, 20, -1));
		setPropIfMissing(d, "mvz2:deathSound", NamespaceID.parse("mvz2:skeleton_horse_death"));
		setPropIfMissing(d, "mvz2:gravity", 1.0);

		// 6. Dullahan Head
		d = registerCh3Enemy(engine, VanillaIDs.DULLAHAN_HEAD, new DullahanHeadBehaviour(), {
			maxHealth: 200.0,
			damage: 100.0,
			speed: 2.0,
			shell: "mvz2:wither_bone",
			isFlying: true
		}, true);
		setPropIfMissing(d, "mvz2:mass", -1.0);
		setPropIfMissing(d, "mvz2:size", new Vec3(38, 26, 38));
		setPropIfMissing(d, "mvz2:deathSound", NamespaceID.parse("mvz2:wither_skeleton_death"));

		// 7. Hell Chariot (crushes contraptions, punctured by spikes, spawns Anubisand on death)
		d = registerCh3Enemy(engine, VanillaIDs.HELL_CHARIOT, new HellChariotBehaviour(), {
			maxHealth: 1350.0,
			damage: 100.0,
			speed: 1.0,
			shell: "mvz2:stone"
		}, false);
		setPropIfMissing(d, "mvz2:mass", 2.0);
		setPropIfMissing(d, "mvz2:canDeactive", false);
		setPropIfMissing(d, "mvz2:immune_slowing", true);
		setPropIfMissing(d, "mvz2:undead", false);
		setPropIfMissing(d, "mvz2:vehicleInteraction", 2);
		setPropIfMissing(d, "mvz2:size", new Vec3(130, 70, 40));
		setPropIfMissing(d, "mvz2:deathSound", NamespaceID.parse("mvz2:large_explosion"));
		setPropIfMissing(d, "mvz2:gravity", 1.0);

		// 8. Anubisand (flying summoner, no melee)
		d = registerCh3Enemy(engine, VanillaIDs.ANUBISAND, new AnubisandBehaviour(), {
			maxHealth: 200.0,
			damage: 100.0,
			speed: 1.0,
			shell: "mvz2:wither_bone",
			isFlying: true
		}, false);
		setPropIfMissing(d, "mvz2:flying_enemy", true);
		setPropIfMissing(d, "mvz2:size", new Vec3(38, 103, 38));
		setPropIfMissing(d, "mvz2:deathSound", NamespaceID.parse("mvz2:wither_skeleton_death"));

		// 9. Soulsand (stationary blocking cube, 1800t timeout)
		d = registerCh3Enemy(engine, VanillaIDs.SOULSAND, new SoulsandBehaviour(), {
			maxHealth: 300.0,
			speed: 0.0,
			shell: "mvz2:sand"
		}, false);
		setPropIfMissing(d, "mvz2:harmless", true);
		setPropIfMissing(d, "mvz2:notActiveEnemy", true);
		setPropIfMissing(d, "mvz2:loyal", true);
		setPropIfMissing(d, "mvz2:canDeactive", false);
		setPropIfMissing(d, "mvz2:maxTimeout", 1800);
		setPropIfMissing(d, "mvz2:size", new Vec3(48, 48, 48));
		setPropIfMissing(d, "mvz2:deathSound", NamespaceID.parse("mvz2:soul_sand_break"));
		setPropIfMissing(d, "mvz2:gravity", 1.0);

		// 10. Reverse Satellite (Castle huge-wave flying hazard)
		d = registerCh3Enemy(engine, VanillaIDs.REVERSE_SATELLITE, new ReverseSatelliteBehaviour(), {
			maxHealth: 200.0,
			damage: 150.0,
			speed: 1.0,
			shell: "mvz2:metal",
			isFlying: true
		}, false);
		setPropIfMissing(d, "mvz2:harmless", true);
		setPropIfMissing(d, "mvz2:notActiveEnemy", true);
		setPropIfMissing(d, "mvz2:undead", false);
		setPropIfMissing(d, "mvz2:loyal", true);
		setPropIfMissing(d, "mvz2:flying_enemy", true);
		setPropIfMissing(d, "mvz2:range", 40.0);
		setPropIfMissing(d, "mvz2:size", new Vec3(20, 64, 20));
		setPropIfMissing(d, "mvz2:deathSound", NamespaceID.parse("mvz2:power_off"));
		setPropIfMissing(d, "mvz2:gravity", 1.0);

		// 11. Seija Cursed Doll (orbiting invincible projectile magnet)
		d = registerCh3Enemy(engine, VanillaIDs.SEIJA_CURSED_DOLL, new SeijaCursedDollBehaviour(), {
			maxHealth: 9999.0,
			speed: 0.0,
			shell: "mvz2:normal",
			isFlying: true
		}, false);
		setPropIfMissing(d, "mvz2:harmless", true);
		setPropIfMissing(d, "mvz2:notActiveEnemy", true);
		setPropIfMissing(d, "mvz2:loyal", true);
		setPropIfMissing(d, "mvz2:canDeactive", false);
		setPropIfMissing(d, "mvz2:invincible", true);
		setPropIfMissing(d, "mvz2:size", new Vec3(24, 32, 24));
	}

	static function registerCart(engine:LevelEngine):Void {
		var d = VanillaContent.registerCart(engine, VanillaIDs.BOWL_CHARIOT, new BowlChariotBehaviour(), {
			speed: 16.0,
			includeCommonBehaviour: true
		});
		setPropIfMissing(d, "mvz2:size", new Vec3(56, 32, 56));
		setPropIfMissing(d, "mvz2:gravity", 1.0);
	}

	static function registerBosses(engine:LevelEngine):Void {
		// 1. Mid-Boss: Seija (HP 2552, BossResistance_Seija, theme "seija", BGM "seija")
		var d = VanillaContent.registerBoss(engine, VanillaIDs.SEIJA, new SeijaBehaviour(), {
			maxHealth: 2552.0,
			hpTheme: "seija",
			bgmTrack: VanillaIDs.BGM_SEIJA,
			bgmPhase2Track: VanillaIDs.BGM_SEIJA,
			shell: "mvz2:flesh"
		});
		setPropIfMissing(d, "mvz2:damage", 100.0);
		setPropIfMissing(d, "mvz2:gravity", 1.0);
		setPropIfMissing(d, "mvz2:friction", 0.15);
		setPropIfMissing(d, "mvz2:size", new Vec3(30, 88, 30));

		// 2. Final Boss: Wither (HP 12000, theme "wither", BGM "wither_boss")
		d = VanillaContent.registerBoss(engine, VanillaIDs.WITHER, new WitherBehaviour(), {
			maxHealth: 12000.0,
			hpTheme: "wither",
			bgmTrack: VanillaIDs.BGM_WITHER_BOSS,
			bgmPhase2Track: VanillaIDs.BGM_WITHER_BOSS,
			shell: "mvz2:wither_bone"
		});
		setPropIfMissing(d, "mvz2:undead", true);
		setPropIfMissing(d, "mvz2:damage", 100.0);
		setPropIfMissing(d, "mvz2:gravity", 0.0);
		setPropIfMissing(d, "mvz2:isFlying", true);
		setPropIfMissing(d, "mvz2:size", new Vec3(64, 160, 64));

		// 3. Variant Boss: Pink Wither
		d = VanillaContent.registerBoss(engine, VanillaIDs.PINK_WITHER, new PinkWitherBehaviour(), {
			maxHealth: 12000.0,
			hpTheme: "wither",
			bgmTrack: VanillaIDs.BGM_WITHER_BOSS,
			shell: "mvz2:wither_bone"
		});
		setPropIfMissing(d, "mvz2:undead", true);
		setPropIfMissing(d, "mvz2:invincible", true);
		setPropIfMissing(d, "mvz2:invisible", true);
		setPropIfMissing(d, "mvz2:gravity", 0.0);
		setPropIfMissing(d, "mvz2:isFlying", true);
		setPropIfMissing(d, "mvz2:size", new Vec3(64, 160, 64));
	}

	// =========================================================================
	// STAGE LIFECYCLE & BOSS SPAWN HOOKS
	// =========================================================================

	public static function onStageStart(level:LevelEngine, stageId:String):Void {
		if (stageId == VanillaIDs.STAGE_CASTLE_7 || stageId == VanillaIDs.STAGE_CASTLE_11 || stageId == VanillaIDs.STAGE_WITHERS_REVENGE) {
			level.reverseMode = false;
		}
	}

	public static function onStageUpdate(level:LevelEngine, stageId:String):Void {
		// Maintain level.reverseMode cleanly from active ReverseSatellites or Seija reverse waves
		var anyReverseSource = false;
		for (e in level.entities) {
			if (e.removed || e.isDead) continue;
			if (e.definition.id.full == VanillaIDs.REVERSE_SATELLITE) {
				anyReverseSource = true;
				break;
			}
			if (e.definition.id.full == VanillaIDs.SEIJA && e.getNum("reverseWaveTicks", 0.0) > 0.0) {
				anyReverseSource = true;
				break;
			}
		}
		if (level.reverseMode && !anyReverseSource) {
			level.reverseMode = false;
		}
	}

	public static function onBossSpawn(level:LevelEngine, stageId:String):Null<Entity> {
		if (stageId == VanillaIDs.STAGE_CASTLE_7 || stageId == VanillaIDs.SEIJA) {
			return spawnSeija(level);
		}
		if (stageId == VanillaIDs.STAGE_CASTLE_11 || stageId == VanillaIDs.WITHER) {
			return spawnWither(level, false);
		}
		if (stageId == VanillaIDs.STAGE_WITHERS_REVENGE) {
			return spawnWither(level, true);
		}
		if (stageId == VanillaIDs.PINK_WITHER) {
			return spawnPinkWither(level);
		}
		return null;
	}

	/** Spawns Mid-Boss Seija at the right border middle lane with Frontflip entry, HP bar theme "seija", and BGM "seija". */
	public static function spawnSeija(level:LevelEngine):Null<Entity> {
		if (level == null || level.getEntityDefinition(VanillaIDs.SEIJA) == null) return null;
		var x = level.area != null ? level.area.enemySpawnX - 30.0 : 1050.0;
		var midLane = Std.int(Math.floor(level.maxLaneCount * 0.5));
		var z = level.getEntityLaneZ(midLane);
		var y = level.getGroundY(x, z);
		var boss = level.spawn(VanillaIDs.SEIJA, new Vec3(x, y, z));
		if (boss != null) {
			SeijaBehaviour.startState(boss, SeijaBehaviour.STATE_FRONTFLIP);
			level.bossBarActive = true;
			level.activeBossId = VanillaIDs.SEIJA;
			level.bossHpTheme = "seija";
			level.bgmOverride = VanillaIDs.BGM_SEIJA;
			level.notifyBossHpChanged(boss);
		}
		return boss;
	}

	/** Spawns Final Boss Wither at center lawn height 80 with Appear state, HP bar theme "wither", and BGM "wither_boss". */
	public static function spawnWither(level:LevelEngine, isBossRevenge:Bool = false):Null<Entity> {
		if (level == null || level.getEntityDefinition(VanillaIDs.WITHER) == null) return null;
		var col = Std.int(Math.floor(level.maxColumnCount * 0.5));
		var lane = Std.int(Math.floor(level.maxLaneCount * 0.5));
		var x = level.getEntityColumnX(col);
		var z = level.getEntityLaneZ(lane);
		var y = level.getGroundY(x, z) + WitherBehaviour.FLY_HEIGHT;
		var boss = level.spawn(VanillaIDs.WITHER, new Vec3(x, y, z));
		if (boss != null) {
			boss.setBool("isBossRevenge", isBossRevenge);
			WitherBehaviour.appear(boss);
			level.bossBarActive = true;
			level.activeBossId = VanillaIDs.WITHER;
			level.bossHpTheme = "wither";
			level.bgmOverride = VanillaIDs.BGM_WITHER_BOSS;
			level.screenShake(30, 30);
			level.spawnEffect("wither_explosion", x, z, {radius: 96.0});
			level.notifyBossHpChanged(boss);
		}
		return boss;
	}

	/** Spawns the ascending PinkWither easter-egg boss variant. */
	public static function spawnPinkWither(level:LevelEngine):Null<Entity> {
		if (level == null || level.getEntityDefinition(VanillaIDs.PINK_WITHER) == null) return null;
		var col = Std.int(Math.floor(level.maxColumnCount * 0.5));
		var lane = Std.int(Math.floor(level.maxLaneCount * 0.5));
		var x = level.getEntityColumnX(col);
		var z = level.getEntityLaneZ(lane);
		var y = level.getGroundY(x, z) + 80.0;
		var pw = level.spawn(VanillaIDs.PINK_WITHER, new Vec3(x, y, z));
		if (pw != null) {
			level.playSound("wither_cry");
			level.spawnEffect("heal_plus", x, z, {color: 0xFF88CC, radius: 56.0});
		}
		return pw;
	}

	// =========================================================================
	// SHARED COMBAT, SLOPE & BUFF HELPERS
	// =========================================================================

	/** Exact ProjectileCommonBehaviour.RollUpdate: accelerates rolling balls down Castle slopes! */
	public static function applySlopeRoll(proj:Entity):Void {
		var gravity = proj.getModFloat("mvz2:gravity", 0.0);
		if (gravity <= 0.0) return;
		var groundY = proj.groundY;
		if (proj.position.y > groundY + 0.5) return;

		var level = proj.level;
		var x = proj.position.x;
		var z = proj.position.z;
		var addX = 0.0;
		var addZ = 0.0;
		for (i in 0...8) {
			var rad = i * (Math.PI / 4.0);
			var dirX = Math.cos(rad);
			var dirZ = -Math.sin(rad);
			var relY = level.getGroundY(x + dirX, z + dirZ) - groundY;
			if (Math.abs(relY) > 0.0001) {
				var slope = Math.atan2(relY, 1.0);
				var horiSpeed = gravity * Math.sin(slope) * Math.cos(slope);
				addX -= dirX * horiSpeed;
				addZ -= dirZ * horiSpeed;
			}
		}
		proj.velocity.x += addX;
		proj.velocity.z += addZ;
	}

	/** Checks if a friendly contraption is protected from explosions by a StoneShield on its grid. */
	public static function isProtectedByStoneShield(target:Entity):Bool {
		if (target == null || target.type != EntityTypes.PLANT) return false;
		if (target.definition.id.full == VanillaIDs.STONE_SHIELD) return false;
		if (target.getBool("stoneShieldProtected", false)) return true;
		var grid = target.occupiedGrid;
		if (grid != null) {
			var prot = grid.getEntity(LawnGrid.LAYER_PROTECTOR);
			if (prot != null && !prot.removed && !prot.isDead && prot.definition.id.full == VanillaIDs.STONE_SHIELD && prot.isFriendly(target)) {
				return true;
			}
		}
		return false;
	}

	/** Returns MVZ2 knockback multiplier scaled by entity mass (higher mass = stronger resistance). */
	public static function getKnockbackMult(target:Entity, strong:Bool = false):Float {
		var mass = target.properties.getFloat("mvz2:mass", 0.0);
		if (mass >= 3.0) return 0.0;
		if (mass >= 2.0) return strong ? 0.25 : 0.1;
		if (mass >= 1.0) return strong ? 0.5 : 0.35;
		if (mass <= -1.0) return 1.5;
		return 1.0;
	}

	/** Deals spherical/XZ AoE explosion damage respecting StoneShield protection and neutral faction (-1). */
	public static function explodeArea(
		level:LevelEngine,
		center:Vec3,
		radius:Float,
		faction:Int,
		damage:Float,
		effects:Int,
		?source:Entity
	):Array<Entity> {
		var hitTargets:Array<Entity> = [];
		var eff = effects | DamageEffects.EXPLOSION;
		for (other in level.entities.copy()) {
			if (other.removed || other.isDead || other.isInvincible) continue;
			if (other == source) continue;
			var validType = (other.type == EntityTypes.PLANT || other.type == EntityTypes.ENEMY || other.type == EntityTypes.BOSS || other.type == EntityTypes.OBSTACLE);
			if (!validType) continue;
			if (faction >= 0 && other.faction == faction) continue;
			if (isProtectedByStoneShield(other)) continue;
			if (center.distXZ(other.position) <= radius + Math.max(other.size.x, other.size.z) * 0.5) {
				level.damageEntity(other, damage, eff, source);
				hitTargets.push(other);
			}
		}
		return hitTargets;
	}

	public static function applyIronCurtain(target:Entity, duration:Int = 150):Void {
		if (target == null || target.removed || target.isDead) return;
		for (b in target.buffs) {
			if (b.definition == IRON_CURTAIN_BUFF) {
				b.remainingTicks = duration;
				target.isInvincible = true;
				target.setBool("ironCurtain", true);
				return;
			}
		}
		target.isInvincible = true;
		target.setBool("ironCurtain", true);
		target.addBuff(new Buff(IRON_CURTAIN_BUFF, duration));
	}

	public static function applyWithered(target:Entity, duration:Int = 900):Void {
		if (target == null || target.removed || target.isDead) return;
		if (target.properties.getBool("mvz2:undead", false)) return;
		for (b in target.buffs) {
			if (b.definition == WITHERED_BUFF) {
				b.remainingTicks = duration;
				target.setBool("withered", true);
				return;
			}
		}
		target.setBool("withered", true);
		target.addBuff(new Buff(WITHERED_BUFF, duration));
	}

	public static function applyMesmerizerCharm(target:Entity, mesmerizer:Entity):Void {
		if (target == null || mesmerizer == null || target.removed || target.isDead) return;
		if (target.properties.getBool("mvz2:loyal", false) || target.charmed) return;
		target.setNum("charmControllerId", mesmerizer.id);
		target.setNum("charmOrigFaction", target.faction);
		target.setBool("charmOrigFaceLeft", target.faceLeft);
		target.charmed = true;
		target.faction = mesmerizer.faction;
		target.faceLeft = !target.faceLeft;
		target.meleeTarget = null;
		target.addBuff(new Buff(MESMERIZER_CHARM_BUFF, -1));
	}

	public static function findEntityById(level:LevelEngine, id:Int):Null<Entity> {
		if (id <= 0 || level == null) return null;
		for (e in level.entities) {
			if (e.id == id && !e.removed) return e;
		}
		return null;
	}

	public static function isInLawnBounds(e:Entity):Bool {
		var col = e.getColumn();
		var lane = e.getLane();
		return col >= 0 && col < e.level.maxColumnCount && lane >= 0 && lane < e.level.maxLaneCount;
	}
}

// =============================================================================
// CHAPTER 3 BUFF DEFINITIONS
// =============================================================================

class IronCurtainBuffDef extends BuffDefinition {
	public function new() {
		super(NamespaceID.parse("mvz2:iron_curtain"));
	}

	override public function onUpdate(buff:Buff, entity:Entity):Void {
		if (buff.remainingTicks <= 1) {
			entity.isInvincible = false;
			entity.setBool("ironCurtain", false);
		} else {
			entity.isInvincible = true;
			entity.setBool("ironCurtain", true);
		}
	}
}

class WitheredBuffDef extends BuffDefinition {
	public static inline final WITHER_DAMAGE:Float = 1.0 / 3.0;

	public function new() {
		super(NamespaceID.parse("mvz2:withered"));
	}

	override public function onUpdate(buff:Buff, entity:Entity):Void {
		if (!entity.removed && !entity.isDead) {
			entity.takeDamage(new DamageInput(WITHER_DAMAGE, DamageEffects.IGNORE_ARMOR | DamageEffects.MUTE, null));
		}
		if (buff.remainingTicks <= 1) {
			entity.setBool("withered", false);
		}
	}
}

class MesmerizerCharmBuffDef extends BuffDefinition {
	public function new() {
		super(NamespaceID.parse("mvz2:mesmerizer_charm"));
	}

	override public function onUpdate(buff:Buff, entity:Entity):Void {
		var ctrlId = Std.int(entity.getNum("charmControllerId", 0));
		var ctrl = Ch3Castle.findEntityById(entity.level, ctrlId);
		if (ctrl == null || ctrl.isDead) {
			entity.charmed = false;
			entity.faction = Std.int(entity.getNum("charmOrigFaction", entity.type == EntityTypes.PLANT ? 0 : 1));
			entity.faceLeft = entity.getBool("charmOrigFaceLeft", entity.type != EntityTypes.PLANT);
			entity.meleeTarget = null;
			entity.setNum("charmControllerId", 0);
			entity.level.playSound("mind_clear");
			buff.remainingTicks = 1;
		}
	}
}

// =============================================================================
// CHAPTER 3 CONTRAPTIONS (ALL 9 CASTLE CONTRAPTIONS)
// =============================================================================

/** 1. WoodenDropper (WoodenDropper.cs): fires rolling wooden_ball; Evoke launches 30 giant 4x-dmg balls! */
class WoodenDropperBehaviour extends EntityBehaviour {
	static inline final INTERVAL_MIN = 40;
	static inline final INTERVAL_MAX = 45;

	public function new() {
		super(NamespaceID.parse(VanillaIDs.WOODEN_DROPPER));
	}

	override public function init(entity:Entity):Void {
		entity.setField("shootTimer", new FrameTimer(entity.rng.nextInt(INTERVAL_MIN, INTERVAL_MAX + 1)));
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead) return;
		var timer:FrameTimer = entity.getField("shootTimer");
		if (timer == null) return;
		if (timer.runToExpired(entity.getAttackSpeed())) {
			if (hasLowOrGroundEnemyInLane(entity)) {
				shootBall(entity);
			}
			timer.resetTime(entity.rng.nextInt(INTERVAL_MIN, INTERVAL_MAX + 1));
		}
	}

	override public function onEvoke(entity:Entity):Void {
		var rng = entity.rng;
		var facing = entity.getFacingX();
		var offset = entity.properties.getVec3("mvz2:shotOffset", new Vec3(25, 3, 0));
		var basePos = new Vec3(entity.position.x + offset.x * facing, entity.position.y + offset.y, entity.position.z + offset.z);
		var dmg = entity.getDamage() * 4.0;
		for (_ in 0...30) {
			var ball = entity.level.spawn(VanillaIDs.WOODEN_BALL, basePos.clone(), entity);
			if (ball != null) {
				ball.faction = entity.faction;
				ball.faceLeft = entity.faceLeft;
				ball.velocity.set(facing * rng.nextRange(10.0, 18.0), rng.nextRange(0.0, 30.0), rng.nextRange(-1.5, 1.5));
				ball.properties.set("mvz2:damage", dmg);
				ball.scaleX = 2.0;
				ball.scaleY = 2.0;
				ball.size.set(48, 48, 48);
			}
		}
		entity.shootAnimTicks = 18;
		entity.level.playSound("launch");
		entity.level.spawnEffect("evoke_ring", entity.position.x, entity.position.z, {color: 0xC89454, radius: 56.0});
	}

	function hasLowOrGroundEnemyInLane(entity:Entity):Bool {
		var myLane = entity.getLane();
		var facing = entity.getFacingX();
		var maxX = entity.level.area != null ? entity.level.area.enemySpawnX + 20.0 : 1100.0;
		for (e in entity.level.entities) {
			if (!e.canBeTargeted() || !EntityTypes.isEnemyType(e.type) || !entity.isHostile(e)) continue;
			if (e.getLane() != myLane) continue;
			// WoodenDropper targets ground & low enemies (ignores high flyers above +55)
			if (e.position.y - e.groundY > 55.0) continue;
			var dx = (e.position.x - entity.position.x) * facing;
			if (dx >= -10.0 && e.position.x <= maxX) return true;
		}
		return false;
	}

	function shootBall(entity:Entity):Null<Entity> {
		var facing = entity.getFacingX();
		var offset = entity.properties.getVec3("mvz2:shotOffset", new Vec3(25, 3, 0));
		var shotVel = entity.properties.getVec3("mvz2:shotVelocity", new Vec3(10, 0, 0));
		var pos = new Vec3(entity.position.x + offset.x * facing, entity.position.y + offset.y, entity.position.z + offset.z);
		var ball = entity.level.spawn(VanillaIDs.WOODEN_BALL, pos, entity);
		if (ball != null) {
			ball.faction = entity.faction;
			ball.faceLeft = entity.faceLeft;
			ball.velocity.set(shotVel.x * facing, shotVel.y, shotVel.z);
			ball.properties.set("mvz2:damage", entity.getDamage());
		}
		entity.shootAnimTicks = 12;
		entity.level.playSound("click");
		return ball;
	}
}

/** Shared base for SpikeBlock (30t CD) and DiamondSpikes (15t CD) — exact SpikesBehaviour.cs! */
class SpikesBaseBehaviour extends EntityBehaviour {
	public static inline final PULL_SPEED:Float = 10.0;
	public static inline final DETECT_INTERVAL:Int = 4;
	public static inline final EVOCATION_DURATION:Int = 120;

	final attackCooldown:Int;
	final evocationAttackCooldown:Int;
	final particleColor:Int;

	public function new(id:String, attackCooldown:Int, evocationAttackCooldown:Int, particleColor:Int) {
		super(NamespaceID.parse(id));
		this.attackCooldown = attackCooldown;
		this.evocationAttackCooldown = evocationAttackCooldown;
		this.particleColor = particleColor;
	}

	override public function init(entity:Entity):Void {
		var atk = new FrameTimer(attackCooldown);
		atk.frame = 1; // Immediately punctures vehicles when placed!
		entity.setField("attackTimer", atk);
		entity.setField("evokeTimer", new FrameTimer(EVOCATION_DURATION));
	}

	override public function onEvoke(entity:Entity):Void {
		entity.evoked = true;
		var et:FrameTimer = entity.getField("evokeTimer");
		if (et != null) et.resetTime(EVOCATION_DURATION);
		var at:FrameTimer = entity.getField("attackTimer");
		if (at != null) at.resetTime(evocationAttackCooldown);
		entity.level.spawnEffect("evoke_ring", entity.position.x, entity.position.z, {color: particleColor, radius: 64.0});
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead) return;
		var atkTimer:FrameTimer = entity.getField("attackTimer");
		if (atkTimer == null) return;

		if (!entity.evoked) {
			if (atkTimer.runToExpired(entity.getAttackSpeed()) && (entity.ageTicks % DETECT_INTERVAL == 0 || atkTimer.expired)) {
				var targets = detectSpikesTargets(entity, false);
				if (targets.length > 0) {
					var dmg = entity.getDamage();
					for (t in targets) {
						if (t.removed || t.isDead) continue;
						entity.level.damageEntity(t, dmg, DamageEffects.NONE, entity);
						// Puncture HellChariot!
						if (t.definition.id.full == VanillaIDs.HELL_CHARIOT && HellChariotBehaviour.canBePunctured(t)) {
							HellChariotBehaviour.puncture(t);
							var crushDmg = entity.getModFloat("mvz2:takenCrushDamage", 10000000.0);
							var res = entity.takeDamage(new DamageInput(crushDmg, DamageEffects.CRUSH, t));
							if (res.fatal) {
								entity.level.playSound("smash");
							}
						}
					}
					entity.shootAnimTicks = 10;
					entity.level.spawnVfx("hit", entity.position.x, entity.position.y + 8, entity.position.z, particleColor, 26);
					atkTimer.resetTime(attackCooldown);
				}
			}
		} else {
			var targets = detectSpikesTargets(entity, true);
			if (atkTimer.runToExpired(entity.getAttackSpeed())) {
				atkTimer.resetTime(evocationAttackCooldown);
				var dmg = entity.getDamage();
				for (t in targets) {
					if (t.removed || t.isDead) continue;
					entity.level.damageEntity(t, dmg, DamageEffects.NONE, entity);
				}
				entity.shootAnimTicks = 6;
			}
			// Pull lane enemies toward the spikes at PULL_SPEED
			for (t in targets) {
				if (t.removed || t.isDead || t.type != EntityTypes.ENEMY) continue;
				var dx = entity.position.x - t.position.x;
				var dz = entity.position.z - t.position.z;
				var dist = Math.sqrt(dx * dx + dz * dz);
				if (dist > 4.0) {
					t.position.x += (dx / dist) * PULL_SPEED;
					t.position.z += (dz / dist) * PULL_SPEED;
				}
			}
			if (entity.ageTicks % 6 == 0) {
				var x = entity.level.rng.nextRange(entity.level.gridLeftX + 20.0, entity.level.getGridRightX() - 20.0);
				entity.level.spawnVfx("hit", x, entity.level.getGroundY(x, entity.position.z) + 6, entity.position.z, particleColor, 20);
			}
			var et:FrameTimer = entity.getField("evokeTimer");
			if (et != null && et.runToExpired()) {
				atkTimer.resetTime(attackCooldown);
				entity.evoked = false;
			}
		}
	}

	function detectSpikesTargets(self:Entity, fullLane:Bool):Array<Entity> {
		var out:Array<Entity> = [];
		var halfW = fullLane ? 800.0 : self.size.x * 0.5;
		var halfD = self.size.z * 0.5;
		for (e in self.level.entities) {
			if (!e.canBeTargeted() || !EntityTypes.isEnemyType(e.type) || !self.isHostile(e)) continue;
			if (e.position.y - e.groundY > self.size.y + 8.0) continue;
			var dx = Math.abs(e.position.x - self.position.x);
			var dz = Math.abs(e.position.z - self.position.z);
			if (dx <= halfW + e.size.x * 0.5 && dz <= halfD + e.size.z * 0.5) {
				out.push(e);
			}
		}
		return out;
	}
}

/** 2. SpikeBlock (SpikeBlock.cs) */
class SpikeBlockBehaviour extends SpikesBaseBehaviour {
	public function new() {
		super(VanillaIDs.SPIKE_BLOCK, 30, 4, 0xCCCCCC);
	}
}

/** 5. DiamondSpikes (DiamondSpikes.cs — Castle 5 upgrade from SpikeBlock) */
class Ch3DiamondSpikesBehaviour extends SpikesBaseBehaviour {
	public static inline final MAX_CALTROPS:Int = 100;

	public function new() {
		super(VanillaIDs.DIAMOND_SPIKES, 15, 2, 0x44EEFF);
	}

	override public function onEvoke(entity:Entity):Void {
		super.onEvoke(entity);
		var existing = 0;
		for (e in entity.level.entities) {
			if (!e.removed && e.definition.id.full == VanillaIDs.DIAMOND_CALTROP) existing++;
		}
		var count = Std.int(Math.min(30, Math.max(0, MAX_CALTROPS - existing)));
		var dmg = entity.getDamage() * 5.0;
		for (i in 0...count) {
			var layer = Std.int(Math.floor(i / 10));
			var idx = i % 10;
			var rad = (idx * 36.0) * Math.PI / 180.0;
			var spd = 3.0 + layer * 2.0;
			var pos = new Vec3(entity.position.x, entity.position.y + 16.0, entity.position.z);
			var cal = entity.level.spawn(VanillaIDs.DIAMOND_CALTROP, pos, entity);
			if (cal != null) {
				cal.faction = entity.faction;
				cal.velocity.set(Math.cos(rad) * spd, 10.0, -Math.sin(rad) * spd);
				cal.properties.set("mvz2:damage", dmg);
			}
		}
		entity.level.playSound("fling");
	}
}

/** 3. StoneDropper (StoneDropper.cs): 75% cobble, 25% boulder (2x dmg); Evoke launches 30 boulders! */
class StoneDropperBehaviour extends EntityBehaviour {
	public static inline final BOULDER_DAMAGE_MULTIPLIER:Float = 2.0;
	static inline final INTERVAL_MIN = 40;
	static inline final INTERVAL_MAX = 45;

	public function new() {
		super(NamespaceID.parse(VanillaIDs.STONE_DROPPER));
	}

	override public function init(entity:Entity):Void {
		entity.setField("shootTimer", new FrameTimer(entity.rng.nextInt(INTERVAL_MIN, INTERVAL_MAX + 1)));
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead) return;
		var timer:FrameTimer = entity.getField("shootTimer");
		if (timer == null) return;
		if (timer.runToExpired(entity.getAttackSpeed())) {
			if (hasGroundEnemyInLane(entity)) {
				shootStone(entity);
			}
			timer.resetTime(entity.rng.nextInt(INTERVAL_MIN, INTERVAL_MAX + 1));
		}
	}

	override public function onEvoke(entity:Entity):Void {
		var rng = entity.rng;
		var facing = entity.getFacingX();
		var offset = entity.properties.getVec3("mvz2:shotOffset", new Vec3(25, 3, 0));
		var basePos = new Vec3(entity.position.x + offset.x * facing, entity.position.y + offset.y, entity.position.z + offset.z);
		var dmg = entity.getDamage() * BOULDER_DAMAGE_MULTIPLIER;
		for (_ in 0...30) {
			var b = entity.level.spawn(VanillaIDs.BOULDER, basePos.clone(), entity);
			if (b != null) {
				b.faction = entity.faction;
				b.faceLeft = entity.faceLeft;
				b.velocity.set(facing * rng.nextRange(10.0, 18.0), rng.nextRange(0.0, 30.0), rng.nextRange(-1.5, 1.5));
				b.properties.set("mvz2:damage", dmg);
			}
		}
		entity.shootAnimTicks = 18;
		entity.level.playSound("launch");
		entity.level.spawnEffect("evoke_ring", entity.position.x, entity.position.z, {color: 0xAAAAAA, radius: 56.0});
	}

	function hasGroundEnemyInLane(entity:Entity):Bool {
		var myLane = entity.getLane();
		var facing = entity.getFacingX();
		var maxX = entity.level.area != null ? entity.level.area.enemySpawnX + 20.0 : 1100.0;
		for (e in entity.level.entities) {
			if (!e.canBeTargeted() || !EntityTypes.isEnemyType(e.type) || !entity.isHostile(e)) continue;
			if (e.getLane() != myLane) continue;
			if (e.position.y - e.groundY > 55.0) continue;
			var dx = (e.position.x - entity.position.x) * facing;
			if (dx >= -10.0 && e.position.x <= maxX) return true;
		}
		return false;
	}

	function shootStone(entity:Entity):Null<Entity> {
		var facing = entity.getFacingX();
		var offset = entity.properties.getVec3("mvz2:shotOffset", new Vec3(25, 3, 0));
		var shotVel = entity.properties.getVec3("mvz2:shotVelocity", new Vec3(10, 0, 0));
		var pos = new Vec3(entity.position.x + offset.x * facing, entity.position.y + offset.y, entity.position.z + offset.z);
		var isBoulder = (entity.rng.nextInt(0, 4) == 0);
		var projId = isBoulder ? VanillaIDs.BOULDER : VanillaIDs.COBBLE;
		var proj = entity.level.spawn(projId, pos, entity);
		if (proj != null) {
			proj.faction = entity.faction;
			proj.faceLeft = entity.faceLeft;
			proj.velocity.set(shotVel.x * facing, shotVel.y, shotVel.z);
			proj.properties.set("mvz2:damage", isBoulder ? entity.getDamage() * BOULDER_DAMAGE_MULTIPLIER : entity.getDamage());
		}
		entity.shootAnimTicks = 12;
		entity.level.playSound("click");
		return proj;
	}
}

/** 4. StoneShield (StoneShield.cs): 4000 HP protector shielding inner contraptions from melee & explosions; Evoke Iron Curtain (150t)! */
class StoneShieldBehaviour extends EntityBehaviour {
	public static inline final IRON_CURTAIN_RADIUS:Float = 100.0;
	public static inline final IRON_CURTAIN_TICKS:Int = 150;

	public function new() {
		super(NamespaceID.parse(VanillaIDs.STONE_SHIELD));
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead) return;
		var grid = entity.occupiedGrid;
		if (grid == null) {
			grid = entity.level.getGrid(entity.getColumn(), entity.getLane());
		}
		if (grid != null) {
			var innerMain = grid.getEntity(LawnGrid.LAYER_MAIN);
			var innerCar = grid.getEntity(LawnGrid.LAYER_CARRIER);
			if (innerMain != null && innerMain != entity && entity.isFriendly(innerMain)) {
				innerMain.setBool("stoneShieldProtected", true);
			}
			if (innerCar != null && innerCar != entity && entity.isFriendly(innerCar)) {
				innerCar.setBool("stoneShieldProtected", true);
			}
			// Ensure enemies biting the protected inner contraption chew StoneShield first!
			for (e in entity.level.entities) {
				if (e.removed || e.isDead || e.type != EntityTypes.ENEMY || !entity.isHostile(e)) continue;
				if (e.meleeTarget != null && (e.meleeTarget == innerMain || e.meleeTarget == innerCar)) {
					e.meleeTarget = entity;
				}
			}
		}
	}

	override public function onEvoke(entity:Entity):Void {
		for (other in entity.level.entities) {
			if (other.removed || other.isDead || other.type != EntityTypes.PLANT || !entity.isFriendly(other)) continue;
			if (entity.position.distXZ(other.position) <= IRON_CURTAIN_RADIUS) {
				Ch3Castle.applyIronCurtain(other, IRON_CURTAIN_TICKS);
			}
		}
		entity.level.playSound("iron_curtain");
		entity.level.spawnEffect("evoke_ring", entity.position.x, entity.position.z, {color: 0xCC2222, radius: IRON_CURTAIN_RADIUS});
	}

	override public function postDeath(entity:Entity, info:DeathInfo):Void {
		var grid = entity.level.getGrid(entity.getColumn(), entity.getLane());
		if (grid != null) {
			var m = grid.getEntity(LawnGrid.LAYER_MAIN);
			if (m != null) m.setBool("stoneShieldProtected", false);
			var c = grid.getEntity(LawnGrid.LAYER_CARRIER);
			if (c != null) c.setBool("stoneShieldProtected", false);
		}
	}
}

/** 6. GoldenApple (GoldenApple.cs): charms enemy on melee attack; Evoked morphs attacker into charmed MutantZombie! */
class GoldenAppleBehaviour extends EntityBehaviour {
	public function new() {
		super(NamespaceID.parse(VanillaIDs.GOLDEN_APPLE));
	}

	override public function onEvoke(entity:Entity):Void {
		entity.evoked = true;
		entity.setBool("goldenEvoked", true);
		entity.level.playSound("sparkle");
		entity.level.spawnEffect("evoke_ring", entity.position.x, entity.position.z, {color: 0xFFDD44, radius: 48.0});
	}

	override public function postTakeDamage(entity:Entity, input:DamageInput, output:DamageOutput):Void {
		if (entity.removed || entity.isDead) return;
		if (!input.hasEffect(DamageEffects.ENEMY_MELEE)) return;
		var enemy = input.source;
		if (enemy == null || enemy.removed || enemy.isDead || !entity.isHostile(enemy)) return;
		if (enemy.type != EntityTypes.ENEMY) return;
		if (enemy.properties.getBool("mvz2:loyal", false)) return;

		if (entity.evoked) {
			var spawnPos = enemy.position.clone();
			var mutant = entity.level.getEntityDefinition(VanillaIDs.MUTANT_ZOMBIE) != null
				? entity.level.spawn(VanillaIDs.MUTANT_ZOMBIE, spawnPos, entity)
				: null;
			if (mutant != null) {
				mutant.applyCharm();
				mutant.faction = entity.faction;
				mutant.faceLeft = (entity.faction != 0);
				enemy.remove();
			} else {
				// Safe fallback if Ch1Extra MutantZombie isn't loaded in standalone test
				enemy.applyCharm();
				enemy.faction = entity.faction;
				enemy.maxHealth = Math.max(enemy.maxHealth, 3000.0);
				enemy.health = enemy.maxHealth;
				enemy.setBool("goldenMutantFallback", true);
			}
			entity.level.playSound("charmed");
			entity.level.playSound("odd");
			entity.level.spawnEffect("charm_heart", spawnPos.x, spawnPos.z, {color: 0xFFDD44, radius: 48.0});
		} else {
			enemy.applyCharm();
			enemy.faction = entity.faction;
			enemy.faceLeft = (entity.faction != 0);
			DullahanBehaviour.syncPairCharm(enemy);
			entity.level.playSound("charmed");
			entity.level.playSound("floop");
			entity.level.spawnEffect("charm_heart", enemy.position.x, enemy.position.z, {color: 0xFF66CC, radius: 40.0});
		}
		entity.health = 1.0; // Avoid triggering stone shatter before clean removal
		entity.remove();
	}
}

/** 7. ThunderDrum (ThunderDrum.cs): Triggerable lawn-wide Quake knockback + 1800t restore; Evoke 120t 25% maxHP earthquake! */
class ThunderDrumBehaviour extends EntityBehaviour {
	public static inline final RESTORE_TIME:Int = 1800;
	public static inline final EVOCATION_DURATION:Int = 120;
	public static inline final TOTAL_HP_LOSS:Float = 0.25;
	public static inline final BOULDER_COUNT_IN_PALACE:Int = 30;

	public function new() {
		super(NamespaceID.parse(VanillaIDs.THUNDER_DRUM));
	}

	override public function init(entity:Entity):Void {
		entity.setField("restoreTimer", new FrameTimer(RESTORE_TIME));
		entity.setField("evokeTimer", new FrameTimer(EVOCATION_DURATION));
		entity.setBool("broken", false);
		entity.triggerReady = true;
		entity.triggerCooldown = 0;
	}

	public static function handleTrigger(entity:Entity):Bool {
		if (entity.removed || entity.isDead || entity.evoked) return false;
		if (entity.getBool("broken", false)) return false;
		if (entity.position.y > entity.groundY + 2.0) return false;

		doQuake(entity);
		entity.setBool("broken", true);
		entity.triggerReady = false;
		entity.triggerCooldown = RESTORE_TIME;
		var rt:FrameTimer = entity.getField("restoreTimer");
		if (rt != null) rt.resetTime(RESTORE_TIME);
		return true;
	}

	static function isValidQuakeTarget(self:Entity, target:Entity):Bool {
		if (!target.canBeTargeted() || !self.isHostile(target)) return false;
		if (!EntityTypes.isEnemyType(target.type)) return false;
		if (target.isFlying || target.position.y > target.groundY + 2.0) return false;
		return true;
	}

	static function doQuake(self:Entity):Void {
		var level = self.level;
		for (target in level.entities) {
			if (!isValidQuakeTarget(self, target) || target.type != EntityTypes.ENEMY) continue;
			var mult = Ch3Castle.getKnockbackMult(target, true);
			target.velocity.x = 4.0 * mult;
			target.velocity.y = 15.0 * mult;
			target.meleeTarget = null;
			// Medium or lighter enemies shift randomly to an adjacent lane
			if (target.properties.getFloat("mvz2:mass", 0.0) <= 0.0 && level.maxLaneCount > 1) {
				var lane = target.getLane();
				var dir = if (lane <= 0) 1 else if (lane >= level.maxLaneCount - 1) -1 else (self.rng.nextInt(0, 2) * 2 - 1);
				var newLane = Std.int(Math.max(0, Math.min(level.maxLaneCount - 1, lane + dir)));
				target.position.z = level.getEntityLaneZ(newLane);
			}
		}
		level.screenShake(15, 30);
		level.playSound("lightning_attack");
		level.spawnEffect("lightning_chain", self.position.x, self.position.z, {radius: 160.0, color: 0xFFEE55});
	}

	override public function canEvoke(entity:Entity):Bool {
		return entity.position.y <= entity.groundY + 2.0;
	}

	override public function onEvoke(entity:Entity):Void {
		entity.evoked = true;
		entity.setBool("broken", false);
		entity.triggerReady = false;
		entity.triggerCooldown = 0;
		var et:FrameTimer = entity.getField("evokeTimer");
		if (et != null) et.resetTime(EVOCATION_DURATION);
		entity.level.playSound("earthquake");
		entity.level.spawnEffect("evoke_ring", entity.position.x, entity.position.z, {color: 0xFFBB33, radius: 96.0});

		// Area-specific ThunderDrum earthquake easter eggs!
		if (entity.level.areaId == VanillaIDs.AREA_PALACE) {
			palaceEarthquake(entity.level);
		} else if (entity.level.areaId == VanillaIDs.AREA_MOUNTAIN) {
			AreaMechanics.dropGiantStones(entity.level, 0, entity.level.maxColumnCount - 1, 0, entity.level.maxLaneCount - 1, 3);
		}
	}

	static function palaceEarthquake(level:LevelEngine):Void {
		var xMin = level.gridLeftX;
		var xMax = level.getGridRightX();
		var zMin = level.gridBottomZ;
		var zMax = level.getGridTopZ();
		for (_ in 0...BOULDER_COUNT_IN_PALACE) {
			var x = level.rng.nextRange(xMin, xMax);
			var y = level.rng.nextRange(600.0, 1200.0);
			var z = level.rng.nextRange(zMin, zMax);
			var b = level.spawn(VanillaIDs.BOULDER, new Vec3(x, y, z));
			if (b != null) {
				b.faction = -1; // Neutral
				b.timeout = 150;
				b.properties.set("mvz2:damage", 80.0);
				var ang = level.rng.nextRange(0, Math.PI * 2.0);
				var spd = level.rng.nextRange(5.0, 10.0);
				b.velocity.set(Math.cos(ang) * spd, 0, Math.sin(ang) * spd);
			}
		}
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead) return;
		if (entity.evoked) {
			var et:FrameTimer = entity.getField("evokeTimer");
			if (et != null) {
				et.run();
				for (target in entity.level.entities.copy()) {
					if (!isValidQuakeTarget(entity, target) || target.type == EntityTypes.BOSS) continue;
					var dmg = target.maxHealth * TOTAL_HP_LOSS / EVOCATION_DURATION;
					entity.level.damageEntity(target, dmg, DamageEffects.IGNORE_ARMOR | DamageEffects.MUTE, entity);
				}
				if (entity.ageTicks % 6 == 0) {
					entity.level.screenShake(3, 3);
				}
				if (et.expired) {
					entity.evoked = false;
					entity.triggerReady = !entity.getBool("broken", false);
				}
			}
		} else if (entity.getBool("broken", false)) {
			var rt:FrameTimer = entity.getField("restoreTimer");
			if (rt != null && rt.runToExpired(entity.getAttackSpeed())) {
				entity.setBool("broken", false);
				entity.triggerReady = true;
				entity.triggerCooldown = 0;
			}
		}
	}
}

/** 8. TeslaCoil (TeslaCoil.cs): anti-air electric shock + water conduction; Evoke spawns ThunderCloud! */
class TeslaCoilBehaviour extends EntityBehaviour {
	public static inline final ATTACK_COOLDOWN:Int = 65;
	public static inline final ATTACK_CHARGE:Int = 25;
	public static inline final ATTACK_HEIGHT:Float = 160.0;
	public static inline final SHOCK_RADIUS:Float = 20.0;

	public function new() {
		super(NamespaceID.parse(VanillaIDs.TESLA_COIL));
	}

	override public function init(entity:Entity):Void {
		entity.setField("attackTimer", new FrameTimer(ATTACK_COOLDOWN));
		entity.state = Entity.STATE_IDLE;
	}

	override public function onEvoke(entity:Entity):Void {
		entity.level.playSound("lightning_attack");
		var cloudPos = new Vec3(entity.position.x, entity.position.y + 240.0, entity.position.z);
		var cloud = entity.level.spawn(Ch3Castle.EFFECT_THUNDER_CLOUD, cloudPos, entity);
		if (cloud != null) {
			cloud.faction = entity.faction;
			cloud.timeout = 150;
		}
		entity.level.spawnEffect("lightning_chain", entity.position.x, entity.position.z, {
			tx: cloudPos.x,
			ty: cloudPos.z - 240.0,
			color: 0x88DDFF
		});
		entity.level.spawnEffect("evoke_ring", entity.position.x, entity.position.z, {color: 0x77CCFF, radius: 72.0});
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead) return;
		var timer:FrameTimer = entity.getField("attackTimer");
		if (timer == null) return;

		if (entity.state == Entity.STATE_IDLE) {
			if (timer.runToExpired(entity.getAttackSpeed())) {
				if (findBestTarget(entity) != null) {
					entity.state = Entity.STATE_RANGED_ATTACK;
					timer.resetTime(ATTACK_CHARGE);
					entity.level.playSound("tesla_power");
				} else {
					timer.frame = 7;
				}
			}
		} else {
			if (timer.runToExpired(entity.getAttackSpeed())) {
				var target = findBestTarget(entity);
				if (target != null) {
					var targetPos = target.position.clone();
					if (targetPos.y <= target.groundY) targetPos.y = target.groundY;
					shock(entity, entity.getDamage(), entity.faction, SHOCK_RADIUS, targetPos, Entity.DAMAGE_EFFECT_LIGHTNING | DamageEffects.MUTE);
					entity.level.spawnEffect("lightning_chain", entity.position.x, entity.position.z, {
						tx: targetPos.x,
						ty: targetPos.z,
						color: 0x88DDFF
					});
					entity.level.spawnVfx("electric_arc", entity.position.x, entity.position.y + 96.0, entity.position.z, 0x88DDFF, 0,
						'${targetPos.x},${targetPos.y + 24.0},${targetPos.z}');
					entity.level.playSound("tesla_attack");
					entity.shootAnimTicks = 12;
				}
				timer.resetTime(ATTACK_COOLDOWN);
				entity.state = Entity.STATE_IDLE;
			}
		}
	}

	function findBestTarget(self:Entity):Null<Entity> {
		var range = self.getModFloat("mvz2:range", 200.0);
		if (self.level.artifactManager != null) {
			range *= self.level.artifactManager.getContraptionRangeMultiplier(self);
		}
		var best:Null<Entity> = null;
		var bestPriority = Math.NEGATIVE_INFINITY;
		for (e in self.level.entities) {
			if (!e.canBeTargeted() || !EntityTypes.isEnemyType(e.type) || !self.isHostile(e)) continue;
			if (Math.abs(e.position.y - self.position.y) > ATTACK_HEIGHT) continue;
			var dist = self.position.distXZ(e.position);
			if (dist > range + Math.max(e.size.x, e.size.z) * 0.5) continue;
			var prio = -dist + (e.position.y > self.position.y + 40.0 ? 300.0 : 0.0);
			if (prio > bestPriority) {
				bestPriority = prio;
				best = e;
			}
		}
		return best;
	}

	public static function shock(source:Entity, damage:Float, faction:Int, shockRadius:Float, targetPos:Vec3, effects:Int):Void {
		var level = source.level;
		var hitIds:Map<Int, Bool> = new Map();
		for (e in level.entities.copy()) {
			if (!e.canBeTargeted() || !EntityTypes.isEnemyType(e.type) || e.faction == faction) continue;
			if (targetPos.distXZ(e.position) <= shockRadius + Math.max(e.size.x, e.size.z) * 0.5) {
				hitIds.set(e.id, true);
				level.damageEntity(e, damage, effects, source);
			}
		}
		// Conduct electricity to neighboring water tiles if targetPos is grounded in water!
		var col = level.getColumn(targetPos.x);
		var lane = level.getLane(targetPos.z + level.gridHeight * 0.5);
		if (targetPos.y <= level.getGroundY(targetPos.x, targetPos.z) + 2.0 && AreaMechanics.isWaterTerrain(level.areaId, col, lane)) {
			for (dc in -1...2) {
				for (dl in -1...2) {
					var nc = col + dc;
					var nl = lane + dl;
					if (nc < 0 || nc >= level.maxColumnCount || nl < 0 || nl >= level.maxLaneCount) continue;
					if (!AreaMechanics.isWaterTerrain(level.areaId, nc, nl)) continue;
					var cx = level.getEntityColumnX(nc);
					var cz = level.getEntityLaneZ(nl);
					for (e in level.entities.copy()) {
						if (hitIds.exists(e.id) || !e.canBeTargeted() || !EntityTypes.isEnemyType(e.type) || e.faction == faction) continue;
						if (e.getColumn() == nc && e.getLane() == nl && e.position.y <= e.groundY + 12.0) {
							hitIds.set(e.id, true);
							level.damageEntity(e, damage, effects, source);
						}
					}
					level.spawnEffect("lightning_chain", cx, cz, {radius: 36.0, color: 0x55CCFF});
				}
			}
		}
	}
}

/** ThunderCloud Effect Entity spawned by TeslaCoil Evoke (ThunderCloud.cs) */
class ThunderCloudBehaviour extends EntityBehaviour {
	public static inline final SHOCK_RADIUS:Float = 40.0;
	public static inline final DISAPPEAR_TIMEOUT:Int = 30;
	public static inline final THUNDER_TIMEOUT:Int = 120;

	public function new() {
		super(NamespaceID.parse(Ch3Castle.EFFECT_THUNDER_CLOUD));
	}

	override public function update(entity:Entity):Void {
		if (entity.timeout > DISAPPEAR_TIMEOUT && entity.timeout <= THUNDER_TIMEOUT) {
			var ang = entity.rng.nextRange(0.0, Math.PI * 2.0);
			var maxRad = Math.min(entity.size.x, entity.size.z) * 0.5;
			var rad = entity.rng.nextRange(0.0, maxRad);
			var strikeX = entity.position.x + Math.cos(ang) * rad;
			var strikeZ = entity.position.z + Math.sin(ang) * rad;
			var strikeY = entity.level.getGroundY(strikeX, strikeZ);
			var targetPos = new Vec3(strikeX, strikeY, strikeZ);
			TeslaCoilBehaviour.shock(entity, entity.getDamage(), entity.faction, SHOCK_RADIUS, targetPos, Entity.DAMAGE_EFFECT_LIGHTNING | DamageEffects.MUTE);
			if (entity.timeout % 3 == 0) {
				entity.level.spawnEffect("lightning_chain", strikeX, strikeZ, {
					tx: strikeX,
					ty: strikeZ - 180.0,
					color: 0xAAEEFF
				});
				entity.level.playSound("thunder" + entity.rng.nextInt(1, 4));
				entity.level.playSound("smash");
				entity.level.screenShake(5, 3);
			}
		}
	}
}

/** 9. GiantBowl (GiantBowl.cs): produces & stores up to 3 Starshards (1800t each), Evoke +1, drops all on death! */
class GiantBowlBehaviour extends EntityBehaviour {
	public static inline final MAX_STARSHARD_COUNT:Int = 3;
	public static inline final PRODUCT_TIME:Int = 1800;

	public function new() {
		super(NamespaceID.parse(VanillaIDs.GIANT_BOWL));
	}

	override public function init(entity:Entity):Void {
		entity.setField("prodTimer", new FrameTimer(PRODUCT_TIME));
		entity.setNum("pointCount", 0);
		entity.setNum("pointsAngle", 0);
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead) return;
		var timer:FrameTimer = entity.getField("prodTimer");
		var count = Std.int(entity.getNum("pointCount", 0));
		if (timer != null) {
			if (count < MAX_STARSHARD_COUNT) {
				timer.run(entity.getProduceSpeed());
				if (timer.frame < PRODUCT_TIME * 0.5) {
					entity.glowAmount = 1.0 - (timer.frame / (PRODUCT_TIME * 0.5));
				} else {
					entity.glowAmount = 0.0;
				}
				if (timer.expired) {
					timer.resetTime(PRODUCT_TIME);
					entity.setNum("pointCount", count + 1);
					entity.level.playSound("starshard_use");
					entity.level.spawnEffect("starshard_burst", entity.position.x, entity.position.z, {radius: 40.0});
				}
			} else {
				timer.resetTime(PRODUCT_TIME);
				entity.glowAmount = 0.4;
			}
		}
		entity.setNum("pointsAngle", (entity.getNum("pointsAngle", 0) + 3.0) % 360.0);
	}

	override public function canEvoke(entity:Entity):Bool {
		return Std.int(entity.getNum("pointCount", 0)) < MAX_STARSHARD_COUNT;
	}

	override public function onEvoke(entity:Entity):Void {
		var count = Std.int(entity.getNum("pointCount", 0));
		if (count < MAX_STARSHARD_COUNT) {
			entity.setNum("pointCount", count + 1);
			entity.level.spawnEffect("starshard_burst", entity.position.x, entity.position.z, {radius: 52.0});
		}
	}

	override public function postDeath(entity:Entity, info:DeathInfo):Void {
		var points = Std.int(entity.getNum("pointCount", 0));
		entity.setNum("pointCount", 0);
		for (_ in 0...points) {
			var spawnPos = new Vec3(entity.position.x, entity.position.y + 18.0, entity.position.z);
			var star = entity.level.spawn(VanillaIDs.STARSHARD, spawnPos, entity);
			if (star != null) {
				star.velocity.set(entity.rng.nextRange(-2.5, 2.5), entity.rng.nextRange(5.0, 8.0), entity.rng.nextRange(-1.0, 1.0));
				star.setField("skyDrop", false);
			}
		}
	}
}

// =============================================================================
// CHAPTER 3 PROJECTILES & EFFECTS
// =============================================================================

/** Rolling WoodenBall (WoodenBall.cs): slope-aware rolling + Hellfire ignition support! */
class WoodenBallBehaviour extends EntityBehaviour {
	public function new() {
		super(NamespaceID.parse(VanillaIDs.WOODEN_BALL));
	}

	override public function update(entity:Entity):Void {
		if (entity.position.x > (entity.level.area != null ? entity.level.area.enemySpawnX + 120.0 : 1200.0) || entity.position.x < -40.0) {
			entity.remove();
			return;
		}
		Ch3Castle.applySlopeRoll(entity);
		// Extinguish normal fire in water
		var col = entity.getColumn();
		var lane = entity.getLane();
		if (entity.getBool("ignited", false) && !entity.getBool("cursedFire", false) && AreaMechanics.isWaterTerrain(entity.level.areaId, col, lane)) {
			entity.setBool("ignited", false);
		}
	}

	override public function postCollision(entity:Entity, other:Entity):Void {
		if (entity.removed || other.removed || other.isDead) return;
		// Ignite when passing through a friendly Hellfire!
		if (other.definition.id.full == VanillaIDs.HELLFIRE && entity.isFriendly(other)) {
			if (!entity.getBool("ignited", false)) {
				entity.setBool("ignited", true);
				if (other.evoked) entity.setBool("cursedFire", true);
				entity.level.spawnEffect("fire_burn", entity.position.x, entity.position.z, {radius: 26.0});
			}
			return;
		}
		if (!entity.isHostile(other)) return;
		if (entity.faction == 0 && !EntityTypes.isEnemyType(other.type)) return;
		if (entity.faction == 1 && other.type != EntityTypes.PLANT && other.type != EntityTypes.OBSTACLE) return;

		var dmg = entity.getDamage();
		var eff = DamageEffects.NONE;
		if (entity.getBool("ignited", false)) {
			dmg *= entity.getBool("cursedFire", false) ? 3.0 : 2.0;
			eff |= DamageEffects.FIRE;
		}
		entity.level.damageEntity(other, dmg, eff, entity);
		entity.remove();
	}
}

/** Rolling Cobble (StoneDropper small stone) */
class CobbleBehaviour extends EntityBehaviour {
	public function new() {
		super(NamespaceID.parse(VanillaIDs.COBBLE));
	}

	override public function update(entity:Entity):Void {
		if (entity.position.x > (entity.level.area != null ? entity.level.area.enemySpawnX + 120.0 : 1200.0) || entity.position.x < -40.0) {
			entity.remove();
			return;
		}
		Ch3Castle.applySlopeRoll(entity);
	}

	override public function postCollision(entity:Entity, other:Entity):Void {
		if (entity.removed || other.removed || other.isDead || !entity.isHostile(other)) return;
		if (entity.faction == 0 && !EntityTypes.isEnemyType(other.type)) return;
		if (entity.faction == 1 && other.type != EntityTypes.PLANT && other.type != EntityTypes.OBSTACLE) return;
		entity.level.damageEntity(other, entity.getDamage(), DamageEffects.NONE, entity);
		entity.remove();
	}
}

/** Rolling Boulder (Boulder.cs): knockback + shatters into 3 cobbles on impact (or pierces if BowlChariot boulder)! */
class BoulderBehaviour extends EntityBehaviour {
	public function new() {
		super(NamespaceID.parse(VanillaIDs.BOULDER));
	}

	override public function update(entity:Entity):Void {
		if (entity.position.x > (entity.level.area != null ? entity.level.area.enemySpawnX + 120.0 : 1200.0) || entity.position.x < -40.0) {
			entity.remove();
			return;
		}
		Ch3Castle.applySlopeRoll(entity);
	}

	override public function postCollision(entity:Entity, other:Entity):Void {
		if (entity.removed || other.removed || other.isDead) return;
		if (entity.faction >= 0 && !entity.isHostile(other)) return;
		if (entity.faction == 0 && !EntityTypes.isEnemyType(other.type)) return;
		if (entity.faction == 1 && other.type != EntityTypes.PLANT && other.type != EntityTypes.OBSTACLE) return;

		var piercing = entity.properties.getBool("mvz2:piercing", false);
		if (piercing) {
			var hitList:Array<Int> = entity.getField("piercedIds");
			if (hitList == null) {
				hitList = [];
				entity.setField("piercedIds", hitList);
			}
			if (hitList.indexOf(other.id) >= 0) return;
			hitList.push(other.id);
		}

		entity.level.damageEntity(other, entity.getDamage(), DamageEffects.NONE, entity);

		if (other.type == EntityTypes.ENEMY && !other.isDead) {
			var dir = entity.velocity.x >= 0 ? 1.0 : -1.0;
			other.velocity.x += 5.0 * dir * Ch3Castle.getKnockbackMult(other, false);
			entity.level.playSound("bash");
		}

		if (!piercing) {
			// Shatter into 3 Cobble fragments!
			var rng = entity.rng;
			var cobDmg = entity.getDamage() / StoneDropperBehaviour.BOULDER_DAMAGE_MULTIPLIER;
			for (_ in 0...3) {
				var ang = rng.nextRange(0.0, Math.PI * 2.0);
				var r = rng.nextRange(0.0, 24.0);
				var pos = new Vec3(entity.position.x + Math.cos(ang) * r, entity.position.y + 8.0, entity.position.z + Math.sin(ang) * r * 0.4);
				var cob = entity.level.spawn(VanillaIDs.COBBLE, pos, entity);
				if (cob != null) {
					cob.faction = entity.faction;
					cob.velocity.set(rng.nextRange(-18.0, 18.0), rng.nextRange(2.0, 10.0), rng.nextRange(-1.5, 1.5));
					cob.properties.set("mvz2:damage", cobDmg);
				}
			}
			entity.level.playSound("stone1");
			entity.remove();
		}
	}
}

/** DiamondCaltrop (DiamondCaltrop.cs): bounces on ground, persists 900t piercing enemies walking over it! */
class DiamondCaltropBehaviour extends EntityBehaviour {
	public function new() {
		super(NamespaceID.parse(VanillaIDs.DIAMOND_CALTROP));
	}

	override public function init(entity:Entity):Void {
		entity.setNum("prevVy", 0.0);
		entity.setField("hitCooldowns", new Map<Int, Int>());
	}

	override public function update(entity:Entity):Void {
		var prevVy = entity.getNum("prevVy", 0.0);
		if (entity.position.y <= entity.groundY + 0.5 && prevVy < -2.0) {
			entity.velocity.y = -prevVy * 0.2;
		}
		entity.setNum("prevVy", entity.velocity.y);
	}

	override public function postCollision(entity:Entity, other:Entity):Void {
		if (entity.removed || other.removed || other.isDead || !entity.isHostile(other)) return;
		if (entity.faction == 0 && !EntityTypes.isEnemyType(other.type)) return;
		if (other.position.y - other.groundY > 24.0) return;

		var cds:Map<Int, Int> = entity.getField("hitCooldowns");
		if (cds == null) {
			cds = new Map<Int, Int>();
			entity.setField("hitCooldowns", cds);
		}
		var nextAllowed = cds.get(other.id);
		if (nextAllowed != null && entity.ageTicks < nextAllowed) return;
		cds.set(other.id, entity.ageTicks + 15);
		entity.level.damageEntity(other, entity.getDamage(), DamageEffects.NONE, entity);
	}
}

/** CompellingOrb (CompellingOrb.cs): pauses 30t, launches at speed 20 toward target, charms it while Mesmerizer lives! */
class CompellingOrbBehaviour extends EntityBehaviour {
	public static inline final STATE_IDLE = 0;
	public static inline final STATE_FLY = 1;

	public function new() {
		super(NamespaceID.parse(VanillaIDs.COMPELLING_ORB));
	}

	override public function init(entity:Entity):Void {
		entity.setField("stateTimer", new FrameTimer(30));
		entity.state = STATE_IDLE;
	}

	override public function update(entity:Entity):Void {
		var targetId = Std.int(entity.getNum("targetId", 0));
		var parentId = Std.int(entity.getNum("parentId", 0));
		var target = Ch3Castle.findEntityById(entity.level, targetId);
		var parent = Ch3Castle.findEntityById(entity.level, parentId);
		if (target == null || target.isDead || parent == null || parent.isDead) {
			entity.remove();
			return;
		}
		if (entity.state == STATE_IDLE) {
			var t:FrameTimer = entity.getField("stateTimer");
			if (t != null && t.runToExpired()) {
				entity.state = STATE_FLY;
				var dx = target.position.x - entity.position.x;
				var dy = (target.position.y + target.size.y * 0.5) - entity.position.y;
				var dz = target.position.z - entity.position.z;
				var len = Math.sqrt(dx * dx + dy * dy + dz * dz);
				if (len > 0.001) {
					entity.velocity.set(dx / len * 20.0, dy / len * 20.0, dz / len * 20.0);
				}
			}
		} else {
			// Out-of-bounds cleanup
			if (entity.position.x < -60.0 || entity.position.x > 1300.0) {
				entity.remove();
			}
		}
	}

	override public function postCollision(entity:Entity, other:Entity):Void {
		if (entity.removed || other.removed || other.isDead || !entity.isHostile(other)) return;
		if (other.type != EntityTypes.PLANT && other.type != EntityTypes.ENEMY && other.type != EntityTypes.OBSTACLE) return;

		var parent = Ch3Castle.findEntityById(entity.level, Std.int(entity.getNum("parentId", 0)));
		if (parent == null || parent.isDead || !canControl(parent, other)) {
			entity.level.playSound("mind_clear");
			entity.remove();
			return;
		}
		Ch3Castle.applyMesmerizerCharm(other, parent);
		entity.level.playSound("mind_control");
		entity.level.spawnEffect("charm_heart", other.position.x, other.position.z, {color: 0xDD44FF, radius: 36.0});
		entity.remove();
	}

	public static function canControl(mesmerizer:Entity, target:Entity):Bool {
		if (target == null || target == mesmerizer || target.removed || target.isDead) return false;
		if (target.charmed || target.properties.getBool("mvz2:loyal", false)) return false;
		return target.type == EntityTypes.PLANT || target.type == EntityTypes.ENEMY || target.type == EntityTypes.OBSTACLE;
	}
}

/** SeijaBullet (SeijaBullet.cs): alternates LIGHT_SPEED=3 and DARK_SPEED=10 every 15t! */
class SeijaBulletBehaviour extends EntityBehaviour {
	public static inline final LIGHT_SPEED:Float = 3.0;
	public static inline final DARK_SPEED:Float = 10.0;

	public function new() {
		super(NamespaceID.parse(VanillaIDs.SEIJA_BULLET));
	}

	override public function init(entity:Entity):Void {
		entity.setField("switchTimer", new FrameTimer(15));
		entity.setBool("dark", false);
		entity.state = 0;
	}

	override public function update(entity:Entity):Void {
		if (entity.position.x < -80.0 || entity.position.x > 1300.0 || entity.position.z < -80.0 || entity.position.z > 800.0) {
			entity.remove();
			return;
		}
		if (entity.state < 2) {
			var t:FrameTimer = entity.getField("switchTimer");
			if (t != null && t.runToExpired()) {
				t.resetTime(15);
				entity.state++;
				entity.setBool("dark", !entity.getBool("dark", false));
			}
		}
		var targetSpeed = entity.getBool("dark", false) ? DARK_SPEED : LIGHT_SPEED;
		var vx = entity.velocity.x;
		var vy = entity.velocity.y;
		var vz = entity.velocity.z;
		var mag = Math.sqrt(vx * vx + vy * vy + vz * vz);
		if (mag > 0.001) {
			var newMag = mag * 0.9 + targetSpeed * 0.1;
			var scale = newMag / mag;
			entity.velocity.set(vx * scale, vy * scale, vz * scale);
		}
	}

	override public function postCollision(entity:Entity, other:Entity):Void {
		if (entity.removed || other.removed || other.isDead || !entity.isHostile(other)) return;
		if (entity.faction == 1 && other.type != EntityTypes.PLANT && other.type != EntityTypes.OBSTACLE) return;
		if (entity.faction == 0 && !EntityTypes.isEnemyType(other.type)) return;
		entity.level.damageEntity(other, entity.getDamage(), DamageEffects.NONE, entity);
		entity.remove();
	}
}

/** SeijaMagicBomb (SeijaMagicBomb.cs): arcs with gravity=1, detonates on ground contact for 120px AoE explosion! */
class SeijaMagicBombBehaviour extends EntityBehaviour {
	public function new() {
		super(NamespaceID.parse(VanillaIDs.SEIJA_MAGIC_BOMB));
	}

	override public function update(entity:Entity):Void {
		if (entity.ageTicks > 2 && entity.position.y <= entity.groundY + 0.5) {
			var range = entity.getModFloat("mvz2:range", 120.0);
			var dmg = entity.getDamage();
			var hit = Ch3Castle.explodeArea(entity.level, entity.position, range, entity.faction, dmg, DamageEffects.MUTE, entity);
			for (t in hit) {
				if (t.type == EntityTypes.ENEMY && !t.isDead) {
					t.velocity.y = Math.max(t.velocity.y, 12.0);
				}
			}
			entity.level.playSound("evocation");
			entity.level.spawnEffect("seija_reverse_wave", entity.position.x, entity.position.z, {radius: range, color: 0xCC44FF});
			entity.level.spawnVfx("explosion", entity.position.x, entity.position.y + 18.0, entity.position.z, 0xCC44FF, range);
			entity.remove();
		}
	}
}

/** WitherSkull (WitherSkull.cs): explodes in 40px radius on impact or ground; Hard inflicts 900t Withered DoT! */
class WitherSkullBehaviour extends EntityBehaviour {
	public static inline final WITHER_TIME:Int = 900;

	public function new() {
		super(NamespaceID.parse(VanillaIDs.WITHER_SKULL));
	}

	override public function update(entity:Entity):Void {
		if (entity.position.x < -80.0 || entity.position.x > 1300.0) {
			entity.remove();
			return;
		}
		if (entity.ageTicks > 3 && entity.position.y <= entity.groundY + 1.0) {
			detonate(entity);
		}
	}

	override public function postCollision(entity:Entity, other:Entity):Void {
		if (entity.removed || other.removed || other.isDead || !entity.isHostile(other)) return;
		if (entity.faction == 1 && other.type != EntityTypes.PLANT && other.type != EntityTypes.OBSTACLE) return;
		if (entity.faction == 0 && !EntityTypes.isEnemyType(other.type)) return;
		// Respect vertical clearance so high skulls don't clip unrelated front plants
		var oTop = other.position.y + other.size.y + 12.0;
		var oBot = other.position.y - 12.0;
		if (entity.position.y > oTop || entity.position.y < oBot) return;
		detonate(entity);
	}

	function detonate(entity:Entity):Void {
		var range = entity.getModFloat("mvz2:range", 40.0);
		var dmg = entity.getDamage();
		var hit = Ch3Castle.explodeArea(entity.level, entity.position, range, entity.faction, dmg, DamageEffects.MUTE, entity);
		var withers = DifficultyRules.getConfig(entity.level.difficulty).witherSkullWithers;
		if (withers) {
			for (t in hit) {
				if (!t.removed && !t.isDead) {
					Ch3Castle.applyWithered(t, WITHER_TIME);
				}
			}
		}
		entity.level.playSound("explosion1");
		entity.level.spawnEffect("wither_explosion", entity.position.x, entity.position.z, {radius: range + 20.0});
		entity.remove();
	}
}

/** SeijaCameraFrame Effect Entity (SeijaCameraFrame.cs): flashes at timeout==30 disabling contraptions & deleting projectiles! */
class SeijaCameraFrameBehaviour extends EntityBehaviour {
	public static inline final VARIANT_DISABLE:Int = 0;
	public static inline final VARIANT_PETRIFY:Int = 1;

	public function new() {
		super(NamespaceID.parse(Ch3Castle.EFFECT_SEIJA_CAMERA_FRAME));
	}

	override public function update(entity:Entity):Void {
		if (entity.timeout == 30) {
			var halfW = entity.size.x * 0.5;
			var halfD = entity.size.z * 0.5;
			var variant = Std.int(entity.getNum("variant", VARIANT_DISABLE));
			var playedOff = false;
			for (target in entity.level.entities.copy()) {
				if (target.removed || target.isDead || !entity.isHostile(target)) continue;
				if (Math.abs(target.position.x - entity.position.x) > halfW + target.size.x * 0.5) continue;
				if (Math.abs(target.position.z - entity.position.z) > halfD + target.size.z * 0.5) continue;

				if (target.type == EntityTypes.PLANT && target.properties.getBool("mvz2:canDeactive", true)) {
					if (variant == VARIANT_PETRIFY) {
						target.applyPetrify(900);
						entity.level.spawnEffect("petrify_dust", target.position.x, target.position.z, {radius: 32.0});
						if (!playedOff) {
							entity.level.playSound("petrified");
							playedOff = true;
						}
					} else {
						target.shockedTicks = Std.int(Math.max(target.shockedTicks, 300));
						if (!playedOff) {
							entity.level.playSound("power_off");
							playedOff = true;
						}
					}
				} else if (target.type == EntityTypes.PROJECTILE) {
					target.remove();
				}
			}
			entity.level.playSound("shutter");
			entity.level.spawnEffect("seija_reverse_wave", entity.position.x, entity.position.z, {radius: 120.0, color: 0xFFFFFF});
		}
	}
}

/** WitherSummoners Effect Entity (WitherSummoners.cs): plays ritual audio and spawns Wither on expiry! */
class WitherSummonersBehaviour extends EntityBehaviour {
	public function new() {
		super(NamespaceID.parse(Ch3Castle.EFFECT_WITHER_SUMMONERS));
	}

	override public function init(entity:Entity):Void {
		entity.level.playSound("reverse_vampire");
		entity.level.playSound("odd");
	}

	override public function update(entity:Entity):Void {
		if (entity.timeout <= 1) {
			Ch3Castle.spawnWither(entity.level, entity.getBool("isBossRevenge", false));
		}
	}
}

// =============================================================================
// CHAPTER 3 ENEMIES (ALL 11 CASTLE ENEMIES)
// =============================================================================

/** 1. Mesmerizer (Mesmerizer.cs): fires CompellingOrb every 300t to charm nearest contraption in lane! */
class MesmerizerBehaviour extends EntityBehaviour {
	public static inline final CAST_COOLDOWN:Int = 300;
	public static inline final CONTROL_DETECT_TIME:Int = 30;

	public function new() {
		super(NamespaceID.parse(VanillaIDs.MESMERIZER));
	}

	override public function init(entity:Entity):Void {
		entity.setField("castTimer", new FrameTimer(CAST_COOLDOWN));
		entity.setBool("casting", false);
		entity.setNum("orbId", 0);
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead) return;
		if (entity.getBool("casting", false)) {
			entity.state = Entity.STATE_RANGED_ATTACK;
			entity.velocity.x = 0.0;
			var orb = Ch3Castle.findEntityById(entity.level, Std.int(entity.getNum("orbId", 0)));
			if (orb == null || orb.isDead) {
				endCasting(entity);
			}
			return;
		}
		if (entity.meleeTarget != null) return;
		var timer:FrameTimer = entity.getField("castTimer");
		if (timer != null && timer.runToExpired(entity.getAttackSpeed())) {
			var target = findControlTarget(entity);
			if (target == null) {
				timer.frame = CONTROL_DETECT_TIME;
			} else {
				var offset = entity.properties.getVec3("mvz2:shotOffset", new Vec3(30, 96, 0));
				var pos = new Vec3(entity.position.x + offset.x * entity.getFacingX(), entity.position.y + offset.y, entity.position.z);
				var orb = entity.level.spawn(VanillaIDs.COMPELLING_ORB, pos, entity);
				if (orb != null) {
					orb.faction = entity.faction;
					orb.setNum("targetId", target.id);
					orb.setNum("parentId", entity.id);
					entity.setNum("orbId", orb.id);
					entity.setBool("casting", true);
					entity.state = Entity.STATE_RANGED_ATTACK;
					entity.velocity.x = 0.0;
				}
			}
		}
	}

	function findControlTarget(self:Entity):Null<Entity> {
		var lane = self.getLane();
		var facing = self.getFacingX();
		var best:Null<Entity> = null;
		var bestDist = Math.POSITIVE_INFINITY;
		for (e in self.level.entities) {
			if (!e.canBeTargeted() || !self.isHostile(e)) continue;
			if (!CompellingOrbBehaviour.canControl(self, e)) continue;
			if (e.properties.getBool("mvz2:isFloor", false)) continue;
			if (e.getLane() != lane) continue;
			var dx = (e.position.x - self.position.x) * facing;
			if (dx >= 0.0 && dx < bestDist) {
				bestDist = dx;
				best = e;
			}
		}
		return best;
	}

	function endCasting(entity:Entity):Void {
		entity.setBool("casting", false);
		entity.setNum("orbId", 0);
		var t:FrameTimer = entity.getField("castTimer");
		if (t != null) t.resetTime(CAST_COOLDOWN);
	}

	override public function postDeath(entity:Entity, info:DeathInfo):Void {
		if (entity.getBool("casting", false)) endCasting(entity);
		// SeijaMesmerizerBuff link: killing the castle_7 mesmerizer defeats Seija!
		if (entity.getBool("seijaMesmerizer", false)) {
			for (s in entity.level.entities.copy()) {
				if (!s.removed && !s.isDead && s.definition.id.full == VanillaIDs.SEIJA) {
					s.isInvincible = false;
					s.die(new DeathInfo(entity, DamageEffects.IGNORE_ARMOR));
				}
			}
		}
	}
}

/** 2. Berserker (Berserker.cs): speed 2; explodes for 300 dmg within 80px on death! */
class BerserkerBehaviour extends EntityBehaviour {
	public function new() {
		super(NamespaceID.parse(VanillaIDs.BERSERKER));
	}

	override public function postDeath(entity:Entity, info:DeathInfo):Void {
		var range = entity.getModFloat("mvz2:range", 80.0) * Math.abs(entity.scaleX);
		var dmg = entity.getDamage() * 3.0;
		Ch3Castle.explodeArea(entity.level, entity.position, range, entity.faction, dmg, DamageEffects.MUTE, entity);
		entity.level.playSound("explosion1");
		entity.level.spawnEffect("wither_explosion", entity.position.x, entity.position.z, {radius: range});
		entity.level.spawnVfx("explosion", entity.position.x, entity.position.y + 32.0, entity.position.z, 0xFF6622, range);
		entity.remove();
	}
}

/** 3. Bedserker (Bedserker.cs): 10000 HP countdown bomb exploding for 1800 NEUTRAL boss-armor-bypassing damage! */
class BedserkerBehaviour extends EntityBehaviour {
	public static inline final EXPLOSION_TIMEOUT:Int = 300;
	static inline final WALK_SPEED_FACTOR:Float = 0.4;

	public function new() {
		super(NamespaceID.parse(VanillaIDs.BEDSERKER));
	}

	override public function init(entity:Entity):Void {
		entity.setField("expTimer", new FrameTimer(EXPLOSION_TIMEOUT));
		entity.state = Entity.STATE_WALK;
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead) {
			entity.remove();
			return;
		}
		entity.state = Entity.STATE_WALK;
		entity.velocity.x = entity.getFacingX() * entity.getSpeed() * WALK_SPEED_FACTOR;

		var timer:FrameTimer = entity.getField("expTimer");
		if (timer != null) {
			var prev = timer.frame;
			timer.run();
			if (prev > 30 && timer.frame <= 30) entity.level.playSound("fuse");
			if (prev > 20 && timer.frame <= 20) entity.level.playSound("parabot_tick");
			if (timer.expired) {
				entity.die(new DeathInfo(entity, DamageEffects.EXPLOSION));
			}
		}
	}

	override public function postDeath(entity:Entity, info:DeathInfo):Void {
		entity.level.enemiesKilled++;
		var range = entity.getModFloat("mvz2:range", 80.0) * Math.abs(entity.scaleX);
		var dmg = entity.getDamage() * 18.0;
		// NEUTRAL explosion (-1) bypassing BossResistance so it nukes & stuns Wither!
		Ch3Castle.explodeArea(entity.level, entity.position, range, -1, dmg, DamageEffects.MUTE | Entity.DAMAGE_EFFECT_BYPASS_BOSS_ARMOR, entity);
		entity.level.playSound("explosion1");
		entity.level.screenShake(20, 30);
		entity.level.spawnEffect("wither_explosion", entity.position.x, entity.position.z, {radius: range + 32.0, color: 0xFF3344});
		entity.level.spawnVfx("explosion", entity.position.x, entity.position.y + 32.0, entity.position.z, 0xFF3344, range + 24.0);
		entity.remove();
	}
}

/** 4. Dullahan (Dullahan.cs): spawns riding SkeletonHorse, drops flying low DullahanHead on jump/unmount/death! */
class DullahanBehaviour extends EntityBehaviour {
	public function new() {
		super(NamespaceID.parse(VanillaIDs.DULLAHAN));
	}

	override public function init(entity:Entity):Void {
		entity.setBool("headDropped", false);
		entity.setNum("headId", 0);
		entity.setNum("horseId", 0);

		if (entity.level.getEntityDefinition(VanillaIDs.SKELETON_HORSE) != null) {
			var horse = entity.level.spawn(VanillaIDs.SKELETON_HORSE, entity.position.clone(), entity);
			if (horse != null) {
				horse.faction = entity.faction;
				horse.faceLeft = entity.faceLeft;
				entity.setNum("horseId", horse.id);
				horse.setNum("riderId", entity.id);
			}
		}
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead) return;
		// Keep charm synchronized with detached head
		if (entity.charmed && !entity.getBool("charmSynced", false)) {
			syncPairCharm(entity);
		}
		var horseId = Std.int(entity.getNum("horseId", 0));
		var horse = Ch3Castle.findEntityById(entity.level, horseId);
		if (horse == null || horse.isDead) {
			entity.setNum("horseId", 0);
			dropHead(entity);
		} else {
			// Ride atop skeleton horse
			var offset = horse.properties.getVec3("mvz2:passengerOffset", new Vec3(10, 20, -1));
			entity.position.set(
				horse.position.x + offset.x * horse.getFacingX(),
				horse.position.y + offset.y,
				horse.position.z + offset.z
			);
			entity.velocity.set(0, 0, 0);
			entity.meleeTarget = null;
			entity.state = Entity.STATE_IDLE;
			if (Std.int(horse.getNum("jumpState", 0)) == SkeletonHorseBehaviour.JUMP_STATE_JUMP) {
				dropHead(entity);
			}
		}
	}

	override public function postDeath(entity:Entity, info:DeathInfo):Void {
		dropHead(entity);
	}

	public static function dropHead(entity:Entity):Null<Entity> {
		if (entity.getBool("headDropped", false)) return null;
		entity.setBool("headDropped", true);
		if (entity.level.getEntityDefinition(VanillaIDs.DULLAHAN_HEAD) == null) return null;
		var pos = new Vec3(entity.position.x, entity.position.y + 30.0, entity.position.z);
		var head = entity.level.spawn(VanillaIDs.DULLAHAN_HEAD, pos, entity);
		if (head != null) {
			head.faction = entity.faction;
			head.faceLeft = entity.faceLeft;
			if (entity.charmed) head.applyCharm();
			entity.setNum("headId", head.id);
			head.setNum("bodyId", entity.id);
		}
		return head;
	}

	public static function syncPairCharm(entity:Entity):Void {
		if (!entity.charmed) return;
		entity.setBool("charmSynced", true);
		var idFull = entity.definition.id.full;
		if (idFull == VanillaIDs.DULLAHAN) {
			var head = Ch3Castle.findEntityById(entity.level, Std.int(entity.getNum("headId", 0)));
			if (head != null && !head.isDead && !head.charmed) {
				head.applyCharm();
				head.setBool("charmSynced", true);
			}
		} else if (idFull == VanillaIDs.DULLAHAN_HEAD) {
			var body = Ch3Castle.findEntityById(entity.level, Std.int(entity.getNum("bodyId", 0)));
			if (body != null && !body.isDead && !body.charmed) {
				body.applyCharm();
				body.setBool("charmSynced", true);
			}
		}
	}
}

/** 5. SkeletonHorse (SkeletonHorse.cs): 2x gallop, jumps over contraptions (Easy 0 / Normal 1 / Hard 2), bonks on blocksJump! */
class SkeletonHorseBehaviour extends EntityBehaviour {
	public static inline final JUMP_STATE_NONE:Int = 0;
	public static inline final JUMP_STATE_JUMP:Int = 1;
	public static inline final JUMP_STATE_LAND:Int = 2;
	static inline final WALK_SPEED_FACTOR:Float = 0.4;

	public function new() {
		super(NamespaceID.parse(VanillaIDs.SKELETON_HORSE));
	}

	override public function init(entity:Entity):Void {
		var jumps = Std.int(Math.max(0, 1 + DifficultyRules.getConfig(entity.level.difficulty).skeletonHorseJumpAdd));
		entity.setNum("gallopTime", jumps);
		entity.setNum("jumpState", JUMP_STATE_NONE);
		entity.setField("landTimer", new FrameTimer(15));
		entity.setField("gallopSfxTimer", new FrameTimer(15));
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead) return;
		var jState = Std.int(entity.getNum("jumpState", JUMP_STATE_NONE));
		var gallopTime = Std.int(entity.getNum("gallopTime", 0));

		if (jState == JUMP_STATE_JUMP) {
			entity.meleeTarget = null;
			// Check blocksJump contraption collision (e.g. TeslaCoil!)
			var blocker = findJumpBlocker(entity);
			if (blocker != null) {
				entity.velocity.x = 0;
				entity.velocity.y = 0;
				entity.setNum("jumpState", JUMP_STATE_NONE);
				entity.applyPetrify(30);
				entity.level.playSound("bonk");
				entity.level.spawnEffect("petrify_dust", entity.position.x, entity.position.z, {radius: 28.0});
				return;
			}
			// Keep horizontal leap momentum while airborne
			entity.velocity.x = entity.getFacingX() * 5.0;
			if (entity.position.y <= entity.groundY + 0.5 && entity.velocity.y <= 0.0 && entity.getNum("airTicks", 0) > 2) {
				entity.setNum("jumpState", JUMP_STATE_LAND);
				var lt:FrameTimer = entity.getField("landTimer");
				if (lt != null) lt.resetTime(15);
				entity.level.playSound("horse_gallop");
			} else {
				entity.setNum("airTicks", entity.getNum("airTicks", 0) + 1);
			}
			return;
		}

		if (jState == JUMP_STATE_LAND) {
			entity.velocity.x = 0.0;
			entity.meleeTarget = null;
			var lt:FrameTimer = entity.getField("landTimer");
			if (lt != null && lt.runToExpired()) {
				entity.setNum("jumpState", JUMP_STATE_NONE);
			}
			return;
		}

		// Gallop mode while jumps remain
		if (gallopTime > 0) {
			if (hasJumpableContraptionAhead(entity)) {
				entity.setNum("gallopTime", gallopTime - 1);
				entity.setNum("jumpState", JUMP_STATE_JUMP);
				entity.setNum("airTicks", 0);
				entity.velocity.x = entity.getFacingX() * 5.0;
				entity.velocity.y = 12.0;
				entity.meleeTarget = null;
				entity.level.playSound("horse_gallop");
				return;
			}
			// Double walking speed during gallop
			if (entity.meleeTarget == null) {
				entity.velocity.x = entity.getFacingX() * entity.getSpeed() * 2.0 * WALK_SPEED_FACTOR;
			}
			var st:FrameTimer = entity.getField("gallopSfxTimer");
			if (st != null && st.runToExpired(entity.getSpeed() * 0.5)) {
				st.resetTime(15);
				entity.level.playSound("horse_gallop");
			}
		}
	}

	function hasJumpableContraptionAhead(self:Entity):Bool {
		var lane = self.getLane();
		var facing = self.getFacingX();
		for (e in self.level.entities) {
			if (!e.canBeTargeted() || !self.isHostile(e)) continue;
			if (e.type != EntityTypes.PLANT && e.type != EntityTypes.OBSTACLE) continue;
			if (e.properties.getBool("mvz2:isFloor", false)) continue;
			if (e.getLane() != lane) continue;
			var dx = (e.position.x - self.position.x) * facing;
			if (dx > 0.0 && dx <= 40.0 + e.size.x * 0.5) return true;
		}
		return false;
	}

	function findJumpBlocker(self:Entity):Null<Entity> {
		var lane = self.getLane();
		var facing = self.getFacingX();
		for (e in self.level.entities) {
			if (!e.canBeTargeted() || !self.isHostile(e)) continue;
			if (!e.properties.getBool("mvz2:blocksJump", false)) continue;
			if (e.getLane() != lane) continue;
			var dx = (e.position.x - self.position.x) * facing;
			if (dx >= -16.0 && dx <= 32.0 + e.size.x * 0.5) return e;
		}
		return null;
	}

	override public function postDeath(entity:Entity, info:DeathInfo):Void {
		entity.setNum("jumpState", JUMP_STATE_NONE);
	}
}

/** 6. DullahanHead (DullahanHead.cs): fast low-flying head at height 20 with linked Dullahan charm! */
class DullahanHeadBehaviour extends EntityBehaviour {
	public static inline final TARGET_HEIGHT:Float = 20.0;

	public function new() {
		super(NamespaceID.parse(VanillaIDs.DULLAHAN_HEAD));
	}

	override public function init(entity:Entity):Void {
		entity.isFlying = true;
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead) return;
		if (entity.charmed && !entity.getBool("charmSynced", false)) {
			DullahanBehaviour.syncPairCharm(entity);
		}
		var targetY = entity.groundY + TARGET_HEIGHT;
		entity.position.y = entity.position.y * 0.8 + targetY * 0.2;
	}
}

/** 7. HellChariot (HellChariot.cs + VehicleCrushBehaviour + HellChariot_DeathEffects): crushes plants, punctured by spikes, spawns Anubisand! */
class HellChariotBehaviour extends EntityBehaviour {
	public static inline final BROKEN_THRESHOLD:Float = 200.0;
	public static inline final PUNCTURE_TIME:Int = 40;
	static inline final WALK_SPEED_FACTOR:Float = 0.4;

	public function new() {
		super(NamespaceID.parse(VanillaIDs.HELL_CHARIOT));
	}

	override public function init(entity:Entity):Void {
		entity.setField("punctureTimer", new FrameTimer(PUNCTURE_TIME));
		entity.setBool("punctured", false);
		entity.state = Entity.STATE_WALK;
		entity.level.playSound("train_whistle");
	}

	public static function canBePunctured(entity:Entity):Bool {
		return !entity.isDead && !entity.getBool("punctured", false);
	}

	public static function puncture(entity:Entity):Void {
		if (entity.getBool("punctured", false)) return;
		entity.setBool("punctured", true);
		var t:FrameTimer = entity.getField("punctureTimer");
		if (t != null) t.resetTime(PUNCTURE_TIME);
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead) {
			entity.remove();
			return;
		}
		var punctured = entity.getBool("punctured", false);
		if (punctured) {
			entity.velocity.x *= 0.7;
			var t:FrameTimer = entity.getField("punctureTimer");
			if (entity.ageTicks % 6 == 0) entity.level.playSound("shield_hit1");
			if (t != null && t.runToExpired()) {
				entity.die(new DeathInfo(entity, DamageEffects.EXPLOSION));
				return;
			}
		} else {
			entity.state = Entity.STATE_WALK;
			entity.velocity.x = entity.getFacingX() * entity.getSpeed() * WALK_SPEED_FACTOR;
		}

		// Broken drain below 200 HP
		if (!entity.isDead && entity.health <= BROKEN_THRESHOLD) {
			entity.health -= 2.0;
			if (entity.health <= 0.0) {
				entity.health = 0.0;
				entity.die(new DeathInfo(entity, DamageEffects.EXPLOSION));
			}
		}
	}

	override public function postCollision(entity:Entity, other:Entity):Void {
		if (entity.removed || entity.isDead || other.removed || other.isDead) return;
		if (!entity.isHostile(other) || entity.getBool("punctured", false)) return;
		if (other.type != EntityTypes.PLANT && other.type != EntityTypes.OBSTACLE) return;

		// VehicleInteraction: 3 = SPIKE (ignored by VehicleCrush so spikes can puncture it!), 2 = BLOCK, 0/1 = CRUSH
		var vi = other.properties.getInt("mvz2:vehicleInteraction", 0);
		if (vi == 3) return;
		if (other.isInvincible || vi == 2) {
			entity.velocity.x = 0.0;
			if (vi == 2) {
				other.takeDamage(new DamageInput(entity.getDamage() * 0.1, DamageEffects.CRUSH, entity));
			}
			return;
		}
		var dmg = other.getModFloat("mvz2:takenCrushDamage", 10000000.0);
		var res = other.takeDamage(new DamageInput(dmg, DamageEffects.CRUSH, entity));
		if (res.fatal) {
			entity.level.playSound("smash");
		}
	}

	override public function postDeath(entity:Entity, info:DeathInfo):Void {
		entity.level.enemiesKilled++;
		entity.level.playSound("large_explosion");
		entity.level.spawnEffect("wither_explosion", entity.position.x, entity.position.z, {radius: 80.0});
		entity.level.spawnVfx("explosion", entity.position.x, entity.position.y + 32.0, entity.position.z, 0xFF6622, 72.0);
		// Exact HellChariot_DeathEffects: ejects Anubisand rider!
		if (entity.level.getEntityDefinition(VanillaIDs.ANUBISAND) != null) {
			var pos = new Vec3(entity.position.x - 48.0 * entity.getFacingX(), entity.position.y + 32.0, entity.position.z);
			var anu = entity.level.spawn(VanillaIDs.ANUBISAND, pos, entity);
			if (anu != null) {
				anu.faction = entity.faction;
				anu.faceLeft = entity.faceLeft;
			}
		}
		entity.remove();
	}
}

/** 8. Anubisand (Anubisand.cs): flies at height 80, summons Soulsand blocks every 180t! */
class AnubisandBehaviour extends EntityBehaviour {
	public static inline final FLY_HEIGHT:Float = 80.0;
	public static inline final SUMMON_INTERVAL:Int = 180;
	static inline final WALK_SPEED_FACTOR:Float = 0.4;

	public function new() {
		super(NamespaceID.parse(VanillaIDs.ANUBISAND));
	}

	override public function init(entity:Entity):Void {
		entity.isFlying = true;
		entity.setField("summonTimer", new FrameTimer(SUMMON_INTERVAL));
		entity.state = Entity.STATE_WALK;
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead) {
			entity.deathTicks++;
			if (entity.deathTicks >= 20) entity.remove();
			return;
		}
		entity.state = Entity.STATE_WALK;
		entity.velocity.x = entity.getFacingX() * entity.getSpeed() * WALK_SPEED_FACTOR;
		var targetY = entity.groundY + FLY_HEIGHT;
		entity.position.y = entity.position.y * 0.85 + targetY * 0.15;

		var timer:FrameTimer = entity.getField("summonTimer");
		if (timer != null && timer.runToExpired(entity.getAttackSpeed())) {
			timer.resetTime(SUMMON_INTERVAL);
			if (entity.level.getEntityDefinition(VanillaIDs.SOULSAND) != null) {
				var pos = new Vec3(entity.position.x + 30.0 * entity.getFacingX(), entity.position.y + 80.0, entity.position.z);
				var ss = entity.level.spawn(VanillaIDs.SOULSAND, pos, entity);
				if (ss != null) {
					ss.faction = entity.faction;
				}
			}
			entity.level.playSound("cave");
			entity.shootAnimTicks = 12;
		}
	}

	override public function postDeath(entity:Entity, info:DeathInfo):Void {
		entity.level.enemiesKilled++;
		entity.level.playSound("wither_skeleton_death");
	}
}

/** 9. Soulsand (Soulsand.cs): blocking soul-sand cube dropped by Anubisand, 300 HP, 1800t timeout! */
class SoulsandBehaviour extends EntityBehaviour {
	public function new() {
		super(NamespaceID.parse(VanillaIDs.SOULSAND));
	}

	override public function init(entity:Entity):Void {
		entity.timeout = entity.properties.getInt("mvz2:maxTimeout", 1800);
		entity.state = Entity.STATE_IDLE;
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead) {
			entity.remove();
			return;
		}
		entity.velocity.x = 0.0;
	}

	override public function postDeath(entity:Entity, info:DeathInfo):Void {
		entity.level.playSound("soul_sand_break");
		entity.level.spawnVfx("fragment", entity.position.x, entity.position.y + 24.0, entity.position.z, 0x5A4638, 28.0);
		entity.remove();
	}
}

/** 10. ReverseSatellite (ReverseSatellite.cs + ReverseSatelliteBuff.cs): orbits lawn activating level.reverseMode, crashes & explodes on death! */
class ReverseSatelliteBehaviour extends EntityBehaviour {
	public static inline final FLY_HEIGHT:Float = 80.0;
	public static inline final LEAVE_TIME:Int = 900;

	public function new() {
		super(NamespaceID.parse(VanillaIDs.REVERSE_SATELLITE));
	}

	override public function init(entity:Entity):Void {
		entity.isFlying = true;
		entity.setField("leaveTimer", new FrameTimer(LEAVE_TIME));
		entity.setBool("leaving", false);
		entity.setBool("exploded", false);
		entity.velocity.set(entity.rng.nextRange(-1.0, 1.0), 0.0, entity.rng.nextRange(-1.0, 1.0));
		entity.level.reverseMode = true;
		entity.level.playSound("boon");
		entity.level.spawnEffect("seija_reverse_wave", entity.position.x, entity.position.z, {radius: 260.0});
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead) {
			entity.isFlying = false;
			if (entity.position.y <= entity.groundY + 1.0 && !entity.getBool("exploded", false)) {
				crashExplode(entity);
			}
			return;
		}
		entity.level.reverseMode = true;
		var targetY = entity.groundY + FLY_HEIGHT;
		entity.position.y = entity.position.y * 0.85 + targetY * 0.15;

		var leaving = entity.getBool("leaving", false);
		if (!leaving) {
			var lt:FrameTimer = entity.getField("leaveTimer");
			if (lt != null && lt.runToExpired()) {
				entity.setBool("leaving", true);
				leaving = true;
			}
		}

		if (leaving) {
			if (entity.velocity.x < 6.0) entity.velocity.x += 0.1;
			if (entity.position.x > (entity.level.area != null ? entity.level.area.enemySpawnX + 100.0 : 1180.0)) {
				entity.remove();
			}
		} else {
			var centerX = entity.level.gridLeftX + entity.level.maxColumnCount * entity.level.gridWidth * 0.5;
			var centerZ = entity.level.gridBottomZ + entity.level.maxLaneCount * entity.level.gridHeight * 0.5;
			if (entity.position.x > centerX + 200.0 && entity.velocity.x > -3.0) entity.velocity.x -= 0.1;
			else if (entity.position.x < centerX - 200.0 && entity.velocity.x < 3.0) entity.velocity.x += 0.1;
			if (entity.position.z > centerZ + 80.0 && entity.velocity.z > -3.0) entity.velocity.z -= 0.1;
			else if (entity.position.z < centerZ - 80.0 && entity.velocity.z < 3.0) entity.velocity.z += 0.1;

			var mag = Math.sqrt(entity.velocity.x * entity.velocity.x + entity.velocity.z * entity.velocity.z);
			if (mag > 0.001) {
				var nextMag = Math.min(4.5, mag + 0.05);
				var sc = nextMag / mag;
				entity.velocity.x *= sc;
				entity.velocity.z *= sc;
			}
		}
	}

	override public function postDeath(entity:Entity, info:DeathInfo):Void {
		entity.isFlying = false;
		entity.level.playSound("power_off");
		if (entity.position.y <= entity.groundY + 2.0) {
			crashExplode(entity);
		}
	}

	function crashExplode(entity:Entity):Void {
		entity.setBool("exploded", true);
		var mult = 1.0 + DifficultyRules.getConfig(entity.level.difficulty).reverseSatelliteDmgAdd;
		var radius = entity.getModFloat("mvz2:range", 40.0);
		var dmg = entity.getDamage() * mult;
		if (dmg > 0.0) {
			Ch3Castle.explodeArea(entity.level, entity.position, radius, entity.faction, dmg, DamageEffects.NONE, entity);
		}
		entity.level.playSound("explosion1");
		entity.level.spawnEffect("wither_explosion", entity.position.x, entity.position.z, {radius: radius + 16.0});
		entity.remove();
	}
}

/** 11. SeijaCursedDoll (SeijaCursedDoll.cs): invincible orbiter around Seija deflecting/pulling projectiles! */
class SeijaCursedDollBehaviour extends EntityBehaviour {
	public static inline final ORBIT_DISTANCE:Float = 120.0;
	public static inline final ORBIT_ANGLE_SPEED:Float = 2.0;
	public static inline final ABSORB_RADIUS:Float = 120.0;
	public static inline final ABSORB_SPEED:Float = 5.0;
	public static inline final ABSORB_MAX_SPEED:Float = 10.0;

	public function new() {
		super(NamespaceID.parse(VanillaIDs.SEIJA_CURSED_DOLL));
	}

	override public function init(entity:Entity):Void {
		entity.isInvincible = true;
		entity.isFlying = true;
		entity.setNum("orbitAngle", 0.0);
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead) {
			entity.remove();
			return;
		}
		var parent = Ch3Castle.findEntityById(entity.level, Std.int(entity.getNum("parentId", 0)));
		if (parent == null || parent.isDead) {
			entity.isInvincible = false;
			entity.die(new DeathInfo(entity, DamageEffects.MUTE));
			return;
		}
		var angle = (entity.getNum("orbitAngle", 0.0) + ORBIT_ANGLE_SPEED) % 360.0;
		entity.setNum("orbitAngle", angle);
		var rad = angle * Math.PI / 180.0;
		var tx = parent.position.x + Math.cos(rad) * ORBIT_DISTANCE;
		var tz = parent.position.z - Math.sin(rad) * ORBIT_DISTANCE;
		var ty = Math.max(parent.position.y + 40.0, entity.level.getGroundY(tx, tz) + 16.0);
		entity.position.set(tx, ty, tz);

		// Pull nearby hostile projectiles toward the cursed doll (absorbing/curving them away from Seija!)
		for (p in entity.level.entities) {
			if (p.removed || p.isDead || p.type != EntityTypes.PROJECTILE || !entity.isHostile(p)) continue;
			var dx = entity.position.x - p.position.x;
			var dy = entity.position.y - p.position.y;
			var dz = entity.position.z - p.position.z;
			var dist = Math.sqrt(dx * dx + dy * dy + dz * dz);
			if (dist > 0.001 && dist <= ABSORB_RADIUS) {
				if (dist <= 20.0) {
					p.remove();
					continue;
				}
				var curMag = Math.sqrt(p.velocity.x * p.velocity.x + p.velocity.y * p.velocity.y + p.velocity.z * p.velocity.z);
				var targetSpd = Math.min(curMag + ABSORB_SPEED, ABSORB_MAX_SPEED);
				var nvx = p.velocity.x + (dx / dist) * ABSORB_SPEED;
				var nvy = p.velocity.y + (dy / dist) * ABSORB_SPEED;
				var nvz = p.velocity.z + (dz / dist) * ABSORB_SPEED;
				var nmag = Math.sqrt(nvx * nvx + nvy * nvy + nvz * nvz);
				if (nmag > 0.001) {
					p.velocity.set(nvx / nmag * targetSpd, nvy / nmag * targetSpd, nvz / nmag * targetSpd);
				}
			}
		}
	}

	override public function postDeath(entity:Entity, info:DeathInfo):Void {
		entity.level.spawnVfx("fragment", entity.position.x, entity.position.y + 16.0, entity.position.z, 0xCC88FF, 24.0);
		entity.remove();
	}
}

// =============================================================================
// CHAPTER 3 CART: BOWL CHARIOT
// =============================================================================

/** BowlChariot (BowlChariot.cs): lane-clearing cart that also fires a piercing 100-dmg Boulder on trigger! */
class BowlChariotBehaviour extends EntityBehaviour {
	public function new() {
		super(NamespaceID.parse(VanillaIDs.BOWL_CHARIOT));
	}

	override public function init(entity:Entity):Void {
		entity.setBool("boulderLaunched", false);
	}

	override public function update(entity:Entity):Void {
		if (entity.isTriggered && !entity.getBool("boulderLaunched", false)) {
			entity.setBool("boulderLaunched", true);
			var b = entity.level.spawn(VanillaIDs.BOULDER, new Vec3(entity.position.x, entity.position.y + 16.0, entity.position.z), entity);
			if (b != null) {
				b.faction = 0;
				b.faceLeft = false;
				b.scaleX = 0.6666;
				b.scaleY = 0.6666;
				b.properties.set("mvz2:piercing", true);
				b.properties.set("mvz2:damage", 100.0);
				b.velocity.set(10.0, 0.0, 0.0);
			}
			entity.level.spawnEffect("evoke_ring", entity.position.x, entity.position.z, {color: 0xDDAA44, radius: 44.0});
		}
		if (entity.position.y < entity.groundY) {
			entity.position.y = entity.groundY;
		}
	}
}

// =============================================================================
// CHAPTER 3 MID-BOSS: SEIJA (鬼人正邪 — STAGE castle_7)
// =============================================================================

/**
 * Exact 1:1 Haxe port of Seija.cs + Seija_States.cs + BossResistance_Seija.cs + SeijaStageBehaviour.cs:
 *   - HP 2552, BossResistance_Seija (Nimble Fabric blocks >=600 burst or >=300 recent damage, up to 3 uses)
 *   - Orbiting SeijaCursedDoll absorbing/curving projectiles
 *   - 10-state machine: Appear, Idle, Danmaku (6-way rotating red/blue SeijaBullets),
 *     Camera (SeijaCameraFrame short-circuiting contraptions & clearing projectiles),
 *     Hammer (dash + Miracle Mallet crush + optional MagicBomb backflip),
 *     GapBomb (invincible warp to backline + MagicBomb throw + return warp),
 *     Frontflip, Backflip (triggers Reverse Wave: level.reverseMode + seija_reverse_wave + projectile reflection!),
 *     Fabric (invincible 30t+10t dodge), Faint (death sequence).
 */
class SeijaBehaviour extends EntityBehaviour {
	public static inline final STATE_IDLE:Int = 0;
	public static inline final STATE_APPEAR:Int = 1;
	public static inline final STATE_DANMAKU:Int = 2;
	public static inline final STATE_FAINT:Int = 3;
	public static inline final STATE_HAMMER:Int = 4;
	public static inline final STATE_GAP_BOMB:Int = 5;
	public static inline final STATE_CAMERA:Int = 6;
	public static inline final STATE_BACKFLIP:Int = 7;
	public static inline final STATE_FRONTFLIP:Int = 8;
	public static inline final STATE_FABRIC:Int = 9;

	public static inline final MAX_FABRIC_COUNT:Int = 3;
	public static inline final FABRIC_DAMAGE_THRESHOLD:Float = 300.0;
	public static inline final TAKEN_DAMAGE_FADE:Float = 300.0 / 75.0;
	public static inline final CAMERA_ENEMY_COUNT:Int = 3;
	public static inline final GAP_BOMB_ENEMY_COUNT:Int = 5;
	public static inline final BACKFLIP_ENEMY_COUNT:Int = 3;
	public static inline final REVERSE_WAVE_DURATION:Int = 150;

	public function new() {
		super(NamespaceID.parse(VanillaIDs.SEIJA));
	}

	override public function init(boss:Entity):Void {
		boss.setField("stateTimer", new FrameTimer(90));
		boss.setField("subTimer", new FrameTimer(30));
		boss.setField("fabricCd", new FrameTimer(90));
		var fcd:FrameTimer = boss.getField("fabricCd");
		if (fcd != null) fcd.frame = 0; // Ready immediately!
		boss.setField("danmakuTimer", new FrameTimer(4));
		boss.setNum("fabricCount", 0);
		boss.setNum("recentDmg", 0.0);
		boss.setNum("bulletAngle", 0.0);
		boss.setNum("prevState", STATE_IDLE);
		boss.setNum("reverseWaveTicks", 0);
		boss.setNum("faintTicks", 0);
		boss.setNum("targetId", 0);
		startState(boss, STATE_IDLE);

		// Spawn orbiting SeijaCursedDoll!
		if (boss.level.getEntityDefinition(VanillaIDs.SEIJA_CURSED_DOLL) != null) {
			var doll = boss.level.spawn(VanillaIDs.SEIJA_CURSED_DOLL, boss.position.clone(), boss);
			if (doll != null) {
				doll.faction = boss.faction;
				doll.setNum("parentId", boss.id);
				boss.setNum("dollId", doll.id);
			}
		}
	}

	public static function startState(boss:Entity, nextState:Int):Void {
		// Exit cleanups for previous states
		if (boss.state == STATE_FABRIC || boss.state == STATE_GAP_BOMB) {
			boss.isInvincible = false;
		}
		boss.state = nextState;
		boss.bossSubState = 0;
		boss.bossStateTicks = 0;
		var st:FrameTimer = boss.getField("stateTimer");
		var sub:FrameTimer = boss.getField("subTimer");

		switch (nextState) {
			case STATE_APPEAR:
				if (sub != null) sub.resetTime(30);
				setAnim(boss, "frontflip", false);
			case STATE_IDLE:
				if (st != null) st.resetTime(90);
				setAnim(boss, "idle", true);
			case STATE_DANMAKU:
				if (sub != null) sub.resetTime(30);
				setAnim(boss, "rotate1", true);
			case STATE_HAMMER:
				if (sub != null) sub.resetTime(17);
				setAnim(boss, "hammer", false);
				var target = Ch3Castle.findEntityById(boss.level, Std.int(boss.getNum("targetId", 0)));
				if (target != null && !target.isDead) {
					boss.velocity.set(
						(target.position.x - boss.position.x) / 6.6667,
						0.0,
						(target.position.z - boss.position.z) / 6.6667
					);
				}
			case STATE_GAP_BOMB:
				if (sub != null) sub.resetTime(40);
				boss.isInvincible = true;
				boss.level.playSound("gap_warp");
				setAnim(boss, "backjump_to_gap", false);
			case STATE_CAMERA:
				if (sub != null) sub.resetTime(12);
				setAnim(boss, "jumpshot", false);
			case STATE_BACKFLIP:
				boss.velocity.set(-10.0 * boss.getFacingX(), 10.0, getAdjacentLaneZSpeed(boss));
				setAnim(boss, "backflip", false);
				triggerReverseWave(boss);
			case STATE_FRONTFLIP:
				boss.velocity.set(10.0 * boss.getFacingX(), 10.0, getAdjacentLaneZSpeed(boss));
				setAnim(boss, "frontflip", false);
			case STATE_FABRIC:
				if (sub != null) sub.resetTime(30);
				boss.isInvincible = true;
				boss.velocity.set(0, 0, 0);
				setAnim(boss, "nimble_fabric", false);
			case STATE_FAINT:
				boss.isInvincible = false;
				boss.velocity.set(0, 0, 0);
				boss.setNum("faintTicks", 45);
				setAnim(boss, "faint", false);
			default:
				setAnim(boss, "idle", true);
		}
	}

	static function setAnim(boss:Entity, clip:String, loop:Bool):Void {
		boss.setStr("bossAnim", clip);
		boss.setBool("bossAnimLoop", loop);
		boss.setNum("bossAnimSpeed", 1.0);
	}

	/** Triggers Seija's Reverse Wave: flips level.reverseMode, spawns seija_reverse_wave VFX, and reverses nearby projectiles! */
	public static function triggerReverseWave(boss:Entity):Void {
		boss.level.reverseMode = true;
		boss.setNum("reverseWaveTicks", REVERSE_WAVE_DURATION);
		boss.level.playSound("boon");
		boss.level.spawnEffect("seija_reverse_wave", boss.position.x, boss.position.z, {radius: 240.0});
		// Reflect nearby player projectiles back toward contraptions!
		for (p in boss.level.entities) {
			if (p.removed || p.isDead || p.type != EntityTypes.PROJECTILE || !boss.isHostile(p)) continue;
			if (boss.position.distXZ(p.position) <= 220.0) {
				p.faction = boss.faction;
				p.velocity.x = -p.velocity.x;
				p.faceLeft = !p.faceLeft;
			}
		}
	}

	public static function canUseFabric(boss:Entity):Bool {
		if (Std.int(boss.getNum("fabricCount", 0)) >= MAX_FABRIC_COUNT) return false;
		var fcd:FrameTimer = boss.getField("fabricCd");
		return fcd != null && fcd.expired;
	}

	public static function useFabric(boss:Entity):Void {
		boss.setNum("fabricCount", Std.int(boss.getNum("fabricCount", 0)) + 1);
		var fcd:FrameTimer = boss.getField("fabricCd");
		if (fcd != null) fcd.resetTime(90);
		boss.setNum("recentDmg", 0.0);
		boss.level.playSound("nimble_fabric");
		startState(boss, STATE_FABRIC);
	}

	override public function postTakeDamage(boss:Entity, input:DamageInput, output:DamageOutput):Void {
		if (boss.isDead) return;
		// Exact BossResistance_Seija: >=600 single hit triggers Nimble Fabric & blocks damage completely!
		if (input.amount >= 600.0 && canUseFabric(boss)) {
			boss.health = Math.min(boss.maxHealth, boss.health + output.bodyDamage);
			output.bodyDamage = 0.0;
			useFabric(boss);
			return;
		}
		var recent = boss.getNum("recentDmg", 0.0) + output.bodyDamage;
		boss.setNum("recentDmg", recent);
		if (recent >= FABRIC_DAMAGE_THRESHOLD && boss.health > 0.0 && canUseFabric(boss)) {
			useFabric(boss);
		}
	}

	override public function postDeath(boss:Entity, info:DeathInfo):Void {
		boss.level.playSound("touhou_death");
		boss.level.reverseMode = false;
		boss.setNum("reverseWaveTicks", 0);
		boss.level.spawnEffect("seija_reverse_wave", boss.position.x, boss.position.z, {radius: 180.0, color: 0xFF4488});
		startState(boss, STATE_FAINT);
	}

	override public function update(boss:Entity):Void {
		boss.bossStateTicks++;

		// Decay Reverse Wave timer
		var revTicks = boss.getNum("reverseWaveTicks", 0.0);
		if (revTicks > 0.0) {
			revTicks -= 1.0;
			boss.setNum("reverseWaveTicks", revTicks);
			if (revTicks <= 0.0) {
				boss.level.reverseMode = false;
			}
		}

		// Fade recent taken damage
		var recent = Math.max(0.0, boss.getNum("recentDmg", 0.0) - TAKEN_DAMAGE_FADE);
		boss.setNum("recentDmg", recent);

		if (boss.isDead || boss.state == STATE_FAINT) {
			var ft = boss.getNum("faintTicks", 45.0) - 1.0;
			boss.setNum("faintTicks", ft);
			if (ft <= 0.0) {
				boss.level.reverseMode = false;
				boss.remove();
			}
			return;
		}

		var fcd:FrameTimer = boss.getField("fabricCd");
		if (fcd != null) fcd.run();

		switch (boss.state) {
			case STATE_APPEAR: updateAppear(boss);
			case STATE_IDLE: updateIdle(boss);
			case STATE_DANMAKU: updateDanmaku(boss);
			case STATE_HAMMER: updateHammer(boss);
			case STATE_GAP_BOMB: updateGapBomb(boss);
			case STATE_CAMERA: updateCamera(boss);
			case STATE_BACKFLIP: updateFlip(boss, true);
			case STATE_FRONTFLIP: updateFlip(boss, false);
			case STATE_FABRIC: updateFabric(boss);
			default: startState(boss, STATE_IDLE);
		}
	}

	function updateAppear(boss:Entity):Void {
		var sub:FrameTimer = boss.getField("subTimer");
		if (sub != null && sub.runToExpired()) {
			startState(boss, STATE_IDLE);
		}
	}

	function updateIdle(boss:Entity):Void {
		// Smooth lane Z snap while grounded
		if (boss.position.y <= boss.groundY + 0.5) {
			var lane = Std.int(Math.max(0, Math.min(boss.level.maxLaneCount - 1, boss.getLane())));
			var tz = boss.level.getEntityLaneZ(lane);
			if (Math.abs(tz - boss.position.z) > 5.0) {
				boss.position.z = boss.position.z * 0.5 + tz * 0.5;
			}
		}
		var st:FrameTimer = boss.getField("stateTimer");
		if (st != null && st.runToExpired()) {
			var next = pickNextState(boss);
			boss.setNum("prevState", next);
			startState(boss, next);
		}
	}

	function pickNextState(boss:Entity):Int {
		var last = Std.int(boss.getNum("prevState", STATE_IDLE));
		if (last == STATE_IDLE || last == STATE_BACKFLIP) return STATE_DANMAKU;

		var attacked = false;
		if (last == STATE_DANMAKU) {
			last = STATE_CAMERA;
			attacked = true;
			if (countCameraTargets(boss) >= CAMERA_ENEMY_COUNT) return STATE_CAMERA;
		}
		if (last == STATE_CAMERA) {
			last = STATE_HAMMER;
			attacked = true;
			var ht = findHammerTarget(boss);
			if (ht != null) {
				boss.setNum("targetId", ht.id);
				return STATE_HAMMER;
			}
		}
		if (last == STATE_HAMMER) {
			last = STATE_GAP_BOMB;
			if (shouldGapBomb(boss)) return STATE_GAP_BOMB;
		}
		if (last == STATE_GAP_BOMB) {
			last = STATE_FRONTFLIP;
			if (attacked && shouldFrontflip(boss) && canFrontflip(boss)) return STATE_FRONTFLIP;
		}
		if (last == STATE_FRONTFLIP) {
			if (attacked && shouldBackflip(boss) && canBackflip(boss)) return STATE_BACKFLIP;
		}
		return STATE_DANMAKU;
	}

	function updateDanmaku(boss:Entity):Void {
		var dt:FrameTimer = boss.getField("danmakuTimer");
		if (dt != null && dt.runToExpired()) {
			dt.resetTime(4);
			var ang = boss.getNum("bulletAngle", 0.0);
			ang = (boss.bossSubState == 1) ? ((ang - 5.0 + 360.0) % 360.0) : ((ang + 5.0) % 360.0);
			boss.setNum("bulletAngle", ang);
			var center = new Vec3(boss.position.x, boss.position.y + 44.0, boss.position.z);
			var dmg = boss.getDamage() * 0.5;
			for (i in 0...6) {
				var rad = (ang + i * 60.0) * Math.PI / 180.0;
				var b = boss.level.spawn(VanillaIDs.SEIJA_BULLET, center.clone(), boss);
				if (b != null) {
					b.faction = boss.faction;
					b.properties.set("mvz2:damage", dmg);
					b.velocity.set(Math.cos(rad) * SeijaBulletBehaviour.LIGHT_SPEED, 0.0, Math.sin(rad) * SeijaBulletBehaviour.LIGHT_SPEED);
					b.setBool("blue", boss.bossSubState == 1);
				}
			}
			boss.level.playSound("danmaku");
		}
		var sub:FrameTimer = boss.getField("subTimer");
		if (sub != null && sub.runToExpired()) {
			if (boss.bossSubState == 0) {
				boss.bossSubState = 1;
				sub.resetTime(30);
				setAnim(boss, "rotate2", true);
			} else {
				startState(boss, STATE_IDLE);
			}
		}
	}

	function updateHammer(boss:Entity):Void {
		var sub:FrameTimer = boss.getField("subTimer");
		if (sub == null || !sub.runToExpired()) return;
		if (boss.bossSubState == 0) {
			boss.bossSubState = 1;
			sub.resetTime(8);
			var smashX = boss.position.x + 20.0 * boss.getFacingX();
			var smashedAny = false;
			for (t in boss.level.entities.copy()) {
				if (!t.canBeTargeted() || !boss.isHostile(t)) continue;
				if (t.type != EntityTypes.PLANT && t.type != EntityTypes.OBSTACLE) continue;
				if (Math.abs(t.position.x - smashX) <= 36.0 && Math.abs(t.position.z - boss.position.z) <= 36.0) {
					smashedAny = true;
					var dmg = t.getModFloat("mvz2:takenCrushDamage", 10000000.0);
					var res = t.takeDamage(new DamageInput(dmg, DamageEffects.CRUSH, boss));
					if (res.fatal && t.type == EntityTypes.PLANT) boss.level.playSound("smash");
				}
			}
			if (smashedAny) {
				boss.level.screenShake(10, 15);
				boss.level.playSound("fling");
			}
		} else {
			if (countNearbyContraptions(boss, 120.0) >= BACKFLIP_ENEMY_COUNT && canBackflip(boss)) {
				var bomb = boss.level.spawn(VanillaIDs.SEIJA_MAGIC_BOMB, new Vec3(boss.position.x, boss.position.y + 44.0, boss.position.z), boss);
				if (bomb != null) {
					bomb.faction = boss.faction;
					bomb.properties.set("mvz2:damage", boss.getDamage());
					bomb.velocity.set(0.0, 5.0, 0.0);
				}
				startState(boss, STATE_BACKFLIP);
			} else {
				startState(boss, STATE_IDLE);
			}
		}
	}

	function updateGapBomb(boss:Entity):Void {
		var sub:FrameTimer = boss.getField("subTimer");
		if (sub != null) sub.run();
		switch (boss.bossSubState) {
			case 0: // Prepare -> warp to left side
				if (sub != null && sub.expired) {
					boss.bossSubState = 1;
					sub.resetTime(12);
					var tx = boss.level.gridLeftX + 40.0;
					boss.position.set(tx, boss.level.getGroundY(tx, boss.position.z), boss.position.z);
					boss.level.playSound("gap_warp");
					setAnim(boss, "out_of_gap", false);
				}
			case 1: // Throw Magic Bomb
				if (sub != null && sub.expired) {
					boss.bossSubState = 2;
					sub.resetTime(30);
					var bomb = boss.level.spawn(VanillaIDs.SEIJA_MAGIC_BOMB, new Vec3(boss.position.x, boss.position.y + 40.0, boss.position.z), boss);
					if (bomb != null) {
						bomb.faction = boss.faction;
						bomb.properties.set("mvz2:damage", boss.getDamage());
						bomb.velocity.set(-5.0 * boss.getFacingX(), 10.0, 0.0);
					}
					boss.level.playSound("fling");
					setAnim(boss, "place_bomb", false);
				}
			case 2: // Warp back to rightmost column random lane
				if (sub != null && sub.expired) {
					boss.bossSubState = 3;
					sub.resetTime(23);
					var rx = boss.level.getEntityColumnX(boss.level.maxColumnCount - 1);
					var rl = boss.rng.nextInt(0, boss.level.maxLaneCount);
					var rz = boss.level.getEntityLaneZ(rl);
					boss.position.set(rx, boss.level.getGroundY(rx, rz), rz);
					boss.level.playSound("gap_warp");
					setAnim(boss, "out_of_gap", false);
				}
			case 3: // Grounded check
				if (boss.position.y <= boss.groundY + 0.5) {
					boss.bossSubState = 4;
					if (sub != null) sub.resetTime(17);
				}
			default:
				if (sub != null && sub.expired) {
					startState(boss, STATE_IDLE);
				}
		}
	}

	function updateCamera(boss:Entity):Void {
		var sub:FrameTimer = boss.getField("subTimer");
		if (sub != null) sub.run();
		switch (boss.bossSubState) {
			case 0:
				if (sub != null && sub.expired) {
					boss.bossSubState = 1;
					var fx = boss.position.x + boss.getFacingX() * 80.0;
					var fy = boss.level.getGroundY(fx, boss.position.z);
					var frame = boss.level.spawn(Ch3Castle.EFFECT_SEIJA_CAMERA_FRAME, new Vec3(fx, fy, boss.position.z), boss);
					if (frame != null) {
						frame.faction = boss.faction;
						frame.timeout = 45;
						frame.velocity.set(boss.getFacingX() * 30.0, 0.0, 0.0);
					}
					boss.velocity.set(boss.getFacingX() * 10.0, 10.0, getAdjacentLaneZSpeed(boss));
				}
			case 1:
				if (boss.bossStateTicks > 14 && boss.position.y <= boss.groundY + 0.5) {
					if (canBackflip(boss)) {
						startState(boss, STATE_BACKFLIP);
					} else {
						boss.bossSubState = 2;
						if (sub != null) sub.resetTime(17);
						setAnim(boss, "jumpshot_land", false);
					}
				}
			default:
				if (sub != null && sub.expired) startState(boss, STATE_IDLE);
		}
	}

	function updateFlip(boss:Entity, isBackflip:Bool):Void {
		var sub:FrameTimer = boss.getField("subTimer");
		if (sub != null) sub.run();
		if (boss.bossSubState == 0) {
			if (boss.bossStateTicks > 2 && boss.position.y <= boss.groundY + 0.5) {
				boss.bossSubState = 1;
				if (sub != null) sub.resetTime(17);
				if (isBackflip) setAnim(boss, "backflip_land", false);
			}
		} else if (sub != null && sub.expired) {
			startState(boss, STATE_IDLE);
		}
	}

	function updateFabric(boss:Entity):Void {
		var sub:FrameTimer = boss.getField("subTimer");
		if (sub == null || !sub.runToExpired()) return;
		if (boss.bossSubState == 0) {
			boss.bossSubState = 1;
			sub.resetTime(10);
			setAnim(boss, "nimble_fabric_off", false);
		} else {
			if (canBackflip(boss)) startState(boss, STATE_BACKFLIP) else startState(boss, STATE_IDLE);
		}
	}

	static function getAdjacentLaneZSpeed(boss:Entity):Float {
		var lane = boss.getLane();
		var maxL = boss.level.maxLaneCount;
		var dir = if (lane <= 0) 1 else if (lane >= maxL - 1) -1 else (boss.rng.nextInt(0, 2) * 2 - 1);
		var tl = Std.int(Math.max(0, Math.min(maxL - 1, lane + dir)));
		return (boss.level.getEntityLaneZ(tl) - boss.position.z) / 16.6;
	}

	static function countCameraTargets(boss:Entity):Int {
		var cx = boss.position.x + boss.getFacingX() * 240.0;
		var c = 0;
		for (e in boss.level.entities) {
			if (!e.canBeTargeted() || e.type != EntityTypes.PLANT || !boss.isHostile(e)) continue;
			if (!e.properties.getBool("mvz2:canDeactive", true) || e.shockedTicks > 0) continue;
			if (Math.abs(e.position.x - cx) <= 80.0 && Math.abs(e.position.z - boss.position.z) <= 120.0) c++;
		}
		return c;
	}

	static function countNearbyContraptions(boss:Entity, halfBox:Float):Int {
		var c = 0;
		for (e in boss.level.entities) {
			if (!e.canBeTargeted() || !boss.isHostile(e)) continue;
			if (e.type != EntityTypes.PLANT && e.type != EntityTypes.OBSTACLE) continue;
			if (Math.abs(e.position.x - boss.position.x) <= halfBox && Math.abs(e.position.z - boss.position.z) <= halfBox) c++;
		}
		return c;
	}

	static function shouldGapBomb(boss:Entity):Bool {
		if (boss.getColumn() < boss.level.maxColumnCount - 1) return false;
		var leftX = boss.level.getEntityColumnX(1);
		var c = 0;
		for (e in boss.level.entities) {
			if (!e.canBeTargeted() || !boss.isHostile(e)) continue;
			if (e.type != EntityTypes.PLANT && e.type != EntityTypes.OBSTACLE) continue;
			if (Math.abs(e.position.x - leftX) <= 120.0 && Math.abs(e.position.z - boss.position.z) <= 120.0) c++;
		}
		return c >= GAP_BOMB_ENEMY_COUNT;
	}

	static function findHammerTarget(boss:Entity):Null<Entity> {
		var facing = boss.getFacingX();
		var best:Null<Entity> = null;
		var bestDist = Math.POSITIVE_INFINITY;
		for (e in boss.level.entities) {
			if (!e.canBeTargeted() || !boss.isHostile(e)) continue;
			if (e.type != EntityTypes.PLANT && e.type != EntityTypes.OBSTACLE) continue;
			if (Math.abs(e.position.z - boss.position.z) > 36.0) continue;
			var dx = (e.position.x - boss.position.x) * facing;
			if (dx > 0.0 && dx <= 240.0 && dx < bestDist) {
				bestDist = dx;
				best = e;
			}
		}
		return best;
	}

	static function shouldFrontflip(boss:Entity):Bool return boss.getColumn() > Std.int(Math.floor(boss.level.maxColumnCount / 2));
	static function shouldBackflip(boss:Entity):Bool return boss.getColumn() <= Std.int(Math.floor(boss.level.maxColumnCount / 2));
	static function canFrontflip(boss:Entity):Bool return boss.getColumn() > 1;
	static function canBackflip(boss:Entity):Bool return boss.getColumn() < boss.level.maxColumnCount - 2;
}

// =============================================================================
// CHAPTER 3 FINAL BOSS: WITHER & PINK WITHER (凋灵 / 粉红凋灵 — castle_11)
// =============================================================================

/**
 * Exact 1:1 Haxe port of Wither.cs + Wither_States.cs:
 *   - HP 12000, gravity 0, flying height 80 in Phase 1, BossResistance (cap 600 / decay 40/t)
 *   - Passive HP regeneration (0 on Easy, 0.5 HP/t on Normal/Hard) & periodic wither_cry (100t)
 *   - 3-Head Wither Skull volley (HEAD_MAIN 90t, HEAD_RIGHT/LEFT 60t; doubled in Boss Revenge)
 *   - Phase 1 (>50% HP): Idle (flying skull barrage) -> Charge (dash across lane; interruptible during 90t charge!) -> Eat (+300 HP per plant; GoldenApple deals 900 BYPASS damage + Stun!)
 *   - Phase 2 (<=50% HP, STATE_SWITCH): slams to ground -> 120px 1800 dmg explosion + spawns Dullahan on all other lanes + gains Wither Armor (blocks & removes all hostile projectiles!)
 *   - Phase 2 Summon (STATE_SUMMON): roars with wither_beam VFX & summons Bedserker ahead!
 *   - Death State (150t): violent shaking -> final 1800 dmg wither_explosion + clean removal!
 */
class WitherBehaviour extends EntityBehaviour {
	public static inline final STATE_IDLE:Int = 0;
	public static inline final STATE_APPEAR:Int = 1;
	public static inline final STATE_CHARGE:Int = 2;
	public static inline final STATE_DEATH:Int = 3;
	public static inline final STATE_EAT:Int = 4;
	public static inline final STATE_SWITCH:Int = 5;
	public static inline final STATE_SUMMON:Int = 6;
	public static inline final STATE_STUNNED:Int = 7;

	public static inline final PHASE_1:Int = 0;
	public static inline final PHASE_2:Int = 1;

	public static inline final CRY_INTERVAL:Int = 100;
	public static inline final FLY_HEIGHT:Float = 80.0;
	public static inline final EAT_HEALING:Float = 300.0;
	public static inline final GOLDEN_APPLE_DAMAGE:Float = 900.0;
	public static inline final MAX_SKULL_CHARGE_MAIN:Int = 90;
	public static inline final MAX_SKULL_CHARGE_SIDE:Int = 60;

	static final HEAD_OFFSETS:Array<Vec3> = [
		new Vec3(0, 128, 0),
		new Vec3(0, 104, -16),
		new Vec3(0, 104, 16)
	];

	public function new() {
		super(NamespaceID.parse(VanillaIDs.WITHER));
	}

	override public function init(boss:Entity):Void {
		boss.isFlying = true;
		boss.setField("stateTimer", new FrameTimer(300));
		boss.setField("subTimer", new FrameTimer(30));
		boss.setField("headTargets", [0, 0, 0]);
		boss.setField("skullCharges", [0.0, 0.0, 0.0]);
		boss.setNum("phase", PHASE_1);
		boss.setNum("prevState", STATE_IDLE);
		boss.setNum("targetLane", boss.getLane());
		boss.setNum("headOpen", 0.0);
		startState(boss, STATE_IDLE);
	}

	public static function appear(boss:Entity):Void {
		startState(boss, STATE_APPEAR);
		boss.level.playSound("wither_spawn");
		boss.level.playSound("wither_death");
	}

	public static function hasArmor(boss:Entity):Bool {
		return Std.int(boss.getNum("phase", PHASE_1)) == PHASE_2 && !boss.isDead;
	}

	public static function startState(boss:Entity, nextState:Int):Void {
		boss.state = nextState;
		boss.bossSubState = 0;
		boss.bossStateTicks = 0;
		var st:FrameTimer = boss.getField("stateTimer");
		var sub:FrameTimer = boss.getField("subTimer");

		switch (nextState) {
			case STATE_APPEAR:
				if (sub != null) sub.resetTime(30);
				boss.setNum("headOpen", 1.0);
				setAnim(boss, "wither_awake", false);
			case STATE_IDLE:
				var dur = boss.getBool("isBossRevenge", false) ? 600 : 300;
				if (st != null) st.resetTime(dur);
				setAnim(boss, hasArmor(boss) ? "wither_armored" : "wither_idle", true);
			case STATE_CHARGE:
				if (sub != null) sub.resetTime(15);
				var lane = findChargeLane(boss);
				boss.setNum("targetLane", lane >= 0 ? lane : boss.getLane());
				setAnim(boss, "wither_absorb", true);
			case STATE_EAT:
				if (sub != null) sub.resetTime(15);
				var lane = findEatLane(boss);
				boss.setNum("targetLane", lane >= 0 ? lane : boss.getLane());
				setAnim(boss, "wither_head_open_start", false);
			case STATE_SWITCH:
				if (st != null) st.resetTime(60);
				setAnim(boss, "wither_shake", true);
			case STATE_SUMMON:
				if (sub != null) sub.resetTime(15);
				setAnim(boss, "wither_shake", true);
			case STATE_STUNNED:
				if (st != null) st.resetTime(30);
				boss.velocity.x = 0.0;
				setAnim(boss, "wither_interrupt", false);
			case STATE_DEATH:
				if (st != null) st.resetTime(150);
				boss.velocity.set(0, 0, 0);
				boss.obsidianArmor = false;
				setAnim(boss, "wither_death", false);
			default:
				setAnim(boss, "wither_idle", true);
		}
	}

	static function setAnim(boss:Entity, clip:String, loop:Bool):Void {
		boss.setStr("bossAnim", clip);
		boss.setBool("bossAnimLoop", loop);
		boss.setNum("bossAnimSpeed", 1.0);
	}

	public static function stun(boss:Entity):Void {
		if (boss.isDead) return;
		boss.level.playSound("wither_damage");
		boss.velocity.x = 0.0;
		startState(boss, STATE_STUNNED);
	}

	override public function postTakeDamage(boss:Entity, input:DamageInput, output:DamageOutput):Void {
		if (boss.isDead) return;
		// Phase 2 Wither Armor: completely blocks hostile projectile damage!
		if (hasArmor(boss) && input.source != null && input.source.type == EntityTypes.PROJECTILE) {
			boss.health = Math.min(boss.maxHealth, boss.health + output.bodyDamage);
			output.bodyDamage = 0.0;
			input.source.remove();
			boss.level.playSound("shield_hit1");
			return;
		}
		// Taking damage while charging cancels Charge and stuns Wither!
		if (boss.state == STATE_CHARGE && boss.bossSubState == 1) {
			stun(boss);
			return;
		}
		// Bedserker explosion stuns Wither!
		if (input.source != null && input.source.definition.id.full == VanillaIDs.BEDSERKER && input.hasEffect(DamageEffects.EXPLOSION)) {
			stun(boss);
		}
	}

	override public function postDeath(boss:Entity, info:DeathInfo):Void {
		boss.level.playSound("wither_death");
		startState(boss, STATE_DEATH);
	}

	override public function postCollision(boss:Entity, other:Entity):Void {
		if (boss.removed || boss.isDead || other.removed || other.isDead) return;
		if (!boss.isHostile(other)) return;
		if (other.type != EntityTypes.PLANT && other.type != EntityTypes.OBSTACLE) return;

		if (other.isInvincible) {
			if (boss.state == STATE_CHARGE && boss.bossSubState == 2) {
				stun(boss);
			}
		} else {
			var res = other.takeDamage(new DamageInput(10000000.0, DamageEffects.CRUSH, boss));
			if (res.fatal) {
				boss.level.playSound("smash");
				var eating = (boss.state == STATE_EAT && (boss.bossSubState == 2 || boss.bossSubState == 3));
				var charging = (boss.state == STATE_CHARGE && boss.bossSubState == 2);
				if (eating || charging) {
					if (other.definition.id.full == VanillaIDs.GOLDEN_APPLE) {
						stun(boss);
						boss.takeDamage(new DamageInput(GOLDEN_APPLE_DAMAGE, DamageEffects.IGNORE_ARMOR | Entity.DAMAGE_EFFECT_BYPASS_BOSS_ARMOR, other));
					} else if (eating) {
						boss.health = Math.min(boss.maxHealth, boss.health + EAT_HEALING);
						boss.level.notifyBossHpChanged(boss);
						boss.level.spawnEffect("heal_plus", boss.position.x, boss.position.z, {radius: 48.0});
					}
				}
			}
		}
		if (boss.state == STATE_EAT && boss.bossSubState == 2) {
			finishEat(boss);
		}
	}

	static function finishEat(boss:Entity):Void {
		if (boss.state != STATE_EAT || boss.bossSubState != 2) return;
		boss.velocity.x = 0.0;
		boss.bossSubState = 3;
		var sub:FrameTimer = boss.getField("subTimer");
		if (sub != null) sub.resetTime(20);
	}

	override public function update(boss:Entity):Void {
		boss.bossStateTicks++;

		if (boss.isDead || boss.state == STATE_DEATH) {
			updateDeath(boss);
			return;
		}

		// Passive HP regeneration (0 on Easy, 0.5 HP/t on Normal/Hard)
		var regen = 0.5 * DifficultyRules.getConfig(boss.level.difficulty).witherRegen;
		if (regen > 0.0 && boss.health < boss.maxHealth) {
			boss.health = Math.min(boss.maxHealth, boss.health + regen);
			if (boss.ageTicks % 15 == 0) boss.level.notifyBossHpChanged(boss);
		}

		// Periodic Wither cry
		if (boss.ageTicks % CRY_INTERVAL == 0) {
			boss.level.playSound("wither_cry");
		}

		// Phase 2 Wither Armor: intercept & destroy incoming hostile projectiles BEFORE collision step!
		if (hasArmor(boss)) {
			boss.obsidianArmor = true;
			interceptProjectiles(boss);
		} else {
			boss.obsidianArmor = false;
		}

		switch (boss.state) {
			case STATE_APPEAR: updateAppear(boss);
			case STATE_IDLE: updateIdle(boss);
			case STATE_CHARGE: updateCharge(boss);
			case STATE_EAT: updateEat(boss);
			case STATE_SWITCH: updateSwitch(boss);
			case STATE_SUMMON: updateSummon(boss);
			case STATE_STUNNED: updateStunned(boss);
			default: startState(boss, STATE_IDLE);
		}
	}

	function interceptProjectiles(boss:Entity):Void {
		for (p in boss.level.entities) {
			if (p.removed || p.isDead || p.type != EntityTypes.PROJECTILE || !boss.isHostile(p)) continue;
			if (Math.abs(p.position.z - boss.position.z) > 48.0) continue;
			var nextX = p.position.x + p.velocity.x;
			var hitNow = boss.overlapsXZ(p);
			var hitNext = Math.abs(nextX - boss.position.x) < (boss.size.x + p.size.x) * 0.55;
			if (hitNow || hitNext) {
				p.remove();
				boss.level.playSound("shield_hit1");
				boss.level.spawnVfx("hit", boss.position.x - 24.0, boss.position.y + 64.0, boss.position.z, 0x88CCFF, 18.0);
			}
		}
	}

	function updateAppear(boss:Entity):Void {
		boss.setNum("headOpen", 1.0);
		var sub:FrameTimer = boss.getField("subTimer");
		if (sub != null && sub.runToExpired()) {
			startState(boss, STATE_IDLE);
		}
	}

	function updateIdle(boss:Entity):Void {
		// Trigger Phase 2 transition at <= 50% HP!
		if (Std.int(boss.getNum("phase", PHASE_1)) == PHASE_1 && boss.health <= boss.maxHealth * 0.5) {
			boss.setNum("phase", PHASE_2);
			startState(boss, STATE_SWITCH);
			return;
		}

		boss.setNum("headOpen", boss.getNum("headOpen", 0.0) * 0.5);

		// Movement & flying altitude
		var targetCol = boss.level.maxColumnCount - 2;
		var targetX = boss.level.getEntityColumnX(targetCol);
		var targetZ = boss.position.z;

		if (!hasArmor(boss)) {
			boss.isFlying = true;
			var relY = boss.position.y - boss.groundY;
			if (relY > 0) boss.position.y = Math.max(boss.groundY, boss.position.y - 1.0);
			if (boss.position.y - boss.groundY < FLY_HEIGHT) {
				boss.position.y = Math.min(boss.groundY + FLY_HEIGHT, boss.position.y + 7.0);
			}
			var headTargets:Array<Int> = boss.getField("headTargets");
			if (headTargets != null && headTargets.length > 0) {
				var mainT = Ch3Castle.findEntityById(boss.level, headTargets[0]);
				if (mainT != null && !mainT.isDead) {
					targetZ = mainT.position.z;
				}
			}
		} else {
			boss.isFlying = false;
			boss.position.y = Math.max(boss.groundY, boss.position.y - 4.0);
			var midLane = Std.int(Math.floor(boss.level.maxLaneCount * 0.5));
			targetZ = boss.level.getEntityLaneZ(midLane);
		}

		var dx = targetX - boss.position.x;
		var dz = targetZ - boss.position.z;
		var dist = Math.sqrt(dx * dx + dz * dz);
		if (dist > 20.0) {
			boss.position.x += (dx / dist) * 20.0;
			boss.position.z += (dz / dist) * 20.0;
		}

		// 3-Head Wither Skull targeting & barrage!
		updateHeads(boss);

		var st:FrameTimer = boss.getField("stateTimer");
		if (st != null && st.runToExpired()) {
			var next = pickNextState(boss);
			boss.setNum("prevState", next);
			startState(boss, next);
		}
	}

	function updateHeads(boss:Entity):Void {
		var headTargets:Array<Int> = boss.getField("headTargets");
		var charges:Array<Float> = boss.getField("skullCharges");
		if (headTargets == null || charges == null) return;

		var isRevenge = boss.getBool("isBossRevenge", false);
		for (head in 0...3) {
			var target = Ch3Castle.findEntityById(boss.level, headTargets[head]);
			if (target == null || target.isDead || !boss.isHostile(target)) {
				var cands = findSkullTargets(boss);
				if (cands.length > 0) {
					target = cands[boss.rng.nextInt(0, cands.length)];
					headTargets[head] = target.id;
				} else {
					headTargets[head] = 0;
				}
			}
			if (target != null && !target.isDead) {
				var maxCharge:Float = (head == 0) ? MAX_SKULL_CHARGE_MAIN : MAX_SKULL_CHARGE_SIDE;
				if (isRevenge) maxCharge *= 2.0;
				charges[head] += boss.getAttackSpeed();
				while (charges[head] >= maxCharge) {
					charges[head] -= maxCharge;
					fireSkull(boss, head, target);
				}
			}
		}
	}

	function fireSkull(boss:Entity, head:Int, target:Entity):Void {
		var off = HEAD_OFFSETS[head];
		var hpos = new Vec3(boss.position.x + off.x, boss.position.y + off.y, boss.position.z + off.z);
		var skull = boss.level.spawn(VanillaIDs.WITHER_SKULL, hpos, boss);
		if (skull != null) {
			skull.faction = boss.faction;
			skull.faceLeft = boss.faceLeft;
			skull.properties.set("mvz2:damage", boss.getDamage() * 0.75);
			var tx = target.position.x;
			var ty = target.position.y + target.size.y * 0.5;
			var tz = target.position.z;
			var dx = tx - hpos.x;
			var dy = ty - hpos.y;
			var dz = tz - hpos.z;
			var len = Math.sqrt(dx * dx + dy * dy + dz * dz);
			if (len > 0.001) {
				skull.velocity.set(dx / len * 9.0, dy / len * 9.0, dz / len * 9.0);
			} else {
				skull.velocity.set(-9.0, 0.0, 0.0);
			}
		}
		boss.level.playSound("wither_shoot");
	}

	function pickNextState(boss:Entity):Int {
		var last = Std.int(boss.getNum("prevState", STATE_IDLE));
		if (last == STATE_IDLE || last == STATE_EAT) {
			last = STATE_SUMMON;
			if (Std.int(boss.getNum("phase", PHASE_1)) == PHASE_2) return STATE_SUMMON;
		}
		if (last == STATE_SUMMON) {
			last = STATE_CHARGE;
			if (findChargeLane(boss) >= 0) return STATE_CHARGE;
		}
		if (last == STATE_CHARGE) {
			if (findEatLane(boss) >= 0) return STATE_EAT;
		}
		return STATE_IDLE;
	}

	function updateCharge(boss:Entity):Void {
		var sub:FrameTimer = boss.getField("subTimer");
		if (sub != null) sub.run();
		var level = boss.level;
		var targetLane = Std.int(boss.getNum("targetLane", boss.getLane()));

		switch (boss.bossSubState) {
			case 0: // Move to right edge of target lane
				var tx = level.getEntityColumnX(level.maxColumnCount - 1);
				var tz = level.getEntityLaneZ(targetLane);
				var ty = level.getGroundY(tx, tz);
				boss.position.set(
					boss.position.x * 0.85 + tx * 0.15,
					boss.position.y * 0.85 + ty * 0.15,
					boss.position.z * 0.85 + tz * 0.15
				);
				if (sub != null && sub.expired) {
					boss.bossSubState = 1;
					sub.resetTime(90);
					// Phase 2 charge emits warning wither_beam down the lane!
					if (hasArmor(boss)) {
						level.spawnEffect("wither_beam", boss.position.x, boss.position.z, {
							tx: level.gridLeftX,
							ty: boss.position.z,
							duration: 1.2
						});
					}
				}
			case 1: // Charging (90t, interruptible by damage!)
				boss.setNum("headOpen", boss.getNum("headOpen", 0.0) * 0.7 + 0.3);
				if (sub != null && sub.expired) {
					boss.velocity.x = boss.getFacingX() * -20.0;
					boss.bossSubState = 2;
					sub.resetTime(20);
					level.spawnEffect("wither_beam", boss.position.x, boss.position.z, {
						tx: level.gridLeftX,
						ty: boss.position.z,
						duration: 0.75
					});
				}
			case 2: // Dash across the lawn!
				var elapsed = sub != null ? (sub.maxFrame - sub.frame) : 10;
				boss.velocity.x += boss.getFacingX() * elapsed * 0.5;
				var endX = level.getEntityColumnX(0);
				if (boss.position.x + boss.velocity.x <= endX) {
					boss.position.x = endX;
					boss.velocity.x = 0.0;
					boss.bossSubState = 3;
					if (sub != null) sub.resetTime(30);
				}
			default:
				if (sub != null && sub.expired) startState(boss, STATE_IDLE);
		}
	}

	function updateEat(boss:Entity):Void {
		var sub:FrameTimer = boss.getField("subTimer");
		if (sub != null) sub.run();
		var level = boss.level;
		var targetLane = Std.int(boss.getNum("targetLane", boss.getLane()));

		switch (boss.bossSubState) {
			case 0: // Move to right edge of lane
				var tx = level.getEntityColumnX(level.maxColumnCount - 1);
				var tz = level.getEntityLaneZ(targetLane);
				var ty = level.getGroundY(tx, tz);
				boss.position.set(
					boss.position.x * 0.85 + tx * 0.15,
					boss.position.y * 0.85 + ty * 0.15,
					boss.position.z * 0.85 + tz * 0.15
				);
				if (sub != null && sub.expired) {
					boss.bossSubState = 1;
					sub.resetTime(30);
				}
			case 1: // Chomp twice warning
				var prog = sub != null ? (sub.maxFrame - sub.frame) : 0;
				if (prog == 8 || prog == 16) {
					level.playSound("shield_hit1");
				}
				if (sub != null && sub.expired) {
					boss.bossSubState = 2;
					sub.resetTime(20);
				}
			case 2: // Dash forward to eat
				var elapsed = sub != null ? (sub.maxFrame - sub.frame) : 10;
				boss.velocity.x += boss.getFacingX() * elapsed * 0.5;
				if (sub != null && sub.expired) {
					finishEat(boss);
				}
			default: // Retreat back to right column
				var elapsed = sub != null ? (sub.maxFrame - sub.frame) : 10;
				boss.velocity.x -= boss.getFacingX() * elapsed * 0.5;
				var endX = level.getEntityColumnX(level.maxColumnCount - 1);
				if (boss.position.x + boss.velocity.x >= endX) {
					boss.position.x = endX;
					boss.velocity.x = 0.0;
					startState(boss, STATE_IDLE);
				}
		}
	}

	function updateSwitch(boss:Entity):Void {
		var level = boss.level;
		var tx = level.getEntityColumnX(level.maxColumnCount - 2);
		var tz = level.getEntityLaneZ(Std.int(Math.floor(level.maxLaneCount * 0.5)));
		var ty = level.getGroundY(tx, tz) + (boss.bossSubState == 0 ? FLY_HEIGHT : 0.0);

		boss.position.set(
			boss.position.x * 0.5 + tx * 0.5,
			boss.position.y * 0.5 + ty * 0.5,
			boss.position.z * 0.5 + tz * 0.5
		);

		if (boss.bossSubState == 0) {
			var dx = tx - boss.position.x;
			var dz = tz - boss.position.z;
			if (dx * dx + dz * dz < 100.0) {
				boss.bossSubState = 1;
			}
		} else if (boss.bossSubState == 1) {
			if (boss.position.y - boss.groundY <= 2.0) {
				boss.bossSubState = 2;
				boss.isFlying = false;
				boss.position.y = boss.groundY;
				level.playSound("wither_spawn");
				level.playSound("explosion1");
				Ch3Castle.explodeArea(level, boss.position, 120.0, boss.faction, boss.getDamage() * 18.0, DamageEffects.MUTE, boss);
				level.spawnEffect("wither_explosion", boss.position.x, boss.position.z, {radius: 140.0});
				level.screenShake(16, 20);
				// Summon Dullahans on every OTHER lane!
				if (level.getEntityDefinition(VanillaIDs.DULLAHAN) != null) {
					var myLane = boss.getLane();
					for (l in 0...level.maxLaneCount) {
						if (l == myLane) continue;
						var lz = level.getEntityLaneZ(l);
						var ly = level.getGroundY(boss.position.x, lz);
						var d = level.spawn(VanillaIDs.DULLAHAN, new Vec3(boss.position.x, ly, lz), boss);
						if (d != null) d.faction = boss.faction;
					}
				}
			}
		}

		var st:FrameTimer = boss.getField("stateTimer");
		if (st != null && st.runToExpired()) {
			startState(boss, STATE_IDLE);
		}
	}

	function updateSummon(boss:Entity):Void {
		var sub:FrameTimer = boss.getField("subTimer");
		if (sub != null) sub.run();
		var level = boss.level;

		switch (boss.bossSubState) {
			case 0: // Move to center right
				var tx = level.getEntityColumnX(level.maxColumnCount - 1);
				var tz = level.getEntityLaneZ(Std.int(Math.floor(level.maxLaneCount * 0.5)));
				var ty = level.getGroundY(tx, tz);
				boss.position.set(
					boss.position.x * 0.85 + tx * 0.15,
					boss.position.y * 0.85 + ty * 0.15,
					boss.position.z * 0.85 + tz * 0.15
				);
				if (sub != null && sub.expired) {
					boss.bossSubState = 1;
					sub.resetTime(30);
					level.playSound("wither_cry");
					level.spawnEffect("wither_beam", boss.position.x, boss.position.z, {
						tx: level.gridLeftX,
						ty: boss.position.z,
						duration: 0.9
					});
				}
			case 1: // Roar -> Summon Bedserker!
				boss.setNum("headOpen", boss.getNum("headOpen", 0.0) * 0.7 + 0.3);
				if (sub != null && sub.expired) {
					boss.bossSubState = 2;
					sub.resetTime(30);
					level.playSound("wither_spawn");
					level.playSound("explosion1");
					if (level.getEntityDefinition(VanillaIDs.BEDSERKER) != null) {
						var lane = Std.int(Math.max(0, Math.min(level.maxLaneCount - 1, boss.getLane())));
						var sx = boss.position.x + boss.getFacingX() * 80.0;
						var sz = level.getEntityLaneZ(lane);
						var sy = level.getGroundY(sx, sz);
						var bed = level.spawn(VanillaIDs.BEDSERKER, new Vec3(sx, sy, sz), boss);
						if (bed != null) {
							bed.faction = boss.faction;
							level.spawnEffect("wither_explosion", sx, sz, {radius: 64.0});
						}
					}
				}
			default:
				boss.setNum("headOpen", boss.getNum("headOpen", 0.0) * 0.7);
				if (sub != null && sub.expired) startState(boss, STATE_IDLE);
		}
	}

	function updateStunned(boss:Entity):Void {
		boss.setNum("headOpen", boss.getNum("headOpen", 0.0) * 0.7 + 0.3);
		var st:FrameTimer = boss.getField("stateTimer");
		if (st != null && st.runToExpired()) {
			startState(boss, STATE_IDLE);
		}
	}

	function updateDeath(boss:Entity):Void {
		boss.setNum("headOpen", boss.getNum("headOpen", 0.0) * 0.7 + 0.3);
		if (boss.bossStateTicks % 20 == 0) {
			boss.level.spawnEffect("wither_explosion", boss.position.x + boss.rng.nextRange(-28, 28), boss.position.z, {radius: 48.0});
		}
		var st:FrameTimer = boss.getField("stateTimer");
		if (st != null && st.runToExpired()) {
			boss.level.playSound("wither_death");
			boss.level.playSound("explosion1");
			Ch3Castle.explodeArea(boss.level, boss.position, 120.0, boss.faction, boss.getDamage() * 18.0, DamageEffects.MUTE, boss);
			boss.level.spawnEffect("wither_explosion", boss.position.x, boss.position.z, {radius: 160.0});
			boss.level.screenShake(20, 30);
			boss.remove();
		}
	}

	static function findSkullTargets(boss:Entity):Array<Entity> {
		var out:Array<Entity> = [];
		for (e in boss.level.entities) {
			if (!e.canBeTargeted() || !boss.isHostile(e)) continue;
			if (e.type != EntityTypes.PLANT && e.type != EntityTypes.OBSTACLE) continue;
			if (Ch3Castle.isInLawnBounds(e)) out.push(e);
		}
		return out;
	}

	static function findChargeLane(boss:Entity):Int {
		var lanes:Array<Int> = [];
		for (e in findSkullTargets(boss)) {
			var l = e.getLane();
			if (lanes.indexOf(l) < 0) lanes.push(l);
		}
		if (lanes.length == 0) return -1;
		return lanes[boss.rng.nextInt(0, lanes.length)];
	}

	static function findEatLane(boss:Entity):Int {
		var rightX = boss.level.getEntityColumnX(boss.level.maxColumnCount - 1);
		var lanes:Array<Int> = [];
		for (e in findSkullTargets(boss)) {
			var dx = (e.position.x - rightX) * boss.getFacingX();
			if (dx >= -20.0 && dx <= 320.0) {
				var l = e.getLane();
				if (lanes.indexOf(l) < 0) lanes.push(l);
			}
		}
		if (lanes.length == 0) return -1;
		return lanes[boss.rng.nextInt(0, lanes.length)];
	}
}

/** PinkWither (PinkWither.cs): friendly/invincible ascending pink wither variant removing itself at y > 800! */
class PinkWitherBehaviour extends EntityBehaviour {
	public static inline final CRY_INTERVAL:Int = 100;

	public function new() {
		super(NamespaceID.parse(VanillaIDs.PINK_WITHER));
	}

	override public function init(boss:Entity):Void {
		boss.isFlying = true;
		boss.isInvincible = true;
		boss.isInvisible = true;
		boss.setStr("bossAnim", "wither_idle");
		boss.setBool("bossAnimLoop", true);
	}

	override public function update(boss:Entity):Void {
		if (boss.isDead) {
			boss.remove();
			return;
		}
		if (boss.ageTicks % CRY_INTERVAL == 0) {
			boss.level.playSound("wither_cry");
			boss.level.spawnEffect("heal_plus", boss.position.x, boss.position.z, {color: 0xFF88CC, radius: 44.0});
		}
		boss.velocity.y += 0.1;
		if (boss.position.y > 800.0) {
			boss.remove();
		}
	}
}
