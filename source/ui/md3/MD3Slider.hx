package ui.md3;

import flixel.FlxG;
import flixel.FlxSprite;
import flixel.group.FlxSpriteGroup;
import flixel.math.FlxMath;
import flixel.math.FlxPoint;
import flixel.math.FlxRect;

/** MD3 滑条，触摸和鼠标共用相机坐标、步长与数值更新路径。 */
class MD3Slider extends FlxSpriteGroup
{
	public var minV:Float;
	public var maxV:Float;
	public var step:Float;
	public var decimals:Int;
	public var value:Float;
	public var onChange:Void->Void;
	public var dragging(get, set):Bool;

	var track:FlxSprite;
	var fill:FlxSprite;
	var knob:FlxSprite;
	var knobPaw:FlxSprite;
	var trackW:Float;
	var dragTrackedId:Null<Int>;
	var mouseDragging:Bool = false;
	var pointerPoint:FlxPoint = FlxPoint.get();
	var fillRect:FlxRect = new FlxRect();

	public function new(x:Float, y:Float, w:Float, minV:Float, maxV:Float, step:Float, decimals:Int, initial:Float)
	{
		super(x, y);
		trackW = Math.max(1, w);
		this.minV = minV;
		this.maxV = Math.max(minV, maxV);
		this.step = step;
		this.decimals = decimals;

		track = new FlxSprite();
		track.pixels = MD3Rounded.createBitmap(trackW, 10, 5);
		track.color = MD3Theme.primaryContainer;
		fill = new FlxSprite();
		fill.pixels = MD3Rounded.createBitmap(trackW, 10, 5);
		fill.color = MD3Theme.primary;
		knob = new FlxSprite();
		knob.pixels = MD3Rounded.createBitmap(24, 24, 12);
		knob.color = MD3Theme.primary;
		knobPaw = new FlxSprite();
		knobPaw.pixels = MD3Rounded.createPawIcon(14);
		knobPaw.color = MD3Theme.onPrimary;
		add(track);
		add(fill);
		add(knob);
		add(knobPaw);
		value = normalized(initial);
		refresh();
	}

	function normalized(v:Float):Float
	{
		if (!Math.isFinite(v)) v = minV;
		if (step > 0) v = minV + Math.round((v - minV) / step) * step;
		return FlxMath.bound(FlxMath.roundDecimal(v, decimals), minV, maxV);
	}

	public function setValue(v:Float):Void
	{
		v = normalized(v);
		if (v == value) return;
		value = v;
		refresh();
		if (onChange != null) onChange();
	}

	function refresh():Void
	{
		var fraction:Float = maxV > minV ? FlxMath.bound((value - minV) / (maxV - minV), 0, 1) : 0;
		fillRect.set(0, 0, trackW * fraction, 10);
		fill.clipRect = fillRect;
		knob.setPosition(x + trackW * fraction - 12, y - 7);
		knobPaw.setPosition(knob.x + 5, knob.y + 5);
	}

	override function update(elapsed:Float):Void
	{
		if (!visible || alpha <= 0.01)
		{
			dragging = false;
			super.update(elapsed);
			return;
		}

		var camera = cameras[0];
		FlxG.mouse.getScreenPosition(camera, pointerPoint);
		if (FlxG.mouse.justPressed && dragTrackedId == null && overSlider(pointerPoint.x, pointerPoint.y))
			mouseDragging = true;
		if (mouseDragging)
		{
			if (FlxG.mouse.pressed) applyFromTouch(pointerPoint.x);
			else mouseDragging = false;
		}

		#if FLX_TOUCH
		var trackedFound:Bool = false;
		for (touch in FlxG.touches.list)
		{
			touch.getScreenPosition(camera, pointerPoint);
			if (dragTrackedId == null && !mouseDragging && touch.justPressed && overSlider(pointerPoint.x, pointerPoint.y))
				dragTrackedId = touch.touchPointID;
			if (dragTrackedId != null && touch.touchPointID == dragTrackedId)
			{
				trackedFound = touch.pressed;
				if (touch.pressed || touch.justReleased) applyFromTouch(pointerPoint.x);
				if (touch.justReleased) dragTrackedId = null;
			}
		}
		if (!trackedFound) dragTrackedId = null;
		#end

		refresh();
		super.update(elapsed);
	}

	function overSlider(px:Float, py:Float):Bool
	{
		var left:Float = x - cameraScrollX();
		var top:Float = y - cameraScrollY();
		return px >= left - 16 && px <= left + trackW + 16 && py >= top - 19 && py <= top + 29;
	}

	inline function cameraScrollX():Float
		return cameras[0].scroll.x * scrollFactor.x;

	inline function cameraScrollY():Float
		return cameras[0].scroll.y * scrollFactor.y;

	/** 输入为本控件相机的屏幕横坐标，供既有 OptionsState 调用。 */
	public function applyFromTouch(px:Float):Void
	{
		var fraction:Float = FlxMath.bound((px - x + cameraScrollX()) / trackW, 0, 1);
		setValue(minV + fraction * (maxV - minV));
	}

	function get_dragging():Bool
		return mouseDragging || dragTrackedId != null;

	function set_dragging(v:Bool):Bool
	{
		mouseDragging = v;
		if (!v) dragTrackedId = null;
		return v;
	}

	override function destroy():Void
	{
		pointerPoint.put();
		onChange = null;
		super.destroy();
	}
}
