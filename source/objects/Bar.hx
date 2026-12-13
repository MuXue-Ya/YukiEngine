package objects;

import flixel.math.FlxRect;
import openfl.display.BitmapData;
import openfl.geom.Rectangle;

class Bar extends FlxSpriteGroup
{
	public var leftBar:FlxSprite;
	public var rightBar:FlxSprite;
	public var bg:FlxSprite;
	public var valueFunction:Void->Float = null;
	public var percent(default, set):Float = 0;
	public var bounds:Dynamic = {min: 0, max: 1};
	public var leftToRight(default, set):Bool = true;
	public var barCenter(default, null):Float = 0;

	// 渐变: 进度条从左端 gradientFrom 渐变到右端 gradientTo(对手 -> 玩家)
	public var gradientEnabled(default, null):Bool = false;
	public var gradientFrom(default, null):FlxColor = FlxColor.WHITE;
	public var gradientTo(default, null):FlxColor = FlxColor.WHITE;
	var _lastLeftColor:FlxColor = FlxColor.WHITE;

	// you might need to change this if you want to use a custom bar
	public var barWidth(default, set):Int = 1;
	public var barHeight(default, set):Int = 1;
	public var barOffset:FlxPoint = new FlxPoint(3, 3);

	public function new(x:Float, y:Float, image:String = 'healthBar', valueFunction:Void->Float = null, boundX:Float = 0, boundY:Float = 1)
	{
		super(x, y);
		
		this.valueFunction = valueFunction;
		setBounds(boundX, boundY);
		
		bg = new FlxSprite().loadGraphic(Paths.image(image));
		bg.antialiasing = ClientPrefs.data.antialiasing;
		barWidth = Std.int(bg.width - 6);
		barHeight = Std.int(bg.height - 6);

		leftBar = new FlxSprite().makeGraphic(Std.int(bg.width), Std.int(bg.height), FlxColor.WHITE);
		//leftBar.color = FlxColor.WHITE;
		leftBar.antialiasing = antialiasing = ClientPrefs.data.antialiasing;

		rightBar = new FlxSprite().makeGraphic(Std.int(bg.width), Std.int(bg.height), FlxColor.WHITE);
		rightBar.color = FlxColor.BLACK;
		rightBar.antialiasing = ClientPrefs.data.antialiasing;

		add(leftBar);
		add(rightBar);
		add(bg);
		regenerateClips();
	}

	public var enabled:Bool = true;
	override function update(elapsed:Float) {
		if(!enabled)
		{
			super.update(elapsed);
			return;
		}

		if(valueFunction != null)
		{
			var value:Null<Float> = FlxMath.remapToRange(FlxMath.bound(valueFunction(), bounds.min, bounds.max), bounds.min, bounds.max, 0, 100);
			percent = (value != null ? value : 0);
		}
		else percent = 0;
		super.update(elapsed);
	}
	
	public function setBounds(min:Float, max:Float)
	{
		bounds.min = min;
		bounds.max = max;
	}

	public function setColors(left:FlxColor = null, right:FlxColor = null)
	{
		if (left != null)
		{
			_lastLeftColor = left;
			if (gradientEnabled)
			{
				gradientFrom = left;
				applyGradient();
			}
			else leftBar.color = left;
		}
		if (right != null)
			rightBar.color = right;
	}

	/**
	 * 打开渐变: 整条进度条被画成 from -> to 的横向渐变,
	 * 所以填充部分会随着进度从 from 慢慢露出 to 的颜色。
	 */
	public function setGradient(from:FlxColor, to:FlxColor)
	{
		gradientFrom = from;
		gradientTo = to;
		gradientEnabled = true;
		applyGradient();
	}

	/** 关掉渐变, 还原成纯色染色 */
	public function clearGradient()
	{
		if (!gradientEnabled) return;
		gradientEnabled = false;
		if (leftBar == null || bg == null) return;

		leftBar.makeGraphic(Std.int(bg.width), Std.int(bg.height), FlxColor.WHITE);
		leftBar.antialiasing = ClientPrefs.data.antialiasing;
		leftBar.color = _lastLeftColor;
		regenerateClips();
	}

	function applyGradient()
	{
		if (leftBar == null || bg == null) return;

		var w:Int = Std.int(bg.width);
		var h:Int = Std.int(bg.height);
		if (w < 2 || h < 1) return;

		var from:FlxColor = leftToRight ? gradientFrom : gradientTo;
		var to:FlxColor = leftToRight ? gradientTo : gradientFrom;

		var data:BitmapData = new BitmapData(w, h, true, 0x00000000);
		var column:Rectangle = new Rectangle(0, 0, 1, h);
		for (x in 0...w)
		{
			column.x = x;
			data.fillRect(column, FlxColor.interpolate(from, to, x / (w - 1)));
		}

		// 换掉贴图, 渐变已经画进像素, 所以把染色关掉避免相乘变暗
		leftBar.pixels = data;
		leftBar.color = FlxColor.WHITE;
		regenerateClips();
	}

	public function updateBar()
	{
		if(leftBar == null || rightBar == null) return;

		leftBar.setPosition(bg.x, bg.y);
		rightBar.setPosition(bg.x, bg.y);

		var leftSize:Float = 0;
		if(leftToRight) leftSize = FlxMath.lerp(0, barWidth, percent / 100);
		else leftSize = FlxMath.lerp(0, barWidth, 1 - percent / 100);

		leftBar.clipRect.width = leftSize;
		leftBar.clipRect.height = barHeight;
		leftBar.clipRect.x = barOffset.x;
		leftBar.clipRect.y = barOffset.y;

		rightBar.clipRect.width = barWidth - leftSize;
		rightBar.clipRect.height = barHeight;
		rightBar.clipRect.x = barOffset.x + leftSize;
		rightBar.clipRect.y = barOffset.y;

		barCenter = leftBar.x + leftSize + barOffset.x;

		// flixel is retarded
		leftBar.clipRect = leftBar.clipRect;
		rightBar.clipRect = rightBar.clipRect;
	}

	public function regenerateClips()
	{
		if(leftBar != null)
		{
			leftBar.setGraphicSize(Std.int(bg.width), Std.int(bg.height));
			leftBar.updateHitbox();
			leftBar.clipRect = new FlxRect(0, 0, Std.int(bg.width), Std.int(bg.height));
		}
		if(rightBar != null)
		{
			rightBar.setGraphicSize(Std.int(bg.width), Std.int(bg.height));
			rightBar.updateHitbox();
			rightBar.clipRect = new FlxRect(0, 0, Std.int(bg.width), Std.int(bg.height));
		}
		updateBar();
	}

	private function set_percent(value:Float)
	{
		var doUpdate:Bool = false;
		if(value != percent) doUpdate = true;
		percent = value;

		if(doUpdate) updateBar();
		return value;
	}

	private function set_leftToRight(value:Bool)
	{
		if (leftToRight == value) return value;
		leftToRight = value;
		if (gradientEnabled) applyGradient();
		else updateBar();
		return value;
	}

	private function set_barWidth(value:Int)
	{
		barWidth = value;
		regenerateClips();
		return value;
	}

	private function set_barHeight(value:Int)
	{
		barHeight = value;
		regenerateClips();
		return value;
	}
}