package pvzengine.base;

/**
 * Haxe port of PVZEngine.NamespaceID (`namespace:path`, e.g. `mvz2:dispenser`).
 */
class NamespaceID {
	public final spaceName:String;
	public final path:String;
	public final full:String;

	public function new(spaceName:String, path:String) {
		this.spaceName = spaceName;
		this.path = path;
		this.full = spaceName + ":" + path;
	}

	public static function parse(str:String, defaultSpace:String = "mvz2"):NamespaceID {
		if (str == null) return new NamespaceID(defaultSpace, "");
		var s = StringTools.trim(str);
		var idx = s.indexOf(":");
		if (idx < 0) {
			return new NamespaceID(defaultSpace, s);
		}
		return new NamespaceID(s.substr(0, idx), s.substr(idx + 1));
	}

	public static function tryParse(str:String, defaultSpace:String = "mvz2"):Null<NamespaceID> {
		if (str == null || StringTools.trim(str).length == 0) return null;
		return parse(str, defaultSpace);
	}

	public inline function equals(other:Null<NamespaceID>):Bool {
		return other != null && this.full == other.full;
	}

	public inline function equalsString(idStr:String):Bool {
		return this.full == idStr;
	}

	public inline function toString():String {
		return full;
	}
}
