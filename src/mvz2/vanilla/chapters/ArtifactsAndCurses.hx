package mvz2.vanilla.chapters;

import pvzengine.level.Damage.DamageEffects;
import pvzengine.level.Damage.DamageInput;
import pvzengine.level.Entity;
import pvzengine.level.EntityTypes;
import pvzengine.level.LevelEngine;
import pvzengine.tools.Vec3;

typedef ArtifactMeta = {
	id:String,
	name:String,
	chapter:Int,
	unlockCondition:String,
	storePrice:Int,
	description:String
};

typedef CurseMeta = {
	id:String,
	name:String,
	chapter:Int,
	description:String
};

typedef DifficultyConfig = {
	id:String,
	name:String,
	value:Int,
	borderStyle:String,
	cartMoney:Int,
	normalMoneyFirst:Int,
	normalMoneyRerun:Int,
	trophyMoneyFirst:Int,
	trophyMoneyRerun:Int,
	bossMoneyFirst:Int,
	bossMoneyRerun:Int,
	conveyorSpeedMult:Float,
	starshardCarrierRateMult:Float,
	redstoneCarrierRateMult:Float,
	noCarts:Bool,
	spawnPointsPowerAdd:Float,
	frankensteinNoSteel:Bool,
	frankensteinInstantSteel:Bool,
	frankensteinSpeedMult:Float,
	witherRegen:Float,
	witherSkullWithers:Bool,
	nightmareaperTimeoutAdd:Int,
	nightmareaperSpinDmgAdd:Float,
	slendermanChoiceAdd:Int,
	slendermanMaxFateAdd:Int,
	slendermanMindSwap:Bool,
	crushingWallsSpeedAdd:Float,
	skeletonHorseJumpAdd:Int,
	wickedHermitStunAdd:Int,
	motherTerrorEggAdd:Int,
	parasitizedTerrorAdd:Int,
	napstablookParalysisAdd:Int,
	napstablookParalysisMult:Int,
	gunpowderDmgMult:Float,
	wispFlyDmgMult:Float,
	ghastDmgMult:Float,
	reverseSatelliteDmgAdd:Float,
	elasticCloudBounceMult:Float,
	zombieCatWispChance:Float,
	theGiantMalleable:Bool,
	redDragonFireRadiusMult:Float,
	redDragonGiantFireballSpeedMult:Float,
	redDragonTornadoCount:Int,
	lockedChestSpitEnemyId:String,
	lockedChestExtraStarshards:Int,
	mountainBossDropStoneAdd:Int,
	iZombieFurnaceRedstoneAdd:Int
};

/**
 * 1:1 MVZ2 release-0.7 Difficulty Rules (difficulties.xml + LevelEasyBuff.cs + LevelHardBuff.cs).
 */
class DifficultyRules {
	public static inline final EASY = "mvz2:easy";
	public static inline final NORMAL = "mvz2:normal";
	public static inline final HARD = "mvz2:hard";

	static final CONFIGS:Map<String, DifficultyConfig> = buildConfigs();

	static function buildConfigs():Map<String, DifficultyConfig> {
		var map = new Map<String, DifficultyConfig>();
		map.set(EASY, {
			id: EASY,
			name: "简单",
			value: -100,
			borderStyle: "bronze",
			cartMoney: 50,
			normalMoneyFirst: 0,
			normalMoneyRerun: 100,
			trophyMoneyFirst: 500,
			trophyMoneyRerun: 100,
			bossMoneyFirst: 5000,
			bossMoneyRerun: 100,
			conveyorSpeedMult: 1.5,
			starshardCarrierRateMult: 2.0,
			redstoneCarrierRateMult: 2.0,
			noCarts: false,
			spawnPointsPowerAdd: 0.0,
			frankensteinNoSteel: true,
			frankensteinInstantSteel: false,
			frankensteinSpeedMult: 1.0,
			witherRegen: 0.0,
			witherSkullWithers: false,
			nightmareaperTimeoutAdd: 900,
			nightmareaperSpinDmgAdd: -10.0,
			slendermanChoiceAdd: 1,
			slendermanMaxFateAdd: -1,
			slendermanMindSwap: false,
			crushingWallsSpeedAdd: -1.0,
			skeletonHorseJumpAdd: -1,
			wickedHermitStunAdd: 75,
			motherTerrorEggAdd: -1,
			parasitizedTerrorAdd: -1,
			napstablookParalysisAdd: -22,
			napstablookParalysisMult: 1,
			gunpowderDmgMult: 0.6666667,
			wispFlyDmgMult: 0.6666667,
			ghastDmgMult: 1.0,
			reverseSatelliteDmgAdd: -1.0,
			elasticCloudBounceMult: 1.0,
			zombieCatWispChance: 0.0,
			theGiantMalleable: false,
			redDragonFireRadiusMult: 1.0,
			redDragonGiantFireballSpeedMult: 1.0,
			redDragonTornadoCount: 1,
			lockedChestSpitEnemyId: "mvz2:zombie",
			lockedChestExtraStarshards: 0,
			mountainBossDropStoneAdd: 1,
			iZombieFurnaceRedstoneAdd: 1
		});
		map.set(NORMAL, {
			id: NORMAL,
			name: "普通",
			value: 0,
			borderStyle: "silver",
			cartMoney: 50,
			normalMoneyFirst: 0,
			normalMoneyRerun: 250,
			trophyMoneyFirst: 1000,
			trophyMoneyRerun: 250,
			bossMoneyFirst: 5000,
			bossMoneyRerun: 250,
			conveyorSpeedMult: 1.0,
			starshardCarrierRateMult: 1.0,
			redstoneCarrierRateMult: 1.0,
			noCarts: false,
			spawnPointsPowerAdd: 0.0,
			frankensteinNoSteel: false,
			frankensteinInstantSteel: false,
			frankensteinSpeedMult: 1.0,
			witherRegen: 1.0,
			witherSkullWithers: false,
			nightmareaperTimeoutAdd: 0,
			nightmareaperSpinDmgAdd: 0.0,
			slendermanChoiceAdd: 0,
			slendermanMaxFateAdd: 0,
			slendermanMindSwap: false,
			crushingWallsSpeedAdd: 0.0,
			skeletonHorseJumpAdd: 0,
			wickedHermitStunAdd: 0,
			motherTerrorEggAdd: 0,
			parasitizedTerrorAdd: 0,
			napstablookParalysisAdd: 0,
			napstablookParalysisMult: 1,
			gunpowderDmgMult: 1.0,
			wispFlyDmgMult: 1.0,
			ghastDmgMult: 1.0,
			reverseSatelliteDmgAdd: 0.0,
			elasticCloudBounceMult: 1.0,
			zombieCatWispChance: 25.0,
			theGiantMalleable: false,
			redDragonFireRadiusMult: 1.0,
			redDragonGiantFireballSpeedMult: 1.0,
			redDragonTornadoCount: 1,
			lockedChestSpitEnemyId: "mvz2:leather_capped_zombie",
			lockedChestExtraStarshards: 0,
			mountainBossDropStoneAdd: 0,
			iZombieFurnaceRedstoneAdd: 0
		});
		map.set(HARD, {
			id: HARD,
			name: "困难",
			value: 100,
			borderStyle: "gold",
			cartMoney: 50,
			normalMoneyFirst: 250,
			normalMoneyRerun: 1000,
			trophyMoneyFirst: 2000,
			trophyMoneyRerun: 1000,
			bossMoneyFirst: 5000,
			bossMoneyRerun: 1000,
			conveyorSpeedMult: 1.0,
			starshardCarrierRateMult: 1.0,
			redstoneCarrierRateMult: 1.0,
			noCarts: true,
			spawnPointsPowerAdd: 0.2,
			frankensteinNoSteel: false,
			frankensteinInstantSteel: true,
			frankensteinSpeedMult: 2.0,
			witherRegen: 1.0,
			witherSkullWithers: true,
			nightmareaperTimeoutAdd: -900,
			nightmareaperSpinDmgAdd: 10.0,
			slendermanChoiceAdd: -1,
			slendermanMaxFateAdd: 1,
			slendermanMindSwap: true,
			crushingWallsSpeedAdd: 1.0,
			skeletonHorseJumpAdd: 1,
			wickedHermitStunAdd: -75,
			motherTerrorEggAdd: 1,
			parasitizedTerrorAdd: 1,
			napstablookParalysisAdd: 0,
			napstablookParalysisMult: 2,
			gunpowderDmgMult: 2.0,
			wispFlyDmgMult: 2.0,
			ghastDmgMult: 2.0,
			reverseSatelliteDmgAdd: 1.0,
			elasticCloudBounceMult: 1.5,
			zombieCatWispChance: 100.0,
			theGiantMalleable: true,
			redDragonFireRadiusMult: 2.0,
			redDragonGiantFireballSpeedMult: 3.0,
			redDragonTornadoCount: 3,
			lockedChestSpitEnemyId: "mvz2:iron_helmetted_zombie",
			lockedChestExtraStarshards: 1,
			mountainBossDropStoneAdd: -1,
			iZombieFurnaceRedstoneAdd: -1
		});
		return map;
	}

	public static function normalizeId(id:String):String {
		if (id == null || id.length == 0) return NORMAL;
		var s = id.indexOf(":") >= 0 ? id : 'mvz2:$id';
		return CONFIGS.exists(s) ? s : NORMAL;
	}

	public static function getConfig(difficultyId:String):DifficultyConfig {
		var key = normalizeId(difficultyId);
		return CONFIGS.get(key);
	}

	public static function all():Array<DifficultyConfig> {
		return [CONFIGS.get(EASY), CONFIGS.get(NORMAL), CONFIGS.get(HARD)];
	}

	public static inline function noCarts(difficultyId:String):Bool return getConfig(difficultyId).noCarts;
	public static inline function frankensteinNoSteel(difficultyId:String):Bool return getConfig(difficultyId).frankensteinNoSteel;
	public static inline function frankensteinInstantSteel(difficultyId:String):Bool return getConfig(difficultyId).frankensteinInstantSteel;
	public static inline function frankensteinSpeedMult(difficultyId:String):Float return getConfig(difficultyId).frankensteinSpeedMult;
	public static inline function conveyorSpeedMult(difficultyId:String):Float return getConfig(difficultyId).conveyorSpeedMult;
	public static inline function spawnPointsPowerAdd(difficultyId:String):Float return getConfig(difficultyId).spawnPointsPowerAdd;

	/** Calculates stage clear money reward matching difficulties.xml (clearKind: "normal" | "trophy" | "boss") */
	public static function calcClearMoney(difficultyId:String, clearKind:String, isFirstClear:Bool, cartsRemaining:Int):Int {
		var cfg = getConfig(difficultyId);
		var stageBase = switch (clearKind) {
			case "boss": isFirstClear ? cfg.bossMoneyFirst : cfg.bossMoneyRerun;
			case "trophy": isFirstClear ? cfg.trophyMoneyFirst : cfg.trophyMoneyRerun;
			default: isFirstClear ? cfg.normalMoneyFirst : cfg.normalMoneyRerun;
		};
		return stageBase + Std.int(Math.max(0, cartsRemaining)) * cfg.cartMoney;
	}
}

/**
 * Complete 1:1 MVZ2 release-0.7 Artifacts (33) + Curses (7) + Difficulties (3) Manager.
 * Exposes clean hooks for LevelEngine, StageRegistry, and Chapter Behaviours without modifying existing Wave 1 files.
 */
class ArtifactManager {
	// Canonical Artifact IDs (all 33 from artifacts.xml)
	public static inline final ART_ALMANAC = "mvz2:almanac";
	public static inline final ART_HOE = "mvz2:hoe";
	public static inline final ART_DREAM_KEY = "mvz2:dream_key";
	public static inline final ART_THE_CREATURES_HEART = "mvz2:the_creatures_heart";
	public static inline final ART_SWEET_SLEEP_PILLOW = "mvz2:sweet_sleep_pillow";
	public static inline final ART_PAGODA_BRANCH = "mvz2:pagoda_branch";
	public static inline final ART_DREAM_BUTTERFLY = "mvz2:dream_butterfly";
	public static inline final ART_DARK_MATTER = "mvz2:dark_matter";
	public static inline final ART_BOTTLED_BLACKHOLE = "mvz2:bottled_blackhole";
	public static inline final ART_SMART_PHONE = "mvz2:smart_phone";
	public static inline final ART_INVERTED_MIRROR = "mvz2:inverted_mirror";
	public static inline final ART_MIRACLE_MALLET_REPLICA = "mvz2:miracle_mallet_replica";
	public static inline final ART_NETHER_STAR = "mvz2:nether_star";
	public static inline final ART_BROKEN_LANTERN = "mvz2:broken_lantern";
	public static inline final ART_MANIPULATIVE_TALISMANS = "mvz2:manipulative_talismans";
	public static inline final ART_GREEDY_VACUUM = "mvz2:greedy_vacuum";
	public static inline final ART_LIGHTBOMB = "mvz2:lightbomb";
	public static inline final ART_EYE_OF_THE_GIANT = "mvz2:eye_of_the_giant";
	public static inline final ART_UFO_TOY = "mvz2:ufo_toy";
	public static inline final ART_DOWSING_RODS = "mvz2:dowsing_rods";
	public static inline final ART_SORCERERS_SCROLL = "mvz2:sorcerers_scroll";
	public static inline final ART_DRAGON_TOOTH = "mvz2:dragon_tooth";
	public static inline final ART_COW_HORN = "mvz2:cow_horn";
	public static inline final ART_CONTROL_ROD = "mvz2:control_rod";
	public static inline final ART_GHOSTLY_CART = "mvz2:ghostly_cart";
	public static inline final ART_CENSER_OF_FORGOTTEN = "mvz2:censer_of_forgotten";
	public static inline final ART_BROKEN_LOCK = "mvz2:broken_lock";
	public static inline final ART_MAGMA_STONE = "mvz2:magma_stone";
	public static inline final ART_BUNBUNMARU_NEWSPAPER = "mvz2:bunbunmaru_newspaper";
	public static inline final ART_LILY_PLATFORM = "mvz2:lily_platform";
	public static inline final ART_EXTENDING_ARM = "mvz2:extending_arm";
	public static inline final ART_KRAKENS_TENTACLE = "mvz2:krakens_tentacle";
	public static inline final ART_GALE_LEAF = "mvz2:gale_leaf";

	// Canonical Curse IDs (all 7 from curses.xml)
	public static inline final CURSE_THE_CREATURES_BRAIN = "mvz2:the_creatures_brain";
	public static inline final CURSE_NIGHTMARES_TENTACLE = "mvz2:nightmares_tentacle";
	public static inline final CURSE_WITHERS_SKULL = "mvz2:withers_skull";
	public static inline final CURSE_THE_GIANTS_FLESH = "mvz2:the_giants_flesh";
	public static inline final CURSE_RED_DRAGONS_SCALE = "mvz2:red_dragons_scale";
	public static inline final CURSE_LOCKED_CHESTS_CHAINS = "mvz2:locked_chests_chains";
	public static inline final CURSE_KRAKENS_BACKPLATE = "mvz2:krakens_backplate";

	public static final ALL_ARTIFACTS:Array<ArtifactMeta> = [
		{id: ART_ALMANAC, name: "图鉴", chapter: 1, unlockCondition: "mvz2:level.halloween_5", storePrice: 0, description: "开局场上怪物池每2种怪 +25 初始能量"},
		{id: ART_HOE, name: "锄头", chapter: 1, unlockCondition: "store", storePrice: 1000, description: "秒杀每场战斗前 3 只敌方怪物"},
		{id: ART_DREAM_KEY, name: "梦境钥匙", chapter: 1, unlockCondition: "mvz2:level.halloween_11", storePrice: 0, description: "星之碎片大招回满器械血量且大招期间无敌"},
		{id: ART_THE_CREATURES_HEART, name: "怪物的心", chapter: 1, unlockCondition: "store", storePrice: 15000, description: "场上每有1个同类器械，该蓝图耗能 -5"},
		{id: ART_SWEET_SLEEP_PILLOW, name: "安眠枕", chapter: 2, unlockCondition: "mvz2:level.dream_2", storePrice: 0, description: "友方器械每秒恢复 10 耐久"},
		{id: ART_PAGODA_BRANCH, name: "槐树树枝", chapter: 2, unlockCondition: "store", storePrice: 3330, description: "开局 +2 星之碎片，但刷怪点数 +200%"},
		{id: ART_DREAM_BUTTERFLY, name: "梦蝶", chapter: 2, unlockCondition: "mvz2:level.dream_11", storePrice: 0, description: "刚放下的器械无敌 3 秒"},
		{id: ART_DARK_MATTER, name: "暗物质", chapter: 2, unlockCondition: "store", storePrice: 15000, description: "友方生产效率 ×200%，但敌人隐形"},
		{id: ART_BOTTLED_BLACKHOLE, name: "瓶装黑洞", chapter: 2, unlockCondition: "mvz2:artifact.bottled_blackhole", storePrice: 0, description: "每空1个蓝图槽位，友方器械伤害 +10%"},
		{id: ART_SMART_PHONE, name: "智能手机", chapter: 3, unlockCondition: "mvz2:kourindou_visited_castle", storePrice: 0, description: "最终波前每拥有10能量，通关结算 +10 金钱"},
		{id: ART_INVERTED_MIRROR, name: "倒置的镜子", chapter: 3, unlockCondition: "store", storePrice: 8880, description: "敌方发射的子弹可击中其他敌怪"},
		{id: ART_MIRACLE_MALLET_REPLICA, name: "万宝槌仿制品", chapter: 3, unlockCondition: "mvz2:level.castle_11", storePrice: 0, description: "周期召唤万宝槌击晕最前方敌怪"},
		{id: ART_NETHER_STAR, name: "下界之星", chapter: 3, unlockCondition: "store", storePrice: 15000, description: "每消耗4个星之碎片，自动生成1个星之碎片"},
		{id: ART_BROKEN_LANTERN, name: "破灯笼", chapter: 3, unlockCondition: "mvz2:artifact.broken_lantern", storePrice: 0, description: "发光友方器械攻速/产速 +25%，光照范围 ×50%"},
		{id: ART_MANIPULATIVE_TALISMANS, name: "控制灵符", chapter: 4, unlockCondition: "mvz2:level.mausoleum_3", storePrice: 0, description: "敌怪死亡倒下时 25% 概率复活并转为友方"},
		{id: ART_GREEDY_VACUUM, name: "贪婪吸尘器", chapter: 4, unlockCondition: "store", storePrice: 5550, description: "自动收集能量掉落物与星之碎片"},
		{id: ART_LIGHTBOMB, name: "圣光炸弹", chapter: 4, unlockCondition: "mvz2:level.mausoleum_11", storePrice: 0, description: "友方器械自爆时对全场敌怪造成等同该器械耗能的额外伤害"},
		{id: ART_EYE_OF_THE_GIANT, name: "巨人之眼", chapter: 4, unlockCondition: "store", storePrice: 15000, description: "友方器械伤害 ×200%，攻速 ×60%"},
		{id: ART_UFO_TOY, name: "飞碟玩具", chapter: 5, unlockCondition: "mvz2:level.ship_3", storePrice: 0, description: "拾取3个同色宝石后再生成1个同色宝石"},
		{id: ART_DOWSING_RODS, name: "探宝棒", chapter: 5, unlockCondition: "store", storePrice: 3330, description: "击杀敌怪 25% 额外掉落宝石/红石/随机蓝图"},
		{id: ART_SORCERERS_SCROLL, name: "魔人经卷", chapter: 5, unlockCondition: "mvz2:level.ship_11", storePrice: 0, description: "星之碎片改为格斗技 (横冲拳/下俯冲/上勾拳)"},
		{id: ART_DRAGON_TOOTH, name: "龙牙", chapter: 5, unlockCondition: "store", storePrice: 15000, description: "HP <= 50% 的敌人受到伤害 ×200%"},
		{id: ART_COW_HORN, name: "牛角", chapter: 5, unlockCondition: "mvz2:artifact.cow_horn", storePrice: 0, description: "一大波来临时重置全部蓝图冷却并免费 15 秒"},
		{id: ART_CONTROL_ROD, name: "控制棒", chapter: 6, unlockCondition: "mvz2:level.palace_3", storePrice: 0, description: "蓝图充能速度 ×150%，但敌怪死亡后自爆"},
		{id: ART_GHOSTLY_CART, name: "幽灵推车", chapter: 6, unlockCondition: "store", storePrice: 4440, description: "每 3 分钟刷新所有推车"},
		{id: ART_CENSER_OF_FORGOTTEN, name: "遗忘香炉", chapter: 6, unlockCondition: "mvz2:level.palace_11", storePrice: 0, description: "每 60 秒眩晕全场敌怪 10 秒"},
		{id: ART_BROKEN_LOCK, name: "损坏的挂锁", chapter: 6, unlockCondition: "store", storePrice: 15000, description: "友方器械被毁时返还蓝图，冷却 15 秒"},
		{id: ART_MAGMA_STONE, name: "岩浆石", chapter: 6, unlockCondition: "mvz2:artifact.magma_stone", storePrice: 0, description: "全场敌人受伤害 +50%"},
		{id: ART_BUNBUNMARU_NEWSPAPER, name: "文文。新闻", chapter: 7, unlockCondition: "mvz2:artifact.bunbunmaru_newspaper", storePrice: 0, description: "每 30 秒随机化全部蓝图耗能 [0..300]"},
		{id: ART_LILY_PLATFORM, name: "睡莲平台", chapter: 7, unlockCondition: "store", storePrice: 5550, description: "承载层器械 (睡莲/弹力云) 耗能 -25"},
		{id: ART_EXTENDING_ARM, name: "延展手臂", chapter: 7, unlockCondition: "mvz2:artifact.extending_arm", storePrice: 0, description: "友方器械伤害 ×75%，射程 +50%"},
		{id: ART_KRAKENS_TENTACLE, name: "克拉肯的触手", chapter: 7, unlockCondition: "store", storePrice: 15000, description: "友方器械攻速 ×150%，但子弹随机方向发射"},
		{id: ART_GALE_LEAF, name: "强风叶", chapter: 7, unlockCondition: "mvz2:artifact.gale_leaf", storePrice: 0, description: "所有敌怪持续向右缓慢推退"}
	];

	public static final ALL_CURSES:Array<CurseMeta> = [
		{id: CURSE_THE_CREATURES_BRAIN, name: "怪物的大脑", chapter: 1, description: "刷怪点数 +50%"},
		{id: CURSE_NIGHTMARES_TENTACLE, name: "梦魇的触手", chapter: 2, description: "星之碎片槽位 -2"},
		{id: CURSE_WITHERS_SKULL, name: "凋灵的头颅", chapter: 3, description: "友方器械最大生命 ×60%"},
		{id: CURSE_THE_GIANTS_FLESH, name: "巨人的肉块", chapter: 4, description: "敌方怪物最大生命 +25%"},
		{id: CURSE_RED_DRAGONS_SCALE, name: "红龙的鳞片", chapter: 5, description: "敌方受爆炸与火焰伤害 ×75%"},
		{id: CURSE_LOCKED_CHESTS_CHAINS, name: "上锁箱子的锁链", chapter: 6, description: "能量超过 500 时持续衰减"},
		{id: CURSE_KRAKENS_BACKPLATE, name: "克拉肯的护板", chapter: 7, description: "敌方怪物重量提升一级 (抗击退/拉扯)"}
	];

	public var difficultyId:String = DifficultyRules.NORMAL;
	public final equippedArtifacts:Array<String> = [];
	public final activeCurses:Array<String> = [];

	// Runtime counters & timers
	public var hoeKillsLeft:Int = 3;
	public var netherStarSpentCounter:Int = 0;
	public var cowHornFreeTicks:Int = 0;
	public var ghostlyCartTimer:Int = 5400;
	public var censerTimer:Int = 1800;
	public var brokenLockCooldown:Int = 0;
	public var newspaperTimer:Int = 900;
	public var malletTimer:Int = 300;
	public var smartPhonePreFinalEnergy:Int = 0;
	public var emptyBlueprintSlots:Int = 0;
	public var pendingBonusMoney:Int = 0;

	var energyDecayAccum:Float = 0.0;
	final ufoGemColorCounts:Map<String, Int> = new Map();
	final newspaperCostOverrides:Map<String, Int> = new Map();
	final tempInvulnTimers:Map<Int, Int> = new Map();
	final artifactHighlights:Map<String, Int> = new Map();

	public function new() {}

	public static function normalizeId(id:String):String {
		if (id == null || id.length == 0) return "";
		return id.indexOf(":") >= 0 ? id : 'mvz2:$id';
	}

	public static function getArtifactMeta(id:String):Null<ArtifactMeta> {
		var key = normalizeId(id);
		for (a in ALL_ARTIFACTS) if (a.id == key) return a;
		return null;
	}

	public static function getCurseMeta(id:String):Null<CurseMeta> {
		var key = normalizeId(id);
		for (c in ALL_CURSES) if (c.id == key) return c;
		return null;
	}

	public function setLoadout(artifacts:Array<String>, curses:Array<String>, difficulty:String = DifficultyRules.NORMAL, emptySlots:Int = 0):Void {
		equippedArtifacts.resize(0);
		if (artifacts != null) {
			for (a in artifacts) {
				var norm = normalizeId(a);
				if (norm.length > 0 && equippedArtifacts.indexOf(norm) < 0) equippedArtifacts.push(norm);
			}
		}
		activeCurses.resize(0);
		if (curses != null) {
			for (c in curses) {
				var norm = normalizeId(c);
				if (norm.length > 0 && activeCurses.indexOf(norm) < 0) activeCurses.push(norm);
			}
		}
		difficultyId = DifficultyRules.normalizeId(difficulty);
		emptyBlueprintSlots = Std.int(Math.max(0, emptySlots));
		reset();
	}

	public function reset():Void {
		hoeKillsLeft = 3;
		netherStarSpentCounter = 0;
		cowHornFreeTicks = 0;
		ghostlyCartTimer = 5400;
		censerTimer = 1800;
		brokenLockCooldown = 0;
		newspaperTimer = 900;
		malletTimer = 300;
		smartPhonePreFinalEnergy = 0;
		pendingBonusMoney = 0;
		energyDecayAccum = 0.0;
		ufoGemColorCounts.clear();
		newspaperCostOverrides.clear();
		tempInvulnTimers.clear();
		artifactHighlights.clear();
	}

	public inline function hasArtifact(id:String):Bool {
		return equippedArtifacts.indexOf(normalizeId(id)) >= 0;
	}

	public inline function hasCurse(id:String):Bool {
		return activeCurses.indexOf(normalizeId(id)) >= 0;
	}

	public inline function getDifficulty():DifficultyConfig {
		return DifficultyRules.getConfig(difficultyId);
	}

	public function highlight(artifactId:String, ticks:Int = 30):Void {
		artifactHighlights.set(normalizeId(artifactId), ticks);
	}

	public function getHighlightTicks(artifactId:String):Int {
		var v = artifactHighlights.get(normalizeId(artifactId));
		return v != null ? v : 0;
	}

	// ---- Lifecycle Hooks ----

	public function onLevelStart(level:LevelEngine):Void {
		reset();

		// 1. Almanac: +25 starting energy per 2 enemy types in stage spawn pool
		if (hasArtifact(ART_ALMANAC) && level.stage != null) {
			var bonus = Std.int(Math.floor(level.stage.spawnIds.length / 2)) * 25;
			if (bonus > 0) {
				level.addEnergy(bonus);
				highlight(ART_ALMANAC);
			}
		}

		// 2. Pagoda Branch: +2 starting starshards (with +200% spawn points via getSpawnPointsMultiplier)
		if (hasArtifact(ART_PAGODA_BRANCH)) {
			level.addStarshard(2);
			highlight(ART_PAGODA_BRANCH);
		}

		// 3. Greedy Vacuum: auto-collect pickups & starshards
		if (hasArtifact(ART_GREEDY_VACUUM)) {
			level.autoCollect = true;
			highlight(ART_GREEDY_VACUUM);
		}

		// 4. Nightmare's Tentacle curse: starshard slot count -2
		if (hasCurse(CURSE_NIGHTMARES_TENTACLE)) {
			level.maxStarshards = Std.int(Math.max(0, level.maxStarshards - 2));
			if (level.starshards > level.maxStarshards) level.starshards = level.maxStarshards;
		}

		// 5. Hard difficulty NO_CARTS: remove spawned carts if present
		if (DifficultyRules.noCarts(difficultyId)) {
			for (e in level.entities) {
				if (e.type == EntityTypes.CART && !e.removed) e.remove();
			}
		}

		// 6. Bunbunmaru Newspaper: initial cost randomization [0..300]
		if (hasArtifact(ART_BUNBUNMARU_NEWSPAPER)) {
			randomizeNewspaperCosts(level);
		}
	}

	public function onTick(level:LevelEngine):Void {
		if (level.paused || level.state != Playing) return;

		// Decay UI highlight counters
		for (k => t in artifactHighlights) {
			if (t <= 1) artifactHighlights.remove(k) else artifactHighlights.set(k, t - 1);
		}

		// Temporary invulnerability timers (Dream Butterfly 90t / Dream Key 120t)
		var expiredIds:Array<Int> = [];
		for (eid => rem in tempInvulnTimers) {
			if (rem <= 1) expiredIds.push(eid) else tempInvulnTimers.set(eid, rem - 1);
		}
		for (eid in expiredIds) {
			tempInvulnTimers.remove(eid);
			for (e in level.entities) {
				if (e.id == eid && !e.removed) {
					e.isInvincible = false;
					break;
				}
			}
		}

		// Sweet Sleep Pillow: heal friendly contraptions +10 HP/s (1/3 HP per tick)
		if (hasArtifact(ART_SWEET_SLEEP_PILLOW)) {
			var healPerTick = 10.0 / LevelEngine.TPS;
			for (e in level.entities) {
				if (!e.removed && !e.isDead && e.type == EntityTypes.PLANT && e.faction == 0 && e.health < e.maxHealth) {
					e.health = Math.min(e.maxHealth, e.health + healPerTick);
				}
			}
		}

		// Gale Leaf: slowly push all hostile enemies rightward (+0.08 px/tick, exact GaleLeaf.cs)
		if (hasArtifact(ART_GALE_LEAF)) {
			var maxX = level.area != null ? level.area.enemySpawnX + 40.0 : 1120.0;
			for (e in level.entities) {
				if (!e.removed && !e.isDead && e.type == EntityTypes.ENEMY && e.faction == 1) {
					e.position.x = Math.min(maxX, e.position.x + 0.08);
				}
			}
		}

		// Dark Matter: mark enemies with darkMatterHidden flag (rendering translucency/stealth)
		if (hasArtifact(ART_DARK_MATTER)) {
			for (e in level.entities) {
				if (!e.removed && !e.isDead && e.type == EntityTypes.ENEMY && e.faction == 1) {
					e.setField("darkMatterHidden", true);
				}
			}
		}

		// Cow Horn free-blueprint timer (450t after huge wave)
		if (cowHornFreeTicks > 0) cowHornFreeTicks--;

		// Broken Lock cooldown (450t)
		if (brokenLockCooldown > 0) brokenLockCooldown--;

		// Ghostly Cart: refresh missing lane carts every 3 minutes (5400t)
		if (hasArtifact(ART_GHOSTLY_CART) && !DifficultyRules.noCarts(difficultyId)) {
			ghostlyCartTimer--;
			if (ghostlyCartTimer <= 0) {
				ghostlyCartTimer = 5400;
				refreshCarts(level);
				highlight(ART_GHOSTLY_CART);
			}
		}

		// Censer of Forgotten: every 60s (1800t) stun all alive hostile enemies for 10s (300t)
		if (hasArtifact(ART_CENSER_OF_FORGOTTEN)) {
			censerTimer--;
			if (censerTimer <= 0) {
				censerTimer = 1800;
				var stunnedAny = false;
				for (e in level.entities) {
					if (!e.removed && !e.isDead && e.type == EntityTypes.ENEMY && e.faction == 1 && e.properties.getBool("mvz2:canDeactive", true)) {
						e.shockedTicks = Std.int(Math.max(e.shockedTicks, 300));
						e.setField("stunnedTicks", 300);
						e.velocity.x = 0;
						stunnedAny = true;
					}
				}
				if (stunnedAny) {
					level.playSound("stunned");
					highlight(ART_CENSER_OF_FORGOTTEN);
				}
			}
		}

		// Miracle Mallet Replica: periodically strike & stun frontmost hostile enemy
		if (hasArtifact(ART_MIRACLE_MALLET_REPLICA)) {
			malletTimer--;
			if (malletTimer <= 0) {
				malletTimer = 300;
				var front:Null<Entity> = null;
				for (e in level.entities) {
					if (!e.removed && !e.isDead && EntityTypes.isEnemyType(e.type) && e.faction == 1) {
						if (front == null || e.position.x < front.position.x) front = e;
					}
				}
				if (front != null) {
					front.takeDamage(new DamageInput(400.0, DamageEffects.CRUSH, null));
					if (!front.isDead && front.type == EntityTypes.ENEMY) {
						front.shockedTicks = Std.int(Math.max(front.shockedTicks, 90));
						front.setField("stunnedTicks", 90);
					}
					level.playSound("smash");
					level.spawnVfx("explosion", front.position.x, 36.0, front.position.z, 0xFFDD66, 48.0);
					level.screenShake(6, 10);
					highlight(ART_MIRACLE_MALLET_REPLICA);
				}
			}
		}

		// Bunbunmaru Newspaper: every 30s (900t) randomize blueprint costs in [0..300]
		if (hasArtifact(ART_BUNBUNMARU_NEWSPAPER)) {
			newspaperTimer--;
			if (newspaperTimer <= 0) {
				newspaperTimer = 900;
				randomizeNewspaperCosts(level);
				highlight(ART_BUNBUNMARU_NEWSPAPER);
			}
		}

		// Curse 6: Locked Chest's Chains — continuous energy decay (1/15 per tick) while energy > 500
		if (hasCurse(CURSE_LOCKED_CHESTS_CHAINS) && level.energy > 500) {
			energyDecayAccum += 1.0 / 15.0;
			if (energyDecayAccum >= 1.0) {
				var drop = Std.int(Math.floor(energyDecayAccum));
				energyDecayAccum -= drop;
				var target = Std.int(Math.max(500, level.energy - drop));
				level.energy = target;
			}
		} else {
			energyDecayAccum = 0.0;
		}
	}

	function refreshCarts(level:LevelEngine):Void {
		if (level.area == null) return;
		var cartId = level.area.cartId != null ? level.area.cartId.full : "mvz2:minecart";
		if (level.getEntityDefinition(cartId) == null) cartId = "mvz2:minecart";
		for (lane in 0...level.maxLaneCount) {
			var hasCart = false;
			for (e in level.entities) {
				if (!e.removed && !e.isDead && e.type == EntityTypes.CART && e.getLane() == lane) {
					hasCart = true;
					break;
				}
			}
			if (!hasCart) {
				level.spawn(cartId, new Vec3(level.gridLeftX - 42.0, 0, level.getEntityLaneZ(lane)));
			}
		}
	}

	function randomizeNewspaperCosts(level:LevelEngine):Void {
		newspaperCostOverrides.clear();
		for (sp in level.seedPacks) {
			var id = sp.entityDef.id.full;
			var cost = level.rng.nextInt(0, 13) * 25; // [0..300] in increments of 25
			newspaperCostOverrides.set(id, cost);
		}
	}

	// ---- Entity Spawn / Placement Hooks ----

	public function onContraptionPlaced(level:LevelEngine, entity:Entity):Void {
		if (entity == null || entity.type != EntityTypes.PLANT || entity.faction != 0) return;

		// Curse 3: Wither's Skull — friendly contraption max HP x60%
		if (hasCurse(CURSE_WITHERS_SKULL)) {
			entity.maxHealth *= 0.6;
			entity.health = Math.min(entity.health, entity.maxHealth);
		}

		// Artifact 7: Dream Butterfly — newly placed contraption invincible for 3s (90t)
		if (hasArtifact(ART_DREAM_BUTTERFLY)) {
			entity.isInvincible = true;
			tempInvulnTimers.set(entity.id, 90);
			highlight(ART_DREAM_BUTTERFLY);
		}

		// Artifact 14: Broken Lantern — light-emitting contraptions get 50% light range (+25% speed via multipliers)
		if (hasArtifact(ART_BROKEN_LANTERN) && entity.properties.getBool("mvz2:isLightSource", false)) {
			var lr = entity.properties.getVec3("mvz2:lightRange", new Vec3(80, 80, 80));
			entity.properties.set("mvz2:lightRange", new Vec3(lr.x * 0.5, lr.y * 0.5, lr.z * 0.5));
		}
	}

	public function onEnemySpawned(level:LevelEngine, enemy:Entity):Void {
		if (enemy == null || enemy.faction != 1 || !EntityTypes.isEnemyType(enemy.type)) return;

		// Curse 4: The Giant's Flesh — enemy max HP +25%
		if (hasCurse(CURSE_THE_GIANTS_FLESH)) {
			enemy.maxHealth *= 1.25;
			enemy.health = enemy.maxHealth;
		}

		// Curse 7: Kraken's Backplate — enemy mass +1 (knockback/pull resistance)
		if (hasCurse(CURSE_KRAKENS_BACKPLATE)) {
			var curMass = enemy.properties.getFloat("mvz2:mass", 0.0);
			enemy.properties.set("mvz2:mass", curMass + 1.0);
		}

		// Artifact 2: Hoe — instant-kills the first 3 regular enemies of each battle!
		if (hasArtifact(ART_HOE) && hoeKillsLeft > 0 && enemy.type == EntityTypes.ENEMY && !enemy.isInvincible) {
			hoeKillsLeft--;
			enemy.takeDamage(new DamageInput(1000000.0, DamageEffects.CRUSH | DamageEffects.IGNORE_ARMOR, null));
			level.playSound("smash");
			level.spawnVfx("hit", enemy.position.x, 36.0, enemy.position.z, 0xFFEEDD, 28.0);
			highlight(ART_HOE);
		}
	}

	// ---- Stat & Rule Query Hooks ----

	public function getContraptionDamageMultiplier(entity:Entity):Float {
		var mult = 1.0;
		if (hasArtifact(ART_BOTTLED_BLACKHOLE) && emptyBlueprintSlots > 0) {
			mult += 0.10 * emptyBlueprintSlots;
		}
		if (hasArtifact(ART_EYE_OF_THE_GIANT)) mult *= 2.0;
		if (hasArtifact(ART_EXTENDING_ARM)) mult *= 0.75;
		return mult;
	}

	public function getContraptionAttackSpeedMultiplier(entity:Entity):Float {
		var mult = 1.0;
		if (hasArtifact(ART_BROKEN_LANTERN) && entity.properties.getBool("mvz2:isLightSource", false)) mult *= 1.25;
		if (hasArtifact(ART_EYE_OF_THE_GIANT)) mult *= 0.6;
		if (hasArtifact(ART_KRAKENS_TENTACLE)) mult *= 1.5;
		return mult;
	}

	public function getContraptionProduceSpeedMultiplier(entity:Entity):Float {
		var mult = 1.0;
		if (hasArtifact(ART_DARK_MATTER)) mult *= 2.0;
		if (hasArtifact(ART_BROKEN_LANTERN) && entity.properties.getBool("mvz2:isLightSource", false)) mult *= 1.25;
		return mult;
	}

	public function getContraptionRangeMultiplier(entity:Entity):Float {
		return hasArtifact(ART_EXTENDING_ARM) ? 1.5 : 1.0;
	}

	public inline function shouldRandomizeProjectileDirection():Bool {
		return hasArtifact(ART_KRAKENS_TENTACLE);
	}

	public inline function canEnemyProjectileHitEnemies():Bool {
		return hasArtifact(ART_INVERTED_MIRROR);
	}

	public function getEnemyDamageTakenMultiplier(enemy:Entity, damageEffects:Int):Float {
		var mult = 1.0;
		if (hasArtifact(ART_DRAGON_TOOTH) && enemy.health <= enemy.maxHealth * 0.5) mult *= 2.0;
		if (hasArtifact(ART_MAGMA_STONE)) mult *= 1.5;
		if (hasCurse(CURSE_RED_DRAGONS_SCALE) && (damageEffects & (DamageEffects.EXPLOSION | DamageEffects.FIRE)) != 0) {
			mult *= 0.75;
		}
		return mult;
	}

	public function getSpawnPointsMultiplier():Float {
		var mult = 1.0;
		if (hasArtifact(ART_PAGODA_BRANCH)) mult += 2.0;
		if (hasCurse(CURSE_THE_CREATURES_BRAIN)) mult += 0.5;
		return mult;
	}

	public function getBlueprintCost(level:LevelEngine, entityDefId:String, baseCost:Int):Int {
		if (hasArtifact(ART_COW_HORN) && cowHornFreeTicks > 0) return 0;

		var cost = baseCost;
		if (hasArtifact(ART_BUNBUNMARU_NEWSPAPER) && newspaperCostOverrides.exists(entityDefId)) {
			cost = newspaperCostOverrides.get(entityDefId);
		}
		if (hasArtifact(ART_LILY_PLATFORM) && (entityDefId == "mvz2:lily_pad" || entityDefId == "mvz2:elastic_cloud")) {
			cost -= 25;
		}
		if (hasArtifact(ART_THE_CREATURES_HEART)) {
			var count = 0;
			for (e in level.entities) {
				if (!e.removed && !e.isDead && e.type == EntityTypes.PLANT && e.faction == 0 && e.definition.id.full == entityDefId) {
					count++;
				}
			}
			cost -= count * 5;
		}
		return cost < 0 ? 0 : cost;
	}

	public function getBlueprintRechargeSpeedMultiplier():Float {
		return hasArtifact(ART_CONTROL_ROD) ? 1.5 : 1.0;
	}

	// ---- Gameplay Event Hooks ----

	public function onHugeWave(level:LevelEngine):Void {
		// Artifact 23: Cow Horn — reset all blueprint cooldowns & make blueprints free for 15s (450t)
		if (hasArtifact(ART_COW_HORN)) {
			for (sp in level.seedPacks) sp.rechargeTicks = 0;
			cowHornFreeTicks = 450;
			level.playSound("sparkle");
			highlight(ART_COW_HORN);
		}
	}

	public function onFinalWaveStart(level:LevelEngine):Void {
		// Artifact 10: Smart Phone — snapshot energy before final wave (+10 money per 10 energy on clear)
		if (hasArtifact(ART_SMART_PHONE)) {
			smartPhonePreFinalEnergy = level.energy;
			highlight(ART_SMART_PHONE);
		}
	}

	public function onContraptionEvoked(level:LevelEngine, contraption:Entity):Void {
		// Artifact 3: Dream Key — Starshard evocation heals contraption to full & grants invulnerability
		if (hasArtifact(ART_DREAM_KEY) && contraption != null && !contraption.removed) {
			contraption.health = contraption.maxHealth;
			contraption.isInvincible = true;
			tempInvulnTimers.set(contraption.id, 120);
			highlight(ART_DREAM_KEY);
		}

		// Artifact 13: Nether Star — every 4 starshards spent spawns a free starshard
		if (hasArtifact(ART_NETHER_STAR)) {
			netherStarSpentCounter++;
			if (netherStarSpentCounter >= 4) {
				netherStarSpentCounter = 0;
				var pos = contraption != null ? contraption.position.clone() : new Vec3(600, 20, 240);
				if (level.getEntityDefinition("mvz2:starshard") != null) {
					level.spawn("mvz2:starshard", pos);
				} else {
					level.addStarshard(1);
				}
				level.playSound("starshard_appear");
				highlight(ART_NETHER_STAR);
			}
		}
	}

	/**
	 * Artifact 21: Sorcerer's Scroll — replaces Starshard evocation with 3 martial arts skills:
	 *   moveIndex 0 = Horizontal Rush Punch (1200 dmg + full-lane knockback)
	 *   moveIndex 1 = Dive Slam (1800 dmg in 1.5-grid radius = 120px)
	 *   moveIndex 2 = Uppercut (400 dmg + knockup in 2.5-grid radius = 200px)
	 */
	public function useSorcerersScrollSkill(level:LevelEngine, moveIndex:Int, x:Float, lane:Int):Bool {
		if (!hasArtifact(ART_SORCERERS_SCROLL) || level.starshards <= 0) return false;
		level.starshards--;
		var z = level.getEntityLaneZ(lane);
		var center = new Vec3(x, 0, z);

		switch (moveIndex) {
			case 0: // Horizontal Rush Punch
				for (e in level.entities) {
					if (e.removed || e.isDead || !EntityTypes.isEnemyType(e.type) || e.faction != 1) continue;
					if (e.getLane() == lane && e.position.x >= x - 40) {
						e.takeDamage(new DamageInput(1200.0, DamageEffects.CRUSH | DamageEffects.IGNORE_ARMOR, null));
						if (!e.isDead && e.type == EntityTypes.ENEMY) {
							e.position.x = Math.min(level.area.enemySpawnX, e.position.x + 160.0);
						}
					}
				}
				level.playSound("piston_out");
				level.spawnVfx("explosion", x + 80, 28, z, 0xFFAA33, 90);
			case 1: // Dive Slam (1.5-grid = 120px)
				for (e in level.entities) {
					if (e.removed || e.isDead || !EntityTypes.isEnemyType(e.type) || e.faction != 1) continue;
					if (center.distXZ(e.position) <= 120.0) {
						e.takeDamage(new DamageInput(1800.0, DamageEffects.EXPLOSION | DamageEffects.IGNORE_ARMOR, null));
					}
				}
				level.playSound("smash");
				level.spawnVfx("explosion", x, 24, z, 0xFF6622, 120);
				level.screenShake(10, 15);
			default: // Uppercut (2.5-grid = 200px knockup)
				for (e in level.entities) {
					if (e.removed || e.isDead || !EntityTypes.isEnemyType(e.type) || e.faction != 1) continue;
					if (center.distXZ(e.position) <= 200.0) {
						e.takeDamage(new DamageInput(400.0, DamageEffects.IGNORE_ARMOR, null));
						if (!e.isDead && e.type == EntityTypes.ENEMY) {
							e.velocity.y = 14.0;
							e.velocity.x = 6.0;
						}
					}
				}
				level.playSound("swing");
				level.spawnVfx("evoke", x, 32, z, 0xFFEE55, 160);
		}
		highlight(ART_SORCERERS_SCROLL);
		return true;
	}

	public function onContraptionExploded(level:LevelEngine, contraption:Entity):Void {
		// Artifact 17: Lightbomb — self-destructing contraptions deal their energy cost to ALL enemies on screen!
		if (hasArtifact(ART_LIGHTBOMB) && contraption != null && contraption.faction == 0) {
			var bonusDmg:Float = contraption.definition.getCost();
			if (bonusDmg > 0) {
				for (e in level.entities) {
					if (!e.removed && !e.isDead && EntityTypes.isEnemyType(e.type) && e.faction == 1) {
						e.takeDamage(new DamageInput(bonusDmg, DamageEffects.EXPLOSION | DamageEffects.IGNORE_ARMOR, contraption));
					}
				}
				level.spawnVfx("evoke", contraption.position.x, 40, contraption.position.z, 0xFFFFAA, 200);
				highlight(ART_LIGHTBOMB);
			}
		}
	}

	public function onContraptionDestroyed(level:LevelEngine, contraption:Entity):Void {
		// Artifact 27: Broken Lock — when friendly contraption dies, refund its blueprint (15s = 450t cooldown)
		if (hasArtifact(ART_BROKEN_LOCK) && brokenLockCooldown <= 0 && contraption != null && contraption.faction == 0) {
			brokenLockCooldown = 450;
			var id = contraption.definition.id.full;
			// Reset cooldown of matching seed pack + refund its energy cost as dropped blueprint value
			for (sp in level.seedPacks) {
				if (sp.entityDef.id.full == id) {
					sp.rechargeTicks = 0;
					break;
				}
			}
			level.addEnergy(contraption.definition.getCost());
			level.playSound("sparkle");
			level.spawnVfx("evoke", contraption.position.x, 24, contraption.position.z, 0xFFDD66, 36);
			highlight(ART_BROKEN_LOCK);
		}
	}

	public function onEnemyDied(level:LevelEngine, enemy:Entity):Void {
		if (enemy == null || enemy.type != EntityTypes.ENEMY || enemy.faction != 1) return;

		// Artifact 15: Manipulative Talismans — 25% chance to revive dead enemy as charmed ally!
		if (hasArtifact(ART_MANIPULATIVE_TALISMANS) && enemy.getField("talismanRevived") != true && level.rng.nextFloat() < 0.25) {
			var ally = level.spawn(enemy.definition.id.full, enemy.position.clone());
			if (ally != null) {
				ally.faction = 0;
				ally.faceLeft = false;
				ally.health = ally.maxHealth * 0.5;
				ally.setField("talismanRevived", true);
				level.playSound("magical");
				level.spawnVfx("evoke", ally.position.x, 32, ally.position.z, 0xAA66FF, 36);
				highlight(ART_MANIPULATIVE_TALISMANS);
			}
		}

		// Artifact 24: Control Rod — enemies explode on death (80px radius, 120 dmg)
		if (hasArtifact(ART_CONTROL_ROD)) {
			var center = enemy.position;
			for (target in level.entities) {
				if (target.removed || target.isDead || target.type != EntityTypes.PLANT) continue;
				if (center.distXZ(target.position) <= 80.0) {
					target.takeDamage(new DamageInput(120.0, DamageEffects.EXPLOSION | DamageEffects.MUTE, enemy));
				}
			}
			level.playSound("explosion1");
			level.spawnVfx("explosion", center.x, 24, center.z, 0xFF5522, 80);
		}

		// Artifact 20: Dowsing Rods — 25% extra loot drop (35% emerald, 9% ruby, 1% diamond, 30% 3x redstone, 25% blueprint bonus)
		if (hasArtifact(ART_DOWSING_RODS) && level.rng.nextFloat() < 0.25) {
			var roll = level.rng.nextInt(0, 100);
			if (roll < 35) {
				pendingBonusMoney += 10; // Emerald
				onGemCollected(level, "emerald", enemy.position.x, enemy.position.z);
			} else if (roll < 44) {
				pendingBonusMoney += 50; // Ruby
				onGemCollected(level, "ruby", enemy.position.x, enemy.position.z);
			} else if (roll < 45) {
				pendingBonusMoney += 500; // Diamond
				onGemCollected(level, "diamond", enemy.position.x, enemy.position.z);
			} else if (roll < 75) {
				for (_ in 0...3) {
					var rs = level.spawn("mvz2:redstone", new Vec3(enemy.position.x, 12, enemy.position.z));
					if (rs != null) rs.velocity.set(level.rng.nextRange(-2.0, 2.0), 5.0, 0);
				}
			} else {
				// Free recharge on a random cooling seedpack
				if (level.seedPacks.length > 0) {
					var sp = level.seedPacks[level.rng.nextInt(0, level.seedPacks.length)];
					sp.rechargeTicks = 0;
				}
			}
			highlight(ART_DOWSING_RODS);
		}
	}

	/** Artifact 19: UFO Toy — every 3 gems of the same color collected yields 1 bonus gem of that color! */
	public function onGemCollected(level:LevelEngine, gemColor:String, x:Float, z:Float):Bool {
		if (!hasArtifact(ART_UFO_TOY)) return false;
		var cur = ufoGemColorCounts.exists(gemColor) ? ufoGemColorCounts.get(gemColor) : 0;
		cur++;
		if (cur >= 3) {
			ufoGemColorCounts.set(gemColor, 0);
			pendingBonusMoney += switch (gemColor) {
				case "diamond": 500;
				case "ruby": 50;
				default: 10;
			};
			level.playSound("sparkle");
			level.spawnVfx("evoke", x, 20, z, 0x66FFCC, 28);
			highlight(ART_UFO_TOY);
			return true;
		}
		ufoGemColorCounts.set(gemColor, cur);
		return false;
	}

	public function calcStageClearMoney(level:LevelEngine, clearKind:String, isFirstClear:Bool):Int {
		var cartsLeft = 0;
		for (e in level.entities) {
			if (!e.removed && !e.isDead && e.type == EntityTypes.CART && !e.isTriggered) cartsLeft++;
		}
		var baseMoney = DifficultyRules.calcClearMoney(difficultyId, clearKind, isFirstClear, cartsLeft);
		var smartPhoneBonus = hasArtifact(ART_SMART_PHONE) ? Std.int(Math.floor(smartPhonePreFinalEnergy / 10)) * 10 : 0;
		return baseMoney + smartPhoneBonus + pendingBonusMoney;
	}
}
