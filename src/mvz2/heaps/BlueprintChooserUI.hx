package mvz2.heaps;

import h2d.Bitmap;
import h2d.Graphics;
import h2d.Object;
import h2d.ScaleGrid;
import h2d.Text;
import h2d.Tile;
import hxd.res.DefaultFont;
import mvz2.data.SaveManager;
import mvz2.heaps.StatsAchievementsUI.ArtifactSelectorPanel;
import mvz2.vanilla.VanillaIDs;
import mvz2.vanilla.stages.AreaMechanics;
import pvzengine.level.LevelEngine;

typedef ChooserCardItem = {
	id:String,
	name:String,
	desc:String,
	cost:Int,
	isUpgrade:Bool,
	x:Float,
	y:Float,
	w:Float,
	h:Float,
	cardRoot:Object,
	bg:Bitmap,
	icon:Object,
	dim:Graphics,
	costTxt:Text
};

/**
 * 1:1 MVZ2 BlueprintChoosingPanelStandalone across ALL 7 Chapters + Store Upgrades:
 *   - Paginated / wheel-scrollable 6x3 deck supporting all 72 Ch1-Ch7 + Store Upgrade contraptions
 *     (respects `save.data.blueprintSlots` 6..10, upgrade card frames, and real entity previews)
 *   - Embedded `ArtifactSelectorPanel` (#33) beside the chooser panel synced live with `SaveManager`
 *     (`equippedArtifacts`, `activeCurses`, `difficulty`, `artifactSlots`) & `LevelEngine`
 *   - Quick `图鉴` (Almanac) button (`onOpenAlmanac`) + `推荐` (chapter-smart preset) + `开始战斗`
 */
class BlueprintChooserUI {
	public static inline final PANEL_W:Float = 412;
	public static inline final PANEL_H:Float = 492;
	static inline final INFO_TEXT_X = 24;
	static inline final INFO_TEXT_WIDTH = PANEL_W - 2 * INFO_TEXT_X;
	static inline final GRID_COLS = 6;
	static inline final GRID_ROWS = 3;
	static inline final CARDS_PER_PAGE = GRID_COLS * GRID_ROWS;

	public final root:Object;
	public final artifactPanel:ArtifactSelectorPanel;
	final engine:LevelEngine;
	final assets:AssetBank;
	final save:SaveManager;

	public final chosenIds:Array<String> = [];
	final visibleDeck:Array<ChooserCardItem> = [];
	final cardLayer:Object;

	// Bottom action buttons
	var startBtnBg:ScaleGrid;
	var startBtnTxt:Text;
	var startBtnX:Float = 16;
	var startBtnY:Float = 434;
	var startBtnW:Float = 152;
	var startBtnH:Float = 42;

	var resetBtnBg:ScaleGrid;
	var resetBtnTxt:Text;
	var resetBtnX:Float = 174;
	var resetBtnY:Float = 434;
	var resetBtnW:Float = 66;
	var resetBtnH:Float = 42;

	var artifactBtnBg:ScaleGrid;
	var artifactBtnTxt:Text;
	var artifactBtnX:Float = 246;
	var artifactBtnY:Float = 434;
	var artifactBtnW:Float = 86;
	var artifactBtnH:Float = 42;

	var almanacBtnBg:ScaleGrid;
	var almanacBtnTxt:Text;
	var almanacBtnX:Float = 338;
	var almanacBtnY:Float = 434;
	var almanacBtnW:Float = 58;
	var almanacBtnH:Float = 42;

	// Deck pagination controls
	var prevPageBg:ScaleGrid;
	var prevPageTxt:Text;
	var nextPageBg:ScaleGrid;
	var nextPageTxt:Text;
	var pageTxt:Text;
	var prevPageX:Float = 296;
	var prevPageY:Float = 34;
	var prevPageW:Float = 28;
	var prevPageH:Float = 22;
	var nextPageX:Float = 368;
	var nextPageY:Float = 34;
	var nextPageW:Float = 28;
	var nextPageH:Float = 22;

	var subTxt:Text;
	var infoTitle:Text;
	var infoDesc:Text;
	var stageHeading:String = "序章 - 白昼草坪";
	var stageHint:String = "悬停器械查看详情，点击选取蓝图后开始战斗。";
	var slideProgress:Float = 0.0;
	public var isOpen:Bool = false;

	var currentPage:Int = 0;
	var totalPages:Int = 1;
	var currentAreaId:String = VanillaIDs.AREA_DAY;

	var upgradeCardTile:Null<Tile> = null;
	var commandCardTile:Null<Tile> = null;

	public var onSelectionChanged:Null<Array<String>->Void> = null;
	public var onConfirmStart:Null<Array<String>->Void> = null;
	public var onOpenAlmanac:Null<Void->Void> = null;
	public var onArtifactsChanged:Null<Array<String>->Void> = null;
	public var onCursesChanged:Null<Array<String>->Void> = null;
	public var onDifficultyChanged:Null<String->Void> = null;

	static final CONTRAPTION_DESCS:Map<String, String> = [
		VanillaIDs.DISPENSER => "向前发射箭矢攻击怪物。星之碎片：连射60支箭矢！",
		VanillaIDs.FURNACE => "生产红石(+25能量)并在夜间提供亮光照明。星之碎片：爆发+150能量！",
		VanillaIDs.OBSIDIAN => "4000生命值高耐久防线。星之碎片：回满并披上8000护甲！",
		VanillaIDs.MINE_TNT => "埋藏蓄能(15秒)后引爆造成1800穿甲伤害。星之碎片：立刻就绪并复制2颗！",
		VanillaIDs.SMALL_DISPENSER => "0耗免费短程射手，发射雪球。星之碎片：高速连射雪球！",
		VanillaIDs.MOONLIGHT_SENSOR => "被动持续增长能量，120秒后进阶。星之碎片：永久翻倍产速并照明！",
		VanillaIDs.GLOWSTONE => "大范围强照明，显形幽灵使其受全额伤害。星之碎片：强光致盲显形！",
		VanillaIDs.PUNCHTON => "重拳击退前方怪物并自动修复活塞头。星之碎片：超长距离重击！",
		VanillaIDs.TNT => "放置后迅速引爆，3x3范围1800巨额伤害！",
		VanillaIDs.SOUL_FURNACE => "发射烈焰灵魂火球(80伤)并照亮幽灵。星之碎片：连发8颗灵魂火球！",
		VanillaIDs.SILVENSER => "发射穿透银刀，每把可贯穿4名敌人。星之碎片：24刀风暴！",
		VanillaIDs.MAGICHEST => "吞噬前方怪物并掉落星之碎片。星之碎片：吞噬周围多名怪物！",
		VanillaIDs.LILY_PAD => "水上承载器械，允许在水面放置常规器械。",
		VanillaIDs.DRIVENSER => "蓄力进阶型发射器，持续升级强化火力。",
		VanillaIDs.GRAVITY_PAD => "重力板：将空中飞行怪物压落至地面。",
		VanillaIDs.VORTEX_HOPPER => "水上漩涡漏斗：将靠近的水生怪物拉入水底！",
		VanillaIDs.PISTENSER => "触发式活塞发射器，可与推力/触发机关联动。",
		VanillaIDs.TOTENSER => "发射梦境图腾光束，对前方敌人造成持续压制。",
		VanillaIDs.DREAM_CRYSTAL => "梦境水晶：保护并治疗周围器械的晶壁护盾。",
		VanillaIDs.DREAM_SILK => "梦境丝线：恢复器械生命或解除沉睡与异常状态。",
		VanillaIDs.WOODEN_DROPPER => "抛射木石弹丸，跨越辉针城屋顶斜坡障碍！",
		VanillaIDs.SPIKE_BLOCK => "地刺方块：对踩踏经过的地面敌人持续造成穿刺伤害。",
		VanillaIDs.STONE_DROPPER => "抛射重型石块，对斜坡与装甲敌人造成高额重击。",
		VanillaIDs.STONE_SHIELD => "石盾护罩：套在其他器械外层的保护壳。",
		VanillaIDs.DIAMOND_SPIKES => "升级地刺：高额穿刺并能抵挡碾压载具！",
		VanillaIDs.GOLDEN_APPLE => "金苹果：魅惑吃下它的怪物，使其叛变为友军！",
		VanillaIDs.THUNDER_DRUM => "雷鼓：震击周围敌人造成范围雷电伤害与击退。",
		VanillaIDs.TESLA_COIL => "特斯拉线圈：释放连锁电弧打击多名空中与地面敌人。",
		VanillaIDs.GIANT_BOWL => "大碗承载器：可放置器械并帮助抵御屋顶地形。",
		VanillaIDs.NOTE_BLOCK => "音符盒：释放音波击退敌人并干扰特殊技能。",
		VanillaIDs.LIGHTNING_ORB => "雷电球：持续放出闪电击打附近多个目标。",
		VanillaIDs.SPLITENSER => "双向分裂发射器：同时向前后两方向发射箭矢！",
		VanillaIDs.DEVOURER => "吞噬者：一口吞掉前方敌人，消化后再次就绪。",
		VanillaIDs.COMMAND_BLOCK => "命令方块：变身复制其他器械并触发强力效果。",
		VanillaIDs.HELLFIRE => "地狱火：将飞过的箭矢点燃为高伤火焰箭并融化冰冻！",
		VanillaIDs.NECROTOMBSTONE => "死灵墓碑：吸收战败灵魂并召唤友军骷髅作战。",
		VanillaIDs.BLACK_HOLE_BOMB => "黑洞炸弹：将范围内怪物吸附到中心并湮灭！",
		VanillaIDs.DESIRE_POT => "欲望壶：消耗能量抽取随机强力增益效果。",
		VanillaIDs.GUNPOWDER_BARREL => "火药桶：引爆产生猛烈火焰冲击波。",
		VanillaIDs.TRIPLENSER => "三联发射器：同时打击上中下三条战线！",
		VanillaIDs.FIREWORK_DISPENSER => "烟花发射器：追踪打击空中飞行单位与高空怪物！",
		VanillaIDs.REPEATENSER => "连发发射器：每次攻击双发连射。",
		VanillaIDs.HIGH_FREQUENCY_PULSE_DISPENSER => "高频脉冲升级：极速发射密集弹幕！",
		VanillaIDs.BEACON => "信标：为周围友军器械提供攻速与回复增益光环。",
		VanillaIDs.WOODEN_FAN => "木风扇：吹退全屏空中单位并驱散云雾！",
		VanillaIDs.ELASTIC_CLOUD => "弹性云：圣辇船空中承载云，可在虚空上放置器械。",
		VanillaIDs.JEWELED_PAGODA => "宝塔：释放穿透金色激光束清扫整行敌人！",
		VanillaIDs.TRANSFENSER => "转化发射器：吸收弹幕并转化为反击能量。",
		VanillaIDs.GRAVELPULT => "沙砾投石机：投掷减速/重击沙砾弹丸。",
		VanillaIDs.CURSED_CANDLE => "诅咒蜡烛：施加减益并持续灼烧靠近的敌人。",
		VanillaIDs.STONE_EYE => "石眼：凝视石化前方敌军使其短暂定身！",
		VanillaIDs.BRICK_CANNON => "砖块大炮：手动触发发射毁灭性范围炮弹！",
		VanillaIDs.COOLING_CELL => "冷却单元：散发寒气持续减速附近所有敌人。",
		VanillaIDs.AMETHYST_PYLON => "紫水晶塔：折射水晶射线攻击多线目标。",
		VanillaIDs.NUKE => "核弹：毁灭性超大范围爆发清场！",
		VanillaIDs.NETHER_REACTOR_CORE => "下界反应核：强化火焰与能量回复的核心器械。",
		VanillaIDs.MAPLEWHEEL => "枫叶轮：高速旋转飞叶切割整行敌人。",
		VanillaIDs.EJECTOR => "弹射器：将经过的怪物弹飞至其他战线或击退！",
		VanillaIDs.TELEPORTER => "传送门：将靠近防线的敌人传回后方。",
		VanillaIDs.ONBASHIRA => "御柱：从天而降砸碎落点范围内的所有敌军！",
		VanillaIDs.CAT_TL_MK_II => "升级水上追踪射手：自动锁定全屏任意目标！",
		VanillaIDs.FREEZENSER => "寒冰发射器：发射冰箭减速并冻结怪物！",
		VanillaIDs.AUTOTRAP => "自动陷阱：周期性触发捕获并重创踩踏的敌人。",
		VanillaIDs.NESTING_TNT => "套娃TNT：爆炸后分裂出中型与小型连环炸弹！",
		VanillaIDs.LOAN_SIGN => "借贷牌：预支额外能量以应对危急开局。"
	];

	public function new(engine:LevelEngine, assets:AssetBank, save:SaveManager, parent:Object) {
		this.engine = engine;
		this.assets = assets;
		this.save = save;

		this.root = new Object(parent);
		this.root.x = -PANEL_W - 20;
		this.root.y = 88;
		this.root.visible = false;

		upgradeCardTile = assets.getSpriteTile("ui/level/card_upgrade.png");
		commandCardTile = assets.getSpriteTile("ui/level/card_command_block.png");

		// Embedded ArtifactSelectorPanel (#33) placed cleanly beside chooser at (458, 88)
		artifactPanel = new ArtifactSelectorPanel(assets, save, parent);
		artifactPanel.setPosition(458, 88);
		artifactPanel.isArtifactUnlockedChecker = id -> save.isArtifactUnlocked(id);
		artifactPanel.isCurseUnlockedChecker = id -> save.isCurseUnlocked(id);
		artifactPanel.onArtifactsChanged = ids -> {
			save.setEquippedArtifacts(ids);
			engine.equippedArtifacts = save.data.equippedArtifacts.copy();
			updateArtifactButtonLabel();
			if (onArtifactsChanged != null) onArtifactsChanged(save.data.equippedArtifacts);
		};
		artifactPanel.onCursesChanged = ids -> {
			save.setActiveCurses(ids);
			engine.activeCurses = save.data.activeCurses.copy();
			updateArtifactButtonLabel();
			if (onCursesChanged != null) onCursesChanged(save.data.activeCurses);
		};
		artifactPanel.onDifficultyChanged = diff -> {
			save.setDifficulty(diff);
			engine.difficulty = save.data.difficulty;
			updateArtifactButtonLabel();
			if (onDifficultyChanged != null) onDifficultyChanged(save.data.difficulty);
		};
		artifactPanel.onClose = () -> updateArtifactButtonLabel();

		var font = DefaultFont.get();

		// Real 9-slice form.png background
		var panelBg = new ScaleGrid(assets.uiForm, 8, 8, root);
		panelBg.width = PANEL_W;
		panelBg.height = PANEL_H;

		var header = new Text(assets.cnFont, root);
		header.text = "选择你的器械蓝图";
		header.x = PANEL_W * 0.5;
		header.y = 10;
		header.setScale(0.76);
		header.textAlign = Center;
		header.textColor = 0xFFE680;
		header.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.95};

		subTxt = new Text(assets.cnFont, root);
		subTxt.x = 18;
		subTxt.y = 37;
		subTxt.setScale(0.54);
		subTxt.textColor = 0xD0C8BE;
		subTxt.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.9};

		// Page controls (top-right inside panel header)
		prevPageBg = new ScaleGrid(assets.uiButton, 6, 6, root);
		prevPageBg.setPosition(prevPageX, prevPageY);
		prevPageBg.width = prevPageW;
		prevPageBg.height = prevPageH;
		prevPageTxt = new Text(font, root);
		prevPageTxt.text = "<";
		prevPageTxt.setPosition(prevPageX + prevPageW * 0.5, prevPageY + 4);
		prevPageTxt.textAlign = Center;
		prevPageTxt.textColor = 0xFFFFFF;

		pageTxt = new Text(font, root);
		pageTxt.setPosition(prevPageX + prevPageW + 22, prevPageY + 5);
		pageTxt.textAlign = Center;
		pageTxt.textColor = 0xFFE680;

		nextPageBg = new ScaleGrid(assets.uiButton, 6, 6, root);
		nextPageBg.setPosition(nextPageX, nextPageY);
		nextPageBg.width = nextPageW;
		nextPageBg.height = nextPageH;
		nextPageTxt = new Text(font, root);
		nextPageTxt.text = ">";
		nextPageTxt.setPosition(nextPageX + nextPageW * 0.5, nextPageY + 4);
		nextPageTxt.textAlign = Center;
		nextPageTxt.textColor = 0xFFFFFF;

		// Card grid backdrop (6x3 paginated grid!)
		var innerBg = new Graphics(root);
		innerBg.beginFill(0x16120F, 0.58);
		innerBg.lineStyle(2, 0x3D3128, 0.9);
		innerBg.drawRect(14, 60, PANEL_W - 28, 240);
		innerBg.endFill();

		cardLayer = new Object(root);

		// Info / Tooltip box
		var infoBox = new Graphics(root);
		infoBox.beginFill(0x16120F, 0.72);
		infoBox.lineStyle(2, 0x5A483A, 0.9);
		infoBox.drawRect(14, 308, PANEL_W - 28, 116);
		infoBox.endFill();

		infoTitle = new Text(assets.cnFont, root);
		infoTitle.x = INFO_TEXT_X;
		infoTitle.y = 316;
		infoTitle.setScale(0.64);
		infoTitle.textColor = 0xFFDD66;

		infoDesc = new Text(assets.cnFont, root);
		infoDesc.x = INFO_TEXT_X;
		infoDesc.setScale(0.56);
		infoDesc.textColor = 0xEFEFEF;
		showInfo(stageHeading, stageHint);

		// Bottom Action Bar: [开始战斗] [推荐] [制品/难度] [图鉴]
		startBtnBg = new ScaleGrid(assets.uiButton, 8, 8, root);
		startBtnBg.setPosition(startBtnX, startBtnY);
		startBtnBg.width = startBtnW;
		startBtnBg.height = startBtnH;
		startBtnTxt = new Text(assets.cnFont, root);
		startBtnTxt.text = "开始战斗！";
		startBtnTxt.x = startBtnX + startBtnW * 0.5;
		startBtnTxt.y = startBtnY + 11;
		startBtnTxt.setScale(0.68);
		startBtnTxt.textAlign = Center;
		startBtnTxt.textColor = 0xFFFFFF;
		startBtnTxt.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.95};

		resetBtnBg = new ScaleGrid(assets.uiButton, 8, 8, root);
		resetBtnBg.setPosition(resetBtnX, resetBtnY);
		resetBtnBg.width = resetBtnW;
		resetBtnBg.height = resetBtnH;
		resetBtnTxt = new Text(assets.cnFont, root);
		resetBtnTxt.text = "推荐";
		resetBtnTxt.x = resetBtnX + resetBtnW * 0.5;
		resetBtnTxt.y = resetBtnY + 12;
		resetBtnTxt.setScale(0.62);
		resetBtnTxt.textAlign = Center;
		resetBtnTxt.textColor = 0xFFFFFF;
		resetBtnTxt.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.95};

		artifactBtnBg = new ScaleGrid(assets.uiButton, 8, 8, root);
		artifactBtnBg.setPosition(artifactBtnX, artifactBtnY);
		artifactBtnBg.width = artifactBtnW;
		artifactBtnBg.height = artifactBtnH;
		artifactBtnTxt = new Text(assets.cnFont, root);
		artifactBtnTxt.x = artifactBtnX + artifactBtnW * 0.5;
		artifactBtnTxt.y = artifactBtnY + 12;
		artifactBtnTxt.setScale(0.58);
		artifactBtnTxt.textAlign = Center;
		artifactBtnTxt.textColor = 0xFFE680;
		artifactBtnTxt.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.95};

		almanacBtnBg = new ScaleGrid(assets.uiButton, 8, 8, root);
		almanacBtnBg.setPosition(almanacBtnX, almanacBtnY);
		almanacBtnBg.width = almanacBtnW;
		almanacBtnBg.height = almanacBtnH;
		almanacBtnTxt = new Text(assets.cnFont, root);
		almanacBtnTxt.text = "图鉴";
		almanacBtnTxt.x = almanacBtnX + almanacBtnW * 0.5;
		almanacBtnTxt.y = almanacBtnY + 12;
		almanacBtnTxt.setScale(0.60);
		almanacBtnTxt.textAlign = Center;
		almanacBtnTxt.textColor = 0xAADDFF;
		almanacBtnTxt.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.95};

		rebuildPageCards();
		selectAllDefault();
		updateArtifactButtonLabel();
	}

	/** Returns player's unlocked blueprint slot capacity (6..10, clamped to `LevelHud.MAX_CARD_SLOTS`). */
	public function getMaxBlueprintSlots():Int {
		var s = save.data.blueprintSlots;
		if (s < 6) s = 6;
		if (s > LevelHud.MAX_CARD_SLOTS) s = LevelHud.MAX_CARD_SLOTS;
		return s;
	}

	function getUnlockedDeckIds():Array<String> {
		var out:Array<String> = [];
		for (id in VanillaIDs.ALL_UNLOCKED_CONTRAPTIONS) {
			if (save.isContraptionUnlocked(id) && out.indexOf(id) < 0) {
				out.push(id);
			}
		}
		// Include any extra unlocked contraptions persisted in SaveManager
		for (id in save.data.unlockedContraptions) {
			if (out.indexOf(id) < 0) out.push(id);
		}
		return out;
	}

	function buildCardIcon(id:String, parent:Object):Object {
		if (VanillaIDs.CH1_CONTRAPTIONS.indexOf(id) >= 0) {
			return assets.buildContraptionPreview(id, parent, 36.0);
		}
		var container = new Object(parent);
		var vis = assets.getEntityVisual(id);
		if (vis != null && vis.sprite != null && vis.sprite.length > 0) {
			var t = assets.getSpriteSlice(vis.sprite, vis.slice);
			if (t != null) {
				var c = t.clone();
				c.setCenterRatio(0.5, 0.5);
				var bm = new Bitmap(c, container);
				var maxDim = Math.max(1.0, Math.max(c.width, c.height));
				bm.setScale(36.0 / maxDim);
				return container;
			}
		}
		return assets.buildContraptionPreview(id, parent, 36.0);
	}

	function rebuildPageCards():Void {
		cardLayer.removeChildren();
		visibleDeck.resize(0);

		var unlocked = getUnlockedDeckIds();
		totalPages = Std.int(Math.max(1, Math.ceil(unlocked.length / CARDS_PER_PAGE)));
		if (currentPage >= totalPages) currentPage = totalPages - 1;
		if (currentPage < 0) currentPage = 0;

		var showPaging = totalPages > 1;
		prevPageBg.visible = prevPageTxt.visible = nextPageBg.visible = nextPageTxt.visible = pageTxt.visible = showPaging;
		pageTxt.text = '${currentPage + 1}/$totalPages';

		var font = DefaultFont.get();
		var cardW = 52.0;
		var cardH = 70.0;
		var gapX = 10.0;
		var gapY = 8.0;
		var startX = 24.0;
		var startY = 67.0;

		var startIdx = currentPage * CARDS_PER_PAGE;
		var endIdx = Std.int(Math.min(unlocked.length, startIdx + CARDS_PER_PAGE));

		for (i in startIdx...endIdx) {
			var localIdx = i - startIdx;
			var id = unlocked[i];
			var def = engine.getEntityDefinition(id);
			var vis = assets.getEntityVisual(id);
			var cost = def != null ? def.getCost() : 50;
			var dispName = (vis != null && vis.name != null && vis.name.length > 0) ? vis.name : id.substr(id.indexOf(":") + 1).toUpperCase();
			var desc = CONTRAPTION_DESCS.exists(id) ? CONTRAPTION_DESCS.get(id) : '消耗 $cost 能量放置 $dispName。';
			var isUpgrade = VanillaIDs.STORE_UPGRADE_CONTRAPTIONS.indexOf(id) >= 0
				|| (def != null && def.properties.getID("mvz2:upgradeFrom") != null);

			var colIdx = localIdx % GRID_COLS;
			var rowIdx = Std.int(localIdx / GRID_COLS);
			var cx = startX + colIdx * (cardW + gapX);
			var cy = startY + rowIdx * (cardH + gapY);

			var cRoot = new Object(cardLayer);
			var frameTile = if (id == VanillaIDs.COMMAND_BLOCK && commandCardTile != null) commandCardTile
				else if (isUpgrade && upgradeCardTile != null) upgradeCardTile
				else assets.uiCard;

			var bg = new Bitmap(frameTile, cRoot);
			bg.setPosition(cx, cy);
			bg.scaleX = cardW / Math.max(1.0, frameTile.width);
			bg.scaleY = cardH / Math.max(1.0, frameTile.height);

			var icon = buildCardIcon(id, cRoot);
			icon.setPosition(cx + cardW * 0.5, cy + cardH * 0.48);

			var costTxt = new Text(font, cRoot);
			costTxt.text = Std.string(cost);
			costTxt.x = cx + cardW * 0.5;
			costTxt.y = cy + cardH - 13;
			costTxt.textAlign = Center;
			costTxt.textColor = 0x1A1A1A;

			var dim = new Graphics(cRoot);

			visibleDeck.push({
				id: id,
				name: dispName,
				desc: desc,
				cost: cost,
				isUpgrade: isUpgrade,
				x: cx,
				y: cy,
				w: cardW,
				h: cardH,
				cardRoot: cRoot,
				bg: bg,
				icon: icon,
				dim: dim,
				costTxt: costTxt
			});
		}

		refreshCardDimming();
	}

	function updateArtifactButtonLabel():Void {
		var artCnt = save.data.equippedArtifacts.length;
		var curCnt = save.data.activeCurses.length;
		if (artifactPanel.isOpen) {
			artifactBtnTxt.text = "收起面板";
		} else if (artCnt > 0 || curCnt > 0) {
			artifactBtnTxt.text = '制品($artCnt)';
		} else {
			artifactBtnTxt.text = "制品难度";
		}
	}

	function showInfo(title:String, description:String):Void {
		infoTitle.text = title;
		infoDesc.y = Math.ceil(infoTitle.y + infoTitle.textHeight * infoTitle.scaleY + 4);
		infoDesc.text = assets.wrapCnText(description, INFO_TEXT_WIDTH, infoDesc.scaleX);
	}

	public function setStageContext(areaId:String, stageTitle:String):Void {
		currentAreaId = AreaMechanics.normalizeAreaId(areaId);
		stageHeading = assets.wrapCnText(stageTitle, INFO_TEXT_WIDTH, infoTitle.scaleX);
		stageHint = switch (currentAreaId) {
			case AreaMechanics.AREA_HALLOWEEN:
				"黑夜关卡！建议携带月光传感器、小型发射器与萤石来显形幽灵。";
			case AreaMechanics.AREA_DREAM, AreaMechanics.AREA_NIGHTMARE:
				"水池地形！建议携带睡莲、漩涡漏斗或水生器械守护中路。";
			case AreaMechanics.AREA_CASTLE:
				"屋顶斜坡！建议携带木质/石质投掷器越过斜坡障碍。";
			case AreaMechanics.AREA_MAUSOLEUM, AreaMechanics.AREA_MAUSOLEUM_MINIGAME:
				"大祀庙夜晚！注意携带照明与反制亡灵召唤的防线器械。";
			case AreaMechanics.AREA_SHIP:
				"圣辇船高空！建议携带弹性云、三联发射器与防空烟花应对飞行怪物。";
			case AreaMechanics.AREA_PALACE:
				"地灵殿深处！防备蓝图封印并准备好高爆发与控场器械。";
			case AreaMechanics.AREA_MOUNTAIN:
				"妖怪之山激流！建议携带睡莲、寒冰发射器与稳固防线抵御水流。";
			default:
				"悬停器械查看详情，点击卡牌加入顶部蓝图槽后开始战斗！";
		};
		showInfo(stageHeading, stageHint);
		rebuildPageCards();
		selectAllDefault();
	}

	public function selectAllDefault():Void {
		chosenIds.resize(0);
		var maxSlots = getMaxBlueprintSlots();

		var preferred:Array<String> = switch (currentAreaId) {
			case AreaMechanics.AREA_HALLOWEEN: [
				VanillaIDs.MOONLIGHT_SENSOR, VanillaIDs.SMALL_DISPENSER, VanillaIDs.DISPENSER,
				VanillaIDs.GLOWSTONE, VanillaIDs.OBSIDIAN, VanillaIDs.TNT, VanillaIDs.MINE_TNT
			];
			case AreaMechanics.AREA_DREAM, AreaMechanics.AREA_NIGHTMARE: [
				VanillaIDs.FURNACE, VanillaIDs.LILY_PAD, VanillaIDs.DISPENSER,
				VanillaIDs.DRIVENSER, VanillaIDs.OBSIDIAN, VanillaIDs.VORTEX_HOPPER, VanillaIDs.TNT
			];
			case AreaMechanics.AREA_CASTLE: [
				VanillaIDs.MOONLIGHT_SENSOR, VanillaIDs.WOODEN_DROPPER, VanillaIDs.STONE_DROPPER,
				VanillaIDs.GLOWSTONE, VanillaIDs.OBSIDIAN, VanillaIDs.SPIKE_BLOCK, VanillaIDs.TNT
			];
			case AreaMechanics.AREA_MAUSOLEUM, AreaMechanics.AREA_MAUSOLEUM_MINIGAME: [
				VanillaIDs.MOONLIGHT_SENSOR, VanillaIDs.SMALL_DISPENSER, VanillaIDs.DISPENSER,
				VanillaIDs.LIGHTNING_ORB, VanillaIDs.OBSIDIAN, VanillaIDs.HELLFIRE, VanillaIDs.TNT
			];
			case AreaMechanics.AREA_SHIP: [
				VanillaIDs.FURNACE, VanillaIDs.ELASTIC_CLOUD, VanillaIDs.TRIPLENSER,
				VanillaIDs.FIREWORK_DISPENSER, VanillaIDs.OBSIDIAN, VanillaIDs.WOODEN_FAN, VanillaIDs.TNT
			];
			case AreaMechanics.AREA_PALACE: [
				VanillaIDs.MOONLIGHT_SENSOR, VanillaIDs.SMALL_DISPENSER, VanillaIDs.GRAVELPULT,
				VanillaIDs.OBSIDIAN, VanillaIDs.COOLING_CELL, VanillaIDs.STONE_EYE, VanillaIDs.TNT
			];
			case AreaMechanics.AREA_MOUNTAIN: [
				VanillaIDs.FURNACE, VanillaIDs.LILY_PAD, VanillaIDs.FREEZENSER,
				VanillaIDs.DISPENSER, VanillaIDs.OBSIDIAN, VanillaIDs.NESTING_TNT, VanillaIDs.TNT
			];
			default: VanillaIDs.PROLOGUE_STARTERS.copy();
		};

		for (id in preferred) {
			if (chosenIds.length >= maxSlots) break;
			if (save.isContraptionUnlocked(id) && chosenIds.indexOf(id) < 0) chosenIds.push(id);
		}
		for (id in VanillaIDs.PROLOGUE_STARTERS) {
			if (chosenIds.length >= maxSlots) break;
			if (save.isContraptionUnlocked(id) && chosenIds.indexOf(id) < 0) chosenIds.push(id);
		}

		refreshCardDimming();
		if (onSelectionChanged != null) onSelectionChanged(chosenIds);
	}

	public function open():Void {
		isOpen = true;
		root.visible = true;
		// Sync ArtifactSelectorPanel with SaveManager
		artifactPanel.maxArtifactSlots = save.data.artifactSlots > 0 ? save.data.artifactSlots : 1;
		artifactPanel.setEquippedArtifacts(save.data.equippedArtifacts);
		artifactPanel.setActiveCurses(save.data.activeCurses);
		artifactPanel.setDifficulty(save.data.difficulty);
		engine.equippedArtifacts = save.data.equippedArtifacts.copy();
		engine.activeCurses = save.data.activeCurses.copy();
		engine.difficulty = save.data.difficulty;
		rebuildPageCards();
		updateArtifactButtonLabel();
	}

	public function close():Void {
		isOpen = false;
		if (artifactPanel.isOpen) artifactPanel.close();
		updateArtifactButtonLabel();
	}

	public function forceHide():Void {
		isOpen = false;
		slideProgress = 0.0;
		root.visible = false;
		artifactPanel.forceHide();
		updateArtifactButtonLabel();
	}

	public function toggleArtifactPanel():Bool {
		if (!isOpen) return false;
		if (artifactPanel.isOpen) {
			artifactPanel.close();
		} else {
			artifactPanel.maxArtifactSlots = save.data.artifactSlots > 0 ? save.data.artifactSlots : 1;
			artifactPanel.setEquippedArtifacts(save.data.equippedArtifacts);
			artifactPanel.setActiveCurses(save.data.activeCurses);
			artifactPanel.setDifficulty(save.data.difficulty);
			artifactPanel.open();
		}
		updateArtifactButtonLabel();
		return artifactPanel.isOpen;
	}

	public function removeChosenByIndex(idx:Int):Bool {
		if (!isOpen || idx < 0 || idx >= chosenIds.length) return false;
		chosenIds.splice(idx, 1);
		refreshCardDimming();
		if (onSelectionChanged != null) onSelectionChanged(chosenIds);
		return true;
	}

	function refreshCardDimming():Void {
		var maxSlots = getMaxBlueprintSlots();
		subTxt.text = '已选 ${chosenIds.length} / $maxSlots  (点击蓝图加入或移出)';
		for (c in visibleDeck) {
			var chosen = chosenIds.indexOf(c.id) >= 0;
			c.dim.clear();
			if (chosen) {
				c.dim.beginFill(0x000000, 0.52);
				c.dim.drawRect(c.x, c.y, c.w, c.h);
				c.dim.endFill();
				c.dim.lineStyle(2, 0x66EE88, 0.90);
				c.dim.drawRect(c.x, c.y, c.w, c.h);
			}
		}
	}

	public function handleWheel(delta:Float, ?mx:Float, ?my:Float):Void {
		if (!isOpen) return;
		if (artifactPanel.isOpen && mx != null && mx >= 450) {
			artifactPanel.handleWheel(delta, mx, my);
			return;
		}
		if (totalPages <= 1) return;
		if (delta > 0 && currentPage < totalPages - 1) {
			currentPage++;
			rebuildPageCards();
		} else if (delta < 0 && currentPage > 0) {
			currentPage--;
			rebuildPageCards();
		}
	}

	public function handleEscape():Bool {
		if (artifactPanel.isOpen) {
			artifactPanel.close();
			updateArtifactButtonLabel();
			return true;
		}
		return false;
	}

	public function handleClick(mx:Float, my:Float):String {
		if (!isOpen || slideProgress < 0.8) return "";

		// Forward clicks inside the companion ArtifactSelectorPanel first
		if (artifactPanel.isOpen) {
			var artRes = artifactPanel.handleClick(mx, my);
			if (artRes != "") {
				updateArtifactButtonLabel();
				return artRes;
			}
		}

		var lx = mx - root.x;
		var ly = my - root.y;

		// Pagination arrows
		if (totalPages > 1) {
			if (lx >= prevPageX && lx <= prevPageX + prevPageW && ly >= prevPageY && ly <= prevPageY + prevPageH) {
				if (currentPage > 0) {
					currentPage--;
					rebuildPageCards();
					return "paper";
				}
				return "buzzer";
			}
			if (lx >= nextPageX && lx <= nextPageX + nextPageW && ly >= nextPageY && ly <= nextPageY + nextPageH) {
				if (currentPage < totalPages - 1) {
					currentPage++;
					rebuildPageCards();
					return "paper";
				}
				return "buzzer";
			}
		}

		// Catalog cards on current page
		var maxSlots = getMaxBlueprintSlots();
		for (c in visibleDeck) {
			if (lx >= c.x && lx <= c.x + c.w && ly >= c.y && ly <= c.y + c.h) {
				var idx = chosenIds.indexOf(c.id);
				if (idx >= 0) {
					chosenIds.splice(idx, 1);
				} else if (chosenIds.length < maxSlots) {
					chosenIds.push(c.id);
				} else {
					return "buzzer";
				}
				refreshCardDimming();
				if (onSelectionChanged != null) onSelectionChanged(chosenIds);
				return "paper";
			}
		}

		// Start Battle button
		if (lx >= startBtnX && lx <= startBtnX + startBtnW && ly >= startBtnY && ly <= startBtnY + startBtnH) {
			if (chosenIds.length > 0) {
				if (artifactPanel.isOpen) artifactPanel.close();
				if (onConfirmStart != null) onConfirmStart(chosenIds);
				return "pick";
			}
			return "buzzer";
		}

		// Recommended Preset button
		if (lx >= resetBtnX && lx <= resetBtnX + resetBtnW && ly >= resetBtnY && ly <= resetBtnY + resetBtnH) {
			selectAllDefault();
			return "paper";
		}

		// Artifacts / Curses / Difficulty drawer toggle button
		if (lx >= artifactBtnX && lx <= artifactBtnX + artifactBtnW && ly >= artifactBtnY && ly <= artifactBtnY + artifactBtnH) {
			toggleArtifactPanel();
			return "paper";
		}

		// Almanac quick-open button
		if (lx >= almanacBtnX && lx <= almanacBtnX + almanacBtnW && ly >= almanacBtnY && ly <= almanacBtnY + almanacBtnH) {
			if (onOpenAlmanac != null) onOpenAlmanac();
			return "paper";
		}

		return "";
	}

	public function update(dt:Float, mx:Float, my:Float):Void {
		artifactPanel.update(dt, mx, my);

		var target = isOpen ? 1.0 : 0.0;
		slideProgress += (target - slideProgress) * Math.min(1.0, dt * 8.5);
		if (!isOpen && slideProgress < 0.01) {
			slideProgress = 0.0;
			root.visible = false;
			return;
		}
		root.visible = true;
		var ease = 1.0 - (1.0 - slideProgress) * (1.0 - slideProgress);
		root.x = (-PANEL_W - 24) + (PANEL_W + 40) * ease;

		if (!isOpen) return;
		var lx = mx - root.x;
		var ly = my - root.y;

		// Button hover highlights
		var canStart = chosenIds.length > 0;
		var hoverStart = lx >= startBtnX && lx <= startBtnX + startBtnW && ly >= startBtnY && ly <= startBtnY + startBtnH;
		startBtnBg.tile = !canStart ? assets.uiButtonDisabled : (hoverStart ? assets.uiButtonHighlight : assets.uiButton);

		var hoverReset = lx >= resetBtnX && lx <= resetBtnX + resetBtnW && ly >= resetBtnY && ly <= resetBtnY + resetBtnH;
		resetBtnBg.tile = hoverReset ? assets.uiButtonHighlight : assets.uiButton;

		var hoverArt = lx >= artifactBtnX && lx <= artifactBtnX + artifactBtnW && ly >= artifactBtnY && ly <= artifactBtnY + artifactBtnH;
		artifactBtnBg.tile = (hoverArt || artifactPanel.isOpen) ? assets.uiButtonHighlight : assets.uiButton;

		var hoverAlm = lx >= almanacBtnX && lx <= almanacBtnX + almanacBtnW && ly >= almanacBtnY && ly <= almanacBtnY + almanacBtnH;
		almanacBtnBg.tile = hoverAlm ? assets.uiButtonHighlight : assets.uiButton;

		if (totalPages > 1) {
			var hoverPrev = lx >= prevPageX && lx <= prevPageX + prevPageW && ly >= prevPageY && ly <= prevPageY + prevPageH;
			prevPageBg.tile = currentPage <= 0 ? assets.uiButtonDisabled : (hoverPrev ? assets.uiButtonHighlight : assets.uiButton);
			var hoverNext = lx >= nextPageX && lx <= nextPageX + nextPageW && ly >= nextPageY && ly <= nextPageY + nextPageH;
			nextPageBg.tile = currentPage >= totalPages - 1 ? assets.uiButtonDisabled : (hoverNext ? assets.uiButtonHighlight : assets.uiButton);
		}

		// Hover card description
		for (c in visibleDeck) {
			if (lx >= c.x && lx <= c.x + c.w && ly >= c.y && ly <= c.y + c.h) {
				var upgTag = c.isUpgrade ? "【升级】" : "";
				showInfo('${c.name}$upgTag  (消耗: ${c.cost})', c.desc);
				return;
			}
		}
		showInfo(stageHeading, stageHint);
	}
}
