package mvz2.data;

import haxe.DynamicAccess;
import haxe.Json;
import mvz2.vanilla.VanillaIDs;

typedef SaveData = {
	clearedStages:Array<String>,
	unlockedContraptions:Array<String>,
	unlockedChapters:Array<String>,
	seenTalks:Array<String>,
	currentChapter:String,
	// Wave 2 full persistent profile / store / artifacts / curses / endless / stats / settings
	money:Int,
	purchasedProducts:Array<String>,
	unlockedArtifacts:Array<String>,
	unlockedCurses:Array<String>,
	equippedArtifacts:Array<String>,
	activeCurses:Array<String>,
	difficulty:String,
	blueprintSlots:Int,
	starshardSlots:Int,
	artifactSlots:Int,
	stageClearDifficulties:DynamicAccess<String>,
	endlessRecords:DynamicAccess<Int>,
	endlessSnapshots:DynamicAccess<String>,
	unlockedAchievements:Array<String>,
	statsData:DynamicAccess<Dynamic>,
	playTimeSeconds:Float,
	bgmVolume:Float,
	sfxVolume:Float,
	bloodAndGore:Bool,
	autoCollect:Bool,
	skipTalk:Bool,
	profileName:String
};

/**
 * Persistent local adventure progression & unlock manager (replaces BSON/UserData with clean JSON save).
 * Tracks cleared stages, unlocked contraption blueprints, chapters, dialogues, store purchases,
 * artifacts, curses, difficulty, endless records/snapshots, achievements, stats, and settings.
 */
class SaveManager {
	public static inline final SAVE_PATH:String = "mvz2_save.json";

	public var data:SaveData;

	public function new() {
		data = makeDefault();
	}

	public static function makeDefault():SaveData {
		return {
			clearedStages: [],
			unlockedContraptions: VanillaIDs.PROLOGUE_STARTERS.copy(),
			unlockedChapters: ["prologue"],
			seenTalks: [],
			currentChapter: "prologue",
			money: 0,
			purchasedProducts: [],
			unlockedArtifacts: [],
			unlockedCurses: [],
			equippedArtifacts: [],
			activeCurses: [],
			difficulty: "normal",
			blueprintSlots: 6,
			starshardSlots: 3,
			artifactSlots: 1,
			stageClearDifficulties: {},
			endlessRecords: {},
			endlessSnapshots: {},
			unlockedAchievements: [],
			statsData: {},
			playTimeSeconds: 0.0,
			bgmVolume: 0.8,
			sfxVolume: 0.9,
			bloodAndGore: true,
			autoCollect: false,
			skipTalk: false,
			profileName: "史蒂夫"
		};
	}

	static function readStrArray(v:Dynamic, fallback:Array<String>):Array<String> {
		if (v == null || !Std.isOfType(v, Array)) return fallback;
		var arr:Array<Dynamic> = cast v;
		return [for (item in arr) Std.string(item)];
	}

	static function readInt(v:Dynamic, fallback:Int):Int {
		if (v == null) return fallback;
		if (Std.isOfType(v, Int)) return (v : Int);
		if (Std.isOfType(v, Float)) return Std.int((v : Float));
		var p = Std.parseInt(Std.string(v));
		return p != null ? p : fallback;
	}

	static function readFloat(v:Dynamic, fallback:Float):Float {
		if (v == null) return fallback;
		if (Std.isOfType(v, Float) || Std.isOfType(v, Int)) return (v : Float);
		var p = Std.parseFloat(Std.string(v));
		return Math.isNaN(p) ? fallback : p;
	}

	static function readBool(v:Dynamic, fallback:Bool):Bool {
		if (v == null) return fallback;
		if (Std.isOfType(v, Bool)) return (v : Bool);
		return v == true || Std.string(v) == "true";
	}

	public function load():Void {
		#if sys
		try {
			if (sys.FileSystem.exists(SAVE_PATH)) {
				var raw = sys.io.File.getContent(SAVE_PATH);
				var parsed:Dynamic = Json.parse(raw);
				if (parsed != null && parsed.clearedStages != null && parsed.unlockedContraptions != null) {
					data = {
						clearedStages: readStrArray(parsed.clearedStages, []),
						unlockedContraptions: readStrArray(parsed.unlockedContraptions, VanillaIDs.PROLOGUE_STARTERS.copy()),
						unlockedChapters: readStrArray(parsed.unlockedChapters, ["prologue"]),
						seenTalks: readStrArray(parsed.seenTalks, []),
						currentChapter: parsed.currentChapter != null ? Std.string(parsed.currentChapter) : "prologue",
						money: readInt(parsed.money, 0),
						purchasedProducts: readStrArray(parsed.purchasedProducts, []),
						unlockedArtifacts: readStrArray(parsed.unlockedArtifacts, []),
						unlockedCurses: readStrArray(parsed.unlockedCurses, []),
						equippedArtifacts: readStrArray(parsed.equippedArtifacts, []),
						activeCurses: readStrArray(parsed.activeCurses, []),
						difficulty: parsed.difficulty != null ? Std.string(parsed.difficulty) : "normal",
						blueprintSlots: readInt(parsed.blueprintSlots, 6),
						starshardSlots: readInt(parsed.starshardSlots, 3),
						artifactSlots: readInt(parsed.artifactSlots, 1),
						stageClearDifficulties: parsed.stageClearDifficulties != null ? cast parsed.stageClearDifficulties : {},
						endlessRecords: parsed.endlessRecords != null ? cast parsed.endlessRecords : {},
						endlessSnapshots: parsed.endlessSnapshots != null ? cast parsed.endlessSnapshots : {},
						unlockedAchievements: readStrArray(parsed.unlockedAchievements, []),
						statsData: parsed.statsData != null ? cast parsed.statsData : {},
						playTimeSeconds: readFloat(parsed.playTimeSeconds, 0.0),
						bgmVolume: readFloat(parsed.bgmVolume, 0.8),
						sfxVolume: readFloat(parsed.sfxVolume, 0.9),
						bloodAndGore: readBool(parsed.bloodAndGore, true),
						autoCollect: readBool(parsed.autoCollect, false),
						skipTalk: readBool(parsed.skipTalk, false),
						profileName: parsed.profileName != null ? Std.string(parsed.profileName) : "史蒂夫"
					};
					// Only the unlock-all button could grant these late chapters in older saves.
					if (isChapterUnlocked("mountain") && isChapterUnlocked("palace")) unlockMainlineFlags();
					return;
				}
			}
		} catch (_:Dynamic) {}
		#end
		data = makeDefault();
	}

	public function save():Void {
		#if sys
		try {
			sys.io.File.saveContent(SAVE_PATH, Json.stringify(data, null, "  "));
		} catch (_:Dynamic) {}
		#end
	}

	public function resetProgress():Void {
		data = makeDefault();
		save();
	}

	public function unlockAllForFreePlay():Void {
		for (id in VanillaIDs.ALL_UNLOCKED_CONTRAPTIONS) unlockContraption(id);
		for (ch in ["prologue", "halloween", "dream", "castle", "mausoleum", "ship", "palace", "mountain"]) {
			unlockChapter(ch);
		}
		for (art in VanillaIDs.ALL_ARTIFACTS) {
			if (data.unlockedArtifacts.indexOf(art) < 0) data.unlockedArtifacts.push(art);
		}
		for (cur in VanillaIDs.ALL_CURSES) {
			if (data.unlockedCurses.indexOf(cur) < 0) data.unlockedCurses.push(cur);
		}
		if (data.blueprintSlots < 10) data.blueprintSlots = 10;
		if (data.starshardSlots < 5) data.starshardSlots = 5;
		if (data.artifactSlots < 3) data.artifactSlots = 3;
		unlockMainlineFlags();
		save();
	}

	function unlockMainlineFlags():Void {
		for (stage in mainline) {
			if (!isStageCleared(stage.stageId)) data.clearedStages.push(stage.stageId);
		}
		if (data.currentChapter == "prologue") data.currentChapter = "halloween";
	}

	public function isMapStageUnlocked(stage:TalkData.StageMainlineMeta):Bool {
		if (stage == null) return false;
		for (flag in stage.requiredUnlocks) {
			if (!StringTools.startsWith(flag, "mvz2:level.") || !isStageCleared("mvz2:" + flag.substr("mvz2:level.".length))) return false;
		}
		return true;
	}

	public function isStageCleared(stageId:String):Bool {
		return data.clearedStages.indexOf(stageId) >= 0;
	}

	public function isContraptionUnlocked(id:String):Bool {
		return data.unlockedContraptions.indexOf(id) >= 0;
	}

	public function isChapterUnlocked(chapterId:String):Bool {
		return data.unlockedChapters.indexOf(chapterId) >= 0;
	}

	public function hasSeenTalk(groupId:String):Bool {
		return data.seenTalks.indexOf(groupId) >= 0;
	}

	public function markTalkSeen(groupId:String):Void {
		if (groupId.length > 0 && data.seenTalks.indexOf(groupId) < 0) {
			data.seenTalks.push(groupId);
			save();
		}
	}

	public function unlockContraption(id:String):Bool {
		if (id.length == 0) return false;
		if (data.unlockedContraptions.indexOf(id) < 0) {
			data.unlockedContraptions.push(id);
			return true;
		}
		return false;
	}

	public function unlockChapter(chapterId:String):Bool {
		if (chapterId.length == 0) return false;
		if (data.unlockedChapters.indexOf(chapterId) < 0) {
			data.unlockedChapters.push(chapterId);
			return true;
		}
		return false;
	}

	// ---- Money & Store Products ----

	public inline function getMoney():Int return data.money;

	public function addMoney(amount:Int):Void {
		if (amount == 0) return;
		data.money += amount;
		if (data.money < 0) data.money = 0;
		save();
	}

	public function spendMoney(amount:Int):Bool {
		if (amount < 0 || data.money < amount) return false;
		data.money -= amount;
		save();
		return true;
	}

	public function hasPurchasedProduct(productId:String):Bool {
		return data.purchasedProducts.indexOf(productId) >= 0;
	}

	public function purchaseProduct(productId:String, cost:Int = 0):Bool {
		if (productId == null || productId.length == 0) return false;
		if (cost > 0 && data.money < cost) return false;
		if (cost > 0) data.money -= cost;
		if (data.purchasedProducts.indexOf(productId) < 0) {
			data.purchasedProducts.push(productId);
		}
		// Apply slot upgrades if standard store product flags are passed
		if (StringTools.startsWith(productId, "mvz2:blueprint_slot.") || productId == "blueprint_slot") {
			if (data.blueprintSlots < 10) data.blueprintSlots++;
		} else if (StringTools.startsWith(productId, "mvz2:starshard_slot.") || productId == "starshard_slot") {
			if (data.starshardSlots < 5) data.starshardSlots++;
		} else if (StringTools.startsWith(productId, "mvz2:artifact_slot.") || productId == "artifact_slot") {
			if (data.artifactSlots < 3) data.artifactSlots++;
		} else if (StringTools.startsWith(productId, "mvz2:contraption.")) {
			unlockContraption("mvz2:" + productId.substr("mvz2:contraption.".length));
		} else if (StringTools.startsWith(productId, "mvz2:artifact.")) {
			unlockArtifact("mvz2:" + productId.substr("mvz2:artifact.".length));
		}
		save();
		return true;
	}

	// ---- Artifacts, Curses & Difficulty ----

	public function unlockArtifact(id:String):Bool {
		if (id == null || id.length == 0) return false;
		var norm = id.indexOf(":") >= 0 ? id : 'mvz2:$id';
		if (data.unlockedArtifacts.indexOf(norm) < 0) {
			data.unlockedArtifacts.push(norm);
			save();
			return true;
		}
		return false;
	}

	public function isArtifactUnlocked(id:String):Bool {
		if (id == null || id.length == 0) return false;
		var norm = id.indexOf(":") >= 0 ? id : 'mvz2:$id';
		return data.unlockedArtifacts.indexOf(norm) >= 0;
	}

	public function setEquippedArtifacts(ids:Array<String>):Void {
		data.equippedArtifacts = [];
		var limit = data.artifactSlots > 0 ? data.artifactSlots : 1;
		for (id in ids) {
			if (data.equippedArtifacts.length >= limit) break;
			var norm = id.indexOf(":") >= 0 ? id : 'mvz2:$id';
			if (data.equippedArtifacts.indexOf(norm) < 0) data.equippedArtifacts.push(norm);
		}
		save();
	}

	public inline function getEquippedArtifacts():Array<String> return data.equippedArtifacts;

	public function unlockCurse(id:String):Bool {
		if (id == null || id.length == 0) return false;
		var norm = id.indexOf(":") >= 0 ? id : 'mvz2:$id';
		if (data.unlockedCurses.indexOf(norm) < 0) {
			data.unlockedCurses.push(norm);
			save();
			return true;
		}
		return false;
	}

	public function isCurseUnlocked(id:String):Bool {
		if (id == null || id.length == 0) return false;
		var norm = id.indexOf(":") >= 0 ? id : 'mvz2:$id';
		return data.unlockedCurses.indexOf(norm) >= 0;
	}

	public function setActiveCurses(ids:Array<String>):Void {
		data.activeCurses = [];
		for (id in ids) {
			var norm = id.indexOf(":") >= 0 ? id : 'mvz2:$id';
			if (data.activeCurses.indexOf(norm) < 0) data.activeCurses.push(norm);
		}
		save();
	}

	public inline function getActiveCurses():Array<String> return data.activeCurses;

	public inline function getDifficulty():String return data.difficulty;

	public function setDifficulty(diff:String):Void {
		var d = diff != null ? diff.toLowerCase() : "normal";
		if (d == "mvz2:easy") d = "easy";
		else if (d == "mvz2:hard") d = "hard";
		else if (d == "mvz2:normal") d = "normal";
		if (d != "easy" && d != "normal" && d != "hard") d = "normal";
		data.difficulty = d;
		save();
	}

	static function difficultyRank(diff:String):Int {
		return switch (diff) {
			case "hard", "mvz2:hard": 3;
			case "normal", "mvz2:normal": 2;
			case "easy", "mvz2:easy": 1;
			default: 0;
		};
	}

	public function recordStageClearDifficulty(stageId:String, diff:String):Void {
		if (stageId == null || stageId.length == 0) return;
		var existing = data.stageClearDifficulties.get(stageId);
		if (existing == null || difficultyRank(diff) > difficultyRank(existing)) {
			data.stageClearDifficulties.set(stageId, diff);
			save();
		}
	}

	public function getStageClearDifficulty(stageId:String):Null<String> {
		return data.stageClearDifficulties.get(stageId);
	}

	// ---- Endless Records & Snapshots ----

	public function getEndlessRecord(stageId:String):Int {
		var v = data.endlessRecords.get(stageId);
		return v != null ? v : 0;
	}

	public function setEndlessRecord(stageId:String, flags:Int):Bool {
		if (stageId == null || stageId.length == 0 || flags <= getEndlessRecord(stageId)) return false;
		data.endlessRecords.set(stageId, flags);
		save();
		return true;
	}

	public function saveEndlessSnapshot(stageId:String, json:String):Void {
		if (stageId == null || stageId.length == 0) return;
		data.endlessSnapshots.set(stageId, json);
		save();
	}

	public function getEndlessSnapshot(stageId:String):Null<String> {
		return data.endlessSnapshots.get(stageId);
	}

	public function clearEndlessSnapshot(stageId:String):Void {
		if (data.endlessSnapshots.exists(stageId)) {
			data.endlessSnapshots.remove(stageId);
			save();
		}
	}

	// ---- Achievements, Stats & Settings ----

	public function unlockAchievement(achievementId:String):Bool {
		if (achievementId == null || achievementId.length == 0) return false;
		if (data.unlockedAchievements.indexOf(achievementId) < 0) {
			data.unlockedAchievements.push(achievementId);
			save();
			return true;
		}
		return false;
	}

	public function isAchievementUnlocked(achievementId:String):Bool {
		return data.unlockedAchievements.indexOf(achievementId) >= 0;
	}

	public function addStat(category:String, entryId:String, delta:Int = 1):Int {
		if (category == null || entryId == null || delta == 0) return 0;
		var catObj:DynamicAccess<Int> = cast data.statsData.get(category);
		if (catObj == null) {
			catObj = {};
			data.statsData.set(category, catObj);
		}
		var prev = catObj.get(entryId);
		var next = (prev != null ? prev : 0) + delta;
		catObj.set(entryId, next);
		return next;
	}

	public function getStat(category:String, entryId:String):Int {
		var catObj:DynamicAccess<Int> = cast data.statsData.get(category);
		if (catObj == null) return 0;
		var v = catObj.get(entryId);
		return v != null ? v : 0;
	}

	public function getStatCategoryTotal(category:String):Int {
		var catObj:DynamicAccess<Int> = cast data.statsData.get(category);
		if (catObj == null) return 0;
		var total = 0;
		for (k in catObj.keys()) {
			var v = catObj.get(k);
			if (v != null) total += v;
		}
		return total;
	}

	public function addPlayTime(seconds:Float):Void {
		if (seconds > 0) data.playTimeSeconds += seconds;
	}

	public function setVolumes(bgm:Float, sfx:Float):Void {
		data.bgmVolume = Math.max(0.0, Math.min(1.0, bgm));
		data.sfxVolume = Math.max(0.0, Math.min(1.0, sfx));
		save();
	}

	public function setSettings(?bloodAndGore:Bool, ?autoCollect:Bool, ?skipTalk:Bool):Void {
		if (bloodAndGore != null) data.bloodAndGore = bloodAndGore;
		if (autoCollect != null) data.autoCollect = autoCollect;
		if (skipTalk != null) data.skipTalk = skipTalk;
		save();
	}

	public function setProfileName(name:String):Void {
		if (name != null && StringTools.trim(name).length > 0) {
			data.profileName = StringTools.trim(name);
			save();
		}
	}

	/** Records stage clear, unlocks reward blueprint / curse / next chapter, records difficulty, and persists to disk! */
	public function markStageCleared(stageId:String, ?rewardContraptionId:String):Void {
		if (data.clearedStages.indexOf(stageId) < 0) {
			data.clearedStages.push(stageId);
		}
		recordStageClearDifficulty(stageId, data.difficulty);
		if (rewardContraptionId != null && rewardContraptionId.length > 0) {
			unlockContraption(rewardContraptionId);
		}

		// Canonical 7-Chapter reward & chapter progression chain matching stages.xml!
		var reward = STAGE_REWARDS.get(stageId);
		if (reward != null) unlockContraption(reward);

		switch (stageId) {
			case VanillaIDs.STAGE_PROLOGUE:
				unlockChapter("halloween");
				data.currentChapter = "halloween";
			case VanillaIDs.STAGE_HALLOWEEN_11:
				unlockChapter("dream");
				unlockArtifact(VanillaIDs.ART_ALMANAC);
				unlockCurse(VanillaIDs.CURSE_THE_CREATURES_BRAIN);
				data.currentChapter = "dream";
			case VanillaIDs.STAGE_DREAM_11:
				unlockChapter("castle");
				unlockArtifact(VanillaIDs.ART_DREAM_KEY);
				unlockCurse(VanillaIDs.CURSE_NIGHTMARES_TENTACLE);
				data.currentChapter = "castle";
			case VanillaIDs.STAGE_CASTLE_11:
				unlockChapter("mausoleum");
				unlockCurse(VanillaIDs.CURSE_WITHERS_SKULL);
				data.currentChapter = "mausoleum";
			case VanillaIDs.STAGE_MAUSOLEUM_11:
				unlockChapter("ship");
				unlockCurse(VanillaIDs.CURSE_THE_GIANTS_FLESH);
				data.currentChapter = "ship";
			case VanillaIDs.STAGE_SHIP_11:
				unlockChapter("palace");
				unlockCurse(VanillaIDs.CURSE_RED_DRAGONS_SCALE);
				data.currentChapter = "palace";
			case VanillaIDs.STAGE_PALACE_11:
				unlockChapter("mountain");
				unlockCurse(VanillaIDs.CURSE_LOCKED_CHESTS_CHAINS);
				data.currentChapter = "mountain";
			case VanillaIDs.STAGE_MOUNTAIN_11:
				unlockCurse(VanillaIDs.CURSE_KRAKENS_BACKPLATE);
			default:
		}
		save();
	}

	static final STAGE_REWARDS:Map<String, String> = [
		// Chapter 1: Halloween
		VanillaIDs.STAGE_HALLOWEEN_1 => VanillaIDs.SMALL_DISPENSER,
		VanillaIDs.STAGE_HALLOWEEN_2 => VanillaIDs.MOONLIGHT_SENSOR,
		VanillaIDs.STAGE_HALLOWEEN_3 => VanillaIDs.GLOWSTONE,
		VanillaIDs.STAGE_HALLOWEEN_4 => VanillaIDs.PUNCHTON,
		VanillaIDs.STAGE_HALLOWEEN_6 => VanillaIDs.TNT,
		VanillaIDs.STAGE_HALLOWEEN_7 => VanillaIDs.SOUL_FURNACE,
		VanillaIDs.STAGE_HALLOWEEN_8 => VanillaIDs.SILVENSER,
		VanillaIDs.STAGE_HALLOWEEN_9 => VanillaIDs.MAGICHEST,
		// Chapter 2: Dream
		VanillaIDs.STAGE_DREAM_1 => VanillaIDs.LILY_PAD,
		VanillaIDs.STAGE_DREAM_2 => VanillaIDs.DRIVENSER,
		VanillaIDs.STAGE_DREAM_3 => VanillaIDs.GRAVITY_PAD,
		VanillaIDs.STAGE_DREAM_4 => VanillaIDs.VORTEX_HOPPER,
		VanillaIDs.STAGE_DREAM_6 => VanillaIDs.PISTENSER,
		VanillaIDs.STAGE_DREAM_7 => VanillaIDs.TOTENSER,
		VanillaIDs.STAGE_DREAM_8 => VanillaIDs.DREAM_CRYSTAL,
		VanillaIDs.STAGE_DREAM_9 => VanillaIDs.DREAM_SILK,
		// Chapter 3: Castle
		VanillaIDs.STAGE_CASTLE_1 => VanillaIDs.WOODEN_DROPPER,
		VanillaIDs.STAGE_CASTLE_2 => VanillaIDs.SPIKE_BLOCK,
		VanillaIDs.STAGE_CASTLE_3 => VanillaIDs.STONE_DROPPER,
		VanillaIDs.STAGE_CASTLE_4 => VanillaIDs.STONE_SHIELD,
		VanillaIDs.STAGE_CASTLE_5 => VanillaIDs.DIAMOND_SPIKES,
		VanillaIDs.STAGE_CASTLE_6 => VanillaIDs.GOLDEN_APPLE,
		VanillaIDs.STAGE_CASTLE_7 => VanillaIDs.THUNDER_DRUM,
		VanillaIDs.STAGE_CASTLE_8 => VanillaIDs.TESLA_COIL,
		VanillaIDs.STAGE_CASTLE_9 => VanillaIDs.GIANT_BOWL,
		// Chapter 4: Mausoleum
		VanillaIDs.STAGE_MAUSOLEUM_1 => VanillaIDs.NOTE_BLOCK,
		VanillaIDs.STAGE_MAUSOLEUM_2 => VanillaIDs.LIGHTNING_ORB,
		VanillaIDs.STAGE_MAUSOLEUM_3 => VanillaIDs.SPLITENSER,
		VanillaIDs.STAGE_MAUSOLEUM_4 => VanillaIDs.DEVOURER,
		VanillaIDs.STAGE_MAUSOLEUM_5 => VanillaIDs.COMMAND_BLOCK,
		VanillaIDs.STAGE_MAUSOLEUM_6 => VanillaIDs.HELLFIRE,
		VanillaIDs.STAGE_MAUSOLEUM_7 => VanillaIDs.NECROTOMBSTONE,
		VanillaIDs.STAGE_MAUSOLEUM_8 => VanillaIDs.BLACK_HOLE_BOMB,
		VanillaIDs.STAGE_MAUSOLEUM_9 => VanillaIDs.DESIRE_POT,
		// Chapter 5: Ship
		VanillaIDs.STAGE_SHIP_1 => VanillaIDs.GUNPOWDER_BARREL,
		VanillaIDs.STAGE_SHIP_2 => VanillaIDs.TRIPLENSER,
		VanillaIDs.STAGE_SHIP_3 => VanillaIDs.FIREWORK_DISPENSER,
		VanillaIDs.STAGE_SHIP_4 => VanillaIDs.REPEATENSER,
		VanillaIDs.STAGE_SHIP_5 => VanillaIDs.HIGH_FREQUENCY_PULSE_DISPENSER,
		VanillaIDs.STAGE_SHIP_6 => VanillaIDs.BEACON,
		VanillaIDs.STAGE_SHIP_7 => VanillaIDs.WOODEN_FAN,
		VanillaIDs.STAGE_SHIP_8 => VanillaIDs.ELASTIC_CLOUD,
		VanillaIDs.STAGE_SHIP_9 => VanillaIDs.JEWELED_PAGODA,
		// Chapter 6: Palace
		VanillaIDs.STAGE_PALACE_1 => VanillaIDs.TRANSFENSER,
		VanillaIDs.STAGE_PALACE_2 => VanillaIDs.GRAVELPULT,
		VanillaIDs.STAGE_PALACE_3 => VanillaIDs.CURSED_CANDLE,
		VanillaIDs.STAGE_PALACE_4 => VanillaIDs.STONE_EYE,
		VanillaIDs.STAGE_PALACE_5 => VanillaIDs.BRICK_CANNON,
		VanillaIDs.STAGE_PALACE_6 => VanillaIDs.COOLING_CELL,
		VanillaIDs.STAGE_PALACE_7 => VanillaIDs.AMETHYST_PYLON,
		VanillaIDs.STAGE_PALACE_8 => VanillaIDs.NUKE,
		VanillaIDs.STAGE_PALACE_9 => VanillaIDs.NETHER_REACTOR_CORE,
		// Chapter 7: Mountain
		VanillaIDs.STAGE_MOUNTAIN_1 => VanillaIDs.MAPLEWHEEL,
		VanillaIDs.STAGE_MOUNTAIN_2 => VanillaIDs.EJECTOR,
		VanillaIDs.STAGE_MOUNTAIN_3 => VanillaIDs.TELEPORTER,
		VanillaIDs.STAGE_MOUNTAIN_4 => VanillaIDs.ONBASHIRA,
		VanillaIDs.STAGE_MOUNTAIN_5 => VanillaIDs.CAT_TL_MK_II,
		VanillaIDs.STAGE_MOUNTAIN_6 => VanillaIDs.FREEZENSER,
		VanillaIDs.STAGE_MOUNTAIN_7 => VanillaIDs.AUTOTRAP,
		VanillaIDs.STAGE_MOUNTAIN_8 => VanillaIDs.NESTING_TNT,
		VanillaIDs.STAGE_MOUNTAIN_9 => VanillaIDs.LOAN_SIGN
	];

	static final mainline = [
		{areaId: VanillaIDs.AREA_DAY, stageId: VanillaIDs.STAGE_PROLOGUE, chapter: "prologue"},
		// Chapter 1: Halloween
		{areaId: VanillaIDs.AREA_HALLOWEEN, stageId: VanillaIDs.STAGE_HALLOWEEN_1, chapter: "halloween"},
		{areaId: VanillaIDs.AREA_HALLOWEEN, stageId: VanillaIDs.STAGE_HALLOWEEN_2, chapter: "halloween"},
		{areaId: VanillaIDs.AREA_HALLOWEEN, stageId: VanillaIDs.STAGE_HALLOWEEN_3, chapter: "halloween"},
		{areaId: VanillaIDs.AREA_HALLOWEEN, stageId: VanillaIDs.STAGE_HALLOWEEN_4, chapter: "halloween"},
		{areaId: VanillaIDs.AREA_HALLOWEEN, stageId: VanillaIDs.STAGE_HALLOWEEN_5, chapter: "halloween"},
		{areaId: VanillaIDs.AREA_HALLOWEEN, stageId: VanillaIDs.STAGE_HALLOWEEN_6, chapter: "halloween"},
		{areaId: VanillaIDs.AREA_HALLOWEEN, stageId: VanillaIDs.STAGE_HALLOWEEN_7, chapter: "halloween"},
		{areaId: VanillaIDs.AREA_HALLOWEEN, stageId: VanillaIDs.STAGE_HALLOWEEN_8, chapter: "halloween"},
		{areaId: VanillaIDs.AREA_HALLOWEEN, stageId: VanillaIDs.STAGE_HALLOWEEN_9, chapter: "halloween"},
		{areaId: VanillaIDs.AREA_HALLOWEEN, stageId: VanillaIDs.STAGE_HALLOWEEN_10, chapter: "halloween"},
		{areaId: VanillaIDs.AREA_HALLOWEEN, stageId: VanillaIDs.STAGE_HALLOWEEN_11, chapter: "halloween"},
		// Chapter 2: Dream
		{areaId: VanillaIDs.AREA_DREAM, stageId: VanillaIDs.STAGE_DREAM_1, chapter: "dream"},
		{areaId: VanillaIDs.AREA_DREAM, stageId: VanillaIDs.STAGE_DREAM_2, chapter: "dream"},
		{areaId: VanillaIDs.AREA_DREAM, stageId: VanillaIDs.STAGE_DREAM_3, chapter: "dream"},
		{areaId: VanillaIDs.AREA_DREAM, stageId: VanillaIDs.STAGE_DREAM_4, chapter: "dream"},
		{areaId: VanillaIDs.AREA_DREAM, stageId: VanillaIDs.STAGE_DREAM_5, chapter: "dream"},
		{areaId: VanillaIDs.AREA_DREAM, stageId: VanillaIDs.STAGE_DREAM_6, chapter: "dream"},
		{areaId: VanillaIDs.AREA_DREAM, stageId: VanillaIDs.STAGE_DREAM_7, chapter: "dream"},
		{areaId: VanillaIDs.AREA_DREAM, stageId: VanillaIDs.STAGE_DREAM_8, chapter: "dream"},
		{areaId: VanillaIDs.AREA_DREAM, stageId: VanillaIDs.STAGE_DREAM_9, chapter: "dream"},
		{areaId: VanillaIDs.AREA_DREAM, stageId: VanillaIDs.STAGE_DREAM_10, chapter: "dream"},
		{areaId: VanillaIDs.AREA_NIGHTMARE, stageId: VanillaIDs.STAGE_DREAM_11, chapter: "dream"},
		// Chapter 3: Castle
		{areaId: VanillaIDs.AREA_CASTLE, stageId: VanillaIDs.STAGE_CASTLE_1, chapter: "castle"},
		{areaId: VanillaIDs.AREA_CASTLE, stageId: VanillaIDs.STAGE_CASTLE_2, chapter: "castle"},
		{areaId: VanillaIDs.AREA_CASTLE, stageId: VanillaIDs.STAGE_CASTLE_3, chapter: "castle"},
		{areaId: VanillaIDs.AREA_CASTLE, stageId: VanillaIDs.STAGE_CASTLE_4, chapter: "castle"},
		{areaId: VanillaIDs.AREA_CASTLE, stageId: VanillaIDs.STAGE_CASTLE_5, chapter: "castle"},
		{areaId: VanillaIDs.AREA_CASTLE, stageId: VanillaIDs.STAGE_CASTLE_6, chapter: "castle"},
		{areaId: VanillaIDs.AREA_CASTLE, stageId: VanillaIDs.STAGE_CASTLE_7, chapter: "castle"},
		{areaId: VanillaIDs.AREA_CASTLE, stageId: VanillaIDs.STAGE_CASTLE_8, chapter: "castle"},
		{areaId: VanillaIDs.AREA_CASTLE, stageId: VanillaIDs.STAGE_CASTLE_9, chapter: "castle"},
		{areaId: VanillaIDs.AREA_CASTLE, stageId: VanillaIDs.STAGE_CASTLE_10, chapter: "castle"},
		{areaId: VanillaIDs.AREA_CASTLE, stageId: VanillaIDs.STAGE_CASTLE_11, chapter: "castle"},
		// Chapter 4: Mausoleum
		{areaId: VanillaIDs.AREA_MAUSOLEUM, stageId: VanillaIDs.STAGE_MAUSOLEUM_1, chapter: "mausoleum"},
		{areaId: VanillaIDs.AREA_MAUSOLEUM, stageId: VanillaIDs.STAGE_MAUSOLEUM_2, chapter: "mausoleum"},
		{areaId: VanillaIDs.AREA_MAUSOLEUM, stageId: VanillaIDs.STAGE_MAUSOLEUM_3, chapter: "mausoleum"},
		{areaId: VanillaIDs.AREA_MAUSOLEUM, stageId: VanillaIDs.STAGE_MAUSOLEUM_4, chapter: "mausoleum"},
		{areaId: VanillaIDs.AREA_MAUSOLEUM, stageId: VanillaIDs.STAGE_MAUSOLEUM_5, chapter: "mausoleum"},
		{areaId: VanillaIDs.AREA_MAUSOLEUM_MINIGAME, stageId: VanillaIDs.STAGE_MAUSOLEUM_6, chapter: "mausoleum"},
		{areaId: VanillaIDs.AREA_MAUSOLEUM, stageId: VanillaIDs.STAGE_MAUSOLEUM_7, chapter: "mausoleum"},
		{areaId: VanillaIDs.AREA_MAUSOLEUM, stageId: VanillaIDs.STAGE_MAUSOLEUM_8, chapter: "mausoleum"},
		{areaId: VanillaIDs.AREA_MAUSOLEUM, stageId: VanillaIDs.STAGE_MAUSOLEUM_9, chapter: "mausoleum"},
		{areaId: VanillaIDs.AREA_MAUSOLEUM, stageId: VanillaIDs.STAGE_MAUSOLEUM_10, chapter: "mausoleum"},
		{areaId: VanillaIDs.AREA_MAUSOLEUM, stageId: VanillaIDs.STAGE_MAUSOLEUM_11, chapter: "mausoleum"},
		// Chapter 5: Ship
		{areaId: VanillaIDs.AREA_SHIP, stageId: VanillaIDs.STAGE_SHIP_1, chapter: "ship"},
		{areaId: VanillaIDs.AREA_SHIP, stageId: VanillaIDs.STAGE_SHIP_2, chapter: "ship"},
		{areaId: VanillaIDs.AREA_SHIP, stageId: VanillaIDs.STAGE_SHIP_3, chapter: "ship"},
		{areaId: VanillaIDs.AREA_SHIP, stageId: VanillaIDs.STAGE_SHIP_4, chapter: "ship"},
		{areaId: VanillaIDs.AREA_SHIP, stageId: VanillaIDs.STAGE_SHIP_5, chapter: "ship"},
		{areaId: VanillaIDs.AREA_SHIP, stageId: VanillaIDs.STAGE_SHIP_6, chapter: "ship"},
		{areaId: VanillaIDs.AREA_SHIP, stageId: VanillaIDs.STAGE_SHIP_7, chapter: "ship"},
		{areaId: VanillaIDs.AREA_SHIP, stageId: VanillaIDs.STAGE_SHIP_8, chapter: "ship"},
		{areaId: VanillaIDs.AREA_SHIP, stageId: VanillaIDs.STAGE_SHIP_9, chapter: "ship"},
		{areaId: VanillaIDs.AREA_SHIP, stageId: VanillaIDs.STAGE_SHIP_10, chapter: "ship"},
		{areaId: VanillaIDs.AREA_SHIP, stageId: VanillaIDs.STAGE_SHIP_11, chapter: "ship"},
		// Chapter 6: Palace
		{areaId: VanillaIDs.AREA_PALACE, stageId: VanillaIDs.STAGE_PALACE_1, chapter: "palace"},
		{areaId: VanillaIDs.AREA_PALACE, stageId: VanillaIDs.STAGE_PALACE_2, chapter: "palace"},
		{areaId: VanillaIDs.AREA_PALACE, stageId: VanillaIDs.STAGE_PALACE_3, chapter: "palace"},
		{areaId: VanillaIDs.AREA_PALACE, stageId: VanillaIDs.STAGE_PALACE_4, chapter: "palace"},
		{areaId: VanillaIDs.AREA_PALACE, stageId: VanillaIDs.STAGE_PALACE_5, chapter: "palace"},
		{areaId: VanillaIDs.AREA_PALACE, stageId: VanillaIDs.STAGE_PALACE_6, chapter: "palace"},
		{areaId: VanillaIDs.AREA_PALACE, stageId: VanillaIDs.STAGE_PALACE_7, chapter: "palace"},
		{areaId: VanillaIDs.AREA_PALACE, stageId: VanillaIDs.STAGE_PALACE_8, chapter: "palace"},
		{areaId: VanillaIDs.AREA_PALACE, stageId: VanillaIDs.STAGE_PALACE_9, chapter: "palace"},
		{areaId: VanillaIDs.AREA_PALACE, stageId: VanillaIDs.STAGE_PALACE_10, chapter: "palace"},
		{areaId: VanillaIDs.AREA_PALACE, stageId: VanillaIDs.STAGE_PALACE_11, chapter: "palace"},
		// Chapter 7: Mountain
		{areaId: VanillaIDs.AREA_MOUNTAIN, stageId: VanillaIDs.STAGE_MOUNTAIN_1, chapter: "mountain"},
		{areaId: VanillaIDs.AREA_MOUNTAIN, stageId: VanillaIDs.STAGE_MOUNTAIN_2, chapter: "mountain"},
		{areaId: VanillaIDs.AREA_MOUNTAIN, stageId: VanillaIDs.STAGE_MOUNTAIN_3, chapter: "mountain"},
		{areaId: VanillaIDs.AREA_MOUNTAIN, stageId: VanillaIDs.STAGE_MOUNTAIN_4, chapter: "mountain"},
		{areaId: VanillaIDs.AREA_MOUNTAIN, stageId: VanillaIDs.STAGE_MOUNTAIN_5, chapter: "mountain"},
		{areaId: VanillaIDs.AREA_MOUNTAIN, stageId: VanillaIDs.STAGE_MOUNTAIN_6, chapter: "mountain"},
		{areaId: VanillaIDs.AREA_MOUNTAIN, stageId: VanillaIDs.STAGE_MOUNTAIN_7, chapter: "mountain"},
		{areaId: VanillaIDs.AREA_MOUNTAIN, stageId: VanillaIDs.STAGE_MOUNTAIN_8, chapter: "mountain"},
		{areaId: VanillaIDs.AREA_MOUNTAIN, stageId: VanillaIDs.STAGE_MOUNTAIN_9, chapter: "mountain"},
		{areaId: VanillaIDs.AREA_MOUNTAIN, stageId: VanillaIDs.STAGE_MOUNTAIN_10, chapter: "mountain"},
		{areaId: VanillaIDs.AREA_MOUNTAIN, stageId: VanillaIDs.STAGE_MOUNTAIN_11, chapter: "mountain"}
	];

	public function getNextMainlineStage():{areaId:String, stageId:String, chapter:String} {
		for (c in mainline) {
			if (!isStageCleared(c.stageId)) return c;
		}
		return mainline[mainline.length - 1];
	}
}
