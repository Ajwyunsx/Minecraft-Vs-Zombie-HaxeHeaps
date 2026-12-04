package mvz2.vanilla.stages;

import mvz2.vanilla.chapters.ArtifactsAndCurses.DifficultyRules;
import pvzengine.level.Damage.DamageEffects;
import pvzengine.level.Damage.DamageInput;
import pvzengine.level.Entity;
import pvzengine.level.EntityTypes;
import pvzengine.level.LevelEngine;
import pvzengine.tools.FrameTimer;
import pvzengine.tools.Vec3;

enum MinigameKind {
	WhackAGhost; // 1-6: halloween_6 / whack_a_ghost
	Breakout; // 2-6: dream_6 / breakout
	LittleZombie; // 3-6: castle_6 / big_trouble_and_little_zombie
	UFOBlitz; // 5-6: ship_6 / ufo_blitz
	HeavyWeapon; // 6-6: palace_6 / heavy_weapon
	PrimalForce; // 7-6: mountain_6 / primal_force
}

typedef BreakoutPearl = {
	id:Int,
	x:Float,
	z:Float,
	vx:Float,
	vz:Float,
	damage:Float,
	active:Bool
};

/**
 * 1:1 Chapter 1-6 Minigame: Whack-a-Ghost (WhackAGhostBehaviour.cs).
 * Rain + periodic thunder + ghost advance/speedup + Napstablook stun penalty on hit + 750-dmg cursor sword.
 */
class WhackAGhostRunner {
	public var thunderTimer:FrameTimer = new FrameTimer(150);
	public var cursorStunTicks:Int = 0;
	public var redstoneChance:Int = -15;
	public var difficultyId:String = DifficultyRules.NORMAL;

	public function new() {}

	public function start(level:LevelEngine, difficulty:String = DifficultyRules.NORMAL):Void {
		difficultyId = DifficultyRules.normalizeId(difficulty);
		thunderTimer.resetTime(150);
		cursorStunTicks = 0;
		redstoneChance = -15;
		level.stormActive = true;
		level.stormDarkTicks = 30;
		level.autoCollect = true;
	}

	public function update(level:LevelEngine):Void {
		if (level.paused || level.state != Playing) return;
		if (cursorStunTicks > 0) cursorStunTicks--;
		if (thunderTimer.runToExpired()) {
			level.thunderTicks = 30;
			level.playSound("thunder" + level.rng.nextInt(1, 4));
			thunderTimer.resetTime(150);
		}
	}

	/** Exact WhackAGhostBehaviour.PostWave: caps thunder timer to 30t & spawns Napstablook from wave 6+ */
	public function onWaveSpawned(level:LevelEngine, wave:Int, isHugeWave:Bool):Void {
		if (thunderTimer.frame > 30) thunderTimer.frame = 30;
		redstoneChance += 10;

		var napstaPoints = (wave - 5) / 3.0;
		if (isHugeWave) napstaPoints *= 2.5;
		var napstaCount = Math.ceil(napstaPoints);
		if (napstaCount > 0 && level.getEntityDefinition("mvz2:napstablook") != null) {
			for (_ in 0...napstaCount) {
				var lane = level.rng.nextInt(0, level.maxLaneCount);
				var col = level.rng.nextInt(0, 5);
				var x = level.getColumnX(col);
				var z = level.getEntityLaneZ(lane);
				var n = level.spawn("mvz2:napstablook", new Vec3(x, 0, z));
				if (n != null) {
					n.faction = 0; // Friendly — whacking it stuns the player!
					n.setField("napstablook", true);
					n.properties.set("mvz2:speed", n.getSpeed() * 1.4);
				}
			}
		}
	}

	/** Exact WhackAGhostBehaviour.PostEnemySpawned: advances Ghost left by 0..3 grid widths + speedup */
	public function onEnemySpawned(level:LevelEngine, entity:Entity):Void {
		if (entity.definition.id.full == "mvz2:ghost") {
			var advance = level.rng.nextRange(0, level.gridWidth * 3.0);
			entity.position.x -= advance;
			entity.properties.set("mvz2:speed", entity.getSpeed() * 1.35);
			if (level.rng.nextInt(0, 100) < redstoneChance) {
				entity.setField("redstoneCarrier", true);
				redstoneChance = Std.int(Math.max(-15, redstoneChance - 125));
			}
		}
	}

	public function swingSword(level:LevelEngine, x:Float, projectedZ:Float):Bool {
		if (level.paused || level.state != Playing || cursorStunTicks > 0) return false;
		level.playSound("swing");

		var target:Null<Entity> = null;
		for (e in level.entities) {
			if (e.removed || e.isDead || e.type != EntityTypes.ENEMY) continue;
			var bottom = e.position.y + e.position.z;
			if (Math.abs(x - e.position.x) > e.size.x * 0.5 + 16 || projectedZ < bottom - 16 || projectedZ > bottom + e.size.y + 16) continue;
			if (target == null || e.position.z < target.position.z) target = e;
		}
		if (target == null) return false;

		if (target.definition.id.full == "mvz2:napstablook" || target.getField("napstablook") == true) {
			var cfg = DifficultyRules.getConfig(difficultyId);
			var baseStun = 90 + cfg.napstablookParalysisAdd;
			cursorStunTicks = Std.int(Math.max(15, baseStun * cfg.napstablookParalysisMult));
			level.playSound("shock");
			level.showBanner("打中了纳普斯特！眩晕中...", cursorStunTicks);
			return true;
		}

		if (target.takeDamage(new DamageInput(750.0, DamageEffects.IGNORE_ARMOR, null)).fatal) {
			target.remove();
		}
		return true;
	}
}

/**
 * 1:1 Chapter 2-6 Minigame: Breakout (BreakoutStage.cs).
 * Movable paddle on left + bouncing Ender Pearl balls crushing enemies + 3 fixed actions (return_pearl, lengthen_board, add_pearl).
 */
class BreakoutRunner {
	public static inline final ACTION_RETURN_PEARL = "mvz2:return_pearl";
	public static inline final ACTION_LENGTHEN_BOARD = "mvz2:lengthen_board";
	public static inline final ACTION_ADD_PEARL = "mvz2:add_pearl";

	public var paddleX:Float = 380.0;
	public var paddleZ:Float = 240.0;
	public var paddleTargetZ:Float = 240.0;
	public var paddleHalfHeight:Float = 64.0;
	public final pearls:Array<BreakoutPearl> = [];
	var nextPearlId:Int = 1;

	public function new() {}

	public function start(level:LevelEngine):Void {
		pearls.resize(0);
		nextPearlId = 1;
		paddleX = level.getEntityColumnX(1);
		paddleZ = level.getEntityLaneZ(Std.int(Math.floor(level.maxLaneCount * 0.5)));
		paddleTargetZ = paddleZ;
		paddleHalfHeight = 64.0;
		level.autoCollect = true;
		spawnPearl(level);
	}

	public function setPaddleTargetZ(level:LevelEngine, z:Float):Void {
		var minZ = level.gridBottomZ + paddleHalfHeight * 0.5;
		var maxZ = level.getGridTopZ() - paddleHalfHeight * 0.5;
		paddleTargetZ = Math.max(minZ, Math.min(maxZ, z));
	}

	public function spawnPearl(level:LevelEngine):BreakoutPearl {
		var angle = level.rng.nextRange(-0.55, 0.55);
		var speed = 13.0;
		var p:BreakoutPearl = {
			id: nextPearlId++,
			x: paddleX + 24.0,
			z: paddleZ,
			vx: Math.cos(angle) * speed,
			vz: Math.sin(angle) * speed,
			damage: 240.0,
			active: true
		};
		pearls.push(p);
		level.playSound("throw");
		return p;
	}

	/** Executes one of the 3 fixed Breakout blueprints (return_pearl / lengthen_board / add_pearl) */
	public function triggerAction(level:LevelEngine, actionId:String):Bool {
		switch (actionId) {
			case ACTION_RETURN_PEARL:
				if (pearls.length == 0) {
					spawnPearl(level);
				} else {
					for (p in pearls) {
						p.x = paddleX + 24.0;
						p.z = paddleZ;
						p.vx = Math.abs(p.vx) < 8.0 ? 12.0 : Math.abs(p.vx);
						p.active = true;
					}
					level.playSound("magical");
				}
				return true;
			case ACTION_LENGTHEN_BOARD:
				if (paddleHalfHeight >= 140.0) return false;
				paddleHalfHeight = Math.min(140.0, paddleHalfHeight + 24.0);
				level.playSound("screw");
				return true;
			case ACTION_ADD_PEARL:
				spawnPearl(level);
				return true;
			default:
				return false;
		}
	}

	public function update(level:LevelEngine):Void {
		if (level.paused || level.state != Playing) return;

		// Smooth paddle tracking
		paddleZ += (paddleTargetZ - paddleZ) * 0.35;

		var minZ = level.gridBottomZ;
		var maxZ = level.getGridTopZ();
		var maxX = level.area != null ? level.area.enemySpawnX : 1080.0;
		var minX = level.gridLeftX - 60.0;

		var i = pearls.length - 1;
		while (i >= 0) {
			var p = pearls[i];
			p.x += p.vx;
			p.z += p.vz;

			// Bounce top/bottom lawn boundaries
			if (p.z < minZ) {
				p.z = minZ;
				p.vz = Math.abs(p.vz);
				level.playSound("wood1");
			} else if (p.z > maxZ) {
				p.z = maxZ;
				p.vz = -Math.abs(p.vz);
				level.playSound("wood1");
			}

			// Bounce right wall
			if (p.x > maxX) {
				p.x = maxX;
				p.vx = -Math.abs(p.vx);
				level.playSound("stone1");
			}

			// Bounce paddle face (angled reflection based on hit offset!)
			if (p.vx < 0 && p.x <= paddleX + 18.0 && p.x >= paddleX - 18.0 && Math.abs(p.z - paddleZ) <= paddleHalfHeight) {
				var offset = (p.z - paddleZ) / Math.max(1.0, paddleHalfHeight);
				var speed = Math.sqrt(p.vx * p.vx + p.vz * p.vz);
				var bounceAngle = offset * 1.05;
				p.vx = Math.cos(bounceAngle) * speed;
				p.vz = Math.sin(bounceAngle) * speed;
				p.x = paddleX + 19.0;
				level.playSound("wood1");
				level.spawnVfx("hit", p.x, 24, p.z, 0x66FFCC, 18);
			}

			// Collide with hostile enemies
			for (e in level.entities) {
				if (e.removed || e.isDead || !EntityTypes.isEnemyType(e.type) || e.faction != 1) continue;
				if (Math.abs(p.x - e.position.x) <= e.size.x * 0.5 + 16.0 && Math.abs(p.z - e.position.z) <= 36.0) {
					e.takeDamage(new DamageInput(p.damage, DamageEffects.NONE, null));
					p.vx = -p.vx;
					level.spawnVfx("hit", p.x, 30, p.z, 0x33FFAA, 20);
					break;
				}
			}

			// Fell past left edge
			if (p.x < minX) {
				pearls.splice(i, 1);
			}
			i--;
		}

		// Ensure at least one pearl returns automatically if player has none left
		if (pearls.length == 0) {
			spawnPearl(level);
		}
	}
}

/**
 * 1:1 Chapter 3-6 Minigame: Big Trouble and Little Zombie (LittleZombieStage.cs).
 * Waves 1..10: tiny fast weak zombies; Wave 11: grow_big SFX & every 7th zombie spawns as giant high-HP zombie!
 */
class LittleZombieRunner {
	public static inline final MAX_BIG_COUNTER = 6;
	public var bigCounter:Int = 0;

	public function new() {}

	public function start(level:LevelEngine):Void {
		bigCounter = 0;
	}

	public function onWaveSpawned(level:LevelEngine, wave:Int):Void {
		if (wave == 11) {
			level.playSound("grow_big");
			level.showBanner("巨型怪物来袭！", 100);
		}
	}

	/** Exact LittleZombieStage.PostEnemyInitCallback */
	public function onEnemySpawned(level:LevelEngine, entity:Entity):Void {
		if (entity.type != EntityTypes.ENEMY) return;
		var isBig = false;
		if (level.currentWave > 10) {
			if (bigCounter > MAX_BIG_COUNTER) {
				bigCounter -= MAX_BIG_COUNTER;
				isBig = true;
			} else {
				bigCounter++;
			}
		}
		if (isBig) {
			entity.maxHealth *= 3.5;
			entity.health = entity.maxHealth;
			entity.properties.set("mvz2:damage", entity.getDamage() * 2.0);
			entity.properties.set("mvz2:speed", entity.getSpeed() * 0.85);
			entity.properties.set("mvz2:scale", new Vec3(1.65, 1.65, 1.65));
			entity.setField("bigTrouble", true);
		} else {
			entity.maxHealth *= 0.45;
			entity.health = entity.maxHealth;
			entity.properties.set("mvz2:speed", entity.getSpeed() * 1.5);
			entity.properties.set("mvz2:scale", new Vec3(0.6, 0.6, 0.6));
			entity.setField("littleZombie", true);
		}
	}
}

/**
 * 1:1 Chapter 5-6 Minigame: UFO Blitz (UFOBlitzStageBehaviour.cs).
 * Rapid multi-color UFO blitz waves (red/green/blue/black/rainbow).
 */
class UFOBlitzRunner {
	static final UFO_VARIANTS:Array<String> = ["red", "green", "blue", "black", "rainbow"];
	public var blitzTimer:FrameTimer = new FrameTimer(180);
	public var blitzCountSpawned:Int = 0;

	public function new() {}

	public function start(level:LevelEngine):Void {
		blitzTimer.resetTime(150);
		blitzCountSpawned = 0;
	}

	public function update(level:LevelEngine):Void {
		if (level.paused || level.state != Playing || level.currentWave <= 0) return;
		if (blitzTimer.runToExpired()) {
			spawnBlitzUFO(level);
			var nextDelay = Std.int(Math.max(75, 195 - level.currentWave * 5));
			blitzTimer.resetTime(nextDelay);
		}
	}

	public function spawnBlitzUFO(level:LevelEngine):Null<Entity> {
		var lane = level.rng.nextInt(0, level.maxLaneCount);
		var x = level.area != null ? level.area.enemySpawnX : 1080.0;
		var z = level.getEntityLaneZ(lane);
		var eid = level.getEntityDefinition("mvz2:undead_flying_object") != null ? "mvz2:undead_flying_object" : "mvz2:ghost";
		var ufo = level.spawn(eid, new Vec3(x, 64.0, z));
		if (ufo != null) {
			var variant = UFO_VARIANTS[level.rng.nextInt(0, UFO_VARIANTS.length)];
			ufo.setField("ufoVariant", variant);
			ufo.setField("ufoBlitz", true);
			ufo.properties.set("mvz2:speed", ufo.getSpeed() * 1.45);
			blitzCountSpawned++;
		}
		return ufo;
	}
}

/**
 * 1:1 Chapter 6-6 Minigame: Heavy Weapon (HeavyWeaponStageBehaviour.cs).
 * Vertical Minecart Rail at col 0 with player-steered Snipenser + 2 extra lives + rapid/spread upgrades!
 */
class HeavyWeaponRunner {
	public var snipenser:Null<Entity> = null;
	public var targetZ:Float = 240.0;
	public var rapidLevel:Int = 0;
	public var spreadLevel:Int = 0;
	public var fireTimer:FrameTimer = new FrameTimer(18);
	public var shieldTicks:Int = 0;

	public function new() {}

	public function start(level:LevelEngine):Void {
		snipenser = null;
		rapidLevel = 0;
		spreadLevel = 0;
		shieldTicks = 0;
		level.autoCollect = true;
		level.maxStarshards = 2;
		level.starshards = 2; // 2 extra lives (snipenserLife icon)
		targetZ = level.getEntityLaneZ(Std.int(Math.floor(level.maxLaneCount * 0.5)));
		respawnSnipenser(level);
		level.showBanner("移动鼠标操控狙击发射器轨道射击！", 150);
	}

	public function setTargetZ(level:LevelEngine, z:Float):Void {
		var minZ = level.gridBottomZ + 20.0;
		var maxZ = level.getGridTopZ() - 20.0;
		targetZ = Math.max(minZ, Math.min(maxZ, z));
	}

	public function respawnSnipenser(level:LevelEngine):Null<Entity> {
		var x = level.getEntityColumnX(0);
		var eid = level.getEntityDefinition("mvz2:snipenser") != null ? "mvz2:snipenser" : "mvz2:dispenser";
		var s = level.spawn(eid, new Vec3(x, 0, targetZ));
		if (s != null) {
			s.faction = 0;
			s.isInvincible = true;
			shieldTicks = 90; // DreamButterflyShieldBuff
			s.setField("heavyWeaponSnipenser", true);
			snipenser = s;
		}
		return s;
	}

	public function buyRapidUpgrade(level:LevelEngine):Bool {
		var cost = 75 + rapidLevel * 50;
		if (rapidLevel >= 5 || level.energy < cost) return false;
		level.addEnergy(-cost);
		rapidLevel++;
		level.playSound("screw");
		return true;
	}

	public function buySpreadUpgrade(level:LevelEngine):Bool {
		var cost = 100 + spreadLevel * 75;
		if (spreadLevel >= 4 || level.energy < cost) return false;
		level.addEnergy(-cost);
		spreadLevel++;
		level.playSound("screw");
		return true;
	}

	public function buyHeal(level:LevelEngine):Bool {
		if (snipenser == null || snipenser.isDead || level.energy < 50 || snipenser.health >= snipenser.maxHealth) return false;
		level.addEnergy(-50);
		snipenser.health = snipenser.maxHealth;
		level.playSound("sparkle");
		return true;
	}

	public function update(level:LevelEngine):Void {
		if (level.paused || level.state != Playing) return;

		if (snipenser == null || snipenser.removed || snipenser.isDead) {
			if (level.currentWave >= 1) {
				// Refund upgrade redstones + 120-radius death explosion
				if (snipenser != null) {
					var totalRedstones = rapidLevel * 2 + spreadLevel * 3;
					for (_ in 0...totalRedstones) {
						level.spawn("mvz2:redstone", snipenser.position.clone());
					}
					level.spawnVfx("explosion", snipenser.position.x, 24, snipenser.position.z, 0xFF6622, 120);
					level.playSound("explosion1");
				}
				rapidLevel = 0;
				spreadLevel = 0;
				if (level.starshards > 0) {
					level.starshards--;
					respawnSnipenser(level);
				} else {
					level.state = GameOver;
					level.playSound("lose_music");
					level.showBanner("狙击发射器已被摧毁！", 300);
				}
			}
			return;
		}

		if (shieldTicks > 0) {
			shieldTicks--;
			if (shieldTicks == 0) snipenser.isInvincible = false;
		}

		// Move along vertical col-0 rail
		snipenser.position.x = level.getEntityColumnX(0);
		snipenser.position.z += (targetZ - snipenser.position.z) * 0.35;

		// Auto-fire arrows with rapid & spread upgrades
		var interval = Std.int(Math.max(5, 18 - rapidLevel * 2));
		if (fireTimer.runToExpired()) {
			fireTimer.resetTime(interval);
			var shots = 1 + spreadLevel;
			for (i in 0...shots) {
				var offset = shots == 1 ? 0.0 : ((i / (shots - 1)) - 0.5) * 3.2;
				var proj = level.spawn("mvz2:arrow", snipenser.position.add(new Vec3(26, 28, 0)), snipenser);
				if (proj != null) {
					proj.faction = 0;
					proj.velocity.set(14.0, 0, offset);
					proj.properties.set("mvz2:damage", 35.0);
					proj.properties.set("mvz2:gravity", 0.0);
					proj.properties.set("mvz2:friction", 0.0);
				}
			}
			level.playSound("bow");
		}
	}
}

/**
 * 1:1 Chapter 7-6 Minigame: Primal Force (PrimalForceBehaviour.cs).
 * Drops 2 Giant Stones (or Flag 1+ mixed giant blocks) onto cols 3..6 every wave; Ejector bowls them across enemies!
 */
class PrimalForceRunner {
	public static inline final COLUMN_MIN = 3;
	public static inline final COLUMN_MAX = 6;
	public static inline final STONE_COUNT = 2;

	public static final FLAG1_POOL:Array<String> = [
		"mvz2:giant_stone",
		"mvz2:lightning_orb",
		"mvz2:elastic_cloud",
		"mvz2:giant_ice",
		"mvz2:giant_magma_block"
	];

	public final rollingStones:Array<{entity:Entity, vx:Float, hitIds:Array<Int>}> = [];

	public function new() {}

	public function start(level:LevelEngine):Void {
		rollingStones.resize(0);
	}

	/** Exact PrimalForceBehaviour.PostWave */
	public function onWaveSpawned(level:LevelEngine, wave:Int):Int {
		var isFlag1Plus = wave > 7;
		if (!isFlag1Plus) {
			return AreaMechanics.dropGiantStones(level, COLUMN_MIN, COLUMN_MAX, 0, level.maxLaneCount - 1, STONE_COUNT);
		}
		level.playSound("rock_crumble");
		level.screenShake(3, 30);
		var dropped = 0;
		for (_ in 0...STONE_COUNT) {
			var col = level.rng.nextInt(COLUMN_MIN, COLUMN_MAX + 1);
			var lane = level.rng.nextInt(0, level.maxLaneCount);
			var g = level.getGrid(col, lane);
			if (g == null || g.getMainEntity() != null) continue;
			var chosen = FLAG1_POOL[level.rng.nextInt(0, FLAG1_POOL.length)];
			if (level.getEntityDefinition(chosen) == null) chosen = "mvz2:obsidian";
			var pos = level.getEntityGridPosition(col, lane);
			pos.y = 600.0;
			var block = level.spawn(chosen, pos);
			if (block != null) {
				g.setEntity(block);
				block.setField("primalBlock", true);
				dropped++;
			}
		}
		return dropped;
	}

	/** Launches a Giant Stone rolling rightward down its lane to bowl through enemies! */
	public function launchStone(level:LevelEngine, stone:Entity, speed:Float = 12.0):Void {
		if (stone == null || stone.removed || stone.isDead) return;
		if (stone.occupiedGrid != null) {
			stone.occupiedGrid.clearEntity(stone);
			stone.occupiedGrid = null;
		}
		rollingStones.push({entity: stone, vx: speed, hitIds: []});
		level.playSound("piston_out");
	}

	public function update(level:LevelEngine):Void {
		if (level.paused || level.state != Playing) return;
		var maxX = level.area != null ? level.area.enemySpawnX + 80.0 : 1160.0;
		var i = rollingStones.length - 1;
		while (i >= 0) {
			var r = rollingStones[i];
			if (r.entity.removed || r.entity.isDead) {
				rollingStones.splice(i, 1);
				i--;
				continue;
			}
			r.entity.position.x += r.vx;
			var lane = r.entity.getLane();
			for (e in level.entities) {
				if (e.removed || e.isDead || !EntityTypes.isEnemyType(e.type) || e.faction != 1) continue;
				if (e.getLane() != lane || r.hitIds.indexOf(e.id) >= 0) continue;
				if (Math.abs(e.position.x - r.entity.position.x) <= 44.0) {
					r.hitIds.push(e.id);
					e.takeDamage(new DamageInput(900.0, DamageEffects.CRUSH | DamageEffects.IGNORE_ARMOR, r.entity));
					level.playSound("smash");
					level.screenShake(4, 8);
				}
			}
			if (r.entity.position.x > maxX) {
				r.entity.remove();
				rollingStones.splice(i, 1);
			}
			i--;
		}
	}
}

/**
 * Unified dispatcher for all 6 Chapter Minigames!
 */
class MinigameRunners {
	public var activeKind:Null<MinigameKind> = null;
	public final whackAGhost:WhackAGhostRunner = new WhackAGhostRunner();
	public final breakout:BreakoutRunner = new BreakoutRunner();
	public final littleZombie:LittleZombieRunner = new LittleZombieRunner();
	public final ufoBlitz:UFOBlitzRunner = new UFOBlitzRunner();
	public final heavyWeapon:HeavyWeaponRunner = new HeavyWeaponRunner();
	public final primalForce:PrimalForceRunner = new PrimalForceRunner();

	public function new() {}

	public static function detectMinigame(stageId:String):Null<MinigameKind> {
		if (stageId == null) return null;
		return switch (stageId) {
			case "mvz2:halloween_6" | "halloween_6" | "mvz2:whack_a_ghost" | "whack_a_ghost": WhackAGhost;
			case "mvz2:dream_6" | "dream_6" | "mvz2:breakout" | "breakout": Breakout;
			case "mvz2:castle_6" | "castle_6" | "mvz2:big_trouble_and_little_zombie" | "mvz2:little_zombie" | "little_zombie": LittleZombie;
			case "mvz2:ship_6" | "ship_6" | "mvz2:ufo_blitz" | "ufo_blitz": UFOBlitz;
			case "mvz2:palace_6" | "palace_6" | "mvz2:heavy_weapon" | "heavy_weapon": HeavyWeapon;
			case "mvz2:mountain_6" | "mountain_6" | "mvz2:primal_force" | "primal_force": PrimalForce;
			default: null;
		};
	}

	public function startForStage(level:LevelEngine, stageId:String, difficulty:String = DifficultyRules.NORMAL):Null<MinigameKind> {
		activeKind = detectMinigame(stageId);
		if (activeKind == null) return null;
		switch (activeKind) {
			case WhackAGhost: whackAGhost.start(level, difficulty);
			case Breakout: breakout.start(level);
			case LittleZombie: littleZombie.start(level);
			case UFOBlitz: ufoBlitz.start(level);
			case HeavyWeapon: heavyWeapon.start(level);
			case PrimalForce: primalForce.start(level);
		}
		return activeKind;
	}

	public function update(level:LevelEngine):Void {
		if (activeKind == null) return;
		switch (activeKind) {
			case WhackAGhost: whackAGhost.update(level);
			case Breakout: breakout.update(level);
			case LittleZombie:
			case UFOBlitz: ufoBlitz.update(level);
			case HeavyWeapon: heavyWeapon.update(level);
			case PrimalForce: primalForce.update(level);
		}
	}

	public function onWaveSpawned(level:LevelEngine, wave:Int, isHugeWave:Bool):Void {
		if (activeKind == null) return;
		switch (activeKind) {
			case WhackAGhost: whackAGhost.onWaveSpawned(level, wave, isHugeWave);
			case LittleZombie: littleZombie.onWaveSpawned(level, wave);
			case PrimalForce: primalForce.onWaveSpawned(level, wave);
			default:
		}
	}

	public function onEnemySpawned(level:LevelEngine, entity:Entity):Void {
		if (activeKind == null) return;
		switch (activeKind) {
			case WhackAGhost: whackAGhost.onEnemySpawned(level, entity);
			case LittleZombie: littleZombie.onEnemySpawned(level, entity);
			default:
		}
	}
}
