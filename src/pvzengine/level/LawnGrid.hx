package pvzengine.level;

import pvzengine.base.NamespaceID;

/**
 * Haxe port of PVZEngine.Grids.LawnGrid.
 * Supports multi-layer placement (carrier, main, protector, upgrade, extraLayers)
 * and per-tile terrain metadata (grass, water, wood, wood_slope, stone, stone_slab, air).
 */
class LawnGrid {
	public static inline final LAYER_CARRIER:String = "mvz2:carrier";
	public static inline final LAYER_MAIN:String = "mvz2:main";
	public static inline final LAYER_PROTECTOR:String = "mvz2:protector";
	public static inline final LAYER_UPGRADE:String = "mvz2:upgrade";
	public static inline final LAYER_TOOL:String = "mvz2:tool";

	public final level:LevelEngine;
	public final column:Int;
	public final lane:Int;
	public final terrainId:NamespaceID;
	public final layers:Map<String, Entity> = new Map();
	public final extraLayers:Map<String, Entity> = new Map();

	// Terrain metadata
	public var tileType:String;
	public var elevation:Float = 0.0;
	public var isWater:Bool = false;
	public var isVoid:Bool = false;

	// Multi-layer property accessors (contraption is 100% backwards-compatible alias for main slot)
	public var contraption(get, set):Null<Entity>;
	public var carrier(get, set):Null<Entity>;
	public var main(get, set):Null<Entity>;
	public var protector(get, set):Null<Entity>;
	public var upgrade(get, set):Null<Entity>;

	public function new(level:LevelEngine, column:Int, lane:Int, terrainId:NamespaceID) {
		this.level = level;
		this.column = column;
		this.lane = lane;
		this.terrainId = terrainId;
		this.tileType = terrainId != null ? terrainId.path : "grass";
		this.isWater = (tileType == "water");
		this.isVoid = (tileType == "air" || tileType == "void");
	}

	public static function normalizeLayer(layer:String):String {
		if (layer == null || layer.length == 0) return LAYER_MAIN;
		return switch (layer) {
			case "main", "mvz2:main": LAYER_MAIN;
			case "carrier", "mvz2:carrier": LAYER_CARRIER;
			case "protector", "mvz2:protector": LAYER_PROTECTOR;
			case "upgrade", "mvz2:upgrade": LAYER_UPGRADE;
			case "tool", "mvz2:tool": LAYER_TOOL;
			default: layer.indexOf(":") >= 0 ? layer : 'mvz2:$layer';
		};
	}

	inline function get_contraption():Null<Entity> return getEntity(LAYER_MAIN);

	function set_contraption(e:Null<Entity>):Null<Entity> {
		setLayerEntity(LAYER_MAIN, e);
		return e;
	}

	inline function get_main():Null<Entity> return getEntity(LAYER_MAIN);

	function set_main(e:Null<Entity>):Null<Entity> {
		setLayerEntity(LAYER_MAIN, e);
		return e;
	}

	inline function get_carrier():Null<Entity> return getEntity(LAYER_CARRIER);

	function set_carrier(e:Null<Entity>):Null<Entity> {
		setLayerEntity(LAYER_CARRIER, e);
		return e;
	}

	inline function get_protector():Null<Entity> return getEntity(LAYER_PROTECTOR);

	function set_protector(e:Null<Entity>):Null<Entity> {
		setLayerEntity(LAYER_PROTECTOR, e);
		return e;
	}

	inline function get_upgrade():Null<Entity> return getEntity(LAYER_UPGRADE);

	function set_upgrade(e:Null<Entity>):Null<Entity> {
		setLayerEntity(LAYER_UPGRADE, e);
		return e;
	}

	public function getEntity(layer:String = "mvz2:main"):Null<Entity> {
		var key = normalizeLayer(layer);
		var e = layers.get(key);
		if (e == null) e = extraLayers.get(key);
		if (e != null && (e.removed || e.isDead)) {
			layers.remove(key);
			extraLayers.remove(key);
			return null;
		}
		return e;
	}

	public function getMainEntity():Null<Entity> {
		return getEntity(LAYER_MAIN);
	}

	public function getTopContraption():Null<Entity> {
		var p = getEntity(LAYER_PROTECTOR);
		if (p != null) return p;
		var m = getEntity(LAYER_MAIN);
		if (m != null) return m;
		var c = getEntity(LAYER_CARRIER);
		if (c != null) return c;
		return getEntity(LAYER_UPGRADE);
	}

	public function setLayerEntity(layer:String, entity:Null<Entity>):Void {
		var key = normalizeLayer(layer);
		if (entity == null) {
			layers.remove(key);
			extraLayers.remove(key);
		} else {
			layers.set(key, entity);
			if (key != LAYER_MAIN) extraLayers.set(key, entity);
			entity.occupiedGrid = this;
		}
	}

	/**
	 * Checks terrain + layer rules for placing an entity on this grid tile.
	 * Supports carrier (Lily Pad / Gravity Pad / Elastic Cloud), protector (Stone Shield),
	 * upgrades (placed over matching base contraption), aquatic, and air/void tiles.
	 */
	public function canPlaceOnLayer(
		layer:String,
		isAquatic:Bool = false,
		isCarrier:Bool = false,
		isProtector:Bool = false,
		isUpgrade:Bool = false,
		?upgradeBaseId:String
	):Bool {
		var key = normalizeLayer(layer);

		// 1. Upgrade placement: requires matching base contraption already on grid
		if (isUpgrade || key == LAYER_UPGRADE) {
			var target = getEntity(LAYER_MAIN);
			if (target == null) target = getEntity(LAYER_CARRIER);
			if (target == null) return false;
			if (upgradeBaseId != null && upgradeBaseId.length > 0) {
				var normBase = upgradeBaseId.indexOf(":") >= 0 ? upgradeBaseId : 'mvz2:$upgradeBaseId';
				var mainEnt = getEntity(LAYER_MAIN);
				var carEnt = getEntity(LAYER_CARRIER);
				var matchesMain = mainEnt != null && mainEnt.definition.id.full == normBase;
				var matchesCarrier = carEnt != null && carEnt.definition.id.full == normBase;
				if (!matchesMain && !matchesCarrier) return false;
			}
			return true;
		}

		// 2. Carrier layer (Lily Pad on water, Elastic Cloud / Gravity Pad on air or land)
		if (isCarrier || key == LAYER_CARRIER) {
			if (getEntity(LAYER_CARRIER) != null) return false;
			if (isAquatic) return isWater;
			if (isWater) return false;
			return true; // Solid tiles or air/void for suspension/pad carriers
		}

		// 3. Protector layer (e.g. Stone Shield wraps around main contraption)
		if (isProtector || key == LAYER_PROTECTOR) {
			if (getEntity(LAYER_PROTECTOR) != null) return false;
			if (isWater) return isAquatic || getEntity(LAYER_CARRIER) != null;
			if (isVoid) return getEntity(LAYER_CARRIER) != null;
			return true;
		}

		// 4. Main & custom extra layers
		if (getEntity(key) != null) return false;
		if (isWater) {
			return isAquatic || getEntity(LAYER_CARRIER) != null;
		}
		if (isVoid) {
			return getEntity(LAYER_CARRIER) != null;
		}
		// Solid ground (grass, wood, wood_slope, stone, stone_slab)
		if (isAquatic) return false;
		return true;
	}

	public function canPlace(def:EntityDefinition):Bool {
		if (def == null) return false;

		var placementId = def.properties.getID("mvz2:placement");
		var placement = placementId != null ? placementId.path : "normal";
		var upgradeFrom = def.properties.getID("mvz2:upgradeFrom");
		var gridLayers = def.properties.getIDArray("mvz2:gridLayers");

		// Upgrade contraptions (infectenser, force_pad, golden_dropper, skyward_beacon, prismatic_pylon, etc.)
		if (upgradeFrom != null || placement == "upgrade" || placement == "force_pad" || placement == "cattail" || placement == "brick_cannon") {
			var baseId = upgradeFrom != null ? upgradeFrom.full : "";
			return canPlaceOnLayer(LAYER_UPGRADE, false, false, false, true, baseId);
		}

		// Tool/special instant placements (dream_silk, devourer, cooling_cell, any)
		if (placement == "any") {
			return getEntity(LAYER_MAIN) == null;
		}
		if (placement == "dream_silk" || placement == "cooling_cell") {
			return getEntity(LAYER_MAIN) != null || getEntity(LAYER_CARRIER) != null;
		}
		if (placement == "devourer") {
			var mainEnt = getEntity(LAYER_MAIN);
			return mainEnt != null && mainEnt.type == EntityTypes.OBSTACLE;
		}

		var isAquatic = (placement == "aquatic");
		var isAmphibious = (placement == "amphibious");
		var isSuspension = (placement == "suspension");
		var isPad = (placement == "pad");
		var isBuried = (placement == "buried");

		// Buried contraptions (MineTNT, Necrotombstone) only on diggable non-water, non-void tiles (not air/water unless carrier)
		if (isBuried) {
			if (isWater || isVoid) return false;
			return getEntity(LAYER_MAIN) == null;
		}

		// Suspension (Elastic Cloud, Lightning Orb) can go on air/void as well as solid tiles
		if (isSuspension) {
			var wantsCarrier = false;
			for (gl in gridLayers) if (gl.full == LAYER_CARRIER) wantsCarrier = true;
			if (wantsCarrier) return getEntity(LAYER_CARRIER) == null && !isWater;
			return getEntity(LAYER_MAIN) == null && !isWater;
		}

		// Amphibious contraptions (Autotrap, Giant Stone/Ice/Magma, Time Bomb) work on BOTH solid land and water
		if (isAmphibious) {
			if (isVoid && getEntity(LAYER_CARRIER) == null) return false;
			return getEntity(LAYER_MAIN) == null;
		}

		// Pad contraptions (Gravity Pad, Spike Block) can occupy carrier layer on solid/air or main
		if (isPad) {
			if (isWater && getEntity(LAYER_CARRIER) == null) return false;
			var targetLayer = gridLayers.length > 0 ? gridLayers[0].full : LAYER_CARRIER;
			return getEntity(targetLayer) == null;
		}

		// Multi-layer check from mvz2:gridLayers
		if (gridLayers.length == 0) {
			return canPlaceOnLayer(LAYER_MAIN, isAquatic, false, false, false);
		}

		// Check all declared layers are free and terrain-compatible
		for (gl in gridLayers) {
			var key = normalizeLayer(gl.full);
			var isCar = (key == LAYER_CARRIER);
			var isProt = (key == LAYER_PROTECTOR);
			if (!canPlaceOnLayer(key, isAquatic, isCar, isProt, false)) {
				// Allow carrier+main combo (e.g. Lily Pad on water, Elastic Cloud on air) if terrain accepts carrier
				if (key == LAYER_MAIN && gridLayers.length > 1) {
					var hasCarInDef = false;
					for (g2 in gridLayers) if (normalizeLayer(g2.full) == LAYER_CARRIER) hasCarInDef = true;
					if (hasCarInDef && getEntity(LAYER_MAIN) == null && (isAquatic ? isWater : !isWater)) {
						continue;
					}
				}
				return false;
			}
		}
		return true;
	}

	public function setEntity(entity:Entity):Void {
		var gridLayers = entity.properties.getIDArray("mvz2:gridLayers");
		if (gridLayers.length == 0) {
			var key = normalizeLayer(entity.layer);
			layers.set(key, entity);
			if (key != LAYER_MAIN) extraLayers.set(key, entity);
		} else {
			for (gl in gridLayers) {
				var key = normalizeLayer(gl.full);
				layers.set(key, entity);
				if (key != LAYER_MAIN) extraLayers.set(key, entity);
			}
		}
		entity.occupiedGrid = this;
	}

	public function clearEntity(entity:Entity):Void {
		var toRemove:Array<String> = [];
		for (k => v in layers) {
			if (v == entity) toRemove.push(k);
		}
		for (k in toRemove) layers.remove(k);

		var extraRemove:Array<String> = [];
		for (k => v in extraLayers) {
			if (v == entity) extraRemove.push(k);
		}
		for (k in extraRemove) extraLayers.remove(k);
	}
}
