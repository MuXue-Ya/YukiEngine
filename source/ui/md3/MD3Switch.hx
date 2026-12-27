package ui.md3;

import flixel.FlxG;
import flixel.FlxSprite;
import flixel.group.FlxSpriteGroup;
import flixel.math.FlxMath;

/**
 * 自绘 MD3 开关(药丸轨道 + 圆形滑块), 纯位图绘制, 不用引擎部件。
 */
class MD3Switch extends FlxSpriteGroup
{
	public var on(default, set):Bool = false;
	public var onToggle:Bool->Void = null;

	var track:FlxSprite;
	var trackFill:FlxSprite;
	var knob:FlxSprite;
	var check:FlxSprite;
	static inline var TRACK_W:Int = 64;
	static inline var TRACK_H:Int = 32;
	static inline var KNOB:Int = 26;

	public function new(x:Float, y:Float, initial:Bool = false, ?onToggle:Bool->Void)
	{
		super(x, y);
		this.onToggle = onToggle;
		track = new FlxSprite(0, 0);
		track.pixels = MD3Rounded.createBitmap(TRACK_W, TRACK_H, TRACK_H >> 1);
		track.color = MD3Theme.outline;
		trackFill = new FlxSprite(2, 2);
		trackFill.pixels = MD3Rounded.createBitmap(TRACK_W - 4, TRACK_H - 4, (TRACK_H - 4) / 2);
		knob = new FlxSprite(3, 3);
		knob.pixels = MD3Rounded.createBitmap(KNOB, KNOB, KNOB >> 1);
		check = new FlxSprite();
		var checkBitmap = new openfl.display.BitmapData(14, 14, true, 0);
		var shape = new openfl.display.Shape();
		shape.graphics.lineStyle(2, 0xFFFFFF, 1);
		shape.graphics.moveTo(2, 7);
		shape.graphics.lineTo(6, 11);
		shape.graphics.lineTo(12, 3);
		checkBitmap.draw(shape, null, null, null, null, true);
		check.pixels = checkBitmap;
		add(track);
		add(trackFill);
		add(knob);
		add(check);
		on = initial;
		knob.x = x + (on ? TRACK_W - KNOB - 3 : 3);
		check.setPosition(knob.x + 6, knob.y + 6);
	}

	function set_on(v:Bool):Bool
	{
		on = v;
		track.color = v ? MD3Theme.primary : MD3Theme.outline;
		trackFill.color = v ? MD3Theme.primary : MD3Theme.surfaceContainerHigh;
		knob.color = v ? MD3Theme.onPrimary : MD3Theme.outline;
		check.color = MD3Theme.primary;
		check.visible = v;
		return v;
	}

	override function update(elapsed:Float)
	{
		// 组内子精灵坐标是绝对坐标(add时已偏移), 目标位置必须加上组偏移, 否则会被画到屏幕最左边
		var targetX:Float = x + (on ? (TRACK_W - KNOB - 3) : 3);
		knob.x = flixel.math.FlxMath.lerp(targetX, knob.x, Math.exp(-elapsed * 16));
		knob.y = y + 3;
		check.setPosition(knob.x + 6, knob.y + 6);
		check.visible = on;
		super.update(elapsed);
	}

	public function toggle():Void
	{
		on = !on;
		if (onToggle != null) onToggle(on);
	}
}
