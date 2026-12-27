package backend;

import flixel.FlxG;
import flixel.FlxSprite;
import flixel.group.FlxSpriteGroup;
import flixel.text.FlxText;
import flixel.util.FlxColor;

/**
 * KPS/按键统计面板(原生化常见 modchart):
 * - 四键各自计数 + 每秒按键数(KPS, 1 秒滑动窗口) + 总键数;
 * - 按下哪个键, 对应格子高亮一下; 按住期间格子持续点亮;
 * - 长按按键: 从格子里长出一根白色拖条往上走(像长条尾巴),
 *   松手后拖条脱离继续上飘并淡出。
 */
class KpsCounter extends FlxSpriteGroup
{
	static inline var TRAIL_SPEED:Float = 240;		// 拖条上飘速度(px/s)
	static inline var TRAIL_FADE:Float = 0.4;		// 松手后淡出时长(秒)
	static inline var MAX_TRAILS:Int = 8;			// 每轨同时存在的拖条上限

	var keyTexts:Array<FlxText> = [];
	var keyBgs:Array<FlxSprite> = [];
	var laneFlash:Array<Float> = [0.0, 0.0, 0.0, 0.0];
	// 由 PlayState.keysCheck 每帧喂入的按住状态(与判定用同一份 holdStates, 手机多指也一致)
	var heldNow:Array<Bool> = [false, false, false, false];
	// 面板四个格子对应的判定轨道: 默认 A/S/W/D → 左/下/上/右
	static var LANES:Array<String> = ['note_left', 'note_down', 'note_up', 'note_right'];
	var controlsRef:backend.Controls = backend.Controls.instance;

	// 拖条状态(每轨并行数组): growing=按住中正在变长
	var trails:Array<Array<FlxSprite>> = [[], [], [], []];
	var trailGrowing:Array<Bool> = [false, false, false, false];
	var trailHoldTime:Array<Float> = [0.0, 0.0, 0.0, 0.0];
	var trailFade:Array<Float> = [0.0, 0.0, 0.0, 0.0];
	var cellX:Array<Float> = [0, 0, 0, 0];
	var cellTopY:Float = 0;
	var cellW:Int = 64;

	var kpsText:FlxText;
	var totalText:FlxText;
	var counts:Array<Int> = [0, 0, 0, 0];
	var total:Int = 0;
	var recent:Array<Int> = [];
	var lastUpdateMs:Int = 0;

	public function new():Void
	{
		super();

		var cellW:Int = 64;
		this.cellW = cellW;
		var cellH:Int = 44;
		var gap:Int = 8;
		var totalW:Int = cellW * 4 + gap * 3;

		// 位置: 默认右下角 + 用户偏移(延迟与连击校准页可拖拽)
		var offX:Int = 0;
		var offY:Int = 0;
		if (ClientPrefs.data.kpsCounterOffset != null && ClientPrefs.data.kpsCounterOffset.length >= 2)
		{
			offX = ClientPrefs.data.kpsCounterOffset[0];
			offY = ClientPrefs.data.kpsCounterOffset[1];
		}
		var x0:Int = Std.int(FlxG.width - totalW - 16) + offX;
		var y0:Int = Std.int(FlxG.height - cellH * 2 - gap - 76) + offY;
		cellTopY = y0;

		var labels:Array<String> = ['A', 'S', 'W', 'D'];
		for (i in 0...4)
		{
			var cx:Float = x0 + i * (cellW + gap);
			cellX[i] = cx + 12;
			var bg:FlxSprite = new FlxSprite(cx, y0).makeGraphic(cellW, cellH, 0x88202026);
			add(bg);
			keyBgs.push(bg);
			var t:FlxText = new FlxText(cx, y0, cellW, labels[i] + '\n0', 14);
			t.setFormat(Paths.font('zhongwen.ttf'), 14, 0xFFFFFFFF, flixel.text.FlxTextAlign.CENTER);
			t.y = y0 + (cellH - t.height) * 0.5;
			add(t);
			keyTexts.push(t);
		}

		var y1:Int = y0 + cellH + gap;
		var kbg:FlxSprite = new FlxSprite(x0, y1).makeGraphic(cellW * 2 - gap, cellH, 0x88202026);
		add(kbg);
		kpsText = new FlxText(x0, y1, cellW * 2 - gap, 'KPS\n0', 14);
		kpsText.setFormat(Paths.font('zhongwen.ttf'), 14, 0xFFFFFFFF, flixel.text.FlxTextAlign.CENTER);
		kpsText.y = y1 + (cellH - kpsText.height) * 0.5;
		add(kpsText);

		var tx0:Int = x0 + cellW * 2 - gap + gap;
		var tbg:FlxSprite = new FlxSprite(tx0, y1).makeGraphic(cellW * 2, cellH, 0x88202026);
		add(tbg);
		totalText = new FlxText(tx0, y1, cellW * 2, 'total\n0', 14);
		totalText.setFormat(Paths.font('zhongwen.ttf'), 14, 0xFFFFFFFF, flixel.text.FlxTextAlign.CENTER);
		totalText.y = y1 + (cellH - totalText.height) * 0.5;
		add(totalText);
	}

	/** PlayState.keysCheck 每帧调用: 第 lane 轨当前是否按住(与判定共用 holdStates) */
	public function setHeld(lane:Int, v:Bool):Void
	{
		if (lane >= 0 && lane < 4) heldNow[lane] = v;
	}

	public function onKeyPress(lane:Int):Void
	{
		if (lane < 0 || lane > 3) return;
		counts[lane]++;
		total++;
		recent.push(FlxG.game.ticks);
		laneFlash[lane] = 0.18;	// 按键时格子亮一下
		refresh();
	}

	function refresh():Void
	{
		var labels:Array<String> = ['A', 'S', 'W', 'D'];
		for (i in 0...4)
			keyTexts[i].text = labels[i] + '\n' + counts[i];
		totalText.text = 'total\n' + total;
	}

	/** 生成一根新拖条(轨 i) */
	function spawnTrail(i:Int):Void
	{
		var arr:Array<FlxSprite> = trails[i];
		if (arr.length >= MAX_TRAILS)
		{
			// 满了就移除最老的一根
			var old:FlxSprite = arr.shift();
			if (old != null) { remove(old, true); old.destroy(); }
		}
		var tr:FlxSprite = new FlxSprite(cellX[i], cellTopY).makeGraphic(cellW - 24, 8, 0xFFFFFFFF);
		tr.alpha = 0.85;
		add(tr);
		arr.push(tr);
	}

	override function update(elapsed:Float):Void
	{
		super.update(elapsed);
		// KPS: 1 秒滑动窗口, 每 0.25s 刷一次显示
		var now:Int = FlxG.game.ticks;
		while (recent.length > 0 && now - recent[0] > 1000) recent.shift();
		if (now - lastUpdateMs >= 250)
		{
			lastUpdateMs = now;
			kpsText.text = 'KPS\n' + recent.length;
		}

		for (i in 0...4)
		{
			var held:Bool = heldNow[i];

			// ===== 拖条逻辑 =====
			if (held && !trailGrowing[i])
			{
				// 长按开始: 新出一根拖条
				trailGrowing[i] = true;
				trailHoldTime[i] = 0;
				trailFade[i] = 0;
				spawnTrail(i);
			}
			else if (!held && trailGrowing[i])
			{
				// 松手: 停止生长, 开始上飘淡出
				trailGrowing[i] = false;
				trailFade[i] = TRAIL_FADE;
			}

			if (trailGrowing[i])
			{
				trailHoldTime[i] += elapsed;
				var h:Float = Math.min(trailHoldTime[i] * TRAIL_SPEED * 0.5, FlxG.height);
				var arr:Array<FlxSprite> = trails[i];
				if (arr.length > 0)
				{
					var tr:FlxSprite = arr[arr.length - 1];
					// 底部贴格子顶, 向上变长
					tr.scale.y = Math.max(1, h / 8);
					tr.updateHitbox();
					tr.y = cellTopY - h;
					tr.x = cellX[i];
				}
			}
			else
			{
				// 松手后: 整根上飘 + 淡出
				if (trailFade[i] > 0)
				{
					trailFade[i] -= elapsed;
					var arr:Array<FlxSprite> = trails[i];
					for (tr in arr)
					{
						tr.y -= TRAIL_SPEED * elapsed;
						tr.alpha = Math.max(0, 0.85 * (trailFade[i] / TRAIL_FADE));
					}
					if (trailFade[i] <= 0)
					{
						for (tr in arr) { remove(tr, true); tr.destroy(); }
						arr.resize(0);
					}
				}
			}

			// ===== 格子高亮 =====
			if (laneFlash[i] > 0) laneFlash[i] = Math.max(0, laneFlash[i] - elapsed);
			var bg:FlxSprite = keyBgs[i];
			if (bg == null) continue;
			if (held || laneFlash[i] > 0)
			{
				bg.color = 0xFF7FD8BE;	// 高亮色
				bg.alpha = 0.95;
			}
			else
			{
				bg.color = 0xFF202026;
				bg.alpha = 0.882;
			}
		}
	}
}
