package mvz2.heaps;

import h2d.Graphics;
import h2d.Mask;
import h2d.Object;
import h2d.ScaleGrid;
import h2d.Text;
import haxe.Json;
import hxd.Key;
import mvz2.data.SaveManager;

typedef UserProfileEntry = {
	id:Int,
	name:String,
	createdAt:Float,
	clearedCount:Int,
	chapter:String
};

typedef UserProfilesFile = {
	activeId:Int,
	nextId:Int,
	users:Array<UserProfileEntry>
};

enum ProfileModalMode {
	None;
	CreateNew;
	Rename;
	ConfirmDelete;
}

typedef ActionBtn = {
	id:String,
	label:String,
	x:Float,
	y:Float,
	w:Float,
	h:Float,
	bg:ScaleGrid,
	txt:Text,
	enabled:Bool
};

typedef ProfileRowHit = {
	isCreateBtn:Bool,
	listIdx:Int,
	y:Float,
	h:Float,
	bg:Graphics
};

typedef PresetChip = {
	name:String,
	x:Float,
	y:Float,
	w:Float,
	h:Float,
	bg:Graphics
};

/**
 * 1:1 MVZ2 User Profile Management Dialog (Assets/Scripts/MVZ2/UI/Dialogs/UserManageDialog.cs + InputNameDialog.cs):
 *   - Supports up to 8 user profiles (MAX_USER_COUNT = 8), active profile indicator, selection,
 *     create new profile (keyboard + Unicode text input + one-click preset chips), rename, switch,
 *     and delete with safety confirmation modal.
 *   - Persists profile roster cleanly to mvz2_users.json (#if sys) and falls back gracefully on JS.
 */
class UserProfileUI {
	public static inline final USERS_SAVE_PATH:String = "mvz2_users.json";
	public static inline final MAX_USER_COUNT:Int = 8;
	static inline final MAX_NAME_LEN:Int = 16;

	static inline final PANEL_X:Float = 172.0;
	static inline final PANEL_Y:Float = 62.0;
	static inline final PANEL_W:Float = 680.0;
	static inline final PANEL_H:Float = 476.0;

	static inline final LIST_X:Float = 198.0;
	static inline final LIST_Y:Float = 148.0;
	static inline final LIST_W:Float = 436.0;
	static inline final LIST_H:Float = 358.0;

	static final PRESET_NAMES:Array<String> = [
		"史蒂夫", "爱丽丝", "戴夫", "博丽灵梦",
		"雾雨魔理沙", "河城荷取", "古明地觉", "朱鹭子"
	];

	public final root:Object;
	final assets:AssetBank;
	final save:SaveManager;

	var profilesData:UserProfilesFile;
	var orderedIds:Array<Int> = [];
	var selectedIdx:Int = 0;

	final subtitleTxt:Text;
	final listMask:Mask;
	final listContent:Object;
	final scrollBarGfx:Graphics;
	final rowHits:Array<ProfileRowHit> = [];
	final actionBtns:Array<ActionBtn> = [];

	var scrollY:Float = 0.0;
	var targetScrollY:Float = 0.0;
	var maxScrollY:Float = 0.0;

	// Sub-modal (CreateNew / Rename / ConfirmDelete)
	final subModalRoot:Object;
	final subTitleTxt:Text;
	final subDescTxt:Text;
	final subErrorTxt:Text;
	final inputBoxGfx:Graphics;
	final inputValTxt:Text;
	final presetsRoot:Object;
	final presetChips:Array<PresetChip> = [];
	final subConfirmBg:ScaleGrid;
	final subConfirmTxt:Text;
	final subCancelBg:ScaleGrid;
	final subCancelTxt:Text;
	final subConfirmRect = {x: 322.0, y: 392.0, w: 176.0, h: 40.0};
	final subCancelRect = {x: 526.0, y: 392.0, w: 176.0, h: 40.0};

	var modalMode:ProfileModalMode = None;
	var inputBuffer:String = "";
	var caretTimer:Float = 0.0;

	public var isOpen:Bool = false;
	public var onProfileChanged:Null<String->Void> = null;
	public var onClose:Null<Void->Void> = null;

	public function new(assets:AssetBank, save:SaveManager, parent:Object) {
		this.assets = assets;
		this.save = save;
		this.root = new Object(parent);
		this.root.visible = false;

		profilesData = loadProfiles();
		syncActiveProfileStats();

		// 1. Dim backdrop
		var dim = new Graphics(root);
		dim.beginFill(0x0A0806, 0.68);
		dim.drawRect(0, 0, LevelRenderer.VIEW_WIDTH, LevelRenderer.VIEW_HEIGHT);
		dim.endFill();

		// 2. Main 9-slice dialog box
		var form = new ScaleGrid(assets.uiForm, 10, 10, root);
		form.setPosition(PANEL_X, PANEL_Y);
		form.width = PANEL_W;
		form.height = PANEL_H;

		var titleTxt = new Text(assets.cnFont, root);
		titleTxt.text = "你是谁？ · 玩家档案管理";
		titleTxt.setPosition(PANEL_X + PANEL_W * 0.5, PANEL_Y + 16);
		titleTxt.setScale(0.92);
		titleTxt.textAlign = Center;
		titleTxt.textColor = 0xFFE680;
		titleTxt.dropShadow = {dx: 2, dy: 2, color: 0x000000, alpha: 0.95};

		subtitleTxt = new Text(assets.cnFont, root);
		subtitleTxt.setPosition(PANEL_X + PANEL_W * 0.5, PANEL_Y + 52);
		subtitleTxt.setScale(0.62);
		subtitleTxt.textAlign = Center;
		subtitleTxt.textColor = 0xE2D7C6;
		subtitleTxt.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.9};

		// 3. Profile list box + h2d.Mask
		var listBg = new Graphics(root);
		listBg.beginFill(0x140F0B, 0.84);
		listBg.lineStyle(2, 0x5E4735, 0.92);
		listBg.drawRect(LIST_X - 2, LIST_Y - 2, LIST_W + 16, LIST_H + 4);
		listBg.endFill();

		listMask = new Mask(Std.int(LIST_W), Std.int(LIST_H), root);
		listMask.setPosition(LIST_X, LIST_Y);
		listContent = new Object(listMask);
		scrollBarGfx = new Graphics(root);

		// 4. Right column action buttons (matching UserManageDialog.ButtonType)
		var btnX = 666.0;
		var btnW = 160.0;
		var btnH = 44.0;
		addActionBtn("switch", "切换档案", btnX, 152, btnW, btnH);
		addActionBtn("create", "新建档案", btnX, 208, btnW, btnH);
		addActionBtn("rename", "重命名", btnX, 264, btnW, btnH);
		addActionBtn("delete", "删除档案", btnX, 320, btnW, btnH);
		addActionBtn("back", "返回主菜单", btnX, 460, btnW, btnH);

		// 5. Sub-modal overlay (CreateNew / Rename / ConfirmDelete)
		subModalRoot = new Object(root);
		subModalRoot.visible = false;

		var sDim = new Graphics(subModalRoot);
		sDim.beginFill(0x000000, 0.58);
		sDim.drawRect(0, 0, LevelRenderer.VIEW_WIDTH, LevelRenderer.VIEW_HEIGHT);
		sDim.endFill();

		var sForm = new ScaleGrid(assets.uiForm, 10, 10, subModalRoot);
		sForm.setPosition(252, 136);
		sForm.width = 520;
		sForm.height = 316;

		subTitleTxt = new Text(assets.cnFont, subModalRoot);
		subTitleTxt.setPosition(512, 152);
		subTitleTxt.setScale(0.86);
		subTitleTxt.textAlign = Center;
		subTitleTxt.textColor = 0xFFE680;
		subTitleTxt.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.95};

		subDescTxt = new Text(assets.cnFont, subModalRoot);
		subDescTxt.setPosition(512, 188);
		subDescTxt.setScale(0.62);
		subDescTxt.textAlign = Center;
		subDescTxt.lineSpacing = 4;
		subDescTxt.textColor = 0xECE3D5;

		inputBoxGfx = new Graphics(subModalRoot);
		inputValTxt = new Text(assets.cnFont, subModalRoot);
		inputValTxt.setPosition(296, 232);
		inputValTxt.setScale(0.76);
		inputValTxt.textColor = 0xFFFFFF;

		presetsRoot = new Object(subModalRoot);
		var presetHint = new Text(assets.cnFont, presetsRoot);
		presetHint.text = "点击快捷名称或直接键盘输入：";
		presetHint.setPosition(284, 276);
		presetHint.setScale(0.54);
		presetHint.textColor = 0xC8BEB0;

		for (i in 0...PRESET_NAMES.length) {
			var pName = PRESET_NAMES[i];
			var col = i % 4;
			var row = Std.int(i / 4);
			var cx = 284.0 + col * 114.0;
			var cy = 298.0 + row * 30.0;
			var cw = 106.0;
			var ch = 25.0;
			var cBg = new Graphics(presetsRoot);
			drawPresetChip(cBg, cx, cy, cw, ch, false);

			var cTxt = new Text(assets.cnFont, presetsRoot);
			cTxt.text = pName;
			cTxt.setPosition(cx + cw * 0.5, cy + 4);
			cTxt.setScale(0.52);
			cTxt.textAlign = Center;
			cTxt.textColor = 0xFFF2DC;
			presetChips.push({name: pName, x: cx, y: cy, w: cw, h: ch, bg: cBg});
		}

		subErrorTxt = new Text(assets.cnFont, subModalRoot);
		subErrorTxt.setPosition(512, 364);
		subErrorTxt.setScale(0.58);
		subErrorTxt.textAlign = Center;
		subErrorTxt.textColor = 0xFF7060;

		subConfirmBg = new ScaleGrid(assets.uiButton, 8, 8, subModalRoot);
		subConfirmBg.setPosition(subConfirmRect.x, subConfirmRect.y);
		subConfirmBg.width = subConfirmRect.w;
		subConfirmBg.height = subConfirmRect.h;

		subConfirmTxt = new Text(assets.cnFont, subModalRoot);
		subConfirmTxt.setPosition(subConfirmRect.x + subConfirmRect.w * 0.5, subConfirmRect.y + 9);
		subConfirmTxt.setScale(0.70);
		subConfirmTxt.textAlign = Center;
		subConfirmTxt.textColor = 0xFFFFFF;
		subConfirmTxt.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.95};

		subCancelBg = new ScaleGrid(assets.uiButton, 8, 8, subModalRoot);
		subCancelBg.setPosition(subCancelRect.x, subCancelRect.y);
		subCancelBg.width = subCancelRect.w;
		subCancelBg.height = subCancelRect.h;

		subCancelTxt = new Text(assets.cnFont, subModalRoot);
		subCancelTxt.text = "取消";
		subCancelTxt.setPosition(subCancelRect.x + subCancelRect.w * 0.5, subCancelRect.y + 9);
		subCancelTxt.setScale(0.70);
		subCancelTxt.textAlign = Center;
		subCancelTxt.textColor = 0xFFFFFF;
		subCancelTxt.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.95};

		refresh();
	}

	function addActionBtn(id:String, label:String, x:Float, y:Float, w:Float, h:Float):Void {
		var bg = new ScaleGrid(assets.uiButton, 8, 8, root);
		bg.setPosition(x, y);
		bg.width = w;
		bg.height = h;
		var txt = new Text(assets.cnFont, root);
		txt.text = label;
		txt.setPosition(x + w * 0.5, y + (h - 18) * 0.5);
		txt.setScale(0.70);
		txt.textAlign = Center;
		txt.textColor = 0xFFFFFF;
		txt.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.95};
		actionBtns.push({id: id, label: label, x: x, y: y, w: w, h: h, bg: bg, txt: txt, enabled: true});
	}

	public function getActiveProfileName():String {
		var u = findUserById(profilesData.activeId);
		return u != null ? u.name : "史蒂夫";
	}

	public function getProfiles():Array<UserProfileEntry> {
		return profilesData.users.copy();
	}

	public function open():Void {
		isOpen = true;
		root.visible = true;
		modalMode = None;
		subModalRoot.visible = false;
		scrollY = 0.0;
		targetScrollY = 0.0;
		syncActiveProfileStats();
		refresh();
	}

	public function close():Void {
		isOpen = false;
		root.visible = false;
		modalMode = None;
		subModalRoot.visible = false;
	}

	public function refresh():Void {
		syncActiveProfileStats();
		orderedIds.resize(0);
		// Exact MainmenuController.cs line 617: active user pinned at top, followed by others
		var active = findUserById(profilesData.activeId);
		if (active != null) orderedIds.push(active.id);
		for (u in profilesData.users) {
			if (u.id != profilesData.activeId) orderedIds.push(u.id);
		}
		if (selectedIdx < 0 || selectedIdx >= orderedIds.length) selectedIdx = 0;

		var activeName = getActiveProfileName();
		subtitleTxt.text = '当前档案：$activeName   ·   档案位：${profilesData.users.length} / $MAX_USER_COUNT';

		// Rebuild profile list
		listContent.removeChildren();
		rowHits.resize(0);

		var curY = 8.0;
		var rowW = LIST_W - 14.0;
		var rowH = 52.0;

		for (i in 0...orderedIds.length) {
			var u = findUserById(orderedIds[i]);
			if (u == null) continue;
			var isAct = (u.id == profilesData.activeId);
			var isSel = (i == selectedIdx);
			var isSpec = isSpecialUserName(u.name);

			var bg = new Graphics(listContent);
			drawRowBg(bg, 7, curY, rowW, rowH, isSel, false, isAct);

			var nameTxt = new Text(assets.cnFont, listContent);
			nameTxt.text = u.name;
			nameTxt.setPosition(22, curY + 8);
			nameTxt.setScale(0.76);
			nameTxt.textColor = isSpec ? 0xFF6058 : (isAct ? 0xFFE680 : 0xFFFFFF);
			nameTxt.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.95};

			var infoTxt = new Text(assets.cnFont, listContent);
			infoTxt.text = '进度：${chapterDisplayName(u.chapter)} · 已通关 ${u.clearedCount} 关';
			infoTxt.setPosition(22, curY + 32);
			infoTxt.setScale(0.50);
			infoTxt.textColor = 0xC8BEB0;

			if (isAct) {
				var tagTxt = new Text(assets.cnFont, listContent);
				tagTxt.text = "★ 当前使用";
				tagTxt.setPosition(7 + rowW - 14, curY + 15);
				tagTxt.setScale(0.58);
				tagTxt.textAlign = Right;
				tagTxt.textColor = 0x66EE88;
				tagTxt.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.9};
			}

			rowHits.push({isCreateBtn: false, listIdx: i, y: curY, h: rowH, bg: bg});
			curY += rowH + 6.0;
		}

		// "+ Create new user" button at bottom of list when slot available (UserManageList.cs)
		if (profilesData.users.length < MAX_USER_COUNT) {
			var cBg = new Graphics(listContent);
			drawCreateRowBg(cBg, 7, curY, rowW, 42, false);

			var cTxt = new Text(assets.cnFont, listContent);
			cTxt.text = "+ 创建新的玩家档案";
			cTxt.setPosition(7 + rowW * 0.5, curY + 10);
			cTxt.setScale(0.68);
			cTxt.textAlign = Center;
			cTxt.textColor = 0x8EF0A4;
			cTxt.dropShadow = {dx: 1, dy: 1, color: 0x000000, alpha: 0.9};

			rowHits.push({isCreateBtn: true, listIdx: -1, y: curY, h: 42, bg: cBg});
			curY += 48.0;
		}

		maxScrollY = Math.max(0.0, curY + 8.0 - LIST_H);
		scrollY = clampFloat(scrollY, 0.0, maxScrollY);
		targetScrollY = clampFloat(targetScrollY, 0.0, maxScrollY);
		listContent.y = -Math.round(scrollY);
		drawScrollBar();

		// Update button enabled states (exact MainmenuController.cs UpdateUserManageButtons)
		var selUser = getSelectedUser();
		var hasSel = (selUser != null);
		var isFull = profilesData.users.length >= MAX_USER_COUNT;
		for (b in actionBtns) {
			b.enabled = switch (b.id) {
				case "switch": hasSel && selUser.id != profilesData.activeId;
				case "create": !isFull;
				case "rename": hasSel && !isSpecialUserName(selUser.name);
				case "delete": hasSel && profilesData.users.length >= 2;
				case "back": true;
				default: true;
			};
			b.bg.tile = b.enabled ? assets.uiButton : assets.uiButtonDisabled;
			b.txt.textColor = b.enabled ? 0xFFFFFF : 0x9A928C;
		}
	}

	function openSubModal(mode:ProfileModalMode):Void {
		modalMode = mode;
		subModalRoot.visible = (mode != None);
		subErrorTxt.text = "";
		caretTimer = 0.0;
		if (mode == None) return;

		var sel = getSelectedUser();
		switch (mode) {
			case CreateNew:
				subTitleTxt.text = "创建新玩家档案";
				subDescTxt.text = "请输入新的玩家名称（最多 16 字）：";
				inputBuffer = "";
				inputBoxGfx.visible = true;
				inputValTxt.visible = true;
				presetsRoot.visible = true;
				subConfirmTxt.text = "创建";
				drawInputBox();
				updateInputDisplay();
			case Rename:
				subTitleTxt.text = "重命名玩家档案";
				subDescTxt.text = sel != null ? '为「${sel.name}」输入新的名称：' : "请输入新的名称：";
				inputBuffer = sel != null ? sel.name : "";
				inputBoxGfx.visible = true;
				inputValTxt.visible = true;
				presetsRoot.visible = true;
				subConfirmTxt.text = "确认重命名";
				drawInputBox();
				updateInputDisplay();
			case ConfirmDelete:
				subTitleTxt.text = "确认删除档案";
				var uname = sel != null ? sel.name : "";
				subDescTxt.text = assets.wrapCnText('确认删除用户「$uname」吗？\n该用户所有的数据都将被删除！', 440.0, 0.66);
				inputBoxGfx.visible = false;
				inputValTxt.visible = false;
				presetsRoot.visible = false;
				subConfirmTxt.text = "确认删除";
			case None:
		}
	}

	function drawInputBox():Void {
		inputBoxGfx.clear();
		inputBoxGfx.beginFill(0x120E0B, 0.96);
		inputBoxGfx.lineStyle(2, 0xFFE066, 0.92);
		inputBoxGfx.drawRect(284, 222, 456, 42);
		inputBoxGfx.endFill();
	}

	function updateInputDisplay():Void {
		var caret = (Math.floor(caretTimer * 2.0) % 2 == 0) ? "|" : "";
		inputValTxt.text = inputBuffer + caret;
	}

	function confirmSubModal():String {
		var sel = getSelectedUser();
		switch (modalMode) {
			case CreateNew:
				var trimmed = StringTools.trim(inputBuffer);
				var err = validateName(trimmed, -1, false);
				if (err != null) {
					subErrorTxt.text = err;
					return "buzzer";
				}
				var newId = profilesData.nextId++;
				profilesData.users.push({
					id: newId,
					name: trimmed,
					createdAt: haxe.Timer.stamp(),
					clearedCount: 0,
					chapter: "prologue"
				});
				profilesData.activeId = newId;
				saveProfiles();
				openSubModal(None);
				refresh();
				if (onProfileChanged != null) onProfileChanged(trimmed);
				return "chime";

			case Rename:
				if (sel == null) {
					openSubModal(None);
					return "tap";
				}
				var trimmed = StringTools.trim(inputBuffer);
				var err = validateName(trimmed, sel.id, true);
				if (err != null) {
					subErrorTxt.text = err;
					return "buzzer";
				}
				sel.name = trimmed;
				saveProfiles();
				var wasActive = (sel.id == profilesData.activeId);
				openSubModal(None);
				refresh();
				if (wasActive && onProfileChanged != null) onProfileChanged(trimmed);
				return "pick";

			case ConfirmDelete:
				if (sel == null || profilesData.users.length < 2) {
					openSubModal(None);
					return "buzzer";
				}
				var deletingId = sel.id;
				var wasActive = (deletingId == profilesData.activeId);
				profilesData.users = profilesData.users.filter(u -> u.id != deletingId);
				if (wasActive && profilesData.users.length > 0) {
					profilesData.activeId = profilesData.users[0].id;
				}
				saveProfiles();
				selectedIdx = 0;
				openSubModal(None);
				refresh();
				if (wasActive && onProfileChanged != null) onProfileChanged(getActiveProfileName());
				return "tap";

			case None:
				return "";
		}
	}

	function validateName(name:String, ignoreId:Int, isRename:Bool):Null<String> {
		if (name.length == 0) return "用户名不能为空";
		for (u in profilesData.users) {
			if (u.id != ignoreId && u.name == name) return "已经存在该用户名";
		}
		if (isRename && isSpecialUserName(name)) return "无法重命名为该用户名";
		return null;
	}

	public static function isSpecialUserName(name:String):Bool {
		if (name == null) return false;
		var low = name.toLowerCase();
		return low == "debug" || low == "randomchina" || name == "随机中国";
	}

	public function handleTextInput(charCode:Int):Bool {
		if (!isOpen || (modalMode != CreateNew && modalMode != Rename)) return false;
		if (charCode < 32 || charCode == 127) return false;
		if (inputBuffer.length >= MAX_NAME_LEN) return true;
		var ch = String.fromCharCode(charCode);
		if (ch != "\r" && ch != "\n" && ch != "\t") {
			inputBuffer += ch;
			subErrorTxt.text = "";
			updateInputDisplay();
		}
		return true;
	}

	public function handleKeyDown(keyCode:Int):Bool {
		if (!isOpen) return false;
		if (keyCode == Key.ESCAPE) {
			return handleEscape();
		}
		if (modalMode == CreateNew || modalMode == Rename) {
			if (keyCode == Key.BACKSPACE) {
				if (inputBuffer.length > 0) {
					inputBuffer = inputBuffer.substr(0, inputBuffer.length - 1);
					subErrorTxt.text = "";
					updateInputDisplay();
				}
				return true;
			}
			if (keyCode == Key.ENTER) {
				confirmSubModal();
				return true;
			}
			return true;
		}
		if (modalMode == ConfirmDelete) {
			if (keyCode == Key.ENTER) {
				confirmSubModal();
				return true;
			}
			return true;
		}
		return false;
	}

	public function handleEscape():Bool {
		if (!isOpen) return false;
		if (modalMode != None) {
			openSubModal(None);
			return true;
		}
		close();
		if (onClose != null) onClose();
		return true;
	}

	public function onWheel(delta:Float):Void {
		handleWheel(delta);
	}

	public function handleWheel(delta:Float, ?mx:Float, ?my:Float):Void {
		if (!isOpen || modalMode != None || maxScrollY <= 0.0 || delta == 0.0) return;
		targetScrollY = clampFloat(targetScrollY + (delta > 0 ? 48.0 : -48.0), 0.0, maxScrollY);
	}

	public function handleClick(mx:Float, my:Float):String {
		if (!isOpen) return "";

		// 1. Active sub-modal intercepts all clicks
		if (modalMode != None) {
			if (modalMode == CreateNew || modalMode == Rename) {
				for (pc in presetChips) {
					if (hitRect(mx, my, pc.x, pc.y, pc.w, pc.h)) {
						inputBuffer = pc.name;
						subErrorTxt.text = "";
						updateInputDisplay();
						return "tap";
					}
				}
			}
			if (hitRect(mx, my, subConfirmRect.x, subConfirmRect.y, subConfirmRect.w, subConfirmRect.h)) {
				return confirmSubModal();
			}
			if (hitRect(mx, my, subCancelRect.x, subCancelRect.y, subCancelRect.w, subCancelRect.h)) {
				openSubModal(None);
				return "tap";
			}
			return "";
		}

		// 2. Action buttons
		for (b in actionBtns) {
			if (hitRect(mx, my, b.x, b.y, b.w, b.h)) {
				if (!b.enabled) return "buzzer";
				switch (b.id) {
					case "switch":
						var sel = getSelectedUser();
						if (sel != null && sel.id != profilesData.activeId) {
							profilesData.activeId = sel.id;
							saveProfiles();
							selectedIdx = 0;
							refresh();
							if (onProfileChanged != null) onProfileChanged(sel.name);
							return "pick";
						}
						return "buzzer";
					case "create":
						openSubModal(CreateNew);
						return "tap";
					case "rename":
						var sel = getSelectedUser();
						if (sel != null && isSpecialUserName(sel.name)) return "buzzer";
						openSubModal(Rename);
						return "tap";
					case "delete":
						openSubModal(ConfirmDelete);
						return "tap";
					case "back":
						close();
						if (onClose != null) onClose();
						return "tap";
					default:
				}
			}
		}

		// 3. Scrollbar click jump
		if (maxScrollY > 0.0 && hitRect(mx, my, LIST_X + LIST_W + 2, LIST_Y, 14, LIST_H)) {
			var frac = clampFloat((my - LIST_Y) / LIST_H, 0.0, 1.0);
			targetScrollY = frac * maxScrollY;
			return "tap";
		}

		// 4. Profile rows inside clipped viewport
		if (hitRect(mx, my, LIST_X, LIST_Y, LIST_W, LIST_H)) {
			var ly = my - LIST_Y + scrollY;
			for (rh in rowHits) {
				if (ly >= rh.y && ly <= rh.y + rh.h) {
					if (rh.isCreateBtn) {
						openSubModal(CreateNew);
						return "tap";
					} else {
						selectedIdx = rh.listIdx;
						refresh();
						return "tap";
					}
				}
			}
		}

		return "";
	}

	public function update(dt:Float, mx:Float, my:Float):Void {
		if (!isOpen) return;

		if (modalMode != None) {
			if (modalMode == CreateNew || modalMode == Rename) {
				caretTimer += dt;
				updateInputDisplay();
				for (pc in presetChips) {
					var hov = hitRect(mx, my, pc.x, pc.y, pc.w, pc.h);
					drawPresetChip(pc.bg, pc.x, pc.y, pc.w, pc.h, hov);
				}
			}
			subConfirmBg.tile = hitRect(mx, my, subConfirmRect.x, subConfirmRect.y, subConfirmRect.w, subConfirmRect.h)
				? assets.uiButtonHighlight : assets.uiButton;
			subCancelBg.tile = hitRect(mx, my, subCancelRect.x, subCancelRect.y, subCancelRect.w, subCancelRect.h)
				? assets.uiButtonHighlight : assets.uiButton;
			return;
		}

		var diff = targetScrollY - scrollY;
		if (Math.abs(diff) > 0.25) {
			scrollY += diff * Math.min(1.0, dt * 14.0);
			listContent.y = -Math.round(scrollY);
			drawScrollBar();
		} else if (scrollY != targetScrollY) {
			scrollY = targetScrollY;
			listContent.y = -Math.round(scrollY);
			drawScrollBar();
		}

		for (b in actionBtns) {
			if (!b.enabled) {
				b.bg.tile = assets.uiButtonDisabled;
			} else {
				b.bg.tile = hitRect(mx, my, b.x, b.y, b.w, b.h) ? assets.uiButtonHighlight : assets.uiButton;
			}
		}

		var inside = hitRect(mx, my, LIST_X, LIST_Y, LIST_W, LIST_H);
		var ly = my - LIST_Y + scrollY;
		var rowW = LIST_W - 14.0;
		for (rh in rowHits) {
			var hov = inside && ly >= rh.y && ly <= rh.y + rh.h;
			if (rh.isCreateBtn) {
				drawCreateRowBg(rh.bg, 7, rh.y, rowW, rh.h, hov);
			} else {
				var uId = rh.listIdx < orderedIds.length ? orderedIds[rh.listIdx] : -1;
				drawRowBg(rh.bg, 7, rh.y, rowW, rh.h, rh.listIdx == selectedIdx, hov, uId == profilesData.activeId);
			}
		}
	}

	function drawRowBg(g:Graphics, x:Float, y:Float, w:Float, h:Float, selected:Bool, hovered:Bool, isActive:Bool):Void {
		g.clear();
		var fill = selected ? 0x3A2C1D : (hovered ? 0x2F241A : 0x211913);
		var border = selected ? 0xFFE680 : (hovered ? 0xB89868 : (isActive ? 0x66EE88 : 0x4E3C2D));
		g.beginFill(fill, 0.96);
		g.lineStyle(selected ? 2 : 1, border, 0.95);
		g.drawRect(x, y, w, h);
		g.endFill();
	}

	function drawCreateRowBg(g:Graphics, x:Float, y:Float, w:Float, h:Float, hovered:Bool):Void {
		g.clear();
		g.beginFill(hovered ? 0x263826 : 0x1B281B, 0.94);
		g.lineStyle(1, hovered ? 0x8EF0A4 : 0x4E7854, 0.92);
		g.drawRect(x, y, w, h);
		g.endFill();
	}

	function drawPresetChip(g:Graphics, x:Float, y:Float, w:Float, h:Float, hovered:Bool):Void {
		g.clear();
		g.beginFill(hovered ? 0x463525 : 0x291F17, 0.95);
		g.lineStyle(1, hovered ? 0xFFE680 : 0x6A523E, 0.9);
		g.drawRect(x, y, w, h);
		g.endFill();
	}

	function drawScrollBar():Void {
		scrollBarGfx.clear();
		var tx = LIST_X + LIST_W + 4;
		var ty = LIST_Y + 2;
		var tw = 8.0;
		var th = LIST_H - 4;
		scrollBarGfx.beginFill(0x1E1610, 0.85);
		scrollBarGfx.drawRect(tx, ty, tw, th);
		scrollBarGfx.endFill();
		if (maxScrollY <= 0.5) {
			scrollBarGfx.beginFill(0x5A4635, 0.55);
			scrollBarGfx.drawRect(tx + 1, ty + 2, tw - 2, th - 4);
			scrollBarGfx.endFill();
			return;
		}
		var ratio = LIST_H / (LIST_H + maxScrollY);
		var thumbH = Math.max(28.0, (th - 4) * ratio);
		var thumbY = ty + 2 + (th - 4 - thumbH) * (scrollY / maxScrollY);
		scrollBarGfx.beginFill(0xC99E67, 0.92);
		scrollBarGfx.drawRect(tx + 1, thumbY, tw - 2, thumbH);
		scrollBarGfx.endFill();
	}

	function getSelectedUser():Null<UserProfileEntry> {
		if (selectedIdx < 0 || selectedIdx >= orderedIds.length) return null;
		return findUserById(orderedIds[selectedIdx]);
	}

	function findUserById(id:Int):Null<UserProfileEntry> {
		for (u in profilesData.users) if (u.id == id) return u;
		return null;
	}

	function syncActiveProfileStats():Void {
		var u = findUserById(profilesData.activeId);
		if (u != null) {
			u.clearedCount = save.data.clearedStages.length;
			u.chapter = save.data.currentChapter;
		}
	}

	function loadProfiles():UserProfilesFile {
		#if sys
		try {
			if (sys.FileSystem.exists(USERS_SAVE_PATH)) {
				var raw = sys.io.File.getContent(USERS_SAVE_PATH);
				var parsed:Dynamic = Json.parse(raw);
				if (parsed != null && parsed.users != null) {
					var arr:Array<Dynamic> = parsed.users;
					var users:Array<UserProfileEntry> = [];
					for (item in arr) {
						if (item == null || item.name == null) continue;
						users.push({
							id: item.id != null ? Std.int(item.id) : users.length + 1,
							name: Std.string(item.name),
							createdAt: item.createdAt != null ? item.createdAt : 0.0,
							clearedCount: item.clearedCount != null ? Std.int(item.clearedCount) : 0,
							chapter: item.chapter != null ? Std.string(item.chapter) : "prologue"
						});
					}
					if (users.length > 0) {
						var actId:Int = parsed.activeId != null ? Std.int(parsed.activeId) : users[0].id;
						var nxtId:Int = parsed.nextId != null ? Std.int(parsed.nextId) : users.length + 1;
						return {activeId: actId, nextId: nxtId, users: users};
					}
				}
			}
		} catch (_:Dynamic) {}
		#end
		return {
			activeId: 1,
			nextId: 2,
			users: [
				{
					id: 1,
					name: "史蒂夫",
					createdAt: 0.0,
					clearedCount: save.data.clearedStages.length,
					chapter: save.data.currentChapter
				}
			]
		};
	}

	function saveProfiles():Void {
		#if sys
		try {
			sys.io.File.saveContent(USERS_SAVE_PATH, Json.stringify(profilesData, null, "  "));
		} catch (_:Dynamic) {}
		#end
	}

	static function chapterDisplayName(ch:String):String {
		return switch (ch) {
			case "prologue": "序章";
			case "halloween": "第一章 · 万圣夜";
			case "dream": "第二章 · 梦境世界";
			case "castle": "第三章 · 辉针城";
			case "mausoleum": "第四章 · 梦殿大祀庙";
			case "ship": "第五章 · 圣辇船";
			case "palace": "第六章 · 地灵殿";
			case "mountain": "第七章 · 妖怪之山";
			default: ch;
		};
	}

	static inline function hitRect(px:Float, py:Float, x:Float, y:Float, w:Float, h:Float):Bool {
		return px >= x && px <= x + w && py >= y && py <= y + h;
	}

	static inline function clampFloat(v:Float, lo:Float, hi:Float):Float {
		return v < lo ? lo : (v > hi ? hi : v);
	}
}
