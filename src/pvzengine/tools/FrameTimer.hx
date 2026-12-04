package pvzengine.tools;

/**
 * Haxe port of PVZEngine.Tools.Timing.FrameTimer (30 TPS countdown timer).
 */
class FrameTimer {
	public var maxFrame:Int;
	public var frame:Float;
	public var lastFrame:Float;

	public var expired(get, never):Bool;
	inline function get_expired():Bool return frame <= 0;

	public function new(maxFrame:Int) {
		this.maxFrame = maxFrame;
		this.frame = maxFrame;
		this.lastFrame = maxFrame;
	}

	public function run(speed:Float = 1.0):Void {
		lastFrame = frame;
		if (frame > 0) {
			frame -= speed;
			if (frame < 0) frame = 0;
		}
	}

	public function runToExpired(speed:Float = 1.0):Bool {
		run(speed);
		return expired;
	}

	public function reset():Void {
		frame = maxFrame;
		lastFrame = maxFrame;
	}

	public function resetTime(newMaxFrame:Int):Void {
		maxFrame = newMaxFrame;
		frame = newMaxFrame;
		lastFrame = newMaxFrame;
	}

	public function passedInterval(interval:Int):Bool {
		if (interval <= 0) return false;
		return Math.floor(lastFrame / interval) > Math.floor(frame / interval);
	}

	public function getProgress():Float {
		if (maxFrame <= 0) return 1.0;
		return 1.0 - (frame / maxFrame);
	}
}
