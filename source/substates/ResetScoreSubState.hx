package substates;

import backend.WeekData;
import backend.Highscore;
import flixel.FlxCamera;
import flixel.FlxG;
import flixel.FlxBasic;
import flixel.FlxSprite;
import flixel.math.FlxPoint;
import flixel.text.FlxText;
import flixel.text.FlxText.FlxTextAlign;
import objects.HealthIcon;
import ui.md3.MD3Theme;
import ui.md3.MD3Rounded;

/** MD3 confirmation dialog for clearing song or week scores. */
class ResetScoreSubState extends MusicBeatSubstate
{
	var icon:HealthIcon;
	var song:String;
	var difficulty:Int;
	var week:Int;
	var character:String;
	var finished:Bool = false;
	var resetButton:FlxSprite;
	var cancelButton:FlxSprite;
	var resetLabel:FlxText;
	var cancelLabel:FlxText;
	var selected:Int = 0; // Cancel is the first option and remains the safe default.
	var uiCamera:FlxCamera;
	var pointerPoint:FlxPoint = FlxPoint.get();

	// Week -1 = Freeplay
	public function new(song:String, difficulty:Int, character:String, week:Int = -1)
	{
		this.song = song;
		this.difficulty = difficulty;
		this.week = week;
		this.character = character;
		super();
	}

	override public function create():Void
	{
		super.create();
		var w:Float = FlxG.width;
		var h:Float = FlxG.height;
		createUiCamera();
		var scrim:FlxSprite = new FlxSprite().makeGraphic(Std.int(w), Std.int(h), MD3Theme.scrim);
		scrim.alpha = 0.62;
		addUi(scrim);

		var panelW:Float = Math.min(640, w - 32);
		if (panelW < 256) panelW = Math.max(1, w - 16);
		var panelH:Float = Math.min(344, Math.max(280, h - 32));
		var panelX:Float = (w - panelW) * 0.5;
		var panelY:Float = (h - panelH) * 0.5;
		var panel:FlxSprite = new FlxSprite(panelX, panelY);
		panel.pixels = MD3Rounded.createBitmap(panelW, panelH, MD3Theme.CORNER_XL);
		panel.color = MD3Theme.surfaceContainer;
		addUi(panel);
		var panelEars:FlxSprite = new FlxSprite(panelX + panelW / 2 - 26, panelY - 20);
		panelEars.pixels = MD3Rounded.createCatEars(52, 22);
		panelEars.color = MD3Theme.primary;
		addUi(panelEars);

		var heading:FlxText = new FlxText(panelX + 28, panelY + 28, panelW - 56, '重置成绩？', MD3Theme.TYPE_TITLE);
		heading.setFormat(Paths.font('zhongwen.ttf'), MD3Theme.TYPE_TITLE, MD3Theme.onSurface, FlxTextAlign.CENTER);
		addUi(heading);

		var targetName:String = song;
		if (week > -1)
			targetName = WeekData.weeksLoaded.get(WeekData.weeksList[week]).weekName;
		var kind:String = week == -1 ? '歌曲' : '周目';
		var detail:String = kind + '：' + targetName + '\n难度：' + Difficulty.getString(difficulty) + '\n\n此操作会清除该项的成绩记录。';
		var detailX:Float = panelX + 32;
		var detailY:Float = panelY + 82;
		var detailWidth:Float = panelW - 64;
		var detailAlign:FlxTextAlign = FlxTextAlign.CENTER;
		if (week == -1 && character != null && character.length > 0)
		{
			detailX = panelX + 112;
			detailY = panelY + 100;
			detailWidth = panelW - 144;
			detailAlign = FlxTextAlign.LEFT;
		}
		var detailText:FlxText = new FlxText(detailX, detailY, detailWidth, detail, MD3Theme.TYPE_BODY);
		detailText.setFormat(Paths.font('zhongwen.ttf'), MD3Theme.TYPE_BODY, MD3Theme.onSurfaceVariant, detailAlign);
		detailText.wordWrap = true;
		detailText.alignment = detailAlign;
		addUi(detailText);

		if (week == -1 && character != null && character.length > 0)
		{
			icon = new HealthIcon(character);
			icon.setGraphicSize(Std.int(icon.width * 0.6));
			icon.updateHitbox();
			icon.setPosition(panelX + 36, panelY + 130);
			addUi(icon);
		}

		var buttonH:Float = 56;
		var gap:Float = 12;
		var buttonW:Float = Math.min(224, (panelW - 68 - gap) * 0.5);
		if (buttonW < 72) buttonW = 72;
		var buttonY:Float = panelY + panelH - 76;
		var leftX:Float = (w - buttonW * 2 - gap) * 0.5;
		cancelButton = makeButton(leftX, buttonY, buttonW, buttonH);
		cancelLabel = makeLabel(cancelButton, '取消');
		resetButton = makeButton(leftX + buttonW + gap, buttonY, buttonW, buttonH);
		resetLabel = makeLabel(resetButton, '重置成绩');
		refreshSelection();
	}

	function createUiCamera():Void
	{
		uiCamera = new FlxCamera(0, 0, FlxG.width, FlxG.height, 1);
		uiCamera.bgColor.alpha = 0;
		FlxG.cameras.add(uiCamera, false);
		cameras = [uiCamera];
	}

	function addUi<T:FlxBasic>(object:T):T
	{
		object.cameras = [uiCamera];
		add(object);
		return object;
	}

	function makeButton(x:Float, y:Float, width:Float, height:Float):FlxSprite
	{
		var button:FlxSprite = new FlxSprite(x, y);
		button.pixels = MD3Rounded.createBitmap(width, height, height * 0.5);
		button.color = MD3Theme.secondaryContainer;
		addUi(button);
		return button;
	}

	function makeLabel(button:FlxSprite, value:String):FlxText
	{
		var label:FlxText = new FlxText(button.x + 6, button.y, button.width - 12, value, MD3Theme.TYPE_BODY);
		label.setFormat(Paths.font('zhongwen.ttf'), MD3Theme.TYPE_BODY, MD3Theme.onSecondaryContainer, FlxTextAlign.CENTER);
		label.y = button.y + (button.height - label.height) * 0.5;
		addUi(label);
		return label;
	}

	function refreshSelection():Void
	{
		if (cancelButton == null || resetButton == null) return;
		cancelButton.color = selected == 0 ? MD3Theme.primary : MD3Theme.secondaryContainer;
		cancelLabel.color = selected == 0 ? MD3Theme.onPrimary : MD3Theme.onSecondaryContainer;
		resetButton.color = selected == 1 ? MD3Theme.error : MD3Theme.errorContainer;
		resetLabel.color = selected == 1 ? MD3Theme.onError : MD3Theme.error;
	}

	override public function update(elapsed:Float):Void
	{
		if (!finished)
		{
			if (controls.UI_LEFT_P || controls.UI_RIGHT_P)
			{
				selected = 1 - selected;
				refreshSelection();
				FlxG.sound.play(Paths.sound('scrollMenu'));
			}
			if (controls.BACK) finish(false);
			else if (controls.ACCEPT) finish(selected == 1);

			FlxG.mouse.getScreenPosition(uiCamera, pointerPoint);
			if (!finished && FlxG.mouse.justPressed)
			{
				if (pointIn(pointerPoint.x, pointerPoint.y, cancelButton)) finish(false);
				else if (pointIn(pointerPoint.x, pointerPoint.y, resetButton)) finish(true);
			}
			if (!finished)
			{
				var point:FlxPoint = FlxPoint.get();
				for (touch in FlxG.touches.list)
				{
					if (!touch.justPressed) continue;
					touch.getScreenPosition(uiCamera, point);
					if (pointIn(point.x, point.y, cancelButton)) finish(false);
					else if (pointIn(point.x, point.y, resetButton)) finish(true);
					if (finished) break;
				}
				point.put();
			}
		}
		super.update(elapsed);
	}

	function pointIn(x:Float, y:Float, button:FlxSprite):Bool
	{
		return button != null && x >= button.x && x <= button.x + button.width && y >= button.y && y <= button.y + button.height;
	}

	function finish(reset:Bool):Void
	{
		if (finished) return;
		finished = true;
		if (reset)
		{
			if (week == -1) Highscore.resetSong(song, difficulty);
			else Highscore.resetWeek(WeekData.weeksList[week], difficulty);
		}
		FlxG.sound.play(Paths.sound(reset ? 'confirmMenu' : 'cancelMenu'));
		close();
	}

	override function destroy():Void
	{
		if (pointerPoint != null)
		{
			pointerPoint.put();
			pointerPoint = null;
		}
		if (uiCamera != null)
		{
			var ownedCamera:FlxCamera = uiCamera;
			uiCamera = null;
			super.destroy();
			if (FlxG.cameras.list.indexOf(ownedCamera) >= 0) FlxG.cameras.remove(ownedCamera, true);
			else ownedCamera.destroy();
			return;
		}
		super.destroy();
	}
}
