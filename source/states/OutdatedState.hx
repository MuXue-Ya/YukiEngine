package states;

import flixel.FlxG;
import flixel.FlxSprite;
import flixel.math.FlxPoint;
import flixel.text.FlxText;
import flixel.text.FlxText.FlxTextAlign;
import ui.md3.MD3Theme;
import ui.md3.MD3Rounded;

/** Friendly update notice that preserves update-link and proceed-anyway actions. */
class OutdatedState extends MusicBeatState
{
	public static var leftState:Bool = false;
	var updateButton:FlxSprite;
	var proceedButton:FlxSprite;
	var busy:Bool = false;

	override function create():Void
	{
		super.create();
		var w:Float = FlxG.width;
		var h:Float = FlxG.height;
		var bg:FlxSprite = new FlxSprite().makeGraphic(Std.int(w), Std.int(h), MD3Theme.surfaceDim);
		add(bg);

		var panelW:Float = Math.min(900, w - 32);
		if (panelW < 1) panelW = w;
		var panelH:Float = Math.min(500, h - 32);
		if (panelH < 280) panelH = Math.max(1, h - 16);
		var px:Float = (w - panelW) * 0.5;
		var py:Float = (h - panelH) * 0.5;
		var panel:FlxSprite = new FlxSprite(px, py);
		panel.pixels = MD3Rounded.createBitmap(panelW, panelH, MD3Theme.CORNER_XL);
		panel.color = MD3Theme.surfaceContainer;
		add(panel);
		var panelEars:FlxSprite = new FlxSprite(px + panelW / 2 - 26, py - 20);
		panelEars.pixels = MD3Rounded.createCatEars(52, 22);
		panelEars.color = MD3Theme.primary;
		add(panelEars);

		var marker:FlxSprite = new FlxSprite(px + 28, py + 26);
		marker.pixels = MD3Rounded.createPawIcon(32);
		marker.color = MD3Theme.primary;
		add(marker);
		var title:FlxText = new FlxText(px + 72, py + 24, panelW - 104, '发现可用更新', MD3Theme.TYPE_TITLE);
		title.setFormat(Paths.font('zhongwen.ttf'), MD3Theme.TYPE_TITLE, MD3Theme.onSurface);
		add(title);
		var divider:FlxSprite = new FlxSprite(px + 28, py + 68).makeGraphic(Std.int(panelW - 56), 2, MD3Theme.outlineVariant);
		add(divider);

		var details:String = '当前版本：' + MainMenuState.psychEngineVersion + '\n建议更新至：' + TitleState.updateVersion
			+ '\n\n更新可获得修复与改进。你也可以暂时继续使用当前版本。';
		var text:FlxText = new FlxText(px + 36, py + 94, panelW - 72, details, MD3Theme.TYPE_BODY);
		text.setFormat(Paths.font('zhongwen.ttf'), MD3Theme.TYPE_BODY, MD3Theme.onSurfaceVariant, FlxTextAlign.CENTER);
		text.alignment = FlxTextAlign.CENTER;
		text.wordWrap = true;
		add(text);

		var buttonH:Float = 60;
		var gap:Float = 14;
		var buttonW:Float = Math.min(340, (panelW - 76 - gap) * 0.5);
		if (buttonW < 88) buttonW = 88;
		var buttonY:Float = py + panelH - 82;
		var leftX:Float = px + (panelW - buttonW * 2 - gap) * 0.5;
		updateButton = makeButton(leftX, buttonY, buttonW, buttonH, MD3Theme.primary, MD3Theme.onPrimary, '查看更新');
		proceedButton = makeButton(leftX + buttonW + gap, buttonY, buttonW, buttonH, MD3Theme.secondaryContainer, MD3Theme.onSecondaryContainer, '继续使用');
		#if !mobile
		FlxG.mouse.visible = true;
		#end
	}

	function makeButton(x:Float, y:Float, width:Float, height:Float, color:Int, textColor:Int, label:String):FlxSprite
	{
		var button:FlxSprite = new FlxSprite(x, y);
		button.pixels = MD3Rounded.createBitmap(width, height, height * 0.5);
		button.color = color;
		add(button);
		var text:FlxText = new FlxText(x + 8, y, width - 16, label, MD3Theme.TYPE_BODY);
		text.setFormat(Paths.font('zhongwen.ttf'), MD3Theme.TYPE_BODY, textColor, FlxTextAlign.CENTER);
		text.y = y + (height - text.height) * 0.5;
		add(text);
		return button;
	}

	override function update(elapsed:Float):Void
	{
		if (!busy)
		{
			if (controls.ACCEPT) leave(true);
			else if (controls.BACK) leave(false);
			else if (FlxG.mouse.justPressed)
			{
				if (pointIn(FlxG.mouse.x, FlxG.mouse.y, updateButton)) leave(true);
				else if (pointIn(FlxG.mouse.x, FlxG.mouse.y, proceedButton)) leave(false);
			}
			if (!busy)
			{
				var p:FlxPoint = FlxPoint.get();
				for (touch in FlxG.touches.list)
				{
					if (!touch.justPressed) continue;
					touch.getScreenPosition(FlxG.camera, p);
					if (pointIn(p.x, p.y, updateButton)) leave(true);
					else if (pointIn(p.x, p.y, proceedButton)) leave(false);
					if (busy) break;
				}
				p.put();
			}
		}
		super.update(elapsed);
	}

	function leave(checkUpdate:Bool):Void
	{
		if (busy) return;
		busy = true;
		leftState = true;
		FlxG.sound.play(Paths.sound(checkUpdate ? 'confirmMenu' : 'cancelMenu'));
		if (checkUpdate) CoolUtil.browserLoad('https://github.com/ShadowMario/FNF-PsychEngine/releases');
		MusicBeatState.switchState(new MainMenuState());
	}

	function pointIn(x:Float, y:Float, button:FlxSprite):Bool
	{
		return button != null && x >= button.x && x <= button.x + button.width && y >= button.y && y <= button.y + button.height;
	}
}
