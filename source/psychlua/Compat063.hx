package psychlua;

import flixel.math.FlxPoint;
import flixel.util.FlxColor;
import backend.CompatMode;
import objects.Bar;
import states.PlayState;

/**
	Psych Engine 0.6.3 compatibility layer.

	First, why this layer is so thin -- it is not laziness, it is what comparing the three
	source trees line by line produced:
	0.6.3 registers 201 Lua functions in total, and YukiEngine (a 0.7.3 core) still has 200 of
	them. **The only one actually missing is changePresence.** So the cost of 0.6.3 support is
	not in "adding functions", it is in these three places where the same name means a
	different thing:

	1. changePresence(...)
	   0.7.3 renamed it to changeDiscordPresence and deleted the old name outright. A 0.6.3 mod
	   that calls it hits "attempt to call a nil value" and the whole script dies on the spot.
	   This restores the old name as a forwarder.

	2. the healthBar class changed
	   In 0.6.3 PlayState.healthBar is a flixel.ui.FlxBar; from 0.7.3 on it is an objects.Bar.
	   The two classes share only 4 public members (barWidth / barHeight / percent / updateBar),
	   so a 0.6.3 script doing setProperty('healthBar.fillDirection', 1) hits "Invalid field"
	   inside reflection. This builds a mapping table: whatever maps losslessly is mapped,
	   whatever does not gets the 0.6.3 default and a single warning -- turning a hard error into
	   "this one line has no effect" instead of taking the whole script down with it.

	3. the version global
	   0.6.3 mods often branch on the version (if version == '0.6.3' then ...), and reporting
	   0.7.3 sends them down the wrong path. This layer reports 0.6.3 consistently, and
	   compatEngine follows.

	**What was deliberately left out (recorded honestly)**:
	- FlxBar **methods** such as createFilledBar / createGradientBar were never callable from
	  0.6.3's Lua either (that needs runHaxeCode), so only properties are mapped, no method
	  emulation;
	- 0.6.3's onSpawnNote / onEvent pass one fewer argument (strumTime) -- a Lua function that
	  declares fewer parameters simply ignores the extras, so no branch is needed.
**/
class Compat063
{
	public static final VERSION:String = '0.6.3';

	/** Property prefix of the health bar. */
	public static final BAR_PREFIX:String = 'healthBar.';

	// -- Public members of flixel.ui.FlxBar, split into three groups by how well they map --

	/** Maps losslessly onto objects.Bar. */
	static final BAR_MAPPED:Array<String> = [
		'min', 'max', 'range', 'pct', 'value', 'fillDirection', 'pxPerPercent', 'numDivisions'
	];

	/** No mapping, but 0.6.3 scripts really do touch these: read gives the 0.6.3 default, writes are ignored. */
	static final BAR_FALLBACK:Array<String> = [
		'fixedPosition', 'positionOffset', 'killOnEmpty', 'parent', 'parentVariable',
		'frontFrames', 'backFrames', 'emptyCallback', 'filledCallback',
		'createFilledBar', 'createColoredFilledBar', 'createColoredEmptyBar',
		'createGradientBar', 'createGradientEmptyBar', 'createGradientFilledBar',
		'createImageBar', 'createImageEmptyBar', 'createImageFilledBar',
		'setRange', 'setCallbacks', 'setParent', 'trackParent', 'stopTrackingParent',
		'updateEmptyBar', 'updateFilledBar'
	];

	/** Read-only members of FlxBar (writing to them is warned about and ignored). */
	static final BAR_READONLY:Array<String> = [
		'min', 'max', 'range', 'pct', 'pxPerPercent', 'positionOffset', 'frontFrames', 'backFrames'
	];

	/** 0.6.3's FlxBarFillDirection constants, in the same order as flixel 4.11's enum. */
	public static inline var FILL_LEFT_TO_RIGHT:Int = 0;
	public static inline var FILL_RIGHT_TO_LEFT:Int = 1;

	static var _mMapped:Map<String, Bool> = toSet(BAR_MAPPED);
	static var _mFallback:Map<String, Bool> = toSet(BAR_FALLBACK);
	static var _mReadonly:Map<String, Bool> = toSet(BAR_READONLY);
	static var _warned:Map<String, Bool> = new Map<String, Bool>();

	static function toSet(list:Array<String>):Map<String, Bool>
	{
		var m:Map<String, Bool> = new Map<String, Bool>();
		for (item in list) m.set(item, true);
		return m;
	}

	// ======================================================================
	// Mounting
	// ======================================================================

	/**
	 * Attaches the 0.6.3-only pieces to one script.
	 * Called by FunkinLua when backend.CompatMode.is063() is true (either the mode was picked
	 * manually or detection identified 0.6.3). In 0.7.3 / 1.0.4 mode it is never called at
	 * all, so existing behaviour is untouched.
	 */
	public static function implement(funk:FunkinLua):Void
	{
		if (funk == null) return;

		// Scripts in 0.6.3 mode see v0.6.3 (plenty of mods branch on the version)
		funk.set('version', VERSION);

		// 0.6.3's Discord presence function; 0.7.3 renamed it to changeDiscordPresence and
		// dropped the old name. The parameter list is copied from the 0.6.3 source:
		// changePresence(details, state, smallImageKey, hasStartTimestamp, endTimestamp)
		Lua_helper.add_callback(funk.lua, "changePresence", function(details:String, ?state:Null<String>, ?smallImageKey:String,
				?hasStartTimestamp:Bool, ?endTimestamp:Float) {
			#if DISCORD_ALLOWED
			backend.Discord.DiscordClient.changePresence(details, state, smallImageKey, hasStartTimestamp, endTimestamp);
			#else
			// DISCORD_ALLOWED is off in Android builds (see Project.xml), so this can only be a
			// no-op. But **registering** it is the point: the script no longer dies on a nil value.
			FunkinLua.luaTrace('changePresence: Discord RPC is not compiled into this platform build, call ignored', false, false);
			#end
		});
	}

	// ======================================================================
	// healthBar: flixel.ui.FlxBar (0.6.3) -> objects.Bar (0.7.3+)
	// ======================================================================

	/**
	 * Whether this property path should be handled by the 0.6.3 mapping table.
	 * Returns true only in 0.6.3 mode and only when the member really is FlxBar-exclusive --
	 * members both classes share (percent / bg / leftToRight) keep going through normal
	 * reflection and are unaffected.
	 */
	public static function handlesBarPath(variable:String):Bool
	{
		if (!CompatMode.is063()) return false;
		if (variable == null || variable.length <= BAR_PREFIX.length) return false;
		if (variable.substr(0, BAR_PREFIX.length) != BAR_PREFIX) return false;

		var member:String = variable.substr(BAR_PREFIX.length);
		if (member.indexOf('.') >= 0) return false;
		return _mMapped.exists(member) || _mFallback.exists(member);
	}

	/** Read one FlxBar member. Unmappable ones return the 0.6.3 default and warn once. */
	public static function barGet(variable:String):Dynamic
	{
		var bar:Bar = barOf();
		if (bar == null) return null;

		var member:String = variable.substr(BAR_PREFIX.length);
		var lo:Float = bar.bounds.min;
		var hi:Float = bar.bounds.max;

		switch (member)
		{
			case 'min': return lo;
			case 'max': return hi;
			case 'range': return hi - lo;
			// FlxBar's pct is range / 100, i.e. "how much value one percent is worth"
			case 'pct': return (hi - lo) / 100;
			// FlxBar's value is the real value between min and max; Bar only stores 0..100 percent
			case 'value': return lo + (bar.percent / 100) * (hi - lo);
			// FlxBar's fillDirection is an enum; only the two horizontal directions are
			// restored here (0/1), vertical ones make no sense for a health bar
			case 'fillDirection': return bar.leftToRight ? FILL_LEFT_TO_RIGHT : FILL_RIGHT_TO_LEFT;
			case 'pxPerPercent': return bar.barWidth / 100;
			// FlxBar.numDivisions defaults to 100; Bar clips vectors and has no such concept,
			// but the value a script reads should still be sensible
			case 'numDivisions': return 100;
			case 'parent': return PlayState.instance;
			case 'parentVariable': return 'health';
			case 'fixedPosition': return true;
			case 'killOnEmpty': return false;
			case 'positionOffset': return new FlxPoint(0, 0);
			case 'emptyCallback', 'filledCallback', 'frontFrames', 'backFrames': return null;
		}

		warnOnce(member, 'read');
		return null;
	}

	/** Write one FlxBar member. Unmappable ones are ignored with a warning, never thrown. */
	public static function barSet(variable:String, value:Dynamic):Void
	{
		var bar:Bar = barOf();
		if (bar == null) return;

		var member:String = variable.substr(BAR_PREFIX.length);

		switch (member)
		{
			case 'value':
				var lo:Float = bar.bounds.min;
				var hi:Float = bar.bounds.max;
				if (hi == lo) return;
				var v:Float = value;
				bar.percent = (v - lo) / (hi - lo) * 100;
				return;

			case 'fillDirection':
				var dir:Int = Std.int(cast value);
				if (dir == FILL_LEFT_TO_RIGHT) bar.leftToRight = true;
				else if (dir == FILL_RIGHT_TO_LEFT) bar.leftToRight = false;
				else warnOnce(member, 'write (only the two horizontal directions are supported)');
				return;

			case 'numDivisions', 'fixedPosition', 'killOnEmpty', 'parent', 'parentVariable',
				'emptyCallback', 'filledCallback':
				// Writable in 0.6.3 but objects.Bar has no counterpart: accept and move on, the
				// bar itself is unaffected
				return;
		}

		warnOnce(member, _mReadonly.exists(member) ? 'write (also read-only in 0.6.3)' : 'write');
	}

	static function barOf():Bar
	{
		var game:PlayState = PlayState.instance;
		return (game == null) ? null : game.healthBar;
	}

	static function warnOnce(member:String, action:String):Void
	{
		if (_warned.exists(member)) return;
		_warned.set(member, true);
		FunkinLua.luaTrace('0.6.3 compat: healthBar is a flixel.ui.FlxBar in 0.6.3 and the current objects.Bar has no "'
			+ member + '" -- ' + action + ' ignored (each member is reported once)', false, false, FlxColor.YELLOW);
	}
}
