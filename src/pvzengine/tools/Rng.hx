package pvzengine.tools;

/**
 * Deterministic xorshift32 RNG (port of PVZEngine.Tools.Random.RandomGenerator).
 */
class Rng {
	var state:Int;

	public function new(seed:Int = 0x51A7F00D) {
		this.state = seed == 0 ? 0x51A7F00D : seed;
	}

	inline function nextRaw():Int {
		var x = state;
		x ^= (x << 13);
		x ^= (x >>> 17);
		x ^= (x << 5);
		state = x;
		return x & 0x7FFFFFFF;
	}

	public function nextFloat():Float {
		return nextRaw() / 2147483647.0;
	}

	/** Returns integer in [min, max) */
	public function nextInt(min:Int, max:Int):Int {
		if (max <= min) return min;
		return min + (nextRaw() % (max - min));
	}

	/** Returns float in [min, max) */
	public function nextRange(min:Float, max:Float):Float {
		return min + nextFloat() * (max - min);
	}

	public function weightedPick<T>(items:Array<T>, weights:Array<Float>):Null<T> {
		if (items.length == 0) return null;
		var total = 0.0;
		for (w in weights) if (w > 0) total += w;
		if (total <= 0) return items[nextInt(0, items.length)];
		var r = nextFloat() * total;
		var acc = 0.0;
		for (i in 0...items.length) {
			acc += Math.max(0, weights[i]);
			if (r <= acc) return items[i];
		}
		return items[items.length - 1];
	}
}
