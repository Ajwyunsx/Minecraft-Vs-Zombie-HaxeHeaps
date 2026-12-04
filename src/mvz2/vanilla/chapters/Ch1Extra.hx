package mvz2.vanilla.chapters;

import mvz2.vanilla.VanillaContent;
import mvz2.vanilla.VanillaIDs;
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

/**
 * Wave 3 Chapter 1 Extra & Shared Entities Module.
 * Registers via VanillaContent.registerChapterHooks({ chapterId: "ch1_extra", ... }):
 *   - Obstacles: ObstacleCommon, ObstacleDestroyContraption, GargoyleStatue
 *   - Enemies: Gargoyle, Napstablook, BoneWall, MutantZombie, MegaMutantZombie, Imp, Berserker, FlagZombie
 *   - Cart: PumpkinCarriage
 *   - Special Contraptions: RandomChina, ErrorBlock
 */
class Ch1Extra {
	public static function register():Void {
		VanillaContent.registerChapterHooks({
			chapterId: "ch1_extra",
			register: registerEntities
		});
	}

	public static function registerEntities(engine:LevelEngine):Void {
		// 1. Shared obstacle behaviours
		engine.registerBehaviour(new ObstacleCommonBehaviour());
		engine.registerBehaviour(new ObstacleDestroyContraptionBehaviour());

		// 2. Gargoyle Statue (Obstacle)
		var statueDef = ensureObstacleDef(engine, VanillaIDs.GARGOYLE_STATUE, 1800.0);
		statueDef.properties.set("mvz2:shell", NamespaceID.parse("mvz2:stone"));
		statueDef.properties.set("mvz2:deathSound", NamespaceID.parse("mvz2:stone"));
		statueDef.properties.set("mvz2:size", new Vec3(48, 96, 48));
		statueDef.properties.set("mvz2:gridLayers", [
			NamespaceID.parse(LawnGrid.LAYER_MAIN),
			NamespaceID.parse(LawnGrid.LAYER_CARRIER)
		]);
		attachBehaviourId(statueDef, "mvz2:obstacle_common");
		attachBehaviourId(statueDef, "mvz2:obstacle_destroy_contraption");
		var statueBeh = new GargoyleStatueBehaviour();
		engine.registerBehaviour(statueBeh);
		attachBehaviourId(statueDef, statueBeh.id.full);

		// 3. Gargoyle (Enemy — revived from GargoyleStatue on Final Wave)
		var gargoyleDef = VanillaContent.registerEnemy(engine, VanillaIDs.GARGOYLE, new GargoyleBehaviour(), {
			maxHealth: 900.0,
			speed: 1.0,
			damage: 100.0,
			shell: "mvz2:stone",
			includeCoreBehaviour: false
		});
		ensureEnemyCommon(engine, gargoyleDef);

		// 4. Napstablook (Friendly/harmless Whack-a-Ghost & Ch1 ghost — custom AI, no melee biting)
		var napstaDef = VanillaContent.registerEnemy(engine, VanillaIDs.NAPSTABLOOK, new NapstablookBehaviour(), {
			maxHealth: 10000.0,
			speed: 1.0,
			shell: "mvz2:apparition",
			isFlying: true,
			includeCoreBehaviour: false
		});
		stripBehaviourId(napstaDef, "mvz2:enemy_common");

		// 5. BoneWall (Stationary Necromancer shield barrier — custom AI, no melee biting)
		var boneWallDef = VanillaContent.registerEnemy(engine, VanillaIDs.BONE_WALL, new BoneWallBehaviour(), {
			maxHealth: 350.0,
			speed: 0.0,
			shell: "mvz2:bone",
			includeCoreBehaviour: false
		});
		boneWallDef.properties.set("mvz2:maxTimeout", 240);
		stripBehaviourId(boneWallDef, "mvz2:enemy_common");

		// 6. MutantZombie & MegaMutantZombie (Gargantuar — custom 5-state machine, throws Imp at <50% HP, ground smash)
		var mutantDef = VanillaContent.registerEnemy(engine, VanillaIDs.MUTANT_ZOMBIE, new MutantZombieBehaviour(VanillaIDs.MUTANT_ZOMBIE), {
			maxHealth: 3000.0,
			speed: 1.0,
			damage: 1000000.0,
			shell: "mvz2:flesh",
			includeCoreBehaviour: false
		});
		mutantDef.properties.set("mvz2:size", new Vec3(80, 170, 60));
		mutantDef.properties.set("mvz2:range", 40.0);
		mutantDef.properties.set("mvz2:takenCrushDamage", 900.0);
		mutantDef.properties.set("mvz2:mass", 2.0);
		stripBehaviourId(mutantDef, "mvz2:enemy_common");

		var megaMutantDef = VanillaContent.registerEnemy(engine, VanillaIDs.MEGA_MUTANT_ZOMBIE, new MutantZombieBehaviour(VanillaIDs.MEGA_MUTANT_ZOMBIE), {
			maxHealth: 6000.0,
			speed: 1.0,
			damage: 1000000.0,
			shell: "mvz2:flesh",
			includeCoreBehaviour: false
		});
		megaMutantDef.properties.set("mvz2:size", new Vec3(80, 170, 60));
		megaMutantDef.properties.set("mvz2:range", 40.0);
		megaMutantDef.properties.set("mvz2:takenCrushDamage", 900.0);
		megaMutantDef.properties.set("mvz2:mass", 2.0);
		stripBehaviourId(megaMutantDef, "mvz2:enemy_common");

		// 7. Imp (Thrown by MutantZombie / MegaMutantZombie)
		var impDef = VanillaContent.registerEnemy(engine, VanillaIDs.IMP, new ImpBehaviour(), {
			maxHealth: 200.0,
			speed: 1.5,
			damage: 100.0,
			shell: "mvz2:flesh",
			includeCoreBehaviour: false
		});
		impDef.properties.set("mvz2:size", new Vec3(16, 54, 16));
		impDef.properties.set("mvz2:gravity", 1.0);
		impDef.properties.set("mvz2:mass", -1.0);
		ensureEnemyCommon(engine, impDef);

		// 8. Berserker (Fast explosive Wither Skeleton — explodes on death)
		var berserkerDef = VanillaContent.registerEnemy(engine, VanillaIDs.BERSERKER, new Ch1BerserkerBehaviour(), {
			maxHealth: 200.0,
			speed: 2.0,
			damage: 100.0,
			startingArmor: VanillaIDs.BERSERKER_HELMET,
			shell: "mvz2:wither_bone",
			includeCoreBehaviour: false
		});
		berserkerDef.properties.set("mvz2:range", 80.0);
		berserkerDef.properties.set("mvz2:size", new Vec3(38, 103, 38));
		ensureEnemyCommon(engine, berserkerDef);

		// 9. FlagZombie (Fast wave-leader zombie)
		var flagDef = VanillaContent.registerEnemy(engine, VanillaIDs.FLAG_ZOMBIE, new FlagZombieBehaviour(), {
			maxHealth: 200.0,
			speed: 2.0,
			damage: 100.0,
			shell: "mvz2:flesh",
			includeCoreBehaviour: false
		});
		ensureEnemyCommon(engine, flagDef);

		// 10. PumpkinCarriage (Ch1 Halloween glowing lane cart)
		var carriageDef = VanillaContent.registerCart(engine, VanillaIDs.PUMPKIN_CARRIAGE, new PumpkinCarriageBehaviour(), {
			speed: 16.0
		});
		carriageDef.properties.set("mvz2:isLightSource", true);
		carriageDef.properties.set("mvz2:lightRange", new Vec3(256, 256, 256));
		carriageDef.properties.set("mvz2:lightColor", "#00FF00");

		// 11. RandomChina (Prologue special contraption — random spawn on death + chaotic Evoke events)
		VanillaContent.registerContraption(engine, VanillaIDs.RANDOM_CHINA, new RandomChinaBehaviour(), {
			cost: 50,
			maxHealth: 900.0,
			rechargeId: VanillaIDs.RECHARGE_SHORT,
			placement: "mvz2:normal"
		});

		// 12. ErrorBlock (Special secret block — filling entire lawn transforms into Anti-Gravity Pad)
		var errDef = VanillaContent.registerContraption(engine, VanillaIDs.ERROR_BLOCK, new ErrorBlockBehaviour(), {
			cost: 0,
			maxHealth: 200.0,
			rechargeId: VanillaIDs.RECHARGE_NONE,
			placement: "mvz2:normal"
		});
		errDef.properties.set("mvz2:no_evoke", true);
	}

	static function ensureObstacleDef(engine:LevelEngine, id:String, maxHealth:Float):EntityDefinition {
		var def = engine.getEntityDefinition(id);
		if (def == null) {
			def = new EntityDefinition(NamespaceID.parse(id), EntityTypes.OBSTACLE);
			def.properties.set("mvz2:maxHealth", maxHealth);
			def.properties.set("mvz2:faction", 1);
			engine.registerEntityDef(def);
		} else if (!def.properties.hasOwn("mvz2:maxHealth")) {
			def.properties.set("mvz2:maxHealth", maxHealth);
		}
		return def;
	}

	static function attachBehaviourId(def:EntityDefinition, behId:String):Void {
		var nid = NamespaceID.parse(behId);
		for (b in def.behaviourIds) {
			if (b.full == nid.full) return;
		}
		def.behaviourIds.push(nid);
	}

	static function stripBehaviourId(def:EntityDefinition, behId:String):Void {
		var i = def.behaviourIds.length - 1;
		while (i >= 0) {
			if (def.behaviourIds[i].full == behId) {
				def.behaviourIds.splice(i, 1);
			}
			i--;
		}
	}

	static function ensureEnemyCommon(engine:LevelEngine, def:EntityDefinition):Void {
		if (engine.behaviourDefs.exists("mvz2:enemy_common")) {
			attachBehaviourId(def, "mvz2:enemy_common");
		}
	}
}

// =============================================================================
// SHARED OBSTACLE BEHAVIOURS & GARGOYLE STATUE
// =============================================================================

/** Exact ObstacleCommonBehaviour.cs: plays death sound, shatters fragments, removes immediately. */
class ObstacleCommonBehaviour extends EntityBehaviour {
	public function new() {
		super(NamespaceID.parse("mvz2:obstacle_common"));
	}

	override public function postDeath(entity:Entity, info:DeathInfo):Void {
		var deathSnd = entity.properties.getID("mvz2:deathSound");
		var sndKey = (deathSnd != null && deathSnd.path != "stone") ? deathSnd.path : "stone1";
		entity.level.playSound(sndKey);
		entity.level.spawnVfx("fragment", entity.position.x, entity.position.y + 32, entity.position.z, 0x888899, 32, entity.definition.id.full);
		entity.remove();
	}
}

/** Exact ObstacleDestroyContraptionBehaviour.cs: destroys conflicting contraptions on the tile when obstacle spawns. */
class ObstacleDestroyContraptionBehaviour extends EntityBehaviour {
	public function new() {
		super(NamespaceID.parse("mvz2:obstacle_destroy_contraption"));
	}

	override public function init(entity:Entity):Void {
		var col = entity.getColumn();
		var lane = entity.getLane();
		var grid = entity.level.getGrid(col, lane);
		if (grid == null) return;
		var mainEnt = grid.getMainEntity();
		if (mainEnt != null && mainEnt != entity && mainEnt.type == EntityTypes.PLANT) {
			mainEnt.die(new DeathInfo(entity, DamageEffects.CRUSH | DamageEffects.IGNORE_ARMOR));
			mainEnt.remove();
		}
		var carEnt = grid.getEntity(LawnGrid.LAYER_CARRIER);
		if (carEnt != null && carEnt != entity && carEnt.type == EntityTypes.PLANT) {
			carEnt.die(new DeathInfo(entity, DamageEffects.CRUSH | DamageEffects.IGNORE_ARMOR));
			carEnt.remove();
		}
		grid.setEntity(entity);
	}
}

/**
 * Exact GargoyleStatue.cs:
 *   - Stone obstacle (1800 HP) occupying main + carrier layers; destroys conflicting contraptions on rise.
 *   - Rises with dirt_rise SFX/VFX.
 *   - Revives into a Gargoyle enemy (preserving HP ratio + thunder_bolt VFX) on Final Wave via revive() or activateRevive flag.
 *   - Also supports optional spawnOnBreak customData flag for custom/challenge stages.
 */
class GargoyleStatueBehaviour extends EntityBehaviour {
	public function new() {
		super(NamespaceID.parse(VanillaIDs.GARGOYLE_STATUE));
	}

	override public function init(entity:Entity):Void {
		entity.faction = 1;
		entity.properties.set("mvz2:shell", NamespaceID.parse("mvz2:stone"));
		entity.setNum("riseTicks", 15);
		entity.setBool("revived", false);
		entity.level.playSound("dirt_rise");
		entity.level.spawnEffect("dirt_rise", entity.position.x, entity.position.z, {entityId: entity.id});
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead || entity.removed) return;
		var rise = entity.getNum("riseTicks", 0);
		if (rise > 0) {
			entity.setNum("riseTicks", rise - 1);
			entity.armProgress = 1.0 - ((rise - 1) / 15.0);
		} else {
			entity.armProgress = 1.0;
		}
		if (entity.getBool("activateRevive", false)) {
			entity.setBool("activateRevive", false);
			revive(entity);
		}
	}

	override public function postDeath(entity:Entity, info:DeathInfo):Void {
		if (!entity.getBool("revived", false) && entity.getBool("spawnOnBreak", false)) {
			spawnGargoyleFrom(entity, 1.0);
		}
	}

	/** Awakens a GargoyleStatue into a live Gargoyle enemy with thunderbolt VFX (exact Halloween.ReviveStatues). */
	public static function revive(statue:Entity):Null<Entity> {
		if (statue == null || statue.removed || statue.isDead || statue.getBool("revived", false)) return null;
		statue.setBool("revived", true);
		var ratio = statue.maxHealth > 0 ? Math.max(0.05, statue.health / statue.maxHealth) : 1.0;
		var g = spawnGargoyleFrom(statue, ratio);
		statue.level.spawnEffect("thunder_bolt", statue.position.x, statue.position.z, {color: 0xFF00FF});
		statue.level.thunderTicks = 30;
		statue.level.playSound("thunder" + statue.level.rng.nextInt(1, 4));
		statue.die(new DeathInfo(statue, DamageEffects.IGNORE_ARMOR | DamageEffects.MUTE));
		statue.remove();
		return g;
	}

	static function spawnGargoyleFrom(statue:Entity, hpRatio:Float):Null<Entity> {
		if (statue.level.getEntityDefinition(VanillaIDs.GARGOYLE) == null) return null;
		var g = statue.level.spawn(VanillaIDs.GARGOYLE, statue.position.clone(), statue);
		if (g != null) {
			g.faction = statue.faction;
			g.health = Math.max(1.0, g.maxHealth * hpRatio);
		}
		return g;
	}
}

// =============================================================================
// GARGOYLE, NAPSTABLOOK, BONE WALL
// =============================================================================

/** Exact Gargoyle.cs: stone-armored 900 HP non-undead enemy; shatters & removes immediately on death. */
class GargoyleBehaviour extends EntityBehaviour {
	public function new() {
		super(NamespaceID.parse(VanillaIDs.GARGOYLE));
	}

	override public function init(entity:Entity):Void {
		entity.properties.set("mvz2:shell", NamespaceID.parse("mvz2:stone"));
		entity.properties.set("mvz2:deathSound", NamespaceID.parse("mvz2:gargoyle_death"));
		entity.properties.set("mvz2:undead", false);
		entity.properties.set("mvz2:mass", 1.0);
	}

	override public function postDeath(entity:Entity, info:DeathInfo):Void {
		if ((info.effects & DamageEffects.CRUSH) != 0) {
			entity.level.unlockAchievement("mvz2:sculpting_strike");
		}
		entity.level.spawnEffect("gargoyle_shatter", entity.position.x, entity.position.z, {color: 0x777788});
		entity.level.spawnVfx("fragment", entity.position.x, entity.position.y + 32, entity.position.z, 0x888899, 28, VanillaIDs.GARGOYLE);
		entity.remove();
	}
}

/**
 * Exact Napstablook.cs:
 *   - Friendly/harmless floating ghost appearing in Whack-a-Ghost (1-6) & Ch1.
 *   - Immune to regular attacks; when whacked, becomes angry (illuminated, faster, tear particles) and penalizes player.
 *   - Never attacks contraptions and exits gracefully at left lawn edge without triggering GameOver.
 */
class NapstablookBehaviour extends EntityBehaviour {
	public static inline final STATE_ANGRY:Int = 20;

	public function new() {
		super(NamespaceID.parse(VanillaIDs.NAPSTABLOOK));
	}

	override public function init(entity:Entity):Void {
		entity.properties.set("mvz2:shell", NamespaceID.parse("mvz2:apparition"));
		entity.properties.set("mvz2:gravity", 0.0);
		entity.properties.set("mvz2:harmless", true);
		entity.properties.set("mvz2:mass", -2.0);
		entity.isFlying = true;
		entity.state = Entity.STATE_WALK;
		entity.setBool("angry", false);
		entity.setNum("angryTicks", 0);
	}

	public static function enrage(entity:Entity):Void {
		if (entity == null || entity.removed) return;
		entity.setBool("angry", true);
		entity.setNum("angryTicks", 180);
		entity.state = STATE_ANGRY;
		entity.isInvisible = false;
		entity.properties.set("mvz2:isLightSource", true);
		entity.properties.set("mvz2:lightRange", new Vec3(120, 120, 120));
		entity.level.spawnEffect("napstablook_tears", entity.position.x, entity.position.z, {entityId: entity.id});
	}

	public static function isAngry(entity:Entity):Bool {
		return entity != null && entity.getBool("angry", false);
	}

	override public function postTakeDamage(entity:Entity, input:DamageInput, output:DamageOutput):Void {
		// Exact Napstablook.PreTakeDamage cancels all damage; if whacked, enrages instead!
		if (entity.getBool("whacked", false)) {
			entity.setBool("whacked", false);
			enrage(entity);
		}
		if (!entity.isDead) {
			entity.health = entity.maxHealth;
		}
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead || entity.removed) return;
		var angry = entity.getBool("angry", false);
		if (angry) {
			var rem = entity.getNum("angryTicks", 0);
			if (rem > 0) {
				entity.setNum("angryTicks", rem - 1);
				if (entity.ageTicks % 15 == 0) {
					entity.level.spawnEffect("napstablook_tears", entity.position.x, entity.position.z);
				}
			} else {
				entity.setBool("angry", false);
				entity.state = Entity.STATE_WALK;
			}
		}

		// Gentle floating bob + drift leftward across lawn
		entity.position.y = 14.0 + Math.sin(entity.ageTicks * 0.12 + entity.id) * 4.5;
		var mult = angry ? 1.6 : 1.0;
		entity.velocity.x = entity.getFacingX() * entity.getSpeed() * 0.4 * mult;

		// Harmless exit at left boundary so Napstablook never causes GameOver
		if (entity.position.x <= entity.level.gridLeftX - 60.0) {
			entity.remove();
		}
	}
}

/**
 * Exact BoneWall.cs:
 *   - Stationary 350 HP skeletal shield wall summoned by Necromancers.
 *   - Absorbs player projectiles for 240 ticks (8 seconds), then crumbles with bone_particles + bone_wall_destroyed SFX.
 */
class BoneWallBehaviour extends EntityBehaviour {
	static inline final LIFE_TICKS:Int = 240;

	public function new() {
		super(NamespaceID.parse(VanillaIDs.BONE_WALL));
	}

	override public function init(entity:Entity):Void {
		entity.properties.set("mvz2:shell", NamespaceID.parse("mvz2:bone"));
		entity.properties.set("mvz2:deathSound", NamespaceID.parse("mvz2:bone_wall_destroyed"));
		entity.properties.set("mvz2:harmless", true);
		entity.properties.set("mvz2:speed", 0.0);
		entity.timeout = -1; // Managed cleanly via lifeTicks -> die() so postDeath triggers!
		entity.setNum("lifeTicks", LIFE_TICKS);
		entity.level.playSound("bone_wall_build");
		entity.level.spawnEffect("bone_wall_rise", entity.position.x, entity.position.z);
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead || entity.removed) return;
		entity.velocity.x = 0.0;
		var life = entity.getNum("lifeTicks", LIFE_TICKS) - 1;
		entity.setNum("lifeTicks", life);
		if (life <= 0) {
			entity.die(new DeathInfo(entity, DamageEffects.IGNORE_ARMOR | DamageEffects.MUTE));
		}
	}

	override public function postDeath(entity:Entity, info:DeathInfo):Void {
		entity.level.playSound("bone_wall_destroyed");
		entity.level.spawnEffect("bone_particles", entity.position.x, entity.position.z, {color: 0xEAEAEA});
		entity.level.spawnVfx("gore", entity.position.x, entity.position.y + 32, entity.position.z, 0xEAEAEA, 24, "skeleton_fatal");
		entity.remove();
	}
}

// =============================================================================
// MUTANT ZOMBIE, MEGA MUTANT ZOMBIE & IMP (Chapter 12 / Shared Heavy Enemies)
// =============================================================================

/**
 * Exact 1:1 MutantZombieBase.cs + MutantZombieBase_States.cs:
 *   - MutantZombie (3000 HP) & MegaMutantZombie (6000 HP).
 *   - 5-state machine: IDLE -> WALK -> SMASH (40t windup -> ground smash crushing all targets within range+40 -> 20t recovery)
 *     -> THROW (when hasImp && HP < 50% && behind mid-column: 35t windup -> throws Imp at (x+facing*24, 155, z) vel (facing*20, 0, 0) -> 10t recovery)
 *     -> DEATH (120t fall -> thump + shake -> 30t -> remove).
 */
class MutantZombieBehaviour extends EntityBehaviour {
	public static inline final STATE_SMASH:Int = 22;
	public static inline final STATE_THROW:Int = 23;

	static inline final SUB_START:Int = 0;
	static inline final SUB_DONE:Int = 1;

	public function new(id:String) {
		super(NamespaceID.parse(id));
	}

	override public function init(entity:Entity):Void {
		entity.properties.set("mvz2:shell", NamespaceID.parse("mvz2:flesh"));
		entity.properties.set("mvz2:deathSound", NamespaceID.parse("mvz2:mutant_death"));
		entity.properties.set("mvz2:takenCrushDamage", 900.0);
		entity.setBool("hasImp", true);
		entity.setNum("weapon", entity.rng.nextInt(0, 3));
		entity.setNum("subState", SUB_START);
		entity.setField("subTimer", new FrameTimer(40));
		entity.state = Entity.STATE_WALK;
	}

	override public function postDeath(entity:Entity, info:DeathInfo):Void {
		entity.level.enemiesKilled++;
		entity.state = Entity.STATE_DEAD;
		entity.setNum("subState", SUB_START);
		var st:FrameTimer = entity.getField("subTimer");
		if (st != null) st.resetTime(120) else entity.setField("subTimer", new FrameTimer(120));
		entity.level.playSound("mutant_death");
		entity.level.spawnEffect("mutant_zombie_weapon", entity.position.x, entity.position.z, {weapon: Std.int(entity.getNum("weapon", 0))});
	}

	override public function update(entity:Entity):Void {
		if (entity.removed) return;

		if (entity.isDead) {
			entity.deathTicks++;
			entity.velocity.x = 0.0;
			updateDeathState(entity);
			return;
		}

		switch (entity.state) {
			case Entity.STATE_IDLE, Entity.STATE_WALK:
				updateWalkState(entity);
			case STATE_SMASH:
				updateSmashState(entity);
			case STATE_THROW:
				updateThrowState(entity);
			default:
				entity.state = Entity.STATE_WALK;
		}
	}

	function updateWalkState(entity:Entity):Void {
		if (checkThrow(entity)) {
			enterThrow(entity);
			return;
		}
		if (findSmashTargets(entity, 0.0).length > 0) {
			enterSmash(entity);
			return;
		}
		entity.state = Entity.STATE_WALK;
		entity.velocity.x = entity.getFacingX() * entity.getSpeed() * 0.4;
	}

	function checkThrow(entity:Entity):Bool {
		if (!entity.getBool("hasImp", false)) return false;
		if (entity.health >= entity.maxHealth * 0.5) return false;
		var midCol = Std.int(Math.floor(entity.level.maxColumnCount / 2)) + 1;
		var midX = entity.level.getColumnX(midCol);
		return entity.faceLeft ? (entity.position.x > midX) : (entity.position.x < midX);
	}

	function enterSmash(entity:Entity):Void {
		entity.state = STATE_SMASH;
		entity.velocity.x = 0.0;
		entity.setNum("subState", SUB_START);
		var st:FrameTimer = entity.getField("subTimer");
		if (st != null) st.resetTime(40) else entity.setField("subTimer", new FrameTimer(40));
		entity.level.playSound("mutant_cry");
	}

	function updateSmashState(entity:Entity):Void {
		entity.velocity.x = 0.0;
		var st:FrameTimer = entity.getField("subTimer");
		if (st == null) return;
		if (!st.runToExpired(entity.getAttackSpeed())) return;

		var sub = Std.int(entity.getNum("subState", SUB_START));
		if (sub == SUB_START) {
			performHammer(entity);
			entity.setNum("subState", SUB_DONE);
			st.resetTime(20);
		} else {
			entity.state = Entity.STATE_WALK;
		}
	}

	function performHammer(entity:Entity):Void {
		var level = entity.level;
		var range = entity.getModFloat("mvz2:range", 40.0);
		var impactX = entity.position.x + entity.getFacingX() * range * 0.5;
		var impactZ = entity.position.z;
		var grid = level.getGrid(level.getColumn(impactX), entity.getLane());
		if (grid != null && grid.isWater) {
			level.playSound("splash_big");
			level.spawnEffect("splash_big", impactX, impactZ);
		} else {
			level.playSound("thump");
			level.screenShake(10, 15);
			level.spawnEffect("mutant_smash", impactX, impactZ, {radius: range + 40.0});
		}

		var targets = findSmashTargets(entity, 40.0);
		for (target in targets) {
			var dmg = target.getModFloat("mvz2:takenCrushDamage", 1000000.0);
			var out = level.damageEntity(target, dmg, DamageEffects.CRUSH | DamageEffects.IGNORE_ARMOR, entity);
			if (out.fatal && target.type == EntityTypes.PLANT) {
				level.playSound("smash");
			}
		}
	}

	function findSmashTargets(entity:Entity, extraRange:Float):Array<Entity> {
		var out:Array<Entity> = [];
		var lane = entity.getLane();
		var facing = entity.getFacingX();
		var range = entity.getModFloat("mvz2:range", 40.0) + extraRange;
		for (other in entity.level.entities) {
			if (other == entity || !other.canBeTargeted() || !entity.isHostile(other)) continue;
			if (other.type != EntityTypes.PLANT && other.type != EntityTypes.OBSTACLE && other.type != EntityTypes.ENEMY) continue;
			if (other.getLane() != lane) continue;
			var dx = (other.position.x - entity.position.x) * facing;
			var reach = (entity.size.x + other.size.x) * 0.5 + range;
			if (dx >= -24.0 && dx <= reach) {
				out.push(other);
			}
		}
		return out;
	}

	function enterThrow(entity:Entity):Void {
		entity.state = STATE_THROW;
		entity.velocity.x = 0.0;
		entity.setNum("subState", SUB_START);
		var st:FrameTimer = entity.getField("subTimer");
		if (st != null) st.resetTime(35) else entity.setField("subTimer", new FrameTimer(35));
	}

	function updateThrowState(entity:Entity):Void {
		entity.velocity.x = 0.0;
		var st:FrameTimer = entity.getField("subTimer");
		if (st == null) return;
		if (!st.runToExpired(entity.getAttackSpeed())) return;

		var sub = Std.int(entity.getNum("subState", SUB_START));
		if (sub == SUB_START) {
			entity.setBool("hasImp", false);
			entity.level.playSound("swing");
			var facing = entity.getFacingX();
			var impPos = new Vec3(entity.position.x + facing * 24.0, entity.position.y + 155.0, entity.position.z);
			var imp = entity.level.spawn(VanillaIDs.IMP, impPos, entity);
			if (imp != null) {
				imp.faction = entity.faction;
				imp.faceLeft = entity.faceLeft;
				imp.velocity.set(facing * 20.0, 0.0, 0.0);
				imp.setBool("airborne", true);
				imp.setNum("thrownVx", facing * 20.0);
				entity.level.playSound("imp_laugh");
				entity.level.spawnEffect("imp_throw", impPos.x, impPos.z);
			}
			entity.setNum("subState", SUB_DONE);
			st.resetTime(10);
		} else {
			entity.state = Entity.STATE_WALK;
		}
	}

	function updateDeathState(entity:Entity):Void {
		var st:FrameTimer = entity.getField("subTimer");
		if (st == null || !st.runToExpired()) return;
		var sub = Std.int(entity.getNum("subState", SUB_START));
		if (sub == SUB_START) {
			entity.level.screenShake(10, 10);
			entity.level.playSound("thump");
			entity.setNum("subState", SUB_DONE);
			st.resetTime(30);
		} else {
			entity.remove();
		}
	}
}

/** Exact Imp.cs: fast small zombie; preserves arc flight velocity while thrown by MutantZombie until landing. */
class ImpBehaviour extends EntityBehaviour {
	public function new() {
		super(NamespaceID.parse(VanillaIDs.IMP));
	}

	override public function init(entity:Entity):Void {
		entity.properties.set("mvz2:gravity", 1.0);
		entity.properties.set("mvz2:mass", -1.0);
		if (entity.position.y > entity.groundY + 10.0) {
			entity.setBool("airborne", true);
		}
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead || entity.removed) return;
		if (entity.getBool("airborne", false)) {
			if (entity.position.y > entity.groundY + 1.0) {
				// Preserve ballistic throw speed (EnemyCoreBehaviour overwrote vx with walk speed)
				var tvx = entity.getNum("thrownVx", entity.getFacingX() * 20.0);
				entity.velocity.x = tvx;
				entity.meleeTarget = null;
			} else {
				entity.setBool("airborne", false);
				entity.velocity.x = 0.0;
				entity.level.playSound("thump");
				entity.level.spawnEffect("dirt_rise", entity.position.x, entity.position.z);
			}
		}
	}
}

// =============================================================================
// BERSERKER, FLAG ZOMBIE, PUMPKIN CARRIAGE, RANDOM CHINA, ERROR BLOCK
// =============================================================================

/** Exact Berserker.cs: fast Wither Skeleton that detonates in an AoE explosion on death (3x damage, range 80). */
class Ch1BerserkerBehaviour extends EntityBehaviour {
	public function new() {
		super(NamespaceID.parse(VanillaIDs.BERSERKER));
	}

	override public function init(entity:Entity):Void {
		entity.properties.set("mvz2:shell", NamespaceID.parse("mvz2:wither_bone"));
		entity.properties.set("mvz2:deathSound", NamespaceID.parse("mvz2:wither_skeleton_death"));
		entity.properties.set("mvz2:dynamite", true);
	}

	override public function postDeath(entity:Entity, info:DeathInfo):Void {
		if (entity.getBool("exploded", false)) return;
		entity.setBool("exploded", true);
		var range = entity.getModFloat("mvz2:range", 80.0) * Math.abs(entity.scaleX);
		var dmg = entity.getDamage() * 3.0;
		var center = entity.position.clone();
		for (other in entity.level.entities) {
			if (other == entity || other.removed || other.isDead || !entity.isHostile(other)) continue;
			if (center.distXZ(other.position) <= range) {
				entity.level.damageEntity(other, dmg, DamageEffects.EXPLOSION | DamageEffects.MUTE, entity);
			}
		}
		entity.level.spawnVfx("explosion", center.x, center.y + 32.0, center.z, 0xFF5511, range);
		entity.level.spawnEffect("explosion", center.x, center.z, {radius: range});
		entity.level.playSound("explosion1");
		entity.remove();
	}
}

/** Exact FlagZombie.cs: fast wave-leader zombie carrying a banner. */
class FlagZombieBehaviour extends EntityBehaviour {
	public function new() {
		super(NamespaceID.parse(VanillaIDs.FLAG_ZOMBIE));
	}

	override public function init(entity:Entity):Void {
		entity.setBool("hasFlag", true);
	}
}

/** Exact Halloween PumpkinCarriage: illuminates surroundings in eerie green (#00FF00) and neighs when triggered. */
class PumpkinCarriageBehaviour extends EntityBehaviour {
	public function new() {
		super(NamespaceID.parse(VanillaIDs.PUMPKIN_CARRIAGE));
	}

	override public function init(entity:Entity):Void {
		entity.properties.set("mvz2:isLightSource", true);
		entity.properties.set("mvz2:lightRange", new Vec3(256, 256, 256));
		entity.properties.set("mvz2:lightColor", "#00FF00");
		entity.setBool("playedHorseSfx", false);
	}

	override public function update(entity:Entity):Void {
		if (entity.isTriggered && !entity.getBool("playedHorseSfx", false)) {
			entity.setBool("playedHorseSfx", true);
			entity.level.playSound("horse_angry");
			entity.level.spawnEffect("pumpkin_carriage_dash", entity.position.x, entity.position.z);
		}
	}
}

/**
 * Exact RandomChina.cs:
 *   - On death: replaces itself on its grid with a random non-upgrade contraption.
 *   - On Evoke: triggers one of 6 classic Random China events (Energy Rain, Starshard Gift, Full Heal, Lightning, Freeze, Blast).
 */
class RandomChinaBehaviour extends EntityBehaviour {
	static final SPAWN_POOL:Array<String> = [
		VanillaIDs.DISPENSER, VanillaIDs.FURNACE, VanillaIDs.OBSIDIAN, VanillaIDs.MINE_TNT,
		VanillaIDs.SMALL_DISPENSER, VanillaIDs.MOONLIGHT_SENSOR, VanillaIDs.GLOWSTONE,
		VanillaIDs.PUNCHTON, VanillaIDs.TNT, VanillaIDs.SOUL_FURNACE, VanillaIDs.SILVENSER
	];

	public function new() {
		super(NamespaceID.parse(VanillaIDs.RANDOM_CHINA));
	}

	override public function postDeath(entity:Entity, info:DeathInfo):Void {
		var col = entity.getColumn();
		var lane = entity.getLane();
		var grid = entity.level.getGrid(col, lane);
		if (grid == null) return;
		var valid:Array<String> = [];
		for (cid in SPAWN_POOL) {
			var def = entity.level.getEntityDefinition(cid);
			if (def != null) valid.push(cid);
		}
		if (valid.length == 0) return;
		var picked = valid[entity.rng.nextInt(0, valid.length)];
		var pos = entity.level.getEntityGridPosition(col, lane);
		var spawned = entity.level.spawn(picked, pos, entity);
		if (spawned != null) {
			grid.setEntity(spawned);
			entity.level.spawnEffect("random_china_spawn", pos.x, pos.z, {spawnedId: picked});
		}
	}

	override public function onEvoke(entity:Entity):Void {
		var level = entity.level;
		var roll = entity.rng.nextInt(0, 6);
		var label = "";
		switch (roll) {
			case 0: // Energy Rain
				label = "红石雨";
				for (_ in 0...6) {
					var rx = level.gridLeftX + entity.rng.nextRange(40, level.maxColumnCount * level.gridWidth - 40);
					var rz = level.gridBottomZ + entity.rng.nextRange(20, level.maxLaneCount * level.gridHeight - 20);
					var rs = level.spawn(VanillaIDs.REDSTONE, new Vec3(rx, 80, rz), entity);
					if (rs != null) rs.setField("skyDrop", true);
				}
			case 1: // Starshard Gift
				label = "星之馈赠";
				level.addStarshard(1);
			case 2: // Full Contraption Heal
				label = "全员修复";
				for (e in level.entities) {
					if (!e.removed && !e.isDead && e.type == EntityTypes.PLANT && e.faction == 0) {
						e.health = e.maxHealth;
					}
				}
			case 3: // Thunder Judgment
				label = "天雷降世";
				level.thunderTicks = 30;
				level.playSound("thunder1");
				for (e in level.entities) {
					if (!e.removed && !e.isDead && EntityTypes.isEnemyType(e.type) && entity.isHostile(e)) {
						level.damageEntity(e, 300.0, Entity.DAMAGE_EFFECT_LIGHTNING | DamageEffects.IGNORE_ARMOR, entity);
					}
				}
			case 4: // Arctic Snap
				label = "极寒时刻";
				for (e in level.entities) {
					if (!e.removed && !e.isDead && EntityTypes.isEnemyType(e.type) && entity.isHostile(e)) {
						e.applyFreeze(150);
					}
				}
			default: // Shockwave Blast
				label = "瓷器爆破";
				for (e in level.entities) {
					if (!e.removed && !e.isDead && EntityTypes.isEnemyType(e.type) && entity.isHostile(e)) {
						if (entity.position.distXZ(e.position) <= 220.0) {
							level.damageEntity(e, 600.0, DamageEffects.EXPLOSION | DamageEffects.IGNORE_ARMOR, entity);
						}
					}
				}
		}
		entity.setStr("lastEvent", label);
		level.spawnEffect("floating_text", entity.position.x, entity.position.z, {text: label});
		level.playSound("sparkle");
	}
}

/**
 * Exact ErrorBlock.cs:
 *   - Non-evokable glitch block; if every lawn tile holds an ErrorBlock, merges them into an AntiGravityPad!
 */
class ErrorBlockBehaviour extends EntityBehaviour {
	public function new() {
		super(NamespaceID.parse(VanillaIDs.ERROR_BLOCK));
	}

	override public function canEvoke(entity:Entity):Bool return false;

	override public function init(entity:Entity):Void {
		var level = entity.level;
		if (level.grids.length == 0) return;
		var blocks:Array<Entity> = [];
		for (grid in level.grids) {
			var found:Null<Entity> = null;
			for (_layer => ent in grid.layers) {
				if (ent != null && !ent.removed && !ent.isDead && ent.definition.id.full == VanillaIDs.ERROR_BLOCK) {
					found = ent;
					break;
				}
			}
			// Include the currently initializing entity on its grid even if setEntity hasn't run yet
			if (found == null && grid.column == entity.getColumn() && grid.lane == entity.getLane()) {
				found = entity;
			}
			if (found == null) return;
			blocks.push(found);
		}

		// Entire lawn filled with ErrorBlocks -> transform into Anti-Gravity Pad!
		level.playSound("final_item");
		var pos = entity.position.clone();
		for (b in blocks) {
			if (!b.removed) b.remove();
		}
		if (level.getEntityDefinition(VanillaIDs.ANTI_GRAVITY_PAD) != null) {
			var pad = level.spawn(VanillaIDs.ANTI_GRAVITY_PAD, pos);
			var g = level.getGrid(level.getColumn(pos.x), level.getLane(pos.z + level.gridHeight * 0.5));
			if (pad != null && g != null) g.setEntity(pad);
		}
		level.spawnEffect("error_block_merge", pos.x, pos.z);
	}
}
