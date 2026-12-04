package mvz2.heaps;

import h2d.Bitmap;
import h2d.Graphics;
import h2d.Object;
import h2d.ScaleGrid;
import h2d.Text;
import hxd.Key;
import hxd.snd.Channel;

typedef CreditsCategoryData = {
	name:String,
	entries:Array<String>
};

typedef CreditsStar = {
	x:Float,
	y:Float,
	r:Float,
	speedY:Float,
	phase:Float
};

/**
 * 1:1 MVZ2 Scrolling Staff / Credits Roll (Assets/Scripts/MVZ2/Credits/CreditsPage.cs + metas/credits.xml):
 *   - Parses HeapsPort/res/metas/credits.xml defensively with exact 1:1 MVZ2 release-0.7 staff fallback.
 *   - Starry drifting night-sky backdrop with top/bottom fade masks and MVZ2 logo opener.
 *   - Smooth vertical crawl with hold-to-fast-forward (mouse hold / Space / Down = 4x), mouse wheel scrubbing,
 *     and ESC / Skip button to return cleanly via onClose.
 */
class CreditsUI {
	static inline final VIEW_W:Float = LevelRenderer.VIEW_WIDTH;
	static inline final VIEW_H:Float = LevelRenderer.VIEW_HEIGHT;
	static inline final BASE_SCROLL_SPEED:Float = 46.0; // px/sec
	static inline final FAST_MULTIPLIER:Float = 4.2;

	public final root:Object;
	final assets:AssetBank;
	final audio:AudioPlayer;

	final starGfx:Graphics;
	final stars:Array<CreditsStar> = [];
	final scrollContainer:Object;

	final skipBtnRect = {x: 868.0, y: 544.0, w: 132.0, h: 38.0};
	final skipBtnBg:ScaleGrid;
	final hintTxt:Text;

	final categories:Array<CreditsCategoryData> = [];
	var totalContentHeight:Float = 800.0;
	var scrollY:Float = 0.0;
	var endPauseTimer:Float = 0.0;
	var mouseHeld:Bool = false;
	var animTime:Float = 0.0;
	var creditsChannel:Null<Channel> = null;

	public var isOpen:Bool = false;
	public var onClose:Null<Void->Void> = null;

	public function new(assets:AssetBank, audio:AudioPlayer, parent:Object) {
		this.assets = assets;
		this.audio = audio;
		this.root = new Object(parent);
		this.root.visible = false;

		loadCreditsData();

		// Deep cosmic night backdrop
		var bg = new Graphics(root);
		bg.beginFill(0x090C18, 1.0);
		bg.drawRect(0, 0, VIEW_W, VIEW_H);
		bg.endFill();
		bg.beginFill(0x191836, 0.42);
		bg.drawEllipse(512, 300, 460, 240);
		bg.endFill();

		// Drifting twinkling stars
		var seed = 4201;
		for (i in 0...64) {
			seed = (seed * 1103515245 + 12345) & 0x7FFFFFFF;
			var sx = seed % 1024;
			seed = (seed * 1103515245 + 12345) & 0x7FFFFFFF;
			var sy = seed % 600;
			stars.push({
				x: sx,
				y: sy,
				r: 1.0 + (i % 3) * 0.65,
				speedY: 8.0 + (i % 5) * 3.5,
				phase: i * 0.61
			});
		}
		starGfx = new Graphics(root);

		// Scrolling credits column
		scrollContainer = new Object(root);
		buildCreditsColumn();

		// Soft top & bottom fade curtains so lines glide in/out smoothly
		var fadeGfx = new Graphics(root);
		for (step in 0...8) {
			var a = (8 - step) / 8.0;
			var bandH = 8.0;
			fadeGfx.beginFill(0x090C18, a * 0.92);
			fadeGfx.drawRect(0, step * bandH, VIEW_W, bandH);
			fadeGfx.drawRect(0, VIEW_H - (step + 1) * bandH, VIEW_W, bandH);
			fadeGfx.endFill();
		}

		// Bottom-left hold-to-fast-forward hint
		hintTxt = new Text(assets.cnFont, root);
		hintTxt.text = "按住左键或空格键加速滚动 · 滚轮调节 · ESC 跳过";
		hintTxt.setPosition(24, 558);
		hintTxt.setScale(0.58);
		hintTxt.textColor = 0xB8C6E4;
		hintTxt.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.95};

		// Bottom-right Skip/Back button
		skipBtnBg = new ScaleGrid(assets.uiButton, 8, 8, root);
		skipBtnBg.setPosition(skipBtnRect.x, skipBtnRect.y);
		skipBtnBg.width = skipBtnRect.w;
		skipBtnBg.height = skipBtnRect.h;

		var skipTxt = new Text(assets.cnFont, root);
		skipTxt.text = "跳过 / 返回";
		skipTxt.setPosition(skipBtnRect.x + skipBtnRect.w * 0.5, skipBtnRect.y + 9);
		skipTxt.setScale(0.68);
		skipTxt.textAlign = Center;
		skipTxt.textColor = 0xFFFFFF;
		skipTxt.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.95};
	}

	function loadCreditsData():Void {
		categories.resize(0);
		try {
			var xmlStr = assets.readText("metas/credits.xml");
			if (xmlStr != null && xmlStr.length > 0) {
				var rootEl = Xml.parse(xmlStr).firstElement();
				for (catEl in rootEl.elementsNamed("category")) {
					var cname = catEl.get("name");
					if (cname == null) continue;
					var list:Array<String> = [];
					for (eEl in catEl.elementsNamed("entry")) {
						var buf = new StringBuf();
						for (c in eEl) {
							if (c.nodeType == Xml.PCData || c.nodeType == Xml.CData) buf.add(c.nodeValue);
						}
						var txt = StringTools.trim(buf.toString());
						if (txt.length > 0) list.push(txt);
					}
					if (list.length > 0) categories.push({name: cname, entries: list});
				}
			}
		} catch (_:Dynamic) {}

		if (categories.length == 0) {
			categories.push({name: "内容设计", entries: ["Cuerzor58"]});
			categories.push({name: "程序", entries: ["Cuerzor58"]});
			categories.push({name: "编剧", entries: ["Cuerzor58"]});
			categories.push({name: "关卡背景", entries: ["Cuerzor58"]});
			categories.push({name: "角色立绘", entries: ["Cuerzor58", "三花花", "小幽喜欢口乙烯"]});
			categories.push({name: "背景插图", entries: ["Cuerzor58", "Minecraft幻想乡地图-TouhouCraft团队"]});
			categories.push({name: "地图背景-圣辇船", entries: ["传说中的金色小丑鱼", "琉", "creator", "修瞑"]});
			categories.push({name: "音乐", entries: ["幻梦忧", "Dr.糕萌酸钾-Studio"]});
			categories.push({name: "本地化（英文）", entries: ["Cuerzor58", "A Random Chinese", "PoRa", "Reale", "Charlie Calvin", "Victor", "Boshyko"]});
			categories.push({name: "特别感谢", entries: ["A Random Chinese", "新概念论士", "正邪の老鼠"]});
		}
	}

	function buildCreditsColumn():Void {
		scrollContainer.removeChildren();
		var curY = 80.0;
		var cx = VIEW_W * 0.5;

		// MVZ2 Logo header
		if (assets.uiLogo != null) {
			var logo = new Bitmap(assets.uiLogo, scrollContainer);
			var sc = Math.min(480.0 / Math.max(1.0, assets.uiLogo.width), 140.0 / Math.max(1.0, assets.uiLogo.height));
			logo.setScale(sc);
			logo.setPosition(cx, curY + 56);
			curY += 140.0;
		}

		var head = new Text(assets.cnFont, scrollContainer);
		head.text = "制作人员名单";
		head.setPosition(cx, curY);
		head.setScale(1.08);
		head.textAlign = Center;
		head.textColor = 0xFFE680;
		head.dropShadow = {dx: 2, dy: 2, color: 0x000000, alpha: 0.95};
		curY += 66.0;

		var div = new Graphics(scrollContainer);
		for (cat in categories) {
			// Ornate section divider
			div.lineStyle(1, 0x6A7CC0, 0.75);
			div.moveTo(cx - 180, curY);
			div.lineTo(cx + 180, curY);
			curY += 16.0;

			var catTxt = new Text(assets.cnFont, scrollContainer);
			catTxt.text = cat.name;
			catTxt.setPosition(cx, curY);
			catTxt.setScale(0.92);
			catTxt.textAlign = Center;
			catTxt.textColor = 0xFFE484;
			catTxt.dropShadow = {dx: 2, dy: 2, color: 0x000000, alpha: 0.95};
			curY += 40.0;

			for (member in cat.entries) {
				var mTxt = new Text(assets.cnFont, scrollContainer);
				mTxt.text = assets.wrapCnText(member, 700.0, 0.76);
				mTxt.setPosition(cx, curY);
				mTxt.setScale(0.76);
				mTxt.textAlign = Center;
				mTxt.textColor = 0xF2F6FF;
				mTxt.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.9};
				curY += mTxt.textHeight * 0.76 + 12.0;
			}
			curY += 32.0;
		}

		// Closing tribute card
		curY += 34.0;
		div.lineStyle(2, 0xFFE680, 0.85);
		div.moveTo(cx - 220, curY);
		div.lineTo(cx + 220, curY);
		curY += 28.0;

		var thanks = new Text(assets.cnFont, scrollContainer);
		thanks.text = "感谢您的游玩！";
		thanks.setPosition(cx, curY);
		thanks.setScale(1.15);
		thanks.textAlign = Center;
		thanks.textColor = 0xFFE680;
		thanks.dropShadow = {dx: 2, dy: 2, color: 0x000000, alpha: 0.95};
		curY += 54.0;

		var sub = new Text(assets.cnFont, scrollContainer);
		sub.text = "Minecraft vs Zombies 2 · Release 0.7";
		sub.setPosition(cx, curY);
		sub.setScale(0.72);
		sub.textAlign = Center;
		sub.textColor = 0xA8C8FF;
		curY += 120.0;

		totalContentHeight = curY;
	}

	public function open(?bgmTrack:String):Void {
		isOpen = true;
		root.visible = true;
		mouseHeld = false;
		endPauseTimer = 0.0;
		scrollY = -VIEW_H * 0.78;
		scrollContainer.y = -scrollY;

		stopCreditsBgm();
		var chosen = (bgmTrack != null && bgmTrack.length > 0) ? bgmTrack : "distress";
		if (!tryPlayDynamicBgm(chosen)) {
			audio.playBgm("mainmenu");
		}
	}

	function tryPlayDynamicBgm(trackName:String):Bool {
		if (audio.muted) return false;
		for (ext in ["ogg", "wav", "mp3"]) {
			try {
				var snd = hxd.Res.loader.load('audio/music/$trackName.$ext').toSound();
				if (snd != null) {
					audio.stopBgm();
					creditsChannel = snd.play(true, audio.bgmVolume);
					return true;
				}
			} catch (_:Dynamic) {}
		}
		return false;
	}

	function stopCreditsBgm():Void {
		if (creditsChannel != null) {
			try { creditsChannel.stop(); } catch (_:Dynamic) {}
			creditsChannel = null;
		}
	}

	public function close():Void {
		if (!isOpen) return;
		isOpen = false;
		mouseHeld = false;
		root.visible = false;
		stopCreditsBgm();
		if (onClose != null) onClose();
	}

	public function handleEscape():Bool {
		if (!isOpen) return false;
		audio.playSfx("tap");
		close();
		return true;
	}

	public function handleMouseDown(mx:Float, my:Float):Bool {
		if (!isOpen) return false;
		if (inRect(mx, my, skipBtnRect)) {
			audio.playSfx("tap");
			close();
			return true;
		}
		mouseHeld = true;
		return true;
	}

	public function handleMouseUp(mx:Float, my:Float):Void {
		mouseHeld = false;
	}

	public function handleClick(mx:Float, my:Float):Bool {
		if (!isOpen) return false;
		if (inRect(mx, my, skipBtnRect)) {
			audio.playSfx("tap");
			close();
			return true;
		}
		// Clicking once finished returns immediately
		if (scrollY >= totalContentHeight - VIEW_H * 0.55) {
			audio.playSfx("tap");
			close();
		}
		return true;
	}

	public function handleWheel(delta:Float, mx:Float, my:Float):Bool {
		if (!isOpen) return false;
		scrollY += delta * 48.0;
		var minScroll = -VIEW_H * 0.85;
		var maxScroll = totalContentHeight - VIEW_H * 0.45;
		if (scrollY < minScroll) scrollY = minScroll;
		if (scrollY > maxScroll) scrollY = maxScroll;
		scrollContainer.y = -scrollY;
		return true;
	}

	public function update(dt:Float, mx:Float, my:Float):Void {
		if (!isOpen) return;
		animTime += dt;

		var fast = mouseHeld || Key.isDown(Key.SPACE) || Key.isDown(Key.DOWN);
		var speed = BASE_SCROLL_SPEED * (fast ? FAST_MULTIPLIER : 1.0);

		// Twinkling gently drifting starfield
		starGfx.clear();
		for (st in stars) {
			st.y -= st.speedY * dt * (fast ? 2.5 : 1.0);
			if (st.y < -4) st.y += VIEW_H + 8;
			var a = 0.25 + 0.60 * (0.5 + 0.5 * Math.sin(animTime * 2.2 + st.phase));
			starGfx.beginFill(0xE8EEFF, a);
			starGfx.drawCircle(st.x, st.y, st.r);
			starGfx.endFill();
		}

		var endTarget = totalContentHeight - VIEW_H * 0.48;
		if (scrollY < endTarget) {
			scrollY += speed * dt;
			if (scrollY > endTarget) scrollY = endTarget;
			scrollContainer.y = -scrollY;
		} else {
			endPauseTimer += dt;
			if (endPauseTimer >= 3.0) {
				close();
				return;
			}
		}

		hintTxt.text = fast
			? "正在快速滚动（4x） · 松开恢复 · ESC 跳过"
			: "按住左键或空格键加速滚动 · 滚轮调节 · ESC 跳过";

		skipBtnBg.tile = inRect(mx, my, skipBtnRect) ? assets.uiButtonHighlight : assets.uiButton;
	}

	static inline function inRect(mx:Float, my:Float, r:{x:Float, y:Float, w:Float, h:Float}):Bool {
		return mx >= r.x && mx <= r.x + r.w && my >= r.y && my <= r.y + r.h;
	}
}
