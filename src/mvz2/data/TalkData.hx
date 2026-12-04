package mvz2.data;

import haxe.Json;

typedef TalkCharSlot = {
	id:String,
	side:String,
	variant:String
};

typedef TalkSentence = {
	speaker:String,
	speakerName:String,
	variant:String,
	text:String,
	sounds:Array<String>,
	onStartScripts:Array<String>,
	onClickScripts:Array<String>
};

typedef TalkSection = {
	index:Int,
	description:String,
	characters:Array<TalkCharSlot>,
	sentences:Array<TalkSentence>,
	onSkipScripts:Array<String>
};

typedef TalkGroup = {
	id:String,
	archiveName:String,
	sections:Array<TalkSection>
};

typedef CharLayerDef = {
	sprite:String, // e.g. "orant" or "doremy"
	sliceIndex:Int, // -1 if whole image, else slice index [N]
	x:Float,
	y:Float
};

typedef CharVariantDef = {
	id:String,
	width:Float,
	height:Float,
	pivotX:Float,
	pivotY:Float,
	extendLeft:Float,
	extendRight:Float,
	layers:Array<CharLayerDef>
};

typedef TalkCharacterDef = {
	id:String,
	name:String,
	variants:Map<String, CharVariantDef>
};

typedef StageMainlineMeta = {
	id:String,
	name:String,
	areaId:String,
	chapterId:String,
	dayNumber:Int,
	stageType:String,
	requiredUnlocks:Array<String>,
	startTalk:String,
	endTalk:String,
	mapTalk:String,
	clearPickupModel:String,
	clearPickupContent:String,
	clearNote:String,
	spawns:Array<String>,
	flags:Int
};

/**
 * 1:1 XML Parser for MVZ2 Mainline Dialogue (metas/talks/*.xml),
 * Character Portraits & Layered Variants (metas/talkcharacters.xml),
 * and Stage Mainline Progression Metadata (metas/stages.xml).
 */
class TalkDatabase {
	public final groups:Map<String, TalkGroup> = new Map();
	public final characters:Map<String, TalkCharacterDef> = new Map();
	public final stages:Map<String, StageMainlineMeta> = new Map();
	public final stageOrder:Array<String> = [];

	public function new() {}

	public function loadAll(readText:String->String):Void {
		// 1. Parse talkcharacters.xml (with full parent variant inheritance!)
		loadCharacters(readText("metas/talkcharacters.xml"));

		// 2. Parse ALL 8 chapter talk XMLs!
		var talkFiles = [
			"metas/talks/prologue.xml",
			"metas/talks/halloween.xml",
			"metas/talks/dream.xml",
			"metas/talks/castle.xml",
			"metas/talks/mausoleum.xml",
			"metas/talks/ship.xml",
			"metas/talks/palace.xml",
			"metas/talks/mountain.xml"
		];
		for (tf in talkFiles) {
			try {
				loadTalkXml(readText(tf));
			} catch (_:Dynamic) {}
		}

		// 3. Parse stages.xml mainline metadata (talks, clear rewards, spawns, flags)
		loadStagesMeta(readText("metas/stages.xml"));
	}

	function loadCharacters(xmlStr:String):Void {
		var root = Xml.parse(xmlStr).firstElement();
		for (chEl in root.elementsNamed("character")) {
			var cid = "mvz2:" + chEl.get("id");
			var cname = chEl.get("name");
			if (cname == null) cname = chEl.get("id");

			var rawVariants:Array<{id:String, parent:Null<String>, el:Xml}> = [];
			for (vEl in chEl.elementsNamed("variant")) {
				rawVariants.push({
					id: normalizeId(vEl.get("id")),
					parent: vEl.get("parent") != null ? normalizeId(vEl.get("parent")) : null,
					el: vEl
				});
			}

			var vMap:Map<String, CharVariantDef> = new Map();
			// Resolve parent inheritance cleanly in order
			for (rv in rawVariants) {
				var base = rv.parent != null ? vMap.get(rv.parent) : null;
				var w = rv.el.get("width") != null ? Std.parseFloat(rv.el.get("width")) : (base != null ? base.width : 500.0);
				var h = rv.el.get("height") != null ? Std.parseFloat(rv.el.get("height")) : (base != null ? base.height : 1000.0);
				var px = rv.el.get("pivotX") != null ? Std.parseFloat(rv.el.get("pivotX")) : (base != null ? base.pivotX : 0.5);
				var py = rv.el.get("pivotY") != null ? Std.parseFloat(rv.el.get("pivotY")) : (base != null ? base.pivotY : 0.5);
				var exL = rv.el.get("extendLeft") != null ? Std.parseFloat(rv.el.get("extendLeft")) : (base != null ? base.extendLeft : 0.0);
				var exR = rv.el.get("extendRight") != null ? Std.parseFloat(rv.el.get("extendRight")) : (base != null ? base.extendRight : 0.0);
				var layers:Array<CharLayerDef> = base != null ? base.layers.copy() : [];

				for (lEl in rv.el.elementsNamed("layer")) {
					var sprAttr = lEl.get("sprite");
					if (sprAttr == null) continue;
					var parsed = parseCharSpriteRef(sprAttr);
					var lx = lEl.get("positionX") != null ? Std.parseFloat(lEl.get("positionX")) : 0.0;
					var ly = lEl.get("positionY") != null ? Std.parseFloat(lEl.get("positionY")) : 0.0;
					layers.push({sprite: parsed.sheet, sliceIndex: parsed.index, x: lx, y: ly});
				}
				vMap.set(rv.id, {id: rv.id, width: w, height: h, pivotX: px, pivotY: py, extendLeft: exL, extendRight: exR, layers: layers});
			}
			characters.set(cid, {id: cid, name: cname, variants: vMap});
		}
	}

	static function parseCharSpriteRef(raw:String):{sheet:String, index:Int} {
		// e.g. "mvz2:characters/orant[0]" or "mvz2:characters/crazy_villager"
		var s = raw;
		var slash = s.lastIndexOf("/");
		if (slash >= 0) s = s.substr(slash + 1);
		var br = s.indexOf("[");
		if (br >= 0) {
			var sheet = s.substr(0, br);
			var endBr = s.indexOf("]", br);
			var idx = Std.parseInt(s.substr(br + 1, endBr - br - 1));
			return {sheet: sheet, index: idx != null ? idx : 0};
		}
		return {sheet: s, index: -1};
	}

	function loadTalkXml(xmlStr:String):Void {
		var root = Xml.parse(xmlStr).firstElement();
		for (gEl in root.elementsNamed("group")) {
			var gid = "mvz2:" + gEl.get("id");
			var archName = gid;
			for (aEl in gEl.elementsNamed("archive")) {
				if (aEl.get("name") != null) archName = aEl.get("name");
			}
			var sections:Array<TalkSection> = [];
			var secIdx = 0;
			for (sEl in gEl.elementsNamed("section")) {
				var desc = "";
				var chars:Array<TalkCharSlot> = [];
				var sents:Array<TalkSentence> = [];
				var skipScripts:Array<String> = [];

				for (child in sEl.elements()) {
					switch (child.nodeName) {
						case "text":
							desc = getTextContent(child);
						case "onSkip":
							for (sc in child.elementsNamed("script")) skipScripts.push(StringTools.trim(getTextContent(sc)));
						case "characters":
							for (ce in child.elementsNamed("character")) {
								chars.push({
									id: normalizeId(ce.get("id")),
									side: ce.get("side") != null ? ce.get("side") : "left",
									variant: ce.get("variant") != null ? normalizeId(ce.get("variant")) : "mvz2:normal"
								});
							}
						case "sentences":
							for (se in child.elementsNamed("sentence")) {
								var spk = se.get("speaker") != null ? normalizeId(se.get("speaker")) : "";
								var spkName = se.get("speakerName");
								if (spkName == null) {
									var cdef = characters.get(spk);
									spkName = cdef != null ? cdef.name : "";
								}
								var variant = se.get("variant") != null ? normalizeId(se.get("variant")) : "";
								var snds:Array<String> = [];
								var sndAttr = se.get("sounds");
								if (sndAttr != null && sndAttr.length > 0) {
									for (part in sndAttr.split(";")) {
										var tr = StringTools.trim(part);
										if (tr.length > 0) {
											var colon = tr.indexOf(":");
											snds.push(colon >= 0 ? tr.substr(colon + 1) : tr);
										}
									}
								}
								var txt = "";
								var onStart:Array<String> = [];
								var onClick:Array<String> = [];
								for (sub in se.elements()) {
									switch (sub.nodeName) {
										case "text": txt = StringTools.trim(getTextContent(sub));
										case "onStart":
											for (sc in sub.elementsNamed("script")) onStart.push(StringTools.trim(getTextContent(sc)));
										case "onClick":
											for (sc in sub.elementsNamed("script")) onClick.push(StringTools.trim(getTextContent(sc)));
										default:
									}
								}
								sents.push({
									speaker: spk,
									speakerName: spkName,
									variant: variant,
									text: txt,
									sounds: snds,
									onStartScripts: onStart,
									onClickScripts: onClick
								});
							}
						default:
					}
				}
				sections.push({
					index: secIdx++,
					description: desc,
					characters: chars,
					sentences: sents,
					onSkipScripts: skipScripts
				});
			}
			groups.set(gid, {id: gid, archiveName: archName, sections: sections});
		}
	}

	function loadStagesMeta(xmlStr:String):Void {
		var root = Xml.parse(xmlStr).firstElement();
		var stagesNode:Null<Xml> = null;
		for (el in root.elements()) {
			if (el.nodeName == "stages") {
				stagesNode = el;
				break;
			}
		}
		if (stagesNode == null) stagesNode = root;

		for (sEl in stagesNode.elementsNamed("stage")) {
			var rawId = sEl.get("id");
			if (rawId == null) continue;
			var fullId = "mvz2:" + rawId;
			var name = sEl.get("name") != null ? sEl.get("name") : rawId;
			var dayNum = sEl.get("dayNumber") != null ? Std.parseInt(sEl.get("dayNumber")) : 0;
			var stype = sEl.get("type") != null ? sEl.get("type") : "";

			var chapterId = inferChapter(rawId);
			var areaId = switch (chapterId) {
				case "prologue": "mvz2:day";
				case "halloween": "mvz2:halloween";
				case "dream": "mvz2:dream";
				case "castle": "mvz2:castle";
				case "mausoleum": "mvz2:mausoleum";
				case "ship": "mvz2:ship";
				case "palace": "mvz2:palace";
				case "mountain": "mvz2:mountain";
				default: "mvz2:day";
			};

			var startTalk = "";
			var endTalk = "";
			var mapTalk = "";
			var clearModel = "";
			var clearContent = "";
			var clearNote = "";
			var spawns:Array<String> = [];
			var flags = 1;
			var requiredUnlocks = [];

			for (child in sEl.elements()) {
				switch (child.nodeName) {
					case "unlock":
						for (condition in child.elementsNamed("condition")) {
							var required = condition.get("required");
							if (required != null) requiredUnlocks.push(required);
						}
					case "talks":
						for (tEl in child.elementsNamed("talk")) {
							var tt = tEl.get("type");
							var tv = tEl.get("value");
							if (tv == null) continue;
							if (tt == "start" && startTalk == "") startTalk = normalizeId(tv);
							else if (tt == "end" && endTalk == "") endTalk = normalizeId(tv);
							else if (tt == "map" && mapTalk == "") mapTalk = normalizeId(tv);
						}
					case "clear":
						if (child.get("pickupModel") != null) clearModel = child.get("pickupModel");
						if (child.get("pickupContentID") != null) clearContent = normalizeId(child.get("pickupContentID"));
						if (child.get("note") != null) clearNote = normalizeId(child.get("note"));
					case "spawns":
						if (child.get("flags") != null) {
							var fv = Std.parseInt(child.get("flags"));
							if (fv != null && fv > 0) flags = fv;
						}
						for (spEl in child.elementsNamed("spawn")) {
							var sid = spEl.get("id");
							if (sid != null) spawns.push(normalizeId(sid));
						}
					default:
				}
			}

			stages.set(fullId, {
				id: fullId,
				name: name,
				areaId: areaId,
				chapterId: chapterId,
				dayNumber: dayNum != null ? dayNum : 0,
				stageType: stype,
				requiredUnlocks: requiredUnlocks,
				startTalk: startTalk,
				endTalk: endTalk,
				mapTalk: mapTalk,
				clearPickupModel: clearModel,
				clearPickupContent: clearContent,
				clearNote: clearNote,
				spawns: spawns,
				flags: flags
			});
			stageOrder.push(fullId);
		}
	}

	static function inferChapter(rawId:String):String {
		if (rawId == "prologue" || rawId == "tutorial") return "prologue";
		var us = rawId.indexOf("_");
		return us > 0 ? rawId.substr(0, us) : rawId;
	}

	static function normalizeId(s:Null<String>):String {
		if (s == null || s.length == 0) return "";
		return s.indexOf(":") >= 0 ? s : "mvz2:" + s;
	}

	static function getTextContent(el:Xml):String {
		var buf = new StringBuf();
		for (c in el) {
			if (c.nodeType == Xml.PCData || c.nodeType == Xml.CData) {
				buf.add(c.nodeValue);
			}
		}
		return buf.toString();
	}

	public function getCharacterName(id:String):String {
		var c = characters.get(normalizeId(id));
		return c != null ? c.name : "";
	}

	public function getGroup(id:String):Null<TalkGroup> {
		return groups.get(normalizeId(id));
	}

	public function getStage(id:String):Null<StageMainlineMeta> {
		return stages.get(normalizeId(id));
	}
}
