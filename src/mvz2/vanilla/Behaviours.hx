package mvz2.vanilla;

import pvzengine.base.NamespaceID;
import pvzengine.level.Damage;
import pvzengine.level.Entity;
import pvzengine.level.EntityBehaviour;
import pvzengine.level.EntityTypes;
import pvzengine.tools.FrameTimer;
import pvzengine.tools.Vec3;

/**
 * Faithful Haxe ports of MVZ2 Prologue entity behaviours:
 *   - Dispenser (Dispenser.cs / DispenserFamily.cs)
 *   - Furnace (Furnace.cs)
 *   - Obsidian (Obsidian.cs)
 *   - MineTNT (MineTNT.cs)
 *   - EnemyWalk & EnemyMelee & EnemyDeath (EnemyWalkBehaviour / EnemyMeleeBehaviour)
 *   - Projectile (Arrow)
 *   - Redstone Pickup (EnergyPickup)
 *   - Minecart (CartCommon)
 */
class DispenserBehaviour extends EntityBehaviour {
	static inline final ATTACK_INTERVAL_MIN = 40;
	static inline final ATTACK_INTERVAL_MAX = 45;

	public function new() {
		super(NamespaceID.parse(VanillaIDs.DISPENSER));
	}

	override public function init(entity:Entity):Void {
		var t = entity.rng.nextInt(ATTACK_INTERVAL_MIN, ATTACK_INTERVAL_MAX + 1);
		entity.setField("shootTimer", new FrameTimer(t));
		entity.setField("evokeTimer", new FrameTimer(120));
	}

	override public function onEvoke(entity:Entity):Void {
		var et:FrameTimer = entity.getField("evokeTimer");
		if (et != null) et.reset();
		entity.evoked = true;
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead) return;
		if (entity.evoked) {
			// Exact Dispenser.cs EvokedUpdate: 120 ticks, rapid 2x-speed arrows every 2 ticks!
			var et:FrameTimer = entity.getField("evokeTimer");
			if (et != null) {
				et.run();
				if (et.passedInterval(2)) {
					var arrow = shoot(entity);
					if (arrow != null) arrow.velocity.x *= 2.0;
				}
				if (et.expired) {
					entity.evoked = false;
					var st:FrameTimer = entity.getField("shootTimer");
					if (st != null) st.reset();
				}
			}
			return;
		}
		var timer:FrameTimer = entity.getField("shootTimer");
		if (timer == null) return;
		if (timer.runToExpired(entity.getAttackSpeed())) {
			if (hasEnemyInLane(entity)) {
				shoot(entity);
			}
			timer.resetTime(entity.rng.nextInt(ATTACK_INTERVAL_MIN, ATTACK_INTERVAL_MAX + 1));
		}
	}

	function hasEnemyInLane(entity:Entity):Bool {
		var myLane = entity.getLane();
		for (e in entity.level.entities) {
			if (!e.canBeTargeted() || !EntityTypes.isEnemyType(e.type)) continue;
			if (!entity.isHostile(e)) continue;
			if (e.getLane() == myLane && e.position.x >= entity.position.x - 10 && e.position.x <= entity.level.area.enemySpawnX + 20) {
				return true;
			}
		}
		return false;
	}

	function shoot(entity:Entity):Null<Entity> {
		var offset = entity.properties.getVec3("mvz2:shotOffset", new Vec3(25, 30, 0));
		var shotVel = entity.properties.getVec3("mvz2:shotVelocity", new Vec3(10, 0, 0));
		var projId = entity.properties.getID("mvz2:projectileId");
		var pos = entity.position.add(offset);
		var arrow = entity.level.spawn(projId != null ? projId.full : VanillaIDs.ARROW, pos, entity);
		if (arrow != null) {
			arrow.faction = entity.faction;
			arrow.velocity = shotVel.clone();
			arrow.properties.set("mvz2:damage", entity.getDamage());
			arrow.properties.set("mvz2:gravity", 0.0);
			arrow.properties.set("mvz2:friction", 0.0);
		}
		entity.shootAnimTicks = 15; // Matches dispenser_shoot.anim 0.5s at 30 TPS
		entity.level.spawnVfx("muzzle_flash", pos.x + 10, pos.y, pos.z, 0xFFEEAA, 14);
		entity.level.playSound("bow");
		return arrow;
	}
}

class FurnaceBehaviour extends EntityBehaviour {
	static inline final PRODUCTION_TIME_START_MIN = 90;
	static inline final PRODUCTION_TIME_START_MAX = 360;
	static inline final PRODUCTION_TIME = 720;
	static inline final EVOCATION_INTERVAL = 5;
	static inline final EVOCATION_DURATION = 30; // 6 Redstones (+150 energy) — exact Furnace.cs!

	public function new() {
		super(NamespaceID.parse(VanillaIDs.FURNACE));
	}

	override public function init(entity:Entity):Void {
		var start = entity.rng.nextInt(PRODUCTION_TIME_START_MIN, PRODUCTION_TIME_START_MAX);
		entity.setField("prodTimer", new FrameTimer(start));
		entity.setField("evokeTimer", new FrameTimer(EVOCATION_DURATION));
	}

	override public function onEvoke(entity:Entity):Void {
		var et:FrameTimer = entity.getField("evokeTimer");
		if (et != null) et.reset();
		entity.evoked = true;
	}

	function dropRedstone(entity:Entity):Void {
		var spawnPos = entity.position.add(new Vec3(0, 26, 0));
		var rs = entity.level.spawn(VanillaIDs.REDSTONE, spawnPos, entity);
		if (rs != null) {
			rs.velocity.set(entity.rng.nextRange(-2.2, 2.2), entity.rng.nextRange(5.8, 7.8), entity.rng.nextRange(-0.5, 0.5));
			rs.setField("skyDrop", false);
		}
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead) return;
		if (entity.evoked) {
			var et:FrameTimer = entity.getField("evokeTimer");
			if (et != null) {
				et.run();
				entity.glowAmount = 1.0;
				if (et.passedInterval(EVOCATION_INTERVAL)) {
					dropRedstone(entity);
					entity.level.playSound("potion");
				}
				if (et.expired) {
					entity.evoked = false;
					entity.glowAmount = 0.0;
				}
			}
			return;
		}

		var timer:FrameTimer = entity.getField("prodTimer");
		if (timer == null) return;
		timer.run(entity.getProduceSpeed());

		// Glow pulse during final 30 frames before dropping redstone (matches Furnace.cs lines 116-128)
		if (timer.frame < 30) {
			entity.glowAmount = 1.0 - (timer.frame / 30.0);
		} else {
			entity.glowAmount = Math.max(0.0, entity.glowAmount - (1.0 / 30.0));
		}

		if (timer.expired) {
			dropRedstone(entity);
			entity.level.playSound("throw");
			timer.resetTime(PRODUCTION_TIME);
		}
	}
}

class ObsidianBehaviour extends EntityBehaviour {
	public function new() {
		super(NamespaceID.parse(VanillaIDs.OBSIDIAN));
	}

	override public function onEvoke(entity:Entity):Void {
		// Exact Obsidian.cs Evocation: heals to full & doubles HP with Obsidian Armor (4000 -> 8000)!
		entity.obsidianArmor = true;
		entity.maxHealth = 8000.0;
		entity.health = 8000.0;
		entity.level.playSound("stone1");
	}
}

class MineTNTBehaviour extends EntityBehaviour {
	static inline final RISE_TICKS = 450; // 15 seconds at 30 TPS (MineTNT.cs line 46)

	public function new() {
		super(NamespaceID.parse(VanillaIDs.MINE_TNT));
	}

	override public function init(entity:Entity):Void {
		entity.setField("riseTimer", new FrameTimer(RISE_TICKS));
		entity.setField("playedRiseSfx", false);
		entity.isArmed = false;
		entity.armProgress = 0.0;
	}

	override public function onEvoke(entity:Entity):Void {
		// Exact MineTNT.cs OnEvoke: instant arm + scatter 2 armed MineTNT seeds onto open lawn grids!
		var timer:FrameTimer = entity.getField("riseTimer");
		if (timer != null && timer.frame > 30) {
			timer.frame = 30;
		}
		var tntDef = entity.level.getEntityDefinition(VanillaIDs.MINE_TNT);
		if (tntDef == null) return;
		var freeGrids = [];
		for (g in entity.level.grids) {
			if (g.canPlace(tntDef)) freeGrids.push(g);
		}
		var toSpawn = Std.int(Math.min(2, freeGrids.length));
		for (_ in 0...toSpawn) {
			var idx = entity.rng.nextInt(0, freeGrids.length);
			var g = freeGrids[idx];
			freeGrids.splice(idx, 1);
			var pos = entity.level.getEntityGridPosition(g.column, g.lane);
			var clone = entity.level.spawn(VanillaIDs.MINE_TNT, pos, entity);
			if (clone != null) {
				g.setEntity(clone);
				var ct:FrameTimer = clone.getField("riseTimer");
				if (ct != null) ct.frame = 30; // Rises immediately!
				entity.level.spawnVfx("dirt_rise", pos.x, 8, pos.z, 0x8A6240, 28);
			}
		}
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead) return;
		var timer:FrameTimer = entity.getField("riseTimer");
		if (timer == null) return;
		if (!timer.expired) {
			timer.run();
			if (timer.frame < 30) {
				if (entity.getField("playedRiseSfx") != true) {
					entity.setField("playedRiseSfx", true);
					entity.level.playSound("dirt_rise");
					entity.level.spawnVfx("dirt_rise", entity.position.x, 8, entity.position.z, 0x8A6240, 28);
				}
				entity.isArmed = true;
				entity.armProgress = 1.0 - (timer.frame / 30.0);
			} else {
				entity.isArmed = false;
				entity.armProgress = 0.0;
			}
		} else {
			entity.isArmed = true;
			entity.armProgress = 1.0;
		}
	}

	override public function postCollision(entity:Entity, other:Entity):Void {
		if (!entity.isArmed || entity.isDead || entity.removed) return;
		if (other.type != EntityTypes.ENEMY || !entity.isHostile(other) || other.isDead) return;
		explode(entity);
	}

	function explode(entity:Entity):Void {
		var dmg = entity.getModFloat("mvz2:damage", 1800.0);
		var range = entity.getModFloat("mvz2:range", 40.0) + 48.0;
		var center = entity.position.clone();

		for (other in entity.level.entities) {
			if (other.removed || other.isDead || other.type != EntityTypes.ENEMY) continue;
			if (!entity.isHostile(other)) continue;
			if (center.distXZ(other.position) <= range) {
				other.takeDamage(new DamageInput(dmg, DamageEffects.EXPLOSION | DamageEffects.IGNORE_ARMOR, entity));
			}
		}

		entity.level.playSound("mine_explode");
		entity.level.spawnVfx("explosion", center.x, 18, center.z, 0xFF6622, range);
		entity.die(new DeathInfo(entity, DamageEffects.EXPLOSION));
		entity.remove();
	}
}

class EnemyCoreBehaviour extends EntityBehaviour {
	public static inline final WALK_SPEED_FACTOR = 0.4; // VanillaEnemyExt.cs line 49

	public function new() {
		super(NamespaceID.parse("mvz2:enemy_common"));
	}

	override public function init(entity:Entity):Void {
		entity.state = Entity.STATE_WALK;
		entity.setField("cryTimer", new FrameTimer(entity.rng.nextInt(150, 420)));
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead) {
			entity.deathTicks++;
			entity.velocity.x *= 0.7;
			var maxDeathTicks = entity.burned ? 28 : 20;
			if (entity.deathTicks >= maxDeathTicks) {
				entity.remove();
			}
			return;
		}

		// Occasional zombie groan
		var cryTimer:FrameTimer = entity.getField("cryTimer");
		if (cryTimer != null && cryTimer.runToExpired()) {
			if (entity.rng.nextFloat() < 0.28) {
				entity.level.playSound("zombie_cry1");
			}
			cryTimer.resetTime(entity.rng.nextInt(210, 480));
		}

		// Validate melee target
		if (entity.meleeTarget != null) {
			var t = entity.meleeTarget;
			if (t.removed || t.isDead || !entity.overlapsXZ(t)) {
				entity.meleeTarget = null;
			}
		}

		if (entity.meleeTarget != null) {
			entity.state = Entity.STATE_MELEE_ATTACK;
			entity.velocity.x *= 0.8;
			var dmgPerTick = entity.getDamage() * entity.getAttackSpeed() / 30.0;
			var target = entity.meleeTarget;
			target.takeDamage(new DamageInput(dmgPerTick, DamageEffects.MUTE | DamageEffects.ENEMY_MELEE, entity));
			// Exact EnemyMeleeBehaviour.cs: MUTE during mining (no hit1!), spawn mining chip particles!
			if (entity.ageTicks % 6 == 0) {
				entity.level.spawnVfx("dig_chip", target.position.x, 22, target.position.z, 0xCCCCCC, 18, target.definition.id.full);
			}
		} else {
			entity.state = Entity.STATE_WALK;
			var targetSpeed = entity.getSpeed() * WALK_SPEED_FACTOR;
			var dir = entity.getFacingX();
			entity.velocity.x = dir * targetSpeed;
		}
	}

	override public function postCollision(entity:Entity, other:Entity):Void {
		if (entity.isDead || other.isDead) return;
		if (other.type != EntityTypes.PLANT && other.type != EntityTypes.OBSTACLE) return;
		if (!entity.isHostile(other)) return;
		// Armed MineTNT explodes immediately instead of being eaten
		if (other.definition.id.full == VanillaIDs.MINE_TNT && other.isArmed) return;
		if (entity.meleeTarget == null) {
			entity.meleeTarget = other;
		}
	}

	override public function postDeath(entity:Entity, info:DeathInfo):Void {
		entity.level.enemiesKilled++;
		if (entity.getField("redstoneCarrier") == true) {
			for (_ in 0...3) {
				var pickup = entity.level.spawn(VanillaIDs.REDSTONE, new Vec3(entity.position.x, entity.position.y + 10, entity.position.z));
				pickup.velocity = new Vec3(pickup.rng.nextRange(-1, 1), 2, 0);
			}
		}
		var deathSnd = entity.properties.getID("mvz2:deathSound");
		var key = deathSnd != null ? deathSnd.path : "zombie_death";
		entity.level.playSound(key);
	}
}

class ProjectileCommonBehaviour extends EntityBehaviour {
	public function new() {
		super(NamespaceID.parse("mvz2:projectile_common"));
	}

	override public function update(entity:Entity):Void {
		if (entity.position.x > entity.level.area.enemySpawnX + 120 || entity.position.x < 0) {
			entity.remove();
			return;
		}
		var pid = entity.definition.id.full;
		if ((pid == FrankensteinBehaviour.BULLET_ID || pid == FrankensteinBehaviour.MISSILE_ID) && entity.position.y <= 0.01) {
			if (pid == FrankensteinBehaviour.MISSILE_ID) {
				explodeMissile(entity);
			}
			entity.remove();
			return;
		}
		// Short-range projectile lifetime check (e.g. SmallDispenser snowball range = 255)
		var maxDist:Null<Float> = entity.getField("maxRange");
		var startX:Null<Float> = entity.getField("startX");
		if (maxDist != null && startX != null && Math.abs(entity.position.x - startX) > maxDist) {
			entity.remove();
		}
	}

	override public function postCollision(entity:Entity, other:Entity):Void {
		if (entity.removed || other.removed || other.isDead) return;
		if (!entity.isHostile(other)) return;
		// Player projectiles hit enemies & bosses; hostile Skeleton/Boss projectiles hit player contraptions!
		if (entity.faction == 0 && !EntityTypes.isEnemyType(other.type)) return;
		if (entity.faction == 1 && other.type != EntityTypes.PLANT && other.type != EntityTypes.OBSTACLE) return;

		var pid = entity.definition.id.full;
		// Angled boss projectiles (bullet/missile) respect vertical height so missiles fly over front contraptions to back targets!
		if (pid == FrankensteinBehaviour.BULLET_ID || pid == FrankensteinBehaviour.MISSILE_ID) {
			var pMinY = entity.position.y - entity.size.y * 0.5;
			var pMaxY = entity.position.y + entity.size.y * 0.5;
			var oMinY = other.position.y;
			var oMaxY = other.position.y + other.size.y;
			if (pMinY > oMaxY + 4.0 || pMaxY < oMinY - 4.0) return;
		}

		var dmg = entity.getDamage();
		// Ghost takes reduced damage in darkness unless illuminated by Glowstone/Furnace/Light!
		if (other.definition.id.full == VanillaIDs.GHOST && !entity.level.isIlluminated(other)) {
			dmg *= 0.4;
		}
		var effects = 0;
		var isKnife = (pid == VanillaIDs.KNIFE);
		var isSoulfire = (pid == VanillaIDs.SOULFIRE_BALL);
		if (isSoulfire) effects |= DamageEffects.FIRE;

		// Exact FrankensteinSteelBuff.cs: Phase 2 Steel Frankenstein deflects Silvenser knives back as hostile!
		if (isKnife && other.type == EntityTypes.BOSS && other.obsidianArmor) {
			entity.faction = other.faction;
			entity.velocity.x = -Math.abs(entity.velocity.x);
			entity.faceLeft = !entity.faceLeft;
			entity.setField("piercedIds", [other.id]);
			entity.level.playSound("shield_hit" + entity.rng.nextInt(1, 3));
			return;
		}

		// Exact ProjectileExplodeBehaviour.cs: Frankenstein Missile deals splash explosion on impact!
		if (pid == FrankensteinBehaviour.MISSILE_ID) {
			explodeMissile(entity);
			entity.remove();
			return;
		}

		// Piercing silver knives track already-hit enemy IDs and pierce up to 4 targets!
		if (isKnife) {
			var hitList:Array<Int> = entity.getField("piercedIds");
			if (hitList == null) {
				hitList = [];
				entity.setField("piercedIds", hitList);
			}
			if (hitList.indexOf(other.id) >= 0) return;
			hitList.push(other.id);
			other.takeDamage(new DamageInput(dmg, effects, entity));
			entity.level.playSound("slice1");
			if (hitList.length >= 4) entity.remove();
			return;
		}

		other.takeDamage(new DamageInput(dmg, effects, entity));
		entity.remove();
	}

	function explodeMissile(entity:Entity):Void {
		var range = entity.getModFloat("mvz2:range", 40.0);
		var hitRange = range + 24.0;
		var dmg = entity.getDamage();
		var center = entity.position;
		for (target in entity.level.entities) {
			if (target.removed || target.isDead || !entity.isHostile(target)) continue;
			if (entity.faction == 1 && target.type != EntityTypes.PLANT && target.type != EntityTypes.OBSTACLE) continue;
			if (entity.faction == 0 && !EntityTypes.isEnemyType(target.type)) continue;
			if (center.distXZ(target.position) <= hitRange) {
				target.takeDamage(new DamageInput(dmg, DamageEffects.EXPLOSION | DamageEffects.MUTE, entity));
			}
		}
		entity.level.playSound("explosion1");
		entity.level.spawnVfx("explosion", center.x, center.y + 12.0, center.z, 0xFF6622, range);
	}
}

class PickupMotionBehaviour extends EntityBehaviour {
	public function new(id:String = "mvz2:pickup_motion") {
		super(NamespaceID.parse(id));
	}

	override public function update(entity:Entity):Void {
		if (entity.isCollected) {
			entity.collectProgress += 1.0 / 16.0;
			if (entity.collectProgress >= 1.0) {
				entity.remove();
			}
			return;
		}

		// Sky-falling redstone glides softly down to targetZ
		var isSky:Bool = entity.getField("skyDrop") == true;
		if (isSky) {
			var targetY:Float = 0.0;
			if (entity.position.y > targetY) {
				entity.velocity.y = -1.6;
				entity.properties.set("mvz2:gravity", 0.0);
			} else {
				entity.position.y = 0;
				entity.velocity.set(0, 0, 0);
				entity.setField("skyDrop", false);
			}
		}

		// Auto-collect after short settle if enabled
		if ((entity.level.autoCollect || entity.level.stage.id.full == VanillaIDs.STAGE_HALLOWEEN_6) && entity.ageTicks >= 20 && entity.position.y <= 4) {
			entity.level.collectPickup(entity);
		}
	}
}

class CartCommonBehaviour extends EntityBehaviour {
	static inline final CART_SPEED = 16.0;

	public function new() {
		super(NamespaceID.parse("mvz2:cart_common"));
	}

	override public function update(entity:Entity):Void {
		if (!entity.isTriggered) {
			entity.velocity.set(0, 0, 0);
			// Trigger if an enemy reaches the cart's lane trigger zone
			var lane = entity.getLane();
			for (e in entity.level.entities) {
				if (!e.canBeTargeted() || e.type != EntityTypes.ENEMY) continue;
				if (e.getLane() == lane && e.position.x <= entity.position.x + 34 && e.position.x >= entity.position.x - 40) {
					entity.isTriggered = true;
					entity.level.playSound("minecart");
					break;
				}
			}
		} else {
			entity.velocity.x = CART_SPEED;
			if (entity.position.x > entity.level.area.enemySpawnX + 120) {
				entity.remove();
			}
		}
	}

	override public function postCollision(entity:Entity, other:Entity):Void {
		if (!entity.isTriggered) return;
		if (other.removed || other.isDead || other.type != EntityTypes.ENEMY) return;
		other.takeDamage(new DamageInput(1000000.0, DamageEffects.CRUSH | DamageEffects.IGNORE_ARMOR, entity));
		entity.level.spawnVfx("hit", other.position.x, 24, other.position.z, 0xDDDDDD, 18);
	}
}

/**
 * Exact 1:1 Port of Assets/Scripts/Vanilla/GameContent/Effects/Prologue/Miner.cs:
 * Sits at (600, 0, 60) on the Day lawn, continuously runs miner_work.anim (Open=true, 20 FPS)
 * while daytime, and tosses a Redstone + throw.wav at START_TIME=120 then every PRODUCE_TIME=300 ticks.
 */
class MinerBehaviour extends EntityBehaviour {
	public static inline final START_TIME = 120;
	public static inline final PRODUCE_TIME = 300;

	public function new() {
		super(NamespaceID.parse(VanillaIDs.MINER));
	}

	override public function init(entity:Entity):Void {
		entity.setField("produceTimer", new FrameTimer(START_TIME));
		entity.timeout = -1;
		entity.minerVisible = 1.0;
	}

	override public function update(entity:Entity):Void {
		var isOpen = entity.level.isDay();
		entity.minerVisible = isOpen ? 1.0 : 0.0;
		if (!isOpen) return;

		var timer:FrameTimer = entity.getField("produceTimer");
		if (timer == null) return;
		if (timer.runToExpired()) {
			var spawnPos = entity.position.add(new Vec3(0, 22, 0));
			var rs = entity.level.spawn(VanillaIDs.REDSTONE, spawnPos, entity);
			if (rs != null) {
				rs.velocity.set(entity.rng.nextRange(-3.2, 3.2), entity.rng.nextRange(6.5, 8.5), entity.rng.nextRange(1.2, 3.0));
				rs.setField("skyDrop", false);
			}
			entity.level.playSound("throw");
			entity.level.spawnVfx("dirt_rise", entity.position.x, 12, entity.position.z, 0x997755, 18);
			timer.resetTime(PRODUCE_TIME);
		}
	}
}

// =========================================================================
// HALLOWEEN CHAPTER 1 BEHAVIOURS (SmallDispenser, MoonlightSensor, Glowstone, TNT, Skeleton, Ghost)
// =========================================================================

class SmallDispenserBehaviour extends EntityBehaviour {
	public function new() {
		super(NamespaceID.parse(VanillaIDs.SMALL_DISPENSER));
	}

	override public function init(entity:Entity):Void {
		entity.setField("shootTimer", new FrameTimer(entity.rng.nextInt(38, 45)));
		entity.setField("evokeTimer", new FrameTimer(90));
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
				if (et.passedInterval(3)) fireSnowball(entity, 500);
				if (et.expired) entity.evoked = false;
			}
			return;
		}
		var timer:FrameTimer = entity.getField("shootTimer");
		if (timer == null) return;
		if (timer.runToExpired(entity.getAttackSpeed())) {
			var range = entity.getModFloat("mvz2:range", 255.0);
			if (hasEnemyInRange(entity, range)) {
				fireSnowball(entity, range);
			}
			timer.resetTime(entity.rng.nextInt(38, 45));
		}
	}

	function hasEnemyInRange(entity:Entity, range:Float):Bool {
		var lane = entity.getLane();
		for (e in entity.level.entities) {
			if (!e.canBeTargeted() || !EntityTypes.isEnemyType(e.type) || !entity.isHostile(e)) continue;
			if (e.getLane() == lane && e.position.x >= entity.position.x - 10 && e.position.x <= entity.position.x + range) {
				return true;
			}
		}
		return false;
	}

	function fireSnowball(entity:Entity, range:Float):Void {
		var pos = entity.position.add(new Vec3(18, 20, 0));
		var sb = entity.level.spawn(VanillaIDs.SNOWBALL, pos, entity);
		if (sb != null) {
			sb.faction = entity.faction;
			sb.velocity.set(9.0, 0, 0);
			sb.properties.set("mvz2:damage", 20.0);
			sb.properties.set("mvz2:gravity", 0.0);
			sb.properties.set("mvz2:friction", 0.0);
			sb.setField("startX", pos.x);
			sb.setField("maxRange", range);
		}
		entity.shootAnimTicks = 10;
		entity.level.playSound("bow");
	}
}

/**
 * Exact 1:1 Port of Assets/Scripts/Vanilla/GameContent/Contraptions/Chapter1/MoonlightSensor.cs
 * + MoonlightSensorLaunchingBuff + MoonlightSensorEvokedBuff + MoonlightSensorDaylightBuff:
 *   - Does NOT drop Redstone pickups! Directly adds +1 energy every PRODUCTION_INTERVAL=30 frames.
 *   - Starts with Launching speed (0.625x -> +1 energy / 1.6s), upgrades after UPGRADE_TIME=3600 ticks (120s)
 *     to full 1.0x speed (+1 energy / 1.0s), flipping panels open with screw.wav!
 *   - Starshard Evoke: permanently upgrades + 2.0x speed (+2 energy/s) + permanent 240x240 Moonlight lamp + sparkle.wav!
 */
class MoonlightSensorBehaviour extends EntityBehaviour {
	public static inline final PRODUCTION_INTERVAL:Int = 30;
	public static inline final UPGRADE_TIME:Int = 3600;
	public static inline final LAUNCHING_SPEED_MULT:Float = 0.625;
	public static inline final EVOKED_SPEED_MULT:Float = 2.0;

	public function new() {
		super(NamespaceID.parse(VanillaIDs.MOONLIGHT_SENSOR));
	}

	override public function init(entity:Entity):Void {
		entity.setField("prodTimer", new FrameTimer(PRODUCTION_INTERVAL));
		entity.setField("upgradeTimer", new FrameTimer(UPGRADE_TIME));
		entity.setField("upgraded", false);
		entity.setField("evokedPerm", false);
		entity.armProgress = 0.0;
	}

	function doUpgrade(entity:Entity):Void {
		var ut:FrameTimer = entity.getField("upgradeTimer");
		if (ut != null) ut.reset();
		entity.setField("upgraded", true);
		entity.level.playSound("screw");
	}

	override public function onEvoke(entity:Entity):Void {
		var alreadyEvoked:Bool = entity.getField("evokedPerm");
		if (alreadyEvoked) return;
		entity.setField("evokedPerm", true);
		entity.evoked = true;
		doUpgrade(entity);
		entity.properties.set("mvz2:isLightSource", true);
		entity.properties.set("mvz2:lightRange", new Vec3(240, 240, 240));
		entity.properties.set("mvz2:lightColor", entity.level.isDay() ? "#FFFF7F" : "#0000FF");
		entity.level.playSound("sparkle");
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead) return;

		var upgraded:Bool = entity.getField("upgraded");
		var evokedPerm:Bool = entity.getField("evokedPerm");

		// 1. Direct passive energy generation (exact MoonlightSensor.ProductionUpdate: +1 energy per expired interval!)
		var prodTimer:FrameTimer = entity.getField("prodTimer");
		if (prodTimer != null) {
			var effSpeed = entity.getProduceSpeed() * (upgraded ? 1.0 : LAUNCHING_SPEED_MULT) * (evokedPerm ? EVOKED_SPEED_MULT : 1.0);
			prodTimer.run(effSpeed);
			if (prodTimer.expired) {
				var dir = entity.faction == 0 ? 1 : -1;
				entity.level.addEnergy(1 * dir);
				entity.glowAmount = 0.35;
				prodTimer.reset();
			} else {
				entity.glowAmount = Math.max(0.0, entity.glowAmount - 0.03);
			}
		}

		// 2. Timed Sun-shroom-style upgrade after 3600 ticks (120s)
		if (!upgraded) {
			var ut:FrameTimer = entity.getField("upgradeTimer");
			if (ut != null && ut.runToExpired()) {
				doUpgrade(entity);
				upgraded = true;
			}
		}

		// 3. Smooth 5-frame panel flip animation (moonlight_sensor_0 -> 4) once upgraded
		if (upgraded && entity.armProgress < 1.0) {
			entity.armProgress = Math.min(1.0, entity.armProgress + 0.09);
		}

		// 4. Keep evoked Moonlight lamp color synced with Day/Night
		if (evokedPerm) {
			entity.properties.set("mvz2:lightColor", entity.level.isDay() ? "#FFFF7F" : "#0000FF");
		}
	}
}

class GlowstoneBehaviour extends EntityBehaviour {
	public function new() {
		super(NamespaceID.parse(VanillaIDs.GLOWSTONE));
	}

	override public function init(entity:Entity):Void {
		entity.properties.set("mvz2:isLightSource", true);
		entity.level.playSound("glowstone");
	}

	override public function onEvoke(entity:Entity):Void {
		// Radiant flash revealing & damaging nearby enemies!
		for (other in entity.level.entities) {
			if (other.removed || other.isDead || other.type != EntityTypes.ENEMY) continue;
			if (entity.position.distXZ(other.position) <= 220) {
				other.takeDamage(new DamageInput(120, DamageEffects.IGNORE_ARMOR, entity));
			}
		}
		entity.level.playSound("glowstone");
		entity.level.spawnVfx("evoke", entity.position.x, 30, entity.position.z, 0xFFFF88, 180);
	}
}

class TNTBehaviour extends EntityBehaviour {
	static inline final FUSE_TICKS = 36; // 1.2s classic Minecraft TNT fuse!

	public function new() {
		super(NamespaceID.parse(VanillaIDs.TNT));
	}

	override public function init(entity:Entity):Void {
		entity.setField("fuseTimer", new FrameTimer(FUSE_TICKS));
		entity.level.playSound("fuse");
	}

	override public function postTakeDamage(entity:Entity, input:DamageInput, output:DamageOutput):Void {
		if (input.hasEffect(Entity.DAMAGE_EFFECT_LIGHTNING)) {
			entity.tntCharged = true;
		}
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead) return;
		var timer:FrameTimer = entity.getField("fuseTimer");
		if (timer == null) return;
		entity.armProgress = timer.getProgress();
		if (timer.runToExpired()) {
			var center = entity.position.clone();
			var radius = 145.0; // 3x3 grid blast
			for (other in entity.level.entities) {
				if (other.removed || other.isDead || !EntityTypes.isEnemyType(other.type)) continue;
				if (center.distXZ(other.position) <= radius) {
					other.takeDamage(new DamageInput(1800, DamageEffects.EXPLOSION | DamageEffects.IGNORE_ARMOR, entity));
				}
			}
			entity.level.playSound("explosion1");
			entity.level.spawnVfx("explosion", center.x, 24, center.z, 0xFF6622, radius);
			entity.level.screenShake(10, 15);
			// Exact TNT.cs ChargedExplode: 18 radial electric arcs + lightning blast that paralyzes Frankenstein!
			if (entity.tntCharged) {
				for (i in 0...18) {
					var rad = (i * 20.0) * Math.PI / 180.0;
					var dx = center.x + Math.sin(rad) * 400.0;
					var dz = center.z + Math.cos(rad) * 400.0;
					entity.level.spawnVfx("electric_arc", center.x, 24.0, center.z, 0x88DDFF, 0, '$dx,24.0,$dz');
				}
				entity.level.playSound("thunder" + entity.level.rng.nextInt(1, 4));
				for (other in entity.level.entities) {
					if (other.removed || other.isDead || !EntityTypes.isEnemyType(other.type)) continue;
					if (!entity.isHostile(other)) continue;
					if (center.distXZ(other.position) <= 1000.0) {
						other.takeDamage(new DamageInput(1800,
							Entity.DAMAGE_EFFECT_LIGHTNING | Entity.DAMAGE_EFFECT_STUNS_FRANKENSTEIN | DamageEffects.IGNORE_ARMOR,
							entity));
					}
				}
			}
			entity.die(new DeathInfo(entity, DamageEffects.EXPLOSION));
			entity.remove();
		}
	}
}

/**
 * Exact 1:1 Port of Assets/Scripts/Vanilla/GameContent/Enemies/Chapter1/Skeleton.cs
 * + Skeleton_StateBehaviour.cs:
 * Bone shell (bone_hit1..3 + skeleton_death), stops to enter STATE_RANGED_ATTACK when a contraption
 * is ahead in its lane, pulls bow smoothly (BOW_POWER_PULL_SPEED=100 -> BOW_POWER_MAX=10000),
 * fires arrow & hides nocked arrow during snapback (BOW_POWER_RESTORE_SPEED=1000).
 */
class SkeletonBehaviour extends EntityBehaviour {
	static inline final BOW_POWER_PULL_SPEED:Int = 100;
	static inline final BOW_POWER_RESTORE_SPEED:Int = 1000;
	static inline final BOW_POWER_MAX:Int = 10000;

	public function new() {
		super(NamespaceID.parse(VanillaIDs.SKELETON));
	}

	override public function init(entity:Entity):Void {
		entity.properties.set("mvz2:shell", NamespaceID.parse("mvz2:bone"));
		entity.properties.set("mvz2:deathSound", NamespaceID.parse("mvz2:skeleton_death"));
		entity.setField("bowPower", 0);
		entity.setField("bowFired", false);
		entity.bowBlend = 0.0;
		entity.bowArrowVisible = true;
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead) return;

		var bowPower:Int = entity.getField("bowPower");
		var bowFired:Bool = entity.getField("bowFired");
		var rightmostColX = entity.level.getColumnX(entity.level.maxColumnCount - 1) + entity.level.gridWidth * 0.5;
		var canShoot = entity.position.x <= rightmostColX;
		var target = canShoot ? findContraptionAhead(entity, 800.0) : null;

		if (target != null && entity.meleeTarget == null) {
			// Exact Skeleton_StateBehaviour: stop walking and enter STATE_RANGED_ATTACK!
			entity.state = Entity.STATE_RANGED_ATTACK;
			entity.velocity.x = 0.0;

			if (!bowFired) {
				bowPower += Std.int(entity.getAttackSpeed() * BOW_POWER_PULL_SPEED);
				if (bowPower >= BOW_POWER_MAX) {
					bowPower = BOW_POWER_MAX;
					bowFired = true;
					shootArrow(entity);
				}
			} else {
				bowPower -= Std.int(entity.getAttackSpeed() * BOW_POWER_RESTORE_SPEED);
				if (bowPower <= 0) {
					bowPower = 0;
					bowFired = false;
				}
			}
		} else {
			// UnleaseBow: smoothly relax bowstring if walking or meleeing
			bowFired = false;
			if (bowPower > 0) {
				bowPower -= Std.int(entity.getAttackSpeed() * BOW_POWER_RESTORE_SPEED);
				if (bowPower < 0) bowPower = 0;
			}
		}

		entity.setField("bowPower", bowPower);
		entity.setField("bowFired", bowFired);
		var ratio = bowPower / BOW_POWER_MAX;
		entity.bowBlend = 1.0 - (1.0 - ratio) * (1.0 - ratio); // Exact Skeleton.cs line 58!
		entity.bowArrowVisible = !bowFired;
	}

	function shootArrow(entity:Entity):Void {
		var arrow = entity.level.spawn(VanillaIDs.ARROW, entity.position.add(new Vec3(-30, 56, 0)), entity);
		if (arrow != null) {
			arrow.faction = entity.faction;
			arrow.faceLeft = true;
			arrow.velocity.set(-10.0, 0, 0);
			arrow.properties.set("mvz2:damage", 20.0);
			arrow.properties.set("mvz2:gravity", 0.0);
			arrow.properties.set("mvz2:friction", 0.0);
		}
		entity.level.playSound("bow");
	}

	function findContraptionAhead(entity:Entity, range:Float):Null<Entity> {
		var lane = entity.getLane();
		for (e in entity.level.entities) {
			if (e.removed || e.isDead || e.type != EntityTypes.PLANT || !entity.isHostile(e)) continue;
			if (e.getLane() == lane && e.position.x < entity.position.x - 16 && entity.position.x - e.position.x <= range) {
				return e;
			}
		}
		return null;
	}
}

/**
 * 1:1 Halloween Ghost: apparition shell (cloth1..2.ogg + ghost_death.wav),
 * floats softly above ground and resists damage in darkness until illuminated by Glowstone/Furnace!
 */
class GhostBehaviour extends EntityBehaviour {
	public function new() {
		super(NamespaceID.parse(VanillaIDs.GHOST));
	}

	override public function init(entity:Entity):Void {
		entity.properties.set("mvz2:shell", NamespaceID.parse("mvz2:apparition"));
		entity.properties.set("mvz2:deathSound", NamespaceID.parse("mvz2:ghost_death"));
		entity.properties.set("mvz2:gravity", 0.0);
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead) {
			// Ghost ascends & dissipates on death!
			entity.position.y += 1.6;
			return;
		}
		entity.position.y = 14.0 + Math.sin(entity.ageTicks * 0.12 + entity.id) * 5.0;
	}
}

// =========================================================================
// HALLOWEEN 1-5 ~ 1-11 CONTRAPTIONS, ENEMIES & FRANKENSTEIN BOSS
// =========================================================================

/** Punchton's extension, broken hand, and repair share the attack state timer. */
class PunchtonBehaviour extends EntityBehaviour {
	static inline final PUNCHING = 10;
	public static inline final BROKEN = 11;
	static inline final REPAIR_TICKS = 600;

	public function new() {
		super(NamespaceID.parse(VanillaIDs.PUNCHTON));
	}

	override public function init(entity:Entity):Void {
		entity.setField("punchTimer", new FrameTimer(30));
	}

	override public function onEvoke(entity:Entity):Void {
		var timer:FrameTimer = entity.getField("punchTimer");
		timer.resetTime(30);
		entity.state = Entity.STATE_IDLE;
		entity.evoked = true;
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead) return;
		var timer:FrameTimer = entity.getField("punchTimer");
		var range = entity.getModFloat("mvz2:range", 120.0);
		var extension = entity.state == PUNCHING ? (entity.evoked ? 1400 : range) : 0;
		entity.armProgress = (entity.armProgress + extension) * 0.5;
		if (extension == 0 && entity.armProgress < 0.5) entity.armProgress = 0;

		switch (entity.state) {
			case Entity.STATE_IDLE:
				if (entity.evoked && !timer.runToExpired()) return;
				var targets = findTargets(entity, entity.evoked ? 800 : range);
				if (!entity.evoked && !Lambda.exists(targets, e -> e.canBeTargeted() && e.position.x <= entity.level.getGridRightX())) return;
				punch(entity, targets);
				timer.resetTime(30);
				entity.state = PUNCHING;
			case PUNCHING:
				if (!timer.runToExpired()) return;
				entity.level.playSound("piston_in");
				if (entity.evoked) {
					entity.evoked = false;
					entity.state = Entity.STATE_IDLE;
				} else {
					var palmX = entity.position.x + entity.getFacingX() * (16 + entity.armProgress);
					entity.level.spawnVfx("piston_palm", palmX, 28.5, entity.position.z, 0xFFFFFF, 0);
					entity.state = BROKEN;
					timer.resetTime(REPAIR_TICKS);
				}
			case BROKEN:
				if (timer.runToExpired()) entity.state = Entity.STATE_IDLE;
			default:
		}
	}

	function findTargets(entity:Entity, range:Float):Array<Entity> {
		var lane = entity.getLane();
		var facing = entity.getFacingX();
		return entity.level.findEntities(target -> {
			if (target.isDead || !EntityTypes.isEnemyType(target.type) || !entity.isHostile(target)) return false;
			var dx = (target.position.x - entity.position.x) * facing;
			var halfWidth = target.size.x * 0.5;
			return target.getLane() == lane && dx + halfWidth > 0 && dx - halfWidth < range;
		});
	}

	function punch(entity:Entity, targets:Array<Entity>):Void {
		var facing = entity.getFacingX();
		var damage = entity.getDamage() * (entity.evoked ? 5 : 1);
		entity.level.playSound("piston_out");
		for (target in targets) {
			target.takeDamage(new DamageInput(damage, DamageEffects.IGNORE_ARMOR | DamageEffects.MUTE, entity));
			if (target.isDead || target.isInvincible || target.type != EntityTypes.ENEMY) continue;
			var border = facing > 0 ? entity.level.area.enemySpawnX : entity.level.gridLeftX;
			target.position.x = if (entity.evoked) border
				else if (facing > 0) Math.min(border, target.position.x + 54)
				else Math.max(border, target.position.x - 54);
		}
		entity.level.spawnVfx("hit", entity.position.x + facing * 56, 26, entity.position.z, 0xFFEEDD, 22);
	}

	public static function getRepairProgress(entity:Entity):Float {
		if (entity.state != BROKEN) return 1;
		var timer:FrameTimer = entity.getField("punchTimer");
		return timer.getProgress();
	}
}
/** 1:1 SoulFurnace (灵魂熔炉): emits cyan soulfire light (#00FFFF) and launches high-damage Soulfire Balls! */
class SoulFurnaceBehaviour extends EntityBehaviour {
	public function new() {
		super(NamespaceID.parse(VanillaIDs.SOUL_FURNACE));
	}

	override public function init(entity:Entity):Void {
		entity.properties.set("mvz2:isLightSource", true);
		entity.properties.set("mvz2:lightRange", new Vec3(140, 140, 140));
		entity.properties.set("mvz2:lightColor", "#00FFFF");
		entity.setField("shootTimer", new FrameTimer(entity.rng.nextInt(45, 58)));
		entity.setField("evokeTimer", new FrameTimer(64));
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
				if (et.passedInterval(8)) fireSoulfire(entity, 120.0);
				if (et.expired) entity.evoked = false;
			}
			return;
		}
		var timer:FrameTimer = entity.getField("shootTimer");
		if (timer != null && timer.runToExpired(entity.getAttackSpeed())) {
			var lane = entity.getLane();
			var hasTarget = false;
			for (e in entity.level.entities) {
				if (!e.canBeTargeted() || !EntityTypes.isEnemyType(e.type) || !entity.isHostile(e)) continue;
				if (e.getLane() == lane && e.position.x >= entity.position.x) {
					hasTarget = true;
					break;
				}
			}
			if (hasTarget) fireSoulfire(entity, entity.getModFloat("mvz2:damage", 80.0));
			timer.resetTime(entity.rng.nextInt(52, 66));
		}
	}

	function fireSoulfire(entity:Entity, dmg:Float):Void {
		var pos = entity.position.add(new Vec3(25, 25, 0));
		var fb = entity.level.spawn(VanillaIDs.SOULFIRE_BALL, pos, entity);
		if (fb != null) {
			fb.faction = entity.faction;
			fb.velocity.set(13.0, 0, 0);
			fb.properties.set("mvz2:damage", dmg);
			fb.properties.set("mvz2:gravity", 0.0);
			fb.properties.set("mvz2:friction", 0.0);
			fb.properties.set("mvz2:isLightSource", true);
			fb.properties.set("mvz2:lightRange", new Vec3(90, 90, 90));
			fb.properties.set("mvz2:lightColor", "#00FFFF");
		}
		entity.shootAnimTicks = 12;
		entity.level.playSound("fire");
	}
}

/** 1:1 Silvenser (银制发射器): fires piercing silver knives down its lane! */
class SilvenserBehaviour extends EntityBehaviour {
	public function new() {
		super(NamespaceID.parse(VanillaIDs.SILVENSER));
	}

	override public function init(entity:Entity):Void {
		entity.setField("shootTimer", new FrameTimer(entity.rng.nextInt(40, 48)));
		entity.setField("evokeTimer", new FrameTimer(72));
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
				if (et.passedInterval(3)) fireKnife(entity);
				if (et.expired) entity.evoked = false;
			}
			return;
		}
		var timer:FrameTimer = entity.getField("shootTimer");
		if (timer != null && timer.runToExpired(entity.getAttackSpeed())) {
			var lane = entity.getLane();
			var hasTarget = false;
			for (e in entity.level.entities) {
				if (!e.canBeTargeted() || !EntityTypes.isEnemyType(e.type) || !entity.isHostile(e)) continue;
				if (e.getLane() == lane && e.position.x >= entity.position.x) {
					hasTarget = true;
					break;
				}
			}
			if (hasTarget) fireKnife(entity);
			timer.resetTime(entity.rng.nextInt(40, 48));
		}
	}

	function fireKnife(entity:Entity):Void {
		var pos = entity.position.add(new Vec3(24, 34, 0));
		var kn = entity.level.spawn(VanillaIDs.KNIFE, pos, entity);
		if (kn != null) {
			kn.faction = entity.faction;
			kn.velocity.set(13.5, 0, 0);
			kn.properties.set("mvz2:damage", entity.getModFloat("mvz2:damage", 20.0));
			kn.properties.set("mvz2:gravity", 0.0);
			kn.properties.set("mvz2:friction", 0.0);
		}
		entity.shootAnimTicks = 15;
		entity.level.playSound("throw");
	}
}

/** Magichest opens for nearby prey, swallows one enemy, then leaves a starshard. */
class MagichestBehaviour extends EntityBehaviour {
	static inline final OPEN = 10;
	public static inline final SWALLOWING = 11;
	static inline final CLOSING = 12;

	public function new() {
		super(NamespaceID.parse(VanillaIDs.MAGICHEST));
	}

	override public function init(entity:Entity):Void {
		entity.setField("chestTimer", new FrameTimer(15));
	}

	override public function canEvoke(entity:Entity):Bool {
		return entity.state == Entity.STATE_IDLE || entity.state == OPEN;
	}

	override public function onEvoke(entity:Entity):Void {
		// Keep the current area swallow until the summoned Ghast is supported.
		var swallowed = 0;
		for (target in entity.level.entities) {
			if (!canSwallow(entity, target) || entity.position.distXZ(target.position) > 180) continue;
			if (target.takeDamage(new DamageInput(999999, DamageEffects.IGNORE_ARMOR | DamageEffects.MUTE, entity)).fatal) swallowed++;
		}
		entity.level.addStarshard(swallowed > 0 ? 2 : 1);
		entity.level.playSound("chest_open");
		entity.level.playSound("magical");
		entity.level.playSound("starshard_appear");
		entity.level.spawnVfx("evoke", entity.position.x, 32, entity.position.z, 0xCC66FF, 52);
		var timer:FrameTimer = entity.getField("chestTimer");
		timer.resetTime(30);
		entity.state = OPEN;
		entity.evoked = true;
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead) return;
		var timer:FrameTimer = entity.getField("chestTimer");
		var range = entity.getModFloat("mvz2:range", 120);
		var lidOpen = entity.state == OPEN || entity.state == SWALLOWING;
		entity.armProgress = lidOpen ? Math.min(1, entity.armProgress + 0.1) : Math.max(0, entity.armProgress - 0.1);
		if (entity.evoked) {
			if (timer.runToExpired()) {
				entity.evoked = false;
				entity.state = Entity.STATE_IDLE;
				entity.level.playSound("chest_close");
			}
			return;
		}

		switch (entity.state) {
			case Entity.STATE_IDLE:
				if (findNearest(entity, range + 40) == null) return;
				entity.state = OPEN;
				timer.resetTime(15);
				entity.level.playSound("chest_open");
			case OPEN:
				if (findNearest(entity, range + 40) == null) {
					entity.state = Entity.STATE_IDLE;
					entity.level.playSound("chest_close");
					return;
				}
				if (!timer.runToExpired()) return;
				var target = findNearest(entity, range);
				if (target == null) return;
				var source = target.position.add(new Vec3(0, target.size.y * 0.5, 0));
				entity.setField("swallowFlashSource", source);
				target.remove();
				entity.isInvincible = true;
				entity.state = SWALLOWING;
				timer.resetTime(30);
				entity.level.playSound("magical");
			case SWALLOWING:
				if (!timer.runToExpired()) return;
				entity.state = CLOSING;
				timer.resetTime(30);
				entity.level.playSound("chest_close");
			case CLOSING:
				if (!timer.runToExpired()) return;
				entity.level.spawn(VanillaIDs.STARSHARD, entity.position, entity);
				entity.level.playSound("starshard_appear");
				entity.level.spawnVfx("magichest_smoke", entity.position.x, 24, entity.position.z, 0xFFCCFF, 36);
				entity.remove();
			default:
		}
	}

	function findNearest(entity:Entity, range:Float):Null<Entity> {
		var nearest:Null<Entity> = null;
		var bestDistance = Math.POSITIVE_INFINITY;
		var lane = entity.getLane();
		var facing = entity.getFacingX();
		for (target in entity.level.entities) {
			if (!canSwallow(entity, target) || target.getLane() != lane || target.position.x > entity.level.getGridRightX()) continue;
			var dx = (target.position.x - entity.position.x) * facing;
			var halfWidth = target.size.x * 0.5;
			if (dx + halfWidth <= 0 || dx - halfWidth >= range) continue;
			var distance = entity.position.distXZ(target.position);
			if (distance < bestDistance) {
				bestDistance = distance;
				nearest = target;
			}
		}
		return nearest;
	}

	function canSwallow(entity:Entity, target:Entity):Bool {
		return target.canBeTargeted() && !target.isInvincible && target.type == EntityTypes.ENEMY && entity.isHostile(target);
	}

	public static function getSwallowProgress(entity:Entity):Float {
		var timer:FrameTimer = entity.getField("chestTimer");
		return timer.getProgress();
	}
}
/** 1:1 Halloween Mummy (木乃伊): tough bandage undead (grass shell + mummy_death.wav) */
class MummyBehaviour extends EntityBehaviour {
	public function new() {
		super(NamespaceID.parse(VanillaIDs.MUMMY));
	}

	override public function init(entity:Entity):Void {
		entity.properties.set("mvz2:shell", NamespaceID.parse("mvz2:grass"));
		entity.properties.set("mvz2:deathSound", NamespaceID.parse("mvz2:mummy_death"));
		entity.maxHealth = 360.0;
		entity.health = 360.0;
	}
}

/** 1:1 Halloween Necromancer (死灵法师): bone shell + periodically summons Skeletons on its lane! */
class NecromancerBehaviour extends EntityBehaviour {
	public function new() {
		super(NamespaceID.parse(VanillaIDs.NECROMANCER));
	}

	override public function init(entity:Entity):Void {
		entity.properties.set("mvz2:shell", NamespaceID.parse("mvz2:bone"));
		entity.properties.set("mvz2:deathSound", NamespaceID.parse("mvz2:skeleton_death"));
		entity.maxHealth = 320.0;
		entity.health = 320.0;
		entity.setField("summonTimer", new FrameTimer(210));
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead) return;
		var st:FrameTimer = entity.getField("summonTimer");
		if (st != null && entity.position.x < entity.level.getGridRightX() && st.runToExpired()) {
			var spawnX = Math.max(entity.level.gridLeftX + 60, entity.position.x - 55);
			entity.level.spawn(VanillaIDs.SKELETON, new Vec3(spawnX, 0, entity.position.z), entity);
			entity.level.playSound("magical");
			entity.level.spawnVfx("evoke", spawnX, 24, entity.position.z, 0xAA66FF, 36);
			st.resetTime(330);
		}
	}
}

/**
 * Exact 1:1 Chapter 1 Boss: Frankenstein's Monster (Frankenstein.cs + Frankenstein_States.cs)!
 *   - 25,000 HP (BossResistance: 600 burst / 40 decay/tick), exact 9-state machine:
 *     WAKING -> IDLE -> GUN -> MISSILE -> JUMP -> (Steel Phase: PUNCH -> SHOCK) -> FAINT -> DEAD
 *   - Phase 2 Steel Awakening at <=50% HP: 60t FAINT -> bloody gore + Steel Form + DoTransformationEffects -> WAKING
 *   - Charged TNT Paralyze: 1200 bypass lightning dmg + 300t vulnerable FAINT
 *   - 210t Death sequence: 90t sparking stand -> head drop explosion -> 120t headless collapse -> final big explosion + remove!
 */
class FrankensteinBehaviour extends EntityBehaviour {
	public static inline final BULLET_ID = "mvz2:bullet";
	public static inline final MISSILE_ID = "mvz2:missile";

	public static inline final SUBSTATE_AWAKE_START = 0;
	public static inline final SUBSTATE_AWAKE_LAUGH = 1;
	public static inline final SUBSTATE_AWAKE_RISE = 2;

	public static inline final SUBSTATE_GUN_READY = 0;
	public static inline final SUBSTATE_GUN_FIRE = 1;

	public static inline final SUBSTATE_DEAD_STAND = 0;
	public static inline final SUBSTATE_DEAD_HEAD_DROPPED = 1;

	public static inline final SUBSTATE_MISSILE_AIM = 0;
	public static inline final SUBSTATE_MISSILE_FIRED = 1;

	public static inline final SUBSTATE_PUNCH_READY = 0;
	public static inline final SUBSTATE_PUNCH_FIRE = 1;
	public static inline final SUBSTATE_PUNCH_FINISHED = 2;

	public static inline final SUBSTATE_SHOCK_READY = 0;
	public static inline final SUBSTATE_SHOCK_FINISHED = 1;

	public static inline final SUBSTATE_JUMP_READY = 0;
	public static inline final SUBSTATE_JUMP_IN_AIR = 1;

	static inline final DETECT_INTERVAL_FRAMES = 3;
	static inline final SHOOTING_PERIOD_FRAMES = 60;
	static inline final JUMP_FLYING_TIME = 15.0;
	static inline final UPPER_ARM_LENGTH = 60.0;

	public function new() {
		super(NamespaceID.parse(VanillaIDs.FRANKENSTEIN));
	}

	/** Exact Frankenstein.DoTransformationEffects: thunder flash, thunderBolt, explosion(60), 8 electricArcs, shake(20,15) */
	public static function doTransformationEffects(boss:Entity):Void {
		var level = boss.level;
		var cx = boss.position.x - 50.0;
		var cz = boss.position.z;

		level.thunderTicks = 30;
		level.playSound("thunder" + level.rng.nextInt(1, 4));
		level.playSound("smash");
		level.spawnVfx("thunder_bolt", cx, 0, cz, 0xFF00FF, 1);
		level.spawnVfx("explosion", cx, 0, cz, 0xCC88FF, 60);

		for (i in 0...8) {
			var rad = (i * 45.0) * Math.PI / 180.0;
			var dx = cx + Math.sin(rad) * 100.0;
			var dz = cz + Math.cos(rad) * 100.0;
			level.spawnVfx("electric_arc", cx, 1.0, cz, 0x88DDFF, 0, '$dx,1.0,$dz');
		}
		level.screenShake(20, 15);
	}

	/** Exact Frankenstein.Paralyze: 1200 lightning damage (bypasses BossResistance) + 300t vulnerable FAINT! */
	public static function paralyze(boss:Entity, ?source:Entity):Void {
		if (boss.removed || boss.isDead) return;
		boss.takeDamage(new DamageInput(1200.0,
			Entity.DAMAGE_EFFECT_LIGHTNING | Entity.DAMAGE_EFFECT_BYPASS_BOSS_ARMOR | DamageEffects.MUTE,
			source));
		if (!boss.isDead) {
			boss.setField("paralyzed", true);
			enterState(boss, Entity.STATE_BOSS_FAINT);
			var subTimer:FrameTimer = boss.getField("subTimer");
			if (subTimer != null) subTimer.resetTime(300);
			boss.level.playSound("power_off");
		}
	}

	static function enterSteelPhase(boss:Entity):Void {
		boss.level.playSound("bloody");
		boss.level.spawnVfx("gore", boss.position.x - 50.0, boss.position.y + 80.0, boss.position.z, 0xAA1111, 28, "fatal");
		boss.obsidianArmor = true;
		boss.properties.set("mvz2:shell", NamespaceID.parse("mvz2:metal"));
		boss.level.showBanner("科学怪人进入钢铁形态！", 110);
	}

	static function normalizeVec(v:Vec3):Vec3 {
		var len = Math.sqrt(v.x * v.x + v.y * v.y + v.z * v.z);
		if (len < 0.0001) return new Vec3(-1, 0, 0);
		return new Vec3(v.x / len, v.y / len, v.z / len);
	}

	static function dirToScreenDeg(dir:Vec3):Float {
		// Heaps screen-space degrees: atan2(dScreenY, dx) * 180/PI (180 = straight left, <180 = down-left)
		var deg = Math.atan2(-dir.y, dir.x) * 180.0 / Math.PI;
		if (deg < 0) deg += 360.0;
		return deg;
	}

	static function setGunDir(boss:Entity, dir:Vec3):Void {
		var n = normalizeVec(dir);
		boss.setField("gunDir", n);
		boss.bossGunAngle = dirToScreenDeg(n);
	}

	static function setMissileDir(boss:Entity, dir:Vec3):Void {
		var n = normalizeVec(dir);
		boss.setField("missileDir", n);
		boss.bossMissileAngle = dirToScreenDeg(n);
	}

	static function enterState(entity:Entity, newState:Int):Void {
		entity.state = newState;
		entity.bossSubState = 0;
		entity.bossStateTicks = 0;

		var paralyzed:Bool = entity.getField("paralyzed") == true;
		// Exact FrankensteinTransformingBuff: untargetable during WAKING, non-paralyzed FAINT, and DEAD (still rendered!)
		entity.isInvisible = (newState == Entity.STATE_BOSS_WAKING
			|| (newState == Entity.STATE_BOSS_FAINT && !paralyzed)
			|| newState == Entity.STATE_DEAD);
		entity.bossEyeStable = (newState != Entity.STATE_BOSS_FAINT && newState != Entity.STATE_DEAD);
		entity.bossMissileVisible = false;
		entity.setField("detectTick", 0);

		var stateTimer:FrameTimer = entity.getField("stateTimer");
		var subTimer:FrameTimer = entity.getField("subTimer");

		switch (newState) {
			case Entity.STATE_IDLE:
				if (stateTimer != null) stateTimer.resetTime(90);
			case Entity.STATE_BOSS_WAKING:
				entity.setField("paralyzed", false);
				entity.isInvisible = true;
				if (subTimer != null) subTimer.resetTime(30);
				entity.level.playSound("power_on");
			case Entity.STATE_BOSS_JUMP:
				if (subTimer != null) subTimer.resetTime(24);
			case Entity.STATE_BOSS_GUN:
				if (subTimer != null) subTimer.resetTime(30);
				setGunDir(entity, new Vec3(entity.getFacingX(), 0, 0));
				entity.level.playSound("gun_reload");
			case Entity.STATE_BOSS_MISSILE:
				if (subTimer != null) subTimer.resetTime(30);
				setMissileDir(entity, new Vec3(entity.getFacingX(), 0, 0));
				entity.bossMissileVisible = true;
				entity.level.playSound("gun_reload");
			case Entity.STATE_BOSS_PUNCH:
				if (subTimer != null) subTimer.resetTime(30);
				entity.level.playSound("tesla_power");
			case Entity.STATE_BOSS_SHOCK:
				if (subTimer != null) subTimer.resetTime(30);
				entity.level.playSound("tesla_power");
			case Entity.STATE_BOSS_FAINT:
				// subTimer set by caller (60 for Steel transition, 300 for Paralyze)
			case Entity.STATE_DEAD:
				if (subTimer != null) subTimer.resetTime(90);
				entity.bossSparks = true;
				entity.bossHeadDropped = false;
				entity.level.playSound("electric_spark");
			default:
		}
	}

	static function enterSubState(entity:Entity, newSub:Int):Void {
		entity.bossSubState = newSub;
		entity.bossStateTicks = 0;
	}

	override public function init(entity:Entity):Void {
		entity.properties.set("mvz2:shell", NamespaceID.parse("mvz2:flesh"));
		entity.properties.set("mvz2:gravity", 1.0);
		entity.properties.set("mvz2:damage", 100.0);
		entity.properties.set("mvz2:shotVelocity", new Vec3(30, 0, 0));
		entity.properties.set("mvz2:takenCrushDamage", 900.0);
		entity.setField("stateTimer", new FrameTimer(90));
		entity.setField("subTimer", new FrameTimer(30));
		entity.setField("prevState", Entity.STATE_IDLE);
		entity.setField("paralyzed", false);
		entity.setField("target", null);
		entity.setField("gunDir", new Vec3(-1, 0, 0));
		entity.setField("missileDir", new Vec3(-1, 0, 0));
		entity.setField("jumpTarget", entity.position.clone());
		entity.setField("detectTick", 0);
		entity.setField("gunShotTick", 0);
		entity.bossGunAngle = 180.0;
		entity.bossMissileAngle = 180.0;
		entity.bossSparks = false;
		entity.bossHeadDropped = false;

		enterState(entity, Entity.STATE_BOSS_WAKING);
		entity.level.showBanner("BOSS 降临：科学怪人的怪物！", 120);
	}

	override public function postTakeDamage(entity:Entity, input:DamageInput, output:DamageOutput):Void {
		if (!entity.isDead && input.hasEffect(Entity.DAMAGE_EFFECT_STUNS_FRANKENSTEIN)) {
			paralyze(entity, input.source);
		}
	}

	override public function postDeath(entity:Entity, info:DeathInfo):Void {
		enterState(entity, Entity.STATE_DEAD);
	}

	override public function update(entity:Entity):Void {
		// Exact DeadState: must run every tick while isDead until head drop (90t) & final explosion + remove (210t)!
		if (entity.isDead) {
			entity.deathTicks++;
			entity.bossStateTicks++;
			updateDeadState(entity);
			return;
		}

		// Keep Boss stationary horizontally unless jumping
		if (entity.state != Entity.STATE_BOSS_JUMP || entity.bossSubState != SUBSTATE_JUMP_IN_AIR) {
			entity.velocity.x = 0.0;
			entity.velocity.z = 0.0;
		}

		// Exact CanTransformPhase: trigger Steel Phase FAINT immediately at <=50% HP!
		if (!entity.obsidianArmor && entity.health <= entity.maxHealth * 0.5 && entity.state != Entity.STATE_BOSS_FAINT) {
			entity.setField("paralyzed", false);
			enterState(entity, Entity.STATE_BOSS_FAINT);
			var subTimer:FrameTimer = entity.getField("subTimer");
			if (subTimer != null) subTimer.resetTime(60);
			entity.level.playSound("power_off");
		}

		entity.bossStateTicks++;
		updateAim(entity);
		entity.bossMissileVisible = (entity.state == Entity.STATE_BOSS_MISSILE && entity.bossSubState == SUBSTATE_MISSILE_AIM);

		switch (entity.state) {
			case Entity.STATE_IDLE:
				updateIdleState(entity);
			case Entity.STATE_BOSS_WAKING:
				updateAwakeState(entity);
			case Entity.STATE_BOSS_FAINT:
				updateFaintState(entity);
			case Entity.STATE_BOSS_GUN:
				updateGunState(entity);
			case Entity.STATE_BOSS_MISSILE:
				updateMissileState(entity);
			case Entity.STATE_BOSS_JUMP:
				updateJumpState(entity);
			case Entity.STATE_BOSS_PUNCH:
				updatePunchState(entity);
			case Entity.STATE_BOSS_SHOCK:
				updateShockState(entity);
			default:
				enterState(entity, Entity.STATE_IDLE);
		}
	}

	function updateAim(boss:Entity):Void {
		var target:Null<Entity> = boss.getField("target");
		var validTarget = (target != null && !target.removed && !target.isDead);
		var facing = new Vec3(boss.getFacingX(), 0, 0);

		// Inner arm (Gun)
		var innerRoot = new Vec3(boss.position.x - 12.0, boss.position.y + 150.0, boss.position.z);
		var desiredInner = facing;
		if (boss.state == Entity.STATE_BOSS_GUN && validTarget) {
			var tc = new Vec3(target.position.x, target.position.y + target.size.y * 0.5, target.position.z);
			desiredInner = normalizeVec(new Vec3(tc.x - innerRoot.x, tc.y - innerRoot.y, tc.z - innerRoot.z));
		}
		var curGun:Vec3 = boss.getField("gunDir");
		if (curGun == null) curGun = facing.clone();
		setGunDir(boss, new Vec3(
			curGun.x + (desiredInner.x - curGun.x) * 0.3,
			curGun.y + (desiredInner.y - curGun.y) * 0.3,
			curGun.z + (desiredInner.z - curGun.z) * 0.3
		));

		// Outer arm (Missile)
		var outerRoot = new Vec3(boss.position.x + 10.0, boss.position.y + 134.0, boss.position.z);
		var desiredOuter = facing;
		if (boss.state == Entity.STATE_BOSS_MISSILE && boss.bossSubState == SUBSTATE_MISSILE_AIM && validTarget) {
			var tc = new Vec3(target.position.x, target.position.y + target.size.y * 0.5, target.position.z);
			desiredOuter = normalizeVec(new Vec3(tc.x - outerRoot.x, tc.y - outerRoot.y, tc.z - outerRoot.z));
		}
		var curMis:Vec3 = boss.getField("missileDir");
		if (curMis == null) curMis = facing.clone();
		setMissileDir(boss, new Vec3(
			curMis.x + (desiredOuter.x - curMis.x) * 0.3,
			curMis.y + (desiredOuter.y - curMis.y) * 0.3,
			curMis.z + (desiredOuter.z - curMis.z) * 0.3
		));
	}

	function updateIdleState(entity:Entity):Void {
		var stateTimer:FrameTimer = entity.getField("stateTimer");
		if (stateTimer == null || !stateTimer.runToExpired()) return;

		var lastState:Int = entity.getField("prevState");
		if (entity.obsidianArmor) {
			if (lastState == Entity.STATE_BOSS_JUMP) {
				lastState = Entity.STATE_BOSS_PUNCH;
				var pt = findPunchTarget(entity);
				if (pt != null) {
					entity.setField("target", pt);
					entity.setField("prevState", lastState);
					enterState(entity, lastState);
					return;
				}
			}
			if (lastState == Entity.STATE_BOSS_PUNCH) {
				lastState = Entity.STATE_BOSS_SHOCK;
				var st = findShockingTarget(entity);
				if (st != null) {
					entity.setField("target", st);
					entity.setField("prevState", lastState);
					enterState(entity, lastState);
					return;
				}
			}
		}
		if (lastState != Entity.STATE_BOSS_GUN) {
			lastState = Entity.STATE_BOSS_GUN;
			var gt = findGunTarget(entity);
			if (gt != null) {
				entity.setField("target", gt);
				entity.setField("prevState", lastState);
				enterState(entity, lastState);
				return;
			}
		}
		lastState = Entity.STATE_BOSS_JUMP;
		entity.setField("prevState", lastState);
		enterState(entity, lastState);
	}

	function updateAwakeState(entity:Entity):Void {
		var subTimer:FrameTimer = entity.getField("subTimer");
		if (subTimer == null || !subTimer.runToExpired()) return;

		switch (entity.bossSubState) {
			case SUBSTATE_AWAKE_START:
				entity.level.playSound(entity.obsidianArmor ? "frankenstein_steel_laugh" : "frankenstein_laugh");
				enterSubState(entity, SUBSTATE_AWAKE_LAUGH);
				subTimer.resetTime(60);
			case SUBSTATE_AWAKE_LAUGH:
				enterSubState(entity, SUBSTATE_AWAKE_RISE);
				subTimer.resetTime(100);
			case SUBSTATE_AWAKE_RISE:
				enterState(entity, Entity.STATE_IDLE);
			default:
				enterState(entity, Entity.STATE_IDLE);
		}
	}

	function updateFaintState(entity:Entity):Void {
		var subTimer:FrameTimer = entity.getField("subTimer");
		if (subTimer == null || !subTimer.runToExpired()) return;

		if (!entity.obsidianArmor && entity.health <= entity.maxHealth * 0.5) {
			enterSteelPhase(entity);
			doTransformationEffects(entity);
		}
		enterState(entity, Entity.STATE_BOSS_WAKING);
	}

	function updateGunState(entity:Entity):Void {
		var subTimer:FrameTimer = entity.getField("subTimer");
		if (entity.bossSubState == SUBSTATE_GUN_READY) {
			if (subTimer != null && subTimer.runToExpired()) {
				enterSubState(entity, SUBSTATE_GUN_FIRE);
				subTimer.resetTime(SHOOTING_PERIOD_FRAMES);
				entity.setField("gunShotTick", 0);
			}
		}

		var detectTick:Int = entity.getField("detectTick") + 1;
		var target:Null<Entity> = entity.getField("target");
		if (detectTick >= DETECT_INTERVAL_FRAMES || target == null || target.removed || target.isDead) {
			detectTick = 0;
			target = findGunTarget(entity);
			entity.setField("target", target);
		}
		entity.setField("detectTick", detectTick);

		if (target != null && !target.removed && !target.isDead) {
			if (entity.bossSubState == SUBSTATE_GUN_FIRE && subTimer != null) {
				shootBullet(entity);
				if (subTimer.runToExpired()) {
					endFiringBullets(entity);
				}
			}
		} else {
			endFiringBullets(entity);
		}
	}

	function endFiringBullets(boss:Entity):Void {
		var mt = findMissileTarget(boss);
		boss.setField("target", mt);
		if (mt != null) {
			enterState(boss, Entity.STATE_BOSS_MISSILE);
		} else {
			enterState(boss, Entity.STATE_IDLE);
		}
	}

	function shootBullet(boss:Entity):Void {
		var armRoot = new Vec3(boss.position.x - 12.0, boss.position.y + 150.0, boss.position.z);
		var gunDir:Vec3 = boss.getField("gunDir");
		if (gunDir == null) gunDir = new Vec3(boss.getFacingX(), 0, 0);
		var spreadDir = normalizeVec(new Vec3(
			gunDir.x * boss.rng.nextInt(95, 110) / 100.0,
			gunDir.y * boss.rng.nextInt(95, 110) / 100.0,
			gunDir.z * boss.rng.nextInt(95, 110) / 100.0
		));
		setGunDir(boss, spreadDir);

		var spawnPos = new Vec3(
			armRoot.x + spreadDir.x * UPPER_ARM_LENGTH,
			armRoot.y + spreadDir.y * UPPER_ARM_LENGTH,
			armRoot.z + spreadDir.z * UPPER_ARM_LENGTH
		);
		var bullet = boss.level.spawn(BULLET_ID, spawnPos, boss);
		if (bullet != null) {
			bullet.faction = boss.faction;
			bullet.faceLeft = boss.faceLeft;
			var speed = boss.properties.getVec3("mvz2:shotVelocity", new Vec3(30, 0, 0)).x;
			bullet.velocity.set(spreadDir.x * speed, spreadDir.y * speed, spreadDir.z * speed);
			bullet.properties.set("mvz2:damage", boss.getDamage() * 0.1);
			bullet.properties.set("mvz2:gravity", 0.0);
			bullet.properties.set("mvz2:friction", 0.0);
		}
		boss.bossGunFlashTicks = 3;
		var shotTick:Int = boss.getField("gunShotTick");
		if (shotTick % 3 == 0) {
			boss.level.playSound("gun_shot");
			boss.level.spawnVfx("boss_shell_case", armRoot.x + 6.0, armRoot.y - 4.0, armRoot.z, 0xFFDD55, 0);
		}
		if (shotTick % 6 == 3) {
			boss.level.playSound("shell_case_drop");
		}
		boss.setField("gunShotTick", shotTick + 1);
	}

	function updateMissileState(entity:Entity):Void {
		var detectTick:Int = entity.getField("detectTick") + 1;
		var target:Null<Entity> = entity.getField("target");
		if (detectTick >= DETECT_INTERVAL_FRAMES) {
			detectTick = 0;
			target = findMissileTarget(entity);
			entity.setField("target", target);
		}
		entity.setField("detectTick", detectTick);

		if (entity.bossSubState == SUBSTATE_MISSILE_AIM && (target == null || target.removed || target.isDead)) {
			enterState(entity, Entity.STATE_IDLE);
			return;
		}

		var subTimer:FrameTimer = entity.getField("subTimer");
		if (subTimer != null && subTimer.runToExpired()) {
			switch (entity.bossSubState) {
				case SUBSTATE_MISSILE_AIM:
					enterSubState(entity, SUBSTATE_MISSILE_FIRED);
					subTimer.resetTime(9);
					entity.bossMissileVisible = false;
					fireMissile(entity);
				case SUBSTATE_MISSILE_FIRED:
					enterState(entity, Entity.STATE_IDLE);
				default:
					enterState(entity, Entity.STATE_IDLE);
			}
		}
	}

	function fireMissile(boss:Entity):Void {
		var armRoot = new Vec3(boss.position.x + 10.0, boss.position.y + 134.0, boss.position.z);
		var mDir:Vec3 = boss.getField("missileDir");
		if (mDir == null) mDir = new Vec3(boss.getFacingX(), 0, 0);
		var spawnPos = new Vec3(
			armRoot.x + mDir.x * 80.0,
			armRoot.y + mDir.y * 80.0,
			armRoot.z + mDir.z * 80.0
		);
		var missileSpeed = boss.properties.getVec3("mvz2:shotVelocity", new Vec3(30, 0, 0)).x * 0.8;
		var missile = boss.level.spawn(MISSILE_ID, spawnPos, boss);
		if (missile != null) {
			missile.faction = boss.faction;
			missile.faceLeft = boss.faceLeft;
			missile.velocity.set(mDir.x * missileSpeed, mDir.y * missileSpeed, mDir.z * missileSpeed);
			missile.properties.set("mvz2:damage", boss.getDamage() * 2.0);
			missile.properties.set("mvz2:range", 40.0);
			missile.properties.set("mvz2:gravity", 0.0);
			missile.properties.set("mvz2:friction", 0.0);
		}
		boss.level.playSound("missile");
	}

	function updateJumpState(entity:Entity):Void {
		var subTimer:FrameTimer = entity.getField("subTimer");
		switch (entity.bossSubState) {
			case SUBSTATE_JUMP_READY:
				if (subTimer != null && subTimer.runToExpired()) {
					enterSubState(entity, SUBSTATE_JUMP_IN_AIR);
					var grid = searchJumpPlace(entity);
					var jTarget = grid != null ? entity.level.getEntityGridPosition(grid.column, grid.lane) : entity.position.clone();
					entity.setField("jumpTarget", jTarget);
					entity.velocity.y = entity.getModFloat("mvz2:gravity", 1.0) * JUMP_FLYING_TIME;
					entity.level.playSound("thunder" + entity.level.rng.nextInt(1, 4));
				}
			case SUBSTATE_JUMP_IN_AIR:
				var jTarget:Vec3 = entity.getField("jumpTarget");
				if (jTarget != null) {
					entity.position.x = entity.position.x * 0.8 + jTarget.x * 0.2;
					entity.position.z = entity.position.z * 0.8 + jTarget.z * 0.2;
				}
				if (entity.bossStateTicks % 2 == 0) {
					entity.level.spawnVfx("boss_jump_trail", entity.position.x, entity.position.y, entity.position.z, 0xFFFFFF, 0, entity.obsidianArmor ? "1" : "0");
				}
				if (entity.bossStateTicks > 1 && entity.position.y <= 0.01 && entity.velocity.y <= 0) {
					if (jTarget != null) {
						entity.position.x = jTarget.x;
						entity.position.z = jTarget.z;
					}
					entity.position.y = 0;
					landJump(entity);
				}
			default:
				enterState(entity, Entity.STATE_IDLE);
		}
	}

	function landJump(boss:Entity):Void {
		var level = boss.level;
		var bossCol = boss.getColumn();
		var bossLane = boss.getLane();
		for (ent in level.entities) {
			if (!ent.canBeTargeted() || !boss.isHostile(ent)) continue;
			if (ent.type != EntityTypes.PLANT && ent.type != EntityTypes.OBSTACLE) continue;
			if (ent.getColumn() != bossCol || ent.getLane() != bossLane) continue;
			var dmg = ent.getModFloat("mvz2:takenCrushDamage", 10000000.0);
			var res = ent.takeDamage(new DamageInput(dmg, DamageEffects.CRUSH | DamageEffects.IGNORE_ARMOR, boss));
			if (ent.type == EntityTypes.PLANT && res.fatal) {
				level.playSound("smash");
			}
		}
		level.screenShake(5, 15);
		level.playSound("thump");
		if (boss.obsidianArmor) {
			level.playSound("anvil");
		}
		enterState(boss, Entity.STATE_IDLE);
	}

	function searchJumpPlace(boss:Entity):Null<pvzengine.level.LawnGrid> {
		var level = boss.level;
		var maxCol = level.maxColumnCount;
		var maxLane = level.maxLaneCount;
		var bossLane = boss.getLane();

		var laneCounts:Array<Int> = [for (_ in 0...maxLane) 0];
		var laneEntities:Array<Array<Entity>> = [for (_ in 0...maxLane) []];
		var maxCount = 0;

		for (e in level.entities) {
			if (!e.canBeTargeted() || !boss.isHostile(e)) continue;
			if (e.type != EntityTypes.PLANT && e.type != EntityTypes.OBSTACLE) continue;
			var el = e.getLane();
			if (el >= 0 && el < maxLane && el != bossLane) {
				laneEntities[el].push(e);
				laneCounts[el]++;
				if (laneCounts[el] > maxCount) maxCount = laneCounts[el];
			}
		}

		if (maxCount == 0) {
			var col = boss.faceLeft ? boss.rng.nextInt(maxCol - 3, maxCol) : boss.rng.nextInt(0, 3);
			var lane = boss.rng.nextInt(0, maxLane);
			return level.getGrid(col, lane);
		}

		var bestLanes:Array<Int> = [];
		for (l in 0...maxLane) {
			if (laneCounts[l] == maxCount) bestLanes.push(l);
		}
		var chosenLane = bestLanes[boss.rng.nextInt(0, bestLanes.length)];
		var group = laneEntities[chosenLane];
		var col = maxCol - 1;
		if (boss.faceLeft) {
			var maxTargetCol = -1;
			for (e in group) {
				var c = e.getColumn();
				if (c > maxTargetCol) maxTargetCol = c;
			}
			col = Std.int(Math.max(maxCol - 3, Math.min(maxCol - 1, maxTargetCol + 1)));
		} else {
			var minTargetCol = maxCol;
			for (e in group) {
				var c = e.getColumn();
				if (c < minTargetCol) minTargetCol = c;
			}
			col = Std.int(Math.max(0, Math.min(2, minTargetCol - 1)));
		}
		return level.getGrid(col, chosenLane);
	}

	function updatePunchState(entity:Entity):Void {
		var subTimer:FrameTimer = entity.getField("subTimer");
		if (subTimer == null || !subTimer.runToExpired()) return;
		switch (entity.bossSubState) {
			case SUBSTATE_PUNCH_READY:
				enterSubState(entity, SUBSTATE_PUNCH_FIRE);
				subTimer.resetTime(3);
			case SUBSTATE_PUNCH_FIRE:
				enterSubState(entity, SUBSTATE_PUNCH_FINISHED);
				subTimer.resetTime(15);
				for (ent in entity.level.entities) {
					if (isPunchable(entity, ent)) {
						var dmg = ent.getModFloat("mvz2:takenCrushDamage", 10000000.0);
						ent.takeDamage(new DamageInput(dmg, DamageEffects.CRUSH | DamageEffects.IGNORE_ARMOR, entity));
					}
				}
				entity.level.screenShake(5, 15);
				entity.level.playSound("tesla_attack");
				entity.level.playSound("smash");
			case SUBSTATE_PUNCH_FINISHED:
				enterState(entity, Entity.STATE_IDLE);
			default:
				enterState(entity, Entity.STATE_IDLE);
		}
	}

	function updateShockState(entity:Entity):Void {
		var subTimer:FrameTimer = entity.getField("subTimer");
		if (subTimer == null || !subTimer.runToExpired()) return;
		switch (entity.bossSubState) {
			case SUBSTATE_SHOCK_READY:
				enterSubState(entity, SUBSTATE_SHOCK_FINISHED);
				subTimer.resetTime(15);
				shockContraptions(entity);
			case SUBSTATE_SHOCK_FINISHED:
				enterState(entity, Entity.STATE_IDLE);
			default:
				enterState(entity, Entity.STATE_IDLE);
		}
	}

	function shockContraptions(boss:Entity):Void {
		var level = boss.level;
		var shockables:Array<Entity> = [];
		var typeIds:Array<String> = [];
		for (e in level.entities) {
			if (isShockable(boss, e)) {
				shockables.push(e);
				typeIds.push(e.definition.id.full);
			}
		}
		if (shockables.length == 0) return;
		var chosenId = typeIds[boss.rng.nextInt(0, typeIds.length)];

		var sx = boss.position.x - 90.0;
		var sy = boss.position.y + 134.0;
		var sz = boss.position.z;
		var playedPowerOff = false;

		for (c in shockables) {
			if (c.definition.id.full == VanillaIDs.TNT) {
				c.tntCharged = true;
				level.spawnVfx("electric_arc", sx, sy, sz, 0x88DDFF, 0, '${c.position.x},${c.position.y + 24.0},${c.position.z}');
			} else if (c.definition.id.full == chosenId) {
				c.shockedTicks = 150;
				if (!playedPowerOff) {
					level.playSound("power_off");
					playedPowerOff = true;
				}
				level.spawnVfx("electric_arc", sx, sy, sz, 0x88DDFF, 0, '${c.position.x},${c.position.y + 24.0},${c.position.z}');
			}
		}
		level.playSound("tesla_attack");
	}

	function updateDeadState(entity:Entity):Void {
		if (entity.deathTicks % 24 == 0) {
			entity.level.playSound("electric_spark");
		}
		var subTimer:FrameTimer = entity.getField("subTimer");
		if (subTimer == null || !subTimer.runToExpired()) return;

		switch (entity.bossSubState) {
			case SUBSTATE_DEAD_STAND:
				entity.bossHeadDropped = true;
				var hx = entity.position.x - 12.5;
				var hy = entity.position.y + 153.0;
				var hz = entity.position.z;
				entity.level.spawnVfx("boss_head_drop", hx, hy, hz, 0xFFFFFF, 0, entity.obsidianArmor ? "1" : "0");
				entity.level.spawnVfx("explosion", hx, hy, hz, 0xFF8833, 30);
				entity.level.screenShake(5, 15);
				entity.level.playSound("explosion1");
				entity.level.playSound("power_off");
				enterSubState(entity, SUBSTATE_DEAD_HEAD_DROPPED);
				subTimer.resetTime(120);
			case SUBSTATE_DEAD_HEAD_DROPPED:
				entity.level.spawnVfx("explosion", entity.position.x, entity.position.y + 100.0, entity.position.z, 0xFF6622, 120);
				entity.level.playSound("explosion1");
				entity.level.screenShake(10, 15);
				entity.remove();
			default:
				entity.remove();
		}
	}

	static function isInLawn(e:Entity):Bool {
		var col = e.getColumn();
		var lane = e.getLane();
		return col >= 0 && col < e.level.maxColumnCount && lane >= 0 && lane < e.level.maxLaneCount;
	}

	static function findGunTarget(boss:Entity):Null<Entity> {
		var bossLane = boss.getLane();
		var dir = boss.faceLeft ? 1.0 : -1.0;
		var best:Null<Entity> = null;
		var bestDist = Math.POSITIVE_INFINITY;
		for (e in boss.level.entities) {
			if (!e.canBeTargeted() || !boss.isHostile(e)) continue;
			if (e.type != EntityTypes.PLANT && e.type != EntityTypes.OBSTACLE) continue;
			if (e.getLane() != bossLane || !isInLawn(e)) continue;
			var dx = (boss.position.x - e.position.x) * dir;
			if (dx > 0 && dx <= 800.0 && dx < bestDist) {
				bestDist = dx;
				best = e;
			}
		}
		return best;
	}

	static function findMissileTarget(boss:Entity):Null<Entity> {
		var bossLane = boss.getLane();
		var dir = boss.faceLeft ? 1.0 : -1.0;
		var best:Null<Entity> = null;
		var bestDist = -1.0;
		for (e in boss.level.entities) {
			if (!e.canBeTargeted() || !boss.isHostile(e)) continue;
			if (e.type != EntityTypes.PLANT && e.type != EntityTypes.OBSTACLE) continue;
			if (e.getLane() != bossLane || !isInLawn(e)) continue;
			var dx = (boss.position.x - e.position.x) * dir;
			if (dx > 0 && dx <= 800.0 && dx > bestDist) {
				bestDist = dx;
				best = e;
			}
		}
		return best;
	}

	static function isPunchable(boss:Entity, target:Entity):Bool {
		if (!target.canBeTargeted() || !boss.isHostile(target)) return false;
		if (target.type != EntityTypes.PLANT && target.type != EntityTypes.OBSTACLE) return false;
		if (target.getLane() != boss.getLane()) return false;
		var dir = boss.faceLeft ? 1.0 : -1.0;
		var dx = (boss.position.x - target.position.x) * dir;
		return dx >= 20.0 && dx <= 110.0;
	}

	static function findPunchTarget(boss:Entity):Null<Entity> {
		for (e in boss.level.entities) {
			if (isPunchable(boss, e)) return e;
		}
		return null;
	}

	static function isShockable(boss:Entity, target:Entity):Bool {
		if (!target.canBeTargeted() || !boss.isHostile(target)) return false;
		if (target.definition.id.full == VanillaIDs.TNT) return true;
		if (target.type != EntityTypes.PLANT) return false;
		if (target.shockedTicks > 0) return false;
		var dir = boss.faceLeft ? 1.0 : -1.0;
		var dx = (boss.position.x - target.position.x) * dir;
		return dx > 20.0 && target.properties.getBool("mvz2:canDeactive", true);
	}

	static function findShockingTarget(boss:Entity):Null<Entity> {
		for (e in boss.level.entities) {
			if (isShockable(boss, e)) return e;
		}
		return null;
	}
}
