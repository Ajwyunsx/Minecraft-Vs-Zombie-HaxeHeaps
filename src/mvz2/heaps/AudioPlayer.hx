package mvz2.heaps;

import hxd.res.Sound;
import hxd.snd.Channel;

private typedef MusicTrackDef = {
	id:String,
	mainTrack:String,
	subTrack:Null<String>
};

private typedef SoundSampleDef = {
	path:String,
	weight:Float
};

private typedef SoundGroupDef = {
	name:String,
	samples:Array<SoundSampleDef>,
	totalWeight:Float
};

/**
 * Heaps audio wrapper for ALL MVZ2 BGM tracks (`metas/musics.xml` -> `res/audio/music/*`)
 * and ALL MVZ2 SFX (`metas/sounds.xml` -> `res/audio/sfx/*` & `res/audio/*`),
 * lazily resolved and cached on demand while keeping all Wave 1 aliases and controls 100% intact.
 */
class AudioPlayer {
	static final MUSIC_EXTS:Array<String> = [".ogg", ".wav", ".mp3"];
	static final SFX_EXTS:Array<String> = [".wav", ".ogg", ".mp3"];

	final assets:AssetBank;
	var bgmChannel:Null<Channel> = null;
	var currentTrack:String = "";
	public var muted:Bool = false;
	public var sfxVolume:Float = 0.65;
	public var bgmVolume:Float = 0.35;

	final musicDefs:Map<String, MusicTrackDef> = new Map();
	final soundDefs:Map<String, SoundGroupDef> = new Map();
	final resolvedBgmCache:Map<String, Null<Sound>> = new Map();
	final resolvedSampleCache:Map<String, Null<Sound>> = new Map();
	var catalogsLoaded:Bool = false;

	public function new(assets:AssetBank) {
		this.assets = assets;
	}

	/** Plays a BGM track by Wave 1 alias, `metas/musics.xml` ID, `mvz2:<id>`, or direct filename under `audio/music/`. */
	public function playBgm(track:String):Void {
		if (track == null || track.length == 0 || track == "none" || track == "fade_out") {
			stopBgm();
			currentTrack = "";
			return;
		}
		if (currentTrack == track && bgmChannel != null) return;
		stopBgm();
		currentTrack = track;
		if (muted) return;

		var snd = resolveBgmSound(track, false);
		if (snd == null) return;
		try {
			bgmChannel = snd.play(true, bgmVolume);
		} catch (_:Dynamic) {
			bgmChannel = null;
		}
	}

	/** Plays a track's `<track sub="..."/>` alternate/horde layer if defined in `metas/musics.xml`, else its main track. */
	public function playBgmSub(track:String):Void {
		if (track == null || track.length == 0 || track == "none" || track == "fade_out") {
			stopBgm();
			currentTrack = "";
			return;
		}
		var subKey = track + "#sub";
		if (currentTrack == subKey && bgmChannel != null) return;
		stopBgm();
		currentTrack = subKey;
		if (muted) return;

		var snd = resolveBgmSound(track, true);
		if (snd == null) return;
		try {
			bgmChannel = snd.play(true, bgmVolume);
		} catch (_:Dynamic) {
			bgmChannel = null;
		}
	}

	public function stopBgm():Void {
		if (bgmChannel != null) {
			try {
				bgmChannel.stop();
			} catch (_:Dynamic) {}
			bgmChannel = null;
		}
	}

	/** Plays an SFX by Wave 1 key, `metas/sounds.xml` group name (with weighted random variants), `mvz2:<name>`, or relative path. */
	public function playSfx(key:String):Void {
		playSfxWithVolume(key, 1.0);
	}

	/** Plays an SFX with an additional volume multiplier `[0..2]`. */
	public function playSfxWithVolume(key:String, volScale:Float = 1.0):Void {
		if (muted || key == null || key.length == 0) return;
		var snd = resolveSfxSound(key);
		if (snd == null) return;
		var vol = clampF(sfxVolume * volScale, 0.0, 2.0);
		if (vol <= 0.0001) return;
		try {
			snd.play(false, vol);
		} catch (_:Dynamic) {}
	}

	public function setBgmVolume(v:Float):Void {
		bgmVolume = clampF(v, 0.0, 1.0);
		if (bgmChannel != null) {
			try {
				bgmChannel.volume = muted ? 0.0 : bgmVolume;
			} catch (_:Dynamic) {}
		}
	}

	public function setSfxVolume(v:Float):Void {
		sfxVolume = clampF(v, 0.0, 1.0);
	}

	public inline function getCurrentTrack():String return currentTrack;

	public function hasBgm(track:String):Bool {
		if (track == null || track.length == 0) return false;
		ensureCatalogsLoaded();
		var norm = stripNamespace(track);
		if (norm == "horde" || musicDefs.exists(norm)) return true;
		return findMusicFile(norm) != null;
	}

	public function hasSfx(key:String):Bool {
		if (key == null || key.length == 0) return false;
		if (assets.sounds.exists(key)) return true;
		ensureCatalogsLoaded();
		var norm = stripNamespace(key);
		if (assets.sounds.exists(norm) || soundDefs.exists(norm)) return true;
		return findSfxFile(norm) != null;
	}

	public function toggleMute():Bool {
		muted = !muted;
		if (muted) {
			stopBgm();
		} else if (currentTrack.length > 0) {
			var t = currentTrack;
			currentTrack = "";
			if (StringTools.endsWith(t, "#sub")) {
				playBgmSub(t.substr(0, t.length - 4));
			} else {
				playBgm(t);
			}
		}
		return muted;
	}

	// =========================================================================
	// Dynamic XML Catalog Loading & Lazy Sound Resolution
	// =========================================================================

	function ensureCatalogsLoaded():Void {
		if (catalogsLoaded) return;
		catalogsLoaded = true;
		loadMusicCatalog();
		loadSoundCatalog();
	}

	function loadMusicCatalog():Void {
		try {
			var xml = Xml.parse(assets.readText("metas/musics.xml"));
			var root = xml.firstElement();
			if (root == null) return;
			for (m in root.elementsNamed("music")) {
				var id = m.get("id");
				if (id == null || id.length == 0) continue;
				var mainPath = id;
				var subPath:Null<String> = null;
				for (tr in m.elementsNamed("track")) {
					var mn = tr.get("main");
					if (mn != null && mn.length > 0) mainPath = stripNamespace(mn);
					var sb = tr.get("sub");
					if (sb != null && sb.length > 0) subPath = stripNamespace(sb);
				}
				musicDefs.set(id, {
					id: id,
					mainTrack: mainPath,
					subTrack: subPath
				});
			}
		} catch (_:Dynamic) {}
	}

	function loadSoundCatalog():Void {
		try {
			var xml = Xml.parse(assets.readText("metas/sounds.xml"));
			var root = xml.firstElement();
			if (root == null) return;
			for (s in root.elementsNamed("sound")) {
				var name = s.get("name");
				if (name == null || name.length == 0) continue;
				var samples:Array<SoundSampleDef> = [];
				var totalW = 0.0;
				for (smp in s.elementsNamed("sample")) {
					var p = smp.get("path");
					if (p == null || p.length == 0) continue;
					var wRaw = smp.get("weight");
					var w = (wRaw != null) ? Std.parseFloat(wRaw) : 1.0;
					if (Math.isNaN(w) || w <= 0.0) w = 1.0;
					samples.push({path: stripNamespace(p), weight: w});
					totalW += w;
				}
				if (samples.length > 0) {
					soundDefs.set(name, {
						name: name,
						samples: samples,
						totalWeight: totalW > 0.0 ? totalW : samples.length
					});
				}
			}
		} catch (_:Dynamic) {}
	}

	function resolveBgmSound(rawTrack:String, preferSub:Bool):Null<Sound> {
		var norm = stripNamespace(rawTrack);

		// 1. Preserve 100% Wave 1 fast-path aliases (no disk scan needed)
		if (!preferSub) {
			var wave1:Null<Sound> = switch (norm) {
				case "mainmenu": assets.musicMainMenu;
				case "choosing": assets.musicChoosing;
				case "day": assets.musicDay;
				case "horde", "day_horde": assets.musicDayHorde;
				case "halloween": assets.musicHalloween;
				case "halloween_map": assets.musicHalloweenMap;
				case "halloween_boss": assets.musicHalloweenBoss;
				case "ultimate_battle": assets.musicUltimateBattle;
				case "minigame": assets.musicMinigame;
				case "dream_map": assets.musicDreamMap;
				default: null;
			};
			if (wave1 != null) return wave1;
		} else if (norm == "day") {
			if (assets.musicDayHorde != null) return assets.musicDayHorde;
		}

		// 2. Dynamic lookup via metas/musics.xml + lazy file probe under audio/music/
		var cacheKey = preferSub ? (norm + "#sub") : norm;
		if (resolvedBgmCache.exists(cacheKey)) {
			var cached = resolvedBgmCache.get(cacheKey);
			if (cached != null) return cached;
		}

		ensureCatalogsLoaded();
		var targetFile = norm;
		var def = musicDefs.get(norm);
		if (def != null) {
			targetFile = (preferSub && def.subTrack != null) ? def.subTrack : def.mainTrack;
		}

		var loaded = findMusicFile(targetFile);
		if (loaded == null && def != null && preferSub) {
			loaded = findMusicFile(def.mainTrack);
		}
		if (loaded == null && targetFile != norm) {
			loaded = findMusicFile(norm);
		}

		resolvedBgmCache.set(cacheKey, loaded);
		if (loaded != null) return loaded;

		// 3. Wave 1 safe fallback so BGM never fails silently on unknown aliases
		return switch (norm) {
			case "halloween_map", "dream_map": assets.musicMainMenu != null ? assets.musicMainMenu : assets.musicDay;
			case "halloween_boss", "ultimate_battle": assets.musicHalloween != null ? assets.musicHalloween : assets.musicDay;
			default: assets.musicDay;
		};
	}

	function resolveSfxSound(rawKey:String):Null<Sound> {
		// 1. Instant hit on preloaded Wave 1 SFX map
		var direct = assets.sounds.get(rawKey);
		if (direct != null) return direct;

		var norm = stripNamespace(rawKey);
		if (norm != rawKey) {
			direct = assets.sounds.get(norm);
			if (direct != null) return direct;
		}

		// 2. Consult metas/sounds.xml (weighted random multi-sample selection!)
		ensureCatalogsLoaded();
		var group = soundDefs.get(norm);
		if (group != null && group.samples.length > 0) {
			var picked = pickWeightedSample(group);
			var snd = findSfxFile(picked);
			if (snd != null) return snd;
			// Fallback: try any other sample in the group
			for (smp in group.samples) {
				if (smp.path == picked) continue;
				snd = findSfxFile(smp.path);
				if (snd != null) return snd;
			}
		}

		// 3. Direct path resolution under audio/sfx/ or audio/
		var found = findSfxFile(norm);
		if (found != null) {
			assets.sounds.set(norm, found);
		}
		return found;
	}

	function findMusicFile(relName:String):Null<Sound> {
		if (relName == null || relName.length == 0) return null;
		var clean = stripAudioPrefix(relName, "music/");
		if (hasAudioExt(clean)) {
			var s = assets.loadSoundOnDemand('audio/music/$clean');
			if (s != null) return s;
			return assets.loadSoundOnDemand('audio/$clean');
		}
		for (ext in MUSIC_EXTS) {
			var s = assets.loadSoundOnDemand('audio/music/$clean$ext');
			if (s != null) return s;
		}
		for (ext in MUSIC_EXTS) {
			var s = assets.loadSoundOnDemand('audio/$clean$ext');
			if (s != null) return s;
		}
		return null;
	}

	function findSfxFile(relName:String):Null<Sound> {
		if (relName == null || relName.length == 0) return null;
		if (resolvedSampleCache.exists(relName)) return resolvedSampleCache.get(relName);

		var clean = stripAudioPrefix(relName, "sfx/");
		var found:Null<Sound> = null;

		if (hasAudioExt(clean)) {
			found = assets.loadSoundOnDemand('audio/sfx/$clean');
			if (found == null) found = assets.loadSoundOnDemand('audio/$clean');
		} else {
			for (ext in SFX_EXTS) {
				found = assets.loadSoundOnDemand('audio/sfx/$clean$ext');
				if (found != null) break;
			}
			// Basename fallback (e.g. "damage/hit1" -> "audio/sfx/hit1.wav" if flat-ported)
			if (found == null) {
				var slash = clean.lastIndexOf("/");
				if (slash >= 0) {
					var base = clean.substr(slash + 1);
					for (ext in SFX_EXTS) {
						found = assets.loadSoundOnDemand('audio/sfx/$base$ext');
						if (found != null) break;
					}
				}
			}
			if (found == null) {
				for (ext in SFX_EXTS) {
					found = assets.loadSoundOnDemand('audio/$clean$ext');
					if (found != null) break;
				}
			}
		}

		resolvedSampleCache.set(relName, found);
		return found;
	}

	static function pickWeightedSample(group:SoundGroupDef):String {
		if (group.samples.length == 1) return group.samples[0].path;
		var roll = Math.random() * group.totalWeight;
		var acc = 0.0;
		for (smp in group.samples) {
			acc += smp.weight;
			if (roll <= acc) return smp.path;
		}
		return group.samples[group.samples.length - 1].path;
	}

	static function stripNamespace(id:String):String {
		var s = StringTools.trim(id);
		var idx = s.indexOf(":");
		return idx >= 0 ? s.substr(idx + 1) : s;
	}

	static function stripAudioPrefix(path:String, subDir:String):String {
		var s = path;
		if (StringTools.startsWith(s, "audio/")) s = s.substr(6);
		if (StringTools.startsWith(s, subDir)) s = s.substr(subDir.length);
		return s;
	}

	static inline function hasAudioExt(path:String):Bool {
		var low = path.toLowerCase();
		return StringTools.endsWith(low, ".wav") || StringTools.endsWith(low, ".ogg") || StringTools.endsWith(low, ".mp3");
	}

	static inline function clampF(v:Float, lo:Float, hi:Float):Float {
		return v < lo ? lo : (v > hi ? hi : v);
	}
}
