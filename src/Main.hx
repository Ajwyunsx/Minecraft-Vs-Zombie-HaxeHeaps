package;

import haxe.DynamicAccess;
import hxd.Event;
import hxd.Key;
import hxd.Window;
import mvz2.data.MetaCatalog;
import mvz2.data.SaveManager;
import mvz2.heaps.AlmanacUI;
import mvz2.heaps.ArcadeUI;
import mvz2.heaps.ArchiveUI;
import mvz2.heaps.AssetBank;
import mvz2.heaps.AudioPlayer;
import mvz2.heaps.BlueprintChooserUI;
import mvz2.heaps.CreditsUI;
import mvz2.heaps.FateChoiceUI;
import mvz2.heaps.HelpManualUI;
import mvz2.heaps.LevelHud;
import mvz2.heaps.LevelRenderer;
import mvz2.heaps.MainMenuUI;
import mvz2.heaps.MainlineUI.ChapterTransitionUI;
import mvz2.heaps.MapPortal;
import mvz2.heaps.MusicRoomUI;
import mvz2.heaps.OptionsDialogUI;
import mvz2.heaps.StageResultUI;
import mvz2.heaps.StatsAchievementsUI.AchievementToastUI;
import mvz2.heaps.StatsAchievementsUI.AchievementsUI;
import mvz2.heaps.StatsAchievementsUI.StatsUI;
import mvz2.heaps.StoreUI;
import mvz2.heaps.TalkUI;
import mvz2.heaps.UserProfileUI;
import mvz2.heaps.WorldMapUI;
import mvz2.vanilla.PrologueStageRunner;
import mvz2.vanilla.VanillaContent;
import mvz2.vanilla.VanillaIDs;
import mvz2.vanilla.chapters.ArtifactsAndCurses.DifficultyRules;
import mvz2.vanilla.chapters.ChapterBootstrap;
import mvz2.vanilla.stages.AreaMechanics;
import mvz2.vanilla.stages.MinigameRunners.BreakoutRunner;
import mvz2.vanilla.stages.MinigameRunners.MinigameKind;
import mvz2.vanilla.stages.StageRegistry.StageSpec;
import pvzengine.level.Entity;
import pvzengine.level.LevelEngine;

enum GamePhase {
	MainMenu;
	WorldMap;
	EnteringStage;
	ChapterTransition;
	PreStageTalk;
	IntroPanRight;
	Choosing;
	IntroPanLeft;
	ReadySetBuild;
	Combat;
	StageResult;
	PostStageTalk;
}

enum ReturnTarget {
	ToMainMenu;
	ToMainMenuBasement;
	ToWorldMap(mapId:String);
	ToChooser;
	ToArchive;
	ToArcade;
}

/**
 * MVZ2 Heaps + HashLink 1:1 Full Mainline & Meta Integration Entry Point:
 *   - All 14 1:1 MVZ2 UI screens (MainMenuUI, WorldMapUI, AlmanacUI, StoreUI, MusicRoomUI,
 *     ArchiveUI, ArcadeUI, StatsUI, AchievementsUI + AchievementToastUI, OptionsDialogUI,
 *     CreditsUI, UserProfileUI, HelpManualUI, FateChoiceUI, StageResultUI) + TalkUI,
 *     BlueprintChooserUI + ArtifactSelectorPanel, ChapterTransitionUI, and MapPortal.
 *   - Unified 118-stage launcher via StageRegistry (Prologue, Ch1–Ch7 Adventure & Endless,
 *     6 Chapter Minigames, 7 Boss Revenges, 15 I-Zombie Puzzles) with AreaMechanics,
 *     Artifacts & Curses, Difficulty Rules, Trigger Mode, Minigame & I-Zombie input routing.
 */
class Main extends hxd.App {
	var assets:AssetBank;
	var audio:AudioPlayer;
	var save:SaveManager;
	var catalog:MetaCatalog;
	var level:LevelEngine;
	var runner:PrologueStageRunner;

	// Core gameplay layers
	var renderer:LevelRenderer;
	var hud:LevelHud;
	var chooser:BlueprintChooserUI;

	// Navigation & World Hub
	var worldMap:WorldMapUI;
	var mainMenu:MainMenuUI;

	// All 14 standalone 1:1 Meta/Mode/Modal UIs
	var almanacUI:AlmanacUI;
	var storeUI:StoreUI;
	var musicRoomUI:MusicRoomUI;
	var archiveUI:ArchiveUI;
	var arcadeUI:ArcadeUI;
	var statsUI:StatsUI;
	var achievementsUI:AchievementsUI;
	var userProfileUI:UserProfileUI;
	var helpManualUI:HelpManualUI;
	var creditsUI:CreditsUI;
	var stageResultUI:StageResultUI;
	var fateChoiceUI:FateChoiceUI;
	var talkUI:TalkUI;
	var chapterTransition:ChapterTransitionUI;
	var optionsUI:OptionsDialogUI;
	var mapPortal:MapPortal;
	var achievementToast:AchievementToastUI;

	// State machine & session tracking
	var phase:GamePhase = MainMenu;
	var phaseTimer:Float = 0.0;
	var selectedSeed:Int = -1;
	var digMode:Bool = false;
	var starshardMode:Bool = false;
	var fastMode:Bool = false;
	var tickAccum:Float = 0.0;
	var elapsedSec:Float = 0.0;
	var outcomeHandled:Bool = false;
	var stageStartMoney:Int = 0;

	// Software frame-rate limiter (30 / 60 / 120 FPS) preventing uncapped 1700+ FPS DX11 spin from starving OBS!
	var targetFps:Int = 60;
	#if sys
	var nextFrameTarget:Float = 0.0;
	#end

	var currentAreaId:String = VanillaIDs.AREA_DAY;
	var currentStageId:String = VanillaIDs.STAGE_PROLOGUE;
	var currentStageTitle:String = "序章 · 白昼草坪";
	var currentStageSpec:Null<StageSpec> = null;
	var currentMapId:String = WorldMapUI.MAP_HALLOWEEN;
	var activeLoadout:Array<String> = [];
	var launchedFromArcade:Bool = false;

	// Return stacks for shared overlay screens
	var almanacReturn:ReturnTarget = ToMainMenu;
	var storeReturn:ReturnTarget = ToMainMenu;
	var creditsReturn:ReturnTarget = ToMainMenu;
	var pendingResultContinue:Null<Void->Void> = null;

	override function init() {
		#if hl
		hxd.Res.initLocal();
		#else
		hxd.Res.initEmbed();
		#end

		s2d.scaleMode = LetterBox(LevelRenderer.VIEW_WIDTH, LevelRenderer.VIEW_HEIGHT);

		// 1. Load core assets, persistent save, and full MVZ2 MetaCatalog
		assets = new AssetBank();
		assets.loadAll();

		audio = new AudioPlayer(assets);
		save = new SaveManager();
		save.load();

		catalog = new MetaCatalog();
		catalog.loadAll(assets.readText, save);
		syncStoreAndSaveBootstrap();

		// 2. Initialize LevelEngine + VanillaContent + StageRegistry
		level = new LevelEngine(Std.int(haxe.Timer.stamp() * 1000) & 0x7FFFFFFF);
		runner = VanillaContent.setup(level, assets.readText);
		VanillaContent.startPrologue(level, runner);

		// 3. Instantiate all UI screens in strict back-to-front Z-order
		renderer = new LevelRenderer(level, assets, s2d);
		hud = new LevelHud(level, assets, s2d);
		chooser = new BlueprintChooserUI(level, assets, save, s2d);
		worldMap = new WorldMapUI(assets, save, s2d);
		mainMenu = new MainMenuUI(assets, save, s2d);

		almanacUI = new AlmanacUI(assets, save, catalog, audio, s2d);
		storeUI = new StoreUI(assets, save, catalog, audio, s2d);
		musicRoomUI = new MusicRoomUI(assets, save, catalog, audio, s2d);
		archiveUI = new ArchiveUI(assets, save, catalog, audio, s2d);
		arcadeUI = new ArcadeUI(assets, save, s2d);
		statsUI = new StatsUI(assets, save, s2d);
		achievementsUI = new AchievementsUI(assets, save, s2d);
		userProfileUI = new UserProfileUI(assets, save, s2d);
		helpManualUI = new HelpManualUI(assets, s2d);
		creditsUI = new CreditsUI(assets, audio, s2d);

		stageResultUI = new StageResultUI(assets, catalog, audio, s2d);
		fateChoiceUI = new FateChoiceUI(assets, audio, s2d);
		talkUI = new TalkUI(assets, audio, s2d);
		chapterTransition = new ChapterTransitionUI(assets, audio, s2d);
		optionsUI = new OptionsDialogUI(assets, audio, s2d);

		mapPortal = new MapPortal(assets.portalSheet, s2d);
		achievementToast = new AchievementToastUI(assets, s2d);

		// 4. Sync persistent settings, volumes, difficulty, stats, and achievements across all UIs
		syncSettingsFromSave();
		syncStatsToUI();
		syncAchievementsToUI();

		// 5. Wire every callback cleanly
		wireEngineCallbacks();
		wireHudAndChooserCallbacks();
		wireMainMenuCallbacks();
		wireWorldMapCallbacks();
		wireMetaScreenCallbacks();
		wireOptionsAndResultCallbacks();

		enterMainMenu();

		Window.getInstance().addEventTarget(onWindowEvent);
	}

	// =========================================================================
	// Startup Sync & Callback Wiring
	// =========================================================================

	function syncStoreAndSaveBootstrap():Void {
		// Reconcile SaveManager and MetaCatalog.storeSave without losing money or slot upgrades
		if (save.data.money == 0 && save.data.purchasedProducts.length == 0 && catalog.storeSave.getMoney() > 0) {
			save.data.money = catalog.storeSave.getMoney();
		} else {
			catalog.storeSave.data.money = save.data.money;
		}
		var bpSlots = catalog.storeSave.getBlueprintSlotCount();
		if (bpSlots > save.data.blueprintSlots) save.data.blueprintSlots = bpSlots;
		var ssSlots = catalog.storeSave.getStarshardSlotCount();
		if (ssSlots > save.data.starshardSlots) save.data.starshardSlots = ssSlots;
		var artSlots = catalog.storeSave.getArtifactSlotCount();
		if (artSlots > save.data.artifactSlots) save.data.artifactSlots = artSlots;
		for (artId in catalog.storeSave.getUnlockedArtifacts()) {
			save.unlockArtifact(artId);
		}
		save.save();
	}

	function syncSettingsFromSave():Void {
		audio.setBgmVolume(save.data.bgmVolume);
		audio.setSfxVolume(save.data.sfxVolume);

		optionsUI.options.bgmVolume = save.data.bgmVolume;
		optionsUI.options.sfxVolume = save.data.sfxVolume;
		optionsUI.options.muted = audio.muted;
		optionsUI.options.difficulty = "mvz2:" + save.getDifficulty();
		optionsUI.options.bloodAndGore = save.data.bloodAndGore;
		optionsUI.options.autoCollect = save.data.autoCollect;
		optionsUI.options.skipTalks = save.data.skipTalk;
		fastMode = optionsUI.options.fastForwardDefault;
		applyFpsLimit(optionsUI.getFpsLimit());

		level.difficulty = save.getDifficulty();
		level.autoCollect = save.data.autoCollect;
		worldMap.currentDifficulty = save.getDifficulty();
		chooser.artifactPanel.setDifficulty("mvz2:" + save.getDifficulty());
	}

	function syncStatsToUI():Void {
		var cats:Map<String, Map<String, Int>> = new Map();
		for (catKey in save.data.statsData.keys()) {
			var rawCat:Dynamic = save.data.statsData.get(catKey);
			if (rawCat == null) continue;
			var inner:Map<String, Int> = new Map();
			for (entryKey in Reflect.fields(rawCat)) {
				var v:Dynamic = Reflect.field(rawCat, entryKey);
				if (v != null) {
					var iv = Std.parseInt(Std.string(v));
					if (iv != null) inner.set(entryKey, iv);
				}
			}
			cats.set(catKey, inner);
		}
		statsUI.setStatsData(save.data.playTimeSeconds, cats);
	}

	function syncAchievementsToUI():Void {
		achievementsUI.isEarnedChecker = id -> save.isAchievementUnlocked(id);
		achievementsUI.setUnlockedAchievements(save.data.unlockedAchievements);
	}

	function applyDifficultyEverywhere(rawDiff:String):Void {
		save.setDifficulty(rawDiff);
		var d = save.getDifficulty();
		level.difficulty = d;
		worldMap.currentDifficulty = d;
		optionsUI.options.difficulty = 'mvz2:$d';
		chooser.artifactPanel.setDifficulty('mvz2:$d');
	}

	function unlockAchievementWithToast(achievementId:String):Void {
		if (achievementId == null || achievementId.length == 0) return;
		var norm = MetaCatalog.normalizeId(achievementId);
		if (save.unlockAchievement(norm)) {
			achievementsUI.unlockAchievement(norm);
			achievementToast.enqueueAchievement(norm);
			audio.playSfx("chime");
		}
	}

	function wireEngineCallbacks():Void {
		level.onPlaySound = audio.playSfx;
		level.onSpawnVfx = renderer.spawnVfx;
		level.onBanner = hud.showBanner;
		// Note: renderer constructor already binds level.onSpawnEffect = renderer.spawnChapterEffect
		level.onUnlockAchievement = id -> unlockAchievementWithToast(id);
		level.onRecordStat = (category, entryId, delta) -> {
			save.addStat(category, entryId, delta);
			statsUI.recordStat(category, entryId, delta);
		};
		level.onRequestFateChoice = (labels, onChosen) -> {
			openFateChoiceModal(labels, onChosen);
		};
	}

	function wireHudAndChooserCallbacks():Void {
		hud.onToggleTriggerMode = active -> {
			if (active) {
				selectedSeed = -1;
				digMode = false;
				starshardMode = false;
			}
			audio.playSfx("tap");
		};
		hud.onOpenPause = () -> {
			openInLevelPause();
		};

		chooser.onSelectionChanged = ids -> {
			hud.rebuildSeedCards(ids);
		};
		chooser.onConfirmStart = ids -> {
			activeLoadout = ids.copy();
			beginPanToLawn();
		};
		chooser.onOpenAlmanac = () -> {
			openAlmanac(ToChooser, "contraptions");
		};
		chooser.onArtifactsChanged = ids -> {
			save.setEquippedArtifacts(ids);
			level.equippedArtifacts = save.data.equippedArtifacts.copy();
		};
		chooser.onCursesChanged = ids -> {
			save.setActiveCurses(ids);
			level.activeCurses = save.data.activeCurses.copy();
		};
		chooser.onDifficultyChanged = diff -> {
			applyDifficultyEverywhere(diff);
		};
	}

	function wireMainMenuCallbacks():Void {
		mainMenu.onStartAdventure = () -> {
			launchedFromArcade = false;
			if (save.isStageCleared(VanillaIDs.STAGE_PROLOGUE)) {
				enterWorldMap(resolveResumeMapId());
			} else {
				var next = save.getNextMainlineStage();
				startStageWithMainlineTalk(next.areaId, next.stageId, getStageDisplayTitle(next.stageId));
			}
		};
		mainMenu.onOpenMap = () -> {
			enterWorldMap(resolveResumeMapId());
		};
		mainMenu.onOpenWorldMap = () -> {
			var target = isGensokyoUnlocked() ? WorldMapUI.MAP_GENSOKYO : resolveResumeMapId();
			enterWorldMap(target);
		};
		mainMenu.onSelectStage = (areaId, stageId, title) -> {
			launchedFromArcade = false;
			startStageWithMainlineTalk(areaId, stageId, title);
		};
		mainMenu.onReplayTalk = groupId -> {
			playStandaloneTalk(groupId, ToMainMenu);
		};
		mainMenu.onToggleMute = () -> {
			audio.toggleMute();
			optionsUI.options.muted = audio.muted;
		};
		mainMenu.onPlayBgm = track -> {
			audio.playBgm(track);
		};
		mainMenu.onOpenAlmanac = () -> {
			openAlmanac(mainMenu.isInSubmenu() ? ToMainMenuBasement : ToMainMenu);
		};
		mainMenu.onOpenStore = () -> {
			openStore(mainMenu.isInSubmenu() ? ToMainMenuBasement : ToMainMenu);
		};
		mainMenu.onOpenMusicRoom = () -> {
			closeAllMetaScreens();
			mainMenu.close();
			musicRoomUI.open();
		};
		mainMenu.onOpenArchive = () -> {
			closeAllMetaScreens();
			mainMenu.close();
			archiveUI.open();
		};
		mainMenu.onOpenArcade = () -> {
			closeAllMetaScreens();
			mainMenu.close();
			arcadeUI.open();
		};
		mainMenu.onOpenStats = () -> {
			closeAllMetaScreens();
			mainMenu.close();
			syncStatsToUI();
			statsUI.open();
		};
		mainMenu.onOpenAchievements = () -> {
			closeAllMetaScreens();
			mainMenu.close();
			syncAchievementsToUI();
			achievementsUI.open();
		};
		mainMenu.onOpenOptions = () -> {
			syncSettingsFromSave();
			optionsUI.openMainMenuOptions();
		};
		mainMenu.onOpenUserProfile = () -> {
			userProfileUI.open();
		};
		mainMenu.onOpenHelp = () -> {
			helpManualUI.open(0);
		};
		mainMenu.onOpenCredits = () -> {
			creditsReturn = mainMenu.isInSubmenu() ? ToMainMenuBasement : ToMainMenu;
			closeAllMetaScreens();
			mainMenu.close();
			creditsUI.open();
		};
		mainMenu.onQuit = () -> {
			save.save();
			#if sys
			Sys.exit(0);
			#end
		};
	}

	function wireWorldMapCallbacks():Void {
		worldMap.onBackToMenu = () -> {
			enterMainMenu();
		};
		worldMap.onMapChanged = (mapId, bgmTrack) -> {
			currentMapId = mapId;
			if (mapId != WorldMapUI.MAP_GENSOKYO) {
				save.data.currentChapter = (mapId == WorldMapUI.MAP_NIGHTMARE) ? WorldMapUI.MAP_DREAM : mapId;
				save.save();
			}
			audio.playBgm(bgmTrack);
		};
		worldMap.onLaunchStage = (areaId, stageId, title) -> {
			launchedFromArcade = false;
			currentAreaId = areaId;
			currentStageId = stageId;
			currentStageTitle = title;
			worldMap.showEnteringStage();
			audio.stopBgm();
			audio.playSfx("spring");
			phaseTimer = 0.0;
			phase = EnteringStage;
		};
		worldMap.onOpenStore = () -> {
			openStore(ToWorldMap(worldMap.currentMapId));
		};
		worldMap.onOpenAlmanac = () -> {
			openAlmanac(ToWorldMap(worldMap.currentMapId));
		};
		worldMap.onReplayTalk = groupId -> {
			playStandaloneTalk(groupId, ToWorldMap(worldMap.currentMapId));
		};
		worldMap.onDifficultyChanged = diff -> {
			applyDifficultyEverywhere(diff);
		};
	}

	function wireMetaScreenCallbacks():Void {
		almanacUI.onClose = () -> {
			returnToCaller(almanacReturn);
		};

		storeUI.onGetMoney = () -> save.getMoney();
		storeUI.onAddMoney = delta -> {
			save.addMoney(delta);
			catalog.storeSave.data.money = save.getMoney();
		};
		storeUI.onPurchase = (unlockId, price) -> {
			// StoreUI already called addMoney(-price); pass cost=0 so SaveManager records unlock/slots without double-charging!
			save.purchaseProduct(unlockId, 0);
			if (storeUI.getBlueprintSlots() > save.data.blueprintSlots) save.data.blueprintSlots = storeUI.getBlueprintSlots();
			if (storeUI.getStarshardSlots() > save.data.starshardSlots) save.data.starshardSlots = storeUI.getStarshardSlots();
			if (storeUI.getArtifactSlots() > save.data.artifactSlots) save.data.artifactSlots = storeUI.getArtifactSlots();
			save.save();
			save.addStat("mvz2:store_spent", unlockId, price);
			statsUI.recordStat("mvz2:store_spent", unlockId, price);
			mainMenu.refreshLabels();
		};
		storeUI.onClose = () -> {
			returnToCaller(storeReturn);
		};

		musicRoomUI.onClose = () -> {
			enterMainMenu();
		};

		archiveUI.onReplayTalk = groupId -> {
			playStandaloneTalk(groupId, ToArchive);
		};
		archiveUI.onClose = () -> {
			enterMainMenu(true);
		};

		arcadeUI.getStageClearDifficulty = stageId -> {
			var d = save.getStageClearDifficulty(stageId);
			return d != null ? d : "";
		};
		arcadeUI.getEndlessBestStreak = stageId -> save.getEndlessRecord(stageId);
		arcadeUI.onLaunchArcadeStage = (areaId, stageId, title) -> {
			launchedFromArcade = true;
			arcadeUI.close();
			startStageWithMainlineTalk(areaId, stageId, title);
		};
		arcadeUI.onClose = () -> {
			enterMainMenu();
		};

		statsUI.onClose = () -> {
			enterMainMenu(true);
		};

		achievementsUI.onClose = () -> {
			enterMainMenu(true);
		};

		userProfileUI.onProfileChanged = name -> {
			save.setProfileName(name);
			mainMenu.refreshLabels();
		};
		userProfileUI.onClose = () -> {
			mainMenu.refreshLabels();
		};

		helpManualUI.onClose = () -> {};

		creditsUI.onClose = () -> {
			returnToCaller(creditsReturn);
		};
	}

	function wireOptionsAndResultCallbacks():Void {
		optionsUI.onOptionsChanged = opts -> {
			save.setVolumes(opts.bgmVolume, opts.sfxVolume);
			save.setSettings(opts.bloodAndGore, opts.autoCollect, opts.skipTalks);
			level.autoCollect = opts.autoCollect;
			fastMode = opts.fastForwardDefault;
			applyDifficultyEverywhere(opts.difficulty);
			applyFpsLimit(optionsUI.getFpsLimit());
		};
		optionsUI.onFpsLimitChanged = fps -> {
			applyFpsLimit(fps);
		};
		optionsUI.onDifficultyChanged = diff -> {
			applyDifficultyEverywhere(diff);
		};
		optionsUI.onOpenCredits = () -> {
			creditsReturn = (phase == MainMenu && mainMenu.isInSubmenu()) ? ToMainMenuBasement : ToMainMenu;
			closeAllMetaScreens();
			mainMenu.close();
			renderer.setVisible(false);
			hud.setVisible(false);
			creditsUI.open();
		};
		optionsUI.onResume = () -> {
			hud.closePauseDialog();
			if (phase == Combat && !fateChoiceUI.isOpen) {
				level.paused = false;
			}
		};
		optionsUI.onRestartStage = () -> {
			hud.closePauseDialog();
			restartCombatDirect();
		};
		optionsUI.onReturnMap = () -> {
			hud.closePauseDialog();
			saveCurrentEndlessProgressIfNeeded();
			returnAfterStage();
		};
		optionsUI.onReturnMainMenu = () -> {
			hud.closePauseDialog();
			saveCurrentEndlessProgressIfNeeded();
			enterMainMenu();
		};
		optionsUI.onClose = () -> {
			hud.closePauseDialog();
			if (phase == Combat && !fateChoiceUI.isOpen) {
				level.paused = false;
			}
		};

		stageResultUI.onContinue = () -> {
			var cb = pendingResultContinue;
			pendingResultContinue = null;
			if (cb != null) cb();
			else returnAfterStage();
		};
		stageResultUI.onRetry = () -> {
			pendingResultContinue = null;
			restartCombatDirect();
		};
		stageResultUI.onReturnMap = () -> {
			pendingResultContinue = null;
			returnAfterStage();
		};
		stageResultUI.onClose = () -> {
			var cb = pendingResultContinue;
			pendingResultContinue = null;
			if (cb != null) cb();
		};
	}

	// =========================================================================
	// Navigation Helpers
	// =========================================================================

	function closeAllMetaScreens():Void {
		almanacUI.close();
		storeUI.close();
		musicRoomUI.close();
		archiveUI.close();
		arcadeUI.close();
		statsUI.close();
		achievementsUI.close();
		userProfileUI.close();
		helpManualUI.close();
		creditsUI.close();
		optionsUI.close();
		stageResultUI.close();
		fateChoiceUI.forceClose();
	}

	function openAlmanac(ret:ReturnTarget, ?category:String):Void {
		almanacReturn = ret;
		switch (ret) {
			case ToMainMenu | ToMainMenuBasement:
				mainMenu.close();
			case ToWorldMap(_):
				worldMap.close();
			case ToChooser:
				// Keep chooser/lawn underneath so closing returns instantaneously to Choosing!
			default:
		}
		almanacUI.open(category);
	}

	function openStore(ret:ReturnTarget):Void {
		storeReturn = ret;
		switch (ret) {
			case ToMainMenu | ToMainMenuBasement:
				mainMenu.close();
			case ToWorldMap(_):
				worldMap.close();
			default:
		}
		storeUI.open();
	}

	function playStandaloneTalk(groupId:String, ret:ReturnTarget):Void {
		if (groupId == null || groupId.length == 0 || assets.talkDb.getGroup(groupId) == null) {
			returnToCaller(ret);
			return;
		}
		mainMenu.close();
		worldMap.close();
		archiveUI.close();
		renderer.setVisible(true);
		renderer.hideCarts = true;
		hud.setVisible(false);
		phase = PostStageTalk;
		talkUI.startGroup(groupId, () -> {
			save.markTalkSeen(groupId);
			returnToCaller(ret);
		});
	}

	function returnToCaller(target:ReturnTarget):Void {
		switch (target) {
			case ToMainMenu:
				enterMainMenu(false);
			case ToMainMenuBasement:
				enterMainMenu(true);
			case ToWorldMap(mapId):
				showWorldMap(mapId);
			case ToChooser:
				phase = Choosing;
			case ToArchive:
				renderer.setVisible(false);
				hud.setVisible(false);
				phase = MainMenu;
				archiveUI.open();
				audio.playBgm("mainmenu");
			case ToArcade:
				renderer.setVisible(false);
				hud.setVisible(false);
				phase = MainMenu;
				arcadeUI.open();
				audio.playBgm("mainmenu");
		}
	}

	function returnAfterStage():Void {
		if (launchedFromArcade) {
			launchedFromArcade = false;
			renderer.setVisible(false);
			hud.setVisible(false);
			chooser.forceHide();
			level.paused = true;
			phase = MainMenu;
			arcadeUI.open();
			audio.playBgm("mainmenu");
		} else {
			enterWorldMap(resolveChapterMapForStage(currentStageId), true);
		}
	}

	function isGensokyoUnlocked():Bool {
		return save.isStageCleared(VanillaIDs.STAGE_DREAM_11)
			|| save.isChapterUnlocked(WorldMapUI.MAP_CASTLE);
	}

	function resolveResumeMapId():String {
		var ch = save.data.currentChapter;
		if (ch == null || ch.length == 0 || ch == "prologue") return WorldMapUI.MAP_HALLOWEEN;
		if (ch == WorldMapUI.MAP_DREAM && worldMap.isNightmare) return WorldMapUI.MAP_NIGHTMARE;
		return ch;
	}

	function resolveChapterMapForStage(stageId:String):String {
		var spec = getStageSpec(stageId);
		if (spec != null) {
			if (spec.chapter == "dream") {
				return (spec.isNightmare || worldMap.isNightmare) ? WorldMapUI.MAP_NIGHTMARE : WorldMapUI.MAP_DREAM;
			}
			if (spec.chapter == "halloween" || spec.chapter == "castle" || spec.chapter == "mausoleum"
				|| spec.chapter == "ship" || spec.chapter == "palace" || spec.chapter == "mountain") {
				return spec.chapter;
			}
		}
		return currentMapId.length > 0 ? currentMapId : WorldMapUI.MAP_HALLOWEEN;
	}

	function enterMainMenu(toBasement:Bool = false):Void {
		selectedSeed = -1;
		digMode = false;
		starshardMode = false;
		level.isTriggerMode = false;
		hud.closePauseDialog();
		level.paused = true;
		chooser.forceHide();
		worldMap.close();
		closeAllMetaScreens();
		renderer.setVisible(false);
		hud.setVisible(false);
		if (toBasement) mainMenu.openToBasement();
		else mainMenu.open();
		phase = MainMenu;
		audio.playBgm("mainmenu");
	}

	function enterWorldMap(mapId:String, coverFirst:Bool = false):Void {
		audio.playSfx("travel");
		mapPortal.enterMap(() -> showWorldMap(mapId), coverFirst);
	}

	function showWorldMap(mapId:String):Void {
		selectedSeed = -1;
		digMode = false;
		starshardMode = false;
		level.isTriggerMode = false;
		hud.closePauseDialog();
		level.paused = true;
		chooser.forceHide();
		mainMenu.close();
		closeAllMetaScreens();
		renderer.setVisible(false);
		hud.setVisible(false);
		worldMap.currentDifficulty = save.getDifficulty();
		worldMap.open(mapId);
		phase = WorldMap;
		// Check unseen Gensokyo lore talk on entry
		if (!save.data.skipTalk) {
			var pendingTalk = worldMap.getPendingMapTalk(worldMap.currentMapId);
			if (pendingTalk.length > 0) {
				playStandaloneTalk(pendingTalk, ToWorldMap(worldMap.currentMapId));
			}
		}
	}

	// =========================================================================
	// Stage Launch, StageRegistry Integration & Outcome Choreography
	// =========================================================================

	function getStageSpec(stageId:String):Null<StageSpec> {
		if (runner == null || runner.stageRegistry == null) return null;
		return runner.stageRegistry.getStage(stageId);
	}

	function getStageDisplayTitle(stageId:String):String {
		var spec = getStageSpec(stageId);
		if (spec != null && spec.name.length > 0) {
			if (spec.dayNumber > 0) return '${spec.name} · 第${spec.dayNumber}关';
			return spec.name;
		}
		var meta = assets.talkDb.getStage(stageId);
		if (meta != null && meta.name.length > 0) {
			return meta.dayNumber > 0 ? '${meta.name} ${meta.dayNumber}' : meta.name;
		}
		return stageId;
	}

	function isCurrentStageNightmare(?spec:StageSpec):Bool {
		if (spec != null && spec.isNightmare) return true;
		if (currentAreaId == VanillaIDs.AREA_NIGHTMARE) return true;
		if (spec != null && spec.chapter == "dream" && worldMap.isNightmare) return true;
		return false;
	}

	function setupRegisteredLevel(loadout:Array<String>):Void {
		var spec = getStageSpec(currentStageId);
		currentStageSpec = spec;
		var isNightmare = isCurrentStageNightmare(spec);

		VanillaContent.startRegisteredStage(level, runner, currentStageId, loadout, save);

		var resolvedArea = spec != null ? spec.areaId : currentAreaId;
		if (isNightmare && resolvedArea == VanillaIDs.AREA_DREAM) {
			resolvedArea = VanillaIDs.AREA_NIGHTMARE;
			level.areaId = VanillaIDs.AREA_NIGHTMARE;
			if (runner.areaState != null) runner.areaState.nightmareMode = true;
		}
		currentAreaId = resolvedArea;

		var preset = (spec != null && spec.areaPreset.length > 0) ? spec.areaPreset : null;
		renderer.setArea(resolvedArea, isNightmare, preset);
		renderer.areaRuntimeState = runner.areaState;
		renderer.cameraX = LevelRenderer.CAMERA_LAWN_X;

		if (runner.endless != null) {
			runner.endless.onRoundStarted = (flags, _) -> {
				save.setEndlessRecord(currentStageId, flags);
				level.endlessFlags = flags;
				hud.showBanner('无尽模式 · 已完成 $flags 面旗帜！', 120);
			};
		}
	}

	function getCombatBgmTrack():String {
		if (level.bgmOverride == "fade_out") return "";
		if (level.bgmOverride.length > 0) return level.bgmOverride;
		if (level.hordeMusicActive && currentAreaId == VanillaIDs.AREA_DAY) return "horde";
		if (currentStageId == VanillaIDs.STAGE_HALLOWEEN_11) return "ultimate_battle";
		if (currentStageId == VanillaIDs.STAGE_HALLOWEEN_6) return "minigame";
		var spec = currentStageSpec != null ? currentStageSpec : getStageSpec(currentStageId);
		if (spec != null && spec.music.length > 0) return spec.music;
		var aSpec = AreaMechanics.getSpec(currentAreaId);
		return aSpec.musicId.length > 0 ? aSpec.musicId : "day";
	}

	/** Launches ANY of the 118 stages with authentic Pre-Stage Story Talk & StageRegistry setup! */
	function startStageWithMainlineTalk(areaId:String, stageId:String, title:String):Void {
		currentAreaId = areaId;
		currentStageId = stageId;
		currentStageTitle = (title != null && title.length > 0) ? title : getStageDisplayTitle(stageId);
		outcomeHandled = false;
		stageStartMoney = save.getMoney();

		mainMenu.close();
		worldMap.close();
		closeAllMetaScreens();
		renderer.setVisible(true);
		level.paused = true;

		renderer.reset();
		setupRegisteredLevel(VanillaIDs.PROLOGUE_STARTERS);
		renderer.spawnPreviewZombies(currentAreaId);
		chooser.forceHide();
		chooser.setStageContext(currentAreaId, currentStageTitle);
		hud.rebuildSeedCards(chooser.chosenIds);

		var meta = assets.talkDb.getStage(stageId);
		var startTalkId = (meta != null && meta.startTalk.length > 0) ? meta.startTalk : (currentStageSpec != null ? currentStageSpec.startTalk : "");
		if (!save.data.skipTalk && startTalkId.length > 0 && assets.talkDb.getGroup(startTalkId) != null) {
			hud.setVisible(false);
			renderer.hideCarts = true;
			phase = PreStageTalk;
			audio.playBgm("mainmenu");
			talkUI.startGroup(startTalkId, () -> {
				save.markTalkSeen(startTalkId);
				enterIntroChooser();
			});
		} else {
			hud.setVisible(true);
			renderer.hideCarts = false;
			enterIntroChooser();
		}
	}

	function enterIntroChooser():Void {
		selectedSeed = -1;
		digMode = false;
		starshardMode = false;
		level.isTriggerMode = false;
		hud.closePauseDialog();
		level.paused = true;
		tickAccum = 0.0;
		outcomeHandled = false;

		mainMenu.close();
		worldMap.close();
		closeAllMetaScreens();
		renderer.setVisible(true);
		renderer.hideCarts = false;
		hud.setVisible(true);

		renderer.reset();
		setupRegisteredLevel(VanillaIDs.PROLOGUE_STARTERS);

		var spec = currentStageSpec;
		var skipChooser = !level.stage.needBlueprints
			|| (spec != null && (spec.isIZombie || (spec.isMinigame && !spec.isBossRevenge)));
		if (skipChooser) {
			activeLoadout = [];
			chooser.forceHide();
			hud.rebuildSeedCards();
			startReadySetBuild();
			return;
		}

		renderer.spawnPreviewZombies(currentAreaId);
		phase = IntroPanRight;
		phaseTimer = 0.0;
		chooser.close();
		chooser.setStageContext(currentAreaId, currentStageTitle);
		hud.rebuildSeedCards(chooser.chosenIds);
		audio.playBgm("choosing");
	}

	function beginPanToLawn():Void {
		chooser.close();
		renderer.reset();
		setupRegisteredLevel(activeLoadout);
		level.paused = true;
		hud.rebuildSeedCards();
		phase = IntroPanLeft;
		phaseTimer = 0.0;
	}

	function restartCombatDirect():Void {
		selectedSeed = -1;
		digMode = false;
		starshardMode = false;
		level.isTriggerMode = false;
		hud.closePauseDialog();
		closeAllMetaScreens();
		tickAccum = 0.0;
		outcomeHandled = false;
		stageStartMoney = save.getMoney();

		renderer.reset();
		var loadout = activeLoadout.length > 0 ? activeLoadout : VanillaIDs.PROLOGUE_STARTERS;
		setupRegisteredLevel(loadout);
		level.paused = true;
		renderer.setVisible(true);
		renderer.hideCarts = false;
		hud.setVisible(true);
		hud.rebuildSeedCards();

		startReadySetBuild();
	}

	function startReadySetBuild():Void {
		level.paused = true;
		phase = ReadySetBuild;
		var track = getCombatBgmTrack();
		if (track.length > 0) audio.playBgm(track);
		else audio.stopBgm();
		audio.playSfx("ready_set_build");
		hud.playReadySetBuild(() -> {
			phase = Combat;
			level.paused = false;
		});
	}

	function openFateChoiceModal(labels:Array<String>, onChosen:Int->Void):Void {
		var fateIds:Array<Int> = [];
		for (i in 0...labels.length) {
			var lbl = labels[i];
			var matched = -1;
			for (fd in FateChoiceUI.FATE_DEFS) {
				if (fd.name == lbl) {
					matched = fd.id;
					break;
				}
			}
			if (matched < 0) {
				var parsed = Std.parseInt(lbl);
				matched = (parsed != null && parsed >= 0 && parsed < FateChoiceUI.FATE_DEFS.length) ? parsed : (i % FateChoiceUI.FATE_DEFS.length);
			}
			fateIds.push(matched);
		}

		level.paused = true;
		fateChoiceUI.onSelectSlotIndex = slotIdx -> {
			fateChoiceUI.onSelectSlotIndex = null;
			level.paused = false;
			onChosen(slotIdx);
		};
		fateChoiceUI.openChoices(fateIds);
	}

	function openInLevelPause():Void {
		if (phase != Combat || fateChoiceUI.isOpen) return;
		if (optionsUI.isOpen && optionsUI.isPauseMode) {
			optionsUI.close();
			hud.closePauseDialog();
			level.paused = false;
		} else {
			level.paused = true;
			syncSettingsFromSave();
			optionsUI.openPauseMenu(currentStageTitle);
		}
		audio.playSfx("pause");
	}

	function saveCurrentEndlessProgressIfNeeded():Void {
		var spec = currentStageSpec;
		if (spec != null && spec.isEndless && runner.endless != null) {
			var state = runner.endless.captureState(level);
			save.saveEndlessSnapshot(currentStageId, mvz2.vanilla.stages.EndlessRunner.toJson(state));
			save.setEndlessRecord(currentStageId, state.flagsCompleted);
		}
	}

	/** Handles 1:1 Stage Clear: Reward Unlock Card -> Note/Post-Stage Talk -> Chapter Wheel Transition -> Map! */
	function handleStageVictory():Void {
		outcomeHandled = true;
		level.paused = true;
		selectedSeed = -1;
		digMode = false;
		starshardMode = false;
		level.isTriggerMode = false;

		var meta = assets.talkDb.getStage(currentStageId);
		var spec = currentStageSpec != null ? currentStageSpec : getStageSpec(currentStageId);
		var isPrologueNote = (currentStageId == VanillaIDs.STAGE_PROLOGUE);

		var rewardId = "";
		if (spec != null && spec.rewardId.length > 0) rewardId = spec.rewardId;
		else if (meta != null && meta.clearPickupContent.length > 0) rewardId = meta.clearPickupContent;
		if (rewardId.length == 0 && !isPrologueNote) {
			rewardId = switch (currentStageId) {
				case VanillaIDs.STAGE_HALLOWEEN_1: VanillaIDs.SMALL_DISPENSER;
				case VanillaIDs.STAGE_HALLOWEEN_2: VanillaIDs.MOONLIGHT_SENSOR;
				case VanillaIDs.STAGE_HALLOWEEN_3: VanillaIDs.GLOWSTONE;
				case VanillaIDs.STAGE_HALLOWEEN_4: VanillaIDs.PUNCHTON;
				default: "";
			};
		}

		// Compute stage money bonus (DifficultyRules + collected in-level money delta)
		var diffCfg = DifficultyRules.getConfig(save.getDifficulty());
		var firstClear = !save.isStageCleared(currentStageId);
		var baseBonus = if (spec != null && spec.stageType == "boss") {
			firstClear ? diffCfg.bossMoneyFirst : diffCfg.bossMoneyRerun;
		} else if (spec != null && spec.clearTrophy) {
			firstClear ? diffCfg.trophyMoneyFirst : diffCfg.trophyMoneyRerun;
		} else {
			firstClear ? diffCfg.normalMoneyFirst : diffCfg.normalMoneyRerun;
		};
		var levelMoneyGain = level.money > stageStartMoney ? (level.money - stageStartMoney) : 0;
		var totalMoneyEarned = baseBonus + levelMoneyGain;
		if (totalMoneyEarned > 0) {
			save.addMoney(totalMoneyEarned);
			catalog.storeSave.data.money = save.getMoney();
		}

		// Determine reward kind (contraption / artifact / map / trophy)
		var rewardKind = "";
		var contraptionReward = "";
		if (isPrologueNote) {
			rewardKind = "map";
		} else if (rewardId.length > 0) {
			var normReward = MetaCatalog.normalizeId(rewardId);
			if (catalog.artifactsById.exists(normReward)) {
				rewardKind = "artifact";
				save.unlockArtifact(normReward);
			} else {
				rewardKind = "contraption";
				contraptionReward = normReward;
			}
		} else if (currentStageId == VanillaIDs.STAGE_HALLOWEEN_5) {
			rewardKind = "artifact";
			rewardId = "mvz2:almanac";
			save.unlockArtifact("mvz2:almanac");
		} else {
			rewardKind = "trophy";
		}

		// Persist stage clear, difficulty border (Bronze/Silver/Gold), next-chapter unlock & stats
		save.markStageCleared(currentStageId, contraptionReward.length > 0 ? contraptionReward : null);
		save.recordStageClearDifficulty(currentStageId, save.getDifficulty());
		worldMap.setStageDifficulty(currentStageId, save.getDifficulty());
		save.addStat("mvz2:stage_clears", currentStageId, 1);
		statsUI.recordStat("mvz2:stage_clears", currentStageId, 1);

		var nextChapter = nextChapterAfterBoss(currentStageId);
		if (nextChapter.length > 0) {
			save.unlockChapter(nextChapter);
			save.data.currentChapter = nextChapter;
			save.save();
		}

		if (currentStageId == VanillaIDs.STAGE_MOUNTAIN_11) {
			save.unlockChapter("game_completed");
			save.markTalkSeen("mvz2:game_completed");
			unlockAchievementWithToast("mvz2:game_completed");
			save.save();
		}

		checkMilestoneAchievements(currentStageId);

		phase = StageResult;
		pendingResultContinue = () -> continueAfterVictory(meta, spec, isPrologueNote, nextChapter);
		stageResultUI.openVictory(currentStageTitle, rewardId, rewardKind, totalMoneyEarned, save.getDifficulty());
	}

	function continueAfterVictory(
		meta:Null<mvz2.data.TalkData.StageMainlineMeta>,
		spec:Null<StageSpec>,
		isPrologueNote:Bool,
		nextChapter:String
	):Void {
		if (isPrologueNote) {
			hud.setVisible(false);
			phase = PostStageTalk;
			talkUI.startGroup("mvz2:prologue_note", () -> {
				phase = ChapterTransition;
				chapterTransition.play("halloween", "第一章 · 万圣夜 — 永夜沼泽", () -> {
					enterWorldMap(WorldMapUI.MAP_HALLOWEEN);
				});
			}, "prologue", "background_day");
			return;
		}

		var endTalkId = (meta != null && meta.endTalk.length > 0) ? meta.endTalk : (spec != null ? spec.endTalk : "");
		var clearNoteId = (meta != null && meta.clearNote.length > 0) ? meta.clearNote : (spec != null ? spec.clearNote : "");

		var finishFlow = () -> {
			if (currentStageId == VanillaIDs.STAGE_MOUNTAIN_11) {
				creditsReturn = ToWorldMap(WorldMapUI.MAP_GENSOKYO);
				renderer.setVisible(false);
				hud.setVisible(false);
				phase = MainMenu;
				creditsUI.open();
			} else if (nextChapter.length > 0) {
				phase = ChapterTransition;
				chapterTransition.play(nextChapter, getChapterTransitionSubtitle(nextChapter), () -> {
					enterWorldMap(nextChapter);
				});
			} else if (clearNoteId.length > 0) {
				phase = StageResult;
				pendingResultContinue = () -> returnAfterStage();
				stageResultUI.openNote(clearNoteId, "收下纸条并继续");
			} else {
				returnAfterStage();
			}
		};

		if (!save.data.skipTalk && endTalkId.length > 0 && assets.talkDb.getGroup(endTalkId) != null) {
			hud.setVisible(false);
			phase = PostStageTalk;
			talkUI.startGroup(endTalkId, () -> {
				save.markTalkSeen(endTalkId);
				finishFlow();
			});
		} else {
			finishFlow();
		}
	}

	function handleStageGameOver():Void {
		outcomeHandled = true;
		level.paused = true;
		selectedSeed = -1;
		digMode = false;
		starshardMode = false;
		level.isTriggerMode = false;

		var spec = currentStageSpec != null ? currentStageSpec : getStageSpec(currentStageId);
		var isEnd = spec != null && spec.isEndless;
		var flags = level.endlessFlags;
		var best = save.getEndlessRecord(currentStageId);
		if (isEnd) {
			save.setEndlessRecord(currentStageId, flags);
			save.clearEndlessSnapshot(currentStageId);
			best = save.getEndlessRecord(currentStageId);
		}

		phase = StageResult;
		pendingResultContinue = () -> returnAfterStage();
		stageResultUI.openGameOver(currentStageTitle, null, isEnd, flags, best);
	}

	static function nextChapterAfterBoss(stageId:String):String {
		return switch (stageId) {
			case VanillaIDs.STAGE_HALLOWEEN_11: WorldMapUI.MAP_DREAM;
			case VanillaIDs.STAGE_DREAM_11: WorldMapUI.MAP_CASTLE;
			case VanillaIDs.STAGE_CASTLE_11: WorldMapUI.MAP_MAUSOLEUM;
			case VanillaIDs.STAGE_MAUSOLEUM_11: WorldMapUI.MAP_SHIP;
			case VanillaIDs.STAGE_SHIP_11: WorldMapUI.MAP_PALACE;
			case VanillaIDs.STAGE_PALACE_11: WorldMapUI.MAP_MOUNTAIN;
			default: "";
		};
	}

	static function getChapterTransitionSubtitle(chapterId:String):String {
		return switch (chapterId) {
			case WorldMapUI.MAP_HALLOWEEN: "第一章 · 万圣夜";
			case WorldMapUI.MAP_DREAM: "第二章 · 梦境世界";
			case WorldMapUI.MAP_CASTLE: "第三章 · 辉针城";
			case WorldMapUI.MAP_MAUSOLEUM: "第四章 · 梦殿大祀庙";
			case WorldMapUI.MAP_SHIP: "第五章 · 圣辇船";
			case WorldMapUI.MAP_PALACE: "第六章 · 地灵殿";
			case WorldMapUI.MAP_MOUNTAIN: "第七章 · 妖怪之山";
			default: chapterId;
		};
	}

	function checkMilestoneAchievements(stageId:String):Void {
		if (stageId == VanillaIDs.STAGE_HALLOWEEN_11) unlockAchievementWithToast("mvz2:frankenstein");
		else if (stageId == VanillaIDs.STAGE_DREAM_11) unlockAchievementWithToast("mvz2:nightmare");
		else if (stageId == VanillaIDs.STAGE_CASTLE_11) unlockAchievementWithToast("mvz2:castle");
		else if (stageId == VanillaIDs.STAGE_MAUSOLEUM_11) unlockAchievementWithToast("mvz2:mausoleum");
		else if (stageId == VanillaIDs.STAGE_SHIP_11) unlockAchievementWithToast("mvz2:ship");
		else if (stageId == VanillaIDs.STAGE_PALACE_11) unlockAchievementWithToast("mvz2:palace");
		else if (stageId == VanillaIDs.STAGE_MOUNTAIN_11) unlockAchievementWithToast("mvz2:mountain");
	}

	// =========================================================================
	// Unified Window Event & Input Routing (Topmost-First Priority)
	// =========================================================================

	function hasActiveOverlayScreen():Bool {
		return optionsUI.isOpen || fateChoiceUI.isOpen || creditsUI.isOpen || userProfileUI.isOpen
			|| helpManualUI.isOpen || almanacUI.isOpen || storeUI.isOpen || musicRoomUI.isOpen
			|| archiveUI.isOpen || arcadeUI.isOpen || statsUI.isOpen || achievementsUI.isOpen
			|| stageResultUI.isOpen;
	}

	function onWindowEvent(e:Event):Void {
		if (mapPortal.blocksInput() || phase == EnteringStage) return;

		var mx = s2d.mouseX;
		var my = s2d.mouseY;

		// Text input & key-down routing (UserProfileUI IME + HelpManualUI arrows)
		if (e.kind == ETextInput) {
			if (userProfileUI.isOpen) userProfileUI.handleTextInput(e.charCode);
			return;
		}
		if (e.kind == EKeyDown) {
			if (userProfileUI.isOpen) {
				userProfileUI.handleKeyDown(e.keyCode);
				return;
			}
			if (helpManualUI.isOpen) {
				helpManualUI.handleKeyDown(e.keyCode);
				return;
			}
			return;
		}

		// 1. Topmost achievement toast click-to-dismiss
		if (e.kind == EPush && e.button == 0 && achievementToast.isShowing()) {
			if (achievementToast.handleClick(mx, my)) return;
		}

		// 2. Options / Pause dialog (supports slider drag via EPush/EMove/ERelease)
		if (optionsUI.isOpen) {
			switch (e.kind) {
				case EPush:
					if (e.button == 0) optionsUI.handleMouseDown(mx, my);
				case EMove:
					optionsUI.handleMouseMove(mx, my);
				case ERelease:
					if (e.button == 0) optionsUI.handleMouseUp(mx, my);
				case EWheel:
					optionsUI.handleWheel(e.wheelDelta, mx, my);
				default:
			}
			return;
		}

		// 3. SlenderMan Fate Choice modal (blocks all underlying combat input!)
		if (fateChoiceUI.isOpen) {
			if (e.kind == EPush && e.button == 0) fateChoiceUI.handleClick(mx, my);
			return;
		}

		// 4. Credits roll (hold mouse to fast-forward!)
		if (creditsUI.isOpen) {
			switch (e.kind) {
				case EPush:
					if (e.button == 0) creditsUI.handleMouseDown(mx, my);
				case ERelease:
					if (e.button == 0) creditsUI.handleMouseUp(mx, my);
				case EWheel:
					creditsUI.handleWheel(e.wheelDelta, mx, my);
				default:
			}
			return;
		}

		// 5. Full-screen Meta / Mode UI overlays
		if (routeOverlayEvent(e, mx, my)) return;

		// 6. WorldMapUI (right-click drag pan, wheel zoom, left-click pins/nodes/interactives)
		if (phase == WorldMap) {
			switch (e.kind) {
				case EPush:
					if (e.button == 1) {
						worldMap.onRightDown(mx, my);
					} else if (e.button == 0) {
						var snd = worldMap.handleClick(mx, my);
						if (snd.length > 0) audio.playSfx(snd);
					}
				case ERelease:
					if (e.button == 1) worldMap.onRightUp();
				case EMove:
					worldMap.onMouseMove(mx, my);
				case EWheel:
					worldMap.onWheel(e.wheelDelta);
				default:
			}
			return;
		}

		// 7. Wheel routing for MainMenu (basement scroll) and BlueprintChooser (+ ArtifactSelectorPanel)
		if (e.kind == EWheel) {
			if (phase == MainMenu) mainMenu.handleWheel(e.wheelDelta);
			else if (phase == Choosing) chooser.handleWheel(e.wheelDelta, mx, my);
			return;
		}

		// 8. Standard left/right mouse clicks
		if (e.kind == EPush) {
			if (e.button == 1) {
				selectedSeed = -1;
				digMode = false;
				starshardMode = false;
				level.isTriggerMode = false;
				return;
			}
			if (e.button == 0) {
				handleLeftClick(mx, my);
			}
		}
	}

	function routeOverlayEvent(e:Event, mx:Float, my:Float):Bool {
		if (userProfileUI.isOpen) {
			if (e.kind == EPush && e.button == 0) {
				var s = userProfileUI.handleClick(mx, my);
				if (s.length > 0) audio.playSfx(s);
			} else if (e.kind == EWheel) userProfileUI.handleWheel(e.wheelDelta, mx, my);
			return true;
		}
		if (helpManualUI.isOpen) {
			if (e.kind == EPush && e.button == 0) {
				var s = helpManualUI.handleClick(mx, my);
				if (s.length > 0) audio.playSfx(s);
			} else if (e.kind == EWheel) helpManualUI.handleWheel(e.wheelDelta, mx, my);
			return true;
		}
		if (almanacUI.isOpen) {
			if (e.kind == EPush && e.button == 0) almanacUI.handleClick(mx, my);
			else if (e.kind == EWheel) almanacUI.handleWheel(e.wheelDelta, mx, my);
			return true;
		}
		if (storeUI.isOpen) {
			if (e.kind == EPush && e.button == 0) storeUI.handleClick(mx, my);
			else if (e.kind == EWheel) storeUI.handleWheel(e.wheelDelta, mx, my);
			return true;
		}
		if (musicRoomUI.isOpen) {
			if (e.kind == EPush && e.button == 0) musicRoomUI.handleClick(mx, my);
			else if (e.kind == EWheel) musicRoomUI.handleWheel(e.wheelDelta, mx, my);
			return true;
		}
		if (archiveUI.isOpen) {
			if (e.kind == EPush && e.button == 0) archiveUI.handleClick(mx, my);
			else if (e.kind == EWheel) archiveUI.handleWheel(e.wheelDelta, mx, my);
			return true;
		}
		if (arcadeUI.isOpen) {
			if (e.kind == EPush && e.button == 0) {
				var s = arcadeUI.handleClick(mx, my);
				if (s.length > 0) audio.playSfx(s);
			} else if (e.kind == EWheel) arcadeUI.handleWheel(e.wheelDelta, mx, my);
			return true;
		}
		if (statsUI.isOpen) {
			if (e.kind == EPush && e.button == 0) {
				var s = statsUI.handleClick(mx, my);
				if (s.length > 0) audio.playSfx(s);
			} else if (e.kind == EWheel) statsUI.handleWheel(e.wheelDelta, mx, my);
			return true;
		}
		if (achievementsUI.isOpen) {
			if (e.kind == EPush && e.button == 0) {
				var s = achievementsUI.handleClick(mx, my);
				if (s.length > 0) audio.playSfx(s);
			} else if (e.kind == EWheel) achievementsUI.handleWheel(e.wheelDelta, mx, my);
			return true;
		}
		if (stageResultUI.isOpen) {
			if (e.kind == EPush && e.button == 0) stageResultUI.handleClick(mx, my);
			return true;
		}
		return false;
	}

	function handleLeftClick(mx:Float, my:Float):Void {
		if (phase == ChapterTransition) {
			chapterTransition.skip();
			return;
		}
		if (phase == PreStageTalk || phase == PostStageTalk) {
			talkUI.handleClick(mx, my);
			return;
		}
		if (phase == MainMenu) {
			var snd = mainMenu.handleClick(mx, my, audio.muted);
			if (snd.length > 0) audio.playSfx(snd);
			return;
		}

		// 1. Legacy LevelHud pause overlay fallback (if ever opened directly)
		if (hud.pauseDialogOpen) {
			var action = hud.hitTestPauseButton(mx, my);
			switch (action) {
				case "resume":
					hud.closePauseDialog();
					level.paused = false;
					audio.playSfx("pause");
				case "restart":
					restartCombatDirect();
				case "chooser":
					enterIntroChooser();
				case "mainmenu":
					audio.playSfx("tap");
					enterMainMenu();
				case "sound":
					audio.toggleMute();
					audio.playSfx("tap");
				case "light":
					renderer.lighting.toggleNightMode();
					audio.playSfx("tap");
				default:
			}
			return;
		}

		// 2. Top-right utility buttons (Choosing & Combat)
		var topAction = hud.hitTestTopButton(mx, my);
		if (topAction.length > 0) {
			switch (topAction) {
				case "speed":
					fastMode = !fastMode;
					audio.playSfx("tap");
				case "light":
					var night = renderer.lighting.toggleNightMode();
					audio.playSfx("tap");
					hud.showBanner(night ? "2D LIGHTMAP: NIGHT MODE" : "2D LIGHTMAP: DAY MODE", 60);
				case "auto":
					level.autoCollect = !level.autoCollect;
					audio.playSfx("tap");
				case "menu":
					if (phase == Combat) {
						openInLevelPause();
					} else {
						audio.playSfx("tap");
						returnAfterStage();
					}
				default:
			}
			return;
		}

		// 3. Blueprint Chooser Phase
		if (phase == Choosing) {
			var topCard = hud.hitTestSeedCard(mx, my);
			if (topCard >= 0 && chooser.removeChosenByIndex(topCard)) {
				audio.playSfx("paper");
				return;
			}
			var snd = chooser.handleClick(mx, my);
			if (snd.length > 0) audio.playSfx(snd);
			return;
		}

		if (phase != Combat) return;

		// 4. Combat Phase: Redstone / Gem / Starshard pickup collection first
		var wx = renderer.screenToWorldX(mx);
		var wz = renderer.screenToWorldZ(my);
		if (level.collectPickupAt(wx, wz, 44.0)) {
			return;
		}

		// 5. Top bar Blueprint / Minigame Action / I-Zombie cards
		var hitCard = hud.hitTestSeedCard(mx, my);
		if (hitCard >= 0) {
			if (handleMinigameCardClick(hitCard)) return;
			if (selectedSeed == hitCard) {
				selectedSeed = -1;
			} else if (hitCard < level.seedPacks.length && level.seedPacks[hitCard].canUse()) {
				selectedSeed = hitCard;
				digMode = false;
				starshardMode = false;
				level.isTriggerMode = false;
				audio.playSfx("pick");
			} else {
				audio.playSfx("buzzer");
			}
			return;
		}

		// 6. Pickaxe, Trigger Contraption [T], & Starshard slots
		if (hud.hitTestPickaxe(mx, my)) {
			digMode = !digMode;
			selectedSeed = -1;
			starshardMode = false;
			level.isTriggerMode = false;
			audio.playSfx("tap");
			return;
		}
		if (hud.hitTestTrigger(mx, my)) {
			var on = hud.toggleTriggerMode();
			if (on) {
				selectedSeed = -1;
				digMode = false;
				starshardMode = false;
			}
			return;
		}
		if (hud.hitTestStarshard(mx, my)) {
			if (level.starshards > 0) {
				starshardMode = !starshardMode;
				selectedSeed = -1;
				digMode = false;
				level.isTriggerMode = false;
				audio.playSfx("pick");
			} else {
				audio.playSfx("buzzer");
			}
			return;
		}

		// 6b. Interactive Boss/Chapter pointer clicks (e.g., Stage 2-11 Nightmareaper Crushing Walls pushback!)
		if (level.state == Playing && !level.paused) {
			ChapterBootstrap.onPointerClick(level);
		}

		// 7. Special Minigame & I-Zombie lawn interactions
		if (handleSpecialModeLawnClick(wx, wz)) return;

		// 8. Standard lawn grid interaction (Trigger / Evoke / Dig / Place)
		var col = level.getColumn(wx);
		var lane = level.getLane(wz);
		if (col >= 0 && col < level.maxColumnCount && lane >= 0 && lane < level.maxLaneCount) {
			if (level.isTriggerMode) {
				if (level.triggerContraptionAt(col, lane)) {
					level.isTriggerMode = false;
					audio.playSfx("pick");
				} else {
					audio.playSfx("buzzer");
				}
			} else if (starshardMode) {
				if (level.evokeContraption(col, lane)) {
					starshardMode = false;
				}
			} else if (digMode) {
				if (level.digContraption(col, lane)) {
					digMode = false;
				}
			} else if (selectedSeed >= 0) {
				var placed = level.placeContraptionFromSeed(selectedSeed, col, lane);
				if (placed != null) {
					selectedSeed = -1;
					if (level.conveyor != null) hud.rebuildSeedCards();
				}
			}
		}
	}

	function handleMinigameCardClick(cardIndex:Int):Bool {
		if (runner.minigames == null || runner.minigames.activeKind == null) return false;
		switch (runner.minigames.activeKind) {
			case Breakout:
				var action = switch (cardIndex) {
					case 0: BreakoutRunner.ACTION_RETURN_PEARL;
					case 1: BreakoutRunner.ACTION_LENGTHEN_BOARD;
					case 2: BreakoutRunner.ACTION_ADD_PEARL;
					default: "";
				};
				if (action.length > 0) {
					if (!runner.minigames.breakout.triggerAction(level, action)) audio.playSfx("buzzer");
					return true;
				}
			case HeavyWeapon:
				var ok = switch (cardIndex) {
					case 0: runner.minigames.heavyWeapon.buyRapidUpgrade(level);
					case 1: runner.minigames.heavyWeapon.buySpreadUpgrade(level);
					case 2: runner.minigames.heavyWeapon.buyHeal(level);
					default: false;
				};
				if (cardIndex >= 0 && cardIndex <= 2) {
					if (!ok) audio.playSfx("buzzer");
					return true;
				}
			default:
		}
		return false;
	}

	function handleSpecialModeLawnClick(wx:Float, wz:Float):Bool {
		// I-Zombie puzzle mode: spawn selected enemy blueprint to the right of the redline
		if (runner.iZombie != null) {
			if (selectedSeed >= 0) {
				var lane = level.getLane(wz);
				if (lane >= 0 && lane < level.maxLaneCount) {
					var spawned = runner.iZombie.placeZombieFromBlueprint(level, selectedSeed, wx, lane);
					if (spawned != null) {
						selectedSeed = -1;
					} else {
						audio.playSfx("buzzer");
					}
				}
			}
			return true;
		}

		// Legacy Ch1 1-6 Whack-a-Ghost sword swing
		if (currentStageId == VanillaIDs.STAGE_HALLOWEEN_6 && runner.minigames == null && selectedSeed < 0 && !digMode && !starshardMode && !level.isTriggerMode) {
			runner.swingSword(level, wx, wz);
			return true;
		}

		if (runner.minigames == null || runner.minigames.activeKind == null) return false;

		switch (runner.minigames.activeKind) {
			case WhackAGhost:
				if (selectedSeed < 0 && !digMode && !starshardMode && !level.isTriggerMode) {
					runner.minigames.whackAGhost.swingSword(level, wx, wz);
					return true;
				}
			case Breakout:
				if (selectedSeed < 0 && !digMode && !starshardMode && !level.isTriggerMode) {
					runner.minigames.breakout.setPaddleTargetZ(level, wz);
					if (runner.minigames.breakout.pearls.length == 0) {
						runner.minigames.breakout.spawnPearl(level);
					}
					return true;
				}
			case HeavyWeapon:
				if (selectedSeed < 0 && !digMode && !starshardMode && !level.isTriggerMode) {
					runner.minigames.heavyWeapon.setTargetZ(level, wz);
					return true;
				}
			case PrimalForce:
				if (selectedSeed < 0 && !digMode && !starshardMode && !level.isTriggerMode) {
					var col = level.getColumn(wx);
					var lane = level.getLane(wz);
					var g = level.getGrid(col, lane);
					if (g != null) {
						var stone:Null<Entity> = g.getMainEntity();
						if (stone != null && !stone.removed && !stone.isDead
							&& (stone.getField("primalBlock") == true
								|| stone.definition.id.full == VanillaIDs.GIANT_STONE
								|| stone.definition.id.full == VanillaIDs.GIANT_ICE
								|| stone.definition.id.full == VanillaIDs.GIANT_MAGMA_BLOCK)) {
							runner.minigames.primalForce.launchStone(level, stone);
							return true;
						}
					}
				}
			default:
		}
		return false;
	}

	function handleHotkeys():Void {
		// Topmost overlays consume ESC / hotkeys first
		if (optionsUI.isOpen) {
			if (Key.isPressed(Key.ESCAPE)) optionsUI.handleEscape();
			return;
		}
		if (fateChoiceUI.isOpen) {
			return;
		}
		if (creditsUI.isOpen) {
			if (Key.isPressed(Key.ESCAPE)) creditsUI.handleEscape();
			return;
		}
		if (userProfileUI.isOpen) {
			if (Key.isPressed(Key.ESCAPE)) {
				if (userProfileUI.handleEscape()) audio.playSfx("tap");
			}
			return;
		}
		if (helpManualUI.isOpen) {
			if (Key.isPressed(Key.ESCAPE)) {
				if (helpManualUI.handleEscape()) audio.playSfx("tap");
			}
			return;
		}
		if (almanacUI.isOpen) {
			if (Key.isPressed(Key.ESCAPE)) almanacUI.handleEscape();
			return;
		}
		if (storeUI.isOpen) {
			if (Key.isPressed(Key.ESCAPE)) storeUI.handleEscape();
			return;
		}
		if (musicRoomUI.isOpen) {
			if (Key.isPressed(Key.ESCAPE)) musicRoomUI.handleEscape();
			return;
		}
		if (archiveUI.isOpen) {
			if (Key.isPressed(Key.ESCAPE)) archiveUI.handleEscape();
			return;
		}
		if (arcadeUI.isOpen) {
			if (Key.isPressed(Key.ESCAPE)) {
				if (arcadeUI.handleEscape()) audio.playSfx("tap");
			}
			return;
		}
		if (statsUI.isOpen) {
			if (Key.isPressed(Key.ESCAPE)) {
				if (statsUI.handleEscape()) audio.playSfx("tap");
			}
			return;
		}
		if (achievementsUI.isOpen) {
			if (Key.isPressed(Key.ESCAPE)) {
				if (achievementsUI.handleEscape()) audio.playSfx("tap");
			}
			return;
		}
		if (stageResultUI.isOpen) {
			if (Key.isPressed(Key.ESCAPE) || Key.isPressed(Key.SPACE) || Key.isPressed(Key.ENTER)) {
				stageResultUI.handleEscape();
			}
			return;
		}

		if (phase == ChapterTransition) {
			if (Key.isPressed(Key.ESCAPE) || Key.isPressed(Key.SPACE) || Key.isPressed(Key.ENTER)) {
				chapterTransition.skip();
			}
			return;
		}
		if (phase == PreStageTalk || phase == PostStageTalk) {
			if (Key.isPressed(Key.ESCAPE)) {
				talkUI.skip();
			} else if (Key.isPressed(Key.SPACE) || Key.isPressed(Key.ENTER)) {
				talkUI.advance();
			}
			return;
		}
		if (phase == WorldMap) {
			if (Key.isPressed(Key.ESCAPE)) {
				if (worldMap.handleEscape()) audio.playSfx("tap");
			}
			if (Key.isPressed(Key.M)) audio.toggleMute();
			return;
		}
		if (phase == MainMenu) {
			if (Key.isPressed(Key.ESCAPE)) {
				if (mainMenu.handleEscape()) audio.playSfx("tap");
				return;
			}
			if (!mainMenu.hasModalOpen() && (Key.isPressed(Key.ENTER) || Key.isPressed(Key.SPACE))) {
				audio.playSfx("pick");
				if (mainMenu.onStartAdventure != null) mainMenu.onStartAdventure();
			}
			if (Key.isPressed(Key.M)) audio.toggleMute();
			return;
		}
		if (phase == Choosing) {
			if (Key.isPressed(Key.ESCAPE)) {
				if (!chooser.handleEscape()) {
					audio.playSfx("tap");
					returnAfterStage();
				} else {
					audio.playSfx("tap");
				}
				return;
			}
			if ((Key.isPressed(Key.ENTER) || Key.isPressed(Key.SPACE)) && chooser.chosenIds.length > 0 && !chooser.artifactPanel.isOpen) {
				activeLoadout = chooser.chosenIds.copy();
				audio.playSfx("pick");
				beginPanToLawn();
			}
			if (Key.isPressed(Key.L)) {
				renderer.lighting.toggleNightMode();
				audio.playSfx("tap");
			}
			if (Key.isPressed(Key.M)) audio.toggleMute();
			return;
		}

		// Combat hotkeys
		if (Key.isPressed(Key.ESCAPE)) {
			if (selectedSeed >= 0 || digMode || starshardMode || level.isTriggerMode) {
				selectedSeed = -1;
				digMode = false;
				starshardMode = false;
				level.isTriggerMode = false;
			} else if (phase == Combat) {
				openInLevelPause();
			}
		}
		if (Key.isPressed(Key.SPACE) && phase == Combat) {
			openInLevelPause();
		}

		if (hud.pauseDialogOpen || optionsUI.isOpen || phase != Combat) return;

		if (Key.isPressed(Key.NUMBER_1)) selectCardHotkey(0);
		if (Key.isPressed(Key.NUMBER_2)) selectCardHotkey(1);
		if (Key.isPressed(Key.NUMBER_3)) selectCardHotkey(2);
		if (Key.isPressed(Key.NUMBER_4)) selectCardHotkey(3);
		if (Key.isPressed(Key.NUMBER_5)) selectCardHotkey(4);
		if (Key.isPressed(Key.NUMBER_6)) selectCardHotkey(5);
		if (Key.isPressed(Key.NUMBER_7)) selectCardHotkey(6);
		if (Key.isPressed(Key.NUMBER_8)) selectCardHotkey(7);
		if (Key.isPressed(Key.NUMBER_9)) selectCardHotkey(8);
		if (Key.isPressed(Key.NUMBER_0)) selectCardHotkey(9);

		if (Key.isPressed(Key.Q)) {
			digMode = !digMode;
			selectedSeed = -1;
			starshardMode = false;
			level.isTriggerMode = false;
			audio.playSfx("tap");
		}
		if (Key.isPressed(Key.T)) {
			var on = hud.toggleTriggerMode();
			if (on) {
				selectedSeed = -1;
				digMode = false;
				starshardMode = false;
			}
		}
		if (Key.isPressed(Key.E)) {
			if (level.starshards > 0) {
				starshardMode = !starshardMode;
				selectedSeed = -1;
				digMode = false;
				level.isTriggerMode = false;
				audio.playSfx("pick");
			} else {
				audio.playSfx("buzzer");
			}
		}
		if (Key.isPressed(Key.F)) {
			fastMode = !fastMode;
			audio.playSfx("tap");
		}
		if (Key.isPressed(Key.A)) {
			level.autoCollect = !level.autoCollect;
			audio.playSfx("tap");
		}
		if (Key.isPressed(Key.M)) {
			audio.toggleMute();
		}
		if (Key.isPressed(Key.L)) {
			var night = renderer.lighting.toggleNightMode();
			audio.playSfx("tap");
			hud.showBanner(night ? "2D LIGHTMAP: NIGHT MODE" : "2D LIGHTMAP: DAY MODE", 60);
		}
		if (Key.isPressed(Key.R)) {
			restartCombatDirect();
		}
	}

	function selectCardHotkey(idx:Int):Void {
		if (handleMinigameCardClick(idx)) return;
		if (idx < 0 || idx >= level.seedPacks.length) return;
		if (selectedSeed == idx) {
			selectedSeed = -1;
		} else if (level.seedPacks[idx].canUse()) {
			selectedSeed = idx;
			digMode = false;
			starshardMode = false;
			level.isTriggerMode = false;
			audio.playSfx("pick");
		} else {
			audio.playSfx("buzzer");
		}
	}

	// =========================================================================
	// Frame Render & Update Loop
	// =========================================================================

	function applyFpsLimit(fps:Int):Void {
		targetFps = OptionsDialogUI.normalizeFpsLimit(fps);
		#if sys
		nextFrameTarget = 0.0;
		#end
	}

	function paceFrame():Void {
		#if sys
		if (targetFps <= 0) return;
		var frameDur = 1.0 / targetFps;
		var now = haxe.Timer.stamp();
		if (nextFrameTarget <= 0.0 || now - nextFrameTarget > frameDur * 3.0) {
			nextFrameTarget = now + frameDur;
			return;
		}
		var rem = nextFrameTarget - now;
		if (rem > 0.001) {
			Sys.sleep(rem);
		}
		nextFrameTarget += frameDur;
		#end
	}

	override function render(e:h3d.Engine) {
		var inGameplay = (phase != MainMenu && phase != WorldMap && phase != EnteringStage && phase != ChapterTransition);
		if (renderer != null && inGameplay) {
			renderer.renderLighting(e);
		}
		super.render(e);
		paceFrame();
	}

	override function update(dt:Float) {
		var clampedDt = Math.min(dt, 0.1);
		elapsedSec += clampedDt;

		// Global persistent playtime & topmost achievement toast tick every frame
		save.addPlayTime(clampedDt);
		statsUI.addPlayTime(clampedDt);
		achievementToast.update(clampedDt);

		mapPortal.update(dt);
		if (mapPortal.blocksInput()) return;

		if (phase == EnteringStage) {
			phaseTimer += dt;
			if (phaseTimer >= 1.0) startStageWithMainlineTalk(currentAreaId, currentStageId, currentStageTitle);
			return;
		}

		handleHotkeys();

		var mx = s2d.mouseX;
		var my = s2d.mouseY;

		// Update active overlay screens cleanly
		if (optionsUI.isOpen) optionsUI.update(clampedDt, mx, my);
		if (fateChoiceUI.isOpen) fateChoiceUI.update(clampedDt, mx, my);
		if (creditsUI.isOpen) creditsUI.update(clampedDt, mx, my);
		if (userProfileUI.isOpen) userProfileUI.update(clampedDt, mx, my);
		if (helpManualUI.isOpen) helpManualUI.update(clampedDt, mx, my);
		if (almanacUI.isOpen) almanacUI.update(clampedDt, mx, my);
		if (storeUI.isOpen) storeUI.update(clampedDt, mx, my);
		if (musicRoomUI.isOpen) musicRoomUI.update(clampedDt, mx, my);
		if (archiveUI.isOpen) archiveUI.update(clampedDt, mx, my);
		if (arcadeUI.isOpen) arcadeUI.update(clampedDt, mx, my);
		if (statsUI.isOpen) statsUI.update(clampedDt, mx, my);
		if (achievementsUI.isOpen) achievementsUI.update(clampedDt, mx, my);
		if (stageResultUI.isOpen) stageResultUI.update(clampedDt, mx, my);

		if (phase == MainMenu) {
			if (!hasActiveOverlayScreen()) mainMenu.update(clampedDt, mx, my, audio.muted);
			return;
		}
		if (phase == WorldMap) {
			if (!hasActiveOverlayScreen()) worldMap.update(mx, my, clampedDt);
			return;
		}
		if (phase == ChapterTransition) {
			chapterTransition.update(clampedDt);
			return;
		}

		// Gameplay phase state machine
		switch (phase) {
			case MainMenu | WorldMap | EnteringStage | ChapterTransition | StageResult:
			case PreStageTalk | PostStageTalk:
				talkUI.update(clampedDt, mx, my);
			case IntroPanRight:
				phaseTimer += clampedDt;
				var t = Math.min(1.0, phaseTimer / 0.85);
				var smooth = t * t * (3.0 - 2.0 * t);
				renderer.cameraX = LevelRenderer.CAMERA_LAWN_X + (LevelRenderer.CAMERA_PREVIEW_X - LevelRenderer.CAMERA_LAWN_X) * smooth;
				if (t >= 1.0) {
					phase = Choosing;
					chooser.open();
				}
			case Choosing:
				renderer.cameraX = LevelRenderer.CAMERA_PREVIEW_X;
			case IntroPanLeft:
				phaseTimer += clampedDt;
				var t = Math.min(1.0, phaseTimer / 0.75);
				var smooth = t * t * (3.0 - 2.0 * t);
				renderer.cameraX = LevelRenderer.CAMERA_PREVIEW_X + (LevelRenderer.CAMERA_LAWN_X - LevelRenderer.CAMERA_PREVIEW_X) * smooth;
				if (t >= 1.0) {
					renderer.clearPreviewZombies();
					startReadySetBuild();
				}
			case ReadySetBuild:
				renderer.cameraX = LevelRenderer.CAMERA_LAWN_X;
			case Combat:
				renderer.cameraX = LevelRenderer.CAMERA_LAWN_X;
				// Live mouse-Y tracking for Breakout paddle & HeavyWeapon Snipenser rail
				if (!level.paused && !optionsUI.isOpen && !fateChoiceUI.isOpen && runner.minigames != null && runner.minigames.activeKind != null) {
					var mouseWz = renderer.screenToWorldZ(my);
					switch (runner.minigames.activeKind) {
						case Breakout:
							runner.minigames.breakout.setPaddleTargetZ(level, mouseWz);
						case HeavyWeapon:
							runner.minigames.heavyWeapon.setTargetZ(level, mouseWz);
						default:
					}
				}
				if (!level.paused && !optionsUI.isOpen && !fateChoiceUI.isOpen) {
					var mult = fastMode ? 2.0 : 1.0;
					tickAccum += clampedDt * mult;
					var step = 1.0 / LevelEngine.TPS;
					var guard = 0;
					while (tickAccum >= step && guard < 8) {
						level.update();
						tickAccum -= step;
						guard++;
						if (fateChoiceUI.isOpen || level.paused || level.state != Playing) break;
					}
				}
				if (level.state == Playing) {
					var desiredTrack = getCombatBgmTrack();
					if (desiredTrack.length == 0) audio.stopBgm();
					else if (audio.getCurrentTrack() != desiredTrack) audio.playBgm(desiredTrack);
				} else if (level.state == Victory && !outcomeHandled) {
					audio.stopBgm();
					handleStageVictory();
				} else if (level.state == GameOver && !outcomeHandled) {
					audio.stopBgm();
					handleStageGameOver();
				}
		}

		var allowHover = (phase == Combat && !hud.pauseDialogOpen && !optionsUI.isOpen && !fateChoiceUI.isOpen && !stageResultUI.isOpen);
		renderer.update(clampedDt, elapsedSec, selectedSeed, digMode, starshardMode, mx, my, allowHover);
		if (!almanacUI.isOpen) chooser.update(clampedDt, mx, my);
		hud.update(clampedDt, selectedSeed, digMode, starshardMode, fastMode, audio.muted, renderer.lighting.nightMode, mx, my, phase == Choosing || phase == IntroPanRight || phase == PreStageTalk);
	}

	static function main() {
		new Main();
	}
}
