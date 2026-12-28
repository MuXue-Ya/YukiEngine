package mobile.controls;

import flixel.FlxG;
import flixel.tweens.FlxEase;
import flixel.tweens.FlxTween;
import flixel.util.FlxColor;
import flixel.util.FlxDestroyUtil;

import openfl.display.BitmapData;
import openfl.display.Shape;
import openfl.display.GradientType;
import openfl.geom.Matrix;

import mobile.backend.MobileUtil;
import mobile.backend.flixel.TouchButton;
import mobile.backend.flixel.input.TouchInputManager;
import mobile.backend.flixel.input.TouchInputID;
import objects.StrumNote;

/**
 * Hitbox... HIT (Now with smooth gradients!)
 * @author StarNova (Cream.BR)
 */
class MobileHitbox extends TouchInputManager
{
	public var buttons:Array<TouchButton> = [];
	public var extraButtons(default, set):Int = 0;
	
	public var buttonLeft:TouchButton;
	public var buttonDown:TouchButton;
	public var buttonUp:TouchButton;
	public var buttonRight:TouchButton;
	
	public var buttonAction:TouchButton;
	public var buttonActionTwo:TouchButton;

	private final alphaTarget:Float = 0.38;
	private var laneTouchTop:Int = 0;
	private var laneTouchHeight:Int = 0;
	
	private var _cachedGraphics:Map<String, flixel.graphics.FlxGraphic> = new Map();

	public function new():Void
	{
		super();
		createHitbox();
		scrollFactor.set();
	}

	private function set_extraButtons(value:Int):Int
	{
		if (value != extraButtons)
		{
			extraButtons = value;
			createHitbox();
		}
		return extraButtons;
	}

	/** 第 i 轨(0=左 1=下 2=上 3=右)本次按下的真实触屏时刻(ms), 0 表示未知 */
	public function pressWallOf(i:Int):Int
	{
		if (i < 0 || i >= buttons.length || buttons[i] == null) return 0;
		return buttons[i].pressWall;
	}

	public function createHitbox():Void
	{
		for (btn in buttons)
		{
			if (btn != null)
			{
				FlxTween.cancelTweensOf(btn); 
				
				remove(btn);
				FlxDestroyUtil.destroy(btn);
			}
		}
		buttons = [];
		buttonAction = null;
		buttonActionTwo = null;

		var hasExtraButtons:Bool = extraButtons > 0;
		var hitboxY:Int = hasExtraButtons ? Std.int(FlxG.height * 0.25) : 0;
		var hitboxHeight:Int = hasExtraButtons ? Std.int(FlxG.height * 0.75) : FlxG.height;
		laneTouchTop = hitboxY;
		laneTouchHeight = hitboxHeight;
		var extraHeight:Int = hasExtraButtons ? Std.int(FlxG.height * 0.25) : 0;

		var buttonWidth:Int = Std.int(FlxG.width / 4);
		var mainData = [
			{color: 0xFF00FF, ids: [TouchInputID.NOTE_LEFT]},
			{color: 0x00FFFF, ids: [TouchInputID.NOTE_DOWN]},
			{color: 0x00FF00, ids: [TouchInputID.NOTE_UP]},
			{color: 0xFF0000, ids: [TouchInputID.NOTE_RIGHT]}
		];
		
		for (i in 0...mainData.length) {
			var btn = createHint(i * buttonWidth, hitboxY, buttonWidth, hitboxHeight, mainData[i].color, mainData[i].ids);
			add(btn);
			buttons.push(btn);
		}

		buttonLeft  = buttons[0];
		buttonDown  = buttons[1];
		buttonUp    = buttons[2];
		buttonRight = buttons[3];

		if (hasExtraButtons)
		{
			if (extraButtons == 2)
			{
				buttonAction = createHint(0, 0, Std.int(FlxG.width / 2), extraHeight, 0xFFFF00, [TouchInputID.NONE]);
				buttonActionTwo = createHint(Std.int(FlxG.width / 2), 0, Std.int(FlxG.width / 2), extraHeight, 0x800080, [TouchInputID.NONE]);
				
				add(buttonAction);
				buttons.push(buttonAction);
				add(buttonActionTwo);
				buttons.push(buttonActionTwo);
			}
			else if (extraButtons == 1)
			{
				buttonAction = createHint(0, 0, FlxG.width, extraHeight, 0xFFFF00, [TouchInputID.NONE]);
				
				add(buttonAction);
				buttons.push(buttonAction);
			}
		}

		refreshMappedButtons();
	}

	/** Keep touch lanes centered on visible receptors, leaving the unrelated screen area inactive. */
	public function alignToStrums(strums:Array<StrumNote>):Void
	{
		if (strums == null || strums.length < 4 || buttons.length < 4 || laneTouchHeight <= 0) return;

		var laneCenters:Array<{lane:Int, x:Float}> = [];
		for (lane in 0...4)
		{
			var strum:StrumNote = strums[lane];
			if (strum == null) return;
			laneCenters.push({lane: lane, x: strum.x + strum.width * 0.5});
		}
		laneCenters.sort(function(a, b) return a.x < b.x ? -1 : (a.x > b.x ? 1 : 0));

		for (i in 0...laneCenters.length)
		{
			var center:Float = laneCenters[i].x;
			var leftGap:Float = i == 0 ? laneCenters[1].x - center : center - laneCenters[i - 1].x;
			var rightGap:Float = i == laneCenters.length - 1 ? center - laneCenters[i - 1].x : laneCenters[i + 1].x - center;
			var nearestGap:Float = Math.max(1, Math.min(leftGap, rightGap));
			var receptorWidth:Float = strums[laneCenters[i].lane].width;
			var zoneWidth:Float = Math.min(nearestGap * 0.94, Math.max(receptorWidth * 1.25, nearestGap * 0.74));
			var left:Float = center - zoneWidth * 0.5;
			var right:Float = center + zoneWidth * 0.5;
			left = Math.max(0, Math.min(FlxG.width, left));
			right = Math.max(left + 1, Math.min(FlxG.width, right));

			var btn:TouchButton = buttons[laneCenters[i].lane];
			btn.x = left;
			btn.y = laneTouchTop;
			btn.setGraphicSize(Std.int(Math.ceil(right - left)), laneTouchHeight);
			btn.updateHitbox();
		}
	}

	private function createHint(X:Float, Y:Float, Width:Int, Height:Int, Color:FlxColor, IDs:Array<TouchInputID>):TouchButton
	{
		var hint:TouchButton = new TouchButton(X, Y, IDs);
		
		var graphicKey:String = Width + "x" + Height + "_" + Color;
		var bgGraphic:flixel.graphics.FlxGraphic = _cachedGraphics.get(graphicKey);
		
		if (bgGraphic == null || bgGraphic.bitmap == null) {
			var shape:Shape = new Shape();
			var matrix:Matrix = new Matrix();
			
			matrix.createGradientBox(Width, Height, Math.PI / 2, 0, 0);

			var colors:Array<Int> = [Color, Color];
			var alphas:Array<Float> = [0.0, 0.55];
			var ratios:Array<Int> = [0, 255];

			shape.graphics.beginGradientFill(GradientType.LINEAR, colors, alphas, ratios, matrix);
			shape.graphics.drawRect(0, 0, Width, Height);
			shape.graphics.endFill();

			var bitmap:BitmapData = new BitmapData(Width, Height, true, 0x00000000);
			bitmap.draw(shape);
			
			bgGraphic = FlxG.bitmap.add(bitmap, false, "hitbox_" + graphicKey);
			bgGraphic.persist = true;
			bgGraphic.destroyOnNoUse = false; 
			
			_cachedGraphics.set(graphicKey, bgGraphic);
		}
		
		hint.loadGraphic(bgGraphic);
		hint.solid = hint.moves = false;
		hint.immovable = true;
		hint.scrollFactor.set();
		hint.alpha = 0.00001;

		if (!ClientPrefs.data.invisibleHitbox) {
			var hintTween:FlxTween = null;
			hint.onDown.callback = function() {
				if (hintTween != null) hintTween.cancel();
				
				hintTween = FlxTween.tween(hint, {alpha: alphaTarget}, 0.075, {
					ease: FlxEase.circInOut,
					onComplete: function(_) { hintTween = null; }
				});
			}
			
			hint.onUp.callback = function() {
				if (hintTween != null) hintTween.cancel();
				
				hintTween = FlxTween.tween(hint, {alpha: 0.00001}, 0.15, {
					ease: FlxEase.circInOut,
					onComplete: function(_) { hintTween = null; }
				});
			}
			
			hint.onOut.callback = hint.onUp.callback;
		}

		#if FLX_DEBUG
		hint.ignoreDrawDebug = true;
		#end
		
		return hint;
	}
	
	override public function update(elapsed:Float):Void
	{
		super.update(elapsed);
		MobileUtil.setControlsState(this, buttons);
	}

	override function destroy():Void
	{
		super.destroy();

		for (btn in buttons)
			FlxDestroyUtil.destroy(btn);
			
		for (key in _cachedGraphics.keys()) {
			var graphic = _cachedGraphics.get(key);
			FlxG.bitmap.remove(graphic);
			graphic.destroy();
		}
		_cachedGraphics.clear();
	}
}
