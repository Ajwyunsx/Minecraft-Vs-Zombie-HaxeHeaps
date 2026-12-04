package pvzengine.base;

/**
 * Haxe port of PVZEngine.Definitions.Definition.
 */
class Definition {
	public final id:NamespaceID;
	public final properties:PropertyMap;

	public function new(id:NamespaceID, ?parentProps:PropertyMap) {
		this.id = id;
		this.properties = new PropertyMap(parentProps);
	}

	public inline function setProp(key:String, value:Dynamic):Void {
		properties.set(key, value);
	}

	public inline function getFloat(key:String, def:Float = 0.0):Float {
		return properties.getFloat(key, def);
	}

	public inline function getInt(key:String, def:Int = 0):Int {
		return properties.getInt(key, def);
	}

	public inline function getBool(key:String, def:Bool = false):Bool {
		return properties.getBool(key, def);
	}

	public inline function getString(key:String, def:String = ""):String {
		return properties.getString(key, def);
	}

	public inline function getID(key:String):Null<NamespaceID> {
		return properties.getID(key);
	}
}
