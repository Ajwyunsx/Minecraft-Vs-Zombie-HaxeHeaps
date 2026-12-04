package mvz2.heaps;

import h2d.Anim;
import h2d.Object;
import h2d.Tile;

class MapPortal extends Anim {
	static inline final FADE_SECONDS = 2.0;
	var onCovered:Null<Void->Void>;

	public function new(sheet:Tile, parent:Object) {
		// portal.anim plays the 32 sprites over 31 ticks at 60 Hz.
		super(sheet.gridFlatten(16), 32 * 60 / 31, parent);
		scaleX = LevelRenderer.VIEW_WIDTH / 16;
		scaleY = LevelRenderer.VIEW_HEIGHT / 16;
		smooth = false;
		visible = false;
	}

	public function enterMap(showMap:Void->Void, coverFirst:Bool):Void {
		currentFrame = 0;
		visible = true;
		alpha = coverFirst ? 0 : 1;
		onCovered = coverFirst ? showMap : null;
		if (!coverFirst) showMap();
	}

	public function blocksInput():Bool {
		return visible && (onCovered != null || alpha > 0.85);
	}

	public function update(dt:Float):Void {
		if (!visible) return;
		if (onCovered != null) {
			alpha = Math.min(1, alpha + dt / FADE_SECONDS);
			if (alpha >= 1) {
				var showMap = onCovered;
				onCovered = null;
				showMap();
			}
		} else {
			alpha = Math.max(0, alpha - dt / FADE_SECONDS);
			visible = alpha > 0;
		}
	}
}
