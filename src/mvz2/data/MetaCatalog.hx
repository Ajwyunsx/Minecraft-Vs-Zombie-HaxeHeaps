package mvz2.data;

import haxe.Json;
import mvz2.vanilla.VanillaIDs;

typedef EntityMetaInfo = {
	id:String,
	name:String,
	tooltip:String,
	entityType:Int,
	cost:Int,
	rechargeId:String,
	maxHealth:Float,
	damage:Float,
	speed:Float,
	range:Float,
	startingArmor:String,
	startingShield:String,
	shell:String,
	placement:String,
	nocturnal:Bool,
	isLightSource:Bool,
	defensive:Bool,
	props:Map<String, String>
};

typedef ArmorMetaInfo = {
	id:String,
	maxHealth:Float,
	shell:String,
	props:Map<String, String>
};

typedef AlmanacTagInfo = {
	id:String,
	name:String,
	description:String,
	enumType:String,
	iconSprite:String,
	bgSprite:String,
	bgColor:Int
};

typedef AlmanacTagEnumValue = {
	value:String,
	name:String,
	description:String,
	sprite:String,
	bgColor:Int
};

typedef AlmanacEntryTagRef = {
	id:String,
	value:String
};

typedef AlmanacEntryData = {
	id:String,
	category:String,
	groupId:String,
	groupName:String,
	name:String,
	header:String,
	properties:String,
	flavor:String,
	hidden:Bool,
	pictureSprite:String,
	pictureCharacter:String,
	pictureModel:String,
	thumbnailSprite:String,
	localVars:Map<String, String>,
	unlockFlags:Array<String>,
	tags:Array<AlmanacEntryTagRef>
};

typedef AlmanacMiscGroup = {
	id:String,
	name:String,
	order:Int,
	entries:Array<AlmanacEntryData>
};

typedef ArtifactMetaData = {
	id:String,
	name:String,
	tooltip:String,
	sprite:String,
	unlockFlags:Array<String>
};

typedef StorePresetData = {
	id:String,
	character:String,
	background:String,
	music:String,
	priority:Int,
	requiredFlags:Array<String>,
	requiredNotFlags:Array<String>
};

typedef StoreChatData = {
	sound:String,
	text:String
};

typedef StoreProductStage = {
	text:String,
	price:Int,
	unlocks:String,
	requiredFlags:Array<String>
};

typedef StoreProductData = {
	id:String,
	name:String,
	sprite:String,
	blueprintId:String,
	unlockRequiredFlags:Array<String>,
	talks:Map<String, String>,
	stages:Array<StoreProductStage>
};

typedef MusicTrackData = {
	id:String,
	fullId:String,
	name:String,
	mainTrack:String,
	subTrack:String,
	source:String,
	origin:String,
	author:String,
	description:String,
	unlockFlags:Array<String>
};

typedef AchievementMetaData = {
	id:String,
	name:String,
	description:String,
	icon:String,
	unlockFlags:Array<String>,
	hiddenUntilFlags:Array<String>
};

typedef ArchiveTagData = {
	id:String,
	name:String,
	priority:Int
};

typedef ArchiveEntryMeta = {
	groupId:String,
	chapterId:String,
	archiveName:String,
	background:String,
	music:String,
	tags:Array<String>,
	unlockFlags:Array<String>,
	docOrder:Int,
	groupOrder:Int,
	sectionCount:Int,
	sentenceCount:Int
};

typedef StoreSaveData = {
	money:Int,
	unlocks:Array<String>,
	equippedArtifacts:Array<String>,
	cakeCount:Int,
	stageBonusCount:Int
};

/**
 * Persistent Kourindou Store wallet & upgrade unlocks stored cleanly alongside SaveManager
 * (mvz2_store_save.json) while syncing unlocked blueprints directly into SaveManager.
 */
class StorePersistence {
	public static inline final STORE_SAVE_PATH:String = "mvz2_store_save.json";
	public static inline final DEFAULT_START_MONEY:Int = 2500;

	public var data:StoreSaveData;

	public function new() {
		data = makeDefault();
	}

	public static function makeDefault():StoreSaveData {
		return {
			money: DEFAULT_START_MONEY,
			unlocks: [],
			equippedArtifacts: [],
			cakeCount: 0,
			stageBonusCount: 0
		};
	}

	public function load(?save:SaveManager):Void {
		#if sys
		try {
			if (sys.FileSystem.exists(STORE_SAVE_PATH)) {
				var raw = sys.io.File.getContent(STORE_SAVE_PATH);
				var parsed:Dynamic = Json.parse(raw);
				if (parsed != null) {
					data = {
						money: parsed.money != null ? Std.int(parsed.money) : DEFAULT_START_MONEY,
						unlocks: parsed.unlocks != null ? cast parsed.unlocks : [],
						equippedArtifacts: parsed.equippedArtifacts != null ? cast parsed.equippedArtifacts : [],
						cakeCount: parsed.cakeCount != null ? Std.int(parsed.cakeCount) : 0,
						stageBonusCount: parsed.stageBonusCount != null ? Std.int(parsed.stageBonusCount) : 0
					};
					syncStageMoneyBonus(save);
					return;
				}
			}
		} catch (_:Dynamic) {}
		#end
		data = makeDefault();
		syncStageMoneyBonus(save);
	}

	/** Grants 500 emeralds per newly cleared adventure stage in SaveManager so store progression stays rewarding. */
	public function syncStageMoneyBonus(?save:SaveManager):Void {
		if (save == null) return;
		var cleared = save.data.clearedStages.length;
		if (cleared > data.stageBonusCount) {
			data.money += (cleared - data.stageBonusCount) * 500;
			data.stageBonusCount = cleared;
			persist();
		}
	}

	public function persist():Void {
		#if sys
		try {
			sys.io.File.saveContent(STORE_SAVE_PATH, Json.stringify(data, null, "  "));
		} catch (_:Dynamic) {}
		#end
	}

	public function getMoney():Int {
		return data.money;
	}

	public function addMoney(delta:Int):Void {
		data.money += delta;
		if (data.money < 0) data.money = 0;
		persist();
	}

	public function hasUnlock(flag:String):Bool {
		if (flag == null || flag.length == 0) return false;
		var norm = MetaCatalog.normalizeId(flag);
		return data.unlocks.indexOf(norm) >= 0 || data.unlocks.indexOf(flag) >= 0;
	}

	public function addUnlock(flag:String, ?save:SaveManager):Bool {
		if (flag == null || flag.length == 0) return false;
		var norm = MetaCatalog.normalizeId(flag);
		var added = false;
		if (data.unlocks.indexOf(norm) < 0) {
			data.unlocks.push(norm);
			added = true;
		}
		if (save != null && StringTools.startsWith(norm, "mvz2:contraption.")) {
			var cid = "mvz2:" + norm.substr("mvz2:contraption.".length);
			save.unlockContraption(cid);
			save.save();
		}
		persist();
		return added;
	}

	public function getBlueprintSlotCount():Int {
		var slots = 6;
		for (i in 1...5) {
			if (hasUnlock('mvz2:blueprint_slot.$i')) slots++;
		}
		return slots;
	}

	public function getStarshardSlotCount():Int {
		var slots = 3;
		for (i in 1...3) {
			if (hasUnlock('mvz2:starshard_slot.$i')) slots++;
		}
		return slots;
	}

	public function getArtifactSlotCount():Int {
		var slots = 1;
		for (i in 1...3) {
			if (hasUnlock('mvz2:artifact_slot.$i')) slots++;
		}
		return slots;
	}

	public function getUnlockedArtifacts():Array<String> {
		var out:Array<String> = [];
		for (u in data.unlocks) {
			if (StringTools.startsWith(u, "mvz2:artifact.")) {
				out.push("mvz2:" + u.substr("mvz2:artifact.".length));
			}
		}
		return out;
	}
}

/**
 * Unified, defensive 1:1 XML Metadata Catalog for MVZ2 Meta-UI Screens:
 *   - metas/entities.xml & metas/armors.xml (entity/armor names, costs, HP, damage, speed, recharge)
 *   - metas/almanac.xml (contraptions, enemies, artifacts, misc groups, tags & formula variables)
 *   - metas/artifacts.xml (33 MVZ2 artifacts)
 *   - metas/store.xml (presets, Tokiko/Villager chats, multi-stage products & upgrades)
 *   - metas/musics.xml (all 43 MVZ2 BGM tracks, sources, origins, authors & descriptions)
 *   - metas/achievements.xml (all 14 MVZ2 achievements)
 *   - metas/archive.xml + metas/talks/*.xml (all 8 chapter talk archives & tags)
 *
 * Reads every optional XML defensively with authentic MVZ2 Chinese fallbacks so every UI
 * compiles and renders cleanly both before and after full asset porting completes.
 */
class MetaCatalog {
	public final entities:Map<String, EntityMetaInfo> = new Map();
	public final armors:Map<String, ArmorMetaInfo> = new Map();

	// Almanac
	public final almanacTags:Map<String, AlmanacTagInfo> = new Map();
	public final almanacTagEnums:Map<String, Map<String, AlmanacTagEnumValue>> = new Map();
	public final almanacGlobalVars:Map<String, String> = new Map();
	public final almanacContraptions:Array<AlmanacEntryData> = [];
	public final almanacEnemies:Array<AlmanacEntryData> = [];
	public final almanacArtifacts:Array<AlmanacEntryData> = [];
	public final almanacMiscGroups:Array<AlmanacMiscGroup> = [];
	public final almanacById:Map<String, AlmanacEntryData> = new Map();

	// Artifacts
	public final artifacts:Array<ArtifactMetaData> = [];
	public final artifactsById:Map<String, ArtifactMetaData> = new Map();

	// Store
	public final storePresets:Array<StorePresetData> = [];
	public final storeChats:Map<String, Array<StoreChatData>> = new Map();
	public final storeProducts:Array<StoreProductData> = [];
	public final storeProductsById:Map<String, StoreProductData> = new Map();

	// Music Room
	public final musics:Array<MusicTrackData> = [];
	public final musicsById:Map<String, MusicTrackData> = new Map();

	// Achievements
	public final achievements:Array<AchievementMetaData> = [];

	// Archive
	public final archiveTags:Array<ArchiveTagData> = [];
	public final archiveTagsById:Map<String, ArchiveTagData> = new Map();
	public final archiveEntries:Array<ArchiveEntryMeta> = [];
	public final archiveEntriesById:Map<String, ArchiveEntryMeta> = new Map();

	// Shared store persistence
	public final storeSave:StorePersistence = new StorePersistence();

	var loaded:Bool = false;

	public function new() {}

	public function loadAll(readText:String->String, ?save:SaveManager):Void {
		if (loaded) return;
		loaded = true;

		storeSave.load(save);

		// 1. Entities & Armors (already shipped in HeapsPort/res/metas/)
		tryRead(readText, "metas/armors.xml", parseArmorsXml);
		tryRead(readText, "metas/entities.xml", parseEntitiesXml);

		// 2. Artifacts
		if (!tryRead(readText, "metas/artifacts.xml", parseArtifactsXml) || artifacts.length == 0) {
			populateFallbackArtifacts();
		}

		// 3. Almanac
		if (!tryRead(readText, "metas/almanac.xml", parseAlmanacXml)
			|| (almanacContraptions.length == 0 && almanacEnemies.length == 0)) {
			populateFallbackAlmanac();
		}

		// 4. Store
		if (!tryRead(readText, "metas/store.xml", parseStoreXml) || storeProducts.length == 0) {
			populateFallbackStore();
		}

		// 5. Music Room
		if (!tryRead(readText, "metas/musics.xml", parseMusicsXml) || musics.length == 0) {
			populateFallbackMusics();
		}

		// 6. Achievements
		if (!tryRead(readText, "metas/achievements.xml", parseAchievementsXml) || achievements.length == 0) {
			populateFallbackAchievements();
		}

		// 7. Archive tags & all 8 chapter talks metadata
		if (!tryRead(readText, "metas/archive.xml", parseArchiveXml) || archiveTags.length == 0) {
			populateFallbackArchiveTags();
		}
		loadArchiveTalks(readText);
	}

	static function tryRead(readText:String->String, path:String, parser:String->Void):Bool {
		try {
			var txt = readText(path);
			if (txt == null || txt.length == 0) return false;
			parser(txt);
			return true;
		} catch (_:Dynamic) {
			return false;
		}
	}

	// =========================================================================
	// 1. ENTITIES & ARMORS PARSING (for live Almanac stats & variable evaluation)
	// =========================================================================

	function parseArmorsXml(xmlStr:String):Void {
		var root = Xml.parse(xmlStr).firstElement();
		var entriesNode = firstNamed(root, "entries");
		if (entriesNode == null) entriesNode = root;
		for (el in entriesNode.elementsNamed("entry")) {
			var rawId = el.get("id");
			if (rawId == null) continue;
			var id = normalizeId(rawId);
			var props:Map<String, String> = new Map();
			var pNode = firstNamed(el, "props");
			if (pNode != null) readPropsToMap(pNode, props);
			var hp = parseFloatDef(props.get("mvz2:maxHealth"), 0.0);
			var sh = props.exists("mvz2:shell") ? normalizeId(props.get("mvz2:shell")) : "mvz2:leather";
			armors.set(id, {id: id, maxHealth: hp, shell: sh, props: props});
		}
	}

	function parseEntitiesXml(xmlStr:String):Void {
		var root = Xml.parse(xmlStr).firstElement();
		var templates:Map<String, {parent:Null<String>, etype:Int, props:Map<String, String>}> = new Map();

		var tplNode = firstNamed(root, "templates");
		if (tplNode != null) {
			for (tpl in tplNode.elements()) {
				var pMap:Map<String, String> = new Map();
				var pNode = firstNamed(tpl, "properties");
				if (pNode != null) readPropsToMap(pNode, pMap);
				var ta = tpl.get("type");
				var et = ta != null ? Std.parseInt(ta) : 0;
				templates.set(tpl.nodeName, {
					parent: tpl.get("parent"),
					etype: et != null ? et : 0,
					props: pMap
				});
			}
		}

		function resolveTpl(tName:Null<String>, out:Map<String, String>):Int {
			if (tName == null) return 0;
			var chain:Array<{parent:Null<String>, etype:Int, props:Map<String, String>}> = [];
			var cur = tName;
			var guard = 0;
			while (cur != null && guard < 16) {
				var td = templates.get(cur);
				if (td == null) break;
				chain.push(td);
				cur = td.parent;
				guard++;
			}
			chain.reverse();
			var resType = 0;
			for (td in chain) {
				if (td.etype != 0) resType = td.etype;
				for (k => v in td.props) out.set(k, v);
			}
			return resType;
		}

		var entriesNode = firstNamed(root, "entries");
		if (entriesNode == null) return;
		for (el in entriesNode.elementsNamed("entity")) {
			var rawId = el.get("id");
			if (rawId == null) continue;
			var id = normalizeId(rawId);
			var props:Map<String, String> = new Map();
			var etype = resolveTpl(el.get("template"), props);
			var typeAttr = el.get("type");
			if (typeAttr != null) {
				var pt = Std.parseInt(typeAttr);
				if (pt != null) etype = pt;
			}
			var pNode = firstNamed(el, "properties");
			if (pNode != null) readPropsToMap(pNode, props);

			var dispName = el.get("name");
			if (dispName == null || dispName.length == 0) dispName = rawId;
			var tip = el.get("tooltip");
			if (tip == null) tip = "";

			entities.set(id, {
				id: id,
				name: dispName,
				tooltip: tip,
				entityType: etype,
				cost: parseIntDef(props.get("mvz2:cost"), 0),
				rechargeId: props.exists("mvz2:rechargeId") ? normalizeId(props.get("mvz2:rechargeId")) : VanillaIDs.RECHARGE_SHORT,
				maxHealth: parseFloatDef(props.get("mvz2:maxHealth"), 0.0),
				damage: parseFloatDef(props.get("mvz2:damage"), 0.0),
				speed: parseFloatDef(props.get("mvz2:speed"), 0.0),
				range: parseFloatDef(props.get("mvz2:range"), 0.0),
				startingArmor: props.exists("mvz2:starting_armor") ? normalizeId(props.get("mvz2:starting_armor")) : "",
				startingShield: props.exists("mvz2:starting_shield") ? normalizeId(props.get("mvz2:starting_shield")) : "",
				shell: props.exists("mvz2:shell") ? normalizeId(props.get("mvz2:shell")) : "mvz2:stone",
				placement: props.exists("mvz2:placement") ? normalizeId(props.get("mvz2:placement")) : "mvz2:normal",
				nocturnal: props.get("mvz2:nocturnal") == "true",
				isLightSource: props.get("mvz2:isLightSource") == "true",
				defensive: props.get("mvz2:defensive") == "true",
				props: props
			});
		}
	}

	static function readPropsToMap(node:Xml, out:Map<String, String>):Void {
		for (el in node.elements()) {
			var name = el.get("name");
			if (name == null) continue;
			var normName = normalizeId(name);
			var val = el.get("value");
			if (val != null) {
				out.set(normName, val);
			}
		}
	}

	// =========================================================================
	// 2. ARTIFACTS PARSING (metas/artifacts.xml)
	// =========================================================================

	function parseArtifactsXml(xmlStr:String):Void {
		var root = Xml.parse(xmlStr).firstElement();
		for (el in root.elementsNamed("artifact")) {
			var rawId = el.get("id");
			if (rawId == null || rawId.length == 0) continue;
			var id = normalizeId(rawId);
			var name = el.get("name") != null ? el.get("name") : rawId;
			var tooltip = el.get("tooltip") != null ? el.get("tooltip") : "";
			var sprite = el.get("sprite") != null ? el.get("sprite") : ('mvz2:artifacts/$rawId');
			var unlocks = parseConditionRequired(firstNamed(el, "unlock"));
			var a:ArtifactMetaData = {
				id: id,
				name: name,
				tooltip: tooltip,
				sprite: sprite,
				unlockFlags: unlocks
			};
			artifacts.push(a);
			artifactsById.set(id, a);
		}
	}

	function populateFallbackArtifacts():Void {
		var list:Array<{id:String, name:String, tip:String, req:String}> = [
			{id: "mvz2:almanac", name: "图鉴", tip: "本场战斗每出现2种怪物，开始战斗时+25能量", req: "mvz2:level.halloween_5"},
			{id: "mvz2:hoe", name: "锄头", tip: "消灭每场战斗的前三只敌方怪物", req: "mvz2:artifact.hoe"},
			{id: "mvz2:dream_key", name: "梦境钥匙", tip: "对器械使用星之碎片会恢复所有耐久，并在此期间无敌", req: "mvz2:level.halloween_11"},
			{id: "mvz2:the_creatures_heart", name: "怪物的心", tip: "场上每有一个同类器械，该器械的能量消耗减少5", req: "mvz2:artifact.the_creatures_heart"},
			{id: "mvz2:sweet_sleep_pillow", name: "安眠枕", tip: "友方器械每秒恢复10点耐久", req: "mvz2:level.dream_2"},
			{id: "mvz2:pagoda_branch", name: "槐树树枝", tip: "战斗开始时获得2个星之碎片，但怪物数量+200%", req: "mvz2:artifact.pagoda_branch"},
			{id: "mvz2:dream_butterfly", name: "梦蝶", tip: "刚放置的器械无敌3秒", req: "mvz2:level.dream_11"},
			{id: "mvz2:dark_matter", name: "暗物质", tip: "友方器械生产效率×200%，但怪物隐形", req: "mvz2:artifact.dark_matter"},
			{id: "mvz2:inverted_mirror", name: "倒置的镜子", tip: "敌人的射弹能够击中其他敌人", req: "mvz2:artifact.inverted_mirror"},
			{id: "mvz2:nether_star", name: "下界之星", tip: "每有4个星之碎片被使用，生成一个星之碎片", req: "mvz2:artifact.nether_star"},
			{id: "mvz2:greedy_vacuum", name: "贪婪吸尘器", tip: "自动收集能量掉落物和星之碎片", req: "mvz2:artifact.greedy_vacuum"},
			{id: "mvz2:eye_of_the_giant", name: "巨人之眼", tip: "友方器械×200%伤害，但×60%攻击速度", req: "mvz2:artifact.eye_of_the_giant"}
		];
		for (item in list) {
			var shortId = stripNamespace(item.id);
			var a:ArtifactMetaData = {
				id: item.id,
				name: item.name,
				tooltip: item.tip,
				sprite: 'mvz2:artifacts/$shortId',
				unlockFlags: [item.req]
			};
			artifacts.push(a);
			artifactsById.set(a.id, a);
		}
	}

	// =========================================================================
	// 3. ALMANAC PARSING (metas/almanac.xml) & FORMULA RESOLUTION
	// =========================================================================

	function parseAlmanacXml(xmlStr:String):Void {
		var root = Xml.parse(xmlStr).firstElement();

		var tagsNode = firstNamed(root, "tags");
		if (tagsNode != null) {
			for (child in tagsNode.elements()) {
				if (child.nodeName == "tag") {
					var tid = child.get("id");
					if (tid == null) continue;
					var fullId = normalizeId(tid);
					var iconEl = firstNamed(child, "icon");
					var bgEl = firstNamed(child, "background");
					almanacTags.set(fullId, {
						id: fullId,
						name: child.get("name") != null ? child.get("name") : tid,
						description: child.get("description") != null ? child.get("description") : "",
						enumType: child.get("enum") != null ? normalizeId(child.get("enum")) : "",
						iconSprite: iconEl != null && iconEl.get("sprite") != null ? iconEl.get("sprite") : "",
						bgSprite: bgEl != null && bgEl.get("sprite") != null ? bgEl.get("sprite") : "",
						bgColor: bgEl != null ? parseHexColor(bgEl.get("color"), 0x5A5A5A) : 0x5A5A5A
					});
				} else if (child.nodeName == "enum") {
					var eid = child.get("id");
					if (eid == null) continue;
					var enumMap:Map<String, AlmanacTagEnumValue> = new Map();
					for (vEl in child.elementsNamed("value")) {
						var val = vEl.get("value");
						if (val == null) continue;
						enumMap.set(val, {
							value: val,
							name: vEl.get("name") != null ? vEl.get("name") : val,
							description: vEl.get("description") != null ? vEl.get("description") : "",
							sprite: vEl.get("sprite") != null ? vEl.get("sprite") : "",
							bgColor: parseHexColor(vEl.get("backgroundColor"), 0x6B6B6B)
						});
					}
					almanacTagEnums.set(normalizeId(eid), enumMap);
				}
			}
		}

		var gvNode = firstNamed(root, "globalVariables");
		if (gvNode != null) {
			for (vEl in gvNode.elementsNamed("variable")) {
				var vName = vEl.get("name");
				if (vName != null) almanacGlobalVars.set(normalizeId(vName), StringTools.trim(getTextContent(vEl)));
			}
		}

		parseAlmanacCategory(firstNamed(root, "contraptions"), "contraptions", almanacContraptions);
		parseAlmanacCategory(firstNamed(root, "enemies"), "enemies", almanacEnemies);
		parseAlmanacCategory(firstNamed(root, "artifacts"), "artifacts", almanacArtifacts);

		var miscNode = firstNamed(root, "misc");
		if (miscNode != null) {
			for (gEl in miscNode.elementsNamed("group")) {
				var gid = gEl.get("id") != null ? normalizeId(gEl.get("id")) : "";
				var gname = gEl.get("name") != null ? gEl.get("name") : stripNamespace(gid);
				var order = parseIntDef(gEl.get("order"), 0);
				var list:Array<AlmanacEntryData> = [];
				for (eEl in gEl.elementsNamed("entry")) {
					var entry = parseAlmanacEntry(eEl, "misc", gid, gname);
					if (entry != null && !entry.hidden) {
						list.push(entry);
						almanacById.set('misc:${entry.id}', entry);
					}
				}
				if (list.length > 0) {
					almanacMiscGroups.push({id: gid, name: gname, order: order, entries: list});
				}
			}
			almanacMiscGroups.sort((a, b) -> a.order - b.order);
		}
	}

	function parseAlmanacCategory(catNode:Null<Xml>, category:String, target:Array<AlmanacEntryData>):Void {
		if (catNode == null) return;
		for (eEl in catNode.elementsNamed("entry")) {
			var entry = parseAlmanacEntry(eEl, category, "", "");
			if (entry != null && !entry.hidden) {
				target.push(entry);
				almanacById.set('$category:${entry.id}', entry);
			}
		}
	}

	function parseAlmanacEntry(el:Xml, category:String, groupId:String, groupName:String):Null<AlmanacEntryData> {
		var rawId = el.get("id");
		if (rawId == null || rawId.length == 0) return null;
		var id = normalizeId(rawId);
		var hidden = el.get("hidden") == "true";

		var name = el.get("name");
		if (name == null || name.length == 0) {
			if (category == "artifacts") {
				var art = artifactsById.get(id);
				name = art != null ? art.name : stripNamespace(id);
			} else {
				var ent = entities.get(id);
				name = ent != null ? ent.name : stripNamespace(id);
			}
		}

		var picNode = firstNamed(el, "picture");
		var thumbNode = firstNamed(el, "thumbnail");
		var picSprite = picNode != null && picNode.get("sprite") != null ? picNode.get("sprite") : "";
		var picChar = picNode != null && picNode.get("character") != null ? normalizeId(picNode.get("character")) : "";
		var picModel = picNode != null && picNode.get("model") != null ? normalizeId(picNode.get("model")) : "";
		var thumbSprite = thumbNode != null && thumbNode.get("sprite") != null ? thumbNode.get("sprite") : picSprite;

		var localVars:Map<String, String> = new Map();
		var varsNode = firstNamed(el, "variables");
		if (varsNode != null) {
			for (vEl in varsNode.elementsNamed("variable")) {
				var vn = vEl.get("name");
				if (vn != null) localVars.set(vn, StringTools.trim(getTextContent(vEl)));
			}
		}

		var tags:Array<AlmanacEntryTagRef> = [];
		var tagsNode = firstNamed(el, "tags");
		if (tagsNode != null) {
			for (tEl in tagsNode.elementsNamed("tag")) {
				var tid = tEl.get("id");
				if (tid != null) {
					tags.push({id: normalizeId(tid), value: tEl.get("value") != null ? tEl.get("value") : ""});
				}
			}
		}

		var header = concatParagraphs(firstNamed(el, "header"));
		var props = concatParagraphs(firstNamed(el, "properties"));

		var flavorParts:Array<String> = [];
		var flavorsNode = firstNamed(el, "flavors");
		if (flavorsNode != null) {
			for (fEl in flavorsNode.elementsNamed("flavor")) {
				var ft = concatParagraphs(fEl);
				if (ft.length > 0) flavorParts.push(ft);
			}
		} else {
			var fNode = firstNamed(el, "flavor");
			if (fNode != null) {
				var ft = concatParagraphs(fNode);
				if (ft.length > 0) flavorParts.push(ft);
			}
		}
		var flavor = flavorParts.join("\n\n");

		var unlocks = parseConditionRequired(firstNamed(el, "unlock"));

		return {
			id: id,
			category: category,
			groupId: groupId,
			groupName: groupName,
			name: name,
			header: header,
			properties: props,
			flavor: flavor,
			hidden: hidden,
			pictureSprite: picSprite,
			pictureCharacter: picChar,
			pictureModel: picModel,
			thumbnailSprite: thumbSprite,
			localVars: localVars,
			unlockFlags: unlocks,
			tags: tags
		};
	}

	/**
	 * Resolves MVZ2 Almanac rich text (`<var .../>`, `<ref=...>`, `<tag .../>`, `<color=...>`, `<b>`)
	 * into crisp, readable Chinese text with real computed entity/armor numeric stats!
	 */
	public function resolveAlmanacText(raw:String, entry:AlmanacEntryData):String {
		if (raw == null || raw.length == 0) return "";
		var s = raw;

		// 1. Resolve <var id="..." /> and <var local="..." />
		var varRe = ~/<var\s+(id|local)\s*=\s*"([^"]+)"\s*\/>/g;
		s = varRe.map(s, r -> {
			var kind = r.matched(1);
			var key = r.matched(2);
			return evaluateAlmanacVar(kind == "local", key, entry, 0);
		});

		// 2. Resolve <tag id="..." enum="..." /> into readable tag pill text e.g. [发光]
		var tagRe = ~/<tag\s+id\s*=\s*"([^"]+)"(?:\s+enum\s*=\s*"([^"]+)")?\s*\/>/g;
		s = tagRe.map(s, r -> {
			var tid = normalizeId(r.matched(1));
			var enumVal = r.matched(2);
			var tInfo = almanacTags.get(tid);
			if (tInfo != null) {
				if (enumVal != null && enumVal.length > 0 && tInfo.enumType.length > 0) {
					var em = almanacTagEnums.get(tInfo.enumType);
					if (em != null) {
						var ev = em.get(enumVal);
						if (ev == null) ev = em.get(normalizeId(enumVal));
						if (ev != null) return '[' + ev.name + ']';
					}
				}
				return '[' + tInfo.name + ']';
			}
			return '[' + stripNamespace(tid) + ']';
		});

		// 3. Unwrap <ref=[category]id>Label</ref> -> 「Label」
		var refRe = ~/<ref=[^>]+>([^<]*)<\/ref>/g;
		s = refRe.map(s, r -> "「" + r.matched(1) + "」");

		// 4. Strip Unity TMP formatting tags (<color=...>, </color>, <#fff>, <b>, </b>, <i>, </i>)
		var fmtRe = ~/<\/?(?:color(?:=[^>]+)?|#[0-9a-fA-F]{3,8}|b|i|size(?:=[^>]+)?|align(?:=[^>]+)?)>/g;
		s = fmtRe.replace(s, "");

		// Collapse runs of >2 blank lines (e.g. Obsidian easter egg spacing) cleanly to 2 newlines
		var blankRe = ~/\n{4,}/g;
		s = blankRe.replace(s, "\n\n...\n\n");

		return StringTools.trim(s);
	}

	function evaluateAlmanacVar(isLocal:Bool, key:String, entry:AlmanacEntryData, depth:Int):String {
		if (depth > 8) return "?";
		var expr:Null<String> = null;
		if (isLocal) {
			expr = entry.localVars.get(key);
		} else {
			expr = almanacGlobalVars.get(normalizeId(key));
			if (expr == null) expr = entry.localVars.get(key);
		}
		if (expr == null || expr.length == 0) return "?";
		var val = evalExpr(expr, entry, depth + 1);
		return formatNumberOrString(val);
	}

	function evalExpr(rawExpr:String, entry:AlmanacEntryData, depth:Int):String {
		var expr = StringTools.trim(rawExpr);
		if (expr.length == 0) return "0";
		if (depth > 10) return "0";

		// Check top-level + or - (outside parentheses and quotes)
		var splitIdx = findTopLevelOp(expr, ["+", "-"]);
		if (splitIdx > 0) {
			var op = expr.charAt(splitIdx);
			var lhs = Std.parseFloat(evalExpr(expr.substr(0, splitIdx), entry, depth + 1));
			var rhs = Std.parseFloat(evalExpr(expr.substr(splitIdx + 1), entry, depth + 1));
			if (!Math.isNaN(lhs) && !Math.isNaN(rhs)) {
				return Std.string(op == "+" ? (lhs + rhs) : (lhs - rhs));
			}
		}

		// Check top-level * or /
		splitIdx = findTopLevelOp(expr, ["*", "/"]);
		if (splitIdx > 0) {
			var op = expr.charAt(splitIdx);
			var lhs = Std.parseFloat(evalExpr(expr.substr(0, splitIdx), entry, depth + 1));
			var rhs = Std.parseFloat(evalExpr(expr.substr(splitIdx + 1), entry, depth + 1));
			if (!Math.isNaN(lhs) && !Math.isNaN(rhs)) {
				var res = op == "*" ? (lhs * rhs) : (rhs != 0 ? lhs / rhs : 0.0);
				return Std.string(res);
			}
		}

		// Quoted string literal
		if (expr.length >= 2 && expr.charAt(0) == "\"" && expr.charAt(expr.length - 1) == "\"") {
			return expr.substr(1, expr.length - 2);
		}

		// Function calls: property(...), global(...), local(...)
		var openP = expr.indexOf("(");
		if (openP > 0 && expr.charAt(expr.length - 1) == ")") {
			var fn = StringTools.trim(expr.substr(0, openP));
			var argStr = expr.substr(openP + 1, expr.length - openP - 2);
			var args = splitTopLevelArgs(argStr);
			if (fn == "global" && args.length >= 1) {
				var k = evalExpr(args[0], entry, depth + 1);
				return evaluateAlmanacVar(false, k, entry, depth + 1);
			} else if (fn == "local" && args.length >= 1) {
				var k = evalExpr(args[0], entry, depth + 1);
				return evaluateAlmanacVar(true, k, entry, depth + 1);
			} else if (fn == "property" && args.length >= 1) {
				var propPath = evalExpr(args[0], entry, depth + 1);
				var targetId = args.length >= 2 ? evalExpr(args[1], entry, depth + 1) : entry.id;
				var targetKind = args.length >= 3 ? evalExpr(args[2], entry, depth + 1) : "entity";
				return lookupMetaProperty(propPath, targetId, targetKind);
			}
		}

		return expr;
	}

	function lookupMetaProperty(propPath:String, targetId:String, targetKind:String):String {
		// e.g. "mvz2:entity/maxHealth" -> key "mvz2:maxHealth"
		var key = propPath;
		var slash = propPath.lastIndexOf("/");
		if (slash >= 0) {
			key = "mvz2:" + propPath.substr(slash + 1);
		} else {
			key = normalizeId(propPath);
		}
		var normTarget = normalizeId(targetId);

		if (targetKind == "armor") {
			var arm = armors.get(normTarget);
			if (arm != null) {
				if (key == "mvz2:maxHealth") return Std.string(arm.maxHealth);
				if (arm.props.exists(key)) return arm.props.get(key);
			}
			return "0";
		}

		if (targetKind == "shell") {
			// Authentic MVZ2 shell density table fallback
			var density:Float = switch (normTarget) {
				case "mvz2:stone" | "mvz2:netherrack": 2.0;
				case "mvz2:metal": 2.5;
				case "mvz2:diamond": 3.0;
				case "mvz2:wood" | "mvz2:bone" | "mvz2:wither_bone": 1.0;
				case "mvz2:cloud" | "mvz2:bubble" | "mvz2:apparition": 0.2;
				default: 1.0;
			};
			return Std.string(density);
		}

		var ent = entities.get(normTarget);
		if (ent != null) {
			if (ent.props.exists(key)) return ent.props.get(key);
			if (key == "mvz2:maxHealth") return Std.string(ent.maxHealth);
			if (key == "mvz2:damage") return Std.string(ent.damage);
			if (key == "mvz2:speed") return Std.string(ent.speed);
			if (key == "mvz2:range") return Std.string(ent.range);
			if (key == "mvz2:cost") return Std.string(ent.cost);
			if (key == "mvz2:energyValue") return "25";
		}
		return "?";
	}

	static function findTopLevelOp(s:String, ops:Array<String>):Int {
		var depth = 0;
		var inQuote = false;
		var i = s.length - 1;
		while (i >= 0) {
			var ch = s.charAt(i);
			if (ch == "\"") inQuote = !inQuote;
			else if (!inQuote) {
				if (ch == ")") depth++;
				else if (ch == "(") depth--;
				else if (depth == 0) {
					for (op in ops) {
						if (ch == op) {
							// Ignore unary minus at start or after operator
							if (op == "-") {
								var prev = StringTools.trim(s.substr(0, i));
								if (prev.length == 0) continue;
								var lastC = prev.charAt(prev.length - 1);
								if (lastC == "+" || lastC == "-" || lastC == "*" || lastC == "/" || lastC == "(" || lastC == ",") continue;
							}
							return i;
						}
					}
				}
			}
			i--;
		}
		return -1;
	}

	static function splitTopLevelArgs(s:String):Array<String> {
		var out:Array<String> = [];
		var cur = new StringBuf();
		var depth = 0;
		var inQuote = false;
		for (i in 0...s.length) {
			var ch = s.charAt(i);
			if (ch == "\"") {
				inQuote = !inQuote;
				cur.add(ch);
			} else if (!inQuote && ch == "(") {
				depth++;
				cur.add(ch);
			} else if (!inQuote && ch == ")") {
				depth--;
				cur.add(ch);
			} else if (!inQuote && depth == 0 && ch == ",") {
				out.push(StringTools.trim(cur.toString()));
				cur = new StringBuf();
			} else {
				cur.add(ch);
			}
		}
		var tail = StringTools.trim(cur.toString());
		if (tail.length > 0) out.push(tail);
		return out;
	}

	static function formatNumberOrString(v:String):String {
		var f = Std.parseFloat(v);
		if (Math.isNaN(f)) return v;
		var rounded = Math.round(f);
		if (Math.abs(f - rounded) < 0.001) return Std.string(rounded);
		return Std.string(Math.round(f * 100.0) / 100.0);
	}

	function populateFallbackAlmanac():Void {
		var contrs:Array<{id:String, name:String, h:String, p:String, f:String}> = [
			{
				id: VanillaIDs.DISPENSER,
				name: "发射器",
				h: "发射器是你的第一道防线，它们发射箭来保卫你的房子。",
				p: "耐久：300\n攻击速度：1发/1.5秒\n伤害：20\n技能：快速发射60支箭矢",
				f: "“有人问我为什么我能不需要红石就能发射箭，还有人问我为什么我能发射无数的箭。”发射器顿了一顿，“第一，我的栅栏连着一个脉冲，第二，我内部的弓附有耐久450和无限I。啥？你问我为啥会说话？”"
			},
			{
				id: VanillaIDs.FURNACE,
				name: "熔炉",
				h: "熔炉能为你提供额外的红石。",
				p: "耐久：300\n生产时间：24秒\n提供能量：25\n技能：瞬间生成6枚红石",
				f: "精准采集是你这样用的？"
			},
			{
				id: VanillaIDs.OBSIDIAN,
				name: "黑曜石",
				h: "黑曜石的强力装甲能够抵御敌人的攻击。",
				p: "耐久：4000\n技能：获得下界合金装甲，耐久提高至10000",
				f: "听说把黑曜石摆成地狱门的形状再放一个「熔炉」有惊喜。不如试试看？"
			},
			{
				id: VanillaIDs.MINE_TNT,
				name: "地雷TNT",
				h: "地雷TNT会在敌人踩中时引发强力爆炸，但需要时间武装。",
				p: "耐久：300\n伤害：1800\n武装时间：15秒\n技能：立即武装并在随机位置生成2个地雷TNT",
				f: "把炸药埋在土里，然后安上一块压力板——这就是最朴素的机械浪漫。"
			},
			{
				id: VanillaIDs.SMALL_DISPENSER,
				name: "小型发射器",
				h: "小型发射器不需要能量，可以在近距离向敌人喷射雪球。",
				p: "耐久：300\n射程：约3格\n伤害：20\n夜用：白天会失效",
				f: "虽然个头小了点，但在万圣夜刚开始时，它可是最值得信赖的伙伴。"
			},
			{
				id: VanillaIDs.MOONLIGHT_SENSOR,
				name: "月光传感器",
				h: "月光传感器自动吸收月光提供能量，经过一段时间后会成长。",
				p: "耐久：300\n生产周期：24秒\n成长时间：120秒\n技能：永久升级并化作星光灯",
				f: "夜晚越深，月光越亮，它能给出的能量就越可观。"
			},
			{
				id: VanillaIDs.GLOWSTONE,
				name: "萤石",
				h: "萤石能够照亮大片区域，使隐藏在黑暗中的幽灵现形。",
				p: "耐久：300\n光照范围：3×3格\n技能：释放耀眼强光并短时间内照亮全场",
				f: "幽灵最讨厌的东西，没有之一。"
			},
			{
				id: VanillaIDs.PUNCHTON,
				name: "冲击活塞",
				h: "冲击活塞会重击面前的怪物并将其击退，还能击碎石像鬼。",
				p: "耐久：300\n伤害：600\n冷却：击出后需重新蓄力\n技能：伸出超长活塞重击前方",
				f: "一拳超人——如果只看射程前那一格的话。"
			},
			{
				id: VanillaIDs.TNT,
				name: "TNT",
				h: "TNT会迅速引爆并摧毁周围3×3范围内的大批怪物。",
				p: "伤害：1800\n范围：3×3格\n特殊：可以吸收科学怪人的闪电进行充能",
				f: "没有什么是火药解决不了的；如果有，那就再放一颗。"
			},
			{
				id: VanillaIDs.SOUL_FURNACE,
				name: "灵魂熔炉",
				h: "灵魂熔炉持续喷射炽热的灵魂火球，并自带照亮效果。",
				p: "耐久：300\n伤害：80\n特点：持续照亮周围幽灵\n技能：连续喷射大量灵魂火球",
				f: "苍蓝的火焰不仅温度极高，还能直接灼烧亡灵的灵魂。"
			},
			{
				id: VanillaIDs.SILVENSER,
				name: "银质发射器",
				h: "银质发射器发射能够穿透多个敌人的银色飞刀。",
				p: "耐久：300\n穿透：最多4名敌人\n技能：向前发射密集飞刀风暴",
				f: "小心别被女仆长借走了。"
			},
			{
				id: VanillaIDs.MAGICHEST,
				name: "魔术箱",
				h: "魔术箱能直接吞噬前方的怪物，并在消化后吐出星之碎片。",
				p: "耐久：300\n特殊：吞噬敌人后产出星之碎片\n技能：吸入附近多名敌人",
				f: "见证奇迹的时刻到了！"
			}
		];
		for (c in contrs) {
			var e = makeEntry(c.id, "contraptions", "", "", c.name, c.h, c.p, c.f);
			almanacContraptions.push(e);
			almanacById.set('contraptions:${e.id}', e);
		}

		var ens:Array<{id:String, name:String, h:String, p:String, f:String}> = [
			{id: VanillaIDs.ZOMBIE, name: "僵尸", h: "僵尸会在死掉之前一直冲向你的脑子。", p: "生命：200\n速度：1", f: "在上一次尸界大战失败后，僵尸在墙角里做了三天三夜的反省。现在的他看起来……好吧还是没变。"},
			{id: VanillaIDs.FLAG_ZOMBIE, name: "旗帜僵尸", h: "旗帜僵尸的出现标志着一大波怪物的到来。", p: "生命：200\n速度：1.2", f: "他觉得自己作为领导拥有至高无上的地位，却不知道背后有多少人在嘲笑他是个肉盾。"},
			{id: VanillaIDs.LEATHER_ZOMBIE, name: "皮帽僵尸", h: "皮帽僵尸拥有能抵抗子弹的皮帽护甲。", p: "生命：200+370\n速度：1", f: "随着时代的发展，皮帽已经逐渐淡出了人们的视线，但仍有一些僵尸坚守着它。"},
			{id: VanillaIDs.IRON_ZOMBIE, name: "铁盔僵尸", h: "铁盔僵尸的铁盔给他提供了极高的防护。", p: "生命：200+1100\n速度：1", f: "戴着铁盔的僵尸好像生前是个战士一样，其实不是，他只是比较有智商而已。"},
			{id: VanillaIDs.SKELETON, name: "骷髅", h: "骷髅能够在前线朝你的器械射击。", p: "生命：200\n箭矢伤害：20/发\n特点：无法射中并无视低矮器械", f: "骷髅一族拥有很高的箭术造诣，哪怕几十米外的熟睡狼群也能轻松射醒。"},
			{id: VanillaIDs.GHOST, name: "幽灵", h: "幽灵能够在虚无的情况下极大降低受到的伤害。", p: "生命：200\n抗性：虚无状态减少90%伤害\n弱点：被光照到时失去虚无效果", f: "走夜路时听到有人喊你的名字，千万别回头，不然会有幽灵被你吓死。"},
			{id: VanillaIDs.MUMMY, name: "木乃伊", h: "木乃伊会在死后放出能治疗亡灵并伤害器械的毒雾。", p: "生命：360\n特殊：死亡释放剧毒迷雾", f: "绷带缠得太紧，连里面的毒气都憋了好几千年。"},
			{id: VanillaIDs.NECROMANCER, name: "死灵法师", h: "死灵法师能够不断召唤骨墙与亡灵大军压境。", p: "生命：500\n特殊：召唤骷髅与骨墙", f: "真正的死灵大师从不亲自冲锋，他们总让手下走在前面。"},
			{id: VanillaIDs.FRANKENSTEIN, name: "科学怪人的怪物", h: "尸块组成的怪物，科幻小说中的杀人魔。", p: "生命：25000\n特殊：半血进入钢铁形态，放电攻击总是瞄准TNT", f: "由于「欧兰特」设置了权限，本条目的部分内容不予显示。她的过去与你无关。"}
		];
		for (en in ens) {
			var e = makeEntry(en.id, "enemies", "", "", en.name, en.h, en.p, en.f);
			almanacEnemies.push(e);
			almanacById.set('enemies:${e.id}', e);
		}

		for (art in artifacts) {
			var e = makeEntry(art.id, "artifacts", "", "", art.name, art.tooltip, "效果：" + art.tooltip, "香霖堂与冒险旅途中收集到的神秘制品。");
			e.pictureSprite = art.sprite;
			e.thumbnailSprite = art.sprite;
			almanacArtifacts.push(e);
			almanacById.set('artifacts:${e.id}', e);
		}

		var bossGroupEntries:Array<AlmanacEntryData> = [
			makeEntry("mvz2:frankenstein", "misc", "mvz2:bosses", "头目", "科学怪人的怪物",
				"尸块组成的怪物，科幻小说中的杀人魔。",
				"生命：25000\n特殊：放电攻击总是瞄准「TNT」；钢铁身躯反弹飞刀",
				"由于「欧兰特」设置了权限，本条目的部分内容不予显示。她的过去与你无关。")
		];
		var charEntries:Array<AlmanacEntryData> = [
			makeCharMisc("mvz2:crazy_villager", "疯狂村民", "mvz2:crazy_villager", "史蒂夫热心又神秘的邻居，带着藏宝图踏上了前往幻想乡的旅途。"),
			makeCharMisc("mvz2:orant", "欧兰特", "mvz2:orant", "手握魔法图鉴与梦境钥匙的神秘旅人，似乎与科学怪人有着深厚渊源。"),
			makeCharMisc("mvz2:tokiko", "朱鹭子", "mvz2:tokiko", "暂代打理香霖堂货架的爱读书妖怪，对器械和蓝图充满了好奇。"),
			makeCharMisc("mvz2:doremy", "哆来咪·苏伊特", "mvz2:doremy", "梦境世界的管理者，在梦魇危机中与史蒂夫一行并肩作战。")
		];
		almanacMiscGroups.push({id: "mvz2:bosses", name: "头目", order: 100, entries: bossGroupEntries});
		almanacMiscGroups.push({id: "mvz2:characters", name: "人物", order: 300, entries: charEntries});
		for (g in almanacMiscGroups) {
			for (e in g.entries) almanacById.set('misc:${e.id}', e);
		}
	}

	static function makeCharMisc(id:String, name:String, charId:String, desc:String):AlmanacEntryData {
		var e = makeEntry(id, "misc", "mvz2:characters", "人物", name, desc, "", desc);
		e.pictureCharacter = charId;
		return e;
	}

	static function makeEntry(id:String, cat:String, gid:String, gname:String, name:String, h:String, p:String, f:String):AlmanacEntryData {
		return {
			id: id,
			category: cat,
			groupId: gid,
			groupName: gname,
			name: name,
			header: h,
			properties: p,
			flavor: f,
			hidden: false,
			pictureSprite: "",
			pictureCharacter: "",
			pictureModel: "",
			thumbnailSprite: "",
			localVars: new Map(),
			unlockFlags: [],
			tags: []
		};
	}

	// =========================================================================
	// 4. STORE PARSING (metas/store.xml)
	// =========================================================================

	function parseStoreXml(xmlStr:String):Void {
		var root = Xml.parse(xmlStr).firstElement();

		var presetsNode = firstNamed(root, "presets");
		if (presetsNode != null) {
			for (pEl in presetsNode.elementsNamed("preset")) {
				var pid = pEl.get("id");
				if (pid == null) continue;
				var req:Array<String> = [];
				var reqNot:Array<String> = [];
				var condNode = firstNamed(pEl, "conditions");
				if (condNode != null) {
					for (cEl in condNode.elementsNamed("condition")) {
						var r = cEl.get("required");
						if (r != null) req.push(normalizeId(r));
						var rn = cEl.get("requiredNot");
						if (rn != null) reqNot.push(normalizeId(rn));
					}
				}
				storePresets.push({
					id: pid,
					character: pEl.get("character") != null ? normalizeId(pEl.get("character")) : "mvz2:tokiko",
					background: pEl.get("background") != null ? pEl.get("background") : "mvz2:store/background_kourindou",
					music: pEl.get("music") != null ? stripNamespace(pEl.get("music")) : "gensokyo_map",
					priority: parseIntDef(pEl.get("priority"), 0),
					requiredFlags: req,
					requiredNotFlags: reqNot
				});
			}
			storePresets.sort((a, b) -> b.priority - a.priority);
		}

		var chatsNode = firstNamed(root, "chats");
		if (chatsNode != null) {
			for (gEl in chatsNode.elementsNamed("group")) {
				var ch = gEl.get("character");
				if (ch == null) continue;
				var cid = normalizeId(ch);
				var list:Array<StoreChatData> = [];
				for (cEl in gEl.elementsNamed("chat")) {
					var snd = cEl.get("sound") != null ? stripNamespace(cEl.get("sound")) : "talk";
					var txt = StringTools.trim(getTextContent(cEl));
					if (txt.length > 0) list.push({sound: snd, text: txt});
				}
				storeChats.set(cid, list);
			}
		}

		var productsNode = firstNamed(root, "products");
		if (productsNode != null) {
			for (pEl in productsNode.elementsNamed("product")) {
				var rawId = pEl.get("id");
				if (rawId == null || rawId.length == 0) continue; // skip empty layout spacers
				var id = normalizeId(rawId);
				var sprite = pEl.get("sprite") != null ? pEl.get("sprite") : "";
				var bpId = pEl.get("blueprintId") != null ? normalizeId(pEl.get("blueprintId")) : "";
				var unlockReqs = parseConditionRequired(firstNamed(pEl, "unlock"));

				var talks:Map<String, String> = new Map();
				var talksNode = firstNamed(pEl, "talks");
				if (talksNode != null) {
					for (tEl in talksNode.elementsNamed("talk")) {
						var ch = tEl.get("character");
						if (ch == null) continue;
						var rawTxt = StringTools.trim(getTextContent(tEl));
						// Strip TMP color tags for clean BMFont rendering
						var fmtRe = ~/<\/?(?:color(?:=[^>]+)?|#[0-9a-fA-F]{3,8}|b|i)>/g;
						talks.set(normalizeId(ch), fmtRe.replace(rawTxt, ""));
					}
				}

				var stages:Array<StoreProductStage> = [];
				var stagesNode = firstNamed(pEl, "stages");
				if (stagesNode != null) {
					for (sEl in stagesNode.elementsNamed("stage")) {
						var stText = sEl.get("text") != null ? sEl.get("text") : "";
						var price = parseIntDef(sEl.get("price"), 0);
						var unlocks = sEl.get("unlocks") != null ? normalizeId(sEl.get("unlocks")) : "";
						var sReqs = parseConditionRequired(firstNamed(sEl, "conditions"));
						stages.push({
							text: stText,
							price: price,
							unlocks: unlocks,
							requiredFlags: sReqs
						});
					}
				}

				var displayName = inferProductDisplayName(rawId, bpId);
				var prod:StoreProductData = {
					id: id,
					name: displayName,
					sprite: sprite,
					blueprintId: bpId,
					unlockRequiredFlags: unlockReqs,
					talks: talks,
					stages: stages
				};
				storeProducts.push(prod);
				storeProductsById.set(id, prod);
			}
		}
	}

	function inferProductDisplayName(rawId:String, bpId:String):String {
		var known = switch (rawId) {
			case "blueprint_slot": "额外蓝图槽";
			case "starshard_slot": "星之碎片槽";
			case "artifact_slot": "制品槽位";
			case "obsidian_first_aid": "黑曜石修复术";
			case "satori_detector": "觉眼探测器";
			case "cake": "胜利蛋糕";
			default: "";
		};
		if (known.length > 0) return known;
		if (bpId.length > 0) {
			var ent = entities.get(bpId);
			if (ent != null) return ent.name;
		}
		var art = artifactsById.get(normalizeId(rawId));
		if (art != null) return art.name;
		var ent2 = entities.get(normalizeId(rawId));
		if (ent2 != null) return ent2.name;
		return rawId;
	}

	function populateFallbackStore():Void {
		storePresets.push({
			id: "kourindou",
			character: "mvz2:tokiko",
			background: "mvz2:store/background_kourindou",
			music: "gensokyo_map",
			priority: 100,
			requiredFlags: [],
			requiredNotFlags: []
		});
		storePresets.push({
			id: "village",
			character: "mvz2:crazy_villager",
			background: "mvz2:store/background_village",
			music: "mainmenu",
			priority: 0,
			requiredFlags: [],
			requiredNotFlags: []
		});

		storeChats.set("mvz2:tokiko", [
			{sound: "talk", text: "以后能教教我这些机器怎么用吗？"},
			{sound: "talk", text: "要读读看这本书吗？很有趣的！"},
			{sound: "talk", text: "你们那里的人都是方形的吗？"},
			{sound: "talk", text: "科幻故事我看不懂，我还是更喜欢童话故事一点……"},
			{sound: "talk", text: "发射器为什么长着一张这么可爱的脸呢？"}
		]);
		storeChats.set("mvz2:crazy_villager", [
			{sound: "villager_short2", text: "Whaddaya Buyin'?"},
			{sound: "villager_short1", text: "周三打烊！"},
			{sound: "villager_long3", text: "一个人前进太危险了，把你的钱都给我吧！"},
			{sound: "villager_scream1", text: "这个地毯可是非卖品！"}
		]);

		function addProd(id:String, name:String, sprite:String, bpId:String, tokikoTalk:String, villagerTalk:String, stages:Array<StoreProductStage>):Void {
			var talks:Map<String, String> = new Map();
			talks.set("mvz2:tokiko", tokikoTalk);
			talks.set("mvz2:crazy_villager", villagerTalk);
			var p:StoreProductData = {
				id: normalizeId(id),
				name: name,
				sprite: sprite,
				blueprintId: bpId,
				unlockRequiredFlags: [],
				talks: talks,
				stages: stages
			};
			storeProducts.push(p);
			storeProductsById.set(p.id, p);
		}

		addProd("blueprint_slot", "额外蓝图槽", "mvz2:products/blueprint_slot", "",
			"这个是额外的蓝图槽，可以让你多带一个器械！",
			"额外的蓝图槽！让你能在战斗中多携带一个器械！", [
				{text: "7 槽", price: 750, unlocks: "mvz2:blueprint_slot.1", requiredFlags: []},
				{text: "8 槽", price: 5000, unlocks: "mvz2:blueprint_slot.2", requiredFlags: ["mvz2:blueprint_slot.1"]},
				{text: "9 槽", price: 20000, unlocks: "mvz2:blueprint_slot.3", requiredFlags: ["mvz2:blueprint_slot.2"]},
				{text: "10 槽", price: 80000, unlocks: "mvz2:blueprint_slot.4", requiredFlags: ["mvz2:blueprint_slot.3"]}
			]);
		addProd("starshard_slot", "星之碎片槽", "mvz2:products/starshard_slot", "",
			"这个可以让你多带一些很神奇的东西，据说器械们很喜欢呢！",
			"更多的星之碎片槽！让你的器械爆发吧！", [
				{text: "4 槽", price: 5000, unlocks: "mvz2:starshard_slot.1", requiredFlags: []},
				{text: "5 槽", price: 20000, unlocks: "mvz2:starshard_slot.2", requiredFlags: ["mvz2:starshard_slot.1"]}
			]);
		addProd("artifact_slot", "制品槽位", "mvz2:products/artifact_slot", "",
			"这个可以让你带更多的小装饰品！我可喜欢打扮了！",
			"更多的制品槽！让你能带更多亮闪闪的小玩意！", [
				{text: "2 槽", price: 20000, unlocks: "mvz2:artifact_slot.1", requiredFlags: []},
				{text: "3 槽", price: 80000, unlocks: "mvz2:artifact_slot.2", requiredFlags: ["mvz2:artifact_slot.1"]}
			]);
		addProd("obsidian_first_aid", "黑曜石修复术", "mvz2:products/obsidian_first_aid", "",
			"修复器械们的神奇技术！可以在防御性器械上再放一个同样的器械，来把它完全修好！",
			"黑曜石修复术！可以在防御性器械上再放一个同样的器械，以此来完全修复它！", [
				{text: "", price: 2000, unlocks: "mvz2:obsidian_first_aid", requiredFlags: []}
			]);
		addProd("satori_detector", "觉眼探测器", "mvz2:products/satori_detector", "",
			"神奇的头戴眼镜！可以用于查看器械和怪物的血量！",
			"我专门研发的觉眼探测器！可以用于查看器械和怪物的血量！", [
				{text: "", price: 5000, unlocks: "mvz2:satori_detector", requiredFlags: []}
			]);
		addProd("hoe", "锄头", "mvz2:artifacts/hoe", "",
			"村民先生的锄头，每场战斗都能给前三只来的怪物当头一棒！",
			"我以前用过的锄头！每场战斗它都能杀死前三只出现的怪物！", [
				{text: "", price: 1000, unlocks: "mvz2:artifact.hoe", requiredFlags: []}
			]);
		addProd("the_creatures_heart", "怪物的心", "mvz2:artifacts/the_creatures_heart", "",
			"很奇怪的心脏……由于它在渴望同类，你的场上每有一个相同的器械，这个器械的能量消耗就会减少5！",
			"科学怪人的怪物的心脏！你的场上每有一个相同的器械，这个器械的能量消耗就会减少5！", [
				{text: "", price: 15000, unlocks: "mvz2:artifact.the_creatures_heart", requiredFlags: []}
			]);
		addProd("pagoda_branch", "槐树树枝", "mvz2:artifacts/pagoda_branch", "",
			"来自槐树上的树枝，战斗开始时它能额外给你2个神奇的碎片，但是也会额外出现2倍多的怪物！",
			"产自梦境世界的槐树的树枝！你在开始战斗时额外获得2个星之碎片，但是会出现额外2倍多的怪物！", [
				{text: "", price: 3330, unlocks: "mvz2:artifact.pagoda_branch", requiredFlags: []}
			]);
		addProd("infectenser", "传染发射器", "", "mvz2:infectenser",
			"传染发射器能升级小型发射器，这样它就能在怪物之间散播互相攻击的种子了！",
			"把传染发射器放在小型发射器上，让它发射的子弹能够在敌人之间传播！", [
				{text: "", price: 5000, unlocks: "mvz2:contraption.infectenser", requiredFlags: []}
			]);
		addProd("force_pad", "传动力板", "", "mvz2:force_pad",
			"传动力板能升级重力板，能改变很多很多东西的位置，很方便！",
			"把传动力板放在重力板上，让它能够操纵上方子弹和敌人的位置！", [
				{text: "", price: 5000, unlocks: "mvz2:contraption.force_pad", requiredFlags: []}
			]);
		addProd("greedy_vacuum", "贪婪吸尘器", "mvz2:artifacts/greedy_vacuum", "",
			"看起来很饿的吸尘器……可以自动帮你吸取粉尘和神奇的碎片！",
			"贪婪的吸尘器！可以自动帮你收集能量掉落物和星之碎片！", [
				{text: "", price: 5550, unlocks: "mvz2:artifact.greedy_vacuum", requiredFlags: []}
			]);
		addProd("nether_star", "下界之星", "mvz2:artifacts/nether_star", "",
			"闪亮亮的星星！每当你使用4次神奇的碎片，会再次生成一个神奇的碎片！",
			"下界之星！每当你使用4次星之碎片，会再次生成一个星之碎片！", [
				{text: "", price: 15000, unlocks: "mvz2:artifact.nether_star", requiredFlags: []}
			]);
	}

	// =========================================================================
	// 5. MUSIC ROOM PARSING (metas/musics.xml)
	// =========================================================================

	function parseMusicsXml(xmlStr:String):Void {
		var root = Xml.parse(xmlStr).firstElement();
		var fmtRe = ~/<\/?(?:color(?:=[^>]+)?|#[0-9a-fA-F]{3,8}|b|i)>/g;
		for (mEl in root.elementsNamed("music")) {
			var rawId = mEl.get("id");
			if (rawId == null || rawId.length == 0) continue;
			var fullId = normalizeId(rawId);
			var name = mEl.get("name") != null ? mEl.get("name") : rawId;
			var trEl = firstNamed(mEl, "track");
			var mainTrack = trEl != null && trEl.get("main") != null ? stripNamespace(trEl.get("main")) : rawId;
			var subTrack = trEl != null && trEl.get("sub") != null ? stripNamespace(trEl.get("sub")) : "";

			var srcEl = firstNamed(mEl, "source");
			var origEl = firstNamed(mEl, "origin");
			var authEl = firstNamed(mEl, "author");
			var descEl = firstNamed(mEl, "description");
			var unlocks = parseConditionRequired(firstNamed(mEl, "unlock"));

			var desc = descEl != null ? fmtRe.replace(concatParagraphs(descEl), "") : "";

			var td:MusicTrackData = {
				id: rawId,
				fullId: fullId,
				name: name,
				mainTrack: mainTrack,
				subTrack: subTrack,
				source: srcEl != null ? StringTools.trim(getTextContent(srcEl)) : "",
				origin: origEl != null ? StringTools.trim(getTextContent(origEl)) : "",
				author: authEl != null ? StringTools.trim(getTextContent(authEl)) : "",
				description: desc,
				unlockFlags: unlocks
			};
			musics.push(td);
			musicsById.set(rawId, td);
			musicsById.set(fullId, td);
		}
	}

	function populateFallbackMusics():Void {
		var list:Array<{id:String, name:String, sub:String, src:String, orig:String, auth:String, desc:String}> = [
			{id: "mainmenu", name: "疯狂戴夫", sub: "", src: "植物大战僵尸", orig: "", auth: "Laura Shigihara", desc: "主界面，以及关卡前对话的音乐。\n很经典的音乐，请好好享受，并怀念2009年的快乐吧。"},
			{id: "choosing", name: "选择你的种子", sub: "", src: "植物大战僵尸", orig: "", auth: "Laura Shigihara", desc: "选择蓝图时，以及一些界面中的音乐。\n这关要选什么呢？"},
			{id: "day", name: "草地行走", sub: "day_horde", src: "植物大战僵尸", orig: "", auth: "Laura Shigihara", desc: "序章的音乐。\n一切开始的地方。"},
			{id: "halloween", name: "莱克死灵之书-关卡", sub: "", src: "书虫大冒险", orig: "", auth: "Peter Hajba", desc: "万圣夜关卡的音乐。\n出自宝开经典佳作《书虫大冒险》，神秘又欢快的万圣夜旋律。"},
			{id: "halloween_map", name: "莱克死灵之书-地图", sub: "", src: "书虫大冒险", orig: "", auth: "Peter Hajba", desc: "万圣夜地图的音乐。\n来自欧洲鬼怪故事书《莱克死灵之书》的悠扬主题曲。"},
			{id: "minigame", name: "狂人的愉悦", sub: "", src: "植物大战僵尸", orig: "", auth: "Laura Shigihara", desc: "小游戏的音乐。\n紧张又刺激的小游戏来了。"},
			{id: "ultimate_battle", name: "终极之战", sub: "", src: "植物大战僵尸", orig: "", auth: "Laura Shigihara", desc: "万圣夜最终关的音乐。\n面对决战前的狂潮！"},
			{id: "halloween_boss", name: "莱克死灵之书-头目", sub: "", src: "书虫大冒险", orig: "", auth: "Peter Hajba", desc: "科学怪人的怪物的音乐。\n雷电交加的决战交响曲，伴随机械与尸块的咆哮。"},
			{id: "dream_map", name: "破碎的童话-地图", sub: "", src: "书虫大冒险 Vol.2", orig: "", auth: "", desc: "梦境世界地图的音乐。\n如同美丽的童话梦境一般静谧而梦幻。"},
			{id: "palace_map", name: "惊疑星球-地图", sub: "", src: "书虫大冒险 Vol.2", orig: "", auth: "", desc: "地灵殿地图的音乐。\n深邃而神秘的地下宫殿旋律。"}
		];
		for (m in list) {
			var td:MusicTrackData = {
				id: m.id,
				fullId: "mvz2:" + m.id,
				name: m.name,
				mainTrack: m.id,
				subTrack: m.sub,
				source: m.src,
				origin: m.orig,
				author: m.auth,
				description: m.desc,
				unlockFlags: []
			};
			musics.push(td);
			musicsById.set(td.id, td);
			musicsById.set(td.fullId, td);
		}
	}

	// =========================================================================
	// 6. ACHIEVEMENTS PARSING (metas/achievements.xml)
	// =========================================================================

	function parseAchievementsXml(xmlStr:String):Void {
		var root = Xml.parse(xmlStr).firstElement();
		for (aEl in root.elementsNamed("achievement")) {
			var rawId = aEl.get("id");
			if (rawId == null || rawId.length == 0) continue;
			achievements.push({
				id: normalizeId(rawId),
				name: aEl.get("name") != null ? aEl.get("name") : rawId,
				description: aEl.get("description") != null ? aEl.get("description") : "",
				icon: aEl.get("icon") != null ? aEl.get("icon") : ('mvz2:achievements/$rawId'),
				unlockFlags: parseConditionRequired(firstNamed(aEl, "unlock")),
				hiddenUntilFlags: parseConditionRequired(firstNamed(aEl, "hiddenUntil"))
			});
		}
	}

	function populateFallbackAchievements():Void {
		var list = [
			{id: "ghost_buster", name: "捉鬼敢死队", desc: "在不照亮任何一次的情况下杀死一个幽灵。"},
			{id: "double_trouble", name: "活塞递推", desc: "使用冲击活塞将一个怪物推到另一个冲击活塞面前。"},
			{id: "rickroll_drown", name: "永远不会让你湿亡", desc: "让一只没有船的僵尸走进水中并沉没。"},
			{id: "return_to_sender", name: "见鬼去吧", desc: "用一枚火焰弹杀死一只恶魂。"},
			{id: "mesmerised_matchup", name: "倒反天罡", desc: "用友好的怪物杀死敌对的器械，或者让器械反杀怪物。"},
			{id: "bonebreaker", name: "碎骨者", desc: "摔死一只骷髅。（射箭的那个！）"},
			{id: "reforged", name: "重铸版", desc: "使用黑曜石修复术修复一个铁砧。"}
		];
		for (a in list) {
			achievements.push({
				id: "mvz2:" + a.id,
				name: a.name,
				description: a.desc,
				icon: 'mvz2:achievements/${a.id}',
				unlockFlags: ['mvz2:achievement.${a.id}'],
				hiddenUntilFlags: []
			});
		}
	}

	// =========================================================================
	// 7. ARCHIVE TAGS & TALK METADATA (metas/archive.xml + metas/talks/*.xml)
	// =========================================================================

	function parseArchiveXml(xmlStr:String):Void {
		var root = Xml.parse(xmlStr).firstElement();
		var tagsNode = firstNamed(root, "tags");
		if (tagsNode == null) return;
		for (tEl in tagsNode.elementsNamed("tag")) {
			var rawId = tEl.get("id");
			if (rawId == null) continue;
			var t:ArchiveTagData = {
				id: normalizeId(rawId),
				name: tEl.get("name") != null ? tEl.get("name") : rawId,
				priority: parseIntDef(tEl.get("priority"), 0)
			};
			archiveTags.push(t);
			archiveTagsById.set(t.id, t);
		}
		archiveTags.sort((a, b) -> a.priority - b.priority);
	}

	function populateFallbackArchiveTags():Void {
		var defs = [
			{id: "prologue", name: "序章", p: 0},
			{id: "halloween", name: "万圣夜", p: 1},
			{id: "dream", name: "梦境世界", p: 2},
			{id: "gensokyo", name: "幻想乡", p: 2},
			{id: "castle", name: "辉针城", p: 3},
			{id: "mausoleum", name: "梦殿大祀庙", p: 4},
			{id: "ship", name: "圣辇船", p: 5},
			{id: "palace", name: "地灵殿", p: 6},
			{id: "mountain", name: "妖怪之山", p: 7},
			{id: "tutorial", name: "教程", p: 1000},
			{id: "note", name: "纸条", p: 1000},
			{id: "special", name: "特殊", p: 1000},
			{id: "intro", name: "入场对话", p: 1100},
			{id: "over", name: "结束对话", p: 1100},
			{id: "map", name: "地图对话", p: 1100},
			{id: "store", name: "商店对话", p: 1100}
		];
		for (d in defs) {
			var t:ArchiveTagData = {id: "mvz2:" + d.id, name: d.name, priority: d.p};
			archiveTags.push(t);
			archiveTagsById.set(t.id, t);
		}
	}

	function loadArchiveTalks(readText:String->String):Void {
		var chapters = ["prologue", "halloween", "dream", "castle", "mausoleum", "ship", "palace", "mountain"];
		for (chIdx in 0...chapters.length) {
			var ch = chapters[chIdx];
			try {
				var xmlStr = readText('metas/talks/$ch.xml');
				if (xmlStr == null || xmlStr.length == 0) continue;
				var root = Xml.parse(xmlStr).firstElement();
				var docOrder = parseIntDef(root.get("order"), chIdx * 1000);
				var gIdx = 0;
				for (gEl in root.elementsNamed("group")) {
					var rawId = gEl.get("id");
					if (rawId == null || rawId.length == 0) continue;
					var fullId = normalizeId(rawId);
					var archEl = firstNamed(gEl, "archive");
					var archName = (archEl != null && archEl.get("name") != null) ? archEl.get("name") : rawId;
					var bg = (archEl != null && archEl.get("background") != null) ? archEl.get("background") : "";
					var music = (archEl != null && archEl.get("music") != null) ? stripNamespace(archEl.get("music")) : "";
					var unlockFlags = archEl != null ? parseConditionRequired(firstNamed(archEl, "unlock")) : [];

					var tags:Array<String> = [];
					var rawTags = gEl.get("tags");
					if (rawTags != null && rawTags.length > 0) {
						for (tok in rawTags.split(";")) {
							var tr = StringTools.trim(tok);
							if (tr.length > 0) tags.push(normalizeId(tr));
						}
					}

					var secCount = 0;
					var sentCount = 0;
					for (sEl in gEl.elementsNamed("section")) {
						secCount++;
						var sentsEl = firstNamed(sEl, "sentences");
						if (sentsEl != null) {
							for (_ in sentsEl.elementsNamed("sentence")) sentCount++;
						}
					}

					var entry:ArchiveEntryMeta = {
						groupId: fullId,
						chapterId: ch,
						archiveName: archName,
						background: bg,
						music: music,
						tags: tags,
						unlockFlags: unlockFlags,
						docOrder: docOrder,
						groupOrder: gIdx++,
						sectionCount: secCount,
						sentenceCount: sentCount
					};
					archiveEntries.push(entry);
					archiveEntriesById.set(fullId, entry);
				}
			} catch (_:Dynamic) {}
		}

		archiveEntries.sort((a, b) -> {
			if (a.docOrder != b.docOrder) return a.docOrder - b.docOrder;
			return a.groupOrder - b.groupOrder;
		});
	}

	// =========================================================================
	// PUBLIC HELPERS
	// =========================================================================

	public function getMusicDisplayName(trackId:String):String {
		if (trackId == null || trackId.length == 0) return "无";
		var m = musicsById.get(trackId);
		if (m == null) m = musicsById.get(stripNamespace(trackId));
		return m != null ? m.name : stripNamespace(trackId);
	}

	public function getArchiveTagName(tagId:String):String {
		var t = archiveTagsById.get(normalizeId(tagId));
		return t != null ? t.name : stripNamespace(tagId);
	}

	public static function getRechargeLabel(rechargeId:String):String {
		return switch (normalizeId(rechargeId)) {
			case VanillaIDs.RECHARGE_NONE: "无";
			case VanillaIDs.RECHARGE_SHORT: "短";
			case VanillaIDs.RECHARGE_LONG: "长";
			case VanillaIDs.RECHARGE_VERY_LONG: "很长";
			default: "短";
		};
	}

	public static function formatNumberCommas(n:Int):String {
		var neg = n < 0;
		var s = Std.string(neg ? -n : n);
		var buf = new StringBuf();
		var len = s.length;
		for (i in 0...len) {
			if (i > 0 && (len - i) % 3 == 0) buf.add(",");
			buf.add(s.charAt(i));
		}
		return neg ? ("-" + buf.toString()) : buf.toString();
	}

	public static function normalizeId(s:Null<String>):String {
		if (s == null || s.length == 0) return "";
		return s.indexOf(":") >= 0 ? s : ("mvz2:" + s);
	}

	public static function stripNamespace(s:Null<String>):String {
		if (s == null) return "";
		var c = s.indexOf(":");
		return c >= 0 ? s.substr(c + 1) : s;
	}

	static function firstNamed(parent:Null<Xml>, name:String):Null<Xml> {
		if (parent == null) return null;
		var it = parent.elementsNamed(name);
		return it.hasNext() ? it.next() : null;
	}

	static function getTextContent(el:Null<Xml>):String {
		if (el == null) return "";
		var buf = new StringBuf();
		for (c in el) {
			if (c.nodeType == Xml.PCData || c.nodeType == Xml.CData) {
				buf.add(c.nodeValue);
			}
		}
		return buf.toString();
	}

	static function concatParagraphs(el:Null<Xml>):String {
		if (el == null) return "";
		var lines:Array<String> = [];
		var hasP = false;
		for (child in el.elementsNamed("p")) {
			hasP = true;
			lines.push(getTextContent(child));
		}
		if (hasP) return lines.join("\n");
		return StringTools.trim(getTextContent(el));
	}

	static function parseConditionRequired(condContainer:Null<Xml>):Array<String> {
		var out:Array<String> = [];
		if (condContainer == null) return out;
		for (cEl in condContainer.elementsNamed("condition")) {
			var req = cEl.get("required");
			if (req != null && req.length > 0) {
				for (tok in req.split(" ")) {
					var tr = StringTools.trim(tok);
					if (tr.length > 0) out.push(normalizeId(tr));
				}
			}
			var reqG = cEl.get("requiredGroups");
			if (reqG != null && reqG.length > 0) {
				for (tok in reqG.split(" ")) {
					var tr = StringTools.trim(tok);
					if (tr.length > 0) out.push(normalizeId(tr));
				}
			}
		}
		return out;
	}

	static function parseIntDef(s:Null<String>, def:Int):Int {
		if (s == null) return def;
		var v = Std.parseInt(s);
		return v != null ? v : def;
	}

	static function parseFloatDef(s:Null<String>, def:Float):Float {
		if (s == null) return def;
		var v = Std.parseFloat(s);
		return Math.isNaN(v) ? def : v;
	}

	static function parseHexColor(s:Null<String>, def:Int):Int {
		if (s == null || s.length < 4) return def;
		var hex = StringTools.startsWith(s, "#") ? s.substr(1) : s;
		if (hex.length > 6) hex = hex.substr(0, 6);
		var v = Std.parseInt("0x" + hex);
		return v != null ? v : def;
	}
}
