package mvz2.data;

import haxe.Json;
import pvzengine.tools.Vec3;

typedef SpriteSliceInfo = {
	name:String,
	x:Float,
	y:Float,
	w:Float,
	h:Float,
	pivotX:Float,
	pivotY:Float
};

typedef SpriteSheetInfo = {
	guid:String,
	width:Int,
	height:Int,
	ppu:Float,
	slices:Array<SpriteSliceInfo>
};

typedef Vec3Key = {t:Float, x:Float, y:Float, z:Float};
typedef FloatKey = {t:Float, v:Float};

typedef Vec3Curve = {
	path:String,
	keys:Array<Vec3Key>
};

typedef FloatCurve = {
	path:String,
	attribute:String,
	keys:Array<FloatKey>
};

typedef AnimClipJson = {
	name:String,
	sampleRate:Float,
	stopTime:Float,
	loopTime:Bool,
	positionCurves:Array<Vec3Curve>,
	eulerCurves:Array<Vec3Curve>,
	scaleCurves:Array<Vec3Curve>,
	floatCurves:Array<FloatCurve>
};

typedef EntityVisualPart = {
	name:String,
	sprite:String,
	slice:Int,
	x:Float,
	y:Float,
	scaleX:Float,
	scaleY:Float,
	rot:Float,
	order:Int,
	flipX:Bool,
	flipY:Bool,
	color:String,
	alpha:Float
};

typedef EntityVisualEntry = {
	sprite:String,
	slice:Int,
	scale:Float,
	width:Float,
	height:Float,
	xOffset:Float,
	yOffset:Float,
	category:String,
	name:String,
	parts:Array<EntityVisualPart>
};

typedef MapModelSprite = {
	name:String,
	pos:Array<Float>,
	sprite:String,
	sortingOrder:Int
};

typedef MapModelInstance = {
	name:String,
	pos:Array<Float>
};

typedef MapModelEntry = {
	sprites:Array<MapModelSprite>,
	instances:Array<MapModelInstance>
};

typedef ProgressBarMeta = {
	id:String,
	type:String,
	width:Int,
	height:Int,
	background:String,
	foreground:Null<String>,
	bar:String,
	fromLeft:Bool,
	mode:String,
	padLeft:Int,
	padRight:Int,
	padTop:Int,
	padBottom:Int,
	textYOffset:Float
};

/**
 * Runtime evaluator for exported Unity .anim keyframe curves (res/exported/anims/*.json & boss_anims.json).
 */
class UnityAnimClip {
	public final name:String;
	public final sampleRate:Float;
	public final stopTime:Float;
	public final loopTime:Bool;
	public final positionCurves:Array<Vec3Curve>;
	public final eulerCurves:Array<Vec3Curve>;
	public final scaleCurves:Array<Vec3Curve>;
	public final floatCurves:Array<FloatCurve>;

	public function new(raw:AnimClipJson) {
		this.name = raw.name;
		this.sampleRate = raw.sampleRate > 0 ? raw.sampleRate : 60.0;
		this.stopTime = raw.stopTime > 0 ? raw.stopTime : 0.5;
		this.loopTime = raw.loopTime;
		this.positionCurves = raw.positionCurves != null ? raw.positionCurves : [];
		this.eulerCurves = raw.eulerCurves != null ? raw.eulerCurves : [];
		this.scaleCurves = raw.scaleCurves != null ? raw.scaleCurves : [];
		this.floatCurves = raw.floatCurves != null ? raw.floatCurves : [];
	}

	public inline function wrapTime(t:Float):Float {
		return wrapTimeLoop(t, loopTime);
	}

	public inline function wrapTimeLoop(t:Float, loop:Bool):Float {
		if (stopTime <= 0) return 0;
		if (loop) {
			var m = t % stopTime;
			return m < 0 ? m + stopTime : m;
		}
		return t < 0 ? 0 : (t > stopTime ? stopTime : t);
	}

	public static function evalVec3Keys(keys:Array<Vec3Key>, t:Float):Vec3 {
		if (keys.length == 0) return new Vec3(0, 0, 0);
		if (t <= keys[0].t || keys.length == 1) return new Vec3(keys[0].x, keys[0].y, keys[0].z);
		var last = keys[keys.length - 1];
		if (t >= last.t) return new Vec3(last.x, last.y, last.z);
		for (i in 0...(keys.length - 1)) {
			var a = keys[i];
			var b = keys[i + 1];
			if (t >= a.t && t <= b.t) {
				var span = b.t - a.t;
				var f = span > 0.00001 ? (t - a.t) / span : 0.0;
				return new Vec3(
					a.x + (b.x - a.x) * f,
					a.y + (b.y - a.y) * f,
					a.z + (b.z - a.z) * f
				);
			}
		}
		return new Vec3(last.x, last.y, last.z);
	}

	public static function evalFloatKeys(keys:Array<FloatKey>, t:Float):Float {
		if (keys.length == 0) return 0;
		if (t <= keys[0].t || keys.length == 1) return keys[0].v;
		var last = keys[keys.length - 1];
		if (t >= last.t) return last.v;
		for (i in 0...(keys.length - 1)) {
			var a = keys[i];
			var b = keys[i + 1];
			if (t >= a.t && t <= b.t) {
				var span = b.t - a.t;
				var f = span > 0.00001 ? (t - a.t) / span : 0.0;
				return a.v + (b.v - a.v) * f;
			}
		}
		return last.v;
	}

	public function samplePosition(pathSuffix:String, t:Float):Null<Vec3> {
		var wt = wrapTime(t);
		for (c in positionCurves) {
			if (c.path == pathSuffix || StringTools.endsWith(c.path, pathSuffix)) {
				return evalVec3Keys(c.keys, wt);
			}
		}
		return null;
	}

	public function sampleEuler(pathSuffix:String, t:Float):Null<Vec3> {
		var wt = wrapTime(t);
		for (c in eulerCurves) {
			if (c.path == pathSuffix || StringTools.endsWith(c.path, pathSuffix)) {
				return evalVec3Keys(c.keys, wt);
			}
		}
		return null;
	}

	public function sampleScale(pathSuffix:String, t:Float):Null<Vec3> {
		var wt = wrapTime(t);
		for (c in scaleCurves) {
			if (c.path == pathSuffix || StringTools.endsWith(c.path, pathSuffix)) {
				return evalVec3Keys(c.keys, wt);
			}
		}
		return null;
	}

	public function sampleFloat(pathSuffix:String, attr:String, t:Float):Null<Float> {
		var wt = wrapTime(t);
		for (c in floatCurves) {
			if ((c.path == pathSuffix || StringTools.endsWith(c.path, pathSuffix)) && c.attribute == attr) {
				return evalFloatKeys(c.keys, wt);
			}
		}
		return null;
	}
}

/**
 * Registry of exported Unity sprites.json, sprites_extra.json, entity_visuals.json,
 * boss_anims.json, mapmodels.json, progressbars.xml, AnimationClips, and Prefab configs.
 */
class UnityAssetDatabase {
	public final sprites:Map<String, SpriteSheetInfo> = new Map();
	public final anims:Map<String, UnityAnimClip> = new Map();
	public final prefabs:Map<String, Dynamic> = new Map();

	// Wave 2 exported registries (all loaded defensively via try/catch)
	public final entityVisuals:Map<String, EntityVisualEntry> = new Map();
	public final bossAnims:Map<String, Map<String, UnityAnimClip>> = new Map();
	public final mapModels:Map<String, MapModelEntry> = new Map();
	public final progressBars:Map<String, ProgressBarMeta> = new Map();

	var extraSpritesLoaded:Bool = false;
	var entityVisualsLoaded:Bool = false;
	var bossAnimsLoaded:Bool = false;
	var mapModelsLoaded:Bool = false;
	var progressBarsLoaded:Bool = false;

	public function new() {}

	public function loadAll(readText:String->String):Void {
		// 1. Wave 1 core sprite slice metadata (exact Unity .png.meta rects)
		var sprRaw:Dynamic = Json.parse(readText("exported/sprites.json"));
		for (key in Reflect.fields(sprRaw)) {
			sprites.set(key, Reflect.field(sprRaw, key));
		}

		// 2. Wave 1 core AnimationClips
		var animNames = [
			"dispenser_idle", "dispenser_shoot",
			"furnace_idle", "furnace_work",
			"mine_tnt_hidden", "mine_tnt_idle", "mine_tnt_rise",
			"humanoid_legs_walk", "humanoid_arm_idle", "humanoid_arm_attack", "humanoid_die",
			"mine_debris_idle"
		];
		for (name in animNames) {
			try {
				var raw:AnimClipJson = Json.parse(readText('exported/anims/$name.json'));
				anims.set(name, new UnityAnimClip(raw));
			} catch (_:Dynamic) {}
		}

		// 3. Wave 1 core Prefabs
		var prefabNames = [
			"dispenser", "furnace", "obsidian", "mine_tnt", "zombie",
			"minecart", "redstone", "arrow",
			"explosion", "pow", "mine_debris", "fragment"
		];
		for (name in prefabNames) {
			try {
				prefabs.set(name, Json.parse(readText('exported/prefabs/$name.json')));
			} catch (_:Dynamic) {}
		}

		// 4. Wave 2 expanded manifests (non-fatal if absent in trimmed test packs)
		loadExtraSprites(readText);
		loadEntityVisuals(readText);
		loadBossAnims(readText);
		loadMapModels(readText);
		loadProgressBars(readText);
	}

	/** Loads `exported/sprites_extra.json` (1,069 sheets / 2,100 slices) without overwriting Wave 1 keys. */
	public function loadExtraSprites(readText:String->String):Int {
		if (extraSpritesLoaded) return 0;
		var added = 0;
		try {
			var raw:Dynamic = Json.parse(readText("exported/sprites_extra.json"));
			for (key in Reflect.fields(raw)) {
				if (!sprites.exists(key)) {
					sprites.set(key, Reflect.field(raw, key));
					added++;
				}
			}
			extraSpritesLoaded = true;
		} catch (_:Dynamic) {}
		return added;
	}

	/** Loads `exported/entity_visuals.json` (411 entities, armors, and model variants). */
	public function loadEntityVisuals(readText:String->String):Int {
		if (entityVisualsLoaded) return 0;
		var count = 0;
		try {
			var raw:Dynamic = Json.parse(readText("exported/entity_visuals.json"));
			for (key in Reflect.fields(raw)) {
				var entryRaw:Dynamic = Reflect.field(raw, key);
				if (entryRaw == null) continue;
				var parts:Array<EntityVisualPart> = [];
				var rawParts:Array<Dynamic> = Reflect.field(entryRaw, "parts");
				if (rawParts != null) {
					for (p in rawParts) {
						parts.push({
							name: strField(p, "name", "Part"),
							sprite: strField(p, "sprite", ""),
							slice: intField(p, "slice", -1),
							x: floatField(p, "x", 0.0),
							y: floatField(p, "y", 0.0),
							scaleX: floatField(p, "scaleX", 1.0),
							scaleY: floatField(p, "scaleY", 1.0),
							rot: floatField(p, "rot", 0.0),
							order: intField(p, "order", 0),
							flipX: boolField(p, "flipX", false),
							flipY: boolField(p, "flipY", false),
							color: strField(p, "color", "#FFFFFF"),
							alpha: floatField(p, "alpha", 1.0)
						});
					}
				}
				var parsed:EntityVisualEntry = {
					sprite: strField(entryRaw, "sprite", ""),
					slice: intField(entryRaw, "slice", -1),
					scale: floatField(entryRaw, "scale", 1.0),
					width: floatField(entryRaw, "width", 64.0),
					height: floatField(entryRaw, "height", 64.0),
					xOffset: floatField(entryRaw, "xOffset", 0.0),
					yOffset: floatField(entryRaw, "yOffset", -32.0),
					category: strField(entryRaw, "category", ""),
					name: strField(entryRaw, "name", key),
					parts: parts
				};
				entityVisuals.set(key, parsed);
				count++;
			}
			entityVisualsLoaded = true;
		} catch (_:Dynamic) {}
		return count;
	}

	/** Loads `exported/boss_anims.json` (187 clips across all 9 Ch2-Ch7 boss rigs). */
	public function loadBossAnims(readText:String->String):Int {
		if (bossAnimsLoaded) return 0;
		var count = 0;
		try {
			var raw:Dynamic = Json.parse(readText("exported/boss_anims.json"));
			for (bossKey in Reflect.fields(raw)) {
				var clipsObj:Dynamic = Reflect.field(raw, bossKey);
				if (clipsObj == null) continue;
				var clipMap = new Map<String, UnityAnimClip>();
				for (clipName in Reflect.fields(clipsObj)) {
					var clipRaw:AnimClipJson = Reflect.field(clipsObj, clipName);
					if (clipRaw == null) continue;
					var clip = new UnityAnimClip(clipRaw);
					clipMap.set(clipName, clip);
					count++;
				}
				bossAnims.set(bossKey, clipMap);
			}
			bossAnimsLoaded = true;
		} catch (_:Dynamic) {}
		return count;
	}

	/** Loads `exported/mapmodels.json` (all 10 world/chapter map models). */
	public function loadMapModels(readText:String->String):Int {
		if (mapModelsLoaded) return 0;
		var count = 0;
		try {
			var raw:Dynamic = Json.parse(readText("exported/mapmodels.json"));
			for (mapKey in Reflect.fields(raw)) {
				var entryRaw:Dynamic = Reflect.field(raw, mapKey);
				if (entryRaw == null) continue;
				var sprList:Array<MapModelSprite> = [];
				var rawSprs:Array<Dynamic> = Reflect.field(entryRaw, "sprites");
				if (rawSprs != null) {
					for (s in rawSprs) {
						var posArr:Array<Float> = [];
						var rp:Array<Dynamic> = Reflect.field(s, "pos");
						if (rp != null) {
							for (v in rp) posArr.push(Std.parseFloat(Std.string(v)));
						}
						sprList.push({
							name: strField(s, "name", ""),
							pos: posArr,
							sprite: strField(s, "sprite", ""),
							sortingOrder: intField(s, "sortingOrder", 0)
						});
					}
				}
				var instList:Array<MapModelInstance> = [];
				var rawInsts:Array<Dynamic> = Reflect.field(entryRaw, "instances");
				if (rawInsts != null) {
					for (inst in rawInsts) {
						var posArr:Array<Float> = [];
						var rp:Array<Dynamic> = Reflect.field(inst, "pos");
						if (rp != null) {
							for (v in rp) posArr.push(Std.parseFloat(Std.string(v)));
						}
						instList.push({
							name: strField(inst, "name", ""),
							pos: posArr
						});
					}
				}
				mapModels.set(mapKey, {sprites: sprList, instances: instList});
				count++;
			}
			mapModelsLoaded = true;
		} catch (_:Dynamic) {}
		return count;
	}

	/** Loads `metas/progressbars.xml` (all 8 Boss progress bar themes & exact padding). */
	public function loadProgressBars(readText:String->String):Int {
		if (progressBarsLoaded) return 0;
		var count = 0;
		try {
			var xml = Xml.parse(readText("metas/progressbars.xml"));
			var root = xml.firstElement();
			if (root != null) {
				for (barEl in root.elementsNamed("bar")) {
					var id = barEl.get("id");
					if (id == null || id.length == 0) continue;
					var bgPath = "";
					var fgPath:Null<String> = null;
					var fillPath = "";
					var fromLeft = true;
					var mode = "sliced";
					var padL = 0;
					var padR = 0;
					var padT = 0;
					var padB = 0;
					var textY = 0.0;

					for (ch in barEl.elements()) {
						switch (ch.nodeName) {
							case "background":
								bgPath = normalizeSpriteRef(ch.get("sprite"));
							case "foreground":
								var f = normalizeSpriteRef(ch.get("sprite"));
								if (f.length > 0) fgPath = f;
							case "bar":
								fillPath = normalizeSpriteRef(ch.get("sprite"));
								var fl = ch.get("fromLeft");
								if (fl != null) fromLeft = fl.toLowerCase() != "false";
								var md = ch.get("mode");
								if (md != null && md.length > 0) mode = md;
							case "padding":
								padL = parseIntOr(ch.get("left"), 0);
								padR = parseIntOr(ch.get("right"), 0);
								padT = parseIntOr(ch.get("top"), 0);
								padB = parseIntOr(ch.get("bottom"), 0);
							case "text":
								textY = parseFloatOr(ch.get("yOffset"), 0.0);
							default:
						}
					}

					progressBars.set(id, {
						id: id,
						type: barEl.get("type") != null ? barEl.get("type") : "boss",
						width: parseIntOr(barEl.get("width"), 124),
						height: parseIntOr(barEl.get("height"), 24),
						background: bgPath,
						foreground: fgPath,
						bar: fillPath,
						fromLeft: fromLeft,
						mode: mode,
						padLeft: padL,
						padRight: padR,
						padTop: padT,
						padBottom: padB,
						textYOffset: textY
					});
					count++;
				}
			}
			progressBarsLoaded = true;
		} catch (_:Dynamic) {}
		return count;
	}

	public inline function getAnim(name:String):Null<UnityAnimClip> return anims.get(name);

	public function getSpriteSheet(path:String):Null<SpriteSheetInfo> {
		if (path == null || path.length == 0) return null;
		var direct = sprites.get(path);
		if (direct != null) return direct;
		var norm = path;
		if (StringTools.startsWith(norm, "sprites/")) norm = norm.substr(8);
		if (StringTools.startsWith(norm, "mvz2:")) norm = norm.substr(5);
		direct = sprites.get(norm);
		if (direct != null) return direct;
		if (!StringTools.endsWith(norm, ".png") && !StringTools.endsWith(norm, ".jpg")) {
			return sprites.get(norm + ".png");
		}
		return null;
	}

	public inline function getPrefab(name:String):Null<Dynamic> return prefabs.get(name);

	/** Looks up an entity, armor, or variant entry in `entity_visuals.json` (accepts with or without `mvz2:`). */
	public function getEntityVisual(entityId:String):Null<EntityVisualEntry> {
		if (entityId == null || entityId.length == 0) return null;
		var direct = entityVisuals.get(entityId);
		if (direct != null) return direct;
		if (entityId.indexOf(":") < 0) {
			return entityVisuals.get('mvz2:$entityId');
		}
		var shortId = entityId.substr(entityId.indexOf(":") + 1);
		return entityVisuals.get(shortId);
	}

	/** Looks up a boss AnimationClip from `boss_anims.json` (also supports short clip names without boss prefix). */
	public function getBossAnim(bossId:String, clipName:String):Null<UnityAnimClip> {
		if (bossId == null || clipName == null) return null;
		var normBoss = bossId.indexOf(":") >= 0 ? bossId.substr(bossId.indexOf(":") + 1) : bossId;
		var map = bossAnims.get(normBoss);
		if (map != null) {
			var exact = map.get(clipName);
			if (exact != null) return exact;
			var prefixed = map.get('${normBoss}_${clipName}');
			if (prefixed != null) return prefixed;
			var low = clipName.toLowerCase();
			for (k => v in map) {
				if (k.toLowerCase() == low || k.toLowerCase() == '${normBoss}_${low}') return v;
			}
		}
		// Fallback to Wave 1 standalone anims (e.g. frankenstein_*)
		var w1 = anims.get(clipName);
		if (w1 != null) return w1;
		return anims.get('${normBoss}_${clipName}');
	}

	public function getBossAnimNames(bossId:String):Array<String> {
		var out:Array<String> = [];
		if (bossId == null) return out;
		var normBoss = bossId.indexOf(":") >= 0 ? bossId.substr(bossId.indexOf(":") + 1) : bossId;
		var map = bossAnims.get(normBoss);
		if (map != null) {
			for (k in map.keys()) out.push(k);
		}
		return out;
	}

	public function getMapModel(mapId:String):Null<MapModelEntry> {
		if (mapId == null) return null;
		var norm = mapId.indexOf(":") >= 0 ? mapId.substr(mapId.indexOf(":") + 1) : mapId;
		return mapModels.get(norm);
	}

	public function getProgressBarMeta(themeId:String):Null<ProgressBarMeta> {
		if (themeId == null) return null;
		var norm = themeId.indexOf(":") >= 0 ? themeId.substr(themeId.indexOf(":") + 1) : themeId;
		return progressBars.get(norm);
	}

	static function normalizeSpriteRef(raw:Null<String>):String {
		if (raw == null || raw.length == 0) return "";
		var s = raw;
		if (StringTools.startsWith(s, "mvz2:")) s = s.substr(5);
		if (StringTools.startsWith(s, "sprites/")) s = s.substr(8);
		if (!StringTools.endsWith(s, ".png") && !StringTools.endsWith(s, ".jpg")) s += ".png";
		return s;
	}

	static function strField(obj:Dynamic, name:String, def:String):String {
		var v:Dynamic = Reflect.field(obj, name);
		return v != null ? Std.string(v) : def;
	}

	static function intField(obj:Dynamic, name:String, def:Int):Int {
		var v:Dynamic = Reflect.field(obj, name);
		if (v == null) return def;
		var n = Std.parseInt(Std.string(v));
		return n != null ? n : def;
	}

	static function floatField(obj:Dynamic, name:String, def:Float):Float {
		var v:Dynamic = Reflect.field(obj, name);
		if (v == null) return def;
		var n = Std.parseFloat(Std.string(v));
		return Math.isNaN(n) ? def : n;
	}

	static function boolField(obj:Dynamic, name:String, def:Bool):Bool {
		var v:Dynamic = Reflect.field(obj, name);
		if (v == null) return def;
		return v == true || Std.string(v) == "true" || Std.string(v) == "1";
	}

	static function parseIntOr(s:Null<String>, def:Int):Int {
		if (s == null) return def;
		var v = Std.parseInt(s);
		return v != null ? v : def;
	}

	static function parseFloatOr(s:Null<String>, def:Float):Float {
		if (s == null) return def;
		var v = Std.parseFloat(s);
		return Math.isNaN(v) ? def : v;
	}
}
