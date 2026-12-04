package mvz2.vanilla.stages;

import mvz2.vanilla.chapters.ArtifactsAndCurses.DifficultyRules;
import pvzengine.level.Entity;
import pvzengine.level.EntityTypes;
import pvzengine.level.LevelEngine;
import pvzengine.tools.FrameTimer;
import pvzengine.tools.Rng;
import pvzengine.tools.Vec3;

typedef IZombieStageSpec = {
	stageId:String,
	name:String,
	startEnergy:Int,
	maxRounds:Int, // 0 = endless streak!
	layouts:Array<String>
};

typedef IZombieLayoutSpec = {
	id:String,
	columns:Int,
	blueprints:Array<String>
};

typedef LaneObserver = {
	lane:Int,
	x:Float,
	z:Float,
	passed:Bool
};

/**
 * Grid builder matching Unity MVZ2Logic.IZombie.IZombieMap (Insert, FillColumn, FillLane, RandomFill*).
 */
class IZombieMap {
	public final columns:Int;
	public final lanes:Int;
	final cells:Array<Array<String>>;

	public function new(columns:Int, lanes:Int) {
		this.columns = columns;
		this.lanes = lanes;
		cells = [for (_ in 0...(columns * lanes)) []];
	}

	inline function idx(col:Int, lane:Int):Int return lane * columns + col;

	public function inBounds(col:Int, lane:Int):Bool {
		return col >= 0 && col < columns && lane >= 0 && lane < lanes;
	}

	public function insert(col:Int, lane:Int, entityId:String):Void {
		if (!inBounds(col, lane)) return;
		cells[idx(col, lane)].push(entityId);
	}

	public function isEmpty(col:Int, lane:Int):Bool {
		return inBounds(col, lane) && cells[idx(col, lane)].length == 0;
	}

	public function fillColumn(col:Int, entityId:String):Void {
		for (lane in 0...lanes) insert(col, lane, entityId);
	}

	public function fillLane(lane:Int, entityId:String):Void {
		for (col in 0...columns) if (isEmpty(col, lane)) insert(col, lane, entityId);
	}

	public function randomFill(entityId:String, count:Int, rng:Rng):Void {
		var empty:Array<{c:Int, l:Int}> = [];
		for (l in 0...lanes) for (c in 0...columns) if (isEmpty(c, l)) empty.push({c: c, l: l});
		var n = Std.int(Math.min(count, empty.length));
		for (_ in 0...n) {
			var pick = rng.nextInt(0, empty.length);
			var cell = empty[pick];
			empty.splice(pick, 1);
			insert(cell.c, cell.l, entityId);
		}
	}

	public function randomFillAtColumn(col:Int, entityId:String, count:Int, rng:Rng):Void {
		var empty:Array<Int> = [];
		for (l in 0...lanes) if (isEmpty(col, l)) empty.push(l);
		var n = Std.int(Math.min(count, empty.length));
		for (_ in 0...n) {
			var pick = rng.nextInt(0, empty.length);
			var lane = empty[pick];
			empty.splice(pick, 1);
			insert(col, lane, entityId);
		}
	}

	public function randomFillAtLane(lane:Int, entityId:String, count:Int, rng:Rng):Void {
		var empty:Array<Int> = [];
		for (c in 0...columns) if (isEmpty(c, lane)) empty.push(c);
		var n = Std.int(Math.min(count, empty.length));
		for (_ in 0...n) {
			var pick = rng.nextInt(0, empty.length);
			var col = empty[pick];
			empty.splice(pick, 1);
			insert(col, lane, entityId);
		}
	}

	public function getCell(col:Int, lane:Int):Array<String> {
		return inBounds(col, lane) ? cells[idx(col, lane)] : [];
	}
}

/**
 * Complete 1:1 I-Zombie Puzzle Engine covering `mausoleum_6` (3 rounds) + ALL 15 `puzzle_*` stages
 * (13 handcrafted puzzles + `puzzle_i_zombie_endless` + `puzzle_i_zombie_endless_2` + `i_zombie_debug`)!
 * Matches Unity IZombieBehaviour.cs, Mausoleum6Behaviour.cs, IZombiePuzzleBehaviour.cs, and all 16 Layout classes.
 */
class IZombieRunner {
	public static inline final STATE_NORMAL = 0;
	public static inline final STATE_NEXT_ROUND = 1;
	public static inline final STATE_FINISHED = 2;
	public static inline final ROUND_COOLDOWN = 150;
	public static inline final GAME_OVER_DELAY_MAX = 15;

	public static final STAGE_SPECS:Array<IZombieStageSpec> = [
		{stageId: "mvz2:mausoleum_6", name: "梦殿大祀庙 4-6", startEnergy: 150, maxRounds: 3, layouts: ["dispenser_punchton4", "high_and_low4", "red_alert5"]},
		{stageId: "mvz2:puzzle_i_zombie", name: "我是僵尸", startEnergy: 150, maxRounds: 1, layouts: ["puzzle_i_zombie"]},
		{stageId: "mvz2:puzzle_i_skeleton", name: "我是骷髅", startEnergy: 150, maxRounds: 1, layouts: ["puzzle_i_skeleton"]},
		{stageId: "mvz2:puzzle_can_you_pass_it", name: "你能穿过它吗？", startEnergy: 150, maxRounds: 1, layouts: ["puzzle_can_you_pass_it"]},
		{stageId: "mvz2:puzzle_absolute_defense", name: "绝对防御", startEnergy: 150, maxRounds: 1, layouts: ["puzzle_absolute_defense"]},
		{stageId: "mvz2:puzzle_dead_balloon", name: "死亡热气球", startEnergy: 150, maxRounds: 1, layouts: ["puzzle_dead_balloon"]},
		{stageId: "mvz2:puzzle_unbreakable", name: "牢不可破", startEnergy: 150, maxRounds: 1, layouts: ["puzzle_unbreakable"]},
		{stageId: "mvz2:puzzle_mineclear", name: "扫雷", startEnergy: 150, maxRounds: 1, layouts: ["puzzle_mineclear"]},
		{stageId: "mvz2:puzzle_fire_in_the_hole", name: "火在洞里", startEnergy: 150, maxRounds: 1, layouts: ["puzzle_fire_in_the_hole"]},
		{stageId: "mvz2:puzzle_all_your_observes_are_belong_to_us", name: "你们的侦测所有是被属于我们", startEnergy: 150, maxRounds: 1, layouts: ["puzzle_all_your_observes_are_belong_to_us"]},
		{stageId: "mvz2:puzzle_i_zombie_endless", name: "我是僵尸无尽", startEnergy: 150, maxRounds: 0, layouts: ["dispenser_punchton4", "high_and_low4", "red_alert5", "puzzle_i_zombie", "puzzle_i_skeleton", "puzzle_can_you_pass_it", "puzzle_absolute_defense"]},
		{stageId: "mvz2:puzzle_among_us", name: "在我们之中", startEnergy: 150, maxRounds: 1, layouts: ["puzzle_among_us"]},
		{stageId: "mvz2:puzzle_im_in_charge_now", name: "轮到我上场了", startEnergy: 150, maxRounds: 1, layouts: ["puzzle_im_in_charge_now"]},
		{stageId: "mvz2:puzzle_break_apart", name: "四分五裂", startEnergy: 150, maxRounds: 1, layouts: ["puzzle_break_apart"]},
		{stageId: "mvz2:puzzle_catzomware", name: "僵尸猫病毒", startEnergy: 150, maxRounds: 1, layouts: ["puzzle_catzomware"]},
		{stageId: "mvz2:puzzle_i_zombie_endless_2", name: "我是僵尸无尽2", startEnergy: 150, maxRounds: 0, layouts: ["puzzle_among_us", "puzzle_im_in_charge_now", "puzzle_break_apart", "puzzle_catzomware", "puzzle_fire_in_the_hole", "puzzle_unbreakable", "puzzle_mineclear"]},
		{stageId: "mvz2:i_zombie_debug", name: "测试关卡", startEnergy: 9990, maxRounds: 1, layouts: ["i_zombie_debug"]}
	];

	static final LAYOUTS:Map<String, IZombieLayoutSpec> = buildLayouts();

	static function buildLayouts():Map<String, IZombieLayoutSpec> {
		var m = new Map<String, IZombieLayoutSpec>();
		m.set("dispenser_punchton4", {id: "dispenser_punchton4", columns: 4, blueprints: ["mvz2:zombie", "mvz2:gargoyle", "mvz2:iron_helmetted_zombie"]});
		m.set("high_and_low4", {id: "high_and_low4", columns: 4, blueprints: ["mvz2:zombie", "mvz2:leather_capped_zombie", "mvz2:ghast", "mvz2:cave_spider"]});
		m.set("red_alert5", {id: "red_alert5", columns: 5, blueprints: ["mvz2:zombie", "mvz2:leather_capped_zombie", "mvz2:mesmerizer", "mvz2:berserker", "mvz2:dullahan"]});
		m.set("puzzle_i_zombie", {id: "puzzle_i_zombie", columns: 4, blueprints: ["mvz2:zombie", "mvz2:leather_capped_zombie", "mvz2:iron_helmetted_zombie", "mvz2:flag_zombie"]});
		m.set("puzzle_i_skeleton", {id: "puzzle_i_skeleton", columns: 4, blueprints: ["mvz2:skeleton", "mvz2:ghost", "mvz2:necromancer", "mvz2:dullahan"]});
		m.set("puzzle_can_you_pass_it", {id: "puzzle_can_you_pass_it", columns: 4, blueprints: ["mvz2:zombie", "mvz2:iron_helmetted_zombie", "mvz2:wicked_hermit_zombie"]});
		m.set("puzzle_absolute_defense", {id: "puzzle_absolute_defense", columns: 4, blueprints: ["mvz2:zombie", "mvz2:mummy", "mvz2:iron_helmetted_zombie", "mvz2:cave_spider"]});
		m.set("puzzle_dead_balloon", {id: "puzzle_dead_balloon", columns: 4, blueprints: ["mvz2:zombie", "mvz2:leather_capped_zombie", "mvz2:ghast"]});
		m.set("puzzle_unbreakable", {id: "puzzle_unbreakable", columns: 5, blueprints: ["mvz2:zombie", "mvz2:gargoyle", "mvz2:dullahan", "mvz2:hell_chariot"]});
		m.set("puzzle_mineclear", {id: "puzzle_mineclear", columns: 5, blueprints: ["mvz2:imp", "mvz2:ghost", "mvz2:emperor_zombie", "mvz2:necromancer"]});
		m.set("puzzle_fire_in_the_hole", {id: "puzzle_fire_in_the_hole", columns: 5, blueprints: ["mvz2:imp", "mvz2:leather_capped_zombie", "mvz2:reflective_barrier_zombie", "mvz2:wicked_hermit_zombie"]});
		m.set("puzzle_all_your_observes_are_belong_to_us", {id: "puzzle_all_your_observes_are_belong_to_us", columns: 6, blueprints: ["mvz2:imp", "mvz2:leather_capped_zombie", "mvz2:ghost", "mvz2:reflective_barrier_zombie", "mvz2:iron_helmetted_zombie", "mvz2:skeleton_warrior", "mvz2:wicked_hermit_zombie"]});
		m.set("puzzle_among_us", {id: "puzzle_among_us", columns: 5, blueprints: ["mvz2:imp", "mvz2:leather_capped_zombie", "mvz2:undead_flying_object", "mvz2:iron_helmetted_zombie"]});
		m.set("puzzle_im_in_charge_now", {id: "puzzle_im_in_charge_now", columns: 5, blueprints: ["mvz2:imp", "mvz2:zombie_cloud", "mvz2:iron_helmetted_zombie", "mvz2:cannoneer_zombie", "mvz2:pop_captain"]});
		m.set("puzzle_break_apart", {id: "puzzle_break_apart", columns: 5, blueprints: ["mvz2:imp", "mvz2:leather_capped_zombie", "mvz2:skeleton_statue", "mvz2:shadow_cell"]});
		m.set("puzzle_catzomware", {id: "puzzle_catzomware", columns: 5, blueprints: ["mvz2:imp", "mvz2:leather_capped_zombie", "mvz2:hacker", "mvz2:zombie_cat"]});
		m.set("i_zombie_debug", {id: "i_zombie_debug", columns: 4, blueprints: ["mvz2:imp", "mvz2:zombie", "mvz2:leather_capped_zombie"]});
		return m;
	}

	public var activeSpec:Null<IZombieStageSpec> = null;
	public var currentLayoutId:String = "";
	public var currentRound:Int = 0;
	public var redlineColumn:Int = 4;
	public var redlineX:Float = 580.0;
	public var waveState:Int = STATE_NORMAL;
	public var difficultyId:String = DifficultyRules.NORMAL;
	public var gameOverDelay:Int = 0;
	public var bonusMoneyEarned:Int = 0;
	public final roundTimer:FrameTimer = new FrameTimer(ROUND_COOLDOWN);
	public final laneObservers:Array<LaneObserver> = [];
	public final availableZombieBlueprints:Array<String> = [];

	public function new() {}

	public static function isIZombieStage(stageId:String):Bool {
		return getStageSpec(stageId) != null;
	}

	public static function getStageSpec(stageId:String):Null<IZombieStageSpec> {
		if (stageId == null) return null;
		var norm = stageId.indexOf(":") >= 0 ? stageId : 'mvz2:$stageId';
		for (s in STAGE_SPECS) if (s.stageId == norm) return s;
		return null;
	}

	public static function getEnemyBlueprintCost(entityId:String):Int {
		return switch (entityId) {
			case "mvz2:imp": 50;
			case "mvz2:zombie": 50;
			case "mvz2:flag_zombie": 50;
			case "mvz2:leather_capped_zombie": 75;
			case "mvz2:skeleton": 75;
			case "mvz2:ghost": 75;
			case "mvz2:mummy": 100;
			case "mvz2:cave_spider": 100;
			case "mvz2:iron_helmetted_zombie": 125;
			case "mvz2:necromancer": 125;
			case "mvz2:gargoyle": 125;
			case "mvz2:berserker": 125;
			case "mvz2:mesmerizer": 125;
			case "mvz2:ghast": 150;
			case "mvz2:dullahan": 150;
			case "mvz2:wicked_hermit_zombie": 150;
			case "mvz2:reflective_barrier_zombie": 150;
			case "mvz2:skeleton_warrior": 150;
			case "mvz2:hell_chariot": 200;
			case "mvz2:emperor_zombie": 200;
			case "mvz2:undead_flying_object": 150;
			case "mvz2:zombie_cloud": 125;
			case "mvz2:cannoneer_zombie": 175;
			case "mvz2:pop_captain": 200;
			case "mvz2:skeleton_statue": 100;
			case "mvz2:shadow_cell": 125;
			case "mvz2:hacker": 150;
			case "mvz2:zombie_cat": 125;
			default: 75;
		};
	}

	public function start(level:LevelEngine, stageId:String, difficulty:String = DifficultyRules.NORMAL):Bool {
		var spec = getStageSpec(stageId);
		if (spec == null) return false;
		activeSpec = spec;
		difficultyId = DifficultyRules.normalizeId(difficulty);
		currentRound = 0;
		waveState = STATE_NORMAL;
		gameOverDelay = 0;
		bonusMoneyEarned = 0;
		roundTimer.resetTime(ROUND_COOLDOWN);

		// Remove lane carts (no carts in I-Zombie!) & set starting energy
		for (e in level.entities) if (e.type == EntityTypes.CART) e.remove();
		level.energy = spec.startEnergy;
		level.starshards = 0;
		level.maxStarshards = 0;

		loadRound(level, 0);
		return true;
	}

	function pickLayoutForRound(round:Int, rng:Rng):String {
		if (activeSpec == null || activeSpec.layouts.length == 0) return "puzzle_i_zombie";
		if (activeSpec.maxRounds == 0) {
			return activeSpec.layouts[rng.nextInt(0, activeSpec.layouts.length)];
		}
		var idx = round < activeSpec.layouts.length ? round : (activeSpec.layouts.length - 1);
		return activeSpec.layouts[idx];
	}

	function loadRound(level:LevelEngine, round:Int):Void {
		// Clear previous round entities
		for (e in level.entities) e.remove();

		currentLayoutId = pickLayoutForRound(round, level.rng);
		var layout = LAYOUTS.get(currentLayoutId);
		if (layout == null) layout = LAYOUTS.get("puzzle_i_zombie");

		redlineColumn = layout.columns;
		redlineX = level.getColumnX(redlineColumn);

		// Build & populate contraption defense map on cols 0..redlineColumn-1
		var map = new IZombieMap(layout.columns, level.maxLaneCount);
		fillLayout(currentLayoutId, map, level.rng);
		for (lane in 0...map.lanes) {
			for (col in 0...map.columns) {
				var g = level.getGrid(col, lane);
				if (g == null) continue;
				for (cid in map.getCell(col, lane)) {
					var resolved = level.getEntityDefinition(cid) != null ? cid : fallbackContraption(cid);
					var pos = level.getEntityGridPosition(col, lane);
					var plant = level.spawn(resolved, pos);
					if (plant != null) {
						plant.faction = 0;
						g.setEntity(plant);
						// Track furnaces so killing them drops redstone energy!
						if (resolved == "mvz2:furnace") plant.setField("izFurnace", true);
					}
				}
			}
		}

		// Spawn lane observers (brains/goals at far left of each lane)
		laneObservers.resize(0);
		var obsX = level.getColumnX(0) - level.gridWidth * 0.5;
		for (lane in 0...level.maxLaneCount) {
			laneObservers.push({
				lane: lane,
				x: obsX,
				z: level.getEntityLaneZ(lane),
				passed: false
			});
		}

		// Populate player's zombie blueprints
		availableZombieBlueprints.resize(0);
		level.seedPacks.resize(0);
		for (zid in layout.blueprints) {
			var resolved = level.getEntityDefinition(zid) != null ? zid : "mvz2:zombie";
			availableZombieBlueprints.push(resolved);
			var sp = level.addSeedPack(resolved);
			if (sp != null) sp.rechargeTicks = 0;
		}

		waveState = STATE_NORMAL;
		gameOverDelay = 0;
	}

	function fallbackContraption(id:String):String {
		return switch (id) {
			case "mvz2:drivenser" | "mvz2:pistenser" | "mvz2:totenser" | "mvz2:splitenser" | "mvz2:repeatenser" | "mvz2:triplenser" | "mvz2:transfenser" | "mvz2:wooden_dropper" | "mvz2:stone_dropper" | "mvz2:gravelpult" | "mvz2:firework_dispenser":
				"mvz2:dispenser";
			case "mvz2:stone_shield" | "mvz2:dream_crystal" | "mvz2:gravity_pad" | "mvz2:elastic_cloud":
				"mvz2:obsidian";
			case "mvz2:spike_block" | "mvz2:note_block" | "mvz2:tesla_coil" | "mvz2:hellfire" | "mvz2:cursed_candle" | "mvz2:stone_eye" | "mvz2:amethyst_pylon" | "mvz2:beacon":
				"mvz2:punchton";
			case "mvz2:gunpowder_barrel":
				"mvz2:mine_tnt";
			default:
				"mvz2:dispenser";
		};
	}

	/** Places a player zombie blueprint on the right side of the redline (col >= redlineColumn)! */
	public function placeZombieFromBlueprint(level:LevelEngine, blueprintIndex:Int, x:Float, lane:Int):Null<Entity> {
		if (waveState != STATE_NORMAL || level.state != Playing) return null;
		if (blueprintIndex < 0 || blueprintIndex >= availableZombieBlueprints.length) return null;
		if (lane < 0 || lane >= level.maxLaneCount || x < redlineX) {
			level.playSound("buzzer");
			return null;
		}
		var zid = availableZombieBlueprints[blueprintIndex];
		var cost = getEnemyBlueprintCost(zid);
		if (level.energy < cost) {
			level.playSound("buzzer");
			return null;
		}
		var z = level.getEntityLaneZ(lane);
		var zombie = level.spawn(zid, new Vec3(x, 0, z));
		if (zombie != null) {
			zombie.faction = 1; // Hostile to defending contraptions (faction 0)!
			level.addEnergy(-cost);
			level.playSound("grass1");
		}
		return zombie;
	}

	/** Call when a defending Furnace dies: spawns 4 (+1 Easy / -1 Hard) Redstones (100 base energy)! */
	public function onFurnaceDestroyed(level:LevelEngine, furnace:Entity):Void {
		var cfg = DifficultyRules.getConfig(difficultyId);
		var drops = Std.int(Math.max(1, 4 + cfg.iZombieFurnaceRedstoneAdd));
		for (_ in 0...drops) {
			var rs = level.spawn("mvz2:redstone", new Vec3(furnace.position.x, 18, furnace.position.z));
			if (rs != null) {
				rs.velocity.set(level.rng.nextRange(-2.5, 2.5), level.rng.nextRange(4.0, 6.5), 0);
			}
		}
	}

	public function update(level:LevelEngine):Void {
		if (activeSpec == null || level.paused || level.state != Playing) return;

		// Check destroyed furnaces to drop Redstone energy
		for (e in level.entities) {
			if (e.isDead && e.getField("izFurnace") == true && e.getField("izDropped") != true) {
				e.setField("izDropped", true);
				onFurnaceDestroyed(level, e);
			}
		}

		if (waveState == STATE_NORMAL) {
			// Check zombies reaching lane observers on left edge
			for (obs in laneObservers) {
				if (obs.passed) continue;
				for (e in level.entities) {
					if (e.removed || e.isDead || e.type != EntityTypes.ENEMY || e.faction != 1) continue;
					if (e.getLane() == obs.lane && e.position.x <= obs.x + 24.0) {
						obs.passed = true;
						e.remove();
						level.playSound("starshard_use");
						level.spawnVfx("evoke", obs.x, 24, obs.z, 0xFFDD44, 40);
						break;
					}
				}
			}

			// Check if ALL lane observers passed!
			var allPassed = laneObservers.length > 0;
			for (obs in laneObservers) if (!obs.passed) { allPassed = false; break; }

			if (allPassed) {
				currentRound++;
				level.currentWave = currentRound;
				if (currentRound % 3 == 0) {
					var cfg = DifficultyRules.getConfig(difficultyId);
					bonusMoneyEarned += cfg.trophyMoneyFirst;
				}
				if (activeSpec.maxRounds <= 0 || currentRound < activeSpec.maxRounds) {
					waveState = STATE_NEXT_ROUND;
					roundTimer.resetTime(ROUND_COOLDOWN);
					var msg = activeSpec.maxRounds <= 0
						? '连胜第 $currentRound 轮！'
						: '剩余 ${activeSpec.maxRounds - currentRound} 轮！';
					level.showBanner(msg, 120);
				} else {
					waveState = STATE_FINISHED;
					level.playSound("win_music");
					level.state = Victory;
					level.showBanner("STAGE CLEAR!", 300);
				}
				return;
			}

			checkGameOver(level);
		} else if (waveState == STATE_NEXT_ROUND) {
			if (roundTimer.runToExpired()) {
				level.playSound("huge_wave");
				loadRound(level, currentRound);
			}
		}
	}

	function checkGameOver(level:LevelEngine):Void {
		var minCost = 999999;
		for (zid in availableZombieBlueprints) {
			var c = getEnemyBlueprintCost(zid);
			if (c < minCost) minCost = c;
		}
		var cannotAfford = (availableZombieBlueprints.length == 0 || level.energy < minCost);
		if (!cannotAfford) {
			gameOverDelay = 0;
			return;
		}
		for (e in level.entities) {
			if (e.removed) continue;
			if (!e.isDead && e.type == EntityTypes.ENEMY && e.faction == 1) {
				gameOverDelay = 0;
				return;
			}
			if (e.type == EntityTypes.PICKUP && e.properties.getInt("mvz2:energyValue", 0) > 0) {
				gameOverDelay = 0;
				return;
			}
		}
		gameOverDelay++;
		if (gameOverDelay >= GAME_OVER_DELAY_MAX) {
			level.state = GameOver;
			level.playSound("lose_music");
			level.showBanner("所有怪物均已阵亡，能量耗尽！", 300);
		}
	}

	/** Exact 1:1 layout generator for all 16 Unity I-Zombie layout definitions! */
	function fillLayout(layoutId:String, map:IZombieMap, rng:Rng):Void {
		switch (layoutId) {
			case "dispenser_punchton4":
				map.randomFill("mvz2:dispenser", 5, rng);
				map.randomFill("mvz2:furnace", 8, rng);
				map.randomFill("mvz2:silvenser", 4, rng);
				map.randomFill("mvz2:punchton", 3, rng);

			case "high_and_low4":
				map.randomFill("mvz2:furnace", 8, rng);
				map.randomFill("mvz2:pistenser", 3, rng);
				map.randomFill("mvz2:spike_block", 2, rng);
				map.randomFill("mvz2:dispenser", 7, rng);
				map.randomFill("mvz2:gravity_pad", 4, rng);

			case "red_alert5":
				for (l in 0...map.lanes) map.insert(4, l, "mvz2:obsidian");
				map.insert(3, 0, "mvz2:glowstone");
				if (map.lanes > 4) map.insert(3, 4, "mvz2:glowstone");
				map.insert(2, 1, "mvz2:tesla_coil");
				if (map.lanes > 3) map.insert(2, 3, "mvz2:tesla_coil");
				map.randomFill("mvz2:furnace", 8, rng);
				map.randomFill("mvz2:mine_tnt", 4, rng);
				map.randomFill("mvz2:spike_block", 4, rng);

			case "puzzle_i_zombie":
				map.randomFill("mvz2:silvenser", 2, rng);
				map.randomFill("mvz2:dispenser", 7, rng);
				map.randomFill("mvz2:mine_tnt", 3, rng);
				map.randomFill("mvz2:furnace", 8, rng);

			case "puzzle_i_skeleton":
				map.insert(3, 2, "mvz2:glowstone");
				map.randomFillAtLane(2, "mvz2:tesla_coil", 1, rng);
				map.randomFillAtLane(2, "mvz2:furnace", 2, rng);
				map.randomFill("mvz2:soul_furnace", 2, rng);
				map.randomFill("mvz2:mine_tnt", 4, rng);
				map.randomFill("mvz2:dispenser", 4, rng);
				map.randomFill("mvz2:furnace", 6, rng);

			case "puzzle_can_you_pass_it":
				map.randomFillAtColumn(0, "mvz2:splitenser", 1, rng);
				map.randomFillAtColumn(0, "mvz2:magichest", 1, rng);
				map.randomFillAtColumn(0, "mvz2:punchton", 1, rng);
				map.randomFillAtColumn(0, "mvz2:totenser", 1, rng);
				map.randomFillAtColumn(0, "mvz2:furnace", 1, rng);
				map.randomFill("mvz2:splitenser", 2, rng);
				map.randomFill("mvz2:magichest", 2, rng);
				map.randomFill("mvz2:punchton", 2, rng);
				map.randomFill("mvz2:totenser", 3, rng);
				map.randomFill("mvz2:furnace", 6, rng);

			case "puzzle_absolute_defense":
				for (l in 0...map.lanes) map.insert(3, l, "mvz2:obsidian");
				map.insert(0, 2, "mvz2:drivenser");
				map.insert(1, 2, "mvz2:drivenser");
				map.insert(2, 2, "mvz2:drivenser");
				map.insert(3, 2, "mvz2:gravity_pad");
				map.randomFillAtColumn(0, "mvz2:totenser", 1, rng);
				map.randomFill("mvz2:furnace", 6, rng);
				map.randomFill("mvz2:dispenser", 3, rng);
				map.randomFill("mvz2:silvenser", 2, rng);

			case "puzzle_dead_balloon":
				map.insert(0, 2, "mvz2:totenser");
				map.insert(1, 2, "mvz2:furnace");
				map.insert(2, 2, "mvz2:furnace");
				map.insert(3, 2, "mvz2:tesla_coil");
				map.insert(0, 0, "mvz2:soul_furnace");
				map.insert(1, 0, "mvz2:pistenser");
				map.insert(0, 4, "mvz2:soul_furnace");
				map.insert(1, 4, "mvz2:pistenser");
				map.randomFillAtColumn(3, "mvz2:pistenser", 2, rng);
				map.randomFill("mvz2:magichest", 2, rng);
				map.randomFill("mvz2:soul_furnace", 2, rng);
				map.randomFill("mvz2:furnace", 6, rng);

			case "puzzle_unbreakable":
				for (lane in 0...map.lanes) {
					var odd = (lane % 2 == 0);
					for (col in 0...map.columns) {
						map.insert(col, lane, (odd ? col <= 1 : col >= 3) ? "mvz2:furnace" : "mvz2:stone_shield");
					}
					if (odd) {
						var cid = lane == 0 ? "mvz2:totenser" : (lane == 2 ? "mvz2:silvenser" : "mvz2:drivenser");
						map.randomFillAtLane(lane, cid, 3, rng);
					} else {
						map.randomFillAtLane(lane, "mvz2:punchton", 1, rng);
						map.randomFillAtLane(lane, "mvz2:spike_block", 1, rng);
						map.randomFillAtLane(lane, "mvz2:mine_tnt", 1, rng);
					}
				}

			case "puzzle_mineclear":
				map.randomFill("mvz2:mine_tnt", 9, rng);
				map.randomFill("mvz2:spike_block", 3, rng);
				map.randomFill("mvz2:punchton", 5, rng);
				map.randomFill("mvz2:furnace", 8, rng);

			case "puzzle_fire_in_the_hole":
				map.randomFillAtColumn(4, "mvz2:hellfire", 3, rng);
				map.randomFill("mvz2:magichest", 3, rng);
				map.randomFill("mvz2:splitenser", 2, rng);
				map.randomFill("mvz2:drivenser", 4, rng);
				map.randomFill("mvz2:dispenser", 4, rng);
				map.randomFill("mvz2:furnace", 9, rng);

			case "puzzle_all_your_observes_are_belong_to_us":
				map.randomFillAtLane(0, "mvz2:mine_tnt", 4, rng);
				map.insert(0, 1, "mvz2:note_block");
				map.insert(5, 1, "mvz2:dream_crystal");
				map.randomFillAtLane(1, "mvz2:stone_dropper", 1, rng);
				map.randomFillAtLane(1, "mvz2:wooden_dropper", 1, rng);
				map.randomFillAtLane(2, "mvz2:punchton", 1, rng);
				map.randomFillAtLane(2, "mvz2:magichest", 3, rng);
				map.insert(5, 3, "mvz2:hellfire");
				map.randomFillAtLane(3, "mvz2:dispenser", 3, rng);
				map.randomFillAtLane(4, "mvz2:splitenser", 1, rng);
				map.randomFillAtLane(4, "mvz2:totenser", 1, rng);
				map.randomFillAtLane(4, "mvz2:small_dispenser", 1, rng);
				map.randomFillAtLane(4, "mvz2:soul_furnace", 1, rng);
				map.randomFillAtLane(4, "mvz2:silvenser", 1, rng);
				map.randomFill("mvz2:furnace", 9, rng);

			case "puzzle_among_us":
				map.fillColumn(4, "mvz2:splitenser");
				map.fillColumn(0, "mvz2:gravity_pad");
				map.insert(0, 0, "mvz2:furnace");
				map.insert(0, 1, "mvz2:soul_furnace");
				map.insert(0, 2, "mvz2:repeatenser");
				map.insert(0, 3, "mvz2:furnace");
				map.insert(0, 4, "mvz2:furnace");
				map.insert(1, 4, "mvz2:note_block");
				map.insert(2, 4, "mvz2:gunpowder_barrel");
				map.insert(3, 4, "mvz2:furnace");
				map.insert(1, 3, "mvz2:repeatenser");
				map.insert(2, 3, "mvz2:furnace");
				map.insert(3, 3, "mvz2:triplenser");
				map.insert(1, 1, "mvz2:gunpowder_barrel");
				map.insert(2, 1, "mvz2:furnace");
				map.insert(3, 1, "mvz2:repeatenser");
				map.randomFill("mvz2:repeatenser", 1, rng);
				map.randomFill("mvz2:triplenser", 3, rng);
				map.randomFill("mvz2:furnace", 2, rng);

			case "puzzle_im_in_charge_now":
				map.insert(4, 2, "mvz2:elastic_cloud");
				map.randomFillAtLane(2, "mvz2:pistenser", 1, rng);
				map.randomFillAtLane(2, "mvz2:repeatenser", 1, rng);
				map.fillLane(2, "mvz2:furnace");
				map.insert(0, 3, "mvz2:firework_dispenser");
				map.insert(4, 3, "mvz2:obsidian");
				map.fillLane(3, "mvz2:furnace");
				map.randomFillAtLane(4, "mvz2:furnace", 3, rng);
				map.randomFillAtLane(4, "mvz2:beacon", 2, rng);
				map.randomFill("mvz2:dispenser", 3, rng);
				map.randomFill("mvz2:repeatenser", 1, rng);
				map.randomFill("mvz2:triplenser", 2, rng);
				map.randomFill("mvz2:pistenser", 1, rng);
				map.randomFill("mvz2:small_dispenser", 3, rng);

			case "puzzle_break_apart":
				map.insert(0, 0, "mvz2:small_dispenser");
				map.insert(1, 0, "mvz2:punchton");
				map.insert(4, 0, "mvz2:stone_dropper");
				map.insert(rng.nextInt(2, 4), 0, "mvz2:furnace");
				map.randomFillAtLane(0, "mvz2:spike_block", 1, rng);
				map.insert(0, 3, "mvz2:drivenser");
				map.insert(1, 3, "mvz2:drivenser");
				map.insert(2, 3, "mvz2:splitenser");
				map.insert(3, 3, "mvz2:furnace");
				map.insert(4, 3, "mvz2:furnace");
				map.insert(0, 4, "mvz2:furnace");
				map.insert(1, 4, "mvz2:furnace");
				map.insert(2, 4, "mvz2:transfenser");
				map.insert(3, 4, "mvz2:cursed_candle");
				map.insert(4, 4, "mvz2:small_dispenser");
				map.insert(0, 1, "mvz2:furnace");
				map.insert(0, 2, "mvz2:furnace");
				map.insert(1, 2, "mvz2:furnace");
				map.randomFill("mvz2:transfenser", 2, rng);
				map.randomFill("mvz2:gravelpult", 1, rng);
				map.randomFill("mvz2:splitenser", 2, rng);
				map.randomFill("mvz2:small_dispenser", 2, rng);

			case "puzzle_catzomware":
				map.insert(0, 2, "mvz2:furnace");
				map.insert(1, 2, "mvz2:furnace");
				map.insert(2, 2, "mvz2:magichest");
				map.insert(3, 2, "mvz2:magichest");
				map.insert(4, 2, "mvz2:tesla_coil");
				map.insert(4, 0, "mvz2:stone_eye");
				map.randomFillAtLane(0, "mvz2:furnace", 2, rng);
				map.randomFillAtLane(0, "mvz2:small_dispenser", 2, rng);
				map.randomFillAtLane(1, "mvz2:furnace", 1, rng);
				map.randomFillAtLane(1, "mvz2:transfenser", 1, rng);
				map.randomFillAtLane(1, "mvz2:amethyst_pylon", 1, rng);
				map.randomFillAtLane(1, "mvz2:small_dispenser", 1, rng);
				map.randomFillAtLane(1, "mvz2:magichest", 1, rng);
				map.randomFillAtLane(3, "mvz2:furnace", 2, rng);
				map.randomFillAtLane(3, "mvz2:transfenser", 1, rng);
				map.randomFillAtLane(3, "mvz2:drivenser", 1, rng);
				map.randomFillAtLane(3, "mvz2:small_dispenser", 1, rng);
				map.randomFillAtLane(4, "mvz2:furnace", 1, rng);
				map.randomFillAtLane(4, "mvz2:transfenser", 2, rng);
				map.randomFillAtLane(4, "mvz2:amethyst_pylon", 1, rng);
				map.randomFillAtLane(4, "mvz2:small_dispenser", 1, rng);

			default: // i_zombie_debug
				for (l in 0...map.lanes) {
					map.insert(2, l, "mvz2:spike_block");
					map.insert(3, l, "mvz2:small_dispenser");
				}
		}
	}
}
