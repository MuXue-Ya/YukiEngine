package backend;

import flixel.FlxG;
import flixel.FlxSprite;
import flixel.util.FlxColor;
import objects.Character;

/**
 * 角色残影(原生化 doubleNoteFade, 原 script by CJRed#6258 / Kaite#1102):
 * 角色(玩家/对手/GF)每次唱歌时在其身后生成一张同动作的染色幻影,
 * 染色取角色血条颜色(提亮+50), hardlight 混合, 0.75 秒线性淡出后回收。
 * 相比 Lua 版: 无 Lua 虚拟机开销、幻影复用对象池、按角色实例工作(多角色场景通用),
 * 不再用 strumTime 字符串当 key, 直接以"角色实例 + 当前动作"驱动。
 */
@:allow(backend.GhostSprite)
class GhostTrail
{
	static var pool:Array<GhostSprite> = [];
	static inline var POOL_MAX:Int = 24;
	/** 同一角色同一动作的最短再生间隔(ms), 防止密集谱面幻影叠爆 */
	static inline var MIN_INTERVAL_MS:Int = 90;

	public static var enabled(get, never):Bool;
	static function get_enabled():Bool
	{
		return ClientPrefs.data.scriptFeaturesGhostTrail;
	}

	/** 角色唱箭头时调用(玩家命中/对手命中都会走 PlayState 的对应回调) */
	public static function onSing(char:Character, lane:Int):Void
	{
		if (!enabled || char == null || !char.exists) return;
		if (char.animOffsets == null) return;

		var animName:String = char.getAnimationName();
		if (animName == null || animName.length == 0) return;

		var now:Int = FlxG.game.ticks;
		var last:Null<Int> = _lastPlay.get(char);
		if (last != null && now - last < MIN_INTERVAL_MS) return;
		_lastPlay.set(char, now);

		var ghost:GhostSprite = null;
		if (pool.length > 0)
			ghost = pool.pop();
		if (ghost == null)
			ghost = new GhostSprite();

		ghost.setupFrom(char, animName);
		FlxG.state.add(ghost);
		ghost.play(0.75);

		// 相机脉冲(与原 Lua 一致)
		cameraPulse(PlayState.curStage);
	}

	/** 相机脉冲(与 Lua 一致: game zoom +0.015, hud zoom +0.03; 特殊舞台只 +0.015/+0.015) */
	public static function cameraPulse(stage:String):Void
	{
		if (!enabled) return;
		var s:String = stage.toLowerCase();
		if (s == 'who' || s == 'voting' || s == 'nuzzus' || s == 'idk') return;
		if (FlxG.camera == null) return;
		FlxG.camera.zoom += 0.015;
		if (PlayState.instance != null && PlayState.instance.camHUD != null)
			PlayState.instance.camHUD.zoom += (s == 'cargo' || s == 'finalem') ? 0.015 : 0.03;
	}

	static var _lastPlay:Map<Character, Int> = new Map();

	public static function reset():Void
	{
		_lastPlay.clear();
		for (g in pool) g.destroy();
		pool.resize(0);
	}
}

class GhostSprite extends FlxSprite
{
	var life:Float = 0;
	var lifeMax:Float = 0.75;
	var baseAlpha:Float = 0.8;

	public function new():Void
	{
		super();
		moves = false;
		active = true;
	}

	public function setupFrom(char:Character, animName:String):Void
	{
		// 复用角色的 frames 引用(同贴图零加载), 动画列表整组拷贝
		frames = char.frames;
		animation.copyFrom(char.animation);
		scale.set(char.scale.x, char.scale.y);
		updateHitbox();
		setPosition(char.x, char.y);
		offset.set(char.offset.x, char.offset.y);
		flipX = char.flipX;
		flipY = char.flipY;
		antialiasing = char.antialiasing;
		visible = char.visible;
		alpha = baseAlpha * char.alpha;
		color = ghostColorOf(char);
		animation.play(animName, true);
	}

	inline function ghostColorOf(char:Character):FlxColor
	{
		var arr:Array<Int> = char.healthColorArray;
		if (arr == null || arr.length < 3) return 0xFFFFFFFF;
		var r:Int = Std.int(Math.min(arr[0] + 50, 255));
		var g:Int = Std.int(Math.min(arr[1] + 50, 255));
		var b:Int = Std.int(Math.min(arr[2] + 50, 255));
		return FlxColor.fromRGB(r, g, b);
	}

	public function play(fadeTime:Float):Void
	{
		lifeMax = fadeTime;
		life = fadeTime;
		visible = true;
		active = true;
	}

	override function update(elapsed:Float):Void
	{
		super.update(elapsed);
		if (life > 0)
		{
			life -= elapsed;
			alpha = baseAlpha * (Math.max(0, life) / lifeMax);
			if (life <= 0) recycleSelf();
		}
	}

	function recycleSelf():Void
	{
		visible = false;
		active = false;
		if (FlxG.state != null) FlxG.state.remove(this, true);
		if (backend.GhostTrail.pool.length < backend.GhostTrail.POOL_MAX)
			backend.GhostTrail.pool.push(this);
		else
			destroy();
	}

	override function destroy():Void
	{
		if (animation != null) { animation.destroy(); animation = null; }
		super.destroy();
	}
}
