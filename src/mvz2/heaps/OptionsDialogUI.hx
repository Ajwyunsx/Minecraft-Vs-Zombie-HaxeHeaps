package mvz2.heaps;

import h2d.Bitmap;
import h2d.Graphics;
import h2d.Object;
import h2d.ScaleGrid;
import h2d.Text;
import h2d.Tile;
import haxe.Json;

typedef OptionsState = {
	bgmVolume:Float,
	sfxVolume:Float,
	muted:Bool,
	difficulty:String,
	bloodAndGore:Bool,
	autoCollect:Bool,
	skipTalks:Bool,
	fastForwardDefault:Bool,
	?fpsLimit:Int
};

typedef OptionSliderRow = {
	id:String,
	label:String,
	x:Float,
	y:Float,
	w:Float,
	h:Float,
	trackX:Float,
	trackW:Float,
	gfx:Graphics,
	valTxt:Text
};

typedef OptionToggleRow = {
	id:String,
	label:String,
	tooltip:String,
	x:Float,
	y:Float,
	w:Float,
	h:Float,
	gfx:Graphics,
	stateTxt:Text
};

typedef OptionBtnItem = {
	id:String,
	x:Float,
	y:Float,
	w:Float,
	h:Float,
	bg:ScaleGrid,
	txt:Text
};

/**
 * 1:1 MVZ2 Options & In-Level Pause Dialog (Assets/Scripts/MVZ2/UI/Dialogs/Options/OptionsDialog.cs + options.xml):
 *   - Supports BOTH Main-Menu Options mode and In-Level Pause mode (with fun MVZ2 pause_image_0..6 art).
 *   - Real interactive BGM & SFX volume sliders wired directly to AudioPlayer (click or drag).
 *   - Easy / Normal / Hard difficulty selector, Blood & Gore / Auto-Collect / Skip-Talk / Fast-Forward toggles,
 *     built-in Controls Help sub-tab, Credits trigger, and Pause-mode Resume / Restart / Map / Main Menu actions.
 *   - Persists cleanly to mvz2_options.json under #if sys.
 */
class OptionsDialogUI {
	static inline final VIEW_W:Float = LevelRenderer.VIEW_WIDTH;
	static inline final VIEW_H:Float = LevelRenderer.VIEW_HEIGHT;
	static inline final OPTIONS_PATH:String = "mvz2_options.json";

	static inline final PANEL_X:Float = 172.0;
	static inline final PANEL_Y:Float = 48.0;
	static inline final PANEL_W:Float = 680.0;
	static inline final PANEL_H:Float = 504.0;

	public final root:Object;
	final assets:AssetBank;
	final audio:AudioPlayer;

	public var options:OptionsState;
	public var isOpen:Bool = false;
	public var isPauseMode:Bool = false;

	// Visual layers
	final titleTxt:Text;
	final subtitleTxt:Text;
	final pauseArtMount:Object;
	final settingsPageRoot:Object;
	final controlsPageRoot:Object;
	final actionBtnsRoot:Object;
	final tooltipTxt:Text;

	// Widgets
	final sliders:Array<OptionSliderRow> = [];
	final toggles:Array<OptionToggleRow> = [];
	final diffBtns:Array<{id:String, label:String, x:Float, y:Float, w:Float, h:Float, gfx:Graphics, txt:Text}> = [];
	final fpsBtns:Array<{fps:Int, label:String, x:Float, y:Float, w:Float, h:Float, gfx:Graphics, txt:Text}> = [];
	var fpsRowGfx:Null<Graphics> = null;
	final actionBtns:Array<OptionBtnItem> = [];
	final tabSettingsRect = {x: 604.0, y: 66.0, w: 108.0, h: 32.0};
	final tabControlsRect = {x: 720.0, y: 66.0, w: 108.0, h: 32.0};
	final tabSettingsBg:ScaleGrid;
	final tabControlsBg:ScaleGrid;

	final pauseImageCache:Map<String, Null<Tile>> = new Map();
	var showingControls:Bool = false;
	var draggingSliderId:String = "";
	var pauseArtIdx:Int = 0;
	var lastRedrawMx:Float = -9999.0;
	var lastRedrawMy:Float = -9999.0;
	var lastTipText:String = "";

	// Callbacks
	public var onClose:Null<Void->Void> = null;
	public var onResume:Null<Void->Void> = null;
	public var onRestartStage:Null<Void->Void> = null;
	public var onReturnMap:Null<Void->Void> = null;
	public var onReturnMainMenu:Null<Void->Void> = null;
	public var onOpenCredits:Null<Void->Void> = null;
	public var onDifficultyChanged:Null<String->Void> = null;
	public var onFpsLimitChanged:Null<Int->Void> = null;
	public var onOptionsChanged:Null<OptionsState->Void> = null;

	public function new(assets:AssetBank, audio:AudioPlayer, parent:Object) {
		this.assets = assets;
		this.audio = audio;
		this.root = new Object(parent);
		this.root.visible = false;

		options = makeDefaultOptions();
		loadOptions();

		// Dim backdrop
		var dim = new Graphics(root);
		dim.beginFill(0x000000, 0.62);
		dim.drawRect(0, 0, VIEW_W, VIEW_H);
		dim.endFill();

		// 9-slice MVZ2 form panel
		var form = new ScaleGrid(assets.uiForm, 10, 10, root);
		form.setPosition(PANEL_X, PANEL_Y);
		form.width = PANEL_W;
		form.height = PANEL_H;

		// Header separator
		var hdrLine = new Graphics(root);
		hdrLine.lineStyle(1, 0x7A6248, 0.85);
		hdrLine.moveTo(PANEL_X + 20, PANEL_Y + 56);
		hdrLine.lineTo(PANEL_X + PANEL_W - 20, PANEL_Y + 56);

		titleTxt = new Text(assets.cnFont, root);
		titleTxt.text = "游戏选项";
		titleTxt.setPosition(PANEL_X + 28, PANEL_Y + 14);
		titleTxt.setScale(0.96);
		titleTxt.textColor = 0xFFE680;
		titleTxt.dropShadow = {dx: 2, dy: 2, color: 0x000000, alpha: 0.95};

		subtitleTxt = new Text(assets.cnFont, root);
		subtitleTxt.setPosition(PANEL_X + 184, PANEL_Y + 24);
		subtitleTxt.setScale(0.58);
		subtitleTxt.textColor = 0xD2C4B0;

		// Top-right Settings / Controls sub-tabs
		tabSettingsBg = new ScaleGrid(assets.uiButton, 8, 8, root);
		tabSettingsBg.setPosition(tabSettingsRect.x, tabSettingsRect.y);
		tabSettingsBg.width = tabSettingsRect.w;
		tabSettingsBg.height = tabSettingsRect.h;
		var tsTxt = new Text(assets.cnFont, root);
		tsTxt.text = "常规设置";
		tsTxt.setPosition(tabSettingsRect.x + tabSettingsRect.w * 0.5, tabSettingsRect.y + 6);
		tsTxt.setScale(0.60);
		tsTxt.textAlign = Center;
		tsTxt.textColor = 0xFFFFFF;
		tsTxt.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.9};

		tabControlsBg = new ScaleGrid(assets.uiButton, 8, 8, root);
		tabControlsBg.setPosition(tabControlsRect.x, tabControlsRect.y);
		tabControlsBg.width = tabControlsRect.w;
		tabControlsBg.height = tabControlsRect.h;
		var tcTxt = new Text(assets.cnFont, root);
		tcTxt.text = "操作说明";
		tcTxt.setPosition(tabControlsRect.x + tabControlsRect.w * 0.5, tabControlsRect.y + 6);
		tcTxt.setScale(0.60);
		tcTxt.textAlign = Center;
		tcTxt.textColor = 0xFFFFFF;
		tcTxt.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.9};

		pauseArtMount = new Object(root);
		pauseArtMount.setPosition(PANEL_X + PANEL_W - 108, PANEL_Y + 150);

		settingsPageRoot = new Object(root);
		controlsPageRoot = new Object(root);
		controlsPageRoot.visible = false;
		actionBtnsRoot = new Object(root);

		buildSettingsPage();
		buildControlsPage();

		// Tooltip line above bottom action buttons
		var tipBar = new Graphics(root);
		tipBar.beginFill(0x16120F, 0.70);
		tipBar.lineStyle(1, 0x4A3A2C, 0.85);
		tipBar.drawRoundedRect(PANEL_X + 24, PANEL_Y + 372, PANEL_W - 48, 34, 4);
		tipBar.endFill();

		tooltipTxt = new Text(assets.cnFont, root);
		tooltipTxt.text = "拖动滑块调整音量，点击开关切换游戏选项。";
		tooltipTxt.setPosition(PANEL_X + 36, PANEL_Y + 380);
		tooltipTxt.setScale(0.56);
		tooltipTxt.textColor = 0xDFD5C5;
	}

	public static function makeDefaultOptions():OptionsState {
		return {
			bgmVolume: 0.35,
			sfxVolume: 0.65,
			muted: false,
			difficulty: "mvz2:normal",
			bloodAndGore: true,
			autoCollect: false,
			skipTalks: false,
			fastForwardDefault: false,
			fpsLimit: 60
		};
	}

	public static function normalizeFpsLimit(v:Null<Int>):Int {
		return switch (v) {
			case 30: 30;
			case 120: 120;
			default: 60;
		};
	}

	public function getFpsLimit():Int {
		return normalizeFpsLimit(options.fpsLimit);
	}

	public function loadOptions():Void {
		#if sys
		try {
			if (sys.FileSystem.exists(OPTIONS_PATH)) {
				var parsed:Dynamic = Json.parse(sys.io.File.getContent(OPTIONS_PATH));
				if (parsed != null) {
					var rawFps:Null<Int> = parsed.fpsLimit != null ? Std.parseInt(Std.string(parsed.fpsLimit)) : 60;
					options = {
						bgmVolume: parsed.bgmVolume != null ? clamp01(parsed.bgmVolume) : 0.35,
						sfxVolume: parsed.sfxVolume != null ? clamp01(parsed.sfxVolume) : 0.65,
						muted: parsed.muted == true,
						difficulty: parsed.difficulty != null ? Std.string(parsed.difficulty) : "mvz2:normal",
						bloodAndGore: parsed.bloodAndGore != null ? (parsed.bloodAndGore == true) : true,
						autoCollect: parsed.autoCollect == true,
						skipTalks: parsed.skipTalks == true,
						fastForwardDefault: parsed.fastForwardDefault == true,
						fpsLimit: normalizeFpsLimit(rawFps)
					};
					applyAudioSettings();
					return;
				}
			}
		} catch (_:Dynamic) {}
		#end
		options.bgmVolume = clamp01(audio.bgmVolume);
		options.sfxVolume = clamp01(audio.sfxVolume);
		options.muted = audio.muted;
		options.fpsLimit = normalizeFpsLimit(options.fpsLimit);
	}

	public function saveOptions():Void {
		#if sys
		try {
			sys.io.File.saveContent(OPTIONS_PATH, Json.stringify(options, null, "  "));
		} catch (_:Dynamic) {}
		#end
	}

	public function applyAudioSettings():Void {
		audio.bgmVolume = clamp01(options.bgmVolume);
		audio.sfxVolume = clamp01(options.sfxVolume);
		if (audio.muted != options.muted) {
			audio.toggleMute();
		}
	}

	function buildSettingsPage():Void {
		var baseX = PANEL_X + 28.0;

		// 1. BGM & SFX Volume Sliders
		addSlider("bgm", "背景音乐", baseX, PANEL_Y + 74, 430.0);
		addSlider("sfx", "游戏音效", baseX, PANEL_Y + 122, 430.0);

		// 2. Difficulty Selector (简单 / 普通 / 困难)
		var diffLabel = new Text(assets.cnFont, settingsPageRoot);
		diffLabel.text = "游戏难度：";
		diffLabel.setPosition(baseX, PANEL_Y + 178);
		diffLabel.setScale(0.68);
		diffLabel.textColor = 0xF2E6D2;

		var dSpecs = [
			{id: "mvz2:easy", label: "简单"},
			{id: "mvz2:normal", label: "普通"},
			{id: "mvz2:hard", label: "困难"}
		];
		var dx = baseX + 114.0;
		for (ds in dSpecs) {
			var g = new Graphics(settingsPageRoot);
			var t = new Text(assets.cnFont, settingsPageRoot);
			t.text = ds.label;
			t.setPosition(dx + 46, PANEL_Y + 178);
			t.setScale(0.66);
			t.textAlign = Center;
			t.textColor = 0xFFFFFF;
			diffBtns.push({id: ds.id, label: ds.label, x: dx, y: PANEL_Y + 171, w: 92.0, h: 34.0, gfx: g, txt: t});
			dx += 102.0;
		}

		// 3. Gameplay Toggles (2x2 clean grid + Mute toggle)
		var tSpecs = [
			{id: "bloodAndGore", label: "血与碎块", tip: "开启或关闭战斗中的碎块与血液视觉表现。"},
			{id: "autoCollect", label: "自动拾取", tip: "自动收集场上掉落的红石与能量道具。"},
			{id: "skipTalks", label: "跳过对话", tip: "自动跳过关卡开始与结束时的剧情对话。"},
			{id: "fastForwardDefault", label: "默认加速", tip: "进入战斗时默认启用 2 倍速快进。"},
			{id: "muted", label: "全部静音", tip: "一键静音所有背景音乐与音效。"}
		];
		var colW = 304.0;
		var rowH = 44.0;
		for (i in 0...tSpecs.length) {
			var sp = tSpecs[i];
			var col = i % 2;
			var row = Std.int(i / 2);
			var tx = baseX + col * (colW + 16.0);
			var ty = PANEL_Y + 224.0 + row * rowH;
			addToggle(sp.id, sp.label, sp.tip, tx, ty, colW, 36.0);
		}

		// 4. FPS Limit Selector (30 / 60 / 120) cleanly placed in the empty (col=1, row=2) slot!
		var fx = baseX + (colW + 16.0);
		var fy = PANEL_Y + 224.0 + 2 * rowH;
		fpsRowGfx = new Graphics(settingsPageRoot);
		fpsRowGfx.beginFill(0x221B16, 0.92);
		fpsRowGfx.lineStyle(1, 0x5B4837, 0.95);
		fpsRowGfx.drawRoundedRect(fx, fy, colW, 36.0, 5);
		fpsRowGfx.endFill();

		var fpsLbl = new Text(assets.cnFont, settingsPageRoot);
		fpsLbl.text = "帧率上限";
		fpsLbl.setPosition(fx + 14, fy + 8);
		fpsLbl.setScale(0.64);
		fpsLbl.textColor = 0xEFE6D8;

		var fSpecs = [
			{fps: 30, label: "30"},
			{fps: 60, label: "60"},
			{fps: 120, label: "120"}
		];
		var bx = fx + 122.0;
		for (fs in fSpecs) {
			var fg = new Graphics(settingsPageRoot);
			var ft = new Text(assets.cnFont, settingsPageRoot);
			ft.text = fs.label;
			ft.setPosition(bx + 26, fy + 8);
			ft.setScale(0.60);
			ft.textAlign = Center;
			ft.textColor = 0xFFFFFF;
			fpsBtns.push({fps: fs.fps, label: fs.label, x: bx, y: fy + 5, w: 52.0, h: 26.0, gfx: fg, txt: ft});
			bx += 58.0;
		}
	}

	function addSlider(id:String, label:String, x:Float, y:Float, w:Float):Void {
		var lbl = new Text(assets.cnFont, settingsPageRoot);
		lbl.text = label;
		lbl.setPosition(x, y + 6);
		lbl.setScale(0.66);
		lbl.textColor = 0xF2E6D2;

		var trackX = x + 104.0;
		var trackW = w - 168.0;
		var gfx = new Graphics(settingsPageRoot);

		var valTxt = new Text(assets.cnFont, settingsPageRoot);
		valTxt.setPosition(x + w, y + 6);
		valTxt.setScale(0.62);
		valTxt.textAlign = Right;
		valTxt.textColor = 0xFFE680;

		sliders.push({
			id: id,
			label: label,
			x: x,
			y: y,
			w: w,
			h: 34.0,
			trackX: trackX,
			trackW: trackW,
			gfx: gfx,
			valTxt: valTxt
		});
	}

	function addToggle(id:String, label:String, tip:String, x:Float, y:Float, w:Float, h:Float):Void {
		var gfx = new Graphics(settingsPageRoot);
		var lbl = new Text(assets.cnFont, settingsPageRoot);
		lbl.text = label;
		lbl.setPosition(x + 14, y + 8);
		lbl.setScale(0.64);
		lbl.textColor = 0xEFE6D8;

		var stTxt = new Text(assets.cnFont, settingsPageRoot);
		stTxt.setPosition(x + w - 40, y + 8);
		stTxt.setScale(0.62);
		stTxt.textAlign = Center;

		toggles.push({
			id: id,
			label: label,
			tooltip: tip,
			x: x,
			y: y,
			w: w,
			h: h,
			gfx: gfx,
			stateTxt: stTxt
		});
	}

	function buildControlsPage():Void {
		var box = new Graphics(controlsPageRoot);
		box.beginFill(0x16120F, 0.78);
		box.lineStyle(1, 0x5E4A36, 0.9);
		box.drawRoundedRect(PANEL_X + 26, PANEL_Y + 72, PANEL_W - 52, 286, 6);
		box.endFill();

		var guide =
			"【基础战斗操作】\n"
			+ "· 鼠标左键：选择蓝图并放置器械，点击收集掉落的红石、星之碎片与宝石。\n"
			+ "· 鼠标右键：取消当前手持的蓝图、铁镐或星之碎片。\n\n"
			+ "【键盘快捷键】\n"
			+ "· 数字键 1 ~ 0：快速选中顶部对应位置的器械蓝图。\n"
			+ "· Q 键：切换铁镐挖除已放置器械；E 键：切换星之碎片释放器械大招。\n"
			+ "· F 键：切换 2 倍速战斗；A 键：开关自动拾取；L 键：切换昼夜 2D 光照。\n"
			+ "· M 键：快速静音；R 键：快速重开关卡；空格 / ESC：打开或关闭暂停菜单。";

		var txt = new Text(assets.cnFont, controlsPageRoot);
		txt.text = assets.wrapCnText(guide, PANEL_W - 88, 0.64);
		txt.setPosition(PANEL_X + 44, PANEL_Y + 88);
		txt.setScale(0.64);
		txt.lineSpacing = 5;
		txt.textColor = 0xF0E8DC;
	}

	function rebuildActionButtons():Void {
		actionBtnsRoot.removeChildren();
		actionBtns.resize(0);

		var by = PANEL_Y + 420.0;
		var bh = 44.0;
		if (isPauseMode) {
			// Pause mode: Resume / Restart / Map / Main Menu (4 crisp buttons)
			var bw = 148.0;
			var gap = 12.0;
			var totalW = bw * 4 + gap * 3;
			var sx = PANEL_X + (PANEL_W - totalW) * 0.5;
			addActionBtn("resume", sx, by, bw, bh, "继续游戏", 0xAAFF99);
			addActionBtn("restart", sx + (bw + gap) * 1, by, bw, bh, "重新开始", 0xFFE680);
			addActionBtn("map", sx + (bw + gap) * 2, by, bw, bh, "返回大地图", 0xFFFFFF);
			addActionBtn("mainmenu", sx + (bw + gap) * 3, by, bw, bh, "返回主菜单", 0xFFB8A8);
		} else {
			// Main menu options mode: Credits + Close/Confirm
			var bw = 200.0;
			addActionBtn("credits", PANEL_X + 122, by, bw, bh, "制作人员名单", 0xFFE680);
			addActionBtn("close", PANEL_X + PANEL_W - 122 - bw, by, bw, bh, "完成并返回", 0xAAFF99);
		}
	}

	function addActionBtn(id:String, x:Float, y:Float, w:Float, h:Float, label:String, color:Int):Void {
		var bg = new ScaleGrid(assets.uiButton, 8, 8, actionBtnsRoot);
		bg.setPosition(x, y);
		bg.width = w;
		bg.height = h;
		var txt = new Text(assets.cnFont, actionBtnsRoot);
		txt.text = label;
		txt.setPosition(x + w * 0.5, y + 11);
		txt.setScale(0.70);
		txt.textAlign = Center;
		txt.textColor = color;
		txt.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.95};
		actionBtns.push({id: id, x: x, y: y, w: w, h: h, bg: bg, txt: txt});
	}

	function refreshPauseArtwork():Void {
		pauseArtMount.removeChildren();
		if (!isPauseMode || showingControls) return;

		var artTile:Null<Tile> = tryLoadPauseTile('sprites/ui/level/pause_image_${pauseArtIdx % 7}.png');
		if (artTile == null) artTile = assets.uiPauseImage;
		if (artTile == null) return;

		var frame = new Graphics(pauseArtMount);
		frame.beginFill(0x16120F, 0.88);
		frame.lineStyle(2, 0x8F6D45, 0.95);
		frame.drawRoundedRect(-76, -64, 152, 128, 6);
		frame.endFill();

		var ct = artTile.clone();
		ct.setCenterRatio(0.5, 0.5);
		var bm = new Bitmap(ct, pauseArtMount);
		var sc = Math.min(136.0 / Math.max(1.0, ct.width), 112.0 / Math.max(1.0, ct.height));
		bm.setScale(sc);
	}

	function tryLoadPauseTile(path:String):Null<Tile> {
		if (pauseImageCache.exists(path)) return pauseImageCache.get(path);
		var t:Null<Tile> = null;
		try {
			t = hxd.Res.loader.load(path).toTile();
		} catch (_:Dynamic) {
			t = null;
		}
		pauseImageCache.set(path, t);
		return t;
	}

	public function openMainMenuOptions():Void {
		isPauseMode = false;
		isOpen = true;
		showingControls = false;
		draggingSliderId = "";
		lastRedrawMx = -9999.0;
		lastRedrawMy = -9999.0;
		lastTipText = "";
		root.visible = true;
		titleTxt.text = "游戏选项";
		subtitleTxt.text = "音频、难度与游戏体验设置";
		settingsPageRoot.visible = true;
		controlsPageRoot.visible = false;
		refreshPauseArtwork();
		rebuildActionButtons();
		redrawWidgets(-1, -1);
	}

	public function openPauseMenu(?stageTitle:String):Void {
		isPauseMode = true;
		isOpen = true;
		showingControls = false;
		draggingSliderId = "";
		lastRedrawMx = -9999.0;
		lastRedrawMy = -9999.0;
		lastTipText = "";
		pauseArtIdx = (pauseArtIdx + 1) % 7;
		root.visible = true;
		titleTxt.text = "游戏已暂停";
		subtitleTxt.text = stageTitle != null && stageTitle.length > 0 ? stageTitle : "调整设置或继续战斗";
		settingsPageRoot.visible = true;
		controlsPageRoot.visible = false;
		refreshPauseArtwork();
		rebuildActionButtons();
		redrawWidgets(-1, -1);
	}

	public function close():Void {
		if (!isOpen) return;
		isOpen = false;
		draggingSliderId = "";
		root.visible = false;
		saveOptions();
		if (onClose != null) onClose();
	}

	public function handleEscape():Bool {
		if (!isOpen) return false;
		audio.playSfx("tap");
		if (isPauseMode) {
			close();
			if (onResume != null) onResume();
		} else {
			close();
		}
		return true;
	}

	function getToggleVal(id:String):Bool {
		return switch (id) {
			case "bloodAndGore": options.bloodAndGore;
			case "autoCollect": options.autoCollect;
			case "skipTalks": options.skipTalks;
			case "fastForwardDefault": options.fastForwardDefault;
			case "muted": options.muted;
			default: false;
		};
	}

	function flipToggle(id:String):Void {
		switch (id) {
			case "bloodAndGore": options.bloodAndGore = !options.bloodAndGore;
			case "autoCollect": options.autoCollect = !options.autoCollect;
			case "skipTalks": options.skipTalks = !options.skipTalks;
			case "fastForwardDefault": options.fastForwardDefault = !options.fastForwardDefault;
			case "muted":
				options.muted = !options.muted;
				applyAudioSettings();
			default:
		}
		saveOptions();
		if (onOptionsChanged != null) onOptionsChanged(options);
	}

	function setSliderFromMouse(sl:OptionSliderRow, mx:Float):Void {
		var t = clamp01((mx - sl.trackX) / Math.max(1.0, sl.trackW));
		if (sl.id == "bgm") {
			options.bgmVolume = t;
			audio.bgmVolume = t;
		} else if (sl.id == "sfx") {
			options.sfxVolume = t;
			audio.sfxVolume = t;
		}
		saveOptions();
		if (onOptionsChanged != null) onOptionsChanged(options);
	}

	function redrawWidgets(mx:Float, my:Float):Void {
		// Sub-tabs
		tabSettingsBg.tile = !showingControls ? assets.uiButtonPressed : (inRect(mx, my, tabSettingsRect) ? assets.uiButtonHighlight : assets.uiButton);
		tabControlsBg.tile = showingControls ? assets.uiButtonPressed : (inRect(mx, my, tabControlsRect) ? assets.uiButtonHighlight : assets.uiButton);

		// Sliders
		for (sl in sliders) {
			var v = sl.id == "bgm" ? options.bgmVolume : options.sfxVolume;
			sl.valTxt.text = Std.string(Math.round(v * 100)) + "%";
			sl.gfx.clear();
			var cy = sl.y + 16.0;
			sl.gfx.beginFill(0x18130F, 0.95);
			sl.gfx.lineStyle(1, 0x6E563E, 0.95);
			sl.gfx.drawRoundedRect(sl.trackX, cy - 5, sl.trackW, 10, 4);
			sl.gfx.endFill();

			var fillW = Math.max(0.0, sl.trackW * v);
			if (fillW > 1.0) {
				sl.gfx.beginFill(sl.id == "bgm" ? 0x5CC8FF : 0x76E67A, 1.0);
				sl.gfx.drawRoundedRect(sl.trackX + 1, cy - 4, fillW - 2, 8, 3);
				sl.gfx.endFill();
			}
			var kx = sl.trackX + fillW;
			var hov = mx >= sl.trackX - 8 && mx <= sl.trackX + sl.trackW + 8 && my >= sl.y && my <= sl.y + sl.h;
			sl.gfx.beginFill(hov || draggingSliderId == sl.id ? 0xFFF2A8 : 0xE6C672, 1.0);
			sl.gfx.lineStyle(2, 0x362412, 1.0);
			sl.gfx.drawCircle(kx, cy, 9);
			sl.gfx.endFill();
		}

		// Difficulty pills
		for (db in diffBtns) {
			var active = (options.difficulty == db.id);
			var hov = mx >= db.x && mx <= db.x + db.w && my >= db.y && my <= db.y + db.h;
			var activeFill = switch (db.id) {
				case "mvz2:easy": 0x2B5E34;
				case "mvz2:hard": 0x7A2424;
				default: 0x6E5124;
			};
			db.gfx.clear();
			db.gfx.beginFill(active ? activeFill : (hov ? 0x382D24 : 0x221B15), 0.96);
			db.gfx.lineStyle(active ? 2 : 1, active ? 0xFFE680 : 0x6A5540, 0.95);
			db.gfx.drawRoundedRect(db.x, db.y, db.w, db.h, 5);
			db.gfx.endFill();
			db.txt.textColor = active ? 0xFFE680 : 0xE2D8C8;
		}

		// Toggles
		for (tg in toggles) {
			var on = getToggleVal(tg.id);
			var hov = mx >= tg.x && mx <= tg.x + tg.w && my >= tg.y && my <= tg.y + tg.h;
			tg.gfx.clear();
			tg.gfx.beginFill(hov ? 0x342920 : 0x221B16, 0.92);
			tg.gfx.lineStyle(1, hov ? 0xC8A570 : 0x5B4837, 0.95);
			tg.gfx.drawRoundedRect(tg.x, tg.y, tg.w, tg.h, 5);
			tg.gfx.endFill();

			// On/Off capsule badge
			tg.gfx.beginFill(on ? 0x2D6E3B : 0x4A2622, 1.0);
			tg.gfx.lineStyle(1, on ? 0x7BF29A : 0xB85D52, 0.95);
			tg.gfx.drawRoundedRect(tg.x + tg.w - 68, tg.y + 5, 56, tg.h - 10, 4);
			tg.gfx.endFill();

			tg.stateTxt.text = on ? "开启" : "关闭";
			tg.stateTxt.textColor = on ? 0xAAFFBB : 0xFFB0A0;
		}

		// FPS Limit pills (30 / 60 / 120)
		var curFps = getFpsLimit();
		for (fb in fpsBtns) {
			var active = (curFps == fb.fps);
			var hov = mx >= fb.x && mx <= fb.x + fb.w && my >= fb.y && my <= fb.y + fb.h;
			fb.gfx.clear();
			fb.gfx.beginFill(active ? 0x2D6E3B : (hov ? 0x3A2E24 : 0x1A1410), 0.98);
			fb.gfx.lineStyle(active ? 1.8 : 1.0, active ? 0xFFE680 : 0x6A5540, 0.95);
			fb.gfx.drawRoundedRect(fb.x, fb.y, fb.w, fb.h, 4);
			fb.gfx.endFill();
			fb.txt.textColor = active ? 0xFFE680 : 0xDCD2C2;
		}

		// Bottom action buttons
		for (b in actionBtns) {
			var hov = mx >= b.x && mx <= b.x + b.w && my >= b.y && my <= b.y + b.h;
			b.bg.tile = hov ? assets.uiButtonHighlight : assets.uiButton;
		}
	}

	public function handleMouseDown(mx:Float, my:Float):Bool {
		if (!isOpen) return false;
		if (!showingControls) {
			for (sl in sliders) {
				if (mx >= sl.trackX - 10 && mx <= sl.trackX + sl.trackW + 10 && my >= sl.y && my <= sl.y + sl.h) {
					draggingSliderId = sl.id;
					setSliderFromMouse(sl, mx);
					redrawWidgets(mx, my);
					return true;
				}
			}
		}
		return handleClick(mx, my);
	}

	public function handleMouseMove(mx:Float, my:Float):Void {
		if (!isOpen || draggingSliderId.length == 0) return;
		for (sl in sliders) {
			if (sl.id == draggingSliderId) {
				setSliderFromMouse(sl, mx);
				redrawWidgets(mx, my);
				break;
			}
		}
	}

	public function handleMouseUp(mx:Float, my:Float):Void {
		if (!isOpen) return;
		if (draggingSliderId.length > 0) {
			if (draggingSliderId == "sfx") audio.playSfx("tap");
			draggingSliderId = "";
			redrawWidgets(mx, my);
		}
	}

	public function handleClick(mx:Float, my:Float):Bool {
		if (!isOpen) return false;

		// Sub-tabs
		if (inRect(mx, my, tabSettingsRect)) {
			showingControls = false;
			settingsPageRoot.visible = true;
			controlsPageRoot.visible = false;
			refreshPauseArtwork();
			audio.playSfx("tap");
			redrawWidgets(mx, my);
			return true;
		}
		if (inRect(mx, my, tabControlsRect)) {
			showingControls = true;
			settingsPageRoot.visible = false;
			controlsPageRoot.visible = true;
			refreshPauseArtwork();
			audio.playSfx("tap");
			redrawWidgets(mx, my);
			return true;
		}

		// Settings widgets
		if (!showingControls) {
			for (sl in sliders) {
				if (mx >= sl.trackX - 10 && mx <= sl.trackX + sl.trackW + 10 && my >= sl.y && my <= sl.y + sl.h) {
					setSliderFromMouse(sl, mx);
					audio.playSfx("tap");
					redrawWidgets(mx, my);
					return true;
				}
			}
			for (db in diffBtns) {
				if (mx >= db.x && mx <= db.x + db.w && my >= db.y && my <= db.y + db.h) {
					if (options.difficulty != db.id) {
						options.difficulty = db.id;
						saveOptions();
						if (onDifficultyChanged != null) onDifficultyChanged(db.id);
						if (onOptionsChanged != null) onOptionsChanged(options);
					}
					audio.playSfx("pick");
					redrawWidgets(mx, my);
					return true;
				}
			}
			for (tg in toggles) {
				if (mx >= tg.x && mx <= tg.x + tg.w && my >= tg.y && my <= tg.y + tg.h) {
					flipToggle(tg.id);
					audio.playSfx("tap");
					redrawWidgets(mx, my);
					return true;
				}
			}
			for (fb in fpsBtns) {
				if (mx >= fb.x && mx <= fb.x + fb.w && my >= fb.y && my <= fb.y + fb.h) {
					if (getFpsLimit() != fb.fps) {
						options.fpsLimit = fb.fps;
						saveOptions();
						if (onFpsLimitChanged != null) onFpsLimitChanged(fb.fps);
						if (onOptionsChanged != null) onOptionsChanged(options);
					}
					audio.playSfx("pick");
					redrawWidgets(mx, my);
					return true;
				}
			}
		}

		// Action buttons
		for (b in actionBtns) {
			if (mx >= b.x && mx <= b.x + b.w && my >= b.y && my <= b.y + b.h) {
				audio.playSfx("tap");
				switch (b.id) {
					case "close":
						close();
					case "credits":
						close();
						if (onOpenCredits != null) onOpenCredits();
					case "resume":
						close();
						if (onResume != null) onResume();
					case "restart":
						close();
						if (onRestartStage != null) onRestartStage();
					case "map":
						close();
						if (onReturnMap != null) onReturnMap();
					case "mainmenu":
						close();
						if (onReturnMainMenu != null) onReturnMainMenu();
					default:
				}
				return true;
			}
		}

		// Clicking outside dialog closes cleanly
		if (mx < PANEL_X || mx > PANEL_X + PANEL_W || my < PANEL_Y || my > PANEL_Y + PANEL_H) {
			audio.playSfx("tap");
			if (isPauseMode) {
				close();
				if (onResume != null) onResume();
			} else {
				close();
			}
			return true;
		}

		return true;
	}

	public function handleWheel(delta:Float, mx:Float, my:Float):Bool {
		return isOpen;
	}

	public function update(dt:Float, mx:Float, my:Float):Void {
		if (!isOpen) return;

		if (draggingSliderId.length > 0) {
			handleMouseMove(mx, my);
		}

		// Contextual hover tooltip
		var tip = showingControls ? "熟悉快捷键可大幅提升战斗操作效率。" : "拖动滑块调整音量，点击开关切换游戏选项。";
		if (!showingControls) {
			for (db in diffBtns) {
				if (mx >= db.x && mx <= db.x + db.w && my >= db.y && my <= db.y + db.h) {
					tip = switch (db.id) {
						case "mvz2:easy": "简单难度：怪物较弱，适合轻松体验剧情与关卡。";
						case "mvz2:hard": "困难难度：怪物更强、波次更密集，通关奖励金钱翻倍！";
						default: "普通难度：标准的 MVZ2 原版平衡体验。";
					};
				}
			}
			for (tg in toggles) {
				if (mx >= tg.x && mx <= tg.x + tg.w && my >= tg.y && my <= tg.y + tg.h) {
					tip = tg.tooltip;
				}
			}
			for (fb in fpsBtns) {
				if (mx >= fb.x && mx <= fb.x + fb.w && my >= fb.y && my <= fb.y + fb.h) {
					tip = switch (fb.fps) {
						case 30: "30 FPS：最低 CPU 与显卡占用，适合低配电脑或高画质录屏。";
						case 120: "120 FPS：高刷新率体验，显卡占用适中。";
						default: "60 FPS（推荐）：画面稳定顺滑，大幅降低显卡占用，OBS 录屏不卡顿。";
					};
				}
			}
		}
		if (tip != lastTipText) {
			lastTipText = tip;
			tooltipTxt.text = tip;
		}
		if (Math.abs(mx - lastRedrawMx) > 0.5 || Math.abs(my - lastRedrawMy) > 0.5 || draggingSliderId.length > 0) {
			lastRedrawMx = mx;
			lastRedrawMy = my;
			redrawWidgets(mx, my);
		}
	}

	static inline function clamp01(v:Float):Float {
		return v < 0.0 ? 0.0 : (v > 1.0 ? 1.0 : v);
	}

	static inline function inRect(mx:Float, my:Float, r:{x:Float, y:Float, w:Float, h:Float}):Bool {
		return mx >= r.x && mx <= r.x + r.w && my >= r.y && my <= r.y + r.h;
	}
}
