package substates;

import flixel.math.FlxPoint;
import flixel.group.FlxSpriteGroup;
import ui.md3.MD3Theme;
import ui.md3.FrostPanel;
import ui.md3.MD3Rounded;

/** 自由游戏/最终曲结算页；所有视觉元素固定绘制在 camOther。 */
class SongResultSubState extends MusicBeatSubstate
{
	var songName:String;
	var score:Int;
	var misses:Int;
	var accuracy:Float;
	var rating:String;
	var continueCallback:Void->Void;
	var finished:Bool = false;
	var inputArmed:Bool = false;
	var entryTime:Float = 0;
	var visuals:FlxSpriteGroup;
	var panel:FlxSprite;
	var continueButton:FlxSprite;
	var pointerPoint:FlxPoint = FlxPoint.get();
	var animTime:Float = 0;
	static inline var INPUT_GUARD:Float = 0.22;
	static inline var INTRO_TIME:Float = 0.24;

	public function new(songName:String, score:Int, misses:Int, accuracy:Float, rating:String, onContinue:Void->Void)
	{
		this.songName = songName;
		this.score = score;
		this.misses = misses;
		this.accuracy = accuracy;
		this.rating = rating;
		this.continueCallback = onContinue;
		super();
	}

	override function create():Void
	{
		var cam:FlxCamera = (PlayState.instance != null && PlayState.instance.camOther != null)
			? PlayState.instance.camOther : FlxG.cameras.list[FlxG.cameras.list.length - 1];

		var shade:FlxSprite = new FlxSprite().makeGraphic(FlxG.width, FlxG.height, MD3Theme.scrim);
		shade.alpha = 0.68;
		shade.scrollFactor.set();
		shade.cameras = [cam];
		add(shade);

		var w:Float = Math.max(240, Math.min(780, FlxG.width - 32));
		var h:Float = Math.max(220, Math.min(460, FlxG.height - 32));
		var x:Float = (FlxG.width - w) * 0.5;
		var y:Float = (FlxG.height - h) * 0.5;
		var compact:Bool = h < 390;
		var horizontalStats:Bool = w >= 650 && !compact;

		visuals = new FlxSpriteGroup();
		visuals.alpha = 0;
		visuals.directAlpha = true;
		visuals.origin.set(FlxG.width * 0.5, FlxG.height * 0.5);
		visuals.cameras = [cam];
		add(visuals);

		panel = new FlxSprite(x, y);
		panel.pixels = FrostPanel.skin(w, h, MD3Theme.CORNER_XL);
		panel.color = MD3Theme.surfaceContainer;
		panel.alpha = FrostPanel.cardAlpha(1);
		panel.cameras = [cam];
		visuals.add(panel);
		var panelEars:FlxSprite = new FlxSprite(x + w / 2 - 27, y - 21);
		panelEars.pixels = MD3Rounded.createCatEars(54, 22);
		panelEars.color = MD3Theme.primary;
		panelEars.cameras = [cam];
		visuals.add(panelEars);

		var titleSize:Int = compact ? 26 : MD3Theme.TYPE_DISPLAY;
		var titleY:Float = y + (compact ? 16 : 24);
		var markSize:Int = compact ? 30 : 38;
		var mark:FlxSprite = new FlxSprite(x + 30, titleY + 4).loadGraphic(MD3Rounded.createPawIcon(markSize));
		mark.color = MD3Theme.primary;
		addVisual(mark, cam);

		var title:FlxText = new FlxText(x + 72, titleY, w - 104, '本曲完成', titleSize);
		title.setFormat(Paths.font('zhongwen.ttf'), titleSize, MD3Theme.onSurface);
		addVisual(title, cam);

		var songY:Float = y + (compact ? 54 : 72);
		var shownSong:String = (songName == null || songName.length == 0) ? '—' : songName;
		var song:FlxText = new FlxText(x + 32, songY, w - 64, shownSong, MD3Theme.TYPE_BODY);
		song.setFormat(Paths.font('zhongwen.ttf'), MD3Theme.TYPE_BODY, MD3Theme.onSurfaceVariant);
		addVisual(song, cam);

		var separatorY:Float = y + (compact ? 88 : 108);
		var separator:FlxSprite = new FlxSprite(x + 28, separatorY).makeGraphic(Std.int(Math.max(1, w - 56)), 2, MD3Theme.outlineVariant);
		addVisual(separator, cam);

		var statTop:Float = separatorY + (compact ? 14 : 18);
		var buttonH:Float = compact ? 46 : 52;
		var buttonY:Float = y + h - (compact ? 58 : 64);
		var hintY:Float = buttonY - (compact ? 25 : 28);
		var statBottom:Float = hintY - 10;
		var side:Float = 28;
		var gap:Float = compact ? 10 : 14;
		var statsH:Float = Math.max(42, (statBottom - statTop - (horizontalStats ? 0 : gap)) / (horizontalStats ? 1 : 2));
		var count:Int = horizontalStats ? 4 : 2;
		var statW:Float = (w - side * 2 - gap * (count - 1)) / count;
		var labels:Array<String> = ['得分', '准确率', '失误', '评价'];
		var values:Array<String> = [Std.string(score), formatAccuracy(accuracy), Std.string(misses), (rating == null || rating.length == 0) ? '—' : rating];
		var colors:Array<Int> = [MD3Theme.primaryContainer, MD3Theme.secondaryContainer, MD3Theme.errorContainer, MD3Theme.tertiaryContainer];
		var textColors:Array<Int> = [MD3Theme.onPrimaryContainer, MD3Theme.onSecondaryContainer, MD3Theme.error, MD3Theme.onTertiaryContainer];
		for (i in 0...4)
		{
			var col:Int = horizontalStats ? i : i % 2;
			var row:Int = horizontalStats ? 0 : Std.int(i / 2);
			var sx:Float = x + side + col * (statW + gap);
			var sy:Float = statTop + row * (statsH + gap);
			addStat(cam, sx, sy, statW, statsH, labels[i], values[i], colors[i], textColors[i], compact);
		}

		var hint:FlxText = new FlxText(x + 28, hintY, w - 56, '点击按钮或按确认继续', MD3Theme.TYPE_LABEL);
		hint.setFormat(Paths.font('zhongwen.ttf'), MD3Theme.TYPE_LABEL, MD3Theme.onSurfaceVariant, CENTER);
		addVisual(hint, cam);

		var bw:Float = Math.min(260, w - 64);
		continueButton = new FlxSprite((FlxG.width - bw) * 0.5, buttonY);
		continueButton.pixels = MD3Rounded.createBitmap(bw, buttonH, buttonH * 0.5);
		continueButton.color = MD3Theme.primary;
		continueButton.cameras = [cam];
		visuals.add(continueButton);

		var btnText:FlxText = new FlxText(continueButton.x + 12, continueButton.y, bw - 24, '继续', MD3Theme.TYPE_BODY);
		btnText.setFormat(Paths.font('zhongwen.ttf'), MD3Theme.TYPE_BODY, MD3Theme.onPrimary, CENTER);
		btnText.y = continueButton.y + (buttonH - btnText.height) * 0.5;
		addVisual(btnText, cam);

		super.create();
	}

	function addVisual(sprite:FlxSprite, cam:FlxCamera):Void
	{
		sprite.scrollFactor.set();
		sprite.cameras = [cam];
		visuals.add(sprite);
	}

	function addStat(cam:FlxCamera, x:Float, y:Float, w:Float, h:Float, label:String, value:String, color:Int, textColor:Int, compact:Bool):Void
	{
		var card:FlxSprite = new FlxSprite(x, y);
		card.pixels = FrostPanel.skin(w, h, MD3Theme.CORNER_LG);
		card.color = color;
		addVisual(card, cam);

		var labelSize:Int = compact ? 11 : MD3Theme.TYPE_LABEL;
		var valueSize:Int = compact ? 18 : MD3Theme.TYPE_TITLE;
		var labelText:FlxText = new FlxText(x + 8, y + Math.max(5, h * 0.18), w - 16, label, labelSize);
		labelText.setFormat(Paths.font('zhongwen.ttf'), labelSize, textColor, CENTER);
		addVisual(labelText, cam);
		var valueText:FlxText = new FlxText(x + 6, y + h * 0.48, w - 12, value, valueSize);
		valueText.setFormat(Paths.font('zhongwen.ttf'), valueSize, textColor, CENTER);
		addVisual(valueText, cam);
	}

	function formatAccuracy(value:Float):String
	{
		if (Math.isNaN(value) || !Math.isFinite(value)) return '0%';
		var p:Float = Math.max(0, Math.min(1, value)) * 100;
		return Std.string(Math.round(p * 100) / 100) + '%';
	}

	override function update(elapsed:Float):Void
	{
		super.update(elapsed);
		if (finished) return;

		entryTime += elapsed;
		animTime += elapsed;
		var intro:Float = Math.min(1, animTime / INTRO_TIME);
		// 只动结果页自身卡片，不触碰 PlayState 的任何 camera。
		visuals.alpha = intro;
		var scale:Float = 0.96 + 0.04 * intro;
		visuals.scale.set(scale, scale);
		// directAlpha 让 group 淡入可控；面板仍保留 FrostPanel 的基准透明度。
		panel.alpha = FrostPanel.cardAlpha(1) * intro;

		if (!inputArmed)
		{
			if (entryTime >= INPUT_GUARD && animTime >= INTRO_TIME && !controls.pressed('accept') && !pointerHeld()) inputArmed = true;
			return;
		}

		if (controls.ACCEPT)
		{
			continueNow();
			return;
		}
		if (FlxG.mouse.justPressed)
		{
			FlxG.mouse.getScreenPosition(continueButton.cameras[0], pointerPoint);
			if (pointInButton(pointerPoint.x, pointerPoint.y)) continueNow();
			return;
		}
		for (touch in FlxG.touches.list)
		{
			if (!touch.justPressed) continue;
			touch.getScreenPosition(continueButton.cameras[0], pointerPoint);
			if (pointInButton(pointerPoint.x, pointerPoint.y)) continueNow();
			break;
		}
	}

	function pointerHeld():Bool
	{
		if (FlxG.mouse.pressed) return true;
		for (touch in FlxG.touches.list)
			if (touch.pressed) return true;
		return false;
	}

	function pointInButton(px:Float, py:Float):Bool
	{
		return px >= continueButton.x && px <= continueButton.x + continueButton.width
			&& py >= continueButton.y && py <= continueButton.y + continueButton.height;
	}

	function continueNow():Void
	{
		if (finished) return;
		finished = true;
		FlxG.sound.play(Paths.sound('confirmMenu'));
		var cb:Void->Void = continueCallback;
		continueCallback = null;
		// 不调用 close(): PlayState 的 transitioning/persistentUpdate 由 endSong 管理，
		// 直接交由 callback 切换到菜单，避免 closeSubState 触发 onResume/音乐恢复。
		if (cb != null) cb();
	}

	override function destroy():Void
	{
		continueCallback = null;
		if (pointerPoint != null)
		{
			pointerPoint.put();
			pointerPoint = null;
		}
		super.destroy();
	}
}
