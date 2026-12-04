package pvzengine.tools;

/**
 * 3D world coordinate vector matching PVZEngineUnity's coordinate convention:
 *  - x: horizontal along lane (left -> right, lawn starts at leftX=260)
 *  - y: vertical elevation above ground (jumping, falling redstone, arrows)
 *  - z: lawn depth (bottomZ=80 up to topZ=480; lane 0 is at top)
 */
class Vec3 {
	public var x:Float;
	public var y:Float;
	public var z:Float;

	public function new(x:Float = 0, y:Float = 0, z:Float = 0) {
		this.x = x;
		this.y = y;
		this.z = z;
	}

	public inline function set(x:Float, y:Float, z:Float):Vec3 {
		this.x = x;
		this.y = y;
		this.z = z;
		return this;
	}

	public inline function clone():Vec3 {
		return new Vec3(x, y, z);
	}

	public inline function addInPlace(o:Vec3):Vec3 {
		x += o.x;
		y += o.y;
		z += o.z;
		return this;
	}

	public inline function add(o:Vec3):Vec3 {
		return new Vec3(x + o.x, y + o.y, z + o.z);
	}

	public inline function sub(o:Vec3):Vec3 {
		return new Vec3(x - o.x, y - o.y, z - o.z);
	}

	public inline function scale(s:Float):Vec3 {
		return new Vec3(x * s, y * s, z * s);
	}

	public inline function distXZ(o:Vec3):Float {
		var dx = x - o.x;
		var dz = z - o.z;
		return Math.sqrt(dx * dx + dz * dz);
	}

	public function toString():String {
		return '(${Math.round(x)}, ${Math.round(y)}, ${Math.round(z)})';
	}
}
