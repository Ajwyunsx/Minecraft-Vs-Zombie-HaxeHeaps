package pvzengine.base;

typedef CallbackEntry = {
	priority:Int,
	handler:Dynamic->Void
};

/**
 * Haxe port of PVZEngine.Callbacks.CallbackSystem.
 * Priority-sorted event dispatch used for level, entity, damage, and audio hooks.
 */
class CallbackSystem {
	final callbacks:Map<String, Array<CallbackEntry>> = new Map();

	public function new() {}

	public function add(eventName:String, handler:Dynamic->Void, priority:Int = 0):Void {
		var list = callbacks.get(eventName);
		if (list == null) {
			list = [];
			callbacks.set(eventName, list);
		}
		list.push({priority: priority, handler: handler});
		list.sort((a, b) -> a.priority - b.priority);
	}

	public function remove(eventName:String, handler:Dynamic->Void):Void {
		var list = callbacks.get(eventName);
		if (list == null) return;
		callbacks.set(eventName, list.filter(e -> e.handler != handler));
	}

	public function run(eventName:String, ?payload:Dynamic):Void {
		var list = callbacks.get(eventName);
		if (list == null) return;
		var snapshot = list.copy();
		for (e in snapshot) {
			e.handler(payload);
		}
	}
}
