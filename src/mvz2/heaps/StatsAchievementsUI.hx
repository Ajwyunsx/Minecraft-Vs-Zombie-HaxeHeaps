package mvz2.heaps;

import h2d.Bitmap;
import h2d.Graphics;
import h2d.Mask;
import h2d.Object;
import h2d.ScaleGrid;
import h2d.Text;
import h2d.Tile;
import mvz2.data.SaveManager;
import mvz2.data.TalkData.StageMainlineMeta;

typedef StatCategoryMeta = {
	id:String,
	name:String,
	type:String, // "entity" | "stage"
	operation:String // "sum" | "max"
};

typedef StatDirectMeta = {
	id:String,
	name:String
};

typedef AchievementMetaDef = {
	id:String,
	name:String,
	description:String,
	iconRef:String,
	isNotify:Bool,
	requiredGroups:Array<String>,
	accentColor:Int
};

typedef ArtifactMetaDef = {
	id:String,
	name:String,
	tooltip:String,
	spriteRef:String,
	chapterLabel:String,
	unlockCondition:String,
	accentColor:Int
};

typedef CurseMetaDef = {
	id:String,
	name:String,
	tooltip:String,
	spriteRef:String,
	buffId:String,
	unlockCondition:String,
	accentColor:Int
};

typedef DifficultyMetaDef = {
	id:String,
	name:String,
	value:Int,
	summary:String,
	accentColor:Int
};

enum AchievementFilter {
	All;
	Earned;
	Locked;
}

enum SelectorSubTab {
	Artifacts;
	Curses;
}

/**
 * Shared defensive XML metadata loaders & sprite fallback helpers for
 * StatsUI, AchievementsUI, AchievementToastUI, and ArtifactSelectorPanel.
 * Automatically parses metas/stats.xml, achievements.xml, artifacts.xml, curses.xml,
 * and difficulties.xml if present in HeapsPort/res/metas/, falling back cleanly to
 * complete 1:1 MVZ2 release-0.7 tables so everything works immediately with zero missing assets.
 */
class StatsAchievementsUI {
	static final tileCache:Map<String, Null<Tile>> = new Map();

	public static function tryLoadSpriteRef(spriteRef:String):Null<Tile> {
		if (spriteRef == null || spriteRef.length == 0) return null;
		if (tileCache.exists(spriteRef)) return tileCache.get(spriteRef);
		var clean = spriteRef;
		var colon = clean.indexOf(":");
		if (colon >= 0) clean = clean.substr(colon + 1);
		var br = clean.indexOf("[");
		if (br >= 0) clean = clean.substr(0, br);
		var tile:Null<Tile> = null;
		try {
			tile = hxd.Res.loader.load('sprites/$clean.png').toTile();
			if (tile != null) tile.setCenterRatio(0.5, 0.5);
		} catch (_:Dynamic) {
			tile = null;
		}
		tileCache.set(spriteRef, tile);
		return tile;
	}

	public static function addCenteredScaledSprite(tile:Null<Tile>, parent:Object, x:Float, y:Float, targetPx:Float, tint:Int = 0xFFFFFF, alpha:Float = 1.0):Null<Bitmap> {
		if (tile == null) return null;
		var c = tile.clone();
		c.setCenterRatio(0.5, 0.5);
		var bm = new Bitmap(c, parent);
		bm.setPosition(x, y);
		var maxDim = Math.max(1.0, Math.max(c.width, c.height));
		bm.setScale(targetPx / maxDim);
		bm.alpha = alpha;
		if (tint != 0xFFFFFF) {
			bm.color.set(((tint >> 16) & 0xFF) / 255.0, ((tint >> 8) & 0xFF) / 255.0, (tint & 0xFF) / 255.0, alpha);
		}
		return bm;
	}

	public static function buildAchievementIcon(assets:AssetBank, meta:AchievementMetaDef, parent:Object, size:Float, unlocked:Bool):Void {
		var realTile = tryLoadSpriteRef(meta.iconRef);
		var tint = unlocked ? 0xFFFFFF : 0x56525C;
		var alpha = unlocked ? 1.0 : 0.72;
		if (realTile != null) {
			addCenteredScaledSprite(realTile, parent, 0, 0, size, tint, alpha);
			return;
		}

		// Crisp thematic fallback icon using AssetBank sprites
		var bg = new Graphics(parent);
		var bgCol = unlocked ? darkenHex(meta.accentColor, 0.30) : 0x1E1B22;
		bg.beginFill(bgCol, 0.95);
		bg.lineStyle(2, unlocked ? meta.accentColor : 0x4E4A54, unlocked ? 0.95 : 0.7);
		bg.drawRect(-size * 0.5, -size * 0.5, size, size);
		bg.endFill();

		var spSize = size * 0.72;
		var spriteTile:Null<Tile> = switch (meta.id) {
			case "ghost_buster": assets.ghostHeadwear;
			case "double_trouble": assets.punchtonFrames.length > 0 ? assets.punchtonFrames[0] : assets.dispenserHead;
			case "rickroll_drown": assets.zombieHead;
			case "return_to_sender": assets.soulfireBall;
			case "mesmerised_matchup": assets.dispenserHead;
			case "bonebreaker": assets.skeletonHead;
			case "reforged": assets.obsidianFrames.length > 0 ? assets.obsidianFrames[0] : assets.uiCard;
			case "overdraw": assets.magichestFrames.length > 0 ? assets.magichestFrames[0] : assets.starshardDefault;
			case "railgun": assets.tnt;
			case "midas_touchdown": assets.silvenserHead;
			case "sculpting_strike": assets.pickaxe;
			case "let_them_eat_cake": assets.furnaceFrames.length > 0 ? assets.furnaceFrames[0] : assets.redstone;
			case "gravity_padded": assets.ironHelmetFrames.length > 0 ? assets.ironHelmetFrames[0] : assets.minecart;
			case "cuckoo": assets.frankensteinFrames.length > 0 ? assets.frankensteinFrames[0] : assets.zombieHead;
			case "curse_unlocked": assets.lightningOrbFrames.length > 0 ? assets.lightningOrbFrames[0] : assets.starshardHalloween;
			case "music_room_unlocked": assets.starshardDefault;
			case "arcade_unlocked": assets.sword;
			default: assets.starshardDefault;
		};
		addCenteredScaledSprite(spriteTile, parent, 0, 0, spSize, tint, alpha);
	}

	public static function loadStatCategories(assets:AssetBank):{categories:Array<StatCategoryMeta>, directs:Array<StatDirectMeta>} {
		var cats:Array<StatCategoryMeta> = [];
		var directs:Array<StatDirectMeta> = [];
		try {
			var xmlStr = assets.readText("metas/stats.xml");
			if (xmlStr != null && xmlStr.length > 0) {
				var rootEl = Xml.parse(xmlStr).firstElement();
				for (el in rootEl.elements()) {
					if (el.nodeName == "category") {
						var id = el.get("id");
						if (id == null || id.length == 0) continue;
						cats.push({
							id: id,
							name: el.get("name") != null ? el.get("name") : id,
							type: el.get("type") != null ? el.get("type") : "entity",
							operation: el.get("operation") != null ? el.get("operation") : "sum"
						});
					} else if (el.nodeName == "entry") {
						var id = el.get("id");
						if (id == null || id.length == 0) continue;
						directs.push({
							id: id,
							name: el.get("name") != null ? el.get("name") : id
						});
					}
				}
			}
		} catch (_:Dynamic) {}

		if (cats.length == 0) {
			cats = [
				{id: "contraption_place", name: "放置器械", type: "entity", operation: "sum"},
				{id: "contraption_destroy", name: "器械被摧毁", type: "entity", operation: "sum"},
				{id: "contraption_evoke", name: "激发器械", type: "entity", operation: "sum"},
				{id: "enemy_spawn", name: "怪物生成", type: "entity", operation: "sum"},
				{id: "enemy_neutralize", name: "消灭怪物", type: "entity", operation: "sum"},
				{id: "enemy_gameover", name: "被怪物击杀", type: "entity", operation: "sum"},
				{id: "level_completed", name: "完成关卡", type: "stage", operation: "sum"},
				{id: "level_game_over", name: "游戏结束", type: "stage", operation: "sum"},
				{id: "level_restart", name: "重新开始关卡", type: "stage", operation: "sum"},
				{id: "level_enabled_curse_count", name: "启用诅咒数", type: "stage", operation: "sum"},
				{id: "max_endless_flags", name: "无尽模式最高轮数", type: "stage", operation: "max"},
				{id: "iz_contraption_destroy", name: "我是僵尸-摧毁器械", type: "entity", operation: "sum"},
				{id: "iz_enemy_place", name: "我是僵尸-放置怪物", type: "entity", operation: "sum"},
				{id: "iz_enemy_death", name: "我是僵尸-怪物死亡", type: "entity", operation: "sum"},
				{id: "iz_observer_trigger", name: "我是僵尸-触发侦测器", type: "stage", operation: "sum"},
				{id: "iz_game_over", name: "我是僵尸-游戏结束", type: "stage", operation: "sum"}
			];
		}
		if (directs.length == 0) {
			directs = [{id: "deceived_by_the_cake", name: "被蛋糕欺骗"}];
		}
		return {categories: cats, directs: directs};
	}

	public static function loadAchievementsMeta(assets:AssetBank):Array<AchievementMetaDef> {
		var builtins = builtinAchievements();
		var byId = new Map<String, AchievementMetaDef>();
		for (b in builtins) byId.set(b.id, b);

		var parsed:Array<AchievementMetaDef> = [];
		try {
			var xmlStr = assets.readText("metas/achievements.xml");
			if (xmlStr != null && xmlStr.length > 0) {
				var rootEl = Xml.parse(xmlStr).firstElement();
				for (el in rootEl.elements()) {
					if (el.nodeName != "achievement" && el.nodeName != "notify") continue;
					var id = el.get("id");
					if (id == null || id.length == 0) continue;
					var isNotify = (el.nodeName == "notify");
					var reqs:Array<String> = [];
					for (hEl in el.elementsNamed("hiddenUntil")) {
						for (c in hEl.elementsNamed("condition")) {
							var rg = c.get("requiredGroups");
							if (rg != null) {
								for (tok in rg.split(" ")) {
									var t = StringTools.trim(tok);
									if (t.length > 0) reqs.push(t);
								}
							}
						}
					}
					var base = byId.get(id);
					parsed.push({
						id: id,
						name: el.get("name") != null ? el.get("name") : (base != null ? base.name : id),
						description: el.get("description") != null ? el.get("description") : (base != null ? base.description : ""),
						iconRef: el.get("icon") != null ? el.get("icon") : (base != null ? base.iconRef : ""),
						isNotify: isNotify,
						requiredGroups: reqs.length > 0 ? reqs : (base != null ? base.requiredGroups : []),
						accentColor: base != null ? base.accentColor : (isNotify ? 0xFFE680 : 0x70E6A0)
					});
				}
			}
		} catch (_:Dynamic) {}

		return parsed.length > 0 ? parsed : builtins;
	}

	static function builtinAchievements():Array<AchievementMetaDef> {
		return [
			{id: "ghost_buster", name: "捉鬼敢死队", description: "在不照亮任何一次的情况下杀死一个幽灵。", iconRef: "mvz2:achievements/ghost_buster", isNotify: false, requiredGroups: ["mvz2:enemy.ghost"], accentColor: 0x74E8FF},
			{id: "double_trouble", name: "活塞递推", description: "使用冲击活塞将一个怪物推到另一个冲击活塞面前。", iconRef: "mvz2:achievements/double_trouble", isNotify: false, requiredGroups: ["mvz2:contraption.punchton"], accentColor: 0xFFAE52},
			{id: "rickroll_drown", name: "永远不会让你湿亡", description: "让一只没有船的僵尸走进水中并沉没。", iconRef: "mvz2:achievements/rickroll_drown", isNotify: false, requiredGroups: ["mvz2:chapter.dream"], accentColor: 0x58B8FF},
			{id: "return_to_sender", name: "见鬼去吧", description: "用一枚火焰弹杀死一只恶魂。", iconRef: "mvz2:achievements/return_to_sender", isNotify: false, requiredGroups: ["mvz2:enemy.ghast"], accentColor: 0xFF6B4A},
			{id: "mesmerised_matchup", name: "倒反天罡", description: "用友好的怪物杀死敌对的器械，或者让器械反杀怪物。", iconRef: "mvz2:achievements/mesmerised_matchup", isNotify: false, requiredGroups: ["mvz2:enemy.mesmerizer", "mvz2:contraption.golden_apple"], accentColor: 0xE678FF},
			{id: "bonebreaker", name: "碎骨者", description: "摔死一只骷髅。（射箭的那个！）", iconRef: "mvz2:achievements/bonebreaker", isNotify: false, requiredGroups: ["mvz2:enemy.skeleton", "mvz2:contraption.thunder_drum"], accentColor: 0xD8D4CC},
			{id: "reforged", name: "重铸版", description: "使用黑曜石修复术修复一个铁砧。", iconRef: "mvz2:achievements/reforged", isNotify: false, requiredGroups: ["mvz2:product.obsidian_first_aid"], accentColor: 0x9F82FF},
			{id: "overdraw", name: "往死里抽", description: "使用欲望壶的技能抽到两张欲望壶。", iconRef: "mvz2:achievements/overdraw", isNotify: false, requiredGroups: ["mvz2:contraption.desire_pot"], accentColor: 0xFFE066},
			{id: "railgun", name: "电磁炮", description: "使用被闪电充能的TNT杀死一只炮手僵尸。", iconRef: "mvz2:achievements/railgun", isNotify: false, requiredGroups: ["mvz2:enemy.cannoneer_zombie", "mvz2:contraption.tnt"], accentColor: 0x62E6FF},
			{id: "midas_touchdown", name: "金无足赤", description: "在不使用重力的情况下，使一只无头骑士被地板杀死。", iconRef: "mvz2:achievements/midas_touchdown", isNotify: false, requiredGroups: ["mvz2:enemy.dullahan", "mvz2:contraption.jeweled_pagoda"], accentColor: 0xFFD04A},
			{id: "sculpting_strike", name: "雕琢打击", description: "用铁镐挖掉一个石像鬼。", iconRef: "mvz2:achievements/sculpting_strike", isNotify: false, requiredGroups: ["mvz2:enemy.gargoyle", "mvz2:contraption.stone_eye"], accentColor: 0xB8C6D4},
			{id: "let_them_eat_cake", name: "何不食肉糜", description: "让皇帝僵尸吃下一块蛋糕。", iconRef: "mvz2:achievements/let_them_eat_cake", isNotify: false, requiredGroups: ["mvz2:enemy.emperor_zombie", "mvz2:contraption.cursed_candle"], accentColor: 0xFF8CB4},
			{id: "gravity_padded", name: "重力板化", description: "用金苹果砸死一个金属怪物。", iconRef: "mvz2:achievements/gravity_padded", isNotify: false, requiredGroups: ["mvz2:contraption.golden_apple", "mvz2:contraption.ejector"], accentColor: 0x82E890},
			{id: "cuckoo", name: "鸠占鹊巢", description: "让一个美西螈号驾驶员进入一个其他驾驶员召唤的机甲内。", iconRef: "mvz2:achievements/cuckoo", isNotify: false, requiredGroups: ["mvz2:enemy.axolotl_suit_pilot"], accentColor: 0xFF9AC8},
			// 3 Notify entries (metas/achievements.xml lines 115-129)
			{id: "curse_unlocked", name: "诅咒", description: "已解锁诅咒挑战系统。", iconRef: "mvz2:achievements/notify/curse_unlocked", isNotify: true, requiredGroups: ["mvz2:curses"], accentColor: 0xFF5A6E},
			{id: "music_room_unlocked", name: "音乐室", description: "已解锁主界面音乐室。", iconRef: "mvz2:achievements/notify/music_room_unlocked", isNotify: true, requiredGroups: ["mvz2:music_room"], accentColor: 0x70D8FF},
			{id: "arcade_unlocked", name: "游戏箱", description: "已解锁街机游戏箱模式。", iconRef: "mvz2:achievements/notify/arcade_unlocked", isNotify: true, requiredGroups: ["mvz2:arcade"], accentColor: 0xFFE680}
		];
	}

	public static function loadArtifactsMeta(assets:AssetBank):Array<ArtifactMetaDef> {
		var builtins = builtinArtifacts();
		var byId = new Map<String, ArtifactMetaDef>();
		for (b in builtins) byId.set(b.id, b);

		var parsed:Array<ArtifactMetaDef> = [];
		try {
			var xmlStr = assets.readText("metas/artifacts.xml");
			if (xmlStr != null && xmlStr.length > 0) {
				var rootEl = Xml.parse(xmlStr).firstElement();
				for (el in rootEl.elementsNamed("artifact")) {
					var rawId = el.get("id");
					if (rawId == null || rawId.length == 0) continue;
					var fullId = normalizeId(rawId);
					var unlockCond = "";
					for (uEl in el.elementsNamed("unlock")) {
						for (c in uEl.elementsNamed("condition")) {
							if (c.get("required") != null) unlockCond = c.get("required");
							else if (c.get("requiredGroups") != null) unlockCond = c.get("requiredGroups");
						}
					}
					var base = byId.get(fullId);
					parsed.push({
						id: fullId,
						name: el.get("name") != null ? el.get("name") : (base != null ? base.name : rawId),
						tooltip: el.get("tooltip") != null ? el.get("tooltip") : (base != null ? base.tooltip : ""),
						spriteRef: el.get("sprite") != null ? el.get("sprite") : (base != null ? base.spriteRef : 'mvz2:artifacts/$rawId'),
						chapterLabel: base != null ? base.chapterLabel : "通用制品",
						unlockCondition: unlockCond.length > 0 ? unlockCond : (base != null ? base.unlockCondition : ""),
						accentColor: base != null ? base.accentColor : 0xF0C866
					});
				}
			}
		} catch (_:Dynamic) {}

		return parsed.length > 0 ? parsed : builtins;
	}

	static function builtinArtifacts():Array<ArtifactMetaDef> {
		return [
			// Halloween (4)
			{id: "mvz2:almanac", name: "图鉴", tooltip: "本场战斗每出现2种怪物，开始战斗时+25能量", spriteRef: "mvz2:artifacts/almanac", chapterLabel: "万圣夜", unlockCondition: "mvz2:level.halloween_5", accentColor: 0xFFA955},
			{id: "mvz2:hoe", name: "锄头", tooltip: "消灭每场战斗的前三只敌方怪物", spriteRef: "mvz2:artifacts/hoe", chapterLabel: "万圣夜", unlockCondition: "mvz2:artifact.hoe", accentColor: 0xFFA955},
			{id: "mvz2:dream_key", name: "梦境钥匙", tooltip: "对器械使用星之碎片会恢复所有耐久，并在此期间无敌", spriteRef: "mvz2:artifacts/dream_key", chapterLabel: "万圣夜", unlockCondition: "mvz2:level.halloween_11", accentColor: 0xFFA955},
			{id: "mvz2:the_creatures_heart", name: "怪物的心", tooltip: "场上每有一个同类器械，该器械的能量消耗减少5", spriteRef: "mvz2:artifacts/the_creatures_heart", chapterLabel: "万圣夜", unlockCondition: "mvz2:artifact.the_creatures_heart", accentColor: 0xFFA955},
			// Dream (5)
			{id: "mvz2:sweet_sleep_pillow", name: "安眠枕", tooltip: "友方器械每秒恢复10点耐久", spriteRef: "mvz2:artifacts/sweet_sleep_pillow", chapterLabel: "梦境世界", unlockCondition: "mvz2:level.dream_2", accentColor: 0x88C8FF},
			{id: "mvz2:pagoda_branch", name: "槐树树枝", tooltip: "战斗开始时获得2个星之碎片，但怪物数量+200%", spriteRef: "mvz2:artifacts/pagoda_branch", chapterLabel: "梦境世界", unlockCondition: "mvz2:artifact.pagoda_branch", accentColor: 0x88C8FF},
			{id: "mvz2:dream_butterfly", name: "梦蝶", tooltip: "刚放置的器械无敌3秒", spriteRef: "mvz2:artifacts/dream_butterfly", chapterLabel: "梦境世界", unlockCondition: "mvz2:level.dream_11", accentColor: 0x88C8FF},
			{id: "mvz2:dark_matter", name: "暗物质", tooltip: "友方器械生产效率×200%，但怪物隐形", spriteRef: "mvz2:artifacts/dark_matter", chapterLabel: "梦境世界", unlockCondition: "mvz2:artifact.dark_matter", accentColor: 0x88C8FF},
			{id: "mvz2:bottled_blackhole", name: "瓶装黑洞", tooltip: "每有一个蓝图空位，+10%友方器械伤害", spriteRef: "mvz2:artifacts/bottled_blackhole", chapterLabel: "梦境世界", unlockCondition: "mvz2:artifact.bottled_blackhole", accentColor: 0x88C8FF},
			// Castle (5)
			{id: "mvz2:smart_phone", name: "智能手机", tooltip: "你在最后一波开始前每有10能量，关卡结束时便获得10金钱", spriteRef: "mvz2:artifacts/smart_phone", chapterLabel: "辉针城", unlockCondition: "mvz2:kourindou_visited_castle", accentColor: 0xFF7A7A},
			{id: "mvz2:inverted_mirror", name: "倒置的镜子", tooltip: "敌人的射弹能够击中其他敌人", spriteRef: "mvz2:artifacts/inverted_mirror", chapterLabel: "辉针城", unlockCondition: "mvz2:artifact.inverted_mirror", accentColor: 0xFF7A7A},
			{id: "mvz2:miracle_mallet_replica", name: "万宝槌仿制品", tooltip: "召唤万宝槌仆从击晕最前方的敌怪", spriteRef: "mvz2:artifacts/miracle_mallet_replica", chapterLabel: "辉针城", unlockCondition: "mvz2:level.castle_11", accentColor: 0xFF7A7A},
			{id: "mvz2:nether_star", name: "下界之星", tooltip: "每有4个星之碎片被使用，生成一个星之碎片", spriteRef: "mvz2:artifacts/nether_star", chapterLabel: "辉针城", unlockCondition: "mvz2:artifact.nether_star", accentColor: 0xFF7A7A},
			{id: "mvz2:broken_lantern", name: "破灯笼", tooltip: "发光的友方器械+25%生产速度和攻击速度，但×50%光照范围", spriteRef: "mvz2:artifacts/broken_lantern", chapterLabel: "辉针城", unlockCondition: "mvz2:artifact.broken_lantern", accentColor: 0xFF7A7A},
			// Mausoleum (4)
			{id: "mvz2:manipulative_talismans", name: "控制灵符", tooltip: "怪物死亡并倒下时有25%的概率复活，并变为友方", spriteRef: "mvz2:artifacts/manipulative_talismans", chapterLabel: "梦殿大祀庙", unlockCondition: "mvz2:level.mausoleum_3", accentColor: 0xE6C96A},
			{id: "mvz2:greedy_vacuum", name: "贪婪吸尘器", tooltip: "自动收集能量掉落物和星之碎片", spriteRef: "mvz2:artifacts/greedy_vacuum", chapterLabel: "梦殿大祀庙", unlockCondition: "mvz2:artifact.greedy_vacuum", accentColor: 0xE6C96A},
			{id: "mvz2:lightbomb", name: "圣光炸弹", tooltip: "友方器械自爆时还会额外对所有敌人造成等同于其能量消耗的伤害", spriteRef: "mvz2:artifacts/lightbomb", chapterLabel: "梦殿大祀庙", unlockCondition: "mvz2:level.mausoleum_11", accentColor: 0xE6C96A},
			{id: "mvz2:eye_of_the_giant", name: "巨人之眼", tooltip: "友方器械x200%伤害，但x60%攻击速度", spriteRef: "mvz2:artifacts/eye_of_the_giant", chapterLabel: "梦殿大祀庙", unlockCondition: "mvz2:artifact.eye_of_the_giant", accentColor: 0xE6C96A},
			// Ship (5)
			{id: "mvz2:ufo_toy", name: "飞碟玩具", tooltip: "拾取三个同色宝石后，再生成一个同色的宝石", spriteRef: "mvz2:artifacts/ufo_toy", chapterLabel: "圣辇船", unlockCondition: "mvz2:level.ship_3", accentColor: 0x62E6DA},
			{id: "mvz2:dowsing_rods", name: "探宝棒", tooltip: "击杀怪物时有25%概率掉落额外资源", spriteRef: "mvz2:artifacts/dowsing_rods", chapterLabel: "圣辇船", unlockCondition: "mvz2:artifact.dowsing_rods", accentColor: 0x62E6DA},
			{id: "mvz2:sorcerers_scroll", name: "魔人经卷", tooltip: "将星之碎片的效果变为格斗术", spriteRef: "mvz2:artifacts/sorcerers_scroll", chapterLabel: "圣辇船", unlockCondition: "mvz2:level.ship_11", accentColor: 0x62E6DA},
			{id: "mvz2:dragon_tooth", name: "龙牙", tooltip: "生命值为50%或以下的敌人受到的伤害x200%", spriteRef: "mvz2:artifacts/dragon_tooth", chapterLabel: "圣辇船", unlockCondition: "mvz2:artifact.dragon_tooth", accentColor: 0x62E6DA},
			{id: "mvz2:cow_horn", name: "牛角", tooltip: "一大波敌人来临后，充能所有蓝图，并使其免费15秒", spriteRef: "mvz2:artifacts/cow_horn", chapterLabel: "圣辇船", unlockCondition: "mvz2:artifact.cow_horn", accentColor: 0x62E6DA},
			// Palace (5)
			{id: "mvz2:control_rod", name: "控制棒", tooltip: "蓝图充能速度x150%，但怪物死亡后爆炸", spriteRef: "mvz2:artifacts/control_rod", chapterLabel: "地灵殿", unlockCondition: "mvz2:level.palace_3", accentColor: 0xFF82BE},
			{id: "mvz2:ghostly_cart", name: "幽灵推车", tooltip: "每3分钟刷新你的最终防线小车", spriteRef: "mvz2:artifacts/ghostly_cart", chapterLabel: "地灵殿", unlockCondition: "mvz2:artifact.ghostly_cart", accentColor: 0xFF82BE},
			{id: "mvz2:censer_of_forgotten", name: "遗忘香炉", tooltip: "每60秒眩晕所有敌怪10秒", spriteRef: "mvz2:artifacts/censer_of_forgotten", chapterLabel: "地灵殿", unlockCondition: "mvz2:level.palace_11", accentColor: 0xFF82BE},
			{id: "mvz2:broken_lock", name: "损坏的挂锁", tooltip: "当一个友方器械被摧毁时，生成它的蓝图掉落物，然后该制品冷却15秒", spriteRef: "mvz2:artifacts/broken_lock", chapterLabel: "地灵殿", unlockCondition: "mvz2:artifact.broken_lock", accentColor: 0xFF82BE},
			{id: "mvz2:magma_stone", name: "岩浆石", tooltip: "敌人受到的火焰伤害+50%", spriteRef: "mvz2:artifacts/magma_stone", chapterLabel: "地灵殿", unlockCondition: "mvz2:artifact.magma_stone", accentColor: 0xFF82BE},
			// Mountain (5)
			{id: "mvz2:bunbunmaru_newspaper", name: "文文。新闻", tooltip: "每30秒，将所有蓝图的消耗在0-300之间随机", spriteRef: "mvz2:artifacts/bunbunmaru_newspaper", chapterLabel: "妖怪之山", unlockCondition: "mvz2:artifact.bunbunmaru_newspaper", accentColor: 0x90E66A},
			{id: "mvz2:lily_platform", name: "睡莲平台", tooltip: "占据承载位的器械耗能-25", spriteRef: "mvz2:artifacts/lily_platform", chapterLabel: "妖怪之山", unlockCondition: "mvz2:artifact.lily_platform", accentColor: 0x90E66A},
			{id: "mvz2:extending_arm", name: "延展手臂", tooltip: "友方器械伤害x75%，射程+50%", spriteRef: "mvz2:artifacts/extending_arm", chapterLabel: "妖怪之山", unlockCondition: "mvz2:artifact.extending_arm", accentColor: 0x90E66A},
			{id: "mvz2:krakens_tentacle", name: "克拉肯的触手", tooltip: "友方器械攻击速度x150%，但会向随机方向发射子弹", spriteRef: "mvz2:artifacts/krakens_tentacle", chapterLabel: "妖怪之山", unlockCondition: "mvz2:artifact.krakens_tentacle", accentColor: 0x90E66A},
			{id: "mvz2:gale_leaf", name: "强风叶", tooltip: "所有敌怪持续向右缓慢移动", spriteRef: "mvz2:artifacts/gale_leaf", chapterLabel: "妖怪之山", unlockCondition: "mvz2:artifact.gale_leaf", accentColor: 0x90E66A}
		];
	}

	public static function loadCursesMeta(assets:AssetBank):Array<CurseMetaDef> {
		var builtins = builtinCurses();
		var byId = new Map<String, CurseMetaDef>();
		for (b in builtins) byId.set(b.id, b);

		var parsed:Array<CurseMetaDef> = [];
		try {
			var xmlStr = assets.readText("metas/curses.xml");
			if (xmlStr != null && xmlStr.length > 0) {
				var rootEl = Xml.parse(xmlStr).firstElement();
				for (el in rootEl.elementsNamed("curse")) {
					var rawId = el.get("id");
					if (rawId == null || rawId.length == 0) continue;
					var fullId = normalizeId(rawId);
					var name = rawId;
					var tooltip = "";
					var spriteRef = 'mvz2:curses/$rawId';
					var buffId = fullId;
					var unlockCond = "";
					for (ch in el.elements()) {
						switch (ch.nodeName) {
							case "texts":
								if (ch.get("name") != null) name = ch.get("name");
								if (ch.get("tooltip") != null) tooltip = ch.get("tooltip");
							case "sprite":
								if (ch.get("id") != null) spriteRef = ch.get("id");
							case "buff":
								if (ch.get("id") != null) buffId = ch.get("id");
							case "unlock":
								for (c in ch.elementsNamed("condition")) {
									if (c.get("requiredGroups") != null) unlockCond = c.get("requiredGroups");
									else if (c.get("required") != null) unlockCond = c.get("required");
								}
							default:
						}
					}
					var base = byId.get(fullId);
					parsed.push({
						id: fullId,
						name: name,
						tooltip: tooltip,
						spriteRef: spriteRef,
						buffId: buffId,
						unlockCondition: unlockCond,
						accentColor: base != null ? base.accentColor : 0xFF5A6E
					});
				}
			}
		} catch (_:Dynamic) {}

		return parsed.length > 0 ? parsed : builtins;
	}

	static function builtinCurses():Array<CurseMetaDef> {
		return [
			{id: "mvz2:the_creatures_brain", name: "怪物的大脑", tooltip: "怪物生成数量+50%", spriteRef: "mvz2:curses/the_creatures_brain", buffId: "mvz2:the_creatures_brain", unlockCondition: "mvz2:curse.the_creatures_brain", accentColor: 0xFF7058},
			{id: "mvz2:nightmares_tentacle", name: "梦魇的触手", tooltip: "星之碎片槽位-2", spriteRef: "mvz2:curses/nightmares_tentacle", buffId: "mvz2:nightmares_tentacle", unlockCondition: "mvz2:curse.nightmares_tentacle", accentColor: 0xC66AFF},
			{id: "mvz2:withers_skull", name: "凋灵的头颅", tooltip: "器械生命x60%", spriteRef: "mvz2:curses/withers_skull", buffId: "mvz2:withers_skull", unlockCondition: "mvz2:curse.withers_skull", accentColor: 0xB8C0CC},
			{id: "mvz2:the_giants_flesh", name: "巨人的肉块", tooltip: "敌怪生命+25%", spriteRef: "mvz2:curses/the_giants_flesh", buffId: "mvz2:the_giants_flesh", unlockCondition: "mvz2:curse.the_giants_flesh", accentColor: 0xE68854},
			{id: "mvz2:red_dragons_scale", name: "红龙的鳞片", tooltip: "敌怪受到75%爆炸和火焰伤害", spriteRef: "mvz2:curses/red_dragons_scale", buffId: "mvz2:red_dragons_scale", unlockCondition: "mvz2:curse.red_dragons_scale", accentColor: 0xFF4C4C},
			{id: "mvz2:locked_chests_chains", name: "上锁箱子的锁链", tooltip: "能量大于500时持续减少", spriteRef: "mvz2:curses/locked_chests_chains", buffId: "mvz2:locked_chests_chains", unlockCondition: "mvz2:curse.locked_chests_chains", accentColor: 0xF0C454},
			{id: "mvz2:krakens_backplate", name: "克拉肯的护板", tooltip: "敌怪重量提升一级", spriteRef: "mvz2:curses/krakens_backplate", buffId: "mvz2:krakens_backplate", unlockCondition: "mvz2:curse.krakens_backplate", accentColor: 0x4ED8D0}
		];
	}

	public static function loadDifficultiesMeta(assets:AssetBank):Array<DifficultyMetaDef> {
		var builtins = builtinDifficulties();
		var byId = new Map<String, DifficultyMetaDef>();
		for (b in builtins) byId.set(b.id, b);

		var parsed:Array<DifficultyMetaDef> = [];
		try {
			var xmlStr = assets.readText("metas/difficulties.xml");
			if (xmlStr != null && xmlStr.length > 0) {
				var rootEl = Xml.parse(xmlStr).firstElement();
				for (el in rootEl.elementsNamed("difficulty")) {
					var rawId = el.get("id");
					if (rawId == null || rawId.length == 0) continue;
					var fullId = normalizeId(rawId);
					var val = el.get("value") != null ? Std.parseInt(el.get("value")) : 0;
					var base = byId.get(fullId);
					parsed.push({
						id: fullId,
						name: el.get("name") != null ? el.get("name") : (base != null ? base.name : rawId),
						value: val != null ? val : 0,
						summary: base != null ? base.summary : "",
						accentColor: base != null ? base.accentColor : 0xD8E4F0
					});
				}
			}
		} catch (_:Dynamic) {}

		return parsed.length > 0 ? parsed : builtins;
	}

	static function builtinDifficulties():Array<DifficultyMetaDef> {
		return [
			{id: "mvz2:easy", name: "简单", value: -100, summary: "适合轻松体验剧情！敌怪压力更低，通关后获得青铜印记与入门金钱奖励。", accentColor: 0x62E294},
			{id: "mvz2:normal", name: "普通", value: 0, summary: "MVZ2 标准原版平衡体验！通关获得白银印记与标准金钱奖励。", accentColor: 0x80C8FF},
			{id: "mvz2:hard", name: "困难", value: 100, summary: "硬核高手挑战！敌怪更强、首通额外奖励金钱并授予黄金印记！", accentColor: 0xFF7258}
		];
	}

	public static function resolveEntityOrStageName(assets:AssetBank, id:String, type:String):String {
		if (id == null || id.length == 0) return "未知";
		var norm = normalizeId(id);
		if (type == "stage") {
			var st:Null<StageMainlineMeta> = assets.talkDb.getStage(norm);
			if (st != null) {
				return st.dayNumber > 0 ? '${st.name} 第${st.dayNumber}天' : st.name;
			}
		}
		var known:Map<String, String> = [
			"mvz2:dispenser" => "发射器",
			"mvz2:furnace" => "熔炉",
			"mvz2:obsidian" => "黑曜石",
			"mvz2:mine_tnt" => "地雷TNT",
			"mvz2:small_dispenser" => "小型发射器",
			"mvz2:moonlight_sensor" => "月光传感器",
			"mvz2:glowstone" => "萤石",
			"mvz2:punchton" => "冲击活塞",
			"mvz2:tnt" => "TNT",
			"mvz2:soul_furnace" => "灵魂熔炉",
			"mvz2:silvenser" => "银质发射器",
			"mvz2:magichest" => "魔术箱",
			"mvz2:zombie" => "僵尸",
			"mvz2:leather_capped_zombie" => "皮帽僵尸",
			"mvz2:iron_helmetted_zombie" => "铁盔僵尸",
			"mvz2:flag_zombie" => "旗帜僵尸",
			"mvz2:skeleton" => "骷髅",
			"mvz2:ghost" => "幽灵",
			"mvz2:mummy" => "木乃伊",
			"mvz2:necromancer" => "死灵法师",
			"mvz2:frankenstein" => "科学怪人"
		];
		if (known.exists(norm)) return known.get(norm);
		var colon = norm.indexOf(":");
		return colon >= 0 ? norm.substr(colon + 1) : norm;
	}

	public static inline function normalizeId(s:Null<String>):String {
		if (s == null || s.length == 0) return "";
		return s.indexOf(":") >= 0 ? s : "mvz2:" + s;
	}

	public static inline function darkenHex(col:Int, factor:Float):Int {
		var r = Std.int(((col >> 16) & 0xFF) * factor);
		var g = Std.int(((col >> 8) & 0xFF) * factor);
		var b = Std.int((col & 0xFF) * factor);
		return (r << 16) | (g << 8) | b;
	}

	public static inline function hitRect(px:Float, py:Float, x:Float, y:Float, w:Float, h:Float):Bool {
		return px >= x && px <= x + w && py >= y && py <= y + h;
	}

	public static inline function clampFloat(v:Float, lo:Float, hi:Float):Float {
		return v < lo ? lo : (v > hi ? hi : v);
	}
}

typedef StatHeaderHit = {
	catId:String,
	y:Float,
	h:Float,
	bg:Graphics
};

/**
 * 1:1 MVZ2 Statistics Screen (Assets/Prefabs/Mainmenu/Stats.prefab + metas/stats.xml):
 *   - Displays total play time (HH:MM:SS), direct stat entries (e.g. 被蛋糕欺骗),
 *     and all 16 collapsible stat categories with sum/max totals and sorted sub-entries.
 *   - Automatically mirrors clearedStages from SaveManager AND supports real-time stat updates
 *     via recordStat / setMaxStat / recordDirectStat / setStatsData / addPlayTime.
 */
class StatsUI {
	static inline final PANEL_X:Float = 48.0;
	static inline final PANEL_Y:Float = 24.0;
	static inline final PANEL_W:Float = 928.0;
	static inline final PANEL_H:Float = 552.0;

	static inline final VIEW_X:Float = 72.0;
	static inline final VIEW_Y:Float = 148.0;
	static inline final VIEW_W:Float = 860.0;
	static inline final VIEW_H:Float = 406.0;

	public final root:Object;
	final assets:AssetBank;
	final save:SaveManager;

	final categoriesMeta:Array<StatCategoryMeta>;
	final directsMeta:Array<StatDirectMeta>;

	final categoryData:Map<String, Map<String, Int>> = new Map();
	final directData:Map<String, Int> = new Map();
	final expandedCats:Map<String, Bool> = new Map();
	final headerHits:Array<StatHeaderHit> = [];

	final playTimeTxt:Text;
	final kpiTxt:Text;
	final closeBtnBg:ScaleGrid;
	final expandAllBtnBg:ScaleGrid;
	final expandAllTxt:Text;
	final closeRect = {x: 840.0, y: 36.0, w: 118.0, h: 36.0};
	final expandRect = {x: 706.0, y: 36.0, w: 122.0, h: 36.0};

	final scrollMask:Mask;
	final scrollContent:Object;
	final scrollBarGfx:Graphics;
	var scrollY:Float = 0.0;
	var targetScrollY:Float = 0.0;
	var maxScrollY:Float = 0.0;

	public var playTimeSeconds:Float = 0.0;
	public var isOpen:Bool = false;
	public var onClose:Null<Void->Void> = null;

	public function new(assets:AssetBank, save:SaveManager, parent:Object) {
		this.assets = assets;
		this.save = save;
		this.root = new Object(parent);
		this.root.visible = false;

		var loaded = StatsAchievementsUI.loadStatCategories(assets);
		categoriesMeta = loaded.categories;
		directsMeta = loaded.directs;

		// Backdrop dim
		var dim = new Graphics(root);
		dim.beginFill(0x0D0A08, 0.72);
		dim.drawRect(0, 0, LevelRenderer.VIEW_WIDTH, LevelRenderer.VIEW_HEIGHT);
		dim.endFill();

		// 9-slice main panel
		var form = new ScaleGrid(assets.uiForm, 10, 10, root);
		form.setPosition(PANEL_X, PANEL_Y);
		form.width = PANEL_W;
		form.height = PANEL_H;

		var titleTxt = new Text(assets.cnFont, root);
		titleTxt.text = "统计数据 · STATS";
		titleTxt.setPosition(PANEL_X + 24, PANEL_Y + 14);
		titleTxt.setScale(0.95);
		titleTxt.textColor = 0xFFE680;
		titleTxt.dropShadow = {dx: 2, dy: 2, color: 0x000000, alpha: 0.95};

		// Expand/Collapse all button
		expandAllBtnBg = new ScaleGrid(assets.uiButton, 8, 8, root);
		expandAllBtnBg.setPosition(expandRect.x, expandRect.y);
		expandAllBtnBg.width = expandRect.w;
		expandAllBtnBg.height = expandRect.h;

		expandAllTxt = new Text(assets.cnFont, root);
		expandAllTxt.text = "全部展开";
		expandAllTxt.setPosition(expandRect.x + expandRect.w * 0.5, expandRect.y + 8);
		expandAllTxt.setScale(0.66);
		expandAllTxt.textAlign = Center;
		expandAllTxt.textColor = 0xFFFFFF;
		expandAllTxt.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.95};

		// Close button
		closeBtnBg = new ScaleGrid(assets.uiButton, 8, 8, root);
		closeBtnBg.setPosition(closeRect.x, closeRect.y);
		closeBtnBg.width = closeRect.w;
		closeBtnBg.height = closeRect.h;

		var closeTxt = new Text(assets.cnFont, root);
		closeTxt.text = "返回";
		closeTxt.setPosition(closeRect.x + closeRect.w * 0.5, closeRect.y + 8);
		closeTxt.setScale(0.68);
		closeTxt.textAlign = Center;
		closeTxt.textColor = 0xFFFFFF;
		closeTxt.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.95};

		// Top PlayTime & KPI summary card
		var summaryBox = new Graphics(root);
		summaryBox.beginFill(0x1B140F, 0.85);
		summaryBox.lineStyle(2, 0x5D4735, 0.9);
		summaryBox.drawRect(VIEW_X, 82, VIEW_W + 18, 56);
		summaryBox.endFill();

		playTimeTxt = new Text(assets.cnFont, root);
		playTimeTxt.setPosition(VIEW_X + 16, 92);
		playTimeTxt.setScale(0.84);
		playTimeTxt.textColor = 0xFFE680;
		playTimeTxt.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.95};

		kpiTxt = new Text(assets.cnFont, root);
		kpiTxt.setPosition(VIEW_X + VIEW_W + 4, 98);
		kpiTxt.setScale(0.64);
		kpiTxt.textAlign = Right;
		kpiTxt.textColor = 0xD8CFC2;
		kpiTxt.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.9};

		// Scrollable list container
		var listBg = new Graphics(root);
		listBg.beginFill(0x130E0A, 0.80);
		listBg.lineStyle(2, 0x543E2C, 0.9);
		listBg.drawRect(VIEW_X - 2, VIEW_Y - 2, VIEW_W + 20, VIEW_H + 4);
		listBg.endFill();

		scrollMask = new Mask(Std.int(VIEW_W), Std.int(VIEW_H), root);
		scrollMask.setPosition(VIEW_X, VIEW_Y);
		scrollContent = new Object(scrollMask);
		scrollBarGfx = new Graphics(root);

		refresh();
	}

	public function addPlayTime(dt:Float):Void {
		if (dt > 0) playTimeSeconds += dt;
	}

	public function recordStat(categoryId:String, entryId:String, delta:Int = 1):Void {
		if (categoryId == null || entryId == null) return;
		var map = categoryData.get(categoryId);
		if (map == null) {
			map = new Map();
			categoryData.set(categoryId, map);
		}
		var norm = StatsAchievementsUI.normalizeId(entryId);
		var prev = map.exists(norm) ? map.get(norm) : 0;
		map.set(norm, prev + delta);
		if (isOpen) refresh();
	}

	public function setMaxStat(categoryId:String, entryId:String, value:Int):Void {
		if (categoryId == null || entryId == null) return;
		var map = categoryData.get(categoryId);
		if (map == null) {
			map = new Map();
			categoryData.set(categoryId, map);
		}
		var norm = StatsAchievementsUI.normalizeId(entryId);
		var prev = map.exists(norm) ? map.get(norm) : 0;
		if (value > prev) map.set(norm, value);
		if (isOpen) refresh();
	}

	public function recordDirectStat(entryId:String, delta:Int = 1):Void {
		if (entryId == null) return;
		var prev = directData.exists(entryId) ? directData.get(entryId) : 0;
		directData.set(entryId, prev + delta);
		if (isOpen) refresh();
	}

	public function setStatsData(playTimeSec:Float, categories:Map<String, Map<String, Int>>, ?directEntries:Map<String, Int>):Void {
		this.playTimeSeconds = Math.max(0.0, playTimeSec);
		categoryData.clear();
		if (categories != null) {
			for (catKey in categories.keys()) {
				var src = categories.get(catKey);
				var copy = new Map<String, Int>();
				if (src != null) {
					for (ek in src.keys()) copy.set(ek, src.get(ek));
				}
				categoryData.set(catKey, copy);
			}
		}
		directData.clear();
		if (directEntries != null) {
			for (dk in directEntries.keys()) directData.set(dk, directEntries.get(dk));
		}
		if (isOpen) refresh();
	}

	public function open():Void {
		isOpen = true;
		root.visible = true;
		scrollY = 0.0;
		targetScrollY = 0.0;
		refresh();
	}

	public function close():Void {
		isOpen = false;
		root.visible = false;
	}

	public function refresh():Void {
		playTimeTxt.text = '总游戏时间：${formatPlayTime(playTimeSeconds)}';
		var cleared = save.data.clearedStages.length;
		var contraptions = save.data.unlockedContraptions.length;
		var chapters = save.data.unlockedChapters.length;
		kpiTxt.text = '已通关关卡：$cleared   |   已解锁器械：$contraptions   |   已解锁章节：$chapters';

		var anyExpanded = false;
		for (c in categoriesMeta) {
			if (expandedCats.get(c.id) == true) {
				anyExpanded = true;
				break;
			}
		}
		expandAllTxt.text = anyExpanded ? "全部收起" : "全部展开";

		scrollContent.removeChildren();
		headerHits.resize(0);

		var curY = 8.0;
		var rowW = VIEW_W - 16.0;

		// 1. Direct entries (e.g. 被蛋糕欺骗)
		for (dm in directsMeta) {
			var val = directData.exists(dm.id) ? directData.get(dm.id) : 0;
			var rowGfx = new Graphics(scrollContent);
			rowGfx.beginFill(0x281D16, 0.90);
			rowGfx.lineStyle(1, 0x6A5038, 0.75);
			rowGfx.drawRect(8, curY, rowW, 34);
			rowGfx.endFill();

			var nTxt = new Text(assets.cnFont, scrollContent);
			nTxt.text = dm.name;
			nTxt.setPosition(22, curY + 7);
			nTxt.setScale(0.68);
			nTxt.textColor = 0xF4E8D4;

			var vTxt = new Text(assets.cnFont, scrollContent);
			vTxt.text = Std.string(val);
			vTxt.setPosition(8 + rowW - 16, curY + 7);
			vTxt.setScale(0.70);
			vTxt.textAlign = Right;
			vTxt.textColor = 0xFFE680;
			curY += 40.0;
		}

		// 2. All 16 Collapsible Categories from stats.xml
		for (cm in categoriesMeta) {
			var entries = gatherCategoryEntries(cm);
			var agg = 0;
			for (e in entries) {
				agg = cm.operation == "max" ? (e.count > agg ? e.count : agg) : (agg + e.count);
			}
			var isExp = expandedCats.get(cm.id) == true;
			var hdrH = 38.0;

			var hdrBg = new Graphics(scrollContent);
			drawCategoryHeaderBg(hdrBg, 8, curY, rowW, hdrH, isExp, false);

			var arrowTxt = new Text(assets.cnFont, scrollContent);
			arrowTxt.text = isExp ? "▼" : "▶";
			arrowTxt.setPosition(20, curY + 9);
			arrowTxt.setScale(0.58);
			arrowTxt.textColor = isExp ? 0xFFE680 : 0xC4B4A0;

			var nameTxt = new Text(assets.cnFont, scrollContent);
			nameTxt.text = cm.name;
			nameTxt.setPosition(44, curY + 8);
			nameTxt.setScale(0.72);
			nameTxt.textColor = 0xFFF2DC;
			nameTxt.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.9};

			var sumLabel = cm.operation == "max" ? '最高：$agg' : Std.string(agg);
			var sumTxt = new Text(assets.cnFont, scrollContent);
			sumTxt.text = sumLabel;
			sumTxt.setPosition(8 + rowW - 18, curY + 8);
			sumTxt.setScale(0.72);
			sumTxt.textAlign = Right;
			sumTxt.textColor = agg > 0 ? 0x8EF0A4 : 0x9C9286;
			sumTxt.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.9};

			headerHits.push({catId: cm.id, y: curY, h: hdrH, bg: hdrBg});
			curY += hdrH + 4.0;

			if (isExp) {
				if (entries.length == 0) {
					var emptyGfx = new Graphics(scrollContent);
					emptyGfx.beginFill(0x19130E, 0.85);
					emptyGfx.drawRect(24, curY, rowW - 32, 28);
					emptyGfx.endFill();

					var empTxt = new Text(assets.cnFont, scrollContent);
					empTxt.text = "暂无记录";
					empTxt.setPosition(40, curY + 5);
					empTxt.setScale(0.60);
					empTxt.textColor = 0x8C8278;
					curY += 32.0;
				} else {
					for (idx in 0...entries.length) {
						var en = entries[idx];
						var subGfx = new Graphics(scrollContent);
						subGfx.beginFill((idx % 2 == 0) ? 0x1D1611 : 0x221A14, 0.92);
						subGfx.drawRect(24, curY, rowW - 32, 28);
						subGfx.endFill();

						var enTxt = new Text(assets.cnFont, scrollContent);
						enTxt.text = en.label;
						enTxt.setPosition(38, curY + 5);
						enTxt.setScale(0.60);
						enTxt.textColor = 0xE6DDD0;

						var cntTxt = new Text(assets.cnFont, scrollContent);
						cntTxt.text = Std.string(en.count);
						cntTxt.setPosition(24 + (rowW - 32) - 16, curY + 5);
						cntTxt.setScale(0.62);
						cntTxt.textAlign = Right;
						cntTxt.textColor = 0xFFE080;
						curY += 30.0;
					}
					curY += 4.0;
				}
			}
		}

		maxScrollY = Math.max(0.0, curY + 8.0 - VIEW_H);
		scrollY = StatsAchievementsUI.clampFloat(scrollY, 0.0, maxScrollY);
		targetScrollY = StatsAchievementsUI.clampFloat(targetScrollY, 0.0, maxScrollY);
		scrollContent.y = -Math.round(scrollY);
		drawScrollBar();
	}

	function gatherCategoryEntries(cm:StatCategoryMeta):Array<{id:String, label:String, count:Int}> {
		var merged = new Map<String, Int>();
		var src = categoryData.get(cm.id);
		if (src != null) {
			for (k in src.keys()) merged.set(k, src.get(k));
		}
		// Automatically mirror cleared stages from SaveManager into level_completed!
		if (cm.id == "level_completed") {
			for (stId in save.data.clearedStages) {
				var norm = StatsAchievementsUI.normalizeId(stId);
				if (!merged.exists(norm) || merged.get(norm) < 1) {
					merged.set(norm, 1);
				}
			}
		}
		var out:Array<{id:String, label:String, count:Int}> = [];
		for (k in merged.keys()) {
			var v = merged.get(k);
			if (v > 0) {
				out.push({id: k, label: StatsAchievementsUI.resolveEntityOrStageName(assets, k, cm.type), count: v});
			}
		}
		out.sort((a, b) -> b.count - a.count);
		return out;
	}

	function drawCategoryHeaderBg(g:Graphics, x:Float, y:Float, w:Float, h:Float, expanded:Bool, hovered:Bool):Void {
		g.clear();
		var fill = hovered ? 0x3D2D21 : (expanded ? 0x33261C : 0x261C15);
		var border = hovered ? 0xFFE680 : (expanded ? 0x9C7850 : 0x5E4735);
		g.beginFill(fill, 0.96);
		g.lineStyle(1, border, 0.9);
		g.drawRect(x, y, w, h);
		g.endFill();
	}

	function drawScrollBar():Void {
		scrollBarGfx.clear();
		var trackX = VIEW_X + VIEW_W + 5;
		var trackY = VIEW_Y + 2;
		var trackW = 10.0;
		var trackH = VIEW_H - 4;
		scrollBarGfx.beginFill(0x1E1610, 0.85);
		scrollBarGfx.drawRect(trackX, trackY, trackW, trackH);
		scrollBarGfx.endFill();
		if (maxScrollY <= 0.5) {
			scrollBarGfx.beginFill(0x5A4635, 0.55);
			scrollBarGfx.drawRect(trackX + 1, trackY + 2, trackW - 2, trackH - 4);
			scrollBarGfx.endFill();
			return;
		}
		var ratio = VIEW_H / (VIEW_H + maxScrollY);
		var thumbH = Math.max(32.0, (trackH - 4) * ratio);
		var thumbY = trackY + 2 + (trackH - 4 - thumbH) * (scrollY / maxScrollY);
		scrollBarGfx.beginFill(0xC99E67, 0.92);
		scrollBarGfx.drawRect(trackX + 1, thumbY, trackW - 2, thumbH);
		scrollBarGfx.endFill();
	}

	public function handleEscape():Bool {
		if (!isOpen) return false;
		close();
		if (onClose != null) onClose();
		return true;
	}

	public function onWheel(delta:Float):Void {
		handleWheel(delta);
	}

	public function handleWheel(delta:Float, ?mx:Float, ?my:Float):Void {
		if (!isOpen || maxScrollY <= 0.0 || delta == 0.0) return;
		targetScrollY = StatsAchievementsUI.clampFloat(targetScrollY + (delta > 0 ? 54.0 : -54.0), 0.0, maxScrollY);
	}

	public function handleClick(mx:Float, my:Float):String {
		if (!isOpen) return "";

		if (StatsAchievementsUI.hitRect(mx, my, closeRect.x, closeRect.y, closeRect.w, closeRect.h)) {
			close();
			if (onClose != null) onClose();
			return "tap";
		}

		if (StatsAchievementsUI.hitRect(mx, my, expandRect.x, expandRect.y, expandRect.w, expandRect.h)) {
			var anyExpanded = false;
			for (c in categoriesMeta) {
				if (expandedCats.get(c.id) == true) {
					anyExpanded = true;
					break;
				}
			}
			for (c in categoriesMeta) expandedCats.set(c.id, !anyExpanded);
			refresh();
			return "tap";
		}

		if (maxScrollY > 0.0 && StatsAchievementsUI.hitRect(mx, my, VIEW_X + VIEW_W + 2, VIEW_Y, 16, VIEW_H)) {
			var frac = StatsAchievementsUI.clampFloat((my - VIEW_Y) / VIEW_H, 0.0, 1.0);
			targetScrollY = frac * maxScrollY;
			return "tap";
		}

		if (StatsAchievementsUI.hitRect(mx, my, VIEW_X, VIEW_Y, VIEW_W, VIEW_H)) {
			var ly = my - VIEW_Y + scrollY;
			for (hh in headerHits) {
				if (ly >= hh.y && ly <= hh.y + hh.h) {
					var cur = expandedCats.get(hh.catId) == true;
					expandedCats.set(hh.catId, !cur);
					refresh();
					return "tap";
				}
			}
		}

		return "";
	}

	public function update(dt:Float, mx:Float, my:Float):Void {
		addPlayTime(dt);
		if (!isOpen) return;

		playTimeTxt.text = '总游戏时间：${formatPlayTime(playTimeSeconds)}';

		var diff = targetScrollY - scrollY;
		if (Math.abs(diff) > 0.25) {
			scrollY += diff * Math.min(1.0, dt * 14.0);
			scrollContent.y = -Math.round(scrollY);
			drawScrollBar();
		} else if (scrollY != targetScrollY) {
			scrollY = targetScrollY;
			scrollContent.y = -Math.round(scrollY);
			drawScrollBar();
		}

		closeBtnBg.tile = StatsAchievementsUI.hitRect(mx, my, closeRect.x, closeRect.y, closeRect.w, closeRect.h)
			? assets.uiButtonHighlight : assets.uiButton;
		expandAllBtnBg.tile = StatsAchievementsUI.hitRect(mx, my, expandRect.x, expandRect.y, expandRect.w, expandRect.h)
			? assets.uiButtonHighlight : assets.uiButton;

		var inside = StatsAchievementsUI.hitRect(mx, my, VIEW_X, VIEW_Y, VIEW_W, VIEW_H);
		var ly = my - VIEW_Y + scrollY;
		var rowW = VIEW_W - 16.0;
		for (hh in headerHits) {
			var hov = inside && ly >= hh.y && ly <= hh.y + hh.h;
			drawCategoryHeaderBg(hh.bg, 8, hh.y, rowW, hh.h, expandedCats.get(hh.catId) == true, hov);
		}
	}

	public static function formatPlayTime(totalSeconds:Float):String {
		var sec = Std.int(Math.max(0.0, Math.floor(totalSeconds)));
		var hrs = Std.int(sec / 3600);
		var mins = Std.int((sec % 3600) / 60);
		var secs = sec % 60;
		var hStr = hrs < 10 ? '0$hrs' : Std.string(hrs);
		var mStr = mins < 10 ? '0$mins' : Std.string(mins);
		var sStr = secs < 10 ? '0$secs' : Std.string(secs);
		return '$hStr:$mStr:$sStr';
	}
}

typedef AchievementFilterBtn = {
	filter:AchievementFilter,
	label:String,
	x:Float,
	y:Float,
	w:Float,
	h:Float,
	bg:ScaleGrid,
	txt:Text
};

typedef AchievementRowWidget = {
	meta:AchievementMetaDef,
	earned:Bool,
	x:Float,
	y:Float,
	w:Float,
	h:Float,
	borderGfx:Graphics
};

/**
 * 1:1 MVZ2 Achievements Gallery (Assets/Prefabs/Mainmenu/Achievements.prefab + AchievementEntry.prefab + metas/achievements.xml):
 *   - Displays all 14 MVZ2 achievements with authentic icons, earned badges ("已完成！"),
 *     CJK-wrapped descriptions (AssetBank.wrapCnText), progress bar, filter tabs, and wheel scrolling.
 */
class AchievementsUI {
	static inline final PANEL_X:Float = 40.0;
	static inline final PANEL_Y:Float = 20.0;
	static inline final PANEL_W:Float = 944.0;
	static inline final PANEL_H:Float = 560.0;

	static inline final VIEW_X:Float = 60.0;
	static inline final VIEW_Y:Float = 132.0;
	static inline final VIEW_W:Float = 886.0;
	static inline final VIEW_H:Float = 426.0;

	static inline final COLS:Int = 2;
	static inline final CARD_W:Float = 432.0;
	static inline final CARD_H:Float = 96.0;
	static inline final GAP_X:Float = 12.0;
	static inline final GAP_Y:Float = 10.0;

	public final root:Object;
	final assets:AssetBank;
	final save:SaveManager;

	final achievements:Array<AchievementMetaDef> = [];
	final unlockedIds:Map<String, Bool> = new Map();
	final filterBtns:Array<AchievementFilterBtn> = [];
	final rowWidgets:Array<AchievementRowWidget> = [];

	final progressTxt:Text;
	final progressBarGfx:Graphics;
	final closeBtnBg:ScaleGrid;
	final closeRect = {x: 848.0, y: 32.0, w: 116.0, h: 36.0};

	final scrollMask:Mask;
	final scrollContent:Object;
	final scrollBarGfx:Graphics;
	var scrollY:Float = 0.0;
	var targetScrollY:Float = 0.0;
	var maxScrollY:Float = 0.0;

	public var isOpen:Bool = false;
	public var activeFilter:AchievementFilter = All;
	public var hideLockedDescriptions:Bool = false;
	public var isEarnedChecker:Null<String->Bool> = null;
	public var onClose:Null<Void->Void> = null;

	public function new(assets:AssetBank, save:SaveManager, parent:Object) {
		this.assets = assets;
		this.save = save;
		this.root = new Object(parent);
		this.root.visible = false;

		var allMeta = StatsAchievementsUI.loadAchievementsMeta(assets);
		for (m in allMeta) {
			if (!m.isNotify) achievements.push(m);
		}

		// Dim backdrop
		var dim = new Graphics(root);
		dim.beginFill(0x0D0A08, 0.72);
		dim.drawRect(0, 0, LevelRenderer.VIEW_WIDTH, LevelRenderer.VIEW_HEIGHT);
		dim.endFill();

		// Main 9-slice frame
		var form = new ScaleGrid(assets.uiForm, 10, 10, root);
		form.setPosition(PANEL_X, PANEL_Y);
		form.width = PANEL_W;
		form.height = PANEL_H;

		var titleTxt = new Text(assets.cnFont, root);
		titleTxt.text = "成就总览 · ACHIEVEMENTS";
		titleTxt.setPosition(PANEL_X + 24, PANEL_Y + 14);
		titleTxt.setScale(0.92);
		titleTxt.textColor = 0xFFE680;
		titleTxt.dropShadow = {dx: 2, dy: 2, color: 0x000000, alpha: 0.95};

		progressTxt = new Text(assets.cnFont, root);
		progressTxt.setPosition(PANEL_X + 410, PANEL_Y + 20);
		progressTxt.setScale(0.68);
		progressTxt.textColor = 0xE6DDD0;
		progressTxt.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.9};

		progressBarGfx = new Graphics(root);

		// Close button
		closeBtnBg = new ScaleGrid(assets.uiButton, 8, 8, root);
		closeBtnBg.setPosition(closeRect.x, closeRect.y);
		closeBtnBg.width = closeRect.w;
		closeBtnBg.height = closeRect.h;

		var closeTxt = new Text(assets.cnFont, root);
		closeTxt.text = "返回";
		closeTxt.setPosition(closeRect.x + closeRect.w * 0.5, closeRect.y + 8);
		closeTxt.setScale(0.68);
		closeTxt.textAlign = Center;
		closeTxt.textColor = 0xFFFFFF;
		closeTxt.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.95};

		// Filter buttons: 全部 / 已完成 / 未完成
		var fSpecs = [
			{f: All, label: "全部成就"},
			{f: Earned, label: "已完成"},
			{f: Locked, label: "未达成"}
		];
		for (i in 0...fSpecs.length) {
			var fx = VIEW_X + i * 144.0;
			var fy = 86.0;
			var fw = 132.0;
			var fh = 34.0;
			var bg = new ScaleGrid(assets.uiButton, 6, 6, root);
			bg.setPosition(fx, fy);
			bg.width = fw;
			bg.height = fh;
			var tx = new Text(assets.cnFont, root);
			tx.setPosition(fx + fw * 0.5, fy + 7);
			tx.setScale(0.64);
			tx.textAlign = Center;
			tx.textColor = 0xFFFFFF;
			tx.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.95};
			filterBtns.push({filter: fSpecs[i].f, label: fSpecs[i].label, x: fx, y: fy, w: fw, h: fh, bg: bg, txt: tx});
		}

		// Scrollable gallery backdrop + mask
		var listBg = new Graphics(root);
		listBg.beginFill(0x130E0A, 0.80);
		listBg.lineStyle(2, 0x543E2C, 0.9);
		listBg.drawRect(VIEW_X - 2, VIEW_Y - 2, VIEW_W + 20, VIEW_H + 4);
		listBg.endFill();

		scrollMask = new Mask(Std.int(VIEW_W), Std.int(VIEW_H), root);
		scrollMask.setPosition(VIEW_X, VIEW_Y);
		scrollContent = new Object(scrollMask);
		scrollBarGfx = new Graphics(root);

		refresh();
	}

	public function getAllAchievements():Array<AchievementMetaDef> {
		return achievements;
	}

	public function setUnlockedAchievements(ids:Array<String>):Void {
		unlockedIds.clear();
		if (ids != null) {
			for (id in ids) unlockedIds.set(stripNamespace(id), true);
		}
		if (isOpen) refresh();
	}

	public function unlockAchievement(id:String):Bool {
		var clean = stripNamespace(id);
		if (clean.length == 0 || unlockedIds.get(clean) == true) return false;
		unlockedIds.set(clean, true);
		if (isOpen) refresh();
		return true;
	}

	public function isAchievementUnlocked(id:String):Bool {
		var clean = stripNamespace(id);
		if (unlockedIds.get(clean) == true) return true;
		if (isEarnedChecker != null && (isEarnedChecker(clean) || isEarnedChecker("mvz2:" + clean))) return true;
		return false;
	}

	public function open():Void {
		isOpen = true;
		root.visible = true;
		scrollY = 0.0;
		targetScrollY = 0.0;
		refresh();
	}

	public function close():Void {
		isOpen = false;
		root.visible = false;
	}

	public function refresh():Void {
		var total = achievements.length;
		var earnedCount = 0;
		for (a in achievements) {
			if (isAchievementUnlocked(a.id)) earnedCount++;
		}
		var pct = total > 0 ? Std.int(Math.round(earnedCount * 100.0 / total)) : 0;
		progressTxt.text = '达成进度：$earnedCount / $total ($pct%)';

		// Draw progress bar beside filter buttons
		progressBarGfx.clear();
		var barX = VIEW_X + 448.0;
		var barY = 94.0;
		var barW = 454.0;
		var barH = 18.0;
		progressBarGfx.beginFill(0x1D1510, 0.92);
		progressBarGfx.lineStyle(1, 0x6A5038, 0.95);
		progressBarGfx.drawRect(barX, barY, barW, barH);
		progressBarGfx.endFill();
		if (earnedCount > 0 && total > 0) {
			progressBarGfx.beginFill(0x5AE086, 0.95);
			progressBarGfx.drawRect(barX + 2, barY + 2, (barW - 4) * (earnedCount / total), barH - 4);
			progressBarGfx.endFill();
		}

		// Update filter tabs
		for (fb in filterBtns) {
			var count = switch (fb.filter) {
				case All: total;
				case Earned: earnedCount;
				case Locked: total - earnedCount;
			};
			fb.txt.text = '${fb.label}($count)';
			var act = (fb.filter == activeFilter);
			fb.bg.tile = act ? assets.uiButtonPressed : assets.uiButton;
			fb.txt.textColor = act ? 0xFFE680 : 0xFFFFFF;
		}

		// Rebuild visible cards
		scrollContent.removeChildren();
		rowWidgets.resize(0);

		var filtered:Array<AchievementMetaDef> = [];
		for (a in achievements) {
			var e = isAchievementUnlocked(a.id);
			if (activeFilter == Earned && !e) continue;
			if (activeFilter == Locked && e) continue;
			filtered.push(a);
		}

		var padX = 5.0;
		var padY = 8.0;
		for (i in 0...filtered.length) {
			var meta = filtered[i];
			var earned = isAchievementUnlocked(meta.id);
			var col = i % COLS;
			var row = Std.int(i / COLS);
			var cx = padX + col * (CARD_W + GAP_X);
			var cy = padY + row * (CARD_H + GAP_Y);
			rowWidgets.push(buildAchievementCard(meta, earned, cx, cy));
		}

		if (filtered.length == 0) {
			var emptyTxt = new Text(assets.cnFont, scrollContent);
			emptyTxt.text = activeFilter == Earned ? "尚未达成任何成就，快去冒险与街机挑战中解锁吧！" : "恭喜！全部 14 项成就均已达成！";
			emptyTxt.setPosition(VIEW_W * 0.5, 160);
			emptyTxt.setScale(0.76);
			emptyTxt.textAlign = Center;
			emptyTxt.textColor = 0xC8BEB0;
		}

		var rows = filtered.length == 0 ? 1 : Std.int((filtered.length + COLS - 1) / COLS);
		var contentH = padY * 2.0 + rows * CARD_H + Math.max(0, rows - 1) * GAP_Y;
		maxScrollY = Math.max(0.0, contentH - VIEW_H);
		scrollY = StatsAchievementsUI.clampFloat(scrollY, 0.0, maxScrollY);
		targetScrollY = StatsAchievementsUI.clampFloat(targetScrollY, 0.0, maxScrollY);
		scrollContent.y = -Math.round(scrollY);
		drawScrollBar();
	}

	function buildAchievementCard(meta:AchievementMetaDef, earned:Bool, cx:Float, cy:Float):AchievementRowWidget {
		var cardObj = new Object(scrollContent);
		cardObj.setPosition(cx, cy);

		var bg = new Graphics(cardObj);
		bg.beginFill(earned ? 0x2A2218 : 0x1B1715, 0.96);
		bg.lineStyle(2, earned ? 0xE6BE58 : 0x4A3E36, 0.92);
		bg.drawRect(0, 0, CARD_W, CARD_H);
		bg.endFill();

		// Icon slot on left (64x64)
		var iconHolder = new Object(cardObj);
		iconHolder.setPosition(44, CARD_H * 0.5);
		StatsAchievementsUI.buildAchievementIcon(assets, meta, iconHolder, 62.0, earned);

		// Name on top-left next to icon
		var nameTxt = new Text(assets.cnFont, cardObj);
		nameTxt.text = meta.name;
		nameTxt.setPosition(86, 10);
		nameTxt.setScale(0.76);
		nameTxt.textColor = earned ? 0xFFE680 : 0xD0C8BE;
		nameTxt.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.95};

		// Earned / Locked status badge on top-right
		var statusTxt = new Text(assets.cnFont, cardObj);
		statusTxt.text = earned ? "已完成！" : "未达成";
		statusTxt.setPosition(CARD_W - 12, 12);
		statusTxt.setScale(0.62);
		statusTxt.textAlign = Right;
		statusTxt.textColor = earned ? 0x58F078 : 0x8E857E;
		statusTxt.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.95};

		// CJK-wrapped description
		var descStr = (hideLockedDescriptions && !earned) ? "？？？" : meta.description;
		var descTxt = new Text(assets.cnFont, cardObj);
		descTxt.text = assets.wrapCnText(descStr, CARD_W - 102.0, 0.58);
		descTxt.setPosition(86, 38);
		descTxt.setScale(0.58);
		descTxt.lineSpacing = 3;
		descTxt.textColor = earned ? 0xEFE6D8 : 0xA69E95;

		var borderGfx = new Graphics(cardObj);
		return {meta: meta, earned: earned, x: cx, y: cy, w: CARD_W, h: CARD_H, borderGfx: borderGfx};
	}

	function drawScrollBar():Void {
		scrollBarGfx.clear();
		var trackX = VIEW_X + VIEW_W + 5;
		var trackY = VIEW_Y + 2;
		var trackW = 10.0;
		var trackH = VIEW_H - 4;
		scrollBarGfx.beginFill(0x1E1610, 0.85);
		scrollBarGfx.drawRect(trackX, trackY, trackW, trackH);
		scrollBarGfx.endFill();
		if (maxScrollY <= 0.5) {
			scrollBarGfx.beginFill(0x5A4635, 0.55);
			scrollBarGfx.drawRect(trackX + 1, trackY + 2, trackW - 2, trackH - 4);
			scrollBarGfx.endFill();
			return;
		}
		var ratio = VIEW_H / (VIEW_H + maxScrollY);
		var thumbH = Math.max(32.0, (trackH - 4) * ratio);
		var thumbY = trackY + 2 + (trackH - 4 - thumbH) * (scrollY / maxScrollY);
		scrollBarGfx.beginFill(0xC99E67, 0.92);
		scrollBarGfx.drawRect(trackX + 1, thumbY, trackW - 2, thumbH);
		scrollBarGfx.endFill();
	}

	public function handleEscape():Bool {
		if (!isOpen) return false;
		close();
		if (onClose != null) onClose();
		return true;
	}

	public function onWheel(delta:Float):Void {
		handleWheel(delta);
	}

	public function handleWheel(delta:Float, ?mx:Float, ?my:Float):Void {
		if (!isOpen || maxScrollY <= 0.0 || delta == 0.0) return;
		targetScrollY = StatsAchievementsUI.clampFloat(targetScrollY + (delta > 0 ? 54.0 : -54.0), 0.0, maxScrollY);
	}

	public function handleClick(mx:Float, my:Float):String {
		if (!isOpen) return "";

		if (StatsAchievementsUI.hitRect(mx, my, closeRect.x, closeRect.y, closeRect.w, closeRect.h)) {
			close();
			if (onClose != null) onClose();
			return "tap";
		}

		for (fb in filterBtns) {
			if (StatsAchievementsUI.hitRect(mx, my, fb.x, fb.y, fb.w, fb.h)) {
				if (activeFilter != fb.filter) {
					activeFilter = fb.filter;
					scrollY = 0.0;
					targetScrollY = 0.0;
					refresh();
				}
				return "tap";
			}
		}

		if (maxScrollY > 0.0 && StatsAchievementsUI.hitRect(mx, my, VIEW_X + VIEW_W + 2, VIEW_Y, 16, VIEW_H)) {
			var frac = StatsAchievementsUI.clampFloat((my - VIEW_Y) / VIEW_H, 0.0, 1.0);
			targetScrollY = frac * maxScrollY;
			return "tap";
		}

		return "";
	}

	public function update(dt:Float, mx:Float, my:Float):Void {
		if (!isOpen) return;

		var diff = targetScrollY - scrollY;
		if (Math.abs(diff) > 0.25) {
			scrollY += diff * Math.min(1.0, dt * 14.0);
			scrollContent.y = -Math.round(scrollY);
			drawScrollBar();
		} else if (scrollY != targetScrollY) {
			scrollY = targetScrollY;
			scrollContent.y = -Math.round(scrollY);
			drawScrollBar();
		}

		closeBtnBg.tile = StatsAchievementsUI.hitRect(mx, my, closeRect.x, closeRect.y, closeRect.w, closeRect.h)
			? assets.uiButtonHighlight : assets.uiButton;

		for (fb in filterBtns) {
			var act = (fb.filter == activeFilter);
			var hov = StatsAchievementsUI.hitRect(mx, my, fb.x, fb.y, fb.w, fb.h);
			fb.bg.tile = act ? assets.uiButtonPressed : (hov ? assets.uiButtonHighlight : assets.uiButton);
		}

		var inside = StatsAchievementsUI.hitRect(mx, my, VIEW_X, VIEW_Y, VIEW_W, VIEW_H);
		var lx = mx - VIEW_X;
		var ly = my - VIEW_Y + scrollY;
		for (rw in rowWidgets) {
			var hov = inside && StatsAchievementsUI.hitRect(lx, ly, rw.x, rw.y, rw.w, rw.h);
			rw.borderGfx.clear();
			if (hov) {
				rw.borderGfx.lineStyle(2, rw.earned ? 0xFFF099 : 0xB8AE9E, 0.95);
				rw.borderGfx.drawRect(1, 1, rw.w - 2, rw.h - 2);
			}
		}
	}

	static function stripNamespace(id:String):String {
		if (id == null) return "";
		var c = id.indexOf(":");
		return c >= 0 ? id.substr(c + 1) : id;
	}
}

typedef ToastQueueItem = {
	header:String,
	title:String,
	accentColor:Int,
	meta:Null<AchievementMetaDef>,
	customTile:Null<Tile>
};

/**
 * 1:1 MVZ2 Floating Achievement / Content-Unlock Banner (Assets/Prefabs/UI/AchievementHint.prefab + AchievementHintController.cs):
 *   - FIFO toast queue sliding cleanly in/out from top-right.
 *   - Supports all 14 achievements ("完成成就！") + 3 notifies ("已解锁内容：") + custom banners.
 *   - Clickable to dismiss early; never intercepts clicks outside its bounding box.
 */
class AchievementToastUI {
	static inline final TOAST_W:Float = 312.0;
	static inline final TOAST_H:Float = 68.0;
	static inline final SHOWN_Y:Float = 14.0;
	static inline final HIDDEN_Y:Float = -84.0;
	static inline final TOAST_X:Float = LevelRenderer.VIEW_WIDTH - TOAST_W - 16.0;

	public final root:Object;
	final assets:AssetBank;
	final metaById:Map<String, AchievementMetaDef> = new Map();
	final queue:Array<ToastQueueItem> = [];

	final cardRoot:Object;
	final accentBar:Graphics;
	final iconHolder:Object;
	final headerTxt:Text;
	final titleTxt:Text;

	public var showDuration:Float = 4.5;
	var showTimeout:Float = 0.0;
	var showBlend:Float = 0.0;

	public function new(assets:AssetBank, parent:Object) {
		this.assets = assets;
		this.root = new Object(parent);

		for (m in StatsAchievementsUI.loadAchievementsMeta(assets)) {
			metaById.set(m.id, m);
		}

		cardRoot = new Object(root);
		cardRoot.setPosition(TOAST_X, HIDDEN_Y);
		cardRoot.visible = false;

		var form = new ScaleGrid(assets.uiForm, 8, 8, cardRoot);
		form.width = TOAST_W;
		form.height = TOAST_H;

		var inner = new Graphics(cardRoot);
		inner.beginFill(0x16110D, 0.90);
		inner.drawRect(5, 5, TOAST_W - 10, TOAST_H - 10);
		inner.endFill();

		accentBar = new Graphics(cardRoot);

		iconHolder = new Object(cardRoot);
		iconHolder.setPosition(36, TOAST_H * 0.5);

		headerTxt = new Text(assets.cnFont, cardRoot);
		headerTxt.setPosition(70, 10);
		headerTxt.setScale(0.64);
		headerTxt.textColor = 0x58F078;
		headerTxt.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.95};

		titleTxt = new Text(assets.cnFont, cardRoot);
		titleTxt.setPosition(70, 34);
		titleTxt.setScale(0.74);
		titleTxt.textColor = 0xFFFFFF;
		titleTxt.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.95};
	}

	public function enqueueAchievement(achievementId:String):Void {
		if (achievementId == null || achievementId.length == 0) return;
		var clean = achievementId;
		var colon = clean.indexOf(":");
		if (colon >= 0) clean = clean.substr(colon + 1);
		var meta = metaById.get(clean);
		if (meta != null) {
			queue.push({
				header: meta.isNotify ? "已解锁内容：" : "完成成就！",
				title: meta.name,
				accentColor: meta.isNotify ? 0xFFE680 : 0x58F078,
				meta: meta,
				customTile: null
			});
		} else {
			queue.push({
				header: "完成成就！",
				title: clean,
				accentColor: 0x58F078,
				meta: null,
				customTile: null
			});
		}
	}

	public function enqueueCustom(headerText:String, titleText:String, ?iconTile:Tile, accentColor:Int = 0xFFE680):Void {
		queue.push({
			header: headerText,
			title: titleText,
			accentColor: accentColor,
			meta: null,
			customTile: iconTile
		});
	}

	public function isShowing():Bool {
		return showBlend > 0.02 || queue.length > 0;
	}

	public function dismissCurrent():Void {
		showTimeout = 0.0;
	}

	public function handleClick(mx:Float, my:Float):Bool {
		if (!cardRoot.visible || showBlend < 0.2) return false;
		if (StatsAchievementsUI.hitRect(mx, my, cardRoot.x, cardRoot.y, TOAST_W, TOAST_H)) {
			dismissCurrent();
			return true;
		}
		return false;
	}

	public function update(dt:Float):Void {
		if (showBlend <= 0.005 && queue.length > 0) {
			var next = queue.shift();
			if (next != null) {
				applyItem(next);
				showTimeout = showDuration;
			}
		}

		var speed = Math.min(1.0, dt * 10.0);
		if (showTimeout > 0.0) {
			showTimeout -= dt;
			showBlend += (1.0 - showBlend) * speed;
		} else {
			showBlend += (0.0 - showBlend) * speed;
		}

		cardRoot.visible = showBlend > 0.01;
		if (cardRoot.visible) {
			var ease = 1.0 - (1.0 - showBlend) * (1.0 - showBlend);
			cardRoot.y = HIDDEN_Y + (SHOWN_Y - HIDDEN_Y) * ease;
			cardRoot.alpha = Math.min(1.0, showBlend * 1.4);
		}
	}

	function applyItem(item:ToastQueueItem):Void {
		headerTxt.text = item.header;
		headerTxt.textColor = item.accentColor;
		titleTxt.text = assets.wrapCnText(item.title, TOAST_W - 84.0, 0.72);

		accentBar.clear();
		accentBar.beginFill(item.accentColor, 0.95);
		accentBar.drawRect(5, 5, 4, TOAST_H - 10);
		accentBar.endFill();

		iconHolder.removeChildren();
		if (item.customTile != null) {
			StatsAchievementsUI.addCenteredScaledSprite(item.customTile, iconHolder, 0, 0, 44.0);
		} else if (item.meta != null) {
			StatsAchievementsUI.buildAchievementIcon(assets, item.meta, iconHolder, 44.0, true);
		} else {
			StatsAchievementsUI.addCenteredScaledSprite(assets.starshardDefault, iconHolder, 0, 0, 42.0);
		}
	}
}

typedef DiffBtnWidget = {
	meta:DifficultyMetaDef,
	x:Float,
	y:Float,
	w:Float,
	h:Float,
	bg:ScaleGrid,
	indicator:Graphics,
	txt:Text
};

typedef SubTabWidget = {
	tab:SelectorSubTab,
	x:Float,
	y:Float,
	w:Float,
	h:Float,
	bg:ScaleGrid,
	txt:Text
};

typedef SelectorGridCell = {
	id:String,
	name:String,
	tooltip:String,
	badge:String,
	unlocked:Bool,
	selected:Bool,
	x:Float,
	y:Float,
	w:Float,
	h:Float,
	hoverGfx:Graphics
};

/**
 * 1:1 MVZ2 Stage-Prep Artifact + Curse + Difficulty Selector Panel
 * (SelectArtifactDialog.prefab + CurseChoosingDialog.cs + artifacts.xml + curses.xml + difficulties.xml):
 *   - Sits cleanly on the right side during Blueprint Choosing (x=456, y=88, w=548, h=492, matching BlueprintChooserUI height!).
 *   - Top row: Difficulty selector (简单 / 普通 / 困难).
 *   - Equipped Artifact Slots strip (up to maxArtifactSlots=3) + click-to-unequip.
 *   - Sub-tabs: 制品 (all 33 artifacts) & 诅咒 (all 7 curses, with Select-All & Clear-All buttons!).
 *   - Scrollable grid with mouse wheel support, hover highlight, and CJK-wrapped bottom tooltip box.
 */
class ArtifactSelectorPanel {
	public static inline final PANEL_W:Float = 548.0;
	public static inline final PANEL_H:Float = 492.0;
	public static inline final DEFAULT_X:Float = 458.0;
	public static inline final DEFAULT_Y:Float = 88.0;

	static inline final VIEW_X:Float = 16.0;
	static inline final VIEW_Y:Float = 152.0;
	static inline final VIEW_W:Float = 502.0;
	static inline final VIEW_H:Float = 224.0;

	static inline final INFO_X:Float = 16.0;
	static inline final INFO_Y:Float = 384.0;
	static inline final INFO_W:Float = 516.0;
	static inline final INFO_H:Float = 94.0;

	public final root:Object;
	final assets:AssetBank;
	final save:SaveManager;

	final artifacts:Array<ArtifactMetaDef>;
	final curses:Array<CurseMetaDef>;
	final difficulties:Array<DifficultyMetaDef>;

	public final selectedArtifacts:Array<String> = [];
	public final selectedCurses:Array<String> = [];
	public var selectedDifficulty:String = "mvz2:normal";
	public var maxArtifactSlots:Int = 3;
	public var unlockAllOverride:Bool = false;

	public var isArtifactUnlockedChecker:Null<String->Bool> = null;
	public var isCurseUnlockedChecker:Null<String->Bool> = null;
	public var onArtifactsChanged:Null<Array<String>->Void> = null;
	public var onCursesChanged:Null<Array<String>->Void> = null;
	public var onDifficultyChanged:Null<String->Void> = null;
	public var onClose:Null<Void->Void> = null;

	public var isOpen:Bool = false;
	public var slideEnabled:Bool = true;
	var anchorX:Float = DEFAULT_X;
	var anchorY:Float = DEFAULT_Y;
	var slideProgress:Float = 0.0;
	var activeSubTab:SelectorSubTab = Artifacts;

	final diffBtns:Array<DiffBtnWidget> = [];
	final subTabBtns:Array<SubTabWidget> = [];
	final slotBarRoot:Object;
	final slotHitRects:Array<{idx:Int, x:Float, y:Float, w:Float, h:Float}> = [];
	final curseQuickRoot:Object;
	final selectAllBg:ScaleGrid;
	final clearAllBg:ScaleGrid;
	final selectAllRect = {x: 344.0, y: 112.0, w: 88.0, h: 30.0};
	final clearAllRect = {x: 440.0, y: 112.0, w: 88.0, h: 30.0};

	final scrollMask:Mask;
	final scrollContent:Object;
	final scrollBarGfx:Graphics;
	final cells:Array<SelectorGridCell> = [];
	var scrollY:Float = 0.0;
	var targetScrollY:Float = 0.0;
	var maxScrollY:Float = 0.0;

	final infoTitleTxt:Text;
	final infoBadgeTxt:Text;
	final infoDescTxt:Text;

	public function new(assets:AssetBank, save:SaveManager, parent:Object) {
		this.assets = assets;
		this.save = save;
		this.root = new Object(parent);
		this.root.setPosition(LevelRenderer.VIEW_WIDTH + 24, anchorY);
		this.root.visible = false;

		artifacts = StatsAchievementsUI.loadArtifactsMeta(assets);
		curses = StatsAchievementsUI.loadCursesMeta(assets);
		difficulties = StatsAchievementsUI.loadDifficultiesMeta(assets);

		// 1. Real 9-slice form.png panel
		var bg = new ScaleGrid(assets.uiForm, 10, 10, root);
		bg.width = PANEL_W;
		bg.height = PANEL_H;

		// Header: Title + Difficulty Selector (简单 / 普通 / 困难)
		var hdrTxt = new Text(assets.cnFont, root);
		hdrTxt.text = "战前配装 · 难度与制品";
		hdrTxt.setPosition(18, 12);
		hdrTxt.setScale(0.76);
		hdrTxt.textColor = 0xFFE680;
		hdrTxt.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.95};

		var diffStartX = 276.0;
		var diffW = 82.0;
		var diffH = 30.0;
		for (i in 0...difficulties.length) {
			var dm = difficulties[i];
			var dx = diffStartX + i * (diffW + 6.0);
			var dy = 10.0;
			var dBg = new ScaleGrid(assets.uiButton, 6, 6, root);
			dBg.setPosition(dx, dy);
			dBg.width = diffW;
			dBg.height = diffH;

			var ind = new Graphics(root);

			var dTxt = new Text(assets.cnFont, root);
			dTxt.text = dm.name;
			dTxt.setPosition(dx + diffW * 0.5, dy + 6);
			dTxt.setScale(0.64);
			dTxt.textAlign = Center;
			dTxt.textColor = 0xFFFFFF;
			dTxt.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.95};

			diffBtns.push({meta: dm, x: dx, y: dy, w: diffW, h: diffH, bg: dBg, indicator: ind, txt: dTxt});
		}

		// 2. Sub-tabs: 制品 (33) | 诅咒 (7)
		var subSpecs = [
			{tab: Artifacts, x: 16.0, w: 254.0},
			{tab: Curses, x: 278.0, w: 254.0}
		];
		for (sp in subSpecs) {
			var sBg = new ScaleGrid(assets.uiButton, 6, 6, root);
			sBg.setPosition(sp.x, 52.0);
			sBg.width = sp.w;
			sBg.height = 34.0;

			var sTxt = new Text(assets.cnFont, root);
			sTxt.setPosition(sp.x + sp.w * 0.5, 59.0);
			sTxt.setScale(0.68);
			sTxt.textAlign = Center;
			sTxt.textColor = 0xFFFFFF;
			sTxt.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.95};

			subTabBtns.push({tab: sp.tab, x: sp.x, y: 52.0, w: sp.w, h: 34.0, bg: sBg, txt: sTxt});
		}

		// 3. Context bar (Equipped Artifact Slots on Artifacts tab / Quick buttons on Curses tab)
		var barBg = new Graphics(root);
		barBg.beginFill(0x19130F, 0.85);
		barBg.lineStyle(1, 0x5C4634, 0.9);
		barBg.drawRect(16, 94, PANEL_W - 32, 52);
		barBg.endFill();

		slotBarRoot = new Object(root);

		curseQuickRoot = new Object(root);
		curseQuickRoot.visible = false;
		var curseHint = new Text(assets.cnFont, curseQuickRoot);
		curseHint.text = "勾选诅咒提升关卡挑战难度与通关荣誉";
		curseHint.setPosition(28, 118);
		curseHint.setScale(0.58);
		curseHint.textColor = 0xE6B8B8;

		selectAllBg = new ScaleGrid(assets.uiButton, 6, 6, curseQuickRoot);
		selectAllBg.setPosition(selectAllRect.x, selectAllRect.y);
		selectAllBg.width = selectAllRect.w;
		selectAllBg.height = selectAllRect.h;
		var saTxt = new Text(assets.cnFont, curseQuickRoot);
		saTxt.text = "全选";
		saTxt.setPosition(selectAllRect.x + selectAllRect.w * 0.5, selectAllRect.y + 6);
		saTxt.setScale(0.60);
		saTxt.textAlign = Center;
		saTxt.textColor = 0xFFFFFF;

		clearAllBg = new ScaleGrid(assets.uiButton, 6, 6, curseQuickRoot);
		clearAllBg.setPosition(clearAllRect.x, clearAllRect.y);
		clearAllBg.width = clearAllRect.w;
		clearAllBg.height = clearAllRect.h;
		var caTxt = new Text(assets.cnFont, curseQuickRoot);
		caTxt.text = "清空";
		caTxt.setPosition(clearAllRect.x + clearAllRect.w * 0.5, clearAllRect.y + 6);
		caTxt.setScale(0.60);
		caTxt.textAlign = Center;
		caTxt.textColor = 0xFFFFFF;

		// 4. Scrollable Grid Viewport + h2d.Mask
		var viewBg = new Graphics(root);
		viewBg.beginFill(0x130E0A, 0.80);
		viewBg.lineStyle(2, 0x543E2C, 0.9);
		viewBg.drawRect(VIEW_X - 1, VIEW_Y - 1, VIEW_W + 16, VIEW_H + 2);
		viewBg.endFill();

		scrollMask = new Mask(Std.int(VIEW_W), Std.int(VIEW_H), root);
		scrollMask.setPosition(VIEW_X, VIEW_Y);
		scrollContent = new Object(scrollMask);
		scrollBarGfx = new Graphics(root);

		// 5. Bottom Tooltip Box (CJK-wrapped via AssetBank.wrapCnText)
		var infoBg = new Graphics(root);
		infoBg.beginFill(0x17110D, 0.88);
		infoBg.lineStyle(2, 0x604936, 0.92);
		infoBg.drawRect(INFO_X, INFO_Y, INFO_W, INFO_H);
		infoBg.endFill();

		infoTitleTxt = new Text(assets.cnFont, root);
		infoTitleTxt.setPosition(INFO_X + 12, INFO_Y + 8);
		infoTitleTxt.setScale(0.70);
		infoTitleTxt.textColor = 0xFFE680;
		infoTitleTxt.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.95};

		infoBadgeTxt = new Text(assets.cnFont, root);
		infoBadgeTxt.setPosition(INFO_X + INFO_W - 12, INFO_Y + 10);
		infoBadgeTxt.setScale(0.58);
		infoBadgeTxt.textAlign = Right;
		infoBadgeTxt.textColor = 0xA8E6B0;

		infoDescTxt = new Text(assets.cnFont, root);
		infoDescTxt.setPosition(INFO_X + 12, INFO_Y + 34);
		infoDescTxt.setScale(0.58);
		infoDescTxt.lineSpacing = 3;
		infoDescTxt.textColor = 0xEFE6D8;

		refresh();
	}

	public function setPosition(x:Float, y:Float):Void {
		anchorX = x;
		anchorY = y;
		root.y = y;
		if (!slideEnabled && isOpen) root.x = x;
	}

	public function open():Void {
		isOpen = true;
		root.visible = true;
		if (!slideEnabled) {
			slideProgress = 1.0;
			root.setPosition(anchorX, anchorY);
		}
		refresh();
	}

	public function close():Void {
		isOpen = false;
		if (!slideEnabled) {
			slideProgress = 0.0;
			root.visible = false;
		}
	}

	public function forceHide():Void {
		isOpen = false;
		slideProgress = 0.0;
		root.visible = false;
	}

	public function setEquippedArtifacts(ids:Array<String>):Void {
		selectedArtifacts.resize(0);
		if (ids != null) {
			for (id in ids) {
				var norm = StatsAchievementsUI.normalizeId(id);
				if (selectedArtifacts.length < maxArtifactSlots && selectedArtifacts.indexOf(norm) < 0) {
					selectedArtifacts.push(norm);
				}
			}
		}
		refresh();
	}

	public function setActiveCurses(ids:Array<String>):Void {
		selectedCurses.resize(0);
		if (ids != null) {
			for (id in ids) {
				var norm = StatsAchievementsUI.normalizeId(id);
				if (selectedCurses.indexOf(norm) < 0) selectedCurses.push(norm);
			}
		}
		refresh();
	}

	public function setDifficulty(diffId:String):Void {
		selectedDifficulty = StatsAchievementsUI.normalizeId(diffId);
		refresh();
	}

	public function refresh():Void {
		// 1. Difficulty buttons
		for (db in diffBtns) {
			var sel = (db.meta.id == selectedDifficulty);
			db.bg.tile = sel ? assets.uiButtonPressed : assets.uiButton;
			db.txt.textColor = sel ? db.meta.accentColor : 0xEFEFEF;
			db.indicator.clear();
			if (sel) {
				db.indicator.beginFill(db.meta.accentColor, 1.0);
				db.indicator.drawRect(db.x + 4, db.y + db.h - 3, db.w - 8, 3);
				db.indicator.endFill();
			}
		}

		// 2. Sub-tabs
		for (sb in subTabBtns) {
			var act = (sb.tab == activeSubTab);
			sb.bg.tile = act ? assets.uiButtonPressed : assets.uiButton;
			sb.txt.textColor = act ? 0xFFE680 : 0xEFEFEF;
			sb.txt.text = sb.tab == Artifacts
				? '制品 (${selectedArtifacts.length}/$maxArtifactSlots · 共${artifacts.length})'
				: '诅咒 (${selectedCurses.length}/${curses.length})';
		}

		slotBarRoot.visible = (activeSubTab == Artifacts);
		curseQuickRoot.visible = (activeSubTab == Curses);

		// 3. Rebuild Equipped Artifact Slots strip
		slotBarRoot.removeChildren();
		slotHitRects.resize(0);
		if (activeSubTab == Artifacts) {
			var lbl = new Text(assets.cnFont, slotBarRoot);
			lbl.text = "已装备槽位\n(点击移除)";
			lbl.setPosition(26, 102);
			lbl.setScale(0.54);
			lbl.lineSpacing = 2;
			lbl.textColor = 0xC8BEB0;

			var slotStartX = 134.0;
			var slotW = 124.0;
			var slotH = 38.0;
			var slots = maxArtifactSlots < 1 ? 1 : (maxArtifactSlots > 3 ? 3 : maxArtifactSlots);
			for (i in 0...slots) {
				var sx = slotStartX + i * (slotW + 10.0);
				var sy = 101.0;
				var equippedId = i < selectedArtifacts.length ? selectedArtifacts[i] : null;
				var g = new Graphics(slotBarRoot);
				g.beginFill(equippedId != null ? 0x2F2519 : 0x15110E, 0.95);
				g.lineStyle(2, equippedId != null ? 0xFFE066 : 0x4A3C30, 0.92);
				g.drawRect(sx, sy, slotW, slotH);
				g.endFill();

				if (equippedId != null) {
					var meta = findArtifact(equippedId);
					var icObj = new Object(slotBarRoot);
					icObj.setPosition(sx + 20, sy + slotH * 0.5);
					buildArtifactIcon(meta, icObj, 26.0, true);

					var t = new Text(assets.cnFont, slotBarRoot);
					t.text = meta != null ? meta.name : equippedId;
					t.setPosition(sx + 38, sy + 10);
					t.setScale(0.54);
					t.textColor = 0xFFE680;
				} else {
					var emptyT = new Text(assets.cnFont, slotBarRoot);
					emptyT.text = '空槽位 ${i + 1}';
					emptyT.setPosition(sx + slotW * 0.5, sy + 10);
					emptyT.setScale(0.54);
					emptyT.textAlign = Center;
					emptyT.textColor = 0x7A7068;
				}
				slotHitRects.push({idx: i, x: sx, y: sy, w: slotW, h: slotH});
			}
		}

		// 4. Rebuild Scrollable Grid Cells
		scrollContent.removeChildren();
		cells.resize(0);

		if (activeSubTab == Artifacts) {
			var cols = 4;
			var cellW = 116.0;
			var cellH = 66.0;
			var gapX = 8.0;
			var gapY = 8.0;
			var padX = 6.0;
			var padY = 8.0;

			for (i in 0...artifacts.length) {
				var a = artifacts[i];
				var col = i % cols;
				var row = Std.int(i / cols);
				var cx = padX + col * (cellW + gapX);
				var cy = padY + row * (cellH + gapY);
				var unlocked = isArtifactUnlocked(a);
				var selected = selectedArtifacts.indexOf(a.id) >= 0;

				var cObj = new Object(scrollContent);
				cObj.setPosition(cx, cy);

				var cardGfx = new Graphics(cObj);
				cardGfx.beginFill(selected ? 0x352B18 : (unlocked ? 0x221B15 : 0x171416), 0.96);
				cardGfx.lineStyle(2, selected ? 0x66EE88 : (unlocked ? 0x5E4A3A : 0x3A353C), 0.92);
				cardGfx.drawRect(0, 0, cellW, cellH);
				cardGfx.endFill();

				var icObj = new Object(cObj);
				icObj.setPosition(cellW * 0.5, 24);
				buildArtifactIcon(a, icObj, 32.0, unlocked);

				var nameTxt = new Text(assets.cnFont, cObj);
				var dispName = unlocked ? a.name : "？？？";
				nameTxt.text = dispName.length > 6 ? dispName.substr(0, 6) : dispName;
				nameTxt.setPosition(cellW * 0.5, 44);
				nameTxt.setScale(0.50);
				nameTxt.textAlign = Center;
				nameTxt.textColor = selected ? 0x8EF0A4 : (unlocked ? 0xF4EAD8 : 0x807A84);

				if (selected) {
					var chk = new Text(assets.cnFont, cObj);
					chk.text = "✓";
					chk.setPosition(cellW - 10, 2);
					chk.setScale(0.56);
					chk.textAlign = Center;
					chk.textColor = 0x66EE88;
				}

				var hoverGfx = new Graphics(cObj);
				cells.push({
					id: a.id,
					name: unlocked ? a.name : "未解锁制品",
					tooltip: unlocked ? a.tooltip : '解锁条件：推进主线或在香霖堂解锁（${a.chapterLabel}）',
					badge: selected ? '已装备 · ${a.chapterLabel}' : a.chapterLabel,
					unlocked: unlocked,
					selected: selected,
					x: cx,
					y: cy,
					w: cellW,
					h: cellH,
					hoverGfx: hoverGfx
				});
			}

			var rows = Std.int((artifacts.length + cols - 1) / cols);
			var contentH = padY * 2.0 + rows * cellH + Math.max(0, rows - 1) * gapY;
			maxScrollY = Math.max(0.0, contentH - VIEW_H);
		} else {
			// Curses tab: clean 2-column cards with full curse name + short effect!
			var cols = 2;
			var cellW = 240.0;
			var cellH = 60.0;
			var gapX = 10.0;
			var gapY = 8.0;
			var padX = 6.0;
			var padY = 8.0;

			for (i in 0...curses.length) {
				var cu = curses[i];
				var col = i % cols;
				var row = Std.int(i / cols);
				var cx = padX + col * (cellW + gapX);
				var cy = padY + row * (cellH + gapY);
				var unlocked = isCurseUnlocked(cu);
				var selected = selectedCurses.indexOf(cu.id) >= 0;

				var cObj = new Object(scrollContent);
				cObj.setPosition(cx, cy);

				var cardGfx = new Graphics(cObj);
				cardGfx.beginFill(selected ? 0x381A22 : (unlocked ? 0x22171B : 0x171416), 0.96);
				cardGfx.lineStyle(2, selected ? 0xFF5A6E : (unlocked ? 0x62404A : 0x3A353C), 0.92);
				cardGfx.drawRect(0, 0, cellW, cellH);
				cardGfx.endFill();

				var icObj = new Object(cObj);
				icObj.setPosition(28, cellH * 0.5);
				buildCurseIcon(cu, icObj, 34.0, unlocked);

				var nameTxt = new Text(assets.cnFont, cObj);
				nameTxt.text = unlocked ? cu.name : "？？？";
				nameTxt.setPosition(54, 8);
				nameTxt.setScale(0.60);
				nameTxt.textColor = selected ? 0xFF8A98 : (unlocked ? 0xF4E2E2 : 0x807A84);

				var effTxt = new Text(assets.cnFont, cObj);
				effTxt.text = unlocked ? assets.wrapCnText(cu.tooltip, cellW - 64.0, 0.46) : "未解锁";
				effTxt.setPosition(54, 30);
				effTxt.setScale(0.46);
				effTxt.textColor = 0xD4B8BC;

				if (selected) {
					var chk = new Text(assets.cnFont, cObj);
					chk.text = "✓";
					chk.setPosition(cellW - 12, 6);
					chk.setScale(0.62);
					chk.textAlign = Center;
					chk.textColor = 0xFF6B7E;
				}

				var hoverGfx = new Graphics(cObj);
				cells.push({
					id: cu.id,
					name: unlocked ? cu.name : "未解锁诅咒",
					tooltip: unlocked ? cu.tooltip : "解锁对应章节诅咒后可启用。",
					badge: selected ? "已启用诅咒" : "点击启用/关闭",
					unlocked: unlocked,
					selected: selected,
					x: cx,
					y: cy,
					w: cellW,
					h: cellH,
					hoverGfx: hoverGfx
				});
			}

			var rows = Std.int((curses.length + cols - 1) / cols);
			var contentH = padY * 2.0 + rows * cellH + Math.max(0, rows - 1) * gapY;
			maxScrollY = Math.max(0.0, contentH - VIEW_H);
		}

		scrollY = StatsAchievementsUI.clampFloat(scrollY, 0.0, maxScrollY);
		targetScrollY = StatsAchievementsUI.clampFloat(targetScrollY, 0.0, maxScrollY);
		scrollContent.y = -Math.round(scrollY);
		drawScrollBar();
		showDefaultTooltip();
	}

	function buildArtifactIcon(meta:Null<ArtifactMetaDef>, parent:Object, size:Float, unlocked:Bool):Void {
		if (meta == null) return;
		var realTile = StatsAchievementsUI.tryLoadSpriteRef(meta.spriteRef);
		var tint = unlocked ? 0xFFFFFF : 0x524E58;
		if (realTile != null) {
			StatsAchievementsUI.addCenteredScaledSprite(realTile, parent, 0, 0, size, tint, unlocked ? 1.0 : 0.72);
			return;
		}
		var g = new Graphics(parent);
		g.beginFill(unlocked ? StatsAchievementsUI.darkenHex(meta.accentColor, 0.34) : 0x221E24, 0.95);
		g.lineStyle(1, unlocked ? meta.accentColor : 0x4C4852, 0.85);
		g.drawCircle(0, 0, size * 0.48);
		g.endFill();

		var fallback:Null<Tile> = switch (meta.id) {
			case "mvz2:dream_key": assets.dreamKey != null ? assets.dreamKey : assets.starshardDefault;
			case "mvz2:nether_star": assets.starshardDefault;
			case "mvz2:almanac": assets.mapPickupTile;
			case "mvz2:hoe": assets.pickaxe;
			case "mvz2:lightbomb": assets.tnt;
			case "mvz2:ghostly_cart": assets.minecart;
			case "mvz2:magma_stone": assets.soulfireBall;
			case "mvz2:broken_lantern": assets.glowstone;
			default: assets.starshardHalloween;
		};
		StatsAchievementsUI.addCenteredScaledSprite(fallback, parent, 0, 0, size * 0.72, unlocked ? meta.accentColor : 0x56525C, unlocked ? 1.0 : 0.7);
	}

	function buildCurseIcon(meta:CurseMetaDef, parent:Object, size:Float, unlocked:Bool):Void {
		var realTile = StatsAchievementsUI.tryLoadSpriteRef(meta.spriteRef);
		var tint = unlocked ? 0xFFFFFF : 0x524E58;
		if (realTile != null) {
			StatsAchievementsUI.addCenteredScaledSprite(realTile, parent, 0, 0, size, tint, unlocked ? 1.0 : 0.72);
			return;
		}
		var g = new Graphics(parent);
		g.beginFill(unlocked ? StatsAchievementsUI.darkenHex(meta.accentColor, 0.28) : 0x1E1A20, 0.95);
		g.lineStyle(2, unlocked ? meta.accentColor : 0x4A4650, 0.9);
		g.drawCircle(0, 0, size * 0.48);
		g.endFill();

		var fallback:Null<Tile> = switch (meta.id) {
			case "mvz2:withers_skull": assets.skeletonHead;
			case "mvz2:the_creatures_brain" | "mvz2:the_giants_flesh": assets.zombieHead;
			case "mvz2:red_dragons_scale": assets.soulfireBall;
			case "mvz2:locked_chests_chains": assets.magichestFrames.length > 0 ? assets.magichestFrames[0] : assets.obsidianFrames[0];
			default: assets.lightningOrbFrames.length > 0 ? assets.lightningOrbFrames[0] : assets.ghostHeadwear;
		};
		StatsAchievementsUI.addCenteredScaledSprite(fallback, parent, 0, 0, size * 0.72, unlocked ? meta.accentColor : 0x56525C, unlocked ? 1.0 : 0.7);
	}

	function drawScrollBar():Void {
		scrollBarGfx.clear();
		var trackX = VIEW_X + VIEW_W + 4;
		var trackY = VIEW_Y + 2;
		var trackW = 8.0;
		var trackH = VIEW_H - 4;
		scrollBarGfx.beginFill(0x1E1610, 0.85);
		scrollBarGfx.drawRect(trackX, trackY, trackW, trackH);
		scrollBarGfx.endFill();
		if (maxScrollY <= 0.5) {
			scrollBarGfx.beginFill(0x5A4635, 0.55);
			scrollBarGfx.drawRect(trackX + 1, trackY + 2, trackW - 2, trackH - 4);
			scrollBarGfx.endFill();
			return;
		}
		var ratio = VIEW_H / (VIEW_H + maxScrollY);
		var thumbH = Math.max(26.0, (trackH - 4) * ratio);
		var thumbY = trackY + 2 + (trackH - 4 - thumbH) * (scrollY / maxScrollY);
		scrollBarGfx.beginFill(0xC99E67, 0.92);
		scrollBarGfx.drawRect(trackX + 1, thumbY, trackW - 2, thumbH);
		scrollBarGfx.endFill();
	}

	function showTooltip(title:String, badge:String, desc:String, badgeCol:Int):Void {
		infoTitleTxt.text = title;
		infoBadgeTxt.text = badge;
		infoBadgeTxt.textColor = badgeCol;
		infoDescTxt.text = assets.wrapCnText(desc, INFO_W - 24.0, 0.58);
	}

	function showDefaultTooltip():Void {
		var dm = findDifficulty(selectedDifficulty);
		var diffName = dm != null ? dm.name : "普通";
		if (activeSubTab == Artifacts) {
			showTooltip(
				'战前制品配装（当前难度：$diffName）',
				'槽位 ${selectedArtifacts.length}/$maxArtifactSlots',
				"悬停任意制品查看详细效果，点击即可装备或移除；上方可随时切换简单/普通/困难难度。",
				0xA8E6B0
			);
		} else {
			showTooltip(
				'战前诅咒配置（当前难度：$diffName）',
				'已启用 ${selectedCurses.length} 项诅咒',
				"诅咒会为本关施加额外高难限制。可单独勾选，或点击「全选 / 清空」快速配置！",
				0xFF8A98
			);
		}
	}

	function isArtifactUnlocked(meta:ArtifactMetaDef):Bool {
		if (unlockAllOverride || isFreePlaySave()) return true;
		if (isArtifactUnlockedChecker != null) return isArtifactUnlockedChecker(meta.id);
		if (meta.unlockCondition == null || meta.unlockCondition.length == 0) return true;
		if (StringTools.startsWith(meta.unlockCondition, "mvz2:level.")) {
			var stId = "mvz2:" + meta.unlockCondition.substr("mvz2:level.".length);
			return save.isStageCleared(stId);
		}
		// Store / later chapter artifacts default to unlocked once Halloween chapter is unlocked unless checker overrides
		return save.isChapterUnlocked("halloween");
	}

	function isCurseUnlocked(meta:CurseMetaDef):Bool {
		if (unlockAllOverride || isFreePlaySave()) return true;
		if (isCurseUnlockedChecker != null) return isCurseUnlockedChecker(meta.id);
		return save.isChapterUnlocked("halloween");
	}

	function isFreePlaySave():Bool {
		return save.isChapterUnlocked("mountain") && save.isChapterUnlocked("palace");
	}

	function findArtifact(id:String):Null<ArtifactMetaDef> {
		for (a in artifacts) if (a.id == id) return a;
		return null;
	}

	function findDifficulty(id:String):Null<DifficultyMetaDef> {
		for (d in difficulties) if (d.id == id) return d;
		return null;
	}

	public function handleEscape():Bool {
		if (!isOpen) return false;
		close();
		if (onClose != null) onClose();
		return true;
	}

	public function onWheel(delta:Float):Void {
		handleWheel(delta);
	}

	public function handleWheel(delta:Float, ?mx:Float, ?my:Float):Void {
		if (!isOpen || maxScrollY <= 0.0 || delta == 0.0) return;
		if (mx != null && my != null) {
			var lx = mx - root.x;
			var ly = my - root.y;
			if (!StatsAchievementsUI.hitRect(lx, ly, 0, 0, PANEL_W, PANEL_H)) return;
		}
		targetScrollY = StatsAchievementsUI.clampFloat(targetScrollY + (delta > 0 ? 48.0 : -48.0), 0.0, maxScrollY);
	}

	public function handleClick(mx:Float, my:Float):String {
		if (!isOpen || (slideEnabled && slideProgress < 0.75)) return "";
		var lx = mx - root.x;
		var ly = my - root.y;
		if (!StatsAchievementsUI.hitRect(lx, ly, 0, 0, PANEL_W, PANEL_H)) return "";

		// 1. Difficulty selector buttons
		for (db in diffBtns) {
			if (StatsAchievementsUI.hitRect(lx, ly, db.x, db.y, db.w, db.h)) {
				if (selectedDifficulty != db.meta.id) {
					selectedDifficulty = db.meta.id;
					refresh();
					if (onDifficultyChanged != null) onDifficultyChanged(selectedDifficulty);
				}
				return "tap";
			}
		}

		// 2. Sub-tab buttons
		for (sb in subTabBtns) {
			if (StatsAchievementsUI.hitRect(lx, ly, sb.x, sb.y, sb.w, sb.h)) {
				if (activeSubTab != sb.tab) {
					activeSubTab = sb.tab;
					scrollY = 0.0;
					targetScrollY = 0.0;
					refresh();
				}
				return "tap";
			}
		}

		// 3. Context bar clicks (Equipped slots unequip OR Curse Select-All / Clear-All)
		if (activeSubTab == Artifacts) {
			for (sr in slotHitRects) {
				if (StatsAchievementsUI.hitRect(lx, ly, sr.x, sr.y, sr.w, sr.h)) {
					if (sr.idx < selectedArtifacts.length) {
						selectedArtifacts.splice(sr.idx, 1);
						refresh();
						if (onArtifactsChanged != null) onArtifactsChanged(selectedArtifacts);
						return "paper";
					}
					return "tap";
				}
			}
		} else {
			if (StatsAchievementsUI.hitRect(lx, ly, selectAllRect.x, selectAllRect.y, selectAllRect.w, selectAllRect.h)) {
				selectedCurses.resize(0);
				for (c in curses) if (isCurseUnlocked(c)) selectedCurses.push(c.id);
				refresh();
				if (onCursesChanged != null) onCursesChanged(selectedCurses);
				return "pick";
			}
			if (StatsAchievementsUI.hitRect(lx, ly, clearAllRect.x, clearAllRect.y, clearAllRect.w, clearAllRect.h)) {
				selectedCurses.resize(0);
				refresh();
				if (onCursesChanged != null) onCursesChanged(selectedCurses);
				return "tap";
			}
		}

		// 4. Scrollbar click jump
		if (maxScrollY > 0.0 && StatsAchievementsUI.hitRect(lx, ly, VIEW_X + VIEW_W + 2, VIEW_Y, 14, VIEW_H)) {
			var frac = StatsAchievementsUI.clampFloat((ly - VIEW_Y) / VIEW_H, 0.0, 1.0);
			targetScrollY = frac * maxScrollY;
			return "tap";
		}

		// 5. Grid cells inside clipped viewport
		if (StatsAchievementsUI.hitRect(lx, ly, VIEW_X, VIEW_Y, VIEW_W, VIEW_H)) {
			var gx = lx - VIEW_X;
			var gy = ly - VIEW_Y + scrollY;
			for (c in cells) {
				if (StatsAchievementsUI.hitRect(gx, gy, c.x, c.y, c.w, c.h)) {
					if (!c.unlocked) return "buzzer";
					if (activeSubTab == Artifacts) {
						var idx = selectedArtifacts.indexOf(c.id);
						if (idx >= 0) {
							selectedArtifacts.splice(idx, 1);
						} else if (selectedArtifacts.length < maxArtifactSlots) {
							selectedArtifacts.push(c.id);
						} else {
							return "buzzer";
						}
						refresh();
						if (onArtifactsChanged != null) onArtifactsChanged(selectedArtifacts);
						return "paper";
					} else {
						var idx = selectedCurses.indexOf(c.id);
						if (idx >= 0) selectedCurses.splice(idx, 1) else selectedCurses.push(c.id);
						refresh();
						if (onCursesChanged != null) onCursesChanged(selectedCurses);
						return "paper";
					}
				}
			}
		}

		return "";
	}

	public function update(dt:Float, mx:Float, my:Float):Void {
		if (slideEnabled) {
			var target = isOpen ? 1.0 : 0.0;
			slideProgress += (target - slideProgress) * Math.min(1.0, dt * 8.5);
			if (!isOpen && slideProgress < 0.01) {
				slideProgress = 0.0;
				root.visible = false;
				return;
			}
			root.visible = true;
			var ease = 1.0 - (1.0 - slideProgress) * (1.0 - slideProgress);
			var hiddenX = LevelRenderer.VIEW_WIDTH + 24.0;
			root.x = hiddenX + (anchorX - hiddenX) * ease;
			root.y = anchorY;
		}
		if (!isOpen) return;

		var diff = targetScrollY - scrollY;
		if (Math.abs(diff) > 0.25) {
			scrollY += diff * Math.min(1.0, dt * 14.0);
			scrollContent.y = -Math.round(scrollY);
			drawScrollBar();
		} else if (scrollY != targetScrollY) {
			scrollY = targetScrollY;
			scrollContent.y = -Math.round(scrollY);
			drawScrollBar();
		}

		var lx = mx - root.x;
		var ly = my - root.y;

		// Hover difficulty buttons
		var hoveredSomething = false;
		for (db in diffBtns) {
			var sel = (db.meta.id == selectedDifficulty);
			var hov = StatsAchievementsUI.hitRect(lx, ly, db.x, db.y, db.w, db.h);
			db.bg.tile = sel ? assets.uiButtonPressed : (hov ? assets.uiButtonHighlight : assets.uiButton);
			if (hov) {
				showTooltip('难度：${db.meta.name}', sel ? "当前已选" : "点击切换", db.meta.summary, db.meta.accentColor);
				hoveredSomething = true;
			}
		}

		// Hover sub-tabs
		for (sb in subTabBtns) {
			var act = (sb.tab == activeSubTab);
			var hov = StatsAchievementsUI.hitRect(lx, ly, sb.x, sb.y, sb.w, sb.h);
			sb.bg.tile = act ? assets.uiButtonPressed : (hov ? assets.uiButtonHighlight : assets.uiButton);
		}

		if (activeSubTab == Curses) {
			selectAllBg.tile = StatsAchievementsUI.hitRect(lx, ly, selectAllRect.x, selectAllRect.y, selectAllRect.w, selectAllRect.h)
				? assets.uiButtonHighlight : assets.uiButton;
			clearAllBg.tile = StatsAchievementsUI.hitRect(lx, ly, clearAllRect.x, clearAllRect.y, clearAllRect.w, clearAllRect.h)
				? assets.uiButtonHighlight : assets.uiButton;
		}

		// Hover grid cells
		var inside = StatsAchievementsUI.hitRect(lx, ly, VIEW_X, VIEW_Y, VIEW_W, VIEW_H);
		var gx = lx - VIEW_X;
		var gy = ly - VIEW_Y + scrollY;
		for (c in cells) {
			var hov = inside && StatsAchievementsUI.hitRect(gx, gy, c.x, c.y, c.w, c.h);
			c.hoverGfx.clear();
			if (hov) {
				c.hoverGfx.lineStyle(2, c.unlocked ? 0xFFE680 : 0x998899, 0.95);
				c.hoverGfx.drawRect(1, 1, c.w - 2, c.h - 2);
				var col = c.selected ? 0x8EF0A4 : (c.unlocked ? 0xFFE680 : 0xFF9988);
				showTooltip(c.name, c.badge, c.tooltip, col);
				hoveredSomething = true;
			}
		}

		if (!hoveredSomething) {
			showDefaultTooltip();
		}
	}
}
