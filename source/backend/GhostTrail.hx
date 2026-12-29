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

	// Lua 的 bfRows/gfRows/ddRows 等价物: key = 角色实例, 内层 key = strumTime,
	// value = [frameName, offsetX, offsetY]; rowTimes 记录写入时刻, 等价 runTimer 清键。
	static var rows:Map<Character, Map<Float, Array<Dynamic>>> = new Map();
	static var rowTimes:Map<Character, Map<Float, Int>> = new Map();
	static inline var ROW_TTL_MS:Int = 1000;	// 原版 runTimer 默认 1 秒后清键

	/** 玩家命中(boyfriend) */
	public static function onPlayerSing(char:Character, strumTime:Float):Void
	{
		if (!enabled || char == null || !char.exists) return;
		var groupKey:String = (PlayState.instance != null && char == PlayState.instance.gf) ? 'gf'
			: ((PlayState.instance != null && char == PlayState.instance.dad) ? 'dad' : 'boyfriend');
		spawnFor(char, groupKey, strumTime);
	}

	/** 对手命中(dad / gfNote 时为 gf) */
	public static function onOpponentSing(char:Character, strumTime:Float):Void
	{
		if (!enabled || char == null || !char.exists) return;
		spawnFor(char, char == PlayState.instance.gf ? 'gf' : 'dad', strumTime);
	}

	static function spawnFor(char:Character, groupKey:String, strumTime:Float):Void
	{
		var ps:PlayState = PlayState.instance;
		if (ps == null || ps.endingSong) return;

		// 原版语义: 缓存按 strumTime 键(boyfriendName..strumTime), 只有同一 strumTime 的
		// 第二颗音符(双押/和弦)命中时 rows[key] 才有值, 才出残影; 单击不出。
		// runTimer 约 1 秒后清除该键, 这里用记录时刻 + TTL 等价。
		var now:Int = FlxG.game.ticks;
		var charRows:Map<Float, Array<Dynamic>> = rows.get(char);
		if (charRows != null)
		{
			var prev:Array<Dynamic> = charRows.get(strumTime);
			var times:Map<Float, Int> = rowTimes.get(char);
			var recorded:Null<Int> = (times != null) ? times.get(strumTime) : null;
			if (prev != null && recorded != null && now - recorded < ROW_TTL_MS)
				spawnGhost(char, prev, groupKey);
		}

		// 记录当前动作, 供同一 strumTime 的下一颗音符出残影(frameName 去掉末尾 3 位 + offsets)
		var frameName:String = currentFrameName(char);
		if (frameName == null) return;
		if (frameName.length > 3) frameName = frameName.substr(0, frameName.length - 3);
		if (charRows == null) { charRows = new Map(); rows.set(char, charRows); }
		charRows.set(strumTime, [frameName, char.offset.x, char.offset.y]);
		var times:Map<Float, Int> = rowTimes.get(char);
		if (times == null) { times = new Map(); rowTimes.set(char, times); }
		times.set(strumTime, now);
	}

	static function currentFrameName(char:Character):String
	{
		if (char.isAnimateAtlas) return null;	// Atlas 角色无 frameName, 与 Lua 同样取不到, 跳过
		return char.animation != null ? char.animation.frameName : null;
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
			var idx:Int = ps.members.indexOf(group);
			if (idx >= 0) ps.insert(idx, ghost);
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
		rows.clear();
		rowTimes.clear();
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
		// 帧集合复用: 与角色同图集时直接引用, 不重复解析
		var needReload:Bool = (frames == null || frames != char.frames);
		if (needReload && char.imageFile != null && char.imageFile.length > 0)
		{
			var graphic:flixel.graphics.FlxGraphic = Paths.image(char.imageFile);
			if (graphic == null) return false;
			frames = Paths.getSparrowAtlas(char.imageFile);
			if (frames == null) return false;
		}
		else if (char.frames != null && frames == null)
		{
			frames = char.frames;
		}
		if (frames == null) return false;

		// 每次按新的 prefix 重建动画, 防止对象池复用旧动作的 'trail' 帧列表
		var animName:String = data[0];
		animation.addByPrefix('trail', animName, 24, false);
		if (animation.getByName('trail') == null) return false;
		animation.play('trail', true);

		setGraphicSize(Std.int(char.width / Math.max(0.0001, char.scale.x) * char.scale.x), Std.int(char.height / Math.max(0.0001, char.scale.y) * char.scale.y));
		scale.set(char.scale.x, char.scale.y);
		updateHitbox();
		setPosition(char.x, char.y);
		offset.set(data[1], data[2]);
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

		alpha = baseAlpha * char.alpha;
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
