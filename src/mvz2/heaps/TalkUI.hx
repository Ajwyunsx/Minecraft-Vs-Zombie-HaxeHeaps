package mvz2.heaps;

import h2d.Bitmap;
import h2d.Graphics;
import h2d.Object;
import h2d.ScaleGrid;
import h2d.Text;
import mvz2.data.TalkData.TalkGroup;
import mvz2.data.TalkData.TalkSection;

typedef ActivePortrait = {
	id:String,
	side:String,
	variant:String,
	obj:Object,
	baseX:Float,
	baseY:Float
};

/**
 * 1:1 MVZ2 Speech-Bubble Dialogue & Note System (Talk.prefab + SpeechBubble.prefab + TalkCharacter.prefab + Note.prefab):
 *   - Clean bright lawn (or crisp tiled Minecraft grass + centered big Treasure Map in Note mode!).
 *   - Exact 250px-wide TalkCharacter.prefab scaling + horizontal flip on LEFT side (TalkCharacterController.cs line 66)!
 *   - Compact pure white speech_bubble.png (334x214 @ 1.0x) right beside speaker's head (NEVER pushed down during Note!).
 *   - CJK-aware character-width line wrapping (AssetBank.wrapCnText) so Chinese text ALWAYS wraps cleanly inside the bubble!
 */
class TalkUI {
	public final root:Object;
	final assets:AssetBank;
	final audio:AudioPlayer;

	final noteLayer:Object;
	final portraitLayer:Object;
	final bubbleRoot:Object;
	final bubbleBm:Bitmap;
	final bodyTxt:Text;
	final continueBtnRoot:Object;
	final continueBtnGfx:Graphics;
	final skipBg:ScaleGrid;
	final skipTxt:Text;

	// Interactive choice popup (Prologue create_tutorial_form)
	final choiceRoot:Object;
	var choiceOpen:Bool = false;
	var choiceYesBg:ScaleGrid;
	var choiceNoBg:ScaleGrid;
	var choiceYesRect = {x: 312.0, y: 316.0, w: 180.0, h: 46.0};
	var choiceNoRect = {x: 532.0, y: 316.0, w: 180.0, h: 46.0};

	// Exact Talk.prefab SkipButton (bottom-right) & Note.prefab Continue button (bottom-center)
	var skipRect = {x: 888.0, y: 540.0, w: 118.0, h: 38.0};
	var continueRect = {x: 322.0, y: 536.0, w: 380.0, h: 42.0};

	// Exact SpeechBubble.prefab native 334x214 (white interior x=-138..+137, y=-90..+62)
	static inline final BUBBLE_SCALE:Float = 1.0;
	static inline final BODY_FONT_SCALE:Float = 0.68; // 24px HD * 0.68 = crisp 16.3px matching Fig. 3!
	static inline final BODY_MAX_WIDTH:Float = 248.0; // Strictly padded 14px inside both bubble borders (-124..+124)

	public var isOpen:Bool = false;
	var currentGroup:Null<TalkGroup> = null;
	var currentSection:Null<TalkSection> = null;
	var sentenceIdx:Int = 0;
	var fullText:String = "";
	var revealedChars:Float = 0.0;
	var elapsedSec:Float = 0.0;
	var speakBounce:Float = 0.0;

	final activePortraits:Array<ActivePortrait> = [];
	public var onComplete:Null<Void->Void> = null;

	public function new(assets:AssetBank, audio:AudioPlayer, parent:Object) {
		this.assets = assets;
		this.audio = audio;
		this.root = new Object(parent);
		this.root.visible = false;

		noteLayer = new Object(root);

		// Bottom-center "继续" bar shown in Note / Treasure Map mode (exact Fig. 3 Note.prefab!)
		continueBtnRoot = new Object(root);
		continueBtnRoot.visible = false;
		continueBtnGfx = new Graphics(continueBtnRoot);
		drawContinueBtn(false);
		var contTxt = new Text(assets.cnFont, continueBtnRoot);
		contTxt.text = "继续";
		contTxt.setPosition(continueRect.x + continueRect.w * 0.5, continueRect.y + 11);
		contTxt.setScale(0.76);
		contTxt.textAlign = Center;
		contTxt.textColor = 0xFFFFFF;
		contTxt.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.95};

		portraitLayer = new Object(root);

		// 1:1 MVZ2 White Comic Speech Bubble (SpeechBubble.prefab: pure white bubble, NO extra chrome!)
		bubbleRoot = new Object(root);
		bubbleRoot.setPosition(368, 240);

		bubbleBm = new Bitmap(assets.talkBubble, bubbleRoot);
		bubbleBm.scaleX = -BUBBLE_SCALE;
		bubbleBm.scaleY = BUBBLE_SCALE;

		// Razor-sharp BLACK text cleanly padded 14px inside the white comic bubble interior
		bodyTxt = new Text(assets.cnFont, bubbleRoot);
		bodyTxt.setPosition(-124, -76);
		bodyTxt.setScale(BODY_FONT_SCALE);
		bodyTxt.lineSpacing = 4;
		bodyTxt.textColor = 0x111111;

		// Bottom-Right Skip button (exact Talk.prefab SkipButton placement!)
		skipBg = new ScaleGrid(assets.uiButton, 8, 8, root);
		skipBg.setPosition(skipRect.x, skipRect.y);
		skipBg.width = skipRect.w;
		skipBg.height = skipRect.h;

		skipTxt = new Text(assets.cnFont, root);
		skipTxt.text = "跳过";
		skipTxt.setPosition(skipRect.x + skipRect.w * 0.5, skipRect.y + 9);
		skipTxt.setScale(0.74);
		skipTxt.textAlign = Center;
		skipTxt.textColor = 0xFFFFFF;
		skipTxt.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.95};

		// Interactive choice popup (Prologue create_tutorial_form)
		choiceRoot = new Object(root);
		choiceRoot.visible = false;

		var cDim = new Graphics(choiceRoot);
		cDim.beginFill(0x000000, 0.48);
		cDim.drawRect(0, 0, LevelRenderer.VIEW_WIDTH, LevelRenderer.VIEW_HEIGHT);
		cDim.endFill();

		var cForm = new ScaleGrid(assets.uiForm, 10, 10, choiceRoot);
		cForm.setPosition(272, 206);
		cForm.width = 480;
		cForm.height = 180;

		var cTitle = new Text(assets.cnFont, choiceRoot);
		cTitle.text = "是否先复习操作教程？";
		cTitle.setPosition(512, 230);
		cTitle.setScale(0.92);
		cTitle.textAlign = Center;
		cTitle.textColor = 0xFFE680;
		cTitle.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.95};

		var cSub = new Text(assets.cnFont, choiceRoot);
		cSub.text = assets.wrapCnText("选择「直接开始」将立即进入序章白昼草坪", 430.0, 0.70);
		cSub.setPosition(512, 268);
		cSub.setScale(0.70);
		cSub.textAlign = Center;
		cSub.textColor = 0xEAE4DC;

		choiceYesBg = new ScaleGrid(assets.uiButton, 8, 8, choiceRoot);
		choiceYesBg.setPosition(choiceYesRect.x, choiceYesRect.y);
		choiceYesBg.width = choiceYesRect.w;
		choiceYesBg.height = choiceYesRect.h;
		var yTxt = new Text(assets.cnFont, choiceRoot);
		yTxt.text = "直接开始";
		yTxt.setPosition(choiceYesRect.x + choiceYesRect.w * 0.5, choiceYesRect.y + 12);
		yTxt.setScale(0.78);
		yTxt.textAlign = Center;
		yTxt.textColor = 0xAAFF99;
		yTxt.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.95};

		choiceNoBg = new ScaleGrid(assets.uiButton, 8, 8, choiceRoot);
		choiceNoBg.setPosition(choiceNoRect.x, choiceNoRect.y);
		choiceNoBg.width = choiceNoRect.w;
		choiceNoBg.height = choiceNoRect.h;
		var nTxt = new Text(assets.cnFont, choiceRoot);
		nTxt.text = "听完介绍";
		nTxt.setPosition(choiceNoRect.x + choiceNoRect.w * 0.5, choiceNoRect.y + 12);
		nTxt.setScale(0.78);
		nTxt.textAlign = Center;
		nTxt.textColor = 0xFFFFFF;
		nTxt.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.95};
	}

	function drawContinueBtn(hovered:Bool):Void {
		continueBtnGfx.clear();
		continueBtnGfx.beginFill(hovered ? 0x62666A : 0x4E5256, 0.96);
		continueBtnGfx.lineStyle(2, hovered ? 0x9AA0A6 : 0x6A6E72, 1.0);
		continueBtnGfx.drawRect(continueRect.x, continueRect.y, continueRect.w, continueRect.h);
		continueBtnGfx.endFill();
	}

	public function startGroup(groupId:String, ?onDone:Void->Void, ?noteSpriteKey:String, ?noteBgKey:String):Bool {
		var grp = assets.talkDb.getGroup(groupId);
		if (grp == null || grp.sections.length == 0) {
			if (onDone != null) onDone();
			return false;
		}
		currentGroup = grp;
		onComplete = onDone;
		isOpen = true;
		choiceOpen = false;
		choiceRoot.visible = false;
		root.visible = true;

		noteLayer.removeChildren();
		var hasNote = false;
		if (noteBgKey != null && assets.noteSprites.exists(noteBgKey)) {
			// Exact Note.prefab tiled 64x64 grass backdrop (NOT giant stretched blurry blocks!)
			var bgTile = assets.noteSprites.get(noteBgKey);
			var tw = Math.max(16.0, bgTile.width);
			var th = Math.max(16.0, bgTile.height);
			var cols = Math.ceil(LevelRenderer.VIEW_WIDTH / tw) + 1;
			var rows = Math.ceil(LevelRenderer.VIEW_HEIGHT / th) + 1;
			for (r in 0...rows) {
				for (c in 0...cols) {
					var bm = new Bitmap(bgTile, noteLayer);
					bm.setPosition(c * tw, r * th);
				}
			}
			hasNote = true;
		}
		if (noteSpriteKey != null && assets.noteSprites.exists(noteSpriteKey)) {
			// Exact Note.prefab NoteRegion: large centered Treasure Map (586x468 centered at 512, 272!)
			var nTile = assets.noteSprites.get(noteSpriteKey);
			var nb = new Bitmap(nTile, noteLayer);
			var nsc = Math.min(600.0 / Math.max(1.0, nTile.width), 472.0 / Math.max(1.0, nTile.height));
			nb.setScale(nsc);
			nb.x = (LevelRenderer.VIEW_WIDTH - nTile.width * nsc) * 0.5;
			nb.y = 36.0;
			hasNote = true;
		}
		continueBtnRoot.visible = hasNote;

		enterSection(0, 0);
		return true;
	}

	function enterSection(secIdx:Int, startSentIdx:Int):Void {
		if (currentGroup == null || secIdx < 0 || secIdx >= currentGroup.sections.length) {
			finish();
			return;
		}
		currentSection = currentGroup.sections[secIdx];
		rebuildPortraits(currentSection);
		showSentence(startSentIdx);
	}

	function rebuildPortraits(sec:TalkSection):Void {
		for (p in activePortraits) p.obj.remove();
		activePortraits.resize(0);
		portraitLayer.removeChildren();

		for (slot in sec.characters) {
			var cdef = assets.talkDb.characters.get(slot.id);
			if (cdef == null) continue;
			var pObj = assets.buildCharacterPortrait(cdef, slot.variant, portraitLayer);
			// Exact TalkCharacter.prefab + talk_character_speaking.anim:
			// Base portraits face LEFT (for Right side); LEFT side flips horizontally (scaleX = -1.0) to face RIGHT!
			var bx = slot.side == "right" ? 909.0 : 115.0;
			var by = 435.0;
			pObj.setPosition(bx, by);
			if (slot.side == "left") pObj.scaleX = -1.0;
			activePortraits.push({id: slot.id, side: slot.side, variant: slot.variant, obj: pObj, baseX: bx, baseY: by});
		}
	}

	function ensureSpeakerPortrait(speakerId:String, variantId:String):Null<ActivePortrait> {
		if (speakerId.length == 0 || speakerId == "mvz2:steve") return null;
		for (p in activePortraits) {
			if (p.id == speakerId) {
				if (variantId.length > 0 && variantId != p.variant) {
					var cdef = assets.talkDb.characters.get(speakerId);
					if (cdef != null) {
						p.obj.remove();
						p.variant = variantId;
						p.obj = assets.buildCharacterPortrait(cdef, variantId, portraitLayer);
						p.obj.setPosition(p.baseX, p.baseY);
						if (p.side == "left") p.obj.scaleX = -1.0;
					}
				}
				return p;
			}
		}
		var cdef = assets.talkDb.characters.get(speakerId);
		if (cdef == null) return null;
		var side = activePortraits.length == 0 ? "left" : "right";
		var bx = side == "right" ? 909.0 : 115.0;
		var by = 435.0;
		var v = variantId.length > 0 ? variantId : "mvz2:normal";
		var pObj = assets.buildCharacterPortrait(cdef, v, portraitLayer);
		pObj.setPosition(bx, by);
		if (side == "left") pObj.scaleX = -1.0;
		var ap = {id: speakerId, side: side, variant: v, obj: pObj, baseX: bx, baseY: by};
		activePortraits.push(ap);
		return ap;
	}

	static function tintPortrait(obj:Object, brightness:Float):Void {
		for (i in 0...obj.numChildren) {
			var child = obj.getChildAt(i);
			if (Std.isOfType(child, Bitmap)) {
				var bm:Bitmap = cast child;
				bm.color.set(brightness, brightness, brightness, 1.0);
			} else {
				tintPortrait(child, brightness);
			}
		}
	}

	function showSentence(idx:Int):Void {
		if (currentSection == null || idx < 0 || idx >= currentSection.sentences.length) {
			finish();
			return;
		}
		sentenceIdx = idx;
		var sent = currentSection.sentences[sentenceIdx];

		var activeP = ensureSpeakerPortrait(sent.speaker, sent.variant);

		// Exact talk_character_speaking vs talk_character_idle: brighten speaker (1.0), darken idle (0.55)
		for (p in activePortraits) {
			var isSpk = (p.id == sent.speaker);
			tintPortrait(p.obj, isSpk ? 1.0 : 0.55);
			p.obj.x = p.baseX + (isSpk ? 0.0 : (p.side == "right" ? 16.0 : -16.0));
			p.obj.y = p.baseY + (isSpk ? 0.0 : 14.0);
		}
		speakBounce = 1.0;

		// Exact 1:1 SpeechBubble.prefab placement next to the speaker's head (identical in both normal & Note mode — Fig. 3!)
		if (activeP == null) {
			bubbleBm.tile = assets.talkBubbleNoArrow;
			bubbleBm.scaleX = BUBBLE_SCALE;
			bubbleRoot.setPosition(512, 240);
		} else if (activeP.side == "right") {
			bubbleBm.tile = assets.talkBubble;
			bubbleBm.scaleX = BUBBLE_SCALE; // Tail points down-right toward right speaker
			bubbleRoot.setPosition(656, 240);
		} else {
			bubbleBm.tile = assets.talkBubble;
			bubbleBm.scaleX = -BUBBLE_SCALE; // Tail points down-left toward left speaker (Villager!)
			bubbleRoot.setPosition(368, 240);
		}

		// Pre-wrap text cleanly at the bubble's inner width so Chinese sentences NEVER overflow!
		fullText = assets.wrapCnText(sent.text, BODY_MAX_WIDTH, BODY_FONT_SCALE);
		revealedChars = 0.0;
		bodyTxt.text = "";

		var playedSfx = false;
		for (snd in sent.sounds) {
			if (assets.sounds.exists(snd)) {
				audio.playSfx(snd);
				playedSfx = true;
				break;
			}
		}
		if (!playedSfx) audio.playSfx("talk");

		runScripts(sent.onStartScripts, false);
	}

	function runScripts(scripts:Array<String>, allowNavigation:Bool):Bool {
		for (sc in scripts) {
			var parts = sc.split(" ");
			if (parts.length == 0) continue;
			switch (parts[0]) {
				case "end":
					if (allowNavigation) {
						finish();
						return true;
					}
				case "section":
					if (allowNavigation && parts.length >= 2) {
						var targetSec = Std.parseInt(parts[1]);
						if (targetSec != null) {
							enterSection(targetSec, 0);
							return true;
						}
					}
				case "sentence":
					if (allowNavigation && parts.length >= 2) {
						var targetSent = Std.parseInt(parts[1]);
						if (targetSent != null) {
							showSentence(targetSent);
							return true;
						}
					}
				case "action":
					if (allowNavigation && parts.length >= 2 && parts[1] == "create_tutorial_form") {
						choiceOpen = true;
						choiceRoot.visible = true;
						return true;
					}
				case "sound":
					if (parts.length >= 2) {
						var k = parts[1];
						var col = k.indexOf(":");
						audio.playSfx(col >= 0 ? k.substr(col + 1) : k);
					}
				case "character":
					if (parts.length >= 4 && parts[2] == "variant") {
						ensureSpeakerPortrait(parts[1], parts[3]);
					}
				default:
			}
		}
		return false;
	}

	public function skip():Void {
		if (!isOpen) return;
		audio.playSfx("tap");
		finish();
	}

	public function finish():Void {
		isOpen = false;
		choiceOpen = false;
		choiceRoot.visible = false;
		continueBtnRoot.visible = false;
		root.visible = false;
		noteLayer.removeChildren();
		for (p in activePortraits) p.obj.remove();
		activePortraits.resize(0);
		var cb = onComplete;
		onComplete = null;
		if (cb != null) cb();
	}

	public function handleClick(mx:Float, my:Float):Void {
		if (!isOpen) return;
		if (choiceOpen) {
			if (mx >= choiceYesRect.x && mx <= choiceYesRect.x + choiceYesRect.w && my >= choiceYesRect.y && my <= choiceYesRect.y + choiceYesRect.h) {
				choiceOpen = false;
				choiceRoot.visible = false;
				audio.playSfx("pick");
				enterSection(2, 0);
				return;
			}
			if (mx >= choiceNoRect.x && mx <= choiceNoRect.x + choiceNoRect.w && my >= choiceNoRect.y && my <= choiceNoRect.y + choiceNoRect.h) {
				choiceOpen = false;
				choiceRoot.visible = false;
				audio.playSfx("pick");
				enterSection(3, 0);
				return;
			}
			return;
		}
		if (mx >= skipRect.x && mx <= skipRect.x + skipRect.w && my >= skipRect.y && my <= skipRect.y + skipRect.h) {
			skip();
			return;
		}
		advance();
	}

	public function advance():Void {
		if (!isOpen || choiceOpen || currentSection == null) return;
		var totalLen = fullText.length;
		if (revealedChars < totalLen) {
			revealedChars = totalLen;
			bodyTxt.text = fullText;
			return;
		}
		var sent = currentSection.sentences[sentenceIdx];
		if (runScripts(sent.onClickScripts, true)) return;
		showSentence(sentenceIdx + 1);
	}

	public function update(dt:Float, mx:Float, my:Float):Void {
		if (!isOpen) return;
		elapsedSec += dt;

		if (revealedChars < fullText.length) {
			revealedChars = Math.min(fullText.length, revealedChars + dt * 38.0);
			bodyTxt.text = fullText.substr(0, Std.int(revealedChars));
		}

		if (speakBounce > 0) speakBounce = Math.max(0.0, speakBounce - dt * 5.5);
		var curSpk = (currentSection != null && sentenceIdx < currentSection.sentences.length)
			? currentSection.sentences[sentenceIdx].speaker : "";
		for (p in activePortraits) {
			if (p.id == curSpk) {
				var b = Math.sin(speakBounce * Math.PI) * 8.0;
				p.obj.y = p.baseY - b;
			}
		}

		var skipHov = !choiceOpen && mx >= skipRect.x && mx <= skipRect.x + skipRect.w && my >= skipRect.y && my <= skipRect.y + skipRect.h;
		skipBg.tile = skipHov ? assets.uiButtonHighlight : assets.uiButton;

		if (continueBtnRoot.visible) {
			var cHov = !choiceOpen && mx >= continueRect.x && mx <= continueRect.x + continueRect.w && my >= continueRect.y && my <= continueRect.y + continueRect.h;
			drawContinueBtn(cHov);
		}

		if (choiceOpen) {
			var yHov = mx >= choiceYesRect.x && mx <= choiceYesRect.x + choiceYesRect.w && my >= choiceYesRect.y && my <= choiceYesRect.y + choiceYesRect.h;
			var nHov = mx >= choiceNoRect.x && mx <= choiceNoRect.x + choiceNoRect.w && my >= choiceNoRect.y && my <= choiceNoRect.y + choiceNoRect.h;
			choiceYesBg.tile = yHov ? assets.uiButtonHighlight : assets.uiButton;
			choiceNoBg.tile = nHov ? assets.uiButtonHighlight : assets.uiButton;
		}
	}
}
