package mvz2.vanilla.stages;

import haxe.Json;
import pvzengine.base.NamespaceID;
import pvzengine.level.Entity;
import pvzengine.level.EntityTypes;
import pvzengine.level.LevelEngine;
import pvzengine.tools.FrameTimer;
import pvzengine.tools.Rng;
import pvzengine.tools.Vec3;

typedef SavedContraptionState = {
	id:String,
	col:Int,
	lane:Int,
	health:Float,
	maxHealth:Float,
	obsidianArmor:Bool,
	evoked:Bool,
	tntCharged:Bool
};

typedef EndlessSaveState = {
	stageId:String,
	areaId:String,
	flagsCompleted:Int,
	energy:Int,
	starshards:Int,
	enemyPool:Array<String>,
	contraptions:Array<SavedContraptionState>,
	cartLanes:Array<Int>
};

/**
 * Complete 1:1 Endless Runner across ALL 7 Endless chapters (EndlessStageBehaviour.cs):
 *   - halloween_endless, dream_endless, castle_endless, mausoleum_endless, ship_endless, palace_endless, mountain_endless
 *   - Multi-flag rounds (2 flags = 20 waves per round, 1800t final-wave timeout -> 150t intermission -> next round)
 *   - Dynamic enemy pool expansion by flag count (round 0 -> 1 -> 2..9 types + mutant_zombie @ round 5 + mega_mutant_zombie @ round 10)
 *   - Full lawn layout save/restore serialization (JSON-compatible) so players keep contraptions across rounds & sessions!
 */
class EndlessRunner {
	public static inline final FLAGS_PER_ROUND = 2;
	public static inline final FINAL_WAVE_TIMEOUT = 1800; // 60s
	public static inline final INTERMISSION_TICKS = 150; // 5s

	public static final ALL_ENDLESS_STAGES:Array<String> = [
		"mvz2:halloween_endless",
		"mvz2:dream_endless",
		"mvz2:castle_endless",
		"mvz2:mausoleum_endless",
		"mvz2:ship_endless",
		"mvz2:palace_endless",
		"mvz2:mountain_endless"
	];

	static final CHAPTER_ENEMY_POOLS:Map<String, Array<String>> = buildChapterPools();

	static function buildChapterPools():Map<String, Array<String>> {
		var m = new Map<String, Array<String>>();
		m.set("mvz2:halloween_endless", ["mvz2:skeleton", "mvz2:ghost", "mvz2:mummy", "mvz2:necromancer", "mvz2:gargoyle"]);
		m.set("mvz2:dream_endless", ["mvz2:spider", "mvz2:cave_spider", "mvz2:ghast", "mvz2:mother_terror", "mvz2:skeleton", "mvz2:mummy"]);
		m.set("mvz2:castle_endless", ["mvz2:berserker", "mvz2:dullahan", "mvz2:hell_chariot", "mvz2:mesmerizer", "mvz2:skeleton", "mvz2:cave_spider"]);
		m.set("mvz2:mausoleum_endless", ["mvz2:skeleton_warrior", "mvz2:skeleton_mage", "mvz2:talisman_zombie", "mvz2:wicked_hermit_zombie", "mvz2:shikaisen_zombie", "mvz2:emperor_zombie"]);
		m.set("mvz2:ship_endless", ["mvz2:undead_flying_object", "mvz2:zombie_cloud", "mvz2:cannoneer_zombie", "mvz2:pop_captain", "mvz2:zombie_cow", "mvz2:ghast"]);
		m.set("mvz2:palace_endless", ["mvz2:balloon", "mvz2:hacker", "mvz2:rolling_giant_block", "mvz2:shadow_cell", "mvz2:skeleton_statue", "mvz2:zombie_cat"]);
		m.set("mvz2:mountain_endless", ["mvz2:axolotl_suit", "mvz2:bubble_gun_gurgle", "mvz2:creaking", "mvz2:hookshot_drowned", "mvz2:zombinator", "mvz2:mummy"]);
		return m;
	}

	public var stageId:String = "";
	public var flagsCompleted:Int = 0;
	public var maxFlagsRecord:Int = 0;
	public var inIntermission:Bool = false;
	public var waitingFinalClear:Bool = false;
	public final roundTimer:FrameTimer = new FrameTimer(FINAL_WAVE_TIMEOUT);
	public final activeEnemyPool:Array<String> = [];

	/** Optional callback invoked right before round transition so SaveManager can persist layout JSON */
	public var onSaveSnapshot:Null<EndlessSaveState->Void> = null;
	/** Optional callback invoked when a new round begins (so HUD/BlueprintChooser can reopen or notify) */
	public var onRoundStarted:Null<Int->Array<String>->Void> = null;

	public function new() {}

	public static function isEndlessStage(id:String):Bool {
		if (id == null) return false;
		var norm = id.indexOf(":") >= 0 ? id : 'mvz2:$id';
		return ALL_ENDLESS_STAGES.indexOf(norm) >= 0;
	}

	public function start(level:LevelEngine, id:String, ?restoredState:EndlessSaveState):Void {
		stageId = id.indexOf(":") >= 0 ? id : 'mvz2:$id';
		inIntermission = false;
		waitingFinalClear = false;
		roundTimer.resetTime(FINAL_WAVE_TIMEOUT);

		if (restoredState != null && restoredState.stageId == stageId) {
			restoreState(level, restoredState);
		} else {
			flagsCompleted = 0;
			var pool = generateEnemyPool(stageId, 0, null, level.rng);
			applyEnemyPool(level, pool);
			level.showBanner("无尽模式：尽量守住更多旗帜！", 150);
		}
	}

	public function onFinalWaveSpawned():Void {
		waitingFinalClear = true;
		inIntermission = false;
		roundTimer.resetTime(FINAL_WAVE_TIMEOUT);
	}

	/**
	 * Per-tick update during post-final-wave phase of an Endless round (exact EndlessStageBehaviour.cs).
	 * Returns true when a new round was just initialized (caller should reset wave counter to 0).
	 */
	public function updatePostFinalWave(level:LevelEngine):Bool {
		if (level.paused || level.state != Playing) return false;

		if (!inIntermission) {
			roundTimer.run();
			if (roundTimer.expired || level.countAliveEnemies() == 0) {
				flagsCompleted += FLAGS_PER_ROUND;
				if (flagsCompleted > maxFlagsRecord) maxFlagsRecord = flagsCompleted;
				inIntermission = true;
				waitingFinalClear = false;
				roundTimer.resetTime(INTERMISSION_TICKS);
				level.playSound("huge_wave");
				level.showBanner('已完成 $flagsCompleted 面旗帜！更多怪物正在逼近...', 150);
			}
			return false;
		}

		// Save layout snapshot on the final tick before starting the next round (exact EndlessStageBehaviour.cs:88-92)
		if (roundTimer.frame == 1 && onSaveSnapshot != null) {
			onSaveSnapshot(captureState(level));
		}

		if (roundTimer.runToExpired()) {
			inIntermission = false;
			var nextPool = generateEnemyPool(stageId, flagsCompleted, null, level.rng);
			applyEnemyPool(level, nextPool);
			level.currentWave = 0;
			if (onRoundStarted != null) onRoundStarted(flagsCompleted, nextPool);
			return true;
		}
		return false;
	}

	/**
	 * Exact EndlessStageBehaviour.GenerateEnemyPool(flag):
	 *   - round 0: zombie, leather_capped_zombie
	 *   - round 1: + iron_helmetted_zombie
	 *   - round >= 2: up to min(round + 1, 9) enemy types; round >= 5 guarantees mutant_zombie; round >= 10 guarantees mega_mutant_zombie!
	 */
	public static function generateEnemyPool(stageId:String, flags:Int, ?unlockedEnemies:Array<String>, ?rng:Rng):Array<String> {
		var entries:Array<String> = ["mvz2:zombie", "mvz2:leather_capped_zombie"];
		var round = Std.int(Math.floor(flags / FLAGS_PER_ROUND));
		if (round <= 0) return entries;
		if (round == 1) {
			entries.push("mvz2:iron_helmetted_zombie");
			return entries;
		}

		var maxTypes = Std.int(Math.min(round + 1, 9));
		if (round >= 5) {
			entries.push("mvz2:mutant_zombie");
			maxTypes--;
		}
		if (round >= 10) {
			entries.push("mvz2:mega_mutant_zombie");
			maxTypes--;
		}

		var candidates:Array<String> = [];
		var chapterPool = CHAPTER_ENEMY_POOLS.get(stageId);
		if (chapterPool != null) {
			for (e in chapterPool) if (candidates.indexOf(e) < 0 && entries.indexOf(e) < 0) candidates.push(e);
		}
		if (unlockedEnemies != null) {
			for (e in unlockedEnemies) {
				if (e == "mvz2:mutant_zombie" || e == "mvz2:mega_mutant_zombie") continue;
				if (candidates.indexOf(e) < 0 && entries.indexOf(e) < 0) candidates.push(e);
			}
		}
		// Always ensure iron helmet zombie is eligible
		if (candidates.indexOf("mvz2:iron_helmetted_zombie") < 0 && entries.indexOf("mvz2:iron_helmetted_zombie") < 0) {
			candidates.push("mvz2:iron_helmetted_zombie");
		}

		var takeCount = Std.int(Math.min(maxTypes, candidates.length));
		var localRng = rng != null ? rng : new Rng(1000 + flags * 37);
		for (_ in 0...takeCount) {
			var idx = localRng.nextInt(0, candidates.length);
			entries.push(candidates[idx]);
			candidates.splice(idx, 1);
		}
		return entries;
	}

	public function applyEnemyPool(level:LevelEngine, pool:Array<String>):Void {
		activeEnemyPool.resize(0);
		for (p in pool) activeEnemyPool.push(p);
		if (level.stage != null) {
			level.stage.spawnIds.resize(0);
			for (id in pool) {
				// Only push entries that exist in spawnDefs (fall back safely if chapter entity not yet registered)
				if (level.spawnDefs.exists(id)) {
					level.stage.spawnIds.push(NamespaceID.parse(id));
				}
			}
			if (level.stage.spawnIds.length == 0) {
				level.stage.spawnIds.push(NamespaceID.parse("mvz2:zombie"));
			}
		}
	}

	/** Scaling wave point budget across endless flags! */
	public static function calcWaveBudget(flagsCompleted:Int, waveInRound:Int, isFlagWave:Bool, spawnMult:Float = 1.0, difficultyPowerAdd:Float = 0.0):Int {
		var globalWave = flagsCompleted * 10 + waveInRound;
		var base = Math.pow(Math.max(1.0, globalWave), 1.0 + difficultyPowerAdd) * 1.15;
		if (isFlagWave) base = Math.max(base * 1.45, 14.0);
		return Std.int(Math.max(1, Math.min(200, Math.round(base * spawnMult))));
	}

	// ---- Full Lawn Layout Save / Restore Serialization ----

	public function captureState(level:LevelEngine):EndlessSaveState {
		var contraptions:Array<SavedContraptionState> = [];
		var cartLanes:Array<Int> = [];
		for (e in level.entities) {
			if (e.removed || e.isDead) continue;
			if (e.type == EntityTypes.PLANT && e.faction == 0) {
				contraptions.push({
					id: e.definition.id.full,
					col: e.getColumn(),
					lane: e.getLane(),
					health: e.health,
					maxHealth: e.maxHealth,
					obsidianArmor: e.obsidianArmor,
					evoked: e.evoked,
					tntCharged: e.tntCharged
				});
			} else if (e.type == EntityTypes.CART && !e.isTriggered) {
				cartLanes.push(e.getLane());
			}
		}
		return {
			stageId: stageId,
			areaId: level.area != null ? level.area.id.full : "mvz2:halloween",
			flagsCompleted: flagsCompleted,
			energy: level.energy,
			starshards: level.starshards,
			enemyPool: activeEnemyPool.copy(),
			contraptions: contraptions,
			cartLanes: cartLanes
		};
	}

	public function restoreState(level:LevelEngine, saved:EndlessSaveState):Void {
		stageId = saved.stageId;
		flagsCompleted = saved.flagsCompleted;
		if (flagsCompleted > maxFlagsRecord) maxFlagsRecord = flagsCompleted;
		level.energy = saved.energy;
		level.starshards = saved.starshards;

		// Restore surviving carts
		for (e in level.entities) if (e.type == EntityTypes.CART) e.remove();
		var cartId = (level.area != null && level.area.cartId != null) ? level.area.cartId.full : "mvz2:minecart";
		if (level.getEntityDefinition(cartId) == null) cartId = "mvz2:minecart";
		for (lane in saved.cartLanes) {
			if (lane >= 0 && lane < level.maxLaneCount) {
				level.spawn(cartId, new Vec3(level.gridLeftX - 42.0, 0, level.getEntityLaneZ(lane)));
			}
		}

		// Restore contraption layout & exact HP/armor state
		for (c in saved.contraptions) {
			var g = level.getGrid(c.col, c.lane);
			if (g == null || level.getEntityDefinition(c.id) == null) continue;
			var pos = level.getEntityGridPosition(c.col, c.lane);
			var ent = level.spawn(c.id, pos);
			if (ent != null) {
				ent.maxHealth = c.maxHealth;
				ent.health = Math.min(c.maxHealth, c.health);
				ent.obsidianArmor = c.obsidianArmor;
				ent.evoked = c.evoked;
				ent.tntCharged = c.tntCharged;
				g.setEntity(ent);
			}
		}

		applyEnemyPool(level, saved.enemyPool.length > 0 ? saved.enemyPool : generateEnemyPool(stageId, flagsCompleted, null, level.rng));
	}

	public static function toJson(state:EndlessSaveState):String {
		return Json.stringify(state);
	}

	public static function fromJson(raw:String):Null<EndlessSaveState> {
		try {
			return cast Json.parse(raw);
		} catch (_:Dynamic) {
			return null;
		}
	}
}
