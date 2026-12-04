package mvz2.heaps;

import h2d.Bitmap;
import h2d.Graphics;
import h2d.Object;
import h2d.ScaleGrid;
import h2d.Text;
import h2d.Tile;
import mvz2.data.SaveManager;
import mvz2.vanilla.VanillaIDs;

typedef SpriteBtn = {
	id:String,
	label:String,
	hint:String,
	lockHint:String,
	bm:Bitmap,
	tiles:Array<Tile>,
	cx:Float,
	cy:Float,
	hw:Float,
	hh:Float,
	lockBadge:Object,
	unlocked:Bool
};

typedef ModalBtn = {
	id:String,
	x:Float,
	y:Float,
	w:Float,
	h:Float,
	bg:ScaleGrid,
	txt:Text
};

enum MenuModalKind {
	None;
	Options;
	Help;
	UserManage;
	Archive;
}

/**
 * 1:1 MVZ2 Main Menu & Basement Submenu (Assets/Prefabs/Mainmenu/Mainmenu.prefab + metas/mainmenuviews.xml):
 *   - Native 100-PPU unstretched room framing (1200x675 centered at 512x300), exact Fig. 4 alignment!
 *   - Main Room: dynamic chapter WindowView (default..mountain), profile sign synced to save.data.profileName,
 *     user_manage, adventure (Iron Sword), options, more_menus, help, quit, plus Arcade & MusicRoom tables.
 *   - Smooth vertical camera slide (y: 0 -> -930) across spruce_planks floor into submenu_background.png
 *     with ZERO overlap between birch shelf signs and pedestals/tables:
 *     Back, Archive (剧情档案), WorldMap (世界地图), Credits (制作人员), Stats (统计), Achievements (成就),
 *     Almanac (图鉴), and Store (香霖堂商店).
 *   - Respects SaveManager unlock flags (per metas/unlocks.xml) with clear lock badges & hover unlock hints,
 *     while maintaining 100% backwards compatibility with all existing Main.hx callbacks!
 */
class MainMenuUI {
	static inline final VIEW_WIDTH:Int = 1024;
	static inline final VIEW_HEIGHT:Int = 600;
	static inline final SUBMENU_OFFSET_Y:Float = 930.0; // Exact Mainmenu.prefab Submenu y = -9.3 (100 PPU)

	public final root:Object;
	final worldRoot:Object;
	final assets:AssetBank;
	final save:SaveManager;

	final windowViewBm:Bitmap;
	final windowViewCache:Map<String, Null<Tile>> = new Map();
	final spriteBtns:Array<SpriteBtn> = [];
	final rightSignRect = {x: 566.0, y: 66.0, w: 122.0, h: 56.0};
	final profileNameValTxt:Text;
	final topRightNameTxt:Text;

	// Non-intrusive hover tooltip bar (only visible while hovering a menu item)
	final tipRoot:Object;
	final tipBg:Graphics;
	final tipTxt:Text;
	var lastHoverBtnId:String = "";
	var lastHoverBtnUnlocked:Bool = false;

	// Smooth camera pan between MainMenu (0) and Submenu (-930)
	var inSubmenu:Bool = false;
	var cameraY:Float = 0.0;

	// Fallback built-in 9-slice modal overlay (used only if external Main.hx screen callbacks aren't wired yet)
	final modalRoot:Object;
	final modalDim:Graphics;
	final modalForm:ScaleGrid;
	final modalTitleTxt:Text;
	final modalBodyTxt:Text;
	final modalBtnsRoot:Object;
	final modalBtns:Array<ModalBtn> = [];
	var activeModal:MenuModalKind = None;
	var musicIdx:Int = 0;

	public var isOpen:Bool = true;
	public var unlockAllPreview:Bool = false;

	// Legacy / core Main.hx callbacks (100% preserved!)
	public var onStartAdventure:Null<Void->Void> = null;
	public var onOpenMap:Null<Void->Void> = null;
	public var onSelectStage:Null<String->String->String->Void> = null;
	public var onReplayTalk:Null<String->Void> = null;
	public var onToggleMute:Null<Void->Void> = null;
	public var onPlayBgm:Null<String->Void> = null;
	public var onQuit:Null<Void->Void> = null;

	// Wave 2/3 full 1:1 Main Menu & Submenu screen callbacks
	public var onOpenUserProfile:Null<Void->Void> = null;
	public var onOpenOptions:Null<Void->Void> = null;
	public var onOpenHelp:Null<Void->Void> = null;
	public var onOpenAlmanac:Null<Void->Void> = null;
	public var onOpenStore:Null<Void->Void> = null;
	public var onOpenMusicRoom:Null<Void->Void> = null;
	public var onOpenArchive:Null<Void->Void> = null;
	public var onOpenArcade:Null<Void->Void> = null;
	public var onOpenStats:Null<Void->Void> = null;
	public var onOpenAchievements:Null<Void->Void> = null;
	public var onOpenWorldMap:Null<Void->Void> = null;
	public var onOpenCredits:Null<Void->Void> = null;

	public function new(assets:AssetBank, save:SaveManager, parent:Object) {
		this.assets = assets;
		this.save = save;
		this.root = new Object(parent);

		worldRoot = new Object(root);
		var font = assets.cnFont;

		// =========================================================================
		// 1. MAINMENU FLOOR (world y = 0 -> screen center 512, 300 at exact 100 PPU)
		// =========================================================================

		// Seamless connecting spruce planks floor strip between MainMenu (y=0) and Submenu (y=930)
		var floorGfx = new Graphics(worldRoot);
		floorGfx.beginFill(0x4E3620, 1.0);
		floorGfx.drawRect(0, 620, VIEW_WIDTH, 320);
		floorGfx.endFill();
		var plankW = 64.0;
		var plankH = 64.0;
		for (row in 0...5) {
			for (col in 0...17) {
				var p = new Bitmap(assets.mainmenuSprucePlanks, worldRoot);
				p.setPosition(col * plankW, 632 + row * plankH);
				p.setScale(4.0);
				p.color.set(0.76, 0.72, 0.68, 1.0);
			}
		}

		// WindowView (world 0, +0.91 -> 512, 209) behind mainmenu.png glass cutout!
		windowViewBm = new Bitmap(assets.mainmenuViewDay, worldRoot);
		windowViewBm.setPosition(512, 209);

		// Steve's Wooden House Interior (1200x675 centered at 512, 300 — native 1:1 scale, ZERO stretch!)
		var roomBm = new Bitmap(assets.mainmenuRoom, worldRoot);
		roomBm.setPosition(512, 300);

		// Exact 1:1 Mainmenu.prefab sprite buttons
		addSpriteBtn("user_manage", "玩家档案管理", "管理、创建或切换玩家档案", "", assets.mainmenuUserManage, 285, 96, 56, 22);
		addSpriteBtn("adventure", "冒险模式", "继续主线冒险或进入章节大地图", "", assets.mainmenuAdventure, 512, 97, 45, 48);
		addSpriteBtn("options", "选项", "调节音量、难度与游戏设置", "", assets.mainmenuOptions, 290, 376, 46, 62);
		addSpriteBtn("more_menus", "更多内容", "前往地下室查看图鉴、商店、统计与成就", "", assets.mainmenuMoreMenus, 512, 316, 42, 22);
		addSpriteBtn("help", "帮助指南", "翻阅原版帮助纸条与全系统玩法指南", "", assets.mainmenuHelp, 735, 376, 46, 62);
		addSpriteBtn("quit", "退出游戏", "保存进度并退出游戏", "", assets.mainmenuQuit, 512, 548, 130, 84);
		// Exact MainmenuController.cs: Arcade (-3.34, +0.70) & MusicRoom (+3.45, +0.81) on main room tables
		addSpriteBtn("arcade", "游戏箱 · 街机模式", "挑战 6 个小游戏、7 场 Boss 复仇战与 15 关我是僵尸", "通关梦殿大祀庙 4-6 后解锁", assets.mainmenuArcade, 512 - 334, 300 - 70, 120, 74);
		addSpriteBtn("music_room", "音乐室", "播放 MVZ2 全部 43 首原声背景音乐", "通关辉针城 3-5 后解锁", assets.mainmenuMusicRoom, 512 + 345, 300 - 81, 128, 88);

		// Left Wooden Sign: "你的名字是：" + dynamic save.data.profileName (exact Mainmenu.prefab YourName)
		var nameLabel = new Text(font, worldRoot);
		nameLabel.text = "你的名字是：";
		nameLabel.setPosition(396, 70);
		nameLabel.setScale(0.60);
		nameLabel.textAlign = Center;
		nameLabel.textColor = 0x160E07;

		profileNameValTxt = new Text(font, worldRoot);
		profileNameValTxt.text = "史蒂夫";
		profileNameValTxt.setPosition(397, 92);
		profileNameValTxt.setScale(0.86);
		profileNameValTxt.textAlign = Center;
		profileNameValTxt.textColor = 0x160E07;

		// Right Wooden Sign: clean "冒险模式" ONLY (exact Mainmenu.prefab Adventure label)
		var advLabel = new Text(font, worldRoot);
		advLabel.text = "冒险模式";
		advLabel.setPosition(627, 81);
		advLabel.setScale(0.94);
		advLabel.textAlign = Center;
		advLabel.textColor = 0x160E07;

		// Upper-Right Wall Version Number "0.7.0" with crisp black pixel outline
		addOutlinedText(worldRoot, "0.7.0", 738, 84, 0.80, 0xFFFFFF);

		// =========================================================================
		// 2. SUBMENU FLOOR (world y = -9.3 -> screen center 512, 1230 at exact 100 PPU)
		// =========================================================================
		var subCy = 300.0 + SUBMENU_OFFSET_Y; // 1230.0
		var subBg = new Bitmap(assets.mainmenuSubmenuBg, worldRoot);
		subBg.setPosition(512, subCy);

		// Exact 1:1 Submenu basement buttons from Mainmenu.prefab (ZERO overlap with birch shelf labels!)
		addSpriteBtn("back_to_main", "返回主菜单", "回到木屋主界面", "", assets.mainmenuBackToMain, 512, subCy - 210, 44, 22);
		addSpriteBtn("archive", "剧情档案", "回顾全部 8 章完整主线剧情对话", "", assets.mainmenuArchive, 512 - 238, subCy + 22, 68, 76);
		addSpriteBtn("world_map", "世界地图", "打开幻想乡全章节世界大地图", "通过序章白昼草坪后解锁", assets.mainmenuAddons, 512 - 122, subCy + 34, 56, 68);
		addSpriteBtn("credits", "制作人员", "观看 MVZ2 完整制作人员名单", "", assets.mainmenuCustomize, 512, subCy + 34, 54, 68);
		addSpriteBtn("stats", "统计数据", "查看总游戏时间与 16 类战斗战绩统计", "", assets.mainmenuStats, 512 + 121, subCy + 34, 56, 68);
		addSpriteBtn("achievements", "成就系统", "查看 14 项特色成就与达成进度", "", assets.mainmenuAchievement, 512 + 240, subCy + 34, 68, 68);
		addSpriteBtn("almanac", "图鉴", "查阅全部器械、怪物、制品与世界观设定", "通关万圣夜 1-5 后解锁", assets.mainmenuAlmanac, 512 - 421, subCy + 174, 150, 130);
		addSpriteBtn("store", "香霖堂商店", "购买蓝图槽位、制品槽位与强力升级", "通关梦境世界 2-5 后解锁", assets.mainmenuStore, 512 + 421, subCy + 180, 150, 120);

		// Clean Submenu birch-shelf labels (exact Mainmenu.prefab Labels y = -8.38 -> subCy - 102, ZERO overlap!)
		addShelfLabel("剧情档案", 512 - 224, subCy - 102);
		addShelfLabel("世界地图", 512 - 112, subCy - 102);
		addShelfLabel("制作人员", 512, subCy - 102);
		addShelfLabel("统计", 512 + 112, subCy - 102);
		addShelfLabel("成就", 512 + 224, subCy - 102);

		// Subtle top-right player name (synced to save.data.profileName)
		topRightNameTxt = new Text(font, root);
		topRightNameTxt.text = "史蒂夫";
		topRightNameTxt.setPosition(1008, 10);
		topRightNameTxt.setScale(0.72);
		topRightNameTxt.textAlign = Right;
		topRightNameTxt.textColor = 0xFFFFFF;
		topRightNameTxt.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.95};

		// Subtle screen-space hover tooltip pill (hidden unless hovering a button)
		tipRoot = new Object(root);
		tipRoot.visible = false;
		tipBg = new Graphics(tipRoot);
		tipTxt = new Text(font, tipRoot);
		tipTxt.setScale(0.62);
		tipTxt.textAlign = Center;
		tipTxt.textColor = 0xFFFFFF;
		tipTxt.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.95};

		// =========================================================================
		// 3. CLEAN 9-SLICE FALLBACK MODAL OVERLAY (when Main.hx hasn't wired dedicated screens yet)
		// =========================================================================
		modalRoot = new Object(root);
		modalRoot.visible = false;

		modalDim = new Graphics(modalRoot);
		modalDim.beginFill(0x000000, 0.56);
		modalDim.drawRect(0, 0, VIEW_WIDTH, VIEW_HEIGHT);
		modalDim.endFill();

		modalForm = new ScaleGrid(assets.uiForm, 10, 10, modalRoot);
		modalForm.setPosition(222, 92);
		modalForm.width = 580;
		modalForm.height = 416;

		modalTitleTxt = new Text(font, modalRoot);
		modalTitleTxt.setPosition(512, 114);
		modalTitleTxt.setScale(0.95);
		modalTitleTxt.textAlign = Center;
		modalTitleTxt.textColor = 0xFFE680;
		modalTitleTxt.dropShadow = {dx: 2, dy: 2, color: 0x000000, alpha: 0.95};

		modalBodyTxt = new Text(font, modalRoot);
		modalBodyTxt.setPosition(264, 158);
		modalBodyTxt.setScale(0.70);
		modalBodyTxt.lineSpacing = 5;
		modalBodyTxt.textColor = 0xF2ECE4;

		modalBtnsRoot = new Object(modalRoot);

		refreshLabels();
	}

	function addSpriteBtn(id:String, label:String, hint:String, lockHint:String, tiles:Array<Tile>, cx:Float, cy:Float, hw:Float, hh:Float):Void {
		var bm = new Bitmap(tiles[0], worldRoot);
		bm.setPosition(cx, cy);

		var lockBadge = new Object(worldRoot);
		lockBadge.setPosition(cx, cy);
		lockBadge.visible = false;

		var g = new Graphics(lockBadge);
		g.beginFill(0x161218, 0.84);
		g.lineStyle(1, 0xA896A6, 0.92);
		g.drawRect(-34, -12, 68, 24);
		g.endFill();

		var lt = new Text(assets.cnFont, lockBadge);
		lt.text = "未解锁";
		lt.setPosition(0, -9);
		lt.setScale(0.54);
		lt.textAlign = Center;
		lt.textColor = 0xE6DCE6;
		lt.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.95};

		spriteBtns.push({
			id: id,
			label: label,
			hint: hint,
			lockHint: lockHint,
			bm: bm,
			tiles: tiles,
			cx: cx,
			cy: cy,
			hw: hw,
			hh: hh,
			lockBadge: lockBadge,
			unlocked: true
		});
	}

	function addShelfLabel(text:String, x:Float, y:Float):Void {
		var t = new Text(assets.cnFont, worldRoot);
		t.text = text;
		t.setPosition(x, y);
		t.setScale(0.68);
		t.textAlign = Center;
		t.textColor = 0x1A1109;
	}

	function addOutlinedText(parent:Object, str:String, x:Float, y:Float, scale:Float, color:Int):Void {
		var offsets = [[-2, 0], [2, 0], [0, -2], [0, 2], [-1, -1], [1, -1], [-1, 1], [1, 1]];
		for (o in offsets) {
			var sh = new Text(assets.cnFont, parent);
			sh.text = str;
			sh.setPosition(x + o[0], y + o[1]);
			sh.setScale(scale);
			sh.textAlign = Center;
			sh.textColor = 0x101010;
		}
		var fg = new Text(assets.cnFont, parent);
		fg.text = str;
		fg.setPosition(x, y);
		fg.setScale(scale);
		fg.textAlign = Center;
		fg.textColor = color;
	}

	function openModal(kind:MenuModalKind, muted:Bool):Void {
		activeModal = kind;
		modalRoot.visible = (kind != None);
		modalBtnsRoot.removeChildren();
		modalBtns.resize(0);
		if (kind == None) return;

		var profName = getProfileDisplayName();
		switch (kind) {
			case Options:
				modalTitleTxt.text = "选项";
				var cleared = save.data.clearedStages.length;
				modalBodyTxt.text = assets.wrapCnText(
					'当前主线进度：已通关 $cleared 关（当前章节：${save.data.currentChapter}）\n可在此切换音频开关、进入大地图或切换测试全解锁存档。',
					496.0, 0.70
				);
				addModalBtn("toggle_mute", 332, 232, 360, 44, muted ? "音效与背景音乐：静音" : "音效与背景音乐：开启");
				addModalBtn("open_map", 332, 286, 360, 44, "打开世界大地图");
				addModalBtn("unlock_all", 332, 340, 174, 42, "解锁全关测试");
				addModalBtn("reset_save", 518, 340, 174, 42, "重置主线存档");
				addModalBtn("close", 412, 434, 200, 44, "返回");

			case Help:
				modalTitleTxt.text = "操作与玩法帮助";
				modalBodyTxt.text = assets.wrapCnText(
					"【战斗操作】\n"
					+ "· 鼠标左键：选中上方蓝图并放置器械，或点击拾取掉落的红石能量。\n"
					+ "· 快捷键 1~8：快速选中蓝图；Q：切换铁镐挖除；E：使用星之碎片激发大招。\n"
					+ "· 快捷键 F：2 倍速战斗；A：自动拾取红石；L：切换昼夜 2D 光照；空格/ESC：暂停。\n\n"
					+ "【主线流程】\n"
					+ "· 点击上方铁剑「冒险模式」开始序章剧情与主线冒险，点击「更多内容」进入地下室查看图鉴、商店、统计与成就！",
					496.0, 0.70
				);
				addModalBtn("close", 412, 434, 200, 44, "我知道了");

			case UserManage:
				modalTitleTxt.text = '玩家存档管理 — $profName';
				var cleared = save.data.clearedStages.length;
				var unlocks = save.data.unlockedContraptions.length;
				modalBodyTxt.text = assets.wrapCnText(
					'当前玩家：$profName\n已通关关卡：$cleared 关\n已解锁器械蓝图：$unlocks 种\n存档文件：mvz2_save.json（通关与对话自动保存）',
					496.0, 0.70
				);
				addModalBtn("open_map", 332, 278, 360, 44, "进入世界大地图");
				addModalBtn("unlock_all", 332, 332, 174, 42, "解锁全关测试");
				addModalBtn("reset_save", 518, 332, 174, 42, "清空重置存档");
				addModalBtn("close", 412, 434, 200, 44, "返回");

			case Archive:
				modalTitleTxt.text = "剧情档案与快速选关";
				modalBodyTxt.text = assets.wrapCnText(
					"选择下方剧情回放或直接跳关挑战（已内置全部 8 章 MVZ2 原版剧情 XML 与角色立绘）：",
					496.0, 0.70
				);
				addModalBtn("talk_prologue", 262, 224, 240, 40, "回放：序章开场对话");
				addModalBtn("talk_halloween", 522, 224, 240, 40, "回放：万圣夜开场对话");
				addModalBtn("talk_boss", 262, 274, 240, 40, "回放：科学怪人决战前");
				addModalBtn("talk_ending", 522, 274, 240, 40, "回放：第一章完结终幕");
				addModalBtn("stage_prologue", 262, 336, 158, 40, "序章 · 白昼草坪");
				addModalBtn("stage_h1", 433, 336, 158, 40, "万圣夜 1-1");
				addModalBtn("stage_boss", 604, 336, 158, 40, "万圣夜 BOSS");
				addModalBtn("close", 412, 434, 200, 44, "返回");

			case None:
		}
	}

	function addModalBtn(id:String, x:Float, y:Float, w:Float, h:Float, label:String):Void {
		var bg = new ScaleGrid(assets.uiButton, 8, 8, modalBtnsRoot);
		bg.setPosition(x, y);
		bg.width = w;
		bg.height = h;

		var txt = new Text(assets.cnFont, modalBtnsRoot);
		txt.text = label;
		txt.setPosition(x + w * 0.5, y + (h - 18) * 0.5);
		txt.setScale(0.72);
		txt.textAlign = Center;
		txt.textColor = 0xFFFFFF;
		txt.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.95};

		modalBtns.push({id: id, x: x, y: y, w: w, h: h, bg: bg, txt: txt});
	}

	public function open():Void {
		isOpen = true;
		root.visible = true;
		activeModal = None;
		modalRoot.visible = false;
		inSubmenu = false;
		cameraY = 0.0;
		worldRoot.y = 0.0;
		tipRoot.visible = false;
		refreshLabels();
	}

	/** Opens directly into the Basement Submenu (matching Unity MainmenuController.SetViewToBasement). */
	public function openToBasement():Void {
		isOpen = true;
		root.visible = true;
		activeModal = None;
		modalRoot.visible = false;
		inSubmenu = true;
		cameraY = -SUBMENU_OFFSET_Y;
		worldRoot.y = cameraY;
		tipRoot.visible = false;
		refreshLabels();
	}

	public function isInSubmenu():Bool {
		return inSubmenu;
	}

	function getProfileDisplayName():String {
		var n = save.data.profileName;
		return (n != null && StringTools.trim(n).length > 0) ? StringTools.trim(n) : "史蒂夫";
	}

	static function isSpecialName(name:String):Bool {
		if (name == null) return false;
		var low = name.toLowerCase();
		return low == "debug" || low == "randomchina" || name == "随机中国";
	}

	function isFreePlayUnlocked():Bool {
		return unlockAllPreview || (save.isChapterUnlocked("mountain") && save.isChapterUnlocked("palace"));
	}

	public function isFeatureUnlocked(id:String):Bool {
		if (isFreePlayUnlocked()) return true;
		return switch (id) {
			case "almanac":
				save.isStageCleared(VanillaIDs.STAGE_HALLOWEEN_5);
			case "store":
				save.isStageCleared(VanillaIDs.STAGE_DREAM_5) || save.data.purchasedProducts.length > 0;
			case "music_room":
				save.isStageCleared(VanillaIDs.STAGE_CASTLE_5);
			case "arcade":
				save.isStageCleared(VanillaIDs.STAGE_MAUSOLEUM_6);
			case "world_map":
				save.isStageCleared(VanillaIDs.STAGE_PROLOGUE) || save.isChapterUnlocked("halloween");
			default:
				true;
		};
	}

	function tryLoadWindowView(viewName:String):Null<Tile> {
		if (windowViewCache.exists(viewName)) return windowViewCache.get(viewName);
		var tile:Null<Tile> = null;
		try {
			var sheet = hxd.Res.loader.load('sprites/mainmenu/view/$viewName.png').toTile();
			if (sheet != null) {
				var h = sheet.height >= 178 ? 89.0 : sheet.height;
				var w = Math.min(446.0, sheet.width);
				tile = sheet.sub(0, 0, w, h, -w * 0.5, -h * 0.5);
			}
		} catch (_:Dynamic) {
			tile = null;
		}
		windowViewCache.set(viewName, tile);
		return tile;
	}

	function resolveWindowViewTile():Tile {
		// Exact metas/mainmenuviews.xml priority order (700 -> 0)
		var order = ["mountain", "palace", "ship", "mausoleum", "castle", "dream", "halloween"];
		for (ch in order) {
			if (save.isChapterUnlocked(ch)) {
				var t = tryLoadWindowView(ch);
				if (t != null) return t;
				if (ch == "halloween") return assets.mainmenuViewHalloween;
			}
		}
		return assets.mainmenuViewDay;
	}

	public function refreshLabels():Void {
		// 1. Update dynamic chapter WindowView
		windowViewBm.tile = resolveWindowViewTile();

		// 2. Sync profile name onto both Left Wooden Sign and top-right HUD label
		var profName = getProfileDisplayName();
		var special = isSpecialName(profName);
		profileNameValTxt.text = profName;
		profileNameValTxt.setScale(profName.length > 5 ? 0.68 : 0.86);
		profileNameValTxt.textColor = special ? 0xB81818 : 0x160E07;

		topRightNameTxt.text = profName;
		topRightNameTxt.textColor = special ? 0xFF6658 : 0xFFFFFF;

		// 3. Apply SaveManager unlock states (per metas/unlocks.xml) with clear visual badges
		for (sb in spriteBtns) {
			var unl = isFeatureUnlocked(sb.id);
			sb.unlocked = unl;
			sb.bm.visible = true;
			sb.lockBadge.visible = !unl;
			if (unl) {
				sb.bm.color.set(1.0, 1.0, 1.0, 1.0);
			} else {
				sb.bm.color.set(0.50, 0.48, 0.54, 0.92);
			}
		}
	}

	public function close():Void {
		isOpen = false;
		root.visible = false;
		activeModal = None;
		modalRoot.visible = false;
		tipRoot.visible = false;
	}

	/** Handles ESC cleanly: closes open modal first, else pans smoothly back up from Submenu! */
	public function handleEscape():Bool {
		if (!isOpen) return false;
		if (activeModal != None) {
			openModal(None, false);
			return true;
		}
		if (inSubmenu) {
			inSubmenu = false;
			return true;
		}
		return false;
	}

	public function onWheel(delta:Float):Void {
		handleWheel(delta);
	}

	public function handleWheel(delta:Float):Void {
		if (!isOpen || activeModal != None || delta == 0.0) return;
		if (delta > 0 && !inSubmenu) inSubmenu = true;
		else if (delta < 0 && inSubmenu) inSubmenu = false;
	}

	public function hasModalOpen():Bool {
		return activeModal != None;
	}

	function selectStage(areaId:String, stageId:String, title:String, muted:Bool):String {
		if (!save.isMapStageUnlocked(assets.talkDb.getStage(stageId))) return "buzzer";
		if (activeModal != None) openModal(None, muted);
		if (onSelectStage != null) onSelectStage(areaId, stageId, title);
		return "pick";
	}

	function showHoverTip(sb:SpriteBtn):Void {
		if (tipRoot.visible && lastHoverBtnId == sb.id && lastHoverBtnUnlocked == sb.unlocked) return;
		lastHoverBtnId = sb.id;
		lastHoverBtnUnlocked = sb.unlocked;

		var text = sb.unlocked
			? '${sb.label}  ·  ${sb.hint}'
			: '${sb.label}（未解锁）  ·  ${sb.lockHint}';
		tipTxt.text = text;
		tipTxt.textColor = sb.unlocked ? 0xFFF3D6 : 0xFFAAA0;

		var tw = Math.min(920.0, Math.max(260.0, tipTxt.textWidth * tipTxt.scaleX + 36.0));
		var th = 32.0;
		var tx = (VIEW_WIDTH - tw) * 0.5;
		// Place near top when hovering bottom-edge Quit button so it never overlaps the sprite
		var ty = (sb.id == "quit") ? 14.0 : (VIEW_HEIGHT - th - 10.0);

		tipBg.clear();
		tipBg.beginFill(0x140E0A, 0.86);
		tipBg.lineStyle(1, sb.unlocked ? 0xC8A26A : 0x995858, 0.92);
		tipBg.drawRect(tx, ty, tw, th);
		tipBg.endFill();

		tipTxt.setPosition(VIEW_WIDTH * 0.5, ty + 6);
		tipRoot.visible = true;
	}

	public function handleClick(mx:Float, my:Float, muted:Bool):String {
		if (!isOpen) return "";

		// 1. Active fallback modal dialog intercepts all clicks
		if (activeModal != None) {
			for (b in modalBtns) {
				if (mx >= b.x && mx <= b.x + b.w && my >= b.y && my <= b.y + b.h) {
					switch (b.id) {
						case "close":
							openModal(None, muted);
							return "tap";
						case "toggle_mute":
							if (onToggleMute != null) onToggleMute();
							openModal(Options, !muted);
							return "tap";
						case "open_map":
							openModal(None, muted);
							if (onOpenWorldMap != null) onOpenWorldMap();
							else if (onOpenMap != null) onOpenMap();
							return "pick";
						case "unlock_all":
							save.unlockAllForFreePlay();
							refreshLabels();
							openModal(activeModal, muted);
							return "chime";
						case "reset_save":
							save.resetProgress();
							refreshLabels();
							openModal(activeModal, muted);
							return "tap";
						case "talk_prologue":
							openModal(None, muted);
							if (onReplayTalk != null) onReplayTalk("mvz2:tutorial");
							return "pick";
						case "talk_halloween":
							openModal(None, muted);
							if (onReplayTalk != null) onReplayTalk("mvz2:halloween_1");
							return "pick";
						case "talk_boss":
							openModal(None, muted);
							if (onReplayTalk != null) onReplayTalk("mvz2:halloween_11");
							return "pick";
						case "talk_ending":
							openModal(None, muted);
							if (onReplayTalk != null) onReplayTalk("mvz2:halloween_11_over");
							return "pick";
						case "stage_prologue":
							return selectStage(VanillaIDs.AREA_DAY, VanillaIDs.STAGE_PROLOGUE, "序章 · 白昼草坪", muted);
						case "stage_h1":
							return selectStage(VanillaIDs.AREA_HALLOWEEN, VanillaIDs.STAGE_HALLOWEEN_1, "第一章 万圣夜 1-1 · 永夜沼泽", muted);
						case "stage_boss":
							return selectStage(VanillaIDs.AREA_HALLOWEEN, VanillaIDs.STAGE_HALLOWEEN_11, "第一章 万圣夜 1-11 · BOSS 科学怪人", muted);
						default:
					}
				}
			}
			// Clicking outside modal form dismisses modal
			if (mx < 222 || mx > 802 || my < 92 || my > 508) {
				openModal(None, muted);
				return "tap";
			}
			return "";
		}

		// Convert screen mouse to worldRoot coordinates
		var wy = my - worldRoot.y;

		// Clicking the right wooden "冒险模式" sign also starts Adventure
		if (!inSubmenu && mx >= rightSignRect.x && mx <= rightSignRect.x + rightSignRect.w && wy >= rightSignRect.y && wy <= rightSignRect.y + rightSignRect.h) {
			if (onStartAdventure != null) onStartAdventure();
			return "pick";
		}

		// 2. Hit-test authentic MVZ2 sprite buttons
		for (sb in spriteBtns) {
			if (!sb.bm.visible) continue;
			if (mx >= sb.cx - sb.hw && mx <= sb.cx + sb.hw && wy >= sb.cy - sb.hh && wy <= sb.cy + sb.hh) {
				if (!sb.unlocked) return "buzzer";
				switch (sb.id) {
					case "adventure":
						if (onStartAdventure != null) onStartAdventure();
						return "pick";
					case "user_manage":
						if (onOpenUserProfile != null) onOpenUserProfile();
						else openModal(UserManage, muted);
						return "tap";
					case "options":
						if (onOpenOptions != null) onOpenOptions();
						else openModal(Options, muted);
						return "tap";
					case "help":
						if (onOpenHelp != null) onOpenHelp();
						else openModal(Help, muted);
						return "paper";
					case "more_menus":
						inSubmenu = true;
						return "tap";
					case "back_to_main":
						inSubmenu = false;
						return "tap";
					case "quit":
						if (onQuit != null) onQuit();
						return "tap";
					case "arcade":
						if (onOpenArcade != null) {
							onOpenArcade();
							return "pick";
						}
						return selectStage(VanillaIDs.AREA_HALLOWEEN, VanillaIDs.STAGE_HALLOWEEN_11, "第一章 万圣夜 1-11 · BOSS 科学怪人", muted);
					case "music_room":
						if (onOpenMusicRoom != null) {
							onOpenMusicRoom();
							return "pick";
						}
						var tracks = ["mainmenu", "day", "halloween", "halloween_map", "halloween_boss"];
						musicIdx = (musicIdx + 1) % tracks.length;
						if (onPlayBgm != null) onPlayBgm(tracks[musicIdx]);
						return "chime";
					case "archive":
						if (onOpenArchive != null) onOpenArchive();
						else openModal(Archive, muted);
						return "tap";
					case "world_map":
						if (onOpenWorldMap != null) onOpenWorldMap();
						else if (onOpenMap != null) onOpenMap();
						return "pick";
					case "credits":
						if (onOpenCredits != null) {
							onOpenCredits();
							return "pick";
						}
						openModal(Options, muted);
						return "tap";
					case "stats":
						if (onOpenStats != null) {
							onOpenStats();
							return "tap";
						}
						if (onOpenMap != null) onOpenMap();
						return "pick";
					case "achievements":
						if (onOpenAchievements != null) {
							onOpenAchievements();
							return "tap";
						}
						if (onOpenMap != null) onOpenMap();
						return "pick";
					case "almanac":
						if (onOpenAlmanac != null) {
							onOpenAlmanac();
							return "paper";
						}
						if (onOpenMap != null) onOpenMap();
						return "pick";
					case "store":
						if (onOpenStore != null) {
							onOpenStore();
							return "pick";
						}
						if (onOpenMap != null) onOpenMap();
						return "pick";
					default:
				}
			}
		}
		return "";
	}

	public function update(dt:Float, mx:Float, my:Float, muted:Bool):Void {
		if (!isOpen) return;

		// Smooth camera slide between MainMenu (0) and Submenu (-930)
		var targetY = inSubmenu ? -SUBMENU_OFFSET_Y : 0.0;
		var alpha = Math.min(1.0, dt * 10.5);
		cameraY += (targetY - cameraY) * alpha;
		if (Math.abs(targetY - cameraY) < 0.5) cameraY = targetY;
		worldRoot.y = cameraY;

		if (activeModal != None) {
			tipRoot.visible = false;
			for (b in modalBtns) {
				var hov = mx >= b.x && mx <= b.x + b.w && my >= b.y && my <= b.y + b.h;
				b.bg.tile = hov ? assets.uiButtonHighlight : assets.uiButton;
			}
			return;
		}

		var wy = my - worldRoot.y;
		var hoveredBtn:Null<SpriteBtn> = null;
		for (sb in spriteBtns) {
			var hov = sb.bm.visible && mx >= sb.cx - sb.hw && mx <= sb.cx + sb.hw && wy >= sb.cy - sb.hh && wy <= sb.cy + sb.hh;
			if (hov) hoveredBtn = sb;
			if (sb.unlocked) {
				sb.bm.tile = (hov && sb.tiles.length > 1) ? sb.tiles[1] : sb.tiles[0];
			} else {
				sb.bm.tile = sb.tiles[0];
			}
		}

		if (hoveredBtn != null) {
			showHoverTip(hoveredBtn);
		} else {
			tipRoot.visible = false;
			lastHoverBtnId = "";
		}
	}
}
