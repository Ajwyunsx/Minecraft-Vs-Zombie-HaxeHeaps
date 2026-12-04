package pvzengine.level;

import pvzengine.tools.FrameTimer;
import pvzengine.tools.Rng;

class Conveyor {
	public static inline final SLOTS = 10;
	final timer = new FrameTimer(120);
	final draw:Array<Int>;
	final discard:Array<Int>;
	final level:LevelEngine;
	final rng:Rng;

	public function new(level:LevelEngine, rng:Rng) {
		this.level = level;
		this.rng = rng;
		draw = [for (entry in level.stage.conveyorPool) entry.count];
		discard = [for (_ in draw) 0];
	}

	public function returnCard(poolIndex:Int):Void {
		discard[poolIndex]++;
	}

	public function update():Void {
		var packs = level.seedPacks;
		var minPosition = 0.0;
		for (pack in packs) {
			pack.position = Math.max(minPosition, pack.position - 1 / 45);
			minPosition = pack.position + 1;
		}
		var excess = Math.max(0, packs.length - 4);
		var speed = Math.max(0.4, 1 - excess * excess / 36);
		if (!timer.runToExpired(speed)) return;
		timer.reset();
		if (packs.length >= SLOTS) return;

		var total = 0;
		for (n in draw) total += n;
		if (total == 0) {
			for (i in 0...draw.length) {
				var refill = Std.int(Math.max(level.stage.conveyorPool[i].minCount, discard[i]));
				draw[i] += refill;
				discard[i] -= refill;
				total += refill;
			}
		}
		if (total <= 0) return;
		var roll = rng.nextInt(0, total);
		for (i in 0...draw.length) {
			roll -= draw[i];
			if (roll >= 0) continue;
			var pack = level.addSeedPack(level.stage.conveyorPool[i].id);
			if (pack != null) {
				draw[i]--;
				pack.poolIndex = i;
				pack.position = SLOTS;
				pack.rechargeTicks = 0;
			}
			break;
		}
	}
}
