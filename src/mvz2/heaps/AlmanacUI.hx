package mvz2.heaps;

import h2d.Bitmap;
import h2d.Graphics;
import h2d.Mask;
import h2d.Object;
import h2d.ScaleGrid;
import h2d.Text;
import h2d.Tile;
import mvz2.data.MetaCatalog;
import mvz2.data.SaveManager;
import mvz2.vanilla.VanillaIDs;

typedef AlmanacTabBtn = {
	cat:String,
	label:String,
	x:Float,
	y:Float,
	w:Float,
	h:Float,
	bg:ScaleGrid,
	txt:Text
};

typedef AlmanacCardCell = {
	entry:AlmanacEntryData,
	unlocked:Bool,
	x:Float,
	y:Float,
	w:Float,
	h:Float,
	frameGfx:Graphics,
	highlightGfx:Graphics
};

/**
 * 1:1 MVZ2 Almanac UI (Assets/Prefabs/Almanac/Almanac.prefab + AlmanacBook.prefab + AlmanacController.cs):
 *   - 4 category tabs: 器械 (Contraptions), 怪物 (Enemies), 制品 (Artifacts), 杂项 (Misc grouped sections).
 *   - Scrollable clickable card grid with mouse wheel support, real blueprint/enemy/artifact/portrait thumbnails.
 *   - Right-side 1:1 parchment AlmanacBook detail panel with live animated preview, cost/HP/recharge/speed stats,
 *     navy header (#00007F), crimson properties (#9A1C1C), and CJK-wrapped flavor text via AssetBank.wrapCnText.
 */
class AlmanacUI {
	static inline final VIEW_W:Float = LevelRenderer.VIEW_WIDTH;
	static inline final VIEW_H:Float = LevelRenderer.VIEW_HEIGHT;

	static inline final GRID_X:Float = 24.0;
	static inline final GRID_Y:Float = 76.0;
	static inline final GRID_W:Float = 524.0;
	static inline final GRID_H:Float = 462.0;

	static inline final BOOK_X:Float = 564.0;
	static inline final BOOK_Y:Float = 70.0;
	static inline final BOOK_W:Float = 438.0;
	static inline final BOOK_H:Float = 472.0;

	static inline final DESC_X:Float = 24.0;
	static inline final DESC_Y:Float = 242.0;
	static inline final DESC_W:Float = 390.0;
	static inline final DESC_H:Float = 208.0;

	public final root:Object;
	final assets:AssetBank;
	final save:SaveManager;
	final catalog:MetaCatalog;
	final audio:AudioPlayer;

	final tabBtns:Array<AlmanacTabBtn> = [];
	final filterBtnRect = {x: 626.0, y: 16.0, w: 126.0, h: 36.0};
	final filterBtnBg:ScaleGrid;
	final filterBtnTxt:Text;

	final closeBtnRect = {x: 868.0, y: 16.0, w: 132.0, h: 36.0};
	final closeBtnBg:ScaleGrid;
	final closeBtnTxt:Text;

	// Left scrollable grid
	final gridMask:Mask;
	final gridContent:Object;
	final gridScrollTrackGfx:Graphics;
	final cells:Array<AlmanacCardCell> = [];
	var gridScrollY:Float = 0.0;
	var gridMaxScrollY:Float = 0.0;

	// Right book detail panel
	final bookRoot:Object;
	final previewStageBg:Graphics;
	final previewMount:Object;
	var previewSubject:Null<Object> = null;
	final detailTitleTxt:Text;
	final detailMetaTxt:Text;
	final descMask:Mask;
	final descContent:Object;
	final descScrollGfx:Graphics;
	var descScrollY:Float = 0.0;
	var descMaxScrollY:Float = 0.0;

	// Bottom status bar
	final footerStatusTxt:Text;

	// Dynamic optional sprite cache (safe before & after @asset-porter finishes)
	final dynTileCache:Map<String, Null<Tile>> = new Map();

	public var isOpen:Bool = false;
	public var onClose:Null<Void->Void> = null;

	var activeCategory:String = "contraptions";
	var activeEntry:Null<AlmanacEntryData> = null;
	var showAllEntries:Bool = true;
	var hoveredCellIdx:Int = -1;
	var animTime:Float = 0.0;

	public function new(assets:AssetBank, save:SaveManager, catalog:MetaCatalog, audio:AudioPlayer, parent:Object) {
		this.assets = assets;
		this.save = save;
		this.catalog = catalog;
		this.audio = audio;
		this.root = new Object(parent);
		this.root.visible = false;

		catalog.loadAll(assets.readText, save);

		// 1. Tiled background (real sprites/ui/almanac/background.png if ported, else warm dark library wood)
		var bgTile = tryLoadDynTile("sprites/ui/almanac/background.png");
		if (bgTile != null) {
			var tw = Math.max(16.0, bgTile.width);
			var th = Math.max(16.0, bgTile.height);
			var cols = Math.ceil(VIEW_W / tw) + 1;
			var rows = Math.ceil(VIEW_H / th) + 1;
			for (r in 0...rows) {
				for (c in 0...cols) {
					var bm = new Bitmap(bgTile, root);
					bm.setPosition(c * tw, r * th);
					bm.color.set(0.75, 0.72, 0.68, 1.0);
				}
			}
		} else {
			var bgGfx = new Graphics(root);
			bgGfx.beginFill(0x231A14, 1.0);
			bgGfx.drawRect(0, 0, VIEW_W, VIEW_H);
			bgGfx.endFill();
			// Subtle tiled plank pattern
			var plank = assets.mainmenuSprucePlanks;
			if (plank != null) {
				for (r in 0...10) {
					for (c in 0...17) {
						var p = new Bitmap(plank, root);
						p.setPosition(c * 64, r * 64);
						p.setScale(4.0);
						p.color.set(0.42, 0.35, 0.30, 1.0);
					}
				}
			}
		}

		// Top header bar
		var headerBar = new Graphics(root);
		headerBar.beginFill(0x140E0A, 0.82);
		headerBar.drawRect(0, 0, VIEW_W, 60);
		headerBar.endFill();
		headerBar.lineStyle(2, 0x6E5338, 0.9);
		headerBar.moveTo(0, 60);
		headerBar.lineTo(VIEW_W, 60);

		var titleTxt = new Text(assets.cnFont, root);
		titleTxt.text = "图鉴";
		titleTxt.setPosition(26, 14);
		titleTxt.setScale(1.05);
		titleTxt.textColor = 0xFFE680;
		titleTxt.dropShadow = {dx: 2, dy: 2, color: 0x000000, alpha: 0.95};

		// 4 Category tabs: 器械 / 怪物 / 制品 / 杂项
		var tabSpecs = [
			{cat: "contraptions", label: "器械"},
			{cat: "enemies", label: "怪物"},
			{cat: "artifacts", label: "制品"},
			{cat: "misc", label: "杂项"}
		];
		var tabX = 122.0;
		for (ts in tabSpecs) {
			var tw = 114.0;
			var th = 36.0;
			var ty = 15.0;
			var bg = new ScaleGrid(assets.uiButton, 8, 8, root);
			bg.setPosition(tabX, ty);
			bg.width = tw;
			bg.height = th;
			var txt = new Text(assets.cnFont, root);
			txt.text = ts.label;
			txt.setPosition(tabX + tw * 0.5, ty + 8);
			txt.setScale(0.76);
			txt.textAlign = Center;
			txt.textColor = 0xFFFFFF;
			txt.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.95};
			tabBtns.push({cat: ts.cat, label: ts.label, x: tabX, y: ty, w: tw, h: th, bg: bg, txt: txt});
			tabX += tw + 8.0;
		}

		// Show-all / Unlocked-only filter button
		filterBtnBg = new ScaleGrid(assets.uiButton, 8, 8, root);
		filterBtnBg.setPosition(filterBtnRect.x, filterBtnRect.y);
		filterBtnBg.width = filterBtnRect.w;
		filterBtnBg.height = filterBtnRect.h;
		filterBtnTxt = new Text(assets.cnFont, root);
		filterBtnTxt.text = "显示：全部";
		filterBtnTxt.setPosition(filterBtnRect.x + filterBtnRect.w * 0.5, filterBtnRect.y + 8);
		filterBtnTxt.setScale(0.68);
		filterBtnTxt.textAlign = Center;
		filterBtnTxt.textColor = 0xE8F4D8;
		filterBtnTxt.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.95};

		// Close button
		closeBtnBg = new ScaleGrid(assets.uiButton, 8, 8, root);
		closeBtnBg.setPosition(closeBtnRect.x, closeBtnRect.y);
		closeBtnBg.width = closeBtnRect.w;
		closeBtnBg.height = closeBtnRect.h;
		closeBtnTxt = new Text(assets.cnFont, root);
		closeBtnTxt.text = "返回主菜单";
		closeBtnTxt.setPosition(closeBtnRect.x + closeBtnRect.w * 0.5, closeBtnRect.y + 8);
		closeBtnTxt.setScale(0.70);
		closeBtnTxt.textAlign = Center;
		closeBtnTxt.textColor = 0xFFFFFF;
		closeBtnTxt.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.95};

		// 2. Left Panel Container (9-slice MVZ2 form.png)
		var leftForm = new ScaleGrid(assets.uiForm, 10, 10, root);
		leftForm.setPosition(GRID_X - 6, GRID_Y - 6);
		leftForm.width = GRID_W + 12;
		leftForm.height = GRID_H + 12;

		var gridWell = new Graphics(root);
		gridWell.beginFill(0x16110D, 0.72);
		gridWell.lineStyle(1, 0x4A392B, 0.9);
		gridWell.drawRect(GRID_X, GRID_Y, GRID_W, GRID_H);
		gridWell.endFill();

		gridMask = new Mask(Std.int(GRID_W - 12), Std.int(GRID_H - 8), root);
		gridMask.setPosition(GRID_X + 4, GRID_Y + 4);
		gridContent = new Object(gridMask);

		gridScrollTrackGfx = new Graphics(root);

		// 3. Right Panel: 1:1 AlmanacBook Parchment Page
		bookRoot = new Object(root);
		bookRoot.setPosition(BOOK_X, BOOK_Y);

		var bookTile = tryLoadDynTile("sprites/ui/almanac/book.png");
		if (bookTile != null) {
			var bookGrid = new ScaleGrid(bookTile, 18, 18, bookRoot);
			bookGrid.width = BOOK_W;
			bookGrid.height = BOOK_H;
		} else {
			var bookGfx = new Graphics(bookRoot);
			// Leather cover edge
			bookGfx.beginFill(0x4E331F, 1.0);
			bookGfx.lineStyle(2, 0x2B1A0E, 1.0);
			bookGfx.drawRoundedRect(0, 0, BOOK_W, BOOK_H, 8);
			bookGfx.endFill();
			// Warm parchment page interior
			bookGfx.beginFill(0xF1E3C4, 1.0);
			bookGfx.lineStyle(2, 0x8F6D45, 0.95);
			bookGfx.drawRoundedRect(10, 10, BOOK_W - 20, BOOK_H - 20, 5);
			bookGfx.endFill();
			// Subtle inner rule
			bookGfx.lineStyle(1, 0xC9B082, 0.8);
			bookGfx.drawRect(18, 18, BOOK_W - 36, BOOK_H - 36);
		}

		// Showcase viewport inside book page
		previewStageBg = new Graphics(bookRoot);
		previewMount = new Object(bookRoot);
		previewMount.setPosition(BOOK_W * 0.5, 118);

		detailTitleTxt = new Text(assets.cnFont, bookRoot);
		detailTitleTxt.setPosition(BOOK_W * 0.5, 178);
		detailTitleTxt.setScale(0.88);
		detailTitleTxt.textAlign = Center;
		detailTitleTxt.textColor = 0x3A210D;
		detailTitleTxt.dropShadow = {dx: 1, dy: 1, color: 0xFFFFFF, alpha: 0.55};

		detailMetaTxt = new Text(assets.cnFont, bookRoot);
		detailMetaTxt.setPosition(BOOK_W * 0.5, 210);
		detailMetaTxt.setScale(0.64);
		detailMetaTxt.textAlign = Center;
		detailMetaTxt.textColor = 0x7A2D18;

		// Divider above description
		var divGfx = new Graphics(bookRoot);
		divGfx.lineStyle(1, 0xA88D64, 0.85);
		divGfx.moveTo(DESC_X, DESC_Y - 4);
		divGfx.lineTo(DESC_X + DESC_W, DESC_Y - 4);

		// Scrollable description viewport
		descMask = new Mask(Std.int(DESC_W - 8), Std.int(DESC_H), bookRoot);
		descMask.setPosition(DESC_X, DESC_Y);
		descContent = new Object(descMask);
		descScrollGfx = new Graphics(bookRoot);

		// Footer bar
		var footerGfx = new Graphics(root);
		footerGfx.beginFill(0x140E0A, 0.78);
		footerGfx.drawRect(0, VIEW_H - 42, VIEW_W, 42);
		footerGfx.endFill();

		footerStatusTxt = new Text(assets.cnFont, root);
		footerStatusTxt.setPosition(26, VIEW_H - 32);
		footerStatusTxt.setScale(0.64);
		footerStatusTxt.textColor = 0xD8CCB8;

		var hintTxt = new Text(assets.cnFont, root);
		hintTxt.text = "滚轮滚动列表或详情 · ESC 返回";
		hintTxt.setPosition(VIEW_W - 24, VIEW_H - 32);
		hintTxt.setScale(0.60);
		hintTxt.textAlign = Right;
		hintTxt.textColor = 0xA99B87;
	}

	public function open(?initialCategory:String, ?focusEntryId:String):Void {
		isOpen = true;
		root.visible = true;
		animTime = 0.0;
		var targetCat = (initialCategory != null && initialCategory.length > 0) ? initialCategory : activeCategory;
		switchCategory(targetCat, focusEntryId);
	}

	public function close():Void {
		if (!isOpen) return;
		isOpen = false;
		root.visible = false;
		if (onClose != null) onClose();
	}

	public function handleEscape():Bool {
		if (!isOpen) return false;
		audio.playSfx("tap");
		close();
		return true;
	}

	public function switchCategory(cat:String, ?focusId:String):Void {
		activeCategory = cat;
		gridScrollY = 0.0;
		hoveredCellIdx = -1;
		rebuildGrid();

		var pick:Null<AlmanacEntryData> = null;
		if (focusId != null && focusId.length > 0) {
			var norm = MetaCatalog.normalizeId(focusId);
			for (c in cells) {
				if (c.entry.id == norm) {
					pick = c.entry;
					break;
				}
			}
		}
		if (pick == null && cells.length > 0) {
			pick = cells[0].entry;
		}
		selectEntry(pick);
		updateTabVisuals(-1, -1);
	}

	function isEntryUnlocked(entry:AlmanacEntryData):Bool {
		switch (entry.category) {
			case "contraptions":
				return save.isContraptionUnlocked(entry.id);
			case "enemies":
				// Core prologue/halloween enemies encountered during unlocked chapters
				if (entry.id == VanillaIDs.ZOMBIE || entry.id == VanillaIDs.FLAG_ZOMBIE
					|| entry.id == VanillaIDs.LEATHER_ZOMBIE || entry.id == VanillaIDs.IRON_ZOMBIE) return true;
				if (save.isChapterUnlocked("halloween") && (entry.id == VanillaIDs.SKELETON || entry.id == VanillaIDs.GHOST
					|| entry.id == VanillaIDs.MUMMY || entry.id == VanillaIDs.NECROMANCER || entry.id == VanillaIDs.FRANKENSTEIN)) return true;
				return save.isChapterUnlocked("dream");
			case "artifacts":
				var shortId = MetaCatalog.stripNamespace(entry.id);
				if (catalog.storeSave.hasUnlock('mvz2:artifact.$shortId')) return true;
				return meetsUnlockFlags(entry.unlockFlags);
			default:
				return meetsUnlockFlags(entry.unlockFlags);
		}
	}

	function meetsUnlockFlags(flags:Array<String>):Bool {
		if (flags == null || flags.length == 0) return true;
		for (f in flags) {
			if (StringTools.startsWith(f, "mvz2:level.")) {
				var st = "mvz2:" + f.substr("mvz2:level.".length);
				if (!save.isStageCleared(st)) return false;
			} else if (StringTools.startsWith(f, "mvz2:artifact.") || StringTools.startsWith(f, "mvz2:blueprint_slot.")) {
				if (!catalog.storeSave.hasUnlock(f)) return false;
			}
		}
		return true;
	}

	function rebuildGrid():Void {
		gridContent.removeChildren();
		cells.resize(0);

		var curY = 8.0;
		var unlockedCount = 0;
		var totalCount = 0;

		if (activeCategory == "contraptions") {
			var cols = 6;
			var cardW = 76.0;
			var cardH = 98.0;
			var gapX = 8.0;
			var gapY = 8.0;
			var startX = 6.0;
			var visibleIdx = 0;

			for (entry in catalog.almanacContraptions) {
				var unlocked = isEntryUnlocked(entry);
				totalCount++;
				if (unlocked) unlockedCount++;
				if (!showAllEntries && !unlocked) continue;

				var col = visibleIdx % cols;
				var row = Std.int(visibleIdx / cols);
				var cx = startX + col * (cardW + gapX);
				var cy = curY + row * (cardH + gapY);
				addContraptionCell(entry, unlocked, cx, cy, cardW, cardH);
				visibleIdx++;
			}
			var rows = Math.ceil(visibleIdx / cols);
			curY += rows * (cardH + gapY) + 10.0;
		} else if (activeCategory == "enemies" || activeCategory == "artifacts") {
			var list = activeCategory == "enemies" ? catalog.almanacEnemies : catalog.almanacArtifacts;
			var cols = 5;
			var cardW = 94.0;
			var cardH = 92.0;
			var gapX = 7.0;
			var gapY = 8.0;
			var startX = 6.0;
			var visibleIdx = 0;

			for (entry in list) {
				var unlocked = isEntryUnlocked(entry);
				totalCount++;
				if (unlocked) unlockedCount++;
				if (!showAllEntries && !unlocked) continue;

				var col = visibleIdx % cols;
				var row = Std.int(visibleIdx / cols);
				var cx = startX + col * (cardW + gapX);
				var cy = curY + row * (cardH + gapY);
				addGenericCell(entry, unlocked, cx, cy, cardW, cardH);
				visibleIdx++;
			}
			var rows = Math.ceil(visibleIdx / cols);
			curY += rows * (cardH + gapY) + 10.0;
		} else {
			// Misc: grouped sections (头目, 杂项实体, 人物, 地点, 星之碎片, 重要物品, 剧情)
			var cols = 4;
			var cardW = 118.0;
			var cardH = 88.0;
			var gapX = 7.0;
			var gapY = 8.0;
			var startX = 6.0;

			for (grp in catalog.almanacMiscGroups) {
				var grpItems:Array<{e:AlmanacEntryData, u:Bool}> = [];
				for (entry in grp.entries) {
					var unlocked = isEntryUnlocked(entry);
					totalCount++;
					if (unlocked) unlockedCount++;
					if (!showAllEntries && !unlocked) continue;
					grpItems.push({e: entry, u: unlocked});
				}
				if (grpItems.length == 0) continue;

				// Section header ribbon
				var hdrGfx = new Graphics(gridContent);
				hdrGfx.beginFill(0x3B2B1E, 0.92);
				hdrGfx.lineStyle(1, 0x8F6D45, 0.85);
				hdrGfx.drawRoundedRect(startX, curY, GRID_W - 28, 26, 4);
				hdrGfx.endFill();

				var hdrTxt = new Text(assets.cnFont, gridContent);
				hdrTxt.text = '${grp.name} (${grpItems.length})';
				hdrTxt.setPosition(startX + 10, curY + 4);
				hdrTxt.setScale(0.64);
				hdrTxt.textColor = 0xFFE39A;
				curY += 32.0;

				for (idx in 0...grpItems.length) {
					var item = grpItems[idx];
					var col = idx % cols;
					var row = Std.int(idx / cols);
					var cx = startX + col * (cardW + gapX);
					var cy = curY + row * (cardH + gapY);
					addGenericCell(item.e, item.u, cx, cy, cardW, cardH);
				}
				var rows = Math.ceil(grpItems.length / cols);
				curY += rows * (cardH + gapY) + 10.0;
			}
		}

		gridMaxScrollY = Math.max(0.0, curY - (GRID_H - 12));
		gridScrollY = Math.max(0.0, Math.min(gridMaxScrollY, gridScrollY));
		gridContent.y = -gridScrollY;
		redrawGridScrollbar();

		var catLabel = switch (activeCategory) {
			case "contraptions": "器械图鉴";
			case "enemies": "怪物图鉴";
			case "artifacts": "制品图鉴";
			default: "杂项图鉴";
		};
		footerStatusTxt.text = '$catLabel · 共 ${cells.length} 项显示（已解锁 $unlockedCount / $totalCount）';
	}

	function addContraptionCell(entry:AlmanacEntryData, unlocked:Bool, cx:Float, cy:Float, w:Float, h:Float):Void {
		var cellObj = new Object(gridContent);
		cellObj.setPosition(cx, cy);

		var frameGfx = new Graphics(cellObj);
		var cardBm = new Bitmap(assets.uiCard, cellObj);
		cardBm.scaleX = w / Math.max(1.0, assets.uiCard.width);
		cardBm.scaleY = h / Math.max(1.0, assets.uiCard.height);
		if (!unlocked) cardBm.color.set(0.55, 0.52, 0.50, 1.0);

		var icon = buildEntryVisual(entry, cellObj, 42.0);
		icon.setPosition(w * 0.5, h * 0.44);
		if (!unlocked) tintTree(icon, 0.35, 0.35, 0.38);

		var ent = catalog.entities.get(entry.id);
		var costStr = ent != null ? Std.string(ent.cost) : "50";
		var costTxt = new Text(assets.cnFont, cellObj);
		costTxt.text = costStr;
		costTxt.setPosition(w * 0.5, h - 22);
		costTxt.setScale(0.56);
		costTxt.textAlign = Center;
		costTxt.textColor = unlocked ? 0x1A130C : 0x555555;

		var highlightGfx = new Graphics(cellObj);
		cells.push({entry: entry, unlocked: unlocked, x: cx, y: cy, w: w, h: h, frameGfx: frameGfx, highlightGfx: highlightGfx});
	}

	function addGenericCell(entry:AlmanacEntryData, unlocked:Bool, cx:Float, cy:Float, w:Float, h:Float):Void {
		var cellObj = new Object(gridContent);
		cellObj.setPosition(cx, cy);

		var frameGfx = new Graphics(cellObj);
		frameGfx.beginFill(unlocked ? 0x2B211A : 0x1A1614, 0.94);
		frameGfx.lineStyle(1, unlocked ? 0x6B523B : 0x3D322B, 0.95);
		frameGfx.drawRoundedRect(0, 0, w, h, 4);
		frameGfx.endFill();

		var icon = buildEntryVisual(entry, cellObj, 46.0);
		icon.setPosition(w * 0.5, 34);
		if (!unlocked) tintTree(icon, 0.28, 0.28, 0.32);

		var nm = truncateCn(entry.name, 7);
		var nameTxt = new Text(assets.cnFont, cellObj);
		nameTxt.text = nm;
		nameTxt.setPosition(w * 0.5, h - 24);
		nameTxt.setScale(0.54);
		nameTxt.textAlign = Center;
		nameTxt.textColor = unlocked ? 0xF3E6C8 : 0x8F8478;

		var highlightGfx = new Graphics(cellObj);
		cells.push({entry: entry, unlocked: unlocked, x: cx, y: cy, w: w, h: h, frameGfx: frameGfx, highlightGfx: highlightGfx});
	}

	function selectEntry(entry:Null<AlmanacEntryData>):Void {
		activeEntry = entry;
		previewMount.removeChildren();
		previewSubject = null;
		descContent.removeChildren();
		descScrollY = 0.0;
		descMaxScrollY = 0.0;

		// Redraw preview backdrop
		previewStageBg.clear();
		var stageBgCol = switch (activeCategory) {
			case "contraptions": 0x355C32;
			case "enemies": 0x222036;
			case "artifacts": 0x2E221A;
			default: 0x232530;
		};
		previewStageBg.beginFill(stageBgCol, 1.0);
		previewStageBg.lineStyle(2, 0x6E5133, 1.0);
		previewStageBg.drawRoundedRect(24, 24, BOOK_W - 48, 146, 6);
		previewStageBg.endFill();
		// Subtle ground strip inside preview
		previewStageBg.beginFill(0x000000, 0.24);
		previewStageBg.drawRect(26, 132, BOOK_W - 52, 36);
		previewStageBg.endFill();

		if (entry == null) {
			detailTitleTxt.text = "暂无条目";
			detailMetaTxt.text = "";
			redrawCellHighlights();
			redrawDescScrollbar();
			return;
		}

		// Live animated preview
		previewSubject = buildEntryVisual(entry, previewMount, 98.0);
		if (previewSubject != null) previewSubject.setPosition(0, -14);

		// Title
		detailTitleTxt.text = entry.name;

		// Structured stat ribbon
		var ent = catalog.entities.get(entry.id);
		if (entry.category == "contraptions" && ent != null) {
			var rech = MetaCatalog.getRechargeLabel(ent.rechargeId);
			var hp = Math.round(ent.maxHealth);
			detailMetaTxt.text = '花费：${ent.cost}   冷却：$rech   耐久：$hp';
		} else if (entry.category == "enemies" && ent != null) {
			var hp = Math.round(ent.maxHealth);
			var arm = ent.startingArmor.length > 0 ? catalog.armors.get(ent.startingArmor) : null;
			var armStr = (arm != null && arm.maxHealth > 0) ? ('+' + Std.string(Math.round(arm.maxHealth))) : "";
			var spd = Math.round(ent.speed * 100.0) / 100.0;
			detailMetaTxt.text = '生命：$hp$armStr   速度：$spd';
		} else if (entry.category == "artifacts") {
			var unlocked = isEntryUnlocked(entry);
			detailMetaTxt.text = unlocked ? "制品 · 已获得" : "制品 · 商店或冒险解锁";
		} else {
			detailMetaTxt.text = entry.groupName.length > 0 ? ('分类：' + entry.groupName) : "杂项资料";
		}

		// Populate scrollable CJK-wrapped book description sections!
		var textScale = 0.62;
		var wrapW = DESC_W - 18.0;
		var yOff = 2.0;

		var resolvedHeader = catalog.resolveAlmanacText(entry.header, entry);
		if (resolvedHeader.length > 0) {
			var hTxt = new Text(assets.cnFont, descContent);
			hTxt.text = assets.wrapCnText(resolvedHeader, wrapW, textScale);
			hTxt.setPosition(2, yOff);
			hTxt.setScale(textScale);
			hTxt.lineSpacing = 4;
			hTxt.textColor = 0x00007F; // Exact Unity AlmanacController.cs #00007F
			yOff += hTxt.textHeight * textScale + 10.0;
		}

		var resolvedProps = catalog.resolveAlmanacText(entry.properties, entry);
		if (resolvedProps.length > 0) {
			var pTxt = new Text(assets.cnFont, descContent);
			pTxt.text = assets.wrapCnText(resolvedProps, wrapW, textScale);
			pTxt.setPosition(2, yOff);
			pTxt.setScale(textScale);
			pTxt.lineSpacing = 4;
			pTxt.textColor = 0x9A1C1C; // Exact Unity crimson property stat color
			yOff += pTxt.textHeight * textScale + 10.0;
		}

		var resolvedFlavor = catalog.resolveAlmanacText(entry.flavor, entry);
		if (resolvedFlavor.length > 0) {
			var fTxt = new Text(assets.cnFont, descContent);
			fTxt.text = assets.wrapCnText(resolvedFlavor, wrapW, textScale);
			fTxt.setPosition(2, yOff);
			fTxt.setScale(textScale);
			fTxt.lineSpacing = 4;
			fTxt.textColor = 0x2B1D12;
			yOff += fTxt.textHeight * textScale + 12.0;
		}

		descMaxScrollY = Math.max(0.0, yOff - DESC_H);
		descContent.y = 0.0;
		redrawCellHighlights();
		redrawDescScrollbar();
	}

	/** Builds a crisp visual preview for any Contraption, Enemy, Artifact, Boss, or Character entry! */
	function buildEntryVisual(entry:AlmanacEntryData, parent:Object, targetSize:Float):Object {
		var box = new Object(parent);

		// 1. Character portrait in Misc -> Characters
		if (entry.pictureCharacter.length > 0) {
			var cdef = assets.talkDb.characters.get(entry.pictureCharacter);
			if (cdef != null) {
				var p = assets.buildCharacterPortrait(cdef, "mvz2:normal", box, targetSize * 1.15);
				p.setPosition(0, targetSize * 0.10);
				return box;
			}
		}

		// 2. Core 12 contraptions (exact assembled Unity prefab previews!)
		if (entry.category == "contraptions" && isCoreContraption(entry.id)) {
			assets.buildContraptionPreview(entry.id, box, targetSize);
			return box;
		}

		// 3. Core enemies & Frankenstein Boss (assembled from real AssetBank slices!)
		if (entry.category == "enemies" || entry.id == VanillaIDs.FRANKENSTEIN) {
			if (tryBuildCoreEnemyPreview(entry.id, box, targetSize)) return box;
		}

		// 4. Try dynamic sprite lookup (works automatically once @asset-porter copies full MVZ2 sprites!)
		var shortId = MetaCatalog.stripNamespace(entry.id);
		var candidates:Array<String> = [];
		if (entry.pictureSprite.length > 0) candidates.push(spriteRefToPath(entry.pictureSprite));
		if (entry.thumbnailSprite.length > 0) candidates.push(spriteRefToPath(entry.thumbnailSprite));
		if (entry.category == "artifacts") {
			candidates.push('sprites/artifacts/$shortId.png');
		} else if (entry.category == "contraptions") {
			candidates.push('sprites/blueprints/$shortId.png');
			candidates.push('sprites/mobile_blueprint/$shortId.png');
			candidates.push('sprites/entity/$shortId.png');
		} else if (entry.category == "enemies") {
			candidates.push('sprites/mobile_blueprint/$shortId.png');
			candidates.push('sprites/entity/$shortId.png');
		} else {
			candidates.push('sprites/misc/$shortId.png');
			candidates.push('sprites/starshards/$shortId.png');
			candidates.push('sprites/artifacts/$shortId.png');
			candidates.push('sprites/entity/$shortId.png');
		}

		for (path in candidates) {
			var t = tryLoadDynTile(path);
			if (t != null) {
				var cTile = t.clone();
				cTile.setCenterRatio(0.5, 0.5);
				var bm = new Bitmap(cTile, box);
				var sc = Math.min(targetSize / Math.max(1.0, cTile.width), targetSize / Math.max(1.0, cTile.height));
				bm.setScale(sc);
				return box;
			}
		}

		// 5. Fallback crisp emblem badge with first Chinese character
		var badge = new Graphics(box);
		var col = switch (entry.category) {
			case "contraptions": 0x4C7A46;
			case "enemies": 0x6E3B4A;
			case "artifacts": 0x8F6B2E;
			default: 0x3D5A78;
		};
		var r = targetSize * 0.42;
		badge.beginFill(col, 0.92);
		badge.lineStyle(2, 0xEAD4A2, 0.95);
		badge.drawRoundedRect(-r, -r, r * 2, r * 2, 8);
		badge.endFill();

		var chTxt = new Text(assets.cnFont, box);
		chTxt.text = entry.name.length > 0 ? entry.name.substr(0, 1) : "?";
		chTxt.textAlign = Center;
		chTxt.setScale(targetSize / 52.0);
		chTxt.setPosition(0, -14 * (targetSize / 52.0));
		chTxt.textColor = 0xFFF7E0;
		chTxt.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.9};
		return box;
	}

	function tryBuildCoreEnemyPreview(id:String, parent:Object, targetSize:Float):Bool {
		var sub = new Object(parent);
		if (id == VanillaIDs.ZOMBIE || id == VanillaIDs.FLAG_ZOMBIE || id == VanillaIDs.LEATHER_ZOMBIE || id == VanillaIDs.IRON_ZOMBIE) {
			var s = targetSize / 82.0;
			sub.setScale(s);
			var leg = new Bitmap(assets.zombieLeg, sub);
			leg.setPosition(0, 14);
			var torso = new Bitmap(assets.zombieTorso, sub);
			torso.setPosition(0, -4);
			var arm = new Bitmap(assets.zombieArm, sub);
			arm.setPosition(-6, -12);
			var head = new Bitmap(assets.zombieHead, sub);
			head.setPosition(0, -24);
			if (id == VanillaIDs.LEATHER_ZOMBIE && assets.leatherCapFrames.length > 0) {
				var cap = new Bitmap(assets.leatherCapFrames[0], sub);
				cap.setPosition(0, -30);
			} else if (id == VanillaIDs.IRON_ZOMBIE && assets.ironHelmetFrames.length > 0) {
				var helm = new Bitmap(assets.ironHelmetFrames[0], sub);
				helm.setPosition(0, -30);
			} else if (id == VanillaIDs.FLAG_ZOMBIE && assets.flagTile != null) {
				var fl = new Bitmap(assets.flagTile, sub);
				fl.setPosition(-18, -8);
			}
			return true;
		} else if (id == VanillaIDs.SKELETON) {
			var s = targetSize / 82.0;
			sub.setScale(s);
			var leg = new Bitmap(assets.skeletonLeg, sub);
			leg.setPosition(0, 14);
			var torso = new Bitmap(assets.skeletonTorso, sub);
			torso.setPosition(0, -4);
			var head = new Bitmap(assets.skeletonHead, sub);
			head.setPosition(0, -24);
			var bow = new Bitmap(assets.bowTexture, sub);
			bow.setPosition(-14, -6);
			return true;
		} else if (id == VanillaIDs.GHOST) {
			var s = targetSize / 74.0;
			sub.setScale(s);
			var tail = new Bitmap(assets.ghostTail, sub);
			tail.setPosition(4, 14);
			var head = new Bitmap(assets.ghostHeadwear, sub);
			head.setPosition(0, -10);
			return true;
		} else if (id == VanillaIDs.MUMMY && assets.mummyFrames.length > 0) {
			var bm = new Bitmap(assets.mummyFrames[0], sub);
			var sc = targetSize / Math.max(32.0, Math.max(bm.tile.width, bm.tile.height));
			bm.setScale(sc);
			return true;
		} else if (id == VanillaIDs.NECROMANCER && assets.necromancerFrames.length > 0) {
			var bm = new Bitmap(assets.necromancerFrames[0], sub);
			var sc = targetSize / Math.max(32.0, Math.max(bm.tile.width, bm.tile.height));
			bm.setScale(sc);
			return true;
		} else if (id == VanillaIDs.FRANKENSTEIN && assets.frankensteinFrames.length >= 5) {
			var s = targetSize / 120.0;
			sub.setScale(s);
			var body = new Bitmap(assets.frankensteinFrames[2], sub);
			body.setPosition(0, 6);
			var head = new Bitmap(assets.frankensteinFrames[0], sub);
			head.setPosition(0, -34);
			return true;
		}
		sub.remove();
		return false;
	}

	static function isCoreContraption(id:String):Bool {
		return VanillaIDs.ALL_UNLOCKED_CONTRAPTIONS.indexOf(id) >= 0;
	}

	static function spriteRefToPath(raw:String):String {
		var s = MetaCatalog.stripNamespace(raw);
		var br = s.indexOf("[");
		if (br >= 0) s = s.substr(0, br);
		return 'sprites/$s.png';
	}

	function tryLoadDynTile(path:String):Null<Tile> {
		if (dynTileCache.exists(path)) return dynTileCache.get(path);
		var tile:Null<Tile> = null;
		try {
			tile = hxd.Res.loader.load(path).toTile();
		} catch (_:Dynamic) {
			tile = null;
		}
		dynTileCache.set(path, tile);
		return tile;
	}

	static function tintTree(obj:Object, r:Float, g:Float, b:Float):Void {
		for (i in 0...obj.numChildren) {
			var c = obj.getChildAt(i);
			if (Std.isOfType(c, Bitmap)) {
				var bm:Bitmap = cast c;
				bm.color.set(r, g, b, bm.color.a);
			} else {
				tintTree(c, r, g, b);
			}
		}
	}

	static function truncateCn(s:String, maxChars:Int):String {
		if (s.length <= maxChars) return s;
		return s.substr(0, maxChars - 1) + "…";
	}

	function redrawCellHighlights():Void {
		for (i in 0...cells.length) {
			var c = cells[i];
			c.highlightGfx.clear();
			var isSel = (activeEntry != null && c.entry.id == activeEntry.id && c.entry.category == activeEntry.category);
			var isHov = (i == hoveredCellIdx);
			if (isSel) {
				c.highlightGfx.lineStyle(3, 0xFFD95A, 1.0);
				c.highlightGfx.drawRoundedRect(1, 1, c.w - 2, c.h - 2, 4);
			} else if (isHov) {
				c.highlightGfx.lineStyle(2, 0xFFFFFF, 0.85);
				c.highlightGfx.drawRoundedRect(1, 1, c.w - 2, c.h - 2, 4);
			}
		}
	}

	function redrawGridScrollbar():Void {
		gridScrollTrackGfx.clear();
		if (gridMaxScrollY <= 1.0) return;
		var trackX = GRID_X + GRID_W - 8;
		var trackY = GRID_Y + 6;
		var trackH = GRID_H - 12;
		gridScrollTrackGfx.beginFill(0x0E0A08, 0.65);
		gridScrollTrackGfx.drawRoundedRect(trackX, trackY, 6, trackH, 3);
		gridScrollTrackGfx.endFill();

		var ratio = Math.min(1.0, (GRID_H - 8) / (GRID_H - 8 + gridMaxScrollY));
		var thumbH = Math.max(26.0, trackH * ratio);
		var t = gridScrollY / gridMaxScrollY;
		var thumbY = trackY + (trackH - thumbH) * t;
		gridScrollTrackGfx.beginFill(0xC6A26B, 0.92);
		gridScrollTrackGfx.drawRoundedRect(trackX, thumbY, 6, thumbH, 3);
		gridScrollTrackGfx.endFill();
	}

	function redrawDescScrollbar():Void {
		descScrollGfx.clear();
		if (descMaxScrollY <= 1.0) return;
		var tx = DESC_X + DESC_W - 6;
		var ty = DESC_Y + 2;
		var th = DESC_H - 4;
		descScrollGfx.beginFill(0xC2AA80, 0.45);
		descScrollGfx.drawRoundedRect(tx, ty, 5, th, 2);
		descScrollGfx.endFill();

		var ratio = Math.min(1.0, DESC_H / (DESC_H + descMaxScrollY));
		var thumbH = Math.max(22.0, th * ratio);
		var t = descScrollY / descMaxScrollY;
		descScrollGfx.beginFill(0x7A5630, 0.9);
		descScrollGfx.drawRoundedRect(tx, ty + (th - thumbH) * t, 5, thumbH, 2);
		descScrollGfx.endFill();
	}

	function updateTabVisuals(mx:Float, my:Float):Void {
		for (tb in tabBtns) {
			var active = (tb.cat == activeCategory);
			var hov = mx >= tb.x && mx <= tb.x + tb.w && my >= tb.y && my <= tb.y + tb.h;
			tb.bg.tile = active ? assets.uiButtonPressed : (hov ? assets.uiButtonHighlight : assets.uiButton);
			tb.txt.textColor = active ? 0xFFE680 : 0xFFFFFF;
		}
		var fHov = mx >= filterBtnRect.x && mx <= filterBtnRect.x + filterBtnRect.w && my >= filterBtnRect.y && my <= filterBtnRect.y + filterBtnRect.h;
		filterBtnBg.tile = fHov ? assets.uiButtonHighlight : assets.uiButton;

		var cHov = mx >= closeBtnRect.x && mx <= closeBtnRect.x + closeBtnRect.w && my >= closeBtnRect.y && my <= closeBtnRect.y + closeBtnRect.h;
		closeBtnBg.tile = cHov ? assets.uiButtonHighlight : assets.uiButton;
	}

	public function handleClick(mx:Float, my:Float):Bool {
		if (!isOpen) return false;

		// Close button
		if (mx >= closeBtnRect.x && mx <= closeBtnRect.x + closeBtnRect.w && my >= closeBtnRect.y && my <= closeBtnRect.y + closeBtnRect.h) {
			audio.playSfx("tap");
			close();
			return true;
		}

		// Filter toggle
		if (mx >= filterBtnRect.x && mx <= filterBtnRect.x + filterBtnRect.w && my >= filterBtnRect.y && my <= filterBtnRect.y + filterBtnRect.h) {
			showAllEntries = !showAllEntries;
			filterBtnTxt.text = showAllEntries ? "显示：全部" : "显示：已解锁";
			audio.playSfx("tap");
			switchCategory(activeCategory, activeEntry != null ? activeEntry.id : null);
			return true;
		}

		// Category tabs
		for (tb in tabBtns) {
			if (mx >= tb.x && mx <= tb.x + tb.w && my >= tb.y && my <= tb.y + tb.h) {
				if (tb.cat != activeCategory) {
					audio.playSfx("paper");
					switchCategory(tb.cat);
				} else {
					audio.playSfx("tap");
				}
				return true;
			}
		}

		// Left grid cards
		if (mx >= GRID_X && mx <= GRID_X + GRID_W && my >= GRID_Y && my <= GRID_Y + GRID_H) {
			var lx = mx - (GRID_X + 4);
			var ly = my - (GRID_Y + 4) + gridScrollY;
			for (c in cells) {
				if (lx >= c.x && lx <= c.x + c.w && ly >= c.y && ly <= c.y + c.h) {
					audio.playSfx("tap");
					selectEntry(c.entry);
					return true;
				}
			}
		}
		return true;
	}

	public function handleWheel(delta:Float, mx:Float, my:Float):Bool {
		if (!isOpen) return false;
		var step = delta * 36.0;
		if (mx >= BOOK_X && mx <= BOOK_X + BOOK_W && my >= BOOK_Y && my <= BOOK_Y + BOOK_H) {
			if (descMaxScrollY > 0) {
				descScrollY = Math.max(0.0, Math.min(descMaxScrollY, descScrollY + step));
				descContent.y = -descScrollY;
				redrawDescScrollbar();
			}
		} else {
			if (gridMaxScrollY > 0) {
				gridScrollY = Math.max(0.0, Math.min(gridMaxScrollY, gridScrollY + step));
				gridContent.y = -gridScrollY;
				redrawGridScrollbar();
			}
		}
		return true;
	}

	public function update(dt:Float, mx:Float, my:Float):Void {
		if (!isOpen) return;
		animTime += dt;

		// Subtle idle animation for live right-panel preview
		if (previewSubject != null) {
			var bob = Math.sin(animTime * 2.8) * 3.5;
			previewSubject.y = -14.0 + bob;
		}

		updateTabVisuals(mx, my);

		// Hover highlight on left card grid
		var newHov = -1;
		if (mx >= GRID_X && mx <= GRID_X + GRID_W && my >= GRID_Y && my <= GRID_Y + GRID_H) {
			var lx = mx - (GRID_X + 4);
			var ly = my - (GRID_Y + 4) + gridScrollY;
			for (i in 0...cells.length) {
				var c = cells[i];
				if (lx >= c.x && lx <= c.x + c.w && ly >= c.y && ly <= c.y + c.h) {
					newHov = i;
					break;
				}
			}
		}
		if (newHov != hoveredCellIdx) {
			hoveredCellIdx = newHov;
			redrawCellHighlights();
		}
	}
}
