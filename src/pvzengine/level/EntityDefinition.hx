package pvzengine.level;

import pvzengine.base.Definition;
import pvzengine.base.NamespaceID;
import pvzengine.base.PropertyMap;

/**
 * Haxe port of PVZEngine.Entities.EntityDefinition.
 * Parsed directly from MVZ2's entities.xml with template inheritance.
 */
class EntityDefinition extends Definition {
	public var entityType:Int;
	public var displayName:String;
	public var tooltip:String;
	public final behaviourIds:Array<NamespaceID> = [];
	public final behaviours:Array<EntityBehaviour> = [];

	public function new(id:NamespaceID, entityType:Int, ?parentProps:PropertyMap) {
		super(id, parentProps);
		this.entityType = entityType;
		this.displayName = id.path;
		this.tooltip = "";
	}

	public inline function getCost():Int return getInt("mvz2:cost", 0);
	public inline function getMaxHealth():Float return getFloat("mvz2:maxHealth", 200.0);
	public inline function getRechargeId():Null<NamespaceID> return getID("mvz2:rechargeId");
}
