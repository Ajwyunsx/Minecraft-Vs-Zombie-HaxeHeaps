package mvz2.data;

import pvzengine.base.NamespaceID;
import pvzengine.base.PropertyMap;
import pvzengine.level.Armor.ArmorDefinition;
import pvzengine.level.EntityDefinition;
import pvzengine.level.LevelEngine;
import pvzengine.level.StageDefinition;
import pvzengine.tools.Vec3;

typedef TemplateData = {
	name:String,
	parentName:Null<String>,
	entityType:Int,
	props:PropertyMap,
	behaviours:Array<NamespaceID>
};

/**
 * Parses MVZ2's real XML metadata files directly:
 *   - res/metas/areas.xml
 *   - res/metas/stages.xml
 *   - res/metas/entities.xml (including full <templates> inheritance)
 *   - res/metas/armors.xml
 *   - res/metas/spawns.xml
 */
class MetaLoader {
	public static function loadAll(engine:LevelEngine, readText:String->String):Void {
		loadArmors(engine, readText("metas/armors.xml"));
		loadEntities(engine, readText("metas/entities.xml"));
		loadSpawns(engine, readText("metas/spawns.xml"));
		loadAreas(engine, readText("metas/areas.xml"));
		loadStages(engine, readText("metas/stages.xml"));
	}

	static function parsePropertiesNode(node:Xml, target:PropertyMap):Void {
		for (el in node.elements()) {
			var name = el.get("name");
			if (name == null) continue;
			switch (el.nodeName) {
				case "float":
					var v = Std.parseFloat(el.get("value"));
					if (!Math.isNaN(v)) target.set(name, v);
				case "int", "integer":
					var v = Std.parseInt(el.get("value"));
					if (v != null) target.set(name, v);
				case "bool":
					target.set(name, el.get("value") == "true");
				case "string":
					target.set(name, el.get("value"));
				case "id":
					target.set(name, NamespaceID.parse(el.get("value")));
				case "idArray":
					var raw = el.get("value");
					var arr:Array<NamespaceID> = [];
					if (raw != null) {
						for (tok in raw.split(" ")) {
							var t = StringTools.trim(tok);
							if (t.length > 0) arr.push(NamespaceID.parse(t));
						}
					}
					target.set(name, arr);
				case "vector3":
					var x = Std.parseFloat(el.get("x"));
					var y = Std.parseFloat(el.get("y"));
					var z = Std.parseFloat(el.get("z"));
					target.set(name, new Vec3(Math.isNaN(x) ? 0 : x, Math.isNaN(y) ? 0 : y, Math.isNaN(z) ? 0 : z));
				case "color":
					target.set(name, el.get("value"));
				default:
			}
		}
	}

	static function parseBehavioursNode(node:Xml, list:Array<NamespaceID>):Void {
		for (el in node.elementsNamed("behaviour")) {
			var idStr = el.get("id");
			if (idStr == null) continue;
			var op = el.get("operator");
			var nid = NamespaceID.parse(idStr);
			if (op == "remove") {
				var idx = -1;
				for (i in 0...list.length) {
					if (list[i].equals(nid)) {
						idx = i;
						break;
					}
				}
				if (idx >= 0) list.splice(idx, 1);
			} else {
				var exists = false;
				for (b in list) if (b.equals(nid)) { exists = true; break; }
				if (!exists) list.push(nid);
			}
		}
	}

	public static function loadArmors(engine:LevelEngine, xmlText:String):Void {
		var root = Xml.parse(xmlText).firstElement();
		var entries = root.elementsNamed("entries").next();
		if (entries == null) return;
		for (entry in entries.elementsNamed("entry")) {
			var id = entry.get("id");
			if (id == null) continue;
			var typeStr = entry.get("type");
			var def = new ArmorDefinition(NamespaceID.parse(id), NamespaceID.parse(typeStr != null ? typeStr : "mvz2:helmet"));
			var propsNode = entry.elementsNamed("props").next();
			if (propsNode != null) parsePropertiesNode(propsNode, def.properties);
			engine.registerArmorDef(def);
		}
	}

	public static function loadEntities(engine:LevelEngine, xmlText:String):Void {
		var root = Xml.parse(xmlText).firstElement();
		var templates:Map<String, TemplateData> = new Map();

		// 1. Parse raw templates
		var templatesNode = root.elementsNamed("templates").next();
		if (templatesNode != null) {
			for (tpl in templatesNode.elements()) {
				var tName = tpl.nodeName;
				var parentName = tpl.get("parent");
				var typeAttr = tpl.get("type");
				var etype = typeAttr != null ? Std.parseInt(typeAttr) : 0;
				var pmap = new PropertyMap();
				var behs:Array<NamespaceID> = [];

				var pNode = tpl.elementsNamed("properties").next();
				if (pNode != null) parsePropertiesNode(pNode, pmap);
				var bNode = tpl.elementsNamed("behaviours").next();
				if (bNode != null) parseBehavioursNode(bNode, behs);

				templates.set(tName, {
					name: tName,
					parentName: parentName,
					entityType: etype != null ? etype : 0,
					props: pmap,
					behaviours: behs
				});
			}
		}

		// Helper to resolve full inherited template properties/behaviours/type
		function resolveTemplate(tName:Null<String>, outProps:PropertyMap, outBehs:Array<NamespaceID>):Int {
			if (tName == null) return 0;
			var chain:Array<TemplateData> = [];
			var cur:Null<String> = tName;
			var guard = 0;
			while (cur != null && guard < 16) {
				var td = templates.get(cur);
				if (td == null) break;
				chain.push(td);
				cur = td.parentName;
				guard++;
			}
			chain.reverse();
			var resolvedType = 0;
			for (td in chain) {
				if (td.entityType != 0) resolvedType = td.entityType;
				outProps.copyFrom(td.props);
				for (b in td.behaviours) {
					var exists = false;
					for (x in outBehs) if (x.equals(b)) { exists = true; break; }
					if (!exists) outBehs.push(b);
				}
			}
			return resolvedType;
		}

		// 2. Parse <entries>
		var entriesNode = root.elementsNamed("entries").next();
		if (entriesNode == null) return;
		for (el in entriesNode.elementsNamed("entity")) {
			var id = el.get("id");
			if (id == null) continue;
			var tplName = el.get("template");
			var typeAttr = el.get("type");

			var props = new PropertyMap();
			var behs:Array<NamespaceID> = [];
			var etype = resolveTemplate(tplName, props, behs);
			if (typeAttr != null) {
				var parsed = Std.parseInt(typeAttr);
				if (parsed != null) etype = parsed;
			}

			var pNode = el.elementsNamed("properties").next();
			if (pNode != null) parsePropertiesNode(pNode, props);
			var bNode = el.elementsNamed("behaviours").next();
			if (bNode != null) parseBehavioursNode(bNode, behs);

			var def = new EntityDefinition(NamespaceID.parse(id), etype);
			def.properties.copyFrom(props);
			for (b in behs) def.behaviourIds.push(b);
			var nameAttr = el.get("name");
			if (nameAttr != null) def.displayName = nameAttr;
			var tipAttr = el.get("tooltip");
			if (tipAttr != null) def.tooltip = tipAttr;
			engine.registerEntityDef(def);
		}
	}

	public static function loadSpawns(engine:LevelEngine, xmlText:String):Void {
		var root = Xml.parse(xmlText).firstElement();
		for (el in root.elementsNamed("entry")) {
			var id = el.get("id");
			if (id == null) continue;
			var entNode = el.elementsNamed("entity").next();
			if (entNode == null) continue;
			var entId = entNode.get("id");
			if (entId == null) continue;

			var def = new SpawnEntryDefinition(NamespaceID.parse(id), NamespaceID.parse(entId));
			var spawnNode = el.elementsNamed("spawn").next();
			if (spawnNode != null) {
				var lv = Std.parseInt(spawnNode.get("level"));
				if (lv != null) def.spawnLevel = lv;
				var mw = Std.parseInt(spawnNode.get("minWave"));
				if (mw != null) def.minWave = mw;
			}
			var weightNode = el.elementsNamed("weight").next();
			if (weightNode != null) {
				var wb = Std.parseFloat(weightNode.get("base"));
				if (!Math.isNaN(wb)) def.weightBase = wb;
			}
			engine.spawnDefs.set(def.id.full, def);
		}
	}

	public static function loadAreas(engine:LevelEngine, xmlText:String):Void {
		var root = Xml.parse(xmlText).firstElement();
		for (el in root.elementsNamed("area")) {
			var id = el.get("id");
			if (id == null) continue;
			var area = new AreaDefinition(NamespaceID.parse(id));
			var music = el.get("music");
			if (music != null) area.music = NamespaceID.parse(music).path;
			var cart = el.get("cart");
			if (cart != null) area.cartId = NamespaceID.parse(cart);
			var tags = el.get("tags");
			if (tags != null) {
				for (t in tags.split(" ")) if (t.length > 0) area.tags.push(t);
			}
			var posNode = el.elementsNamed("positions").next();
			if (posNode != null) {
				var ex = Std.parseFloat(posNode.get("enemySpawnX"));
				if (!Math.isNaN(ex)) area.enemySpawnX = ex;
				var dz = Std.parseFloat(posNode.get("doorZ"));
				if (!Math.isNaN(dz)) area.doorZ = dz;
			}
			var gridsNode = el.elementsNamed("grids").next();
			if (gridsNode != null) {
				var w = Std.parseFloat(gridsNode.get("width"));
				var h = Std.parseFloat(gridsNode.get("height"));
				var lx = Std.parseFloat(gridsNode.get("leftX"));
				var bz = Std.parseFloat(gridsNode.get("bottomZ"));
				var lanes = Std.parseInt(gridsNode.get("lanes"));
				var cols = Std.parseInt(gridsNode.get("columns"));
				if (!Math.isNaN(w)) area.gridWidth = w;
				if (!Math.isNaN(h)) area.gridHeight = h;
				if (!Math.isNaN(lx)) area.leftX = lx;
				if (!Math.isNaN(bz)) area.bottomZ = bz;
				if (lanes != null) area.lanes = lanes;
				if (cols != null) area.columns = cols;
				for (g in gridsNode.elementsNamed("grid")) {
					var gid = g.get("id");
					area.gridTerrains.push(NamespaceID.parse(gid != null ? gid : "mvz2:grass"));
				}
			}
			engine.areaDefs.set(area.id.full, area);
		}
	}

	public static function loadStages(engine:LevelEngine, xmlText:String):Void {
		var root = Xml.parse(xmlText).firstElement();
		for (el in root.elementsNamed("stage")) {
			var id = el.get("id");
			if (id == null) continue;
			var name = el.get("name");
			var areaId = NamespaceID.parse(id == "prologue" ? "mvz2:day" : "mvz2:halloween");
			var stage = new StageDefinition(NamespaceID.parse(id), name != null ? name : id, areaId);
			stage.needBlueprints = el.get("needBlueprints") != "false";
			for (pool in el.elementsNamed("conveyor")) {
				for (entry in pool.elementsNamed("entry")) {
					if (entry.get("id") == null) continue;
					stage.conveyorPool.push({
						id: NamespaceID.parse(entry.get("id")).full,
						count: entry.exists("count") ? Std.parseInt(entry.get("count")) : 1,
						minCount: entry.exists("minCount") ? Std.parseInt(entry.get("minCount")) : 1
					});
				}
			}

			var startE = el.get("startEnergy");
			if (startE != null) {
				var parsed = Std.parseInt(startE);
				if (parsed != null) stage.startEnergy = parsed;
			}

			var spawnsNode = el.elementsNamed("spawns").next();
			if (spawnsNode != null) {
				var fl = Std.parseInt(spawnsNode.get("flags"));
				if (fl != null) stage.flags = fl;
				for (s in spawnsNode.elementsNamed("spawn")) {
					var sid = s.get("id");
					if (sid != null) stage.spawnIds.push(NamespaceID.parse(sid));
				}
			}

			var timeNode = el.elementsNamed("time").next();
			if (timeNode != null) {
				var fw = Std.parseInt(timeNode.get("firstWave"));
				if (fw != null) stage.firstWaveSeconds = fw;
			}
			engine.stageDefs.set(stage.id.full, stage);
		}
	}
}
