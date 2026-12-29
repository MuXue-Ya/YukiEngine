package backend;

import flixel.FlxG;
import flixel.FlxCamera;
import flixel.FlxBasic;
import flixel.FlxSprite;
import flixel.math.FlxMath;
import flixel.math.FlxPoint;
import flixel.math.FlxRect;
import flixel.text.FlxText;
import flixel.text.FlxText.FlxTextAlign;
import ui.md3.MD3Theme;
import ui.md3.MD3Rounded;
import ui.md3.FrostPanel;

/** MD3 error dialog: save log, return to menu, or close to the covered scene. */
class ErrorState extends MusicBeatSubstate
{
	public static var openNow:Bool = false;

	var titleTxt:FlxText;
	var bodyTxt:FlxText;
	var btnSave:FlxSprite;
	var btnSaveLabel:FlxText;
	var btnMenu:FlxSprite;
	var btnMenuLabel:FlxText;
	var btnClose:FlxSprite;
	var saveHint:FlxText;
	var savedPath:String = null;
	var _title:String;
	var _detail:String;
	var _hint:String;
	var _allowReturn:Bool;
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
	var finished:Bool = false;
	var uiCamera:FlxCamera;
	var pointerPoint:FlxPoint = FlxPoint.get();

	public function new(title:String, detail:String, ?hint:String = null, allowReturn:Bool = true)
	{
		super();
		_title = (title != null && title.length > 0) ? title : '出错了';
		_detail = detail != null ? detail : '';
		_hint = hint;
		_allowReturn = allowReturn;
	}

	override function create():Void
	{
		super.create();
		openNow = true;
		var screenW:Float = FlxG.width;
		var screenH:Float = FlxG.height;
		createUiCamera();
		var overlay:FlxSprite = new FlxSprite().makeGraphic(Std.int(screenW), Std.int(screenH), MD3Theme.scrim);
		overlay.alpha = 0.64;
		addUi(overlay);

		var panelW:Float = Math.min(960, screenW - 24);
		if (panelW < 1) panelW = screenW;
		var panelH:Float = Math.min(760, Math.max(240, screenH - 24));
		var panelX:Float = (screenW - panelW) * 0.5;
		var panelY:Float = (screenH - panelH) * 0.5;
		var panel:FlxSprite = new FlxSprite(panelX, panelY);
		panel.pixels = FrostPanel.skin(panelW, panelH, MD3Theme.CORNER_XL);
		panel.color = MD3Theme.surfaceContainer;
		panel.alpha = 0.96;
		addUi(panel);
		var panelEars:FlxSprite = new FlxSprite(panelX + panelW / 2 - 26, panelY - 20);
		panelEars.pixels = MD3Rounded.createCatEars(52, 22);
		panelEars.color = MD3Theme.primary;
		addUi(panelEars);

		titleTxt = new FlxText(panelX + 28, panelY + 24, panelW - 112, _title, MD3Theme.TYPE_TITLE);
		titleTxt.setFormat(Paths.font('zhongwen.ttf'), MD3Theme.TYPE_TITLE, MD3Theme.error, FlxTextAlign.LEFT);
		addUi(titleTxt);
		if (_allowReturn)
		{
			btnClose = makeSurfaceButton(panelX + panelW - 76, panelY + 16, 52, 52, MD3Theme.secondaryContainer);
			var closeLabel:FlxText = new FlxText(btnClose.x, btnClose.y + 1, btnClose.width, '×', 30);
			closeLabel.setFormat(Paths.font('zhongwen.ttf'), 30, MD3Theme.onSecondaryContainer, FlxTextAlign.CENTER);
			closeLabel.y = btnClose.y + (btnClose.height - closeLabel.height) * 0.5;
			addUi(closeLabel);
		}

		var divider:FlxSprite = new FlxSprite(panelX + 24, panelY + 78).makeGraphic(Std.int(panelW - 48), 2, MD3Theme.outlineVariant);
		addUi(divider);
		var bodyAll:String = _detail;
		if (_hint != null && _hint.length > 0) bodyAll += '\n\n提示：' + _hint;
		var bodyW:Float = panelW - 56;
		bodyTopY = panelY + 96;
		bodyViewY = bodyTopY;
		bodyViewH = Math.max(48, panelH - 216);
		bodyTxt = new FlxText(panelX + 28, bodyTopY, bodyW, bodyAll, MD3Theme.TYPE_BODY);
		bodyTxt.setFormat(Paths.font('zhongwen.ttf'), MD3Theme.TYPE_BODY, MD3Theme.onSurface, FlxTextAlign.LEFT);
		bodyTxt.wordWrap = true;
		bodyTxt.clipRect = new FlxRect(0, 0, bodyW, bodyViewH);
		maxScroll = Math.max(0, bodyTxt.height - bodyViewH);
		addUi(bodyTxt);

		var buttonH:Float = 56;
		var gap:Float = 12;
		var buttonW:Float = (panelW - 72 - gap) * 0.5;
		if (buttonW > 360) buttonW = 360;
		if (buttonW < 76) buttonW = 76;
		var by:Float = panelY + panelH - 84;
		var totalW:Float = buttonW * 2 + gap;
		var bx:Float = panelX + (panelW - totalW) * 0.5;
		btnSave = makeSurfaceButton(bx, by, buttonW, buttonH, MD3Theme.primary);
		btnSaveLabel = makeLabel(btnSave, '保存日志', MD3Theme.onPrimary);
		btnMenu = makeSurfaceButton(bx + buttonW + gap, by, buttonW, buttonH, MD3Theme.secondaryContainer);
		btnMenuLabel = makeLabel(btnMenu, '返回主菜单', MD3Theme.onSecondaryContainer);

		saveHint = new FlxText(panelX + 28, by + 60, panelW - 56, '', MD3Theme.TYPE_LABEL);
		saveHint.setFormat(Paths.font('zhongwen.ttf'), MD3Theme.TYPE_LABEL, MD3Theme.success, FlxTextAlign.LEFT);
		addUi(saveHint);
		#if !mobile
		var keysHint:FlxText = new FlxText(panelX + 28, by + 60, panelW - 56, 'Enter：保存日志    Esc：关闭', MD3Theme.TYPE_LABEL);
		keysHint.setFormat(Paths.font('zhongwen.ttf'), MD3Theme.TYPE_LABEL, MD3Theme.onSurfaceVariant, FlxTextAlign.RIGHT);
		addUi(keysHint);
		#end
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

	function makeSurfaceButton(x:Float, y:Float, width:Float, height:Float, color:Int):FlxSprite
	{
		var button:FlxSprite = new FlxSprite(x, y);
		button.pixels = MD3Rounded.createBitmap(width, height, height * 0.5);
		button.color = color;
		addUi(button);
		return button;
	}

	function makeLabel(button:FlxSprite, text:String, color:Int):FlxText
	{
		var label:FlxText = new FlxText(button.x + 8, button.y, button.width - 16, text, MD3Theme.TYPE_BODY);
		label.setFormat(Paths.font('zhongwen.ttf'), MD3Theme.TYPE_BODY, color, FlxTextAlign.CENTER);
		label.y = button.y + (button.height - label.height) * 0.5;
		addUi(label);
		return label;
	}

	override function update(elapsed:Float):Void
	{
		super.update(elapsed);
		if (finished) return;
		if (maxScroll > 0)
		{
			FlxG.mouse.getScreenPosition(uiCamera, pointerPoint);
			if (FlxG.mouse.wheel != 0 && pointInBodyViewport(pointerPoint.x, pointerPoint.y)) scrollOffset -= FlxG.mouse.wheel * 28;
			#if !mobile
			if (FlxG.keys.pressed.UP) scrollOffset -= 280 * elapsed;
			if (FlxG.keys.pressed.DOWN) scrollOffset += 280 * elapsed;
			#end
			updateScrollGesture();
			setScroll(scrollOffset);
		}

		#if !mobile
		if (FlxG.keys.justPressed.ENTER) { doSave(); return; }
		if (FlxG.keys.justPressed.ESCAPE) { closePanel(); return; }
		#end
		if (pressedInside(btnSave)) doSave();
		else if (pressedInside(btnMenu)) doReturn();
		else if (pressedInside(btnClose)) closePanel();
	}

	function updateScrollGesture():Void
	{
		FlxG.mouse.getScreenPosition(uiCamera, pointerPoint);
		if (FlxG.mouse.justPressed && pointInBodyViewport(pointerPoint.x, pointerPoint.y))
		{
			mouseScrolling = true;
			FlxG.mouse.getScreenPosition(uiCamera, pointerPoint);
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
			var point:FlxPoint = FlxPoint.get();
			touch.getScreenPosition(uiCamera, point);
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
		return bodyTxt != null && x >= bodyTxt.x && x <= bodyTxt.x + bodyTxt.width && y >= bodyViewY && y <= bodyViewY + bodyViewH;
	}

	function setScroll(value:Float):Void
	{
		scrollOffset = FlxMath.bound(value, 0, maxScroll);
		bodyTxt.y = bodyTopY - scrollOffset;
		bodyTxt.clipRect = new FlxRect(0, scrollOffset, bodyTxt.width, bodyViewH);
	}

	function doSave():Void
	{
		if (finished || savedPath != null) return;
		try
		{
			var base:String = mobile.backend.StorageSystem.getDirectory();
			var dir:String = haxe.io.Path.join([base, 'debug']);
			if (!sys.FileSystem.exists(dir)) sys.FileSystem.createDirectory(dir);
			var stamp:String = DateTools.format(Date.now(), '%Y-%m-%d_%H%M%S');
			var path:String = haxe.io.Path.join([dir, 'error_' + stamp + '.txt']);
			var sb:StringBuf = new StringBuf();
			sb.add('YukiEngine 报错 / Error report\n');
			sb.add('时间 / Time: ' + Date.now().toString() + '\n');
			sb.add('标题 / Title: ' + _title + '\n\n');
			sb.add('==== 详情 / Detail ====\n');
			sb.add(_detail);
			sb.add('\n\n==== 最近运行日志 / Recent log ====\n');
			sb.add(backend.DebugLog.dump(300));
			sys.io.File.saveContent(path, sb.toString());
			savedPath = path;
			saveHint.text = '日志已保存：' + path;
			btnSaveLabel.text = '已保存 ✓';
		}
		catch (e:Dynamic)
		{
			saveHint.text = '保存失败：' + e;
			saveHint.color = MD3Theme.error;
		}
	}

	function doReturn():Void
	{
		if (finished) return;
		finished = true;
		openNow = false;
		if (FlxG.sound.music != null) FlxG.sound.music.stop();
		MusicBeatState.switchState(new states.TitleState());
	}

	function closePanel():Void
	{
		if (finished) return;
		finished = true;
		openNow = false;
		close();
	}

	function pressedInside(button:FlxSprite):Bool
	{
		if (button == null || !button.visible) return false;
		FlxG.mouse.getScreenPosition(uiCamera, pointerPoint);
		if (FlxG.mouse.justPressed && pointIn(pointerPoint.x, pointerPoint.y, button)) return true;
		var point:FlxPoint = FlxPoint.get();
		for (touch in FlxG.touches.list)
		{
			if (!touch.justPressed) continue;
			touch.getScreenPosition(uiCamera, point);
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

	override function destroy():Void
	{
		openNow = false;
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
