package objects;

#if ACHIEVEMENTS_ALLOWED
import openfl.events.Event;
import openfl.geom.Matrix;
import flash.display.BitmapData;
import openfl.Lib;

import ui.md3.MD3Theme;

class AchievementPopup extends openfl.display.Sprite {
	public var onFinish:Void->Void = null;
	var alphaTween:FlxTween;
	var lastScale:Float = 1;
	public function new(achieve:String, onFinish:Void->Void)
	{
		super();

		// ===== 卡片底: 与游戏内 MD3 深色卡片同款 =====
		var W:Float = 440;
		var H:Float = 132;
		graphics.beginFill(MD3Theme.surfaceContainer, 0.97);
		graphics.drawRoundRect(0, 0, W, H, 22, 22);
		graphics.endFill();
		graphics.lineStyle(2, MD3Theme.outline, 0.9);
		graphics.drawRoundRect(1, 1, W - 2, H - 2, 22, 22);
		graphics.lineStyle(1, MD3Theme.primaryContainer, 0.8);
		graphics.moveTo(16, 1.5);
		graphics.lineTo(W - 16, 1.5);

		// 图标底卡
		graphics.lineStyle();
		graphics.beginFill(MD3Theme.primaryContainer, 1);
		graphics.drawRoundRect(16, 18, 96, 96, 22, 22);
		graphics.endFill();

		// ===== 成就图标 =====
		var graphic = null;
		var hasAntialias:Bool = ClientPrefs.data.antialiasing;
		var image:String = 'achievements/$achieve';

		var achievement:Achievement = null;
		if(Achievements.exists(achieve)) achievement = Achievements.get(achieve);

		#if MODS_ALLOWED
		var lastMod = Mods.currentModDirectory;
		if(achievement != null) Mods.currentModDirectory = achievement.mod != null ? achievement.mod : '';
		#end

		if(Paths.fileExists('images/$image-pixel.png', IMAGE))
		{
			graphic = Paths.image('$image-pixel', false);
			hasAntialias = false;
		}
		else graphic = Paths.image(image, false);

		#if MODS_ALLOWED
		Mods.currentModDirectory = lastMod;
		#end

		if(graphic == null) graphic = Paths.image('unknownMod', false);

		if(graphic != null && graphic.bitmap != null)
		{
			var bmpImg = graphic.bitmap;
			var iconSize:Float = 80;
			graphics.beginBitmapFill(bmpImg, new Matrix(iconSize / bmpImg.width, 0, 0, iconSize / bmpImg.height, 24, 26), false, hasAntialias);
			graphics.drawRect(24, 26, iconSize, iconSize);
		}

		// ===== 文案 =====
		var name:String = 'Unknown';
		var desc:String = 'Description not found';
		if(achievement != null)
		{
			if(achievement.name != null) name = achievement.name;
			if(achievement.description != null)  desc = achievement.description;
		}

		drawLine('成就解锁', 130, 22, 13, MD3Theme.primary, 290);
		drawLine(name, 130, 42, 19, MD3Theme.onSurface, 290);
		drawLine(desc, 130, 76, 12, MD3Theme.onSurfaceVariant, 290);
		graphics.lineStyle();
		graphics.beginFill(MD3Theme.primary, 0.9);
		graphics.drawEllipse(W - 50, 20, 20, 14);
		graphics.drawCircle(W - 52, 16, 3.6);
		graphics.drawCircle(W - 44, 11, 3.6);
		graphics.drawCircle(W - 34, 11, 3.6);
		graphics.drawCircle(W - 26, 16, 3.6);
		graphics.endFill();
		graphics.endFill();

		// other stuff
		FlxG.stage.addEventListener(Event.RESIZE, onResize);
		addEventListener(Event.ENTER_FRAME, update);

		FlxG.game.addChild(this); //Don't add it below mouse, or it will disappear once the game changes states

		// fix scale
		lastScale = (FlxG.stage.stageHeight / FlxG.height);
		this.x = 20 * lastScale;
		this.y = -130 * lastScale;
		this.scaleX = lastScale;
		this.scaleY = lastScale;
		intendedY = 20;
	}

	var bitmaps:Array<BitmapData> = [];

	// 用一段文字生成位图并画到卡片上(宽度超限自动横向压缩)
	function drawLine(str:String, x:Float, y:Float, size:Int, color:Int, maxW:Float):Void
	{
		var t:FlxText = new FlxText(0, 0, 0, str, size);
		t.setFormat(Paths.font('zhongwen.ttf'), size, color, LEFT);
		t.text = str;
		t.updateHitbox();
		if(t.graphic == null || t.graphic.bitmap == null) return;

		var sc:Float = (t.width > maxW && t.width > 0) ? maxW / t.width : 1;
		var bd:BitmapData = t.graphic.bitmap.clone();
		bitmaps.push(bd);
		graphics.beginBitmapFill(bd, new Matrix(sc, 0, 0, 1, x, y), false, false);
		graphics.drawRect(x, y, Math.ceil(t.width * sc), t.height);

		// 源贴图用完即释放(克隆体在弹窗结束时统一释放)
		var src:BitmapData = t.graphic.bitmap;
		t.graphic = null;
		src.dispose();
		t.destroy();
	}

	var lerpTime:Float = 0;
	var countedTime:Float = 0;
	var timePassed:Float = -1;
	public var intendedY:Float = 0;

	function update(e:Event)
	{
		if(timePassed < 0) 
		{
			timePassed = Lib.getTimer();
			return;
		}

		var time = Lib.getTimer();
		var elapsed:Float = (time - timePassed) / 1000;
		timePassed = time;
		//trace('update called! $elapsed');

		if(elapsed >= 0.5) return; //most likely passed through a loading

		countedTime += elapsed;
		if(countedTime < 3)
		{
			lerpTime = Math.min(1, lerpTime + elapsed);
			y = ((FlxEase.elasticOut(lerpTime) * (intendedY + 130)) - 130) * lastScale;
		}
		else
		{
			y -= FlxG.height * 2 * elapsed * lastScale;
			if(y <= -130 * lastScale)
				destroy();
		}
	}

	private function onResize(e:Event)
	{
		var mult = (FlxG.stage.stageHeight / FlxG.height);
		scaleX = mult;
		scaleY = mult;

		x = (mult / lastScale) * x;
		y = (mult / lastScale) * y;
		lastScale = mult;
	}

	public function destroy()
	{
		Achievements._popups.remove(this);
		//trace('destroyed achievement, new count: ' + Achievements._popups.length);

		if (FlxG.game.contains(this))
		{
			FlxG.game.removeChild(this);
		}
		FlxG.stage.removeEventListener(Event.RESIZE, onResize);
		removeEventListener(Event.ENTER_FRAME, update);
		deleteClonedBitmaps();
	}

	function deleteClonedBitmaps()
	{
		for (clonedBitmap in bitmaps)
		{
			if(clonedBitmap != null)
			{
				clonedBitmap.dispose();
				clonedBitmap.disposeImage();
			}
		}
		bitmaps = null;
	}
}
#end