package mvz2.vanilla.chapters;

import mvz2.vanilla.VanillaContent;
import mvz2.vanilla.VanillaIDs;
import mvz2.vanilla.stages.StageRegistry;
import pvzengine.base.NamespaceID;
import pvzengine.level.Buff;
import pvzengine.level.Damage.DamageEffects;
import pvzengine.level.Damage.DamageInput;
import pvzengine.level.Damage.DamageOutput;
import pvzengine.level.Damage.DeathInfo;
import pvzengine.level.Entity;
import pvzengine.level.EntityBehaviour;
import pvzengine.level.EntityDefinition;
import pvzengine.level.EntityTypes;
import pvzengine.level.LawnGrid;
import pvzengine.level.LevelEngine;
import pvzengine.level.SeedPack;
import pvzengine.tools.FrameTimer;
import pvzengine.tools.Vec3;

/**
 * Exact 1:1 Haxe port of MVZ2 release-0.7 Chapter 4 — Mausoleum (梦殿大祀庙):
 *
 * 1. ALL 9 Chapter 4 Contraptions (+ ErrorBlock):
 *    - NoteBlock (`mvz2:note_block`): bouncing/growing/recharging Notes, Loud Evoke, Boss-Roar Amplified Counter!
 *    - LightningOrb (`mvz2:lightning_orb`): 3000 HP suspension shield absorbing projectiles (+100 HP) & Evoke damage-absorb thunder burst!
 *    - Splitenser (`mvz2:splitenser`): forward single + backward 2-burst dispenser, Evoke dual rapid-fire + LargeArrow finisher!
 *    - Devourer (`mvz2:devourer`): removes MonsterSpawner (-> Emerald) or contraption (-> BlueprintPickup), Evoke invincible Pacman Ghost!
 *    - CommandBlock (`mvz2:command_block`): imitates target contraption (or ErrorBlock on failure) with pre-Trigger/pre-Evoke forwarding!
 *    - Hellfire (`mvz2:hellfire`): ignites friendly arrows (2x / 3x Cursed + 2/3 fire splash), melts IceBolts, Evoke CursedMeteor!
 *    - Necrotombstone (`mvz2:necrotombstone`): rises friendly SkeletonWarriors every 450t (cap 30), Evoke rises 3 friendly SkeletonMages!
 *    - BlackHoleBomb (`mvz2:black_hole_bomb`): Trigger -> 30t fuse -> Blackhole vortex; Evoke -> AnnihilationField instakill (incl. Spawners)!
 *    - DesirePot (`mvz2:desire_pot`): duplicates up to 3 Starshards from carriers via DesireLump, Evoke copies last 2 charged blueprints (or Fatigue)!
 *
 * 2. ALL Chapter 4 Enemies (+ Token Enemies):
 *    - SkeletonWarrior (`mvz2:skeleton_warrior`): Helmet (300) + Shield (200) bone fighter (hostile or friendly ally).
 *    - SkeletonMage (`mvz2:skeleton_mage`): Fire (Fireball splash), Frost (IceBolt chill), Lightning (3x zigzag ChargedBolt).
 *    - TalismanZombie (`mvz2:talisman_zombie`): 350 HP hopping Jiangshi with 100% melee lifesteal.
 *    - WickedHermitZombie (`mvz2:wicked_hermit_zombie`): spawns companion TalismanZombie; Gap-Warps to col 0 facing right when companion dies/charmed!
 *    - ShikaisenZombie (`mvz2:shikaisen_zombie`): plants ShikaisenStaff at <= 50% HP.
 *    - ShikaisenStaff (`mvz2:shikaisen_staff`): 1200 HP stationary staff, 10x FIRE weakness, revives dying allies in 120px draining own HP!
 *    - EmperorZombie (`mvz2:emperor_zombie`): periodically grants 1-hit DivineShield to up to 10 allies in 120px!
 *    - BoneWall (`mvz2:bone_wall`) & Soulsand (`mvz2:soulsand`): stationary timed token enemies.
 *
 * 3. Chapter 4 Obstacle, Cart & Projectiles/Effects:
 *    - MonsterSpawner (`mvz2:monster_spawner`): invincible/untargetable obstacle triggered 60t after each Huge Wave (spawns in 3x3).
 *    - Ballista (`mvz2:ballista`) + CrossbowBolt (`mvz2:crossbow_bolt`): stationary lane-clearing piercing bolt (58,115,310 dmg).
 *    - Note, Fireball, IceBolt, ChargedBolt, ReflectionBullet, LargeArrow, HellfireIgnitedArrow, Blackhole, AnnihilationField,
 *      CursedMeteor, DesireLump, ZombieBlock, MummyGas.
 *
 * 4. Chapter 4 Boss (`mausoleum_11` + `the_giants_revenge`):
 *    - TheGiant (`mvz2:the_giant`) + TheGiantSnakeTail (`mvz2:the_giant_snake_tail`):
 *      Exact 3-Phase 13-State machine (Appear, Idle, Disassembly [Fly/Jump], Eyes, Arms, Roar, Breath, Pacman, Snake, Stunned,
 *      Faint [Phase 3 Revival at 0.4x HP + mausoleum_boss_2 BGM], Chase, Death), BossResistance_TheGiant Malleable scaling,
 *      Boss HP theme `"the_giant"`, and full death sequence.
 */
class Ch4Mausoleum {
	public static inline final CHAPTER_ID = "mausoleum";

	// Additional Ch4 effect IDs present in entities.xml
	public static inline final EFFECT_CURSED_METEOR = "mvz2:cursed_meteor";
	public static inline final EFFECT_DESIRE_LUMP = "mvz2:desire_lump";
	public static inline final EFFECT_ZOMBIE_BLOCK = "mvz2:zombie_block";

	static final SPAWNER_DELAY_TICKS = 60; // DelayedSpawnerTriggerBuff.MAX_TIMEOUT

	// Tracks per-level huge wave trigger countdowns for MonsterSpawner (1:1 DelayedSpawnerTriggerBuff)
	static var lastTrackedLevel:Null<LevelEngine> = null;
	static var lastTrackedTick:Int = -1;
	static var lastTrackedWave:Int = -1;
	static final pendingSpawnerTimers:Array<Int> = [];

	/** Registers Chapter 4 Mausoleum into VanillaContent's Wave 3 chapter hook registry. */
	public static function register():Void {
		VanillaContent.registerChapterHooks({
			chapterId: CHAPTER_ID,
			register: registerEntities,
			onStageStart: onStageStart,
			onStageUpdate: onStageUpdate,
			onBossSpawn: onBossSpawn
		});
	}

	/** Registers TheGiant boss spawn hooks directly on a StageRegistry instance (for mausoleum_11 & the_giants_revenge). */
	public static function registerBossHooks(registry:StageRegistry):Void {
		if (registry == null) return;
		var hook = function(level:LevelEngine, spec:StageSpec):Null<Entity> {
			return spawnTheGiant(level, spec != null ? spec.id : VanillaIDs.STAGE_MAUSOLEUM_11);
		};
		registry.registerBossSpawnHook(VanillaIDs.STAGE_MAUSOLEUM_11, hook);
		registry.registerBossSpawnHook(VanillaIDs.STAGE_THE_GIANTS_REVENGE, hook);
		registry.registerBossSpawnHook(VanillaIDs.THE_GIANT, hook);
	}

	/** Registers all Chapter 4 contraptions, enemies, obstacles, carts, projectiles, effects, and bosses on a LevelEngine. */
	public static function registerEntities(engine:LevelEngine):Void {
		// -----------------------------------------------------------------
		// 1. ALL 9 CHAPTER 4 MAUSOLEUM CONTRAPTIONS (+ ErrorBlock)
		// -----------------------------------------------------------------
		var nbDef = VanillaContent.registerContraption(engine, VanillaIDs.NOTE_BLOCK, new NoteBlockBehaviour(), {
			cost: 150,
			maxHealth: 300.0,
			damage: 3.0,
			rechargeId: VanillaIDs.RECHARGE_SHORT
		});
		ensureDefaultProp(nbDef, "mvz2:range", 335.0);
		ensureDefaultProp(nbDef, "mvz2:shotOffset", new Vec3(25, 30, 0));
		ensureDefaultProp(nbDef, "mvz2:shotVelocity", new Vec3(10, 0, 0));
		ensureDefaultProp(nbDef, "mvz2:projectileId", NamespaceID.parse(VanillaIDs.NOTE));
		ensureDefaultProp(nbDef, "mvz2:size", new Vec3(48, 48, 48));
		ensureDefaultProp(nbDef, "mvz2:shell", NamespaceID.parse("mvz2:wood"));

		var loDef = VanillaContent.registerContraption(engine, VanillaIDs.LIGHTNING_ORB, new LightningOrbBehaviour(), {
			cost: 75,
			maxHealth: 3000.0,
			rechargeId: VanillaIDs.RECHARGE_LONG,
			placement: "mvz2:suspension"
		});
		ensureDefaultProp(loDef, "mvz2:size", new Vec3(48, 48, 48));
		ensureDefaultProp(loDef, "mvz2:canDeactive", false);
		ensureDefaultProp(loDef, "mvz2:isLightSource", true);
		ensureDefaultProp(loDef, "mvz2:lightRange", new Vec3(80, 80, 80));
		ensureDefaultProp(loDef, "mvz2:lightColor", "#00BBFF");

		var spDef = VanillaContent.registerContraption(engine, VanillaIDs.SPLITENSER, new SplitenserBehaviour(), {
			cost: 125,
			maxHealth: 300.0,
			damage: 20.0,
			rechargeId: VanillaIDs.RECHARGE_SHORT
		});
		ensureDefaultProp(spDef, "mvz2:shotOffset", new Vec3(25, 30, 0));
		ensureDefaultProp(spDef, "mvz2:shotVelocity", new Vec3(10, 0, 0));
		ensureDefaultProp(spDef, "mvz2:projectileId", NamespaceID.parse(VanillaIDs.ARROW));
		ensureDefaultProp(spDef, "mvz2:size", new Vec3(32, 48, 32));

		var dvDef = VanillaContent.registerContraption(engine, VanillaIDs.DEVOURER, new DevourerBehaviour(), {
			cost: 75,
			maxHealth: 300.0,
			damage: 100.0,
			rechargeId: VanillaIDs.RECHARGE_SHORT,
			placement: "mvz2:devourer",
			gridLayers: [LawnGrid.LAYER_TOOL]
		});
		ensureDefaultProp(dvDef, "mvz2:gravity", 0.0);
		ensureDefaultProp(dvDef, "mvz2:canDeactive", false);
		ensureDefaultProp(dvDef, "mvz2:size", new Vec3(48, 48, 48));

		var cbDef = VanillaContent.registerContraption(engine, VanillaIDs.COMMAND_BLOCK, new CommandBlockBehaviour(), {
			cost: 0,
			maxHealth: 300.0,
			rechargeId: VanillaIDs.RECHARGE_NONE,
			isTriggerable: true,
			onTrigger: CommandBlockBehaviour.handleTrigger
		});
		ensureDefaultProp(cbDef, "mvz2:canDeactive", false);
		ensureDefaultProp(cbDef, "mvz2:size", new Vec3(48, 48, 48));
		ensureDefaultProp(cbDef, "mvz2:shell", NamespaceID.parse("mvz2:metal"));

		if (!engine.behaviourDefs.exists(VanillaIDs.ERROR_BLOCK)) {
			var ebDef = VanillaContent.registerContraption(engine, VanillaIDs.ERROR_BLOCK, new Ch4ErrorBlockBehaviour(), {
				cost: 0,
				maxHealth: 300.0,
				rechargeId: VanillaIDs.RECHARGE_NONE
			});
			ensureDefaultProp(ebDef, "mvz2:size", new Vec3(48, 48, 48));
		}

		var hfDef = VanillaContent.registerContraption(engine, VanillaIDs.HELLFIRE, new HellfireBehaviour(), {
			cost: 175,
			maxHealth: 300.0,
			rechargeId: VanillaIDs.RECHARGE_SHORT
		});
		ensureDefaultProp(hfDef, "mvz2:canDeactive", false);
		ensureDefaultProp(hfDef, "mvz2:isFire", true);
		ensureDefaultProp(hfDef, "mvz2:isLightSource", true);
		ensureDefaultProp(hfDef, "mvz2:lightRange", new Vec3(80, 80, 80));
		ensureDefaultProp(hfDef, "mvz2:lightColor", "#FFAA00");
		ensureDefaultProp(hfDef, "mvz2:size", new Vec3(32, 32, 32));

		var ntDef = VanillaContent.registerContraption(engine, VanillaIDs.NECROTOMBSTONE, new NecrotombstoneBehaviour(), {
			cost: 125,
			maxHealth: 300.0,
			rechargeId: VanillaIDs.RECHARGE_LONG,
			placement: "mvz2:buried",
			gridLayers: [LawnGrid.LAYER_MAIN, LawnGrid.LAYER_CARRIER]
		});
		ensureDefaultProp(ntDef, "mvz2:nocturnal", true);
		ensureDefaultProp(ntDef, "mvz2:anchored_contraption", true);
		ensureDefaultProp(ntDef, "mvz2:size", new Vec3(48, 48, 48));

		var bhDef = VanillaContent.registerContraption(engine, VanillaIDs.BLACK_HOLE_BOMB, new BlackHoleBombBehaviour(), {
			cost: 125,
			maxHealth: 300.0,
			damage: 100.0,
			rechargeId: VanillaIDs.RECHARGE_LONG,
			isTriggerable: true,
			onTrigger: BlackHoleBombBehaviour.handleTrigger
		});
		ensureDefaultProp(bhDef, "mvz2:range", 120.0);
		ensureDefaultProp(bhDef, "mvz2:canDeactive", false);
		ensureDefaultProp(bhDef, "mvz2:size", new Vec3(48, 48, 48));

		var dpDef = VanillaContent.registerContraption(engine, VanillaIDs.DESIRE_POT, new DesirePotBehaviour(), {
			cost: 125,
			maxHealth: 300.0,
			rechargeId: VanillaIDs.RECHARGE_LONG
		});
		ensureDefaultProp(dpDef, "mvz2:canDeactive", false);
		ensureDefaultProp(dpDef, "mvz2:deathSound", NamespaceID.parse("mvz2:pot_break"));
		ensureDefaultProp(dpDef, "mvz2:size", new Vec3(30, 54, 30));

		// -----------------------------------------------------------------
		// 2. ALL CHAPTER 4 MAUSOLEUM ENEMIES (+ Token Enemies)
		// -----------------------------------------------------------------
		var swDef = VanillaContent.registerEnemy(engine, VanillaIDs.SKELETON_WARRIOR, new SkeletonWarriorBehaviour(), {
			maxHealth: 200.0,
			damage: 100.0,
			speed: 1.0,
			startingArmor: VanillaIDs.SKELETON_WARRIOR_HELMET,
			startingShield: VanillaIDs.SKELETON_WARRIOR_SHIELD,
			shell: "mvz2:bone",
			includeCoreBehaviour: false
		});
		ensureEnemyCore(engine, swDef);
		ensureDefaultProp(swDef, "mvz2:deathSound", NamespaceID.parse("mvz2:skeleton_death"));

		var smDef = VanillaContent.registerEnemy(engine, VanillaIDs.SKELETON_MAGE, new SkeletonMageBehaviour(), {
			maxHealth: 200.0,
			damage: 100.0,
			speed: 1.0,
			shell: "mvz2:bone",
			includeCoreBehaviour: false
		});
		stripBehaviourId(smDef, "mvz2:enemy_common");
		ensureDefaultProp(smDef, "mvz2:range", 80000.0);
		ensureDefaultProp(smDef, "mvz2:shotOffset", new Vec3(10, 54, 0));
		ensureDefaultProp(smDef, "mvz2:shotVelocity", new Vec3(15, 0, 0));
		ensureDefaultProp(smDef, "mvz2:deathSound", NamespaceID.parse("mvz2:skeleton_death"));

		var tzDef = VanillaContent.registerEnemy(engine, VanillaIDs.TALISMAN_ZOMBIE, new TalismanZombieBehaviour(), {
			maxHealth: 350.0,
			damage: 100.0,
			speed: 1.0,
			shell: "mvz2:flesh",
			includeCoreBehaviour: false
		});
		stripBehaviourId(tzDef, "mvz2:enemy_common");
		ensureDefaultProp(tzDef, "mvz2:gravity", 1.0);
		ensureDefaultProp(tzDef, "mvz2:friction", 0.15);

		var whDef = VanillaContent.registerEnemy(engine, VanillaIDs.WICKED_HERMIT_ZOMBIE, new WickedHermitZombieBehaviour(), {
			maxHealth: 200.0,
			damage: 100.0,
			speed: 1.0,
			startingArmor: VanillaIDs.WICKED_HERMIT_HAT,
			shell: "mvz2:flesh",
			includeCoreBehaviour: false
		});
		ensureEnemyCore(engine, whDef);

		var szDef = VanillaContent.registerEnemy(engine, VanillaIDs.SHIKAISEN_ZOMBIE, new ShikaisenZombieBehaviour(), {
			maxHealth: 200.0,
			damage: 100.0,
			speed: 1.0,
			shell: "mvz2:flesh",
			includeCoreBehaviour: false
		});
		ensureEnemyCore(engine, szDef);

		var ssDef = VanillaContent.registerEnemy(engine, VanillaIDs.SHIKAISEN_STAFF, new ShikaisenStaffBehaviour(), {
			maxHealth: 1200.0,
			damage: 0.0,
			speed: 0.0,
			shell: "mvz2:wood",
			includeCoreBehaviour: false
		});
		stripBehaviourId(ssDef, "mvz2:enemy_common");
		ensureDefaultProp(ssDef, "mvz2:range", 120.0);
		ensureDefaultProp(ssDef, "mvz2:maxTimeout", 1800);
		ensureDefaultProp(ssDef, "mvz2:size", new Vec3(10, 56, 10));
		ensureDefaultProp(ssDef, "mvz2:deathSound", NamespaceID.parse("mvz2:wood"));

		var ezDef = VanillaContent.registerEnemy(engine, VanillaIDs.EMPEROR_ZOMBIE, new EmperorZombieBehaviour(), {
			maxHealth: 200.0,
			damage: 100.0,
			speed: 1.0,
			startingArmor: VanillaIDs.EMPEROR_CROWN,
			shell: "mvz2:flesh",
			includeCoreBehaviour: false
		});
		ensureEnemyCore(engine, ezDef);

		if (!engine.behaviourDefs.exists(VanillaIDs.BONE_WALL)) {
			var bwDef = VanillaContent.registerEnemy(engine, VanillaIDs.BONE_WALL, new Ch4BoneWallBehaviour(), {
				maxHealth: 350.0,
				damage: 0.0,
				speed: 0.0,
				shell: "mvz2:bone",
				includeCoreBehaviour: false
			});
			stripBehaviourId(bwDef, "mvz2:enemy_common");
			ensureDefaultProp(bwDef, "mvz2:maxTimeout", 240);
			ensureDefaultProp(bwDef, "mvz2:size", new Vec3(80, 80, 60));
			ensureDefaultProp(bwDef, "mvz2:deathSound", NamespaceID.parse("mvz2:bone_wall_destroyed"));
		}

		if (!engine.behaviourDefs.exists(VanillaIDs.SOULSAND)) {
			var sandDef = VanillaContent.registerEnemy(engine, VanillaIDs.SOULSAND, new Ch4SoulsandBehaviour(), {
				maxHealth: 300.0,
				damage: 0.0,
				speed: 0.0,
				shell: "mvz2:sand",
				includeCoreBehaviour: false
			});
			stripBehaviourId(sandDef, "mvz2:enemy_common");
			ensureDefaultProp(sandDef, "mvz2:maxTimeout", 1800);
			ensureDefaultProp(sandDef, "mvz2:size", new Vec3(48, 48, 48));
			ensureDefaultProp(sandDef, "mvz2:deathSound", NamespaceID.parse("mvz2:soul_sand_break"));
		}

		// -----------------------------------------------------------------
		// 3. MONSTER SPAWNER OBSTACLE & BALLISTA CART
		// -----------------------------------------------------------------
		var msDef = ensureEntityDef(engine, VanillaIDs.MONSTER_SPAWNER, EntityTypes.OBSTACLE);
		ensureDefaultProp(msDef, "mvz2:maxHealth", 1800.0);
		ensureDefaultProp(msDef, "mvz2:size", new Vec3(48, 48, 48));
		ensureDefaultProp(msDef, "mvz2:shell", NamespaceID.parse("mvz2:metal"));
		ensureDefaultProp(msDef, "mvz2:faction", 1);
		ensureDefaultProp(msDef, "mvz2:gridLayers", [NamespaceID.parse(LawnGrid.LAYER_MAIN), NamespaceID.parse(LawnGrid.LAYER_CARRIER)]);
		attachBehaviour(engine, msDef, new MonsterSpawnerBehaviour());

		var balDef = VanillaContent.registerCart(engine, VanillaIDs.BALLISTA, new BallistaBehaviour(), {
			includeCommonBehaviour: false
		});
		stripBehaviourId(balDef, "mvz2:cart_common");
		ensureDefaultProp(balDef, "mvz2:damage", 58115310.0);
		ensureDefaultProp(balDef, "mvz2:shotOffset", new Vec3(25, 30, 0));
		ensureDefaultProp(balDef, "mvz2:shotVelocity", new Vec3(20, 0, 0));
		ensureDefaultProp(balDef, "mvz2:shootSound", NamespaceID.parse("mvz2:fling"));
		ensureDefaultProp(balDef, "mvz2:projectileId", NamespaceID.parse(VanillaIDs.CROSSBOW_BOLT));

		// -----------------------------------------------------------------
		// 4. CHAPTER 4 PROJECTILES, EFFECTS & PICKUPS
		// -----------------------------------------------------------------
		var noteDef = VanillaContent.registerProjectile(engine, VanillaIDs.NOTE, new NoteProjectileBehaviour(), {
			damage: 5.0,
			gravity: 0.0,
			maxTimeout: 900,
			includeCommonBehaviour: false
		});
		stripBehaviourId(noteDef, "mvz2:projectile_common");
		ensureDefaultProp(noteDef, "mvz2:size", new Vec3(32, 32, 32));

		var boltDef = VanillaContent.registerProjectile(engine, VanillaIDs.CROSSBOW_BOLT, new CrossbowBoltBehaviour(), {
			damage: 58115310.0,
			gravity: 0.0,
			maxTimeout: 900,
			includeCommonBehaviour: false
		});
		stripBehaviourId(boltDef, "mvz2:projectile_common");
		ensureDefaultProp(boltDef, "mvz2:size", new Vec3(32, 5, 5));

		var fbDef = VanillaContent.registerProjectile(engine, VanillaIDs.FIREBALL, new FireballProjectileBehaviour(), {
			damage: 80.0,
			gravity: 0.0,
			maxTimeout: 900,
			includeCommonBehaviour: false
		});
		stripBehaviourId(fbDef, "mvz2:projectile_common");
		ensureDefaultProp(fbDef, "mvz2:isFire", true);
		ensureDefaultProp(fbDef, "mvz2:size", new Vec3(24, 24, 24));

		var ibDef = VanillaContent.registerProjectile(engine, VanillaIDs.ICE_BOLT, new IceBoltProjectileBehaviour(), {
			damage: 20.0,
			gravity: 0.0,
			maxTimeout: 900,
			includeCommonBehaviour: false
		});
		stripBehaviourId(ibDef, "mvz2:projectile_common");
		ensureDefaultProp(ibDef, "mvz2:is_frost", true);
		ensureDefaultProp(ibDef, "mvz2:size", new Vec3(52, 16, 16));

		var cboltDef = VanillaContent.registerProjectile(engine, VanillaIDs.CHARGED_BOLT, new ChargedBoltProjectileBehaviour(), {
			damage: 20.0,
			gravity: 0.0,
			maxTimeout: 900,
			includeCommonBehaviour: false
		});
		stripBehaviourId(cboltDef, "mvz2:projectile_common");
		ensureDefaultProp(cboltDef, "mvz2:size", new Vec3(52, 52, 52));

		var rbDef = VanillaContent.registerProjectile(engine, VanillaIDs.REFLECTION_BULLET, new ReflectionBulletBehaviour(), {
			damage: 300.0,
			gravity: 0.0,
			maxTimeout: 900,
			includeCommonBehaviour: false
		});
		stripBehaviourId(rbDef, "mvz2:projectile_common");
		ensureDefaultProp(rbDef, "mvz2:size", new Vec3(32, 32, 32));

		var laDef = VanillaContent.registerProjectile(engine, VanillaIDs.LARGE_ARROW, new LargeArrowBehaviour(), {
			damage: 600.0,
			gravity: 0.0,
			maxTimeout: 900,
			includeCommonBehaviour: false
		});
		stripBehaviourId(laDef, "mvz2:projectile_common");
		ensureDefaultProp(laDef, "mvz2:size", new Vec3(48, 24, 24));

		// Prepend Ch4HellfireIgnitedArrowBehaviour to mvz2:arrow so fire bonus & splash execute before projectile removal!
		var arrowDef = ensureEntityDef(engine, VanillaIDs.ARROW, EntityTypes.PROJECTILE);
		var igniteBeh = new Ch4HellfireIgnitedArrowBehaviour();
		engine.registerBehaviour(igniteBeh);
		prependBehaviourId(arrowDef, igniteBeh);

		// Effects (Blackhole, AnnihilationField, CursedMeteor, DesireLump, ZombieBlock, MummyGas)
		var bhEff = ensureEntityDef(engine, VanillaIDs.BLACKHOLE, EntityTypes.EFFECT);
		ensureDefaultProp(bhEff, "mvz2:maxTimeout", 245);
		ensureDefaultProp(bhEff, "mvz2:range", 120.0);
		ensureDefaultProp(bhEff, "mvz2:damage", 1.0);
		attachBehaviour(engine, bhEff, new BlackholeEffectBehaviour());

		var afEff = ensureEntityDef(engine, VanillaIDs.ANNIHILATION_FIELD, EntityTypes.EFFECT);
		ensureDefaultProp(afEff, "mvz2:maxTimeout", 35);
		ensureDefaultProp(afEff, "mvz2:range", 120.0);
		attachBehaviour(engine, afEff, new AnnihilationFieldEffectBehaviour());

		var cmEff = ensureEntityDef(engine, EFFECT_CURSED_METEOR, EntityTypes.EFFECT);
		ensureDefaultProp(cmEff, "mvz2:gravity", 5.0);
		ensureDefaultProp(cmEff, "mvz2:range", 40.0);
		ensureDefaultProp(cmEff, "mvz2:damage", 1800.0);
		ensureDefaultProp(cmEff, "mvz2:isFire", true);
		attachBehaviour(engine, cmEff, new CursedMeteorEffectBehaviour());

		var dlEff = ensureEntityDef(engine, EFFECT_DESIRE_LUMP, EntityTypes.EFFECT);
		ensureDefaultProp(dlEff, "mvz2:maxTimeout", 30);
		attachBehaviour(engine, dlEff, new DesireLumpEffectBehaviour());

		var zbEff = ensureEntityDef(engine, EFFECT_ZOMBIE_BLOCK, EntityTypes.EFFECT);
		ensureDefaultProp(zbEff, "mvz2:damage", 50.0);
		ensureDefaultProp(zbEff, "mvz2:size", new Vec3(80, 80, 80));
		ensureDefaultProp(zbEff, "mvz2:faction", 1);
		attachBehaviour(engine, zbEff, new ZombieBlockEffectBehaviour());

		var mgEff = ensureEntityDef(engine, VanillaIDs.MUMMY_GAS, EntityTypes.EFFECT);
		ensureDefaultProp(mgEff, "mvz2:maxTimeout", 270);
		ensureDefaultProp(mgEff, "mvz2:damage", 1.0);
		ensureDefaultProp(mgEff, "mvz2:size", new Vec3(240, 70, 40));
		ensureDefaultProp(mgEff, "mvz2:gravity", 0.0);
		attachBehaviour(engine, mgEff, new MummyGasEffectBehaviour());

		// Ensure blueprint_pickup exists as a pickup entity for Devourer & DesirePot
		VanillaContent.registerPickup(engine, VanillaIDs.BLUEPRINT_PICKUP, null, {
			maxTimeout: 600,
			includeCommonBehaviour: true
		});

		// -----------------------------------------------------------------
		// 5. CHAPTER 4 BOSS — THE GIANT + THE GIANT SNAKE TAIL
		// -----------------------------------------------------------------
		var giantDef = VanillaContent.registerBoss(engine, VanillaIDs.THE_GIANT, new TheGiantBehaviour(), {
			maxHealth: 20000.0,
			hpTheme: "the_giant",
			bgmTrack: VanillaIDs.BGM_MAUSOLEUM_BOSS,
			bgmPhase2Track: VanillaIDs.BGM_MAUSOLEUM_BOSS_2,
			shell: "mvz2:flesh"
		});
		ensureDefaultProp(giantDef, "mvz2:damage", 100.0);
		ensureDefaultProp(giantDef, "mvz2:size", new Vec3(240, 320, 320));
		ensureDefaultProp(giantDef, "mvz2:takenCrushDamage", 900.0);

		var tailDef = VanillaContent.registerBoss(engine, VanillaIDs.THE_GIANT_SNAKE_TAIL, new TheGiantSnakeTailBehaviour(), {
			maxHealth: 1.0,
			hpTheme: "the_giant",
			shell: "mvz2:flesh"
		});
		ensureDefaultProp(tailDef, "mvz2:damage", 1.0);
		ensureDefaultProp(tailDef, "mvz2:size", new Vec3(80, 80, 80));
		ensureDefaultProp(tailDef, "mvz2:dont_count_boss_hp", true);
	}

	static function onStageStart(level:LevelEngine, stageId:String):Void {
		lastTrackedLevel = level;
		lastTrackedTick = 0;
		lastTrackedWave = 0;
		pendingSpawnerTimers.resize(0);
	}

	static function onStageUpdate(level:LevelEngine, stageId:String):Void {
		if (level.paused || level.state != Playing) return;

		// Track level reset (only when level instance changes or tickCount rewinds)
		if (lastTrackedLevel != level || level.tickCount < lastTrackedTick) {
			lastTrackedLevel = level;
			lastTrackedWave = level.currentWave;
			pendingSpawnerTimers.resize(0);
		}
		lastTrackedTick = level.tickCount;

		// Detect Huge Wave advancement to trigger MonsterSpawners after 60t (DelayedSpawnerTriggerBuff)
		var hasSpawner = false;
		for (e in level.entities) {
			if (!e.removed && !e.isDead && e.definition.id.full == VanillaIDs.MONSTER_SPAWNER) {
				hasSpawner = true;
				break;
			}
		}

		if (hasSpawner) {
			if (level.currentWave > lastTrackedWave) {
				var wpf = (level.stage != null && level.stage.wavesPerFlag > 0) ? level.stage.wavesPerFlag : 10;
				var isHuge = (level.currentWave >= level.totalWaves && level.totalWaves > 0) || (level.currentWave % wpf == 0);
				if (isHuge) {
					pendingSpawnerTimers.push(SPAWNER_DELAY_TICKS);
					for (e in level.entities) {
						if (!e.removed && !e.isDead && e.definition.id.full == VanillaIDs.MONSTER_SPAWNER) {
							e.setBool("spawnerSpinFast", true);
						}
					}
				}
			}
			var i = pendingSpawnerTimers.length - 1;
			while (i >= 0) {
				pendingSpawnerTimers[i] = pendingSpawnerTimers[i] - 1;
				if (pendingSpawnerTimers[i] <= 0) {
					pendingSpawnerTimers.splice(i, 1);
					var spawners = level.findEntities(e -> !e.isDead && e.definition.id.full == VanillaIDs.MONSTER_SPAWNER);
					for (sp in spawners) {
						sp.setBool("spawnerSpinFast", pendingSpawnerTimers.length > 0);
						MonsterSpawnerBehaviour.triggerSpawner(sp);
					}
				}
				i--;
			}
		}
		lastTrackedWave = level.currentWave;

		// Passive DesirePot monitoring for starshardCarrier enemies
		var pots:Array<Entity> = null;
		for (e in level.entities) {
			if (!e.removed && !e.isDead && e.definition.id.full == VanillaIDs.DESIRE_POT) {
				if (pots == null) pots = [];
				pots.push(e);
			}
		}
		if (pots != null && pots.length > 0) {
			for (enemy in level.entities) {
				if (enemy.removed || enemy.isDead || enemy.type != EntityTypes.ENEMY || enemy.faction != 1) continue;
				if (!enemy.getBool("starshardCarrier") && enemy.getField("starshardCarrier") != true) continue;
				if (enemy.getBool("desirePotCopied")) continue;
				enemy.setBool("desirePotCopied", true);
				for (pot in pots) {
					var lump = level.spawn(EFFECT_DESIRE_LUMP, enemy.position.add(new Vec3(0, 24, 0)), pot);
					if (lump != null) {
						lump.setField("parentPot", pot);
						level.playSound("shadow_cast");
					}
				}
			}
		}
	}

	static function onBossSpawn(level:LevelEngine, stageId:String):Null<Entity> {
		if (stageId == VanillaIDs.STAGE_MAUSOLEUM_11 || stageId == VanillaIDs.STAGE_THE_GIANTS_REVENGE) {
			return spawnTheGiant(level, stageId);
		}
		return null;
	}

	/** Spawns TheGiant cleanly for Stage mausoleum_11 or Boss Revenge (the_giants_revenge). */
	public static function spawnTheGiant(level:LevelEngine, ?stageId:String):Null<Entity> {
		if (level == null) return null;
		if (level.getEntityDefinition(VanillaIDs.THE_GIANT) == null) {
			registerEntities(level);
			level.bindBehavioursToDefinitions();
		}
		var spawnX = level.area != null ? level.area.enemySpawnX : 1080.0;
		var centerZ = level.gridBottomZ + level.maxLaneCount * level.gridHeight * 0.5;
		var boss = level.spawn(VanillaIDs.THE_GIANT, new Vec3(spawnX, 0, centerZ));
		if (boss != null) {
			if (stageId == VanillaIDs.STAGE_THE_GIANTS_REVENGE) {
				// Exact TheGiantTransitionBuff.cs: Boss Revenge health multiplier = 0.8f
				boss.maxHealth = 20000.0 * 0.8;
				boss.setNum("baseMaxHealth", boss.maxHealth);
			} else {
				boss.setNum("baseMaxHealth", boss.maxHealth);
			}
			TheGiantBehaviour.startAppear(boss);
			level.bossBarActive = true;
			level.activeBossId = VanillaIDs.THE_GIANT;
			level.bossHpTheme = "the_giant";
			level.bgmOverride = VanillaIDs.BGM_MAUSOLEUM_BOSS;
			level.playSound("giant_roar");
			level.screenShake(15, 30);
			level.spawnEffect("giant_slam", spawnX, centerZ, {radius: 120.0, intensity: 1.0});
			level.notifyBossHpChanged(boss);
		}
		return boss;
	}

	// ---- Internal Registration Helpers ----

	static function ensureEntityDef(engine:LevelEngine, id:String, entityType:Int):EntityDefinition {
		var def = engine.getEntityDefinition(id);
		if (def == null) {
			def = new EntityDefinition(NamespaceID.parse(id), entityType);
			engine.registerEntityDef(def);
		}
		return def;
	}

	static function ensureDefaultProp(def:EntityDefinition, key:String, val:Dynamic):Void {
		if (!def.properties.hasOwn(key)) {
			def.properties.set(key, val);
		}
	}

	static function attachBehaviour(engine:LevelEngine, def:EntityDefinition, beh:EntityBehaviour):Void {
		engine.registerBehaviour(beh);
		for (bid in def.behaviourIds) {
			if (bid.full == beh.id.full) {
				if (def.behaviours.indexOf(beh) < 0) def.behaviours.push(beh);
				return;
			}
		}
		def.behaviourIds.push(beh.id);
		if (def.behaviours.indexOf(beh) < 0) def.behaviours.push(beh);
	}

	static function prependBehaviourId(def:EntityDefinition, beh:EntityBehaviour):Void {
		stripBehaviourId(def, beh.id.full);
		def.behaviourIds.unshift(beh.id);
		def.behaviours.unshift(beh);
	}

	static function stripBehaviourId(def:EntityDefinition, behId:String):Void {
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
		var b = engine.behaviourDefs.get("mvz2:enemy_common");
		if (b == null) return;
		var hasId = false;
		for (bid in def.behaviourIds) {
			if (bid.full == "mvz2:enemy_common") {
				hasId = true;
				break;
			}
		}
		if (!hasId) def.behaviourIds.unshift(b.id);
		if (def.behaviours.indexOf(b) < 0) def.behaviours.unshift(b);
	}

	/** Shared orthogonal grid-to-grid stepper used by Devourer Ghost, TheGiant Pacman, and TheGiant Snake. */
	public static function moveOrthogonally(entity:Entity, targetGridIdx:Int, speed:Float):Bool {
		var level = entity.level;
		var cols = level.maxColumnCount;
		var lane = Std.int(Math.floor(targetGridIdx / cols));
		var col = targetGridIdx % cols;
		var targetPos = level.getEntityGridPosition(col, lane);
		var dx = targetPos.x - entity.position.x;
		var dz = targetPos.z - entity.position.z;
		var dist = Math.sqrt(dx * dx + dz * dz);
		if (dist <= speed + 0.5) {
			entity.position.x = targetPos.x;
			entity.position.z = targetPos.z;
			entity.velocity.x = 0;
			entity.velocity.z = 0;
			return true;
		}
		if (Math.abs(dx) >= Math.abs(dz)) {
			entity.velocity.x = (dx > 0 ? 1.0 : -1.0) * speed;
			entity.velocity.z = 0;
		} else {
			entity.velocity.x = 0;
			entity.velocity.z = (dz > 0 ? 1.0 : -1.0) * speed;
		}
		return false;
	}

	public static function pickNextOrthogonalGrid(
		level:LevelEngine,
		fromCol:Int,
		fromLane:Int,
		targetPos:Null<Vec3>,
		evade:Bool,
		?validator:Int->Int->Bool
	):Int {
		var dirs = [{dc: 1, dl: 0}, {dc: -1, dl: 0}, {dc: 0, dl: 1}, {dc: 0, dl: -1}];
		var bestIdx = fromLane * level.maxColumnCount + fromCol;
		var bestScore = evade ? -1.0 : Math.POSITIVE_INFINITY;
		var found = false;
		for (d in dirs) {
			var nc = fromCol + d.dc;
			var nl = fromLane + d.dl;
			if (nc < 0 || nc >= level.maxColumnCount || nl < 0 || nl >= level.maxLaneCount) continue;
			if (validator != null && !validator(nc, nl)) continue;
			var idx = nl * level.maxColumnCount + nc;
			if (targetPos == null) {
				bestIdx = idx;
				found = true;
				break;
			}
			var gp = level.getEntityGridPosition(nc, nl);
			var dx = gp.x - targetPos.x;
			var dz = gp.z - targetPos.z;
			var sqr = dx * dx + dz * dz;
			if (!found || (evade ? sqr > bestScore : sqr < bestScore)) {
				found = true;
				bestScore = sqr;
				bestIdx = idx;
			}
		}
		return bestIdx;
	}
}

// =============================================================================
// 1. CHAPTER 4 MAUSOLEUM CONTRAPTION BEHAVIOURS (ALL 9 + ErrorBlock)
// =============================================================================

/**
 * 1:1 NoteBlock (音符盒 — NoteBlock.cs + NoteBlockLoudBuff.cs + NoteBlockChargedBuff.cs)
 */
class NoteBlockBehaviour extends EntityBehaviour {
	public static inline final FIRE_INTERVAL:Int = 45;
	public static inline final MAX_NOTE_COUNT:Int = 10;
	public static inline final LOUD_DURATION:Int = 900;
	public static inline final CHARGED_DURATION:Int = 90;
	public static inline final EVOCATION_CHARGED_DAMAGE:Float = 600.0;

	public function new() {
		super(NamespaceID.parse(VanillaIDs.NOTE_BLOCK));
	}

	override public function init(entity:Entity):Void {
		entity.setField("shootTimer", new FrameTimer(FIRE_INTERVAL));
		entity.setField("noteChildren", new Array<Entity>());
		entity.setNum("loudTicks", 0);
		entity.setNum("chargedTicks", 0);
	}

	override public function canEvoke(entity:Entity):Bool {
		return entity.getNum("loudTicks") <= 0;
	}

	override public function onEvoke(entity:Entity):Void {
		entity.setNum("loudTicks", LOUD_DURATION);
		entity.evoked = true;
		entity.level.playSound("ufo");
		entity.level.playSound("grow_big");

		// Amplified Roar counter if charged by Boss Roar!
		if (entity.getNum("chargedTicks") > 0) {
			entity.setNum("chargedTicks", 0);
			entity.level.screenShake(15, 90);
			entity.level.playSound("giant_roar");
			entity.level.spawnEffect("evoke_ring", entity.position.x, entity.position.z, {radius: 260.0, color: 0x66FFFF});
			var targets = entity.level.entities.copy();
			for (target in targets) {
				if (target.removed || target.isDead || !entity.isHostile(target)) continue;
				if (!EntityTypes.isEnemyType(target.type)) continue;
				entity.level.damageEntity(target, EVOCATION_CHARGED_DAMAGE, DamageEffects.MUTE, entity);
				if (target.definition.id.full == VanillaIDs.THE_GIANT) {
					TheGiantBehaviour.stun(target, 150);
				} else if (target.type == EntityTypes.ENEMY) {
					target.applyPetrify(300);
				}
			}
		}
	}

	public static function chargeFromRoar(entity:Entity):Void {
		if (entity.getNum("chargedTicks") <= 0) {
			entity.level.playSound("grow_big");
		}
		entity.setNum("chargedTicks", CHARGED_DURATION);
		entity.glowAmount = 1.0;
	}

	public static function getEffectiveDamage(entity:Entity):Float {
		var base = entity.getDamage();
		return entity.getNum("loudTicks") > 0 ? base * 5.0 : base;
	}

	public static function getEffectiveRange(entity:Entity):Float {
		var base = entity.getModFloat("mvz2:range", 335.0);
		return entity.getNum("loudTicks") > 0 ? base + 800.0 : base;
	}

	public static function getEffectiveShotSpeed(entity:Entity):Float {
		var vel = entity.properties.getVec3("mvz2:shotVelocity", new Vec3(10, 0, 0));
		var mag = Math.sqrt(vel.x * vel.x + vel.y * vel.y + vel.z * vel.z);
		if (mag <= 0.1) mag = 10.0;
		return entity.getNum("loudTicks") > 0 ? mag * 2.0 : mag;
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead) return;

		var loud = entity.getNum("loudTicks");
		if (loud > 0) {
			loud -= 1;
			entity.setNum("loudTicks", loud);
			if (loud <= 0) entity.evoked = false;
		}
		var charged = entity.getNum("chargedTicks");
		if (charged > 0) {
			charged -= 1;
			entity.setNum("chargedTicks", charged);
			entity.glowAmount = charged / CHARGED_DURATION;
		}

		var timer:FrameTimer = entity.getField("shootTimer");
		if (timer == null) return;
		var atkSpd = entity.getAttackSpeed() * (loud > 0 ? 5.0 : 1.0);
		if (timer.runToExpired(atkSpd)) {
			var children:Array<Entity> = entity.getField("noteChildren");
			if (children != null) {
				var i = children.length - 1;
				while (i >= 0) {
					if (children[i].removed) children.splice(i, 1);
					i--;
				}
			}
			var count = children != null ? children.length : 0;
			if (count < MAX_NOTE_COUNT && hasEnemyInRange(entity)) {
				shootNote(entity, children);
			}
			timer.resetTime(FIRE_INTERVAL);
		}
	}

	function hasEnemyInRange(entity:Entity):Bool {
		var range = getEffectiveRange(entity);
		var lane = entity.getLane();
		for (e in entity.level.entities) {
			if (!e.canBeTargeted() || !EntityTypes.isEnemyType(e.type) || !entity.isHostile(e)) continue;
			if (Math.abs(e.position.z - entity.position.z) <= (e.size.z * 0.5 + 32.0) || e.getLane() == lane) {
				var dx = e.position.x - entity.position.x;
				if (dx >= -10 && dx <= range) return true;
			}
		}
		return false;
	}

	function shootNote(entity:Entity, children:Null<Array<Entity>>):Null<Entity> {
		var offset = entity.properties.getVec3("mvz2:shotOffset", new Vec3(25, 30, 0));
		var pos = entity.position.add(offset);
		var note = entity.level.spawn(VanillaIDs.NOTE, pos, entity);
		if (note != null) {
			var spd = getEffectiveShotSpeed(entity);
			note.faction = entity.faction;
			note.velocity.set(entity.getFacingX() * spd, 0, 0);
			note.properties.set("mvz2:damage", getEffectiveDamage(entity));
			note.properties.set("mvz2:gravity", 0.0);
			note.setField("parentNoteBlock", entity);
			note.setBool("noteCharged", true);
			note.setNum("damageGrowth", NoteProjectileBehaviour.MIN_GROWTH);
			note.timeout = Std.int(Math.max(10, Math.floor(getEffectiveRange(entity) / spd)));
			if (children != null) children.push(note);
		}
		entity.shootAnimTicks = 12;
		entity.level.playSound("harp");
		return note;
	}
}

/**
 * 1:1 LightningOrb (闪电之珠 — LightningOrb.cs + LightningOrbEvokedBuff.cs)
 */
class LightningOrbBehaviour extends EntityBehaviour {
	public static inline final HEAL_AMOUNT:Float = 100.0;
	public static inline final EVOKED_DURATION:Int = 150;
	public static inline final EVOKED_MAX_DAMAGE:Float = 1800.0;

	public function new() {
		super(NamespaceID.parse(VanillaIDs.LIGHTNING_ORB));
	}

	override public function init(entity:Entity):Void {
		entity.setNum("evokeTicks", 0);
		entity.setNum("absorbedDamage", 0);
		entity.properties.set("mvz2:isLightSource", true);
	}

	override public function canEvoke(entity:Entity):Bool {
		return entity.getNum("evokeTicks") <= 0;
	}

	override public function onEvoke(entity:Entity):Void {
		entity.setNum("evokeTicks", EVOKED_DURATION);
		entity.setNum("absorbedDamage", 0);
		entity.evoked = true;
		entity.level.playSound("lightning_attack");
		entity.level.spawnEffect("lightning_chain", entity.position.x, entity.position.z, {radius: 80.0});
	}

	override public function postTakeDamage(entity:Entity, input:DamageInput, output:DamageOutput):Void {
		// While absorbing (Evoked), negate incoming damage, heal by damage amount, and store up to 1800 thunder burst!
		if (entity.getNum("evokeTicks") > 0 && output.bodyDamage > 0) {
			var dmg = output.bodyDamage;
			entity.health = Math.min(entity.maxHealth, entity.health + dmg * 2.0);
			var total = entity.getNum("absorbedDamage") + dmg;
			entity.setNum("absorbedDamage", Math.min(EVOKED_MAX_DAMAGE, total));
		}
	}

	function absorbProjectile(orb:Entity, proj:Entity):Void {
		var dmg = proj.getDamage();
		orb.health = Math.min(orb.maxHealth, orb.health + HEAL_AMOUNT);
		if (orb.getNum("evokeTicks") > 0) {
			orb.setNum("absorbedDamage", Math.min(EVOKED_MAX_DAMAGE, orb.getNum("absorbedDamage") + dmg));
		}
		proj.remove();
		orb.level.playSound("energy_shield_hit");
		orb.level.spawnEffect("lightning_chain", orb.position.x, orb.position.z, {tx: proj.position.x, ty: proj.position.z});
	}

	override public function postCollision(entity:Entity, other:Entity):Void {
		if (entity.isDead || entity.removed || other.removed) return;
		if (other.type == EntityTypes.PROJECTILE && entity.isHostile(other)) {
			absorbProjectile(entity, other);
		}
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead) return;

		// Proactively intercept hostile projectiles before ProjectileCommonBehaviour can damage this orb
		for (other in entity.level.entities) {
			if (other.removed || other.type != EntityTypes.PROJECTILE || !entity.isHostile(other)) continue;
			if (Math.abs(other.position.z - entity.position.z) > 40.0) continue;
			var reach = (entity.size.x + other.size.x) * 0.5 + Math.abs(other.velocity.x) + 4.0;
			if (Math.abs(other.position.x - entity.position.x) <= reach) {
				absorbProjectile(entity, other);
			}
		}

		var evTicks = entity.getNum("evokeTicks");
		if (evTicks > 0) {
			evTicks -= 1;
			entity.setNum("evokeTicks", evTicks);
			if (Std.int(evTicks) % 15 == 0) {
				entity.level.playSound("energy_shield");
			}
			if (evTicks <= 0) {
				entity.evoked = false;
				var stored = Math.min(EVOKED_MAX_DAMAGE, entity.getNum("absorbedDamage"));
				entity.setNum("absorbedDamage", 0);
				if (stored > 0) {
					releaseThunderBurst(entity, stored);
				}
			}
		}
	}

	function releaseThunderBurst(entity:Entity, damage:Float):Void {
		var level = entity.level;
		level.thunderTicks = 30;
		level.playSound("thunder1");
		level.playSound("tesla_attack");
		level.screenShake(12, 20);
		level.spawnEffect("lightning_chain", entity.position.x, entity.position.z, {radius: 360.0, count: 18});
		var flags = Entity.DAMAGE_EFFECT_LIGHTNING | Entity.DAMAGE_EFFECT_STUNS_FRANKENSTEIN;
		var snap = level.entities.copy();
		for (target in snap) {
			if (target.removed || target.isDead || !entity.isHostile(target)) continue;
			if (!EntityTypes.isEnemyType(target.type)) continue;
			level.damageEntity(target, damage, flags, entity);
		}
	}
}

/**
 * 1:1 Splitenser (双向发射器 — Splitenser.cs)
 */
class SplitenserBehaviour extends EntityBehaviour {
	public static inline final ATTACK_MIN:Int = 40;
	public static inline final ATTACK_MAX:Int = 45;
	public static inline final REPEAT_INTERVAL:Int = 5;
	public static inline final EVOCATION_DURATION:Int = 120;

	public function new() {
		super(NamespaceID.parse(VanillaIDs.SPLITENSER));
	}

	override public function init(entity:Entity):Void {
		entity.setField("shootTimer", new FrameTimer(entity.rng.nextInt(ATTACK_MIN, ATTACK_MAX + 1)));
		entity.setField("evokeTimer", new FrameTimer(EVOCATION_DURATION));
		entity.setField("repeatTimer", new FrameTimer(REPEAT_INTERVAL));
		entity.setNum("repeatCount", 0);
	}

	override public function onEvoke(entity:Entity):Void {
		var et:FrameTimer = entity.getField("evokeTimer");
		if (et != null) et.reset();
		entity.evoked = true;
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead) return;
		if (entity.evoked) {
			var et:FrameTimer = entity.getField("evokeTimer");
			if (et != null) {
				et.run();
				if (et.passedInterval(2)) {
					var f = shootFront(entity);
					if (f != null) f.velocity.x *= 2.0;
					var b = shootBack(entity);
					if (b != null) b.velocity.x *= 2.0;
				}
				if (et.expired) {
					shootLargeArrowBack(entity);
					entity.evoked = false;
					var st:FrameTimer = entity.getField("shootTimer");
					if (st != null) st.reset();
				}
			}
			return;
		}

		var st:FrameTimer = entity.getField("shootTimer");
		if (st != null && st.runToExpired(entity.getAttackSpeed())) {
			if (hasEnemyInDirection(entity, 1.0)) {
				shootFront(entity);
			}
			if (hasEnemyInDirection(entity, -1.0)) {
				entity.setNum("repeatCount", 2);
				var rt:FrameTimer = entity.getField("repeatTimer");
				if (rt != null) {
					rt.resetTime(REPEAT_INTERVAL);
					rt.frame = 0; // Fire first back arrow immediately
				}
			}
			st.resetTime(entity.rng.nextInt(ATTACK_MIN, ATTACK_MAX + 1));
		}

		var rep = Std.int(entity.getNum("repeatCount"));
		if (rep > 0) {
			var rt:FrameTimer = entity.getField("repeatTimer");
			if (rt != null && rt.runToExpired(entity.getAttackSpeed())) {
				shootBack(entity);
				entity.setNum("repeatCount", rep - 1);
				rt.reset();
			}
		}
	}

	function hasEnemyInDirection(entity:Entity, dirSign:Float):Bool {
		var lane = entity.getLane();
		var dir = entity.getFacingX() * dirSign;
		for (e in entity.level.entities) {
			if (!e.canBeTargeted() || !EntityTypes.isEnemyType(e.type) || !entity.isHostile(e)) continue;
			if (e.getLane() != lane && Math.abs(e.position.z - entity.position.z) > 40.0) continue;
			var dx = (e.position.x - entity.position.x) * dir;
			if (dx >= -10 && e.position.x <= entity.level.area.enemySpawnX + 20) return true;
		}
		return false;
	}

	function shootFront(entity:Entity):Null<Entity> {
		var offset = entity.properties.getVec3("mvz2:shotOffset", new Vec3(25, 30, 0));
		var vel = entity.properties.getVec3("mvz2:shotVelocity", new Vec3(10, 0, 0));
		var pos = entity.position.add(offset);
		var arrow = entity.level.spawn(VanillaIDs.ARROW, pos, entity);
		if (arrow != null) {
			arrow.faction = entity.faction;
			arrow.velocity.set(vel.x * entity.getFacingX(), vel.y, vel.z);
			arrow.properties.set("mvz2:damage", entity.getDamage());
			arrow.properties.set("mvz2:gravity", 0.0);
			arrow.properties.set("mvz2:friction", 0.0);
		}
		entity.shootAnimTicks = 12;
		entity.level.playSound("bow");
		return arrow;
	}

	function shootBack(entity:Entity):Null<Entity> {
		var offset = entity.properties.getVec3("mvz2:shotOffset", new Vec3(25, 30, 0));
		var vel = entity.properties.getVec3("mvz2:shotVelocity", new Vec3(10, 0, 0));
		var pos = entity.position.add(new Vec3(-offset.x, offset.y, offset.z));
		var arrow = entity.level.spawn(VanillaIDs.ARROW, pos, entity);
		if (arrow != null) {
			arrow.faction = entity.faction;
			arrow.faceLeft = !entity.faceLeft;
			arrow.velocity.set(-vel.x * entity.getFacingX(), vel.y, vel.z);
			arrow.properties.set("mvz2:damage", entity.getDamage());
			arrow.properties.set("mvz2:gravity", 0.0);
			arrow.properties.set("mvz2:friction", 0.0);
		}
		entity.shootAnimTicks = 12;
		entity.level.playSound("bow");
		return arrow;
	}

	function shootLargeArrowBack(entity:Entity):Null<Entity> {
		var offset = entity.properties.getVec3("mvz2:shotOffset", new Vec3(25, 30, 0));
		var pos = entity.position.add(new Vec3(-offset.x, offset.y, offset.z));
		var la = entity.level.spawn(VanillaIDs.LARGE_ARROW, pos, entity);
		if (la != null) {
			la.faction = entity.faction;
			la.faceLeft = !entity.faceLeft;
			la.velocity.set(-12.0 * entity.getFacingX(), 0, 0);
			la.properties.set("mvz2:damage", entity.getDamage() * 30.0);
			la.properties.set("mvz2:gravity", 0.0);
			la.properties.set("mvz2:friction", 0.0);
		}
		entity.level.playSound("spell_card");
		return la;
	}
}

/**
 * 1:1 Devourer (吞噬者 — Devourer.cs)
 */
class DevourerBehaviour extends EntityBehaviour {
	public static inline final STATE_IDLE:Int = 0;
	public static inline final STATE_GHOST:Int = 40;
	public static inline final DEVOUR_TIME:Int = 135;
	public static inline final EVOCATION_DURATION:Int = 450;
	public static inline final EVOKED_MOVE_SPEED:Float = 4.0;
	public static inline final EVOKED_DAMAGE_MULTIPLIER:Float = 0.05;
	public static inline final DEVOUR_START_HEIGHT:Float = 48.0;

	public function new() {
		super(NamespaceID.parse(VanillaIDs.DEVOURER));
	}

	public static inline function isPacmanGhost(entity:Entity):Bool {
		return !entity.removed && !entity.isDead
			&& entity.definition.id.full == VanillaIDs.DEVOURER
			&& (entity.evoked || entity.state == STATE_GHOST);
	}

	override public function init(entity:Entity):Void {
		entity.setField("devourTimer", new FrameTimer(DEVOUR_TIME));
		entity.setField("millTarget", findMillTarget(entity));
		entity.setNum("targetGridIdx", entity.getLane() * entity.level.maxColumnCount + entity.getColumn());
		entity.level.playSound("metal_saw");
		var target:Null<Entity> = entity.getField("millTarget");
		if (target != null && !target.removed && !target.isDead) {
			updateDevourPosition(entity, target);
		}
	}

	override public function onEvoke(entity:Entity):Void {
		entity.evoked = true;
		entity.isInvincible = true;
		entity.level.playSound("pacman_start");
	}

	function findMillTarget(devourer:Entity):Null<Entity> {
		var col = devourer.getColumn();
		var lane = devourer.getLane();
		var grid = devourer.level.getGrid(col, lane);
		// Priority 1: MonsterSpawner on this tile
		for (e in devourer.level.entities) {
			if (e == devourer || e.removed || e.isDead) continue;
			if (e.definition.id.full == VanillaIDs.MONSTER_SPAWNER && e.getColumn() == col && e.getLane() == lane) {
				return e;
			}
		}
		// Priority 2: Contraption on this grid
		if (grid != null) {
			var top = grid.getTopContraption();
			if (top != null && top != devourer && top.type == EntityTypes.PLANT) return top;
		}
		for (e in devourer.level.entities) {
			if (e == devourer || e.removed || e.isDead) continue;
			if (e.type == EntityTypes.PLANT && e.getColumn() == col && e.getLane() == lane) return e;
		}
		return null;
	}

	function finishDevour(devourer:Entity, target:Entity):Void {
		if (target == null || target.removed || target.isDead) return;
		if (target.definition.id.full == VanillaIDs.MONSTER_SPAWNER) {
			target.remove();
			var em = devourer.level.spawn(VanillaIDs.EMERALD, devourer.position.add(new Vec3(0, 16, 0)), devourer);
			if (em != null) em.velocity.set(0, 5.0, 0);
			devourer.level.playSound("gem");
		} else {
			var targetId = target.definition.id.full;
			target.remove();
			var bp = devourer.level.spawn(VanillaIDs.BLUEPRINT_PICKUP, devourer.position.add(new Vec3(0, 16, 0)), devourer);
			if (bp != null) {
				bp.setStr("contentId", targetId);
				bp.velocity.set(0, 6.0, 0);
			}
		}
		devourer.setField("millTarget", null);
	}

	function startPacmanGhost(devourer:Entity):Void {
		var timer:FrameTimer = devourer.getField("devourTimer");
		if (timer != null) timer.resetTime(EVOCATION_DURATION);
		devourer.state = STATE_GHOST;
		devourer.isInvincible = true;
		findGhostTarget(devourer);
	}

	function findGhostTarget(devourer:Entity):Void {
		var level = devourer.level;
		var target:Null<Entity> = null;
		// Priority: TheGiant in Pacman mode!
		for (e in level.entities) {
			if (!e.removed && !e.isDead && e.definition.id.full == VanillaIDs.THE_GIANT && TheGiantBehaviour.isPacman(e)) {
				target = e;
				break;
			}
		}
		if (target == null) {
			var bestDist = Math.POSITIVE_INFINITY;
			for (e in level.entities) {
				if (!e.canBeTargeted() || !EntityTypes.isEnemyType(e.type) || !devourer.isHostile(e)) continue;
				var d = devourer.position.distXZ(e.position);
				if (d < bestDist) {
					bestDist = d;
					target = e;
				}
			}
		}
		devourer.setField("ghostTarget", target);
		var nextIdx = Ch4Mausoleum.pickNextOrthogonalGrid(
			level,
			devourer.getColumn(),
			devourer.getLane(),
			target != null ? target.position : null,
			false
		);
		devourer.setNum("targetGridIdx", nextIdx);
	}

	function updateDevourPosition(devourer:Entity, target:Entity):Void {
		var timer:FrameTimer = devourer.getField("devourTimer");
		var pct = timer != null ? (1.0 - timer.getProgress()) : 0.0;
		devourer.position.x = target.position.x;
		devourer.position.z = target.position.z;
		devourer.position.y = target.position.y + pct * DEVOUR_START_HEIGHT;
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead) return;
		var timer:FrameTimer = entity.getField("devourTimer");
		var target:Null<Entity> = entity.getField("millTarget");
		if (target == null && entity.state != STATE_GHOST && entity.ageTicks <= 2) {
			target = findMillTarget(entity);
			entity.setField("millTarget", target);
		}

		if (entity.evoked) {
			if (entity.state != STATE_GHOST) {
				if (target == null || target.removed || target.isDead) {
					startPacmanGhost(entity);
				} else {
					if (timer == null || timer.runToExpired(27.0)) {
						finishDevour(entity, target);
						startPacmanGhost(entity);
					} else {
						updateDevourPosition(entity, target);
					}
				}
				return;
			}

			// Pacman Ghost roaming & chomping enemies!
			var idx = Std.int(entity.getNum("targetGridIdx"));
			if (Ch4Mausoleum.moveOrthogonally(entity, idx, EVOKED_MOVE_SPEED)) {
				findGhostTarget(entity);
			}
			// Contact damage scan (including TheGiant Pacman panic kill!)
			var snap = entity.level.entities.copy();
			for (other in snap) {
				if (other.removed || other.isDead || !entity.isHostile(other)) continue;
				if (!EntityTypes.isEnemyType(other.type)) continue;
				if (entity.position.distXZ(other.position) <= (entity.size.x + other.size.x) * 0.5) {
					if (other.definition.id.full == VanillaIDs.THE_GIANT && TheGiantBehaviour.isPacman(other)) {
						entity.level.damageEntity(other, TheGiantBehaviour.PACMAN_GHOST_DAMAGE, DamageEffects.MUTE, entity);
						TheGiantBehaviour.killPacman(other);
					} else {
						var dmg = entity.getDamage() * EVOKED_DAMAGE_MULTIPLIER;
						var out = entity.level.damageEntity(other, dmg, DamageEffects.MUTE | DamageEffects.IGNORE_ARMOR, entity);
						if (out.fatal) entity.level.playSound("pacman_kill");
					}
				}
			}

			if (timer == null || timer.runToExpired()) {
				entity.isInvincible = false;
				entity.die(new DeathInfo(entity, DamageEffects.NONE));
			}
			return;
		}

		// Normal Devour mode
		if (target == null || target.removed || target.isDead) {
			entity.die(new DeathInfo(entity, DamageEffects.NONE));
			return;
		}
		updateDevourPosition(entity, target);
		if (timer == null || timer.runToExpired()) {
			finishDevour(entity, target);
			entity.remove();
		}
	}
}

/**
 * 1:1 CommandBlock (命令方块 — CommandBlock.cs)
 */
class CommandBlockBehaviour extends EntityBehaviour {
	public static inline final IDLE_TIME:Int = 69;
	public static inline final WORK_TIME:Int = 27;
	public static inline final STATE_IDLE:Int = 0;
	public static inline final STATE_WORKING:Int = 41;

	public function new() {
		super(NamespaceID.parse(VanillaIDs.COMMAND_BLOCK));
	}

	public static function handleTrigger(entity:Entity):Bool {
		if (entity.getBool("queuedTrigger")) return false;
		entity.setBool("queuedTrigger", true);
		entity.level.playSound("wakeup");
		return true;
	}

	override public function init(entity:Entity):Void {
		entity.setField("stateTimer", new FrameTimer(IDLE_TIME));
		entity.state = STATE_IDLE;
		entity.triggerReady = true;
	}

	override public function onEvoke(entity:Entity):Void {
		entity.evoked = true;
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead) return;
		var timer:FrameTimer = entity.getField("stateTimer");
		if (timer == null) {
			transformBlock(entity);
			return;
		}
		if (timer.runToExpired()) {
			if (entity.state == STATE_IDLE) {
				entity.state = STATE_WORKING;
				timer.resetTime(WORK_TIME);
				entity.level.playSound("data_stream");
			} else {
				transformBlock(entity);
			}
		}
	}

	public static function transformBlock(entity:Entity):Null<Entity> {
		var level = entity.level;
		var targetId = entity.getStr("targetEntity");
		if (targetId.length == 0) {
			var propId = entity.properties.getID("mvz2:targetEntity");
			if (propId != null) targetId = propId.full;
		}
		if (targetId.length > 0 && targetId.indexOf(":") < 0) targetId = 'mvz2:$targetId';

		var grid = entity.occupiedGrid != null ? entity.occupiedGrid : level.getGrid(entity.getColumn(), entity.getLane());
		var pos = entity.position.clone();
		var wasTriggered = entity.getBool("queuedTrigger");
		var wasEvoked = entity.evoked;
		entity.remove();

		var def = targetId.length > 0 ? level.getEntityDefinition(targetId) : null;
		if (def != null) {
			var spawned = level.spawn(def.id.full, pos, entity);
			if (spawned != null) {
				if (grid != null) grid.setEntity(spawned);
				spawned.setBool("imitated", true);
				if (wasTriggered) level.triggerContraption(spawned);
				if (wasEvoked && spawned.canEvoke()) spawned.evoke();
				level.playSound("stone1");
				level.spawnEffect("evoke_ring", pos.x, pos.z, {radius: 40.0, color: 0xFFAA44});
			}
			return spawned;
		} else {
			var err = level.spawn(VanillaIDs.ERROR_BLOCK, pos, entity);
			if (err != null && grid != null) grid.setEntity(err);
			level.playSound("error_xp");
			return err;
		}
	}
}

/** 1:1 ErrorBlock (错误方块 — ErrorBlock.cs) */
private class Ch4ErrorBlockBehaviour extends EntityBehaviour {
	public function new() {
		super(NamespaceID.parse(VanillaIDs.ERROR_BLOCK));
	}

	override public function init(entity:Entity):Void {
		// Easter egg: if every tile on the lawn holds an error_block, transform into anti_gravity_pad
		var level = entity.level;
		if (level.grids.length == 0) return;
		var errBlocks:Array<Entity> = [];
		for (g in level.grids) {
			var m = g.getMainEntity();
			if (m == null || m.definition.id.full != VanillaIDs.ERROR_BLOCK) return;
			errBlocks.push(m);
		}
		level.playSound("final_item");
		for (b in errBlocks) b.remove();
		entity.remove();
		if (level.getEntityDefinition(VanillaIDs.ANTI_GRAVITY_PAD) != null) {
			level.spawn(VanillaIDs.ANTI_GRAVITY_PAD, entity.position.clone());
		}
	}
}

/**
 * 1:1 Hellfire (地狱火 — Hellfire.cs + CursedMeteor.cs + HellfireIgnitedBuff.cs)
 */
class HellfireBehaviour extends EntityBehaviour {
	public function new() {
		super(NamespaceID.parse(VanillaIDs.HELLFIRE));
	}

	override public function init(entity:Entity):Void {
		entity.setBool("cursed", false);
		entity.setBool("extinguished", false);
		entity.properties.set("mvz2:isFire", true);
		entity.properties.set("mvz2:isLightSource", true);
	}

	override public function canEvoke(entity:Entity):Bool {
		if (entity.getBool("cursed")) return false;
		var meteor:Null<Entity> = entity.getField("activeMeteor");
		if (meteor != null && !meteor.removed) return false;
		return true;
	}

	override public function onEvoke(entity:Entity):Void {
		var pos = entity.position.add(new Vec3(0, 1280, 0));
		var meteor = entity.level.spawn(Ch4Mausoleum.EFFECT_CURSED_METEOR, pos, entity);
		if (meteor != null) {
			meteor.setField("parentHellfire", entity);
			entity.setField("activeMeteor", meteor);
			entity.level.playSound("bomb_falling");
		}
	}

	public static function extinguish(entity:Entity):Void {
		if (entity.getBool("extinguished")) return;
		entity.setBool("extinguished", true);
		entity.properties.set("mvz2:isFire", false);
		entity.properties.set("mvz2:isLightSource", false);
		entity.level.playSound("fizz");
	}

	public static function rekindle(entity:Entity):Void {
		if (!entity.getBool("extinguished")) return;
		entity.setBool("extinguished", false);
		entity.properties.set("mvz2:isFire", true);
		entity.properties.set("mvz2:isLightSource", true);
		entity.level.playSound("fire");
	}

	public static function curse(entity:Entity):Void {
		entity.setBool("cursed", true);
		entity.setBool("extinguished", false);
		entity.evoked = true;
		entity.properties.set("mvz2:isFire", true);
		entity.properties.set("mvz2:isLightSource", true);
		entity.properties.set("mvz2:lightColor", "#00FF66");
	}

	override public function postTakeDamage(entity:Entity, input:DamageInput, output:DamageOutput):Void {
		if (entity.getBool("extinguished") && input.hasEffect(DamageEffects.FIRE)) {
			rekindle(entity);
		}
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead) return;
		if (entity.getBool("extinguished")) {
			// Rekindle if touching any fire entity
			for (other in entity.level.entities) {
				if (other == entity || other.removed || other.isDead) continue;
				if (other.properties.getBool("mvz2:isFire", false) && entity.position.distXZ(other.position) <= 40.0) {
					rekindle(entity);
					break;
				}
			}
			return;
		}

		// Ignite passing friendly arrows & melt IceBolts
		var isCursed = entity.getBool("cursed");
		for (other in entity.level.entities) {
			if (other.removed || other.type != EntityTypes.PROJECTILE) continue;
			if (Math.abs(other.position.z - entity.position.z) > 36.0) continue;
			if (Math.abs(other.position.x - entity.position.x) > 36.0) continue;
			var pid = other.definition.id.full;
			if (pid == VanillaIDs.ICE_BOLT) {
				other.remove();
				entity.level.playSound("fizz");
				entity.level.spawnEffect("fire_burn", other.position.x, other.position.z, {radius: 20.0});
				continue;
			}
			if (!entity.isFriendly(other)) continue;
			if (pid == VanillaIDs.ARROW || pid == VanillaIDs.LARGE_ARROW) {
				var curIgnite = Std.int(other.getNum("hellfireIgnited"));
				var targetIgnite = isCursed ? 2 : 1;
				if (curIgnite < targetIgnite) {
					other.setNum("hellfireIgnited", targetIgnite);
					other.properties.set("mvz2:isFire", true);
					other.properties.set("mvz2:isLightSource", true);
					entity.level.spawnEffect("fire_burn", other.position.x, other.position.z, {
						radius: 24.0,
						color: isCursed ? 0x33FF66 : 0xFF7722
					});
				}
			}
		}
	}
}

/**
 * 1:1 Necrotombstone (死灵墓碑 — Necrotombstone.cs + NecrotombstoneRisingBuff.cs)
 */
class NecrotombstoneBehaviour extends EntityBehaviour {
	public static inline final SKELETON_LIMIT:Int = 30;
	public static inline final SPAWN_INTERVAL:Int = 450;
	public static inline final RECHECK_INTERVAL:Int = 60;
	public static inline final MAGE_COUNT:Int = 3;

	public function new() {
		super(NamespaceID.parse(VanillaIDs.NECROTOMBSTONE));
	}

	override public function init(entity:Entity):Void {
		entity.setField("prodTimer", new FrameTimer(SPAWN_INTERVAL));
	}

	override public function onEvoke(entity:Entity):Void {
		var variant = entity.rng.nextInt(1, 4); // 1=Fire, 2=Frost, 3=Lightning
		for (_ in 0...MAGE_COUNT) {
			var mage = entity.level.spawn(VanillaIDs.SKELETON_MAGE, entity.position.clone(), entity);
			if (mage != null) {
				mage.faction = entity.faction;
				mage.faceLeft = (entity.faction != 0);
				if (entity.faction == 0) mage.charmed = true;
				mage.setNum("variant", variant);
				mage.setNum("risingTicks", 30);
				mage.position.y = Math.max(0.0, entity.groundY);
				entity.level.playSound("dirt_rise");
				entity.level.playSound("bone_wall_build");
			}
		}
		entity.level.spawnEffect("evoke_ring", entity.position.x, entity.position.z, {radius: 48.0, color: 0xAA66FF});
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead) return;
		var timer:FrameTimer = entity.getField("prodTimer");
		if (timer == null) return;
		if (timer.runToExpired(entity.getProduceSpeed())) {
			var skelCount = 0;
			for (e in entity.level.entities) {
				if (!e.removed && !e.isDead && e.definition.id.full == VanillaIDs.SKELETON_WARRIOR) skelCount++;
			}
			if (skelCount >= SKELETON_LIMIT) {
				timer.frame = RECHECK_INTERVAL;
			} else {
				var sw = entity.level.spawn(VanillaIDs.SKELETON_WARRIOR, entity.position.clone(), entity);
				if (sw != null) {
					sw.faction = entity.faction;
					sw.faceLeft = (entity.faction != 0);
					if (entity.faction == 0) sw.charmed = true;
					sw.setNum("risingTicks", 30);
					entity.level.playSound("dirt_rise");
				}
				timer.resetTime(SPAWN_INTERVAL);
			}
		}
	}
}

/**
 * 1:1 BlackHoleBomb (黑洞炸弹 — BlackHoleBomb.cs + IgnitableBehaviour.cs)
 */
class BlackHoleBombBehaviour extends EntityBehaviour {
	public static inline final FUSE_TICKS:Int = 30;
	public static inline final DAMAGE_MULTIPLIER:Float = 0.01;

	public function new() {
		super(NamespaceID.parse(VanillaIDs.BLACK_HOLE_BOMB));
	}

	public static function handleTrigger(entity:Entity):Bool {
		if (entity.getBool("ignited")) return false;
		ignite(entity);
		return true;
	}

	public static function ignite(entity:Entity):Void {
		entity.setBool("ignited", true);
		entity.triggerReady = false;
		entity.level.playSound("fuse");
	}

	override public function init(entity:Entity):Void {
		entity.setField("fuseTimer", new FrameTimer(FUSE_TICKS));
		entity.setBool("ignited", false);
		entity.triggerReady = true;
	}

	override public function canEvoke(entity:Entity):Bool {
		return !entity.getBool("ignited");
	}

	override public function onEvoke(entity:Entity):Void {
		entity.evoked = true;
		ignite(entity);
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead) return;
		if (!entity.getBool("ignited")) return;
		var timer:FrameTimer = entity.getField("fuseTimer");
		if (timer == null) return;
		if (timer.frame < 5) {
			var s = 1.0 + (1.0 - timer.frame / 5.0);
			entity.scaleX = s;
			entity.scaleY = s;
		}
		if (timer.runToExpired(entity.getAttackSpeed())) {
			detonate(entity);
		}
	}

	function detonate(entity:Entity):Void {
		var range = entity.getModFloat("mvz2:range", 120.0);
		var center = entity.position.add(new Vec3(0, 24, 0));
		if (entity.evoked) {
			var field = entity.level.spawn(VanillaIDs.ANNIHILATION_FIELD, center, entity);
			if (field != null) {
				field.faction = entity.faction;
				field.properties.set("mvz2:range", range);
			}
		} else {
			var hole = entity.level.spawn(VanillaIDs.BLACKHOLE, center, entity);
			if (hole != null) {
				hole.faction = entity.faction;
				hole.properties.set("mvz2:range", range);
				hole.properties.set("mvz2:damage", entity.getDamage() * DAMAGE_MULTIPLIER);
			}
		}
		entity.level.playSound("explosion1");
		entity.level.playSound("gravitation");
		entity.level.screenShake(10, 15);
		entity.level.spawnEffect("evoke_ring", center.x, center.z, {radius: range, color: entity.evoked ? 0xFF44FF : 0x5522AA});
		entity.die(new DeathInfo(entity, DamageEffects.EXPLOSION));
		entity.remove();
	}
}

/**
 * 1:1 DesirePot (欲望壶 — DesirePot.cs)
 */
class DesirePotBehaviour extends EntityBehaviour {
	public static inline final EVOCATION_COOLDOWN:Int = 90;
	public static inline final EVOCATION_CARD_COUNT:Int = 2;
	public static inline final FATIGUE_INCREMENT:Int = 25;
	public static inline final MAX_DUPLICATED_COUNT:Int = 3;

	public function new() {
		super(NamespaceID.parse(VanillaIDs.DESIRE_POT));
	}

	override public function init(entity:Entity):Void {
		entity.setField("evokeTimer", new FrameTimer(EVOCATION_COOLDOWN));
		entity.setNum("duplicatedCount", 0);
	}

	override public function canEvoke(entity:Entity):Bool {
		return !entity.evoked;
	}

	override public function onEvoke(entity:Entity):Void {
		var level = entity.level;
		var charged:Array<SeedPack> = [];
		for (sp in level.seedPacks) {
			if (sp != null && sp.isCharged()) charged.push(sp);
		}
		var startIdx = Std.int(Math.max(0, charged.length - EVOCATION_CARD_COUNT));
		var selected = charged.slice(startIdx);
		var missCount = EVOCATION_CARD_COUNT - selected.length;

		for (i in 0...selected.length) {
			var seed = selected[i];
			var bp = level.spawn(VanillaIDs.BLUEPRINT_PICKUP, entity.position.add(new Vec3(0, 24, 0)), entity);
			if (bp != null) {
				bp.setStr("contentId", seed.entityDef.id.full);
				var vx = (i == 0 ? -2.0 : 2.0) * entity.rng.nextRange(0.5, 1.5);
				bp.velocity.set(vx, 7.0, 0);
			}
			if (seed.poolIndex < 0) seed.startCooldown();
		}

		if (missCount > 0) {
			var prevFatigue = Std.int(entity.getNum("fatigueDamage"));
			var totalDrain = 0;
			for (_ in 0...missCount) {
				prevFatigue += FATIGUE_INCREMENT;
				totalDrain += prevFatigue;
			}
			entity.setNum("fatigueDamage", prevFatigue);
			level.addEnergy(-totalDrain);
			level.screenShake(10, 15);
			level.playSound("fatigue");
		}

		var et:FrameTimer = entity.getField("evokeTimer");
		if (et != null) et.reset();
		entity.evoked = true;
		level.playSound("arcane_intellect");
		level.playSound("desire_pot_evocation");
		level.spawnEffect("evoke_ring", entity.position.x, entity.position.z, {radius: 48.0, color: 0xFFEE55});
	}

	public static function duplicateStarshard(pot:Entity):Void {
		if (pot == null || pot.removed || pot.isDead) return;
		var ss = pot.level.spawn(VanillaIDs.STARSHARD, pot.position.add(new Vec3(0, 24, 0)), pot);
		if (ss != null) {
			ss.velocity.set(pot.rng.nextRange(-2.0, 2.0), 6.5, 0);
		}
		pot.level.playSound("starshard_appear");
		var count = Std.int(pot.getNum("duplicatedCount")) + 1;
		pot.setNum("duplicatedCount", count);
		if (count >= MAX_DUPLICATED_COUNT) {
			pot.die(new DeathInfo(pot, DamageEffects.NONE));
		}
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead) return;
		if (entity.evoked) {
			var et:FrameTimer = entity.getField("evokeTimer");
			if (et == null || et.runToExpired()) {
				entity.evoked = false;
			}
		}
	}
}

// =============================================================================
// 2. CHAPTER 4 MAUSOLEUM ENEMY BEHAVIOURS (ALL 9)
// =============================================================================

/** 1:1 SkeletonWarrior (骷髅战士 — SkeletonWarrior.cs) */
class SkeletonWarriorBehaviour extends EntityBehaviour {
	public function new() {
		super(NamespaceID.parse(VanillaIDs.SKELETON_WARRIOR));
	}

	override public function init(entity:Entity):Void {
		// Ensure shield armor fallback even if armors.xml wasn't loaded
		if (entity.shieldArmor <= 0) entity.setShieldArmor(200.0);
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead) return;
		var rising = entity.getNum("risingTicks");
		if (rising > 0) {
			entity.setNum("risingTicks", rising - 1);
			entity.velocity.x = 0;
		}
	}
}

/**
 * 1:1 SkeletonMage (骷髅法师 — SkeletonMage.cs)
 * Variants: 1=Fire (Fireball), 2=Frost (IceBolt), 3=Lightning (3x ChargedBolt)
 */
class SkeletonMageBehaviour extends EntityBehaviour {
	public static inline final VARIANT_FIRE:Int = 1;
	public static inline final VARIANT_FROST:Int = 2;
	public static inline final VARIANT_LIGHTNING:Int = 3;

	public static inline final ATTACK_STATE_CAST:Int = 0;
	public static inline final ATTACK_STATE_FIRE:Int = 1;
	public static inline final ATTACK_STATE_RESTORE:Int = 2;

	public static inline final ATTACK_CAST_TIME:Int = 5;
	public static inline final ATTACK_FIRE_TIME:Int = 5;
	public static inline final ATTACK_RESTORE_TIME:Int = 20;

	public function new() {
		super(NamespaceID.parse(VanillaIDs.SKELETON_MAGE));
	}

	override public function init(entity:Entity):Void {
		entity.state = Entity.STATE_WALK;
		entity.setField("stateTimer", new FrameTimer(ATTACK_CAST_TIME));
		entity.setNum("attackState", ATTACK_STATE_CAST);
		if (entity.getNum("variant") <= 0) {
			entity.setNum("variant", entity.rng.nextInt(1, 4));
		}
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead) {
			entity.deathTicks++;
			entity.velocity.x *= 0.7;
			if (entity.deathTicks >= (entity.burned ? 28 : 20)) entity.remove();
			return;
		}

		var rising = entity.getNum("risingTicks");
		if (rising > 0) {
			entity.setNum("risingTicks", rising - 1);
			entity.velocity.x = 0;
			return;
		}

		var target = findRangedTarget(entity);
		var timer:FrameTimer = entity.getField("stateTimer");
		if (target == null) {
			entity.state = Entity.STATE_WALK;
			entity.velocity.x = entity.getFacingX() * entity.getSpeed() * 0.4;
			entity.setNum("attackState", ATTACK_STATE_CAST);
			if (timer != null) timer.resetTime(ATTACK_CAST_TIME);
			return;
		}

		entity.state = Entity.STATE_RANGED_ATTACK;
		entity.velocity.x = 0;
		if (timer != null && timer.runToExpired(entity.getAttackSpeed())) {
			var ast = Std.int(entity.getNum("attackState"));
			if (ast == ATTACK_STATE_CAST) {
				entity.setNum("attackState", ATTACK_STATE_FIRE);
				timer.resetTime(ATTACK_FIRE_TIME);
			} else if (ast == ATTACK_STATE_FIRE) {
				shootSpell(entity);
				entity.setNum("attackState", ATTACK_STATE_RESTORE);
				timer.resetTime(ATTACK_RESTORE_TIME);
			} else {
				entity.setNum("attackState", ATTACK_STATE_CAST);
				timer.resetTime(ATTACK_CAST_TIME);
			}
		}
	}

	function findRangedTarget(entity:Entity):Null<Entity> {
		var rightColX = entity.level.getEntityColumnX(entity.level.maxColumnCount - 1);
		if (entity.faction == 1 && entity.position.x > rightColX) return null;
		var lane = entity.getLane();
		var dir = entity.getFacingX();
		for (other in entity.level.entities) {
			if (!other.canBeTargeted() || !entity.isHostile(other)) continue;
			if (entity.faction == 1 && other.type != EntityTypes.PLANT && other.type != EntityTypes.OBSTACLE) continue;
			if (entity.faction == 0 && !EntityTypes.isEnemyType(other.type)) continue;
			if (other.getLane() != lane && Math.abs(other.position.z - entity.position.z) > 40.0) continue;
			if ((other.position.x - entity.position.x) * dir >= 0) return other;
		}
		return null;
	}

	function shootSpell(entity:Entity):Void {
		var variant = Std.int(entity.getNum("variant"));
		var dir = entity.getFacingX();
		var offset = entity.properties.getVec3("mvz2:shotOffset", new Vec3(10, 54, 0));
		var pos = entity.position.add(new Vec3(offset.x * dir, offset.y, offset.z));
		var baseSpeed = 15.0;
		var baseDmg = entity.getDamage();

		switch (variant) {
			case VARIANT_FROST:
				var p = entity.level.spawn(VanillaIDs.ICE_BOLT, pos, entity);
				if (p != null) {
					p.faction = entity.faction;
					p.faceLeft = entity.faceLeft;
					p.velocity.set(dir * baseSpeed, 0, 0);
					p.properties.set("mvz2:damage", baseDmg * 0.2);
				}
				entity.level.playSound("snow");
			case VARIANT_LIGHTNING:
				for (_ in 0...3) {
					var p = entity.level.spawn(VanillaIDs.CHARGED_BOLT, pos, entity);
					if (p != null) {
						p.faction = entity.faction;
						p.faceLeft = entity.faceLeft;
						p.velocity.set(dir * baseSpeed * 0.4, 0, 0);
						p.properties.set("mvz2:damage", baseDmg * 0.2);
					}
				}
			default: // VARIANT_FIRE
				var p = entity.level.spawn(VanillaIDs.FIREBALL, pos, entity);
				if (p != null) {
					p.faction = entity.faction;
					p.faceLeft = entity.faceLeft;
					p.velocity.set(dir * baseSpeed, 0, 0);
					p.properties.set("mvz2:damage", baseDmg * 0.8);
				}
				entity.level.playSound("fire");
		}
		entity.shootAnimTicks = 10;
	}

	override public function postDeath(entity:Entity, info:DeathInfo):Void {
		entity.level.enemiesKilled++;
		entity.level.playSound("skeleton_death");
	}
}

/**
 * 1:1 TalismanZombie (灵符僵尸 — TalismanZombie.cs)
 * Periodic hopping locomotion + 100% melee lifesteal!
 */
class TalismanZombieBehaviour extends EntityBehaviour {
	public static inline final MOVE_INTERVAL:Int = 30;

	public function new() {
		super(NamespaceID.parse(VanillaIDs.TALISMAN_ZOMBIE));
	}

	override public function init(entity:Entity):Void {
		entity.state = Entity.STATE_WALK;
		entity.setField("moveTimer", new FrameTimer(MOVE_INTERVAL));
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead) {
			entity.deathTicks++;
			entity.velocity.x *= 0.7;
			if (entity.deathTicks >= (entity.burned ? 28 : 20)) entity.remove();
			return;
		}

		if (entity.meleeTarget != null) {
			var t = entity.meleeTarget;
			if (t.removed || t.isDead || !entity.overlapsXZ(t)) entity.meleeTarget = null;
		}

		if (entity.meleeTarget != null) {
			entity.state = Entity.STATE_MELEE_ATTACK;
			entity.velocity.x *= 0.8;
			var dmgPerTick = entity.getDamage() * entity.getAttackSpeed() / 30.0;
			var out = entity.meleeTarget.takeDamage(new DamageInput(dmgPerTick, DamageEffects.MUTE | DamageEffects.ENEMY_MELEE, entity));
			var dealt = out.bodyDamage + out.armorDamage;
			if (dealt > 0) {
				entity.health = Math.min(entity.maxHealth, entity.health + dealt);
				if (entity.ageTicks % 12 == 0) {
					entity.level.spawnEffect("heal_plus", entity.position.x, entity.position.z, {radius: 16.0});
				}
			}
			return;
		}

		entity.state = Entity.STATE_WALK;
		var timer:FrameTimer = entity.getField("moveTimer");
		var onGround = entity.position.y <= entity.groundY + 0.05;
		if (timer != null && timer.runToExpired() && onGround) {
			timer.reset();
			var hopSpeed = entity.getSpeed() * 1.8;
			entity.velocity.x = entity.getFacingX() * hopSpeed;
			entity.velocity.y = 5.0;
		}
	}

	override public function postCollision(entity:Entity, other:Entity):Void {
		if (entity.isDead || other.isDead) return;
		if (other.type != EntityTypes.PLANT && other.type != EntityTypes.OBSTACLE) return;
		if (!entity.isHostile(other)) return;
		if (other.definition.id.full == VanillaIDs.MINE_TNT && other.isArmed) return;
		if (entity.meleeTarget == null) entity.meleeTarget = other;
	}

	override public function postDeath(entity:Entity, info:DeathInfo):Void {
		entity.level.enemiesKilled++;
		entity.level.playSound("zombie_death");
	}
}

/**
 * 1:1 WickedHermitZombie (邪仙僵尸 — WickedHermitZombie.cs + WickedHermitWarpBuff.cs)
 */
class WickedHermitZombieBehaviour extends EntityBehaviour {
	public static inline final WARP_TOTAL_TICKS:Int = 20;
	public static inline final WARP_TELEPORT_FRAME:Int = 10;

	public function new() {
		super(NamespaceID.parse(VanillaIDs.WICKED_HERMIT_ZOMBIE));
	}

	override public function init(entity:Entity):Void {
		entity.setBool("warpped", false);
		entity.setNum("warpTicks", 0);
		var talisman = entity.level.spawn(VanillaIDs.TALISMAN_ZOMBIE, entity.position.clone(), entity);
		if (talisman != null) {
			talisman.faction = entity.faction;
			talisman.faceLeft = entity.faceLeft;
			entity.setField("talismanCompanion", talisman);
		}
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead) return;

		var warpRem = Std.int(entity.getNum("warpTicks"));
		if (warpRem > 0) {
			warpRem--;
			entity.setNum("warpTicks", warpRem);
			entity.velocity.x = 0;
			if (warpRem == WARP_TELEPORT_FRAME) {
				entity.position.x = entity.level.getEntityColumnX(0);
				entity.faceLeft = false; // Flips rightward from backline!
				entity.meleeTarget = null;
				var stunDur = entity.level.difficulty == "easy" ? 90 : (entity.level.difficulty == "hard" ? 30 : 60);
				entity.applyPetrify(stunDur);
				entity.level.spawnEffect("evoke_ring", entity.position.x, entity.position.z, {radius: 36.0, color: 0xAA44FF});
			}
			if (warpRem == 0) {
				entity.isInvisible = false;
			}
			return;
		}

		if (!entity.getBool("warpped")) {
			var companion:Null<Entity> = entity.getField("talismanCompanion");
			if (companion == null || companion.removed || companion.isDead || !companion.isFriendly(entity)) {
				entity.setField("talismanCompanion", null);
				entity.setBool("warpped", true);
				entity.setNum("warpTicks", WARP_TOTAL_TICKS);
				entity.isInvisible = true;
				entity.level.playSound("gap_warp");
			}
		}
	}
}

/** 1:1 ShikaisenZombie (尸解仙僵尸 — ShikaisenZombie.cs) */
class ShikaisenZombieBehaviour extends EntityBehaviour {
	public function new() {
		super(NamespaceID.parse(VanillaIDs.SHIKAISEN_ZOMBIE));
	}

	override public function init(entity:Entity):Void {
		entity.setBool("hasStaff", true);
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead) return;
		if (entity.getBool("hasStaff") && entity.health <= entity.maxHealth * 0.5 && entity.position.y <= entity.groundY + 0.05) {
			var pos = entity.position.add(new Vec3(entity.getFacingX() * 30.0, 0, 0));
			var staff = entity.level.spawn(VanillaIDs.SHIKAISEN_STAFF, pos, entity);
			if (staff != null) {
				staff.faction = entity.faction;
				entity.level.playSound("wood1");
			}
			entity.setBool("hasStaff", false);
		}
	}
}

/**
 * 1:1 ShikaisenStaff (尸解仙之杖 — ShikaisenStaff.cs + ShikaisenReviveBuff.cs)
 * Stationary staff with 10x FIRE weakness and 120px ally resurrection aura!
 */
class ShikaisenStaffBehaviour extends EntityBehaviour {
	public function new() {
		super(NamespaceID.parse(VanillaIDs.SHIKAISEN_STAFF));
	}

	override public function init(entity:Entity):Void {
		entity.state = Entity.STATE_IDLE;
		entity.setNum("anchorX", entity.position.x);
		entity.setNum("anchorZ", entity.position.z);
	}

	override public function postTakeDamage(entity:Entity, input:DamageInput, output:DamageOutput):Void {
		// Exact ShikaisenStaff.PreTakeDamage: FIRE deals 10x maxHealth (instant burn!)
		if (!entity.isDead && input.hasEffect(DamageEffects.FIRE)) {
			entity.health = 0;
			entity.die(new DeathInfo(input.source, input.effects));
		}
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead) {
			entity.remove();
			return;
		}
		entity.velocity.x = 0;
		entity.velocity.z = 0;
		entity.position.x = entity.getNum("anchorX", entity.position.x);
		entity.position.z = entity.getNum("anchorZ", entity.position.z);

		// Revive dying friendly enemies within range (120px) by transferring staff HP!
		var range = entity.getModFloat("mvz2:range", 120.0);
		for (ally in entity.level.entities) {
			if (ally == entity || ally.removed || ally.type != EntityTypes.ENEMY) continue;
			if (ally.definition.id.full == VanillaIDs.SHIKAISEN_STAFF) continue;
			if (!ally.isFriendly(entity) || !ally.isDead || ally.burned) continue;
			if (ally.getBool("shikaisenRevivedOnce")) continue;
			if (entity.position.distXZ(ally.position) > range) continue;

			var costHealth = Math.min(entity.health, ally.maxHealth);
			if (costHealth <= 0) break;
			ally.isDead = false;
			ally.deathTicks = 0;
			ally.state = Entity.STATE_WALK;
			ally.health = costHealth;
			ally.setBool("shikaisenRevivedOnce", true);
			entity.health -= costHealth;
			entity.level.playSound("revived");
			entity.level.spawnEffect("petrify_dust", ally.position.x, ally.position.z, {radius: 32.0, color: 0xAAFFCC});
			if (entity.health <= 0) {
				entity.die(new DeathInfo(entity, DamageEffects.NONE));
				break;
			}
		}
	}

	override public function postDeath(entity:Entity, info:DeathInfo):Void {
		entity.level.playSound("wood1");
		entity.remove();
	}
}

/**
 * 1:1 DivineShieldBuff (EmperorZombie's 1-hit full damage immunity shield!)
 */
class DivineShieldBuffDef extends BuffDefinition {
	public static inline final SHIELD_SENTINEL:Float = 999999.0;
	public static inline final COOLDOWN_TICKS:Int = 150;

	public function new() {
		super(NamespaceID.parse("mvz2:divine_shield"));
	}

	public static function applyTo(entity:Entity):Void {
		if (entity == null || entity.removed || entity.isDead) return;
		if (entity.getBool("divineShieldActive")) return;
		if (entity.level.tickCount < Std.int(entity.getNum("divineShieldCdUntil"))) return;
		entity.setBool("divineShieldActive", true);
		entity.setNum("dsPrevShield", entity.shieldArmor);
		entity.setNum("dsPrevShieldMax", entity.shieldArmorMax);
		entity.setNum("dsLastHp", entity.health);
		entity.setShieldArmor(SHIELD_SENTINEL);
		entity.addBuff(new Buff(new DivineShieldBuffDef(), -1));
		entity.level.playSound("divine_shield");
	}

	override public function onUpdate(buff:Buff, entity:Entity):Void {
		if (entity.isDead || entity.removed) {
			breakShield(buff, entity, false);
			return;
		}
		var absorbedHit = (entity.shieldArmor < SHIELD_SENTINEL - 0.5);
		var hpDropped = (entity.health < entity.getNum("dsLastHp", entity.health) - 0.01);
		if (absorbedHit || hpDropped) {
			if (hpDropped) {
				entity.health = entity.getNum("dsLastHp", entity.health);
			}
			breakShield(buff, entity, true);
		} else {
			entity.setNum("dsLastHp", entity.health);
		}
	}

	function breakShield(buff:Buff, entity:Entity, playFx:Bool):Void {
		entity.setBool("divineShieldActive", false);
		entity.setNum("divineShieldCdUntil", entity.level.tickCount + COOLDOWN_TICKS);
		entity.shieldArmor = entity.getNum("dsPrevShield");
		entity.shieldArmorMax = entity.getNum("dsPrevShieldMax");
		buff.remainingTicks = 1; // Expire this tick
		if (playFx) {
			entity.level.playSound("crystal_break");
			entity.level.spawnEffect("petrify_dust", entity.position.x, entity.position.z, {radius: 28.0, color: 0xFFEE88});
		}
	}
}

/**
 * 1:1 EmperorZombie (皇帝僵尸 — EmperorZombie.cs)
 */
class EmperorZombieBehaviour extends EntityBehaviour {
	public static inline final CAST_COOLDOWN:Int = 150;
	public static inline final CAST_TIME:Int = 30;
	public static inline final SHIELD_DETECT_TIME:Int = 30;
	public static inline final SHIELD_RADIUS:Float = 120.0;
	public static inline final MAX_TARGETS:Int = 10;

	public function new() {
		super(NamespaceID.parse(VanillaIDs.EMPEROR_ZOMBIE));
	}

	override public function init(entity:Entity):Void {
		entity.setField("castTimer", new FrameTimer(CAST_COOLDOWN));
		entity.setBool("casting", false);
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead || entity.meleeTarget != null) return;
		var timer:FrameTimer = entity.getField("castTimer");
		if (timer == null) return;

		if (entity.getBool("casting")) {
			entity.velocity.x = 0;
			if (timer.runToExpired(entity.getAttackSpeed())) {
				entity.setBool("casting", false);
				timer.resetTime(CAST_COOLDOWN);
			}
			return;
		}

		if (timer.runToExpired(entity.getAttackSpeed())) {
			var candidates:Array<Entity> = [];
			for (other in entity.level.entities) {
				if (other.removed || other.isDead || other.type != EntityTypes.ENEMY) continue;
				if (!entity.isFriendly(other)) continue;
				if (other.getBool("divineShieldActive")) continue;
				if (entity.level.tickCount < Std.int(other.getNum("divineShieldCdUntil"))) continue;
				if (entity.position.distXZ(other.position) <= SHIELD_RADIUS) {
					candidates.push(other);
				}
			}
			if (candidates.length == 0) {
				timer.resetTime(SHIELD_DETECT_TIME);
			} else {
				entity.setBool("casting", true);
				entity.level.playSound("divine_shield_cast");
				timer.resetTime(CAST_TIME);
				var toGrant = Std.int(Math.min(MAX_TARGETS, candidates.length));
				for (_ in 0...toGrant) {
					var idx = entity.rng.nextInt(0, candidates.length);
					var tgt = candidates[idx];
					candidates.splice(idx, 1);
					DivineShieldBuffDef.applyTo(tgt);
				}
			}
		}
	}
}

/** 1:1 BoneWall (骨墙 — BoneWall.cs) */
private class Ch4BoneWallBehaviour extends EntityBehaviour {
	public function new() {
		super(NamespaceID.parse(VanillaIDs.BONE_WALL));
	}

	override public function init(entity:Entity):Void {
		entity.state = Entity.STATE_IDLE;
		entity.level.playSound("bone_wall_build");
	}

	override public function update(entity:Entity):Void {
		entity.velocity.x = 0;
		if (entity.isDead) entity.remove();
	}

	override public function postDeath(entity:Entity, info:DeathInfo):Void {
		entity.level.playSound("bone_wall_destroyed");
		entity.remove();
	}
}

/** 1:1 Soulsand (灵魂沙 — Soulsand.cs) */
private class Ch4SoulsandBehaviour extends EntityBehaviour {
	public function new() {
		super(NamespaceID.parse(VanillaIDs.SOULSAND));
	}

	override public function init(entity:Entity):Void {
		entity.state = Entity.STATE_IDLE;
	}

	override public function update(entity:Entity):Void {
		entity.velocity.x = 0;
		if (entity.isDead) entity.remove();
	}

	override public function postDeath(entity:Entity, info:DeathInfo):Void {
		entity.level.playSound("soul_sand_break");
		entity.remove();
	}
}

// =============================================================================
// 3. MONSTER SPAWNER OBSTACLE & BALLISTA CART
// =============================================================================

/**
 * 1:1 MonsterSpawner (刷怪笼 — MonsterSpawner.cs)
 */
class MonsterSpawnerBehaviour extends EntityBehaviour {
	static final SPAWN_OFFSETS:Array<{dc:Int, dl:Int}> = [
		{dc: 0, dl: 0}, {dc: 0, dl: 1}, {dc: 0, dl: -1},
		{dc: 1, dl: 0}, {dc: -1, dl: 0}, {dc: 1, dl: 1},
		{dc: 1, dl: -1}, {dc: -1, dl: -1}, {dc: -1, dl: 1}
	];

	public function new() {
		super(NamespaceID.parse(VanillaIDs.MONSTER_SPAWNER));
	}

	override public function init(entity:Entity):Void {
		entity.isInvincible = true;
		entity.isInvisible = true;
		if (entity.getField("entityToSpawn") == null) {
			entity.setField("entityToSpawn", VanillaIDs.ZOMBIE);
		}
		entity.setNum("spinSpeed", 1.0);
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead) {
			entity.remove();
			return;
		}
		var wpf = (entity.level.stage != null && entity.level.stage.wavesPerFlag > 0) ? entity.level.stage.wavesPerFlag : 10;
		var pct = (entity.level.currentWave % wpf) / (wpf : Float);
		var speed = entity.getBool("spawnerSpinFast") ? 5.0 : (1.0 + 4.0 * pct);
		entity.setNum("spinSpeed", speed);
	}

	public static function triggerSpawner(spawner:Entity):Null<Entity> {
		if (spawner == null || spawner.removed || spawner.isDead) return null;
		var enemyId:Null<String> = spawner.getField("entityToSpawn");
		if (enemyId == null || enemyId.length == 0) enemyId = VanillaIDs.ZOMBIE;
		if (spawner.level.getEntityDefinition(enemyId) == null) enemyId = VanillaIDs.ZOMBIE;

		var col = spawner.getColumn();
		var lane = spawner.getLane();
		for (off in SPAWN_OFFSETS) {
			var grid = spawner.level.getGrid(col + off.dc, lane + off.dl);
			if (grid == null) continue;
			var pos = spawner.level.getEntityGridPosition(grid.column, grid.lane);
			var spawned = spawner.level.spawn(enemyId, pos, spawner);
			if (spawned != null) {
				spawner.level.spawnEffect("fire_burn", pos.x, pos.z, {radius: 36.0});
				spawner.level.playSound("fire");
				return spawned;
			}
		}
		return null;
	}
}

/**
 * 1:1 Ballista Cart (小型弩车 — Ballista.cs)
 * Stationary lane defender that fires a piercing CrossbowBolt dealing 58,115,310 damage!
 */
class BallistaBehaviour extends EntityBehaviour {
	public function new() {
		super(NamespaceID.parse(VanillaIDs.BALLISTA));
	}

	override public function init(entity:Entity):Void {
		entity.setNum("stringBlend", 1.0);
		entity.isTriggered = false;
	}

	override public function update(entity:Entity):Void {
		entity.velocity.set(0, 0, 0);
		var loaded = !entity.isTriggered;
		var blend = entity.getNum("stringBlend", 1.0);
		blend = blend * 0.8 + (loaded ? 1.0 : 0.0) * 0.2;
		entity.setNum("stringBlend", blend);

		if (loaded) {
			var lane = entity.getLane();
			for (e in entity.level.entities) {
				if (!e.canBeTargeted() || e.type != EntityTypes.ENEMY || e.faction != 1) continue;
				if (e.getLane() == lane && e.position.x <= entity.position.x + 34.0 && e.position.x >= entity.position.x - 40.0) {
					fireBallista(entity);
					break;
				}
			}
		}
	}

	public static function fireBallista(entity:Entity):Null<Entity> {
		if (entity.isTriggered) return null;
		entity.isTriggered = true;
		var offset = entity.properties.getVec3("mvz2:shotOffset", new Vec3(25, 30, 0));
		var vel = entity.properties.getVec3("mvz2:shotVelocity", new Vec3(20, 0, 0));
		var bolt = entity.level.spawn(VanillaIDs.CROSSBOW_BOLT, entity.position.add(offset), entity);
		if (bolt != null) {
			bolt.faction = 0;
			bolt.velocity = vel.clone();
			bolt.properties.set("mvz2:damage", entity.getModFloat("mvz2:damage", 58115310.0));
			bolt.properties.set("mvz2:gravity", 0.0);
		}
		entity.level.playSound("fling");
		return bolt;
	}
}

// =============================================================================
// 4. CHAPTER 4 PROJECTILES & EFFECTS
// =============================================================================

/** 1:1 Note Projectile (Note.cs) — bouncing, growing, NoteBlock-recharging projectile! */
class NoteProjectileBehaviour extends EntityBehaviour {
	public static inline final MIN_GROWTH:Float = 0.1;
	public static inline final MAX_GROWTH:Float = 1.0;
	public static inline final GROWTH_LERP_T:Float = 0.25;

	public function new() {
		super(NamespaceID.parse(VanillaIDs.NOTE));
	}

	override public function init(entity:Entity):Void {
		entity.setNum("damageGrowth", MIN_GROWTH);
		entity.setBool("hitProtected", false);
	}

	override public function update(entity:Entity):Void {
		if (entity.position.x > entity.level.area.enemySpawnX + 120 || entity.position.x < 0) {
			entity.remove();
			return;
		}
		entity.setBool("hitProtected", false);
		var g = entity.getNum("damageGrowth", MIN_GROWTH);
		g = g + (MAX_GROWTH - g) * GROWTH_LERP_T;
		if (g > MAX_GROWTH) g = MAX_GROWTH;
		entity.setNum("damageGrowth", g);
	}

	override public function postCollision(entity:Entity, other:Entity):Void {
		if (entity.removed || other.removed || other.isDead) return;

		// Recharge when returning to parent NoteBlock
		if (other.definition.id.full == VanillaIDs.NOTE_BLOCK && entity.isFriendly(other)) {
			var parentNb:Null<Entity> = entity.getField("parentNoteBlock");
			if (parentNb == other && !entity.getBool("noteCharged")) {
				var spd = NoteBlockBehaviour.getEffectiveShotSpeed(other);
				entity.properties.set("mvz2:damage", NoteBlockBehaviour.getEffectiveDamage(other));
				entity.setNum("damageGrowth", MIN_GROWTH);
				entity.velocity.x = other.getFacingX() * spd;
				entity.setBool("noteCharged", true);
				entity.setBool("hitProtected", false);
				entity.timeout = Std.int(Math.max(10, Math.floor(NoteBlockBehaviour.getEffectiveRange(other) / spd)));
				other.shootAnimTicks = 10;
				entity.level.playSound("harp");
			}
			return;
		}

		if (entity.getBool("hitProtected") || !entity.isHostile(other)) return;
		if (entity.faction == 0 && !EntityTypes.isEnemyType(other.type)) return;
		if (entity.faction == 1 && other.type != EntityTypes.PLANT && other.type != EntityTypes.OBSTACLE) return;

		var rawDmg = entity.getModFloat("mvz2:damage", 3.0);
		var growth = entity.getNum("damageGrowth", MAX_GROWTH);
		entity.level.damageEntity(other, rawDmg * growth, DamageEffects.NONE, entity);

		// Reflect horizontally
		var speed = Math.abs(entity.velocity.x);
		if (speed < 1.0) speed = 10.0;
		entity.velocity.x = (entity.velocity.x > 0) ? -speed : speed;
		entity.setBool("hitProtected", true);
		entity.setBool("noteCharged", false);
		entity.timeout = 900;

		var nextDmg = rawDmg - 1.0;
		entity.properties.set("mvz2:damage", nextDmg);
		if (nextDmg <= 0) {
			entity.remove();
		}
	}
}

/** 1:1 CrossbowBolt (Ballista piercing lane-clear projectile) */
class CrossbowBoltBehaviour extends EntityBehaviour {
	public function new() {
		super(NamespaceID.parse(VanillaIDs.CROSSBOW_BOLT));
	}

	override public function init(entity:Entity):Void {
		entity.setField("hitIds", new Array<Int>());
	}

	override public function update(entity:Entity):Void {
		if (entity.position.x > entity.level.area.enemySpawnX + 120 || entity.position.x < 0) {
			entity.remove();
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
		var dmg = entity.getModFloat("mvz2:damage", 58115310.0);
		entity.level.damageEntity(other, dmg, DamageEffects.CRUSH | DamageEffects.IGNORE_ARMOR, entity);
		entity.level.spawnVfx("hit", other.position.x, 24, other.position.z, 0xFFDDAA, 22);
	}
}

/** 1:1 Fireball (SkeletonMage Fire — FIRE + 1/4 splash radius 40) */
class FireballProjectileBehaviour extends EntityBehaviour {
	public function new() {
		super(NamespaceID.parse(VanillaIDs.FIREBALL));
	}

	override public function update(entity:Entity):Void {
		if (entity.position.x > entity.level.area.enemySpawnX + 120 || entity.position.x < 0) entity.remove();
	}

	override public function postCollision(entity:Entity, other:Entity):Void {
		if (entity.removed || other.removed || other.isDead || !entity.isHostile(other)) return;
		if (entity.faction == 0 && !EntityTypes.isEnemyType(other.type)) return;
		if (entity.faction == 1 && other.type != EntityTypes.PLANT && other.type != EntityTypes.OBSTACLE) return;

		var dmg = entity.getDamage();
		entity.level.damageEntity(other, dmg, DamageEffects.FIRE, entity);
		var splash = dmg * 0.25;
		for (t in entity.level.entities.copy()) {
			if (t == other || t.removed || t.isDead || !entity.isHostile(t)) continue;
			if (entity.faction == 0 && !EntityTypes.isEnemyType(t.type)) continue;
			if (entity.faction == 1 && t.type != EntityTypes.PLANT && t.type != EntityTypes.OBSTACLE) continue;
			if (entity.position.distXZ(t.position) <= 40.0 + t.size.x * 0.5) {
				entity.level.damageEntity(t, splash, DamageEffects.FIRE | DamageEffects.MUTE, entity);
			}
		}
		entity.level.spawnEffect("fire_burn", entity.position.x, entity.position.z, {radius: 40.0});
		entity.remove();
	}
}

/** 1:1 IceBolt (SkeletonMage Frost — chill + ice_crystal VFX) */
class IceBoltProjectileBehaviour extends EntityBehaviour {
	public function new() {
		super(NamespaceID.parse(VanillaIDs.ICE_BOLT));
	}

	override public function update(entity:Entity):Void {
		if (entity.position.x > entity.level.area.enemySpawnX + 120 || entity.position.x < 0) entity.remove();
	}

	override public function postCollision(entity:Entity, other:Entity):Void {
		if (entity.removed || other.removed || other.isDead || !entity.isHostile(other)) return;
		if (entity.faction == 0 && !EntityTypes.isEnemyType(other.type)) return;
		if (entity.faction == 1 && other.type != EntityTypes.PLANT && other.type != EntityTypes.OBSTACLE) return;

		entity.level.damageEntity(other, entity.getDamage(), DamageEffects.NONE, entity);
		other.applyChill(300);
		entity.level.spawnEffect("ice_crystal", other.position.x, other.position.z, {radius: 26.0});
		entity.remove();
	}
}

/** 1:1 ChargedBolt (SkeletonMage Lightning — zigzag Z + lightning damage) */
class ChargedBoltProjectileBehaviour extends EntityBehaviour {
	public function new() {
		super(NamespaceID.parse(VanillaIDs.CHARGED_BOLT));
	}

	override public function update(entity:Entity):Void {
		if (entity.position.x > entity.level.area.enemySpawnX + 120 || entity.position.x < 0) {
			entity.remove();
			return;
		}
		entity.velocity.z = entity.rng.nextInt(-1, 2) * 5.0;
	}

	override public function postCollision(entity:Entity, other:Entity):Void {
		if (entity.removed || other.removed || other.isDead || !entity.isHostile(other)) return;
		if (entity.faction == 0 && !EntityTypes.isEnemyType(other.type)) return;
		if (entity.faction == 1 && other.type != EntityTypes.PLANT && other.type != EntityTypes.OBSTACLE) return;

		entity.level.damageEntity(other, entity.getDamage(), Entity.DAMAGE_EFFECT_LIGHTNING, entity);
		entity.level.spawnEffect("lightning_chain", other.position.x, other.position.z, {radius: 28.0});
		entity.remove();
	}
}

/** 1:1 ReflectionBullet (TheGiant Eyeball laser/reflection shot) */
class ReflectionBulletBehaviour extends EntityBehaviour {
	public function new() {
		super(NamespaceID.parse(VanillaIDs.REFLECTION_BULLET));
	}

	override public function update(entity:Entity):Void {
		if (entity.position.x > entity.level.area.enemySpawnX + 160 || entity.position.x < 0 || entity.position.y <= -4.0) {
			entity.remove();
		}
	}

	override public function postCollision(entity:Entity, other:Entity):Void {
		if (entity.removed || other.removed || other.isDead || !entity.isHostile(other)) return;
		if (entity.faction == 1 && other.type != EntityTypes.PLANT && other.type != EntityTypes.OBSTACLE) return;
		if (entity.faction == 0 && !EntityTypes.isEnemyType(other.type)) return;
		if (entity.position.y > other.position.y + other.size.y + 18.0) return;

		entity.level.damageEntity(other, entity.getDamage(), DamageEffects.NONE, entity);
		entity.level.spawnEffect("giant_eye_beam", other.position.x, other.position.z, {radius: 28.0});
		entity.remove();
	}
}

/** 1:1 LargeArrow (Splitenser Evoke heavy back arrow, also Hellfire-ignitable) */
class LargeArrowBehaviour extends EntityBehaviour {
	public function new() {
		super(NamespaceID.parse(VanillaIDs.LARGE_ARROW));
	}

	override public function update(entity:Entity):Void {
		if (entity.position.x > entity.level.area.enemySpawnX + 120 || entity.position.x < 0) entity.remove();
	}

	override public function postCollision(entity:Entity, other:Entity):Void {
		if (entity.removed || other.removed || other.isDead || !entity.isHostile(other)) return;
		if (entity.faction == 0 && !EntityTypes.isEnemyType(other.type)) return;
		if (entity.faction == 1 && other.type != EntityTypes.PLANT && other.type != EntityTypes.OBSTACLE) return;

		var dmg = entity.getDamage();
		var ignite = Std.int(entity.getNum("hellfireIgnited"));
		var effects = ignite > 0 ? DamageEffects.FIRE : DamageEffects.NONE;
		var mult = ignite == 2 ? 3.0 : (ignite == 1 ? 2.0 : 1.0);
		entity.level.damageEntity(other, dmg * mult, effects, entity);
		if (ignite > 0) {
			Ch4HellfireIgnitedArrowBehaviour.applyFireSplash(entity, other, dmg * (ignite == 2 ? 2.0 : 1.0), ignite == 2);
		}
		entity.remove();
	}
}

/** 1:1 Ch4HellfireIgnitedArrowBehaviour (prepended onto mvz2:arrow for Hellfire 2x/3x + 2/3 fire splash) */
private class Ch4HellfireIgnitedArrowBehaviour extends EntityBehaviour {
	public function new() {
		super(NamespaceID.parse("mvz2:ch4_hellfire_ignited_arrow"));
	}

	override public function postCollision(entity:Entity, other:Entity):Void {
		var ignite = Std.int(entity.getNum("hellfireIgnited"));
		if (ignite <= 0 || entity.removed || other.removed || other.isDead) return;
		if (!entity.isHostile(other)) return;
		if (entity.faction == 0 && !EntityTypes.isEnemyType(other.type)) return;
		if (entity.faction == 1 && other.type != EntityTypes.PLANT && other.type != EntityTypes.OBSTACLE) return;

		var extraDmg = entity.getDamage() * (ignite == 2 ? 2.0 : 1.0);
		entity.level.damageEntity(other, extraDmg, DamageEffects.FIRE | DamageEffects.MUTE, entity);
		applyFireSplash(entity, other, extraDmg, ignite == 2);
	}

	public static function applyFireSplash(proj:Entity, directTarget:Entity, extraDmg:Float, cursed:Bool):Void {
		var splash = extraDmg * (2.0 / 3.0);
		for (t in proj.level.entities.copy()) {
			if (t == directTarget || t.removed || t.isDead || !proj.isHostile(t)) continue;
			if (proj.faction == 0 && !EntityTypes.isEnemyType(t.type)) continue;
			if (proj.faction == 1 && t.type != EntityTypes.PLANT && t.type != EntityTypes.OBSTACLE) continue;
			if (proj.position.distXZ(t.position) <= 40.0 + t.size.x * 0.5) {
				proj.level.damageEntity(t, splash, DamageEffects.FIRE | DamageEffects.MUTE, proj);
			}
		}
		proj.level.spawnEffect("fire_burn", proj.position.x, proj.position.z, {
			radius: 40.0,
			color: cursed ? 0x33FF66 : 0xFF7722
		});
	}
}

/** 1:1 Blackhole Effect (Blackhole.cs) */
class BlackholeEffectBehaviour extends EntityBehaviour {
	public function new() {
		super(NamespaceID.parse(VanillaIDs.BLACKHOLE));
	}

	override public function update(entity:Entity):Void {
		if (entity.timeout >= 0 && entity.timeout <= 5) return;
		var range = entity.getModFloat("mvz2:range", 120.0);
		var dmg = entity.getModFloat("mvz2:damage", 1.0);
		for (target in entity.level.entities.copy()) {
			if (target == entity || target.removed || target.isDead) continue;
			if (entity.position.distXZ(target.position) > range) continue;
			var hostile = entity.isHostile(target);
			if (target.type == EntityTypes.ENEMY && hostile) {
				target.velocity.set(0, 0, 0);
				target.position.x = target.position.x * 0.7 + entity.position.x * 0.3;
				target.position.z = target.position.z * 0.7 + entity.position.z * 0.3;
				target.position.y = Math.max(target.position.y, target.groundY + 10.0);
				entity.level.damageEntity(target, dmg, DamageEffects.MUTE, entity);
			} else if (target.type == EntityTypes.PROJECTILE) {
				target.position.x = target.position.x * 0.7 + entity.position.x * 0.3;
				target.position.z = target.position.z * 0.7 + entity.position.z * 0.3;
			} else if (target.type == EntityTypes.BOSS && hostile) {
				if (target.definition.id.full == VanillaIDs.THE_GIANT_SNAKE_TAIL
					|| (target.definition.id.full == VanillaIDs.THE_GIANT && TheGiantBehaviour.canAttractByBlackhole(target))) {
					target.velocity.set(0, 0, 0);
					target.position.x = target.position.x * 0.9 + entity.position.x * 0.1;
					target.position.z = target.position.z * 0.9 + entity.position.z * 0.1;
				}
				entity.level.damageEntity(target, dmg, DamageEffects.MUTE, entity);
			}
		}
	}
}

/** 1:1 AnnihilationField Effect (AnnihilationField.cs) */
class AnnihilationFieldEffectBehaviour extends EntityBehaviour {
	public function new() {
		super(NamespaceID.parse(VanillaIDs.ANNIHILATION_FIELD));
	}

	override public function init(entity:Entity):Void {
		entity.level.playSound("annihilation_field");
	}

	override public function update(entity:Entity):Void {
		entity.level.screenShake(5, 10);
		if (entity.timeout >= 0 && entity.timeout <= 5) return;
		var range = entity.getModFloat("mvz2:range", 120.0);
		for (target in entity.level.entities.copy()) {
			if (target == entity || target.removed || target.isDead) continue;
			if (!entity.isHostile(target)) continue;
			if (target.type == EntityTypes.BOSS || target.properties.getBool("mvz2:immune_instakill", false)) continue;
			if (target.type != EntityTypes.ENEMY && target.type != EntityTypes.OBSTACLE && target.type != EntityTypes.PROJECTILE) continue;
			if (entity.position.distXZ(target.position) <= range) {
				target.isInvincible = false;
				target.die(new DeathInfo(entity, DamageEffects.IGNORE_ARMOR | DamageEffects.MUTE));
				target.remove();
			}
		}
	}
}

/** 1:1 CursedMeteor Effect (CursedMeteor.cs — Hellfire Evoke) */
class CursedMeteorEffectBehaviour extends EntityBehaviour {
	public function new() {
		super(NamespaceID.parse(Ch4Mausoleum.EFFECT_CURSED_METEOR));
	}

	override public function update(entity:Entity):Void {
		if (entity.position.y <= entity.groundY + 0.5) {
			var parent:Null<Entity> = entity.getField("parentHellfire");
			if (parent != null && !parent.removed && !parent.isDead && parent.definition.id.full == VanillaIDs.HELLFIRE) {
				HellfireBehaviour.curse(parent);
			}
			var range = entity.getModFloat("mvz2:range", 40.0);
			var dmg = entity.getModFloat("mvz2:damage", 1800.0);
			for (t in entity.level.entities.copy()) {
				if (t.removed || t.isDead || !entity.isHostile(t) || !EntityTypes.isEnemyType(t.type)) continue;
				if (entity.position.distXZ(t.position) <= range + 36.0) {
					entity.level.damageEntity(t, dmg, DamageEffects.EXPLOSION | DamageEffects.FIRE | DamageEffects.MUTE, entity);
				}
			}
			entity.level.playSound("meteor_land");
			entity.level.screenShake(10, 15);
			entity.level.spawnEffect("fire_burn", entity.position.x, entity.position.z, {radius: range + 36.0, color: 0x33FF66});
			entity.remove();
		}
	}
}

/** 1:1 DesireLump Effect (DesireLump.cs — parabolic arc to parent DesirePot) */
class DesireLumpEffectBehaviour extends EntityBehaviour {
	public function new() {
		super(NamespaceID.parse(Ch4Mausoleum.EFFECT_DESIRE_LUMP));
	}

	override public function init(entity:Entity):Void {
		entity.setNum("startX", entity.position.x);
		entity.setNum("startY", entity.position.y);
		entity.setNum("startZ", entity.position.z);
		entity.setNum("maxT", entity.timeout > 0 ? entity.timeout : 30);
	}

	override public function update(entity:Entity):Void {
		var pot:Null<Entity> = entity.getField("parentPot");
		if (pot == null || pot.removed || pot.isDead) {
			entity.remove();
			return;
		}
		var maxT = entity.getNum("maxT", 30.0);
		var t = 1.0 - (entity.timeout / maxT);
		if (t < 0.0) t = 0.0;
		if (t > 1.0) t = 1.0;
		entity.position.x = entity.getNum("startX") + (pot.position.x - entity.getNum("startX")) * t;
		entity.position.z = entity.getNum("startZ") + (pot.position.z - entity.getNum("startZ")) * t;
		entity.position.y = Math.sin(t * Math.PI) * 180.0;
		if (entity.timeout <= 1) {
			DesirePotBehaviour.duplicateStarshard(pot);
			entity.remove();
		}
	}
}

/** 1:1 MummyGas Effect (TheGiant Breath poison gas cloud) */
class MummyGasEffectBehaviour extends EntityBehaviour {
	public function new() {
		super(NamespaceID.parse(VanillaIDs.MUMMY_GAS));
	}

	override public function update(entity:Entity):Void {
		var dmg = entity.getModFloat("mvz2:damage", 1.0);
		for (other in entity.level.entities.copy()) {
			if (other.removed || other.isDead || !entity.isHostile(other)) continue;
			if (other.type != EntityTypes.PLANT && other.type != EntityTypes.OBSTACLE) continue;
			if (entity.overlapsXZ(other)) {
				entity.level.damageEntity(other, dmg, DamageEffects.MUTE, entity);
			}
		}
	}
}

/** 1:1 ZombieBlock Effect (ZombieBlock.cs — TheGiant Disassembly Fly/Jump/Transform & Snake Food) */
class ZombieBlockEffectBehaviour extends EntityBehaviour {
	public static inline final MOVE_SPEED:Float = 20.0;
	public static inline final STUN_DURATION:Int = 90;
	public static inline final MODE_FLY:Int = 0;
	public static inline final MODE_JUMP:Int = 1;
	public static inline final MODE_TRANSFORM:Int = 2;
	public static inline final MODE_SNAKE_FOOD:Int = 3;

	public function new() {
		super(NamespaceID.parse(Ch4Mausoleum.EFFECT_ZOMBIE_BLOCK));
	}

	public static function isReached(entity:Entity):Bool {
		var tx = entity.getNum("targetX", entity.position.x);
		var tz = entity.getNum("targetZ", entity.position.z);
		var dx = tx - entity.position.x;
		var dz = tz - entity.position.z;
		return (dx * dx + dz * dz) <= MOVE_SPEED * MOVE_SPEED;
	}

	override public function update(entity:Entity):Void {
		var parent:Null<Entity> = entity.getField("parentGiant");
		if (parent == null || parent.removed) {
			entity.remove();
			return;
		}
		var mode = Std.int(entity.getNum("blockMode"));
		var cd = entity.getNum("moveCd");

		switch (mode) {
			case MODE_FLY, MODE_TRANSFORM:
				if (cd > 0) {
					entity.setNum("moveCd", cd - 1);
					entity.position.x = entity.position.x * 0.7 + entity.getNum("startX", entity.position.x) * 0.3;
					entity.position.z = entity.position.z * 0.7 + entity.getNum("startZ", entity.position.z) * 0.3;
				} else {
					var tx = entity.getNum("targetX", entity.position.x);
					var ty = entity.getNum("targetY", entity.position.y);
					var tz = entity.getNum("targetZ", entity.position.z);
					if (!isReached(entity)) {
						var dx = tx - entity.position.x;
						var dy = ty - entity.position.y;
						var dz = tz - entity.position.z;
						var len = Math.sqrt(dx * dx + dy * dy + dz * dz);
						if (len > 0.01) {
							entity.velocity.set(dx / len * MOVE_SPEED, dy / len * MOVE_SPEED, dz / len * MOVE_SPEED);
						}
					} else {
						entity.velocity.set(0, 0, 0);
						entity.position.x = entity.position.x * 0.7 + tx * 0.3;
						entity.position.y = entity.position.y * 0.7 + ty * 0.3;
						entity.position.z = entity.position.z * 0.7 + tz * 0.3;
					}
					if (mode == MODE_FLY) {
						for (other in entity.level.entities) {
							if (other.removed || other.isDead || other.type != EntityTypes.PLANT || !entity.isHostile(other)) continue;
							if (!other.properties.getBool("mvz2:canDeactive", true)) continue;
							if (entity.overlapsXZ(other)) {
								other.applyPetrify(STUN_DURATION);
								entity.level.playSound("punch");
							}
						}
					}
				}
			case MODE_JUMP:
				if (cd > 0) {
					entity.setNum("moveCd", cd - 1);
					entity.position.x = entity.position.x * 0.7 + entity.getNum("startX", entity.position.x) * 0.3;
					entity.position.z = entity.position.z * 0.7 + entity.getNum("startZ", entity.position.z) * 0.3;
				} else if (entity.position.y <= entity.groundY + 0.05) {
					var tx = entity.getNum("targetX", entity.position.x);
					if (isReached(entity)) {
						entity.velocity.set(0, 0, 0);
					} else {
						var dist = tx - entity.position.x;
						var jDist = entity.getNum("jumpDist", 80.0) * (dist >= 0 ? 1.0 : -1.0);
						if (Math.abs(jDist) > Math.abs(dist)) jDist = dist;
						var flightTicks = 14.0;
						entity.velocity.set(jDist / flightTicks, 21.0, 0);
					}
					// Landing smash damage to overlapping contraptions
					for (other in entity.level.entities.copy()) {
						if (other.removed || other.isDead || other.type != EntityTypes.PLANT || !entity.isHostile(other)) continue;
						if (entity.overlapsXZ(other)) {
							entity.level.damageEntity(other, entity.getDamage(), DamageEffects.NONE, entity);
						}
					}
				}
			case MODE_SNAKE_FOOD:
				entity.position.x = entity.position.x * 0.7 + entity.getNum("startX", entity.position.x) * 0.3;
				entity.position.y = entity.position.y * 0.7 + entity.getNum("startY", 0.0) * 0.3;
				entity.position.z = entity.position.z * 0.7 + entity.getNum("startZ", entity.position.z) * 0.3;
			default:
		}
	}
}

// =============================================================================
// 5. CHAPTER 4 BOSS — THE GIANT + THE GIANT SNAKE TAIL (3-PHASE STATE MACHINE)
// =============================================================================

/**
 * 1:1 TheGiantSnakeTail (巨人蛇尾 — TheGiantSnakeTail.cs)
 */
class TheGiantSnakeTailBehaviour extends EntityBehaviour {
	public static inline final KILL_SNAKE_DISTANCE:Float = 32.0;
	public static inline final COLLIDE_SELF_DAMAGE:Float = 600.0;

	public function new() {
		super(NamespaceID.parse(VanillaIDs.THE_GIANT_SNAKE_TAIL));
	}

	override public function init(entity:Entity):Void {
		entity.setNum("targetGridIdx", entity.getLane() * entity.level.maxColumnCount + entity.getColumn());
	}

	override public function postTakeDamage(entity:Entity, input:DamageInput, output:DamageOutput):Void {
		// Transfer 100% of damage to parent TheGiant and keep tail segment alive!
		var head:Null<Entity> = entity.getField("giantHead");
		if (head != null && !head.removed && !head.isDead && output.bodyDamage > 0) {
			head.takeDamage(new DamageInput(output.bodyDamage, input.effects | DamageEffects.NO_DAMAGE_BLINK, input.source));
		}
		entity.health = entity.maxHealth;
	}

	override public function update(entity:Entity):Void {
		var parent:Null<Entity> = entity.getField("snakeParent");
		var head:Null<Entity> = entity.getField("giantHead");
		if (parent == null || parent.removed || head == null || head.removed) {
			entity.remove();
			return;
		}

		// Contact damage to hostile contraptions & self-bite check against Snake head!
		if (TheGiantBehaviour.isSnake(head)) {
			// Skip direct child of head for self-bite distance check
			if (parent != head && entity.position.distXZ(head.position) < KILL_SNAKE_DISTANCE) {
				entity.level.damageEntity(head, COLLIDE_SELF_DAMAGE, DamageEffects.MUTE, entity);
				TheGiantBehaviour.killSnake(head);
				return;
			}
			for (other in entity.level.entities.copy()) {
				if (other.removed || other.isDead || other.type != EntityTypes.PLANT || !entity.isHostile(other)) continue;
				if (entity.overlapsXZ(other)) {
					entity.level.damageEntity(other, entity.getDamage(), DamageEffects.MUTE, entity);
				}
			}
		}
	}

	public static function passTargetGrids(parent:Entity, gridIdx:Int):Void {
		var child:Null<Entity> = parent.getField("snakeChild");
		if (child != null && !child.removed) {
			var prevIdx = Std.int(child.getNum("targetGridIdx"));
			passTargetGrids(child, prevIdx);
			child.setNum("targetGridIdx", gridIdx);
		}
	}

	public static function moveTail(parent:Entity, speed:Float):Void {
		var child:Null<Entity> = parent.getField("snakeChild");
		if (child != null && !child.removed) {
			moveTail(child, speed);
			var idx = Std.int(child.getNum("targetGridIdx", -1));
			if (idx >= 0) Ch4Mausoleum.moveOrthogonally(child, idx, speed);
		}
	}

	public static function findTail(parent:Entity):Entity {
		var child:Null<Entity> = parent.getField("snakeChild");
		if (child == null || child.removed) return parent;
		return findTail(child);
	}
}

/**
 * 1:1 Chapter 4 Boss — TheGiant (巨人 — TheGiant.cs + TheGiant_States.cs + BossResistance_TheGiant.cs)
 */
class TheGiantBehaviour extends EntityBehaviour {
	// Phases
	public static inline final PHASE_1:Int = 0;
	public static inline final PHASE_2:Int = 1;
	public static inline final PHASE_3:Int = 2;

	// All 13 States
	public static inline final STATE_IDLE:Int = 0;
	public static inline final STATE_APPEAR:Int = 20;
	public static inline final STATE_DISASSEMBLY:Int = 21;
	public static inline final STATE_EYES:Int = 22;
	public static inline final STATE_ARMS:Int = 23;
	public static inline final STATE_ROAR:Int = 24;
	public static inline final STATE_BREATH:Int = 25;
	public static inline final STATE_PACMAN:Int = 26;
	public static inline final STATE_SNAKE:Int = 27;
	public static inline final STATE_STUNNED:Int = 28;
	public static inline final STATE_FAINT:Int = 29;
	public static inline final STATE_CHASE:Int = 30;
	public static inline final STATE_DEATH:Int = 31;

	// Exact Unity Constants
	public static inline final ZOMBIE_BLOCK_COLUMNS:Int = 2;
	public static inline final ZOMBIE_BLOCK_MOVE_INTERVAL:Int = 10;
	public static inline final EYE_BULLET_INTERVAL:Int = 30;
	public static inline final EYE_BULLET_COUNT:Int = 4;
	public static inline final EYE_BULLET_DAMAGE_MULT:Float = 3.0;
	public static inline final EYE_BULLET_SPEED:Float = 30.0;
	public static inline final ROAR_STUN_TIME:Int = 150;
	public static inline final PACMAN_BLOCK_COUNT:Int = 8;
	public static inline final PACMAN_DURATION:Int = 300;
	public static inline final PACMAN_MOVE_SPEED:Float = 3.0;
	public static inline final PACMAN_DAMAGE_MULT:Float = 0.01;
	public static inline final PACMAN_HEAL_MULT:Float = 2.0;
	public static inline final PACMAN_GHOST_DAMAGE:Float = 600.0;
	public static inline final SNAKE_BLOCK_COUNT:Int = 8;
	public static inline final SNAKE_COMBINE_COUNT:Int = 3;
	public static inline final SNAKE_MOVE_SPEED:Float = 6.0;
	public static inline final SNAKE_DAMAGE_MULT:Float = 0.03;
	public static inline final SNAKE_MAX_EAT_COUNT:Int = 8;
	public static inline final MAX_MALLEABLE_DAMAGE:Float = 3000.0;
	public static inline final MALLEABLE_DECAY_PHASE_3:Float = 10.0;
	public static inline final PHASE_3_HP_MULT:Float = 0.4;
	public static inline final CRY_INTERVAL:Int = 300;

	public function new() {
		super(NamespaceID.parse(VanillaIDs.THE_GIANT));
	}

	// ---- Public Inspection & Control Helpers ----

	public static inline function getPhase(boss:Entity):Int {
		return Std.int(boss.getNum("phase", PHASE_1));
	}

	public static inline function isPacman(boss:Entity):Bool {
		return boss.state == STATE_PACMAN && boss.bossSubState == 2;
	}

	public static inline function isSnake(boss:Entity):Bool {
		return boss.state == STATE_SNAKE && boss.bossSubState == 2;
	}

	public static inline function canAttractByBlackhole(boss:Entity):Bool {
		return boss.state == STATE_SNAKE && (boss.bossSubState == 2 || boss.bossSubState == 6);
	}

	public static function startAppear(boss:Entity):Void {
		boss.health = 1.0;
		enterState(boss, STATE_APPEAR);
	}

	public static function stun(boss:Entity, duration:Int):Void {
		if (boss == null || boss.removed || boss.isDead) return;
		if (boss.state == STATE_DISASSEMBLY || boss.state == STATE_PACMAN || boss.state == STATE_SNAKE
			|| boss.state == STATE_STUNNED || boss.state == STATE_FAINT || boss.state == STATE_DEATH) {
			return;
		}
		boss.level.playSound("zombie_hurt");
		boss.velocity.x = 0;
		enterState(boss, STATE_STUNNED);
		var sub:FrameTimer = boss.getField("subTimer");
		if (sub != null) sub.resetTime(duration);
	}

	public static function killPacman(boss:Entity):Void {
		if (!isPacman(boss)) return;
		boss.bossSubState = 6; // SUBSTATE_PACMAN_DEATH
		var sub:FrameTimer = boss.getField("subTimer");
		if (sub != null) sub.resetTime(60);
		boss.level.playSound("pacman_fail");
	}

	public static function killSnake(boss:Entity):Void {
		if (!isSnake(boss)) return;
		boss.bossSubState = 6; // SUBSTATE_SNAKE_DEATH
		var sub:FrameTimer = boss.getField("subTimer");
		if (sub != null) sub.resetTime(30);
		boss.level.playSound("pacman_fail");
	}

	/** Directly enters Snake state (spawning TheGiantSnakeTail segments) — useful for testing & scripted transitions. */
	public static function triggerSnakeState(boss:Entity):Void {
		if (boss == null || boss.removed || boss.isDead) return;
		enterState(boss, STATE_SNAKE);
	}

	/** Directly enters Pacman state — useful for testing & scripted transitions. */
	public static function triggerPacmanState(boss:Entity):Void {
		if (boss == null || boss.removed || boss.isDead) return;
		enterState(boss, STATE_PACMAN);
	}

	static inline function atLeft(boss:Entity):Bool {
		var centerX = boss.level.gridLeftX + boss.level.maxColumnCount * boss.level.gridWidth * 0.5;
		return boss.position.x < centerX;
	}

	static function setInactive(boss:Entity, inactive:Bool):Void {
		boss.setBool("inactive", inactive);
		boss.isInvincible = inactive;
		boss.isInvisible = inactive;
	}

	static function getCombinePosition(boss:Entity, leftSide:Bool):Vec3 {
		var level = boss.level;
		var x = leftSide ? level.getEntityColumnX(0) : level.getEntityColumnX(level.maxColumnCount - 1);
		var z = level.gridBottomZ + level.maxLaneCount * level.gridHeight * 0.5;
		return new Vec3(x, level.getGroundY(x, z), z);
	}

	static function enterState(boss:Entity, newState:Int):Void {
		boss.state = newState;
		boss.bossSubState = 0;
		boss.bossStateTicks = 0;
		var st:FrameTimer = boss.getField("stateTimer");
		var sub:FrameTimer = boss.getField("subTimer");

		// Restore default giant hitbox unless in Pacman/Snake
		if (newState != STATE_PACMAN && newState != STATE_SNAKE) {
			boss.size.set(240, 320, 320);
		}

		switch (newState) {
			case STATE_IDLE:
				if (st != null) st.resetTime(60);
			case STATE_APPEAR:
				if (st != null) st.resetTime(30);
				setInactive(boss, true);
			case STATE_DISASSEMBLY:
				if (sub != null) sub.resetTime(10);
			case STATE_EYES:
				if (sub != null) sub.resetTime(30);
			case STATE_ARMS:
				if (sub != null) sub.resetTime(30);
			case STATE_ROAR:
				if (sub != null) sub.resetTime(15);
			case STATE_BREATH:
				if (sub != null) sub.resetTime(30);
			case STATE_PACMAN:
				if (sub != null) sub.resetTime(10);
			case STATE_SNAKE:
				if (sub != null) sub.resetTime(10);
			case STATE_STUNNED:
				if (sub != null) sub.resetTime(30);
			case STATE_FAINT:
				boss.frozenTicks = 0;
				boss.sleepTicks = 0;
				boss.petrifiedTicks = 0;
				setInactive(boss, false);
				boss.isInvincible = true;
				removeAllZombieBlocks(boss);
				removeAllSnakeTails(boss);
				if (sub != null) sub.resetTime(90);
			case STATE_CHASE:
				if (sub != null) sub.resetTime(10);
			case STATE_DEATH:
				boss.frozenTicks = 0;
				boss.sleepTicks = 0;
				boss.petrifiedTicks = 0;
				setInactive(boss, false);
				removeAllZombieBlocks(boss);
				removeAllSnakeTails(boss);
				if (st != null) st.resetTime(120);
				boss.level.playSound("giant_roar");
			default:
		}
	}

	static function removeAllZombieBlocks(boss:Entity):Void {
		var list:Array<Entity> = boss.getField("zombieBlocks");
		if (list == null) return;
		for (b in list) if (!b.removed) b.remove();
		list.resize(0);
	}

	static function removeAllSnakeTails(boss:Entity):Void {
		var list:Array<Entity> = boss.getField("snakeTails");
		if (list == null) return;
		for (t in list) if (!t.removed) t.remove();
		list.resize(0);
		boss.setField("snakeChild", null);
	}

	static function areAllBlocksReached(boss:Entity):Bool {
		var list:Array<Entity> = boss.getField("zombieBlocks");
		if (list == null) return true;
		for (b in list) {
			if (!b.removed && !ZombieBlockEffectBehaviour.isReached(b)) return false;
		}
		return true;
	}

	static function spawnZombieBlock(boss:Entity, pos:Vec3):Null<Entity> {
		var blk = boss.level.spawn(Ch4Mausoleum.EFFECT_ZOMBIE_BLOCK, pos, boss);
		if (blk != null) {
			blk.faction = boss.faction;
			blk.setField("parentGiant", boss);
			var list:Array<Entity> = boss.getField("zombieBlocks");
			if (list == null) {
				list = [];
				boss.setField("zombieBlocks", list);
			}
			list.push(blk);
		}
		return blk;
	}

	static function spawnSnakeTail(boss:Entity, pos:Vec3, parent:Entity):Null<Entity> {
		var tail = boss.level.spawn(VanillaIDs.THE_GIANT_SNAKE_TAIL, pos, boss);
		if (tail != null) {
			tail.faction = boss.faction;
			tail.setField("giantHead", boss);
			tail.setField("snakeParent", parent);
			parent.setField("snakeChild", tail);
			var list:Array<Entity> = boss.getField("snakeTails");
			if (list == null) {
				list = [];
				boss.setField("snakeTails", list);
			}
			list.push(tail);
		}
		return tail;
	}

	static function doBossRoar(boss:Entity):Void {
		boss.level.screenShake(15, 5);
		for (ent in boss.level.entities) {
			if (ent.removed || ent.isDead || !boss.isHostile(ent)) continue;
			if (ent.type != EntityTypes.PLANT && ent.type != EntityTypes.ENEMY) continue;
			if (ent.definition.id.full == VanillaIDs.LIGHTNING_ORB) continue;
			if (ent.definition.id.full == VanillaIDs.NOTE_BLOCK) {
				NoteBlockBehaviour.chargeFromRoar(ent);
				continue;
			}
			if (ent.properties.getBool("mvz2:canDeactive", true)) {
				ent.applyPetrify(ROAR_STUN_TIME);
			}
		}
	}

	override public function init(entity:Entity):Void {
		entity.setField("stateTimer", new FrameTimer(60));
		entity.setField("subTimer", new FrameTimer(30));
		entity.setField("zombieBlocks", new Array<Entity>());
		entity.setField("snakeTails", new Array<Entity>());
		entity.setNum("phase", PHASE_1);
		entity.setNum("attackFlag", 0);
		entity.setNum("malleable", 0);
		entity.setNum("baseMaxHealth", entity.maxHealth);
		entity.setBool("flipX", false);
		entity.setBool("inactive", false);
		enterState(entity, STATE_IDLE);
	}

	override public function postTakeDamage(entity:Entity, input:DamageInput, output:DamageOutput):Void {
		// Exact BossResistance_TheGiant: Malleable damage reduction scales with accumulated damage (cap 3000)
		var isMalleable = (getPhase(entity) == PHASE_3 || entity.level.difficulty == "hard");
		if (isMalleable && output.bodyDamage > 0 && !input.hasEffect(Entity.DAMAGE_EFFECT_BYPASS_BOSS_ARMOR)) {
			var mal = entity.getNum("malleable");
			var reduceRatio = Math.min(0.85, Math.max(0.0, mal / MAX_MALLEABLE_DAMAGE));
			var refunded = output.bodyDamage * reduceRatio;
			entity.health = Math.min(entity.maxHealth, entity.health + refunded);
			entity.setNum("malleable", Math.min(MAX_MALLEABLE_DAMAGE, mal + (output.bodyDamage - refunded)));
		}
	}

	override public function postDeath(entity:Entity, info:DeathInfo):Void {
		if (getPhase(entity) != PHASE_3) {
			// Defeating Phase 1 / Phase 2 triggers Faint -> Phase 3 Revival!
			enterState(entity, STATE_FAINT);
		} else {
			// Defeating Phase 3 triggers final Death sequence!
			enterState(entity, STATE_DEATH);
		}
	}

	override public function update(entity:Entity):Void {
		entity.bossStateTicks++;

		// Phase 3 Malleable decay (10/tick)
		if (getPhase(entity) == PHASE_3) {
			entity.setNum("malleable", Math.max(0.0, entity.getNum("malleable") - MALLEABLE_DECAY_PHASE_3));
		}

		// Death & Faint states MUST tick even while entity.isDead == true!
		if (entity.state == STATE_FAINT) {
			updateFaint(entity);
			return;
		}
		if (entity.state == STATE_DEATH) {
			entity.deathTicks++;
			updateDeath(entity);
			return;
		}
		if (entity.isDead) {
			if (getPhase(entity) != PHASE_3) enterState(entity, STATE_FAINT);
			else enterState(entity, STATE_DEATH);
			return;
		}

		// Periodic giant zombie groan
		if (!entity.getBool("inactive") && entity.ageTicks % CRY_INTERVAL == 0) {
			entity.level.playSound("zombie_cry1");
		}

		// Direct contact crush (handles wide Z-span outside LevelEngine's 42px Z broadphase!)
		if (!entity.getBool("inactive") && entity.state != STATE_PACMAN && entity.state != STATE_SNAKE) {
			checkGiantBodyCrush(entity);
		}

		switch (entity.state) {
			case STATE_APPEAR: updateAppear(entity);
			case STATE_IDLE: updateIdle(entity);
			case STATE_DISASSEMBLY: updateDisassembly(entity);
			case STATE_EYES: updateEyes(entity);
			case STATE_ARMS: updateArms(entity);
			case STATE_ROAR: updateRoar(entity);
			case STATE_BREATH: updateBreath(entity);
			case STATE_PACMAN: updatePacmanState(entity);
			case STATE_SNAKE: updateSnakeState(entity);
			case STATE_STUNNED: updateStunned(entity);
			case STATE_CHASE: updateChase(entity);
			default:
		}
	}

	function checkGiantBodyCrush(boss:Entity):Void {
		for (other in boss.level.entities.copy()) {
			if (other.removed || other.isDead || !boss.isHostile(other)) continue;
			if (!boss.overlapsXZ(other)) continue;
			if (other.type == EntityTypes.CART) {
				other.die(new DeathInfo(boss, DamageEffects.CRUSH));
				other.remove();
				boss.level.playSound("smash");
			} else if (other.type == EntityTypes.PLANT && !other.isInvincible) {
				var out = boss.level.damageEntity(other, 1800.0, DamageEffects.CRUSH, boss);
				if (out.fatal) boss.level.playSound("smash");
			}
		}
	}

	function updateAppear(boss:Entity):Void {
		var st:FrameTimer = boss.getField("stateTimer");
		if (st == null) return;
		st.run();
		boss.health = Math.max(1.0, st.getProgress() * boss.maxHealth);
		boss.level.notifyBossHpChanged(boss);
		if (st.expired) {
			boss.health = boss.maxHealth;
			boss.level.notifyBossHpChanged(boss);
			enterState(boss, STATE_DISASSEMBLY);
		}
	}

	function updateIdle(boss:Entity):Void {
		var phase = getPhase(boss);
		if (phase == PHASE_3) {
			var canCrawl = (boss.position.x - boss.size.x * 0.5) > boss.level.gridLeftX;
			if (canCrawl) {
				if (boss.getBool("flipX")) enterState(boss, STATE_DISASSEMBLY);
				else enterState(boss, STATE_CHASE);
			} else if (boss.ageTicks % 15 == 0) {
				var lane = boss.rng.nextInt(0, boss.level.maxLaneCount);
				var pos = new Vec3(boss.position.x, 20, boss.level.getEntityLaneZ(lane));
				boss.level.spawn(VanillaIDs.ZOMBIE, pos, boss);
			}
			return;
		}

		// Phase 1 -> Phase 2 threshold at <= 50% HP!
		if (phase == PHASE_1 && boss.health <= boss.maxHealth * 0.5) {
			stun(boss, 30);
			return;
		}

		var st:FrameTimer = boss.getField("stateTimer");
		if (st != null && st.runToExpired()) {
			if (boss.bossSubState != 1) {
				enterState(boss, STATE_DISASSEMBLY);
			} else {
				enterState(boss, pickNextAttackState(boss));
			}
		}
	}

	function pickNextAttackState(boss:Entity):Int {
		var left = atLeft(boss);
		var phase2 = (getPhase(boss) == PHASE_2);
		var flag = Std.int(boss.getNum("attackFlag"));
		if (left) {
			var used = (flag & 1) != 0;
			boss.setNum("attackFlag", flag ^ 1);
			if (used) return phase2 ? STATE_SNAKE : STATE_BREATH;
			return STATE_EYES;
		} else {
			var used = (flag & 2) != 0;
			boss.setNum("attackFlag", flag ^ 2);
			if (used) return phase2 ? STATE_PACMAN : STATE_ROAR;
			return STATE_ARMS;
		}
	}

	function updateDisassembly(boss:Entity):Void {
		var sub:FrameTimer = boss.getField("subTimer");
		if (sub == null) return;
		sub.run();
		switch (boss.bossSubState) {
			case 0: // CURL -> split into ZombieBlocks flying/jumping to opposite side
				if (sub.expired) {
					setInactive(boss, true);
					var left = atLeft(boss);
					boss.bossSubState = left ? 2 : 1;
					sub.resetTime(30);
					var phase2 = (getPhase(boss) == PHASE_2);
					var lanes = boss.level.maxLaneCount;
					var startCol = left ? 0 : (boss.level.maxColumnCount - 1);
					var endCol = left ? (boss.level.maxColumnCount - 1) : 0;
					for (c in 0...ZOMBIE_BLOCK_COLUMNS) {
						for (l in 0...lanes) {
							var idx = l + c * lanes;
							var blk = spawnZombieBlock(boss, boss.position.clone());
							if (blk != null) {
								var sp = boss.level.getEntityGridPosition(startCol, l);
								var tp = boss.level.getEntityGridPosition(endCol, l);
								blk.setNum("blockMode", phase2 ? ZombieBlockEffectBehaviour.MODE_JUMP : ZombieBlockEffectBehaviour.MODE_FLY);
								blk.setNum("startX", sp.x);
								blk.setNum("startZ", sp.z);
								blk.setNum("targetX", tp.x);
								blk.setNum("targetY", tp.y);
								blk.setNum("targetZ", tp.z);
								blk.setNum("moveCd", 30 + idx * ZOMBIE_BLOCK_MOVE_INTERVAL);
								if (phase2) {
									blk.properties.set("mvz2:gravity", 3.0);
									blk.setNum("jumpDist", (boss.rng.nextInt(0, 2) + 1) * boss.level.gridWidth);
								}
							}
						}
					}
					boss.level.playSound("odd");
					boss.position = getCombinePosition(boss, !left);
				}
			case 1, 2: // TO_LEFT / TO_RIGHT
				if (sub.expired) {
					if (!areAllBlocksReached(boss)) {
						sub.reset();
						return;
					}
					boss.bossSubState = 3; // COMBINE
					sub.resetTime(15);
					var blocks:Array<Entity> = boss.getField("zombieBlocks");
					if (blocks != null) {
						for (b in blocks) {
							b.setNum("blockMode", ZombieBlockEffectBehaviour.MODE_TRANSFORM);
							b.setNum("targetX", boss.position.x);
							b.setNum("targetY", boss.position.y);
							b.setNum("targetZ", boss.position.z);
						}
					}
				}
			case 3: // COMBINE
				if (sub.expired) {
					removeAllZombieBlocks(boss);
					setInactive(boss, false);
					var left = atLeft(boss);
					boss.setBool("flipX", left);
					boss.faceLeft = !left;
					boss.setNum("malleable", 0);
					boss.level.playSound("odd");
					boss.bossSubState = 4; // RESTORE
					sub.resetTime(30);
				}
			case 4: // RESTORE
				if (sub.expired) {
					if (getPhase(boss) == PHASE_3) {
						if (boss.getBool("flipX")) enterState(boss, STATE_DISASSEMBLY);
						else enterState(boss, STATE_CHASE);
					} else {
						enterState(boss, STATE_IDLE);
						boss.bossSubState = 1; // SUBSTATE_REFORMED
					}
				}
			default:
		}
	}

	function updateEyes(boss:Entity):Void {
		var sub:FrameTimer = boss.getField("subTimer");
		if (sub == null) return;
		sub.run();
		switch (boss.bossSubState) {
			case 0: // OPEN
				if (sub.expired) {
					boss.bossSubState = 1;
					sub.resetTime(EYE_BULLET_INTERVAL * EYE_BULLET_COUNT);
				}
			case 1: // FIRE
				if (sub.passedInterval(EYE_BULLET_INTERVAL)) {
					fireEyeBeam(boss, (Std.int(sub.frame / EYE_BULLET_INTERVAL) % 2) == 0);
				}
				if (sub.expired) {
					boss.bossSubState = 2;
					sub.resetTime(30);
				}
			case 2: // CLOSE
				if (sub.expired) enterState(boss, STATE_IDLE);
			default:
		}
	}

	function fireEyeBeam(boss:Entity, outerEye:Bool):Void {
		var target:Null<Entity> = null;
		var bestX = Math.POSITIVE_INFINITY;
		var dir = boss.getFacingX();
		for (e in boss.level.entities) {
			if (!e.canBeTargeted() || e.type != EntityTypes.PLANT || !boss.isHostile(e)) continue;
			var dx = (e.position.x - boss.position.x) * dir;
			if (dx > 0 && dx < bestX) {
				bestX = dx;
				target = e;
			}
		}
		var eyeOffset = new Vec3((outerEye ? 70.0 : 140.0) * dir, 140.0, 0);
		var startPos = boss.position.add(eyeOffset);
		var aimPos = target != null ? target.position.add(new Vec3(0, 24, 0)) : startPos.add(new Vec3(dir * 400.0, -140.0, 0));
		var diff = aimPos.sub(startPos);
		var len = Math.sqrt(diff.x * diff.x + diff.y * diff.y + diff.z * diff.z);
		if (len < 0.01) len = 1.0;

		var bullet = boss.level.spawn(VanillaIDs.REFLECTION_BULLET, startPos, boss);
		if (bullet != null) {
			bullet.faction = boss.faction;
			bullet.velocity.set(diff.x / len * EYE_BULLET_SPEED, diff.y / len * EYE_BULLET_SPEED, diff.z / len * EYE_BULLET_SPEED);
			bullet.properties.set("mvz2:damage", boss.getDamage() * EYE_BULLET_DAMAGE_MULT);
			bullet.scaleX = 2.0;
			bullet.scaleY = 2.0;
		}
		boss.level.screenShake(5, 5);
		boss.level.playSound("reflection");
		boss.level.playSound("mine_explode");
		boss.level.spawnEffect("giant_eye_beam", startPos.x, startPos.z, {tx: aimPos.x, ty: aimPos.z, radius: 36.0});
	}

	function updateArms(boss:Entity):Void {
		var sub:FrameTimer = boss.getField("subTimer");
		if (sub == null) return;
		sub.run();
		switch (boss.bossSubState) {
			case 0: // OUTER_LIFT
				if (sub.expired) { boss.bossSubState = 1; sub.resetTime(5); }
			case 1: // OUTER_SMASH
				if (sub.expired) { armSmash(boss, true); boss.bossSubState = 2; sub.resetTime(25); }
			case 2: // OUTER_SMASHED
				if (sub.expired) { boss.bossSubState = 3; sub.resetTime(30); }
			case 3: // INNER_LIFT
				if (sub.expired) { boss.bossSubState = 4; sub.resetTime(5); }
			case 4: // INNER_SMASH
				if (sub.expired) { armSmash(boss, false); boss.bossSubState = 5; sub.resetTime(25); }
			case 5: // INNER_SMASHED
				if (sub.expired) enterState(boss, STATE_IDLE);
			default:
		}
	}

	function armSmash(boss:Entity, outer:Bool):Void {
		var sizeX = 80.0 + boss.size.x * 0.5;
		var cx = boss.position.x + sizeX * 0.5 * boss.getFacingX();
		var cz = outer ? (boss.position.z - 120.0) : (boss.position.z + 40.0);
		var smashed = false;
		for (other in boss.level.entities.copy()) {
			if (other.removed || other.isDead || other.type != EntityTypes.PLANT || !boss.isHostile(other)) continue;
			if (Math.abs(other.position.x - cx) <= sizeX * 0.5 + other.size.x * 0.5
				&& Math.abs(other.position.z - cz) <= 80.0 + other.size.z * 0.5) {
				var out = boss.level.damageEntity(other, 1800.0, DamageEffects.CRUSH, boss);
				if (out.fatal) smashed = true;
			}
		}
		if (smashed) boss.level.playSound("smash");
		boss.level.playSound("thump");
		boss.level.screenShake(10, 15);
		boss.level.spawnEffect("giant_slam", cx, cz, {radius: 120.0});
	}

	function updateRoar(boss:Entity):Void {
		var sub:FrameTimer = boss.getField("subTimer");
		if (sub == null) return;
		sub.run();
		switch (boss.bossSubState) {
			case 0:
				if (sub.expired) {
					boss.bossSubState = 1;
					sub.resetTime(90);
					boss.level.playSound("giant_roar");
				}
			case 1:
				doBossRoar(boss);
				if (sub.expired) { boss.bossSubState = 2; sub.resetTime(15); }
			case 2:
				if (sub.expired) enterState(boss, STATE_IDLE);
			default:
		}
	}

	function updateBreath(boss:Entity):Void {
		var sub:FrameTimer = boss.getField("subTimer");
		if (sub == null) return;
		sub.run();
		switch (boss.bossSubState) {
			case 0:
				if (sub.expired) {
					boss.bossSubState = 1;
					sub.resetTime(45);
					boss.level.playSound("poison_cast");
					var dir = boss.getFacingX();
					for (lane in 0...boss.level.maxLaneCount) {
						var gx = boss.position.x + 80.0 * dir;
						var gz = boss.level.getEntityLaneZ(lane);
						var gas = boss.level.spawn(VanillaIDs.MUMMY_GAS, new Vec3(gx, 0, gz), boss);
						if (gas != null) {
							gas.faction = boss.faction;
							gas.velocity.set(dir * 1.0, 0, 0);
						}
						boss.level.spawnEffect("petrify_dust", gx, gz, {radius: 60.0, color: 0xCC66FF});
					}
				}
			case 1:
				if (sub.expired) { boss.bossSubState = 2; sub.resetTime(15); }
			case 2:
				if (sub.expired) enterState(boss, STATE_IDLE);
			default:
		}
	}

	function updatePacmanState(boss:Entity):Void {
		var sub:FrameTimer = boss.getField("subTimer");
		if (sub == null) return;
		sub.run();
		switch (boss.bossSubState) {
			case 0: // CURL
				if (sub.expired) {
					setInactive(boss, true);
					boss.bossSubState = 1;
					sub.resetTime(20);
					boss.position = getCombinePosition(boss, false);
				}
			case 1: // FORM
				if (sub.expired) {
					setInactive(boss, false);
					boss.size.set(240, 240, 240);
					boss.setNum("malleable", 0);
					boss.bossSubState = 2; // SUBSTATE_PACMAN
					sub.resetTime(PACMAN_DURATION);
					boss.level.playSound("pacman_start");
					pickPacmanTarget(boss);
				}
			case 2: // SUBSTATE_PACMAN
				var ghost = findNearestPacmanGhost(boss);
				var idx = Std.int(boss.getNum("targetGridIdx"));
				if (Ch4Mausoleum.moveOrthogonally(boss, idx, PACMAN_MOVE_SPEED)) {
					pickPacmanTarget(boss);
				}
				// Eat overlapping contraptions unless panicking from an evoked Devourer Ghost!
				if (ghost == null) {
					for (other in boss.level.entities.copy()) {
						if (other.removed || other.isDead || other.type != EntityTypes.PLANT || !boss.isHostile(other) || other.isInvincible) continue;
						if (boss.overlapsXZ(other)) {
							var out = boss.level.damageEntity(other, boss.getDamage() * PACMAN_DAMAGE_MULT, DamageEffects.MUTE, boss);
							var dealt = out.bodyDamage + out.armorDamage;
							if (dealt > 0) boss.health = Math.min(boss.maxHealth, boss.health + dealt * PACMAN_HEAL_MULT);
							if (out.fatal) boss.level.playSound("pacman_kill");
						}
					}
				}
				if (ghost == null && sub.expired) {
					endPacman(boss);
				}
			case 6: // SUBSTATE_PACMAN_DEATH
				if (sub.expired) endPacman(boss);
			case 3: // PACMAN_END -> COMBINE
				if (sub.expired) {
					setInactive(boss, false);
					boss.size.set(240, 320, 320);
					boss.setBool("flipX", true);
					boss.faceLeft = false;
					boss.setNum("malleable", 0);
					enterState(boss, STATE_IDLE);
					boss.bossSubState = 1;
				}
			default:
		}
	}

	function findNearestPacmanGhost(boss:Entity):Null<Entity> {
		var best:Null<Entity> = null;
		var bestDist = Math.POSITIVE_INFINITY;
		for (e in boss.level.entities) {
			if (DevourerBehaviour.isPacmanGhost(e)) {
				var d = boss.position.distXZ(e.position);
				if (d < bestDist) {
					bestDist = d;
					best = e;
				}
			}
		}
		return best;
	}

	function pickPacmanTarget(boss:Entity):Void {
		var ghost = findNearestPacmanGhost(boss);
		if (ghost != null) {
			var next = Ch4Mausoleum.pickNextOrthogonalGrid(boss.level, boss.getColumn(), boss.getLane(), ghost.position, true);
			boss.setNum("targetGridIdx", next);
			return;
		}
		var nearest:Null<Entity> = null;
		var best = Math.POSITIVE_INFINITY;
		for (e in boss.level.entities) {
			if (!e.canBeTargeted() || e.type != EntityTypes.PLANT || !boss.isHostile(e)) continue;
			var d = boss.position.distXZ(e.position);
			if (d < best) { best = d; nearest = e; }
		}
		var next = Ch4Mausoleum.pickNextOrthogonalGrid(boss.level, boss.getColumn(), boss.getLane(), nearest != null ? nearest.position : null, false);
		boss.setNum("targetGridIdx", next);
	}

	function endPacman(boss:Entity):Void {
		setInactive(boss, true);
		boss.position = getCombinePosition(boss, true);
		boss.bossSubState = 3;
		var sub:FrameTimer = boss.getField("subTimer");
		if (sub != null) sub.resetTime(25);
	}

	function updateSnakeState(boss:Entity):Void {
		var sub:FrameTimer = boss.getField("subTimer");
		if (sub == null) return;
		sub.run();
		switch (boss.bossSubState) {
			case 0: // CURL
				if (sub.expired) {
					setInactive(boss, true);
					boss.bossSubState = 1;
					sub.resetTime(15);
				}
			case 1: // FORM Snake Head + initial 2 TheGiantSnakeTail segments!
				if (sub.expired) {
					setInactive(boss, false);
					boss.size.set(80, 80, 80);
					boss.setBool("flipX", false);
					boss.faceLeft = true;
					boss.setNum("malleable", 0);
					var level = boss.level;
					boss.position = level.getEntityGridPosition(0, 0);
					var lastTail:Entity = boss;
					for (i in 1...SNAKE_COMBINE_COUNT) {
						var tPos = level.getEntityGridPosition(0, i < level.maxLaneCount ? i : 0);
						var tail = spawnSnakeTail(boss, tPos, lastTail);
						if (tail != null) lastTail = tail;
					}
					boss.bossSubState = 2; // SUBSTATE_SNAKE
					boss.setNum("targetGridIdx", boss.getLane() * level.maxColumnCount + boss.getColumn());
					pickSnakeTarget(boss);
				}
			case 2: // SUBSTATE_SNAKE sweeping across lanes!
				var tails:Array<Entity> = boss.getField("snakeTails");
				if (tails != null && tails.length >= SNAKE_MAX_EAT_COUNT - 1) {
					endSnake(boss);
					return;
				}
				TheGiantSnakeTailBehaviour.moveTail(boss, SNAKE_MOVE_SPEED);
				var idx = Std.int(boss.getNum("targetGridIdx"));
				if (Ch4Mausoleum.moveOrthogonally(boss, idx, SNAKE_MOVE_SPEED)) {
					pickSnakeTarget(boss);
				}
				// Head damages overlapping contraptions
				for (other in boss.level.entities.copy()) {
					if (other.removed || other.isDead || other.type != EntityTypes.PLANT || !boss.isHostile(other) || other.isInvincible) continue;
					if (boss.overlapsXZ(other)) {
						boss.level.damageEntity(other, boss.getDamage() * SNAKE_DAMAGE_MULT, DamageEffects.MUTE, boss);
					}
				}
			case 6: // SUBSTATE_SNAKE_DEATH
				if (sub.expired) endSnake(boss);
			case 3: // SUBSTATE_SNAKE_END -> reform on right side
				if (sub.expired) {
					setInactive(boss, false);
					boss.size.set(240, 320, 320);
					boss.setBool("flipX", false);
					boss.faceLeft = true;
					boss.setNum("malleable", 0);
					enterState(boss, STATE_IDLE);
					boss.bossSubState = 1;
				}
			default:
		}
	}

	function pickSnakeTarget(boss:Entity):Void {
		var level = boss.level;
		var col = boss.getColumn();
		var lane = boss.getLane();

		// Eat Snake Food ZombieBlock at current tile -> grow a new TheGiantSnakeTail!
		for (e in level.entities.copy()) {
			if (e.removed || e.definition.id.full != Ch4Mausoleum.EFFECT_ZOMBIE_BLOCK) continue;
			if (Std.int(e.getNum("blockMode")) != ZombieBlockEffectBehaviour.MODE_SNAKE_FOOD) continue;
			if (e.getColumn() == col && e.getLane() == lane) {
				e.remove();
				level.playSound("pacman_kill");
				var tailEnd = TheGiantSnakeTailBehaviour.findTail(boss);
				spawnSnakeTail(boss, tailEnd.position.clone(), tailEnd);
			}
		}

		// Find or spawn Snake Food
		var food:Null<Entity> = null;
		for (e in level.entities) {
			if (!e.removed && e.definition.id.full == Ch4Mausoleum.EFFECT_ZOMBIE_BLOCK
				&& Std.int(e.getNum("blockMode")) == ZombieBlockEffectBehaviour.MODE_SNAKE_FOOD) {
				food = e;
				break;
			}
		}
		if (food == null) {
			var validGrids:Array<LawnGrid> = [];
			for (g in level.grids) {
				if (!gridHasTail(level, g.column, g.lane)) validGrids.push(g);
			}
			if (validGrids.length > 0) {
				var pick = validGrids[boss.rng.nextInt(0, validGrids.length)];
				var gp = level.getEntityGridPosition(pick.column, pick.lane);
				food = spawnZombieBlock(boss, new Vec3(gp.x, 400.0, gp.z));
				if (food != null) {
					food.setNum("blockMode", ZombieBlockEffectBehaviour.MODE_SNAKE_FOOD);
					food.setNum("startX", gp.x);
					food.setNum("startY", gp.y);
					food.setNum("startZ", gp.z);
				}
			}
		}

		var curIdx = Std.int(boss.getNum("targetGridIdx"));
		TheGiantSnakeTailBehaviour.passTargetGrids(boss, curIdx);
		var nextIdx = Ch4Mausoleum.pickNextOrthogonalGrid(
			level, col, lane,
			food != null ? new Vec3(food.getNum("startX", food.position.x), 0, food.getNum("startZ", food.position.z)) : null,
			false,
			(nc, nl) -> !gridHasTail(level, nc, nl)
		);
		boss.setNum("targetGridIdx", nextIdx);
	}

	static function gridHasTail(level:LevelEngine, col:Int, lane:Int):Bool {
		for (e in level.entities) {
			if (!e.removed && e.definition.id.full == VanillaIDs.THE_GIANT_SNAKE_TAIL && e.getColumn() == col && e.getLane() == lane) {
				return true;
			}
		}
		return false;
	}

	function endSnake(boss:Entity):Void {
		removeAllZombieBlocks(boss);
		removeAllSnakeTails(boss);
		setInactive(boss, true);
		boss.position = getCombinePosition(boss, false);
		boss.bossSubState = 3;
		var sub:FrameTimer = boss.getField("subTimer");
		if (sub != null) sub.resetTime(25);
	}

	function updateStunned(boss:Entity):Void {
		var sub:FrameTimer = boss.getField("subTimer");
		if (sub == null) return;
		sub.run();
		if (boss.bossSubState == 0) {
			if (sub.expired) {
				boss.level.playSound("thump");
				boss.level.screenShake(5, 10);
				boss.bossSubState = 1;
				sub.resetTime(30);
			}
		} else if (sub.expired) {
			if (getPhase(boss) == PHASE_1 && boss.health <= boss.maxHealth * 0.5) {
				boss.setNum("phase", PHASE_2);
			}
			enterState(boss, STATE_IDLE);
		}
	}

	function updateFaint(boss:Entity):Void {
		var sub:FrameTimer = boss.getField("subTimer");
		if (sub == null) return;
		sub.run();
		switch (boss.bossSubState) {
			case 0: // SUBSTATE_FAINT (90t)
				if (sub.expired) {
					boss.level.playSound("thump");
					boss.level.screenShake(5, 10);
					boss.bossSubState = 1; // SUBSTATE_HEAL
					sub.resetTime(30);
					// Apply TheGiantPhase3Buff (0.4x maxHealth!) & switch BGM!
					var baseMax = boss.getNum("baseMaxHealth", 20000.0);
					boss.maxHealth = baseMax * PHASE_3_HP_MULT;
					boss.setNum("phase", PHASE_3);
					boss.level.bgmOverride = VanillaIDs.BGM_MAUSOLEUM_BOSS_2;
				}
			case 1: // SUBSTATE_HEAL (30t -> Revives into Phase 3!)
				boss.health = boss.maxHealth * sub.getProgress();
				boss.level.notifyBossHpChanged(boss);
				if (sub.expired) {
					boss.health = boss.maxHealth;
					boss.isDead = false;
					boss.deathTicks = 0;
					boss.isInvincible = false;
					boss.isInvisible = false;
					boss.bossSubState = 2; // SUBSTATE_ROAR
					sub.resetTime(90);
					boss.level.playSound("giant_roar");
					boss.level.notifyBossHpChanged(boss);
				}
			case 2: // SUBSTATE_ROAR (90t)
				doBossRoar(boss);
				if (sub.expired) {
					boss.bossSubState = 3;
					sub.resetTime(30);
				}
			case 3: // SUBSTATE_ROAR_END (30t)
				if (sub.expired) {
					if (boss.getBool("flipX")) enterState(boss, STATE_DISASSEMBLY);
					else enterState(boss, STATE_CHASE);
				}
			default:
		}
	}

	function updateChase(boss:Entity):Void {
		var sub:FrameTimer = boss.getField("subTimer");
		if (sub == null) return;
		sub.run();
		switch (boss.bossSubState) {
			case 0: // CRAWL_START
				if (sub.expired) {
					boss.bossSubState = 1;
					sub.resetTime(10);
					boss.level.playSound("thump");
					boss.level.screenShake(5, 10);
					boss.level.spawnEffect("giant_slam", boss.position.x, boss.position.z, {radius: 90.0});
				}
			case 1: // CRAWL
				boss.velocity.x = boss.getFacingX() * 1.5;
				if (sub.expired) {
					boss.velocity.x = 0;
					boss.bossSubState = 2;
					sub.resetTime(10);
				}
			case 2: // CRAWL_END
				if (sub.expired) {
					if (boss.getBool("flipX")) {
						enterState(boss, STATE_DISASSEMBLY);
					} else if ((boss.position.x - boss.size.x * 0.5) <= boss.level.gridLeftX) {
						enterState(boss, STATE_IDLE);
					} else {
						boss.bossSubState = 0;
						sub.resetTime(10);
					}
				}
			default:
		}
	}

	function updateDeath(boss:Entity):Void {
		boss.velocity.set(0, 0, 0);
		boss.level.screenShake(5, 2);
		var st:FrameTimer = boss.getField("stateTimer");
		if (st != null && st.runToExpired()) {
			boss.level.playSound("zombie_death");
			boss.level.playSound("explosion1");
			boss.level.screenShake(20, 30);
			boss.level.spawnEffect("giant_slam", boss.position.x, boss.position.z, {radius: 160.0, intensity: 1.5});
			boss.level.spawnVfx("explosion", boss.position.x, 40.0, boss.position.z, 0xFF6622, 120.0);
			removeAllZombieBlocks(boss);
			removeAllSnakeTails(boss);
			boss.remove();
		}
	}
}
