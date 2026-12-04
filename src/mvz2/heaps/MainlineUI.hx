package mvz2.heaps;

import h2d.Bitmap;
import h2d.Graphics;
import h2d.Object;
import h2d.ScaleGrid;
import h2d.Text;
import mvz2.data.SaveManager;
import mvz2.vanilla.VanillaIDs;

/**
 * 1:1 MVZ2 Chapter Transition Screen (Assets/Prefabs/ChapterTransition.prefab + chaptertransitions.xml):
 *   - Exact 3100x3100 chapter_wheel.png (100 PPU) centered at WheelRoot (512, 1460) so the active
 *     chapter medallion (radius 1160px) rotates smoothly into the top-center spotlight (512, 300)!
 *   - Static chapter_wheel_dark.png (1020x600) circular radial black vignette overlay on top (exact Fig. 4)!
 *   - Crisp calligraphy title_*.png ("第一章 / 钥匙 / The Key") centered cleanly with chapter_transition.ogg!
 */
class ChapterTransitionUI {
	public final root:Object;
	final assets:AssetBank;
	final audio:AudioPlayer;
	final bgGfx:Graphics;
	final wheelBm:Bitmap;
	final darknessBm:Bitmap;
	final titleBm:Bitmap;

	public var isOpen:Bool = false;
	var timer:Float = 0.0;
	var duration:Float = 3.2;
	var startAngleRad:Float = 0.0;
	var targetAngleRad:Float = 0.0;
	var onDone:Null<Void->Void> = null;

	public function new(assets:AssetBank, audio:AudioPlayer, parent:Object) {
		this.assets = assets;
		this.audio = audio;
		this.root = new Object(parent);
		this.root.visible = false;

		bgGfx = new Graphics(root);
		bgGfx.beginFill(0x000000, 1.0);
		bgGfx.drawRect(0, 0, LevelRenderer.VIEW_WIDTH, LevelRenderer.VIEW_HEIGHT);
		bgGfx.endFill();

		// 1. Exact ChapterTransition.prefab WheelRoot (world 0, -11.6 @ 100 PPU -> screen 512, 1460!)
		// Always rotates chapter_wheel.png (3100x3100 @ 1.0x) — NEVER chapter_wheel_dark.png!
		wheelBm = new Bitmap(assets.chapterWheel, root);
		wheelBm.setPosition(LevelRenderer.VIEW_WIDTH * 0.5, LevelRenderer.VIEW_HEIGHT * 0.5 + 1160.0);

		// 2. Static circular radial vignette spotlight overlay (chapter_wheel_dark.png: opaque black rim, transparent center!)
		darknessBm = new Bitmap(assets.chapterWheelDark, root);
		darknessBm.setPosition(LevelRenderer.VIEW_WIDTH * 0.5, LevelRenderer.VIEW_HEIGHT * 0.5);
		darknessBm.scaleX = (LevelRenderer.VIEW_WIDTH + 8.0) / Math.max(1.0, assets.chapterWheelDark.width);
		darknessBm.scaleY = (LevelRenderer.VIEW_HEIGHT + 8.0) / Math.max(1.0, assets.chapterWheelDark.height);

		// 3. Calligraphy chapter title (title_halloween.png: "第一章 / 钥匙 / The Key") centered in spotlight!
		titleBm = new Bitmap(assets.chapterTitles.exists("halloween") ? assets.chapterTitles.get("halloween") : assets.uiLogo, root);
		titleBm.setPosition(LevelRenderer.VIEW_WIDTH * 0.5, LevelRenderer.VIEW_HEIGHT * 0.5);
	}

	public function play(chapterId:String, subtitle:String, ?callback:Void->Void):Void {
		isOpen = true;
		root.visible = true;
		timer = 0.0;
		onDone = callback;

		wheelBm.tile = assets.chapterWheel;
		if (assets.chapterTitles.exists(chapterId)) {
			titleBm.tile = assets.chapterTitles.get(chapterId);
			var sc = Math.min(540.0 / Math.max(1.0, titleBm.tile.width), 250.0 / Math.max(1.0, titleBm.tile.height));
			titleBm.setScale(sc);
		}
		// Exact chaptertransitions.xml angles: Unity +Z CCW = Heaps -rotation!
		// Halloween = 30 deg -> -30 deg brings the 1 o'clock Skeleton/Ghost/Key/Frankenstein medallion to 12 o'clock!
		var deg = switch (chapterId) {
			case "halloween": 30.0;
			case "dream": 60.0;
			case "castle": 90.0;
			case "mausoleum": 120.0;
			case "ship": 150.0;
			case "palace": 180.0;
			case "mountain": 210.0;
			default: 0.0;
		};
		targetAngleRad = -deg * Math.PI / 180.0;
		startAngleRad = -(deg - 30.0) * Math.PI / 180.0;
		wheelBm.rotation = startAngleRad;
		titleBm.alpha = 0.0;
		root.alpha = 0.0;

		if (assets.sounds.exists("chapter_transition")) {
			audio.playSfx("chapter_transition");
		} else {
			audio.playSfx("travel");
		}
	}

	public function skip():Void {
		if (!isOpen) return;
		isOpen = false;
		root.visible = false;
		root.alpha = 1.0;
		var cb = onDone;
		onDone = null;
		if (cb != null) cb();
	}

	public function update(dt:Float):Void {
		if (!isOpen) return;
		timer += dt;

		// Smooth 1.35s wheel rotation from previous medallion into target chapter medallion
		var rotT = Math.min(1.0, Math.max(0.0, (timer - 0.15) / 1.35));
		var ease = 1.0 - Math.pow(1.0 - rotT, 3.0);
		wheelBm.rotation = startAngleRad + (targetAngleRad - startAngleRad) * ease;

		var fadeIn = Math.min(1.0, timer / 0.40);
		var fadeOut = timer > (duration - 0.50) ? Math.max(0.0, (duration - timer) / 0.50) : 1.0;
		root.alpha = Math.min(fadeIn, fadeOut);
		titleBm.alpha = Math.min(1.0, Math.max(0.0, (timer - 0.55) / 0.55));

		if (timer >= duration) {
			skip();
		}
	}
}

typedef IsoStageNode = {
	areaId:String,
	stageId:String,
	shortLabel:String,
	unlocked:Bool,
	title:String,
	subtitle:String,
	wx:Float, // World X on mapWorld (exact halloween.prefab * 100 PPU!)
	wy:Float, // World Y on mapWorld (exact -halloween.prefab.y * 100 PPU!)
	nodeObj:Object,
	capBm:Bitmap,
	numTxt:Text,
	baseR:Float,
	baseG:Float,
	baseB:Float
};

/**
 * 1:1 MVZ2 Halloween Night Island Map (Assets/Prefabs/Map/Map.prefab + mapmodels/halloween.prefab + MapButton.prefab):
 *   - Pure #00001A night sky (exact maps.xml backgroundColor="#00001A").
 *   - Full-scale isometric map/halloween.png (1320x984 @ 100 PPU) with RIGHT-CLICK DRAG PAN + MOUSE WHEEL ZOOM!
 *   - Exact halloween.prefab road coordinates for all 11 Halloween stages (1..11) + Endless (∞) + decorative unlocked contraptions!
 *   - Map button colors follow stage type, unlock state and level-clear flags.
 *   - Authentic top-left map_back_button + 2-line pan/zoom hint + top-right gear button (matches Fig. 5 1:1!).
 */
class ChapterMapUI {
	public final root:Object;
	final assets:AssetBank;
	final save:SaveManager;

	final mapCamera:Object;
	final mapWorld:Object;
	final islandBm:Bitmap;
	final decoRoot:Object;
	final nodesRoot:Object;
	final nodes:Array<IsoStageNode> = [];

	final backBm:Bitmap;
	final hintTxt:Text;
	var backRect = {x: 14.0, y: 14.0, w: 86.0, h: 44.0};

	final gearBg:ScaleGrid;
	final gearBm:Bitmap;
	var gearRect = {x: 960.0, y: 14.0, w: 48.0, h: 48.0};

	// Subtle hover tooltip (only visible while hovering a map node!)
	final tipRoot:Object;
	final tipBg:Graphics;
	final tipTxt:Text;

	// Compact gear menu popup (Prologue / Replay Story / Audio / Back)
	final menuRoot:Object;
	var menuOpen:Bool = false;
	final menuBtns:Array<{id:String, x:Float, y:Float, w:Float, h:Float, bg:ScaleGrid}> = [];

	// Camera Pan & Zoom state
	public var camX:Float = -210.0;
	public var camY:Float = 20.0;
	public var zoom:Float = 1.12;
	var dragging:Bool = false;
	var dragLastX:Float = 0.0;
	var dragLastY:Float = 0.0;

	public var isOpen:Bool = false;
	public var currentChapter:String = "halloween";
	public var onLaunchStage:Null<String->String->String->Void> = null;
	public var onReplayTalk:Null<String->Void> = null;
	public var onBackToMenu:Null<Void->Void> = null;

	public function new(assets:AssetBank, save:SaveManager, parent:Object) {
		this.assets = assets;
		this.save = save;
		this.root = new Object(parent);
		this.root.visible = false;

		// 1. Exact maps.xml backgroundColor="#00001A"
		var sky = new Graphics(root);
		sky.beginFill(0x00001A, 1.0);
		sky.drawRect(0, 0, LevelRenderer.VIEW_WIDTH, LevelRenderer.VIEW_HEIGHT);
		sky.endFill();

		// 2. Interactive Pan & Zoom Camera Root
		mapCamera = new Object(root);
		mapCamera.setPosition(LevelRenderer.VIEW_WIDTH * 0.5, LevelRenderer.VIEW_HEIGHT * 0.5);
		mapWorld = new Object(mapCamera);

		var mapTile = assets.mapBackgrounds.exists("halloween") ? assets.mapBackgrounds.get("halloween") : assets.uiTitlescreen;
		mapTile.setCenterRatio(0.5, 0.5);
		islandBm = new Bitmap(mapTile, mapWorld);
		// Exact halloween.prefab Land position: (0, +1.2) -> (0, -120) in Y-down 100 PPU!
		islandBm.setPosition(0, -120);

		decoRoot = new Object(mapWorld);
		nodesRoot = new Object(mapWorld);

		// 3. Exact Fig. 5 Top-Left Back Button + 2-Line Pan/Zoom Controls Hint
		backBm = new Bitmap(assets.uiMapBackBtn, root);
		backBm.setPosition(backRect.x, backRect.y);
		backBm.scaleX = backRect.w / Math.max(1.0, assets.uiMapBackBtn.width);
		backBm.scaleY = backRect.h / Math.max(1.0, assets.uiMapBackBtn.height);

		hintTxt = new Text(assets.cnFont, root);
		hintTxt.setPosition(14, 66);
		hintTxt.setScale(0.68);
		hintTxt.lineSpacing = 4;
		hintTxt.textColor = 0xFFFFFF;
		hintTxt.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.95};

		// 4. Exact Fig. 5 Top-Right Gear Settings Button
		gearBg = new ScaleGrid(assets.uiButton, 6, 6, root);
		gearBg.setPosition(gearRect.x, gearRect.y);
		gearBg.width = gearRect.w;
		gearBg.height = gearRect.h;

		gearBm = new Bitmap(assets.uiGear, root);
		gearBm.setPosition(gearRect.x + gearRect.w * 0.5, gearRect.y + gearRect.h * 0.5);
		var gsc = 32.0 / Math.max(1.0, Math.max(assets.uiGear.width, assets.uiGear.height));
		gearBm.setScale(gsc);

		// 5. Unobtrusive Hover Tooltip (hidden unless hovering a stage button!)
		tipRoot = new Object(root);
		tipRoot.visible = false;
		tipBg = new Graphics(tipRoot);
		tipTxt = new Text(assets.cnFont, tipRoot);
		tipTxt.setScale(0.70);
		tipTxt.textAlign = Center;
		tipTxt.textColor = 0xFFFFFF;
		tipTxt.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.95};

		// 6. Compact Gear Popup Modal
		menuRoot = new Object(root);
		menuRoot.visible = false;
		var mDim = new Graphics(menuRoot);
		mDim.beginFill(0x000000, 0.52);
		mDim.drawRect(0, 0, LevelRenderer.VIEW_WIDTH, LevelRenderer.VIEW_HEIGHT);
		mDim.endFill();

		var mForm = new ScaleGrid(assets.uiForm, 10, 10, menuRoot);
		mForm.setPosition(312, 136);
		mForm.width = 400;
		mForm.height = 328;

		var mTitle = new Text(assets.cnFont, menuRoot);
		mTitle.text = "第一章 · 万圣夜地图菜单";
		mTitle.setPosition(512, 156);
		mTitle.setScale(0.86);
		mTitle.textAlign = Center;
		mTitle.textColor = 0xFFE680;
		mTitle.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.95};

		addMenuBtn("prologue", 352, 202, 320, 40, "重玩：序章 · 白昼草坪");
		addMenuBtn("replay", 352, 250, 320, 40, "重温：万圣夜开场剧情");
		addMenuBtn("boss", 352, 298, 320, 40, "直达：万圣夜 1-11 BOSS 战");
		addMenuBtn("mainmenu", 352, 346, 320, 40, "返回主菜单");
		addMenuBtn("close", 412, 402, 200, 40, "继续浏览地图");
	}

	function addMenuBtn(id:String, x:Float, y:Float, w:Float, h:Float, label:String):Void {
		var bg = new ScaleGrid(assets.uiButton, 8, 8, menuRoot);
		bg.setPosition(x, y);
		bg.width = w;
		bg.height = h;
		var t = new Text(assets.cnFont, menuRoot);
		t.text = label;
		t.setPosition(x + w * 0.5, y + (h - 17) * 0.5);
		t.setScale(0.70);
		t.textAlign = Center;
		t.textColor = 0xFFFFFF;
		t.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.95};
		menuBtns.push({id: id, x: x, y: y, w: w, h: h, bg: bg});
	}

	public function open(chapterId:String):Void {
		currentChapter = chapterId;
		hintTxt.text = "按住右键拖动以移动视图\n滚轮以缩放视图";
		isOpen = true;
		menuOpen = false;
		menuRoot.visible = false;
		dragging = false;
		root.visible = true;

		zoom = 1.12;
		rebuildNodes();
		var focus = nodes[nodes.length - 1];
		for (node in nodes) {
			if (node.shortLabel != "∞" && node.unlocked && !save.isStageCleared(node.stageId)) focus = node;
		}
		camX = focus.wx;
		camY = focus.wy;
		tipRoot.visible = false;
		applyCamera();
	}

	public function showEnteringStage():Void {
		dragging = false;
		tipRoot.visible = false;
		hintTxt.text = "正在进入关卡……";
	}

	public function close():Void {
		isOpen = false;
		menuOpen = false;
		menuRoot.visible = false;
		dragging = false;
		root.visible = false;
	}

	function applyCamera():Void {
		if (zoom < 0.62) zoom = 0.62;
		if (zoom > 1.85) zoom = 1.85;
		if (camX < -640) camX = -640;
		if (camX > 640) camX = 640;
		if (camY < -440) camY = -440;
		if (camY > 360) camY = 360;
		mapCamera.setScale(zoom);
		mapWorld.setPosition(-camX, -camY);
	}

	public function onRightDown(mx:Float, my:Float):Void {
		if (!isOpen || menuOpen) return;
		dragging = true;
		dragLastX = mx;
		dragLastY = my;
	}

	public function onRightUp():Void {
		dragging = false;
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
	}

	public function onWheel(delta:Float):Void {
		if (!isOpen || menuOpen) return;
		if (delta != 0.0) zoom *= (delta > 0 ? 0.90 : 1.11);
		applyCamera();
	}

	function screenToMapWorld(mx:Float, my:Float):{wx:Float, wy:Float} {
		return {
			wx: (mx - LevelRenderer.VIEW_WIDTH * 0.5) / zoom + camX,
			wy: (my - LevelRenderer.VIEW_HEIGHT * 0.5) / zoom + camY
		};
	}

	function rebuildNodes():Void {
		decoRoot.removeChildren();
		nodesRoot.removeChildren();
		nodes.resize(0);

		// 1. Decorative unlocked contraptions on the island (exact halloween.prefab positions!)
		var decos = [
			{id: VanillaIDs.SMALL_DISPENSER, x: 17.0, y: -96.0},
			{id: VanillaIDs.MOONLIGHT_SENSOR, x: -32.0, y: -311.0},
			{id: VanillaIDs.GLOWSTONE, x: -139.0, y: -28.0},
			{id: VanillaIDs.TNT, x: -400.0, y: -58.0},
			{id: VanillaIDs.SOUL_FURNACE, x: -141.0, y: -102.0},
			{id: VanillaIDs.PUNCHTON, x: 317.0, y: 126.0},
			{id: VanillaIDs.SILVENSER, x: 103.0, y: -327.0},
			{id: VanillaIDs.MAGICHEST, x: 437.0, y: -73.0}
		];
		for (dc in decos) {
			if (save.isContraptionUnlocked(dc.id)) {
				var p = assets.buildContraptionPreview(dc.id, decoRoot, 44.0);
				p.setPosition(dc.x, dc.y);
			}
		}

		// 2. Exact halloween.prefab MapButton1..11 + MapButtonEndless road coordinates (100 PPU)!
		var specs = [
			{areaId: VanillaIDs.AREA_HALLOWEEN, stageId: VanillaIDs.STAGE_HALLOWEEN_1, short: "1", title: "万圣夜 1-1 · 永夜沼泽", sub: "解锁：小型发射器 (0费)", wx: -580.0, wy: -37.0},
			{areaId: VanillaIDs.AREA_HALLOWEEN, stageId: VanillaIDs.STAGE_HALLOWEEN_2, short: "2", title: "万圣夜 1-2 · 骷髅之夜", sub: "解锁：月光传感器", wx: -464.0, wy: 18.0},
			{areaId: VanillaIDs.AREA_HALLOWEEN, stageId: VanillaIDs.STAGE_HALLOWEEN_3, short: "3", title: "万圣夜 1-3 · 铁盔与骨箭", sub: "解锁：荧石", wx: -354.0, wy: 76.0},
			{areaId: VanillaIDs.AREA_HALLOWEEN, stageId: VanillaIDs.STAGE_HALLOWEEN_4, short: "4", title: "万圣夜 1-4 · 幽灵初现", sub: "解锁：冲击活塞", wx: -238.0, wy: 131.0},
			{areaId: VanillaIDs.AREA_HALLOWEEN, stageId: VanillaIDs.STAGE_HALLOWEEN_5, short: "5", title: "万圣夜 1-5 · 活塞防线", sub: "解锁：图鉴", wx: -128.0, wy: 75.0},
			{areaId: VanillaIDs.AREA_HALLOWEEN, stageId: VanillaIDs.STAGE_HALLOWEEN_6, short: "6", title: "万圣夜 1-6 · 幽灵狂潮", sub: "解锁：TNT", wx: -16.0, wy: 19.0},
			{areaId: VanillaIDs.AREA_HALLOWEEN, stageId: VanillaIDs.STAGE_HALLOWEEN_7, short: "7", title: "万圣夜 1-7 · 木乃伊降临", sub: "解锁：灵魂熔炉", wx: 96.0, wy: -38.0},
			{areaId: VanillaIDs.AREA_HALLOWEEN, stageId: VanillaIDs.STAGE_HALLOWEEN_8, short: "8", title: "万圣夜 1-8 · 灵魂烈焰", sub: "解锁：银制发射器", wx: 208.0, wy: -94.0},
			{areaId: VanillaIDs.AREA_HALLOWEEN, stageId: VanillaIDs.STAGE_HALLOWEEN_9, short: "9", title: "万圣夜 1-9 · 死灵法师", sub: "解锁：魔术箱", wx: 320.0, wy: -37.0},
			{areaId: VanillaIDs.AREA_HALLOWEEN, stageId: VanillaIDs.STAGE_HALLOWEEN_10, short: "10", title: "万圣夜 1-10 · 终幕前夕", sub: "万圣夜全怪物大军总攻", wx: 432.0, wy: 18.0},
			{areaId: VanillaIDs.AREA_HALLOWEEN, stageId: VanillaIDs.STAGE_HALLOWEEN_11, short: "11", title: "万圣夜 1-11 · BOSS 科学怪人", sub: "钢铁狂暴二阶段 · 关底决战", wx: 544.0, wy: -37.0},
			{areaId: VanillaIDs.AREA_HALLOWEEN, stageId: "mvz2:halloween_endless", short: "∞", title: "万圣夜无尽挑战", sub: "高强度夜战生存挑战", wx: 8.0, wy: 89.0}
		];

		for (sp in specs) {
			var stage = assets.talkDb.getStage(sp.stageId);
			var unlocked = save.isMapStageUnlocked(stage);
			var cleared = (sp.short != "∞") && save.isStageCleared(sp.stageId);

			var nObj = new Object(nodesRoot);
			nObj.setPosition(sp.wx, sp.wy);

			// Exact MapButton.prefab + MapButtonBorder.prefab assembly (Borders @ y=+14px in Y-down 100 PPU):
			// Back (local +0.13 -> y=+1), Bottom (local +0.04 -> y=+10), Button (y=0), Fore (local 0 -> y=+14)!
			// MapButton.prefab uses the normal-difficulty border when no difficulty record exists.
			var layers = assets.mapNodeSilver;

			var backRim = new Bitmap(layers[0], nObj);
			backRim.y = 1.0;

			var trayBm = new Bitmap(layers[1], nObj);
			trayBm.y = 10.0;

			var capBm = new Bitmap(assets.mapNodeBase, nObj);
			capBm.y = 0.0;

			var color = !unlocked ? 0x808080 : switch (stage.stageType) {
				case "minigame" | "puzzle": 0xFFEB04;
				case "boss": 0xFF0000;
				case "endless": 0xFF00FF;
				default: cleared ? 0x0080FF : 0x00FF00;
			};
			var r = (color >> 16) / 255.0;
			var g = ((color >> 8) & 255) / 255.0;
			var b = (color & 255) / 255.0;
			capBm.color.set(r, g, b, 1.0);

			var frontRim = new Bitmap(layers[2], nObj);
			frontRim.y = 14.0;

			var txt = new Text(assets.cnFont, nObj);
			txt.text = sp.short;
			txt.setPosition(1, -14);
			txt.setScale(0.72);
			txt.textAlign = Center;
			txt.textColor = 0xFFFFFF;
			txt.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.95};

			nodes.push({
				areaId: sp.areaId,
				stageId: sp.stageId,
				shortLabel: sp.short,
				unlocked: unlocked,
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

	public function handleClick(mx:Float, my:Float):String {
		if (!isOpen) return "";

		if (menuOpen) {
			for (b in menuBtns) {
				if (mx >= b.x && mx <= b.x + b.w && my >= b.y && my <= b.y + b.h) {
					menuOpen = false;
					menuRoot.visible = false;
					switch (b.id) {
						case "prologue":
							if (onLaunchStage != null) onLaunchStage(VanillaIDs.AREA_DAY, VanillaIDs.STAGE_PROLOGUE, "序章 · 白昼草坪");
							return "";
						case "replay":
							if (onReplayTalk != null) onReplayTalk("mvz2:halloween_1");
							return "pick";
						case "boss":
							if (!save.isMapStageUnlocked(assets.talkDb.getStage(VanillaIDs.STAGE_HALLOWEEN_11))) return "buzzer";
							if (onLaunchStage != null) onLaunchStage(VanillaIDs.AREA_HALLOWEEN, VanillaIDs.STAGE_HALLOWEEN_11, "第一章 万圣夜 1-11 · BOSS 科学怪人");
							return "";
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

		if (mx >= backRect.x && mx <= backRect.x + backRect.w && my >= backRect.y && my <= backRect.y + backRect.h) {
			if (onBackToMenu != null) onBackToMenu();
			return "tap";
		}
		if (mx >= gearRect.x && mx <= gearRect.x + gearRect.w && my >= gearRect.y && my <= gearRect.y + gearRect.h) {
			menuOpen = true;
			menuRoot.visible = true;
			return "tap";
		}

		var mw = screenToMapWorld(mx, my);
		for (n in nodes) {
			var dx = (mw.wx - n.wx) / 30.0;
			var dy = (mw.wy - n.wy) / 22.0;
			if (n.unlocked && dx * dx + dy * dy <= 1.0) {
				if (onLaunchStage != null) onLaunchStage(n.areaId, n.stageId, n.title);
				return "";
			}
		}
		return "";
	}

	public function update(mx:Float, my:Float):Void {
		if (!isOpen) return;

		if (menuOpen) {
			tipRoot.visible = false;
			for (b in menuBtns) {
				var h = mx >= b.x && mx <= b.x + b.w && my >= b.y && my <= b.y + b.h;
				b.bg.tile = h ? assets.uiButtonHighlight : assets.uiButton;
			}
			return;
		}

		var bHov = mx >= backRect.x && mx <= backRect.x + backRect.w && my >= backRect.y && my <= backRect.y + backRect.h;
		backBm.tile = bHov ? assets.uiMapBackBtnHighlight : assets.uiMapBackBtn;

		var gHov = mx >= gearRect.x && mx <= gearRect.x + gearRect.w && my >= gearRect.y && my <= gearRect.y + gearRect.h;
		gearBg.tile = gHov ? assets.uiButtonHighlight : assets.uiButton;

		var mw = screenToMapWorld(mx, my);
		var hovered:Null<IsoStageNode> = null;
		for (n in nodes) {
			var dx = (mw.wx - n.wx) / 30.0;
			var dy = (mw.wy - n.wy) / 22.0;
			var hov = n.unlocked && (dx * dx + dy * dy <= 1.0);
			if (hov) hovered = n;
			n.capBm.y = hov ? 2.0 : 0.0;
			n.numTxt.y = hov ? -12.0 : -14.0;
			var boost = hov ? 1.25 : 1.0;
			n.capBm.color.set(Math.min(1.0, n.baseR * boost), Math.min(1.0, n.baseG * boost), Math.min(1.0, n.baseB * boost), 1.0);
		}

		if (hovered != null) {
			tipRoot.visible = true;
			var label = hovered.title + "  —  " + hovered.subtitle;
			tipTxt.text = label;
			var tw = tipTxt.textWidth * 0.70 + 32.0;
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
}

/**
 * 1:1 Stage Clear Reward Overlay (shows unlocked Contraption Blueprint or Prologue Treasure Map pickup!).
 */
class VictoryRewardUI {
	public final root:Object;
	final assets:AssetBank;
	final titleTxt:Text;
	final rewardNameTxt:Text;
	final rewardDescTxt:Text;
	final previewSlot:Object;
	final nextBtnBg:ScaleGrid;
	final nextBtnTxt:Text;
	var btnRect = {x: 372.0, y: 422.0, w: 280.0, h: 48.0};

	public var isOpen:Bool = false;
	public var onClaim:Null<Void->Void> = null;
	var timeSec:Float = 0.0;

	public function new(assets:AssetBank, parent:Object) {
		this.assets = assets;
		this.root = new Object(parent);
		this.root.visible = false;

		var dim = new Graphics(root);
		dim.beginFill(0x000000, 0.72);
		dim.drawRect(0, 0, LevelRenderer.VIEW_WIDTH, LevelRenderer.VIEW_HEIGHT);
		dim.endFill();

		var form = new ScaleGrid(assets.uiForm, 10, 10, root);
		form.setPosition(232, 96);
		form.width = 560;
		form.height = 406;

		titleTxt = new Text(assets.cnFont, root);
		titleTxt.setPosition(512, 118);
		titleTxt.setScale(0.95);
		titleTxt.textAlign = Center;
		titleTxt.textColor = 0xFFE680;
		titleTxt.dropShadow = {dx: 2, dy: 2, color: 0x000000, alpha: 0.95};

		var slotFrame = new Graphics(root);
		slotFrame.beginFill(0x16120F, 0.78);
		slotFrame.lineStyle(2, 0xFFE680, 0.85);
		slotFrame.drawRect(442, 174, 140, 140);
		slotFrame.endFill();

		previewSlot = new Object(root);
		previewSlot.setPosition(512, 244);

		rewardNameTxt = new Text(assets.cnFont, root);
		rewardNameTxt.setPosition(512, 330);
		rewardNameTxt.setScale(0.84);
		rewardNameTxt.textAlign = Center;
		rewardNameTxt.textColor = 0x88FF99;
		rewardNameTxt.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.95};

		rewardDescTxt = new Text(assets.cnFont, root);
		rewardDescTxt.setPosition(512, 368);
		rewardDescTxt.setScale(0.68);
		rewardDescTxt.textAlign = Center;
		rewardDescTxt.textColor = 0xEFEFEF;

		nextBtnBg = new ScaleGrid(assets.uiButton, 8, 8, root);
		nextBtnBg.setPosition(btnRect.x, btnRect.y);
		nextBtnBg.width = btnRect.w;
		nextBtnBg.height = btnRect.h;

		nextBtnTxt = new Text(assets.cnFont, root);
		nextBtnTxt.text = "拾取奖励并继续 ▶";
		nextBtnTxt.setPosition(btnRect.x + btnRect.w * 0.5, btnRect.y + 13);
		nextBtnTxt.setScale(0.76);
		nextBtnTxt.textAlign = Center;
		nextBtnTxt.textColor = 0xFFFFFF;
		nextBtnTxt.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.95};
	}

	public function open(stageTitle:String, rewardId:String, isMapNote:Bool, ?callback:Void->Void):Void {
		isOpen = true;
		root.visible = true;
		onClaim = callback;
		timeSec = 0.0;

		titleTxt.text = '关卡胜利 — $stageTitle';
		previewSlot.removeChildren();

		if (isMapNote) {
			var bm = new Bitmap(assets.mapPickupTile, previewSlot);
			bm.setScale(2.4);
			rewardNameTxt.text = "获得神秘道具：藏宝图？";
			rewardDescTxt.text = assets.wrapCnText("点击拾取查看藏宝图并触发主线剧情！", 500.0, 0.68);
		} else if (rewardId.length > 0) {
			assets.buildContraptionPreview(rewardId, previewSlot, 92.0);
			var cname = switch (rewardId) {
				case VanillaIDs.SMALL_DISPENSER: "小型发射器 (0费雪球)";
				case VanillaIDs.MOONLIGHT_SENSOR: "月光传感器 (被动产能量)";
				case VanillaIDs.GLOWSTONE: "荧石 (大范围照明显形幽灵)";
				case VanillaIDs.PUNCHTON: "冲击活塞 (强力击退重击)";
				case VanillaIDs.TNT: "TNT (3×3 瞬爆清场)";
				case VanillaIDs.SOUL_FURNACE: "灵魂熔炉 (青色魂火大炮)";
				case VanillaIDs.SILVENSER: "银制发射器 (穿透银飞刀)";
				case VanillaIDs.MAGICHEST: "魔术箱 (吞敌变星之碎片)";
				default: rewardId;
			};
			rewardNameTxt.text = assets.wrapCnText('解锁新器械蓝图：$cname', 500.0, 0.84);
			rewardDescTxt.text = assets.wrapCnText("已自动保存进度并加入选卡蓝图库！", 500.0, 0.68);
		} else {
			var bm = new Bitmap(assets.starshardHalloween, previewSlot);
			bm.setScale(2.8);
			rewardNameTxt.text = "本关挑战完成！";
			rewardDescTxt.text = assets.wrapCnText("进度已自动保存，点击继续主线！", 500.0, 0.68);
		}
	}

	public function handleClick(mx:Float, my:Float):Bool {
		if (!isOpen) return false;
		if (mx >= btnRect.x && mx <= btnRect.x + btnRect.w && my >= btnRect.y && my <= btnRect.y + btnRect.h) {
			claim();
			return true;
		}
		return false;
	}

	public function claim():Void {
		if (!isOpen) return;
		isOpen = false;
		root.visible = false;
		var cb = onClaim;
		onClaim = null;
		if (cb != null) cb();
	}

	public function update(dt:Float, mx:Float, my:Float):Void {
		if (!isOpen) return;
		timeSec += dt;
		previewSlot.y = 244.0 + Math.sin(timeSec * 4.0) * 5.0;
		var hov = mx >= btnRect.x && mx <= btnRect.x + btnRect.w && my >= btnRect.y && my <= btnRect.y + btnRect.h;
		nextBtnBg.tile = hov ? assets.uiButtonHighlight : assets.uiButton;
	}
}
