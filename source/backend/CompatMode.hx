package backend;

/**
	Compatibility mode lookup (single source of truth): Options -> Other -> Compatibility Mode
	- '1.0.4' : resolve assets / filenames / callback semantics the Psych 1.0.4 way
	- '0.7.3' : native 0.7.3 semantics
	- '0.6.3' : resolve the Psych 0.6.3 way (see psychlua.Compat063)
	- '自动'  : let backend.CompatDetect identify the version from evidence (mod scripts + chart format);
	            **when it cannot tell, it stays on 0.7.3** and never jumps to 0.6.3 / 1.0.4

	On top of the manual choice stored in the save file there is one in-memory context layer only
	(written by CompatDetect, never persisted): mod-level / song-level evidence.
	Priority: song-level > mod-level > manual choice > 0.7.3.

	Every version difference should go through the semantic checks here (is063 / is073 / is104)
	instead of reading the raw ClientPrefs.data.compatMode field all over the place -- otherwise
	automatic detection is pointless.
**/
class CompatMode
{
	public static inline var AUTO:String = '自动';
	public static inline var OLD063:String = '0.6.3';
	public static inline var OLD:String = '0.7.3';
	public static inline var NEW:String = '1.0.4';

	/** Valid values, used by the option entry and by validation. Ordered oldest to newest; the options menu displays them in this order. */
	public static final VALUES:Array<String> = [AUTO, OLD063, OLD, NEW];

	// -- In-memory context layers (never saved) --
	/** No context. */
	public static inline var CTX_NONE:Int = 0;
	/** Mod-level version identified by Auto. */
	public static inline var CTX_MOD:Int = 1;
	/** Song-level version identified by Auto (mod evidence overlaid with chart evidence). */
	public static inline var CTX_SONG:Int = 2;

	static var _ctxVersion:String = null;
	static var _ctxSource:String = '';
	static var _ctxPrio:Int = CTX_NONE;

	/** The raw choice stored in the save file ('自动' / '0.7.3' / '1.0.4'). */
	public static function selected():String
	{
		if (ClientPrefs.data == null)
			return AUTO;
		var m:String = ClientPrefs.data.compatMode;
		if (m == null || m.length == 0 || !VALUES.contains(m))
			return AUTO;
		return m;
	}

	/** Write one context layer (a null version is equivalent to clearing that layer). */
	public static function setContext(version:String, source:String, priority:Int):Void
	{
		if (version == null || priority <= CTX_NONE)
		{
			clearContext(priority);
			return;
		}
		if (priority >= _ctxPrio)
		{
			_ctxVersion = version;
			_ctxSource = source == null ? '' : source;
			_ctxPrio = priority;
		}
	}

	/** Clear **only** the context layer at exactly this priority (other layers are untouched). */
	public static function clearContext(priority:Int):Void
	{
		if (_ctxPrio != CTX_NONE && _ctxPrio == priority)
		{
			_ctxVersion = null;
			_ctxSource = '';
			_ctxPrio = CTX_NONE;
		}
	}

	/** Source of the currently effective context layer: '' / 'mod' / 'song' / 'modsong'. */
	public static function contextSource():String
	{
		return (_ctxVersion == null) ? '' : _ctxSource;
	}

	public static function contextVersion():String
	{
		return _ctxVersion;
	}

	/**
	 * Returns the **effective** engine identifier ('自动' already resolved to a concrete version).
	 * Priority: song-level > mod-level > manual choice > 0.7.3.
	 * This is also the value the compatEngine global exposes to mod scripts.
	 */
	public static function current():String
	{
		if (_ctxVersion != null)
			return _ctxVersion;
		var sel:String = selected();
		return (sel == AUTO) ? OLD : sel;
	}

	/** Whether to currently behave like Psych 1.0.4. */
	public static function is104():Bool
	{
		return current() == NEW;
	}

	/** Whether to currently behave like Psych 0.6.3. */
	public static function is063():Bool
	{
		return current() == OLD063;
	}

	/** Whether to currently behave like native 0.7.3. */
	public static function is073():Bool
	{
		return current() == OLD;
	}

	/** Whether the save file is set to "自动" (auto). */
	public static function isAuto():Bool
	{
		return selected() == AUTO;
	}

	// ======================================================================
	// 1.0.4 compatibility: "version-dependent defaults" for optional arguments
	//
	// Psych 1.0.4 relaxed a batch of Lua callback parameters from required to optional, and
	// some of those defaults differ from 0.7.3. Copying 1.0.4 verbatim would change existing
	// behaviour in 0.7.3 mode, so the defaults are picked by the currently effective version:
	//   - 0.6.3 / 0.7.3: keep the native defaults;
	//   - 1.0.4        : use the 1.0.4 defaults.
	//
	// The 0.6.3 defaults were checked one by one against 0.7.3 and are identical (Psych 0.6.3
	// source: setHealth(value:Float = 0) / setObjectCamera(camera = '') /
	// loadFrames(spriteType = "sparrow") / mouseClicked(button) only accepts 'left').
	// So no separate branch is needed for 0.6.3.
	//
	// Note: these functions only apply when the caller omits an argument; an explicit argument
	// always wins.
	// ======================================================================

	/** Default health when setHealth() omits the argument (0.7.3 = 0, 1.0.4 = 1). */
	public static function defaultHealth():Float
	{
		return is104() ? 1 : 0;
	}

	/** Default spriteType when loadFrames / makeAnimatedLuaSprite omit it (0.7.3 = 'sparrow', 1.0.4 = 'auto'). */
	public static function defaultSpriteType():String
	{
		return is104() ? 'auto' : 'sparrow';
	}

	/** Default camera when setObjectCamera omits it (0.7.3 = '', 1.0.4 = 'game'). */
	public static function defaultCamera():String
	{
		return is104() ? 'game' : '';
	}

	/** Default camera when getMouseX/Y and getScreenPositionX/Y omit it (0.7.3 = '', 1.0.4 = 'game'). */
	public static function defaultMouseCamera():String
	{
		return is104() ? 'game' : '';
	}

	/** Default button when mouseClicked / mousePressed / mouseReleased omit it (both versions use 'left'). */
	public static function defaultMouseButton():String
	{
		return 'left';
	}
}
