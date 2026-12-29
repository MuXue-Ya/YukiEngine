package substates;

import flixel.FlxG;
import flixel.FlxCamera;
import flixel.FlxBasic;
import flixel.FlxSprite;
import flixel.math.FlxPoint;
import flixel.math.FlxRect;
import flixel.text.FlxText;
import flixel.text.FlxText.FlxTextAlign;
import ui.md3.MD3Theme;
import ui.md3.MD3Rounded;

/** 可复用 MD3 确认弹窗: 保留原构造参数与 OK/Cancel 回调语义。 */
class Prompt extends MusicBeatSubstate
{
	var selected:Int = 0;
	public var okc:Void->Void;
	public var cancelc:Void->Void;
	var theText:String = '';
	var goAnyway:Bool = false;
	var option1:String = 'OK';
	var option2:String = '取消';
	var acceptBg:FlxSprite;
	var cancelBg:FlxSprite;
	var acceptText:FlxText;
	var cancelText:FlxText;
	var body:FlxText;
	var bodyViewY:Float = 0;
	var bodyViewH:Float = 0;
	var bodyTopY:Float = 0;
	var scrollOffset:Float = 0;
	var maxScroll:Float = 0;
	var finished:Bool = false;
	var mouseScrolling:Bool = false;
	var mouseStartY:Float = 0;
	var mouseStartScroll:Float = 0;
	var touchScrollId:Int = -1;
	var touchStartY:Float = 0;
	var touchStartScroll:Float = 0;
	var uiCamera:FlxCamera;
	var pointerPoint:FlxPoint = FlxPoint.get();

	public function new(promptText:String = '', defaultSelected:Int = 0, okCallback:Void->Void,
		cancelCallback:Void->Void, acceptOnDefault:Bool = false, option1:String = null, option2:String = null)
	{
		selected = defaultSelected == 1 ? 1 : 0;
		okc = okCallback;
		cancelc = cancelCallback;
		theText = promptText;
		goAnyway = acceptOnDefault;
		if (option1 != null) this.option1 = option1;
		if (option2 != null) this.option2 = option2;
		super();
	}

	override public function create():Void
	{
		super.create();
		if (goAnyway)
		{
			finished = true;
			if (okc != null) okc();
			close();
			return;
		}

		var screenW:Float = FlxG.width;
		var screenH:Float = FlxG.height;
		createUiCamera();
		var overlay:FlxSprite = new FlxSprite().makeGraphic(Std.int(screenW), Std.int(screenH), MD3Theme.scrim);
		overlay.alpha = 0.62;
		addUi(overlay);

		var panelW:Float = Math.min(680, Math.max(256, screenW - 32));
		if (panelW > screenW - 16) panelW = screenW - 16;
		var panelX:Float = (screenW - panelW) * 0.5;
		var maxPanelH:Float = Math.max(252, screenH - 32);
		var textW:Float = panelW - 56;
		body = new FlxText(panelX + 28, 0, textW, theText, MD3Theme.TYPE_BODY);
		body.setFormat(Paths.font('zhongwen.ttf'), MD3Theme.TYPE_BODY, MD3Theme.onSurfaceVariant, FlxTextAlign.CENTER);
		body.wordWrap = true;
		body.alignment = FlxTextAlign.CENTER;
		var panelH:Float = Math.min(maxPanelH, Math.max(252, body.height + 186));
		var panelY:Float = (screenH - panelH) * 0.5;
		var panel:FlxSprite = new FlxSprite(panelX, panelY);
		panel.pixels = MD3Rounded.createBitmap(panelW, panelH, MD3Theme.CORNER_XL);
		panel.color = MD3Theme.surfaceContainer;
		addUi(panel);
		var panelEars:FlxSprite = new FlxSprite(panelX + panelW / 2 - 26, panelY - 20);
		panelEars.pixels = MD3Rounded.createCatEars(52, 22);
		panelEars.color = MD3Theme.primary;
		addUi(panelEars);

		var marker:FlxSprite = new FlxSprite(panelX + 24, panelY + 22);
		marker.pixels = MD3Rounded.createPawIcon(28);
		marker.color = MD3Theme.primary;
		addUi(marker);
		var title:FlxText = new FlxText(panelX + 62, panelY + 21, panelW - 96, '请确认', MD3Theme.TYPE_TITLE);
		title.setFormat(Paths.font('zhongwen.ttf'), MD3Theme.TYPE_TITLE, MD3Theme.onSurface);
		addUi(title);

		var divider:FlxSprite = new FlxSprite(panelX + 24, panelY + 64).makeGraphic(Std.int(panelW - 48), 2, MD3Theme.outlineVariant);
		addUi(divider);
		bodyTopY = panelY + 82;
		bodyViewY = bodyTopY;
		bodyViewH = Math.max(72, panelH - 174);
		body.y = bodyTopY;
		body.clipRect = new FlxRect(0, 0, textW, bodyViewH);
		maxScroll = Math.max(0, body.height - bodyViewH);
		addUi(body);

		var buttonH:Float = 56;
		var gap:Float = 12;
		var buttonW:Float = Math.min(240, (panelW - 68 - gap) * 0.5);
		if (buttonW < 72) buttonW = 72;
		var buttonY:Float = panelY + panelH - 76;
		var leftX:Float = (screenW - buttonW * 2 - gap) * 0.5;
		cancelBg = makeButton(leftX, buttonY, buttonW, buttonH);
		cancelText = makeButtonText(cancelBg, option2, MD3Theme.TYPE_BODY);
		acceptBg = makeButton(leftX + buttonW + gap, buttonY, buttonW, buttonH);
		acceptText = makeButtonText(acceptBg, option1, MD3Theme.TYPE_BODY);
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

	function makeButton(x:Float, y:Float, w:Float, h:Float):FlxSprite
	{
		var button:FlxSprite = new FlxSprite(x, y);
		button.pixels = MD3Rounded.createBitmap(w, h, h * 0.5);
		button.color = MD3Theme.secondaryContainer;
		addUi(button);
		return button;
	}

	function makeButtonText(button:FlxSprite, label:String, size:Int):FlxText
	{
		var text:FlxText = new FlxText(button.x + 8, button.y, button.width - 16, label, size);
		text.setFormat(Paths.font('zhongwen.ttf'), size, MD3Theme.onSecondaryContainer, FlxTextAlign.CENTER);
		text.y = button.y + (button.height - text.height) * 0.5;
		addUi(text);
		return text;
	}

	function refreshSelection():Void
	{
		if (acceptBg == null || cancelBg == null) return;
		acceptBg.color = selected == 0 ? MD3Theme.primary : MD3Theme.secondaryContainer;
		acceptText.color = selected == 0 ? MD3Theme.onPrimary : MD3Theme.onSecondaryContainer;
		cancelBg.color = selected == 1 ? MD3Theme.primary : MD3Theme.secondaryContainer;
		cancelText.color = selected == 1 ? MD3Theme.onPrimary : MD3Theme.onSecondaryContainer;
	}

	override public function update(elapsed:Float):Void
	{
		if (!finished)
		{
			if (maxScroll > 0)
			{
				FlxG.mouse.getScreenPosition(uiCamera, pointerPoint);
				if (FlxG.mouse.wheel != 0 && pointInBodyViewport(pointerPoint.x, pointerPoint.y))
					scrollOffset -= FlxG.mouse.wheel * 28;
				#if !mobile
				if (FlxG.keys.pressed.UP) scrollOffset -= 280 * elapsed;
				if (FlxG.keys.pressed.DOWN) scrollOffset += 280 * elapsed;
				#end
				updateScrollGesture();
				setScroll(scrollOffset);
			}

			if (controls.UI_LEFT_P || controls.UI_RIGHT_P)
			{
				selected = 1 - selected;
				refreshSelection();
			}
			if (controls.BACK) finish(false);
			else if (controls.ACCEPT) finish(selected == 0);

			FlxG.mouse.getScreenPosition(uiCamera, pointerPoint);
			if (!finished && FlxG.mouse.justPressed)
			{
				if (pointIn(pointerPoint.x, pointerPoint.y, acceptBg)) finish(true);
				else if (pointIn(pointerPoint.x, pointerPoint.y, cancelBg)) finish(false);
			}
			if (!finished)
			{
				for (touch in FlxG.touches.list)
				{
					if (!touch.justPressed) continue;
					var p:FlxPoint = FlxPoint.get();
					touch.getScreenPosition(uiCamera, p);
					if (pointIn(p.x, p.y, acceptBg)) finish(true);
					else if (pointIn(p.x, p.y, cancelBg)) finish(false);
					p.put();
					if (finished) break;
				}
			}
		}
		super.update(elapsed);
	}

	function pointInBodyViewport(x:Float, y:Float):Bool
	{
		return body != null && x >= body.x && x <= body.x + body.width && y >= bodyViewY && y <= bodyViewY + bodyViewH;
	}

	function updateScrollGesture():Void
	{
		FlxG.mouse.getScreenPosition(uiCamera, pointerPoint);
		if (FlxG.mouse.justPressed && pointInBodyViewport(pointerPoint.x, pointerPoint.y))
		{
			mouseScrolling = true;
			mouseStartY = pointerPoint.y;
			mouseStartScroll = scrollOffset;
		}
		if (mouseScrolling)
		{
			if (FlxG.mouse.pressed)
			{
				FlxG.mouse.getScreenPosition(uiCamera, pointerPoint);
				scrollOffset = mouseStartScroll + mouseStartY - pointerPoint.y;
			}
			else mouseScrolling = false;
		}
		for (touch in FlxG.touches.list)
		{
			var p:FlxPoint = FlxPoint.get();
			touch.getScreenPosition(uiCamera, p);
			if (touchScrollId < 0 && touch.justPressed && pointInBodyViewport(p.x, p.y))
			{
				touchScrollId = touch.touchPointID;
				touchStartY = p.y;
				touchStartScroll = scrollOffset;
			}
			else if (touch.touchPointID == touchScrollId)
			{
				if (touch.pressed) scrollOffset = touchStartScroll + touchStartY - p.y;
				if (touch.justReleased) touchScrollId = -1;
			}
			p.put();
		}
	}

	function setScroll(value:Float):Void
	{
		scrollOffset = Math.max(0, Math.min(maxScroll, value));
		body.y = bodyTopY - scrollOffset;
		body.clipRect = new FlxRect(0, scrollOffset, body.width, bodyViewH);
	}

	function pointIn(x:Float, y:Float, target:FlxSprite):Bool
	{
		return target != null && x >= target.x && x <= target.x + target.width && y >= target.y && y <= target.y + target.height;
	}

	function finish(accept:Bool):Void
	{
		if (finished) return;
		finished = true;
		try
		{
			if (accept) { if (okc != null) okc(); }
			else if (cancelc != null) cancelc();
		}
		catch (e:Dynamic)
		{
			close();
			throw e;
		}
		FlxG.sound.play(Paths.sound(accept ? 'confirmMenu' : 'cancelMenu'));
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
