package mvz2.heaps;

import h2d.Bitmap;
import h2d.Graphics;
import h2d.Object;
import h2d.ScaleGrid;
import h2d.Text;
import h2d.Tile;
import hxd.Key;

typedef HelpPageSection = {
	heading:String,
	body:String,
	accentColor:Int
};

typedef HelpPageDef = {
	tabLabel:String,
	leftTitle:String,
	rightTitle:String,
	showNoteVisual:Bool,
	iconKind:String,
	leftSections:Array<HelpPageSection>,
	rightSections:Array<HelpPageSection>
};

typedef HelpTabBtn = {
	idx:Int,
	label:String,
	x:Float,
	y:Float,
	w:Float,
	h:Float,
	bg:ScaleGrid,
	txt:Text
};

/**
 * 1:1 MVZ2 Illustrated Parchment Help Book (Assets/Prefabs/Note.prefab + metas/notes.xml + metas/almanac.xml):
 *   - 6 illustrated two-page parchment spreads covering:
 *       1. 原版帮助信纸与基础操作 (interactive help_front.png / help_back.png flip + full hotkeys)
 *       2. 蓝图与红石机械能 (redstone economy, 4 grid placement layers, upgrades & repairs)
 *       3. 星之碎片激发系统 (evocation bursts & all 7 chapter Starshard forms)
 *       4. 手动触发机械与战场特性 (triggers, night lighting, ghosts, water, shell & mass counters)
 *       5. 制品、诅咒与难度挑战 (33 artifacts, 7 curses, Easy/Normal/Hard rewards)
 *       6. 游戏箱、我是僵尸与无尽模式 (6 minigames, 7 boss revenges, 15 I-Zombie puzzles, endless & achievements)
 *   - Supports Prev/Next buttons, clickable chapter tabs, Left/Right keyboard navigation,
 *     mouse wheel page turning, CJK text wrapping via AssetBank.wrapCnText, and ESC close.
 */
class HelpManualUI {
	static inline final BOOK_X:Float = 46.0;
	static inline final BOOK_Y:Float = 68.0;
	static inline final BOOK_W:Float = 932.0;
	static inline final BOOK_H:Float = 468.0;

	static inline final LEFT_PAGE_X:Float = 78.0;
	static inline final RIGHT_PAGE_X:Float = 536.0;
	static inline final PAGE_TOP_Y:Float = 94.0;
	static inline final PAGE_INNER_W:Float = 412.0;

	public final root:Object;
	final assets:AssetBank;

	final pages:Array<HelpPageDef>;
	final tabBtns:Array<HelpTabBtn> = [];
	final pageContentRoot:Object;

	var helpFrontTile:Null<Tile> = null;
	var helpBackTile:Null<Tile> = null;
	var bgDayTile:Null<Tile> = null;
	var noteFlipped:Bool = false;
	var flipBtnBg:Null<ScaleGrid> = null;
	final flipBtnRect = {x: 196.0, y: 472.0, w: 176.0, h: 34.0};

	final prevBtnBg:ScaleGrid;
	final prevBtnTxt:Text;
	final nextBtnBg:ScaleGrid;
	final nextBtnTxt:Text;
	final closeBtnBg:ScaleGrid;
	final pageNumTxt:Text;

	final prevRect = {x: 54.0, y: 548.0, w: 150.0, h: 38.0};
	final nextRect = {x: 820.0, y: 548.0, w: 150.0, h: 38.0};
	final closeRect = {x: 422.0, y: 548.0, w: 180.0, h: 38.0};

	public var isOpen:Bool = false;
	public var currentPage:Int = 0;
	public var onClose:Null<Void->Void> = null;

	public function new(assets:AssetBank, parent:Object) {
		this.assets = assets;
		this.root = new Object(parent);
		this.root.visible = false;

		helpFrontTile = tryLoadTile("sprites/note/help_front.png");
		helpBackTile = tryLoadTile("sprites/note/help_back.png");
		bgDayTile = tryLoadTile("sprites/note/background_day.png");
		pages = buildPages();

		// 1. Scenic background (background_day.png or dark wooden backdrop + vignette)
		var bgGfx = new Graphics(root);
		bgGfx.beginFill(0x1B140E, 1.0);
		bgGfx.drawRect(0, 0, LevelRenderer.VIEW_WIDTH, LevelRenderer.VIEW_HEIGHT);
		bgGfx.endFill();

		if (bgDayTile != null) {
			var bgBm = new Bitmap(bgDayTile, root);
			bgBm.scaleX = LevelRenderer.VIEW_WIDTH / Math.max(1.0, bgDayTile.width);
			bgBm.scaleY = LevelRenderer.VIEW_HEIGHT / Math.max(1.0, bgDayTile.height);
			bgBm.alpha = 0.45;
		} else if (assets.mainmenuSprucePlanks != null) {
			for (row in 0...10) {
				for (col in 0...17) {
					var p = new Bitmap(assets.mainmenuSprucePlanks, root);
					p.setPosition(col * 64.0, row * 64.0);
					p.setScale(4.0);
					p.color.set(0.42, 0.36, 0.30, 1.0);
				}
			}
		}

		var veil = new Graphics(root);
		veil.beginFill(0x0A0806, 0.46);
		veil.drawRect(0, 0, LevelRenderer.VIEW_WIDTH, LevelRenderer.VIEW_HEIGHT);
		veil.endFill();

		// 2. Top chapter bookmark tabs (6 pages)
		var tabCount = pages.length;
		var tabGap = 8.0;
		var totalTabW = BOOK_W;
		var tabW = (totalTabW - tabGap * (tabCount - 1)) / tabCount;
		for (i in 0...tabCount) {
			var tx = BOOK_X + i * (tabW + tabGap);
			var ty = 18.0;
			var th = 38.0;
			var tBg = new ScaleGrid(assets.uiButton, 6, 6, root);
			tBg.setPosition(tx, ty);
			tBg.width = tabW;
			tBg.height = th;

			var tTxt = new Text(assets.cnFont, root);
			tTxt.text = pages[i].tabLabel;
			tTxt.setPosition(tx + tabW * 0.5, ty + 9);
			tTxt.setScale(0.62);
			tTxt.textAlign = Center;
			tTxt.textColor = 0xFFFFFF;
			tTxt.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.95};

			tabBtns.push({idx: i, label: pages[i].tabLabel, x: tx, y: ty, w: tabW, h: th, bg: tBg, txt: tTxt});
		}

		// 3. Open Parchment Double-Page Book Cover & Spread
		var coverBg = new ScaleGrid(assets.uiForm, 10, 10, root);
		coverBg.setPosition(BOOK_X, BOOK_Y);
		coverBg.width = BOOK_W;
		coverBg.height = BOOK_H;

		var bookSpread = new Graphics(root);
		// Left parchment leaf
		bookSpread.beginFill(0xF3E6C8, 1.0);
		bookSpread.lineStyle(2, 0x8F6D45, 0.95);
		bookSpread.drawRect(BOOK_X + 14, BOOK_Y + 12, BOOK_W * 0.5 - 18, BOOK_H - 24);
		bookSpread.endFill();

		// Right parchment leaf
		bookSpread.beginFill(0xEFE0BE, 1.0);
		bookSpread.lineStyle(2, 0x8F6D45, 0.95);
		bookSpread.drawRect(BOOK_X + BOOK_W * 0.5 + 4, BOOK_Y + 12, BOOK_W * 0.5 - 18, BOOK_H - 24);
		bookSpread.endFill();

		// Center book spine crease shadow
		bookSpread.beginFill(0x523922, 0.72);
		bookSpread.drawRect(BOOK_X + BOOK_W * 0.5 - 5, BOOK_Y + 12, 10, BOOK_H - 24);
		bookSpread.endFill();
		bookSpread.beginFill(0x000000, 0.14);
		bookSpread.drawRect(BOOK_X + BOOK_W * 0.5 - 18, BOOK_Y + 12, 13, BOOK_H - 24);
		bookSpread.drawRect(BOOK_X + BOOK_W * 0.5 + 5, BOOK_Y + 12, 13, BOOK_H - 24);
		bookSpread.endFill();

		// Subtle horizontal parchment rule lines on top headers
		bookSpread.lineStyle(1, 0xA68458, 0.65);
		bookSpread.moveTo(LEFT_PAGE_X, PAGE_TOP_Y + 36);
		bookSpread.lineTo(LEFT_PAGE_X + PAGE_INNER_W, PAGE_TOP_Y + 36);
		bookSpread.moveTo(RIGHT_PAGE_X, PAGE_TOP_Y + 36);
		bookSpread.lineTo(RIGHT_PAGE_X + PAGE_INNER_W, PAGE_TOP_Y + 36);

		pageContentRoot = new Object(root);

		// 4. Bottom Navigation Bar (Prev / Close / Next + Page Counter)
		prevBtnBg = new ScaleGrid(assets.uiButton, 8, 8, root);
		prevBtnBg.setPosition(prevRect.x, prevRect.y);
		prevBtnBg.width = prevRect.w;
		prevBtnBg.height = prevRect.h;

		prevBtnTxt = new Text(assets.cnFont, root);
		prevBtnTxt.text = "◀ 上一页";
		prevBtnTxt.setPosition(prevRect.x + prevRect.w * 0.5, prevRect.y + 9);
		prevBtnTxt.setScale(0.68);
		prevBtnTxt.textAlign = Center;
		prevBtnTxt.textColor = 0xFFFFFF;
		prevBtnTxt.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.95};

		closeBtnBg = new ScaleGrid(assets.uiButton, 8, 8, root);
		closeBtnBg.setPosition(closeRect.x, closeRect.y);
		closeBtnBg.width = closeRect.w;
		closeBtnBg.height = closeRect.h;

		var closeTxt = new Text(assets.cnFont, root);
		closeTxt.text = "返回主菜单";
		closeTxt.setPosition(closeRect.x + closeRect.w * 0.5, closeRect.y + 9);
		closeTxt.setScale(0.70);
		closeTxt.textAlign = Center;
		closeTxt.textColor = 0xFFFFFF;
		closeTxt.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.95};

		nextBtnBg = new ScaleGrid(assets.uiButton, 8, 8, root);
		nextBtnBg.setPosition(nextRect.x, nextRect.y);
		nextBtnBg.width = nextRect.w;
		nextBtnBg.height = nextRect.h;

		nextBtnTxt = new Text(assets.cnFont, root);
		nextBtnTxt.text = "下一页 ▶";
		nextBtnTxt.setPosition(nextRect.x + nextRect.w * 0.5, nextRect.y + 9);
		nextBtnTxt.setScale(0.68);
		nextBtnTxt.textAlign = Center;
		nextBtnTxt.textColor = 0xFFFFFF;
		nextBtnTxt.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.95};

		pageNumTxt = new Text(assets.cnFont, root);
		pageNumTxt.setPosition(LevelRenderer.VIEW_WIDTH * 0.5, 514);
		pageNumTxt.setScale(0.56);
		pageNumTxt.textAlign = Center;
		pageNumTxt.textColor = 0x5E442A;

		rebuildPage();
	}

	public function open(?pageIndex:Int):Void {
		isOpen = true;
		root.visible = true;
		noteFlipped = false;
		if (pageIndex != null) {
			currentPage = clampInt(pageIndex, 0, pages.length - 1);
		}
		rebuildPage();
	}

	public function close():Void {
		isOpen = false;
		root.visible = false;
	}

	public function goToPage(index:Int):Void {
		var clamped = clampInt(index, 0, pages.length - 1);
		if (clamped != currentPage) {
			currentPage = clamped;
			noteFlipped = false;
			rebuildPage();
		}
	}

	public function nextPage():Bool {
		if (currentPage < pages.length - 1) {
			currentPage++;
			noteFlipped = false;
			rebuildPage();
			return true;
		}
		return false;
	}

	public function prevPage():Bool {
		if (currentPage > 0) {
			currentPage--;
			noteFlipped = false;
			rebuildPage();
			return true;
		}
		return false;
	}

	public function getPageCount():Int {
		return pages.length;
	}

	function rebuildPage():Void {
		pageContentRoot.removeChildren();
		flipBtnBg = null;

		var page = pages[currentPage];

		// Update top chapter tabs
		for (tb in tabBtns) {
			var act = (tb.idx == currentPage);
			tb.bg.tile = act ? assets.uiButtonPressed : assets.uiButton;
			tb.txt.textColor = act ? 0xFFE680 : 0xEFEFEF;
		}

		// Update Prev/Next button visuals
		prevBtnBg.tile = currentPage > 0 ? assets.uiButton : assets.uiButtonDisabled;
		prevBtnTxt.textColor = currentPage > 0 ? 0xFFFFFF : 0x999088;
		nextBtnBg.tile = currentPage < pages.length - 1 ? assets.uiButton : assets.uiButtonDisabled;
		nextBtnTxt.textColor = currentPage < pages.length - 1 ? 0xFFFFFF : 0x999088;

		pageNumTxt.text = '第 ${currentPage + 1} / ${pages.length} 页  ·  左右方向键或滚轮翻页';

		// Left Page Title
		var lTitle = new Text(assets.cnFont, pageContentRoot);
		lTitle.text = page.leftTitle;
		lTitle.setPosition(LEFT_PAGE_X + PAGE_INNER_W * 0.5, PAGE_TOP_Y + 4);
		lTitle.setScale(0.78);
		lTitle.textAlign = Center;
		lTitle.textColor = 0x162466;

		// Right Page Title
		var rTitle = new Text(assets.cnFont, pageContentRoot);
		rTitle.text = page.rightTitle;
		rTitle.setPosition(RIGHT_PAGE_X + PAGE_INNER_W * 0.5, PAGE_TOP_Y + 4);
		rTitle.setScale(0.78);
		rTitle.textAlign = Center;
		rTitle.textColor = 0x162466;

		// Left Page Body (Note visual on Page 1 OR illustrated sections on Pages 2..6)
		if (page.showNoteVisual && (helpFrontTile != null || helpBackTile != null)) {
			var activeTile = (noteFlipped && helpBackTile != null) ? helpBackTile : (helpFrontTile != null ? helpFrontTile : helpBackTile);
			if (activeTile != null) {
				var frameGfx = new Graphics(pageContentRoot);
				frameGfx.beginFill(0xE2D0A8, 0.85);
				frameGfx.lineStyle(2, 0x99784E, 0.9);
				frameGfx.drawRect(LEFT_PAGE_X + 8, PAGE_TOP_Y + 46, PAGE_INNER_W - 16, 320);
				frameGfx.endFill();

				var bm = new Bitmap(activeTile, pageContentRoot);
				var maxW = PAGE_INNER_W - 32.0;
				var maxH = 306.0;
				var sc = Math.min(maxW / Math.max(1.0, activeTile.width), maxH / Math.max(1.0, activeTile.height));
				bm.setScale(sc);
				bm.setPosition(
					LEFT_PAGE_X + PAGE_INNER_W * 0.5 - activeTile.width * sc * 0.5,
					PAGE_TOP_Y + 46 + (320.0 - activeTile.height * sc) * 0.5
				);
			}

			// Flip Note button (front / back)
			if (helpFrontTile != null && helpBackTile != null) {
				flipBtnBg = new ScaleGrid(assets.uiButton, 6, 6, pageContentRoot);
				flipBtnBg.setPosition(flipBtnRect.x, flipBtnRect.y);
				flipBtnBg.width = flipBtnRect.w;
				flipBtnBg.height = flipBtnRect.h;

				var fTxt = new Text(assets.cnFont, pageContentRoot);
				fTxt.text = noteFlipped ? "翻回帮助正面" : "翻面查看背面";
				fTxt.setPosition(flipBtnRect.x + flipBtnRect.w * 0.5, flipBtnRect.y + 7);
				fTxt.setScale(0.60);
				fTxt.textAlign = Center;
				fTxt.textColor = 0xFFFFFF;
				fTxt.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.95};
			}
		} else {
			// Illustration vignette header + left sections
			var ly = PAGE_TOP_Y + 46.0;
			ly = renderPageIllustration(page.iconKind, LEFT_PAGE_X, ly, PAGE_INNER_W);
			renderSections(page.leftSections, LEFT_PAGE_X, ly, PAGE_INNER_W);
		}

		// Right Page Sections
		renderSections(page.rightSections, RIGHT_PAGE_X, PAGE_TOP_Y + 48.0, PAGE_INNER_W);
	}

	function renderPageIllustration(kind:String, x:Float, y:Float, w:Float):Float {
		var boxH = 74.0;
		var g = new Graphics(pageContentRoot);
		g.beginFill(0xE4D2AD, 0.85);
		g.lineStyle(1, 0xA68356, 0.85);
		g.drawRect(x + 4, y, w - 8, boxH);
		g.endFill();

		var cy = y + boxH * 0.5;
		var cx = x + w * 0.5;
		switch (kind) {
			case "energy":
				addIcon(assets.furnaceFrames.length > 1 ? assets.furnaceFrames[1] : assets.dispenserHead, cx - 120, cy, 48);
				addIcon(assets.redstone, cx - 40, cy, 34);
				addIcon(assets.moonlightSensorFrames.length > 0 ? assets.moonlightSensorFrames[0] : assets.glowstone, cx + 40, cy, 44);
				addIcon(assets.obsidianFrames.length > 0 ? assets.obsidianFrames[0] : assets.uiCard, cx + 120, cy, 46);
			case "starshard":
				addIcon(assets.starshardDefault, cx - 105, cy, 44);
				addIcon(assets.starshardHalloween, cx - 35, cy, 44);
				addIcon(assets.magichestFrames.length > 0 ? assets.magichestFrames[0] : assets.dispenserHead, cx + 38, cy, 48);
				addIcon(assets.dreamKey != null ? assets.dreamKey : assets.starshardIcon, cx + 112, cy, 42);
			case "trigger":
				addIcon(assets.punchtonFrames.length > 0 ? assets.punchtonFrames[0] : assets.dispenserHead, cx - 115, cy, 48);
				addIcon(assets.glowstone, cx - 38, cy, 46);
				addIcon(assets.ghostHeadwear, cx + 38, cy, 44);
				addIcon(assets.mineTntBody, cx + 115, cy, 42);
			case "artifact":
				addIcon(assets.dreamKey != null ? assets.dreamKey : assets.starshardDefault, cx - 110, cy, 42);
				addIcon(assets.pickaxe, cx - 35, cy, 44);
				addIcon(assets.lightningOrbFrames.length > 0 ? assets.lightningOrbFrames[0] : assets.starshardHalloween, cx + 40, cy, 44);
				addIcon(assets.tnt, cx + 115, cy, 44);
			case "arcade":
				addIcon(assets.sword, cx - 115, cy, 46);
				addIcon(assets.frankensteinFrames.length > 0 ? assets.frankensteinFrames[0] : assets.zombieHead, cx - 35, cy, 52);
				addIcon(assets.zombieHead, cx + 45, cy, 44);
				addIcon(assets.skeletonHead, cx + 115, cy, 44);
			default:
				addIcon(assets.dispenserHead, cx - 60, cy, 44);
				addIcon(assets.pickaxe, cx + 60, cy, 44);
		}
		return y + boxH + 12.0;
	}

	function addIcon(tile:Null<Tile>, x:Float, y:Float, sizePx:Float):Void {
		if (tile == null) return;
		var c = tile.clone();
		c.setCenterRatio(0.5, 0.5);
		var bm = new Bitmap(c, pageContentRoot);
		bm.setPosition(x, y);
		var maxDim = Math.max(1.0, Math.max(c.width, c.height));
		bm.setScale(sizePx / maxDim);
	}

	function renderSections(sections:Array<HelpPageSection>, x:Float, startY:Float, w:Float):Void {
		var curY = startY;
		for (sec in sections) {
			var bar = new Graphics(pageContentRoot);
			bar.beginFill(sec.accentColor, 0.92);
			bar.drawRect(x + 2, curY + 3, 4, 16);
			bar.endFill();

			var hTxt = new Text(assets.cnFont, pageContentRoot);
			hTxt.text = sec.heading;
			hTxt.setPosition(x + 12, curY);
			hTxt.setScale(0.66);
			hTxt.textColor = sec.accentColor;
			curY += 23.0;

			var wrapped = assets.wrapCnText(sec.body, w - 14.0, 0.56);
			var bTxt = new Text(assets.cnFont, pageContentRoot);
			bTxt.text = wrapped;
			bTxt.setPosition(x + 12, curY);
			bTxt.setScale(0.56);
			bTxt.lineSpacing = 3;
			bTxt.textColor = 0x261A10;

			var lines = wrapped.split("\n").length;
			curY += lines * 20.5 + 11.0;
		}
	}

	public function handleEscape():Bool {
		if (!isOpen) return false;
		close();
		if (onClose != null) onClose();
		return true;
	}

	public function handleKeyDown(keyCode:Int):Bool {
		if (!isOpen) return false;
		if (keyCode == Key.ESCAPE) return handleEscape();
		if (keyCode == Key.LEFT || keyCode == Key.A || keyCode == Key.PGUP) {
			prevPage();
			return true;
		}
		if (keyCode == Key.RIGHT || keyCode == Key.D || keyCode == Key.PGDOWN) {
			nextPage();
			return true;
		}
		return false;
	}

	public function onWheel(delta:Float):Void {
		handleWheel(delta);
	}

	public function handleWheel(delta:Float, ?mx:Float, ?my:Float):Void {
		if (!isOpen || delta == 0.0) return;
		if (delta > 0) nextPage() else prevPage();
	}

	public function handleClick(mx:Float, my:Float):String {
		if (!isOpen) return "";

		// Top chapter bookmark tabs
		for (tb in tabBtns) {
			if (hitRect(mx, my, tb.x, tb.y, tb.w, tb.h)) {
				if (currentPage != tb.idx) {
					goToPage(tb.idx);
					return "paper";
				}
				return "tap";
			}
		}

		// Flip note button on Page 1
		if (flipBtnBg != null && hitRect(mx, my, flipBtnRect.x, flipBtnRect.y, flipBtnRect.w, flipBtnRect.h)) {
			noteFlipped = !noteFlipped;
			rebuildPage();
			return "paper";
		}

		// Prev / Next / Close buttons
		if (hitRect(mx, my, prevRect.x, prevRect.y, prevRect.w, prevRect.h)) {
			return prevPage() ? "paper" : "buzzer";
		}
		if (hitRect(mx, my, nextRect.x, nextRect.y, nextRect.w, nextRect.h)) {
			return nextPage() ? "paper" : "buzzer";
		}
		if (hitRect(mx, my, closeRect.x, closeRect.y, closeRect.w, closeRect.h)) {
			close();
			if (onClose != null) onClose();
			return "tap";
		}

		return "";
	}

	public function update(dt:Float, mx:Float, my:Float):Void {
		if (!isOpen) return;

		for (tb in tabBtns) {
			var act = (tb.idx == currentPage);
			var hov = hitRect(mx, my, tb.x, tb.y, tb.w, tb.h);
			tb.bg.tile = act ? assets.uiButtonPressed : (hov ? assets.uiButtonHighlight : assets.uiButton);
		}

		if (flipBtnBg != null) {
			flipBtnBg.tile = hitRect(mx, my, flipBtnRect.x, flipBtnRect.y, flipBtnRect.w, flipBtnRect.h)
				? assets.uiButtonHighlight : assets.uiButton;
		}

		prevBtnBg.tile = currentPage <= 0
			? assets.uiButtonDisabled
			: (hitRect(mx, my, prevRect.x, prevRect.y, prevRect.w, prevRect.h) ? assets.uiButtonHighlight : assets.uiButton);

		nextBtnBg.tile = currentPage >= pages.length - 1
			? assets.uiButtonDisabled
			: (hitRect(mx, my, nextRect.x, nextRect.y, nextRect.w, nextRect.h) ? assets.uiButtonHighlight : assets.uiButton);

		closeBtnBg.tile = hitRect(mx, my, closeRect.x, closeRect.y, closeRect.w, closeRect.h)
			? assets.uiButtonHighlight : assets.uiButton;
	}

	static function tryLoadTile(path:String):Null<Tile> {
		try {
			return hxd.Res.loader.load(path).toTile();
		} catch (_:Dynamic) {
			return null;
		}
	}

	static function buildPages():Array<HelpPageDef> {
		return [
			// Page 1: Original Help Note + Basic Controls
			{
				tabLabel: "基本操作",
				leftTitle: "原版帮助纸条",
				rightTitle: "基本操作与快捷键",
				showNoteVisual: true,
				iconKind: "controls",
				leftSections: [],
				rightSections: [
					{
						heading: "鼠标操作",
						body: "· 鼠标左键：点击上方蓝图并放置在草坪格子上，或点击收集掉落的红石能量、星之碎片与金钱。\n· 鼠标右键：取消当前选中的蓝图/铁镐/星之碎片；在大地图界面按住右键可拖动平移视图。",
						accentColor: 0x8F1E18
					},
					{
						heading: "战斗常用快捷键",
						body: "· 数字键 1 ~ 8：快速选取对应槽位的器械蓝图。\n· Q 键：切换铁镐，点击己方器械即可挖除。\n· E 键：拿起星之碎片，点击器械激发强力技能。\n· F 键：切换 2 倍速战斗；A 键：切换自动收集。\n· L 键：切换昼夜 2D 光照；空格 / ESC：暂停菜单。",
						accentColor: 0x162466
					},
					{
						heading: "冒险主线提示",
						body: "通过序章白昼草坪后将解锁大地图与后续章节，击败各章关底头目可获得关键道具、新蓝图与制品！",
						accentColor: 0x2B5E2E
					}
				]
			},
			// Page 2: Blueprints & Redstone Energy
			{
				tabLabel: "蓝图与能量",
				leftTitle: "机械能与红石生产",
				rightTitle: "格子分层与器械升级",
				showNoteVisual: false,
				iconKind: "energy",
				leftSections: [
					{
						heading: "红石机械能",
						body: "放置大多数器械需要消耗机械能。白天会自然掉落红石，夜晚则需依赖熔炉与月光传感器稳定供能。每枚标准红石提供 25 点能量。",
						accentColor: 0x8F1E18
					},
					{
						heading: "蓝图充能与固有槽位",
						body: "蓝图放置后会进入充能冷却。商店可扩充蓝图槽位（最多 10 格）。标记为「固有」的蓝图无需手动挑选即可自动随行。",
						accentColor: 0x162466
					},
					{
						heading: "黑曜石修复术与觉眼探测器",
						body: "在商店购得「黑曜石修复术」后，可直接将同名防御性器械放在受损器械上瞬间回满耐久；「觉眼探测器」则可显示场上所有器械与怪物的生命值。",
						accentColor: 0x2B5E2E
					}
				],
				rightSections: [
					{
						heading: "草坪四大放置位",
						body: "· 主要位：发射器、熔炉、黑曜石等常规主体器械。\n· 承载位：睡莲、重力板等承载底座，可让其他器械立于水面或虚空之上。\n· 保护位：可套在主要位外层提供额外护盾与特殊防护。\n· 工具位：功能型机关，不占用主体格子。",
						accentColor: 0x162466
					},
					{
						heading: "升级器械与地形规则",
						body: "· 升级器械必须放置在指定的原版前置器械之上生效。\n· 标注「夜用」的器械在白天会进入休眠状态。\n· 标注「陆地 / 水生 / 两栖 / 悬浮」决定器械可放置的地形范围。",
						accentColor: 0x8F1E18
					},
					{
						heading: "防御与经济平衡",
						body: "开局优先建立 1 ~ 2 列产能器械，并用低费小型发射器或地雷 TNT 过渡前期波次。",
						accentColor: 0x2B5E2E
					}
				]
			},
			// Page 3: Starshards & Evocation
			{
				tabLabel: "星之碎片",
				leftTitle: "星之碎片与技能激发",
				rightTitle: "七大章节星之形态",
				showNoteVisual: false,
				iconKind: "starshard",
				leftSections: [
					{
						heading: "获取星之碎片",
						body: "击败身上闪耀星光的特殊怪物，或使用魔术箱吞噬敌人后，都会掉落星之碎片。点击拾取即可存入左下角星之碎片槽。",
						accentColor: 0x8F1E18
					},
					{
						heading: "激发器械大招",
						body: "按 E 键或点击碎片槽，再点击任意可激发的友方器械，即可触发强力爆发技能！例如：发射器 60 连射、熔炉瞬产 150 能量、黑曜石获得万血下界合金护甲。",
						accentColor: 0x162466
					},
					{
						heading: "商店扩容与制品联动",
						body: "香霖堂可扩充碎片槽上限（最多 5 格）。搭配制品「梦境钥匙」可在激发时恢复耐久并无敌；「下界之星」每使用 4 次会返还 1 枚新碎片。",
						accentColor: 0x2B5E2E
					}
				],
				rightSections: [
					{
						heading: "各章星之碎片外观",
						body: "不同章节的星之碎片呈现独特的世界形态，但同样拥有激发器械潜力的核心魔力：\n· 第一章 万圣夜：神奇糖果\n· 第二章 梦境世界：清明梦\n· 第三章 辉针城：万宝槌\n· 第四章 梦殿大祀庙：小神灵\n· 第五章 圣辇船：飞碟碎片\n· 第六章 地灵殿：铀-235\n· 第七章 妖怪之山：动力电池",
						accentColor: 0x162466
					},
					{
						heading: "实战使用时机",
						body: "建议在大波僵尸涌来、头目释放关键技能或防线濒临突破时使用星之碎片。对月光传感器或魔术箱使用更能产生持久收益！",
						accentColor: 0x8F1E18
					}
				]
			},
			// Page 4: Manual Triggers & Battlefield Mechanics
			{
				tabLabel: "触发与战场",
				leftTitle: "手动触发与夜晚光照",
				rightTitle: "材质克制与质量击退",
				showNoteVisual: false,
				iconKind: "trigger",
				leftSections: [
					{
						heading: "可触发器械（触发器）",
						body: "通关万圣夜中期后将解锁手动触发能力。带有「可触发」标记的器械，可通过触发器主动引爆或激活，灵活把握爆发时机，避免浪费关键技能。",
						accentColor: 0x8F1E18
					},
					{
						heading: "黑夜光照与幽灵显形",
						body: "在万圣夜等夜间关卡中，幽灵在黑暗状态下会大幅减伤或穿透攻击！放置萤石、熔炉或灵魂熔炉照亮草坪，即可使幽灵现形并承受全额伤害。",
						accentColor: 0x162466
					},
					{
						heading: "水池、飞行与低矮目标",
						body: "没有船的普通僵尸走入深水后会沉没溺亡；飞行怪物可避开低空子弹，低矮目标则不易被高弹道击中，需针对性配装。",
						accentColor: 0x2B5E2E
					}
				],
				rightSections: [
					{
						heading: "材质伤害克制（图鉴标准）",
						body: "· 血肉：受到 2 倍锐利伤害（如银质发射器飞刀）。\n· 金属 / 钻石：可阻挡锐利穿透物体。\n· 石头 / 下界岩：阻挡锐利与火焰溅射，但承受 20 倍冲击伤害！\n· 草 / 木头：受到 2 倍火焰伤害。\n· 冰：受到 20 倍冲击伤害与 2 倍火焰伤害。\n· 暗影：受到 1.5 倍火焰、闪电和光明伤害。",
						accentColor: 0x162466
					},
					{
						heading: "质量与击退等级",
						body: "敌怪质量分为「很轻 / 轻 / 中 / 重 / 很重」五级：质量越轻，受到冲击活塞等击退效果越明显；「很重」单位则完全免疫击退！",
						accentColor: 0x8F1E18
					}
				]
			},
			// Page 5: Artifacts, Curses & Difficulty
			{
				tabLabel: "制品与诅咒",
				leftTitle: "制品系统与战前配装",
				rightTitle: "诅咒挑战与难度选择",
				showNoteVisual: false,
				iconKind: "artifact",
				leftSections: [
					{
						heading: "33 种强力制品",
						body: "推进主线或在香霖堂购买即可解锁全部 33 种特色制品！每场战斗选卡界面右侧的配装面板支持随时装备与移除。",
						accentColor: 0x8F1E18
					},
					{
						heading: "制品槽位扩容",
						body: "初始拥有 1 个制品槽位，可在商店逐步扩充至最多 3 个槽位。合理组合制品可衍生强力流派（如「安眠枕 + 梦蝶」防线流、「龙牙 + 巨人之眼」重炮流）。",
						accentColor: 0x162466
					},
					{
						heading: "高风险高回报制品",
						body: "例如「暗物质」「槐树树枝」「控制棒」「克拉肯的触手」在提供强力增益的同时带有独特副作用，善加利用可实现极限速通！",
						accentColor: 0x2B5E2E
					}
				],
				rightSections: [
					{
						heading: "七大头目诅咒",
						body: "解锁诅咒系统后，可在战前任意勾选 7 种头目诅咒叠加挑战：\n· 怪物的大脑：怪物生成数量 +50%\n· 梦魇的触手：星之碎片槽位 -2\n· 凋灵的头颅：器械生命 x60%\n· 巨人的肉块：敌怪生命 +25%\n· 红龙的鳞片：敌怪受爆炸与火焰伤害降至 75%\n· 上锁箱子的锁链：能量高于 500 时持续流失\n· 克拉肯的护板：敌怪重量提升一级",
						accentColor: 0x8F1E18
					},
					{
						heading: "简单 / 普通 / 困难难度",
						body: "· 简单：敌怪压力更低，轻松体验全部剧情。\n· 普通：MVZ2 原版标准数值平衡。\n· 困难：更高强度攻势，首通额外奖励大量金钱并授予黄金通关标记！",
						accentColor: 0x162466
					}
				]
			},
			// Page 6: Arcade, I-Zombie & Endless
			{
				tabLabel: "游戏箱与无尽",
				leftTitle: "游戏箱三大玩法模式",
				rightTitle: "无尽模式、成就与统计",
				showNoteVisual: false,
				iconKind: "arcade",
				leftSections: [
					{
						heading: "章节小游戏（6 关）",
						body: "集结锤幽灵、打砖块、小僵尸和大麻烦、飞碟闪电战、重装兵器与原始力量，体验不同于常规塔防的爽快玩法！",
						accentColor: 0x2B5E2E
					},
					{
						heading: "Boss 复仇战（7 关）",
						body: "自由携带心仪蓝图与制品，向科学怪人、梦魇、凋灵、巨人、红龙、上锁箱子与克拉肯发起全面复仇！",
						accentColor: 0x8F1E18
					},
					{
						heading: "我是僵尸（15 关）",
						body: "反转阵营扮演僵尸方！消耗能量合理投放各类亡灵单位，摧毁所有侦测器并吃掉熔炉获取能量，通关逐级解锁后续谜题及双无尽模式。",
						accentColor: 0x162466
					}
				],
				rightSections: [
					{
						heading: "章节无尽模式",
						body: "每通关一章头目战后，该章大地图将开放「∞ 无尽关卡」。抵御源源不断的强化波次，不断刷新无尽最高轮数纪录！",
						accentColor: 0x162466
					},
					{
						heading: "14 项特色成就与统计",
						body: "从主菜单进入地下室即可打开「成就」与「统计」页面：挑战 14 项趣味隐藏成就（如捉鬼敢死队、活塞递推、电磁炮、雕琢打击等），并追踪总游戏时间与各类详细战绩！",
						accentColor: 0x8F1E18
					},
					{
						heading: "图鉴、音乐室与剧情档案",
						body: "随时在地下室与房间桌面翻阅图鉴、播放全部 43 首原声曲目或重温全部 8 章完整主线剧情对话。",
						accentColor: 0x2B5E2E
					}
				]
			}
		];
	}

	static inline function hitRect(px:Float, py:Float, x:Float, y:Float, w:Float, h:Float):Bool {
		return px >= x && px <= x + w && py >= y && py <= y + h;
	}

	static inline function clampInt(v:Int, lo:Int, hi:Int):Int {
		return v < lo ? lo : (v > hi ? hi : v);
	}
}
