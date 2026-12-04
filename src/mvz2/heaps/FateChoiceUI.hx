package mvz2.heaps;

import h2d.Bitmap;
import h2d.Graphics;
import h2d.Object;
import h2d.Text;
import h2d.Tile;
import hxd.Key;

typedef FateOptionDef = {
	id:Int,
	name:String,
	description:String,
	weight:Float,
	accentColor:Int
};

typedef FateCardSlot = {
	slotIndex:Int,
	fate:FateOptionDef,
	root:Object,
	x:Float,
	y:Float,
	w:Float,
	h:Float,
	cardGfx:Graphics,
	borderGfx:Graphics
};

/**
 * 1:1 Stage 2-11 SlenderMan Fate Choice Modal (Assets/Scripts/Vanilla/GameContent/Bosses/SlenderMan.cs):
 *   - Exact title "选择你的命运" & prompt "选吧。" over pulsing crimson-violet Nightmare darkness.
 *   - Exact 7 SlenderMan Fate definitions (FATE_PANDORAS_BOX = 0 .. FATE_BLACK_SUN = 6) with Unity weights,
 *     Chinese names, effect descriptions, and themed nightmare card emblems.
 *   - Supports openChoices(fateIds, ?cb) and openRandomChoices(count, ?seed, ?cb); hover glow + 1/2/3 hotkeys;
 *     invokes onSelectFate(fateId:Int) (and optional onSelectSlotIndex(slotIdx:Int)).
 */
class FateChoiceUI {
	static inline final VIEW_W:Float = LevelRenderer.VIEW_WIDTH;
	static inline final VIEW_H:Float = LevelRenderer.VIEW_HEIGHT;

	// Exact SlenderMan.cs Fate option constants (lines 624-630)
	public static inline final FATE_PANDORAS_BOX:Int = 0;
	public static inline final FATE_BIOHAZARD:Int = 1;
	public static inline final FATE_DECREPIFY:Int = 2;
	public static inline final FATE_INSANITY:Int = 3;
	public static inline final FATE_COME_TRUE:Int = 4;
	public static inline final FATE_THE_LURKER:Int = 5;
	public static inline final FATE_BLACK_SUN:Int = 6;

	public static final FATE_DEFS:Array<FateOptionDef> = [
		{id: FATE_PANDORAS_BOX, name: "潘多拉的魔盒", description: "开启两道永久的僵尸传送门", weight: 1.0, accentColor: 0xB84DFF},
		{id: FATE_BIOHAZARD, name: "尸潮", description: "召唤两列铁盔僵尸", weight: 1.0, accentColor: 0x5CE070},
		{id: FATE_DECREPIFY, name: "衰老", description: "禁用星之碎片和铁镐一分钟", weight: 0.8, accentColor: 0xC8A85E},
		{id: FATE_INSANITY, name: "疯狂", description: "随机使3个器械叛变", weight: 0.6, accentColor: 0xFF4D94},
		{id: FATE_COME_TRUE, name: "成真", description: "将所有怪物变为恶魂", weight: 0.8, accentColor: 0xE6E6F2},
		{id: FATE_THE_LURKER, name: "深潜者", description: "摧毁水上一半的器械", weight: 0.6, accentColor: 0x3A9EFF},
		{id: FATE_BLACK_SUN, name: "黑太阳", description: "所有器械失效10秒", weight: 0.9, accentColor: 0xFF5238}
	];

	public final root:Object;
	final assets:AssetBank;
	final audio:AudioPlayer;

	final pulseBgGfx:Graphics;
	final cardsLayer:Object;
	final titleTxt:Text;
	final promptTxt:Text;
	final omenTxt:Text;
	final cards:Array<FateCardSlot> = [];
	final dynTileCache:Map<String, Null<Tile>> = new Map();

	public var isOpen:Bool = false;
	public final activeFateIds:Array<Int> = [];
	public var onSelectFate:Null<Int->Void> = null;
	public var onSelectSlotIndex:Null<Int->Void> = null;
	var oneShotCallback:Null<Int->Void> = null;

	var hoveredSlot:Int = -1;
	var animTime:Float = 0.0;
	var openFade:Float = 0.0;

	public function new(assets:AssetBank, audio:AudioPlayer, parent:Object) {
		this.assets = assets;
		this.audio = audio;
		this.root = new Object(parent);
		this.root.visible = false;

		// Heavy Nightmare darkness overlay
		var dim = new Graphics(root);
		dim.beginFill(0x0A030B, 0.80);
		dim.drawRect(0, 0, VIEW_W, VIEW_H);
		dim.endFill();

		pulseBgGfx = new Graphics(root);

		// Main Nightmare ceremonial frame
		var frameGfx = new Graphics(root);
		frameGfx.beginFill(0x16081A, 0.92);
		frameGfx.lineStyle(2, 0x992644, 0.95);
		frameGfx.drawRoundedRect(96, 62, 832, 476, 10);
		frameGfx.endFill();
		frameGfx.lineStyle(1, 0x4D182C, 0.9);
		frameGfx.drawRoundedRect(106, 72, 812, 456, 8);

		titleTxt = new Text(assets.cnFont, root);
		titleTxt.text = "选择你的命运";
		titleTxt.setPosition(VIEW_W * 0.5, 88);
		titleTxt.setScale(1.18);
		titleTxt.textAlign = Center;
		titleTxt.textColor = 0xFF3E55;
		titleTxt.dropShadow = {dx: 2, dy: 2, color: 0x000000, alpha: 0.98};

		promptTxt = new Text(assets.cnFont, root);
		promptTxt.text = "选吧。";
		promptTxt.setPosition(VIEW_W * 0.5, 134);
		promptTxt.setScale(0.76);
		promptTxt.textAlign = Center;
		promptTxt.textColor = 0xE8D4DE;
		promptTxt.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.95};

		cardsLayer = new Object(root);

		omenTxt = new Text(assets.cnFont, root);
		omenTxt.text = "点击一张命运卡牌（或按数字键 1 / 2 / 3）承受噩梦的代价";
		omenTxt.setPosition(VIEW_W * 0.5, 492);
		omenTxt.setScale(0.62);
		omenTxt.textAlign = Center;
		omenTxt.textColor = 0xCFA8B8;
	}

	public static function getFateDef(fateId:Int):FateOptionDef {
		for (f in FATE_DEFS) {
			if (f.id == fateId) return f;
		}
		return FATE_DEFS[0];
	}

	/** Opens the Fate Choice modal with an exact list of Fate IDs (0..6). */
	public function openChoices(fateIds:Array<Int>, ?callback:Int->Void):Void {
		activeFateIds.resize(0);
		if (fateIds == null || fateIds.length == 0) {
			activeFateIds.push(FATE_PANDORAS_BOX);
			activeFateIds.push(FATE_BIOHAZARD);
			activeFateIds.push(FATE_BLACK_SUN);
		} else {
			for (id in fateIds) activeFateIds.push(id);
		}
		oneShotCallback = callback;
		isOpen = true;
		root.visible = true;
		hoveredSlot = -1;
		animTime = 0.0;
		openFade = 0.0;
		root.alpha = 0.0;

		rebuildCards();
		if (assets.sounds.exists("odd")) audio.playSfx("odd");
		else if (assets.sounds.exists("thunder1")) audio.playSfx("thunder1");
	}

	/** Opens the Fate Choice modal with `count` weighted-random unique fates matching SlenderMan.cs weights. */
	public function openRandomChoices(count:Int = 3, ?seed:Int, ?callback:Int->Void):Void {
		var pool = FATE_DEFS.copy();
		var picked:Array<Int> = [];
		var rng = seed != null ? (seed & 0x7FFFFFFF) : (Std.int(haxe.Timer.stamp() * 10000) & 0x7FFFFFFF);
		var targetCount = count < 1 ? 1 : (count > pool.length ? pool.length : count);

		for (_ in 0...targetCount) {
			var totalW = 0.0;
			for (p in pool) totalW += p.weight;
			rng = (rng * 1103515245 + 12345) & 0x7FFFFFFF;
			var roll = (rng / 2147483647.0) * totalW;
			var acc = 0.0;
			var chosenIdx = pool.length - 1;
			for (i in 0...pool.length) {
				acc += pool[i].weight;
				if (roll <= acc) {
					chosenIdx = i;
					break;
				}
			}
			picked.push(pool[chosenIdx].id);
			pool.splice(chosenIdx, 1);
		}
		openChoices(picked, callback);
	}

	public function forceClose():Void {
		isOpen = false;
		root.visible = false;
		oneShotCallback = null;
	}

	function rebuildCards():Void {
		cardsLayer.removeChildren();
		cards.resize(0);

		var n = activeFateIds.length;
		var cardW = n <= 2 ? 270.0 : (n == 3 ? 236.0 : 184.0);
		var cardH = 296.0;
		var gap = n <= 3 ? 24.0 : 14.0;
		var totalW = n * cardW + (n - 1) * gap;
		var startX = (VIEW_W - totalW) * 0.5;
		var cardY = 178.0;

		for (i in 0...n) {
			var fDef = getFateDef(activeFateIds[i]);
			var cx = startX + i * (cardW + gap);
			var cardRoot = new Object(cardsLayer);
			cardRoot.setPosition(cx + cardW * 0.5, cardY + cardH * 0.5);

			var cardGfx = new Graphics(cardRoot);
			cardGfx.beginFill(0x220D28, 0.96);
			cardGfx.drawRoundedRect(-cardW * 0.5, -cardH * 0.5, cardW, cardH, 8);
			cardGfx.endFill();
			// Dark emblem recess
			cardGfx.beginFill(0x110514, 0.92);
			cardGfx.lineStyle(1, fDef.accentColor, 0.65);
			cardGfx.drawRoundedRect(-cardW * 0.5 + 16, -cardH * 0.5 + 24, cardW - 32, 118, 6);
			cardGfx.endFill();

			// Hotkey corner tag [1] / [2] / [3]
			var keyTxt = new Text(assets.cnFont, cardRoot);
			keyTxt.text = '[${i + 1}]';
			keyTxt.setPosition(-cardW * 0.5 + 12, -cardH * 0.5 + 4);
			keyTxt.setScale(0.52);
			keyTxt.textColor = 0xB892A8;

			// Emblem art
			var emb = new Object(cardRoot);
			emb.setPosition(0, -cardH * 0.5 + 83);
			buildFateEmblem(fDef, emb);

			// Fate Name
			var nameTxt = new Text(assets.cnFont, cardRoot);
			nameTxt.text = fDef.name;
			nameTxt.setPosition(0, 6);
			nameTxt.setScale(0.84);
			nameTxt.textAlign = Center;
			nameTxt.textColor = 0xFFE6EC;
			nameTxt.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.95};

			// Divider
			var div = new Graphics(cardRoot);
			div.lineStyle(1, fDef.accentColor, 0.7);
			div.moveTo(-cardW * 0.36, 40);
			div.lineTo(cardW * 0.36, 40);

			// Fate Description (CJK wrapped)
			var descTxt = new Text(assets.cnFont, cardRoot);
			descTxt.text = assets.wrapCnText(fDef.description, cardW - 32, 0.60);
			descTxt.setPosition(0, 52);
			descTxt.setScale(0.60);
			descTxt.lineSpacing = 4;
			descTxt.textAlign = Center;
			descTxt.textColor = 0xE8C8D4;

			var borderGfx = new Graphics(cardRoot);
			cards.push({
				slotIndex: i,
				fate: fDef,
				root: cardRoot,
				x: cx,
				y: cardY,
				w: cardW,
				h: cardH,
				cardGfx: cardGfx,
				borderGfx: borderGfx
			});
		}
		redrawCardBorders();
	}

	function buildFateEmblem(fate:FateOptionDef, parent:Object):Void {
		var g = new Graphics(parent);
		var col = fate.accentColor;

		switch (fate.id) {
			case FATE_PANDORAS_BOX:
				// Swirling Nightmare Portal rings
				g.beginFill(0x2B0C45, 0.95);
				g.lineStyle(3, col, 1.0);
				g.drawEllipse(0, 0, 32, 42);
				g.endFill();
				g.lineStyle(2, 0xE299FF, 0.85);
				g.drawEllipse(0, 0, 20, 28);
				g.beginFill(0xFF4DFF, 0.9);
				g.drawCircle(0, 0, 8);
				g.endFill();

			case FATE_BIOHAZARD:
				// Iron Helmet Zombie silhouette
				if (assets.zombieHead != null && assets.ironHelmetFrames.length > 0) {
					var h = new Bitmap(assets.zombieHead, parent);
					h.setPosition(0, 12);
					h.setScale(1.4);
					var helm = new Bitmap(assets.ironHelmetFrames[0], parent);
					helm.setPosition(0, -2);
					helm.setScale(1.4);
				} else {
					g.beginFill(col, 0.9);
					g.drawCircle(0, 0, 28);
					g.endFill();
				}

			case FATE_DECREPIFY:
				// Pickaxe + Starshard crossed out in crimson
				if (assets.pickaxe != null) {
					var p = new Bitmap(assets.pickaxe, parent);
					p.setScale(1.2);
					p.setPosition(-12, 0);
				}
				if (assets.starshardDefault != null) {
					var s = new Bitmap(assets.starshardDefault, parent);
					s.setScale(1.2);
					s.setPosition(16, 4);
				}
				g.lineStyle(4, 0xFF3648, 0.95);
				g.moveTo(-34, -30);
				g.lineTo(34, 30);
				g.moveTo(34, -30);
				g.lineTo(-34, 30);

			case FATE_INSANITY:
				// Hypnotic crimson eye
				g.beginFill(0x3B0A24, 1.0);
				g.lineStyle(3, col, 1.0);
				g.drawEllipse(0, 0, 38, 22);
				g.endFill();
				g.beginFill(col, 1.0);
				g.drawCircle(0, 0, 14);
				g.endFill();
				g.beginFill(0x0A0208, 1.0);
				g.drawEllipse(0, 0, 5, 13);
				g.endFill();

			case FATE_COME_TRUE:
				// Crying Ghast face (or real ghast sprite if ported)
				var gh = tryLoadDynTile("sprites/entity/ghast.png");
				if (gh != null) {
					var ct = gh.clone();
					ct.setCenterRatio(0.5, 0.5);
					var bm = new Bitmap(ct, parent);
					var sc = Math.min(76.0 / Math.max(1.0, ct.width), 76.0 / Math.max(1.0, ct.height));
					bm.setScale(sc);
				} else {
					g.beginFill(0xEAEAF2, 0.95);
					g.lineStyle(2, 0x8A8A9C, 1.0);
					g.drawRoundedRect(-28, -28, 56, 56, 6);
					g.endFill();
					g.beginFill(0x1E1A24, 1.0);
					g.drawRect(-18, -10, 12, 6);
					g.drawRect(6, -10, 12, 6);
					g.drawRect(-8, 6, 16, 12);
					g.endFill();
					g.beginFill(0xFF4255, 0.9);
					g.drawRect(-15, -4, 4, 16);
					g.drawRect(11, -4, 4, 16);
					g.endFill();
				}

			case FATE_THE_LURKER:
				// Dark ocean wave & glowing abyss eyes
				g.beginFill(0x102848, 0.95);
				g.lineStyle(2, col, 0.95);
				g.drawRoundedRect(-36, -6, 72, 36, 6);
				g.endFill();
				g.beginFill(0x55E2FF, 1.0);
				g.drawCircle(-14, 10, 5);
				g.drawCircle(14, 10, 5);
				g.endFill();
				g.lineStyle(3, col, 0.9);
				g.moveTo(-26, -6);
				g.lineTo(-18, -32);
				g.moveTo(0, -6);
				g.lineTo(4, -36);
				g.moveTo(24, -6);
				g.lineTo(28, -28);

			case FATE_BLACK_SUN:
				// Eclipsed Black Sun with blazing red corona
				g.beginFill(0xFF3D24, 0.35);
				g.drawCircle(0, 0, 38);
				g.endFill();
				g.beginFill(0xFF6A38, 0.75);
				g.drawCircle(0, 0, 29);
				g.endFill();
				g.beginFill(0x060208, 1.0);
				g.lineStyle(2, 0xFF9C55, 0.95);
				g.drawCircle(0, 0, 22);
				g.endFill();

			default:
				g.beginFill(col, 0.9);
				g.drawCircle(0, 0, 24);
				g.endFill();
		}
	}

	function tryLoadDynTile(path:String):Null<Tile> {
		if (dynTileCache.exists(path)) return dynTileCache.get(path);
		var t:Null<Tile> = null;
		try {
			t = hxd.Res.loader.load(path).toTile();
		} catch (_:Dynamic) {
			t = null;
		}
		dynTileCache.set(path, t);
		return t;
	}

	function redrawCardBorders():Void {
		for (c in cards) {
			var hov = (c.slotIndex == hoveredSlot);
			c.borderGfx.clear();
			c.borderGfx.lineStyle(hov ? 3 : 2, hov ? 0xFFE680 : c.fate.accentColor, hov ? 1.0 : 0.78);
			c.borderGfx.drawRoundedRect(-c.w * 0.5, -c.h * 0.5, c.w, c.h, 8);
		}
	}

	function commitSelection(slotIdx:Int):Void {
		if (slotIdx < 0 || slotIdx >= cards.length) return;
		var fateId = cards[slotIdx].fate.id;
		isOpen = false;
		root.visible = false;

		if (assets.sounds.exists("shock")) audio.playSfx("shock");
		else audio.playSfx("tap");

		var cb = oneShotCallback;
		oneShotCallback = null;
		if (onSelectSlotIndex != null) onSelectSlotIndex(slotIdx);
		if (cb != null) cb(fateId);
		if (onSelectFate != null) onSelectFate(fateId);
	}

	/** SlenderMan's Fate Choice is mandatory (ESC does not dismiss it, matching Unity SlenderMan.cs). */
	public function handleEscape():Bool {
		return isOpen;
	}

	public function handleClick(mx:Float, my:Float):Bool {
		if (!isOpen) return false;
		for (c in cards) {
			if (mx >= c.x && mx <= c.x + c.w && my >= c.y && my <= c.y + c.h) {
				commitSelection(c.slotIndex);
				return true;
			}
		}
		return true;
	}

	public function update(dt:Float, mx:Float, my:Float):Void {
		if (!isOpen) return;
		animTime += dt;
		openFade = Math.min(1.0, openFade + dt * 4.5);
		root.alpha = openFade;

		// Subtle pulsing Nightmare crimson aura
		var pulse = 0.08 + 0.06 * Math.sin(animTime * 3.2);
		pulseBgGfx.clear();
		pulseBgGfx.beginFill(0xA61436, pulse);
		pulseBgGfx.drawRect(0, 0, VIEW_W, 24);
		pulseBgGfx.drawRect(0, VIEW_H - 24, VIEW_W, 24);
		pulseBgGfx.endFill();

		// Hotkeys 1 / 2 / 3
		if (openFade >= 0.6) {
			if (Key.isPressed(Key.NUMBER_1) && cards.length >= 1) { commitSelection(0); return; }
			if (Key.isPressed(Key.NUMBER_2) && cards.length >= 2) { commitSelection(1); return; }
			if (Key.isPressed(Key.NUMBER_3) && cards.length >= 3) { commitSelection(2); return; }
		}

		var newHov = -1;
		for (c in cards) {
			if (mx >= c.x && mx <= c.x + c.w && my >= c.y && my <= c.y + c.h) {
				newHov = c.slotIndex;
				break;
			}
		}
		if (newHov != hoveredSlot) {
			hoveredSlot = newHov;
			redrawCardBorders();
			if (hoveredSlot >= 0) {
				var f = cards[hoveredSlot].fate;
				omenTxt.text = '【${f.name}】${f.description}';
				omenTxt.textColor = 0xFFE680;
			} else {
				omenTxt.text = "点击一张命运卡牌（或按数字键 1 / 2 / 3）承受噩梦的代价";
				omenTxt.textColor = 0xCFA8B8;
			}
		}

		// Smooth hover pop scale on cards
		for (c in cards) {
			var targetScale = (c.slotIndex == hoveredSlot) ? 1.05 : 1.0;
			c.root.scaleX += (targetScale - c.root.scaleX) * Math.min(1.0, dt * 12.0);
			c.root.scaleY = c.root.scaleX;
		}
	}
}
