package states;

import flixel.FlxG;
import flixel.FlxSprite;
import flixel.FlxState;
import flixel.math.FlxMath;
import flixel.math.FlxPoint;
import flixel.math.FlxRect;
import flixel.text.FlxText;
import flixel.text.FlxText.FlxTextAlign;
import ui.md3.MD3Theme;
import ui.md3.MD3Rounded;

/** MD3 crash screen with feedback, log location, and return-to-menu actions. */
class CrashState extends FlxState
{
	public static var crashScreenShown:Bool = false;
	static inline var FEEDBACK_URL:String = 'https://github.com/MuXue-Ya/YukiEngine/issues';

	var info:String;
	var logPath:String;
	var btnFeedback:FlxSprite;
	var btnMenu:FlxSprite;
	var body:FlxText;
	var bodyTopY:Float = 0;
	var bodyViewY:Float = 0;
	var bodyViewH:Float = 0;
	var scrollOffset:Float = 0;
	var maxScroll:Float = 0;
	var mouseScrolling:Bool = false;
	var mouseStartY:Float = 0;
	var mouseStartScroll:Float = 0;
	var touchScrollId:Int = -1;
	var touchStartY:Float = 0;
	var touchStartScroll:Float = 0;
	var busy:Bool = false;

	public function new(info:String, logPath:String)
	{
		super();
		this.info = info != null ? info : '发生了未预期的错误。';
		this.logPath = logPath != null ? logPath : '';
	}

	override function create():Void
	{
		super.create();
		var screenW:Float = FlxG.width;
		var screenH:Float = FlxG.height;
		var bg:FlxSprite = new FlxSprite().makeGraphic(Std.int(screenW), Std.int(screenH), MD3Theme.surfaceDim);
		add(bg);

		var panelW:Float = Math.min(1040, screenW - 24);
		if (panelW < 1) panelW = screenW;
		var panelH:Float = Math.min(820, screenH - 24);
		if (panelH < 1) panelH = screenH;
		var panelX:Float = (screenW - panelW) * 0.5;
		var panelY:Float = (screenH - panelH) * 0.5;
		var panel:FlxSprite = new FlxSprite(panelX, panelY);
		panel.pixels = MD3Rounded.createBitmap(panelW, panelH, MD3Theme.CORNER_XL);
		panel.color = MD3Theme.surfaceContainer;
		add(panel);
		var panelEars:FlxSprite = new FlxSprite(panelX + panelW / 2 - 26, panelY - 20);
		panelEars.pixels = MD3Rounded.createCatEars(52, 22);
		panelEars.color = MD3Theme.primary;
		add(panelEars);

		var title:FlxText = new FlxText(panelX + 32, panelY + 26, panelW - 64, '出错了', MD3Theme.TYPE_TITLE);
		title.setFormat(Paths.font('zhongwen.ttf'), MD3Theme.TYPE_TITLE, MD3Theme.error, FlxTextAlign.LEFT);
		add(title);
		var subtitle:FlxText = new FlxText(panelX + 32, panelY + 60, panelW - 64, '应用遇到问题，可以反馈或返回主菜单。', MD3Theme.TYPE_LABEL);
		subtitle.setFormat(Paths.font('zhongwen.ttf'), MD3Theme.TYPE_LABEL, MD3Theme.onSurfaceVariant, FlxTextAlign.LEFT);
		add(subtitle);
		var divider:FlxSprite = new FlxSprite(panelX + 24, panelY + 88).makeGraphic(Std.int(panelW - 48), 2, MD3Theme.outlineVariant);
		add(divider);

		var details:String = this.info;
		if (this.logPath.length > 0) details += '\n\n日志文件：\n' + this.logPath;
		var bodyW:Float = panelW - 64;
		bodyTopY = panelY + 108;
		bodyViewY = bodyTopY;
		var buttonH:Float = 60;
		var btnY:Float = panelY + panelH - 82;
		bodyViewH = Math.max(48, btnY - bodyTopY - 20);
		body = new FlxText(panelX + 32, bodyTopY, bodyW, details, MD3Theme.TYPE_BODY);
		body.setFormat(Paths.font('zhongwen.ttf'), MD3Theme.TYPE_BODY, MD3Theme.onSurface, FlxTextAlign.LEFT);
		body.wordWrap = true;
		body.clipRect = new FlxRect(0, 0, bodyW, bodyViewH);
		maxScroll = Math.max(0, body.height - bodyViewH);
		add(body);

		var gap:Float = 14;
		var buttonW:Float = Math.min(380, (panelW - 72 - gap) * 0.5);
		if (buttonW < 88) buttonW = 88;
		var totalW:Float = buttonW * 2 + gap;
		var buttonX:Float = panelX + (panelW - totalW) * 0.5;
		btnFeedback = makeButton(buttonX, btnY, buttonW, buttonH, MD3Theme.primary, MD3Theme.onPrimary, '前往 GitHub 反馈');
		btnMenu = makeButton(buttonX + buttonW + gap, btnY, buttonW, buttonH, MD3Theme.secondaryContainer, MD3Theme.onSecondaryContainer, '返回菜单');
		#if !mobile
		var hint:FlxText = new FlxText(panelX + 24, btnY + 62, panelW - 48, 'Enter：前往反馈    Esc：返回菜单', MD3Theme.TYPE_LABEL);
		hint.setFormat(Paths.font('zhongwen.ttf'), MD3Theme.TYPE_LABEL, MD3Theme.onSurfaceVariant, FlxTextAlign.CENTER);
		add(hint);
		FlxG.mouse.visible = true;
		#end
		cameras = [FlxG.camera];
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
		super.update(elapsed);
		if (busy) return;
		if (maxScroll > 0)
		{
			if (FlxG.mouse.wheel != 0) scrollOffset -= FlxG.mouse.wheel * 28;
			#if !mobile
			if (FlxG.keys.pressed.UP) scrollOffset -= 280 * elapsed;
			if (FlxG.keys.pressed.DOWN) scrollOffset += 280 * elapsed;
			#end
			updateScrollGesture();
			setScroll(scrollOffset);
		}

		#if !mobile
		if (FlxG.keys.justPressed.ENTER) { openFeedback(); return; }
		if (FlxG.keys.justPressed.ESCAPE) { goMenu(); return; }
		#end
		if (pressedInside(btnFeedback)) openFeedback();
		else if (pressedInside(btnMenu)) goMenu();
	}

	function updateScrollGesture():Void
	{
		if (FlxG.mouse.justPressed && pointInBodyViewport(FlxG.mouse.x, FlxG.mouse.y))
		{
			mouseScrolling = true;
			mouseStartY = FlxG.mouse.y;
			mouseStartScroll = scrollOffset;
		}
		if (mouseScrolling)
		{
			if (FlxG.mouse.pressed) scrollOffset = mouseStartScroll + mouseStartY - FlxG.mouse.y;
			else mouseScrolling = false;
		}
		for (touch in FlxG.touches.list)
		{
			var point:FlxPoint = FlxPoint.get();
			touch.getScreenPosition(FlxG.camera, point);
			if (touchScrollId < 0 && touch.justPressed && pointInBodyViewport(point.x, point.y))
			{
				touchScrollId = touch.touchPointID;
				touchStartY = point.y;
				touchStartScroll = scrollOffset;
			}
			else if (touch.touchPointID == touchScrollId)
			{
				if (touch.pressed) scrollOffset = touchStartScroll + touchStartY - point.y;
				if (touch.justReleased) touchScrollId = -1;
			}
			point.put();
		}
	}

	function pointInBodyViewport(x:Float, y:Float):Bool
	{
		return body != null && x >= body.x && x <= body.x + body.width && y >= bodyViewY && y <= bodyViewY + bodyViewH;
	}

	function setScroll(value:Float):Void
	{
		scrollOffset = FlxMath.bound(value, 0, maxScroll);
		body.y = bodyTopY - scrollOffset;
		body.clipRect = new FlxRect(0, scrollOffset, body.width, bodyViewH);
	}

	function pressedInside(button:FlxSprite):Bool
	{
		if (button == null) return false;
		if (FlxG.mouse.justPressed && pointIn(FlxG.mouse.x, FlxG.mouse.y, button)) return true;
		var point:FlxPoint = FlxPoint.get();
		for (touch in FlxG.touches.list)
		{
			if (!touch.justPressed) continue;
			touch.getScreenPosition(FlxG.camera, point);
			if (pointIn(point.x, point.y, button))
			{
				point.put();
				return true;
			}
		}
		point.put();
		return false;
	}

	function pointIn(x:Float, y:Float, button:FlxSprite):Bool
	{
		return button != null && x >= button.x && x <= button.x + button.width && y >= button.y && y <= button.y + button.height;
	}

	function openFeedback():Void
	{
		if (busy) return;
		busy = true;
		crashScreenShown = false;
		lime.system.System.openURL(FEEDBACK_URL);
	}

	function goMenu():Void
	{
		if (busy) return;
		busy = true;
		crashScreenShown = false;
		if (FlxG.sound.music != null) FlxG.sound.music.stop();
		FlxG.switchState(new TitleState());
	}
}
