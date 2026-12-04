package mvz2.heaps;

import h2d.Bitmap;
import h2d.Graphics;
import h2d.Object;
import h2d.ScaleGrid;
import h2d.Text;
import h2d.Tile;
import mvz2.data.MetaCatalog;
import mvz2.vanilla.VanillaIDs;

enum StageResultMode {
	None;
	Victory;
	GameOver;
	Note;
	EndlessRecord;
}

typedef NoteMetaDef = {
	id:String,
	sprite:String,
	background:String,
	flipSprite:String,
	canFlip:Bool
};

typedef ResultActionBtn = {
	id:String,
	x:Float,
	y:Float,
	w:Float,
	h:Float,
	bg:ScaleGrid,
	txt:Text
};

/**
 * 1:1 MVZ2 Stage Result Overlay (Victory / Unlock Card / Game Over / Chapter Notes / Endless Flag Record):
 *   - openVictory(...): Stage clear banner, sunburst showcase for newly unlocked Contraption blueprint / Artifact /
 *     Map / Trophy with real sprites & MetaCatalog Chinese names/descriptions, difficulty medal, and money bonus.
 *   - openGameOver(...): Dramatic MVZ2 lose.png ("THE ZOMBIES ATE YOUR BRAINS!") entrance + Retry / Return Map
 *     + optional Endless flag record summary.
 *   - openNote(noteId, ...): Exact Note.prefab tiled chapter backdrop + centered note art from metas/notes.xml
 *     with front/back flip support (help_front <-> help_back) and Continue button.
 *   - openEndlessRecord(...): Dedicated Endless Mode flag milestone / high-score summary overlay.
 */
class StageResultUI {
	static inline final VIEW_W:Float = LevelRenderer.VIEW_WIDTH;
	static inline final VIEW_H:Float = LevelRenderer.VIEW_HEIGHT;

	public final root:Object;
	final assets:AssetBank;
	final catalog:MetaCatalog;
	final audio:AudioPlayer;

	final backdropLayer:Object;
	final cardLayer:Object;
	final previewMount:Object;
	final haloGfx:Graphics;
	final loseMount:Object;
	final buttonsLayer:Object;
	final buttons:Array<ResultActionBtn> = [];

	final notesById:Map<String, NoteMetaDef> = new Map();
	final dynTileCache:Map<String, Null<Tile>> = new Map();

	public var isOpen:Bool = false;
	public var mode:StageResultMode = None;

	// Callbacks
	public var onContinue:Null<Void->Void> = null;
	public var onRetry:Null<Void->Void> = null;
	public var onReturnMap:Null<Void->Void> = null;
	public var onClose:Null<Void->Void> = null;

	var animTime:Float = 0.0;
	var previewBaseY:Float = 248.0;
	var activeNote:Null<NoteMetaDef> = null;
	var noteFlipped:Bool = false;
	var noteBm:Null<Bitmap> = null;

	public function new(assets:AssetBank, catalog:MetaCatalog, audio:AudioPlayer, parent:Object) {
		this.assets = assets;
		this.catalog = catalog;
		this.audio = audio;
		this.root = new Object(parent);
		this.root.visible = false;

		catalog.loadAll(assets.readText);
		loadNotesMeta();

		backdropLayer = new Object(root);
		cardLayer = new Object(root);
		haloGfx = new Graphics(root);
		previewMount = new Object(root);
		loseMount = new Object(root);
		buttonsLayer = new Object(root);
	}

	function loadNotesMeta():Void {
		try {
			var xmlStr = assets.readText("metas/notes.xml");
			if (xmlStr != null && xmlStr.length > 0) {
				var rootEl = Xml.parse(xmlStr).firstElement();
				for (nEl in rootEl.elementsNamed("note")) {
					var id = nEl.get("id");
					if (id == null || id.length == 0) continue;
					var spr = nEl.get("sprite") != null ? nEl.get("sprite") : ('note/$id');
					var bg = nEl.get("background") != null ? nEl.get("background") : "note/background_day";
					var flipSpr = nEl.get("flipSprite") != null ? nEl.get("flipSprite") : "";
					var canFlip = (nEl.get("canFlip") == "true") || flipSpr.length > 0;
					notesById.set(id, {id: id, sprite: spr, background: bg, flipSprite: flipSpr, canFlip: canFlip});
					notesById.set('mvz2:$id', {id: id, sprite: spr, background: bg, flipSprite: flipSpr, canFlip: canFlip});
				}
			}
		} catch (_:Dynamic) {}

		// Defensive fallbacks for all 8 chapter notes + help
		for (ch in ["prologue", "halloween", "dream", "castle", "mausoleum", "ship", "palace", "mountain"]) {
			if (!notesById.exists(ch)) {
				var bgKey = ch == "prologue" ? "note/background_day" : 'note/background_$ch';
				var def:NoteMetaDef = {id: ch, sprite: 'note/$ch', background: bgKey, flipSprite: "", canFlip: false};
				notesById.set(ch, def);
				notesById.set('mvz2:$ch', def);
			}
		}
		if (!notesById.exists("help")) {
			var h:NoteMetaDef = {id: "help", sprite: "note/help_front", background: "note/background_day", flipSprite: "note/help_back", canFlip: true};
			notesById.set("help", h);
			notesById.set("mvz2:help", h);
		}
	}

	function clearAllLayers():Void {
		backdropLayer.removeChildren();
		cardLayer.removeChildren();
		haloGfx.clear();
		previewMount.removeChildren();
		loseMount.removeChildren();
		buttonsLayer.removeChildren();
		buttons.resize(0);
		noteBm = null;
		activeNote = null;
		noteFlipped = false;
	}

	/**
	 * Opens the 1:1 Stage Clear Victory & Reward Unlock Card.
	 * `rewardKind`: "contraption" | "artifact" | "map" | "trophy" | ""
	 */
	public function openVictory(
		stageTitle:String,
		?rewardId:String,
		?rewardKind:String,
		?moneyEarned:Int,
		?difficultyId:String,
		?customName:String,
		?customDesc:String
	):Void {
		clearAllLayers();
		mode = Victory;
		isOpen = true;
		root.visible = true;
		animTime = 0.0;

		var dim = new Graphics(backdropLayer);
		dim.beginFill(0x0A0806, 0.74);
		dim.drawRect(0, 0, VIEW_W, VIEW_H);
		dim.endFill();

		// 9-slice Victory Form
		var form = new ScaleGrid(assets.uiForm, 10, 10, cardLayer);
		form.setPosition(182, 56);
		form.width = 660;
		form.height = 488;

		var title = new Text(assets.cnFont, cardLayer);
		title.text = stageTitle.length > 0 ? '关卡胜利 — $stageTitle' : "关卡胜利！";
		title.setPosition(VIEW_W * 0.5, 78);
		title.setScale(0.92);
		title.textAlign = Center;
		title.textColor = 0xFFE680;
		title.dropShadow = {dx: 2, dy: 2, color: 0x000000, alpha: 0.95};

		// Optional difficulty & money bonus ribbon
		var badgeParts:Array<String> = [];
		if (difficultyId != null && difficultyId.length > 0) {
			var dl = switch (MetaCatalog.normalizeId(difficultyId)) {
				case "mvz2:easy": "难度：简单";
				case "mvz2:hard": "难度：困难";
				default: "难度：普通";
			};
			badgeParts.push(dl);
		}
		if (moneyEarned != null && moneyEarned > 0) {
			badgeParts.push('获得金钱：+${MetaCatalog.formatNumberCommas(moneyEarned)}');
		}
		if (badgeParts.length > 0) {
			var subRibbon = new Text(assets.cnFont, cardLayer);
			subRibbon.text = badgeParts.join("   ·   ");
			subRibbon.setPosition(VIEW_W * 0.5, 114);
			subRibbon.setScale(0.62);
			subRibbon.textAlign = Center;
			subRibbon.textColor = 0x8EF2A8;
		}

		// Showcase recess box
		var box = new Graphics(cardLayer);
		box.beginFill(0x16120F, 0.85);
		box.lineStyle(2, 0xE6C068, 0.92);
		box.drawRoundedRect(422, 146, 180, 164, 8);
		box.endFill();

		previewBaseY = 228.0;
		previewMount.setPosition(VIEW_W * 0.5, previewBaseY);

		var normId = rewardId != null && rewardId.length > 0 ? MetaCatalog.normalizeId(rewardId) : "";
		var kind = rewardKind != null ? rewardKind : inferRewardKind(normId);
		var dispName = customName != null ? customName : "";
		var dispDesc = customDesc != null ? customDesc : "";

		if (kind == "contraption" && normId.length > 0) {
			buildVictoryContraptionPreview(normId);
			var ent = catalog.entities.get(normId);
			var alm = catalog.almanacById.get('contraptions:$normId');
			if (dispName.length == 0) {
				var nm = ent != null ? ent.name : (alm != null ? alm.name : MetaCatalog.stripNamespace(normId));
				dispName = '解锁新器械蓝图：$nm';
			}
			if (dispDesc.length == 0) {
				var header = alm != null ? catalog.resolveAlmanacText(alm.header, alm) : (ent != null ? ent.tooltip : "已加入选卡蓝图库！");
				var statLine = ent != null ? ('花费：${ent.cost} · 冷却：${MetaCatalog.getRechargeLabel(ent.rechargeId)}') : "";
				dispDesc = statLine.length > 0 ? '$header\n$statLine' : header;
			}
		} else if (kind == "artifact" && normId.length > 0) {
			buildVictoryArtifactPreview(normId);
			var art = catalog.artifactsById.get(normId);
			if (dispName.length == 0) {
				var nm = art != null ? art.name : MetaCatalog.stripNamespace(normId);
				dispName = '获得新制品：$nm';
			}
			if (dispDesc.length == 0) {
				dispDesc = art != null ? art.tooltip : "可在选卡界面的制品栏中装备生效！";
			}
		} else if (kind == "map") {
			var bm = new Bitmap(assets.mapPickupTile, previewMount);
			bm.setScale(2.5);
			if (dispName.length == 0) dispName = "获得神秘道具：藏宝图？";
			if (dispDesc.length == 0) dispDesc = "点击继续查看纸条并推进主线剧情！";
		} else {
			var sh = new Bitmap(assets.starshardHalloween != null ? assets.starshardHalloween : assets.starshardDefault, previewMount);
			sh.setScale(2.6);
			if (dispName.length == 0) dispName = "本关挑战完成！";
			if (dispDesc.length == 0) dispDesc = "进度已自动保存，准备好迎接下一场冒险吧！";
		}

		var nameTxt = new Text(assets.cnFont, cardLayer);
		nameTxt.text = assets.wrapCnText(dispName, 580.0, 0.84);
		nameTxt.setPosition(VIEW_W * 0.5, 326);
		nameTxt.setScale(0.84);
		nameTxt.textAlign = Center;
		nameTxt.textColor = 0x88FF9E;
		nameTxt.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.95};

		var descTxt = new Text(assets.cnFont, cardLayer);
		descTxt.text = assets.wrapCnText(dispDesc, 560.0, 0.64);
		descTxt.setPosition(VIEW_W * 0.5, 366);
		descTxt.setScale(0.64);
		descTxt.lineSpacing = 4;
		descTxt.textAlign = Center;
		descTxt.textColor = 0xEFE8DC;

		addResultBtn("continue", 282, 466, 220, 48, "继续冒险", 0xAAFF99);
		addResultBtn("map", 522, 466, 220, 48, "返回大地图", 0xFFFFFF);

		audio.playSfx(assets.sounds.exists("final_item") ? "final_item" : "win_music");
	}

	/**
	 * Opens the 1:1 Game Over overlay ("THE ZOMBIES ATE YOUR BRAINS!" / lose.png + Retry / Return Map).
	 */
	public function openGameOver(
		?stageTitle:String,
		?reasonText:String,
		?isEndless:Bool,
		?flagsCleared:Int,
		?bestFlags:Int
	):Void {
		clearAllLayers();
		mode = GameOver;
		isOpen = true;
		root.visible = true;
		animTime = 0.0;

		var dim = new Graphics(backdropLayer);
		dim.beginFill(0x140406, 0.80);
		dim.drawRect(0, 0, VIEW_W, VIEW_H);
		dim.endFill();

		// Real MVZ2 lose.png ("THE ZOMBIES ATE YOUR BRAINS!")
		loseMount.setPosition(VIEW_W * 0.5, 206);
		var loseTile = assets.uiLose != null ? assets.uiLose : tryLoadDynTile("sprites/ui/level/lose.png");
		if (loseTile != null) {
			var ct = loseTile.clone();
			ct.setCenterRatio(0.5, 0.5);
			var bm = new Bitmap(ct, loseMount);
			var sc = Math.min(540.0 / Math.max(1.0, ct.width), 250.0 / Math.max(1.0, ct.height));
			bm.setScale(sc);
		} else {
			var fallback = new Text(assets.cnFont, loseMount);
			fallback.text = "僵尸吃掉了你的脑子！";
			fallback.textAlign = Center;
			fallback.setScale(1.4);
			fallback.textColor = 0x55E655;
		}

		// Subtitle & optional Endless flag record card
		var subBox = new Graphics(cardLayer);
		subBox.beginFill(0x1B0C10, 0.88);
		subBox.lineStyle(2, 0x8F2836, 0.92);
		subBox.drawRoundedRect(232, 344, 560, 108, 8);
		subBox.endFill();

		var mainReason = (reasonText != null && reasonText.length > 0) ? reasonText : "僵尸吃掉了你的脑子！";
		var rTxt = new Text(assets.cnFont, cardLayer);
		rTxt.text = assets.wrapCnText(mainReason, 520.0, 0.80);
		rTxt.setPosition(VIEW_W * 0.5, 360);
		rTxt.setScale(0.80);
		rTxt.textAlign = Center;
		rTxt.textColor = 0xFF9E9E;
		rTxt.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.95};

		var detailLine = "";
		if (isEndless == true) {
			var fl = flagsCleared != null ? flagsCleared : 0;
			var bf = bestFlags != null ? bestFlags : fl;
			var rec = (fl >= bf && fl > 0) ? "  【新纪录！】" : "";
			detailLine = '无尽生存波次：坚持了 $fl 面旗帜 · 最高纪录：$bf 面旗帜$rec';
		} else if (stageTitle != null && stageTitle.length > 0) {
			detailLine = '当前关卡：$stageTitle — 调整蓝图搭配后再战一次吧！';
		} else {
			detailLine = "调整蓝图搭配后再战一次吧！";
		}

		var dTxt = new Text(assets.cnFont, cardLayer);
		dTxt.text = assets.wrapCnText(detailLine, 520.0, 0.62);
		dTxt.setPosition(VIEW_W * 0.5, 404);
		dTxt.setScale(0.62);
		dTxt.textAlign = Center;
		dTxt.textColor = 0xEFE2D6;

		addResultBtn("retry", 282, 476, 220, 48, "再试一次", 0xFFE680);
		addResultBtn("map", 522, 476, 220, 48, "返回大地图", 0xFFFFFF);

		audio.playSfx(assets.sounds.exists("lose_music") ? "lose_music" : "scream");
	}

	/**
	 * Opens the 1:1 MVZ2 Chapter Note Viewer (Note.prefab + metas/notes.xml).
	 */
	public function openNote(noteId:String, ?buttonLabel:String):Void {
		clearAllLayers();
		mode = Note;
		isOpen = true;
		root.visible = true;
		animTime = 0.0;

		var cleanId = MetaCatalog.stripNamespace(noteId);
		var def = notesById.get(noteId);
		if (def == null) def = notesById.get(cleanId);
		if (def == null) {
			def = {id: cleanId, sprite: 'note/$cleanId', background: "note/background_day", flipSprite: "", canFlip: false};
		}
		activeNote = def;
		noteFlipped = false;

		// 1. Tiled chapter note background (exact Note.prefab tiled backdrop!)
		var bgTile = loadNoteTile(def.background);
		if (bgTile != null) {
			var tw = Math.max(16.0, bgTile.width);
			var th = Math.max(16.0, bgTile.height);
			var cols = Math.ceil(VIEW_W / tw) + 1;
			var rows = Math.ceil(VIEW_H / th) + 1;
			for (r in 0...rows) {
				for (c in 0...cols) {
					var bm = new Bitmap(bgTile, backdropLayer);
					bm.setPosition(c * tw, r * th);
				}
			}
		} else {
			var g = new Graphics(backdropLayer);
			g.beginFill(0x1E261C, 1.0);
			g.drawRect(0, 0, VIEW_W, VIEW_H);
			g.endFill();
		}

		// 2. Large centered Note parchment sprite
		showActiveNoteSprite();

		var btnText = (buttonLabel != null && buttonLabel.length > 0) ? buttonLabel : "继续";
		if (def.canFlip && def.flipSprite.length > 0) {
			addResultBtn("flip", 252, 532, 200, 44, "翻面查看", 0xFFE680);
			addResultBtn("continue", 476, 532, 296, 44, btnText, 0xAAFF99);
		} else {
			addResultBtn("continue", 322, 532, 380, 44, btnText, 0xFFFFFF);
		}

		audio.playSfx("paper");
	}

	/**
	 * Opens the dedicated Endless Mode Flag Record / Milestone overlay.
	 */
	public function openEndlessRecord(
		stageTitle:String,
		flagsCleared:Int,
		bestFlags:Int,
		?moneyEarned:Int,
		?canContinueEndless:Bool
	):Void {
		clearAllLayers();
		mode = EndlessRecord;
		isOpen = true;
		root.visible = true;
		animTime = 0.0;

		var dim = new Graphics(backdropLayer);
		dim.beginFill(0x0B0912, 0.78);
		dim.drawRect(0, 0, VIEW_W, VIEW_H);
		dim.endFill();

		var form = new ScaleGrid(assets.uiForm, 10, 10, cardLayer);
		form.setPosition(202, 76);
		form.width = 620;
		form.height = 448;

		var title = new Text(assets.cnFont, cardLayer);
		title.text = '无尽挑战记录 — $stageTitle';
		title.setPosition(VIEW_W * 0.5, 100);
		title.setScale(0.90);
		title.textAlign = Center;
		title.textColor = 0xFFE680;
		title.dropShadow = {dx: 2, dy: 2, color: 0x000000, alpha: 0.95};

		var isNewBest = flagsCleared >= bestFlags && flagsCleared > 0;
		var statBox = new Graphics(cardLayer);
		statBox.beginFill(0x171210, 0.88);
		statBox.lineStyle(2, isNewBest ? 0xFFD95A : 0x7A5E3E, 0.95);
		statBox.drawRoundedRect(262, 152, 500, 212, 8);
		statBox.endFill();

		// Flag icon
		if (assets.uiProgressBanner != null) {
			var flBm = new Bitmap(assets.uiProgressBanner, cardLayer);
			flBm.setPosition(VIEW_W * 0.5, 224);
			flBm.setScale(2.6);
		}

		var countTxt = new Text(assets.cnFont, cardLayer);
		countTxt.text = '已完成 $flagsCleared 面旗帜';
		countTxt.setPosition(VIEW_W * 0.5, 236);
		countTxt.setScale(1.05);
		countTxt.textAlign = Center;
		countTxt.textColor = 0xFFE87A;
		countTxt.dropShadow = {dx: 2, dy: 2, color: 0x000000, alpha: 0.95};

		var recTxt = new Text(assets.cnFont, cardLayer);
		var bestDisplay = bestFlags > flagsCleared ? bestFlags : flagsCleared;
		recTxt.text = isNewBest ? '历史最高：$bestDisplay 面旗帜   【新纪录！】' : '历史最高：$bestDisplay 面旗帜';
		recTxt.setPosition(VIEW_W * 0.5, 286);
		recTxt.setScale(0.70);
		recTxt.textAlign = Center;
		recTxt.textColor = isNewBest ? 0x88FF9E : 0xDCD2C2;

		if (moneyEarned != null && moneyEarned > 0) {
			var mTxt = new Text(assets.cnFont, cardLayer);
			mTxt.text = '本轮获得金钱：+${MetaCatalog.formatNumberCommas(moneyEarned)}';
			mTxt.setPosition(VIEW_W * 0.5, 322);
			mTxt.setScale(0.66);
			mTxt.textAlign = Center;
			mTxt.textColor = 0xFFE680;
		}

		if (canContinueEndless == true) {
			addResultBtn("continue", 242, 434, 168, 46, "继续下一轮", 0xAAFF99);
			addResultBtn("retry", 428, 434, 168, 46, "重新挑战", 0xFFE680);
			addResultBtn("map", 614, 434, 168, 46, "返回大地图", 0xFFFFFF);
		} else {
			addResultBtn("retry", 292, 434, 210, 46, "再试一次", 0xFFE680);
			addResultBtn("map", 522, 434, 210, 46, "返回大地图", 0xFFFFFF);
		}
	}

	function showActiveNoteSprite():Void {
		if (activeNote == null) return;
		if (noteBm != null) {
			noteBm.remove();
			noteBm = null;
		}
		var path = (noteFlipped && activeNote.flipSprite.length > 0) ? activeNote.flipSprite : activeNote.sprite;
		var nTile = loadNoteTile(path);
		if (nTile != null) {
			noteBm = new Bitmap(nTile, cardLayer);
			var sc = Math.min(620.0 / Math.max(1.0, nTile.width), 478.0 / Math.max(1.0, nTile.height));
			noteBm.setScale(sc);
			noteBm.setPosition((VIEW_W - nTile.width * sc) * 0.5, 34.0);
		}
	}

	function loadNoteTile(relSprite:String):Null<Tile> {
		var shortKey = relSprite;
		var slash = shortKey.lastIndexOf("/");
		if (slash >= 0) shortKey = shortKey.substr(slash + 1);
		if (assets.noteSprites.exists(shortKey)) return assets.noteSprites.get(shortKey);
		return tryLoadDynTile('sprites/$relSprite.png');
	}

	function buildVictoryContraptionPreview(normId:String):Void {
		// Blueprint card backdrop
		var card = new Bitmap(assets.uiCard, previewMount);
		card.scaleX = 104.0 / Math.max(1.0, assets.uiCard.width);
		card.scaleY = 136.0 / Math.max(1.0, assets.uiCard.height);
		card.setPosition(-52, -68);

		if (VanillaIDs.ALL_UNLOCKED_CONTRAPTIONS.indexOf(normId) >= 0) {
			var p = assets.buildContraptionPreview(normId, previewMount, 72.0);
			p.y = -8;
		} else {
			var shortId = MetaCatalog.stripNamespace(normId);
			var t = tryLoadDynTile('sprites/mobile_blueprint/$shortId.png');
			if (t == null) t = tryLoadDynTile('sprites/entity/$shortId.png');
			if (t != null) {
				var ct = t.clone();
				ct.setCenterRatio(0.5, 0.5);
				var bm = new Bitmap(ct, previewMount);
				var sc = Math.min(72.0 / Math.max(1.0, ct.width), 72.0 / Math.max(1.0, ct.height));
				bm.setScale(sc);
				bm.y = -8;
			}
		}

		var ent = catalog.entities.get(normId);
		if (ent != null) {
			var costTxt = new Text(assets.cnFont, previewMount);
			costTxt.text = Std.string(ent.cost);
			costTxt.setPosition(0, 38);
			costTxt.setScale(0.72);
			costTxt.textAlign = Center;
			costTxt.textColor = 0x1A130C;
		}
	}

	function buildVictoryArtifactPreview(normId:String):Void {
		var shortId = MetaCatalog.stripNamespace(normId);
		var t = tryLoadDynTile('sprites/artifacts/$shortId.png');
		if (t != null) {
			var ct = t.clone();
			ct.setCenterRatio(0.5, 0.5);
			var bm = new Bitmap(ct, previewMount);
			var sc = Math.min(108.0 / Math.max(1.0, ct.width), 108.0 / Math.max(1.0, ct.height));
			bm.setScale(sc);
		} else {
			var bm = new Bitmap(assets.starshardDefault, previewMount);
			bm.setScale(2.4);
		}
	}

	function inferRewardKind(normId:String):String {
		if (normId.length == 0) return "trophy";
		if (catalog.artifactsById.exists(normId)) return "artifact";
		if (catalog.entities.exists(normId)) return "contraption";
		return "trophy";
	}

	function addResultBtn(id:String, x:Float, y:Float, w:Float, h:Float, label:String, color:Int):Void {
		var bg = new ScaleGrid(assets.uiButton, 8, 8, buttonsLayer);
		bg.setPosition(x, y);
		bg.width = w;
		bg.height = h;
		var txt = new Text(assets.cnFont, buttonsLayer);
		txt.text = label;
		txt.setPosition(x + w * 0.5, y + (h - 22) * 0.5);
		txt.setScale(0.74);
		txt.textAlign = Center;
		txt.textColor = color;
		txt.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.95};
		buttons.push({id: id, x: x, y: y, w: w, h: h, bg: bg, txt: txt});
	}

	function tryLoadDynTile(path:String):Null<Tile> {
		if (dynTileCache.exists(path)) return dynTileCache.get(path);
		var t:Null<Tile> = null;
		try {
			t = hxd.Res.loader.load(path).toTile();
		} catch (_:Dynamic) {
			t = null;
		}
		dynTileCache.set(path, t);
		return t;
	}

	public function close():Void {
		if (!isOpen) return;
		isOpen = false;
		mode = None;
		root.visible = false;
		if (onClose != null) onClose();
	}

	public function handleEscape():Bool {
		if (!isOpen) return false;
		audio.playSfx("tap");
		if (mode == GameOver) {
			close();
			if (onReturnMap != null) onReturnMap();
		} else {
			close();
			if (onContinue != null) onContinue();
		}
		return true;
	}

	public function handleClick(mx:Float, my:Float):Bool {
		if (!isOpen) return false;
		for (b in buttons) {
			if (mx >= b.x && mx <= b.x + b.w && my >= b.y && my <= b.y + b.h) {
				switch (b.id) {
					case "flip":
						if (activeNote != null && activeNote.canFlip) {
							noteFlipped = !noteFlipped;
							audio.playSfx("paper");
							showActiveNoteSprite();
						}
					case "continue":
						audio.playSfx("pick");
						close();
						if (onContinue != null) onContinue();
					case "retry":
						audio.playSfx("pick");
						close();
						if (onRetry != null) onRetry();
					case "map":
						audio.playSfx("tap");
						close();
						if (onReturnMap != null) onReturnMap();
					default:
				}
				return true;
			}
		}
		return true;
	}

	public function update(dt:Float, mx:Float, my:Float):Void {
		if (!isOpen) return;
		animTime += dt;

		if (mode == Victory) {
			previewMount.y = previewBaseY + Math.sin(animTime * 3.6) * 5.0;
			// Soft rotating golden sunburst behind unlock preview
			haloGfx.clear();
			var cx = VIEW_W * 0.5;
			var cy = previewBaseY;
			for (i in 0...8) {
				var ang = animTime * 0.7 + i * (Math.PI / 4.0);
				haloGfx.beginFill(0xFFE680, 0.10);
				haloGfx.moveTo(cx, cy);
				haloGfx.lineTo(cx + Math.cos(ang - 0.14) * 76, cy + Math.sin(ang - 0.14) * 76);
				haloGfx.lineTo(cx + Math.cos(ang + 0.14) * 76, cy + Math.sin(ang + 0.14) * 76);
				haloGfx.lineTo(cx, cy);
				haloGfx.endFill();
			}
		} else if (mode == GameOver) {
			// Dramatic elastic zoom-in + subtle tremble for lose.png
			var t = Math.min(1.0, animTime / 0.45);
			var ease = 1.0 - Math.pow(1.0 - t, 3.0);
			var sc = 0.4 + ease * 0.6;
			loseMount.setScale(sc);
			var shake = animTime < 0.65 ? Math.sin(animTime * 48.0) * (1.0 - animTime / 0.65) * 6.0 : 0.0;
			loseMount.x = VIEW_W * 0.5 + shake;
		}

		for (b in buttons) {
			var hov = mx >= b.x && mx <= b.x + b.w && my >= b.y && my <= b.y + b.h;
			b.bg.tile = hov ? assets.uiButtonHighlight : assets.uiButton;
		}
	}
}
