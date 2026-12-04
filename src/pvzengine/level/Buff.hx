package pvzengine.level;

import pvzengine.base.Definition;
import pvzengine.base.NamespaceID;
import pvzengine.base.PropertyModifier;

/**
 * Haxe port of PVZEngine.Buffs (BuffDefinition + Buff instance).
 */
class BuffDefinition extends Definition {
	public final modifiers:Array<PropertyModifier> = [];

	public function new(id:NamespaceID) {
		super(id);
	}

	public function addModifier(mod:PropertyModifier):Void {
		modifiers.push(mod);
	}

	public function onUpdate(buff:Buff, entity:Entity):Void {}
}

class Buff {
	public final definition:BuffDefinition;
	public var remainingTicks:Int; // -1 = permanent

	public function new(definition:BuffDefinition, durationTicks:Int = -1) {
		this.definition = definition;
		this.remainingTicks = durationTicks;
	}

	public inline function isExpired():Bool {
		return remainingTicks == 0;
	}
}
