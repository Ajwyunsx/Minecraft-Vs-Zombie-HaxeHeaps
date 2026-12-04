package pvzengine.level;

import pvzengine.base.NamespaceID;
import pvzengine.base.PropertyMap;
import pvzengine.base.PropertyModifier;
import pvzengine.level.Damage;
import pvzengine.tools.Rng;
import pvzengine.tools.Vec3;

/**
 * Haxe port of PVZEngine.Entities.Entity.
 * Decoupled from rendering: exposes physics, stats, armor, buffs, grid occupancy, status effects, and visual state hints.
 */
class Entity {
	public static inline final STATE_IDLE:Int = 0;
	public static inline final STATE_WALK:Int = 1;
	public static inline final STATE_MELEE_ATTACK:Int = 2;
	public static inline final STATE_DEAD:Int = 3;
	public static inline final STATE_RANGED_ATTACK:Int = 4;
	public static inline final STATE_BOSS_WAKING:Int = 10;
	public static inline final STATE_BOSS_JUMP:Int = 11;
	public static inline final STATE_BOSS_GUN:Int = 12;
	public static inline final STATE_BOSS_MISSILE:Int = 13;
	public static inline final STATE_BOSS_PUNCH:Int = 14;
	public static inline final STATE_BOSS_SHOCK:Int = 15;
	public static inline final STATE_BOSS_FAINT:Int = 16;

	// Additional MVZ2 DamageEffects flags
	public static inline final DAMAGE_EFFECT_LIGHTNING:Int = 1 << 7;
	public static inline final DAMAGE_EFFECT_BYPASS_BOSS_ARMOR:Int = 1 << 8;
	public static inline final DAMAGE_EFFECT_STUNS_FRANKENSTEIN:Int = 1 << 9;

	public final id:Int;
	public final level:LevelEngine;
	public final definition:EntityDefinition;
	public final type:Int;
	public final properties:PropertyMap;
	public final rng:Rng;

	public var position:Vec3;
	public var velocity:Vec3;
	public var size:Vec3;

	public var health:Float;
	public var maxHealth:Float;
	public var isDead:Bool = false;
	public var removed:Bool = false;
	public var isInvisible:Bool = false;
	public var isInvincible:Bool = false;
	public var conveyorPoolIndex:Int = -1;
	public var timeout:Int = -1;
	public var ageTicks:Int = 0;
	public var state:Int = STATE_IDLE;
	public var faction:Int = 0; // 0 = player/friendly, 1 = enemy/hostile
	public var faceLeft:Bool = false;

	public var mainArmor:Null<Armor> = null;
	public final buffs:Array<Buff> = [];
	public var occupiedGrid:Null<LawnGrid> = null;
	public var meleeTarget:Null<Entity> = null;

	// Wave 2 combat, terrain, status effects, placement layers, triggers & scale
	public var shieldArmor:Float = 0.0;
	public var shieldArmorMax:Float = 0.0;
	public var groundY:Float = 0.0;
	public var chilledTicks:Int = 0;
	public var frozenTicks:Int = 0;
	public var sleepTicks:Int = 0;
	public var petrifiedTicks:Int = 0;
	public var charmed:Bool = false;
	public var triggerReady:Bool = false;
	public var triggerCooldown:Int = 0;
	public var isFlying:Bool = false;
	public var isAquatic:Bool = false;
	public var isCarrier:Bool = false;
	public var isProtector:Bool = false;
	public var isUpgrade:Bool = false;
	public var upgradeBaseId:String = "";
	public var layer:String = "mvz2:main";
	public var scaleX:Float = 1.0;
	public var scaleY:Float = 1.0;

	// Optional per-instance trigger hook (used by Wave 3 triggerable contraptions)
	public var onTriggerCallback:Null<Entity->Bool> = null;

	// Visual / animation state hints (read by Heaps renderer)
	public var hitFlashTicks:Int = 0;
	public var shootAnimTicks:Int = 0;
	public var glowAmount:Float = 0.0;
	public var isArmed:Bool = false;
	public var isTriggered:Bool = false;
	public var isCollected:Bool = false;
	public var collectProgress:Float = 0.0;
	public var collectStartPos:Null<Vec3> = null;
	public var deathTicks:Int = 0;
	public var burned:Bool = false;
	public var armProgress:Float = 0.0;
	public var evoked:Bool = false;
	public var obsidianArmor:Bool = false;
	public var minerVisible:Float = 0.0; // 1 = open/working, 0 = idle
	public var bowBlend:Float = 0.0; // Exact Skeleton.cs BowBlend (0..1)
	public var bowArrowVisible:Bool = true; // Exact Skeleton.cs ArrowVisible (!bowFired)
	public var bossSubState:Int = 0;
	public var bossStateTicks:Int = 0;
	public var bossGunAngle:Float = 180.0;
	public var bossMissileAngle:Float = 180.0;
	public var bossMissileVisible:Bool = false;
	public var bossEyeStable:Bool = true;
	public var bossSparks:Bool = false;
	public var bossHeadDropped:Bool = false;
	public var bossGunFlashTicks:Int = 0;
	public var shockedTicks:Int = 0;
	public var tntCharged:Bool = false;
	public var bossDamageAccum:Float = 0.0;
	public var spawner:Null<Entity> = null;

	// Arbitrary per-entity behaviour state bags (FrameTimers, counters, Wave 3 chapter state)
	public final fields:Map<String, Dynamic> = new Map();
	public final customData:Map<String, Dynamic> = new Map();

	public function new(id:Int, level:LevelEngine, definition:EntityDefinition, pos:Vec3, seed:Int) {
		this.id = id;
		this.level = level;
		this.definition = definition;
		this.type = definition.entityType;
		this.properties = new PropertyMap(definition.properties);
		this.rng = new Rng(seed);
		this.position = pos.clone();
		this.velocity = new Vec3(0, 0, 0);
		this.size = properties.getVec3("mvz2:size", new Vec3(40, 48, 40));

		this.maxHealth = getModFloat("mvz2:maxHealth", 200.0);
		this.health = this.maxHealth;
		this.faction = properties.getInt("mvz2:faction", EntityTypes.isEnemyType(type) ? 1 : 0);
		this.faceLeft = properties.getBool("mvz2:faceLeftAtDefault", EntityTypes.isEnemyType(type));
		this.timeout = properties.getInt("mvz2:maxTimeout", -1);

		// Populate Wave 2 placement & capability metadata from entities.xml properties
		this.isFlying = properties.getBool("mvz2:isFlying", false) || properties.getBool("mvz2:flying", false);
		var placement = properties.getID("mvz2:placement");
		if (placement != null) {
			if (placement.path == "aquatic") this.isAquatic = true;
			if (placement.path == "upgrade" || placement.path == "force_pad" || placement.path == "cattail" || placement.path == "brick_cannon") {
				this.isUpgrade = true;
			}
		}
		var upgFrom = properties.getID("mvz2:upgradeFrom");
		if (upgFrom != null) {
			this.isUpgrade = true;
			this.upgradeBaseId = upgFrom.full;
		}
		var glayers = properties.getIDArray("mvz2:gridLayers");
		if (glayers.length > 0) {
			this.layer = glayers[0].full;
			for (gl in glayers) {
				if (gl.full == LawnGrid.LAYER_CARRIER) this.isCarrier = true;
				if (gl.full == LawnGrid.LAYER_PROTECTOR) this.isProtector = true;
			}
		}
		this.triggerReady = properties.getBool("mvz2:triggerActive", false);
		this.groundY = level != null ? level.getGroundY(position.x, position.z) : 0.0;
	}

	public function init():Void {
		// Equip starting armor if configured in entities.xml (e.g. leather_cap / iron_helmet)
		var startArmorId = properties.getID("mvz2:starting_armor");
		if (startArmorId != null) {
			var armorDef = level.getArmorDefinition(startArmorId.full);
			if (armorDef != null) {
				mainArmor = new Armor(armorDef, "main");
			}
		}
		// Equip starting shield armor if configured (e.g. reflective_barrier / skeleton_warrior_shield)
		var startShieldId = properties.getID("mvz2:starting_shield");
		if (startShieldId != null) {
			var shieldDef = level.getArmorDefinition(startShieldId.full);
			if (shieldDef != null) {
				setShieldArmor(shieldDef.getMaxHealth());
			}
		}
		for (b in definition.behaviours) {
			b.init(this);
		}
	}

	public function setShieldArmor(amount:Float):Void {
		shieldArmor = amount > 0 ? amount : 0.0;
		shieldArmorMax = shieldArmor;
	}

	public function applyChill(ticks:Int = 300):Void {
		if (ticks > chilledTicks) chilledTicks = ticks;
	}

	public function applyFreeze(ticks:Int = 150):Void {
		if (ticks > frozenTicks) frozenTicks = ticks;
		if (ticks + 150 > chilledTicks) chilledTicks = ticks + 150;
	}

	public function applySleep(ticks:Int = 300):Void {
		if (ticks > sleepTicks) sleepTicks = ticks;
	}

	public function applyPetrify(ticks:Int = 180):Void {
		if (ticks > petrifiedTicks) petrifiedTicks = ticks;
	}

	public function applyCharm():Void {
		charmed = true;
		if (type == EntityTypes.ENEMY) {
			faction = 0;
			faceLeft = false;
			meleeTarget = null;
		}
	}

	public function update():Void {
		if (removed) return;
		ageTicks++;
		if (hitFlashTicks > 0) hitFlashTicks--;
		if (shootAnimTicks > 0) shootAnimTicks--;
		if (bossGunFlashTicks > 0) bossGunFlashTicks--;
		if (type == EntityTypes.BOSS && bossDamageAccum > 0) {
			bossDamageAccum = Math.max(0.0, bossDamageAccum - 40.0);
		}

		// Sync ground elevation from active area mechanics (0 on Day/Halloween lawn)
		groundY = level.getGroundY(position.x, position.z);

		// Trigger cooldown decay
		if (triggerCooldown > 0) {
			triggerCooldown--;
			if (triggerCooldown == 0) triggerReady = true;
		}

		// Status effect timers
		var isStatusFrozen = (frozenTicks > 0 || sleepTicks > 0 || petrifiedTicks > 0);
		var aiFrozen = (type == EntityTypes.PLANT && shockedTicks > 0) || isStatusFrozen;
		if (shockedTicks > 0) shockedTicks--;
		if (chilledTicks > 0) chilledTicks--;
		if (frozenTicks > 0) frozenTicks--;
		if (sleepTicks > 0) sleepTicks--;
		if (petrifiedTicks > 0) petrifiedTicks--;

		// Charmed enemy logic: fight enemy faction (faction 1) and face right!
		if (charmed && type == EntityTypes.ENEMY && !isDead) {
			faction = 0;
			faceLeft = false;
			if (meleeTarget == null || meleeTarget.removed || meleeTarget.isDead || !isHostile(meleeTarget) || !overlapsXZ(meleeTarget)) {
				meleeTarget = null;
				for (other in level.entities) {
					if (other == this || other.removed || other.isDead) continue;
					if (!EntityTypes.isEnemyType(other.type) || !isHostile(other)) continue;
					if (Math.abs(position.z - other.position.z) > 42) continue;
					if (overlapsXZ(other)) {
						meleeTarget = other;
						// Also engage enemy back against charmed ally if it has no target yet
						if (other.type == EntityTypes.ENEMY && other.meleeTarget == null) {
							other.meleeTarget = this;
						}
						break;
					}
				}
			}
		}

		// Update buffs
		var i = buffs.length - 1;
		while (i >= 0) {
			var buff = buffs[i];
			buff.definition.onUpdate(buff, this);
			if (buff.remainingTicks > 0) {
				buff.remainingTicks--;
				if (buff.remainingTicks == 0) {
					buffs.splice(i, 1);
				}
			}
			i--;
		}

		// Run behaviours (skip AI while short-circuited, frozen, asleep, or petrified)
		if (!aiFrozen) {
			for (b in definition.behaviours) {
				if (removed) return;
				b.update(this);
			}
		} else if (isStatusFrozen && type == EntityTypes.ENEMY) {
			// Frozen / sleeping / petrified enemies halt horizontal movement immediately
			velocity.x = 0;
		}

		if (removed) return;

		// Basic physics integration (PVZEngine Entity_Physics)
		if (!isCollected) {
			var gravity = getModFloat("mvz2:gravity", 0.0);
			var friction = getModFloat("mvz2:friction", 0.0);
			var floorY = isFlying ? -9999.0 : ((type == EntityTypes.PROJECTILE && groundY < 0) ? 0.0 : groundY);

			position.x += velocity.x;
			position.y += velocity.y;
			position.z += velocity.z;

			if (!isFlying) {
				if (position.y > floorY || velocity.y != 0) {
					velocity.y -= gravity;
					if (position.y <= floorY) {
						position.y = floorY;
						velocity.y = 0;
					}
				} else if (groundY != 0.0 && position.y < floorY) {
					position.y = floorY;
				}
			}

			if (friction > 0 && position.y <= floorY + 0.01) {
				velocity.x *= (1.0 - friction);
				velocity.z *= (1.0 - friction);
				if (Math.abs(velocity.x) < 0.01) velocity.x = 0;
				if (Math.abs(velocity.z) < 0.01) velocity.z = 0;
			}
		}

		// Timeout auto-remove (projectiles, pickups, effects)
		if (timeout > 0) {
			timeout--;
			if (timeout <= 0) {
				remove();
			}
		}
	}

	public function collectModifiers():Array<PropertyModifier> {
		var out:Array<PropertyModifier> = [];
		for (b in buffs) {
			for (m in b.definition.modifiers) out.push(m);
		}
		return out;
	}

	public function getModFloat(key:String, def:Float = 0.0):Float {
		var mods = buffs.length > 0 ? collectModifiers() : null;
		return properties.getFloat(key, def, mods);
	}

	public function getModInt(key:String, def:Int = 0):Int {
		var mods = buffs.length > 0 ? collectModifiers() : null;
		return properties.getInt(key, def, mods);
	}

	public function addBuff(buff:Buff):Void {
		buffs.push(buff);
	}

	public function canEvoke():Bool {
		if (removed || isDead || evoked) return false;
		for (b in definition.behaviours) {
			if (!b.canEvoke(this)) return false;
		}
		return true;
	}

	public function evoke():Void {
		if (!canEvoke()) return;
		for (b in definition.behaviours) {
			b.onEvoke(this);
		}
	}

	public inline function exists():Bool return !removed;
	public inline function canBeTargeted():Bool return !removed && !isDead && !isInvisible;

	public inline function isFriendly(other:Entity):Bool return this.faction == other.faction;
	public inline function isHostile(other:Entity):Bool return this.faction != other.faction;
	public inline function getFacingX():Float return faceLeft ? -1.0 : 1.0;

	public inline function getLane():Int {
		return level.getLane(position.z + level.gridHeight * 0.5);
	}

	public inline function getColumn():Int {
		return level.getColumn(position.x);
	}

	public function getDamage():Float {
		var dmg = getModFloat("mvz2:damage", 20.0);
		if (type == EntityTypes.PLANT && faction == 0 && level != null && level.artifactManager != null) {
			dmg *= level.artifactManager.getContraptionDamageMultiplier(this);
		}
		return dmg;
	}

	public function getSpeed():Float {
		if (frozenTicks > 0 || sleepTicks > 0 || petrifiedTicks > 0) return 0.0;
		var spd = getModFloat("mvz2:speed", 1.0);
		if (chilledTicks > 0) spd *= 0.5;
		return spd;
	}

	public function getAttackSpeed():Float {
		if (frozenTicks > 0 || sleepTicks > 0 || petrifiedTicks > 0) return 0.0;
		var spd = getModFloat("mvz2:attackSpeed", 1.0);
		if (chilledTicks > 0) spd *= 0.5;
		if (type == EntityTypes.PLANT && faction == 0 && level != null && level.artifactManager != null) {
			spd *= level.artifactManager.getContraptionAttackSpeedMultiplier(this);
		}
		return spd;
	}

	public function getProduceSpeed():Float {
		if (frozenTicks > 0 || sleepTicks > 0 || petrifiedTicks > 0) return 0.0;
		var spd = getModFloat("mvz2:produceSpeed", 1.0);
		if (chilledTicks > 0) spd *= 0.5;
		if (type == EntityTypes.PLANT && faction == 0 && level != null && level.artifactManager != null) {
			spd *= level.artifactManager.getContraptionProduceSpeedMultiplier(this);
		}
		return spd;
	}

	public function takeDamage(input:DamageInput):DamageOutput {
		var output = new DamageOutput();
		if (removed || isDead || isInvincible || input.amount <= 0) return output;

		// Fire damage immediately thaws freeze & chill!
		if (input.hasEffect(DamageEffects.FIRE)) {
			if (frozenTicks > 0) frozenTicks = 0;
			if (chilledTicks > 0) chilledTicks = 0;
		}

		var remaining = input.amount;

		// Exact BossResistance.cs: cap burst damage on BOSS (max=600, decay=40/tick) unless BYPASS_BOSS_ARMOR
		if (type == EntityTypes.BOSS && !input.hasEffect(DAMAGE_EFFECT_BYPASS_BOSS_ARMOR)) {
			var clamped = Math.max(0.0, Math.min(600.0, bossDamageAccum));
			var limit = Math.max(0.0, 600.0 - clamped);
			if (remaining > limit) {
				remaining = limit;
			}
		}

		// 1. Shield armor absorbs damage first (unless IGNORE_ARMOR)
		var hitShield = false;
		if (shieldArmor > 0 && remaining > 0 && !input.hasEffect(DamageEffects.IGNORE_ARMOR)) {
			hitShield = true;
			output.hitShell = "mvz2:metal";
			var absorbedShield = Math.min(shieldArmor, remaining);
			shieldArmor -= absorbedShield;
			output.armorDamage += absorbedShield;
			remaining -= absorbedShield;
			if (shieldArmor <= 0) {
				shieldArmor = 0;
				output.armorDestroyed = true;
				level.spawnVfx("broken_armor", position.x, position.y + 44, position.z, 0xCCCCCC, 22, "shield");
			}
		}

		// 2. Main helmet/body armor absorbs next (unless IGNORE_ARMOR)
		if (remaining > 0 && mainArmor != null && !mainArmor.isDestroyed() && !input.hasEffect(DamageEffects.IGNORE_ARMOR)) {
			output.hitShell = mainArmor.definition.getShell();
			var armorIdStr = mainArmor.definition.id.full;
			var prevStage = mainArmor.getDamageStage();
			var absorbed = Math.min(mainArmor.health, remaining);
			mainArmor.health -= absorbed;
			output.armorDamage += absorbed;
			remaining -= absorbed;
			if (mainArmor.isDestroyed()) {
				output.armorDestroyed = true;
				mainArmor = null;
				level.spawnVfx("broken_armor", position.x, position.y + 68, position.z, 0xFFFFFF, 24, armorIdStr);
			} else if (mainArmor.getDamageStage() > prevStage) {
				// Emit helmet crack visual feedback on stage transition (0->1, 1->2)!
				level.spawnVfx("armor_crack", position.x, position.y + 72, position.z, 0xCCCCCC, 16, armorIdStr);
			}
		} else if (!hitShield) {
			var s = properties.getID("mvz2:shell");
			output.hitShell = s != null ? s.full : "mvz2:flesh";
		}

		// 3. Spillover hits body
		if (remaining > 0) {
			health -= remaining;
			output.bodyDamage = remaining;
		}

		if (type == EntityTypes.BOSS && !input.hasEffect(DAMAGE_EFFECT_BYPASS_BOSS_ARMOR)) {
			bossDamageAccum += output.bodyDamage + output.armorDamage;
		}

		if ((output.bodyDamage > 0 || output.armorDamage > 0) && !input.hasEffect(DamageEffects.NO_DAMAGE_BLINK)) {
			hitFlashTicks = 4;
		}

		// Only spawn gore/head pop-off on fatal death (regular arrow hits only trigger brief red tint!)
		// Skeletons pop skull ("skeleton_fatal"); Ghosts dissipate spectrally without fleshy gore!
		if (type == EntityTypes.ENEMY && output.bodyDamage > 0 && health <= 0 && !input.hasEffect(DamageEffects.EXPLOSION)) {
			var shellId = properties.getID("mvz2:shell");
			var shellFull = shellId != null ? shellId.full : "mvz2:flesh";
			if (shellFull == "mvz2:bone") {
				level.spawnVfx("gore", position.x, position.y + 42, position.z, 0xEAEAEA, 16, "skeleton_fatal");
			} else if (shellFull != "mvz2:apparition") {
				level.spawnVfx("gore", position.x, position.y + 42, position.z, 0xAA1111, 16, "fatal");
			}
		}

		// 1:1 Per-Shell Hit SFX (flesh=hit1..3, bone=bone_hit1..3, leather=leather_hit1..2, metal=shield_hit1..2, apparition=cloth1..2)
		if (!input.hasEffect(DamageEffects.MUTE)) {
			level.playSound(level.shells.pickHitSound(output.hitShell, rng));
		}

		for (b in definition.behaviours) {
			b.postTakeDamage(this, input, output);
		}

		if (type == EntityTypes.BOSS) {
			level.notifyBossHpChanged(this);
		}

		if (health <= 0 && !isDead) {
			health = 0;
			output.fatal = true;
			die(new DeathInfo(input.source, input.effects));
		}

		return output;
	}

	public function die(info:DeathInfo):Void {
		if (isDead) return;
		isDead = true;
		state = STATE_DEAD;
		deathTicks = 0;
		burned = (info.effects & DamageEffects.EXPLOSION) != 0;

		if (type == EntityTypes.PLANT && !burned) {
			// Exact ContraptionCommonBehaviour.cs PostDeath: play break deathSound + shatter fragments!
			var deathSnd = properties.getID("mvz2:deathSound");
			if (deathSnd != null && deathSnd.path == "grass") {
				level.playSound(level.shells.pickHitSound("mvz2:grass", rng));
			} else if (deathSnd != null && deathSnd.path == "glass") {
				level.playSound("glass_break1");
			} else {
				level.playSound(level.shells.pickHitSound("mvz2:stone", rng));
			}
			level.spawnVfx("fragment", position.x, position.y + 24, position.z, 0xCCCCCC, 30, definition.id.full);
			remove();
		}

		if (occupiedGrid != null) {
			occupiedGrid.clearEntity(this);
			occupiedGrid = null;
		}

		for (b in definition.behaviours) {
			b.postDeath(this, info);
		}

		// Artifact hooks & stat notifications (no-op if no artifacts/listeners attached)
		if (level != null) {
			if (type == EntityTypes.ENEMY && faction == 1) {
				level.artifactManager.onEnemyDied(level, this);
				level.recordStat("mvz2:enemy_destroyed", definition.id.full, 1);
			} else if (type == EntityTypes.BOSS && faction == 1) {
				level.notifyBossHpChanged(this);
				level.recordStat("mvz2:enemy_destroyed", definition.id.full, 1);
			} else if (type == EntityTypes.PLANT && faction == 0) {
				level.artifactManager.onContraptionDestroyed(level, this);
				level.recordStat("mvz2:contraption_destroyed", definition.id.full, 1);
			}
		}
	}

	public function remove():Void {
		if (removed) return;
		removed = true;
		if (conveyorPoolIndex >= 0 && level.conveyor != null) level.conveyor.returnCard(conveyorPoolIndex);
		if (occupiedGrid != null) {
			occupiedGrid.clearEntity(this);
			occupiedGrid = null;
		}
	}

	public function overlapsXZ(other:Entity):Bool {
		var dx = Math.abs(position.x - other.position.x);
		var dz = Math.abs(position.z - other.position.z);
		var halfW = (size.x + other.size.x) * 0.5;
		var halfD = (size.z + other.size.z) * 0.5;
		return dx < halfW && dz < halfD;
	}

	public inline function getField<T>(key:String):Null<T> {
		return cast fields.get(key);
	}

	public inline function setField(key:String, val:Dynamic):Void {
		fields.set(key, val);
	}

	// ---- Typed Custom Data Helpers (for Wave 3 chapter behaviours) ----

	public function getNum(k:String, def:Float = 0.0):Float {
		var v:Dynamic = customData.get(k);
		if (v == null) return def;
		if (Std.isOfType(v, Float) || Std.isOfType(v, Int)) return (v : Float);
		var p = Std.parseFloat(Std.string(v));
		return Math.isNaN(p) ? def : p;
	}

	public inline function setNum(k:String, v:Float):Void {
		customData.set(k, v);
	}

	public function getStr(k:String, def:String = ""):String {
		var v:Dynamic = customData.get(k);
		return v != null ? Std.string(v) : def;
	}

	public inline function setStr(k:String, v:String):Void {
		customData.set(k, v);
	}

	public function getBool(k:String, def:Bool = false):Bool {
		var v:Dynamic = customData.get(k);
		if (v == null) return def;
		if (Std.isOfType(v, Bool)) return (v : Bool);
		return v == true || Std.string(v) == "true";
	}

	public inline function setBool(k:String, v:Bool):Void {
		customData.set(k, v);
	}
}
