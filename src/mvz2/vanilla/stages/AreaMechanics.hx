package mvz2.vanilla.stages;

import pvzengine.level.Damage.DamageEffects;
import pvzengine.level.Damage.DamageInput;
import pvzengine.level.Entity;
import pvzengine.level.EntityTypes;
import pvzengine.level.LawnGrid;
import pvzengine.level.LevelEngine;
import pvzengine.tools.Vec3;

typedef AreaSpec = {
	id:String,
	lanes:Int,
	columns:Int,
	leftX:Float,
	bottomZ:Float,
	gridWidth:Float,
	gridHeight:Float,
	enemySpawnX:Float,
	isDay:Bool,
	hasWater:Bool,
	hasAir:Bool,
	cartId:String,
	musicId:String,
	starshardStyle:String
};

/**
 * Per-level runtime state for active area mechanics (water wave phase, sky speed, locked cards, tainted sun, flood slide).
 */
class AreaRuntimeState {
	public var areaId:String;
	public var poolWave:Float = 0.0;
	public var skyOffsetSpeed:Float = 1.0;
	public var nightmareMode:Bool = false;
	public var taintedSunTicks:Int = 0;
	public var waterFlowVelocityX:Float = 0.0;
	public var initialObstacleCount:Int = 0;
	public final lockedSeedPackTicks:Map<Int, Int> = new Map();
	public final floodSlides:Array<{entity:Entity, targetX:Float}> = [];

	public function new(areaId:String) {
		this.areaId = areaId;
	}

	public function isSeedPackLocked(seedIndex:Int):Bool {
		var rem = lockedSeedPackTicks.get(seedIndex);
		return rem != null && rem > 0;
	}
}

/**
 * Complete 1:1 MVZ2 release-0.7 Per-Area Terrain, Elevation & Wave Mechanics across ALL 7 Chapters + Day Prologue:
 *   - Day (Miner at 600,0,60; Minecart)
 *   - Halloween (3-step left stairs; Gargoyle Statues on start/+2 huge wave -> revive w/ thunderBolt on final wave; Pumpkin Carriage)
 *   - Dream / Nightmare (6x9; water lanes 1..4 cols 3..6 w/ sine ripple; Miner at 600,0,40; TaintedSun huge wave; Nyan Cat)
 *   - Castle (5x9; sloped elevation 80->0->80; wood_slope + wood; ReverseSatellite huge wave; Bowl Chariot)
 *   - Mausoleum / MausoleumMinigame (4x9 / 5x9; Monster Spawners on start/+2 huge wave; Ballista)
 *   - Ship (5x9; air + stone_slab + wood + stone; skyOffsetSpeed 1->10; 3 Paratroops w/ umbrellaShield on huge wave; Unzan Fist)
 *   - Palace (6x9; stone; BlueprintLock on seedPacks.length/3 on huge wave; Corpse Cart)
 *   - Mountain (6x9; flowing water river lanes 1..4 w/ ripple & Flood push-chain on huge wave; Giant Stones drop; Pool Cleaner)
 */
class AreaMechanics {
	// Canonical Area IDs
	public static inline final AREA_DAY = "mvz2:day";
	public static inline final AREA_HALLOWEEN = "mvz2:halloween";
	public static inline final AREA_DREAM = "mvz2:dream";
	public static inline final AREA_NIGHTMARE = "mvz2:nightmare";
	public static inline final AREA_CASTLE = "mvz2:castle";
	public static inline final AREA_MAUSOLEUM = "mvz2:mausoleum";
	public static inline final AREA_MAUSOLEUM_MINIGAME = "mvz2:mausoleum_minigame";
	public static inline final AREA_SHIP = "mvz2:ship";
	public static inline final AREA_PALACE = "mvz2:palace";
	public static inline final AREA_MOUNTAIN = "mvz2:mountain";

	// Canonical Terrain IDs
	public static inline final TERRAIN_GRASS = "mvz2:grass";
	public static inline final TERRAIN_WATER = "mvz2:water";
	public static inline final TERRAIN_WOOD = "mvz2:wood";
	public static inline final TERRAIN_WOOD_SLOPE = "mvz2:wood_slope";
	public static inline final TERRAIN_STONE = "mvz2:stone";
	public static inline final TERRAIN_STONE_SLAB = "mvz2:stone_slab";
	public static inline final TERRAIN_AIR = "mvz2:air";

	// Exact Unity Constants
	public static inline final STATUE_MIN_COLUMN = 5;
	public static inline final SPAWNER_MIN_COLUMN = 5;
	public static inline final PARATROOP_MIN_COLUMN = 5;
	public static inline final SKY_OFFSET_SPEED_NORMAL = 1.0;
	public static inline final SKY_OFFSET_SPEED_FAST = 10.0;
	public static inline final SKY_OFFSET_ACCELERATION = 0.1;
	public static inline final PALACE_LOCK_DIVISION = 3;
	public static inline final PALACE_LOCK_TICKS = 450;
	public static inline final MOUNTAIN_WATER_FLOW_X = 10.0;

	static final SPAWNER_ENEMIES:Array<String> = [
		"mvz2:zombie",
		"mvz2:leather_capped_zombie",
		"mvz2:iron_helmetted_zombie"
	];

	static final AREA_SPECS:Map<String, AreaSpec> = buildSpecs();

	static function buildSpecs():Map<String, AreaSpec> {
		var m = new Map<String, AreaSpec>();
		m.set(AREA_DAY, {
			id: AREA_DAY, lanes: 5, columns: 9, leftX: 260, bottomZ: 80, gridWidth: 80, gridHeight: 80, enemySpawnX: 1080,
			isDay: true, hasWater: false, hasAir: false, cartId: "mvz2:minecart", musicId: "day", starshardStyle: "default"
		});
		m.set(AREA_HALLOWEEN, {
			id: AREA_HALLOWEEN, lanes: 5, columns: 9, leftX: 260, bottomZ: 80, gridWidth: 80, gridHeight: 80, enemySpawnX: 1080,
			isDay: false, hasWater: false, hasAir: false, cartId: "mvz2:pumpkin_carriage", musicId: "halloween", starshardStyle: "halloween"
		});
		m.set(AREA_DREAM, {
			id: AREA_DREAM, lanes: 6, columns: 9, leftX: 260, bottomZ: 40, gridWidth: 80, gridHeight: 80, enemySpawnX: 1080,
			isDay: true, hasWater: true, hasAir: false, cartId: "mvz2:nyan_cat", musicId: "dream_level", starshardStyle: "dream"
		});
		m.set(AREA_NIGHTMARE, {
			id: AREA_NIGHTMARE, lanes: 6, columns: 9, leftX: 260, bottomZ: 40, gridWidth: 80, gridHeight: 80, enemySpawnX: 1080,
			isDay: false, hasWater: true, hasAir: false, cartId: "mvz2:nyan_cat", musicId: "nightmare_level", starshardStyle: "dream"
		});
		m.set(AREA_CASTLE, {
			id: AREA_CASTLE, lanes: 5, columns: 9, leftX: 260, bottomZ: 40, gridWidth: 80, gridHeight: 80, enemySpawnX: 1080,
			isDay: false, hasWater: false, hasAir: false, cartId: "mvz2:bowl_chariot", musicId: "castle_level", starshardStyle: "castle"
		});
		m.set(AREA_MAUSOLEUM, {
			id: AREA_MAUSOLEUM, lanes: 4, columns: 9, leftX: 260, bottomZ: 120, gridWidth: 80, gridHeight: 80, enemySpawnX: 1080,
			isDay: false, hasWater: false, hasAir: false, cartId: "mvz2:ballista", musicId: "mausoleum_level", starshardStyle: "mausoleum"
		});
		m.set(AREA_MAUSOLEUM_MINIGAME, {
			id: AREA_MAUSOLEUM_MINIGAME, lanes: 5, columns: 9, leftX: 260, bottomZ: 80, gridWidth: 80, gridHeight: 80, enemySpawnX: 1080,
			isDay: false, hasWater: false, hasAir: false, cartId: "mvz2:ballista", musicId: "mausoleum_level", starshardStyle: "mausoleum"
		});
		m.set(AREA_SHIP, {
			id: AREA_SHIP, lanes: 5, columns: 9, leftX: 260, bottomZ: 80, gridWidth: 80, gridHeight: 80, enemySpawnX: 1080,
			isDay: true, hasWater: false, hasAir: true, cartId: "mvz2:unzan_fist", musicId: "ship_level", starshardStyle: "ship"
		});
		m.set(AREA_PALACE, {
			id: AREA_PALACE, lanes: 6, columns: 9, leftX: 260, bottomZ: 40, gridWidth: 80, gridHeight: 80, enemySpawnX: 1080,
			isDay: false, hasWater: false, hasAir: false, cartId: "mvz2:corpse_cart", musicId: "palace_level", starshardStyle: "palace"
		});
		m.set(AREA_MOUNTAIN, {
			id: AREA_MOUNTAIN, lanes: 6, columns: 9, leftX: 260, bottomZ: 40, gridWidth: 80, gridHeight: 80, enemySpawnX: 1080,
			isDay: true, hasWater: true, hasAir: false, cartId: "mvz2:pool_cleaner", musicId: "mountain_level", starshardStyle: "mountain"
		});
		return m;
	}

	public static function normalizeAreaId(areaId:String):String {
		if (areaId == null || areaId.length == 0) return AREA_DAY;
		return areaId.indexOf(":") >= 0 ? areaId : 'mvz2:$areaId';
	}

	public static function getSpec(areaId:String):AreaSpec {
		var key = normalizeAreaId(areaId);
		var spec = AREA_SPECS.get(key);
		return spec != null ? spec : AREA_SPECS.get(AREA_DAY);
	}

	/** Exact 1:1 terrain lookup matching Assets/GameContent/Assets/mvz2/metas/areas.xml */
	public static function getTerrainAt(areaId:String, col:Int, lane:Int):String {
		var id = normalizeAreaId(areaId);
		return switch (id) {
			case AREA_DAY | AREA_HALLOWEEN:
				TERRAIN_GRASS;
			case AREA_DREAM | AREA_NIGHTMARE:
				(lane >= 1 && lane <= 4 && col >= 3 && col <= 6) ? TERRAIN_WATER : TERRAIN_GRASS;
			case AREA_CASTLE:
				(col >= 0 && col <= 4) ? TERRAIN_WOOD_SLOPE : TERRAIN_WOOD;
			case AREA_MAUSOLEUM | AREA_MAUSOLEUM_MINIGAME | AREA_PALACE:
				TERRAIN_STONE;
			case AREA_SHIP:
				if (col <= 1) TERRAIN_WOOD
				else if (col >= 7) TERRAIN_STONE
				else if (lane == 0 || lane == 4) TERRAIN_AIR
				else TERRAIN_STONE_SLAB;
			case AREA_MOUNTAIN:
				(lane >= 1 && lane <= 4) ? TERRAIN_WATER : TERRAIN_GRASS;
			default:
				TERRAIN_GRASS;
		};
	}

	public static function isWaterTerrain(areaId:String, col:Int, lane:Int):Bool {
		return getTerrainAt(areaId, col, lane) == TERRAIN_WATER;
	}

	public static function isAirTerrain(areaId:String, col:Int, lane:Int):Bool {
		return getTerrainAt(areaId, col, lane) == TERRAIN_AIR;
	}

	static inline function lerp(a:Float, b:Float, t:Float):Float {
		var c = t < 0.0 ? 0.0 : (t > 1.0 ? 1.0 : t);
		return a + (b - a) * c;
	}

	/**
	 * Exact 1:1 GetGroundY(areaId, x, z, tick) matching Halloween.cs, Dream.cs, Castle.cs, Mountain.cs!
	 */
	public static function getGroundY(areaId:String, x:Float, z:Float, tick:Int):Float {
		var id = normalizeAreaId(areaId);
		return switch (id) {
			case AREA_HALLOWEEN:
				// Exact Halloween.cs 3-step left stairs
				if (x > 185.0) 0.0
				else if (x > 175.0) lerp(0.0, 48.0, (185.0 - x) / 10.0)
				else if (x > 140.0) 48.0
				else if (x > 130.0) lerp(48.0, 96.0, (140.0 - x) / 10.0)
				else if (x > 95.0) 96.0
				else if (x > 85.0) lerp(96.0, 144.0, (95.0 - x) / 10.0)
				else 144.0;

			case AREA_CASTLE:
				// Exact Castle.cs sloped elevation (80 -> 0 across x=260..660, 0 -> 80 across x=1060..1460)
				if (x < 660.0) lerp(80.0, 0.0, (x - 260.0) / 400.0)
				else if (x > 1060.0) lerp(0.0, 80.0, (x - 1060.0) / 400.0)
				else 0.0;

			case AREA_DREAM | AREA_NIGHTMARE | AREA_MOUNTAIN:
				var spec = getSpec(id);
				var col = Math.floor((x - spec.leftX) / spec.gridWidth);
				var topZ = spec.bottomZ + spec.lanes * spec.gridHeight;
				var lane = Math.floor((topZ - z) / spec.gridHeight);
				var inWater = if (col >= 0 && col < spec.columns && lane >= 0 && lane < spec.lanes) {
					isWaterTerrain(id, col, lane);
				} else if (id == AREA_MOUNTAIN && lane >= 1 && lane <= 4 && (col <= 9 || col >= 13)) {
					true;
				} else {
					false;
				};
				if (inWater) {
					var poolWave = (tick * 0.01) % 1.0;
					-1.0 + Math.sin(((x + z) * 0.01 + poolWave) * 4.0 * Math.PI);
				} else {
					0.0;
				}

			default:
				0.0;
		};
	}

	/**
	 * Initializes area carts, miners, waterfalls, and starting statues/spawners for any of the 7 chapters + Day!
	 */
	public static function setupArea(level:LevelEngine, areaId:String, initialObstacleCount:Int = 0, isNightmare:Bool = false, noCarts:Bool = false):AreaRuntimeState {
		var id = normalizeAreaId(areaId);
		var spec = getSpec(id);
		var state = new AreaRuntimeState(id);
		state.initialObstacleCount = initialObstacleCount;
		state.nightmareMode = isNightmare || (id == AREA_NIGHTMARE);

		// Spawn area-specific carts if missing & allowed
		if (!noCarts) {
			var cartId = level.getEntityDefinition(spec.cartId) != null ? spec.cartId : "mvz2:minecart";
			for (lane in 0...level.maxLaneCount) {
				var exists = false;
				for (e in level.entities) {
					if (!e.removed && !e.isDead && e.type == EntityTypes.CART && e.getLane() == lane) {
						exists = true;
						break;
					}
				}
				if (!exists && level.getEntityDefinition(cartId) != null) {
					level.spawn(cartId, new Vec3(level.gridLeftX - 42.0, 0, level.getEntityLaneZ(lane)));
				}
			}
		}

		switch (id) {
			case AREA_DAY:
				ensureEntityAt(level, "mvz2:miner", new Vec3(600, 0, 60));

			case AREA_HALLOWEEN:
				if (initialObstacleCount > 0) {
					spawnStatues(level, initialObstacleCount);
				}

			case AREA_DREAM | AREA_NIGHTMARE:
				ensureEntityAt(level, "mvz2:miner", new Vec3(600, 0, 40));

			case AREA_MAUSOLEUM | AREA_MAUSOLEUM_MINIGAME:
				if (initialObstacleCount > 0) {
					spawnSpawners(level, initialObstacleCount);
				}

			case AREA_SHIP:
				state.skyOffsetSpeed = SKY_OFFSET_SPEED_NORMAL;

			case AREA_MOUNTAIN:
				state.waterFlowVelocityX = MOUNTAIN_WATER_FLOW_X;
				ensureEntityAt(level, "mvz2:miner", new Vec3(600, 0, 40));
				ensureEntityAt(level, "mvz2:waterfall", new Vec3(100, 0, 120));

			default:
		}

		return state;
	}

	static function ensureEntityAt(level:LevelEngine, entityId:String, pos:Vec3):Void {
		if (level.getEntityDefinition(entityId) == null) return;
		for (e in level.entities) {
			if (!e.removed && e.definition.id.full == entityId) return;
		}
		level.spawn(entityId, pos);
	}

	/** Per-tick update for area animations, sky speed, tainted sun, Palace locks, and Mountain flood slides. */
	public static function updateArea(level:LevelEngine, state:AreaRuntimeState, duringHugeWave:Bool = false):Void {
		if (state == null || level.paused || level.state != Playing) return;

		// Pool wave animation (Dream & Mountain)
		if (state.areaId == AREA_DREAM || state.areaId == AREA_NIGHTMARE || state.areaId == AREA_MOUNTAIN) {
			state.poolWave = (state.poolWave + 0.01) % 1.0;
		}

		// Dream TaintedSun countdown
		if (state.taintedSunTicks > 0) {
			state.taintedSunTicks--;
		}

		// Ship cloud scroll acceleration (1.0 normal -> 10.0 huge wave)
		if (state.areaId == AREA_SHIP) {
			var target = duringHugeWave ? SKY_OFFSET_SPEED_FAST : SKY_OFFSET_SPEED_NORMAL;
			var accel = (target - state.skyOffsetSpeed) * SKY_OFFSET_ACCELERATION;
			if (Math.abs(target - state.skyOffsetSpeed) <= Math.abs(accel) + 0.01) {
				state.skyOffsetSpeed = target;
			} else {
				state.skyOffsetSpeed += accel;
			}
		}

		// Palace BlueprintLock timers
		if (state.areaId == AREA_PALACE) {
			for (idx => rem in state.lockedSeedPackTicks) {
				if (rem <= 1) {
					state.lockedSeedPackTicks.remove(idx);
				} else {
					state.lockedSeedPackTicks.set(idx, rem - 1);
					if (idx >= 0 && idx < level.seedPacks.length && level.seedPacks[idx].rechargeTicks < rem) {
						level.seedPacks[idx].rechargeTicks = rem;
					}
				}
			}
		}

		// Mountain Flood smooth slide
		if (state.floodSlides.length > 0) {
			var i = state.floodSlides.length - 1;
			while (i >= 0) {
				var s = state.floodSlides[i];
				if (s.entity.removed || s.entity.isDead) {
					state.floodSlides.splice(i, 1);
				} else {
					var dx = s.targetX - s.entity.position.x;
					if (Math.abs(dx) <= 1.5) {
						s.entity.position.x = s.targetX;
						state.floodSlides.splice(i, 1);
					} else {
						s.entity.position.x += dx * 0.1;
					}
				}
				i--;
			}
		}
	}

	/** Dispatches authentic 1:1 PostHugeWaveEvent across all 7 chapter areas! */
	public static function onHugeWave(level:LevelEngine, state:AreaRuntimeState):Void {
		if (state == null) return;
		switch (state.areaId) {
			case AREA_HALLOWEEN:
				if (state.initialObstacleCount > 0) {
					spawnStatues(level, 2);
				}

			case AREA_DREAM | AREA_NIGHTMARE:
				// Exact Dream.cs: TaintedSunBuff + reverse_vampire + confuse!
				state.taintedSunTicks = 300;
				level.playSound("reverse_vampire");
				level.playSound("confuse");

			case AREA_CASTLE:
				// Exact Castle.cs: spawn ReverseSatellite at enemySpawnX, middle lane!
				var x = level.area != null ? level.area.enemySpawnX : 1080.0;
				var midLane = Std.int(Math.floor(level.maxLaneCount / 2));
				var z = level.getEntityLaneZ(midLane);
				var y = getGroundY(AREA_CASTLE, x, z, level.tickCount);
				if (level.getEntityDefinition("mvz2:reverse_satellite") != null) {
					level.spawn("mvz2:reverse_satellite", new Vec3(x, y, z));
				}

			case AREA_MAUSOLEUM | AREA_MAUSOLEUM_MINIGAME:
				if (state.initialObstacleCount > 0) {
					spawnSpawners(level, 2);
				}

			case AREA_SHIP:
				// Exact Ship.cs: 3 Paratroop zombies descending from y=600 with umbrella_shield + wind SFX!
				spawnParatroops(level, 3);

			case AREA_PALACE:
				// Exact Palace.cs: lock seedPacks.length / 3 random unlocked blueprints + locked SFX!
				lockRandomBlueprints(level, state);

			case AREA_MOUNTAIN:
				// Exact Mountain.cs: Flood! Push carrier-layer chains rightward on water lanes 1..4!
				triggerMountainFlood(level, state);

			default:
		}
	}

	/** Dispatches authentic 1:1 PostFinalWaveEvent (Halloween Gargoyle Statue revival!). */
	public static function onFinalWave(level:LevelEngine, state:AreaRuntimeState):Void {
		if (state == null) return;
		if (state.areaId == AREA_HALLOWEEN) {
			reviveStatues(level);
		}
	}

	// ---- Area-Specific Mechanics Helpers ----

	/** Exact Halloween.SpawnStatues: weighted columns 5..8 */
	public static function spawnStatues(level:LevelEngine, count:Int):Int {
		if (count <= 0) return 0;
		var def = level.getEntityDefinition("mvz2:gargoyle_statue");
		if (def == null) return 0;
		var grids = pickWeightedObstacleGrids(level, STATUE_MIN_COLUMN, count);
		var spawned = 0;
		for (g in grids) {
			var pos = level.getEntityGridPosition(g.column, g.lane);
			var s = level.spawn("mvz2:gargoyle_statue", pos);
			if (s != null) {
				g.setEntity(s);
				spawned++;
			}
		}
		return spawned;
	}

	/** Exact Halloween.ReviveStatues: transforms Gargoyle Statues into Gargoyles w/ thunder_bolt VFX! */
	public static function reviveStatues(level:LevelEngine):Int {
		var revived = 0;
		var hasGargoyle = level.getEntityDefinition("mvz2:gargoyle") != null;
		var statues = level.findEntities(e -> !e.isDead && e.definition.id.full == "mvz2:gargoyle_statue");
		for (statue in statues) {
			if (hasGargoyle) {
				var g = level.spawn("mvz2:gargoyle", statue.position.clone(), statue);
				if (g != null) {
					var ratio = statue.maxHealth > 0 ? (statue.health / statue.maxHealth) : 1.0;
					g.health = g.maxHealth * ratio;
				}
			}
			level.spawnVfx("thunder_bolt", statue.position.x, 0, statue.position.z, 0xFF00FF, 1);
			statue.takeDamage(new DamageInput(1000000.0, DamageEffects.IGNORE_ARMOR | DamageEffects.MUTE, null));
			statue.remove();
			revived++;
		}
		if (revived > 0) {
			level.thunderTicks = 30;
			level.playSound("thunder" + level.rng.nextInt(1, 4));
		}
		return revived;
	}

	/** Exact Mausoleum.SpawnSpawners: weighted columns 5..8, assigns zombie/leather/iron enemy */
	public static function spawnSpawners(level:LevelEngine, count:Int):Int {
		if (count <= 0) return 0;
		var def = level.getEntityDefinition("mvz2:monster_spawner");
		if (def == null) return 0;
		var grids = pickWeightedObstacleGrids(level, SPAWNER_MIN_COLUMN, count);
		var spawned = 0;
		for (g in grids) {
			var pos = level.getEntityGridPosition(g.column, g.lane);
			var sp = level.spawn("mvz2:monster_spawner", pos);
			if (sp != null) {
				g.setEntity(sp);
				var enemyId = SPAWNER_ENEMIES[level.rng.nextInt(0, SPAWNER_ENEMIES.length)];
				sp.setField("entityToSpawn", enemyId);
				level.spawnVfx("evoke", pos.x, 24, pos.z, 0xFF6622, 36);
				level.playSound("odd");
				spawned++;
			}
		}
		return spawned;
	}

	/** Exact Ship.SpawnParatroops: 3 zombies dropping from y=600 onto weighted cols 5..8 */
	public static function spawnParatroops(level:LevelEngine, count:Int):Int {
		var valid:Array<LawnGrid> = [];
		var weights:Array<Float> = [];
		for (col in PARATROOP_MIN_COLUMN...level.maxColumnCount) {
			for (lane in 0...level.maxLaneCount) {
				var g = level.getGrid(col, lane);
				if (g != null) {
					valid.push(g);
					weights.push(col - PARATROOP_MIN_COLUMN + 1.0);
				}
			}
		}
		var n = Std.int(Math.min(count, valid.length));
		if (n <= 0) return 0;

		var spawned = 0;
		for (_ in 0...n) {
			var picked = level.rng.weightedPick(valid, weights);
			if (picked == null) break;
			var idx = valid.indexOf(picked);
			if (idx >= 0) {
				valid.splice(idx, 1);
				weights.splice(idx, 1);
			}
			var eid = SPAWNER_ENEMIES[level.rng.nextInt(0, SPAWNER_ENEMIES.length)];
			if (level.getEntityDefinition(eid) == null) eid = "mvz2:zombie";
			var pos = level.getEntityGridPosition(picked.column, picked.lane);
			pos.y = 600.0;
			var e = level.spawn(eid, pos);
			if (e != null) {
				e.setField("paratroop", true);
				e.setField("umbrellaShield", true);
				spawned++;
			}
		}
		if (spawned > 0) level.playSound("wind");
		return spawned;
	}

	/** Exact Palace.PostHugeWaveEvent: locks seedPacks.length / 3 random unlocked blueprints! */
	public static function lockRandomBlueprints(level:LevelEngine, state:AreaRuntimeState):Int {
		var count = Std.int(Math.floor(level.seedPacks.length / PALACE_LOCK_DIVISION));
		if (count <= 0) return 0;
		var unlocked:Array<Int> = [];
		for (i in 0...level.seedPacks.length) {
			if (!state.isSeedPackLocked(i)) unlocked.push(i);
		}
		if (unlocked.length == 0) return 0;
		var toLock = Std.int(Math.min(count, unlocked.length));
		for (_ in 0...toLock) {
			var pickIdx = level.rng.nextInt(0, unlocked.length);
			var slot = unlocked[pickIdx];
			unlocked.splice(pickIdx, 1);
			state.lockedSeedPackTicks.set(slot, PALACE_LOCK_TICKS);
			level.seedPacks[slot].rechargeTicks = Std.int(Math.max(level.seedPacks[slot].rechargeTicks, PALACE_LOCK_TICKS));
		}
		level.playSound("locked");
		return toLock;
	}

	/** Exact Mountain.PostHugeWaveEvent + PushWaterLane: pushes carrier chains rightward along water lanes! */
	public static function triggerMountainFlood(level:LevelEngine, state:AreaRuntimeState):Int {
		level.playSound("flood");
		var movedTotal = 0;
		for (lane in 0...level.maxLaneCount) {
			if (!isWaterTerrain(state.areaId, 0, lane)) continue;
			movedTotal += pushWaterLane(level, state, lane);
		}
		return movedTotal;
	}

	public static function pushWaterLane(level:LevelEngine, state:AreaRuntimeState, lane:Int):Int {
		var startCol = -1;
		for (col in 0...level.maxColumnCount) {
			var grid = level.getGrid(col, lane);
			if (grid == null || !isWaterTerrain(state.areaId, col, lane)) continue;
			if (grid.getEntity("mvz2:carrier") != null || grid.getMainEntity() != null) {
				startCol = col;
				break;
			}
		}
		if (startCol < 0) return 0;

		// Collect contiguous push chain starting from startCol; abort lane if any entity is anchored!
		var chain:Array<{entity:Entity, col:Int}> = [];
		for (col in startCol...level.maxColumnCount) {
			var grid = level.getGrid(col, lane);
			if (grid == null) break;
			var foundAny = false;
			for (_layer => ent in grid.layers) {
				if (ent == null || ent.removed || ent.isDead) continue;
				if (ent.properties.getBool("mvz2:water_displacement_immune", false)) continue;
				if (ent.properties.getBool("mvz2:anchored_contraption", false)) return 0; // Anchored blocks entire flood chain!
				var already = false;
				for (c in chain) if (c.entity == ent) { already = true; break; }
				if (!already) {
					chain.push({entity: ent, col: col});
					foundAny = true;
				}
			}
			if (!foundAny) break;
		}

		// Move right-to-left so grid occupancy swaps cleanly without collisions
		chain.sort((a, b) -> b.col - a.col);
		var moved = 0;
		for (item in chain) {
			var ent = item.entity;
			var oldGrid = level.getGrid(item.col, lane);
			if (oldGrid != null) oldGrid.clearEntity(ent);
			var nextCol = item.col + 1;
			if (nextCol >= level.maxColumnCount) {
				ent.takeDamage(new DamageInput(1000000.0, DamageEffects.IGNORE_ARMOR | DamageEffects.MUTE, null));
				ent.remove();
			} else {
				var nextGrid = level.getGrid(nextCol, lane);
				if (nextGrid != null) {
					nextGrid.setEntity(ent);
					state.floodSlides.push({entity: ent, targetX: level.getEntityColumnX(nextCol)});
				}
			}
			moved++;
		}
		return moved;
	}

	/** Exact Mountain.DropGiantStones: drops giant_stone blocks from y=600 onto random tiles in rect */
	public static function dropGiantStones(level:LevelEngine, colMin:Int, colMax:Int, laneMin:Int, laneMax:Int, count:Int):Int {
		level.playSound("rock_crumble");
		level.screenShake(3, 30);
		if (level.getEntityDefinition("mvz2:giant_stone") == null) return 0;
		var candidates:Array<LawnGrid> = [];
		for (l in laneMin...(laneMax + 1)) {
			for (c in colMin...(colMax + 1)) {
				var g = level.getGrid(c, l);
				if (g != null && g.getMainEntity() == null) candidates.push(g);
			}
		}
		var n = Std.int(Math.min(count, candidates.length));
		var dropped = 0;
		for (_ in 0...n) {
			var idx = level.rng.nextInt(0, candidates.length);
			var g = candidates[idx];
			candidates.splice(idx, 1);
			var pos = level.getEntityGridPosition(g.column, g.lane);
			pos.y = 600.0;
			var st = level.spawn("mvz2:giant_stone", pos);
			if (st != null) {
				st.setField("falling", true);
				dropped++;
			}
		}
		return dropped;
	}

	static function pickWeightedObstacleGrids(level:LevelEngine, minCol:Int, count:Int):Array<LawnGrid> {
		var valid:Array<LawnGrid> = [];
		var weights:Array<Float> = [];
		for (col in minCol...level.maxColumnCount) {
			for (lane in 0...level.maxLaneCount) {
				var g = level.getGrid(col, lane);
				if (g != null && g.getMainEntity() == null) {
					valid.push(g);
					weights.push(col - minCol + 1.0);
				}
			}
		}
		var out:Array<LawnGrid> = [];
		var n = Std.int(Math.min(count, valid.length));
		for (_ in 0...n) {
			var picked = level.rng.weightedPick(valid, weights);
			if (picked == null) break;
			out.push(picked);
			var idx = valid.indexOf(picked);
			if (idx >= 0) {
				valid.splice(idx, 1);
				weights.splice(idx, 1);
			}
		}
		return out;
	}
}
