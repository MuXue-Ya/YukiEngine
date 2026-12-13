package backend;

/*
 * Ported from SeiunEngine (https://github.com/mohong2/FNF-SeiunEngine) backend/CompatDetect,
 * Apache License 2.0. Changes: kept the full 0.6.3 / 0.7.3 / 1.0.4 version set, but replaced
 * "guess per script source" with "gather evidence once per mod + overlay chart evidence when
 * a song starts", cached per mod folder; and every evidence table was re-verified against the
 * three source trees (sources noted below).
 */

#if sys
import sys.FileSystem;
import sys.io.File;
#end

/**
 * Automatic engine-version detection (Options -> Other -> Compatibility Mode = Auto).
 *
 * Design rule: **say "I don't know" rather than guess wrong**. Only the evidence below is
 * trusted, and every check runs after comments and string literals have been stripped -- a
 * function name mentioned in a comment is not evidence.
 *
 *   Evidence                                            Constraint
 *   ---------------------------------------------------------------
 *   chart format starts with psych_v1                   = 1.0.4
 *   Lua call to a callback only 1.0.4 registers         >= 1.0.4
 *   Lua call to a callback only 0.7.3 registers         >= 0.7.3
 *   mod contains .hx / .hscript script files            >= 0.7.3
 *   healthBar uses members unique to objects.Bar        >= 0.7.3
 *   Lua call to a callback 0.6.3 had, 0.7.3 deleted     <= 0.6.3
 *   healthBar uses members unique to flixel.ui.FlxBar   <= 0.6.3
 *   Lua call to a callback 1.0.4 deleted                <= 0.7.3
 *
 * Where the tables come from (verified against the three source trees, not from memory):
 *   the names registered via Lua_helper.add_callback / addLocalCallback in
 *   FunkinLua + psychlua/* + HScript of Psych 0.6.3 / 0.7.3 / 1.0.4, diffed:
 *     0.6.3 has 201, 0.7.3 has 238, 1.0.4 has 246
 *   healthBar members: 0.6.3 = flixel/ui/FlxBar.hx from flixel 4.11,
 *                      0.7.3 / 1.0.4 = objects/Bar.hx (identical public members)
 *
 * Resolution rule: every piece of evidence becomes a [minV, maxV] constraint and they are
 * intersected; then the engine's native version 0.7.3 is **clamped into** that intersection
 * (see pick()) -- if 0.7.3 survives it stays 0.7.3, and only when it is ruled out do we fall
 * to the nearest boundary. An empty intersection means the evidence contradicts itself: we do
 * not guess, and fall back to the manual setting.
 *
 * Timing: computed once when a song starts (before PlayState loads scripts), cached per mod
 * folder, never written to the save file. Each script's own source is also re-checked for
 * 1.0.4-only calls (psychlua.Compat104.MARKERS): if the mod-level verdict says "not 1.0.4"
 * but one script clearly uses a 1.0.4 function, that script alone runs as 1.0.4.
 */
class CompatDetect
{
	public static inline var V063:Int = 0;
	public static inline var V073:Int = 1;
	public static inline var V104:Int = 2;

	/** Indexed by the version constants above; the order must stay in sync. */
	public static final VERSIONS:Array<String> = [CompatMode.OLD063, CompatMode.OLD, CompatMode.NEW];

	/** Lua callbacks only 1.0.4 registers (absent from both the 0.6.3 and 0.7.3 trees). 13 total. */
	public static final API_104:Array<String> = [
		'addCameraFollowPoint', 'addCameraScroll', 'addToGroup',
		'getCameraFollowX', 'getCameraFollowY', 'getCameraScrollX', 'getCameraScrollY',
		'getFileTranslation', 'getTranslationPhrase', 'loadMultipleFrames',
		'setCameraFollowPoint', 'setCameraScroll', 'updateScoreText'
	];

	/** Lua callbacks 0.7.3 introduced (0.6.3 does not have them). 37 total. */
	public static final API_073:Array<String> = [
		'FlxColor', 'achievementExists', 'addAchievementScore', 'addAnimationBySymbol',
		'addAnimationBySymbolIndices', 'addHScript', 'addInstance', 'callMethod',
		'callMethodFromClass', 'callOnHScript', 'callOnScripts', 'changeDiscordClientID',
		'changeDiscordPresence', 'createInstance', 'eraseSaveData', 'getAchievementScore',
		'getColorFromName', 'getColorFromString', 'getModSetting', 'getSoundPitch', 'getVar',
		'insertToCustomSubstate', 'instanceArg', 'isAchievementUnlocked', 'loadAnimateAtlas',
		'makeFlxAnimateSprite', 'removeHScript', 'runHaxeFunction', 'setAchievementScore',
		'setOnHScript', 'setOnLuas', 'setOnScripts', 'setSoundPitch', 'setTextAutoSize',
		'setTextHeight', 'setVar', 'startTween', 'unlockAchievement'
	];

	/**
	 * Lua callbacks 0.6.3 had and 0.7.3 already removed.
	 * Exactly one is left: 0.7.3 renamed changePresence to changeDiscordPresence and dropped
	 * the old name.
	 */
	public static final API_063_ONLY:Array<String> = ['changePresence'];

	/** Lua callbacks both 0.6.3 and 0.7.3 have, removed in 1.0.4. */
	public static final API_LE_073:Array<String> = [
		'getGlobalFromScript', 'getHits', 'getMisses', 'getScore', 'setGlobalFromScript'
	];

	/**
	 * Health bar: in 0.7.3 and 1.0.4 the healthBar is objects.Bar, with identical public
	 * members. Only members unique to Bar that a script would actually touch are listed.
	 */
	static final BAR_073:Array<String> = [
		'leftBar', 'rightBar', 'bg', 'bounds', 'barCenter', 'leftToRight', 'barOffset',
		'setColors', 'setBounds', 'setGradient', 'clearGradient', 'regenerateClips',
		'valueFunction', 'enabled', 'gradientEnabled', 'gradientFrom', 'gradientTo'
	];

	/**
	 * Health bar: in 0.6.3 the healthBar is flixel.ui.FlxBar from flixel 4.11, and none of
	 * these members survive the move to objects.Bar in 0.7.3 (the two classes share only 4
	 * public members). destroy / draw / update / toString are excluded because FlxSprite has
	 * them too, which would cause false positives.
	 */
	static final BAR_063:Array<String> = [
		'numDivisions', 'createFilledBar', 'createColoredFilledBar', 'createColoredEmptyBar',
		'createGradientBar', 'createGradientEmptyBar', 'createGradientFilledBar',
		'createImageBar', 'createImageEmptyBar', 'createImageFilledBar',
		'setRange', 'setCallbacks', 'setParent', 'trackParent', 'stopTrackingParent',
		'fillDirection', 'parentVariable', 'frontFrames', 'backFrames',
		'killOnEmpty', 'fixedPosition', 'pxPerPercent', 'pct', 'positionOffset',
		'filledCallback', 'emptyCallback', 'updateEmptyBar', 'updateFilledBar'
	];

	static var _m104:Map<String, Bool> = toSet(API_104);
	static var _m073:Map<String, Bool> = toSet(API_073);
	static var _m063Only:Map<String, Bool> = toSet(API_063_ONLY);
	static var _mLe073:Map<String, Bool> = toSet(API_LE_073);
	static var _mBar073:Map<String, Bool> = toSet(BAR_073);
	static var _mBar063:Map<String, Bool> = toSet(BAR_063);

	static function toSet(list:Array<String>):Map<String, Bool>
	{
		var m:Map<String, Bool> = new Map();
		for (item in list) m.set(item, true);
		return m;
	}

	// -- Scan budget (so one gigantic mod cannot stall loading) --
	static inline var MAX_FILES:Int = 260;
	static inline var MAX_DEPTH:Int = 3;
	static inline var MAX_FILE_BYTES:Int = 384 * 1024;
	static inline var MAX_TOTAL_BYTES:Int = 6 * 1024 * 1024;

	static final SCRIPT_EXTS:Array<String> = ['.lua', '.hx', '.hscript', '.hsc', '.hxs'];

	/** Pure asset folders: skipped whole, saving thousands of stat calls. */
	static final SKIP_DIRS:Array<String> = [
		'images', 'sounds', 'music', 'songs', 'fonts', 'videos', 'shaders',
		'characters', 'screenshots', 'licenses', 'achievements', 'save', 'data', '.git'
	];

	/** Evidence collected for the currently selected mod. */
	public static var modVerdict(default, null):Verdict = null;
	public static var modFolder(default, null):String = '';

	static var _songConflict:Bool = false;
	static var _scanTruncated:Bool = false;

	public static function getSongConflict():Bool return _songConflict;

	/**
	 * Called when switching / entering a mod: computes the mod-level verdict once and pushes
	 * it into CompatMode's context slot. An empty folder means vanilla (clears the mod context).
	 */
	public static function enterMod(folder:String):Void
	{
		if (folder == null) folder = '';
		_songConflict = false;
		if (folder.length == 0)
		{
			modFolder = '';
			modVerdict = null;
			CompatMode.clearContext(CompatMode.CTX_MOD);
			return;
		}

		var cached:Verdict = _cache.get(folder);
		if (cached == null)
		{
			cached = scanMod(folder);
			if (cached == null)
			{
				// The mod path cannot be resolved yet: do not cache and do not trust this
				// result; recompute when a song starts.
				modFolder = '';
				modVerdict = null;
				CompatMode.clearContext(CompatMode.CTX_MOD);
				return;
			}
			_cache.set(folder, cached);
		}
		modFolder = folder;
		modVerdict = cached;

		if (cached.hasEvidence && !verdictConflict(cached))
			CompatMode.setContext(VERSIONS[pick(cached.minV, cached.maxV)], 'mod', CompatMode.CTX_MOD);
		else
			CompatMode.clearContext(CompatMode.CTX_MOD);
	}

	/** Recompute if the selected mod changed (or was never scanned); called before a song starts. */
	public static function ensureMod():Void
	{
		var folder:String = Mods.currentModDirectory;
		if (folder == null) folder = '';
		if (folder != modFolder) enterMod(folder);
	}

	/**
	 * Called when a song starts: intersects mod-level evidence with chart evidence to get the
	 * version for this song. chartFormat is the format string originally written in the chart
	 * file (only 1.0.4 writes psych_v1*).
	 */
	public static function enterSong(?chartFormat:String):Void
	{
		ensureMod();
		_songConflict = false;

		var lo:Int = V063;
		var hi:Int = V104;
		var hasEvidence:Bool = false;
		var fromScripts:Bool = false;
		var fromChart:Bool = false;
		var modConflict:Bool = false;

		var mod:Verdict = modVerdict;
		if (mod != null && mod.hasEvidence)
		{
			lo = mod.minV;
			hi = mod.maxV;
			hasEvidence = true;
			fromScripts = true;
			modConflict = verdictConflict(mod);
		}

		if (chartFormat != null && StringTools.startsWith(chartFormat, 'psych_v1'))
		{
			// psych_v1 does not exist anywhere in the 0.6.3 / 0.7.3 source trees, so only
			// 1.0.4 could have written it.
			fromChart = true;
			hasEvidence = true;
			if (V104 > lo) lo = V104;
			if (V104 < hi) hi = V104;
		}

		if (!hasEvidence || lo > hi)
		{
			// No evidence, or evidence that contradicts itself: release the song-level context
			// so the mod-level result / manual setting takes over.
			_songConflict = (hasEvidence && lo > hi) || modConflict;
			CompatMode.clearContext(CompatMode.CTX_SONG);
			return;
		}

		if (!fromChart)
		{
			// Only mod-level evidence: enterMod() already placed it in the context slot, do not
			// overwrite it with a song-level one or leaving the song would drop it too.
			CompatMode.clearContext(CompatMode.CTX_SONG);
			return;
		}

		var source:String = fromScripts ? 'modsong' : 'song';
		CompatMode.setContext(VERSIONS[pick(lo, hi)], source, CompatMode.CTX_SONG);
	}

	/** Leaving a song: drop the song-level context and restore the mod-level result. */
	public static function leaveSong():Void
	{
		CompatMode.clearContext(CompatMode.CTX_SONG);
		_songConflict = false;
		if (modVerdict != null && modVerdict.hasEvidence && !verdictConflict(modVerdict))
			CompatMode.setContext(VERSIONS[pick(modVerdict.minV, modVerdict.maxV)], 'mod', CompatMode.CTX_MOD);
	}

	/** Drop the cache (useful after editing a mod's scripts and wanting a re-scan). */
	public static function invalidate(?folder:String):Void
	{
		if (folder == null) _cache.clear();
		else _cache.remove(folder);
		if (folder == null || folder == modFolder)
		{
			modVerdict = null;
			modFolder = '';
		}
	}

	/**
	 * Pick one version out of the evidence intersection.
	 *
	 * This deliberately does **not** take the lowest: it pins the engine's native 0.7.3 and
	 * only moves when the evidence rules 0.7.3 out. Reason: "calls only 0.7.3 has" yields
	 * ranges like [0.7.3, 1.0.4], where taking the lowest is fine; but "calls 1.0.4 deleted"
	 * yields [0.6.3, 0.7.3] -- taking the lowest there would misjudge every mod that calls
	 * getScore() as 0.6.3, even though the vast majority of them were written for 0.7.3.
	 * Pinning to native never misfires that way.
	 *
	 * For the old two-version logic this is exactly equivalent (lo could only be V073 or
	 * V104), so this function only settles the ambiguity the 0.6.3 tier introduced.
	 */
	static function pick(lo:Int, hi:Int):Int
	{
		if (V073 < lo) return lo;
		if (V073 > hi) return hi;
		return V073;
	}

	static function verdictConflict(v:Verdict):Bool
	{
		return v != null && v.hasEvidence && v.minV > v.maxV;
	}

	/** One-line summary for diagnostics. */
	public static function describeVerdict(v:Verdict):String
	{
		if (v == null) return 'none';
		if (!v.hasEvidence) return 'no evidence (' + v.scripts + ' scripts' + (v.truncated ? ', truncated' : '') + ')';
		var range:String = VERSIONS[v.minV] + (v.minV == v.maxV ? '' : '..' + VERSIONS[v.maxV]);
		if (v.minV > v.maxV) range = 'CONFLICT ' + VERSIONS[v.minV] + ' > ' + VERSIONS[v.maxV];
		return range + ' (' + v.scripts + ' scripts' + (v.sawHScript ? ', has .hx' : '') + (v.truncated ? ', truncated' : '') + ')';
	}

	// ======================================================================
	// Status line shown in the options menu
	// ======================================================================

	/**
	 * Live status line under the Compatibility Mode entry.
	 * Kept in sync with what CompatMode actually resolves to -- never a second opinion.
	 * The returned strings stay in Chinese because the settings UI they appear in is Chinese.
	 */
	public static function statusLine():String
	{
		var sel:String = ClientPrefs.data.compatMode;
		var effective:String = CompatMode.current();

		if (sel != null && sel != CompatMode.AUTO)
			return '当前: ' + effective + ' (手动指定)';

		var source:String = CompatMode.contextSource();
		if (_songConflict)
			return '证据互相矛盾, 回落到 ' + effective;

		if (source == 'song' || source == 'modsong' || source == 'mod')
		{
			var why:String = (source == 'song') ? '谱面格式' : (source == 'modsong' ? '模组脚本 + 谱面格式' : '模组脚本');
			return '当前: ' + effective + ' (自动识别: ' + why + ')';
		}

		return '未识别到版本特征, 保持 ' + effective;
	}

	// ======================================================================
	// Scanning
	// ======================================================================

	static var _cache:Map<String, Verdict> = new Map();

	static var _budgetFiles:Int = 0;
	static var _budgetBytes:Int = 0;
	static var _lo:Int = V063;
	static var _hi:Int = V104;
	static var _seen:Bool = false;
	static var _sawHScript:Bool = false;

	/** Scan one mod; returns null when its folder cannot be resolved (not cached, retried later). */
	static function scanMod(folder:String):Verdict
	{
		_lo = V063;
		_hi = V104;
		_seen = false;
		_sawHScript = false;
		_scanTruncated = false;
		_budgetFiles = MAX_FILES;
		_budgetBytes = MAX_TOTAL_BYTES;

		var files:Array<String> = [];
		#if sys
		var root:String = Paths.mods(folder);
		if (root == null || root.length == 0 || !FileSystem.exists(root)) return null;
		walk(root, 0, files);
		#end

		for (path in files)
		{
			var lower:String = path.toLowerCase();
			var isHx:Bool = lower.endsWith('.hx') || lower.endsWith('.hscript') || lower.endsWith('.hsc') || lower.endsWith('.hxs');
			if (isHx && !_sawHScript)
			{
				// 0.6.3's HScript only serves runHaxeCode(), it never loads .hx script files
				// (in the 0.6.3 source tree HScript is a class inside FunkinLua, there is no
				// addHScript path). A mod that really ships .hx/.hscript files is at least 0.7.3.
				_sawHScript = true;
				_seen = true;
				if (V073 > _lo) _lo = V073;
			}
			scanFileText(path);
		}

		return {
			minV: _lo,
			maxV: _hi,
			hasEvidence: _seen,
			fromScripts: _seen,
			scripts: files.length,
			sawHScript: _sawHScript,
			truncated: _scanTruncated
		};
	}

	static function scanFileText(path:String):Void
	{
		if (_budgetFiles <= 0 || _budgetBytes <= 0) return;
		_budgetFiles--;
		var text:String = readLimited(path, MAX_FILE_BYTES);
		if (text == null)
		{
			_scanTruncated = true;
			return;
		}
		_budgetBytes -= text.length;
		if (_budgetBytes <= 0) _scanTruncated = true;

		// Strip comments first. Whether strings are kept depends on the check: function calls
		// must have their strings blanked, while path-style APIs like the health bar live
		// precisely inside setProperty('healthBar.bg.x') string literals.
		checkBarPaths(stripComments(text, false));

		var ids:Map<String, Bool> = extractCalls(stripComments(text));
		if (ids == null) return;

		for (id in ids.keys())
		{
			if (_m104.exists(id))
			{
				_seen = true;
				if (V104 > _lo) _lo = V104;
			}
			else if (_m073.exists(id))
			{
				_seen = true;
				if (V073 > _lo) _lo = V073;
			}
			else if (_m063Only.exists(id))
			{
				// A function 0.7.3 deleted: only 0.6.3 could have written this
				_seen = true;
				if (V063 < _hi) _hi = V063;
			}
			else if (_mLe073.exists(id))
			{
				// A function 1.0.4 deleted: at most 0.7.3
				_seen = true;
				if (V073 < _hi) _hi = V073;
			}
		}
	}

	static function readLimited(path:String, maxBytes:Int):String
	{
		#if sys
		try
		{
			// Must read by the file's actual size: sys.io.Input.read(n) throws Eof when it hits
			// the end of the file before n bytes, so "small file + large limit" would never
			// read any content.
			var size:Int = maxBytes;
			try size = FileSystem.stat(path).size catch (e:Dynamic) {}
			if (size <= 0) return '';
			if (size > maxBytes) size = maxBytes;

			var input = File.read(path);
			var bytes:haxe.io.Bytes = input.read(size);
			input.close();
			if (bytes == null || bytes.length == 0) return '';
			return bytes.toString();
		}
		catch (e:Dynamic)
		{
			return null;
		}
		#else
		return null;
		#end
	}

	#if sys
	static function walk(dir:String, depth:Int, out:Array<String>):Void
	{
		if (depth > MAX_DEPTH || out.length >= MAX_FILES) return;
		var names:Array<String> = null;
		try
		{
			if (!FileSystem.exists(dir) || !FileSystem.isDirectory(dir)) return;
			names = FileSystem.readDirectory(dir);
		}
		catch (e:Dynamic) return;
		if (names == null) return;

		for (name in names)
		{
			var full:String = (dir.endsWith('/') || dir.endsWith('\\')) ? dir + name : dir + '/' + name;
			var isDir:Bool = false;
			try isDir = FileSystem.isDirectory(full) catch (e:Dynamic) {}
			if (isDir)
			{
				var lower:String = name.toLowerCase();
				if (SKIP_DIRS.indexOf(lower) >= 0) continue;
				walk(full, depth + 1, out);
			}
			else if (isScriptFile(name))
			{
				out.push(full);
				if (out.length >= MAX_FILES)
				{
					_scanTruncated = true;
					return;
				}
			}
		}
	}
	#end

	static function isScriptFile(name:String):Bool
	{
		var lower:String = name.toLowerCase();
		for (ext in SCRIPT_EXTS)
			if (lower.endsWith(ext)) return true;
		return false;
	}

	// ======================================================================
	// Text handling: strip comments and strings, then only accept global calls
	// ======================================================================

	/**
	 * Replaces Lua / HScript comments and string literals with whitespace (newlines kept).
	 * Handles Lua's -- line comments, --[[ ]] / --[==[ ]==] block comments and quoted strings,
	 * plus Haxe's // line comments, block comments and quoted strings.
	 */
	public static function stripComments(src:String, ?dropStrings:Bool = true):String
	{
		if (src == null) return '';
		var out:StringBuf = new StringBuf();
		var i:Int = 0;
		var n:Int = src.length;
		while (i < n)
		{
			var c:String = src.charAt(i);
			var c2:String = (i + 1 < n) ? src.charAt(i + 1) : '';

			if (c == '-' && c2 == '-')
			{
				var j:Int = i + 2;
				if (j < n && src.charAt(j) == '[')
				{
					var eq:Int = 0;
					j++;
					while (j < n && src.charAt(j) == '=') { eq++; j++; }
					if (j < n && src.charAt(j) == '[')
					{
						j++;
						var close:String = ']';
						for (k in 0...eq) close += '=';
						close += ']';
						var idx:Int = src.indexOf(close, j);
						if (idx < 0) idx = n;
						appendNewlines(out, src.substring(i, idx));
						i = idx + close.length;
						continue;
					}
				}
				while (i < n && src.charAt(i) != '\n') i++;
				out.add('\n');
				continue;
			}

			if (c == '/' && c2 == '/')
			{
				while (i < n && src.charAt(i) != '\n') i++;
				out.add('\n');
				continue;
			}

			if (c == '/' && c2 == '*')
			{
				var idx:Int = src.indexOf('*/', i + 2);
				if (idx < 0) idx = n;
				appendNewlines(out, src.substring(i, idx));
				i = idx + 2;
				continue;
			}

			if (c == '"' || c == '\'')
			{
				var quote:String = c;
				var s0:Int = i;
				i++;
				while (i < n)
				{
					var d:String = src.charAt(i);
					if (d == '\\') { i += 2; continue; }
					if (d == quote) { i++; break; }
					if (d == '\n') break;
					i++;
				}
				out.add(dropStrings ? ' ' : src.substring(s0, i));
				continue;
			}

			out.add(c);
			i++;
		}
		return out.toString();
	}

	static function appendNewlines(out:StringBuf, segment:String):Void
	{
		if (segment == null || segment.length == 0) return;
		var count:Int = 0;
		for (i in 0...segment.length)
			if (segment.charAt(i) == '\n') count++;
		for (i in 0...count) out.add('\n');
	}

	/** Collects global function calls (name followed by an open paren), skipping obj.name( obj:name( and function name( . */
	public static function extractCalls(src:String):Map<String, Bool>
	{
		var out:Map<String, Bool> = new Map();
		if (src == null) return out;
		var n:Int = src.length;
		var i:Int = 0;
		while (i < n)
		{
			if (!isIdentStart(src.charCodeAt(i)))
			{
				i++;
				continue;
			}
			var start:Int = i;
			while (i < n && isIdentPart(src.charCodeAt(i))) i++;
			var id:String = src.substr(start, i - start);
			if (id.length > 64) continue;

			var k:Int = i;
			while (k < n && isSpace(src.charCodeAt(k))) k++;
			if (k >= n || src.charCodeAt(k) != 40) continue; // not a call

			// Exclude definitions and method calls: function name( / obj.name( / obj:name(
			var p:Int = start - 1;
			while (p >= 0 && isSpace(src.charCodeAt(p))) p--;
			if (p >= 0)
			{
				var pc:String = src.charAt(p);
				if (pc == '.' || pc == ':') continue;
			}
			if (prevWord(src, start) == 'function') continue;
			out.set(id, true);
		}
		return out;
	}

	/**
	 * Health bar evidence: the script mentions `healthBar.<member>` (either in a path string or
	 * as an HScript member access). Only this prefix counts, and the character before it must
	 * not be an identifier character, so `myhealthBar.x` does not match.
	 */
	static function checkBarPaths(src:String):Void
	{
		if (src == null) return;
		var needle:String = 'healthBar.';
		var idx:Int = src.indexOf(needle);
		while (idx >= 0)
		{
			var start:Int = idx + needle.length;
			var i:Int = start;
			while (i < src.length && isIdentPart(src.charCodeAt(i))) i++;
			var member:String = src.substring(start, i);
			if (member.length > 0 && (idx == 0 || !isIdentPart(src.charCodeAt(idx - 1))))
			{
				if (_mBar073.exists(member))
				{
					_seen = true;
					// 0.7.3 and 1.0.4 share the same Bar members: this only proves the script
					// was written against the 0.7.3+ Bar.
					if (V073 > _lo) _lo = V073;
				}
				else if (_mBar063.exists(member))
				{
					// A FlxBar-only member: gone once 0.7.3 replaced it with objects.Bar
					_seen = true;
					if (V063 < _hi) _hi = V063;
				}
			}
			idx = src.indexOf(needle, i);
		}
	}

	static function prevWord(src:String, pos:Int):String
	{
		var p:Int = pos - 1;
		while (p >= 0 && isSpace(src.charCodeAt(p))) p--;
		var end:Int = p + 1;
		while (p >= 0 && isIdentPart(src.charCodeAt(p))) p--;
		var start:Int = p + 1;
		if (end <= start) return '';
		return src.substring(start, end);
	}

	static inline function isIdentStart(c:Int):Bool
		return (c >= 97 && c <= 122) || (c >= 65 && c <= 90) || c == 95;

	static inline function isIdentPart(c:Int):Bool
		return (c >= 97 && c <= 122) || (c >= 65 && c <= 90) || (c >= 48 && c <= 57) || c == 95;

	static inline function isSpace(c:Int):Bool
		return c == 32 || c == 9 || c == 10 || c == 13;
}

/** Evidence collected by one detection pass: a version range plus provenance flags. */
typedef Verdict = {
	/** Lower bound of the intersection (V063/V073/V104). */
	var minV:Int;
	/** Upper bound of the intersection. */
	var maxV:Int;
	/** Whether any evidence was found at all. */
	var hasEvidence:Bool;
	var fromScripts:Bool;
	/** Number of script files scanned (for diagnostics). */
	var scripts:Int;
	var sawHScript:Bool;
	/** The budget ran out, so the result may be incomplete. */
	var truncated:Bool;
}
