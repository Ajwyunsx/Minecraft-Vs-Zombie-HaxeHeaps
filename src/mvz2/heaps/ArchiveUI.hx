package mvz2.heaps;

import h2d.Bitmap;
import h2d.Graphics;
import h2d.Mask;
import h2d.Object;
import h2d.ScaleGrid;
import h2d.Text;
import mvz2.data.MetaCatalog;
import mvz2.data.SaveManager;
import mvz2.data.TalkData.TalkGroup;

typedef ArchiveTabItem = {
	id:String,
	label:String,
	x:Float,
	y:Float,
	w:Float,
	h:Float,
	bgGfx:Graphics,
	txt:Text
};

typedef ArchiveListRow = {
	index:Int,
	meta:ArchiveEntryMeta,
	group:TalkGroup,
	seen:Bool,
	y:Float,
	h:Float,
	bgGfx:Graphics,
	titleTxt:Text,
	subTxt:Text
};

/**
 * 1:1 MVZ2 Talk Archive UI (Assets/Prefabs/Archive/Archive.prefab + ArchiveController.cs + DetailsArchivePage.cs):
 *   - Chapter tabs for ALL 8 chapters (序章, 万圣夜, 梦境世界, 辉针城, 梦殿大祀庙, 圣辇船, 地灵殿, 妖怪之山) + 全部.
 *   - Type filter chips (入场, 结束, 地图, 商店, 纸条, 特殊).
 *   - Left scrollable list of all talk groups from AssetBank.talkDb (cross-indexed with MetaCatalog document order).
 *   - Right 1:1 DetailsArchivePage showing sections/music/tags metadata, scrollable CJK-wrapped full transcript,
 *     and direct replay through TalkUI via onReplayTalk callback (or optional TalkUI instance).
 */
class ArchiveUI {
	static inline final VIEW_W:Float = LevelRenderer.VIEW_WIDTH;
	static inline final VIEW_H:Float = LevelRenderer.VIEW_HEIGHT;

	static inline final LIST_X:Float = 22.0;
	static inline final LIST_Y:Float = 132.0;
	static inline final LIST_W:Float = 412.0;
	static inline final LIST_H:Float = 416.0;
	static inline final ROW_H:Float = 46.0;

	static inline final DETAIL_X:Float = 450.0;
	static inline final DETAIL_Y:Float = 132.0;
	static inline final DETAIL_W:Float = 552.0;
	static inline final DETAIL_H:Float = 416.0;

	static inline final SCRIPT_X:Float = 464.0;
	static inline final SCRIPT_Y:Float = 250.0;
	static inline final SCRIPT_W:Float = 524.0;
	static inline final SCRIPT_H:Float = 286.0;

	public final root:Object;
	final assets:AssetBank;
	final save:SaveManager;
	final catalog:MetaCatalog;
	final audio:AudioPlayer;
	final talkUI:Null<TalkUI>;

	// Header & Close button
	final closeBtnRect = {x: 868.0, y: 12.0, w: 132.0, h: 36.0};
	final closeBtnBg:ScaleGrid;

	// Chapter tabs & type chips
	final chapterTabs:Array<ArchiveTabItem> = [];
	final typeChips:Array<ArchiveTabItem> = [];

	// Left scrollable list
	final listMask:Mask;
	final listContent:Object;
	final listScrollGfx:Graphics;
	final rows:Array<ArchiveListRow> = [];
	var listScrollY:Float = 0.0;
	var listMaxScrollY:Float = 0.0;
	var hoveredRowIdx:Int = -1;

	// Right DetailsArchivePage panel
	final detailTitleTxt:Text;
	final detailMetaTxt:Text;
	final playBtnRect = {x: 856.0, y: 152.0, w: 132.0, h: 42.0};
	final playBtnBg:ScaleGrid;
	final playBtnTxt:Text;

	final scriptMask:Mask;
	final scriptContent:Object;
	final scriptScrollGfx:Graphics;
	var scriptScrollY:Float = 0.0;
	var scriptMaxScrollY:Float = 0.0;

	final footerTxt:Text;

	// Combined master list of all talk groups
	final allItems:Array<{meta:ArchiveEntryMeta, group:TalkGroup}> = [];

	public var isOpen:Bool = false;
	public var onClose:Null<Void->Void> = null;
	public var onReplayTalk:Null<String->Void> = null;

	var activeChapter:String = "all";
	var activeTypeTag:String = "all";
	var selectedRowIdx:Int = -1;
	var replayingInline:Bool = false;

	public function new(assets:AssetBank, save:SaveManager, catalog:MetaCatalog, audio:AudioPlayer, parent:Object, ?talkUI:TalkUI) {
		this.assets = assets;
		this.save = save;
		this.catalog = catalog;
		this.audio = audio;
		this.talkUI = talkUI;
		this.root = new Object(parent);
		this.root.visible = false;

		catalog.loadAll(assets.readText, save);

		// 1. Dark parchment/wood archive backdrop
		var bgGfx = new Graphics(root);
		bgGfx.beginFill(0x1B1714, 1.0);
		bgGfx.drawRect(0, 0, VIEW_W, VIEW_H);
		bgGfx.endFill();

		if (assets.mainmenuSprucePlanks != null) {
			for (r in 0...10) {
				for (c in 0...17) {
					var p = new Bitmap(assets.mainmenuSprucePlanks, root);
					p.setPosition(c * 64, r * 64);
					p.setScale(4.0);
					p.color.set(0.32, 0.28, 0.25, 1.0);
				}
			}
		}

		// Top header bar
		var hdrGfx = new Graphics(root);
		hdrGfx.beginFill(0x130F0C, 0.90);
		hdrGfx.drawRect(0, 0, VIEW_W, 56);
		hdrGfx.endFill();
		hdrGfx.lineStyle(2, 0x7A6044, 0.9);
		hdrGfx.moveTo(0, 56);
		hdrGfx.lineTo(VIEW_W, 56);

		var titleTxt = new Text(assets.cnFont, root);
		titleTxt.text = "对话档案";
		titleTxt.setPosition(24, 12);
		titleTxt.setScale(1.0);
		titleTxt.textColor = 0xFFE680;
		titleTxt.dropShadow = {dx: 2, dy: 2, color: 0x000000, alpha: 0.95};

		var subTitleTxt = new Text(assets.cnFont, root);
		subTitleTxt.text = "全 8 章主线与香霖堂剧情完整收录";
		subTitleTxt.setPosition(168, 21);
		subTitleTxt.setScale(0.60);
		subTitleTxt.textColor = 0xC8B8A2;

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

		// 2. Chapter Tab Bar (全部 + ALL 8 chapters!)
		var chSpecs = [
			{id: "all", label: "全部"},
			{id: "prologue", label: "序章"},
			{id: "halloween", label: "万圣夜"},
			{id: "dream", label: "梦境世界"},
			{id: "castle", label: "辉针城"},
			{id: "mausoleum", label: "梦殿大祀庙"},
			{id: "ship", label: "圣辇船"},
			{id: "palace", label: "地灵殿"},
			{id: "mountain", label: "妖怪之山"}
		];
		var tx = 22.0;
		var ty = 62.0;
		var th = 30.0;
		for (cs in chSpecs) {
			var tw = cs.label.length >= 5 ? 124.0 : (cs.label.length == 4 ? 108.0 : (cs.label.length == 3 ? 96.0 : 82.0));
			var g = new Graphics(root);
			var t = new Text(assets.cnFont, root);
			t.text = cs.label;
			t.setPosition(tx + tw * 0.5, ty + 6);
			t.setScale(0.60);
			t.textAlign = Center;
			t.textColor = 0xFFFFFF;
			chapterTabs.push({id: cs.id, label: cs.label, x: tx, y: ty, w: tw, h: th, bgGfx: g, txt: t});
			tx += tw + 6.0;
		}

		// 3. Sub-filter Type Chips
		var chipSpecs = [
			{id: "all", label: "全部类型"},
			{id: "mvz2:intro", label: "入场对话"},
			{id: "mvz2:over", label: "结束对话"},
			{id: "mvz2:map", label: "地图对话"},
			{id: "mvz2:store", label: "商店对话"},
			{id: "mvz2:note", label: "纸条"},
			{id: "mvz2:special", label: "特殊"}
		];
		var cx = 22.0;
		var cy = 98.0;
		var ch = 26.0;
		for (sp in chipSpecs) {
			var cw = sp.label.length >= 4 ? 96.0 : 66.0;
			var g = new Graphics(root);
			var t = new Text(assets.cnFont, root);
			t.text = sp.label;
			t.setPosition(cx + cw * 0.5, cy + 4);
			t.setScale(0.56);
			t.textAlign = Center;
			t.textColor = 0xD8CCB8;
			typeChips.push({id: sp.id, label: sp.label, x: cx, y: cy, w: cw, h: ch, bgGfx: g, txt: t});
			cx += cw + 8.0;
		}

		// 4. Left Talk Group List Panel (9-slice form.png)
		var leftForm = new ScaleGrid(assets.uiForm, 10, 10, root);
		leftForm.setPosition(LIST_X - 4, LIST_Y - 4);
		leftForm.width = LIST_W + 8;
		leftForm.height = LIST_H + 8;

		var leftWell = new Graphics(root);
		leftWell.beginFill(0x16120F, 0.80);
		leftWell.lineStyle(1, 0x4E3D2E, 0.9);
		leftWell.drawRect(LIST_X, LIST_Y, LIST_W, LIST_H);
		leftWell.endFill();

		listMask = new Mask(Std.int(LIST_W - 12), Std.int(LIST_H - 8), root);
		listMask.setPosition(LIST_X + 4, LIST_Y + 4);
		listContent = new Object(listMask);
		listScrollGfx = new Graphics(root);

		// 5. Right DetailsArchivePage Panel
		var rightForm = new ScaleGrid(assets.uiForm, 10, 10, root);
		rightForm.setPosition(DETAIL_X - 4, DETAIL_Y - 4);
		rightForm.width = DETAIL_W + 8;
		rightForm.height = DETAIL_H + 8;

		var detailHeaderBg = new Graphics(root);
		detailHeaderBg.beginFill(0x231B15, 0.92);
		detailHeaderBg.lineStyle(1, 0x6B523B, 0.95);
		detailHeaderBg.drawRoundedRect(DETAIL_X + 8, DETAIL_Y + 8, DETAIL_W - 16, 102, 5);
		detailHeaderBg.endFill();

		detailTitleTxt = new Text(assets.cnFont, root);
		detailTitleTxt.setPosition(DETAIL_X + 20, DETAIL_Y + 18);
		detailTitleTxt.setScale(0.84);
		detailTitleTxt.textColor = 0xFFE680;
		detailTitleTxt.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.95};

		detailMetaTxt = new Text(assets.cnFont, root);
		detailMetaTxt.setPosition(DETAIL_X + 20, DETAIL_Y + 50);
		detailMetaTxt.setScale(0.58);
		detailMetaTxt.lineSpacing = 4;
		detailMetaTxt.textColor = 0xDCD0BE;

		// Prominent Play / Replay Talk button
		playBtnBg = new ScaleGrid(assets.uiButton, 8, 8, root);
		playBtnBg.setPosition(playBtnRect.x, playBtnRect.y);
		playBtnBg.width = playBtnRect.w;
		playBtnBg.height = playBtnRect.h;

		playBtnTxt = new Text(assets.cnFont, root);
		playBtnTxt.text = "播放对话";
		playBtnTxt.setPosition(playBtnRect.x + playBtnRect.w * 0.5, playBtnRect.y + 10);
		playBtnTxt.setScale(0.74);
		playBtnTxt.textAlign = Center;
		playBtnTxt.textColor = 0xAAFF99;
		playBtnTxt.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.95};

		// Parchment transcript box
		var scriptBg = new Graphics(root);
		scriptBg.beginFill(0xF0E3C7, 0.97);
		scriptBg.lineStyle(2, 0x8F6D45, 0.95);
		scriptBg.drawRoundedRect(SCRIPT_X - 4, SCRIPT_Y - 6, SCRIPT_W + 8, SCRIPT_H + 12, 5);
		scriptBg.endFill();

		scriptMask = new Mask(Std.int(SCRIPT_W - 10), Std.int(SCRIPT_H), root);
		scriptMask.setPosition(SCRIPT_X + 2, SCRIPT_Y);
		scriptContent = new Object(scriptMask);
		scriptScrollGfx = new Graphics(root);

		// Footer bar
		var footerGfx = new Graphics(root);
		footerGfx.beginFill(0x130F0C, 0.88);
		footerGfx.drawRect(0, VIEW_H - 40, VIEW_W, 40);
		footerGfx.endFill();

		footerTxt = new Text(assets.cnFont, root);
		footerTxt.setPosition(24, VIEW_H - 30);
		footerTxt.setScale(0.60);
		footerTxt.textColor = 0xD8CCB8;

		var hintTxt = new Text(assets.cnFont, root);
		hintTxt.text = "单击查看剧本 · 点击「播放对话」回放演出 · 滚轮滚动 · ESC 返回";
		hintTxt.setPosition(VIEW_W - 22, VIEW_H - 30);
		hintTxt.setScale(0.56);
		hintTxt.textAlign = Right;
		hintTxt.textColor = 0xA89B87;

		indexAllTalkGroups();
	}

	function indexAllTalkGroups():Void {
		allItems.resize(0);
		var seenIds:Map<String, Bool> = new Map();

		// 1. Add all ordered entries from MetaCatalog (all 8 chapter talk XMLs in exact MVZ2 order!)
		for (meta in catalog.archiveEntries) {
			var grp = assets.talkDb.getGroup(meta.groupId);
			if (grp == null) continue;
			allItems.push({meta: meta, group: grp});
			seenIds.set(meta.groupId, true);
		}

		// 2. Include any extra talk groups present in assets.talkDb not yet indexed
		for (gid => grp in assets.talkDb.groups) {
			if (seenIds.exists(gid)) continue;
			var ch = inferChapterFromGroupId(gid);
			var sCount = 0;
			for (sec in grp.sections) sCount += sec.sentences.length;
			var fallbackMeta:ArchiveEntryMeta = {
				groupId: gid,
				chapterId: ch,
				archiveName: grp.archiveName,
				background: "",
				music: "",
				tags: ['mvz2:$ch'],
				unlockFlags: [],
				docOrder: 9000,
				groupOrder: 0,
				sectionCount: grp.sections.length,
				sentenceCount: sCount
			};
			allItems.push({meta: fallbackMeta, group: grp});
		}
	}

	static function inferChapterFromGroupId(gid:String):String {
		var s = MetaCatalog.stripNamespace(gid);
		if (s == "tutorial" || StringTools.startsWith(s, "prologue")) return "prologue";
		for (ch in ["halloween", "dream", "castle", "mausoleum", "ship", "palace", "mountain"]) {
			if (StringTools.startsWith(s, ch)) return ch;
		}
		if (StringTools.startsWith(s, "kourindou") || StringTools.startsWith(s, "gensokyo")) return "dream";
		return "prologue";
	}

	public function open(?initialChapter:String):Void {
		isOpen = true;
		replayingInline = false;
		root.visible = true;
		if (initialChapter != null && initialChapter.length > 0) {
			activeChapter = initialChapter;
		}
		hoveredRowIdx = -1;
		rebuildFilteredList();
	}

	public function close():Void {
		if (!isOpen) return;
		isOpen = false;
		replayingInline = false;
		root.visible = false;
		if (onClose != null) onClose();
	}

	public function handleEscape():Bool {
		if (!isOpen) return false;
		if (replayingInline && talkUI != null && talkUI.isOpen) {
			talkUI.skip();
			return true;
		}
		audio.playSfx("tap");
		close();
		return true;
	}

	function matchesFilter(meta:ArchiveEntryMeta):Bool {
		if (activeChapter != "all") {
			var chMatch = (meta.chapterId == activeChapter)
				|| meta.tags.indexOf('mvz2:$activeChapter') >= 0
				|| (activeChapter == "dream" && meta.tags.indexOf("mvz2:gensokyo") >= 0);
			if (!chMatch) return false;
		}
		if (activeTypeTag != "all") {
			if (meta.tags.indexOf(activeTypeTag) < 0) return false;
		}
		return true;
	}

	function rebuildFilteredList():Void {
		listContent.removeChildren();
		rows.resize(0);
		listScrollY = 0.0;
		selectedRowIdx = -1;

		var idx = 0;
		var seenCount = 0;
		for (item in allItems) {
			if (!matchesFilter(item.meta)) continue;
			var seen = save.hasSeenTalk(item.meta.groupId) || save.isChapterUnlocked(item.meta.chapterId);
			if (seen) seenCount++;

			var ry = idx * ROW_H;
			var rowObj = new Object(listContent);
			rowObj.setPosition(0, ry);

			var bgGfx = new Graphics(rowObj);
			var nm = item.meta.archiveName.length > 16
				? (item.meta.archiveName.substr(0, 15) + "…")
				: item.meta.archiveName;

			var titleTxt = new Text(assets.cnFont, rowObj);
			titleTxt.text = nm;
			titleTxt.setPosition(18, 6);
			titleTxt.setScale(0.62);
			titleTxt.textColor = 0xF2E8D6;

			var chLabel = catalog.getArchiveTagName('mvz2:${item.meta.chapterId}');
			var subTxt = new Text(assets.cnFont, rowObj);
			subTxt.text = '$chLabel · ${item.meta.sectionCount}段 ${item.meta.sentenceCount}句';
			subTxt.setPosition(18, 26);
			subTxt.setScale(0.48);
			subTxt.textColor = 0xA99B88;

			rows.push({
				index: idx,
				meta: item.meta,
				group: item.group,
				seen: seen,
				y: ry,
				h: ROW_H,
				bgGfx: bgGfx,
				titleTxt: titleTxt,
				subTxt: subTxt
			});
			idx++;
		}

		listMaxScrollY = Math.max(0.0, rows.length * ROW_H - (LIST_H - 8));
		listContent.y = 0.0;

		footerTxt.text = '全档案 ${allItems.length} 条 · 当前显示 ${rows.length} 条 · 已解锁/已阅 $seenCount 条';

		if (rows.length > 0) {
			selectRow(0);
		} else {
			clearDetails();
		}
		redrawTabsAndChips(-1, -1);
		redrawRowStates();
		redrawListScrollbar();
	}

	function clearDetails():Void {
		detailTitleTxt.text = "当前筛选下暂无对话";
		detailMetaTxt.text = "请切换上方章节或类型筛选。";
		scriptContent.removeChildren();
		scriptScrollY = 0.0;
		scriptMaxScrollY = 0.0;
		playBtnBg.tile = assets.uiButtonDisabled;
		redrawScriptScrollbar();
	}

	function selectRow(idx:Int):Void {
		if (idx < 0 || idx >= rows.length) {
			clearDetails();
			return;
		}
		selectedRowIdx = idx;
		var r = rows[idx];
		var m = r.meta;
		var grp = r.group;

		detailTitleTxt.text = m.archiveName.length > 18 ? (m.archiveName.substr(0, 17) + "…") : m.archiveName;

		var tagNames:Array<String> = [];
		for (t in m.tags) tagNames.push(catalog.getArchiveTagName(t));
		var tagStr = tagNames.length > 0 ? tagNames.join(" / ") : catalog.getArchiveTagName('mvz2:${m.chapterId}');
		var musicStr = catalog.getMusicDisplayName(m.music);
		detailMetaTxt.text = '段落：${grp.sections.length} 段（共 ${m.sentenceCount} 句）   音乐：$musicStr\n分类：$tagStr';

		// Render full scrollable transcript (exact DetailsArchivePage.cs style!)
		scriptContent.removeChildren();
		scriptScrollY = 0.0;
		scriptContent.y = 0.0;

		var yOff = 4.0;
		var scale = 0.58;
		var wrapW = SCRIPT_W - 22.0;

		for (sIdx in 0...grp.sections.length) {
			var sec = grp.sections[sIdx];
			var secLabel = (sec.description != null && StringTools.trim(sec.description).length > 0)
				? ('— 第 ${sIdx + 1} 段：' + StringTools.trim(sec.description) + ' —')
				: ('— 第 ${sIdx + 1} 段 —');

			var secTxt = new Text(assets.cnFont, scriptContent);
			secTxt.text = assets.wrapCnText(secLabel, wrapW, 0.56);
			secTxt.setPosition(4, yOff);
			secTxt.setScale(0.56);
			secTxt.textColor = 0x1A3D8F;
			yOff += secTxt.textHeight * 0.56 + 6.0;

			for (sent in sec.sentences) {
				var spk = sent.speakerName != null && sent.speakerName.length > 0
					? sent.speakerName
					: (sent.speaker.length > 0 ? assets.talkDb.getCharacterName(sent.speaker) : "旁白");
				if (spk.length == 0) spk = "旁白";
				var line = '【$spk】${sent.text}';
				var lTxt = new Text(assets.cnFont, scriptContent);
				lTxt.text = assets.wrapCnText(line, wrapW, scale);
				lTxt.setPosition(6, yOff);
				lTxt.setScale(scale);
				lTxt.lineSpacing = 3;
				lTxt.textColor = 0x24180E;
				yOff += lTxt.textHeight * scale + 5.0;
			}
			yOff += 8.0;
		}

		scriptMaxScrollY = Math.max(0.0, yOff - SCRIPT_H);
		redrawRowStates();
		redrawScriptScrollbar();
	}

	function triggerReplaySelected():Void {
		if (selectedRowIdx < 0 || selectedRowIdx >= rows.length) return;
		var groupId = rows[selectedRowIdx].meta.groupId;
		audio.playSfx("pick");
		save.markTalkSeen(groupId);

		if (onReplayTalk != null) {
			onReplayTalk(groupId);
			return;
		}
		if (talkUI != null) {
			replayingInline = true;
			root.visible = false;
			talkUI.startGroup(groupId, () -> {
				replayingInline = false;
				if (isOpen) {
					root.visible = true;
					rebuildFilteredList();
				}
			});
		}
	}

	function redrawTabsAndChips(mx:Float, my:Float):Void {
		for (tb in chapterTabs) {
			var active = (tb.id == activeChapter);
			var hov = mx >= tb.x && mx <= tb.x + tb.w && my >= tb.y && my <= tb.y + tb.h;
			tb.bgGfx.clear();
			tb.bgGfx.beginFill(active ? 0x6B4B2A : (hov ? 0x3D2E22 : 0x261E18), 0.96);
			tb.bgGfx.lineStyle(1, active ? 0xFFE680 : 0x6A523B, 0.95);
			tb.bgGfx.drawRoundedRect(tb.x, tb.y, tb.w, tb.h, 4);
			tb.bgGfx.endFill();
			tb.txt.textColor = active ? 0xFFE680 : 0xEAE0D0;
		}
		for (ch in typeChips) {
			var active = (ch.id == activeTypeTag);
			var hov = mx >= ch.x && mx <= ch.x + ch.w && my >= ch.y && my <= ch.y + ch.h;
			ch.bgGfx.clear();
			ch.bgGfx.beginFill(active ? 0x355C48 : (hov ? 0x2E2A26 : 0x1E1B18), 0.94);
			ch.bgGfx.lineStyle(1, active ? 0x8EF0B8 : 0x52463A, 0.9);
			ch.bgGfx.drawRoundedRect(ch.x, ch.y, ch.w, ch.h, 12);
			ch.bgGfx.endFill();
			ch.txt.textColor = active ? 0xAAFFCC : 0xC8BAA6;
		}
	}

	function redrawRowStates():Void {
		for (r in rows) {
			var isSel = (r.index == selectedRowIdx);
			var isHov = (r.index == hoveredRowIdx);
			r.bgGfx.clear();
			if (isSel) {
				r.bgGfx.beginFill(0x4D3622, 0.96);
				r.bgGfx.lineStyle(1, 0xFFE680, 0.95);
				r.bgGfx.drawRoundedRect(2, 2, LIST_W - 18, r.h - 4, 4);
				r.bgGfx.endFill();
			} else if (isHov) {
				r.bgGfx.beginFill(0x2E241C, 0.88);
				r.bgGfx.drawRoundedRect(2, 2, LIST_W - 18, r.h - 4, 4);
				r.bgGfx.endFill();
			} else {
				r.bgGfx.beginFill(0x1E1915, 0.65);
				r.bgGfx.drawRoundedRect(2, 2, LIST_W - 18, r.h - 4, 4);
				r.bgGfx.endFill();
			}
			// Seen/Unlocked indicator dot
			r.bgGfx.beginFill(r.seen ? 0x55D982 : 0xC98D3E, 1.0);
			r.bgGfx.drawCircle(10, r.h * 0.5, 3.5);
			r.bgGfx.endFill();

			r.titleTxt.textColor = isSel ? 0xFFE680 : 0xF0E6D4;
		}
	}

	function redrawListScrollbar():Void {
		listScrollGfx.clear();
		if (listMaxScrollY <= 1.0) return;
		var tx = LIST_X + LIST_W - 8;
		var ty = LIST_Y + 6;
		var th = LIST_H - 12;
		listScrollGfx.beginFill(0x0E0B08, 0.7);
		listScrollGfx.drawRoundedRect(tx, ty, 6, th, 3);
		listScrollGfx.endFill();
		var ratio = Math.min(1.0, (LIST_H - 8) / (LIST_H - 8 + listMaxScrollY));
		var thumbH = Math.max(24.0, th * ratio);
		var t = listScrollY / listMaxScrollY;
		listScrollGfx.beginFill(0xC6A26B, 0.92);
		listScrollGfx.drawRoundedRect(tx, ty + (th - thumbH) * t, 6, thumbH, 3);
		listScrollGfx.endFill();
	}

	function redrawScriptScrollbar():Void {
		scriptScrollGfx.clear();
		if (scriptMaxScrollY <= 1.0) return;
		var tx = SCRIPT_X + SCRIPT_W - 6;
		var ty = SCRIPT_Y + 2;
		var th = SCRIPT_H - 4;
		scriptScrollGfx.beginFill(0xC2AA80, 0.45);
		scriptScrollGfx.drawRoundedRect(tx, ty, 5, th, 2);
		scriptScrollGfx.endFill();
		var ratio = Math.min(1.0, SCRIPT_H / (SCRIPT_H + scriptMaxScrollY));
		var thumbH = Math.max(22.0, th * ratio);
		var t = scriptScrollY / scriptMaxScrollY;
		scriptScrollGfx.beginFill(0x7A5630, 0.92);
		scriptScrollGfx.drawRoundedRect(tx, ty + (th - thumbH) * t, 5, thumbH, 2);
		scriptScrollGfx.endFill();
	}

	public function handleClick(mx:Float, my:Float):Bool {
		if (!isOpen) return false;
		if (replayingInline && talkUI != null && talkUI.isOpen) {
			talkUI.handleClick(mx, my);
			return true;
		}

		// Close button
		if (inRect(mx, my, closeBtnRect)) {
			audio.playSfx("tap");
			close();
			return true;
		}

		// Chapter tabs
		for (tb in chapterTabs) {
			if (mx >= tb.x && mx <= tb.x + tb.w && my >= tb.y && my <= tb.y + tb.h) {
				if (activeChapter != tb.id) {
					activeChapter = tb.id;
					audio.playSfx("paper");
					rebuildFilteredList();
				} else {
					audio.playSfx("tap");
				}
				return true;
			}
		}

		// Type filter chips
		for (ch in typeChips) {
			if (mx >= ch.x && mx <= ch.x + ch.w && my >= ch.y && my <= ch.y + ch.h) {
				if (activeTypeTag != ch.id) {
					activeTypeTag = ch.id;
					audio.playSfx("tap");
					rebuildFilteredList();
				}
				return true;
			}
		}

		// Play Talk button
		if (selectedRowIdx >= 0 && inRect(mx, my, playBtnRect)) {
			triggerReplaySelected();
			return true;
		}

		// Left list row click (first click previews; clicking already-selected row replays immediately!)
		if (mx >= LIST_X && mx <= LIST_X + LIST_W && my >= LIST_Y && my <= LIST_Y + LIST_H) {
			var ly = my - (LIST_Y + 4) + listScrollY;
			var idx = Std.int(ly / ROW_H);
			if (idx >= 0 && idx < rows.length) {
				if (idx == selectedRowIdx) {
					triggerReplaySelected();
				} else {
					audio.playSfx("tap");
					selectRow(idx);
				}
			}
			return true;
		}

		return true;
	}

	public function handleWheel(delta:Float, mx:Float, my:Float):Bool {
		if (!isOpen || replayingInline) return false;
		var step = delta * 36.0;
		if (mx >= DETAIL_X && mx <= DETAIL_X + DETAIL_W && my >= DETAIL_Y && my <= DETAIL_Y + DETAIL_H) {
			if (scriptMaxScrollY > 0) {
				scriptScrollY = Math.max(0.0, Math.min(scriptMaxScrollY, scriptScrollY + step));
				scriptContent.y = -scriptScrollY;
				redrawScriptScrollbar();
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
		if (replayingInline && talkUI != null && talkUI.isOpen) {
			talkUI.update(dt, mx, my);
			return;
		}

		closeBtnBg.tile = inRect(mx, my, closeBtnRect) ? assets.uiButtonHighlight : assets.uiButton;
		if (selectedRowIdx >= 0) {
			playBtnBg.tile = inRect(mx, my, playBtnRect) ? assets.uiButtonHighlight : assets.uiButton;
		} else {
			playBtnBg.tile = assets.uiButtonDisabled;
		}

		redrawTabsAndChips(mx, my);

		var newHov = -1;
		if (mx >= LIST_X && mx <= LIST_X + LIST_W && my >= LIST_Y && my <= LIST_Y + LIST_H) {
			var ly = my - (LIST_Y + 4) + listScrollY;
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
