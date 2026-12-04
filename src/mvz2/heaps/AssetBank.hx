package mvz2.heaps;

import h2d.Bitmap;
import h2d.Font;
import h2d.Object;
import h2d.ScaleGrid;
import h2d.Tile;
import h3d.mat.Texture;
import haxe.Json;
import hxd.res.BitmapFont;
import hxd.res.DefaultFont;
import hxd.res.Sound;
import mvz2.data.TalkData.CharVariantDef;
import mvz2.data.TalkData.TalkCharacterDef;
import mvz2.data.TalkData.TalkDatabase;
import mvz2.data.TextWrap;
import mvz2.data.UnityAssetData.AnimClipJson;
import mvz2.data.UnityAssetData.EntityVisualEntry;
import mvz2.data.UnityAssetData.ProgressBarMeta;
import mvz2.data.UnityAssetData.UnityAnimClip;
import mvz2.data.UnityAssetData.UnityAssetDatabase;
import mvz2.vanilla.VanillaIDs;

typedef ProgressBarTiles = {
	id:String,
	width:Int,
	height:Int,
	background:Null<Tile>,
	foreground:Null<Tile>,
	bar:Null<Tile>,
	fromLeft:Bool,
	padLeft:Int,
	padRight:Int,
	padTop:Int,
	padBottom:Int,
	textYOffset:Float
};

/**
 * Loads all real MVZ2 PNG sprites (via exported/sprites.json Unity .meta slices),
 * Chinese BMFont (fonts/mvz2_cn.fnt), TalkDatabase & Character Portraits, Maps & Transitions,
 * 1:1 HUD/Chooser/Banner/ProgressBar/Light textures, Unity .anim/.prefab JSONs, and WAV/OGG audio.
 */
class AssetBank {
	public final unityDb:UnityAssetDatabase = new UnityAssetDatabase();
	public final talkDb:TalkDatabase = new TalkDatabase();
	public var cnFont:Font;

	final charSheetMeta:Map<String, {width:Float, height:Float, slices:Array<{name:String, x:Float, y:Float, w:Float, h:Float, pivotX:Float, pivotY:Float}>}> = new Map();
	final charTileCache:Map<String, Tile> = new Map();
	final spriteTileCache:Map<String, Null<Tile>> = new Map();
	final spriteSliceCache:Map<String, Null<Tile>> = new Map();
	final progressBarCache:Map<String, ProgressBarTiles> = new Map();
	final starshardTileCache:Map<String, Tile> = new Map();
	final starshardRingCache:Map<String, Null<Tile>> = new Map();
	final dynamicSoundCache:Map<String, Null<Sound>> = new Map();

	// Mainline UI: 1:1 Wooden Room MainMenu, Speech Bubbles, Isometric Map Nodes, Chapter Transitions & Notes
	public var uiFormHollow:Tile;
	public var uiMapButton:Tile;
	public var mapNodeBase:Tile;
	public var mapNodeBronze:Array<Tile> = []; // [top, fill, bottom]
	public var mapNodeSilver:Array<Tile> = [];
	public var mapNodeGold:Array<Tile> = [];
	public var uiMapBackBtn:Tile;
	public var uiMapBackBtnHighlight:Tile;
	public var uiGear:Tile;
	public var mapPickupTile:Tile;
	public var talkBubble:Tile;
	public var talkBubbleNoArrow:Tile;
	public var mainmenuRoom:Tile;
	public var mainmenuSubmenuBg:Tile;
	public var mainmenuSprucePlanks:Tile;
	public var mainmenuViewDay:Tile;
	public var mainmenuViewNight:Tile;
	public var mainmenuViewHalloween:Tile;
	public var mainmenuAdventure:Array<Tile> = [];
	public var mainmenuUserManage:Array<Tile> = [];
	public var mainmenuOptions:Array<Tile> = [];
	public var mainmenuHelp:Array<Tile> = [];
	public var mainmenuMoreMenus:Array<Tile> = [];
	public var mainmenuQuit:Array<Tile> = [];
	public var mainmenuBackToMain:Array<Tile> = [];
	public var mainmenuAlmanac:Array<Tile> = [];
	public var mainmenuArchive:Array<Tile> = [];
	public var mainmenuArcade:Array<Tile> = [];
	public var mainmenuMusicRoom:Array<Tile> = [];
	public var mainmenuStore:Array<Tile> = [];
	public var mainmenuStats:Array<Tile> = [];
	public var mainmenuAchievement:Array<Tile> = [];
	public var mainmenuAddons:Array<Tile> = [];
	public var mainmenuCustomize:Array<Tile> = [];
	public var chapterWheel:Tile;
	public var portalSheet:Tile;
	public var conveyorBelt:Tile;
	public var sword:Tile;
	public var chapterWheelDark:Tile;
	public final chapterTitles:Map<String, Tile> = new Map();
	public final mapBackgrounds:Map<String, Tile> = new Map();
	public final noteSprites:Map<String, Tile> = new Map();

	// Level backgrounds
	public var dayBg:Tile;
	public var dayDoor:Tile;
	public var dayHouseCover:Tile;
	public var halloweenBg:Tile;
	public var halloweenCloudyBg:Tile;

	// Main Menu & Logo
	public var uiTitlescreen:Tile;
	public var uiLogo:Tile;

	// Contraptions (exact Unity prefab parts & pivots)
	public var dispenserHead:Tile;
	public var dispenserPillar:Tile;
	public var furnaceFrames:Array<Tile> = [];
	public var obsidianFrames:Array<Tile> = [];
	public var mineTntBody:Tile;
	public var pressurePlate:Tile;
	public var mineDirtFrames:Array<Tile> = [];
	public var smallDispenser:Tile;
	public var moonlightSensorFrames:Array<Tile> = [];
	public var glowstone:Tile;
	public var tnt:Tile;
	public var silvenserHead:Tile;
	public var silvenserPillar:Tile;
	public var soulFurnace:Tile;
	public var punchtonFrames:Array<Tile> = [];
	public var punchtonArm:Tile;
	public var magichestFrames:Array<Tile> = [];
	public var magichestFlash:Tile;

	// Zombie articulated parts (exact zombie.png.meta pivots)
	public var zombieHead:Tile;
	public var zombieArm:Tile;
	public var zombieLeg:Tile;
	public var zombieTorso:Tile;
	public var zombieTorsoDamaged:Tile;

	// Skeleton, Ghost, Mummy, Necromancer & Frankenstein Boss parts
	public var skeletonHead:Tile;
	public var skeletonTorso:Tile;
	public var skeletonTorsoDamaged:Tile;
	public var skeletonLeg:Tile;
	public var skeletonArm:Tile;
	public var bowTexture:Tile;
	public var ghostTail:Tile;
	public var ghostHeadwear:Tile;
	public var mummyFrames:Array<Tile> = [];
	public var necromancerFrames:Array<Tile> = [];
	public var frankensteinFrames:Array<Tile> = [];
	public var frankensteinJumpTrail:Null<Tile> = null;
	public var gunFire:Null<Tile> = null;

	// Armors & Flag
	public var leatherCapFrames:Array<Tile> = [];
	public var ironHelmetFrames:Array<Tile> = [];
	public var flagTile:Tile;
	public var flagFrames:Array<Tile> = [];

	// Carts, Pickups, Projectiles
	public var minecart:Tile;
	public var pumpkinCarriage:Tile;
	public var redstone:Tile;
	public var dreamKey:Null<Tile> = null;
	public var arrow:Tile;
	public var snowball:Tile;
	public var knife:Tile;
	public var soulfireBall:Tile;
	public var bullet:Null<Tile> = null;
	public var missile:Null<Tile> = null;
	public var lightningOrbFrames:Array<Tile> = [];

	// 1:1 FX Sprites, Light Circle & Burn Noise
	public var burnNoiseTex:Texture;
	public var fxLightCircle:Tile;
	public var fxExplosionFrames:Array<Tile> = [];
	public var fxSmokeFrames:Array<Tile> = [];
	public var fxFleshFrames:Array<Tile> = [];
	public var fxEmberFrames:Array<Tile> = [];
	public var fxFireParticle:Null<Tile> = null;
	public var fxPow:Null<Tile> = null;
	public var fxBoom:Null<Tile> = null;
	public var fxMineDebris:Null<Tile> = null;
	public var fxFragment:Null<Tile> = null;
	public var fxFlash:Null<Tile> = null;
	public var fxShineRing:Null<Tile> = null;
	public var fxEvocationStar:Null<Tile> = null;
	public var fxMinerFrames:Array<Tile> = [];
	public var fxShadow:Null<Tile> = null;
	public var fxThunderBolt:Null<Tile> = null;
	public var fxRain:Null<Tile> = null;
	public var fxShortCircuited:Null<Tile> = null;

	// 1:1 Standalone PC HUD, Blueprint Cards, Banners, ProgressBar & Chooser UI
	public final blueprintCards:Map<String, Tile> = new Map();
	public var uiCard:Tile;
	public var uiCardCurtain:Tile;
	public var uiCardRechargeFlash:Tile;
	public var uiForm:Tile;
	public var uiButton:Tile;
	public var uiButtonHighlight:Tile;
	public var uiButtonPressed:Tile;
	public var uiButtonDisabled:Tile;
	public var uiSpeedUp:Tile;
	public var uiSpeedUpActive:Tile;
	public var uiHugeWave:Tile;
	public var uiFinalWave:Tile;
	public var uiLose:Tile;
	public var uiPauseImage:Tile;
	public var uiHeldBubble:Tile;
	public var uiProgressBack:Tile;
	public var uiProgressBar:Tile;
	public var uiProgressBanner:Tile;
	public var uiProgressFlagPole:Tile;
	public var uiProgressIcon:Tile;
	public var uiFrankensteinBarBack:Null<Tile> = null;
	public var uiFrankensteinBarFill:Null<Tile> = null;
	public var uiReadySetBuild:Array<Tile> = [];

	public var pickaxe:Tile;
	public var pickaxeHeld:Tile;
	public var pickaxeSlot:Tile;
	public var starshardSlot:Tile;
	public var starshardPointOn:Tile;   // starshard_point_0 (green dot)
	public var starshardPointOff:Tile;  // starshard_point_1 (dark gray dot)
	public var starshardIcon:Tile;
	public var starshardDefault:Tile;
	public var starshardHalloween:Tile;
	public var energySlot:Tile;
	public var energyGear:Tile;

	// Audio
	public final sounds:Map<String, Sound> = new Map();
	public var musicMainMenu:Null<Sound> = null;
	public var musicChoosing:Null<Sound> = null;
	public var musicDay:Null<Sound> = null;
	public var musicDayHorde:Null<Sound> = null;
	public var musicHalloween:Null<Sound> = null;
	public var musicHalloweenMap:Null<Sound> = null;
	public var musicHalloweenBoss:Null<Sound> = null;
	public var musicUltimateBattle:Null<Sound> = null;
	public var musicMinigame:Null<Sound> = null;
	public var musicDreamMap:Null<Sound> = null;

	public function new() {}

	public function loadAll():Void {
		unityDb.loadAll(readText);
		talkDb.loadAll(readText);

		// Load baked Chinese BMFont (2,359 CJK + ASCII glyphs across all MVZ2 XMLs!)
		try {
			cnFont = hxd.Res.loader.load("fonts/mvz2_cn.fnt").to(hxd.res.BitmapFont).toFont();
		} catch (_:Dynamic) {
			cnFont = DefaultFont.get();
		}

		// Parse exported/characters.json metadata (portrait tiles are loaded lazily on demand!)
		try {
			var rawChars:Dynamic = Json.parse(readText("exported/characters.json"));
			for (key in Reflect.fields(rawChars)) {
				var obj:Dynamic = Reflect.field(rawChars, key);
				var slices:Array<{name:String, x:Float, y:Float, w:Float, h:Float, pivotX:Float, pivotY:Float}> = [];
				if (obj.slices != null) {
					var arr:Array<Dynamic> = obj.slices;
					for (s in arr) {
						slices.push({
							name: Std.string(s.name),
							x: s.x,
							y: s.y,
							w: s.w,
							h: s.h,
							pivotX: s.pivotX,
							pivotY: s.pivotY
						});
					}
				}
				charSheetMeta.set(key, {width: obj.width, height: obj.height, slices: slices});
			}
		} catch (_:Dynamic) {}

		// Mainline UI, 1:1 Wooden Room MainMenu, Speech Bubbles, Isometric Map Nodes, Chapter Transitions & Notes
		uiFormHollow = loadTile("sprites/ui/form_hollow.png");
		uiMapButton = loadTile("sprites/ui/map_button.png");
		// Exact map_button.png.meta slices (219x70, ALL 10 slices have pivot=(0.5, 0.5)!)
		mapNodeBase = uiMapButton.sub(0, 70 - 38 - 32, 48, 32, -24, -16);
		mapNodeBronze = [
			uiMapButton.sub(49, 70 - 48 - 22, 56, 22, -28, -11),
			uiMapButton.sub(49, 70 - 22 - 25, 52, 25, -26, -12.5),
			uiMapButton.sub(49, 70 - 0 - 21, 56, 21, -28, -10.5)
		];
		mapNodeSilver = [
			uiMapButton.sub(106, 70 - 48 - 22, 56, 22, -28, -11),
			uiMapButton.sub(106, 70 - 22 - 25, 52, 25, -26, -12.5),
			uiMapButton.sub(106, 70 - 0 - 21, 56, 21, -28, -10.5)
		];
		mapNodeGold = [
			uiMapButton.sub(163, 70 - 48 - 22, 56, 22, -28, -11),
			uiMapButton.sub(163, 70 - 22 - 25, 52, 25, -26, -12.5),
			uiMapButton.sub(163, 70 - 0 - 21, 56, 21, -28, -10.5)
		];

		talkBubble = loadTile("sprites/talk/speech_bubble.png");
		talkBubble.setCenterRatio(0.5, 0.5);
		talkBubbleNoArrow = loadTile("sprites/talk/speech_bubble_no_arrow.png");
		talkBubbleNoArrow.setCenterRatio(0.5, 0.5);

		mainmenuRoom = loadTile("sprites/mainmenu/mainmenu.png");
		mainmenuRoom.setCenterRatio(0.5, 0.5);
		mainmenuSubmenuBg = loadTile("sprites/mainmenu/submenu_background.png");
		mainmenuSubmenuBg.setCenterRatio(0.5, 0.5);
		mainmenuSprucePlanks = loadTile("sprites/mainmenu/spruce_planks.png");

		var vDef = loadTile("sprites/mainmenu/view_default.png");
		mainmenuViewDay = vDef.sub(0, 0, 446, 89, -223, -44.5);
		mainmenuViewNight = vDef.sub(0, 90, 446, 89, -223, -44.5);
		var vHal = tryLoadTile("sprites/mainmenu/view_halloween.png");
		mainmenuViewHalloween = vHal != null ? vHal.sub(0, 0, 446, 89, -223, -44.5) : mainmenuViewNight;

		// Exact 1:1 Mainmenu.prefab button sprite sheets (all Unity bottom-up y converted to top-down!)
		var advSheet = loadTile("sprites/mainmenu/adventure.png");
		mainmenuAdventure = [
			advSheet.sub(0, 0, 89, 95, -44.5, -47.5),
			advSheet.sub(89, 0, 89, 95, -44.5, -47.5),
			advSheet.sub(178, 0, 89, 95, -44.5, -47.5)
		];
		var umSheet = loadTile("sprites/mainmenu/user_manage.png");
		mainmenuUserManage = [
			umSheet.sub(0, 0, 109, 41, -54.5, -20.5),
			umSheet.sub(0, 42, 109, 41, -54.5, -20.5)
		];
		var optSheet = loadTile("sprites/mainmenu/options.png");
		mainmenuOptions = [
			optSheet.sub(0, 0, 89, 125, -44.5, -62.5),
			optSheet.sub(90, 0, 89, 125, -44.5, -62.5),
			optSheet.sub(180, 0, 89, 125, -44.5, -62.5)
		];
		var helpSheet = loadTile("sprites/mainmenu/help.png");
		mainmenuHelp = [
			helpSheet.sub(0, 0, 89, 125, -44.5, -62.5),
			helpSheet.sub(90, 0, 89, 125, -44.5, -62.5),
			helpSheet.sub(180, 0, 89, 125, -44.5, -62.5)
		];
		var moreSheet = loadTile("sprites/mainmenu/more_menus.png");
		mainmenuMoreMenus = [
			moreSheet.sub(0, 0, 73, 36, -36.5, -18),
			moreSheet.sub(0, 37, 73, 36, -36.5, -18)
		];
		var quitSheet = loadTile("sprites/mainmenu/quit.png");
		mainmenuQuit = [
			quitSheet.sub(0, 0, 262, 169, -131, -84.5),
			quitSheet.sub(0, 170, 262, 169, -131, -84.5),
			quitSheet.sub(0, 340, 262, 168, -131, -84)
		];
		var backSheet = loadTile("sprites/mainmenu/back_to_mainmenu.png");
		mainmenuBackToMain = [
			backSheet.sub(0, 0, 79, 36, -39.5, -18),
			backSheet.sub(0, 37, 79, 36, -39.5, -18)
		];
		var almSheet = loadTile("sprites/mainmenu/almanac.png");
		mainmenuAlmanac = [
			almSheet.sub(0, 0, 358, 318, -179, -159),
			almSheet.sub(359, 0, 358, 318, -179, -159),
			almSheet.sub(718, 0, 358, 318, -179, -159)
		];
		var archSheet = loadTile("sprites/mainmenu/archive.png");
		mainmenuArchive = [
			archSheet.sub(0, 0, 181, 169, -90.5, -84.5),
			archSheet.sub(182, 0, 181, 169, -90.5, -84.5)
		];
		var arcSheet = loadTile("sprites/mainmenu/arcade.png");
		mainmenuArcade = [
			arcSheet.sub(0, 0, 281, 164, -140.5, -82),
			arcSheet.sub(282, 0, 281, 164, -140.5, -82),
			arcSheet.sub(564, 0, 281, 164, -140.5, -82)
		];
		var musSheet = loadTile("sprites/mainmenu/music_room.png");
		mainmenuMusicRoom = [
			musSheet.sub(0, 0, 311, 194, -155.5, -97),
			musSheet.sub(0, 195, 311, 194, -155.5, -97),
			musSheet.sub(0, 390, 311, 194, -155.5, -97)
		];
		var storeSheet = loadTile("sprites/mainmenu/store.png");
		mainmenuStore = [
			storeSheet.sub(0, 0, 358, 277, -179, -138.5),
			storeSheet.sub(359, 0, 358, 277, -179, -138.5),
			storeSheet.sub(718, 0, 358, 277, -179, -138.5)
		];
		var statsSheet = loadTile("sprites/mainmenu/stats.png");
		mainmenuStats = [
			statsSheet.sub(0, 0, 153, 145, -76.5, -72.5),
			statsSheet.sub(154, 0, 153, 145, -76.5, -72.5)
		];
		var achSheet = loadTile("sprites/mainmenu/achievement.png");
		mainmenuAchievement = [
			achSheet.sub(0, 0, 186, 145, -93, -72.5),
			achSheet.sub(187, 0, 186, 145, -93, -72.5)
		];
		var addSheet = loadTile("sprites/mainmenu/addons.png");
		mainmenuAddons = [
			addSheet.sub(0, 0, 152, 145, -76, -72.5),
			addSheet.sub(153, 0, 152, 145, -76, -72.5)
		];
		var custSheet = loadTile("sprites/mainmenu/customize.png");
		mainmenuCustomize = [
			custSheet.sub(0, 0, 136, 145, -68, -72.5),
			custSheet.sub(137, 0, 136, 145, -68, -72.5)
		];

		uiMapBackBtn = loadTile("sprites/ui/map_back_button.png");
		uiMapBackBtnHighlight = loadTile("sprites/ui/map_back_button_highlighted.png");
		uiGear = loadTile("sprites/ui/gear.png");
		uiGear.setCenterRatio(0.5, 0.5);
		mapPickupTile = loadTile("sprites/entity/map_pickup.png");
		mapPickupTile.setCenterRatio(0.5, 0.5);

		chapterWheel = loadTile("sprites/chapter_transition/chapter_wheel.png");
		portalSheet = loadTile("sprites/ui/portal.png");
		conveyorBelt = loadTile("sprites/ui/conveyor_belt_part.png");
		sword = loadTile("sprites/ui/sword.png");
		chapterWheel.setCenterRatio(0.5, 0.5);
		chapterWheelDark = loadTile("sprites/chapter_transition/chapter_wheel_dark.png");
		chapterWheelDark.setCenterRatio(0.5, 0.5);

		for (ch in ["halloween", "dream", "castle", "mausoleum", "ship", "palace", "mountain"]) {
			var t = tryLoadTile('sprites/chapter_transition/title_$ch.png');
			if (t != null) {
				t.setCenterRatio(0.5, 0.5);
				chapterTitles.set(ch, t);
			}
		}
		for (mp in ["gensokyo", "halloween", "dream", "castle", "mausoleum", "palace", "mountain"]) {
			var t = tryLoadTile('sprites/map/$mp.png');
			if (t != null) mapBackgrounds.set(mp, t);
		}
		for (nt in ["prologue", "halloween", "background_day", "background_halloween"]) {
			var t = tryLoadTile('sprites/note/$nt.png');
			if (t != null) noteSprites.set(nt, t);
		}

		// Level sprites & Main Menu
		dayBg = loadTile("sprites/level/day.png");
		dayDoor = loadTile("sprites/level/day_door.png");
		dayHouseCover = loadTile("sprites/level/day_house_cover.png");
		halloweenBg = loadTile("sprites/level/halloween.png");
		var hc = tryLoadTile("sprites/level/halloween_cloudy.png");
		halloweenCloudyBg = hc != null ? hc : halloweenBg;
		uiTitlescreen = loadTile("sprites/ui/titlescreen.png");
		uiLogo = loadTile("sprites/ui/logo.png");
		uiLogo.setCenterRatio(0.5, 0.5);

		// Load exported 1:1 Unity Frankenstein Boss AnimationClips into unityDb.anims
		var bossAnims = [
			"frankenstein_stand", "frankenstein_awake", "frankenstein_laugh",
			"frankenstein_standup", "frankenstein_jump", "frankenstein_land",
			"frankenstein_punch", "frankenstein_punched", "frankenstein_after_punch",
			"frankenstein_shock", "frankenstein_shoot", "frankenstein_fire",
			"frankenstein_missile_fired", "frankenstein_faint",
			"frankenstein_die_stand", "frankenstein_die_head_drop",
			"frankenstein_eyelight_stable", "frankenstein_eyelight_unstable"
		];
		for (animName in bossAnims) {
			try {
				var rawAnim:AnimClipJson = Json.parse(readText('exported/anims/$animName.json'));
				unityDb.anims.set(animName, new UnityAnimClip(rawAnim));
			} catch (_:Dynamic) {}
		}

		// Dispenser
		var dispFrames = loadSlicedFrames("entity/dispenser.png");
		dispenserHead = dispFrames[0];
		dispenserPillar = dispFrames.length > 1 ? dispFrames[1] : dispFrames[0];

		// Furnace ([0]=off, [1..3]=lit loop)
		furnaceFrames = loadSlicedFrames("entity/furnace.png");
		for (f in furnaceFrames) {
			f.dx = -32;
			f.dy = -56;
		}

		// Obsidian
		obsidianFrames = loadSlicedFrames("entity/obsidian.png");
		for (o in obsidianFrames) {
			o.dx = -32;
			o.dy = -56;
		}

		// Mine TNT
		mineTntBody = loadTile("sprites/entity/mine_tnt_body.png");
		mineTntBody.setCenterRatio(0.5, 0.5);
		pressurePlate = loadTile("sprites/entity/pressure_plate.png");
		pressurePlate.setCenterRatio(0.5, 0.5);
		mineDirtFrames = loadSlicedFrames("entity/mine_dirt.png");

		// Halloween Contraptions
		smallDispenser = loadTile("sprites/entity/small_dispenser.png");
		smallDispenser.dx = -20;
		smallDispenser.dy = -34;

		moonlightSensorFrames = loadSlicedFrames("entity/moonlight_sensor.png");
		for (m in moonlightSensorFrames) {
			m.dx = -25;
			m.dy = -31;
		}

		glowstone = loadTile("sprites/entity/glowstone.png");
		glowstone.dx = -32;
		glowstone.dy = -56;

		tnt = loadTile("sprites/entity/tnt.png");
		tnt.dx = -32;
		tnt.dy = -56;

		var silvFrames = loadSlicedFrames("entity/silvenser.png");
		silvenserHead = silvFrames[0];
		silvenserPillar = silvFrames.length > 1 ? silvFrames[1] : silvFrames[0];

		soulFurnace = loadTile("sprites/entity/soul_furnace.png");
		soulFurnace.dx = -32;
		soulFurnace.dy = -56;

		punchtonFrames = loadSlicedFrames("entity/punchton.png");
		punchtonArm = loadTile("sprites/entity/punchton_arm.png");
		punchtonArm.flipX();
		punchtonArm.setCenterRatio(0.0, 0.0);

		magichestFrames = loadSlicedFrames("entity/magichest.png");
		magichestFlash = loadSlicedFrames("entity/magichest_flash.png")[0];

		mummyFrames = loadSlicedFrames("entity/mummy.png");
		necromancerFrames = loadSlicedFrames("entity/necromancer.png");
		frankensteinFrames = loadSlicedFrames("entity/frankenstein.png");
		frankensteinJumpTrail = loadCenteredFx("sprites/entity/frankenstein_jump_trail.png");
		gunFire = tryLoadTile("sprites/entity/gun_fire.png");
		if (gunFire != null) gunFire.setCenterRatio(1.0, 0.5);

		knife = loadTile("sprites/entity/knife.png");
		knife.setCenterRatio(0.5, 0.5);
		soulfireBall = loadTile("sprites/entity/soulfire_ball.png");
		soulfireBall.setCenterRatio(0.5, 0.5);
		bullet = loadCenteredFx("sprites/entity/bullet.png");
		missile = loadCenteredFx("sprites/entity/missile.png");
		dreamKey = loadCenteredFx("sprites/entity/dream_key.png");
		lightningOrbFrames = loadSlicedFrames("entity/lightning_orb.png");
		for (lo in lightningOrbFrames) lo.setCenterRatio(0.5, 0.5);

		// Zombie articulated parts (exact Unity pivots)
		var zFrames = loadSlicedFrames("entity/zombie.png");
		zombieHead = zFrames[0];
		zombieArm = zFrames[1];
		zombieLeg = zFrames[2];
		zombieTorso = zFrames[3];
		zombieTorsoDamaged = zFrames.length > 4 ? zFrames[4] : zFrames[3];

		// Skeleton & Ghost articulated parts (exact skeleton.png.meta pivots)
		var skFrames = loadSlicedFrames("entity/skeleton.png");
		skeletonHead = skFrames[0];
		skeletonTorso = skFrames.length > 1 ? skFrames[1] : skFrames[0];
		skeletonTorsoDamaged = skFrames.length > 2 ? skFrames[2] : skeletonTorso;
		skeletonLeg = skFrames.length > 3 ? skFrames[3] : zombieLeg;
		skeletonArm = skFrames.length > 4 ? skFrames[4] : zombieArm;
		bowTexture = loadTile("sprites/entity/bow_texture.png");
		bowTexture.setCenterRatio(0.5, 0.5);

		ghostTail = loadTile("sprites/entity/ghost_tail.png");
		ghostTail.setCenterRatio(0.5, 0.5);
		ghostHeadwear = loadTile("sprites/entity/ghost_headwear.png");
		ghostHeadwear.setCenterRatio(0.5, 0.5);

		// Armors & Flag: reverse slices so [0]=intact (384px), [1]=cracked (353px), [2]=heavily damaged (299px)!
		leatherCapFrames = loadSlicedFrames("entity/leather_cap.png");
		leatherCapFrames.reverse();
		ironHelmetFrames = loadSlicedFrames("entity/iron_helmet.png");
		ironHelmetFrames.reverse();
		// Exact flag.png.meta 2-frame waving animation slices (21x32 each — never render both frames together!)
		var flagSheet = loadTile("sprites/entity/flag.png");
		var f0 = flagSheet.sub(0, 0, 21, 32);
		f0.setCenterRatio(0.5, 0.92);
		var f1 = flagSheet.sub(22, 0, 21, 32);
		f1.setCenterRatio(0.5, 0.92);
		flagFrames = [f0, f1];
		flagTile = f0;

		// Carts, Redstone, Projectiles
		minecart = loadTile("sprites/entity/minecart.png");
		minecart.setCenterRatio(0.5, 0.85);
		pumpkinCarriage = loadTile("sprites/entity/pumpkin_carriage.png");
		pumpkinCarriage.setCenterRatio(0.5, 0.85);
		redstone = loadTile("sprites/entity/redstone.png");
		redstone.setCenterRatio(0.5, 0.5);
		arrow = loadTile("sprites/entity/arrow.png");
		arrow.setCenterRatio(0.5, 0.5);
		snowball = loadTile("sprites/entity/snowball.png");
		snowball.setCenterRatio(0.5, 0.5);

		// 1:1 FX & Light Circle
		burnNoiseTex = hxd.Res.loader.load("sprites/fx/burn_noise.png").toTexture();
		burnNoiseTex.wrap = Repeat;
		burnNoiseTex.filter = Linear;

		fxLightCircle = loadTile("sprites/fx/light_circle.png");
		fxLightCircle.setCenterRatio(0.5, 0.5);

		fxExplosionFrames = loadSlicedFrames("fx/explosion.png");
		fxSmokeFrames = loadSlicedFrames("fx/filled_smoke.png");
		fxFleshFrames = loadSlicedFrames("fx/flesh_part.png");
		fxEmberFrames = loadSlicedFrames("fx/ember.png");

		fxFireParticle = loadCenteredFx("sprites/fx/fire_particle.png");
		fxPow = loadCenteredFx("sprites/fx/pow.png");
		fxBoom = loadCenteredFx("sprites/fx/boom.png");
		fxMineDebris = loadCenteredFx("sprites/fx/mine_debris.png");
		fxFragment = loadCenteredFx("sprites/fx/fragment.png");
		fxFlash = loadCenteredFx("sprites/fx/flash.png");
		fxShineRing = loadCenteredFx("sprites/fx/shine_ring.png");
		fxEvocationStar = loadCenteredFx("sprites/fx/evocation_star.png");
		fxMinerFrames = loadSlicedFrames("fx/miner.png");
		fxShadow = loadCenteredFx("sprites/fx/shadow.png");
		fxThunderBolt = tryLoadTile("sprites/fx/thunder_bolt.png");
		if (fxThunderBolt != null) {
			fxThunderBolt.dx = -30;
			fxThunderBolt.dy = -437;
		}
		fxRain = loadCenteredFx("sprites/fx/rain.png");
		fxShortCircuited = loadCenteredFx("sprites/fx/short_circuited.png");

		// 1:1 Standalone PC HUD & Chooser Sprites
		blueprintCards.set(VanillaIDs.DISPENSER, loadTile("sprites/blueprints/dispenser.png"));
		blueprintCards.set(VanillaIDs.FURNACE, loadTile("sprites/blueprints/furnace.png"));
		blueprintCards.set(VanillaIDs.OBSIDIAN, loadTile("sprites/blueprints/obsidian.png"));
		blueprintCards.set(VanillaIDs.MINE_TNT, loadTile("sprites/blueprints/mine_tnt.png"));

		uiCard = loadTile("sprites/ui/card.png");
		uiCardCurtain = loadTile("sprites/ui/card_curtain.png");
		uiCardRechargeFlash = loadTile("sprites/ui/card_recharge_flash.png");
		uiForm = loadTile("sprites/ui/form.png");
		uiButton = loadTile("sprites/ui/button.png");
		uiButtonHighlight = loadTile("sprites/ui/button_highlighted.png");
		uiButtonPressed = loadTile("sprites/ui/button_pressed.png");
		uiButtonDisabled = loadTile("sprites/ui/button_disabled.png");
		uiSpeedUp = loadTile("sprites/ui/speed_up.png");
		uiSpeedUp.setCenterRatio(0.5, 0.5);
		uiSpeedUpActive = loadTile("sprites/ui/speed_up_active.png");
		uiSpeedUpActive.setCenterRatio(0.5, 0.5);

		uiHugeWave = loadTile("sprites/ui/huge_wave.png");
		uiHugeWave.setCenterRatio(0.5, 0.5);
		uiFinalWave = loadTile("sprites/ui/final_wave.png");
		uiFinalWave.setCenterRatio(0.5, 0.5);
		uiLose = loadTile("sprites/ui/lose.png");
		uiLose.setCenterRatio(0.5, 0.5);
		uiPauseImage = loadTile("sprites/ui/pause_image_0.png");
		uiPauseImage.setCenterRatio(0.5, 0.5);
		uiHeldBubble = loadTile("sprites/ui/held_target_bubble.png");
		uiHeldBubble.setCenterRatio(0.5, 0.5);

		uiProgressBack = loadTile("sprites/ui/level_progress_back.png");
		uiProgressBar = loadTile("sprites/ui/level_progress_bar.png");
		uiProgressBanner = loadTile("sprites/ui/level_progress_banner.png");
		uiProgressBanner.setCenterRatio(0.5, 1.0);
		uiProgressFlagPole = loadTile("sprites/ui/level_progress_flag_pole.png");
		uiProgressIcon = loadTile("sprites/ui/level_progress_icon.png");
		uiProgressIcon.setCenterRatio(0.5, 0.5);
		uiFrankensteinBarBack = tryLoadTile("sprites/ui/frankenstein_progress_back.png");
		uiFrankensteinBarFill = tryLoadTile("sprites/ui/frankenstein_progress_bar.png");
		uiReadySetBuild = loadSlicedFrames("ui/ready_set_build.png");

		pickaxe = loadTile("sprites/ui/pickaxe.png");
		pickaxe.setCenterRatio(0.5, 0.5);
		pickaxeHeld = pickaxe.clone();
		// Exact pickaxe.png.meta pivot (0.234375, 0.765625 in Unity Y-up -> blade tip right at mouse pointer!)
		pickaxeHeld.dx = -pickaxeHeld.width * 0.234375;
		pickaxeHeld.dy = -pickaxeHeld.height * (1.0 - 0.765625);
		pickaxeSlot = loadTile("sprites/ui/pickaxe_slot.png");
		starshardSlot = loadTile("sprites/ui/starshard_slot.png");
		var spFrames = loadSlicedFrames("ui/starshard_point.png");
		starshardPointOn = spFrames[0];
		starshardPointOff = spFrames.length > 1 ? spFrames[1] : spFrames[0];
		starshardIcon = loadTile("sprites/ui/starshard_icon.png");
		starshardIcon.setCenterRatio(0.5, 0.5);
		starshardDefault = loadTile("sprites/ui/starshard_default.png");
		starshardDefault.setCenterRatio(0.5, 0.5);
		starshardHalloween = loadTile("sprites/ui/starshard_halloween.png");
		starshardHalloween.setCenterRatio(0.5, 0.5);
		energySlot = loadTile("sprites/ui/energy_slot.png");
		energyGear = loadTile("sprites/ui/energy_gear.png");
		energyGear.setCenterRatio(0.5, 0.5);

		// Audio (BGM + full MVZ2 Shell hit, death, & Talk/Villager voice SFX)
		musicMainMenu = tryLoadSound("audio/music/mainmenu.ogg");
		musicChoosing = tryLoadSound("audio/music/choosing.ogg");
		musicDay = tryLoadSound("audio/music/day.wav");
		musicDayHorde = tryLoadSound("audio/music/day_horde.wav");
		musicHalloween = tryLoadSound("audio/music/halloween.ogg");
		musicHalloweenMap = tryLoadSound("audio/music/halloween_map.ogg");
		musicHalloweenBoss = tryLoadSound("audio/music/halloween_boss.ogg");
		musicUltimateBattle = tryLoadSound("audio/music/ultimate_battle.wav");
		musicMinigame = tryLoadSound("audio/music/minigame.mp3");
		musicDreamMap = tryLoadSound("audio/music/dream_map.ogg");

		var sfxWav = [
			"bow", "points", "pick", "pickaxe", "minecart", "mine_explode",
			"huge_wave", "final_wave", "siren", "win_music", "lose_music", "scream",
			"splat1", "splat2", "splat3",
			"hit1", "hit2", "hit3",
			"bone_hit1", "bone_hit2", "bone_hit3",
			"leather_hit1", "leather_hit2",
			"shield_hit1", "shield_hit2",
			"stone1", "stone2", "stone3",
			"grass1", "grass2", "grass3",
			"wood1", "wood2", "wood3", "wood4",
			"glass_break1",
			"zombie_cry1", "zombie_death", "skeleton_death", "ghost_death",
			"explosion1", "buzzer", "tap", "throw", "glowstone", "screw", "sparkle",
			"piston_out", "piston_in", "fire", "slice1", "slice2", "magical", "mummy_death",
			"frankenstein_laugh", "frankenstein_steel_laugh", "thunder1", "thunder2", "thunder3",
			"zap1", "zap2", "zap3", "zap4", "shock",
			"smash", "power_on", "power_off", "electric_spark", "bloody",
			"gun_shot", "missile", "thump", "anvil", "tesla_power", "tesla_attack",
			"shell_case_drop", "final_item",
			"dirt_rise", "starshard_use", "starshard_appear", "potion", "star", "fuse",
			"ready_set_build", "pause", "paper",
			"chime", "talk", "travel",
			"villager_crazy", "villager_short1", "villager_short2", "villager_short3",
			"villager_long1", "villager_long2", "villager_long3",
			"villager_extra_long1", "villager_extra_long2", "villager_extra_long3",
			"villager_scream1", "villager_scream2"
		];
		for (name in sfxWav) {
			var snd = tryLoadSound('audio/sfx/$name.wav');
			if (snd != null) sounds.set(name, snd);
		}
		var sfxOgg = ["cloth1", "cloth2", "cloth3", "cloth4", "villager_idle1", "villager_idle2", "villager_idle3", "chest_open", "chest_close", "chapter_transition", "spring", "swing", "gun_reload", "rain"];
		for (name in sfxOgg) {
			var snd = tryLoadSound('audio/sfx/$name.ogg');
			if (snd != null) sounds.set(name, snd);
		}
	}

	/**
	 * Builds an exact 1:1 assembled contraption preview matching what is placed on the lawn
	 * (Dispenser = Pillar + Head; MineTNT = half-buried TNT + PressurePlate + MineDirt; etc.).
	 * Used identically by Top HUD Cards, Blueprint Chooser, Held Cursor, and Lawn Ghost!
	 */
	public function buildContraptionPreview(id:String, parent:h2d.Object, targetSize:Float = 38.0):h2d.Object {
		var container = new h2d.Object(parent);

		if (id == VanillaIDs.DISPENSER || id == VanillaIDs.SILVENSER) {
			// Exact dispenser/silvenser.prefab assembly: Pillar (+15) + Head (-10)
			var s = targetSize / 62.0;
			var sub = new h2d.Object(container);
			sub.setScale(s);
			var p = new h2d.Bitmap(id == VanillaIDs.SILVENSER ? silvenserPillar : dispenserPillar, sub);
			p.y = 14;
			var h = new h2d.Bitmap(id == VanillaIDs.SILVENSER ? silvenserHead : dispenserHead, sub);
			h.y = -11;
		} else if (id == VanillaIDs.MINE_TNT) {
			// Exact armed mine_tnt.prefab assembly using sub-cropped upper half of TNT (no h2d.Mask scissor glitches!)
			var s = targetSize / 56.0;
			var sub = new h2d.Object(container);
			sub.setScale(s);
			sub.y = 14;

			var halfH = mineTntBody.height * 0.52;
			var topHalf = mineTntBody.sub(0, 0, mineTntBody.width, halfH, -mineTntBody.width * 0.5, -halfH);
			var body = new h2d.Bitmap(topHalf, sub);
			body.setScale(0.76);
			body.y = 1;

			var plate = new h2d.Bitmap(pressurePlate, sub);
			plate.y = -halfH * 0.76 + 1;
			plate.setScale(0.76);

			if (mineDirtFrames.length > 0) {
				var dirt = new h2d.Bitmap(mineDirtFrames[mineDirtFrames.length - 1], sub);
				dirt.y = 2;
				dirt.setScale(1.05);
			}
		} else if (id == VanillaIDs.PUNCHTON || id == VanillaIDs.MAGICHEST) {
			var parts = new Object(container);
			if (id == VanillaIDs.PUNCHTON) buildPunchton(parts) else buildMagichest(parts);
			var bounds = parts.getBounds(container);
			var scale = targetSize / Math.max(bounds.width, bounds.height);
			parts.setScale(scale);
			parts.setPosition(-(bounds.x + bounds.width * 0.5) * scale, -(bounds.y + bounds.height * 0.5) * scale);
		} else {
			var iconTile = getContraptionIcon(id);
			var bm = new h2d.Bitmap(iconTile, container);
			var maxDim = Math.max(1.0, Math.max(iconTile.width, iconTile.height));
			var scaleFactor = (id == VanillaIDs.SMALL_DISPENSER) ? 0.78 : 1.0;
			bm.setScale((targetSize / maxDim) * scaleFactor);
		}
		return container;
	}

	public function buildPunchton(parent:Object):{body:Bitmap, rod:ScaleGrid, cover:Bitmap, hand:Bitmap} {
		var body = new Bitmap(punchtonFrames[0], parent);
		body.x = -5;
		var rod = new ScaleGrid(punchtonArm, 0, 0, parent);
		rod.tileCenter = true;
		rod.setPosition(9, -punchtonArm.height * 0.5);
		rod.width = 0;
		rod.visible = false;
		var cover = new Bitmap(punchtonFrames[2], parent);
		cover.x = -8;
		var hand = new Bitmap(punchtonFrames[1], parent);
		hand.x = 16;
		return {body: body, rod: rod, cover: cover, hand: hand};
	}

	public function buildMagichest(parent:Object):{bottom:Bitmap, cover:Bitmap, lid:Bitmap} {
		var bottom = new Bitmap(magichestFrames[0], parent);
		var cover = new Bitmap(magichestFrames[1], parent);
		var lid = new Bitmap(magichestFrames[2], parent);
		return {bottom: bottom, cover: cover, lid: lid};
	}

	/** Returns the area-authentic Starshard sprite across ALL 8 MVZ2 areas (Day, Halloween, Dream, Castle, Mausoleum, Ship, Palace, Mountain). */
	public function getStarshardTile(areaId:String):Tile {
		var style = resolveStarshardStyle(areaId);
		if (style == "halloween") return starshardHalloween;
		if (style == "default") return starshardDefault;
		var cached = starshardTileCache.get(style);
		if (cached != null) return cached;
		var loaded = tryLoadTile('sprites/starshards/$style.png');
		if (loaded != null) {
			loaded = loaded.clone();
			loaded.setCenterRatio(0.5, 0.5);
			starshardTileCache.set(style, loaded);
			return loaded;
		}
		return starshardDefault;
	}

	/** Returns the area-authentic Starshard pickup ring sprite (`sprites/starshard_rings/<style>.png`). */
	public function getStarshardRingTile(areaId:String):Null<Tile> {
		var style = resolveStarshardStyle(areaId);
		if (starshardRingCache.exists(style)) return starshardRingCache.get(style);
		var loaded = tryLoadTile('sprites/starshard_rings/$style.png');
		if (loaded != null) {
			loaded = loaded.clone();
			loaded.setCenterRatio(0.5, 0.5);
		}
		starshardRingCache.set(style, loaded);
		return loaded;
	}

	/** Lazy-cached sprite loader for any path relative to `res/sprites/` (also accepts `sprites/...` or `mvz2:...`). */
	public function getSpriteTile(relPath:String):Null<Tile> {
		if (relPath == null || relPath.length == 0) return null;
		var norm = normalizeSpriteKey(relPath);
		if (spriteTileCache.exists(norm)) return spriteTileCache.get(norm);
		var loaded = tryLoadTile('sprites/$norm');
		spriteTileCache.set(norm, loaded);
		return loaded;
	}

	/**
	 * Lazy-cached Unity sprite slice loader backed by `sprites.json` + `sprites_extra.json`.
	 * Returns a pivoted `Tile` matching Unity's `.png.meta` slice rect & pivot (`sliceIdx < 0` returns full centered/pivoted sprite).
	 */
	public function getSpriteSlice(sheetPath:String, sliceIdx:Int):Null<Tile> {
		if (sheetPath == null || sheetPath.length == 0) return null;
		var norm = normalizeSpriteKey(sheetPath);
		var cacheKey = '$norm#$sliceIdx';
		if (spriteSliceCache.exists(cacheKey)) return spriteSliceCache.get(cacheKey);

		var base = getSpriteTile(norm);
		if (base == null) {
			spriteSliceCache.set(cacheKey, null);
			return null;
		}

		var sheet = unityDb.getSpriteSheet(norm);
		var out:Tile;
		if (sliceIdx >= 0 && sheet != null && sheet.slices != null && sliceIdx < sheet.slices.length) {
			var s = sheet.slices[sliceIdx];
			var dx = -s.w * s.pivotX;
			var dy = -s.h * s.pivotY;
			out = base.sub(s.x, s.y, s.w, s.h, dx, dy);
		} else if (sliceIdx < 0 && sheet != null && sheet.slices != null && sheet.slices.length == 1) {
			var s0 = sheet.slices[0];
			out = base.clone();
			out.dx = -out.width * s0.pivotX;
			out.dy = -out.height * s0.pivotY;
		} else if (sliceIdx >= 0 && sheet != null && sheet.slices != null && sheet.slices.length > 0) {
			var clamped = sliceIdx < 0 ? 0 : (sheet.slices.length - 1);
			var sc = sheet.slices[clamped];
			out = base.sub(sc.x, sc.y, sc.w, sc.h, -sc.w * sc.pivotX, -sc.h * sc.pivotY);
		} else {
			out = base.clone();
			out.setCenterRatio(0.5, 0.5);
		}

		spriteSliceCache.set(cacheKey, out);
		return out;
	}

	/** Returns parsed `entity_visuals.json` visual definition for any of the 411 entities, armors, or model variants. */
	public inline function getEntityVisual(entityId:String):Null<EntityVisualEntry> {
		return unityDb.getEntityVisual(entityId);
	}

	/** Returns parsed `UnityAnimClip` from `boss_anims.json` (Ch2-Ch7 bosses) or Wave 1 `anims` (`frankenstein_*`). */
	public inline function getBossAnimClip(bossId:String, clipName:String):Null<UnityAnimClip> {
		return unityDb.getBossAnim(bossId, clipName);
	}

	/**
	 * Returns lazy-cached Boss / Level ProgressBar tiles and exact `metas/progressbars.xml` geometry
	 * for all 8 Boss bar themes (`frankenstein`, `nightmare`, `seija`, `wither`, `the_giant`, `red_dragon`,
	 * `locked_chest`, `kraken`) or standard level bar (`default`).
	 */
	public function getProgressBarTiles(themeId:String):ProgressBarTiles {
		var key = normalizeProgressTheme(themeId);
		var cached = progressBarCache.get(key);
		if (cached != null) return cached;

		var meta:Null<ProgressBarMeta> = unityDb.getProgressBarMeta(key);
		var res:ProgressBarTiles;
		if (meta != null) {
			var bg = meta.background.length > 0 ? getSpriteTile(meta.background) : null;
			var fg = meta.foreground != null && meta.foreground.length > 0 ? getSpriteTile(meta.foreground) : null;
			var fill = meta.bar.length > 0 ? getSpriteTile(meta.bar) : null;
			if (key == "frankenstein") {
				if (bg == null) bg = uiFrankensteinBarBack;
				if (fill == null) fill = uiFrankensteinBarFill;
			}
			res = {
				id: meta.id,
				width: meta.width,
				height: meta.height,
				background: bg != null ? bg : uiProgressBack,
				foreground: fg,
				bar: fill != null ? fill : uiProgressBar,
				fromLeft: meta.fromLeft,
				padLeft: meta.padLeft,
				padRight: meta.padRight,
				padTop: meta.padTop,
				padBottom: meta.padBottom,
				textYOffset: meta.textYOffset
			};
		} else if (key == "frankenstein") {
			res = {
				id: "frankenstein",
				width: 124,
				height: 24,
				background: uiFrankensteinBarBack != null ? uiFrankensteinBarBack : uiProgressBack,
				foreground: null,
				bar: uiFrankensteinBarFill != null ? uiFrankensteinBarFill : uiProgressBar,
				fromLeft: true,
				padLeft: 7,
				padRight: 7,
				padTop: 8,
				padBottom: 8,
				textYOffset: 0.0
			};
		} else {
			res = {
				id: "default",
				width: Std.int(uiProgressBack.width),
				height: Std.int(uiProgressBack.height),
				background: uiProgressBack,
				foreground: null,
				bar: uiProgressBar,
				fromLeft: false,
				padLeft: 6,
				padRight: 6,
				padTop: 6,
				padBottom: 6,
				textYOffset: 0.0
			};
		}
		progressBarCache.set(key, res);
		return res;
	}

	/** Lazy-cached sound loader for dynamic BGM (`audio/music/*`) and SFX (`audio/sfx/*`) resolution. */
	public function loadSoundOnDemand(relPath:String):Null<Sound> {
		if (relPath == null || relPath.length == 0) return null;
		if (dynamicSoundCache.exists(relPath)) return dynamicSoundCache.get(relPath);
		var snd = tryLoadSound(relPath);
		dynamicSoundCache.set(relPath, snd);
		return snd;
	}

	static function normalizeSpriteKey(raw:String):String {
		var s = raw;
		if (StringTools.startsWith(s, "mvz2:")) s = s.substr(5);
		if (StringTools.startsWith(s, "sprites/")) s = s.substr(8);
		if (!StringTools.endsWith(s, ".png") && !StringTools.endsWith(s, ".jpg") && !StringTools.endsWith(s, ".jpeg")) {
			s += ".png";
		}
		return s;
	}

	static function resolveStarshardStyle(areaId:String):String {
		if (areaId == null || areaId.length == 0) return "default";
		var s = areaId.indexOf(":") >= 0 ? areaId.substr(areaId.indexOf(":") + 1) : areaId;
		return switch (s.toLowerCase()) {
			case "halloween": "halloween";
			case "dream", "nightmare": "dream";
			case "castle": "castle";
			case "mausoleum", "mausoleum_minigame": "mausoleum";
			case "ship": "ship";
			case "palace": "palace";
			case "mountain": "mountain";
			default: "default";
		};
	}

	static function normalizeProgressTheme(themeId:String):String {
		if (themeId == null || themeId.length == 0) return "default";
		var s = themeId.indexOf(":") >= 0 ? themeId.substr(themeId.indexOf(":") + 1) : themeId;
		return switch (s.toLowerCase()) {
			case "nightmareaper", "nightmare": "nightmare";
			case "frankenstein", "frankenstein_boss": "frankenstein";
			case "seija": "seija";
			case "wither": "wither";
			case "the_giant", "giant": "the_giant";
			case "red_dragon", "dragon": "red_dragon";
			case "locked_chest", "chest": "locked_chest";
			case "kraken": "kraken";
			default: s.toLowerCase();
		};
	}

	/** Returns a crisp centered single-tile icon (used for particle fragments & single-sprite contraptions) */
	public function getContraptionIcon(id:String):Tile {
		var t:Tile = switch (id) {
			case VanillaIDs.DISPENSER: dispenserHead.clone();
			case VanillaIDs.FURNACE: (furnaceFrames.length > 1 ? furnaceFrames[1] : furnaceFrames[0]).clone();
			case VanillaIDs.OBSIDIAN: obsidianFrames[0].clone();
			case VanillaIDs.MINE_TNT: mineTntBody.clone();
			case VanillaIDs.SMALL_DISPENSER: smallDispenser.clone();
			case VanillaIDs.MOONLIGHT_SENSOR: moonlightSensorFrames[0].clone();
			case VanillaIDs.GLOWSTONE: glowstone.clone();
			case VanillaIDs.PUNCHTON: punchtonFrames[0].clone();
			case VanillaIDs.TNT: tnt.clone();
			case VanillaIDs.SOUL_FURNACE: soulFurnace.clone();
			case VanillaIDs.SILVENSER: silvenserHead.clone();
			case VanillaIDs.MAGICHEST: magichestFrames[0].clone();
			default: dispenserHead.clone();
		};
		t.setCenterRatio(0.5, 0.5);
		return t;
	}

	function loadSlicedFrames(manifestKey:String):Array<Tile> {
		var out:Array<Tile> = [];
		var base = loadTile("sprites/" + manifestKey);
		var info = unityDb.getSpriteSheet(manifestKey);
		if (info != null && info.slices != null && info.slices.length > 0) {
			for (s in info.slices) {
				var dx = -s.w * s.pivotX;
				var dy = -s.h * s.pivotY;
				out.push(base.sub(s.x, s.y, s.w, s.h, dx, dy));
			}
		} else {
			base.setCenterRatio(0.5, 0.5);
			out.push(base);
		}
		return out;
	}

	function loadCenteredFx(path:String):Null<Tile> {
		try {
			var t = loadTile(path);
			t.setCenterRatio(0.5, 0.5);
			return t;
		} catch (_:Dynamic) {
			return null;
		}
	}

	/** Wraps Chinese/ASCII text accurately to maxWidthPx using cnFont glyph advances (prevents box overflow!). */
	public function wrapCnText(text:String, maxWidthPx:Float, scale:Float = 1.0):String {
		var fallbackAdv = cnFont.size * 0.65 * scale;
		return TextWrap.wrap(text, maxWidthPx, code -> {
			var c = cnFont.getChar(code);
			return (c != null && c.width > 0) ? (c.width * scale) : fallbackAdv;
		});
	}

	/**
	 * Lazily builds a layered 1:1 MVZ2 TalkCharacter portrait from talkcharacters.xml + exported/characters.json!
	 * Matches Unity TalkCharacter.prefab + TalkCharacterController.cs exact sizing & top-down pivotY!
	 */
	public function buildCharacterPortrait(charDef:TalkCharacterDef, variantId:String, parent:h2d.Object, ?overrideHeight:Float):h2d.Object {
		var container = new h2d.Object(parent);
		var v:Null<CharVariantDef> = charDef.variants.get(variantId);
		if (v == null) v = charDef.variants.get("mvz2:normal");
		if (v == null || v.layers.length == 0) return container;

		var scale:Float;
		if (overrideHeight != null && overrideHeight > 0) {
			scale = overrideHeight / Math.max(1.0, v.height);
		} else {
			// Exact Unity TalkCharacter.prefab width formula on 600-tall canvas: 250 + extendLeft + extendRight!
			var boxW = 250.0 + v.extendLeft + v.extendRight;
			scale = boxW / Math.max(1.0, v.width);
			// Prevent ultra-tall/short outliers from exceeding screen sanity bounds
			if (v.height * scale > 760.0) scale = 760.0 / v.height;
			if (v.width * scale > 460.0) scale = 460.0 / v.width;
		}
		var inner = new h2d.Object(container);
		inner.setScale(scale);
		// talkcharacters.xml pivotY is already TOP-DOWN (Unity converts it via FromTopToFromBottomPivotY!)
		var extOffsetX = (v.extendLeft - v.extendRight) * -0.5;
		inner.x = -v.width * v.pivotX * scale + extOffsetX;
		inner.y = -v.height * v.pivotY * scale;

		for (layer in v.layers) {
			var baseTile = charTileCache.get(layer.sprite);
			if (baseTile == null) {
				baseTile = tryLoadTile('sprites/characters/${layer.sprite}.png');
				if (baseTile != null) charTileCache.set(layer.sprite, baseTile);
			}
			if (baseTile == null) continue;

			var tile = baseTile;
			if (layer.sliceIndex >= 0) {
				var meta = charSheetMeta.get(layer.sprite);
				if (meta != null && layer.sliceIndex < meta.slices.length) {
					var s = meta.slices[layer.sliceIndex];
					tile = baseTile.sub(s.x, s.y, s.w, s.h, 0, 0);
				}
			}
			var bm = new h2d.Bitmap(tile, inner);
			bm.x = layer.x;
			bm.y = layer.y;
		}
		return container;
	}

	function tryLoadTile(path:String):Null<Tile> {
		try {
			return hxd.Res.loader.load(path).toTile();
		} catch (_:Dynamic) {
			return null;
		}
	}

	function loadTile(path:String):Tile {
		return hxd.Res.loader.load(path).toTile();
	}

	function tryLoadSound(path:String):Null<Sound> {
		try {
			return hxd.Res.loader.load(path).toSound();
		} catch (_:Dynamic) {
			return null;
		}
	}

	public function readText(path:String):String {
		return hxd.Res.loader.load(path).entry.getText();
	}
}
