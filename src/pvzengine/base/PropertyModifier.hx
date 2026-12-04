package pvzengine.base;

enum ModifierOp {
	Add;
	Multiply;
	Set;
}

/**
 * Haxe port of PVZEngine.Modifiers.PropertyModifier.
 * Allows Buffs and Behaviours to modify numeric/bool/dynamic entity properties cleanly.
 */
class PropertyModifier {
	public final propertyKey:String;
	public final op:ModifierOp;
	public final value:Dynamic;
	public final priority:Int;

	public function new(propertyKey:String, op:ModifierOp, value:Dynamic, priority:Int = 0) {
		this.propertyKey = propertyKey;
		this.op = op;
		this.value = value;
		this.priority = priority;
	}
}
