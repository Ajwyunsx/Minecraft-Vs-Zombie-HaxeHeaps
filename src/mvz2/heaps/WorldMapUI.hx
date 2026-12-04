package mvz2.heaps;

import h2d.Bitmap;
import h2d.Graphics;
import h2d.Object;
import h2d.ScaleGrid;
import h2d.Text;
import h2d.Tile;
import hxd.Key;
import mvz2.data.SaveManager;
import mvz2.data.TalkData.StageMainlineMeta;
import mvz2.vanilla.VanillaIDs;

typedef WorldMapNode = {
	areaId:String,
	stageId:String,
	shortLabel:String,
	stageIndex:Int,
	unlocked:Bool,
	cleared:Bool,
	stageType:String,
	difficulty:String,
	title:String,
	subtitle:String,
	wx:Float,
	wy:Float,
	nodeObj:Object,
	capBm:Bitmap,
	numTxt:Text,
	baseR:Float,
	baseG:Float,
	baseB:Float
};

typedef WorldMapPin = {
	id:String,
	targetMapId:String,
	isStore:Bool,
	label:String,
	subtitle:String,
	unlocked:Bool,
	wx:Float,
	wy:Float,
	pinObj:Object,
	iconBm:Null<Bitmap>,
	fallbackGfx:Null<Graphics>,
	baseScale:Float
};

typedef WorldMapInteractive = {
	id:String,
	label:String,
	subtitle:String,
	wx:Float,
	wy:Float,
	radiusX:Float,
	radiusY:Float,
	unlocked:Bool,
	obj:Object,
	bm:Null<Bitmap>,
	fallbackGfx:Null<Graphics>,
	baseScale:Float
};

typedef MapStageSpec = {
	areaId:String,
	stageId:String,
	shortLabel:String,
	stageIndex:Int,
	title:String,
	sub:String,
	wx:Float,
	wy:Float,
	fallbackType:String
};

typedef MapPropSpec = {
	contraptionId:String,
	shortId:String,
	wx:Float,
	wy:Float,
	flipX:Bool,
	scale:Float
};

typedef MapConfig = {
	id:String,
	chapterId:String,
	title:String,
	bgmTrack:String,
	bgColor:Int,
	width:Float,
	height:Float,
	boundsCenterX:Float,
	boundsCenterY:Float,
	landX:Float,
	landY:Float,
	landScale:Float,
	defaultZoom:Float,
	primaryTalkGroup:String
};

typedef HudButton = {
	id:String,
	x:Float,
	y:Float,
	w:Float,
	h:Float,
	obj:Object,
	bg:ScaleGrid,
	labelTxt:Null<Text>,
	iconBm:Null<Bitmap>
};

/**
 * 1:1 MVZ2 Release-0.7 World Map & All 8 Chapter Maps UI:
 *   - Supports "gensokyo" World Hub + "halloween", "dream", "nightmare", "castle",
 *     "mausoleum", "ship", "palace", "mountain" with exact 100-PPU Y-down Unity coordinates.
 *   - Lazy on-demand sprite loading (sprites/map/<id>.png & sprites/map/<id>/map.png) with safe fallbacks.
 *   - Right-click drag pan + WASD/Arrow keys pan + mouse-wheel zoom clamped to each map's exact bounds.
 *   - Gensokyo clickable chapter pins + Kourindou Store pin showing unlock status & clear progress.
 *   - Authentic MapButton 3D keycaps (centered pivots, 6-state MVZ2 color palette) + Bronze/Silver/Gold
 *     difficulty borders, DreamKey portal & NightmareBox dream/nightmare toggle, and full top HUD bar.
 */
class WorldMapUI {
	public static inline final MAP_GENSOKYO = "gensokyo";
	public static inline final MAP_HALLOWEEN = "halloween";
	public static inline final MAP_DREAM = "dream";
	public static inline final MAP_NIGHTMARE = "nightmare";
	public static inline final MAP_CASTLE = "castle";
	public static inline final MAP_MAUSOLEUM = "mausoleum";
	public static inline final MAP_SHIP = "ship";
	public static inline final MAP_PALACE = "palace";
	public static inline final MAP_MOUNTAIN = "mountain";

	public static inline final DIFF_EASY = "easy";
	public static inline final DIFF_NORMAL = "normal";
	public static inline final DIFF_HARD = "hard";

	static inline final MAX_ZOOM:Float = 1.85;
	static inline final KEYBOARD_PAN_SPEED:Float = 460.0;

	public final root:Object;
	final assets:AssetBank;
	final save:SaveManager;

	final bgGfx:Graphics;
	final mapCamera:Object;
	final mapWorld:Object;
	final backdropRoot:Object;
	final landRoot:Object;
	final decoRoot:Object;
	final interactRoot:Object;
	final nodesRoot:Object;

	final nodes:Array<WorldMapNode> = [];
	final pins:Array<WorldMapPin> = [];
	final interactives:Array<WorldMapInteractive> = [];
	var keyArrowObj:Null<Object> = null;
	var keyArrowBaseY:Float = 0.0;

	// Local lazy tile cache for map sprites, pins, interactives, and contraption props
	final tileCache:Map<String, Null<Tile>> = new Map();
	var nightmareFallbackUsed:Bool = false;

	// Top-left Back button, map title badge & pan/zoom hint
	final backBm:Bitmap;
	var backRect = {x: 14.0, y: 14.0, w: 86.0, h: 44.0};
	final titleBg:Graphics;
	final titleTxt:Text;
	final hintTxt:Text;

	// Top-right HUD buttons (World Map / Store / Almanac / Gear)
	final hudButtons:Array<HudButton> = [];

	// Subtle right-click drag anchor indicator
	final dragRoot:Object;
	final dragArrowGfx:Graphics;
	final dragMarkBm:Null<Bitmap>;
	final dragMarkFallback:Graphics;

	// Unobtrusive bottom-center hover tooltip
	final tipRoot:Object;
	final tipBg:Graphics;
	final tipTxt:Text;

	// Compact Gear settings & map menu popup
	final menuRoot:Object;
	final menuTitleTxt:Text;
	final menuListRoot:Object;
	var menuOpen:Bool = false;
	final menuBtns:Array<{id:String, x:Float, y:Float, w:Float, h:Float, bg:ScaleGrid, enabled:Bool}> = [];
	final diffBtns:Array<{diff:String, x:Float, y:Float, w:Float, h:Float, bg:ScaleGrid, txt:Text}> = [];

	// Static map configuration registry
	final mapConfigs:Map<String, MapConfig> = new Map();
	var activeConfig:MapConfig;

	// Camera Pan & Zoom state
	public var camX:Float = 0.0;
	public var camY:Float = 0.0;
	public var zoom:Float = 1.0;
	public var keyboardPanEnabled:Bool = true;
	var dragging:Bool = false;
	var dragStartX:Float = 0.0;
	var dragStartY:Float = 0.0;
	var dragLastX:Float = 0.0;
	var dragLastY:Float = 0.0;
	var animTime:Float = 0.0;

	// Public state
	public var isOpen:Bool = false;
	public var currentMapId:String = MAP_GENSOKYO;
	public var currentChapter:String = MAP_HALLOWEEN;
	public var isNightmare:Bool = false;
	public var currentDifficulty:String = DIFF_NORMAL;
	public final stageDifficulties:Map<String, String> = new Map();
	var enteredFromGensokyo:Bool = false;

	// Public callbacks
	public var onLaunchStage:Null<String->String->String->Void> = null;
	public var onOpenStore:Null<Void->Void> = null;
	public var onOpenAlmanac:Null<Void->Void> = null;
	public var onReplayTalk:Null<String->Void> = null;
	public var onBackToMenu:Null<Void->Void> = null;
	public var onMapChanged:Null<String->String->Void> = null;
	public var onDifficultyChanged:Null<String->Void> = null;

	public function new(assets:AssetBank, save:SaveManager, parent:Object) {
		this.assets = assets;
		this.save = save;
		this.root = new Object(parent);
		this.root.visible = false;

		initMapConfigs();
		activeConfig = mapConfigs.get(MAP_HALLOWEEN);

		// 1. Background sky color layer
		bgGfx = new Graphics(root);

		// 2. Interactive Pan & Zoom Camera hierarchy
		mapCamera = new Object(root);
		mapCamera.setPosition(LevelRenderer.VIEW_WIDTH * 0.5, LevelRenderer.VIEW_HEIGHT * 0.5);
		mapWorld = new Object(mapCamera);

		backdropRoot = new Object(mapWorld);
		landRoot = new Object(mapWorld);
		decoRoot = new Object(mapWorld);
		interactRoot = new Object(mapWorld);
		nodesRoot = new Object(mapWorld);

		// 3. Top-left Back button + Map title badge + Pan/Zoom controls hint
		backBm = new Bitmap(assets.uiMapBackBtn, root);
		backBm.setPosition(backRect.x, backRect.y);
		backBm.scaleX = backRect.w / Math.max(1.0, assets.uiMapBackBtn.width);
		backBm.scaleY = backRect.h / Math.max(1.0, assets.uiMapBackBtn.height);

		titleBg = new Graphics(root);
		titleTxt = new Text(assets.cnFont, root);
		titleTxt.setPosition(122, 24);
		titleTxt.setScale(0.76);
		titleTxt.textColor = 0xFFE680;
		titleTxt.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.95};

		hintTxt = new Text(assets.cnFont, root);
		hintTxt.setPosition(14, 66);
		hintTxt.setScale(0.68);
		hintTxt.lineSpacing = 4;
		hintTxt.textColor = 0xFFFFFF;
		hintTxt.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.95};

		// 4. Top-right HUD buttons: World Map (幻想乡), Store (香霖堂), Almanac (图鉴), Gear Settings
		addHudButton("worldmap", 674.0, 14.0, 92.0, 44.0, "幻想乡", null);
		addHudButton("store", 774.0, 14.0, 92.0, 44.0, "香霖堂", null);
		addHudButton("almanac", 874.0, 14.0, 80.0, 44.0, "图鉴", null);
		addHudButton("gear", 962.0, 14.0, 48.0, 44.0, null, assets.uiGear);

		// 5. Right-click drag visual marker (optional sprite from ui/map/map_drag_mark.png)
		dragRoot = new Object(root);
		dragRoot.visible = false;
		dragArrowGfx = new Graphics(dragRoot);
		var markTile = tryLoadCachedTile("sprites/ui/map/map_drag_mark.png", true);
		dragMarkFallback = new Graphics(dragRoot);
		if (markTile != null) {
			dragMarkBm = new Bitmap(markTile, dragRoot);
			dragMarkBm.alpha = 0.78;
		} else {
			dragMarkBm = null;
			dragMarkFallback.lineStyle(2.0, 0xFFFFFF, 0.75);
			dragMarkFallback.drawCircle(0, 0, 10.0);
		}

		// 6. Unobtrusive hover tooltip (hidden unless hovering a stage node, pin, or interactive)
		tipRoot = new Object(root);
		tipRoot.visible = false;
		tipBg = new Graphics(tipRoot);
		tipTxt = new Text(assets.cnFont, tipRoot);
		tipTxt.setScale(0.70);
		tipTxt.textAlign = Center;
		tipTxt.textColor = 0xFFFFFF;
		tipTxt.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.95};

		// 7. Compact Gear Settings Popup Modal
		menuRoot = new Object(root);
		menuRoot.visible = false;
		var mDim = new Graphics(menuRoot);
		mDim.beginFill(0x000000, 0.54);
		mDim.drawRect(0, 0, LevelRenderer.VIEW_WIDTH, LevelRenderer.VIEW_HEIGHT);
		mDim.endFill();

		var mForm = new ScaleGrid(assets.uiForm, 10, 10, menuRoot);
		mForm.setPosition(292, 92);
		mForm.width = 440;
		mForm.height = 416;

		menuTitleTxt = new Text(assets.cnFont, menuRoot);
		menuTitleTxt.setPosition(512, 110);
		menuTitleTxt.setScale(0.84);
		menuTitleTxt.textAlign = Center;
		menuTitleTxt.textColor = 0xFFE680;
		menuTitleTxt.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.95};

		// Difficulty selector row (Bronze = Easy, Silver = Normal, Gold = Hard)
		var diffLabel = new Text(assets.cnFont, menuRoot);
		diffLabel.text = "难度：";
		diffLabel.setPosition(324, 152);
		diffLabel.setScale(0.68);
		diffLabel.textColor = 0xEFEFEF;
		diffLabel.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.95};

		addDifficultyBtn(DIFF_EASY, 384, 144, 100, 34, "简单(铜)");
		addDifficultyBtn(DIFF_NORMAL, 492, 144, 100, 34, "普通(银)");
		addDifficultyBtn(DIFF_HARD, 600, 144, 100, 34, "困难(金)");

		menuListRoot = new Object(menuRoot);
	}

	function initMapConfigs():Void {
		mapConfigs.set(MAP_GENSOKYO, {
			id: MAP_GENSOKYO,
			chapterId: MAP_GENSOKYO,
			title: "幻想乡 · 世界地图",
			bgmTrack: "gensokyo_map",
			bgColor: 0x7F7F7F,
			width: 1020.0,
			height: 600.0,
			boundsCenterX: 0.0,
			boundsCenterY: 0.0,
			landX: 0.0,
			landY: 0.0,
			landScale: 1.0,
			defaultZoom: 1.01,
			primaryTalkGroup: "mvz2:entered_gensokyo"
		});
		mapConfigs.set(MAP_HALLOWEEN, {
			id: MAP_HALLOWEEN,
			chapterId: MAP_HALLOWEEN,
			title: "第一章 · 万圣夜",
			bgmTrack: "halloween_map",
			bgColor: 0x00001A,
			width: 1320.0,
			height: 984.0,
			boundsCenterX: 0.0,
			boundsCenterY: -120.0,
			landX: 0.0,
			landY: -120.0,
			landScale: 1.0,
			defaultZoom: 1.12,
			primaryTalkGroup: "mvz2:halloween_1"
		});
		mapConfigs.set(MAP_DREAM, {
			id: MAP_DREAM,
			chapterId: MAP_DREAM,
			title: "第二章 · 梦境世界",
			bgmTrack: "dream_map",
			bgColor: 0x000E24,
			width: 3200.0,
			height: 2400.0,
			boundsCenterX: 0.0,
			boundsCenterY: 0.0,
			landX: 0.0,
			landY: -120.0,
			landScale: 1.0,
			defaultZoom: 1.0,
			primaryTalkGroup: "mvz2:dream_1"
		});
		mapConfigs.set(MAP_NIGHTMARE, {
			id: MAP_NIGHTMARE,
			chapterId: MAP_DREAM,
			title: "第二章 · 梦魇世界",
			bgmTrack: "nightmare_map",
			bgColor: 0x24000E,
			width: 3200.0,
			height: 2400.0,
			boundsCenterX: 0.0,
			boundsCenterY: 0.0,
			landX: 0.0,
			landY: -120.0,
			landScale: 1.0,
			defaultZoom: 1.0,
			primaryTalkGroup: "mvz2:dream_11"
		});
		mapConfigs.set(MAP_CASTLE, {
			id: MAP_CASTLE,
			chapterId: MAP_CASTLE,
			title: "第三章 · 辉针城",
			bgmTrack: "castle_map",
			bgColor: 0x552400,
			width: 4080.0,
			height: 2400.0,
			boundsCenterX: 0.0,
			boundsCenterY: 0.0,
			landX: 0.0,
			landY: 0.0,
			landScale: 1.0,
			defaultZoom: 0.90,
			primaryTalkGroup: "mvz2:castle_1"
		});
		mapConfigs.set(MAP_MAUSOLEUM, {
			id: MAP_MAUSOLEUM,
			chapterId: MAP_MAUSOLEUM,
			title: "第四章 · 梦殿大祀庙",
			bgmTrack: "mausoleum_map",
			bgColor: 0x18255E,
			width: 3200.0,
			height: 2400.0,
			boundsCenterX: 0.0,
			boundsCenterY: 0.0,
			landX: 0.0,
			landY: 0.0,
			landScale: 2.0,
			defaultZoom: 0.95,
			primaryTalkGroup: "mvz2:mausoleum_1"
		});
		mapConfigs.set(MAP_SHIP, {
			id: MAP_SHIP,
			chapterId: MAP_SHIP,
			title: "第五章 · 圣辇船",
			bgmTrack: "ship_map",
			bgColor: 0xA4D8F0,
			width: 4200.0,
			height: 3600.0,
			boundsCenterX: 0.0,
			boundsCenterY: 0.0,
			landX: 0.0,
			landY: -120.0,
			landScale: 1.0,
			defaultZoom: 0.85,
			primaryTalkGroup: "mvz2:ship_1"
		});
		mapConfigs.set(MAP_PALACE, {
			id: MAP_PALACE,
			chapterId: MAP_PALACE,
			title: "第六章 · 地灵殿",
			bgmTrack: "palace_map",
			bgColor: 0x000000,
			width: 3200.0,
			height: 2400.0,
			boundsCenterX: 0.0,
			boundsCenterY: 0.0,
			landX: 0.0,
			landY: 0.0,
			landScale: 2.0,
			defaultZoom: 1.0,
			primaryTalkGroup: "mvz2:palace_1"
		});
		mapConfigs.set(MAP_MOUNTAIN, {
			id: MAP_MOUNTAIN,
			chapterId: MAP_MOUNTAIN,
			title: "第七章 · 妖怪之山",
			bgmTrack: "mountain_map",
			bgColor: 0x000000,
			width: 3200.0,
			height: 2400.0,
			boundsCenterX: 0.0,
			boundsCenterY: 0.0,
			landX: 0.0,
			landY: 0.0,
			landScale: 2.0,
			defaultZoom: 1.0,
			primaryTalkGroup: "mvz2:mountain_1"
		});
	}

	function addHudButton(id:String, x:Float, y:Float, w:Float, h:Float, label:Null<String>, icon:Null<Tile>):Void {
		var obj = new Object(root);
		var bg = new ScaleGrid(assets.uiButton, 6, 6, obj);
		bg.setPosition(x, y);
		bg.width = w;
		bg.height = h;

		var labelTxt:Null<Text> = null;
		if (label != null) {
			labelTxt = new Text(assets.cnFont, obj);
			labelTxt.text = label;
			labelTxt.setPosition(x + w * 0.5, y + (h - 17.0) * 0.5);
			labelTxt.setScale(0.70);
			labelTxt.textAlign = Center;
			labelTxt.textColor = 0xFFFFFF;
			labelTxt.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.95};
		}

		var iconBm:Null<Bitmap> = null;
		if (icon != null) {
			iconBm = new Bitmap(icon, obj);
			iconBm.setPosition(x + w * 0.5, y + h * 0.5);
			var sc = 30.0 / Math.max(1.0, Math.max(icon.width, icon.height));
			iconBm.setScale(sc);
		}

		hudButtons.push({
			id: id,
			x: x,
			y: y,
			w: w,
			h: h,
			obj: obj,
			bg: bg,
			labelTxt: labelTxt,
			iconBm: iconBm
		});
	}

	function addDifficultyBtn(diff:String, x:Float, y:Float, w:Float, h:Float, label:String):Void {
		var bg = new ScaleGrid(assets.uiButton, 6, 6, menuRoot);
		bg.setPosition(x, y);
		bg.width = w;
		bg.height = h;

		var t = new Text(assets.cnFont, menuRoot);
		t.text = label;
		t.setPosition(x + w * 0.5, y + (h - 15.0) * 0.5);
		t.setScale(0.64);
		t.textAlign = Center;
		t.textColor = 0xFFFFFF;
		t.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.95};

		diffBtns.push({diff: diff, x: x, y: y, w: w, h: h, bg: bg, txt: t});
	}

	function rebuildGearMenu():Void {
		menuListRoot.removeChildren();
		menuBtns.resize(0);

		menuTitleTxt.text = activeConfig.title + " · 地图菜单";
		refreshDifficultyButtons();

		var y = 192.0;
		var step = 42.0;

		if (currentMapId != MAP_GENSOKYO) {
			addMenuBtn("gensokyo", 342, y, 340, 36, "前往：幻想乡世界地图", true);
			y += step;
		}
		if (currentMapId == MAP_DREAM || currentMapId == MAP_NIGHTMARE) {
			var nmUnlocked = isNightmareUnlocked();
			var nmLabel = currentMapId == MAP_NIGHTMARE ? "切换回：梦境世界" : (nmUnlocked ? "切换至：梦魇世界" : "梦魇世界（需通关 2-11）");
			addMenuBtn("toggle_nightmare", 342, y, 340, 36, nmLabel, nmUnlocked);
			y += step;
		}
		addMenuBtn("prologue", 342, y, 340, 36, "重玩：序章 · 白昼草坪", true);
		y += step;
		addMenuBtn("replay", 342, y, 340, 36, currentMapId == MAP_GENSOKYO ? "重温：初入幻想乡剧情" : "重温：本章开场剧情", true);
		y += step;
		addMenuBtn("store", 342, y, 164, 36, "香霖堂商店", true);
		addMenuBtn("almanac", 518, y, 164, 36, "图鉴", true);
		y += step;
		addMenuBtn("mainmenu", 342, y, 164, 36, "返回主菜单", true);
		addMenuBtn("close", 518, y, 164, 36, "继续浏览地图", true);
	}

	function addMenuBtn(id:String, x:Float, y:Float, w:Float, h:Float, label:String, enabled:Bool):Void {
		var bg = new ScaleGrid(enabled ? assets.uiButton : assets.uiButtonDisabled, 8, 8, menuListRoot);
		bg.setPosition(x, y);
		bg.width = w;
		bg.height = h;
		var t = new Text(assets.cnFont, menuListRoot);
		t.text = label;
		t.setPosition(x + w * 0.5, y + (h - 16.0) * 0.5);
		t.setScale(0.68);
		t.textAlign = Center;
		t.textColor = enabled ? 0xFFFFFF : 0x999999;
		t.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.95};
		menuBtns.push({id: id, x: x, y: y, w: w, h: h, bg: bg, enabled: enabled});
	}

	function refreshDifficultyButtons():Void {
		for (db in diffBtns) {
			var selected = (db.diff == currentDifficulty);
			db.bg.tile = selected ? assets.uiButtonHighlight : assets.uiButton;
			db.txt.textColor = switch (db.diff) {
				case DIFF_EASY: selected ? 0xFFBB77 : 0xDDDDDD;
				case DIFF_HARD: selected ? 0xFFE666 : 0xDDDDDD;
				default: selected ? 0xAADDFF : 0xDDDDDD;
			};
		}
	}

	public function setStageDifficulty(stageId:String, difficulty:String):Void {
		if (stageId == null || stageId.length == 0) return;
		var fullId = normalizeId(stageId);
		stageDifficulties.set(fullId, normalizeDifficulty(difficulty));
	}

	public function getMapBgm(mapId:String):String {
		var norm = normalizeMapId(mapId);
		var cfg = mapConfigs.get(norm);
		return cfg != null ? cfg.bgmTrack : "halloween_map";
	}

	/**
	 * Returns the first unseen MVZ2 map lore talk for `mapId` (e.g. Gensokyo `entered_gensokyo`),
	 * or `""` if none applies.
	 */
	public function getPendingMapTalk(mapId:String):String {
		var norm = normalizeMapId(mapId);
		if (norm == MAP_GENSOKYO) {
			if (!save.hasSeenTalk("mvz2:entered_gensokyo") && assets.talkDb.getGroup("mvz2:entered_gensokyo") != null) {
				return "mvz2:entered_gensokyo";
			}
			if (save.hasSeenTalk("mvz2:kourindou_visited") && !save.isChapterUnlocked(MAP_CASTLE)
				&& !save.hasSeenTalk("mvz2:exited_kourindou") && assets.talkDb.getGroup("mvz2:exited_kourindou") != null) {
				return "mvz2:exited_kourindou";
			}
			if (save.hasSeenTalk("mvz2:kourindou_visited_mausoleum_1") && !save.isChapterUnlocked(MAP_MAUSOLEUM)
				&& !save.hasSeenTalk("mvz2:exited_kourindou_mausoleum") && assets.talkDb.getGroup("mvz2:exited_kourindou_mausoleum") != null) {
				return "mvz2:exited_kourindou_mausoleum";
			}
		}
		return "";
	}

	/**
	 * Opens any supported map: "gensokyo", "halloween", "dream", "nightmare",
	 * "castle", "mausoleum", "ship", "palace", or "mountain".
	 */
	public function open(mapId:String):Void {
		var prevMapId = isOpen ? currentMapId : "";
		var norm = normalizeMapId(mapId);
		var cfg = mapConfigs.get(norm);
		if (cfg == null) {
			norm = MAP_HALLOWEEN;
			cfg = mapConfigs.get(MAP_HALLOWEEN);
		}

		if (prevMapId == MAP_GENSOKYO && norm != MAP_GENSOKYO) {
			enteredFromGensokyo = true;
		} else if (norm == MAP_GENSOKYO) {
			enteredFromGensokyo = false;
		}

		currentMapId = norm;
		currentChapter = cfg.chapterId;
		if (norm == MAP_NIGHTMARE) {
			isNightmare = true;
		} else if (norm == MAP_DREAM) {
			isNightmare = false;
		}

		activeConfig = cfg;
		isOpen = true;
		menuOpen = false;
		menuRoot.visible = false;
		dragging = false;
		dragRoot.visible = false;
		tipRoot.visible = false;
		root.visible = true;

		// Redraw map sky background
		bgGfx.clear();
		bgGfx.beginFill(cfg.bgColor, 1.0);
		bgGfx.drawRect(0, 0, LevelRenderer.VIEW_WIDTH, LevelRenderer.VIEW_HEIGHT);
		bgGfx.endFill();

		// Update title badge & controls hint
		titleTxt.text = cfg.title;
		var titleW = titleTxt.textWidth * 0.76 + 24.0;
		titleBg.clear();
		titleBg.beginFill(0x0C0F1D, 0.72);
		titleBg.lineStyle(1.5, 0xFFE680, 0.65);
		titleBg.drawRoundedRect(110.0, 16.0, titleW, 36.0, 6);
		titleBg.endFill();

		if (norm == MAP_GENSOKYO) {
			hintTxt.text = "点击图钉进入章节或香霖堂\n滚轮缩放 · 右键/WASD 平移";
		} else {
			hintTxt.text = "按住右键拖动以移动视图\n滚轮以缩放视图";
		}

		// Show/hide World Map shortcut button (hidden when already on Gensokyo)
		for (hb in hudButtons) {
			if (hb.id == "worldmap") {
				hb.obj.visible = (norm != MAP_GENSOKYO);
			}
		}

		// Rebuild visual scene for the selected map
		rebuildScene();
		rebuildGearMenu();

		// Focus camera cleanly
		zoom = cfg.defaultZoom;
		if (norm == MAP_GENSOKYO) {
			camX = 0.0;
			camY = 0.0;
		} else if (nodes.length > 0) {
			var focus = nodes[nodes.length - 1];
			var foundNext = false;
			for (node in nodes) {
				if (node.shortLabel != "∞" && node.unlocked && !node.cleared) {
					focus = node;
					foundNext = true;
					break;
				}
			}
			if (!foundNext) {
				// If every stage is locked (e.g. direct preview), center on node 1; if all cleared, center on endless/boss
				var anyUnlocked = false;
				for (node in nodes) {
					if (node.unlocked) {
						anyUnlocked = true;
						break;
					}
				}
				if (!anyUnlocked) focus = nodes[0];
			}
			camX = focus.wx;
			camY = focus.wy;
		} else {
			camX = cfg.boundsCenterX;
			camY = cfg.boundsCenterY;
		}
		applyCamera();

		if (onMapChanged != null) {
			onMapChanged(currentMapId, cfg.bgmTrack);
		}
	}

	public function toggleNightmare():Void {
		if (currentMapId == MAP_NIGHTMARE) {
			isNightmare = false;
			open(MAP_DREAM);
		} else {
			isNightmare = true;
			open(MAP_NIGHTMARE);
		}
	}

	public function showEnteringStage():Void {
		dragging = false;
		dragRoot.visible = false;
		tipRoot.visible = false;
		hintTxt.text = "正在进入关卡……";
	}

	public function close():Void {
		isOpen = false;
		menuOpen = false;
		menuRoot.visible = false;
		dragging = false;
		dragRoot.visible = false;
		tipRoot.visible = false;
		root.visible = false;
	}

	function applyCamera():Void {
		var minZoomX = LevelRenderer.VIEW_WIDTH / Math.max(1.0, activeConfig.width);
		var minZoomY = LevelRenderer.VIEW_HEIGHT / Math.max(1.0, activeConfig.height);
		var minZoom = Math.max(minZoomX, minZoomY);
		var maxZoom = Math.max(minZoom, MAX_ZOOM);

		if (zoom < minZoom) zoom = minZoom;
		if (zoom > maxZoom) zoom = maxZoom;

		var halfW = (LevelRenderer.VIEW_WIDTH * 0.5) / zoom;
		var halfH = (LevelRenderer.VIEW_HEIGHT * 0.5) / zoom;
		var minX = activeConfig.boundsCenterX - activeConfig.width * 0.5 + halfW;
		var maxX = activeConfig.boundsCenterX + activeConfig.width * 0.5 - halfW;
		var minY = activeConfig.boundsCenterY - activeConfig.height * 0.5 + halfH;
		var maxY = activeConfig.boundsCenterY + activeConfig.height * 0.5 - halfH;

		if (minX > maxX) {
			camX = activeConfig.boundsCenterX;
		} else {
			if (camX < minX) camX = minX;
			if (camX > maxX) camX = maxX;
		}
		if (minY > maxY) {
			camY = activeConfig.boundsCenterY;
		} else {
			if (camY < minY) camY = minY;
			if (camY > maxY) camY = maxY;
		}

		mapCamera.setScale(zoom);
		mapWorld.setPosition(-camX, -camY);
	}

	public function onRightDown(mx:Float, my:Float):Void {
		if (!isOpen || menuOpen) return;
		dragging = true;
		dragStartX = mx;
		dragStartY = my;
		dragLastX = mx;
		dragLastY = my;
		dragRoot.visible = true;
		dragRoot.setPosition(mx, my);
		dragArrowGfx.clear();
	}

	public function onRightUp():Void {
		dragging = false;
		dragRoot.visible = false;
		dragArrowGfx.clear();
	}

	public function onMouseMove(mx:Float, my:Float):Void {
		if (!isOpen || !dragging) return;
		var dx = (mx - dragLastX) / zoom;
		var dy = (my - dragLastY) / zoom;
		dragLastX = mx;
		dragLastY = my;
		camX -= dx;
		camY -= dy;
		applyCamera();

		// Draw subtle drag direction line from anchor to cursor
		dragArrowGfx.clear();
		var vx = mx - dragStartX;
		var vy = my - dragStartY;
		var len = Math.sqrt(vx * vx + vy * vy);
		if (len > 8.0) {
			dragArrowGfx.lineStyle(2.0, 0xFFE680, 0.72);
			dragArrowGfx.moveTo(0, 0);
			dragArrowGfx.lineTo(vx, vy);
		}
	}

	public function onWheel(delta:Float):Void {
		if (!isOpen || menuOpen) return;
		if (delta != 0.0) {
			zoom *= (delta > 0 ? 0.90 : 1.11);
		}
		applyCamera();
	}

	function screenToMapWorld(mx:Float, my:Float):{wx:Float, wy:Float} {
		return {
			wx: (mx - LevelRenderer.VIEW_WIDTH * 0.5) / zoom + camX,
			wy: (my - LevelRenderer.VIEW_HEIGHT * 0.5) / zoom + camY
		};
	}

	// =========================================================================
	// Scene Construction (Map Land, Backdrops, Props, Pins, Interactives, Nodes)
	// =========================================================================

	function rebuildScene():Void {
		backdropRoot.removeChildren();
		landRoot.removeChildren();
		decoRoot.removeChildren();
		interactRoot.removeChildren();
		nodesRoot.removeChildren();
		nodes.resize(0);
		pins.resize(0);
		interactives.resize(0);
		keyArrowObj = null;

		buildMapBackdrop(currentMapId);
		buildMapLand(currentMapId);

		if (currentMapId == MAP_GENSOKYO) {
			buildGensokyoPins();
		} else {
			buildChapterProps(currentMapId);
			buildChapterInteractives(currentMapId);
			buildChapterNodes(currentMapId);
		}
	}

	function buildMapBackdrop(mapId:String):Void {
		if (mapId == MAP_DREAM || mapId == MAP_NIGHTMARE) {
			var isNm = (mapId == MAP_NIGHTMARE);
			// Exact dream_base.prefab dream bubbles + Sleepenser!
			var bubbleTile = tryLoadCachedTile("sprites/map/dream/bubble.png", true);
			if (bubbleTile != null) {
				var bubbles = [
					{x: 0.0, y: -100.0, sx: 8.0, sy: 6.0},
					{x: -700.0, y: 600.0, sx: 1.0, sy: 0.75},
					{x: -900.0, y: 700.0, sx: 0.5, sy: 0.375}
				];
				for (b in bubbles) {
					var bm = new Bitmap(bubbleTile, backdropRoot);
					bm.setPosition(b.x, b.y);
					bm.scaleX = b.sx;
					bm.scaleY = b.sy;
					if (isNm) {
						bm.color.set(0.62, 0.14, 0.24, 0.65);
					} else {
						bm.color.set(0.55, 0.72, 1.0, 0.38);
					}
				}
			}
			var slPath = isNm ? "sprites/map/dream/nightmare_sleepenser.png" : "sprites/map/dream/sleepenser.png";
			var slTile = tryLoadCachedTile(slPath, true);
			if (slTile != null) {
				var sl = new Bitmap(slTile, backdropRoot);
				sl.setPosition(-1000.0, 800.0);
			}
		} else if (mapId == MAP_SHIP) {
			// Exact ship.prefab EndShip island at (1500, 1000)
			var endShipTile = tryLoadCachedTile("sprites/map/ship/end_ship.png", true);
			if (endShipTile != null) {
				var es = new Bitmap(endShipTile, backdropRoot);
				es.setPosition(1500.0, 1000.0);
			}
		}
	}

	function buildMapLand(mapId:String):Void {
		var tile = loadMapBackgroundTile(mapId);
		if (tile != null) {
			var bm = new Bitmap(tile, landRoot);
			bm.setPosition(activeConfig.landX, activeConfig.landY);
			bm.setScale(activeConfig.landScale);
			if (mapId == MAP_NIGHTMARE && nightmareFallbackUsed) {
				// Graceful crimson tint if nightmare.png was not yet extracted
				bm.color.set(0.72, 0.28, 0.42, 1.0);
			}
		} else {
			// Clean procedural fallback island when PNG is absent
			var g = new Graphics(landRoot);
			g.beginFill(0x23293E, 0.92);
			g.lineStyle(4.0, 0xFFE680, 0.65);
			g.drawRoundedRect(
				activeConfig.boundsCenterX - activeConfig.width * 0.44,
				activeConfig.boundsCenterY - activeConfig.height * 0.42,
				activeConfig.width * 0.88,
				activeConfig.height * 0.84,
				36
			);
			g.endFill();
		}
	}

	function loadMapBackgroundTile(mapId:String):Null<Tile> {
		var cacheKey = "__map_bg__:" + mapId;
		if (tileCache.exists(cacheKey)) return tileCache.get(cacheKey);

		var tile:Null<Tile> = null;
		var candidates:Array<String> = switch (mapId) {
			case MAP_NIGHTMARE:
				["sprites/map/nightmare.png", "sprites/map/dream/nightmare.png", "sprites/map/dream.png", "sprites/map/dream/map.png"];
			case MAP_SHIP:
				["sprites/map/ship.png", "sprites/map/ship/ship.png"];
			default:
				['sprites/map/$mapId.png', 'sprites/map/$mapId/map.png'];
		};

		// Prefer already-loaded AssetBank mapBackgrounds first (except nightmare which prefers nightmare.png)
		if (mapId != MAP_NIGHTMARE && assets.mapBackgrounds.exists(mapId)) {
			var existing = assets.mapBackgrounds.get(mapId);
			if (existing != null) {
				tile = existing.clone();
				tile.setCenterRatio(0.5, 0.5);
			}
		}

		if (tile == null) {
			for (path in candidates) {
				var loaded = tryLoadTileRaw(path);
				if (loaded != null) {
					tile = loaded.clone();
					tile.setCenterRatio(0.5, 0.5);
					if (mapId == MAP_NIGHTMARE && path.indexOf("nightmare") < 0) {
						nightmareFallbackUsed = true;
					}
					break;
				}
			}
		}

		if (tile == null && mapId == MAP_NIGHTMARE && assets.mapBackgrounds.exists(MAP_DREAM)) {
			var dreamTile = assets.mapBackgrounds.get(MAP_DREAM);
			if (dreamTile != null) {
				tile = dreamTile.clone();
				tile.setCenterRatio(0.5, 0.5);
				nightmareFallbackUsed = true;
			}
		}

		tileCache.set(cacheKey, tile);
		return tile;
	}

	function buildGensokyoPins():Void {
		// Exact gensokyo.prefab 100-PPU Y-down coordinates (from board #18)
		var specs = [
			{id: "halloween", target: MAP_HALLOWEEN, isStore: false, label: "第一章 · 万圣夜", wx: -350.0, wy: -150.0},
			{id: "dream", target: MAP_DREAM, isStore: false, label: "第二章 · 梦境世界", wx: -270.0, wy: -150.0},
			{id: "castle", target: MAP_CASTLE, isStore: false, label: "第三章 · 辉针城", wx: -76.0, wy: -209.0},
			{id: "mausoleum", target: MAP_MAUSOLEUM, isStore: false, label: "第四章 · 梦殿大祀庙", wx: -85.0, wy: 243.0},
			{id: "ship", target: MAP_SHIP, isStore: false, label: "第五章 · 圣辇船", wx: 82.0, wy: -197.0},
			{id: "palace", target: MAP_PALACE, isStore: false, label: "第六章 · 地灵殿", wx: -0.1, wy: -81.4},
			{id: "mountain", target: MAP_MOUNTAIN, isStore: false, label: "第七章 · 妖怪之山", wx: -150.8, wy: -41.0},
			{id: "kourindou", target: "", isStore: true, label: "香霖堂商店", wx: 75.0, wy: 39.0}
		];

		for (sp in specs) {
			var unlocked = isPinUnlocked(sp.id);
			var sub = if (sp.isStore) {
				unlocked ? "购买制品、蓝图槽与道具" : "推进主线以开启香霖堂";
			} else if (unlocked) {
				var clearedCount = countChapterClears(sp.target);
				'点击进入地图 · 进度 $clearedCount/11';
			} else {
				"未解锁 · 请先通关上一章";
			};

			var pObj = new Object(interactRoot);
			pObj.setPosition(sp.wx, sp.wy);

			var pinTile = tryLoadCachedTile('sprites/map/gensokyo/pins/${sp.id}.png', true);
			var iconBm:Null<Bitmap> = null;
			var fallbackGfx:Null<Graphics> = null;
			var baseScale = 0.72;

			if (pinTile != null) {
				iconBm = new Bitmap(pinTile, pObj);
				iconBm.setScale(baseScale);
				if (!unlocked) {
					iconBm.color.set(0.42, 0.42, 0.46, 0.85);
				}
			} else {
				fallbackGfx = new Graphics(pObj);
				var fill = !unlocked ? 0x55555E : (sp.isStore ? 0xE6A832 : 0x3D9EFF);
				fallbackGfx.beginFill(fill, 0.95);
				fallbackGfx.lineStyle(2.5, 0xFFFFFF, 0.92);
				fallbackGfx.drawCircle(0, 0, 20.0);
				fallbackGfx.endFill();
				baseScale = 1.0;
			}

			// Compact pin caption pill underneath pin icon
			var tagTxt = new Text(assets.cnFont, pObj);
			tagTxt.text = sp.isStore ? "香霖堂" : shortChapterName(sp.target);
			tagTxt.setPosition(0, 28);
			tagTxt.setScale(0.56);
			tagTxt.textAlign = Center;
			tagTxt.textColor = unlocked ? (sp.isStore ? 0xFFE680 : 0xFFFFFF) : 0xAAAAAA;
			tagTxt.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.95};

			if (!unlocked) {
				var lockBadge = new Graphics(pObj);
				lockBadge.beginFill(0x181822, 0.85);
				lockBadge.lineStyle(1.5, 0xBBBBCC, 0.9);
				lockBadge.drawCircle(16, -16, 8.0);
				lockBadge.endFill();
				var lockTxt = new Text(assets.cnFont, pObj);
				lockTxt.text = "锁";
				lockTxt.setPosition(16, -22);
				lockTxt.setScale(0.42);
				lockTxt.textAlign = Center;
				lockTxt.textColor = 0xDDDDDD;
			}

			pins.push({
				id: sp.id,
				targetMapId: sp.target,
				isStore: sp.isStore,
				label: sp.label,
				subtitle: sub,
				unlocked: unlocked,
				wx: sp.wx,
				wy: sp.wy,
				pinObj: pObj,
				iconBm: iconBm,
				fallbackGfx: fallbackGfx,
				baseScale: baseScale
			});
		}
	}

	function buildChapterInteractives(mapId:String):Void {
		if (mapId == MAP_HALLOWEEN) {
			var keyUnlocked = save.isStageCleared(VanillaIDs.STAGE_HALLOWEEN_11) || save.isChapterUnlocked(MAP_DREAM);
			if (keyUnlocked) {
				addDreamKeyInteractive(563.0, -140.0, "梦境钥匙", "前往第二章 · 梦境世界");
				// Exact halloween.prefab KeyArrow (563, -204) shown before Dream is entered!
				if (!save.isChapterUnlocked(MAP_DREAM)) {
					var arrowObj = new Object(interactRoot);
					arrowObj.setPosition(563.0, -204.0);
					var g = new Graphics(arrowObj);
					g.beginFill(0xFFE660, 0.95);
					g.lineStyle(2.0, 0x000000, 0.85);
					g.moveTo(0, 14);
					g.lineTo(-11, -2);
					g.lineTo(-4, -2);
					g.lineTo(-4, -14);
					g.lineTo(4, -14);
					g.lineTo(4, -2);
					g.lineTo(11, -2);
					g.lineTo(0, 14);
					g.endFill();
					keyArrowObj = arrowObj;
					keyArrowBaseY = -204.0;
				}
			}
		} else if (mapId == MAP_DREAM || mapId == MAP_NIGHTMARE) {
			// Exact dream_base.prefab Key (115, -268) -> returns to Halloween
			addDreamKeyInteractive(115.0, -268.0, "梦境钥匙", "返回第一章 · 万圣夜");

			// Exact dream_base.prefab NightmareBox (-400, 40) -> toggles dream <-> nightmare after Ch2 clear!
			var nmUnlocked = isNightmareUnlocked();
			var isNm = (mapId == MAP_NIGHTMARE);
			var boxPath = isNm ? "sprites/map/dream/nightmare_box_open.png" : "sprites/map/dream/nightmare_box.png";
			var boxTile = tryLoadCachedTile(boxPath, true);

			var obj = new Object(interactRoot);
			obj.setPosition(-400.0, 40.0);

			var bm:Null<Bitmap> = null;
			var fg:Null<Graphics> = null;
			if (boxTile != null) {
				bm = new Bitmap(boxTile, obj);
				if (!nmUnlocked) bm.color.set(0.45, 0.45, 0.50, 0.78);
			} else {
				fg = new Graphics(obj);
				fg.beginFill(isNm ? 0x8A1038 : 0x261B44, 0.95);
				fg.lineStyle(2.5, isNm ? 0xFF5577 : 0x9988FF, 0.95);
				fg.drawRoundedRect(-24, -24, 48, 48, 6);
				fg.endFill();
			}

			var sub = if (!nmUnlocked) {
				"未解锁 · 通关第二章 2-11 后开启";
			} else if (isNm) {
				"点击关闭魔盒，切换回梦境世界";
			} else {
				"点击开启魔盒，切换至梦魇世界";
			};

			interactives.push({
				id: "nightmare_box",
				label: isNm ? "梦魇魔盒（已开启）" : "梦魇魔盒",
				subtitle: sub,
				wx: -400.0,
				wy: 40.0,
				radiusX: 34.0,
				radiusY: 34.0,
				unlocked: nmUnlocked,
				obj: obj,
				bm: bm,
				fallbackGfx: fg,
				baseScale: 1.0
			});
		}
	}

	function addDreamKeyInteractive(wx:Float, wy:Float, label:String, sub:String):Void {
		var obj = new Object(interactRoot);
		obj.setPosition(wx, wy);

		var tile = tryLoadCachedTile("sprites/map/halloween/dream_key_map.png", true);
		if (tile == null && assets.dreamKey != null) tile = assets.dreamKey;

		var bm:Null<Bitmap> = null;
		var fg:Null<Graphics> = null;
		if (tile != null) {
			bm = new Bitmap(tile, obj);
		} else {
			fg = new Graphics(obj);
			fg.beginFill(0xFFD84D, 0.95);
			fg.lineStyle(2.0, 0x332200, 0.9);
			fg.drawCircle(0, -14, 12);
			fg.drawRect(-3, -2, 6, 26);
			fg.drawRect(3, 12, 8, 4);
			fg.drawRect(3, 20, 6, 4);
			fg.endFill();
		}

		interactives.push({
			id: "dream_key",
			label: label,
			subtitle: sub,
			wx: wx,
			wy: wy,
			radiusX: 28.0,
			radiusY: 42.0,
			unlocked: true,
			obj: obj,
			bm: bm,
			fallbackGfx: fg,
			baseScale: 1.0
		});
	}

	function buildChapterProps(mapId:String):Void {
		var chapterId = mapId == MAP_NIGHTMARE ? MAP_DREAM : mapId;
		var props = getChapterProps(chapterId);
		for (pr in props) {
			if (!isContraptionPropUnlocked(chapterId, pr.contraptionId)) continue;
			if (chapterId == MAP_HALLOWEEN) {
				var p = assets.buildContraptionPreview(pr.contraptionId, decoRoot, 44.0 * pr.scale);
				p.setPosition(pr.wx, pr.wy);
				if (pr.flipX) p.scaleX = -Math.abs(p.scaleX);
			} else {
				var propTile = loadPropTile(pr.shortId);
				if (propTile != null) {
					var bm = new Bitmap(propTile, decoRoot);
					bm.setPosition(pr.wx, pr.wy);
					var maxDim = Math.max(1.0, Math.max(propTile.width, propTile.height));
					var sc = (48.0 / maxDim) * pr.scale;
					bm.scaleX = pr.flipX ? -sc : sc;
					bm.scaleY = sc;
				}
			}
		}
	}

	function loadPropTile(shortId:String):Null<Tile> {
		var cacheKey = "__prop__:" + shortId;
		if (tileCache.exists(cacheKey)) return tileCache.get(cacheKey);

		var tile:Null<Tile> = null;
		var raw = tryLoadTileRaw('sprites/entity/contraption/$shortId.png');
		if (raw != null) {
			// Many contraption sheets are horizontal strips (e.g. 128x64, 192x64, 256x64); slice frame 0 cleanly
			if (raw.width >= raw.height * 1.85 && raw.height > 0) {
				var cellW = Math.min(raw.width, raw.height);
				tile = raw.sub(0, 0, cellW, raw.height, -cellW * 0.5, -raw.height * 0.5);
			} else if (raw.width == 192 && raw.height == 128) {
				tile = raw.sub(0, 0, 64, 64, -32, -32);
			} else {
				tile = raw.clone();
				tile.setCenterRatio(0.5, 0.5);
			}
		} else {
			var bp = tryLoadTileRaw('sprites/mobile_blueprint/$shortId.png');
			if (bp != null) {
				tile = bp.clone();
				tile.setCenterRatio(0.5, 0.5);
			}
		}
		tileCache.set(cacheKey, tile);
		return tile;
	}

	function buildChapterNodes(mapId:String):Void {
		var chapterId = mapId == MAP_NIGHTMARE ? MAP_DREAM : mapId;
		var specs = getChapterStageSpecs(chapterId);

		for (sp in specs) {
			var stage = assets.talkDb.getStage(sp.stageId);
			var stageType = (stage != null && stage.stageType.length > 0) ? stage.stageType : sp.fallbackType;
			var unlocked = isStageUnlocked(chapterId, sp.stageIndex, sp.stageId, stage);
			var cleared = (sp.shortLabel != "∞") && save.isStageCleared(sp.stageId);
			var diff = getClearedDifficulty(sp.stageId, cleared);

			var nObj = new Object(nodesRoot);
			nObj.setPosition(sp.wx, sp.wy);

			// Exact MapButton.prefab + MapButtonBorder.prefab assembly (centered pivots):
			// Back (y=+1), Bottom tray (y=+10), Button cap (y=0), Fore rim (y=+14)
			var layers = switch (diff) {
				case DIFF_EASY: assets.mapNodeBronze;
				case DIFF_HARD: assets.mapNodeGold;
				default: assets.mapNodeSilver;
			};

			var backRim = new Bitmap(layers[0], nObj);
			backRim.y = 1.0;

			var trayBm = new Bitmap(layers[1], nObj);
			trayBm.y = 10.0;

			var capBm = new Bitmap(assets.mapNodeBase, nObj);
			capBm.y = 0.0;

			// Exact MVZ2 MapController 6-state button color palette
			var color = !unlocked ? 0x808080 : switch (stageType) {
				case "minigame" | "puzzle": 0xFFEB04;
				case "boss": 0xFF0000;
				case "endless": 0xFF00FF;
				default: cleared ? 0x0080FF : 0x00FF00;
			};
			var r = ((color >> 16) & 0xFF) / 255.0;
			var g = ((color >> 8) & 0xFF) / 255.0;
			var b = (color & 0xFF) / 255.0;
			capBm.color.set(r, g, b, 1.0);

			var frontRim = new Bitmap(layers[2], nObj);
			frontRim.y = 14.0;

			var txt = new Text(assets.cnFont, nObj);
			txt.text = sp.shortLabel;
			txt.setPosition(1, -14);
			txt.setScale(0.72);
			txt.textAlign = Center;
			txt.textColor = 0xFFFFFF;
			txt.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.95};

			nodes.push({
				areaId: sp.areaId,
				stageId: sp.stageId,
				shortLabel: sp.shortLabel,
				stageIndex: sp.stageIndex,
				unlocked: unlocked,
				cleared: cleared,
				stageType: stageType,
				difficulty: diff,
				title: sp.title,
				subtitle: sp.sub,
				wx: sp.wx,
				wy: sp.wy,
				nodeObj: nObj,
				capBm: capBm,
				numTxt: txt,
				baseR: r,
				baseG: g,
				baseB: b
			});
		}
	}

	// =========================================================================
	// Input & Update Loop
	// =========================================================================

	public function handleEscape():Bool {
		if (!isOpen) return false;
		if (menuOpen) {
			menuOpen = false;
			menuRoot.visible = false;
			return true;
		}
		handleBackAction();
		return true;
	}

	function handleBackAction():Void {
		if (currentMapId != MAP_GENSOKYO && shouldBackReturnToGensokyo()) {
			open(MAP_GENSOKYO);
		} else if (onBackToMenu != null) {
			onBackToMenu();
		}
	}

	function shouldBackReturnToGensokyo():Bool {
		if (enteredFromGensokyo) return true;
		// Chapters 3-7 live on the Gensokyo hub; Ch1-Ch2 also return to Gensokyo once Gensokyo is unlocked
		return currentChapter != MAP_HALLOWEEN && currentChapter != MAP_DREAM
			|| save.isChapterUnlocked(MAP_CASTLE)
			|| save.isStageCleared("mvz2:dream_11");
	}

	public function handleClick(mx:Float, my:Float):String {
		if (!isOpen) return "";

		if (menuOpen) {
			// Difficulty buttons
			for (db in diffBtns) {
				if (hitRect(mx, my, db.x, db.y, db.w, db.h)) {
					if (currentDifficulty != db.diff) {
						currentDifficulty = db.diff;
						refreshDifficultyButtons();
						if (onDifficultyChanged != null) onDifficultyChanged(currentDifficulty);
					}
					return "tap";
				}
			}
			// Menu action buttons
			for (b in menuBtns) {
				if (hitRect(mx, my, b.x, b.y, b.w, b.h)) {
					if (!b.enabled) return "buzzer";
					menuOpen = false;
					menuRoot.visible = false;
					switch (b.id) {
						case "gensokyo":
							open(MAP_GENSOKYO);
							return "travel";
						case "toggle_nightmare":
							toggleNightmare();
							return "travel";
						case "prologue":
							if (onLaunchStage != null) onLaunchStage(VanillaIDs.AREA_DAY, VanillaIDs.STAGE_PROLOGUE, "序章 · 白昼草坪");
							return "";
						case "replay":
							if (onReplayTalk != null && activeConfig.primaryTalkGroup.length > 0) {
								onReplayTalk(activeConfig.primaryTalkGroup);
							}
							return "pick";
						case "store":
							if (onOpenStore != null) onOpenStore();
							return "tap";
						case "almanac":
							if (onOpenAlmanac != null) onOpenAlmanac();
							return "tap";
						case "mainmenu":
							if (onBackToMenu != null) onBackToMenu();
							return "tap";
						default:
							return "tap";
					}
				}
			}
			menuOpen = false;
			menuRoot.visible = false;
			return "tap";
		}

		// Top-left Back button
		if (hitRect(mx, my, backRect.x, backRect.y, backRect.w, backRect.h)) {
			handleBackAction();
			return "tap";
		}

		// Top-right HUD buttons
		for (hb in hudButtons) {
			if (!hb.obj.visible) continue;
			if (hitRect(mx, my, hb.x, hb.y, hb.w, hb.h)) {
				switch (hb.id) {
					case "worldmap":
						open(MAP_GENSOKYO);
						return "travel";
					case "store":
						if (onOpenStore != null) onOpenStore();
						return "tap";
					case "almanac":
						if (onOpenAlmanac != null) onOpenAlmanac();
						return "tap";
					case "gear":
						rebuildGearMenu();
						menuOpen = true;
						menuRoot.visible = true;
						tipRoot.visible = false;
						return "tap";
					default:
				}
			}
		}

		var mw = screenToMapWorld(mx, my);

		// Gensokyo Pins
		if (currentMapId == MAP_GENSOKYO) {
			for (pin in pins) {
				var dx = (mw.wx - pin.wx) / 34.0;
				var dy = (mw.wy - pin.wy) / 34.0;
				if (dx * dx + dy * dy <= 1.0) {
					if (!pin.unlocked) return "buzzer";
					if (pin.isStore) {
						if (onOpenStore != null) onOpenStore();
						return "tap";
					}
					var dest = (pin.targetMapId == MAP_DREAM && isNightmare) ? MAP_NIGHTMARE : pin.targetMapId;
					open(dest);
					return "travel";
				}
			}
			return "";
		}

		// Interactive elements (DreamKey & NightmareBox)
		for (it in interactives) {
			var dx = (mw.wx - it.wx) / it.radiusX;
			var dy = (mw.wy - it.wy) / it.radiusY;
			if (dx * dx + dy * dy <= 1.0) {
				if (!it.unlocked) return "buzzer";
				if (it.id == "dream_key") {
					if (currentMapId == MAP_HALLOWEEN) {
						if (!save.isChapterUnlocked(MAP_DREAM) && onReplayTalk != null && assets.talkDb.getGroup("mvz2:halloween_final") != null) {
							onReplayTalk("mvz2:halloween_final");
							return "pick";
						}
						open(isNightmare ? MAP_NIGHTMARE : MAP_DREAM);
						return "travel";
					} else {
						open(MAP_HALLOWEEN);
						return "travel";
					}
				} else if (it.id == "nightmare_box") {
					toggleNightmare();
					return "travel";
				}
			}
		}

		// Stage nodes (exact ellipse hit-test matching ChapterMapUI)
		for (n in nodes) {
			var dx = (mw.wx - n.wx) / 30.0;
			var dy = (mw.wy - n.wy) / 22.0;
			if (dx * dx + dy * dy <= 1.0) {
				if (!n.unlocked) return "buzzer";
				if (onLaunchStage != null) {
					onLaunchStage(n.areaId, n.stageId, n.title);
				}
				return "";
			}
		}

		return "";
	}

	public function update(mx:Float, my:Float, dt:Float = 0.016):Void {
		if (!isOpen) return;
		var clampedDt = dt > 0.1 ? 0.1 : (dt < 0.0 ? 0.0 : dt);
		animTime += clampedDt;

		if (menuOpen) {
			tipRoot.visible = false;
			for (b in menuBtns) {
				if (!b.enabled) {
					b.bg.tile = assets.uiButtonDisabled;
					continue;
				}
				var h = hitRect(mx, my, b.x, b.y, b.w, b.h);
				b.bg.tile = h ? assets.uiButtonHighlight : assets.uiButton;
			}
			for (db in diffBtns) {
				var h = hitRect(mx, my, db.x, db.y, db.w, db.h);
				db.bg.tile = (db.diff == currentDifficulty || h) ? assets.uiButtonHighlight : assets.uiButton;
			}
			return;
		}

		// WASD / Arrow keyboard panning
		if (keyboardPanEnabled) {
			var panSpd = KEYBOARD_PAN_SPEED * clampedDt / zoom;
			var moved = false;
			if (Key.isDown(Key.LEFT) || Key.isDown(Key.A)) {
				camX -= panSpd;
				moved = true;
			}
			if (Key.isDown(Key.RIGHT) || Key.isDown(Key.D)) {
				camX += panSpd;
				moved = true;
			}
			if (Key.isDown(Key.UP) || Key.isDown(Key.W)) {
				camY -= panSpd;
				moved = true;
			}
			if (Key.isDown(Key.DOWN) || Key.isDown(Key.S)) {
				camY += panSpd;
				moved = true;
			}
			if (moved) applyCamera();
		}

		// Animate bouncing KeyArrow on Halloween if visible
		if (keyArrowObj != null) {
			keyArrowObj.y = keyArrowBaseY + Math.sin(animTime * 5.0) * 6.0;
		}

		// Hover highlights on top HUD buttons
		var overHud = false;
		var bHov = hitRect(mx, my, backRect.x, backRect.y, backRect.w, backRect.h);
		backBm.tile = bHov ? assets.uiMapBackBtnHighlight : assets.uiMapBackBtn;
		if (bHov) overHud = true;

		for (hb in hudButtons) {
			if (!hb.obj.visible) continue;
			var h = hitRect(mx, my, hb.x, hb.y, hb.w, hb.h);
			hb.bg.tile = h ? assets.uiButtonHighlight : assets.uiButton;
			if (h) overHud = true;
		}

		var tipLabel = "";
		var mw = screenToMapWorld(mx, my);

		// Hover Gensokyo Pins
		if (currentMapId == MAP_GENSOKYO) {
			for (pin in pins) {
				var dx = (mw.wx - pin.wx) / 34.0;
				var dy = (mw.wy - pin.wy) / 34.0;
				var hov = !overHud && (dx * dx + dy * dy <= 1.0);
				var sc = pin.baseScale * (hov ? 1.12 : 1.0);
				if (pin.iconBm != null) {
					pin.iconBm.setScale(sc);
					pin.iconBm.y = hov ? -4.0 : 0.0;
				}
				if (pin.fallbackGfx != null) {
					pin.fallbackGfx.setScale(sc);
					pin.fallbackGfx.y = hov ? -4.0 : 0.0;
				}
				if (hov) tipLabel = pin.label + "  —  " + pin.subtitle;
			}
		} else {
			// Hover Interactive elements (DreamKey & NightmareBox)
			for (it in interactives) {
				var dx = (mw.wx - it.wx) / it.radiusX;
				var dy = (mw.wy - it.wy) / it.radiusY;
				var hov = !overHud && (dx * dx + dy * dy <= 1.0);
				var pulse = it.unlocked ? (1.0 + Math.sin(animTime * 3.5) * 0.03) : 1.0;
				var sc = it.baseScale * (hov && it.unlocked ? 1.12 : pulse);
				if (it.bm != null) {
					it.bm.setScale(sc);
					it.bm.y = hov && it.unlocked ? -3.0 : 0.0;
				}
				if (it.fallbackGfx != null) {
					it.fallbackGfx.setScale(sc);
					it.fallbackGfx.y = hov && it.unlocked ? -3.0 : 0.0;
				}
				if (hov) tipLabel = it.label + "  —  " + it.subtitle;
			}

			// Hover Stage Buttons
			for (n in nodes) {
				var dx = (mw.wx - n.wx) / 30.0;
				var dy = (mw.wy - n.wy) / 22.0;
				var hov = !overHud && (dx * dx + dy * dy <= 1.0);
				var activeHov = hov && n.unlocked;
				n.capBm.y = activeHov ? 2.0 : 0.0;
				n.numTxt.y = activeHov ? -12.0 : -14.0;
				var boost = activeHov ? 1.25 : 1.0;
				n.capBm.color.set(
					Math.min(1.0, n.baseR * boost),
					Math.min(1.0, n.baseG * boost),
					Math.min(1.0, n.baseB * boost),
					1.0
				);
				if (hov) {
					if (n.unlocked) {
						var diffTag = if (n.cleared) {
							switch (n.difficulty) {
								case DIFF_EASY: " [已通关·铜]";
								case DIFF_HARD: " [已通关·金]";
								default: " [已通关·银]";
							}
						} else "";
						tipLabel = n.title + diffTag + "  —  " + n.subtitle;
					} else {
						tipLabel = n.title + "（未解锁）";
					}
				}
			}
		}

		// Update hover tooltip
		if (tipLabel.length > 0) {
			tipRoot.visible = true;
			tipTxt.text = tipLabel;
			var tw = tipTxt.textWidth * 0.70 + 32.0;
			if (tw > LevelRenderer.VIEW_WIDTH - 24.0) tw = LevelRenderer.VIEW_WIDTH - 24.0;
			tipBg.clear();
			tipBg.beginFill(0x0E101E, 0.88);
			tipBg.lineStyle(1.5, 0xFFE680, 0.85);
			tipBg.drawRoundedRect(512.0 - tw * 0.5, 550.0, tw, 34.0, 6);
			tipBg.endFill();
			tipTxt.setPosition(512.0, 558.0);
		} else {
			tipRoot.visible = false;
		}
	}

	// =========================================================================
	// Progression, Unlock & Difficulty Helpers
	// =========================================================================

	function isNightmareUnlocked():Bool {
		return save.isStageCleared("mvz2:dream_11")
			|| save.isChapterUnlocked(MAP_CASTLE)
			|| currentMapId == MAP_NIGHTMARE
			|| isNightmare;
	}

	function isPinUnlocked(pinId:String):Bool {
		return switch (pinId) {
			case "halloween": true;
			case "kourindou": true;
			case "dream": save.isChapterUnlocked(MAP_DREAM) || save.isStageCleared(VanillaIDs.STAGE_HALLOWEEN_11);
			case "castle": save.isChapterUnlocked(MAP_CASTLE) || save.isStageCleared("mvz2:dream_11");
			case "mausoleum": save.isChapterUnlocked(MAP_MAUSOLEUM) || save.isStageCleared("mvz2:castle_11");
			case "ship": save.isChapterUnlocked(MAP_SHIP) || save.isStageCleared("mvz2:mausoleum_11");
			case "palace": save.isChapterUnlocked(MAP_PALACE) || save.isStageCleared("mvz2:ship_11");
			case "mountain": save.isChapterUnlocked(MAP_MOUNTAIN) || save.isStageCleared("mvz2:palace_11");
			default: false;
		};
	}

	function isStageUnlocked(chapterId:String, stageIndex:Int, stageId:String, stage:Null<StageMainlineMeta>):Bool {
		if (save.isStageCleared(stageId)) return true;
		if (stage != null && save.isMapStageUnlocked(stage)) return true;

		// Endless node (stageIndex == 0): unlocked once chapter boss (stage 11) is cleared
		if (stageIndex <= 0) {
			return save.isStageCleared('mvz2:${chapterId}_11');
		}

		// Stage 1 of each chapter: unlocked when chapter is unlocked or previous chapter's boss is cleared
		if (stageIndex == 1) {
			if (save.isChapterUnlocked(chapterId)) return true;
			var prevBoss = switch (chapterId) {
				case MAP_HALLOWEEN: VanillaIDs.STAGE_PROLOGUE;
				case MAP_DREAM: VanillaIDs.STAGE_HALLOWEEN_11;
				case MAP_CASTLE: "mvz2:dream_11";
				case MAP_MAUSOLEUM: "mvz2:castle_11";
				case MAP_SHIP: "mvz2:mausoleum_11";
				case MAP_PALACE: "mvz2:ship_11";
				case MAP_MOUNTAIN: "mvz2:palace_11";
				default: "";
			};
			return prevBoss.length > 0 && save.isStageCleared(prevBoss);
		}

		// Stages 2..11: unlock cleanly when previous stage is cleared (also handles kourindou_visited_* gates)
		return save.isStageCleared('mvz2:${chapterId}_${stageIndex - 1}');
	}

	function isContraptionPropUnlocked(chapterId:String, contraptionId:String):Bool {
		if (save.isContraptionUnlocked(contraptionId)) return true;
		// Also unlock prop visually if the chapter stage that awards it is cleared
		var specs = getChapterStageSpecs(chapterId);
		for (sp in specs) {
			var meta = assets.talkDb.getStage(sp.stageId);
			if (meta != null && meta.clearPickupContent == contraptionId && save.isStageCleared(sp.stageId)) {
				return true;
			}
		}
		return false;
	}

	function getClearedDifficulty(stageId:String, cleared:Bool):String {
		if (!cleared) return DIFF_NORMAL;
		var local = stageDifficulties.get(stageId);
		if (local != null) return local;
		// Forward-compatible reflection hook for SaveManager.data.stageClearDifficulties / stageDifficulties
		try {
			var savedMap:Dynamic = Reflect.field(save.data, "stageClearDifficulties");
			if (savedMap == null) savedMap = Reflect.field(save.data, "stageDifficulties");
			if (savedMap != null) {
				var v:Dynamic = Reflect.field(savedMap, stageId);
				if (v != null) return normalizeDifficulty(Std.string(v));
			}
		} catch (_:Dynamic) {}
		return DIFF_NORMAL;
	}

	function countChapterClears(chapterId:String):Int {
		var count = 0;
		for (i in 1...12) {
			if (save.isStageCleared('mvz2:${chapterId}_$i')) count++;
		}
		return count;
	}

	static function shortChapterName(chapterId:String):String {
		return switch (chapterId) {
			case MAP_HALLOWEEN: "万圣夜";
			case MAP_DREAM: "梦境世界";
			case MAP_CASTLE: "辉针城";
			case MAP_MAUSOLEUM: "梦殿大祀庙";
			case MAP_SHIP: "圣辇船";
			case MAP_PALACE: "地灵殿";
			case MAP_MOUNTAIN: "妖怪之山";
			default: chapterId;
		};
	}

	static function normalizeMapId(raw:String):String {
		if (raw == null || raw.length == 0) return MAP_GENSOKYO;
		var s = StringTools.startsWith(raw, "mvz2:") ? raw.substr(5) : raw;
		return s.toLowerCase();
	}

	static function normalizeId(raw:String):String {
		return raw.indexOf(":") >= 0 ? raw : "mvz2:" + raw;
	}

	static function normalizeDifficulty(raw:String):String {
		if (raw == null) return DIFF_NORMAL;
		var s = StringTools.startsWith(raw, "mvz2:") ? raw.substr(5) : raw;
		return switch (s.toLowerCase()) {
			case DIFF_EASY: DIFF_EASY;
			case DIFF_HARD: DIFF_HARD;
			default: DIFF_NORMAL;
		};
	}

	static inline function hitRect(mx:Float, my:Float, x:Float, y:Float, w:Float, h:Float):Bool {
		return mx >= x && mx <= x + w && my >= y && my <= y + h;
	}

	function tryLoadCachedTile(path:String, center:Bool):Null<Tile> {
		var key = (center ? "C:" : "R:") + path;
		if (tileCache.exists(key)) return tileCache.get(key);
		var raw = tryLoadTileRaw(path);
		var out:Null<Tile> = null;
		if (raw != null) {
			out = raw.clone();
			if (center) out.setCenterRatio(0.5, 0.5);
		}
		tileCache.set(key, out);
		return out;
	}

	function tryLoadTileRaw(path:String):Null<Tile> {
		try {
			return hxd.Res.loader.load(path).toTile();
		} catch (_:Dynamic) {
			return null;
		}
	}

	// =========================================================================
	// Exact 1:1 Unity Map Node & Prop Tables (100-PPU Y-down, all 7 Chapters)
	// =========================================================================

	static function getChapterStageSpecs(chapterId:String):Array<MapStageSpec> {
		return switch (chapterId) {
			case MAP_HALLOWEEN: [
				{areaId: "mvz2:halloween", stageId: "mvz2:halloween_1", shortLabel: "1", stageIndex: 1, title: "万圣夜 1-1 · 永夜沼泽", sub: "解锁：小型发射器 (0费)", wx: -580.0, wy: -37.0, fallbackType: "normal"},
				{areaId: "mvz2:halloween", stageId: "mvz2:halloween_2", shortLabel: "2", stageIndex: 2, title: "万圣夜 1-2 · 骷髅之夜", sub: "解锁：月光传感器", wx: -464.0, wy: 18.0, fallbackType: "normal"},
				{areaId: "mvz2:halloween", stageId: "mvz2:halloween_3", shortLabel: "3", stageIndex: 3, title: "万圣夜 1-3 · 铁盔与骨箭", sub: "解锁：荧石", wx: -354.0, wy: 76.0, fallbackType: "normal"},
				{areaId: "mvz2:halloween", stageId: "mvz2:halloween_4", shortLabel: "4", stageIndex: 4, title: "万圣夜 1-4 · 幽灵初现", sub: "解锁：冲击活塞", wx: -238.0, wy: 131.0, fallbackType: "normal"},
				{areaId: "mvz2:halloween", stageId: "mvz2:halloween_5", shortLabel: "5", stageIndex: 5, title: "万圣夜 1-5 · 活塞防线", sub: "解锁：图鉴", wx: -128.0, wy: 75.0, fallbackType: "normal"},
				{areaId: "mvz2:halloween", stageId: "mvz2:halloween_6", shortLabel: "6", stageIndex: 6, title: "万圣夜 1-6 · 幽灵狂潮", sub: "小游戏 · 解锁：TNT", wx: -16.0, wy: 19.0, fallbackType: "minigame"},
				{areaId: "mvz2:halloween", stageId: "mvz2:halloween_7", shortLabel: "7", stageIndex: 7, title: "万圣夜 1-7 · 木乃伊降临", sub: "解锁：灵魂熔炉", wx: 96.0, wy: -38.0, fallbackType: "normal"},
				{areaId: "mvz2:halloween", stageId: "mvz2:halloween_8", shortLabel: "8", stageIndex: 8, title: "万圣夜 1-8 · 灵魂烈焰", sub: "解锁：银制发射器", wx: 208.0, wy: -94.0, fallbackType: "normal"},
				{areaId: "mvz2:halloween", stageId: "mvz2:halloween_9", shortLabel: "9", stageIndex: 9, title: "万圣夜 1-9 · 死灵法师", sub: "解锁：魔术箱", wx: 320.0, wy: -37.0, fallbackType: "normal"},
				{areaId: "mvz2:halloween", stageId: "mvz2:halloween_10", shortLabel: "10", stageIndex: 10, title: "万圣夜 1-10 · 终幕前夕", sub: "万圣夜全怪物大军总攻", wx: 432.0, wy: 18.0, fallbackType: "normal"},
				{areaId: "mvz2:halloween", stageId: "mvz2:halloween_11", shortLabel: "11", stageIndex: 11, title: "万圣夜 1-11 · BOSS 科学怪人", sub: "钢铁狂暴二阶段 · 关底决战", wx: 544.0, wy: -37.0, fallbackType: "boss"},
				{areaId: "mvz2:halloween", stageId: "mvz2:halloween_endless", shortLabel: "∞", stageIndex: 0, title: "万圣夜无尽挑战", sub: "高强度夜战生存挑战", wx: 8.0, wy: 89.0, fallbackType: "endless"}
			];

			case MAP_DREAM: [
				{areaId: "mvz2:dream", stageId: "mvz2:dream_1", shortLabel: "1", stageIndex: 1, title: "梦境世界 2-1 · 浮梦水域", sub: "解锁：睡莲", wx: 196.0, wy: -114.0, fallbackType: "normal"},
				{areaId: "mvz2:dream", stageId: "mvz2:dream_2", shortLabel: "2", stageIndex: 2, title: "梦境世界 2-2 · 水波涌动", sub: "解锁：驱动发射器", wx: 308.0, wy: -58.0, fallbackType: "normal"},
				{areaId: "mvz2:dream", stageId: "mvz2:dream_3", shortLabel: "3", stageIndex: 3, title: "梦境世界 2-3 · 重力迷境", sub: "解锁：重力板", wx: 196.0, wy: -2.0, fallbackType: "normal"},
				{areaId: "mvz2:dream", stageId: "mvz2:dream_4", shortLabel: "4", stageIndex: 4, title: "梦境世界 2-4 · 漩涡深水", sub: "解锁：漩涡漏斗", wx: 83.0, wy: 54.0, fallbackType: "normal"},
				{areaId: "mvz2:dream", stageId: "mvz2:dream_5", shortLabel: "5", stageIndex: 5, title: "梦境世界 2-5 · 末影宝箱", sub: "解锁：末影箱 / 制品系统", wx: -28.0, wy: 110.0, fallbackType: "normal"},
				{areaId: "mvz2:dream", stageId: "mvz2:dream_6", shortLabel: "6", stageIndex: 6, title: "梦境世界 2-6 · 梦境打砖块", sub: "小游戏 · 解锁：活塞发射器", wx: -140.0, wy: 54.0, fallbackType: "minigame"},
				{areaId: "mvz2:dream", stageId: "mvz2:dream_7", shortLabel: "7", stageIndex: 7, title: "梦境世界 2-7 · 图腾守望", sub: "解锁：图腾发射器", wx: -252.0, wy: -2.0, fallbackType: "normal"},
				{areaId: "mvz2:dream", stageId: "mvz2:dream_8", shortLabel: "8", stageIndex: 8, title: "梦境世界 2-8 · 梦晶回响", sub: "解锁：梦境水晶", wx: -140.0, wy: -58.0, fallbackType: "normal"},
				{areaId: "mvz2:dream", stageId: "mvz2:dream_9", shortLabel: "9", stageIndex: 9, title: "梦境世界 2-9 · 梦丝织网", sub: "解锁：梦境丝", wx: -28.0, wy: -114.0, fallbackType: "normal"},
				{areaId: "mvz2:dream", stageId: "mvz2:dream_10", shortLabel: "10", stageIndex: 10, title: "梦境世界 2-10 · 梦魇前夕", sub: "梦境水域大军总攻", wx: 83.0, wy: -58.0, fallbackType: "normal"},
				{areaId: "mvz2:dream", stageId: "mvz2:dream_11", shortLabel: "11", stageIndex: 11, title: "梦境世界 2-11 · BOSS 梦魇收割者", sub: "瘦长鬼影突袭 · 梦魇终战", wx: -28.0, wy: -2.0, fallbackType: "boss"},
				{areaId: "mvz2:dream", stageId: "mvz2:dream_endless", shortLabel: "∞", stageIndex: 0, title: "梦境世界无尽挑战", sub: "水域梦境无尽生存", wx: -252.0, wy: 110.0, fallbackType: "endless"}
			];

			case MAP_CASTLE: [
				{areaId: "mvz2:castle", stageId: "mvz2:castle_1", shortLabel: "1", stageIndex: 1, title: "辉针城 3-1 · 倒悬城廊", sub: "解锁：木制投掷器", wx: -1190.0, wy: -156.0, fallbackType: "normal"},
				{areaId: "mvz2:castle", stageId: "mvz2:castle_2", shortLabel: "2", stageIndex: 2, title: "辉针城 3-2 · 尖刺斜坡", sub: "解锁：尖刺方块", wx: -777.0, wy: 77.0, fallbackType: "normal"},
				{areaId: "mvz2:castle", stageId: "mvz2:castle_3", shortLabel: "3", stageIndex: 3, title: "辉针城 3-3 · 落石高坡", sub: "解锁：石制投掷器", wx: -314.0, wy: 341.0, fallbackType: "normal"},
				{areaId: "mvz2:castle", stageId: "mvz2:castle_4", shortLabel: "4", stageIndex: 4, title: "辉针城 3-4 · 坚石壁垒", sub: "解锁：石盾", wx: 99.0, wy: 575.0, fallbackType: "normal"},
				{areaId: "mvz2:castle", stageId: "mvz2:castle_5", shortLabel: "5", stageIndex: 5, title: "辉针城 3-5 · 钻刺重围", sub: "解锁：钻石尖刺", wx: 323.0, wy: 439.0, fallbackType: "normal"},
				{areaId: "mvz2:castle", stageId: "mvz2:castle_6", shortLabel: "6", stageIndex: 6, title: "辉针城 3-6 · 大麻烦与小僵尸", sub: "小游戏 · 解锁：金苹果", wx: 646.0, wy: 242.0, fallbackType: "minigame"},
				{areaId: "mvz2:castle", stageId: "mvz2:castle_7", shortLabel: "7", stageIndex: 7, title: "辉针城 3-7 · 逆转之影", sub: "特别关 · 解锁：雷鼓", wx: 970.0, wy: 45.0, fallbackType: "special"},
				{areaId: "mvz2:castle", stageId: "mvz2:castle_8", shortLabel: "8", stageIndex: 8, title: "辉针城 3-8 · 雷霆线圈", sub: "解锁：特斯拉线圈", wx: 1194.0, wy: -91.0, fallbackType: "normal"},
				{areaId: "mvz2:castle", stageId: "mvz2:castle_9", shortLabel: "9", stageIndex: 9, title: "辉针城 3-9 · 万宝巨碗", sub: "解锁：万宝巨碗", wx: 781.0, wy: -326.0, fallbackType: "normal"},
				{areaId: "mvz2:castle", stageId: "mvz2:castle_10", shortLabel: "10", stageIndex: 10, title: "辉针城 3-10 · 凋灵卷轴", sub: "辉针城总攻前夕", wx: 318.0, wy: -589.0, fallbackType: "normal"},
				{areaId: "mvz2:castle", stageId: "mvz2:castle_11", shortLabel: "11", stageIndex: 11, title: "辉针城 3-11 · BOSS 凋灵", sub: "逆转奇袭与凋灵决战", wx: -94.0, wy: -824.0, fallbackType: "boss"},
				{areaId: "mvz2:castle", stageId: "mvz2:castle_endless", shortLabel: "∞", stageIndex: 0, title: "辉针城无尽挑战", sub: "斜面城池无尽生存", wx: 468.0, wy: 109.0, fallbackType: "endless"}
			];

			case MAP_MAUSOLEUM: [
				{areaId: "mvz2:mausoleum", stageId: "mvz2:mausoleum_1", shortLabel: "1", stageIndex: 1, title: "梦殿大祀庙 4-1 · 幽邃灵殿", sub: "解锁：音符盒", wx: -565.0, wy: 261.0, fallbackType: "normal"},
				{areaId: "mvz2:mausoleum", stageId: "mvz2:mausoleum_2", shortLabel: "2", stageIndex: 2, title: "梦殿大祀庙 4-2 · 雷球震荡", sub: "解锁：闪电球", wx: -453.0, wy: 205.0, fallbackType: "normal"},
				{areaId: "mvz2:mausoleum", stageId: "mvz2:mausoleum_3", shortLabel: "3", stageIndex: 3, title: "梦殿大祀庙 4-3 · 前后夹击", sub: "解锁：分裂发射器", wx: -341.0, wy: 149.0, fallbackType: "normal"},
				{areaId: "mvz2:mausoleum", stageId: "mvz2:mausoleum_4", shortLabel: "4", stageIndex: 4, title: "梦殿大祀庙 4-4 · 吞噬深渊", sub: "解锁：吞噬者", wx: -229.0, wy: 93.0, fallbackType: "normal"},
				{areaId: "mvz2:mausoleum", stageId: "mvz2:mausoleum_5", shortLabel: "5", stageIndex: 5, title: "梦殿大祀庙 4-5 · 指令之石", sub: "解锁：命令方块", wx: -117.0, wy: 37.0, fallbackType: "normal"},
				{areaId: "mvz2:mausoleum_minigame", stageId: "mvz2:mausoleum_6", shortLabel: "6", stageIndex: 6, title: "梦殿大祀庙 4-6 · 我是僵尸", sub: "解谜关 · 解锁：地狱火", wx: -5.0, wy: -19.0, fallbackType: "puzzle"},
				{areaId: "mvz2:mausoleum", stageId: "mvz2:mausoleum_7", shortLabel: "7", stageIndex: 7, title: "梦殿大祀庙 4-7 · 死灵墓碑", sub: "解锁：死灵墓碑", wx: 107.0, wy: -75.0, fallbackType: "normal"},
				{areaId: "mvz2:mausoleum", stageId: "mvz2:mausoleum_8", shortLabel: "8", stageIndex: 8, title: "梦殿大祀庙 4-8 · 黑洞引力", sub: "解锁：黑洞炸弹", wx: 219.0, wy: -131.0, fallbackType: "normal"},
				{areaId: "mvz2:mausoleum", stageId: "mvz2:mausoleum_9", shortLabel: "9", stageIndex: 9, title: "梦殿大祀庙 4-9 · 欲望之壶", sub: "解锁：欲望之壶", wx: 331.0, wy: -187.0, fallbackType: "normal"},
				{areaId: "mvz2:mausoleum", stageId: "mvz2:mausoleum_10", shortLabel: "10", stageIndex: 10, title: "梦殿大祀庙 4-10 · 僵尸卷轴", sub: "大祀庙总攻前夕", wx: 443.0, wy: -243.0, fallbackType: "normal"},
				{areaId: "mvz2:mausoleum", stageId: "mvz2:mausoleum_11", shortLabel: "11", stageIndex: 11, title: "梦殿大祀庙 4-11 · BOSS 巨人", sub: "邪仙助阵 · 巨人决战", wx: 555.0, wy: -299.0, fallbackType: "boss"},
				{areaId: "mvz2:mausoleum", stageId: "mvz2:mausoleum_endless", shortLabel: "∞", stageIndex: 0, title: "梦殿大祀庙无尽挑战", sub: "灵庙无尽生存", wx: -789.0, wy: 373.0, fallbackType: "endless"}
			];

			case MAP_SHIP: [
				{areaId: "mvz2:ship", stageId: "mvz2:ship_1", shortLabel: "1", stageIndex: 1, title: "圣辇船 5-1 · 云海启航", sub: "解锁：火药桶", wx: 326.0, wy: 392.0, fallbackType: "normal"},
				{areaId: "mvz2:ship", stageId: "mvz2:ship_2", shortLabel: "2", stageIndex: 2, title: "圣辇船 5-2 · 三路连射", sub: "解锁：三连发射器", wx: 214.0, wy: 448.0, fallbackType: "normal"},
				{areaId: "mvz2:ship", stageId: "mvz2:ship_3", shortLabel: "3", stageIndex: 3, title: "圣辇船 5-3 · 烟花炮火", sub: "解锁：烟花发射器", wx: 102.0, wy: 504.0, fallbackType: "normal"},
				{areaId: "mvz2:ship", stageId: "mvz2:ship_4", shortLabel: "4", stageIndex: 4, title: "圣辇船 5-4 · 连射甲板", sub: "解锁：连发发射器", wx: -10.0, wy: 560.0, fallbackType: "normal"},
				{areaId: "mvz2:ship", stageId: "mvz2:ship_5", shortLabel: "5", stageIndex: 5, title: "圣辇船 5-5 · 脉冲风暴", sub: "解锁：高频脉冲发射器", wx: -122.0, wy: 616.0, fallbackType: "normal"},
				{areaId: "mvz2:ship", stageId: "mvz2:ship_6", shortLabel: "6", stageIndex: 6, title: "圣辇船 5-6 · 飞碟闪电战", sub: "小游戏 · 解锁：信标", wx: -234.0, wy: 672.0, fallbackType: "minigame"},
				{areaId: "mvz2:ship", stageId: "mvz2:ship_7", shortLabel: "7", stageIndex: 7, title: "圣辇船 5-7 · 疾风吹散", sub: "解锁：木风扇", wx: -466.0, wy: 684.0, fallbackType: "normal"},
				{areaId: "mvz2:ship", stageId: "mvz2:ship_8", shortLabel: "8", stageIndex: 8, title: "圣辇船 5-8 · 云端漫步", sub: "解锁：弹力云", wx: -578.0, wy: 740.0, fallbackType: "normal"},
				{areaId: "mvz2:ship", stageId: "mvz2:ship_9", shortLabel: "9", stageIndex: 9, title: "圣辇船 5-9 · 毗沙门宝塔", sub: "解锁：宝塔", wx: -690.0, wy: 796.0, fallbackType: "normal"},
				{areaId: "mvz2:ship", stageId: "mvz2:ship_10", shortLabel: "10", stageIndex: 10, title: "圣辇船 5-10 · 龙焰将至", sub: "圣辇船总攻前夕", wx: -802.0, wy: 852.0, fallbackType: "normal"},
				{areaId: "mvz2:ship", stageId: "mvz2:ship_11", shortLabel: "11", stageIndex: 11, title: "圣辇船 5-11 · BOSS 红龙", sub: "烈焰龙卷 · 空中决战", wx: -914.0, wy: 908.0, fallbackType: "boss"},
				{areaId: "mvz2:ship", stageId: "mvz2:ship_endless", shortLabel: "∞", stageIndex: 0, title: "圣辇船无尽挑战", sub: "飞船无尽生存", wx: 1176.0, wy: -235.0, fallbackType: "endless"}
			];

			case MAP_PALACE: [
				{areaId: "mvz2:palace", stageId: "mvz2:palace_1", shortLabel: "1", stageIndex: 1, title: "地灵殿 6-1 · 灼热地底", sub: "解锁：传输发射器", wx: 323.0, wy: 380.0, fallbackType: "normal"},
				{areaId: "mvz2:palace", stageId: "mvz2:palace_2", shortLabel: "2", stageIndex: 2, title: "地灵殿 6-2 · 沙砾轰击", sub: "解锁：沙砾投石机", wx: 272.0, wy: 300.0, fallbackType: "normal"},
				{areaId: "mvz2:palace", stageId: "mvz2:palace_3", shortLabel: "3", stageIndex: 3, title: "地灵殿 6-3 · 幽烛摇动", sub: "解锁：诅咒蜡烛", wx: 116.0, wy: 302.0, fallbackType: "normal"},
				{areaId: "mvz2:palace", stageId: "mvz2:palace_4", shortLabel: "4", stageIndex: 4, title: "地灵殿 6-4 · 石眼凝视", sub: "解锁：石眼", wx: 57.0, wy: 406.0, fallbackType: "normal"},
				{areaId: "mvz2:palace", stageId: "mvz2:palace_5", shortLabel: "5", stageIndex: 5, title: "地灵殿 6-5 · 重炮轰击", sub: "解锁：砖块加农炮", wx: 54.0, wy: 489.0, fallbackType: "normal"},
				{areaId: "mvz2:palace", stageId: "mvz2:palace_6", shortLabel: "6", stageIndex: 6, title: "地灵殿 6-6 · 重型武器", sub: "小游戏 · 解锁：冷却单元", wx: 53.0, wy: 559.0, fallbackType: "minigame"},
				{areaId: "mvz2:palace", stageId: "mvz2:palace_7", shortLabel: "7", stageIndex: 7, title: "地灵殿 6-7 · 紫晶回响", sub: "解锁：紫水晶塔", wx: 192.0, wy: 555.0, fallbackType: "normal"},
				{areaId: "mvz2:palace", stageId: "mvz2:palace_8", shortLabel: "8", stageIndex: 8, title: "地灵殿 6-8 · 核能爆裂", sub: "解锁：核弹", wx: 351.0, wy: 557.0, fallbackType: "normal"},
				{areaId: "mvz2:palace", stageId: "mvz2:palace_9", shortLabel: "9", stageIndex: 9, title: "地灵殿 6-9 · 下界反应核", sub: "解锁：下界反应核", wx: 564.0, wy: 528.0, fallbackType: "normal"},
				{areaId: "mvz2:palace", stageId: "mvz2:palace_10", shortLabel: "10", stageIndex: 10, title: "地灵殿 6-10 · 深渊回廊", sub: "地灵殿总攻前夕", wx: 568.0, wy: 448.0, fallbackType: "normal"},
				{areaId: "mvz2:palace", stageId: "mvz2:palace_11", shortLabel: "11", stageIndex: 11, title: "地灵殿 6-11 · BOSS 上锁的箱子", sub: "星之碎片破锁 · 关底决战", wx: 408.0, wy: 422.0, fallbackType: "boss"},
				{areaId: "mvz2:palace", stageId: "mvz2:palace_endless", shortLabel: "∞", stageIndex: 0, title: "地灵殿无尽挑战", sub: "地底神殿无尽生存", wx: 260.0, wy: 452.0, fallbackType: "endless"}
			];

			case MAP_MOUNTAIN: [
				{areaId: "mvz2:mountain", stageId: "mvz2:mountain_1", shortLabel: "1", stageIndex: 1, title: "妖怪之山 7-1 · 红叶山流", sub: "解锁：枫叶轮", wx: 0.0, wy: 0.0, fallbackType: "normal"},
				{areaId: "mvz2:mountain", stageId: "mvz2:mountain_2", shortLabel: "2", stageIndex: 2, title: "妖怪之山 7-2 · 激流弹射", sub: "解锁：弹射器", wx: 81.0, wy: 48.0, fallbackType: "normal"},
				{areaId: "mvz2:mountain", stageId: "mvz2:mountain_3", shortLabel: "3", stageIndex: 3, title: "妖怪之山 7-3 · 空间跃迁", sub: "解锁：传送器", wx: 163.0, wy: 96.0, fallbackType: "normal"},
				{areaId: "mvz2:mountain", stageId: "mvz2:mountain_4", shortLabel: "4", stageIndex: 4, title: "妖怪之山 7-4 · 天降御柱", sub: "解锁：御柱", wx: 245.0, wy: 144.0, fallbackType: "normal"},
				{areaId: "mvz2:mountain", stageId: "mvz2:mountain_5", shortLabel: "5", stageIndex: 5, title: "妖怪之山 7-5 · 猫车疾驰", sub: "解锁：猫车 Mk.II", wx: 326.0, wy: 192.0, fallbackType: "normal"},
				{areaId: "mvz2:mountain", stageId: "mvz2:mountain_6", shortLabel: "6", stageIndex: 6, title: "妖怪之山 7-6 · 原始之力", sub: "小游戏 · 解锁：寒冰发射器", wx: 408.0, wy: 240.0, fallbackType: "minigame"},
				{areaId: "mvz2:mountain", stageId: "mvz2:mountain_7", shortLabel: "7", stageIndex: 7, title: "妖怪之山 7-7 · 机关密布", sub: "解锁：自动陷阱", wx: 489.0, wy: 288.0, fallbackType: "normal"},
				{areaId: "mvz2:mountain", stageId: "mvz2:mountain_8", shortLabel: "8", stageIndex: 8, title: "妖怪之山 7-8 · 连锁爆破", sub: "解锁：套娃 TNT", wx: 570.5, wy: 336.0, fallbackType: "normal"},
				{areaId: "mvz2:mountain", stageId: "mvz2:mountain_9", shortLabel: "9", stageIndex: 9, title: "妖怪之山 7-9 · 借贷风波", sub: "解锁：借贷招牌", wx: 652.0, wy: 384.0, fallbackType: "normal"},
				{areaId: "mvz2:mountain", stageId: "mvz2:mountain_10", shortLabel: "10", stageIndex: 10, title: "妖怪之山 7-10 · 怒浪狂潮", sub: "妖怪之山总攻前夕", wx: 733.5, wy: 432.0, fallbackType: "normal"},
				{areaId: "mvz2:mountain", stageId: "mvz2:mountain_11", shortLabel: "11", stageIndex: 11, title: "妖怪之山 7-11 · BOSS 克拉肯", sub: "深海触手 · 山湖终战", wx: 815.0, wy: 480.0, fallbackType: "boss"},
				{areaId: "mvz2:mountain", stageId: "mvz2:mountain_endless", shortLabel: "∞", stageIndex: 0, title: "妖怪之山无尽挑战", sub: "激流山水无尽生存", wx: 285.0, wy: 630.0, fallbackType: "endless"}
			];

			default: [];
		};
	}

	static function getChapterProps(chapterId:String):Array<MapPropSpec> {
		return switch (chapterId) {
			case MAP_HALLOWEEN: [
				{contraptionId: VanillaIDs.SMALL_DISPENSER, shortId: "small_dispenser", wx: 17.0, wy: -96.0, flipX: false, scale: 1.0},
				{contraptionId: VanillaIDs.MOONLIGHT_SENSOR, shortId: "moonlight_sensor", wx: -32.0, wy: -311.0, flipX: false, scale: 1.0},
				{contraptionId: VanillaIDs.GLOWSTONE, shortId: "glowstone", wx: -139.0, wy: -28.0, flipX: false, scale: 1.0},
				{contraptionId: VanillaIDs.TNT, shortId: "tnt", wx: -400.0, wy: -58.0, flipX: false, scale: 1.0},
				{contraptionId: VanillaIDs.SOUL_FURNACE, shortId: "soul_furnace", wx: -141.0, wy: -102.0, flipX: false, scale: 1.0},
				{contraptionId: VanillaIDs.PUNCHTON, shortId: "punchton", wx: 317.0, wy: 126.0, flipX: false, scale: 1.0},
				{contraptionId: VanillaIDs.SILVENSER, shortId: "silvenser", wx: 103.0, wy: -327.0, flipX: false, scale: 1.0},
				{contraptionId: VanillaIDs.MAGICHEST, shortId: "magichest", wx: 437.0, wy: -73.0, flipX: false, scale: 1.0}
			];

			case MAP_DREAM: [
				{contraptionId: "mvz2:lily_pad", shortId: "lily_pad", wx: 11.0, wy: 239.0, flipX: false, scale: 1.0},
				{contraptionId: "mvz2:drivenser", shortId: "drivenser", wx: -185.0, wy: -337.0, flipX: false, scale: 1.0},
				{contraptionId: "mvz2:gravity_pad", shortId: "gravity_pad", wx: -238.0, wy: -163.0, flipX: false, scale: 1.0},
				{contraptionId: "mvz2:vortex_hopper", shortId: "vortex_hopper", wx: 317.3, wy: 125.7, flipX: false, scale: 1.0},
				{contraptionId: "mvz2:pistenser", shortId: "pistenser", wx: -32.0, wy: -174.0, flipX: false, scale: 1.0},
				{contraptionId: "mvz2:totenser", shortId: "totenser", wx: -558.0, wy: 3.0, flipX: false, scale: 1.0},
				{contraptionId: "mvz2:dream_crystal", shortId: "dream_crystal", wx: -445.0, wy: -49.0, flipX: false, scale: 1.0},
				{contraptionId: "mvz2:dream_silk", shortId: "dream_silk", wx: -980.0, wy: 799.0, flipX: false, scale: 1.0}
			];

			case MAP_CASTLE: [
				{contraptionId: "mvz2:wooden_dropper", shortId: "wooden_dropper", wx: -448.0, wy: 136.0, flipX: false, scale: 1.0},
				{contraptionId: "mvz2:spike_block", shortId: "spike_block", wx: -543.0, wy: 220.0, flipX: false, scale: 1.0},
				{contraptionId: "mvz2:stone_dropper", shortId: "stone_dropper", wx: 450.0, wy: -410.0, flipX: false, scale: 1.0},
				{contraptionId: "mvz2:stone_shield", shortId: "stone_shield", wx: 840.0, wy: -670.0, flipX: false, scale: 1.0},
				{contraptionId: "mvz2:golden_apple", shortId: "golden_apple", wx: 122.0, wy: -1200.0, flipX: false, scale: 1.0},
				{contraptionId: "mvz2:thunder_drum", shortId: "thunder_drum", wx: -231.0, wy: -155.0, flipX: false, scale: 1.0},
				{contraptionId: "mvz2:thunder_drum", shortId: "thunder_drum", wx: 234.0, wy: 109.0, flipX: false, scale: 1.0},
				{contraptionId: "mvz2:tesla_coil", shortId: "tesla_coil", wx: 840.0, wy: -670.0, flipX: false, scale: 1.0},
				{contraptionId: "mvz2:giant_bowl", shortId: "giant_bowl", wx: 0.0, wy: 168.0, flipX: false, scale: 2.0}
			];

			case MAP_MAUSOLEUM: [
				{contraptionId: "mvz2:note_block", shortId: "note_block", wx: 85.0, wy: -326.0, flipX: false, scale: 1.0},
				{contraptionId: "mvz2:lightning_orb", shortId: "lightning_orb", wx: 85.0, wy: 176.0, flipX: false, scale: 1.0},
				{contraptionId: "mvz2:splitenser", shortId: "splitenser", wx: 587.0, wy: -74.0, flipX: false, scale: 1.0},
				{contraptionId: "mvz2:devourer", shortId: "devourer", wx: 560.0, wy: 62.0, flipX: false, scale: 1.0},
				{contraptionId: "mvz2:hellfire", shortId: "hellfire", wx: 336.0, wy: 175.0, flipX: false, scale: 1.0},
				{contraptionId: "mvz2:necrotombstone", shortId: "necrotombstone", wx: -420.0, wy: -73.0, flipX: false, scale: 1.0},
				{contraptionId: "mvz2:black_hole_bomb", shortId: "black_hole_bomb", wx: -223.0, wy: -330.0, flipX: false, scale: 1.0},
				{contraptionId: "mvz2:desire_pot", shortId: "desire_pot", wx: -449.0, wy: -216.0, flipX: false, scale: 1.0}
			];

			case MAP_SHIP: [
				{contraptionId: "mvz2:gunpowder_barrel", shortId: "gunpowder_barrel", wx: 278.0, wy: 233.0, flipX: false, scale: 1.0},
				{contraptionId: "mvz2:triplenser", shortId: "triplenser", wx: -728.0, wy: 585.0, flipX: true, scale: 1.0},
				{contraptionId: "mvz2:firework_dispenser", shortId: "firework_dispenser", wx: -85.0, wy: 438.0, flipX: false, scale: 1.0},
				{contraptionId: "mvz2:repeatenser", shortId: "repeatenser", wx: -281.0, wy: 810.0, flipX: false, scale: 1.0},
				{contraptionId: "mvz2:beacon", shortId: "beacon", wx: 520.0, wy: -1600.0, flipX: true, scale: 1.0},
				{contraptionId: "mvz2:wooden_fan", shortId: "wooden_fan", wx: 985.0, wy: -130.0, flipX: true, scale: 1.0},
				{contraptionId: "mvz2:elastic_cloud", shortId: "elastic_cloud", wx: -1074.0, wy: -85.0, flipX: true, scale: 1.0},
				{contraptionId: "mvz2:jeweled_pagoda", shortId: "jeweled_pagoda", wx: -1654.0, wy: 1152.0, flipX: true, scale: 1.0}
			];

			case MAP_PALACE: [
				{contraptionId: "mvz2:transfenser", shortId: "transfenser", wx: -496.0, wy: -283.0, flipX: false, scale: 1.0},
				{contraptionId: "mvz2:gravelpult", shortId: "gravelpult", wx: -667.0, wy: 84.0, flipX: false, scale: 1.0},
				{contraptionId: "mvz2:cursed_candle", shortId: "cursed_candle", wx: -243.7, wy: 473.7, flipX: true, scale: 1.0},
				{contraptionId: "mvz2:cursed_candle", shortId: "cursed_candle", wx: 109.3, wy: 650.8, flipX: true, scale: 1.0},
				{contraptionId: "mvz2:stone_eye", shortId: "stone_eye", wx: -681.6, wy: 787.6, flipX: true, scale: 1.0},
				{contraptionId: "mvz2:cooling_cell", shortId: "cooling_cell", wx: 1452.1, wy: 978.5, flipX: false, scale: 1.0},
				{contraptionId: "mvz2:amethyst_pylon", shortId: "amethyst_pylon", wx: 733.0, wy: -748.0, flipX: false, scale: 1.0},
				{contraptionId: "mvz2:nuke", shortId: "nuke", wx: 1040.0, wy: 954.0, flipX: false, scale: 1.0},
				{contraptionId: "mvz2:nether_reactor_core", shortId: "nether_reactor_core", wx: 1451.0, wy: 982.0, flipX: true, scale: 1.0}
			];

			case MAP_MOUNTAIN: [
				{contraptionId: "mvz2:maplewheel", shortId: "maplewheel", wx: 52.0, wy: 737.0, flipX: false, scale: 1.0},
				{contraptionId: "mvz2:ejector", shortId: "ejector", wx: -464.0, wy: -471.0, flipX: false, scale: 1.0},
				{contraptionId: "mvz2:teleporter", shortId: "teleporter", wx: 1596.0, wy: 50.0, flipX: true, scale: 1.0},
				{contraptionId: "mvz2:onbashira", shortId: "onbashira", wx: -426.0, wy: -314.0, flipX: false, scale: 1.0},
				{contraptionId: "mvz2:onbashira", shortId: "onbashira", wx: -217.0, wy: -412.0, flipX: false, scale: 1.0},
				{contraptionId: "mvz2:freezenser", shortId: "freezenser", wx: -742.0, wy: -268.0, flipX: false, scale: 1.0},
				{contraptionId: "mvz2:autotrap", shortId: "autotrap", wx: -264.0, wy: 1081.0, flipX: false, scale: 1.0},
				{contraptionId: "mvz2:nesting_tnt", shortId: "nesting_tnt", wx: 1314.0, wy: 228.0, flipX: false, scale: 5.0},
				{contraptionId: "mvz2:loan_sign", shortId: "loan_sign", wx: -28.0, wy: -300.0, flipX: true, scale: 1.0}
			];

			default: [];
		};
	}
}
