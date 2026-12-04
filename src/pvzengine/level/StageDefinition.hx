package pvzengine.level;

import pvzengine.base.NamespaceID;

/**
 * Data classes parsed directly from MVZ2's areas.xml, stages.xml, and spawns.xml.
 */
class AreaDefinition {
	public final id:NamespaceID;
	public var music:String = "day";
	public var cartId:NamespaceID;
	public var enemySpawnX:Float = 1080;
	public var doorZ:Float = 240;
	public var gridWidth:Float = 80;
	public var gridHeight:Float = 80;
	public var leftX:Float = 260;
	public var bottomZ:Float = 80;
	public var lanes:Int = 5;
	public var columns:Int = 9;
	public final gridTerrains:Array<NamespaceID> = [];
	public final tags:Array<String> = [];

	public function new(id:NamespaceID) {
		this.id = id;
		this.cartId = new NamespaceID("mvz2", "minecart");
	}
}

class SpawnEntryDefinition {
	public final id:NamespaceID;
	public var entityId:NamespaceID;
	public var spawnLevel:Int = 1;
	public var minWave:Int = 0;
	public var weightBase:Float = 4000;

	public function new(id:NamespaceID, entityId:NamespaceID) {
		this.id = id;
		this.entityId = entityId;
	}
}

class StageDefinition {
	public final id:NamespaceID;
	public var name:String;
	public var areaId:NamespaceID;
	public var flags:Int = 1;
	public var wavesPerFlag:Int = 10;
	public var firstWaveSeconds:Int = 18;
	public var startEnergy:Int = 50;
	public var needBlueprints:Bool = true;
	public final conveyorPool:Array<{id:String, count:Int, minCount:Int}> = [];
	public final spawnIds:Array<NamespaceID> = [];

	public function new(id:NamespaceID, name:String, areaId:NamespaceID) {
		this.id = id;
		this.name = name;
		this.areaId = areaId;
	}

	public inline function getTotalWaves():Int {
		return flags * wavesPerFlag;
	}
}
