package backend;

import flixel.FlxG;
import flixel.FlxSprite;
import flixel.util.FlxColor;
import openfl.display.BlendMode;
import objects.Character;

/**
 * 角色残影(原生化 doubleNoteFade, 原 script by CJRed#6258 / Kaite#1102)。
 * 严格按原 Lua 语义逐项还原:
 *   1) 触发: 玩家/对手每次命中【非长条】音符时, 为对应角色生成一个残影(可多个并存, 不去重);
 *   2) 动作: 播放的是该角色【上一个动作】(首唱无残影, 与 Lua 的 rows 缓存一致);
 *   3) 外观: 重新用角色 imageFile 加载图集, 复制上一个动作的 frameName/offset,
 *      scale/flip/antialiasing/visible/color(血条色+50)/alpha(0.8×角色alpha) 全部复制;
 *   4) 混合: hardlight;
 *   5) 层级: 插到该角色所属组(boyfriendGroup/dadGroup/gfGroup)之下(与
 *      setObjectOrder(group-0.1) 取整后的效果一致 —— 残影画在角色身后);
 *   6) 消亡: 0.75 秒线性淡出后从场景移除并回收进对象池;
 *   7) 相机: game.zoom+0.015, camHUD.zoom+0.03(特殊舞台 who/voting/nuzzus/idk 不脉冲;
 *      cargo/finalem 只 +0.015)。
 * 与 Lua 版的差异仅在: 不经过 Lua 虚拟机/字符串键/定时器, 用对象池复用幽灵实例。
 */
@:allow(backend.GhostSprite)
class GhostTrail
{
	static var pool:Array<GhostSprite> = [];
	static inline var POOL_MAX:Int = 48;
	static inline var FADE_TIME:Float = 0.75;
	static inline var BASE_ALPHA:Float = 0.8;

	public static var enabled(get, never):Bool;
	static function get_enabled():Bool
	{
		return ClientPrefs.data.scriptFeaturesGhostTrail;
	}

	// 每个"上一动作"缓存(Lua 的 bfRows/gfRows/ddRows 等价物):
	// key = 角色实例, value = [frameName, offsetX, offsetY]
	static var lastAnim:Map<Character, Array<Dynamic>> = new Map();

	/** 玩家命中(boyfriend) */
	public static function onPlayerSing(char:Character, lane:Int):Void
	{
		if (!enabled || char == null || !char.exists) return;
		spawnFor(char, groupFor(char), lane);
	}

	/** 对手命中(dad / gfNote 时为 gf) */
	public static function onOpponentSing(char:Character, lane:Int):Void
	{
		if (!enabled || char == null || !char.exists) return;
		spawnFor(char, groupFor(char), lane);
	}

	static function groupFor(char:Character):String
	{
		var ps:PlayState = PlayState.instance;
		if (ps != null)
		{
			if (char == ps.gf) return 'gf';
			if (char == ps.boyfriend) return 'boyfriend';
		}
		return 'dad';
	}

	static function spawnFor(char:Character, groupKey:String, lane:Int):Void
	{
		var ps:PlayState = PlayState.instance;
		if (ps == null || ps.endingSong) return;

		// 直接复制角色当前帧，避免依赖“上一动作缓存/图集 prefix”导致玩家和对手都不出残影。
		spawnGhost(char, null, groupKey);
	}

	static function currentFrameName(char:Character):String
	{
		if (char.isAnimateAtlas) return null;	// Atlas 角色无 frameName, 与 Lua 同样取不到, 跳过
		var anim = char.animation;
		if (anim == null || anim.curAnim == null) return null;
		return anim.curAnim.name;
	}

	static function spawnGhost(char:Character, data:Array<Dynamic>, groupKey:String):Void
	{
		var ps:PlayState = PlayState.instance;
		if (ps == null) return;

		var ghost:GhostSprite = null;
		if (pool.length > 0) ghost = pool.pop();
		if (ghost == null) ghost = new GhostSprite();
		if (!ghost.setupFrom(char, data)) { ghost.visible = false; pool.push(ghost); return; }

		// 层级: 插到该角色所属组之下(setObjectOrder(group-0.1) 的等价效果)
		var group:flixel.group.FlxSpriteGroup = switch (groupKey)
		{
			case 'boyfriend': ps.boyfriendGroup;
			case 'gf': ps.gfGroup;
			case _: ps.dadGroup;
		};
		if (group != null)
		{
			var idx:Int = ps.members.indexOf(group) + 1;
			if (idx > 0 && idx <= ps.length) ps.insert(idx, ghost);
			else ps.add(ghost);
		}
		else ps.add(ghost);

		ghost.startFade(FADE_TIME);

		// 相机脉冲(与原版一致)
		cameraPulse(PlayState.curStage);
	}

	public static function cameraPulse(stage:String):Void
	{
		if (!enabled) return;
		var s:String = stage != null ? stage.toLowerCase() : '';
		if (s == 'who' || s == 'voting' || s == 'nuzzus' || s == 'idk') return;
		if (FlxG.camera != null) FlxG.camera.zoom += 0.015;
		if (PlayState.instance != null && PlayState.instance.camHUD != null)
			PlayState.instance.camHUD.zoom += (s == 'cargo' || s == 'finalem') ? 0.015 : 0.03;
	}

	/** 歌曲切换时清缓存与池 */
	public static function reset():Void
	{
		lastAnim.clear();
		for (g in pool) g.realDestroy();
		pool.resize(0);
	}
}

class GhostSprite extends FlxSprite
{
	var life:Float = 0;
	var lifeMax:Float = 0.75;
	var baseAlpha:Float = 0.8;
	var inPool:Bool = false;

	public function new():Void
	{
		super();
		moves = false;
		active = false;
		visible = false;
		blend = BlendMode.HARDLIGHT;
	}

	/** 用角色 imageFile 重建图集并应用上一个动作; 失败返回 false(与 Lua 加载失败兜底一致) */
	public function setupFrom(char:Character, data:Array<Dynamic>):Bool
	{
		inPool = false;
		if (char == null) return false;

		// 直接复用角色当前帧：同时支持 Sparrow 与 AnimateAtlas，不再重建动画或重新读图集。
		frames = char.frames;
		if (frames == null)
		{
			if (char.pixels == null || char.pixels.width <= 0 || char.pixels.height <= 0) return false;
			loadGraphic(char.pixels, true);
			animation.frameIndex = char.animation != null ? char.animation.frameIndex : 0;
		}
		else
		{
			animation.play(char.getAnimationName(), true);
		}

		if (char.animation != null) animation.frameIndex = char.animation.frameIndex;

		width = char.width;
		height = char.height;
		setPosition(char.x, char.y);
		offset.copyFrom(char.offset);
		scrollFactor.copyFrom(char.scrollFactor);
		cameras = char.cameras;
		flipX = char.flipX;
		flipY = char.flipY;
		antialiasing = char.antialiasing;
		visible = char.visible;

		// 血条色 +50(原版 rgbToHex: min(v+50,255))
		var arr:Array<Int> = char.healthColorArray;
		if (arr != null && arr.length >= 3)
		{
			var r:Int = Std.int(Math.min(arr[0] + 50, 255));
			var g:Int = Std.int(Math.min(arr[1] + 50, 255));
			var b:Int = Std.int(Math.min(arr[2] + 50, 255));
			color = FlxColor.fromRGB(r, g, b);
		}
		else color = 0xFFFFFFFF;

		alpha = char.alpha;
		return true;
	}

	public function startFade(time:Float):Void
	{
		lifeMax = time;
		life = time;
		active = true;
		visible = true;
	}

	override function update(elapsed:Float):Void
	{
		super.update(elapsed);
		if (life > 0)
		{
			life -= elapsed;
			// 线性淡出(doTweenAlpha 'linear' 等价)
			alpha = baseAlpha * Math.max(0, life / lifeMax);
			if (life <= 0) recycleSelf();
		}
	}

	function recycleSelf():Void
	{
		visible = false;
		active = false;
		if (FlxG.state != null) FlxG.state.remove(this, true);
		if (!inPool && backend.GhostTrail.pool.length < backend.GhostTrail.POOL_MAX)
		{
			inPool = true;
			backend.GhostTrail.pool.push(this);
		}
		else
			realDestroy();
	}

	public function realDestroy():Void
	{
		inPool = true;	// 防再次入池
		destroy();
	}

	override function destroy():Void
	{
		// 池化时只清动画列表, 保留 frames 引用供下次复用
		super.destroy();
	}
}
