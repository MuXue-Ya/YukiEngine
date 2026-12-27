package backend;

import flixel.FlxG;
import flixel.group.FlxSpriteGroup;
import flixel.text.FlxText;
import flixel.util.FlxColor;

/**
 * KPS/按键统计面板(原生化常见 modchart):
 * 四键各自计数 + 每秒按键数(KPS, 滑动 1 秒窗口) + 总键数。
 * 布局参考截图: 上面 4 个键位格子, 下面 KPS / total 两格。
 * 仅显示玩家实际按键(ghost tap 也算), 手柄/触屏统一走 Controls。
 */
class KpsCounter extends FlxSpriteGroup
{
	var keyTexts:Array<FlxText> = [];
	var kpsText:FlxText;
	var totalText:FlxText;
	var counts:Array<Int> = [0, 0, 0, 0];
	var total:Int = 0;
	/** 最近 1 秒内的按键时间戳(ms) */
	var recent:Array<Int> = [];
	var lastUpdateMs:Int = 0;

	public function new():Void
	{
		super();

		var cellW:Int = 64;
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

		var labels:Array<String> = ['A', 'S', 'W', 'D'];
		for (i in 0...4)
		{
			var cx:Int = x0 + i * (cellW + gap);
			var bg:flixel.FlxSprite = new flixel.FlxSprite(cx, y0).makeGraphic(cellW, cellH, 0x88202026);
			add(bg);
			var t:FlxText = new FlxText(cx, y0, cellW, labels[i] + '\n0', 14);
			t.setFormat(Paths.font('zhongwen.ttf'), 14, 0xFFFFFFFF, flixel.text.FlxTextAlign.CENTER);
			t.y = y0 + (cellH - t.height) * 0.5;
			add(t);
			keyTexts.push(t);
		}

		var y1:Int = y0 + cellH + gap;
		var kbg:flixel.FlxSprite = new flixel.FlxSprite(x0, y1).makeGraphic(cellW * 2 - gap, cellH, 0x88202026);
		add(kbg);
		kpsText = new FlxText(x0, y1, cellW * 2 - gap, 'KPS\n0', 14);
		kpsText.setFormat(Paths.font('zhongwen.ttf'), 14, 0xFFFFFFFF, flixel.text.FlxTextAlign.CENTER);
		kpsText.y = y1 + (cellH - kpsText.height) * 0.5;
		add(kpsText);

		var tx0:Int = x0 + cellW * 2 - gap + gap;
		var tbg:flixel.FlxSprite = new flixel.FlxSprite(tx0, y1).makeGraphic(cellW * 2, cellH, 0x88202026);
		add(tbg);
		totalText = new FlxText(tx0, y1, cellW * 2, 'total\n0', 14);
		totalText.setFormat(Paths.font('zhongwen.ttf'), 14, 0xFFFFFFFF, flixel.text.FlxTextAlign.CENTER);
		totalText.y = y1 + (cellH - totalText.height) * 0.5;
		add(totalText);
	}

	public function onKeyPress(lane:Int):Void
	{
		if (lane < 0 || lane > 3) return;
		counts[lane]++;
		total++;
		recent.push(FlxG.game.ticks);
		refresh();
	}

	function refresh():Void
	{
		for (i in 0...4)
			keyTexts[i].text = ['A', 'S', 'W', 'D'][i] + '\n' + counts[i];
		totalText.text = 'total\n' + total;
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
	}
}
