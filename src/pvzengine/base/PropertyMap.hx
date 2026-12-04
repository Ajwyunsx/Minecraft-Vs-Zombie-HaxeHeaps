package pvzengine.base;

import pvzengine.tools.Vec3;

/**
 * Haxe port of PVZEngine.Properties.PropertyDictionary with fallback chain & modifier support.
 */
class PropertyMap {
	final data:Map<String, Dynamic> = new Map();
	public var fallback:Null<PropertyMap>;

	public function new(?fallback:PropertyMap) {
		this.fallback = fallback;
	}

	public function set(key:String, value:Dynamic):Void {
		if (value == null) {
			data.remove(key);
		} else {
			data.set(key, value);
		}
	}

	public function hasOwn(key:String):Bool {
		return data.exists(key);
	}

	public function getRaw(key:String):Dynamic {
		if (data.exists(key)) return data.get(key);
		if (fallback != null) return fallback.getRaw(key);
		return null;
	}

	public function getFloat(key:String, def:Float = 0.0, ?modifiers:Array<PropertyModifier>):Float {
		var raw:Dynamic = getRaw(key);
		var baseVal:Float = raw != null ? cast raw : def;
		if (modifiers == null || modifiers.length == 0) return baseVal;
		var addSum = 0.0;
		var mulProd = 1.0;
		var hasSet = false;
		var setVal = baseVal;
		for (m in modifiers) {
			if (m.propertyKey != key) continue;
			switch (m.op) {
				case Add: addSum += (cast m.value : Float);
				case Multiply: mulProd *= (cast m.value : Float);
				case Set:
					hasSet = true;
					setVal = (cast m.value : Float);
			}
		}
		return hasSet ? setVal : (baseVal + addSum) * mulProd;
	}

	public function getInt(key:String, def:Int = 0, ?modifiers:Array<PropertyModifier>):Int {
		var raw:Dynamic = getRaw(key);
		var baseVal:Int = raw != null ? Std.int(raw) : def;
		if (modifiers == null || modifiers.length == 0) return baseVal;
		return Std.int(Math.round(getFloat(key, baseVal, modifiers)));
	}

	public function getBool(key:String, def:Bool = false, ?modifiers:Array<PropertyModifier>):Bool {
		var raw:Dynamic = getRaw(key);
		var baseVal:Bool = raw != null ? (raw == true) : def;
		if (modifiers != null) {
			for (m in modifiers) {
				if (m.propertyKey == key && m.op == Set) {
					baseVal = (m.value == true);
				}
			}
		}
		return baseVal;
	}

	public function getString(key:String, def:String = ""):String {
		var raw:Dynamic = getRaw(key);
		return raw != null ? Std.string(raw) : def;
	}

	public function getID(key:String):Null<NamespaceID> {
		var raw:Dynamic = getRaw(key);
		if (raw == null) return null;
		if (Std.isOfType(raw, NamespaceID)) return cast raw;
		return NamespaceID.tryParse(Std.string(raw));
	}

	public function getIDArray(key:String):Array<NamespaceID> {
		var raw:Dynamic = getRaw(key);
		if (raw == null) return [];
		return cast raw;
	}

	public function getVec3(key:String, ?def:Vec3):Vec3 {
		var raw:Dynamic = getRaw(key);
		if (raw != null && Std.isOfType(raw, Vec3)) {
			return (cast raw : Vec3).clone();
		}
		return def != null ? def.clone() : new Vec3(0, 0, 0);
	}

	public function copyFrom(other:PropertyMap):Void {
		for (k => v in other.data) {
			if (Std.isOfType(v, Vec3)) {
				data.set(k, (cast v : Vec3).clone());
			} else {
				data.set(k, v);
			}
		}
	}

	public function keys():Iterator<String> {
		return data.keys();
	}
}
