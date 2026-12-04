package pvzengine.level;

import pvzengine.base.Definition;
import pvzengine.base.NamespaceID;
import pvzengine.level.Damage;

/**
 * Haxe port of PVZEngine.Definitions.EntityBehaviourDefinition.
 */
class EntityBehaviour extends Definition {
	public function new(id:NamespaceID) {
		super(id);
	}

	public function init(entity:Entity):Void {}
	public function update(entity:Entity):Void {}
	public function postCollision(entity:Entity, other:Entity):Void {}
	public function postTakeDamage(entity:Entity, input:DamageInput, output:DamageOutput):Void {}
	public function postDeath(entity:Entity, info:DeathInfo):Void {}
	public function canEvoke(entity:Entity):Bool return true;
	public function onEvoke(entity:Entity):Void {}
}
