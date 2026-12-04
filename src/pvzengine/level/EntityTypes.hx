package pvzengine.level;

/**
 * Haxe port of PVZEngine.Entities.EntityTypes (matches entities.xml `type="..."` integers).
 */
class EntityTypes {
	public static inline final PLANT:Int = 1;
	public static inline final ENEMY:Int = 2;
	public static inline final OBSTACLE:Int = 3;
	public static inline final BOSS:Int = 4;
	public static inline final CART:Int = 5;
	public static inline final PICKUP:Int = 6;
	public static inline final PROJECTILE:Int = 7;
	public static inline final EFFECT:Int = 8;

	public static inline function isEnemyType(t:Int):Bool {
		return t == ENEMY || t == BOSS;
	}
}
