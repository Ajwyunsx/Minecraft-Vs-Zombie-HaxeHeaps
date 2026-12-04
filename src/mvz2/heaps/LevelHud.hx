package mvz2.heaps;

import h2d.Bitmap;
import h2d.Graphics;
import h2d.Mask;
import h2d.Object;
import h2d.ScaleGrid;
import h2d.Text;
import h2d.Tile;
import hxd.res.DefaultFont;
import mvz2.heaps.AssetBank.ProgressBarTiles;
import mvz2.vanilla.VanillaIDs;
import pvzengine.level.Conveyor;
import pvzengine.level.LevelEngine;

typedef CardSlotUI = {
	index:Int,
	id:String,
	x:Float,
	y:Float,
	w:Float,
	h:Float,
	root:Object,
	cardBg:Bitmap,
	iconObj:Object,
	costTxt:Text,
	keyTxt:Text,
	disableGfx:Graphics,
	curtainMask:Mask,
	curtainBm:Bitmap,
	flashBm:Bitmap,
	lockGfx:Graphics,
	lockBm:Null<Bitmap>,
	lockTxt:Text,
	selectGfx:Graphics,
	prevCdRatio:Float,
	flashTimer:Float,
	lastDisableMode:Int,
	lastSelected:Bool,
	lastLocked:Bool,
	lastLockSec:Int
};

typedef UiBtn = {
	id:String,
	x:Float,
	y:Float,
	w:Float,
	h:Float,
	bg:ScaleGrid,
	txt:Null<Text>,
	icon:Null<Bitmap>
};

/**
 * 1:1 MVZ2 Standalone PC Level HUD across ALL 7 Chapters + Prologue:
 *   - Dynamic 6..10 Blueprint slot tray (standard, upgrade & command-block frames + BlueprintLock chains)
 *   - Pickaxe [Q] & Trigger Contraption [T] toggle buttons + cursor badge (`engine.isTriggerMode`)
 *   - Bottom-left Chapter Starshard slot (3..5 pips, area-themed icon via `assets.getStarshardTile`)
 *   - Money wallet emerald counter (`engine.money`), Difficulty badge (`engine.difficulty`), Curse badge (`engine.activeCurses`)
 *   - Bottom-right ProgressBar supporting stage waves, Endless Flag counter (`engine.endlessFlags`),
 *     and ALL 9 Boss HP bar themes (`metas/progressbars.xml`: frankenstein, nightmare/slenderman, seija, wither,
 *     the_giant, red_dragon, locked_chest, kraken) with exact padding, foreground frames, & fill direction!
 */
class LevelHud {
	final engine:LevelEngine;
	final assets:AssetBank;
	final root:Object;

	// Clean public callbacks for Main.hx / Wave 2 integration
	public var onToggleTriggerMode:Null<Bool->Void> = null;
	public var onOpenPause:Null<Void->Void> = null;

	// Top bar (EnergyPanel + dynamic 6..10 BlueprintArray + PickaxeSlot + TriggerSlot)
	public static inline final MAX_CARD_SLOTS:Int = 10;
	var topBarBg:ScaleGrid;
	var slotTrayGfx:Graphics;
	static inline final BELT_X = 10;
	static inline final CARD_WIDTH = 48;
	var beltMask:Mask;
	var belt:Object;
	var energySlot:Bitmap;
	var gearBm:Bitmap;
	var energyTxt:Text;
	final cardSlots:Array<CardSlotUI> = [];
	final topButtons:Array<UiBtn> = [];

	// Pickaxe button rect (docked cleanly right of blueprint tray)
	public var pickaxeX:Float = 492;
	public var pickaxeY:Float = 12;
	public var pickaxeW:Float = 64;
	public var pickaxeH:Float = 64;
	var pickaxeSlotBm:Bitmap;
	var pickaxeGfx:Graphics;
	var pickaxeBm:Bitmap;
	var pickaxeKeyTxt:Text;

	// Trigger Contraption HUD button [T] (docked cleanly right of Pickaxe)
	public var triggerX:Float = 562;
	public var triggerY:Float = 12;
	public var triggerW:Float = 64;
	public var triggerH:Float = 64;
	var triggerRoot:Object;
	var triggerSlotBm:Bitmap;
	var triggerGearBm:Bitmap;
	var triggerGfx:Graphics;
	var triggerKeyTxt:Text;

	// Starshard slot (bottom-left: starshard_slot.png + 3..5 starshard_point pips + area Starshard icon)
	public final starX:Float = 12;
	public final starY:Float = 526;
	public final starW:Float = 226;
	public final starH:Float = 64;
	var starSlotBm:Bitmap;
	var starGfx:Graphics;
	var starIconBm:Bitmap;
	final starPips:Array<Bitmap> = [];
	var starTxt:Text;

	// Money emerald wallet panel (bottom-left right of Starshard slot)
	var moneyRoot:Object;
	var moneyBg:Graphics;
	var moneyWalletBm:Null<Bitmap> = null;
	var moneyTxt:Text;
	var lastMoney:Int = -1;
	var moneyFlashTimer:Float = 0.0;

	// Top-right Difficulty & Curse status strip (below top-right tool buttons)
	var metaBadgeRoot:Object;
	var diffBg:Graphics;
	var diffTxt:Text;
	var curseRoot:Object;
	var curseBg:Graphics;
	var curseIconBm:Null<Bitmap> = null;
	var curseTxt:Text;
	var lastDiffKey:String = "";
	var lastCurseCount:Int = -1;

	// Bottom-right 1:1 ProgressBar (Stage waves + Endless Flag OR all 9 Boss HP bar themes!)
	var progRoot:Object;
	var progBackBm:Bitmap;
	var progFillGrid:ScaleGrid;
	var progHeadBm:Bitmap;
	var progFlagObj:Object;
	var progFlagRaise:Float = 0.0;
	var progWaveTxt:Text;
	var bossFillMask:Mask;
	var bossFillBm:Bitmap;
	var bossForeBm:Bitmap;
	var progBossTxt:Text;
	var activeBossBarTheme:String = "";

	// Cached optional Wave 2 UI sprites
	var lockIconTile:Null<Tile> = null;
	var upgradeCardTile:Null<Tile> = null;
	var commandCardTile:Null<Tile> = null;
	var targetCursorTile:Null<Tile> = null;

	// Hover tooltip
	var tooltipObj:Object;
	var tooltipBg:Graphics;
	var tooltipTxt:Text;

	// Art Banners & Text Banner
	var artBannerBm:Bitmap;
	var artBannerTimer:Float = 0.0;
	var artBannerDuration:Float = 1.0;

	var textBannerBg:Graphics;
	var textBannerTxt:Text;
	var textBannerTimer:Float = 0.0;

	// ReadySetBuild sequence
	var rsbBm:Bitmap;
	var rsbTime:Float = -1.0;
	var rsbOnComplete:Null<Void->Void> = null;

	// Mouse-following HeldItem preview
	var heldRoot:Object;
	var heldObj:Null<Object> = null;
	var heldKey:String = "";

	// Pause / Menu Dialog
	public var pauseDialogOpen:Bool = false;
	var pauseOverlay:Object;
	final pauseButtons:Array<UiBtn> = [];

	// Legacy top boss overlay (kept hidden cleanly)
	var bossBarRoot:Object;
	var bossBarGfx:Graphics;
	var bossBarTxt:Text;

	var visibleSlotsLayout:Int = 8;

	// Dirty caches eliminating 30+ Graphics.clear() & redundant Text rebuilds every frame
	var lastEnergyVal:Int = -999999;
	var lastNightBtnState:Int = -1;
	var lastAutoBtnState:Int = -1;
	var lastDigBorder:Bool = false;
	var lastTriggerBorder:Bool = false;
	var lastStarBorder:Bool = false;
	var lastTooltipText:String = "";
	var lastTextBannerDrawn:Bool = false;
	var lastWaveText:String = "";
	var lastBossText:String = "";

	public function new(engine:LevelEngine, assets:AssetBank, parent:Object) {
		this.engine = engine;
		this.assets = assets;
		this.root = new Object(parent);

		var font = DefaultFont.get();

		// Pre-fetch Wave 2 HUD sprites lazily (null-safe fallbacks)
		lockIconTile = assets.getSpriteTile("icons/blueprint_lock.png");
		upgradeCardTile = assets.getSpriteTile("ui/level/card_upgrade.png");
		commandCardTile = assets.getSpriteTile("ui/level/card_command_block.png");
		targetCursorTile = assets.getSpriteTile("ui/level/target.png");
		if (targetCursorTile != null) {
			targetCursorTile = targetCursorTile.clone();
			targetCursorTile.setCenterRatio(0.5, 0.5);
		}

		// 1. Top Standalone HUD frame
		topBarBg = new ScaleGrid(assets.uiForm, 8, 8, root);
		topBarBg.setPosition(6, 4);
		topBarBg.width = 630;
		topBarBg.height = 82;

		slotTrayGfx = new Graphics(root);

		beltMask = new Mask(Conveyor.SLOTS * CARD_WIDTH, 72, root);
		beltMask.setPosition(BELT_X, 9);
		belt = new Object(beltMask);
		var part = assets.conveyorBelt;
		for (i in 0...Math.ceil(beltMask.width / part.width) + 1) new Bitmap(part, belt).x = i * part.width;
		beltMask.visible = false;

		energySlot = new Bitmap(assets.energySlot, root);
		energySlot.setPosition(13, 9);

		gearBm = new Bitmap(assets.energyGear, root);
		gearBm.setPosition(37, 33);
		gearBm.setScale(0.75);

		energyTxt = new Text(font, root);
		energyTxt.x = 37;
		energyTxt.y = 63;
		energyTxt.setScale(1.15);
		energyTxt.textColor = 0x1A1210;
		energyTxt.textAlign = Center;

		// PickaxeSlotStandalone [Q]
		pickaxeSlotBm = new Bitmap(assets.pickaxeSlot, root);
		pickaxeBm = new Bitmap(assets.pickaxe, root);
		pickaxeBm.setScale(0.72);
		pickaxeGfx = new Graphics(root);
		pickaxeKeyTxt = new Text(font, root);
		pickaxeKeyTxt.text = "[Q]";
		pickaxeKeyTxt.textColor = 0xFFE680;
		pickaxeKeyTxt.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.9};

		// Trigger Contraption Slot [T]
		triggerRoot = new Object(root);
		var trigSlotTile = assets.getSpriteTile("ui/level/mobile/trigger_gear_slot.png");
		triggerSlotBm = new Bitmap(trigSlotTile != null ? trigSlotTile : assets.pickaxeSlot, triggerRoot);
		if (trigSlotTile != null) {
			triggerSlotBm.scaleX = triggerW / Math.max(1.0, trigSlotTile.width);
			triggerSlotBm.scaleY = triggerH / Math.max(1.0, trigSlotTile.height);
		}
		var trigGearTile = assets.getSpriteTile("ui/level/mobile/trigger_gear.png");
		if (trigGearTile != null) {
			trigGearTile = trigGearTile.clone();
			trigGearTile.setCenterRatio(0.5, 0.5);
		}
		triggerGearBm = new Bitmap(trigGearTile != null ? trigGearTile : assets.energyGear, triggerRoot);
		triggerGearBm.setPosition(triggerW * 0.5, triggerH * 0.5);
		var tgBase = trigGearTile != null ? trigGearTile : assets.energyGear;
		var tgScale = 40.0 / Math.max(1.0, Math.max(tgBase.width, tgBase.height));
		triggerGearBm.setScale(tgScale);

		triggerGfx = new Graphics(triggerRoot);
		triggerKeyTxt = new Text(font, triggerRoot);
		triggerKeyTxt.text = "[T]";
		triggerKeyTxt.setPosition(4, 48);
		triggerKeyTxt.textColor = 0xFFE680;
		triggerKeyTxt.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.9};

		layoutTopBar(8);

		// 2. Top-Right Standalone Control Buttons
		addTopButton("speed", 734, 8, 44, 38, null, assets.uiSpeedUp);
		addTopButton("light", 784, 8, 76, 38, "DAY", null);
		addTopButton("auto", 866, 8, 72, 38, "AUTO", null);
		addTopButton("menu", 944, 8, 72, 38, "MENU", null);

		// 2b. Difficulty & Active Curse indicator strip (below top-right buttons)
		metaBadgeRoot = new Object(root);
		diffBg = new Graphics(metaBadgeRoot);
		diffTxt = new Text(assets.cnFont, metaBadgeRoot);
		diffTxt.setScale(0.55);
		diffTxt.textAlign = Center;
		diffTxt.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.95};

		curseRoot = new Object(metaBadgeRoot);
		curseBg = new Graphics(curseRoot);
		var curseTile = assets.getSpriteTile("ui/level/curse.png");
		if (curseTile != null) {
			curseIconBm = new Bitmap(curseTile, curseRoot);
			var cs = 20.0 / Math.max(1.0, Math.max(curseTile.width, curseTile.height));
			curseIconBm.setScale(cs);
			curseIconBm.setPosition(5, 3);
		}
		curseTxt = new Text(font, curseRoot);
		curseTxt.setPosition(28, 6);
		curseTxt.textColor = 0xFF7788;
		curseTxt.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.95};
		curseRoot.visible = false;

		// 3. Bottom-Left StarshardSlot (supports 3..5 pips + all 8 area starshard styles!)
		starSlotBm = new Bitmap(assets.starshardSlot, root);
		starSlotBm.setPosition(starX, starY);
		starSlotBm.setScale(2.0);

		starIconBm = new Bitmap(assets.starshardIcon, root);
		starIconBm.setPosition(starX + 32, starY + 32);
		var siScale = 44.0 / Math.max(1.0, Math.max(assets.starshardIcon.width, assets.starshardIcon.height));
		starIconBm.setScale(siScale);

		for (i in 0...5) {
			var pip = new Bitmap(assets.starshardPointOff, root);
			pip.setPosition(starX + 86 + i * 32, starY + 32);
			pip.setScale(2.0);
			pip.visible = i < 3;
			starPips.push(pip);
		}
		starGfx = new Graphics(root);

		var starKeyBg = new Graphics(root);
		starKeyBg.beginFill(0x1A1A1A, 0.9);
		starKeyBg.lineStyle(1, 0xFFFFFF, 0.9);
		starKeyBg.drawRect(starX + 2, starY + 2, 18, 16);
		starKeyBg.endFill();

		starTxt = new Text(font, root);
		starTxt.text = "E";
		starTxt.x = starX + 11;
		starTxt.y = starY + 3;
		starTxt.textAlign = Center;
		starTxt.textColor = 0xFFFFFF;
		starTxt.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.95};

		// 3b. Bottom-Left Money Emerald Wallet counter
		moneyRoot = new Object(root);
		moneyRoot.setPosition(248, 550);
		moneyBg = new Graphics(moneyRoot);
		moneyBg.beginFill(0x14100E, 0.84);
		moneyBg.lineStyle(1.5, 0x6A5844, 0.92);
		moneyBg.drawRoundedRect(0, 0, 128, 34, 5);
		moneyBg.endFill();
		var walletTile = assets.getSpriteTile("ui/level/wallet.png");
		if (walletTile != null) {
			moneyWalletBm = new Bitmap(walletTile, moneyRoot);
			var ws = 26.0 / Math.max(1.0, Math.max(walletTile.width, walletTile.height));
			moneyWalletBm.setScale(ws);
			moneyWalletBm.setPosition(6, (34 - walletTile.height * ws) * 0.5);
		}
		moneyTxt = new Text(font, moneyRoot);
		moneyTxt.setPosition(38, 9);
		moneyTxt.setScale(1.15);
		moneyTxt.textColor = 0x66FF99;
		moneyTxt.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.95};
		moneyRoot.visible = false;

		// 4. Bottom-Right ProgressBar (Stage waves + Endless Flag OR all 9 Boss HP bar themes!)
		progRoot = new Object(root);
		progRoot.setPosition(764, 544);

		progBackBm = new Bitmap(assets.uiProgressBack, progRoot);
		progBackBm.setScale(2.0);

		progFillGrid = new ScaleGrid(assets.uiProgressBar, 1, 1, progRoot);
		progFillGrid.setPosition(234, 14);
		progFillGrid.height = 6;
		progFillGrid.setScale(2.0);
		progFillGrid.visible = false;

		bossFillMask = new Mask(220, 16, progRoot);
		bossFillMask.setPosition(14, 16);
		bossFillBm = new Bitmap(assets.uiFrankensteinBarFill != null ? assets.uiFrankensteinBarFill : assets.uiProgressBar, bossFillMask);
		bossFillBm.setScale(2.0);
		bossFillMask.visible = false;

		bossForeBm = new Bitmap(assets.uiProgressBack, progRoot);
		bossForeBm.setScale(2.0);
		bossForeBm.visible = false;

		progFlagObj = new Object(progRoot);
		progFlagObj.setPosition(18, 14);
		var pole = new Bitmap(assets.uiProgressFlagPole, progFlagObj);
		pole.setPosition(-2, -26);
		pole.scaleX = 2.0;
		pole.scaleY = 26.0;
		var banner = new Bitmap(assets.uiProgressBanner, progFlagObj);
		banner.setPosition(-8, -4);
		banner.setScale(2.0);

		progHeadBm = new Bitmap(assets.uiProgressIcon, progRoot);
		progHeadBm.setPosition(234, 20);
		progHeadBm.setScale(2.0);

		progWaveTxt = new Text(assets.cnFont, progRoot);
		progWaveTxt.x = 124;
		progWaveTxt.y = -22;
		progWaveTxt.setScale(0.60);
		progWaveTxt.textAlign = Center;
		progWaveTxt.textColor = 0xFFFFFF;
		progWaveTxt.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.95};

		progBossTxt = new Text(assets.cnFont, progRoot);
		progBossTxt.x = 124;
		progBossTxt.y = -24;
		progBossTxt.setScale(0.68);
		progBossTxt.textAlign = Center;
		progBossTxt.textColor = 0xFFE680;
		progBossTxt.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.95};
		progBossTxt.visible = false;

		// 5. Card hover tooltip
		tooltipObj = new Object(root);
		tooltipBg = new Graphics(tooltipObj);
		tooltipTxt = new Text(assets.cnFont, tooltipObj);
		tooltipTxt.setPosition(8, 5);
		tooltipTxt.setScale(0.58);
		tooltipTxt.textColor = 0xFFF5D0;
		tooltipObj.visible = false;

		// 6. Art Banner & ReadySetBuild
		artBannerBm = new Bitmap(assets.uiHugeWave, root);
		artBannerBm.setPosition(LevelRenderer.VIEW_WIDTH * 0.5, 468);
		artBannerBm.visible = false;

		rsbBm = new Bitmap(assets.uiReadySetBuild.length > 0 ? assets.uiReadySetBuild[0] : assets.uiFinalWave, root);
		rsbBm.setPosition(LevelRenderer.VIEW_WIDTH * 0.5, 290);
		rsbBm.visible = false;

		textBannerBg = new Graphics(root);
		textBannerTxt = new Text(font, root);
		textBannerTxt.x = LevelRenderer.VIEW_WIDTH * 0.5;
		textBannerTxt.y = 466;
		textBannerTxt.textAlign = Center;
		textBannerTxt.textColor = 0xFFDD55;
		textBannerTxt.dropShadow = {dx: 2, dy: 2, color: 0x000000, alpha: 0.95};
		textBannerBg.visible = false;
		textBannerTxt.visible = false;

		// 7. Mouse-following HeldItem layer
		heldRoot = new Object(root);

		// 8. Legacy Boss bar root + Pause Dialog
		bossBarRoot = new Object(root);
		bossBarRoot.visible = false;
		bossBarGfx = new Graphics(bossBarRoot);
		bossBarTxt = new Text(assets.cnFont, bossBarRoot);
		bossBarTxt.setPosition(LevelRenderer.VIEW_WIDTH * 0.5, 90);
		bossBarTxt.setScale(0.72);
		bossBarTxt.textAlign = Center;
		bossBarTxt.textColor = 0xFFE680;
		bossBarTxt.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.95};

		buildPauseDialog();
		rebuildSeedCards();
	}

	function layoutTopBar(slotCount:Int):Void {
		var slots = slotCount > 8 ? 10 : 8;
		visibleSlotsLayout = slots;
		var compact = slots > 8;
		var cardW = compact ? 44.0 : 48.0;
		var gap = compact ? 3.0 : 4.0;
		var startX = compact ? 68.0 : 70.0;
		var trayW = slots * (cardW + gap) + 4.0;

		slotTrayGfx.clear();
		slotTrayGfx.beginFill(0x1E1916, 0.72);
		slotTrayGfx.lineStyle(1, 0x0E0B0A, 0.9);
		slotTrayGfx.drawRect(66, 7, trayW, 76);
		slotTrayGfx.endFill();
		for (si in 0...slots) {
			var sx = startX + si * (cardW + gap);
			slotTrayGfx.beginFill(0x0D0A09, 0.52);
			slotTrayGfx.lineStyle(1, 0x4A3E36, 0.45);
			slotTrayGfx.drawRect(sx + 2, 11, cardW - 4, 68);
			slotTrayGfx.endFill();
		}

		pickaxeX = Math.max(492.0, 66.0 + trayW + 6.0);
		pickaxeY = 12.0;
		pickaxeSlotBm.setPosition(pickaxeX, pickaxeY);
		pickaxeBm.setPosition(pickaxeX + pickaxeW * 0.5, pickaxeY + pickaxeH * 0.5);
		pickaxeKeyTxt.setPosition(pickaxeX + 4, pickaxeY + 48);

		triggerX = pickaxeX + pickaxeW + 6.0;
		triggerY = 12.0;
		triggerRoot.setPosition(triggerX, triggerY);

		topBarBg.width = (triggerX + triggerW + 8.0) - 6.0;
	}

	function addTopButton(id:String, x:Float, y:Float, w:Float, h:Float, ?label:String, ?iconTile:Tile):Void {
		var bg = new ScaleGrid(assets.uiButton, 8, 8, root);
		bg.setPosition(x, y);
		bg.width = w;
		bg.height = h;
		var txt:Null<Text> = null;
		if (label != null) {
			txt = new Text(DefaultFont.get(), root);
			txt.text = label;
			txt.x = x + w * 0.5;
			txt.y = y + (h - 14) * 0.5;
			txt.textAlign = Center;
			txt.textColor = 0xFFFFFF;
			txt.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.95};
		}
		var icon:Null<Bitmap> = null;
		if (iconTile != null) {
			icon = new Bitmap(iconTile, root);
			icon.setPosition(x + w * 0.5, y + h * 0.5);
			icon.setScale(1.8);
		}
		topButtons.push({id: id, x: x, y: y, w: w, h: h, bg: bg, txt: txt, icon: icon});
	}

	function buildPauseDialog():Void {
		pauseOverlay = new Object(root);
		pauseOverlay.visible = false;

		var dim = new Graphics(pauseOverlay);
		dim.beginFill(0x000000, 0.58);
		dim.drawRect(0, 0, LevelRenderer.VIEW_WIDTH, LevelRenderer.VIEW_HEIGHT);
		dim.endFill();

		var pw = 432.0;
		var ph = 466.0;
		var px = (LevelRenderer.VIEW_WIDTH - pw) * 0.5;
		var py = (LevelRenderer.VIEW_HEIGHT - ph) * 0.5;

		var form = new ScaleGrid(assets.uiForm, 10, 10, pauseOverlay);
		form.setPosition(px, py);
		form.width = pw;
		form.height = ph;

		var font = DefaultFont.get();
		var title = new Text(font, pauseOverlay);
		title.text = "GAME PAUSED";
		title.x = px + pw * 0.5;
		title.y = py + 16;
		title.setScale(1.6);
		title.textAlign = Center;
		title.textColor = 0xFFDD66;
		title.dropShadow = {dx: 2, dy: 2, color: 0x000000, alpha: 0.95};

		var pImg = new Bitmap(assets.uiPauseImage, pauseOverlay);
		pImg.setPosition(px + 96, py + 190);
		pImg.setScale(0.75);

		var btnSpecs = [
			{id: "resume", label: "RESUME"},
			{id: "restart", label: "RESTART"},
			{id: "chooser", label: "CHOOSE CARDS"},
			{id: "mainmenu", label: "MAIN MENU"},
			{id: "sound", label: "SOUND: ON"},
			{id: "light", label: "LIGHT: DAY"}
		];
		var bx = px + 186;
		var bw = 216.0;
		var bh = 40.0;
		for (i in 0...btnSpecs.length) {
			var by = py + 62 + i * 52;
			var bg = new ScaleGrid(assets.uiButton, 8, 8, pauseOverlay);
			bg.setPosition(bx, by);
			bg.width = bw;
			bg.height = bh;

			var txt = new Text(font, pauseOverlay);
			txt.text = btnSpecs[i].label;
			txt.x = bx + bw * 0.5;
			txt.y = by + 12;
			txt.setScale(1.15);
			txt.textAlign = Center;
			txt.textColor = 0xFFFFFF;
			txt.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.95};

			pauseButtons.push({id: btnSpecs[i].id, x: bx, y: by, w: bw, h: bh, bg: bg, txt: txt, icon: null});
		}

		var hint = new Text(font, pauseOverlay);
		hint.text = "Hotkeys: [1-0] Cards [Q] Dig [T] Trigger [E] Evoke [L] Light [F] 2x";
		hint.x = px + pw * 0.5;
		hint.y = py + ph - 24;
		hint.textAlign = Center;
		hint.textColor = 0xCCCCCC;
	}

	function buildCardPreview(id:String, parent:Object, targetSize:Float = 36.0):Object {
		if (VanillaIDs.CH1_CONTRAPTIONS.indexOf(id) >= 0) {
			return assets.buildContraptionPreview(id, parent, targetSize);
		}
		var container = new Object(parent);
		var vis = assets.getEntityVisual(id);
		var tile:Null<Tile> = null;
		if (vis != null && vis.sprite != null && vis.sprite.length > 0) {
			tile = assets.getSpriteSlice(vis.sprite, vis.slice);
		}
		if (tile != null) {
			var centered = tile.clone();
			centered.setCenterRatio(0.5, 0.5);
			var bm = new Bitmap(centered, container);
			var maxDim = Math.max(1.0, Math.max(centered.width, centered.height));
			bm.setScale(targetSize / maxDim);
			return container;
		}
		return assets.buildContraptionPreview(id, parent, targetSize);
	}

	/** Rebuilds the BlueprintStandalone card row (supports up to 10 slots, upgrade frames, & BlueprintLock overlays). */
	public function rebuildSeedCards(?previewIds:Array<String>):Void {
		var conveying = engine.conveyor != null;
		beltMask.visible = conveying;
		slotTrayGfx.visible = energySlot.visible = gearBm.visible = energyTxt.visible = !conveying;
		for (c in cardSlots) c.root.remove();
		cardSlots.resize(0);

		var ids:Array<String> = [];
		if (!conveying && previewIds != null) {
			for (id in previewIds) ids.push(id);
		} else {
			for (sp in engine.seedPacks) ids.push(sp.entityDef.id.full);
		}

		if (!conveying) {
			layoutTopBar(ids.length);
		}

		var font = DefaultFont.get();
		var compact = !conveying && visibleSlotsLayout > 8;
		var startX = compact ? 68.0 : 70.0;
		var cardW = compact ? 44.0 : 48.0;
		var cardH = 72.0;
		var gap = compact ? 3.0 : 4.0;
		var maxCount = Std.int(Math.min(conveying ? Conveyor.SLOTS : MAX_CARD_SLOTS, ids.length));

		for (i in 0...maxCount) {
			var id = ids[i];
			var def = engine.getEntityDefinition(id);
			var cost = (i < engine.seedPacks.length && previewIds == null)
				? engine.seedPacks[i].getCost()
				: (def != null ? def.getCost() : 50);
			var cx = startX + i * (cardW + gap);
			var cy = 9.0;

			var cRoot = new Object(conveying ? beltMask : root);
			if (conveying) cx = BELT_X + engine.seedPacks[i].position * CARD_WIDTH;
			cRoot.setPosition(conveying ? cx - BELT_X : cx, conveying ? 0 : cy);

			// 1. Card frame (standard, Upgrade violet-gold frame, or Command Block frame)
			var isUpgrade = VanillaIDs.STORE_UPGRADE_CONTRAPTIONS.indexOf(id) >= 0
				|| (def != null && def.properties.getID("mvz2:upgradeFrom") != null);
			var frameTile = if (id == VanillaIDs.COMMAND_BLOCK && commandCardTile != null) commandCardTile
				else if (isUpgrade && upgradeCardTile != null) upgradeCardTile
				else assets.uiCard;
			var cardBg = new Bitmap(frameTile, cRoot);
			cardBg.scaleX = cardW / Math.max(1.0, frameTile.width);
			cardBg.scaleY = cardH / Math.max(1.0, frameTile.height);

			// 2. Contraption preview centered cleanly inside card frame
			var iconObj = buildCardPreview(id, cRoot, compact ? 34.0 : 38.0);
			iconObj.setPosition(cardW * 0.5, 36);

			// 3. Cost text
			var costTxt = new Text(font, cRoot);
			costTxt.text = conveying ? "" : Std.string(cost);
			costTxt.x = cardW * 0.5;
			costTxt.y = cardH - 13;
			costTxt.textAlign = Center;
			costTxt.textColor = 0x1A1A1A;

			// 4. Unaffordable overlay
			var disableGfx = new Graphics(cRoot);

			// 5. Cooldown curtain mask
			var curtainMask = new Mask(Std.int(cardW), Std.int(cardH), cRoot);
			var curtainBm = new Bitmap(assets.uiCardCurtain, curtainMask);
			curtainBm.scaleX = cardW / Math.max(1.0, assets.uiCardCurtain.width);
			curtainBm.scaleY = cardH / Math.max(1.0, assets.uiCardCurtain.height);
			curtainBm.alpha = 0.72;
			curtainMask.visible = false;

			// 6. Recharge flash
			var flashBm = new Bitmap(assets.uiCardRechargeFlash, cRoot);
			flashBm.scaleX = cardW / Math.max(1.0, assets.uiCardRechargeFlash.width);
			flashBm.scaleY = cardH / Math.max(1.0, assets.uiCardRechargeFlash.height);
			flashBm.blendMode = Add;
			flashBm.visible = false;

			// 7. BlueprintLock chain + padlock + countdown overlay (Palace & LockedChest Boss!)
			var lockGfx = new Graphics(cRoot);
			var lockBm:Null<Bitmap> = null;
			if (lockIconTile != null) {
				var lc = lockIconTile.clone();
				lc.setCenterRatio(0.5, 0.5);
				lockBm = new Bitmap(lc, cRoot);
				lockBm.setPosition(cardW * 0.5, cardH * 0.44);
				var ls = 28.0 / Math.max(1.0, Math.max(lc.width, lc.height));
				lockBm.setScale(ls);
				lockBm.visible = false;
			}
			var lockTxt = new Text(font, cRoot);
			lockTxt.x = cardW * 0.5;
			lockTxt.y = cardH - 25;
			lockTxt.textAlign = Center;
			lockTxt.textColor = 0xFFDD66;
			lockTxt.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.95};
			lockTxt.visible = false;

			// 8. Selection border + hotkey badge (1..9, 0)
			var selectGfx = new Graphics(cRoot);
			var keyTxt = new Text(font, cRoot);
			keyTxt.text = i == 9 ? "0" : '${i + 1}';
			keyTxt.x = 3;
			keyTxt.y = 2;
			keyTxt.setScale(0.85);
			keyTxt.textColor = 0xFFE680;
			keyTxt.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.95};

			cardSlots.push({
				index: i,
				id: id,
				x: cx,
				y: cy,
				w: cardW,
				h: cardH,
				root: cRoot,
				cardBg: cardBg,
				iconObj: iconObj,
				costTxt: costTxt,
				keyTxt: keyTxt,
				disableGfx: disableGfx,
				curtainMask: curtainMask,
				curtainBm: curtainBm,
				flashBm: flashBm,
				lockGfx: lockGfx,
				lockBm: lockBm,
				lockTxt: lockTxt,
				selectGfx: selectGfx,
				prevCdRatio: 0.0,
				flashTimer: 0.0,
				lastDisableMode: -1,
				lastSelected: false,
				lastLocked: false,
				lastLockSec: -1
			});
		}

		// Ensure overlays stay above newly rebuilt cards
		root.addChild(tooltipObj);
		root.addChild(artBannerBm);
		root.addChild(rsbBm);
		root.addChild(textBannerBg);
		root.addChild(textBannerTxt);
		root.addChild(heldRoot);
		root.addChild(pauseOverlay);
	}

	public function setVisible(v:Bool):Void {
		root.visible = v;
	}

	public function openPauseDialog():Void {
		pauseDialogOpen = true;
		if (onOpenPause != null) onOpenPause();
	}

	public function closePauseDialog():Void {
		pauseDialogOpen = false;
	}

	/** Toggles Trigger Contraption mode (`engine.isTriggerMode`) and fires `onToggleTriggerMode`. */
	public function toggleTriggerMode():Bool {
		engine.isTriggerMode = !engine.isTriggerMode;
		if (onToggleTriggerMode != null) onToggleTriggerMode(engine.isTriggerMode);
		return engine.isTriggerMode;
	}

	public function playReadySetBuild(?onDone:Void->Void):Void {
		rsbTime = 0.0;
		rsbOnComplete = onDone;
		rsbBm.visible = true;
	}

	public function isReadySetBuildActive():Bool {
		return rsbTime >= 0.0;
	}

	public function showArtBanner(kind:String, durationSec:Float = 2.6):Void {
		var tile = switch (kind) {
			case "huge_wave": assets.uiHugeWave;
			case "final_wave": assets.uiFinalWave;
			case "lose": assets.uiLose;
			default: null;
		};
		if (tile == null) return;
		artBannerBm.tile = tile;
		artBannerBm.y = (kind == "lose") ? 290.0 : 468.0;
		artBannerTimer = durationSec;
		artBannerDuration = durationSec;
		artBannerBm.visible = true;
		textBannerTimer = 0;
	}

	public function showBanner(text:String, durationTicks:Int):Void {
		if (text.indexOf("HUGE WAVE") >= 0) {
			showArtBanner("huge_wave", 3.0);
			return;
		}
		if (text.indexOf("FINAL WAVE") >= 0) {
			showArtBanner("final_wave", 2.4);
			return;
		}
		if (text.indexOf("ENTERED YOUR HOUSE") >= 0) {
			showArtBanner("lose", 6.0);
			return;
		}
		var needsChineseFont = ~/[^\x00-\x7F]/.match(text);
		textBannerTxt.font = needsChineseFont ? assets.cnFont : DefaultFont.get();
		textBannerTxt.setScale(needsChineseFont ? 1.0 : 1.75);
		textBannerTxt.text = text;
		textBannerTimer = durationTicks / 30.0;
	}

	public function hitTestSeedCard(mx:Float, my:Float):Int {
		if (engine.conveyor != null && mx >= BELT_X + beltMask.width) return -1;
		for (c in cardSlots) {
			if (mx >= c.x && mx <= c.x + c.w && my >= c.y && my <= c.y + c.h) return c.index;
		}
		return -1;
	}

	public function hitTestPickaxe(mx:Float, my:Float):Bool {
		return mx >= pickaxeX && mx <= pickaxeX + pickaxeW && my >= pickaxeY && my <= pickaxeY + pickaxeH;
	}

	public function hitTestTrigger(mx:Float, my:Float):Bool {
		return mx >= triggerX && mx <= triggerX + triggerW && my >= triggerY && my <= triggerY + triggerH;
	}

	public function hitTestStarshard(mx:Float, my:Float):Bool {
		return mx >= starX && mx <= starX + starW && my >= starY && my <= starY + starH;
	}

	public function hitTestTopButton(mx:Float, my:Float):String {
		for (b in topButtons) {
			if (mx >= b.x && mx <= b.x + b.w && my >= b.y && my <= b.y + b.h) return b.id;
		}
		return "";
	}

	public function hitTestPauseButton(mx:Float, my:Float):String {
		if (!pauseDialogOpen) return "";
		for (b in pauseButtons) {
			if (mx >= b.x && mx <= b.x + b.w && my >= b.y && my <= b.y + b.h) return b.id;
		}
		return "";
	}

	public function update(dt:Float, selectedSeed:Int, digMode:Bool, starshardMode:Bool, fastMode:Bool, muted:Bool, nightLit:Bool, mouseX:Float, mouseY:Float, isChoosing:Bool):Void {
		if (engine.conveyor != null) {
			if (cardSlots.length != engine.seedPacks.length) rebuildSeedCards();
			belt.x = -(engine.tickCount % 5) * assets.conveyorBelt.width / 5;
			for (c in cardSlots) {
				c.root.x = engine.seedPacks[c.index].position * CARD_WIDTH;
				c.x = BELT_X + c.root.x;
			}
		}

		// 1. Energy gear & value
		gearBm.rotation += dt * (isChoosing ? 0.5 : 1.8);
		if (engine.energy != lastEnergyVal) {
			lastEnergyVal = engine.energy;
			energyTxt.text = Std.string(engine.energy);
		}

		// 2. Top-Right Buttons hover & state visuals
		for (b in topButtons) {
			var hov = !pauseDialogOpen && mouseX >= b.x && mouseX <= b.x + b.w && mouseY >= b.y && mouseY <= b.y + b.h;
			var wantBg = hov ? assets.uiButtonHighlight : assets.uiButton;
			if (b.bg.tile != wantBg) b.bg.tile = wantBg;
			if (b.id == "speed" && b.icon != null) {
				var wantIcon = fastMode ? assets.uiSpeedUpActive : assets.uiSpeedUp;
				if (b.icon.tile != wantIcon) b.icon.tile = wantIcon;
			} else if (b.id == "light" && b.txt != null) {
				var nState = nightLit ? 1 : 0;
				if (nState != lastNightBtnState) {
					lastNightBtnState = nState;
					b.txt.text = nightLit ? "NIGHT" : "DAY";
					b.txt.textColor = nightLit ? 0x99CCFF : 0xFFEE88;
				}
			} else if (b.id == "auto" && b.txt != null) {
				var aState = engine.autoCollect ? 1 : 0;
				if (aState != lastAutoBtnState) {
					lastAutoBtnState = aState;
					b.txt.text = engine.autoCollect ? "AUTO:ON" : "AUTO";
					b.txt.textColor = engine.autoCollect ? 0x88FF99 : 0xDDDDDD;
				}
			}
		}

		// 2b. Difficulty & Active Curse indicator strip
		updateMetaBadges();

		// 3. BlueprintStandalone Cards (cooldown, flash, dynamic cost, & BlueprintLock chains — dirty-checked!)
		var hoveredSlot:Null<CardSlotUI> = null;
		for (c in cardSlots) {
			if (!isChoosing && !pauseDialogOpen && (engine.conveyor == null || mouseX < BELT_X + beltMask.width) && mouseX >= c.x && mouseX <= c.x + c.w && myInRect(mouseY, c.y, c.h)) {
				hoveredSlot = c;
			}

			if (isChoosing || c.index >= engine.seedPacks.length) {
				if (c.lastDisableMode != 0) {
					c.disableGfx.clear();
					c.disableGfx.visible = false;
					c.lastDisableMode = 0;
				}
				if (c.lastSelected) {
					c.selectGfx.clear();
					c.selectGfx.visible = false;
					c.lastSelected = false;
				}
				if (c.lastLocked) {
					c.lockGfx.clear();
					c.lockGfx.visible = false;
					c.lastLocked = false;
					c.lastLockSec = -1;
				}
				c.curtainMask.visible = false;
				c.flashBm.visible = false;
				if (c.lockBm != null) c.lockBm.visible = false;
				c.lockTxt.visible = false;
				c.costTxt.textColor = 0x1A1A1A;
				continue;
			}

			var pack = engine.seedPacks[c.index];
			if (engine.conveyor == null) {
				var curCost = pack.getCost();
				var costStr = Std.string(curCost);
				if (c.costTxt.text != costStr) c.costTxt.text = costStr;
			}

			var locked = pack.isLocked();
			var cd = locked ? 0.0 : pack.getCooldownRatio();
			var afford = pack.canAfford();

			if (c.prevCdRatio > 0.0 && cd <= 0.0 && !locked) {
				c.flashTimer = 0.28;
			}
			c.prevCdRatio = cd;

			if (c.flashTimer > 0) {
				c.flashTimer = Math.max(0.0, c.flashTimer - dt);
				c.flashBm.visible = true;
				c.flashBm.alpha = c.flashTimer / 0.28;
			} else {
				c.flashBm.visible = false;
			}

			if (cd > 0.0) {
				c.curtainMask.visible = true;
				var nextH = Std.int(Math.max(1, Math.round(c.h * cd)));
				if (c.curtainMask.height != nextH) c.curtainMask.height = nextH;
			} else {
				c.curtainMask.visible = false;
			}

			// BlueprintLock overlay (Palace huge wave & LockedChest Boss)
			if (locked) {
				if (c.lastDisableMode != 0) {
					c.disableGfx.clear();
					c.disableGfx.visible = false;
					c.lastDisableMode = 0;
				}
				if (!c.lastLocked) {
					c.lastLocked = true;
					c.lockGfx.visible = true;
					c.lockGfx.clear();
					c.lockGfx.beginFill(0x100814, 0.62);
					c.lockGfx.drawRect(0, 0, c.w, c.h);
					c.lockGfx.endFill();
					c.lockGfx.lineStyle(2.0, 0x9999AA, 0.85);
					c.lockGfx.moveTo(2, 4);
					c.lockGfx.lineTo(c.w - 2, c.h - 4);
					c.lockGfx.moveTo(c.w - 2, 4);
					c.lockGfx.lineTo(2, c.h - 4);
				}
				if (c.lockBm != null) c.lockBm.visible = true;
				var secRem = Std.int(Math.ceil(pack.lockedTicks / 30.0));
				if (secRem != c.lastLockSec) {
					c.lastLockSec = secRem;
					c.lockTxt.text = '${secRem}s';
				}
				c.lockTxt.visible = true;
			} else {
				if (c.lastLocked) {
					c.lastLocked = false;
					c.lastLockSec = -1;
					c.lockGfx.clear();
					c.lockGfx.visible = false;
				}
				if (c.lockBm != null) c.lockBm.visible = false;
				c.lockTxt.visible = false;
				var wantDisableMode = (!afford) ? 2 : (cd > 0.0 ? 1 : 0);
				if (wantDisableMode != c.lastDisableMode) {
					c.lastDisableMode = wantDisableMode;
					c.disableGfx.clear();
					if (wantDisableMode > 0) {
						c.disableGfx.visible = true;
						c.disableGfx.beginFill(0x000000, wantDisableMode == 1 ? 0.25 : 0.45);
						c.disableGfx.drawRect(0, 0, c.w, c.h);
						c.disableGfx.endFill();
					} else {
						c.disableGfx.visible = false;
					}
				}
			}
			c.costTxt.textColor = (afford && !locked) ? 0x1A1A1A : 0xCC1111;

			var wantSel = (selectedSeed == c.index && !locked);
			if (wantSel != c.lastSelected) {
				c.lastSelected = wantSel;
				c.selectGfx.clear();
				if (wantSel) {
					c.selectGfx.visible = true;
					c.selectGfx.lineStyle(3, 0xFFEB55, 1.0);
					c.selectGfx.drawRect(-1, -1, c.w + 2, c.h + 2);
				} else {
					c.selectGfx.visible = false;
				}
			}
		}

		// Hover tooltip below card (dirty-checked!)
		if (hoveredSlot != null && hoveredSlot.index < engine.seedPacks.length) {
			var p = engine.seedPacks[hoveredSlot.index];
			var vis = assets.getEntityVisual(p.entityDef.id.full);
			var dispName = (vis != null && vis.name != null && vis.name.length > 0) ? vis.name : p.entityDef.id.path.toUpperCase();
			var info = if (p.isLocked()) {
				'已锁定 (${Std.int(Math.ceil(p.lockedTicks / 30.0))}s)';
			} else {
				var cdSec = Math.ceil(p.rechargeTicks / 30.0);
				cdSec > 0 ? '冷却中 ${cdSec}s' : '就绪';
			};
			var nextTip = engine.conveyor != null ? dispName : '$dispName  消耗:${p.getCost()}  [$info]';
			if (nextTip != lastTooltipText || !tooltipObj.visible) {
				lastTooltipText = nextTip;
				tooltipTxt.text = nextTip;
				var tw = Math.max(120, tooltipTxt.textWidth * tooltipTxt.scaleX + 18);
				tooltipBg.clear();
				tooltipBg.beginFill(0x181310, 0.92);
				tooltipBg.lineStyle(1, 0xA88E68, 0.95);
				tooltipBg.drawRect(0, 0, tw, 24);
				tooltipBg.endFill();
				tooltipObj.x = Math.min(LevelRenderer.VIEW_WIDTH - tw - 8, hoveredSlot.x);
				tooltipObj.y = hoveredSlot.y + hoveredSlot.h + 6;
				tooltipObj.visible = true;
			}
		} else if (tooltipObj.visible) {
			tooltipObj.visible = false;
			lastTooltipText = "";
		}

		// 4. Pickaxe, Trigger [T], Starshard & Money Wallet visuals (dirty-checked borders!)
		if (digMode != lastDigBorder) {
			lastDigBorder = digMode;
			pickaxeGfx.clear();
			if (digMode) {
				pickaxeGfx.visible = true;
				pickaxeGfx.lineStyle(3, 0xFF5555, 1.0);
				pickaxeGfx.drawRect(pickaxeX - 1, pickaxeY - 1, pickaxeW + 2, pickaxeH + 2);
			} else {
				pickaxeGfx.visible = false;
			}
		}
		pickaxeBm.rotation = digMode ? -0.35 : 0.0;

		// Trigger Contraption HUD toggle button [T]
		if (engine.isTriggerMode != lastTriggerBorder) {
			lastTriggerBorder = engine.isTriggerMode;
			triggerGfx.clear();
			if (engine.isTriggerMode) {
				triggerGfx.visible = true;
				triggerGfx.lineStyle(3, 0xFFDD44, 1.0);
				triggerGfx.drawRect(-1, -1, triggerW + 2, triggerH + 2);
			} else {
				triggerGfx.visible = false;
			}
		}
		if (engine.isTriggerMode) {
			triggerGearBm.rotation += dt * 4.2;
			triggerGearBm.color.set(1.0, 0.95, 0.55, 1.0);
		} else {
			var hovTrig = !pauseDialogOpen && hitTestTrigger(mouseX, mouseY);
			triggerGearBm.rotation += dt * (hovTrig ? 1.4 : 0.25);
			triggerGearBm.color.set(1.0, 1.0, 1.0, hovTrig ? 1.0 : 0.85);
		}

		// Chapter Starshard icon & 3..5 pips
		var areaId = (engine.areaId != null && engine.areaId.length > 0)
			? engine.areaId
			: (engine.area != null ? engine.area.id.full : "mvz2:day");
		var curStarTile = assets.getStarshardTile(areaId);
		if (starIconBm.tile != curStarTile) {
			starIconBm.tile = curStarTile;
			var siScale = 44.0 / Math.max(1.0, Math.max(curStarTile.width, curStarTile.height));
			starIconBm.setScale(siScale);
		}
		var maxPips = Std.int(Math.max(3, Math.min(5, engine.maxStarshards)));
		var pipStep = maxPips > 3 ? (116.0 / maxPips) : 32.0;
		for (i in 0...starPips.length) {
			var showPip = i < maxPips;
			starPips[i].visible = showPip;
			if (showPip) {
				starPips[i].x = starX + 82 + i * pipStep;
				starPips[i].tile = i < engine.starshards ? assets.starshardPointOn : assets.starshardPointOff;
			}
		}
		starIconBm.visible = engine.starshards > 0;
		starIconBm.rotation = starshardMode ? (starIconBm.rotation + dt * 3.2) : 0;
		if (starshardMode != lastStarBorder) {
			lastStarBorder = starshardMode;
			starGfx.clear();
			if (starshardMode) {
				starGfx.visible = true;
				starGfx.lineStyle(3, 0xFFDD44, 1.0);
				starGfx.drawRect(starX - 1, starY - 1, starW + 2, starH + 2);
			} else {
				starGfx.visible = false;
			}
		}

		// Money wallet counter (visible when money > 0 or just earned)
		if (engine.money != lastMoney) {
			if (lastMoney >= 0 && engine.money != lastMoney) moneyFlashTimer = 0.6;
			lastMoney = engine.money;
			moneyTxt.text = formatNumberCommas(engine.money);
		}
		moneyRoot.visible = !isChoosing && (engine.money > 0 || moneyFlashTimer > 0.0);
		if (moneyFlashTimer > 0.0) {
			moneyFlashTimer = Math.max(0.0, moneyFlashTimer - dt);
			var pulse = 1.0 + 0.14 * Math.sin((moneyFlashTimer / 0.6) * Math.PI);
			moneyTxt.setScale(1.15 * pulse);
		} else {
			moneyTxt.setScale(1.15);
		}

		// 5. Bottom-Right ProgressBar: ALL 9 Boss HP Bar Themes OR Stage Waves + Endless Flag
		updateProgressBar(dt, isChoosing);

		// 6. ReadySetBuild sequence
		if (rsbTime >= 0.0) {
			rsbTime += dt;
			var stageIdx = rsbTime < 0.60 ? 0 : (rsbTime < 1.20 ? 1 : 2);
			var localT = rsbTime - stageIdx * 0.60;
			if (rsbTime >= 1.90) {
				rsbTime = -1.0;
				rsbBm.visible = false;
				var cb = rsbOnComplete;
				rsbOnComplete = null;
				if (cb != null) cb();
			} else if (assets.uiReadySetBuild.length > stageIdx) {
				rsbBm.visible = true;
				rsbBm.tile = assets.uiReadySetBuild[stageIdx];
				var pop = localT < 0.14 ? (0.6 + (localT / 0.14) * 1.15) : (1.75 - Math.min(1.0, (localT - 0.14) / 0.25) * 0.20);
				rsbBm.setScale(pop);
				rsbBm.alpha = localT > 0.45 ? Math.max(0.0, 1.0 - (localT - 0.45) / 0.25) : 1.0;
			}
		}

		// 7. Art Banner (huge_wave / final_wave / lose)
		if (artBannerTimer > 0) {
			artBannerTimer = Math.max(0.0, artBannerTimer - dt);
			var elapsed = artBannerDuration - artBannerTimer;
			var sc = elapsed < 0.18 ? (0.4 + (elapsed / 0.18) * 0.72) : (1.12 - Math.min(1.0, (elapsed - 0.18) / 0.25) * 0.12);
			artBannerBm.setScale(sc);
			artBannerBm.alpha = artBannerTimer < 0.35 ? (artBannerTimer / 0.35) : 1.0;
			artBannerBm.visible = artBannerTimer > 0;
		} else {
			artBannerBm.visible = false;
		}

		// 8. Text Banner (draw backdrop once, not every frame!)
		if (textBannerTimer > 0) {
			textBannerTimer = Math.max(0.0, textBannerTimer - dt);
			textBannerBg.visible = true;
			textBannerTxt.visible = true;
			if (!lastTextBannerDrawn) {
				lastTextBannerDrawn = true;
				textBannerBg.clear();
				textBannerBg.beginFill(0x000000, 0.58);
				textBannerBg.drawRect(120, 452, LevelRenderer.VIEW_WIDTH - 240, 48);
				textBannerBg.endFill();
			}
		} else if (engine.state == Playing) {
			textBannerBg.visible = false;
			textBannerTxt.visible = false;
		}

		// 9. Mouse-following HeldItem preview (Pickaxe, Trigger crosshair, Starshard, Sword, or Contraption!)
		var desiredKey = "";
		if (!pauseDialogOpen && !isChoosing) {
			if (engine.isTriggerMode) {
				desiredKey = "__trigger__";
			} else if (digMode) {
				desiredKey = "__pickaxe__";
			} else if (starshardMode) {
				desiredKey = "__starshard__" + areaId;
			} else if (selectedSeed >= 0 && selectedSeed < engine.seedPacks.length && !engine.seedPacks[selectedSeed].isLocked()) {
				desiredKey = engine.seedPacks[selectedSeed].entityDef.id.full;
			} else if (engine.stage != null && engine.stage.id.full == VanillaIDs.STAGE_HALLOWEEN_6) {
				desiredKey = "__sword__";
			}
		}
		if (desiredKey != heldKey) {
			if (heldObj != null) {
				heldObj.remove();
				heldObj = null;
			}
			heldKey = desiredKey;
			if (heldKey == "__trigger__") {
				var tTile = targetCursorTile != null ? targetCursorTile : assets.energyGear;
				var bm = new Bitmap(tTile, heldRoot);
				var sc = 42.0 / Math.max(1.0, Math.max(tTile.width, tTile.height));
				bm.setScale(sc);
				heldObj = bm;
			} else if (heldKey == "__sword__") {
				heldObj = new Bitmap(assets.sword, heldRoot);
			} else if (heldKey == "__pickaxe__") {
				var bm = new Bitmap(assets.pickaxeHeld, heldRoot);
				bm.setScale(0.95);
				heldObj = bm;
			} else if (StringTools.startsWith(heldKey, "__starshard__")) {
				var bm = new Bitmap(curStarTile, heldRoot);
				bm.setScale(1.45);
				heldObj = bm;
			} else if (heldKey.length > 0) {
				heldObj = buildCardPreview(heldKey, heldRoot, 54.0);
				heldObj.alpha = 0.92;
			}
		}
		if (heldObj != null) {
			heldObj.x = mouseX;
			heldObj.y = mouseY;
			if (heldKey == "__trigger__") {
				heldObj.rotation += dt * 2.4;
			}
		}

		// 10. Keep legacy top boss overlay hidden
		bossBarRoot.visible = false;

		// 11. Pause Dialog update
		pauseOverlay.visible = pauseDialogOpen;
		if (pauseDialogOpen) {
			for (b in pauseButtons) {
				var hov = mouseX >= b.x && mouseX <= b.x + b.w && mouseY >= b.y && mouseY <= b.y + b.h;
				b.bg.tile = hov ? assets.uiButtonHighlight : assets.uiButton;
				if (b.id == "sound" && b.txt != null) {
					b.txt.text = muted ? "SOUND: MUTE" : "SOUND: ON";
				} else if (b.id == "light" && b.txt != null) {
					b.txt.text = nightLit ? "LIGHT: NIGHT" : "LIGHT: DAY";
				}
			}
		}
	}

	function updateMetaBadges():Void {
		var diffKey = engine.difficulty != null ? engine.difficulty.toLowerCase() : "normal";
		var curseCount = engine.activeCurses != null ? engine.activeCurses.length : 0;
		if (diffKey == lastDiffKey && curseCount == lastCurseCount) return;
		lastDiffKey = diffKey;
		lastCurseCount = curseCount;

		var diffLabel = switch (diffKey) {
			case "easy", "mvz2:easy": "简单";
			case "hard", "mvz2:hard": "困难";
			default: "普通";
		};
		var diffCol = switch (diffKey) {
			case "easy", "mvz2:easy": 0x66EE88;
			case "hard", "mvz2:hard": 0xFF6666;
			default: 0xFFE680;
		};

		var dw = 62.0;
		var dh = 24.0;
		var dx = LevelRenderer.VIEW_WIDTH - dw - 8.0;
		var dy = 50.0;
		diffBg.clear();
		diffBg.beginFill(0x16120F, 0.82);
		diffBg.lineStyle(1.2, diffCol, 0.85);
		diffBg.drawRoundedRect(dx, dy, dw, dh, 4);
		diffBg.endFill();
		diffTxt.text = diffLabel;
		diffTxt.textColor = diffCol;
		diffTxt.setPosition(dx + dw * 0.5, dy + 3);

		if (curseCount > 0) {
			var cw = 54.0;
			curseRoot.visible = true;
			curseRoot.setPosition(dx - cw - 6.0, dy);
			curseBg.clear();
			curseBg.beginFill(0x200C18, 0.88);
			curseBg.lineStyle(1.2, 0xCC4477, 0.90);
			curseBg.drawRoundedRect(0, 0, cw, dh, 4);
			curseBg.endFill();
			curseTxt.text = 'x$curseCount';
		} else {
			curseRoot.visible = false;
		}
	}

	function updateProgressBar(dt:Float, isChoosing:Bool):Void {
		var displayBoss = engine.getDisplayBoss();
		var showBossBar = !isChoosing && (engine.bossBarActive || displayBoss != null || (engine.activeBossId != null && engine.activeBossId.length > 0));

		if (showBossBar) {
			var bossId = displayBoss != null
				? displayBoss.definition.id.full
				: (engine.activeBossId != null && engine.activeBossId.length > 0 ? engine.activeBossId : VanillaIDs.FRANKENSTEIN);
			var themeKey = (engine.bossHpTheme != null && engine.bossHpTheme.length > 0) ? engine.bossHpTheme : bossId;
			if (themeKey == VanillaIDs.SLENDERMAN || themeKey == "slenderman") themeKey = "nightmare";

			var theme:ProgressBarTiles = assets.getProgressBarTiles(themeKey);
			var scale = 2.0;
			var barW = theme.width * scale;
			var barH = theme.height * scale;

			// Anchor cleanly at bottom-right with 12px margin (accommodates taller 39px bars like Seija/Wither/Dragon/Kraken!)
			progRoot.setPosition(LevelRenderer.VIEW_WIDTH - barW - 12.0, LevelRenderer.VIEW_HEIGHT - barH - 8.0);

			if (activeBossBarTheme != theme.id) {
				activeBossBarTheme = theme.id;
				progBackBm.tile = theme.background != null ? theme.background : assets.uiProgressBack;
				progBackBm.setScale(scale);
				bossFillBm.tile = theme.bar != null ? theme.bar : assets.uiProgressBar;
				bossFillBm.setScale(scale);
				if (theme.foreground != null) {
					bossForeBm.tile = theme.foreground;
					bossForeBm.setScale(scale);
					bossForeBm.visible = true;
				} else {
					bossForeBm.visible = false;
				}
			}

			progFillGrid.visible = false;
			progHeadBm.visible = false;
			progFlagObj.visible = false;
			progWaveTxt.visible = false;

			var ratio = if (displayBoss != null) {
				displayBoss.isDead ? 0.0 : Math.max(0.0, Math.min(1.0, displayBoss.health / Math.max(1.0, displayBoss.maxHealth)));
			} else {
				engine.getBossHpRatio();
			};

			var innerX = theme.padLeft * scale;
			var innerY = theme.padTop * scale;
			var innerW = Math.max(2.0, (theme.width - theme.padLeft - theme.padRight) * scale);
			var innerH = Math.max(2.0, (theme.height - theme.padTop - theme.padBottom) * scale);
			var fillW = Std.int(Math.round(innerW * ratio));

			bossFillMask.visible = fillW > 0;
			if (fillW > 0) {
				bossFillMask.width = fillW;
				bossFillMask.height = Std.int(Math.round(innerH));
				if (theme.fromLeft) {
					bossFillMask.setPosition(innerX, innerY);
					bossFillBm.x = 0;
				} else {
					// Right-to-left fill (exact Seija `fromLeft="false"`!)
					var offset = innerW - fillW;
					bossFillMask.setPosition(innerX + offset, innerY);
					bossFillBm.x = -offset;
				}
				bossFillBm.y = 0;
			}

			progBossTxt.visible = true;
			progBossTxt.x = barW * 0.5;
			progBossTxt.y = -24.0 + theme.textYOffset;
			var bossName = getBossDisplayName(bossId);
			var nextBossStr:String;
			if (displayBoss != null) {
				var hpInt = displayBoss.isDead ? 0 : Std.int(Math.max(0, Math.ceil(displayBoss.health)));
				var maxInt = Std.int(Math.max(1, displayBoss.maxHealth));
				var phaseTag = (bossId == VanillaIDs.FRANKENSTEIN && displayBoss.obsidianArmor) ? "【钢铁形态】" : "";
				nextBossStr = '$bossName$phaseTag $hpInt/$maxInt';
				progBossTxt.textColor = (bossId == VanillaIDs.FRANKENSTEIN && displayBoss.obsidianArmor) ? 0x66EEFF : 0xFFE680;
			} else {
				var pct = Std.int(Math.round(ratio * 100.0));
				nextBossStr = '$bossName $pct%';
				progBossTxt.textColor = 0xFFE680;
			}
			if (nextBossStr != lastBossText) {
				lastBossText = nextBossStr;
				progBossTxt.text = nextBossStr;
			}
		} else {
			if (activeBossBarTheme != "") {
				activeBossBarTheme = "";
				progRoot.setPosition(764, 544);
				progBackBm.tile = assets.uiProgressBack;
				progBackBm.setScale(2.0);
			}
			bossFillMask.visible = false;
			bossForeBm.visible = false;
			progBossTxt.visible = false;
			progHeadBm.visible = true;
			progFlagObj.visible = true;
			progWaveTxt.visible = true;

			var prog = engine.totalWaves > 0 ? Math.min(1.0, engine.currentWave / engine.totalWaves) : 0.0;
			var maxFillPx = 220.0;
			var fillPx = maxFillPx * prog;
			if (fillPx >= 4.0) {
				progFillGrid.visible = true;
				progFillGrid.x = 234 - fillPx;
				var nextFillW = Std.int(Math.max(3, Math.round(fillPx * 0.5)));
				if (progFillGrid.width != nextFillW) progFillGrid.width = nextFillW;
			} else {
				progFillGrid.visible = false;
			}
			progHeadBm.x = 234 - fillPx;

			var flagTarget = (engine.currentWave >= engine.totalWaves && engine.totalWaves > 0) ? 1.0 : 0.0;
			progFlagRaise += (flagTarget - progFlagRaise) * Math.min(1.0, dt * 6.0);
			progFlagObj.y = 14 - progFlagRaise * 14.0;

			var nextWaveStr = engine.endlessFlags > 0
				? '第${engine.endlessFlags}轮  波次 ${engine.currentWave}/${engine.totalWaves}'
				: '波次 ${engine.currentWave}/${engine.totalWaves}  击杀:${engine.enemiesKilled}';
			if (nextWaveStr != lastWaveText) {
				lastWaveText = nextWaveStr;
				progWaveTxt.text = nextWaveStr;
			}
			progWaveTxt.textColor = engine.endlessFlags > 0 ? 0xFFE680 : 0xFFFFFF;
		}
	}

	static function getBossDisplayName(bossId:String):String {
		var s = bossId != null && bossId.indexOf(":") >= 0 ? bossId.substr(bossId.indexOf(":") + 1) : (bossId != null ? bossId : "");
		return switch (s.toLowerCase()) {
			case "frankenstein": "科学怪人的怪物";
			case "slenderman": "瘦长鬼影";
			case "nightmareaper": "梦魇收割者";
			case "seija": "鬼人正邪";
			case "wither": "凋灵";
			case "the_giant": "巨人";
			case "red_dragon": "红龙";
			case "locked_chest": "上锁的箱子";
			case "kraken": "克拉肯";
			default: "头目";
		};
	}

	static function formatNumberCommas(n:Int):String {
		var neg = n < 0;
		var s = Std.string(neg ? -n : n);
		if (s.length <= 3) return neg ? '-$s' : s;
		var out = new StringBuf();
		if (neg) out.addChar("-".code);
		var rem = s.length % 3;
		for (i in 0...s.length) {
			if (i > 0 && (i - rem) % 3 == 0) out.addChar(",".code);
			out.addChar(s.charCodeAt(i));
		}
		return out.toString();
	}

	static inline function myInRect(my:Float, y:Float, h:Float):Bool {
		return my >= y && my <= y + h;
	}
}
