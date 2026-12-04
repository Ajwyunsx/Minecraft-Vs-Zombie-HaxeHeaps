package mvz2.heaps;

import h2d.Graphics;
import h2d.Mask;
import h2d.Object;
import h2d.ScaleGrid;
import h2d.Text;
import hxd.res.Sound;
import hxd.snd.Channel;
import mvz2.data.MetaCatalog;
import mvz2.data.SaveManager;

typedef MusicRowItem = {
	index:Int,
	track:MusicTrackData,
	y:Float,
	h:Float,
	bgGfx:Graphics,
	labelTxt:Text,
	badgeTxt:Text
};

typedef FloatingNote = {
	gfx:Graphics,
	x:Float,
	y:Float,
	vx:Float,
	vy:Float,
	life:Float,
	maxLife:Float,
	phase:Float
};

typedef BgStar = {
	x:Float,
	y:Float,
	r:Float,
	phase:Float,
	speed:Float
};

/**
 * 1:1 MVZ2 Music Room UI (Assets/Prefabs/MusicRoom/MusicRoom.prefab + MusicRoomController.cs + musics.xml):
 *   - Cosmic starry night sky backdrop matching MVZ2's Starmap aesthetic.
 *   - Left scrollable track list for all MVZ2 BGM tracks with mouse hover/click/wheel scrolling.
 *   - Right stage with animated spinning vinyl disc, pivoting tonearm, bouncing Minecraft Note-Block
 *     emitting floating musical notes, 16-bar visualizer, Play/Pause/Stop/Prev/Next/Sub-Track controls,
 *     progress bar, real AudioPlayer.playBgm integration + dynamic loader for Ch2-7 tracks, and
 *     CJK-wrapped track composer/source/description liner notes.
 */
class MusicRoomUI {
	static inline final VIEW_W:Float = LevelRenderer.VIEW_WIDTH;
	static inline final VIEW_H:Float = LevelRenderer.VIEW_HEIGHT;

	static inline final LIST_X:Float = 24.0;
	static inline final LIST_Y:Float = 72.0;
	static inline final LIST_W:Float = 350.0;
	static inline final LIST_H:Float = 468.0;
	static inline final ROW_H:Float = 38.0;

	static inline final RIGHT_X:Float = 392.0;
	static inline final RIGHT_Y:Float = 72.0;
	static inline final RIGHT_W:Float = 608.0;
	static inline final RIGHT_H:Float = 468.0;

	static inline final DESC_X:Float = 412.0;
	static inline final DESC_Y:Float = 380.0;
	static inline final DESC_W:Float = 568.0;
	static inline final DESC_H:Float = 148.0;

	public final root:Object;
	final assets:AssetBank;
	final save:SaveManager;
	final catalog:MetaCatalog;
	final audio:AudioPlayer;

	// Animated starry backdrop
	final starGfx:Graphics;
	final stars:Array<BgStar> = [];

	// Header buttons
	final closeBtnRect = {x: 868.0, y: 14.0, w: 132.0, h: 36.0};
	final closeBtnBg:ScaleGrid;

	// Left track list
	final listMask:Mask;
	final listContent:Object;
	final listScrollGfx:Graphics;
	final rows:Array<MusicRowItem> = [];
	var listScrollY:Float = 0.0;
	var listMaxScrollY:Float = 0.0;
	var hoveredRowIdx:Int = -1;

	// Right animated vinyl + note-block + equalizer stage
	final vinylMount:Object;
	final vinylDiscGfx:Graphics;
	final tonearmMount:Object;
	final noteBlockMount:Object;
	final noteParticlesLayer:Object;
	final eqGfx:Graphics;
	final floatingNotes:Array<FloatingNote> = [];
	var vinylAngle:Float = 0.0;
	var vinylSpeed:Float = 0.0;
	var tonearmAngle:Float = -0.35;
	var noteSpawnTimer:Float = 0.0;
	var animTime:Float = 0.0;

	// Track info & description
	final trackTitleTxt:Text;
	final trackMetaTxt:Text;
	final statusPillTxt:Text;
	final descMask:Mask;
	final descContent:Object;
	final descTxt:Text;
	final descScrollGfx:Graphics;
	var descScrollY:Float = 0.0;
	var descMaxScrollY:Float = 0.0;

	// Playback controls & progress bar
	final prevRect = {x: 414.0, y: 318.0, w: 78.0, h: 36.0};
	final playPauseRect = {x: 500.0, y: 318.0, w: 102.0, h: 36.0};
	final stopRect = {x: 610.0, y: 318.0, w: 78.0, h: 36.0};
	final nextRect = {x: 696.0, y: 318.0, w: 78.0, h: 36.0};
	final subTrackRect = {x: 786.0, y: 318.0, w: 112.0, h: 36.0};
	final barRect = {x: 472.0, y: 292.0, w: 446.0, h: 12.0};

	final prevBg:ScaleGrid;
	final playPauseBg:ScaleGrid;
	final playPauseTxt:Text;
	final stopBg:ScaleGrid;
	final nextBg:ScaleGrid;
	final subTrackBg:ScaleGrid;
	final subTrackTxt:Text;
	final progressGfx:Graphics;
	final curTimeTxt:Text;
	final totalTimeTxt:Text;
	final footerTxt:Text;

	// Dynamic sound cache for tracks beyond AudioPlayer's built-in 10 keys
	final dynSoundCache:Map<String, Null<Sound>> = new Map();
	var dynChannel:Null<Channel> = null;
	var usingAudioPlayer:Bool = false;

	public var isOpen:Bool = false;
	public var onClose:Null<Void->Void> = null;
	public var onTrackChanged:Null<String->Void> = null;

	var selectedIdx:Int = 0;
	var isPlaying:Bool = false;
	var isPaused:Bool = false;
	var playingSubTrack:Bool = false;
	var elapsedTrackSec:Float = 0.0;
	var activeTrackDuration:Float = 120.0;
	var activeAudioAvailable:Bool = true;

	public function new(assets:AssetBank, save:SaveManager, catalog:MetaCatalog, audio:AudioPlayer, parent:Object) {
		this.assets = assets;
		this.save = save;
		this.catalog = catalog;
		this.audio = audio;
		this.root = new Object(parent);
		this.root.visible = false;

		catalog.loadAll(assets.readText, save);

		// 1. Deep cosmic night sky backdrop (Starmap aesthetic)
		var skyGfx = new Graphics(root);
		skyGfx.beginFill(0x0B0E1D, 1.0);
		skyGfx.drawRect(0, 0, VIEW_W, VIEW_H);
		skyGfx.endFill();
		// Soft nebula bands
		skyGfx.beginFill(0x1B1A3B, 0.45);
		skyGfx.drawEllipse(280, 210, 320, 150);
		skyGfx.endFill();
		skyGfx.beginFill(0x2B1942, 0.38);
		skyGfx.drawEllipse(760, 340, 340, 180);
		skyGfx.endFill();

		// Procedural twinkling starfield
		var seed = 1337;
		for (i in 0...72) {
			seed = (seed * 1103515245 + 12345) & 0x7FFFFFFF;
			var sx = (seed % 1024);
			seed = (seed * 1103515245 + 12345) & 0x7FFFFFFF;
			var sy = 64 + (seed % 500);
			seed = (seed * 1103515245 + 12345) & 0x7FFFFFFF;
			var sr = 1.0 + ((seed % 100) / 100.0) * 1.6;
			stars.push({x: sx, y: sy, r: sr, phase: i * 0.73, speed: 1.4 + (i % 5) * 0.45});
		}
		starGfx = new Graphics(root);

		// Header bar
		var hdrGfx = new Graphics(root);
		hdrGfx.beginFill(0x0A0C18, 0.88);
		hdrGfx.drawRect(0, 0, VIEW_W, 60);
		hdrGfx.endFill();
		hdrGfx.lineStyle(2, 0x4E5B9A, 0.9);
		hdrGfx.moveTo(0, 60);
		hdrGfx.lineTo(VIEW_W, 60);

		var titleTxt = new Text(assets.cnFont, root);
		titleTxt.text = "音乐室";
		titleTxt.setPosition(26, 14);
		titleTxt.setScale(1.04);
		titleTxt.textColor = 0xFFE680;
		titleTxt.dropShadow = {dx: 2, dy: 2, color: 0x000000, alpha: 0.95};

		statusPillTxt = new Text(assets.cnFont, root);
		statusPillTxt.setPosition(142, 22);
		statusPillTxt.setScale(0.64);
		statusPillTxt.textColor = 0x9FC5FF;

		closeBtnBg = new ScaleGrid(assets.uiButton, 8, 8, root);
		closeBtnBg.setPosition(closeBtnRect.x, closeBtnRect.y);
		closeBtnBg.width = closeBtnRect.w;
		closeBtnBg.height = closeBtnRect.h;
		var closeTxt = new Text(assets.cnFont, root);
		closeTxt.text = "返回主菜单";
		closeTxt.setPosition(closeBtnRect.x + closeBtnRect.w * 0.5, closeBtnRect.y + 8);
		closeTxt.setScale(0.70);
		closeTxt.textAlign = Center;
		closeTxt.textColor = 0xFFFFFF;
		closeTxt.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.95};

		// 2. Left track list frame
		var leftPanel = new Graphics(root);
		leftPanel.beginFill(0x12172B, 0.88);
		leftPanel.lineStyle(2, 0x4D5B94, 0.92);
		leftPanel.drawRoundedRect(LIST_X, LIST_Y, LIST_W, LIST_H, 6);
		leftPanel.endFill();

		listMask = new Mask(Std.int(LIST_W - 14), Std.int(LIST_H - 12), root);
		listMask.setPosition(LIST_X + 6, LIST_Y + 6);
		listContent = new Object(listMask);
		listScrollGfx = new Graphics(root);

		// 3. Right detail & turntable panel
		var rightPanel = new Graphics(root);
		rightPanel.beginFill(0x12172B, 0.88);
		rightPanel.lineStyle(2, 0x4D5B94, 0.92);
		rightPanel.drawRoundedRect(RIGHT_X, RIGHT_Y, RIGHT_W, RIGHT_H, 6);
		rightPanel.endFill();

		// Stage deck box (vinyl + note-block + equalizer)
		var deckGfx = new Graphics(root);
		deckGfx.beginFill(0x0B0F1E, 0.92);
		deckGfx.lineStyle(1, 0x3A4778, 0.9);
		deckGfx.drawRoundedRect(RIGHT_X + 16, RIGHT_Y + 14, RIGHT_W - 32, 134, 6);
		deckGfx.endFill();

		// Spinning vinyl record on left side of deck
		vinylMount = new Object(root);
		vinylMount.setPosition(RIGHT_X + 94, RIGHT_Y + 81);
		vinylDiscGfx = new Graphics(vinylMount);
		drawVinylDisc(0xD9584A);

		// Pivoting turntable tonearm
		tonearmMount = new Object(root);
		tonearmMount.setPosition(RIGHT_X + 152, RIGHT_Y + 36);
		var armGfx = new Graphics(tonearmMount);
		armGfx.beginFill(0xC8CDD8, 1.0);
		armGfx.drawCircle(0, 0, 7);
		armGfx.endFill();
		armGfx.lineStyle(3, 0xD8DDE8, 1.0);
		armGfx.moveTo(0, 0);
		armGfx.lineTo(-10, 48);
		armGfx.lineTo(-24, 66);
		armGfx.beginFill(0xFFE070, 1.0);
		armGfx.drawRect(-29, 63, 10, 7);
		armGfx.endFill();

		// Minecraft Note-Block beside the vinyl
		noteBlockMount = new Object(root);
		noteBlockMount.setPosition(RIGHT_X + 212, RIGHT_Y + 94);
		drawNoteBlock(noteBlockMount);

		// Equalizer bars on right side of deck
		eqGfx = new Graphics(root);

		// Floating musical notes layer
		noteParticlesLayer = new Object(root);

		// Track title & composer/source info
		trackTitleTxt = new Text(assets.cnFont, root);
		trackTitleTxt.setPosition(RIGHT_X + 20, RIGHT_Y + 158);
		trackTitleTxt.setScale(0.92);
		trackTitleTxt.textColor = 0xFFE680;
		trackTitleTxt.dropShadow = {dx: 2, dy: 2, color: 0x000000, alpha: 0.95};

		trackMetaTxt = new Text(assets.cnFont, root);
		trackMetaTxt.setPosition(RIGHT_X + 20, RIGHT_Y + 192);
		trackMetaTxt.setScale(0.60);
		trackMetaTxt.textColor = 0xB8CCEE;

		// Progress bar & timestamps
		curTimeTxt = new Text(assets.cnFont, root);
		curTimeTxt.text = "00:00";
		curTimeTxt.setPosition(414, 288);
		curTimeTxt.setScale(0.58);
		curTimeTxt.textColor = 0xDCE6FF;

		totalTimeTxt = new Text(assets.cnFont, root);
		totalTimeTxt.text = "02:00";
		totalTimeTxt.setPosition(980, 288);
		totalTimeTxt.setScale(0.58);
		totalTimeTxt.textAlign = Right;
		totalTimeTxt.textColor = 0xDCE6FF;

		progressGfx = new Graphics(root);

		// Playback control buttons
		prevBg = makeCtrlBtn(prevRect, "上一首");
		playPauseBg = new ScaleGrid(assets.uiButton, 8, 8, root);
		playPauseBg.setPosition(playPauseRect.x, playPauseRect.y);
		playPauseBg.width = playPauseRect.w;
		playPauseBg.height = playPauseRect.h;
		playPauseTxt = new Text(assets.cnFont, root);
		playPauseTxt.text = "播放";
		playPauseTxt.setPosition(playPauseRect.x + playPauseRect.w * 0.5, playPauseRect.y + 8);
		playPauseTxt.setScale(0.70);
		playPauseTxt.textAlign = Center;
		playPauseTxt.textColor = 0xAAFFAA;
		playPauseTxt.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.95};

		stopBg = makeCtrlBtn(stopRect, "停止");
		nextBg = makeCtrlBtn(nextRect, "下一首");

		subTrackBg = new ScaleGrid(assets.uiButton, 8, 8, root);
		subTrackBg.setPosition(subTrackRect.x, subTrackRect.y);
		subTrackBg.width = subTrackRect.w;
		subTrackBg.height = subTrackRect.h;
		subTrackTxt = new Text(assets.cnFont, root);
		subTrackTxt.text = "主音轨";
		subTrackTxt.setPosition(subTrackRect.x + subTrackRect.w * 0.5, subTrackRect.y + 8);
		subTrackTxt.setScale(0.64);
		subTrackTxt.textAlign = Center;
		subTrackTxt.textColor = 0xFFE680;
		subTrackTxt.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.95};

		// Description box
		var descBoxGfx = new Graphics(root);
		descBoxGfx.beginFill(0x0B0E1A, 0.86);
		descBoxGfx.lineStyle(1, 0x3A4778, 0.88);
		descBoxGfx.drawRoundedRect(DESC_X - 6, DESC_Y - 8, DESC_W + 12, DESC_H + 16, 5);
		descBoxGfx.endFill();

		descMask = new Mask(Std.int(DESC_W - 10), Std.int(DESC_H), root);
		descMask.setPosition(DESC_X, DESC_Y);
		descContent = new Object(descMask);

		descTxt = new Text(assets.cnFont, descContent);
		descTxt.setScale(0.62);
		descTxt.lineSpacing = 5;
		descTxt.textColor = 0xE6ECF8;

		descScrollGfx = new Graphics(root);

		// Footer bar
		var footerGfx = new Graphics(root);
		footerGfx.beginFill(0x0A0C18, 0.85);
		footerGfx.drawRect(0, VIEW_H - 40, VIEW_W, 40);
		footerGfx.endFill();

		footerTxt = new Text(assets.cnFont, root);
		footerTxt.setPosition(26, VIEW_H - 30);
		footerTxt.setScale(0.60);
		footerTxt.textColor = 0xB4C2DE;

		var hintTxt = new Text(assets.cnFont, root);
		hintTxt.text = "点击曲目播放 · 滚轮滚动曲目或简介 · ESC 返回";
		hintTxt.setPosition(VIEW_W - 24, VIEW_H - 30);
		hintTxt.setScale(0.58);
		hintTxt.textAlign = Right;
		hintTxt.textColor = 0x8B98B8;

		rebuildTrackList();
	}

	function makeCtrlBtn(r:{x:Float, y:Float, w:Float, h:Float}, label:String):ScaleGrid {
		var bg = new ScaleGrid(assets.uiButton, 8, 8, root);
		bg.setPosition(r.x, r.y);
		bg.width = r.w;
		bg.height = r.h;
		var txt = new Text(assets.cnFont, root);
		txt.text = label;
		txt.setPosition(r.x + r.w * 0.5, r.y + 8);
		txt.setScale(0.66);
		txt.textAlign = Center;
		txt.textColor = 0xFFFFFF;
		txt.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.95};
		return bg;
	}

	function drawVinylDisc(labelColor:Int):Void {
		vinylDiscGfx.clear();
		// Outer black vinyl disc
		vinylDiscGfx.beginFill(0x161820, 1.0);
		vinylDiscGfx.lineStyle(2, 0x3C4256, 1.0);
		vinylDiscGfx.drawCircle(0, 0, 56);
		vinylDiscGfx.endFill();
		// Vinyl grooves
		vinylDiscGfx.lineStyle(1, 0x262B3A, 0.9);
		vinylDiscGfx.drawCircle(0, 0, 48);
		vinylDiscGfx.drawCircle(0, 0, 40);
		vinylDiscGfx.drawCircle(0, 0, 32);
		// Specular sheen wedges (make spin visually unmistakable!)
		vinylDiscGfx.beginFill(0xFFFFFF, 0.14);
		vinylDiscGfx.moveTo(0, 0);
		vinylDiscGfx.lineTo(44, -22);
		vinylDiscGfx.lineTo(52, -4);
		vinylDiscGfx.lineTo(0, 0);
		vinylDiscGfx.moveTo(0, 0);
		vinylDiscGfx.lineTo(-44, 22);
		vinylDiscGfx.lineTo(-52, 4);
		vinylDiscGfx.lineTo(0, 0);
		vinylDiscGfx.endFill();
		// Center colored chapter label
		vinylDiscGfx.beginFill(labelColor, 1.0);
		vinylDiscGfx.lineStyle(2, 0xFFE6A0, 0.9);
		vinylDiscGfx.drawCircle(0, 0, 20);
		vinylDiscGfx.endFill();
		// Marker dot on label
		vinylDiscGfx.beginFill(0xFFFFFF, 0.85);
		vinylDiscGfx.drawCircle(11, 0, 3);
		vinylDiscGfx.endFill();
		// Center spindle hole
		vinylDiscGfx.beginFill(0x0B0E1D, 1.0);
		vinylDiscGfx.drawCircle(0, 0, 5);
		vinylDiscGfx.endFill();
	}

	function drawNoteBlock(parent:Object):Void {
		var g = new Graphics(parent);
		// Pixel-styled Minecraft Note-Block cube
		g.beginFill(0x6B4429, 1.0);
		g.lineStyle(2, 0x3A2213, 1.0);
		g.drawRoundedRect(-26, -26, 52, 52, 4);
		g.endFill();
		// Plank seams
		g.lineStyle(1, 0x4E2F1A, 0.9);
		g.moveTo(-24, -10);
		g.lineTo(24, -10);
		g.moveTo(-24, 10);
		g.lineTo(24, 10);
		// Acoustic diamond grille cutouts
		g.beginFill(0x28160C, 1.0);
		g.drawRect(-16, -4, 32, 8);
		g.drawRect(-4, -16, 8, 32);
		g.endFill();
		// Top brass corner rivets
		g.beginFill(0xC99E52, 1.0);
		g.drawRect(-22, -22, 5, 5);
		g.drawRect(17, -22, 5, 5);
		g.drawRect(-22, 17, 5, 5);
		g.drawRect(17, 17, 5, 5);
		g.endFill();
	}

	function rebuildTrackList():Void {
		listContent.removeChildren();
		rows.resize(0);

		for (i in 0...catalog.musics.length) {
			var tr = catalog.musics[i];
			var ry = i * ROW_H;
			var rowObj = new Object(listContent);
			rowObj.setPosition(0, ry);

			var bgGfx = new Graphics(rowObj);
			var numStr = (i + 1 < 10 ? "0" : "") + Std.string(i + 1);
			var dispName = tr.name.length > 13 ? (tr.name.substr(0, 12) + "…") : tr.name;

			var labelTxt = new Text(assets.cnFont, rowObj);
			labelTxt.text = '$numStr. $dispName';
			labelTxt.setPosition(10, 8);
			labelTxt.setScale(0.62);
			labelTxt.textColor = 0xE2E8F8;

			var badgeTxt = new Text(assets.cnFont, rowObj);
			badgeTxt.text = "";
			badgeTxt.setPosition(LIST_W - 26, 9);
			badgeTxt.setScale(0.56);
			badgeTxt.textAlign = Right;
			badgeTxt.textColor = 0x80F0AA;

			rows.push({index: i, track: tr, y: ry, h: ROW_H, bgGfx: bgGfx, labelTxt: labelTxt, badgeTxt: badgeTxt});
		}

		listMaxScrollY = Math.max(0.0, catalog.musics.length * ROW_H - (LIST_H - 12));
		listScrollY = 0.0;
		listContent.y = 0.0;
		footerTxt.text = '共收录 ${catalog.musics.length} 首 MVZ2 原声曲目';
		redrawRowStates();
		redrawListScrollbar();
	}

	public function open():Void {
		isOpen = true;
		root.visible = true;
		animTime = 0.0;
		hoveredRowIdx = -1;
		stopPlayback();
		if (catalog.musics.length > 0) {
			selectTrack(selectedIdx < catalog.musics.length ? selectedIdx : 0, false);
		}
	}

	public function close():Void {
		if (!isOpen) return;
		stopPlayback();
		clearFloatingNotes();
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

	public function selectTrack(idx:Int, autoPlay:Bool):Void {
		if (idx < 0 || idx >= catalog.musics.length) return;
		selectedIdx = idx;
		playingSubTrack = false;
		var tr = catalog.musics[idx];

		trackTitleTxt.text = tr.name;
		var metaParts:Array<String> = [];
		if (tr.source.length > 0) metaParts.push('来源：${tr.source}');
		if (tr.origin.length > 0) metaParts.push('原曲：${tr.origin}');
		if (tr.author.length > 0) metaParts.push('作者：${tr.author}');
		trackMetaTxt.text = assets.wrapCnText(metaParts.length > 0 ? metaParts.join("   ") : "MVZ2 原声音乐", RIGHT_W - 44, 0.60);

		var body = tr.description.length > 0 ? tr.description : "暂无曲目简介。";
		descTxt.text = assets.wrapCnText(body, DESC_W - 18, 0.62);
		descScrollY = 0.0;
		descContent.y = 0.0;
		descMaxScrollY = Math.max(0.0, descTxt.textHeight * 0.62 - DESC_H + 8.0);
		redrawDescScrollbar();

		// Color-code vinyl label by chapter/theme
		var discCol = getTrackLabelColor(tr.id);
		drawVinylDisc(discCol);

		// Sub-track toggle visibility
		var hasSub = tr.subTrack.length > 0;
		subTrackBg.visible = hasSub;
		subTrackTxt.visible = hasSub;
		subTrackTxt.text = "主音轨";

		if (autoPlay) {
			startCurrentTrack();
		} else {
			stopPlayback();
			activeTrackDuration = estimateDuration(tr);
			totalTimeTxt.text = formatTime(activeTrackDuration);
			curTimeTxt.text = "00:00";
		}

		redrawRowStates();
		redrawProgressBar();
	}

	function getTrackLabelColor(id:String):Int {
		if (StringTools.startsWith(id, "halloween") || id == "ultimate_battle") return 0xB84E24;
		if (StringTools.startsWith(id, "dream")) return 0x7E4EB8;
		if (StringTools.startsWith(id, "nightmare")) return 0x8F1D2C;
		if (StringTools.startsWith(id, "castle")) return 0x4E7CB8;
		if (StringTools.startsWith(id, "mausoleum")) return 0x3D8F74;
		if (StringTools.startsWith(id, "ship")) return 0xC99028;
		if (StringTools.startsWith(id, "palace")) return 0xB83D78;
		if (StringTools.startsWith(id, "mountain")) return 0x3A8F4A;
		return 0xC9523E;
	}

	function getAudioPlayerKey(trackName:String):Null<String> {
		return switch (trackName) {
			case "mainmenu": "mainmenu";
			case "choosing": "choosing";
			case "day": "day";
			case "day_horde": "horde";
			case "halloween": "halloween";
			case "halloween_map": "halloween_map";
			case "halloween_boss": "halloween_boss";
			case "ultimate_battle": "ultimate_battle";
			case "minigame": "minigame";
			case "dream_map": "dream_map";
			default: null;
		};
	}

	function tryLoadMusicSound(trackName:String):Null<Sound> {
		if (dynSoundCache.exists(trackName)) return dynSoundCache.get(trackName);
		var snd:Null<Sound> = null;
		for (ext in ["ogg", "wav", "mp3"]) {
			try {
				snd = hxd.Res.loader.load('audio/music/$trackName.$ext').toSound();
				if (snd != null) break;
			} catch (_:Dynamic) {}
		}
		dynSoundCache.set(trackName, snd);
		return snd;
	}

	function startCurrentTrack():Void {
		if (selectedIdx < 0 || selectedIdx >= catalog.musics.length) return;
		var tr = catalog.musics[selectedIdx];
		var activeKey = (playingSubTrack && tr.subTrack.length > 0) ? tr.subTrack : tr.mainTrack;

		stopDynChannel();
		elapsedTrackSec = 0.0;
		isPaused = false;

		var builtinKey = getAudioPlayerKey(activeKey);
		if (builtinKey != null) {
			// Real AudioPlayer.playBgm!
			usingAudioPlayer = true;
			audio.stopBgm();
			audio.playBgm(builtinKey);
			activeAudioAvailable = true;
			activeTrackDuration = estimateDuration(tr);
			isPlaying = true;
		} else {
			// Try dynamically ported audio/music/<activeKey>.(ogg|wav|mp3)
			audio.stopBgm();
			usingAudioPlayer = false;
			var snd = tryLoadMusicSound(activeKey);
			if (snd != null && !audio.muted) {
				try {
					dynChannel = snd.play(true, audio.bgmVolume);
					activeTrackDuration = dynChannel.duration > 1.0 ? dynChannel.duration : 120.0;
					activeAudioAvailable = true;
					isPlaying = true;
				} catch (_:Dynamic) {
					dynChannel = null;
					activeAudioAvailable = false;
					isPlaying = false;
				}
			} else if (snd != null) {
				activeTrackDuration = 120.0;
				activeAudioAvailable = true;
				isPlaying = true;
			} else {
				activeAudioAvailable = false;
				isPlaying = false;
			}
		}

		totalTimeTxt.text = formatTime(activeTrackDuration);
		updateStatusTexts();
		redrawRowStates();
		if (onTrackChanged != null) onTrackChanged(tr.id);
	}

	function togglePlayPause():Void {
		if (isPlaying && !isPaused) {
			// Pause
			isPaused = true;
			if (usingAudioPlayer) {
				audio.stopBgm();
			} else if (dynChannel != null) {
				try { dynChannel.pause = true; } catch (_:Dynamic) {}
			}
			updateStatusTexts();
			redrawRowStates();
		} else if (isPlaying && isPaused) {
			// Resume
			isPaused = false;
			if (usingAudioPlayer) {
				var tr = catalog.musics[selectedIdx];
				var activeKey = (playingSubTrack && tr.subTrack.length > 0) ? tr.subTrack : tr.mainTrack;
				var bk = getAudioPlayerKey(activeKey);
				if (bk != null) audio.playBgm(bk);
			} else if (dynChannel != null) {
				try { dynChannel.pause = false; } catch (_:Dynamic) {}
			}
			updateStatusTexts();
			redrawRowStates();
		} else {
			startCurrentTrack();
		}
	}

	public function stopPlayback():Void {
		isPlaying = false;
		isPaused = false;
		elapsedTrackSec = 0.0;
		usingAudioPlayer = false;
		stopDynChannel();
		audio.stopBgm();
		updateStatusTexts();
		redrawRowStates();
		redrawProgressBar();
	}

	function stopDynChannel():Void {
		if (dynChannel != null) {
			try { dynChannel.stop(); } catch (_:Dynamic) {}
			dynChannel = null;
		}
	}

	function updateStatusTexts():Void {
		var tr = (selectedIdx >= 0 && selectedIdx < catalog.musics.length) ? catalog.musics[selectedIdx] : null;
		var name = tr != null ? tr.name : "";
		if (isPlaying && !isPaused) {
			playPauseTxt.text = "暂停";
			playPauseTxt.textColor = 0xFFE680;
			statusPillTxt.text = '正在播放：$name';
			statusPillTxt.textColor = 0x80F2AA;
		} else if (isPlaying && isPaused) {
			playPauseTxt.text = "继续";
			playPauseTxt.textColor = 0xAAFFAA;
			statusPillTxt.text = '已暂停：$name';
			statusPillTxt.textColor = 0xFFE088;
		} else if (!activeAudioAvailable && tr != null) {
			playPauseTxt.text = "播放";
			playPauseTxt.textColor = 0xAAFFAA;
			statusPillTxt.text = '曲目音频待导入：$name';
			statusPillTxt.textColor = 0xFFB0A0;
		} else {
			playPauseTxt.text = "播放";
			playPauseTxt.textColor = 0xAAFFAA;
			statusPillTxt.text = '已选择：$name';
			statusPillTxt.textColor = 0x9FC5FF;
		}
	}

	function estimateDuration(tr:MusicTrackData):Float {
		return switch (tr.id) {
			case "mainmenu": 92.0;
			case "choosing": 78.0;
			case "day": 135.0;
			case "halloween": 144.0;
			case "halloween_boss": 116.0;
			default: 120.0;
		};
	}

	function redrawRowStates():Void {
		for (r in rows) {
			var isSel = (r.index == selectedIdx);
			var isHov = (r.index == hoveredRowIdx);
			r.bgGfx.clear();
			if (isSel) {
				r.bgGfx.beginFill(0x2D3C70, 0.95);
				r.bgGfx.lineStyle(1, 0x8EB4FF, 0.95);
				r.bgGfx.drawRoundedRect(2, 2, LIST_W - 20, r.h - 4, 4);
				r.bgGfx.endFill();
			} else if (isHov) {
				r.bgGfx.beginFill(0x1E2748, 0.85);
				r.bgGfx.drawRoundedRect(2, 2, LIST_W - 20, r.h - 4, 4);
				r.bgGfx.endFill();
			}
			r.labelTxt.textColor = isSel ? 0xFFE680 : 0xD8E2F8;
			if (isSel && isPlaying && !isPaused) {
				r.badgeTxt.text = "播放中";
				r.badgeTxt.textColor = 0x7DF2A8;
			} else if (isSel && isPaused) {
				r.badgeTxt.text = "已暂停";
				r.badgeTxt.textColor = 0xFFE088;
			} else {
				r.badgeTxt.text = "";
			}
		}
	}

	function redrawListScrollbar():Void {
		listScrollGfx.clear();
		if (listMaxScrollY <= 1.0) return;
		var tx = LIST_X + LIST_W - 9;
		var ty = LIST_Y + 6;
		var th = LIST_H - 12;
		listScrollGfx.beginFill(0x090C18, 0.72);
		listScrollGfx.drawRoundedRect(tx, ty, 6, th, 3);
		listScrollGfx.endFill();
		var ratio = Math.min(1.0, (LIST_H - 12) / (LIST_H - 12 + listMaxScrollY));
		var thumbH = Math.max(24.0, th * ratio);
		var t = listScrollY / listMaxScrollY;
		listScrollGfx.beginFill(0x6E85C9, 0.95);
		listScrollGfx.drawRoundedRect(tx, ty + (th - thumbH) * t, 6, thumbH, 3);
		listScrollGfx.endFill();
	}

	function redrawDescScrollbar():Void {
		descScrollGfx.clear();
		if (descMaxScrollY <= 1.0) return;
		var tx = DESC_X + DESC_W - 4;
		var ty = DESC_Y;
		var th = DESC_H;
		descScrollGfx.beginFill(0x1A213D, 0.65);
		descScrollGfx.drawRoundedRect(tx, ty, 5, th, 2);
		descScrollGfx.endFill();
		var ratio = Math.min(1.0, DESC_H / (DESC_H + descMaxScrollY));
		var thumbH = Math.max(20.0, th * ratio);
		var t = descScrollY / descMaxScrollY;
		descScrollGfx.beginFill(0x7B94DA, 0.92);
		descScrollGfx.drawRoundedRect(tx, ty + (th - thumbH) * t, 5, thumbH, 2);
		descScrollGfx.endFill();
	}

	function redrawProgressBar():Void {
		progressGfx.clear();
		progressGfx.beginFill(0x1B223C, 1.0);
		progressGfx.lineStyle(1, 0x5264A0, 0.95);
		progressGfx.drawRoundedRect(barRect.x, barRect.y, barRect.w, barRect.h, 5);
		progressGfx.endFill();

		var ratio = activeTrackDuration > 0 ? Math.max(0.0, Math.min(1.0, elapsedTrackSec / activeTrackDuration)) : 0.0;
		var fillW = Math.max(0.0, (barRect.w - 4) * ratio);
		if (fillW > 1.0) {
			progressGfx.beginFill(playingSubTrack ? 0xE67E45 : 0x5CC8FF, 1.0);
			progressGfx.drawRoundedRect(barRect.x + 2, barRect.y + 2, fillW, barRect.h - 4, 4);
			progressGfx.endFill();
		}
		// Scrubber handle
		var hx = barRect.x + 2 + fillW;
		var hy = barRect.y + barRect.h * 0.5;
		progressGfx.beginFill(0xFFE680, 1.0);
		progressGfx.lineStyle(1, 0x2A1C08, 1.0);
		progressGfx.drawCircle(hx, hy, 7);
		progressGfx.endFill();

		curTimeTxt.text = formatTime(elapsedTrackSec);
	}

	function spawnFloatingNote():Void {
		var palette = [0x6CFF7A, 0x64D8FF, 0xFFE66D, 0xFF7AD6, 0xFF9E57];
		var col = palette[Std.int(animTime * 17.0) % palette.length];
		var g = new Graphics(noteParticlesLayer);
		// Vector eighth-note icon
		g.beginFill(col, 1.0);
		g.drawEllipse(0, 0, 5, 3.6);
		g.drawRect(3.5, -14, 2.2, 14);
		g.drawRect(3.5, -14, 8, 3);
		g.endFill();

		var sx = noteBlockMount.x + (Math.sin(animTime * 9.3) * 14.0);
		var sy = noteBlockMount.y - 26.0;
		g.setPosition(sx, sy);
		floatingNotes.push({
			gfx: g,
			x: sx,
			y: sy,
			vx: Math.cos(animTime * 5.1) * 14.0,
			vy: -36.0,
			life: 0.0,
			maxLife: 1.45,
			phase: animTime
		});
	}

	function clearFloatingNotes():Void {
		for (n in floatingNotes) n.gfx.remove();
		floatingNotes.resize(0);
	}

	static function formatTime(sec:Float):String {
		var total = Std.int(Math.max(0.0, sec));
		var m = Std.int(total / 60);
		var s = total % 60;
		var ms = m < 10 ? ('0$m') : Std.string(m);
		var ss = s < 10 ? ('0$s') : Std.string(s);
		return '$ms:$ss';
	}

	public function handleClick(mx:Float, my:Float):Bool {
		if (!isOpen) return false;

		if (inRect(mx, my, closeBtnRect)) {
			audio.playSfx("tap");
			close();
			return true;
		}
		if (inRect(mx, my, playPauseRect)) {
			audio.playSfx("tap");
			togglePlayPause();
			return true;
		}
		if (inRect(mx, my, stopRect)) {
			audio.playSfx("tap");
			stopPlayback();
			return true;
		}
		if (inRect(mx, my, prevRect) && catalog.musics.length > 0) {
			audio.playSfx("tap");
			var nextIdx = (selectedIdx - 1 + catalog.musics.length) % catalog.musics.length;
			selectTrack(nextIdx, true);
			return true;
		}
		if (inRect(mx, my, nextRect) && catalog.musics.length > 0) {
			audio.playSfx("tap");
			var nextIdx = (selectedIdx + 1) % catalog.musics.length;
			selectTrack(nextIdx, true);
			return true;
		}
		if (subTrackBg.visible && inRect(mx, my, subTrackRect)) {
			audio.playSfx("tap");
			playingSubTrack = !playingSubTrack;
			subTrackTxt.text = playingSubTrack ? "副音轨" : "主音轨";
			if (isPlaying) startCurrentTrack();
			return true;
		}

		// Scrubbing on progress bar
		if (mx >= barRect.x && mx <= barRect.x + barRect.w && my >= barRect.y - 8 && my <= barRect.y + barRect.h + 8) {
			var norm = Math.max(0.0, Math.min(1.0, (mx - barRect.x) / barRect.w));
			elapsedTrackSec = norm * activeTrackDuration;
			if (dynChannel != null) {
				try { dynChannel.position = elapsedTrackSec; } catch (_:Dynamic) {}
			}
			redrawProgressBar();
			return true;
		}

		// Left track list clicks
		if (mx >= LIST_X && mx <= LIST_X + LIST_W && my >= LIST_Y && my <= LIST_Y + LIST_H) {
			var ly = my - (LIST_Y + 6) + listScrollY;
			var idx = Std.int(ly / ROW_H);
			if (idx >= 0 && idx < rows.length) {
				audio.playSfx("pick");
				selectTrack(idx, true);
			}
			return true;
		}

		return true;
	}

	public function handleWheel(delta:Float, mx:Float, my:Float):Bool {
		if (!isOpen) return false;
		var step = delta * 36.0;
		if (mx >= DESC_X - 10 && mx <= DESC_X + DESC_W + 10 && my >= DESC_Y - 10 && my <= DESC_Y + DESC_H + 10) {
			if (descMaxScrollY > 0) {
				descScrollY = Math.max(0.0, Math.min(descMaxScrollY, descScrollY + step));
				descContent.y = -descScrollY;
				redrawDescScrollbar();
			}
		} else {
			if (listMaxScrollY > 0) {
				listScrollY = Math.max(0.0, Math.min(listMaxScrollY, listScrollY + step));
				listContent.y = -listScrollY;
				redrawListScrollbar();
			}
		}
		return true;
	}

	public function update(dt:Float, mx:Float, my:Float):Void {
		if (!isOpen) return;
		animTime += dt;

		// Twinkling starfield
		starGfx.clear();
		for (st in stars) {
			var a = 0.25 + 0.55 * (0.5 + 0.5 * Math.sin(animTime * st.speed + st.phase));
			starGfx.beginFill(0xE8EEFF, a);
			starGfx.drawCircle(st.x, st.y, st.r);
			starGfx.endFill();
		}

		// Vinyl spin + tonearm pivot + Note-block pulse
		var playingNow = isPlaying && !isPaused;
		var targetSpd = playingNow ? 2.1 : 0.0;
		vinylSpeed += (targetSpd - vinylSpeed) * Math.min(1.0, dt * 5.0);
		vinylAngle += vinylSpeed * dt;
		vinylMount.rotation = vinylAngle;

		var targetArm = playingNow ? 0.14 : -0.35;
		tonearmAngle += (targetArm - tonearmAngle) * Math.min(1.0, dt * 6.0);
		tonearmMount.rotation = tonearmAngle;

		if (playingNow) {
			var beat = Math.abs(Math.sin(animTime * 4.5));
			noteBlockMount.scaleX = 1.0 + beat * 0.08;
			noteBlockMount.scaleY = 1.0 - beat * 0.06;
			noteBlockMount.y = RIGHT_Y + 94 - beat * 4.0;
			noteSpawnTimer -= dt;
			if (noteSpawnTimer <= 0) {
				noteSpawnTimer = 0.42;
				spawnFloatingNote();
			}

			if (dynChannel != null) {
				try {
					elapsedTrackSec = dynChannel.position;
					if (dynChannel.duration > 1.0) activeTrackDuration = dynChannel.duration;
				} catch (_:Dynamic) {}
			} else {
				elapsedTrackSec += dt;
				if (activeTrackDuration > 0 && elapsedTrackSec >= activeTrackDuration) {
					elapsedTrackSec -= activeTrackDuration;
				}
			}
			redrawProgressBar();
		} else {
			noteBlockMount.scaleX += (1.0 - noteBlockMount.scaleX) * Math.min(1.0, dt * 8.0);
			noteBlockMount.scaleY += (1.0 - noteBlockMount.scaleY) * Math.min(1.0, dt * 8.0);
			noteBlockMount.y += ((RIGHT_Y + 94) - noteBlockMount.y) * Math.min(1.0, dt * 8.0);
		}

		// Update floating notes
		var i = floatingNotes.length - 1;
		while (i >= 0) {
			var n = floatingNotes[i];
			n.life += dt;
			if (n.life >= n.maxLife) {
				n.gfx.remove();
				floatingNotes.splice(i, 1);
			} else {
				n.x += (n.vx + Math.sin(animTime * 6.0 + n.phase) * 10.0) * dt;
				n.y += n.vy * dt;
				n.gfx.setPosition(n.x, n.y);
				n.gfx.alpha = 1.0 - (n.life / n.maxLife);
			}
			i--;
		}

		// 16-bar Equalizer visualizer
		eqGfx.clear();
		var eqX = RIGHT_X + 276.0;
		var eqBaseY = RIGHT_Y + 132.0;
		var barW = 14.0;
		var barGap = 5.0;
		for (b in 0...16) {
			var h = playingNow
				? (14.0 + (0.5 + 0.5 * Math.sin(animTime * (4.0 + b * 0.45) + b * 0.9)) * 74.0)
				: (6.0 + (0.5 + 0.5 * Math.sin(animTime * 1.2 + b * 0.5)) * 6.0);
			var col = playingSubTrack
				? (b % 2 == 0 ? 0xFF884D : 0xFFC266)
				: (b % 3 == 0 ? 0x5CC8FF : (b % 3 == 1 ? 0x7A9EFF : 0x7EF5B2));
			eqGfx.beginFill(col, playingNow ? 0.92 : 0.32);
			eqGfx.drawRoundedRect(eqX + b * (barW + barGap), eqBaseY - h, barW, h, 3);
			eqGfx.endFill();
		}

		// Button hover feedback
		closeBtnBg.tile = inRect(mx, my, closeBtnRect) ? assets.uiButtonHighlight : assets.uiButton;
		prevBg.tile = inRect(mx, my, prevRect) ? assets.uiButtonHighlight : assets.uiButton;
		playPauseBg.tile = inRect(mx, my, playPauseRect) ? assets.uiButtonHighlight : assets.uiButton;
		stopBg.tile = inRect(mx, my, stopRect) ? assets.uiButtonHighlight : assets.uiButton;
		nextBg.tile = inRect(mx, my, nextRect) ? assets.uiButtonHighlight : assets.uiButton;
		if (subTrackBg.visible) {
			subTrackBg.tile = playingSubTrack
				? assets.uiButtonPressed
				: (inRect(mx, my, subTrackRect) ? assets.uiButtonHighlight : assets.uiButton);
		}

		// Track row hover
		var newHov = -1;
		if (mx >= LIST_X && mx <= LIST_X + LIST_W && my >= LIST_Y && my <= LIST_Y + LIST_H) {
			var ly = my - (LIST_Y + 6) + listScrollY;
			var idx = Std.int(ly / ROW_H);
			if (idx >= 0 && idx < rows.length) newHov = idx;
		}
		if (newHov != hoveredRowIdx) {
			hoveredRowIdx = newHov;
			redrawRowStates();
		}
	}

	static inline function inRect(mx:Float, my:Float, r:{x:Float, y:Float, w:Float, h:Float}):Bool {
		return mx >= r.x && mx <= r.x + r.w && my >= r.y && my <= r.y + r.h;
	}
}
