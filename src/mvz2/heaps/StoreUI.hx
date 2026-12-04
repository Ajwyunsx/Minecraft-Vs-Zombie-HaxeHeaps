package mvz2.heaps;

import h2d.Bitmap;
import h2d.Graphics;
import h2d.Object;
import h2d.ScaleGrid;
import h2d.Text;
import h2d.Tile;
import mvz2.data.MetaCatalog;
import mvz2.data.SaveManager;

typedef StoreShelfSlot = {
	product:StoreProductData,
	stage:StoreProductStage,
	soldOut:Bool,
	x:Float,
	y:Float,
	w:Float,
	h:Float,
	highlightGfx:Graphics
};

enum StoreModalState {
	None;
	ConfirmBuy(product:StoreProductData, stage:StoreProductStage);
	InsufficientMoney(needed:Int);
}

/**
 * 1:1 MVZ2 Kourindou / Village Store UI (Assets/Prefabs/Store/Store.prefab + StoreController.cs + store.xml):
 *   - Left-side Tokiko (Kourindou) or Crazy Villager shopkeeper portrait with authentic MVZ2 speech bubble
 *     showing product sales pitches on hover and periodic idle chatter with voice SFX.
 *   - Top money panel + live Blueprint / Starshard / Artifact slot counts persisted alongside SaveManager.
 *   - 4x2 paginated product shelf (8 items/page), multi-stage upgrades (Blueprint 7..10, Starshard 4..5, Artifact 2..3),
 *     artifacts & contraption upgrades, plus 1:1 purchase confirmation & insufficient-funds modals.
 */
class StoreUI {
	static inline final VIEW_W:Float = LevelRenderer.VIEW_WIDTH;
	static inline final VIEW_H:Float = LevelRenderer.VIEW_HEIGHT;
	static inline final PRODUCTS_PER_ROW:Int = 4;
	static inline final PRODUCTS_PER_PAGE:Int = 8;

	static inline final SHELF_X:Float = 434.0;
	static inline final SHELF_Y:Float = 114.0;
	static inline final SHELF_W:Float = 568.0;
	static inline final SHELF_H:Float = 404.0;

	public final root:Object;
	final assets:AssetBank;
	final save:SaveManager;
	final catalog:MetaCatalog;
	final audio:AudioPlayer;

	// Background & Shopkeeper
	final bgLayer:Object;
	final shopkeeperMount:Object;
	var shopkeeperObj:Null<Object> = null;
	var shopkeeperBaseY:Float = 442.0;
	var shopkeeperBounce:Float = 0.0;

	// Speech bubble
	final bubbleRoot:Object;
	final bubbleBm:Bitmap;
	final bubbleTxt:Text;

	// Header & Money display
	final titleTxt:Text;
	final moneyValTxt:Text;
	final slotsSummaryTxt:Text;
	final presetBtnRect = {x: 734.0, y: 14.0, w: 122.0, h: 36.0};
	final presetBtnBg:ScaleGrid;
	final presetBtnTxt:Text;
	final closeBtnRect = {x: 868.0, y: 14.0, w: 132.0, h: 36.0};
	final closeBtnBg:ScaleGrid;
	final closeBtnTxt:Text;

	// Shelf & pagination
	final shelfContent:Object;
	final slots:Array<StoreShelfSlot> = [];
	final prevBtnRect = {x: 562.0, y: 534.0, w: 112.0, h: 38.0};
	final nextBtnRect = {x: 764.0, y: 534.0, w: 112.0, h: 38.0};
	final prevBtnBg:ScaleGrid;
	final nextBtnBg:ScaleGrid;
	final pageNumTxt:Text;

	// Purchase / Insufficient Money modal
	final modalRoot:Object;
	final modalTitleTxt:Text;
	final modalBodyTxt:Text;
	final modalOkRect = {x: 332.0, y: 344.0, w: 164.0, h: 44.0};
	final modalCancelRect = {x: 528.0, y: 344.0, w: 164.0, h: 44.0};
	final modalSingleRect = {x: 422.0, y: 344.0, w: 180.0, h: 44.0};
	final modalOkBg:ScaleGrid;
	final modalOkTxt:Text;
	final modalCancelBg:ScaleGrid;
	final modalCancelTxt:Text;
	var modalState:StoreModalState = None;

	final dynTileCache:Map<String, Null<Tile>> = new Map();

	public var isOpen:Bool = false;
	public var onClose:Null<Void->Void> = null;
	public var onPurchase:Null<String->Int->Void> = null;
	public var onGetMoney:Null<Void->Int> = null;
	public var onAddMoney:Null<Int->Void> = null;

	var activePresetId:String = "kourindou";
	var activeCharacterId:String = "mvz2:tokiko";
	var currentPage:Int = 0;
	var hoveredSlotIdx:Int = -1;
	var chatTimer:Float = 3.0;
	var chatFadeTimer:Float = 0.0;
	var chatCursor:Int = 0;
	var animTime:Float = 0.0;

	public function new(assets:AssetBank, save:SaveManager, catalog:MetaCatalog, audio:AudioPlayer, parent:Object) {
		this.assets = assets;
		this.save = save;
		this.catalog = catalog;
		this.audio = audio;
		this.root = new Object(parent);
		this.root.visible = false;

		catalog.loadAll(assets.readText, save);

		bgLayer = new Object(root);

		// Top header bar
		var topBar = new Graphics(root);
		topBar.beginFill(0x160F0A, 0.84);
		topBar.drawRect(0, 0, VIEW_W, 64);
		topBar.endFill();
		topBar.lineStyle(2, 0x8A663E, 0.92);
		topBar.moveTo(0, 64);
		topBar.lineTo(VIEW_W, 64);

		titleTxt = new Text(assets.cnFont, root);
		titleTxt.text = "香霖堂商店";
		titleTxt.setPosition(24, 15);
		titleTxt.setScale(1.0);
		titleTxt.textColor = 0xFFE680;
		titleTxt.dropShadow = {dx: 2, dy: 2, color: 0x000000, alpha: 0.95};

		// Money panel (emerald coin badge + gold value)
		var moneyPanel = new Graphics(root);
		moneyPanel.beginFill(0x231912, 0.94);
		moneyPanel.lineStyle(2, 0xD9A84E, 0.95);
		moneyPanel.drawRoundedRect(216, 12, 200, 40, 6);
		moneyPanel.endFill();
		// Emerald diamond emblem
		moneyPanel.beginFill(0x38D46A, 1.0);
		moneyPanel.lineStyle(1, 0x165E2E, 1.0);
		moneyPanel.moveTo(238, 20);
		moneyPanel.lineTo(250, 32);
		moneyPanel.lineTo(238, 44);
		moneyPanel.lineTo(226, 32);
		moneyPanel.lineTo(238, 20);
		moneyPanel.endFill();

		moneyValTxt = new Text(assets.cnFont, root);
		moneyValTxt.setPosition(402, 19);
		moneyValTxt.setScale(0.84);
		moneyValTxt.textAlign = Right;
		moneyValTxt.textColor = 0xFFE87A;
		moneyValTxt.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.95};

		// Current slots summary pill
		var slotPill = new Graphics(root);
		slotPill.beginFill(0x201814, 0.86);
		slotPill.lineStyle(1, 0x6E553D, 0.9);
		slotPill.drawRoundedRect(430, 14, 290, 36, 5);
		slotPill.endFill();

		slotsSummaryTxt = new Text(assets.cnFont, root);
		slotsSummaryTxt.setPosition(575, 22);
		slotsSummaryTxt.setScale(0.60);
		slotsSummaryTxt.textAlign = Center;
		slotsSummaryTxt.textColor = 0xE5DBC8;

		// Switch shopkeeper button (香霖堂 朱鹭子 <-> 村庄 疯狂村民)
		presetBtnBg = new ScaleGrid(assets.uiButton, 8, 8, root);
		presetBtnBg.setPosition(presetBtnRect.x, presetBtnRect.y);
		presetBtnBg.width = presetBtnRect.w;
		presetBtnBg.height = presetBtnRect.h;
		presetBtnTxt = new Text(assets.cnFont, root);
		presetBtnTxt.text = "切换店主";
		presetBtnTxt.setPosition(presetBtnRect.x + presetBtnRect.w * 0.5, presetBtnRect.y + 8);
		presetBtnTxt.setScale(0.68);
		presetBtnTxt.textAlign = Center;
		presetBtnTxt.textColor = 0xFFFFFF;
		presetBtnTxt.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.95};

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

		// Left-side shopkeeper mount
		shopkeeperMount = new Object(root);
		shopkeeperMount.setPosition(116, shopkeeperBaseY);

		// Authentic white MVZ2 SpeechBubble next to Tokiko/Villager's head
		bubbleRoot = new Object(root);
		bubbleRoot.setPosition(288, 178);
		bubbleRoot.visible = false;

		bubbleBm = new Bitmap(assets.talkBubble, bubbleRoot);
		bubbleBm.scaleX = -0.88; // Tail points down-left toward shopkeeper!
		bubbleBm.scaleY = 0.88;

		bubbleTxt = new Text(assets.cnFont, bubbleRoot);
		bubbleTxt.setPosition(-108, -66);
		bubbleTxt.setScale(0.60);
		bubbleTxt.lineSpacing = 4;
		bubbleTxt.textColor = 0x16110C;

		// Right-side wooden shelf container (9-slice form.png)
		var shelfForm = new ScaleGrid(assets.uiForm, 10, 10, root);
		shelfForm.setPosition(SHELF_X - 8, SHELF_Y - 8);
		shelfForm.width = SHELF_W + 16;
		shelfForm.height = SHELF_H + 16;

		var shelfWell = new Graphics(root);
		shelfWell.beginFill(0x221710, 0.82);
		shelfWell.lineStyle(2, 0x5B412A, 0.95);
		shelfWell.drawRect(SHELF_X, SHELF_Y, SHELF_W, SHELF_H);
		shelfWell.endFill();
		// Wooden horizontal shelf ledge between row 1 & row 2
		shelfWell.beginFill(0x523722, 0.95);
		shelfWell.drawRect(SHELF_X + 6, SHELF_Y + 196, SHELF_W - 12, 10);
		shelfWell.endFill();

		shelfContent = new Object(root);
		shelfContent.setPosition(SHELF_X, SHELF_Y);

		// Pagination controls
		prevBtnBg = new ScaleGrid(assets.uiButton, 8, 8, root);
		prevBtnBg.setPosition(prevBtnRect.x, prevBtnRect.y);
		prevBtnBg.width = prevBtnRect.w;
		prevBtnBg.height = prevBtnRect.h;
		var prevTxt = new Text(assets.cnFont, root);
		prevTxt.text = "上一页";
		prevTxt.setPosition(prevBtnRect.x + prevBtnRect.w * 0.5, prevBtnRect.y + 9);
		prevTxt.setScale(0.70);
		prevTxt.textAlign = Center;
		prevTxt.textColor = 0xFFFFFF;
		prevTxt.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.95};

		nextBtnBg = new ScaleGrid(assets.uiButton, 8, 8, root);
		nextBtnBg.setPosition(nextBtnRect.x, nextBtnRect.y);
		nextBtnBg.width = nextBtnRect.w;
		nextBtnBg.height = nextBtnRect.h;
		var nextTxt = new Text(assets.cnFont, root);
		nextTxt.text = "下一页";
		nextTxt.setPosition(nextBtnRect.x + nextBtnRect.w * 0.5, nextBtnRect.y + 9);
		nextTxt.setScale(0.70);
		nextTxt.textAlign = Center;
		nextTxt.textColor = 0xFFFFFF;
		nextTxt.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.95};

		pageNumTxt = new Text(assets.cnFont, root);
		pageNumTxt.setPosition(719, 542);
		pageNumTxt.setScale(0.78);
		pageNumTxt.textAlign = Center;
		pageNumTxt.textColor = 0xFFE680;
		pageNumTxt.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.95};

		// Purchase confirmation / Insufficient money modal
		modalRoot = new Object(root);
		modalRoot.visible = false;

		var dim = new Graphics(modalRoot);
		dim.beginFill(0x000000, 0.56);
		dim.drawRect(0, 0, VIEW_W, VIEW_H);
		dim.endFill();

		var mForm = new ScaleGrid(assets.uiForm, 10, 10, modalRoot);
		mForm.setPosition(262, 186);
		mForm.width = 500;
		mForm.height = 228;

		modalTitleTxt = new Text(assets.cnFont, modalRoot);
		modalTitleTxt.setPosition(512, 210);
		modalTitleTxt.setScale(0.92);
		modalTitleTxt.textAlign = Center;
		modalTitleTxt.textColor = 0xFFE680;
		modalTitleTxt.dropShadow = {dx: 2, dy: 2, color: 0x000000, alpha: 0.95};

		modalBodyTxt = new Text(assets.cnFont, modalRoot);
		modalBodyTxt.setPosition(512, 258);
		modalBodyTxt.setScale(0.68);
		modalBodyTxt.lineSpacing = 5;
		modalBodyTxt.textAlign = Center;
		modalBodyTxt.textColor = 0xF3ECE2;

		modalOkBg = new ScaleGrid(assets.uiButton, 8, 8, modalRoot);
		modalOkTxt = new Text(assets.cnFont, modalRoot);
		modalOkTxt.setScale(0.74);
		modalOkTxt.textAlign = Center;
		modalOkTxt.textColor = 0xAAFF99;
		modalOkTxt.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.95};

		modalCancelBg = new ScaleGrid(assets.uiButton, 8, 8, modalRoot);
		modalCancelTxt = new Text(assets.cnFont, modalRoot);
		modalCancelTxt.text = "取消";
		modalCancelTxt.setScale(0.74);
		modalCancelTxt.textAlign = Center;
		modalCancelTxt.textColor = 0xFFFFFF;
		modalCancelTxt.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.95};
	}

	public function open(?presetId:String):Void {
		isOpen = true;
		root.visible = true;
		modalState = None;
		modalRoot.visible = false;
		hoveredSlotIdx = -1;
		currentPage = 0;
		catalog.storeSave.syncStageMoneyBonus(save);

		var chosen = (presetId != null && presetId.length > 0) ? presetId : "kourindou";
		applyPreset(chosen);
		refreshMoneyAndSlots();
		rebuildShelf();
		showRandomChat(false);
	}

	public function close():Void {
		if (!isOpen) return;
		isOpen = false;
		root.visible = false;
		modalState = None;
		modalRoot.visible = false;
		if (onClose != null) onClose();
	}

	public function handleEscape():Bool {
		if (!isOpen) return false;
		if (modalState != None) {
			closeModal();
			audio.playSfx("tap");
			return true;
		}
		audio.playSfx("tap");
		close();
		return true;
	}

	public function getMoney():Int {
		if (onGetMoney != null) return onGetMoney();
		return catalog.storeSave.getMoney();
	}

	public function addMoney(amount:Int):Void {
		if (onAddMoney != null) {
			onAddMoney(amount);
		} else {
			catalog.storeSave.addMoney(amount);
		}
		refreshMoneyAndSlots();
	}

	public function getBlueprintSlots():Int return catalog.storeSave.getBlueprintSlotCount();
	public function getStarshardSlots():Int return catalog.storeSave.getStarshardSlotCount();
	public function getArtifactSlots():Int return catalog.storeSave.getArtifactSlotCount();
	public function hasStoreUnlock(flag:String):Bool return catalog.storeSave.hasUnlock(flag);

	function applyPreset(presetId:String):Void {
		activePresetId = presetId;
		var preset:Null<StorePresetData> = null;
		for (p in catalog.storePresets) {
			if (p.id == presetId) {
				preset = p;
				break;
			}
		}
		activeCharacterId = preset != null ? preset.character : (presetId == "village" ? "mvz2:crazy_villager" : "mvz2:tokiko");
		titleTxt.text = activeCharacterId == "mvz2:tokiko" ? "香霖堂商店" : "村庄商店";
		presetBtnTxt.text = activeCharacterId == "mvz2:tokiko" ? "切换：村民" : "切换：香霖堂";

		// Background
		bgLayer.removeChildren();
		var bgPath = activeCharacterId == "mvz2:tokiko" ? "sprites/store/background_kourindou.png" : "sprites/store/background_village.png";
		var bgTile = tryLoadDynTile(bgPath);
		if (bgTile != null) {
			var bm = new Bitmap(bgTile, bgLayer);
			var sc = Math.max(VIEW_W / Math.max(1.0, bgTile.width), VIEW_H / Math.max(1.0, bgTile.height));
			bm.setScale(sc);
			bm.setPosition((VIEW_W - bgTile.width * sc) * 0.5, (VIEW_H - bgTile.height * sc) * 0.5);
		} else {
			var g = new Graphics(bgLayer);
			var baseCol = activeCharacterId == "mvz2:tokiko" ? 0x35251A : 0x243026;
			g.beginFill(baseCol, 1.0);
			g.drawRect(0, 0, VIEW_W, VIEW_H);
			g.endFill();
			// Warm Kourindou wooden counter & lantern glow
			if (assets.mainmenuSprucePlanks != null) {
				for (r in 0...10) {
					for (c in 0...17) {
						var p = new Bitmap(assets.mainmenuSprucePlanks, bgLayer);
						p.setPosition(c * 64, r * 64);
						p.setScale(4.0);
						p.color.set(0.55, 0.44, 0.34, 1.0);
					}
				}
			}
			var counter = new Graphics(bgLayer);
			counter.beginFill(0x2D1C10, 0.92);
			counter.lineStyle(2, 0x8F6B43, 0.9);
			counter.drawRect(0, 470, VIEW_W, 130);
			counter.endFill();
		}

		// Shopkeeper Portrait (Tokiko or Crazy Villager)
		shopkeeperMount.removeChildren();
		shopkeeperObj = null;
		var cdef = assets.talkDb.characters.get(activeCharacterId);
		if (cdef != null) {
			shopkeeperObj = assets.buildCharacterPortrait(cdef, "mvz2:normal", shopkeeperMount);
			shopkeeperObj.scaleX = -1.0; // Left side faces right toward customer & shelf
			shopkeeperBounce = 1.0;
		}
	}

	function getCurrentStage(prod:StoreProductData):{stage:StoreProductStage, soldOut:Bool} {
		for (st in prod.stages) {
			var reqMet = true;
			for (rf in st.requiredFlags) {
				if (!isUnlockOwned(rf)) {
					reqMet = false;
					break;
				}
			}
			if (!reqMet) continue;
			if (st.unlocks.length > 0 && isUnlockOwned(st.unlocks)) continue;
			return {stage: st, soldOut: false};
		}
		var last = prod.stages.length > 0
			? prod.stages[prod.stages.length - 1]
			: {text: "", price: 0, unlocks: "", requiredFlags: []};
		var sold = last.unlocks.length > 0 && isUnlockOwned(last.unlocks);
		return {stage: last, soldOut: sold};
	}

	function isUnlockOwned(flag:String):Bool {
		if (flag == null || flag.length == 0) return false;
		if (catalog.storeSave.hasUnlock(flag)) return true;
		if (StringTools.startsWith(flag, "mvz2:contraption.")) {
			var cid = "mvz2:" + flag.substr("mvz2:contraption.".length);
			if (save.isContraptionUnlocked(cid)) return true;
		}
		return false;
	}

	function getTotalPages():Int {
		var pages = Math.ceil(catalog.storeProducts.length / PRODUCTS_PER_PAGE);
		return pages > 0 ? pages : 1;
	}

	function refreshMoneyAndSlots():Void {
		moneyValTxt.text = MetaCatalog.formatNumberCommas(getMoney());
		slotsSummaryTxt.text = '蓝图 ${getBlueprintSlots()}/10 · 碎片 ${getStarshardSlots()}/5 · 制品 ${getArtifactSlots()}/3';
	}

	function rebuildShelf():Void {
		shelfContent.removeChildren();
		slots.resize(0);

		var totalPages = getTotalPages();
		if (currentPage >= totalPages) currentPage = totalPages - 1;
		if (currentPage < 0) currentPage = 0;
		pageNumTxt.text = '${currentPage + 1} / $totalPages';

		var startIdx = currentPage * PRODUCTS_PER_PAGE;
		var endIdx = Std.int(Math.min(catalog.storeProducts.length, startIdx + PRODUCTS_PER_PAGE));
		var money = getMoney();

		var cardW = 130.0;
		var cardH = 178.0;
		var gapX = 10.0;
		var gapY = 22.0;
		var padX = 10.0;
		var padY = 12.0;
		var frameTile = tryLoadDynTile("sprites/ui/store/product_frame.png");

		for (i in startIdx...endIdx) {
			var prod = catalog.storeProducts[i];
			var rel = i - startIdx;
			var col = rel % PRODUCTS_PER_ROW;
			var row = Std.int(rel / PRODUCTS_PER_ROW);
			var cx = padX + col * (cardW + gapX);
			var cy = padY + row * (cardH + gapY);

			var stInfo = getCurrentStage(prod);
			var st = stInfo.stage;
			var soldOut = stInfo.soldOut;
			var canAfford = !soldOut && money >= st.price;

			var itemRoot = new Object(shelfContent);
			itemRoot.setPosition(cx, cy);

			if (frameTile != null) {
				var fg = new ScaleGrid(frameTile, 10, 10, itemRoot);
				fg.width = cardW;
				fg.height = cardH;
				if (soldOut) fg.color.set(0.65, 0.62, 0.60, 1.0);
			} else {
				var bg = new Graphics(itemRoot);
				bg.beginFill(soldOut ? 0x26201C : 0x3A291C, 0.96);
				bg.lineStyle(2, soldOut ? 0x554840 : 0xA67F4E, 0.95);
				bg.drawRoundedRect(0, 0, cardW, cardH, 6);
				bg.endFill();
				// Inner showcase plate
				bg.beginFill(0x1E150F, 0.72);
				bg.drawRoundedRect(10, 10, cardW - 20, 84, 4);
				bg.endFill();
			}

			// Product icon
			var icon = buildProductVisual(prod, itemRoot, 62.0);
			icon.setPosition(cardW * 0.5, 52);
			if (soldOut) tintTree(icon, 0.45, 0.45, 0.45);

			// Product name
			var nm = prod.name.length > 6 ? (prod.name.substr(0, 5) + "…") : prod.name;
			var nameTxt = new Text(assets.cnFont, itemRoot);
			nameTxt.text = nm;
			nameTxt.setPosition(cardW * 0.5, 100);
			nameTxt.setScale(0.60);
			nameTxt.textAlign = Center;
			nameTxt.textColor = soldOut ? 0x9C9288 : 0xFFF3D6;
			nameTxt.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.9};

			// Stage sub-label (e.g. "7 槽")
			if (!soldOut && st.text.length > 0) {
				var stTxt = new Text(assets.cnFont, itemRoot);
				stTxt.text = st.text;
				stTxt.setPosition(cardW * 0.5, 122);
				stTxt.setScale(0.56);
				stTxt.textAlign = Center;
				stTxt.textColor = 0x8FE6FF;
			}

			// Price tag or Sold Out ribbon
			var tagGfx = new Graphics(itemRoot);
			tagGfx.beginFill(soldOut ? 0x4A1B1B : (canAfford ? 0x1F4620 : 0x4A261E), 0.95);
			tagGfx.lineStyle(1, soldOut ? 0xB84444 : (canAfford ? 0x62C96B : 0xB8624A), 0.95);
			tagGfx.drawRoundedRect(10, cardH - 34, cardW - 20, 26, 4);
			tagGfx.endFill();

			var priceTxt = new Text(assets.cnFont, itemRoot);
			priceTxt.text = soldOut ? "已售空" : ('$' + MetaCatalog.formatNumberCommas(st.price));
			priceTxt.setPosition(cardW * 0.5, cardH - 30);
			priceTxt.setScale(0.64);
			priceTxt.textAlign = Center;
			priceTxt.textColor = soldOut ? 0xFF8A8A : (canAfford ? 0xFFE87A : 0xFFB0A0);
			priceTxt.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.9};

			var hl = new Graphics(itemRoot);
			slots.push({
				product: prod,
				stage: st,
				soldOut: soldOut,
				x: cx,
				y: cy,
				w: cardW,
				h: cardH,
				highlightGfx: hl
			});
		}
		redrawSlotHighlights();
	}

	function buildProductVisual(prod:StoreProductData, parent:Object, size:Float):Object {
		var box = new Object(parent);

		// Blueprint product -> mini MVZ2 blueprint card!
		if (prod.blueprintId.length > 0) {
			var card = new Bitmap(assets.uiCard, box);
			card.scaleX = (size * 0.78) / Math.max(1.0, assets.uiCard.width);
			card.scaleY = size / Math.max(1.0, assets.uiCard.height);
			card.setPosition(-size * 0.39, -size * 0.5);

			var shortBp = MetaCatalog.stripNamespace(prod.blueprintId);
			var bpTile = tryLoadDynTile('sprites/mobile_blueprint/$shortBp.png');
			if (bpTile == null) bpTile = tryLoadDynTile('sprites/entity/$shortBp.png');
			if (bpTile != null) {
				var ct = bpTile.clone();
				ct.setCenterRatio(0.5, 0.5);
				var bm = new Bitmap(ct, box);
				var sc = Math.min((size * 0.62) / Math.max(1.0, ct.width), (size * 0.62) / Math.max(1.0, ct.height));
				bm.setScale(sc);
				bm.y = -4;
			} else {
				var badgeTxt = new Text(assets.cnFont, box);
				badgeTxt.text = prod.name.substr(0, 1);
				badgeTxt.textAlign = Center;
				badgeTxt.setPosition(0, -14);
				badgeTxt.setScale(0.85);
				badgeTxt.textColor = 0x24160A;
			}
			return box;
		}

		// Try real sprite (sprites/products/*.png or sprites/artifacts/*.png)
		var shortId = MetaCatalog.stripNamespace(prod.id);
		var candidates:Array<String> = [];
		if (prod.sprite.length > 0) {
			var s = MetaCatalog.stripNamespace(prod.sprite);
			candidates.push('sprites/$s.png');
		}
		candidates.push('sprites/products/$shortId.png');
		candidates.push('sprites/artifacts/$shortId.png');

		for (path in candidates) {
			var t = tryLoadDynTile(path);
			if (t != null) {
				var ct = t.clone();
				ct.setCenterRatio(0.5, 0.5);
				var bm = new Bitmap(ct, box);
				var sc = Math.min(size / Math.max(1.0, ct.width), size / Math.max(1.0, ct.height));
				bm.setScale(sc);
				return box;
			}
		}

		// Crisp authentic vector/existing-asset fallback icons
		if (shortId == "blueprint_slot") {
			var c = new Bitmap(assets.uiCard, box);
			c.scaleX = 44.0 / Math.max(1.0, assets.uiCard.width);
			c.scaleY = 58.0 / Math.max(1.0, assets.uiCard.height);
			c.setPosition(-22, -29);
			var plus = new Text(assets.cnFont, box);
			plus.text = "+1";
			plus.textAlign = Center;
			plus.setPosition(0, -14);
			plus.setScale(0.9);
			plus.textColor = 0x1E6B24;
			return box;
		}
		if (shortId == "starshard_slot") {
			var st = new Bitmap(assets.starshardDefault, box);
			var sc = 48.0 / Math.max(1.0, Math.max(assets.starshardDefault.width, assets.starshardDefault.height));
			st.setScale(sc);
			return box;
		}
		if (shortId == "obsidian_first_aid" && assets.obsidianFrames.length > 0) {
			var ob = new Bitmap(assets.obsidianFrames[0], box);
			ob.setScale(0.75);
			ob.setPosition(0, 16);
			return box;
		}

		// Ornate artifact medallion fallback
		var g = new Graphics(box);
		g.beginFill(0x7A5727, 0.95);
		g.lineStyle(2, 0xFFE39A, 1.0);
		g.drawCircle(0, 0, size * 0.40);
		g.endFill();
		var txt = new Text(assets.cnFont, box);
		txt.text = prod.name.length > 0 ? prod.name.substr(0, 1) : "?";
		txt.textAlign = Center;
		txt.setPosition(0, -13);
		txt.setScale(0.88);
		txt.textColor = 0xFFF7E0;
		txt.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.9};
		return box;
	}

	function showTalk(msg:String):Void {
		if (msg == null || msg.length == 0) {
			bubbleRoot.visible = false;
			return;
		}
		bubbleRoot.visible = true;
		bubbleTxt.text = assets.wrapCnText(msg, 214.0, 0.60);
		shopkeeperBounce = 1.0;
	}

	function showRandomChat(playSfx:Bool):Void {
		var list = catalog.storeChats.get(activeCharacterId);
		if (list == null || list.length == 0) return;
		var ch = list[chatCursor % list.length];
		chatCursor++;
		showTalk(ch.text);
		chatFadeTimer = 5.5;
		chatTimer = 10.0;
		if (playSfx && ch.sound.length > 0) {
			if (assets.sounds.exists(ch.sound)) audio.playSfx(ch.sound);
			else audio.playSfx("talk");
		}
	}

	function openConfirmModal(prod:StoreProductData, st:StoreProductStage):Void {
		modalState = ConfirmBuy(prod, st);
		modalRoot.visible = true;
		modalTitleTxt.text = "购买物品";
		var stageSuffix = st.text.length > 0 ? ('（' + st.text + '）') : "";
		var priceStr = MetaCatalog.formatNumberCommas(st.price);
		modalBodyTxt.text = assets.wrapCnText('确定以 $priceStr 的价格买下「${prod.name}$stageSuffix」？', 430.0, 0.68);

		modalOkBg.setPosition(modalOkRect.x, modalOkRect.y);
		modalOkBg.width = modalOkRect.w;
		modalOkBg.height = modalOkRect.h;
		modalOkTxt.text = "确认购买";
		modalOkTxt.setPosition(modalOkRect.x + modalOkRect.w * 0.5, modalOkRect.y + 11);
		modalOkTxt.textColor = 0xAAFF99;

		modalCancelBg.visible = true;
		modalCancelTxt.visible = true;
		modalCancelBg.setPosition(modalCancelRect.x, modalCancelRect.y);
		modalCancelBg.width = modalCancelRect.w;
		modalCancelBg.height = modalCancelRect.h;
		modalCancelTxt.setPosition(modalCancelRect.x + modalCancelRect.w * 0.5, modalCancelRect.y + 11);
	}

	function openInsufficientModal(needed:Int):Void {
		modalState = InsufficientMoney(needed);
		modalRoot.visible = true;
		modalTitleTxt.text = "金钱不足";
		var needStr = MetaCatalog.formatNumberCommas(needed);
		modalBodyTxt.text = assets.wrapCnText('你没有足够的金钱（需要 $needStr）！\n通关冒险关卡或在战斗中拾取宝石可获得更多金钱。', 430.0, 0.68);

		modalOkBg.setPosition(modalSingleRect.x, modalSingleRect.y);
		modalOkBg.width = modalSingleRect.w;
		modalOkBg.height = modalSingleRect.h;
		modalOkTxt.text = "我知道了";
		modalOkTxt.setPosition(modalSingleRect.x + modalSingleRect.w * 0.5, modalSingleRect.y + 11);
		modalOkTxt.textColor = 0xFFFFFF;

		modalCancelBg.visible = false;
		modalCancelTxt.visible = false;
	}

	function closeModal():Void {
		modalState = None;
		modalRoot.visible = false;
	}

	function executePurchase(prod:StoreProductData, st:StoreProductStage):Void {
		if (getMoney() < st.price) {
			openInsufficientModal(st.price);
			audio.playSfx("buzzer");
			return;
		}
		addMoney(-st.price);
		if (st.unlocks.length > 0) {
			catalog.storeSave.addUnlock(st.unlocks, save);
		} else {
			catalog.storeSave.data.cakeCount++;
			catalog.storeSave.persist();
		}
		if (prod.blueprintId.length > 0) {
			save.unlockContraption(prod.blueprintId);
			save.save();
		}
		if (assets.sounds.exists("cash_register")) audio.playSfx("cash_register");
		else audio.playSfx("chime");

		if (onPurchase != null) onPurchase(st.unlocks.length > 0 ? st.unlocks : prod.id, st.price);

		closeModal();
		refreshMoneyAndSlots();
		rebuildShelf();
		showTalk(activeCharacterId == "mvz2:tokiko" ? '谢谢惠顾！「${prod.name}」已经帮你收好了！' : '成交！这笔买卖太划算了！');
		chatFadeTimer = 4.5;
		chatTimer = 9.0;
	}

	function redrawSlotHighlights():Void {
		for (i in 0...slots.length) {
			var sl = slots[i];
			sl.highlightGfx.clear();
			if (i == hoveredSlotIdx && !sl.soldOut) {
				sl.highlightGfx.lineStyle(3, 0xFFE678, 1.0);
				sl.highlightGfx.drawRoundedRect(1, 1, sl.w - 2, sl.h - 2, 6);
			}
		}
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

	public function handleClick(mx:Float, my:Float):Bool {
		if (!isOpen) return false;

		// 1. Active modal dialog intercepts all clicks
		switch (modalState) {
			case ConfirmBuy(prod, st):
				if (inRect(mx, my, modalOkRect)) {
					executePurchase(prod, st);
					return true;
				}
				if (inRect(mx, my, modalCancelRect)) {
					audio.playSfx("tap");
					closeModal();
					return true;
				}
				if (mx < 262 || mx > 762 || my < 186 || my > 414) {
					audio.playSfx("tap");
					closeModal();
				}
				return true;
			case InsufficientMoney(_):
				if (inRect(mx, my, modalSingleRect) || mx < 262 || mx > 762 || my < 186 || my > 414) {
					audio.playSfx("tap");
					closeModal();
				}
				return true;
			case None:
		}

		// 2. Header buttons
		if (inRect(mx, my, closeBtnRect)) {
			audio.playSfx("tap");
			close();
			return true;
		}
		if (inRect(mx, my, presetBtnRect)) {
			audio.playSfx("tap");
			applyPreset(activePresetId == "kourindou" ? "village" : "kourindou");
			showRandomChat(true);
			return true;
		}

		// 3. Pagination
		if (inRect(mx, my, prevBtnRect)) {
			var total = getTotalPages();
			if (total > 1) {
				currentPage = (currentPage - 1 + total) % total;
				audio.playSfx("paper");
				rebuildShelf();
			}
			return true;
		}
		if (inRect(mx, my, nextBtnRect)) {
			var total = getTotalPages();
			if (total > 1) {
				currentPage = (currentPage + 1) % total;
				audio.playSfx("paper");
				rebuildShelf();
			}
			return true;
		}

		// 4. Clicking shopkeeper triggers a fun random chat!
		if (mx >= 20 && mx <= 230 && my >= 210 && my <= 580) {
			showRandomChat(true);
			return true;
		}

		// 5. Product slots
		var lx = mx - SHELF_X;
		var ly = my - SHELF_Y;
		for (sl in slots) {
			if (lx >= sl.x && lx <= sl.x + sl.w && ly >= sl.y && ly <= sl.y + sl.h) {
				if (sl.soldOut) {
					audio.playSfx("buzzer");
					showTalk("这件商品已经卖光了哦！");
					chatFadeTimer = 3.5;
					return true;
				}
				if (getMoney() >= sl.stage.price) {
					audio.playSfx("pick");
					openConfirmModal(sl.product, sl.stage);
				} else {
					audio.playSfx("buzzer");
					openInsufficientModal(sl.stage.price);
				}
				return true;
			}
		}

		return true;
	}

	public function handleWheel(delta:Float, mx:Float, my:Float):Bool {
		if (!isOpen || modalState != None) return false;
		var total = getTotalPages();
		if (total <= 1) return true;
		if (delta > 0) {
			currentPage = (currentPage + 1) % total;
		} else if (delta < 0) {
			currentPage = (currentPage - 1 + total) % total;
		}
		audio.playSfx("paper");
		rebuildShelf();
		return true;
	}

	public function update(dt:Float, mx:Float, my:Float):Void {
		if (!isOpen) return;
		animTime += dt;

		if (shopkeeperBounce > 0) shopkeeperBounce = Math.max(0.0, shopkeeperBounce - dt * 5.0);
		if (shopkeeperObj != null) {
			var bob = Math.sin(shopkeeperBounce * Math.PI) * 8.0 + Math.sin(animTime * 2.0) * 2.0;
			shopkeeperMount.y = shopkeeperBaseY - bob;
		}

		// Modal hover states
		switch (modalState) {
			case ConfirmBuy(_, _):
				modalOkBg.tile = inRect(mx, my, modalOkRect) ? assets.uiButtonHighlight : assets.uiButton;
				modalCancelBg.tile = inRect(mx, my, modalCancelRect) ? assets.uiButtonHighlight : assets.uiButton;
				return;
			case InsufficientMoney(_):
				modalOkBg.tile = inRect(mx, my, modalSingleRect) ? assets.uiButtonHighlight : assets.uiButton;
				return;
			case None:
		}

		closeBtnBg.tile = inRect(mx, my, closeBtnRect) ? assets.uiButtonHighlight : assets.uiButton;
		presetBtnBg.tile = inRect(mx, my, presetBtnRect) ? assets.uiButtonHighlight : assets.uiButton;
		var multiPage = getTotalPages() > 1;
		prevBtnBg.tile = !multiPage ? assets.uiButtonDisabled : (inRect(mx, my, prevBtnRect) ? assets.uiButtonHighlight : assets.uiButton);
		nextBtnBg.tile = !multiPage ? assets.uiButtonDisabled : (inRect(mx, my, nextBtnRect) ? assets.uiButtonHighlight : assets.uiButton);

		// Product hover detection + sales pitch in Tokiko/Villager bubble
		var newHov = -1;
		var lx = mx - SHELF_X;
		var ly = my - SHELF_Y;
		for (i in 0...slots.length) {
			var sl = slots[i];
			if (lx >= sl.x && lx <= sl.x + sl.w && ly >= sl.y && ly <= sl.y + sl.h) {
				newHov = i;
				break;
			}
		}

		if (newHov != hoveredSlotIdx) {
			hoveredSlotIdx = newHov;
			redrawSlotHighlights();
			if (hoveredSlotIdx >= 0) {
				var prod = slots[hoveredSlotIdx].product;
				var pitch = prod.talks.get(activeCharacterId);
				if (pitch == null || pitch.length == 0) {
					for (v in prod.talks) {
						pitch = v;
						break;
					}
				}
				if (pitch != null && pitch.length > 0) {
					showTalk(pitch);
				}
			} else {
				chatFadeTimer = 2.0;
			}
		}

		// Idle chatter timer when not pointing at a product
		if (hoveredSlotIdx < 0) {
			chatTimer -= dt;
			if (chatTimer <= 0) {
				showRandomChat(true);
			}
			if (chatFadeTimer > 0) {
				chatFadeTimer -= dt;
				if (chatFadeTimer <= 0) bubbleRoot.visible = false;
			}
		}
	}

	static inline function inRect(mx:Float, my:Float, r:{x:Float, y:Float, w:Float, h:Float}):Bool {
		return mx >= r.x && mx <= r.x + r.w && my >= r.y && my <= r.y + r.h;
	}
}
