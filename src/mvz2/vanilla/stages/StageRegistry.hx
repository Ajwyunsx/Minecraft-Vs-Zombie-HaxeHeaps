package mvz2.vanilla.stages;

import mvz2.data.SaveManager;
import mvz2.vanilla.PrologueStageRunner;
import mvz2.vanilla.VanillaContent;
import mvz2.vanilla.VanillaIDs;
import mvz2.vanilla.chapters.ArtifactsAndCurses.DifficultyRules;
import mvz2.vanilla.chapters.ChapterBootstrap;
import mvz2.vanilla.stages.AreaMechanics;
import mvz2.vanilla.stages.EndlessRunner;
import mvz2.vanilla.stages.IZombieRunner;
import mvz2.vanilla.stages.MinigameRunners;
import pvzengine.base.NamespaceID;
import pvzengine.level.Entity;
import pvzengine.level.LevelEngine;
import pvzengine.level.StageDefinition;
import pvzengine.tools.Vec3;

typedef StageSpec = {
	id:String,
	name:String,
	chapter:String,
	dayNumber:Int,
	areaId:String,
	stageType:String, // "normal", "minigame", "boss", "endless", "puzzle", "puzzle_endless", "special"
	flags:Int,
	wavesPerFlag:Int,
	firstWaveSeconds:Int,
	startEnergy:Int,
	needBlueprints:Bool,
	noEnergy:Bool,
	autoCollectAll:Bool,
	isEndless:Bool,
	isIZombie:Bool,
	isBossRevenge:Bool,
	isMinigame:Bool,
	isNightmare:Bool,
	music:String,
	areaPreset:String,
	initialStatues:Int,
	initialSpawners:Int,
	bossId:String,
	bossPhase2Id:String,
	bossHpTheme:String,
	bossBgm:String,
	rewardId:String,
	clearNote:String,
	clearTrophy:Bool,
	clearSound:String,
	startTalk:String,
	endTalk:String,
	mapTalk:String,
	requiredUnlocks:Array<String>,
	fixedLoadout:Array<String>
};

typedef StageRuntimeContext = {
	spec:StageSpec,
	areaState:Null<AreaRuntimeState>,
	minigames:Null<MinigameRunners>,
	iZombie:Null<IZombieRunner>,
	endless:Null<EndlessRunner>
};

/**
 * Complete 1:1 MVZ2 release-0.7 Stage Registry covering ALL 7 Chapters + Day Prologue +
 * 13 Arcade Minigames / Boss Revenges + 15 I-Zombie Puzzles + 7 Endless stages (118 stages total).
 *
 * Parses HeapsPort/res/metas/stages.xml with complete built-in fallback specs, and wires
 * AreaMechanics, ArtifactsAndCurses, MinigameRunners, IZombieRunner, EndlessRunner, BGM,
 * wave geometry, boss spawn hooks, clear rewards, and talk IDs in setupStage(level, stageId, save).
 */
class StageRegistry {
	public final specs:Map<String, StageSpec> = new Map();
	public final bossSpawnHooks:Map<String, LevelEngine->StageSpec->Null<Entity>> = new Map();

	public function new() {
		buildFallbackSpecs();
		ChapterBootstrap.registerAllBossHooks(this);
	}

	public static inline function normalizeId(id:String):String {
		if (id == null) return "";
		return id.indexOf(":") >= 0 ? id : 'mvz2:$id';
	}

	public static inline function shortId(id:String):String {
		if (id == null) return "";
		var colon = id.indexOf(":");
		return colon >= 0 ? id.substr(colon + 1) : id;
	}

	public function getStage(stageId:String):Null<StageSpec> {
		if (stageId == null || stageId.length == 0) return null;
		return specs.get(normalizeId(stageId));
	}

	public function getStagesByChapter(chapter:String):Array<StageSpec> {
		var out:Array<StageSpec> = [];
		for (sp in specs) {
			if (sp.chapter == chapter) out.push(sp);
		}
		out.sort((a, b) -> {
			if (a.dayNumber != b.dayNumber) return a.dayNumber - b.dayNumber;
			return a.id < b.id ? -1 : (a.id > b.id ? 1 : 0);
		});
		return out;
	}

	public function getAllStageIds():Array<String> {
		var out = [for (k in specs.keys()) k];
		out.sort((a, b) -> a < b ? -1 : (a > b ? 1 : 0));
		return out;
	}

	/** Registers a Wave 3 Boss spawn hook keyed by either stageId (e.g. "mvz2:castle_11") or bossId (e.g. "mvz2:wither"). */
	public function registerBossSpawnHook(stageOrBossId:String, hook:LevelEngine->StageSpec->Null<Entity>):Void {
		if (stageOrBossId == null || hook == null) return;
		bossSpawnHooks.set(normalizeId(stageOrBossId), hook);
	}

	/** Spawns the configured boss for a stage via registered hook, ChapterHooks, or direct entity spawn fallback. */
	public function spawnBossForStage(level:LevelEngine, spec:StageSpec):Null<Entity> {
		if (spec == null || spec.bossId.length == 0) return null;

		var hook = bossSpawnHooks.get(spec.id);
		if (hook == null) hook = bossSpawnHooks.get(spec.bossId);
		if (hook != null) return hook(level, spec);

		for (ch in VanillaContent.chapterHooks) {
			if (ch.onBossSpawn != null) {
				var spawned = ch.onBossSpawn(level, spec.id);
				if (spawned != null) return spawned;
			}
		}

		// Default fallback spawn at right lawn center if entity definition is registered
		if (level.getEntityDefinition(spec.bossId) != null) {
			var midLane = Std.int(Math.floor(level.maxLaneCount * 0.5));
			var pos = new Vec3(level.area != null ? level.area.enemySpawnX - 120.0 : 920.0, 0, level.getEntityLaneZ(midLane));
			var boss = level.spawn(spec.bossId, pos);
			if (boss != null) {
				level.bossBarActive = true;
				level.activeBossId = spec.bossId;
				level.bossHpTheme = spec.bossHpTheme;
				if (spec.bossBgm.length > 0) level.bgmOverride = spec.bossBgm;
				level.notifyBossHpChanged(boss);
			}
			return boss;
		}
		return null;
	}

	// =========================================================================
	// REAL XML PARSER (HeapsPort/res/metas/stages.xml)
	// =========================================================================

	public function loadFromXml(xmlText:String):Int {
		if (xmlText == null || xmlText.length == 0) return 0;
		var root = Xml.parse(xmlText).firstElement();
		if (root == null) return 0;
		var count = 0;

		for (el in root.elementsNamed("stage")) {
			var rawId = el.get("id");
			if (rawId == null || rawId.length == 0) continue;
			var fullId = normalizeId(rawId);
			var spec = specs.get(fullId);
			if (spec == null) {
				spec = makeDefaultSpec(fullId, rawId);
				specs.set(fullId, spec);
			}

			var nameAttr = el.get("name");
			if (nameAttr != null && nameAttr.length > 0) spec.name = nameAttr;

			var typeAttr = el.get("type");
			if (typeAttr != null && typeAttr.length > 0) spec.stageType = typeAttr;

			var dayAttr = el.get("dayNumber");
			if (dayAttr != null) {
				var d = Std.parseInt(dayAttr);
				if (d != null) spec.dayNumber = d;
			}

			var startE = el.get("startEnergy");
			if (startE != null) {
				var e = Std.parseInt(startE);
				if (e != null) spec.startEnergy = e;
			}

			if (el.exists("needBlueprints")) {
				spec.needBlueprints = el.get("needBlueprints") != "false";
			}

			var musicAttr = el.get("music");
			if (musicAttr != null && musicAttr.length > 0) {
				spec.music = shortId(musicAttr);
			}

			// Spawns node
			var spNode = el.elementsNamed("spawns").next();
			if (spNode != null) {
				var fl = Std.parseInt(spNode.get("flags"));
				if (fl != null) spec.flags = fl;
			}

			// Time node
			var tmNode = el.elementsNamed("time").next();
			if (tmNode != null) {
				var fw = Std.parseInt(tmNode.get("firstWave"));
				if (fw != null) spec.firstWaveSeconds = fw;
			}

			// Clear node
			var clrNode = el.elementsNamed("clear").next();
			if (clrNode != null) {
				var contentId = clrNode.get("pickupContentID");
				if (contentId != null && contentId.length > 0) spec.rewardId = normalizeId(contentId);
				var noteId = clrNode.get("note");
				if (noteId != null && noteId.length > 0) spec.clearNote = shortId(noteId);
				if (clrNode.get("trophy") == "true") spec.clearTrophy = true;
			}

			// Unlock conditions
			var unlockNode = el.elementsNamed("unlock").next();
			if (unlockNode != null) {
				var reqs:Array<String> = [];
				for (cond in unlockNode.elementsNamed("condition")) {
					var req = cond.get("required");
					if (req != null) {
						for (tok in req.split(" ")) {
							var t = StringTools.trim(tok);
							if (t.length > 0 && reqs.indexOf(t) < 0) reqs.push(t);
						}
					}
				}
				if (reqs.length > 0) spec.requiredUnlocks = reqs;
			}

			// Talks node
			var talksNode = el.elementsNamed("talks").next();
			if (talksNode != null) {
				for (t in talksNode.elementsNamed("talk")) {
					var tt = t.get("type");
					var tv = t.get("value");
					if (tv == null || tv.length == 0) continue;
					switch (tt) {
						case "start": if (spec.startTalk.length == 0) spec.startTalk = normalizeId(tv);
						case "end": spec.endTalk = normalizeId(tv);
						case "map": spec.mapTalk = normalizeId(tv);
						default:
					}
				}
			}

			// Properties node
			var propsNode = el.elementsNamed("properties").next();
			if (propsNode != null) {
				for (p in propsNode.elements()) {
					var pname = p.get("name");
					var pval = p.get("value");
					if (pname == null || pval == null) continue;
					switch (pname) {
						case "statueCount":
							var n = Std.parseInt(pval);
							if (n != null) spec.initialStatues = n;
						case "spawnerCount":
							var n = Std.parseInt(pval);
							if (n != null) spec.initialSpawners = n;
						case "wavesPerFlag":
							var n = Std.parseInt(pval);
							if (n != null && n > 0) spec.wavesPerFlag = n;
						case "noEnergy":
							spec.noEnergy = (pval == "true");
						case "autoCollectAll", "autoCollectEnergy":
							if (pval == "true") spec.autoCollectAll = true;
						case "endless":
							if (pval == "true") spec.isEndless = true;
						case "iZombie":
							if (pval == "true") spec.isIZombie = true;
						case "mvz2:boss_revenge":
							if (pval == "true") spec.isBossRevenge = true;
						case "clearSound":
							spec.clearSound = shortId(pval);
						default:
					}
				}
			}

			spec.isMinigame = (MinigameRunners.detectMinigame(spec.id) != null);
			if (spec.stageType == "endless") spec.isEndless = true;
			if (spec.stageType == "puzzle" || spec.stageType == "puzzle_endless") spec.isIZombie = true;
			count++;
		}
		return count;
	}

	// =========================================================================
	// UNIFIED STAGE SETUP (Wires Area, Artifacts/Curses, Minigames, I-Z, Endless, Bosses)
	// =========================================================================

	public function setupStage(
		level:LevelEngine,
		stageId:String,
		?save:SaveManager,
		?loadout:Array<String>,
		?runner:PrologueStageRunner
	):StageRuntimeContext {
		var fullId = normalizeId(stageId);
		var spec = specs.get(fullId);
		if (spec == null) {
			spec = makeDefaultSpec(fullId, shortId(fullId));
		}

		// 1. Apply persistent SaveManager settings (difficulty, artifacts, curses, slots, money, autoCollect)
		if (save != null) {
			level.difficulty = save.data.difficulty;
			level.equippedArtifacts = save.data.equippedArtifacts.copy();
			level.activeCurses = save.data.activeCurses.copy();
			level.maxStarshards = save.data.starshardSlots > 0 ? save.data.starshardSlots : 3;
			level.money = save.data.money;
			level.autoCollect = save.data.autoCollect || spec.autoCollectAll;
		} else if (spec.autoCollectAll) {
			level.autoCollect = true;
		}

		// 2. Ensure AreaDefinition & StageDefinition exist in LevelEngine (synthesizing fallback defs if XML lacked an alias)
		var targetAreaId = spec.areaId;
		if (!level.areaDefs.exists(targetAreaId)) {
			if (targetAreaId == VanillaIDs.AREA_NIGHTMARE && level.areaDefs.exists(VanillaIDs.AREA_DREAM)) {
				targetAreaId = VanillaIDs.AREA_DREAM;
			} else if (!level.areaDefs.exists(targetAreaId)) {
				level.areaDefs.set(targetAreaId, buildAreaDefFallback(targetAreaId));
			}
		}

		var stageDef = level.stageDefs.get(spec.id);
		if (stageDef == null) {
			stageDef = new StageDefinition(NamespaceID.parse(spec.id), spec.name, NamespaceID.parse(targetAreaId));
			stageDef.flags = spec.flags;
			stageDef.wavesPerFlag = spec.wavesPerFlag;
			stageDef.firstWaveSeconds = spec.firstWaveSeconds;
			stageDef.startEnergy = spec.startEnergy;
			stageDef.needBlueprints = spec.needBlueprints;
			stageDef.spawnIds.push(NamespaceID.parse(VanillaIDs.ZOMBIE));
			level.stageDefs.set(spec.id, stageDef);
		} else {
			stageDef.areaId = NamespaceID.parse(targetAreaId);
			if (spec.wavesPerFlag > 0) stageDef.wavesPerFlag = spec.wavesPerFlag;
			if (spec.flags > 0) stageDef.flags = spec.flags;
		}

		// 3. Resolve loadout (fixed stage loadout > caller loadout > unlocked starters)
		var resolvedLoadout:Array<String> = if (spec.fixedLoadout.length > 0) {
			spec.fixedLoadout.copy();
		} else if (loadout != null && loadout.length > 0) {
			loadout.copy();
		} else if (save != null && save.data.unlockedContraptions.length > 0) {
			var cap = save.data.blueprintSlots > 0 ? save.data.blueprintSlots : 6;
			save.data.unlockedContraptions.slice(0, cap);
		} else {
			VanillaIDs.PROLOGUE_STARTERS.copy();
		};

		// 4. Initialize LevelEngine core grid, carts, seedPacks, and ArtifactManager
		level.initStage(targetAreaId, spec.id, resolvedLoadout);
		level.areaId = spec.areaId; // Preserve mvz2:nightmare distinct from mvz2:dream!
		level.totalWaves = spec.flags * spec.wavesPerFlag;
		level.bossHpTheme = spec.bossHpTheme;
		if (spec.autoCollectAll) level.autoCollect = true;

		// Set BGM override for special/minigame/puzzle stages (keep halloween_11 default "" for Wave 1 parity)
		if (spec.music.length > 0 && spec.id != VanillaIDs.STAGE_HALLOWEEN_11) {
			var areaDefaultMusic = AreaMechanics.getSpec(spec.areaId).musicId;
			if (spec.music != areaDefaultMusic) {
				level.bgmOverride = spec.music;
			}
		}

		// 5. Setup AreaMechanics (statues, spawners, water, sky, waterfall, nightmare mode)
		var obstacleCount = spec.initialStatues > 0 ? spec.initialStatues : spec.initialSpawners;
		var noCarts = spec.isIZombie || DifficultyRules.noCarts(level.difficulty);
		if (spec.isIZombie) {
			// I-Zombie has no defensive carts
			for (e in level.entities) {
				if (e.type == pvzengine.level.EntityTypes.CART && !e.removed) e.remove();
			}
		}
		var areaState = AreaMechanics.setupArea(level, spec.areaId, obstacleCount, spec.isNightmare, noCarts);

		// 6. Wire Minigame / I-Zombie / Endless runners
		var minigames:Null<MinigameRunners> = null;
		if (spec.isMinigame) {
			minigames = new MinigameRunners();
			minigames.startForStage(level, spec.id, level.difficulty);
		}

		var iZombie:Null<IZombieRunner> = null;
		if (spec.isIZombie) {
			iZombie = new IZombieRunner();
			iZombie.start(level, spec.id, level.difficulty);
		}

		var endless:Null<EndlessRunner> = null;
		if (spec.isEndless && !spec.isIZombie) {
			endless = new EndlessRunner();
			var restored:Null<EndlessSaveState> = null;
			if (save != null) {
				var snapJson = save.getEndlessSnapshot(spec.id);
				if (snapJson != null && snapJson.length > 0) {
					restored = EndlessRunner.fromJson(snapJson);
				}
				endless.maxFlagsRecord = save.getEndlessRecord(spec.id);
				endless.onSaveSnapshot = st -> {
					save.saveEndlessSnapshot(spec.id, EndlessRunner.toJson(st));
					save.setEndlessRecord(spec.id, st.flagsCompleted);
					level.endlessFlags = st.flagsCompleted;
				};
			}
			endless.start(level, spec.id, restored);
			level.endlessFlags = endless.flagsCompleted;
		}

		// 7. Notify Wave 3 ChapterHooks
		for (ch in VanillaContent.chapterHooks) {
			if (ch.onStageStart != null) ch.onStageStart(level, spec.id);
		}

		var ctx:StageRuntimeContext = {
			spec: spec,
			areaState: areaState,
			minigames: minigames,
			iZombie: iZombie,
			endless: endless
		};

		if (runner != null) {
			runner.stageRegistry = this;
			runner.resetWithContext(level, ctx);
		}

		return ctx;
	}

	static function buildAreaDefFallback(areaId:String):AreaDefinition {
		var aSpec = AreaMechanics.getSpec(areaId);
		var def = new AreaDefinition(NamespaceID.parse(aSpec.id));
		def.music = aSpec.musicId;
		def.cartId = NamespaceID.parse(aSpec.cartId);
		def.enemySpawnX = aSpec.enemySpawnX;
		def.gridWidth = aSpec.gridWidth;
		def.gridHeight = aSpec.gridHeight;
		def.leftX = aSpec.leftX;
		def.bottomZ = aSpec.bottomZ;
		def.lanes = aSpec.lanes;
		def.columns = aSpec.columns;
		if (aSpec.isDay) def.tags.push("mvz2:day");
		for (lane in 0...aSpec.lanes) {
			for (col in 0...aSpec.columns) {
				def.gridTerrains.push(NamespaceID.parse(AreaMechanics.getTerrainAt(aSpec.id, col, lane)));
			}
		}
		return def;
	}

	// =========================================================================
	// COMPLETE BUILT-IN FALLBACK SPECS (ALL 118 STAGES — 1:1 UNITY AUDIT #44)
	// =========================================================================

	static function makeDefaultSpec(fullId:String, shortName:String):StageSpec {
		var ch = inferChapter(shortName);
		var areaId = inferAreaForChapter(ch, shortName);
		var isBoss = StringTools.endsWith(shortName, "_11") || StringTools.endsWith(shortName, "_revenge");
		var isEndless = StringTools.endsWith(shortName, "_endless") || StringTools.endsWith(shortName, "_endless_2");
		var isPuzzle = StringTools.startsWith(shortName, "puzzle_") || shortName == "mausoleum_6" || shortName == "i_zombie_debug";
		var isMinigame = MinigameRunners.detectMinigame(fullId) != null;

		return {
			id: fullId,
			name: shortName,
			chapter: ch,
			dayNumber: 0,
			areaId: areaId,
			stageType: isPuzzle ? (isEndless ? "puzzle_endless" : "puzzle") : (isEndless ? "endless" : (isBoss ? "boss" : (isMinigame ? "minigame" : "normal"))),
			flags: isPuzzle ? 0 : 2,
			wavesPerFlag: 10,
			firstWaveSeconds: 18,
			startEnergy: isPuzzle ? 150 : 50,
			needBlueprints: !(isPuzzle || isMinigame || StringTools.endsWith(shortName, "_11")),
			noEnergy: isMinigame || StringTools.endsWith(shortName, "_11"),
			autoCollectAll: isPuzzle,
			isEndless: isEndless,
			isIZombie: isPuzzle,
			isBossRevenge: StringTools.endsWith(shortName, "_revenge"),
			isMinigame: isMinigame,
			isNightmare: shortName == "dream_11" || shortName == "nightmares_revenge",
			music: isPuzzle ? VanillaIDs.BGM_PUZZLE : (isMinigame ? VanillaIDs.BGM_MINIGAME : AreaMechanics.getSpec(areaId).musicId),
			areaPreset: "",
			initialStatues: 0,
			initialSpawners: 0,
			bossId: "",
			bossPhase2Id: "",
			bossHpTheme: "",
			bossBgm: "",
			rewardId: "",
			clearNote: "",
			clearTrophy: isPuzzle || StringTools.endsWith(shortName, "_revenge") || (isMinigame && shortName.indexOf("_6") < 0),
			clearSound: StringTools.endsWith(shortName, "_11") ? VanillaIDs.BGM_FINAL_ITEM : VanillaIDs.BGM_WIN_MUSIC,
			startTalk: "",
			endTalk: "",
			mapTalk: "",
			requiredUnlocks: [],
			fixedLoadout: []
		};
	}

	static function inferChapter(s:String):String {
		if (s == "prologue" || s == "tutorial" || s == "starshard_tutorial" || s == "trigger_tutorial") return "prologue";
		if (StringTools.startsWith(s, "halloween_")) return "halloween";
		if (StringTools.startsWith(s, "dream_")) return "dream";
		if (StringTools.startsWith(s, "castle_")) return "castle";
		if (StringTools.startsWith(s, "mausoleum_")) return "mausoleum";
		if (StringTools.startsWith(s, "ship_")) return "ship";
		if (StringTools.startsWith(s, "palace_")) return "palace";
		if (StringTools.startsWith(s, "mountain_")) return "mountain";
		if (StringTools.startsWith(s, "puzzle_") || s == "i_zombie_debug") return "puzzle";
		return "arcade";
	}

	static function inferAreaForChapter(ch:String, s:String):String {
		if (s == "mausoleum_6" || StringTools.startsWith(s, "puzzle_") || s == "i_zombie_debug") return VanillaIDs.AREA_MAUSOLEUM_MINIGAME;
		if (s == "dream_11" || s == "nightmares_revenge") return VanillaIDs.AREA_NIGHTMARE;
		return switch (ch) {
			case "prologue": VanillaIDs.AREA_DAY;
			case "halloween": VanillaIDs.AREA_HALLOWEEN;
			case "dream": VanillaIDs.AREA_DREAM;
			case "castle": VanillaIDs.AREA_CASTLE;
			case "mausoleum": VanillaIDs.AREA_MAUSOLEUM;
			case "ship": VanillaIDs.AREA_SHIP;
			case "palace": VanillaIDs.AREA_PALACE;
			case "mountain": VanillaIDs.AREA_MOUNTAIN;
			default: VanillaIDs.AREA_HALLOWEEN;
		};
	}

	function addSpec(s:StageSpec):StageSpec {
		specs.set(s.id, s);
		return s;
	}

	function addChapterDays(
		chapter:String,
		cnTitle:String,
		areaId:String,
		flagsArr:Array<Int>,
		rewards:Array<String>,
		bossId:String,
		bossPhase2Id:String,
		bossHpTheme:String,
		bossFinalBgm:String,
		bossFightBgm:String,
		bossAreaId:String,
		?statuesArr:Array<Int>,
		?spawnersArr:Array<Int>
	):Void {
		for (day in 1...12) {
			var short = '${chapter}_$day';
			var full = 'mvz2:$short';
			var isMini = (day == 6 && chapter != "mausoleum");
			var isIZ = (day == 6 && chapter == "mausoleum");
			var isBoss = (day == 11);
			var dayArea = isBoss ? bossAreaId : (isIZ ? VanillaIDs.AREA_MAUSOLEUM_MINIGAME : areaId);
			var prevReq = day == 1 ? (chapter == "halloween" ? ["mvz2:level.prologue"] : ['mvz2:entered_$chapter']) : ['mvz2:level.${chapter}_${day - 1}'];

			var sp = makeDefaultSpec(full, short);
			sp.name = cnTitle;
			sp.chapter = chapter;
			sp.dayNumber = day;
			sp.areaId = dayArea;
			sp.stageType = isBoss ? "boss" : (isIZ ? "puzzle" : (isMini ? "minigame" : ((chapter == "castle" && day == 7) ? "special" : "normal")));
			sp.flags = flagsArr[day - 1];
			sp.wavesPerFlag = (chapter == "mountain" && day == 6) ? 7 : 10;
			sp.needBlueprints = !(isMini || isIZ || isBoss);
			sp.noEnergy = isMini || isBoss;
			sp.autoCollectAll = isIZ || (chapter == "halloween" && day == 6) || (chapter == "dream" && day == 6) || (chapter == "palace" && day == 6);
			sp.startEnergy = isIZ ? 150 : ((chapter == "halloween" && day == 6) ? 0 : 50);
			sp.music = isBoss ? bossFinalBgm : (isIZ ? VanillaIDs.BGM_PUZZLE : (isMini ? VanillaIDs.BGM_MINIGAME : AreaMechanics.getSpec(dayArea).musicId));
			sp.rewardId = rewards[day - 1];
			sp.clearNote = day == 10 ? chapter : "";
			sp.clearSound = isBoss ? VanillaIDs.BGM_FINAL_ITEM : VanillaIDs.BGM_WIN_MUSIC;
			sp.startTalk = 'mvz2:$short';
			sp.endTalk = (chapter == "mausoleum" && day == 10) ? "mvz2:zombie_scroll" : 'mvz2:${short}_over';
			sp.mapTalk = 'mvz2:${short}_map';
			sp.requiredUnlocks = prevReq;
			if (statuesArr != null && day - 1 < statuesArr.length) sp.initialStatues = statuesArr[day - 1];
			if (spawnersArr != null && day - 1 < spawnersArr.length) sp.initialSpawners = spawnersArr[day - 1];
			if (chapter == "halloween" && day == 6) {
				sp.fixedLoadout = [VanillaIDs.GLOWSTONE, VanillaIDs.OBSIDIAN, VanillaIDs.PUNCHTON];
				sp.areaPreset = "cloudy";
			}
			if (chapter == "halloween" && day == 2) sp.startTalk = "mvz2:starshard_tutorial";
			if (chapter == "halloween" && day == 8) sp.startTalk = "mvz2:seventh_slot";
			if (chapter == "castle" && day == 7) {
				sp.bossId = VanillaIDs.SEIJA;
				sp.bossHpTheme = "seija";
				sp.bossBgm = VanillaIDs.BGM_SEIJA;
			}
			if (isBoss) {
				sp.bossId = bossId;
				sp.bossPhase2Id = bossPhase2Id;
				sp.bossHpTheme = bossHpTheme;
				sp.bossBgm = bossFightBgm;
				if (chapter == "halloween" || chapter == "ship") sp.areaPreset = "cloudy";
			}
			addSpec(sp);
		}

		// Chapter Endless
		var endShort = '${chapter}_endless';
		var endSp = makeDefaultSpec('mvz2:$endShort', endShort);
		endSp.name = '${cnTitle}无尽';
		endSp.chapter = chapter;
		endSp.areaId = areaId;
		endSp.stageType = "endless";
		endSp.flags = 2;
		endSp.isEndless = true;
		endSp.needBlueprints = true;
		endSp.noEnergy = false;
		endSp.music = AreaMechanics.getSpec(areaId).musicId;
		endSp.requiredUnlocks = ['mvz2:level.${chapter}_11'];
		if (chapter == "halloween") endSp.initialStatues = 2;
		if (chapter == "mausoleum") endSp.initialSpawners = 1;
		addSpec(endSp);
	}

	function buildFallbackSpecs():Void {
		// 1. Prologue & Tutorials (4)
		for (spId in ["tutorial", "starshard_tutorial", "trigger_tutorial", "debug"]) {
			var s = makeDefaultSpec('mvz2:$spId', spId);
			s.stageType = "special";
			s.areaId = VanillaIDs.AREA_DAY;
			s.flags = 0;
			addSpec(s);
		}
		var pro = makeDefaultSpec(VanillaIDs.STAGE_PROLOGUE, "prologue");
		pro.name = "序章";
		pro.chapter = "prologue";
		pro.areaId = VanillaIDs.AREA_DAY;
		pro.flags = 1;
		pro.clearNote = "prologue";
		pro.startTalk = "mvz2:tutorial";
		pro.fixedLoadout = VanillaIDs.PROLOGUE_STARTERS.copy();
		addSpec(pro);

		// 2. All 7 Adventure Chapters + Endless (84 stages)
		addChapterDays(
			"halloween", "万圣夜", VanillaIDs.AREA_HALLOWEEN,
			[1, 1, 1, 1, 2, 2, 1, 2, 1, 2, 2],
			[
				VanillaIDs.SMALL_DISPENSER, VanillaIDs.MOONLIGHT_SENSOR, VanillaIDs.GLOWSTONE, VanillaIDs.PUNCHTON, "",
				VanillaIDs.TNT, VanillaIDs.SOUL_FURNACE, VanillaIDs.SILVENSER, VanillaIDs.MAGICHEST, "", ""
			],
			VanillaIDs.FRANKENSTEIN, "", "frankenstein", VanillaIDs.BGM_ULTIMATE_BATTLE, VanillaIDs.BGM_HALLOWEEN_BOSS, VanillaIDs.AREA_HALLOWEEN,
			[0, 3, 4, 5, 6, 0, 7, 8, 9, 10, 10], null
		);

		addChapterDays(
			"dream", "梦境世界", VanillaIDs.AREA_DREAM,
			[1, 2, 2, 1, 2, 2, 2, 3, 2, 3, 2],
			[
				VanillaIDs.LILY_PAD, VanillaIDs.DRIVENSER, VanillaIDs.GRAVITY_PAD, VanillaIDs.VORTEX_HOPPER, "",
				VanillaIDs.PISTENSER, VanillaIDs.TOTENSER, VanillaIDs.DREAM_CRYSTAL, VanillaIDs.DREAM_SILK, "", ""
			],
			VanillaIDs.SLENDERMAN, VanillaIDs.NIGHTMAREAPER, "nightmare", VanillaIDs.BGM_NIGHTMARE_FINAL, VanillaIDs.BGM_NIGHTMARE_BOSS, VanillaIDs.AREA_NIGHTMARE
		);

		addChapterDays(
			"castle", "辉针城", VanillaIDs.AREA_CASTLE,
			[1, 2, 2, 1, 2, 2, 2, 2, 2, 2, 2],
			[
				VanillaIDs.WOODEN_DROPPER, VanillaIDs.SPIKE_BLOCK, VanillaIDs.STONE_DROPPER, VanillaIDs.STONE_SHIELD, VanillaIDs.DIAMOND_SPIKES,
				VanillaIDs.GOLDEN_APPLE, VanillaIDs.THUNDER_DRUM, VanillaIDs.TESLA_COIL, VanillaIDs.GIANT_BOWL, "", ""
			],
			VanillaIDs.WITHER, "", "wither", VanillaIDs.BGM_CASTLE_FINAL, VanillaIDs.BGM_WITHER_BOSS, VanillaIDs.AREA_CASTLE
		);

		addChapterDays(
			"mausoleum", "梦殿大祀庙", VanillaIDs.AREA_MAUSOLEUM,
			[1, 1, 2, 2, 2, 0, 2, 3, 2, 3, 2],
			[
				VanillaIDs.NOTE_BLOCK, VanillaIDs.LIGHTNING_ORB, VanillaIDs.SPLITENSER, VanillaIDs.DEVOURER, VanillaIDs.COMMAND_BLOCK,
				VanillaIDs.HELLFIRE, VanillaIDs.NECROTOMBSTONE, VanillaIDs.BLACK_HOLE_BOMB, VanillaIDs.DESIRE_POT, "", ""
			],
			VanillaIDs.THE_GIANT, "", "the_giant", VanillaIDs.BGM_MAUSOLEUM_FINAL, VanillaIDs.BGM_MAUSOLEUM_BOSS, VanillaIDs.AREA_MAUSOLEUM,
			null, [0, 1, 2, 3, 4, 0, 5, 6, 7, 8, 8]
		);

		addChapterDays(
			"ship", "圣辇船", VanillaIDs.AREA_SHIP,
			[1, 2, 2, 2, 3, 2, 2, 3, 3, 3, 2],
			[
				VanillaIDs.GUNPOWDER_BARREL, VanillaIDs.TRIPLENSER, VanillaIDs.FIREWORK_DISPENSER, VanillaIDs.REPEATENSER, VanillaIDs.HIGH_FREQUENCY_PULSE_DISPENSER,
				VanillaIDs.BEACON, VanillaIDs.WOODEN_FAN, VanillaIDs.ELASTIC_CLOUD, VanillaIDs.JEWELED_PAGODA, "", ""
			],
			VanillaIDs.RED_DRAGON, "", "red_dragon", VanillaIDs.BGM_SHIP_FINAL, VanillaIDs.BGM_SHIP_BOSS, VanillaIDs.AREA_SHIP
		);

		addChapterDays(
			"palace", "地灵殿", VanillaIDs.AREA_PALACE,
			[1, 2, 2, 2, 2, 2, 2, 2, 2, 3, 2],
			[
				VanillaIDs.TRANSFENSER, VanillaIDs.GRAVELPULT, VanillaIDs.CURSED_CANDLE, VanillaIDs.STONE_EYE, VanillaIDs.BRICK_CANNON,
				VanillaIDs.COOLING_CELL, VanillaIDs.AMETHYST_PYLON, VanillaIDs.NUKE, VanillaIDs.NETHER_REACTOR_CORE, "", ""
			],
			VanillaIDs.LOCKED_CHEST, "", "locked_chest", VanillaIDs.BGM_PALACE_FINAL, VanillaIDs.BGM_PALACE_BOSS, VanillaIDs.AREA_PALACE
		);

		addChapterDays(
			"mountain", "妖怪之山", VanillaIDs.AREA_MOUNTAIN,
			[1, 2, 2, 2, 3, 2, 2, 3, 2, 3, 2],
			[
				VanillaIDs.MAPLEWHEEL, VanillaIDs.EJECTOR, VanillaIDs.TELEPORTER, VanillaIDs.ONBASHIRA, VanillaIDs.CAT_TL_MK_II,
				VanillaIDs.FREEZENSER, VanillaIDs.AUTOTRAP, VanillaIDs.NESTING_TNT, VanillaIDs.LOAN_SIGN, "", ""
			],
			VanillaIDs.KRAKEN, "", "kraken", VanillaIDs.BGM_MOUNTAIN_FINAL, VanillaIDs.BGM_MOUNTAIN_BOSS, VanillaIDs.AREA_MOUNTAIN
		);

		// 3. Arcade Minigames (6)
		var minigameRows:Array<{id:String, name:String, area:String, flags:Int, autoCol:Bool, preset:String, startE:Int}> = [
			{id: VanillaIDs.STAGE_WHACK_A_GHOST, name: "锤幽灵", area: VanillaIDs.AREA_HALLOWEEN, flags: 2, autoCol: true, preset: "cloudy", startE: 0},
			{id: VanillaIDs.STAGE_BREAKOUT, name: "打砖块", area: VanillaIDs.AREA_DREAM, flags: 2, autoCol: true, preset: "", startE: 50},
			{id: VanillaIDs.STAGE_BIG_TROUBLE_AND_LITTLE_ZOMBIE, name: "小僵尸大麻烦", area: VanillaIDs.AREA_CASTLE, flags: 2, autoCol: false, preset: "", startE: 50},
			{id: VanillaIDs.STAGE_UFO_BLITZ, name: "飞碟突袭", area: VanillaIDs.AREA_SHIP, flags: 4, autoCol: false, preset: "", startE: 50},
			{id: VanillaIDs.STAGE_HEAVY_WEAPON, name: "重火力", area: VanillaIDs.AREA_PALACE, flags: 3, autoCol: true, preset: "", startE: 50},
			{id: VanillaIDs.STAGE_PRIMAL_FORCE, name: "原始之力", area: VanillaIDs.AREA_MOUNTAIN, flags: 2, autoCol: false, preset: "", startE: 50}
		];
		for (m in minigameRows) {
			var s = makeDefaultSpec(m.id, shortId(m.id));
			s.name = m.name;
			s.chapter = "arcade";
			s.areaId = m.area;
			s.stageType = "minigame";
			s.flags = m.flags;
			s.startEnergy = m.startE;
			s.needBlueprints = false;
			s.noEnergy = true;
			s.autoCollectAll = m.autoCol;
			s.isMinigame = true;
			s.music = VanillaIDs.BGM_MINIGAME;
			s.areaPreset = m.preset;
			s.clearTrophy = true;
			if (m.id == VanillaIDs.STAGE_WHACK_A_GHOST) {
				s.fixedLoadout = [VanillaIDs.GLOWSTONE, VanillaIDs.OBSIDIAN, VanillaIDs.PUNCHTON];
			}
			addSpec(s);
		}

		// 4. Boss Revenges (7 — player chooses blueprints, no conveyor!)
		var revengeRows:Array<{id:String, name:String, area:String, boss:String, boss2:String, theme:String, bgm:String, bossBgm:String, preset:String, statues:Int, spawners:Int}> = [
			{id: VanillaIDs.STAGE_FRANKENSTEINS_REVENGE, name: "科学怪人的复仇", area: VanillaIDs.AREA_HALLOWEEN, boss: VanillaIDs.FRANKENSTEIN, boss2: "", theme: "frankenstein", bgm: VanillaIDs.BGM_ULTIMATE_BATTLE, bossBgm: VanillaIDs.BGM_HALLOWEEN_BOSS, preset: "cloudy", statues: 10, spawners: 0},
			{id: VanillaIDs.STAGE_NIGHTMARES_REVENGE, name: "梦魇的复仇", area: VanillaIDs.AREA_NIGHTMARE, boss: VanillaIDs.SLENDERMAN, boss2: VanillaIDs.NIGHTMAREAPER, theme: "nightmare", bgm: VanillaIDs.BGM_NIGHTMARE_FINAL, bossBgm: VanillaIDs.BGM_NIGHTMARE_BOSS, preset: "", statues: 0, spawners: 0},
			{id: VanillaIDs.STAGE_WITHERS_REVENGE, name: "凋灵的复仇", area: VanillaIDs.AREA_CASTLE, boss: VanillaIDs.WITHER, boss2: "", theme: "wither", bgm: VanillaIDs.BGM_CASTLE_FINAL, bossBgm: VanillaIDs.BGM_WITHER_BOSS, preset: "", statues: 0, spawners: 0},
			{id: VanillaIDs.STAGE_THE_GIANTS_REVENGE, name: "巨人的复仇", area: VanillaIDs.AREA_MAUSOLEUM, boss: VanillaIDs.THE_GIANT, boss2: "", theme: "the_giant", bgm: VanillaIDs.BGM_MAUSOLEUM_FINAL, bossBgm: VanillaIDs.BGM_MAUSOLEUM_BOSS, preset: "", statues: 0, spawners: 8},
			{id: VanillaIDs.STAGE_RED_DRAGONS_REVENGE, name: "红龙的复仇", area: VanillaIDs.AREA_SHIP, boss: VanillaIDs.RED_DRAGON, boss2: "", theme: "red_dragon", bgm: VanillaIDs.BGM_SHIP_FINAL, bossBgm: VanillaIDs.BGM_SHIP_BOSS, preset: "cloudy", statues: 0, spawners: 0},
			{id: VanillaIDs.STAGE_LOCKED_CHESTS_REVENGE, name: "上锁箱子的复仇", area: VanillaIDs.AREA_PALACE, boss: VanillaIDs.LOCKED_CHEST, boss2: "", theme: "locked_chest", bgm: VanillaIDs.BGM_PALACE_FINAL, bossBgm: VanillaIDs.BGM_PALACE_BOSS, preset: "", statues: 0, spawners: 0},
			{id: VanillaIDs.STAGE_KRAKENS_REVENGE, name: "克拉肯的复仇", area: VanillaIDs.AREA_MOUNTAIN, boss: VanillaIDs.KRAKEN, boss2: "", theme: "kraken", bgm: VanillaIDs.BGM_MOUNTAIN_FINAL, bossBgm: VanillaIDs.BGM_MOUNTAIN_BOSS, preset: "", statues: 0, spawners: 0}
		];
		for (r in revengeRows) {
			var s = makeDefaultSpec(r.id, shortId(r.id));
			s.name = r.name;
			s.chapter = "arcade";
			s.areaId = r.area;
			s.stageType = "minigame";
			s.flags = 2;
			s.needBlueprints = true;
			s.noEnergy = false;
			s.isBossRevenge = true;
			s.isNightmare = (r.area == VanillaIDs.AREA_NIGHTMARE);
			s.music = r.bgm;
			s.areaPreset = r.preset;
			s.initialStatues = r.statues;
			s.initialSpawners = r.spawners;
			s.bossId = r.boss;
			s.bossPhase2Id = r.boss2;
			s.bossHpTheme = r.theme;
			s.bossBgm = r.bossBgm;
			s.clearTrophy = true;
			s.clearSound = VanillaIDs.BGM_FINAL_ITEM;
			addSpec(s);
		}

		// 5. All 15 I-Zombie Puzzles + Debug
		var puzzles:Array<{id:String, name:String, endless:Bool}> = [
			{id: VanillaIDs.STAGE_PUZZLE_I_ZOMBIE, name: "我是僵尸", endless: false},
			{id: VanillaIDs.STAGE_PUZZLE_I_SKELETON, name: "我是骷髅", endless: false},
			{id: VanillaIDs.STAGE_PUZZLE_CAN_YOU_PASS_IT, name: "你能过关吗", endless: false},
			{id: VanillaIDs.STAGE_PUZZLE_ABSOLUTE_DEFENSE, name: "绝对防御", endless: false},
			{id: VanillaIDs.STAGE_PUZZLE_DEAD_BALLOON, name: "死亡气球", endless: false},
			{id: VanillaIDs.STAGE_PUZZLE_UNBREAKABLE, name: "牢不可破", endless: false},
			{id: VanillaIDs.STAGE_PUZZLE_MINECLEAR, name: "扫雷", endless: false},
			{id: VanillaIDs.STAGE_PUZZLE_FIRE_IN_THE_HOLE, name: "火力全开", endless: false},
			{id: VanillaIDs.STAGE_PUZZLE_ALL_YOUR_OBSERVES, name: "你的观察者都是我的了", endless: false},
			{id: VanillaIDs.STAGE_PUZZLE_I_ZOMBIE_ENDLESS, name: "我是僵尸无尽", endless: true},
			{id: VanillaIDs.STAGE_PUZZLE_AMONG_US, name: "在我们之中", endless: false},
			{id: VanillaIDs.STAGE_PUZZLE_IM_IN_CHARGE_NOW, name: "轮到我上场了", endless: false},
			{id: VanillaIDs.STAGE_PUZZLE_BREAK_APART, name: "四分五裂", endless: false},
			{id: VanillaIDs.STAGE_PUZZLE_CATZOMWARE, name: "僵尸猫病毒", endless: false},
			{id: VanillaIDs.STAGE_PUZZLE_I_ZOMBIE_ENDLESS_2, name: "我是僵尸无尽2", endless: true},
			{id: VanillaIDs.STAGE_I_ZOMBIE_DEBUG, name: "测试关卡", endless: false}
		];
		for (p in puzzles) {
			var s = makeDefaultSpec(p.id, shortId(p.id));
			s.name = p.name;
			s.chapter = "puzzle";
			s.areaId = VanillaIDs.AREA_MAUSOLEUM_MINIGAME;
			s.stageType = p.endless ? "puzzle_endless" : "puzzle";
			s.flags = 0;
			s.startEnergy = (p.id == VanillaIDs.STAGE_I_ZOMBIE_DEBUG) ? 9990 : 150;
			s.needBlueprints = false;
			s.autoCollectAll = true;
			s.isIZombie = true;
			s.isEndless = p.endless;
			s.music = VanillaIDs.BGM_PUZZLE;
			s.clearTrophy = (p.id != VanillaIDs.STAGE_I_ZOMBIE_DEBUG);
			addSpec(s);
		}
	}
}
