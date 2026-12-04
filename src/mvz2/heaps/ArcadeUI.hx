package mvz2.heaps;

import h2d.Bitmap;
import h2d.Graphics;
import h2d.Mask;
import h2d.Object;
import h2d.ScaleGrid;
import h2d.Text;
import h2d.Tile;
import mvz2.data.SaveManager;
import mvz2.data.TalkData.StageMainlineMeta;
import mvz2.vanilla.VanillaIDs;

enum ArcadeTab {
	Minigames;
	BossRevenge;
	IZombie;
}

typedef ArcadeEntryDef = {
	id:String,
	tab:ArcadeTab,
	stageId:String,
	areaId:String,
	title:String,
	chapterLabel:String,
	description:String,
	iconRef:String,
	isEndless:Bool,
	requiredUnlocks:Array<String>,
	hiddenUntil:Array<String>,
	accentColor:Int
};

typedef ArcadeTabBtn = {
	tab:ArcadeTab,
	label:String,
	accent:Int,
	x:Float,
	y:Float,
	w:Float,
	h:Float,
	bg:ScaleGrid,
	underline:Graphics,
	txt:Text
};

typedef ArcadeCardWidget = {
	entry:ArcadeEntryDef,
	unlocked:Bool,
	cleared:Bool,
	x:Float,
	y:Float,
	w:Float,
	h:Float,
	root:Object,
	frameBg:ScaleGrid,
	hoverBorder:Graphics,
	badgeGfx:Graphics
};

/**
 * 1:1 MVZ2 Arcade Screen (Assets/Prefabs/Arcade/ + metas/arcade.xml + metas/stages.xml):
 *   - 3 clean category tabs:
 *       1. 小游戏 (6 Chapter Minigames)
 *       2. Boss 复仇战 (7 Boss Revenges)
 *       3. 我是僵尸 (15 I-Zombie Puzzles, including 2 Endless streaks)
 *   - Dynamically merges metas/arcade.xml & TalkDatabase(stages.xml) when present, with complete
 *     1:1 built-in metadata & sprite fallbacks so it compiles and renders cleanly out of the box.
 *   - 5-column scrollable card grid (matching ArcadePage.prefab), cleared difficulty trophies,
 *     hover highlights, mouse wheel scrolling, CJK-wrapped descriptions, and clean callbacks.
 */
class ArcadeUI {
	static inline final PANEL_X:Float = 28.0;
	static inline final PANEL_Y:Float = 18.0;
	static inline final PANEL_W:Float = 968.0;
	static inline final PANEL_H:Float = 564.0;

	static inline final VIEW_X:Float = 46.0;
	static inline final VIEW_Y:Float = 128.0;
	static inline final VIEW_W:Float = 916.0;
	static inline final VIEW_H:Float = 342.0;

	static inline final GRID_COLS:Int = 5;
	static inline final CARD_W:Float = 172.0;
	static inline final CARD_H:Float = 136.0;
	static inline final CARD_GAP_X:Float = 12.0;
	static inline final CARD_GAP_Y:Float = 12.0;

	static inline final INFO_X:Float = 46.0;
	static inline final INFO_Y:Float = 480.0;
	static inline final INFO_W:Float = 932.0;
	static inline final INFO_H:Float = 86.0;

	public final root:Object;
	final assets:AssetBank;
	final save:SaveManager;

	final allEntries:Array<ArcadeEntryDef> = [];
	final tabBtns:Array<ArcadeTabBtn> = [];
	final cards:Array<ArcadeCardWidget> = [];
	final iconCache:Map<String, Null<Tile>> = new Map();
	var trophyTiles:Array<Tile> = [];

	final summaryTxt:Text;
	final closeBtnBg:ScaleGrid;
	final closeRect = {x: 846.0, y: 30.0, w: 132.0, h: 36.0};

	final scrollMask:Mask;
	final scrollContent:Object;
	final scrollBarGfx:Graphics;
	var scrollY:Float = 0.0;
	var targetScrollY:Float = 0.0;
	var maxScrollY:Float = 0.0;

	final infoTitleTxt:Text;
	final infoBadgeTxt:Text;
	final infoDescTxt:Text;

	public var isOpen:Bool = false;
	public var activeTab:ArcadeTab = Minigames;
	public var unlockAllOverride:Bool = false;
	public var hideLockedEntries:Bool = false;

	public var onLaunchArcadeStage:Null<String->String->String->Void> = null;
	public var onClose:Null<Void->Void> = null;
	public var getStageClearDifficulty:Null<String->String> = null;
	public var getEndlessBestStreak:Null<String->Int> = null;

	var hoveredIndex:Int = -1;
	var defaultHintTitle:String = "";
	var defaultHintBadge:String = "";
	var defaultHintDesc:String = "";

	public function new(assets:AssetBank, save:SaveManager, parent:Object) {
		this.assets = assets;
		this.save = save;
		this.root = new Object(parent);
		this.root.visible = false;

		loadTrophySprites();
		loadEntries();

		// 1. Warm wooden cabinet backdrop (tiled spruce planks + dark vignette)
		var bgDim = new Graphics(root);
		bgDim.beginFill(0x16100B, 1.0);
		bgDim.drawRect(0, 0, LevelRenderer.VIEW_WIDTH, LevelRenderer.VIEW_HEIGHT);
		bgDim.endFill();

		if (assets.mainmenuSprucePlanks != null) {
			var plankSize = 64.0;
			for (row in 0...10) {
				for (col in 0...17) {
					var p = new Bitmap(assets.mainmenuSprucePlanks, root);
					p.setPosition(col * plankSize, row * plankSize);
					p.setScale(4.0);
					p.color.set(0.45, 0.39, 0.34, 1.0);
				}
			}
		}

		var veil = new Graphics(root);
		veil.beginFill(0x0B0806, 0.42);
		veil.drawRect(0, 0, LevelRenderer.VIEW_WIDTH, LevelRenderer.VIEW_HEIGHT);
		veil.endFill();

		// 2. Main 9-slice panel frame
		var panelBg = new ScaleGrid(assets.uiForm, 10, 10, root);
		panelBg.setPosition(PANEL_X, PANEL_Y);
		panelBg.width = PANEL_W;
		panelBg.height = PANEL_H;

		// Header strip accent
		var headerBar = new Graphics(root);
		headerBar.beginFill(0x18110C, 0.72);
		headerBar.drawRect(PANEL_X + 10, PANEL_Y + 8, PANEL_W - 20, 50);
		headerBar.endFill();
		headerBar.lineStyle(1, 0x6A513A, 0.85);
		headerBar.moveTo(PANEL_X + 10, PANEL_Y + 58);
		headerBar.lineTo(PANEL_X + PANEL_W - 10, PANEL_Y + 58);

		var titleTxt = new Text(assets.cnFont, root);
		titleTxt.text = "游戏箱 · ARCADE";
		titleTxt.setPosition(PANEL_X + 24, PANEL_Y + 18);
		titleTxt.setScale(0.95);
		titleTxt.textColor = 0xFFE680;
		titleTxt.dropShadow = {dx: 2, dy: 2, color: 0x000000, alpha: 0.95};

		summaryTxt = new Text(assets.cnFont, root);
		summaryTxt.setPosition(PANEL_X + 290, PANEL_Y + 24);
		summaryTxt.setScale(0.68);
		summaryTxt.textColor = 0xE5D8C5;
		summaryTxt.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.9};

		// Close / Back button (top-right)
		closeBtnBg = new ScaleGrid(assets.uiButton, 8, 8, root);
		closeBtnBg.setPosition(closeRect.x, closeRect.y);
		closeBtnBg.width = closeRect.w;
		closeBtnBg.height = closeRect.h;

		var closeTxt = new Text(assets.cnFont, root);
		closeTxt.text = "返回主菜单";
		closeTxt.setPosition(closeRect.x + closeRect.w * 0.5, closeRect.y + 8);
		closeTxt.setScale(0.68);
		closeTxt.textAlign = Center;
		closeTxt.textColor = 0xFFFFFF;
		closeTxt.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.95};

		// 3. Three category tabs: 小游戏 / Boss 复仇战 / 我是僵尸
		var tabSpecs = [
			{tab: Minigames, label: "小游戏", accent: 0x55E088},
			{tab: BossRevenge, label: "Boss 复仇战", accent: 0xFF6B5A},
			{tab: IZombie, label: "我是僵尸", accent: 0xB882FF}
		];
		var tabW = 296.0;
		var tabH = 38.0;
		var tabGap = 22.0;
		var tabStartX = VIEW_X;
		var tabY = 82.0;
		for (i in 0...tabSpecs.length) {
			var sp = tabSpecs[i];
			var tx = tabStartX + i * (tabW + tabGap);
			var tBg = new ScaleGrid(assets.uiButton, 8, 8, root);
			tBg.setPosition(tx, tabY);
			tBg.width = tabW;
			tBg.height = tabH;

			var underline = new Graphics(root);

			var tTxt = new Text(assets.cnFont, root);
			tTxt.setPosition(tx + tabW * 0.5, tabY + 8);
			tTxt.setScale(0.74);
			tTxt.textAlign = Center;
			tTxt.textColor = 0xFFFFFF;
			tTxt.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.95};

			tabBtns.push({
				tab: sp.tab,
				label: sp.label,
				accent: sp.accent,
				x: tx,
				y: tabY,
				w: tabW,
				h: tabH,
				bg: tBg,
				underline: underline,
				txt: tTxt
			});
		}

		// 4. Scrollable Grid Viewport Backdrop + h2d.Mask
		var viewBg = new Graphics(root);
		viewBg.beginFill(0x130E0A, 0.78);
		viewBg.lineStyle(2, 0x543E2C, 0.92);
		viewBg.drawRect(VIEW_X - 2, VIEW_Y - 2, VIEW_W + 20, VIEW_H + 4);
		viewBg.endFill();

		scrollMask = new Mask(Std.int(VIEW_W), Std.int(VIEW_H), root);
		scrollMask.setPosition(VIEW_X, VIEW_Y);
		scrollContent = new Object(scrollMask);

		scrollBarGfx = new Graphics(root);

		// 5. Bottom Stage Info & Description Bar
		var infoBg = new Graphics(root);
		infoBg.beginFill(0x18120E, 0.86);
		infoBg.lineStyle(2, 0x624A36, 0.95);
		infoBg.drawRect(INFO_X, INFO_Y, INFO_W, INFO_H);
		infoBg.endFill();

		infoTitleTxt = new Text(assets.cnFont, root);
		infoTitleTxt.setPosition(INFO_X + 14, INFO_Y + 8);
		infoTitleTxt.setScale(0.76);
		infoTitleTxt.textColor = 0xFFE680;
		infoTitleTxt.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.95};

		infoBadgeTxt = new Text(assets.cnFont, root);
		infoBadgeTxt.setPosition(INFO_X + INFO_W - 14, INFO_Y + 10);
		infoBadgeTxt.setScale(0.64);
		infoBadgeTxt.textAlign = Right;
		infoBadgeTxt.textColor = 0xA8E6B0;
		infoBadgeTxt.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.95};

		infoDescTxt = new Text(assets.cnFont, root);
		infoDescTxt.setPosition(INFO_X + 14, INFO_Y + 36);
		infoDescTxt.setScale(0.62);
		infoDescTxt.lineSpacing = 3;
		infoDescTxt.textColor = 0xEBE3D7;

		refresh();
	}

	public function open(?tab:ArcadeTab):Void {
		if (tab != null) activeTab = tab;
		isOpen = true;
		root.visible = true;
		scrollY = 0.0;
		targetScrollY = 0.0;
		hoveredIndex = -1;
		refresh();
	}

	public function close():Void {
		isOpen = false;
		root.visible = false;
	}

	public function switchTab(tab:ArcadeTab):Void {
		activeTab = tab;
		scrollY = 0.0;
		targetScrollY = 0.0;
		hoveredIndex = -1;
		refresh();
	}

	public function getEntries(tab:ArcadeTab):Array<ArcadeEntryDef> {
		var out:Array<ArcadeEntryDef> = [];
		for (e in allEntries) {
			if (e.tab == tab) out.push(e);
		}
		return out;
	}

	public function refresh():Void {
		// Update overall cleared counter & per-tab counters
		var totalCleared = 0;
		for (e in allEntries) {
			if (save.isStageCleared(e.stageId)) totalCleared++;
		}
		summaryTxt.text = '总通关：$totalCleared / ${allEntries.length}   ·   滚轮浏览 / 点击卡片开战';

		for (tb in tabBtns) {
			var list = getEntries(tb.tab);
			var cleared = 0;
			for (e in list) if (save.isStageCleared(e.stageId)) cleared++;
			tb.txt.text = '${tb.label} ($cleared/${list.length})';
			var isAct = (tb.tab == activeTab);
			tb.bg.tile = isAct ? assets.uiButtonPressed : assets.uiButton;
			tb.txt.textColor = isAct ? 0xFFE680 : 0xEFEFEF;
			tb.underline.clear();
			if (isAct) {
				tb.underline.beginFill(tb.accent, 1.0);
				tb.underline.drawRect(tb.x + 6, tb.y + tb.h - 4, tb.w - 12, 4);
				tb.underline.endFill();
			}
		}

		// Rebuild card grid for active tab
		scrollContent.removeChildren();
		cards.resize(0);

		var tabEntries = getEntries(activeTab);
		var visibleEntries:Array<ArcadeEntryDef> = [];
		for (e in tabEntries) {
			if (hideLockedEntries && !isEntryVisible(e)) continue;
			visibleEntries.push(e);
		}

		var padX = 8.0;
		var padY = 10.0;
		for (i in 0...visibleEntries.length) {
			var entry = visibleEntries[i];
			var col = i % GRID_COLS;
			var row = Std.int(i / GRID_COLS);
			var cx = padX + col * (CARD_W + CARD_GAP_X);
			var cy = padY + row * (CARD_H + CARD_GAP_Y);
			var unlocked = isEntryUnlocked(entry);
			var cleared = save.isStageCleared(entry.stageId);
			cards.push(buildCardWidget(entry, unlocked, cleared, cx, cy));
		}

		var totalRows = visibleEntries.length == 0 ? 1 : Std.int((visibleEntries.length + GRID_COLS - 1) / GRID_COLS);
		var contentH = padY * 2.0 + totalRows * CARD_H + Math.max(0, totalRows - 1) * CARD_GAP_Y;
		maxScrollY = Math.max(0.0, contentH - VIEW_H);
		scrollY = clampFloat(scrollY, 0.0, maxScrollY);
		targetScrollY = clampFloat(targetScrollY, 0.0, maxScrollY);
		scrollContent.y = -scrollY;
		drawScrollBar();

		// Default bottom info text for active tab
		switch (activeTab) {
			case Minigames:
				defaultHintTitle = "小游戏 · 章节特色挑战 (6 关)";
				defaultHintBadge = "点击任意已解锁卡片进入";
				defaultHintDesc = "收录 MVZ2 全部 6 大章节特色小游戏：锤幽灵、打砖块、小僵尸和大麻烦、飞碟闪电战、重装兵器与原始力量。";
			case BossRevenge:
				defaultHintTitle = "Boss 复仇战 · 七大章节首领再临 (7 关)";
				defaultHintBadge = "支持自选蓝图与制品配装";
				defaultHintDesc = "向科学怪人、梦魇、凋灵、巨人、红龙、上锁箱子与克拉肯发起复仇挑战，赢取高难度荣誉！";
			case IZombie:
				defaultHintTitle = "我是僵尸 · 逆向解谜与无尽连胜 (15 关)";
				defaultHintBadge = "滚轮查看更多关卡";
				defaultHintDesc = "扮演僵尸方派出不死军团攻破器械防线！通关前置谜题逐级解锁后续 15 关及双无尽连胜模式。";
		}
		showInfo(defaultHintTitle, defaultHintBadge, defaultHintDesc, 0xA8E6B0);
	}

	function buildCardWidget(entry:ArcadeEntryDef, unlocked:Bool, cleared:Bool, cx:Float, cy:Float):ArcadeCardWidget {
		var cRoot = new Object(scrollContent);
		cRoot.setPosition(cx, cy);

		// Card 9-slice frame
		var frameBg = new ScaleGrid(assets.uiForm, 8, 8, cRoot);
		frameBg.width = CARD_W;
		frameBg.height = CARD_H;
		if (!unlocked) frameBg.color.set(0.62, 0.60, 0.64, 1.0);

		// Inner artwork box
		var artBox = new Graphics(cRoot);
		var bgTint = unlocked ? darkenHex(entry.accentColor, 0.24) : 0x1A181C;
		artBox.beginFill(bgTint, 0.96);
		artBox.lineStyle(1, unlocked ? entry.accentColor : 0x4A464C, unlocked ? 0.65 : 0.5);
		artBox.drawRect(8, 8, CARD_W - 16, 82);
		artBox.endFill();

		// Stage icon (real sprites/arcade/*.png if available, else themed AssetBank composite!)
		var iconContainer = new Object(cRoot);
		iconContainer.setPosition(CARD_W * 0.5, 49);
		if (unlocked) {
			buildStageIcon(entry, iconContainer);
		} else {
			buildLockedIcon(iconContainer);
		}

		// Bottom title strip (matching ArcadeItem.prefab Bottom 38px plaque)
		var bottomBar = new Graphics(cRoot);
		bottomBar.beginFill(unlocked ? 0x261B13 : 0x1E1B1E, 0.95);
		bottomBar.drawRect(6, 92, CARD_W - 12, 38);
		bottomBar.endFill();
		bottomBar.lineStyle(1, unlocked ? 0x7A5C40 : 0x444048, 0.8);
		bottomBar.moveTo(6, 92);
		bottomBar.lineTo(CARD_W - 6, 92);

		var displayTitle = unlocked ? entry.title : "未解锁";
		var titleScale = displayTitle.length > 8 ? 0.52 : 0.60;
		var wrappedTitle = assets.wrapCnText(displayTitle, CARD_W - 18, titleScale);
		var nameTxt = new Text(assets.cnFont, cRoot);
		nameTxt.text = wrappedTitle;
		nameTxt.setScale(titleScale);
		nameTxt.textAlign = Center;
		nameTxt.lineSpacing = 1;
		nameTxt.textColor = unlocked ? 0xFFF3D6 : 0x9C98A0;
		nameTxt.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.95};
		var lineCount = wrappedTitle.split("\n").length;
		nameTxt.setPosition(CARD_W * 0.5, lineCount > 1 ? 94 : 102);

		// Endless streak overlay (matching ArcadeItem.prefab red hint text!)
		if (unlocked && entry.isEndless) {
			var streak = getEndlessBestStreak != null ? getEndlessBestStreak(entry.stageId) : 0;
			var streakPill = new Graphics(cRoot);
			streakPill.beginFill(0x140808, 0.72);
			streakPill.drawRect(12, 68, CARD_W - 24, 18);
			streakPill.endFill();

			var streakTxt = new Text(assets.cnFont, cRoot);
			streakTxt.text = '最高连胜：$streak';
			streakTxt.setPosition(CARD_W * 0.5, 69);
			streakTxt.setScale(0.50);
			streakTxt.textAlign = Center;
			streakTxt.textColor = 0xFF7B6B;
			streakTxt.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.95};
		}

		// Cleared trophy badge (top-right corner)
		var badgeGfx = new Graphics(cRoot);
		if (cleared) {
			var diff = getStageClearDifficulty != null ? getStageClearDifficulty(entry.stageId) : "normal";
			var trophyIdx = diff == "easy" ? 0 : (diff == "hard" ? 2 : 1);
			var trophyCol = diff == "easy" ? 0xD98B4E : (diff == "hard" ? 0xFFD94A : 0xD8E4F0);

			if (trophyTiles.length > trophyIdx) {
				var tBm = new Bitmap(trophyTiles[trophyIdx], cRoot);
				tBm.setPosition(CARD_W - 22, 22);
				var sc = 26.0 / Math.max(1.0, Math.max(trophyTiles[trophyIdx].width, trophyTiles[trophyIdx].height));
				tBm.setScale(sc);
			} else {
				badgeGfx.beginFill(0x16100A, 0.88);
				badgeGfx.lineStyle(2, trophyCol, 1.0);
				badgeGfx.drawCircle(CARD_W - 21, 21, 12);
				badgeGfx.endFill();

				var star = new Text(assets.cnFont, cRoot);
				star.text = "★";
				star.setPosition(CARD_W - 21, 11);
				star.setScale(0.62);
				star.textAlign = Center;
				star.textColor = trophyCol;
			}
		}

		// Chapter / mode mini pill (top-left)
		if (unlocked) {
			var tagText = switch (entry.tab) {
				case Minigames: "小游戏";
				case BossRevenge: "BOSS";
				case IZombie: entry.isEndless ? "无尽" : "解谜";
			};
			var pillW = 46.0;
			badgeGfx.beginFill(0x120D0A, 0.78);
			badgeGfx.lineStyle(1, entry.accentColor, 0.8);
			badgeGfx.drawRect(10, 10, pillW, 17);
			badgeGfx.endFill();

			var pillTxt = new Text(assets.cnFont, cRoot);
			pillTxt.text = tagText;
			pillTxt.setPosition(10 + pillW * 0.5, 11);
			pillTxt.setScale(0.46);
			pillTxt.textAlign = Center;
			pillTxt.textColor = entry.accentColor;
		}

		var hoverBorder = new Graphics(cRoot);

		return {
			entry: entry,
			unlocked: unlocked,
			cleared: cleared,
			x: cx,
			y: cy,
			w: CARD_W,
			h: CARD_H,
			root: cRoot,
			frameBg: frameBg,
			hoverBorder: hoverBorder,
			badgeGfx: badgeGfx
		};
	}

	function buildStageIcon(entry:ArcadeEntryDef, parent:Object):Void {
		var tile = tryLoadArcadeIcon(entry.iconRef);
		if (tile != null) {
			var bm = new Bitmap(tile, parent);
			var sc = Math.min(132.0 / Math.max(1.0, tile.width), 72.0 / Math.max(1.0, tile.height));
			bm.setScale(sc);
			return;
		}

		// Crisp thematic composite fallback using existing AssetBank tiles
		var g = new Graphics(parent);
		g.beginFill(entry.accentColor, 0.14);
		g.drawCircle(0, 0, 32);
		g.endFill();

		switch (entry.id) {
			case "whack_a_ghost":
				addScaledSprite(assets.ghostHeadwear, parent, -16, 4, 42);
				addScaledSprite(assets.sword, parent, 18, -4, 44, -0.45);
			case "breakout":
				addScaledSprite(assets.obsidianFrames.length > 0 ? assets.obsidianFrames[0] : assets.uiCard, parent, -20, -2, 34);
				addScaledSprite(assets.snowball, parent, 18, -10, 22);
				g.beginFill(0x66D8FF, 0.9);
				g.drawRect(-26, 22, 52, 7);
				g.endFill();
			case "big_trouble_and_little_zombie":
				addScaledSprite(assets.zombieHead, parent, -20, 10, 26);
				addScaledSprite(assets.zombieHead, parent, 12, -2, 46);
			case "ufo_blitz":
				addScaledSprite(assets.tnt, parent, -18, 6, 36);
				var lo = assets.lightningOrbFrames.length > 0 ? assets.lightningOrbFrames[0] : assets.starshardDefault;
				addScaledSprite(lo, parent, 20, -6, 36);
			case "heavy_weapon":
				addScaledSprite(assets.silvenserHead, parent, -16, 4, 38);
				addScaledSprite(assets.soulfireBall, parent, 22, -4, 34);
			case "primal_force":
				var pf = assets.punchtonFrames.length > 0 ? assets.punchtonFrames[0] : assets.dispenserHead;
				addScaledSprite(pf, parent, -14, 4, 40);
				addScaledSprite(assets.dispenserHead, parent, 20, -2, 34);
			case "frankensteins_revenge":
				var fr = assets.frankensteinFrames.length > 0 ? assets.frankensteinFrames[0] : assets.zombieHead;
				addScaledSprite(fr, parent, 0, 2, 58);
			case "nightmare_revenge":
				var nm = assets.ghostHeadwear != null ? assets.ghostHeadwear : assets.zombieHead;
				var bm = addScaledSprite(nm, parent, 0, 2, 54);
				if (bm != null) bm.color.set(0.75, 0.35, 1.0, 1.0);
			case "withers_revenge":
				var sk = assets.skeletonHead;
				addScaledSprite(sk, parent, -22, 4, 30, 0, 0x5A5662);
				addScaledSprite(sk, parent, 0, -4, 38, 0, 0x3E3B46);
				addScaledSprite(sk, parent, 22, 4, 30, 0, 0x5A5662);
			case "the_giants_revenge":
				addScaledSprite(assets.zombieHead, parent, 0, 2, 58, 0, 0xD88870);
			case "red_dragons_revenge":
				addScaledSprite(assets.soulfireBall, parent, -18, 0, 38, 0, 0xFF5533);
				addScaledSprite(assets.frankensteinFrames.length > 0 ? assets.frankensteinFrames[0] : assets.zombieHead, parent, 12, 2, 50, 0, 0xFF6644);
			case "locked_chests_revenge":
				var mc = assets.magichestFrames.length > 0 ? assets.magichestFrames[0] : assets.obsidianFrames[0];
				addScaledSprite(mc, parent, 0, 4, 52, 0, 0xFFD060);
			case "krakens_revenge":
				addScaledSprite(assets.zombieHead, parent, 0, 0, 52, 0, 0x4CE0D8);
			default:
				// I-Zombie puzzles: iconic Zombie / Skeleton crest
				var isSkel = (entry.id == "puzzle_i_skeleton");
				var headTile = isSkel ? assets.skeletonHead : assets.zombieHead;
				addScaledSprite(headTile, parent, -10, 2, 48);
				if (entry.isEndless) {
					var inf = new Text(assets.cnFont, parent);
					inf.text = "∞";
					inf.setPosition(26, -16);
					inf.setScale(1.1);
					inf.textAlign = Center;
					inf.textColor = 0xFFDD66;
					inf.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.95};
				} else {
					addScaledSprite(assets.redstone, parent, 24, 6, 28);
				}
		}
	}

	function buildLockedIcon(parent:Object):Void {
		var g = new Graphics(parent);
		g.lineStyle(3, 0x6A6470, 0.9);
		g.drawCircle(0, -10, 11);
		g.beginFill(0x46424B, 1.0);
		g.lineStyle(2, 0x7A7482, 0.95);
		g.drawRect(-15, -6, 30, 24);
		g.endFill();

		var q = new Text(assets.cnFont, parent);
		q.text = "?";
		q.setPosition(0, -6);
		q.setScale(0.82);
		q.textAlign = Center;
		q.textColor = 0xD0CAD8;
	}

	function addScaledSprite(tile:Null<Tile>, parent:Object, x:Float, y:Float, targetPx:Float, rot:Float = 0.0, tint:Int = 0xFFFFFF):Null<Bitmap> {
		if (tile == null) return null;
		var centered = tile.clone();
		centered.setCenterRatio(0.5, 0.5);
		var bm = new Bitmap(centered, parent);
		bm.setPosition(x, y);
		var maxDim = Math.max(1.0, Math.max(centered.width, centered.height));
		bm.setScale(targetPx / maxDim);
		bm.rotation = rot;
		if (tint != 0xFFFFFF) {
			bm.color.set(((tint >> 16) & 0xFF) / 255.0, ((tint >> 8) & 0xFF) / 255.0, (tint & 0xFF) / 255.0, 1.0);
		}
		return bm;
	}

	function drawScrollBar():Void {
		scrollBarGfx.clear();
		var trackX = VIEW_X + VIEW_W + 5;
		var trackY = VIEW_Y + 2;
		var trackW = 10.0;
		var trackH = VIEW_H - 4;

		scrollBarGfx.beginFill(0x1E1610, 0.85);
		scrollBarGfx.drawRect(trackX, trackY, trackW, trackH);
		scrollBarGfx.endFill();

		if (maxScrollY <= 0.5) {
			scrollBarGfx.beginFill(0x5A4635, 0.55);
			scrollBarGfx.drawRect(trackX + 1, trackY + 2, trackW - 2, trackH - 4);
			scrollBarGfx.endFill();
			return;
		}
		var ratio = VIEW_H / (VIEW_H + maxScrollY);
		var thumbH = Math.max(32.0, (trackH - 4) * ratio);
		var frac = scrollY / maxScrollY;
		var thumbY = trackY + 2 + (trackH - 4 - thumbH) * frac;
		scrollBarGfx.beginFill(0xC99E67, 0.92);
		scrollBarGfx.drawRect(trackX + 1, thumbY, trackW - 2, thumbH);
		scrollBarGfx.endFill();
	}

	function showInfo(title:String, badge:String, desc:String, badgeColor:Int):Void {
		infoTitleTxt.text = title;
		infoBadgeTxt.text = badge;
		infoBadgeTxt.textColor = badgeColor;
		infoDescTxt.text = assets.wrapCnText(desc, INFO_W - 28.0, 0.62);
	}

	public function handleEscape():Bool {
		if (!isOpen) return false;
		close();
		if (onClose != null) onClose();
		return true;
	}

	public function onWheel(delta:Float):Void {
		handleWheel(delta);
	}

	public function handleWheel(delta:Float, ?mx:Float, ?my:Float):Void {
		if (!isOpen || maxScrollY <= 0.0) return;
		// Standard Heaps wheelDelta > 0 scrolls down (same direction across platforms)
		var step = (delta > 0 ? 54.0 : -54.0);
		if (delta == 0.0) return;
		targetScrollY = clampFloat(targetScrollY + step, 0.0, maxScrollY);
	}

	public function handleClick(mx:Float, my:Float):String {
		if (!isOpen) return "";

		// 1. Close button
		if (hitRect(mx, my, closeRect.x, closeRect.y, closeRect.w, closeRect.h)) {
			close();
			if (onClose != null) onClose();
			return "tap";
		}

		// 2. Category tabs
		for (tb in tabBtns) {
			if (hitRect(mx, my, tb.x, tb.y, tb.w, tb.h)) {
				if (activeTab != tb.tab) {
					switchTab(tb.tab);
				}
				return "tap";
			}
		}

		// 3. Scrollbar click jump
		var trackX = VIEW_X + VIEW_W + 2;
		if (maxScrollY > 0.0 && hitRect(mx, my, trackX, VIEW_Y, 16, VIEW_H)) {
			var frac = clampFloat((my - VIEW_Y) / VIEW_H, 0.0, 1.0);
			targetScrollY = frac * maxScrollY;
			return "tap";
		}

		// 4. Cards inside clipped viewport
		if (hitRect(mx, my, VIEW_X, VIEW_Y, VIEW_W, VIEW_H)) {
			var lx = mx - VIEW_X;
			var ly = my - VIEW_Y + scrollY;
			for (c in cards) {
				if (hitRect(lx, ly, c.x, c.y, c.w, c.h)) {
					if (!c.unlocked) return "buzzer";
					if (onLaunchArcadeStage != null) {
						onLaunchArcadeStage(c.entry.areaId, c.entry.stageId, c.entry.title);
					}
					return "pick";
				}
			}
		}

		return "";
	}

	public function update(dt:Float, mx:Float, my:Float):Void {
		if (!isOpen) return;

		// Smooth scroll interpolation
		var diff = targetScrollY - scrollY;
		if (Math.abs(diff) > 0.25) {
			scrollY += diff * Math.min(1.0, dt * 14.0);
			scrollContent.y = -Math.round(scrollY);
			drawScrollBar();
		} else if (scrollY != targetScrollY) {
			scrollY = targetScrollY;
			scrollContent.y = -Math.round(scrollY);
			drawScrollBar();
		}

		// Close button hover
		closeBtnBg.tile = hitRect(mx, my, closeRect.x, closeRect.y, closeRect.w, closeRect.h)
			? assets.uiButtonHighlight : assets.uiButton;

		// Tab hover highlights
		for (tb in tabBtns) {
			var isAct = (tb.tab == activeTab);
			var hov = hitRect(mx, my, tb.x, tb.y, tb.w, tb.h);
			tb.bg.tile = isAct ? assets.uiButtonPressed : (hov ? assets.uiButtonHighlight : assets.uiButton);
		}

		// Card hover detection inside clipped viewport
		var newHover = -1;
		var insideView = hitRect(mx, my, VIEW_X, VIEW_Y, VIEW_W, VIEW_H);
		var lx = mx - VIEW_X;
		var ly = my - VIEW_Y + scrollY;

		for (i in 0...cards.length) {
			var c = cards[i];
			var hov = insideView && hitRect(lx, ly, c.x, c.y, c.w, c.h);
			if (hov) newHover = i;
			c.hoverBorder.clear();
			if (hov) {
				var borderCol = c.unlocked ? 0xFFE680 : 0x998899;
				c.hoverBorder.lineStyle(3, borderCol, 0.95);
				c.hoverBorder.drawRect(2, 2, c.w - 4, c.h - 4);
			}
		}

		if (newHover != hoveredIndex) {
			hoveredIndex = newHover;
			if (hoveredIndex >= 0 && hoveredIndex < cards.length) {
				var c = cards[hoveredIndex];
				if (c.unlocked) {
					var badge = c.cleared ? '★ 已通关 · ${c.entry.chapterLabel}' : '可挑战 · ${c.entry.chapterLabel}';
					var col = c.cleared ? 0xFFE680 : 0x8EF0A4;
					showInfo(c.entry.title, badge, c.entry.description, col);
				} else {
					var reqNames = formatUnlockRequirements(c.entry.requiredUnlocks);
					showInfo("未解锁关卡", '需要前置通关 · ${c.entry.chapterLabel}', '解锁条件：通关 $reqNames 后开启此模式。', 0xFF9988);
				}
			} else {
				showInfo(defaultHintTitle, defaultHintBadge, defaultHintDesc, 0xA8E6B0);
			}
		}
	}

	function isEntryVisible(entry:ArcadeEntryDef):Bool {
		if (unlockAllOverride || isFreePlaySave()) return true;
		return meetsAllConditions(entry.hiddenUntil);
	}

	function isEntryUnlocked(entry:ArcadeEntryDef):Bool {
		if (unlockAllOverride || isFreePlaySave()) return true;
		return meetsAllConditions(entry.hiddenUntil) && meetsAllConditions(entry.requiredUnlocks);
	}

	function isFreePlaySave():Bool {
		return save.isChapterUnlocked("mountain") && save.isChapterUnlocked("palace");
	}

	function meetsAllConditions(reqs:Array<String>):Bool {
		if (reqs == null || reqs.length == 0) return true;
		for (r in reqs) {
			if (r == null || r.length == 0) continue;
			if (StringTools.startsWith(r, "mvz2:level.")) {
				var stId = "mvz2:" + r.substr("mvz2:level.".length);
				if (!save.isStageCleared(stId)) return false;
			} else if (StringTools.startsWith(r, "mvz2:")) {
				if (!save.isStageCleared(r)) return false;
			}
		}
		return true;
	}

	function formatUnlockRequirements(reqs:Array<String>):String {
		if (reqs == null || reqs.length == 0) return "前置关卡";
		var parts:Array<String> = [];
		for (r in reqs) {
			var stId = StringTools.startsWith(r, "mvz2:level.") ? ("mvz2:" + r.substr("mvz2:level.".length)) : r;
			var meta:Null<StageMainlineMeta> = assets.talkDb.getStage(stId);
			if (meta != null) {
				var lbl = meta.dayNumber > 0 ? '${meta.name} 第${meta.dayNumber}天' : meta.name;
				parts.push(lbl);
			} else {
				var found = findTitleByStageId(stId);
				parts.push(found != null ? found : stId);
			}
		}
		return parts.join("、");
	}

	function findTitleByStageId(stageId:String):Null<String> {
		for (e in allEntries) {
			if (e.stageId == stageId) return e.title;
		}
		return null;
	}

	function loadTrophySprites():Void {
		try {
			var sheet = hxd.Res.loader.load("sprites/ui/arcade/clear_trophy.png").toTile();
			if (sheet != null && sheet.width >= 3) {
				var tw = sheet.width / 3.0;
				var th = sheet.height;
				for (i in 0...3) {
					var sub = sheet.sub(i * tw, 0, tw, th, -tw * 0.5, -th * 0.5);
					trophyTiles.push(sub);
				}
			}
		} catch (_:Dynamic) {}
	}

	function tryLoadArcadeIcon(iconRef:String):Null<Tile> {
		if (iconRef == null || iconRef.length == 0) return null;
		if (iconCache.exists(iconRef)) return iconCache.get(iconRef);
		var clean = iconRef;
		var colon = clean.indexOf(":");
		if (colon >= 0) clean = clean.substr(colon + 1);
		var tile:Null<Tile> = null;
		try {
			tile = hxd.Res.loader.load('sprites/$clean.png').toTile();
			if (tile != null) tile.setCenterRatio(0.5, 0.5);
		} catch (_:Dynamic) {
			tile = null;
		}
		iconCache.set(iconRef, tile);
		return tile;
	}

	function loadEntries():Void {
		allEntries.resize(0);
		var builtins = buildBuiltinEntries();
		var byId = new Map<String, ArcadeEntryDef>();
		for (b in builtins) byId.set(b.id, b);

		// Enrich titles & unlock conditions from TalkDatabase (metas/stages.xml) when loaded
		for (b in builtins) {
			var st = assets.talkDb.getStage(b.stageId);
			if (st != null) {
				if (st.name != null && st.name.length > 0) b.title = st.name;
				if (st.requiredUnlocks != null && st.requiredUnlocks.length > 0) {
					b.requiredUnlocks = splitConditionTokens(st.requiredUnlocks);
				}
			}
		}

		// Defensively attempt to parse metas/arcade.xml if present in HeapsPort/res/metas/
		var parsedAny = false;
		try {
			var xmlStr = assets.readText("metas/arcade.xml");
			if (xmlStr != null && xmlStr.length > 0) {
				var rootEl = Xml.parse(xmlStr).firstElement();
				var xmlEntries:Array<ArcadeEntryDef> = [];
				for (el in rootEl.elements()) {
					if (el.nodeName != "minigame" && el.nodeName != "puzzle") continue;
					var id = el.get("id");
					var stage = el.get("stage");
					var area = el.get("area");
					if (id == null || id.length == 0 || stage == null || stage.length == 0) continue;

					var hiddenUntil:Array<String> = [];
					for (hEl in el.elementsNamed("hiddenUntil")) {
						for (cond in hEl.elementsNamed("condition")) {
							var req = cond.get("required");
							if (req != null) {
								for (tok in req.split(" ")) {
									var t = StringTools.trim(tok);
									if (t.length > 0) hiddenUntil.push(t);
								}
							}
						}
					}

					var existing = byId.get(id);
					if (existing != null) {
						existing.stageId = normalizeId(stage);
						if (area != null && area.length > 0) existing.areaId = normalizeId(area);
						if (el.get("icon") != null) existing.iconRef = el.get("icon");
						if (hiddenUntil.length > 0) existing.hiddenUntil = hiddenUntil;
						xmlEntries.push(existing);
					} else {
						var normStage = normalizeId(stage);
						var isRevenge = StringTools.endsWith(id, "_revenge") || StringTools.endsWith(normStage, "_revenge");
						var tab:ArcadeTab = el.nodeName == "puzzle" ? IZombie : (isRevenge ? BossRevenge : Minigames);
						var stMeta = assets.talkDb.getStage(normStage);
						var title = (stMeta != null && stMeta.name.length > 0) ? stMeta.name : id;
						var reqs = (stMeta != null && stMeta.requiredUnlocks.length > 0) ? splitConditionTokens(stMeta.requiredUnlocks) : [];
						xmlEntries.push({
							id: id,
							tab: tab,
							stageId: normStage,
							areaId: area != null ? normalizeId(area) : VanillaIDs.AREA_HALLOWEEN,
							title: title,
							chapterLabel: inferChapterLabel(area),
							description: '街机模式关卡：$title',
							iconRef: el.get("icon") != null ? el.get("icon") : "",
							isEndless: normStage.indexOf("endless") >= 0,
							requiredUnlocks: reqs,
							hiddenUntil: hiddenUntil,
							accentColor: tab == BossRevenge ? 0xFF6B5A : (tab == IZombie ? 0xB882FF : 0x55E088)
						});
					}
				}
				if (xmlEntries.length > 0) {
					for (xe in xmlEntries) allEntries.push(xe);
					parsedAny = true;
				}
			}
		} catch (_:Dynamic) {}

		if (!parsedAny) {
			for (b in builtins) allEntries.push(b);
		}
	}

	static function buildBuiltinEntries():Array<ArcadeEntryDef> {
		return [
			// ===== 6 CHAPTER MINIGAMES (metas/arcade.xml lines 2-7) =====
			{
				id: "whack_a_ghost", tab: Minigames, stageId: "mvz2:whack_a_ghost", areaId: "mvz2:halloween",
				title: "锤幽灵", chapterLabel: "第一章 · 万圣夜",
				description: "挥舞铁剑痛击现身的幽灵、骷髅马与无头骑士头颅，守住墓地防线！",
				iconRef: "mvz2:arcade/whack_a_ghost", isEndless: false,
				requiredUnlocks: [], hiddenUntil: [], accentColor: 0x62E294
			},
			{
				id: "breakout", tab: Minigames, stageId: "mvz2:breakout", areaId: "mvz2:dream",
				title: "打砖块", chapterLabel: "第二章 · 梦境世界",
				description: "操控梦境挡板弹射梦境弹球，粉碎前方僵尸阵列与皇帝僵尸！",
				iconRef: "mvz2:arcade/breakout", isEndless: false,
				requiredUnlocks: ["mvz2:level.mausoleum_9"], hiddenUntil: [], accentColor: 0x62C8FF
			},
			{
				id: "big_trouble_and_little_zombie", tab: Minigames, stageId: "mvz2:big_trouble_and_little_zombie", areaId: "mvz2:castle",
				title: "小僵尸和大麻烦", chapterLabel: "第三章 · 辉针城",
				description: "传送带高速战斗！海量迷你化僵尸与狂战士涌来，善用投掷器与 TNT 清场！",
				iconRef: "mvz2:arcade/big_trouble_and_little_zombie", isEndless: false,
				requiredUnlocks: [], hiddenUntil: [], accentColor: 0xFF9C54
			},
			{
				id: "ufo_blitz", tab: Minigames, stageId: "mvz2:ufo_blitz", areaId: "mvz2:ship",
				title: "飞碟闪电战", chapterLabel: "第五章 · 圣辇船",
				description: "4 波高速亡灵飞碟闪击！利用黑洞炸弹、闪电球与魔术箱阻击空中编队！",
				iconRef: "mvz2:arcade/ufo_blitz", isEndless: false,
				requiredUnlocks: ["mvz2:level.ship_9"], hiddenUntil: [], accentColor: 0x70E8E0
			},
			{
				id: "heavy_weapon", tab: Minigames, stageId: "mvz2:heavy_weapon", areaId: "mvz2:palace",
				title: "重装兵器", chapterLabel: "第六章 · 地灵殿",
				description: "操控重装红石兵器发射猛烈弹幕，迎战地灵殿全明星怪物军团！",
				iconRef: "mvz2:arcade/heavy_weapon", isEndless: false,
				requiredUnlocks: ["mvz2:level.palace_9"], hiddenUntil: [], accentColor: 0xFF72B6
			},
			{
				id: "primal_force", tab: Minigames, stageId: "mvz2:primal_force", areaId: "mvz2:mountain",
				title: "原始力量", chapterLabel: "第七章 · 妖怪之山",
				description: "善用睡莲、弹射器与传送门组合技，将妖怪之山怪物潮与美西螈机甲击落深渊！",
				iconRef: "mvz2:arcade/primal_force", isEndless: false,
				requiredUnlocks: ["mvz2:level.mountain_9"], hiddenUntil: [], accentColor: 0x9AE25A
			},

			// ===== 7 BOSS REVENGES (metas/arcade.xml lines 13-35) =====
			{
				id: "frankensteins_revenge", tab: BossRevenge, stageId: "mvz2:frankensteins_revenge", areaId: "mvz2:halloween",
				title: "科学怪人的复仇", chapterLabel: "第一章 BOSS 复仇",
				description: "自选蓝图与制品再战科学怪人！迎击雷暴、跳跃重砸、闪电球与钢铁二阶段！",
				iconRef: "mvz2:arcade/frankensteins_revenge", isEndless: false,
				requiredUnlocks: [], hiddenUntil: [], accentColor: 0xFF7755
			},
			{
				id: "nightmare_revenge", tab: BossRevenge, stageId: "mvz2:nightmares_revenge", areaId: "mvz2:dream",
				title: "梦魇的复仇", chapterLabel: "第二章 BOSS 复仇",
				description: "重返黑暗梦境迎战梦魇收割者与蜘蛛恶魂大军，撕碎无尽噩梦！",
				iconRef: "mvz2:arcade/nightmares_revenge", isEndless: false,
				requiredUnlocks: [], hiddenUntil: [], accentColor: 0xB86BFF
			},
			{
				id: "withers_revenge", tab: BossRevenge, stageId: "mvz2:withers_revenge", areaId: "mvz2:castle",
				title: "凋灵的复仇", chapterLabel: "第三章 BOSS 复仇",
				description: "辉针城顶层再战凋灵！在催眠师、无头骑士与地狱战车夹击下击落凋灵！",
				iconRef: "mvz2:arcade/withers_revenge", isEndless: false,
				requiredUnlocks: [], hiddenUntil: [], accentColor: 0x9EA8B8
			},
			{
				id: "the_giants_revenge", tab: BossRevenge, stageId: "mvz2:the_giants_revenge", areaId: "mvz2:mausoleum",
				title: "巨人的复仇", chapterLabel: "第四章 BOSS 复仇",
				description: "梦殿大祀庙 8 座刷怪笼全开！迎战巨型僵尸王与皇帝邪仙军团！",
				iconRef: "mvz2:arcade/the_giants_revenge", isEndless: false,
				requiredUnlocks: ["mvz2:level.mausoleum_11"], hiddenUntil: ["mvz2:level.mausoleum_11"], accentColor: 0xE6A856
			},
			{
				id: "red_dragons_revenge", tab: BossRevenge, stageId: "mvz2:red_dragons_revenge", areaId: "mvz2:ship",
				title: "红龙的复仇", chapterLabel: "第五章 BOSS 复仇",
				description: "乌云密布的圣辇船高空决战红龙！抵御烈焰吐息、飞碟与炮手僵尸编队！",
				iconRef: "mvz2:arcade/red_dragons_revenge", isEndless: false,
				requiredUnlocks: ["mvz2:level.ship_11"], hiddenUntil: ["mvz2:level.ship_11"], accentColor: 0xFF4C4C
			},
			{
				id: "locked_chests_revenge", tab: BossRevenge, stageId: "mvz2:locked_chests_revenge", areaId: "mvz2:palace",
				title: "上锁箱子的复仇", chapterLabel: "第六章 BOSS 复仇",
				description: "地灵殿最深处再战上锁箱子本体！突破黑客、僵尸猫与暗影细胞的联防！",
				iconRef: "mvz2:arcade/locked_chests_revenge", isEndless: false,
				requiredUnlocks: ["mvz2:level.palace_11"], hiddenUntil: ["mvz2:level.palace_11"], accentColor: 0xF2C14E
			},
			{
				id: "krakens_revenge", tab: BossRevenge, stageId: "mvz2:krakens_revenge", areaId: "mvz2:mountain",
				title: "克拉肯的复仇", chapterLabel: "第七章 BOSS 复仇",
				description: "妖怪之山终极海域复仇战！击败深海巨怪克拉肯、钩爪溺尸与终结者僵尸！",
				iconRef: "mvz2:arcade/krakens_revenge", isEndless: false,
				requiredUnlocks: ["mvz2:level.mountain_11"], hiddenUntil: ["mvz2:level.mountain_11"], accentColor: 0x4ADCD2
			},

			// ===== 15 I-ZOMBIE PUZZLES (metas/arcade.xml lines 37-105) =====
			{
				id: "puzzle_i_zombie", tab: IZombie, stageId: "mvz2:puzzle_i_zombie", areaId: "mvz2:mausoleum_minigame",
				title: "我是僵尸", chapterLabel: "我是僵尸 · 谜题 1",
				description: "扮演僵尸方消耗能量放置怪物，吃掉全部 5 个侦测器并夺取熔炉能量！",
				iconRef: "mvz2:arcade/i_zombie", isEndless: false,
				requiredUnlocks: [], hiddenUntil: [], accentColor: 0xB882FF
			},
			{
				id: "puzzle_i_skeleton", tab: IZombie, stageId: "mvz2:puzzle_i_skeleton", areaId: "mvz2:mausoleum_minigame",
				title: "我是骷髅", chapterLabel: "我是僵尸 · 谜题 2",
				description: "善用远程射击的骷髅弓箭手，从安全距离精准瓦解防线！",
				iconRef: "mvz2:arcade/i_zombie", isEndless: false,
				requiredUnlocks: ["mvz2:level.puzzle_i_zombie"], hiddenUntil: [], accentColor: 0xB882FF
			},
			{
				id: "puzzle_can_you_pass_it", tab: IZombie, stageId: "mvz2:puzzle_can_you_pass_it", areaId: "mvz2:mausoleum_minigame",
				title: "你能穿过它吗？", chapterLabel: "我是僵尸 · 谜题 3",
				description: "巧用幽灵穿行与抗性优势，绕过严密火力封锁直击后排！",
				iconRef: "mvz2:arcade/i_zombie", isEndless: false,
				requiredUnlocks: ["mvz2:level.puzzle_i_skeleton"], hiddenUntil: ["mvz2:level.puzzle_i_zombie"], accentColor: 0xB882FF
			},
			{
				id: "puzzle_absolute_defense", tab: IZombie, stageId: "mvz2:puzzle_absolute_defense", areaId: "mvz2:mausoleum_minigame",
				title: "绝对防御", chapterLabel: "我是僵尸 · 谜题 4",
				description: "面对坚不可摧的石盾与黑曜石防线，合理分配能量寻找突破口！",
				iconRef: "mvz2:arcade/i_zombie", isEndless: false,
				requiredUnlocks: ["mvz2:level.puzzle_can_you_pass_it", "mvz2:level.mausoleum_11"], hiddenUntil: ["mvz2:level.puzzle_i_skeleton"], accentColor: 0xB882FF
			},
			{
				id: "puzzle_dead_balloon", tab: IZombie, stageId: "mvz2:puzzle_dead_balloon", areaId: "mvz2:mausoleum_minigame",
				title: "死亡热气球", chapterLabel: "我是僵尸 · 谜题 5",
				description: "借助浮空单位与精准诱爆，穿越危险陷阱带夺取全部侦测器！",
				iconRef: "mvz2:arcade/i_zombie", isEndless: false,
				requiredUnlocks: ["mvz2:level.puzzle_absolute_defense"], hiddenUntil: ["mvz2:level.puzzle_can_you_pass_it", "mvz2:level.mausoleum_11"], accentColor: 0xB882FF
			},
			{
				id: "puzzle_unbreakable", tab: IZombie, stageId: "mvz2:puzzle_unbreakable", areaId: "mvz2:mausoleum_minigame",
				title: "牢不可破", chapterLabel: "我是僵尸 · 谜题 6",
				description: "看似无解的多层钢铁阵列——寻找火力死角并逐一击破！",
				iconRef: "mvz2:arcade/i_zombie", isEndless: false,
				requiredUnlocks: ["mvz2:level.puzzle_dead_balloon"], hiddenUntil: ["mvz2:level.puzzle_absolute_defense"], accentColor: 0xB882FF
			},
			{
				id: "puzzle_mineclear", tab: IZombie, stageId: "mvz2:puzzle_mineclear", areaId: "mvz2:mausoleum_minigame",
				title: "扫雷", chapterLabel: "我是僵尸 · 谜题 7",
				description: "草坪暗藏大量地雷 TNT！用低费单位精准排雷，为精锐清出通路！",
				iconRef: "mvz2:arcade/i_zombie", isEndless: false,
				requiredUnlocks: ["mvz2:level.puzzle_unbreakable"], hiddenUntil: ["mvz2:level.puzzle_dead_balloon"], accentColor: 0xB882FF
			},
			{
				id: "puzzle_fire_in_the_hole", tab: IZombie, stageId: "mvz2:puzzle_fire_in_the_hole", areaId: "mvz2:mausoleum_minigame",
				title: "火在洞里", chapterLabel: "我是僵尸 · 谜题 8",
				description: "烈焰与爆破交织的高危阵地，抓准时机突破密集交叉火力！",
				iconRef: "mvz2:arcade/i_zombie", isEndless: false,
				requiredUnlocks: ["mvz2:level.puzzle_mineclear"], hiddenUntil: ["mvz2:level.puzzle_unbreakable"], accentColor: 0xB882FF
			},
			{
				id: "puzzle_all_your_observes_are_belong_to_us", tab: IZombie, stageId: "mvz2:puzzle_all_your_observes_are_belong_to_us", areaId: "mvz2:mausoleum_minigame",
				title: "你们的侦测所有是被属于我们", chapterLabel: "我是僵尸 · 谜题 9",
				description: "经典解谜终极考验！合理搭配各类僵尸特性攻克复杂复合防线！",
				iconRef: "mvz2:arcade/i_zombie", isEndless: false,
				requiredUnlocks: ["mvz2:level.puzzle_fire_in_the_hole"], hiddenUntil: ["mvz2:level.puzzle_mineclear"], accentColor: 0xB882FF
			},
			{
				id: "puzzle_i_zombie_endless", tab: IZombie, stageId: "mvz2:puzzle_i_zombie_endless", areaId: "mvz2:mausoleum_minigame",
				title: "我是僵尸无尽", chapterLabel: "我是僵尸 · 无尽模式 1",
				description: "无限随机生成的器械阵型！合理经营红石能量与有限铁镐，冲击最高连胜纪录！",
				iconRef: "mvz2:arcade/i_zombie", isEndless: true,
				requiredUnlocks: ["mvz2:level.puzzle_all_your_observes_are_belong_to_us"], hiddenUntil: ["mvz2:level.puzzle_fire_in_the_hole"], accentColor: 0xFF88CC
			},
			{
				id: "puzzle_among_us", tab: IZombie, stageId: "mvz2:puzzle_among_us", areaId: "mvz2:mausoleum_minigame",
				title: "在我们之中", chapterLabel: "我是僵尸 · 谜题 11",
				description: "引入圣辇船新敌兵与机制，巧妙调度阵营反制器械防线！",
				iconRef: "mvz2:arcade/i_zombie", isEndless: false,
				requiredUnlocks: ["mvz2:level.puzzle_dead_balloon", "mvz2:level.ship_5"], hiddenUntil: ["mvz2:level.puzzle_dead_balloon", "mvz2:level.ship_5"], accentColor: 0x9B9BFF
			},
			{
				id: "puzzle_im_in_charge_now", tab: IZombie, stageId: "mvz2:puzzle_im_in_charge_now", areaId: "mvz2:mausoleum_minigame",
				title: "轮到我上场了", chapterLabel: "我是僵尸 · 谜题 12",
				description: "由你统领精英僵尸小队反攻！充分利用新单位技能打出连锁优势！",
				iconRef: "mvz2:arcade/i_zombie", isEndless: false,
				requiredUnlocks: ["mvz2:level.puzzle_among_us", "mvz2:level.ship_9"], hiddenUntil: ["mvz2:level.puzzle_dead_balloon", "mvz2:level.ship_5"], accentColor: 0x9B9BFF
			},
			{
				id: "puzzle_break_apart", tab: IZombie, stageId: "mvz2:puzzle_break_apart", areaId: "mvz2:mausoleum_minigame",
				title: "四分五裂", chapterLabel: "我是僵尸 · 谜题 13",
				description: "针对地灵殿连锁防御结构，拆解核心节点令防线全面瓦解！",
				iconRef: "mvz2:arcade/i_zombie", isEndless: false,
				requiredUnlocks: ["mvz2:level.puzzle_im_in_charge_now", "mvz2:level.palace_5"], hiddenUntil: ["mvz2:level.puzzle_among_us", "mvz2:level.ship_9"], accentColor: 0x9B9BFF
			},
			{
				id: "puzzle_catzomware", tab: IZombie, stageId: "mvz2:puzzle_catzomware", areaId: "mvz2:mausoleum_minigame",
				title: "僵尸猫病毒", chapterLabel: "我是僵尸 · 谜题 14",
				description: "指挥黑客与僵尸猫入侵地灵殿器械网，以病毒扩散碾压全场！",
				iconRef: "mvz2:arcade/i_zombie", isEndless: false,
				requiredUnlocks: ["mvz2:level.puzzle_break_apart", "mvz2:level.palace_9"], hiddenUntil: ["mvz2:level.puzzle_im_in_charge_now", "mvz2:level.palace_5"], accentColor: 0x9B9BFF
			},
			{
				id: "puzzle_i_zombie_endless_2", tab: IZombie, stageId: "mvz2:puzzle_i_zombie_endless_2", areaId: "mvz2:mausoleum_minigame",
				title: "我是僵尸无尽2", chapterLabel: "我是僵尸 · 无尽模式 2",
				description: "高阶进阶无尽解谜！包含后期章节全套器械与僵尸组合，挑战极限连胜！",
				iconRef: "mvz2:arcade/i_zombie", isEndless: true,
				requiredUnlocks: ["mvz2:level.puzzle_catzomware", "mvz2:level.palace_9"], hiddenUntil: ["mvz2:level.puzzle_break_apart"], accentColor: 0xFF88CC
			}
		];
	}

	static function splitConditionTokens(rawList:Array<String>):Array<String> {
		var out:Array<String> = [];
		for (item in rawList) {
			if (item == null) continue;
			for (tok in item.split(" ")) {
				var t = StringTools.trim(tok);
				if (t.length > 0 && out.indexOf(t) < 0) out.push(t);
			}
		}
		return out;
	}

	static function normalizeId(s:Null<String>):String {
		if (s == null || s.length == 0) return "";
		return s.indexOf(":") >= 0 ? s : "mvz2:" + s;
	}

	static function inferChapterLabel(area:Null<String>):String {
		if (area == null) return "街机模式";
		return switch (normalizeId(area)) {
			case "mvz2:halloween": "第一章 · 万圣夜";
			case "mvz2:dream": "第二章 · 梦境世界";
			case "mvz2:castle": "第三章 · 辉针城";
			case "mvz2:mausoleum", "mvz2:mausoleum_minigame": "第四章 · 梦殿大祀庙";
			case "mvz2:ship": "第五章 · 圣辇船";
			case "mvz2:palace": "第六章 · 地灵殿";
			case "mvz2:mountain": "第七章 · 妖怪之山";
			default: "街机模式";
		};
	}

	static inline function darkenHex(col:Int, factor:Float):Int {
		var r = Std.int(((col >> 16) & 0xFF) * factor);
		var g = Std.int(((col >> 8) & 0xFF) * factor);
		var b = Std.int((col & 0xFF) * factor);
		return (r << 16) | (g << 8) | b;
	}

	static inline function hitRect(px:Float, py:Float, x:Float, y:Float, w:Float, h:Float):Bool {
		return px >= x && px <= x + w && py >= y && py <= y + h;
	}

	static inline function clampFloat(v:Float, lo:Float, hi:Float):Float {
		return v < lo ? lo : (v > hi ? hi : v);
	}
}
