package options;

import flixel.input.keyboard.FlxKey;
import flixel.util.FlxSpriteUtil;
import lime.system.Clipboard;
import openfl.display.BitmapData;
import openfl.geom.Rectangle;
import openfl.utils.AssetType;
import shaders.RGBPalette;
import ui.md3.MD3Page;
import ui.md3.MD3Rounded;
import ui.md3.MD3Theme;

private typedef ColorMenuButton = {
	var bg:FlxSprite;
	var label:FlxText;
	var action:Void->Void;
}

/** Touch-first color editor: preferences -> isolated preview; picker state never reads texture pixels. */
class NotesSubState extends MusicBeatSubstate
{
	var pixel:Bool = false;
	var lane:Int = 0;
	var channel:Int = 0;
	var picker:NoteColorPicker;
	var dirty:Bool = false;
	var saveFailed:Bool = false;
	var closing:Bool = false;
	var previousMouse:Bool;
	var buttons:Array<ColorMenuButton> = [];
	var styleButtons:Array<ColorMenuButton> = [];
	var laneButtons:Array<ColorMenuButton> = [];
	var channelButtons:Array<ColorMenuButton> = [];
	var previews:Array<FlxSprite> = [];
	var palettes:Array<RGBPalette> = [];
	var largePreview:FlxSprite;
	var wheel:FlxSprite;
	var wheelDot:FlxSprite;
	var valueStrip:FlxSprite;
	var valueDot:FlxSprite;
	var rgbStrips:Array<FlxSprite> = [];
	var rgbDots:Array<FlxSprite> = [];
	var rgbLabels:Array<FlxText> = [];
	var hexButton:ColorMenuButton;
	var swatch:FlxSprite;
	var selectionText:FlxText;
	var statusText:FlxText;
	var statusTime:Float = 0;
	var hexDraft:String = null;
	var drawnColor:Null<Int>;
	var drawnRamp:Null<Int>;
	var rampRect:Rectangle = new Rectangle();
	var dragX:Float;
	var dragY:Float;
	var previewSkin:String;
	var drag:Int = -1; // 0 wheel, 1 brightness, 2..4 RGB
	var pressButton:ColorMenuButton;
	var pressX:Float;
	var pressY:Float;
	var touchId:Int = -1;
	var mouseDown:Bool = false;
	var controllerDown:Bool = false;
	var mouseCooldown:Float = 0;
	var cursor:FlxSprite;
	var cursorMode:Bool = false;
	var oldControllerMode:Bool;
	var normalData:Array<Array<FlxColor>>;
	var pixelData:Array<Array<FlxColor>>;

	static var directions:Array<String> = ['左', '下', '上', '右'];
	static var channels:Array<String> = ['主体', '高光', '描边'];
	static var keyDigits:Map<FlxKey, String> = [
		ZERO => '0', ONE => '1', TWO => '2', THREE => '3', FOUR => '4', FIVE => '5', SIX => '6', SEVEN => '7', EIGHT => '8', NINE => '9',
		NUMPADZERO => '0', NUMPADONE => '1', NUMPADTWO => '2', NUMPADTHREE => '3', NUMPADFOUR => '4', NUMPADFIVE => '5',
		NUMPADSIX => '6', NUMPADSEVEN => '7', NUMPADEIGHT => '8', NUMPADNINE => '9', A => 'A', B => 'B', C => 'C', D => 'D', E => 'E', F => 'F'];

	public function new()
	{
		super();
		previousMouse = FlxG.mouse.visible;
		oldControllerMode = controls.controllerMode;
		// Repair shape/alpha only. Intentional black is never mistaken for corrupt data.
		normalData = normalize(ClientPrefs.data.arrowRGB, ClientPrefs.defaultData.arrowRGB);
		pixelData = normalize(ClientPrefs.data.arrowRGBPixel, ClientPrefs.defaultData.arrowRGBPixel);
		ClientPrefs.data.arrowRGB = normalData;
		ClientPrefs.data.arrowRGBPixel = pixelData;
		picker = new NoteColorPicker(currentColor());
		add(new FlxSprite().makeGraphic(FlxG.width, FlxG.height, MD3Theme.surface));
		MD3Page.ambient(this);
		MD3Page.title(this, '音符颜色');
		var back = MD3Page.backButton(this);
		buttons.push({bg: back.bg, label: null, action: exitMenu});
		label(36, 72, 540, '选择样式、方向和部位，右侧实时调色', 16);
		panel(36, 108, 520, 548);
		panel(576, 108, 668, 548);

		styleButtons.push(button(60, 126, 220, '普通音符', function() selectStyle(false)));
		styleButtons.push(button(296, 126, 236, '像素音符', function() selectStyle(true)));
		for (i in 0...4)
		{
			var index = i;
			laneButtons.push(button(60 + i * 120, 192, 112, directions[i], function() selectLane(index), 108));
			palettes.push(new RGBPalette());
			var note = new FlxSprite();
			previews.push(note);
			add(note);
		}
		label(60, 316, 472, '编辑部位', 17);
		for (i in 0...3)
		{
			var index = i;
			channelButtons.push(button(60 + i * 160, 350, 152, channels[i], function() selectChannel(index)));
		}
		selectionText = label(60, 420, 220, '', 21);
		label(60, 456, 220, '即时预览\n\n拖动右侧色轮选色\n黑色也能重新选彩色', 16);
		largePreview = new FlxSprite();
		largePreview.active = false;
		add(largePreview);
		var resetCurrent = button(60, 588, 220, '重置当前颜色', resetChannel);
		resetCurrent.bg.color = MD3Theme.primaryContainer;
		resetCurrent.label.color = MD3Theme.onPrimaryContainer;
		var resetAll = button(296, 588, 236, '重置整颗音符', resetLane);
		resetAll.bg.color = MD3Theme.primaryContainer;
		resetAll.label.color = MD3Theme.onPrimaryContainer;

		hexButton = button(600, 126, 260, '', beginHex);
		button(876, 126, 160, '复制色值', copyColor);
		button(1052, 126, 168, '粘贴色值', pasteColor);
		label(600, 188, 300, '色相 / 饱和度', 16);
		label(918, 188, 50, '亮度', 16);
		label(990, 188, 210, 'RGB 精细调整', 16);
		wheel = new FlxSprite(600, 220);
		wheel.pixels = buildWheel(296);
		add(wheel);
		wheelDot = marker(18);
		valueStrip = new FlxSprite(924, 220).makeGraphic(28, 296, FlxColor.WHITE, true);
		add(valueStrip);
		valueDot = marker(20);
		for (i in 0...3)
		{
			var y = 258 + i * 80;
			rgbLabels.push(label(990, y - 26, 222, '', 16));
			var strip = new FlxSprite(990, y).makeGraphic(222, 20, FlxColor.WHITE, true);
			rgbStrips.push(strip);
			add(strip);
			rgbDots.push(marker(22));
		}
		var swatchFrame = new FlxSprite(990, 482);
		swatchFrame.pixels = MD3Rounded.createBitmap(222, 34, 9);
		swatchFrame.color = MD3Theme.outline;
		add(swatchFrame);
		swatch = new FlxSprite(992, 484);
		swatch.pixels = MD3Rounded.createBitmap(218, 30, 7);
		add(swatch);
		label(600, 530, 600, '快捷颜色（直接选色，不受当前亮度影响）', 15);
		var presets:Array<Int> = [0xFFFF4455, 0xFFFF9933, 0xFFFFDD44, 0xFF55DD66, 0xFF22DDDD, 0xFF4488FF, 0xFFBB66EE, 0xFFFF66BB, 0xFFFFFFFF, 0xFF000000];
		for (i in 0...presets.length)
		{
			var color = presets[i];
			var item = button(600 + i * 62, 568, 56, '', function() applyRGB(color), 54);
			item.bg.color = MD3Theme.outline;
			var chip = new FlxSprite(item.bg.x + 6, item.bg.y + 6);
			chip.pixels = MD3Rounded.createBitmap(44, 42, 10);
			chip.color = color;
			add(chip);
		}
		statusText = MD3Page.hint(this, '', 676);
		cursor = marker(16);
		cursor.setPosition(800, 360);
		cursor.visible = false;
		loadPreviews();
		refreshSelection();
		FlxG.mouse.visible = true;
	}

	function normalize(data:Array<Array<FlxColor>>, defaults:Array<Array<FlxColor>>):Array<Array<FlxColor>>
	{
		var result:Array<Array<FlxColor>> = [];
		for (i in 0...4)
		{
			var row:Array<FlxColor> = [];
			for (j in 0...3)
			{
				var color:Null<Int> = data != null && i < data.length && data[i] != null && j < data[i].length ? cast data[i][j] : null;
				row.push(color == null ? defaults[i][j] : (color | 0xFF000000));
			}
			result.push(row);
		}
		return result;
	}

	function data():Array<Array<FlxColor>> return pixel ? pixelData : normalData;
	function defaults():Array<Array<FlxColor>> return pixel ? ClientPrefs.defaultData.arrowRGBPixel : ClientPrefs.defaultData.arrowRGB;
	function currentColor():Int return data()[lane][channel];

	function panel(x:Float, y:Float, w:Int, h:Int):Void
	{
		var bg = new FlxSprite(x, y);
		bg.pixels = MD3Rounded.createBitmap(w, h, 22);
		bg.color = MD3Theme.surfaceContainer;
		add(bg);
	}

	function label(x:Float, y:Float, w:Float, text:String, size:Int):FlxText
	{
		var t = new FlxText(x, y, w, text, size);
		t.setFormat(Paths.font('zhongwen.ttf'), size, MD3Theme.onSurfaceVariant);
		add(t);
		return t;
	}

	function button(x:Float, y:Float, w:Int, text:String, action:Void->Void, h:Int = 48):ColorMenuButton
	{
		var bg = new FlxSprite(x, y);
		bg.pixels = MD3Rounded.createBitmap(w, h, 14);
		bg.color = MD3Theme.surfaceContainerHigh;
		add(bg);
		var t = label(x, y + 12, w, text, 18);
		t.alignment = CENTER;
		var b:ColorMenuButton = {bg: bg, label: t, action: action};
		buttons.push(b);
		return b;
	}

	function marker(size:Int):FlxSprite
	{
		var dot = new FlxSprite().makeGraphic(size + 4, size + 4, FlxColor.TRANSPARENT, true);
		FlxSpriteUtil.drawCircle(dot, (size + 4) / 2, (size + 4) / 2, size / 2, FlxColor.TRANSPARENT, {thickness: 4, color: FlxColor.BLACK});
		FlxSpriteUtil.drawCircle(dot, (size + 4) / 2, (size + 4) / 2, size / 2, FlxColor.TRANSPARENT, {thickness: 2, color: FlxColor.WHITE});
		add(dot);
		return dot;
	}

	function buildWheel(size:Int):BitmapData
	{
		var bitmap = new BitmapData(size, size, true, 0);
		var radius = (size - 1) / 2;
		bitmap.lock();
		for (y in 0...size) for (x in 0...size)
		{
			var dx = (x - radius) / radius;
			var dy = (y - radius) / radius;
			var distance = Math.sqrt(dx * dx + dy * dy);
			if (distance <= 1) bitmap.setPixel32(x, y, NoteColorPicker.rgb(Math.atan2(dx, -dy) * 180 / Math.PI, distance, 1));
		}
		bitmap.unlock();
		return bitmap;
	}

	function loadPreview(sprite:FlxSprite, index:Int, size:Int):Void
	{
		if (pixel)
		{
			var graphic = Paths.image(previewSkin);
			sprite.loadGraphic(graphic, true, Std.int(graphic.width / 4), Std.int(graphic.height / 5));
			sprite.animation.add('preview', [index + 4]);
			sprite.antialiasing = false;
		}
		else
		{
			sprite.frames = Paths.getSparrowAtlas(previewSkin);
			sprite.animation.addByPrefix('preview', objects.Note.colArray[index] + '0');
			sprite.antialiasing = ClientPrefs.data.antialiasing;
		}
		sprite.animation.play('preview', true);
		sprite.setGraphicSize(size);
		sprite.updateHitbox();
		sprite.shader = palettes[index].shader;
	}

	function loadPreviews():Void
	{
		previewSkin = (pixel ? 'pixelUI/' : '') + objects.Note.defaultNoteSkin;
		var postfix = objects.Note.getNoteSkinPostfix();
		if (postfix != '' && Paths.fileExists('images/' + previewSkin + postfix + '.png', AssetType.IMAGE)
			&& (pixel || Paths.fileExists('images/' + previewSkin + postfix + '.xml', AssetType.TEXT)))
			previewSkin += postfix;
		for (i in 0...4)
		{
			loadPreview(previews[i], i, 60);
			previews[i].setPosition(86 + i * 120, 234);
		}
		loadLargePreview();
	}

	function loadLargePreview():Void
	{
		loadPreview(largePreview, lane, 156);
		largePreview.setPosition(340, 416);
	}

	function selectStyle(value:Bool):Void
	{
		if (pixel == value) return;
		finishHex(); cancelPointer();
		pixel = value;
		loadPreviews();
		refreshSelection();
	}
	function selectLane(index:Int):Void
	{
		if (lane == index) return;
		finishHex(); cancelPointer();
		lane = index;
		loadLargePreview();
		refreshSelection();
	}
	function selectChannel(index:Int):Void
	{
		if (channel == index) return;
		finishHex(); cancelPointer();
		channel = index;
		refreshSelection();
	}

	function highlight(items:Array<ColorMenuButton>, selected:Int):Void
	{
		for (i in 0...items.length)
		{
			items[i].bg.color = i == selected ? MD3Theme.primaryContainer : MD3Theme.surfaceContainerHigh;
			items[i].label.color = i == selected ? MD3Theme.onPrimaryContainer : MD3Theme.onSurface;
		}
	}
	function refreshSelection():Void
	{
		picker.select(currentColor());
		highlight(styleButtons, pixel ? 1 : 0);
		highlight(laneButtons, lane);
		highlight(channelButtons, channel);
		selectionText.text = directions[lane] + '方向 · ' + channels[channel];
		refreshColors();
	}

	function refreshColors():Void
	{
		for (i in 0...4)
		{
			var row = data()[i];
			if (palettes[i].r != row[0]) palettes[i].r = row[0];
			if (palettes[i].g != row[1]) palettes[i].g = row[1];
			if (palettes[i].b != row[2]) palettes[i].b = row[2];
		}
		var color:FlxColor = currentColor();
		hexButton.label.text = hexDraft == null ? '#' + color.toHexString(false, false) : '#' + hexDraft + '_';
		hexButton.label.color = MD3Theme.onSurface; // Never tint text black with the selected color.
		swatch.color = color;
		var angle = picker.hue * Math.PI / 180;
		wheelDot.setPosition(wheel.x + wheel.width / 2 + Math.sin(angle) * picker.saturation * (wheel.width - 1) / 2 - wheelDot.width / 2,
			wheel.y + wheel.height / 2 - Math.cos(angle) * picker.saturation * (wheel.height - 1) / 2 - wheelDot.height / 2);
		valueDot.setPosition(valueStrip.x + valueStrip.width / 2 - valueDot.width / 2,
			valueStrip.y + (1 - picker.brightness) * (valueStrip.height - 1) - valueDot.height / 2);
		var ramp = NoteColorPicker.rgb(picker.hue, picker.saturation, 1);
		if (drawnRamp != ramp)
		{
			drawnRamp = ramp;
			var bitmap = valueStrip.pixels;
			bitmap.lock();
			for (y in 0...296)
			{
				rampRect.setTo(0, y, 28, 1);
				bitmap.fillRect(rampRect, NoteColorPicker.rgb(picker.hue, picker.saturation, 1 - y / 295.0));
			}
			bitmap.unlock();
			valueStrip.dirty = true;
		}
		if (drawnColor == currentColor()) return;
		drawnColor = currentColor();
		var values:Array<Int> = [color.red, color.green, color.blue];
		var names = ['R', 'G', 'B'];
		for (i in 0...3)
		{
			rgbLabels[i].text = names[i] + '   ' + values[i];
			rgbDots[i].setPosition(rgbStrips[i].x + values[i] / 255.0 * 221 - rgbDots[i].width / 2, rgbStrips[i].y + 10 - rgbDots[i].height / 2);
			var bitmap = rgbStrips[i].pixels;
			bitmap.lock();
			for (x in 0...222)
			{
				var component = Math.round(x / 221.0 * 255);
				var shade = 0xFF000000 | ((i == 0 ? component : values[0]) << 16) | ((i == 1 ? component : values[1]) << 8) | (i == 2 ? component : values[2]);
				rampRect.setTo(x, 0, 1, 20);
				bitmap.fillRect(rampRect, shade);
			}
			bitmap.unlock();
			rgbStrips[i].dirty = true;
		}
	}

	function writeColor(color:Int):Void
	{
		color |= 0xFF000000;
		if (currentColor() != color) { data()[lane][channel] = color; dirty = true; }
		refreshColors();
	}
	function applyRGB(color:Int):Void
	{
		picker.select(color);
		writeColor(color);
	}
	function resetChannel():Void
	{
		applyRGB(defaults()[lane][channel]);
		message('已重置当前颜色');
	}
	function resetLane():Void
	{
		for (i in 0...3)
		{
			var color = defaults()[lane][i];
			if (data()[lane][i] != color) { data()[lane][i] = color; dirty = true; }
		}
		refreshSelection();
		message('已重置' + directions[lane] + '方向的全部三个颜色');
	}
	function copyColor():Void
	{
		var color:FlxColor = currentColor();
		Clipboard.text = '#' + color.toHexString(false, false);
		message('已复制色值');
	}
	function pasteColor():Void
	{
		var color = NoteColorPicker.parseHex(Clipboard.text);
		if (color == null) { message('粘贴失败：需要六位 HEX 色值，如 #C24B99'); return; }
		applyRGB(color);
		message('已粘贴色值');
	}
	function beginHex():Void
	{
		hexDraft = '';
		ClientPrefs.toggleVolumeKeys(false);
		message('键盘输入六位 HEX；手机可使用粘贴色值或 RGB 滑条');
		refreshColors();
	}
	function finishHex(cancel:Bool = false):Void
	{
		if (hexDraft == null) return;
		var parsed = NoteColorPicker.parseHex(hexDraft);
		hexDraft = null;
		ClientPrefs.toggleVolumeKeys(true);
		if (!cancel && parsed != null) applyRGB(parsed);
		else { refreshColors(); if (!cancel) message('HEX 未满六位，已保留原颜色'); }
	}
	function message(text:String):Void { statusText.text = text; statusTime = 3; }

	function inside(sprite:FlxSprite, x:Float, y:Float, pad:Float = 0):Bool
		return x >= sprite.x - pad && x <= sprite.x + sprite.width + pad && y >= sprite.y - pad && y <= sprite.y + sprite.height + pad;

	function beginPointer(x:Float, y:Float):Void
	{
		finishHex();
		pressX = x; pressY = y; pressButton = null; drag = -1;
		dragX = Math.NaN; dragY = Math.NaN;
		var dx = (x - wheel.x - wheel.width / 2) / (wheel.width / 2);
		var dy = (y - wheel.y - wheel.height / 2) / (wheel.height / 2);
		if (dx * dx + dy * dy <= 1) drag = 0;
		else if (inside(valueStrip, x, y, 12)) drag = 1;
		else for (i in 0...3) if (inside(rgbStrips[i], x, y, 12)) { drag = i + 2; break; }
		if (drag >= 0) movePointer(x, y);
		else for (b in buttons) if (inside(b.bg, x, y)) { pressButton = b; b.bg.alpha = 0.7; break; }
	}
	function movePointer(x:Float, y:Float):Void
	{
		if (drag < 0 || (x == dragX && y == dragY)) return;
		dragX = x; dragY = y;
		if (drag == 0)
		{
			picker.pickWheel((x - wheel.x - wheel.width / 2) / ((wheel.width - 1) / 2), (y - wheel.y - wheel.height / 2) / ((wheel.height - 1) / 2));
			writeColor(picker.color());
		}
		else if (drag == 1)
		{
			picker.setBrightness(1 - (y - valueStrip.y) / (valueStrip.height - 1));
			writeColor(picker.color());
		}
		else if (drag >= 2)
		{
			var index = drag - 2;
			var color:FlxColor = currentColor();
			var component = Math.round(FlxMath.bound((x - rgbStrips[index].x) / (rgbStrips[index].width - 1), 0, 1) * 255);
			applyRGB(0xFF000000 | ((index == 0 ? component : color.red) << 16) | ((index == 1 ? component : color.green) << 8) | (index == 2 ? component : color.blue));
		}
	}
	function endPointer(x:Float, y:Float):Void
	{
		if (drag >= 0) movePointer(x, y);
		var b = pressButton;
		var activate = b != null && inside(b.bg, x, y) && Math.abs(x - pressX) < 24 && Math.abs(y - pressY) < 24;
		cancelPointer();
		if (activate) b.action();
	}
	function cancelPointer():Void
	{
		if (pressButton != null) pressButton.bg.alpha = 1;
		pressButton = null; drag = -1;
	}

	override function update(elapsed:Float)
	{
		if (closing) return;
		super.update(elapsed);
		statusTime -= elapsed;
		if (statusTime <= 0) statusText.text = '修改自动保存 · R 重置当前颜色 / Shift+R 重置音符 · 方向键选择 · 返回退出';
		if (hexDraft != null)
		{
			if (FlxG.keys.justPressed.ESCAPE) finishHex(true);
			else if (FlxG.keys.justPressed.ENTER) finishHex();
			else if (FlxG.keys.justPressed.BACKSPACE) { hexDraft = hexDraft.substr(0, Std.int(Math.max(0, hexDraft.length - 1))); refreshColors(); }
			else
			{
				var key:FlxKey = cast FlxG.keys.firstJustPressed();
				if (keyDigits.exists(key) && hexDraft.length < 6)
				{
					hexDraft += keyDigits.get(key);
					if (hexDraft.length == 6) finishHex(); else refreshColors();
				}
			}
		}
		else
		{
			if (controls.BACK #if android || FlxG.android.justReleased.BACK #end) { exitMenu(); return; }
			if (FlxG.keys.justPressed.CONTROL) selectStyle(!pixel);
			if (controls.RESET)
			{
				if (FlxG.keys.pressed.SHIFT || FlxG.gamepads.anyPressed(LEFT_SHOULDER)) resetLane(); else resetChannel();
			}
			if (controls.UI_LEFT_P) selectLane((lane + 3) % 4);
			if (controls.UI_RIGHT_P) selectLane((lane + 1) % 4);
			if (controls.UI_UP_P) selectChannel((channel + 2) % 3);
			if (controls.UI_DOWN_P) selectChannel((channel + 1) % 3);
		}
		mouseCooldown = Math.max(0, mouseCooldown - elapsed);
		#if mobile
		var found = false;
		for (touch in FlxG.touches.list)
		{
			if (touchId == -1 && touch.justPressed)
			{
				cancelPointer(); mouseDown = controllerDown = false;
				touchId = touch.touchPointID;
				cursorMode = false; controls.controllerMode = false;
				beginPointer(touch.x, touch.y);
			}
			if (touch.touchPointID == touchId)
			{
				found = true; mouseCooldown = 0.25;
				if (touch.justReleased) { endPointer(touch.x, touch.y); touchId = -1; break; }
				else if (touch.pressed) movePointer(touch.x, touch.y);
			}
		}
		if (touchId != -1 && !found) { touchId = -1; cancelPointer(); }
		#end
		if (closing) return;
		if (touchId == -1 && mouseCooldown == 0)
		{
			if (FlxG.mouse.justPressed)
			{
				cursorMode = false; controls.controllerMode = false; mouseDown = true; controllerDown = false;
				beginPointer(FlxG.mouse.x, FlxG.mouse.y);
			}
			else if (mouseDown)
			{
				if (FlxG.mouse.justReleased) { endPointer(FlxG.mouse.x, FlxG.mouse.y); mouseDown = false; }
				else if (FlxG.mouse.pressed) movePointer(FlxG.mouse.x, FlxG.mouse.y);
				else { mouseDown = false; cancelPointer(); }
			}
		}
		if (closing) return;
		if (touchId == -1 && !mouseDown)
		{
			for (pad in FlxG.gamepads.getActiveGamepads())
			{
				var x = pad.getXAxis(LEFT_ANALOG_STICK);
				var y = pad.getYAxis(LEFT_ANALOG_STICK);
				if (Math.abs(x) > 0.15 || Math.abs(y) > 0.15)
				{
					cursorMode = true; controls.controllerMode = true;
					cursor.x = FlxMath.bound(cursor.x + x * 650 * elapsed, 0, FlxG.width - cursor.width);
					cursor.y = FlxMath.bound(cursor.y + y * 650 * elapsed, 0, FlxG.height - cursor.height);
				}
			}
			var pressed = FlxG.gamepads.anyJustPressed(A);
			if (pressed && hexDraft == null) { cursorMode = true; controllerDown = true; beginPointer(cursor.x + cursor.width / 2, cursor.y + cursor.height / 2); }
			else if (controllerDown)
			{
				if (FlxG.gamepads.anyPressed(A)) movePointer(cursor.x + cursor.width / 2, cursor.y + cursor.height / 2);
				else { endPointer(cursor.x + cursor.width / 2, cursor.y + cursor.height / 2); controllerDown = false; }
			}
		}
		if (closing) return;
		cursor.visible = cursorMode;
		FlxG.mouse.visible = !cursorMode;
		// Coalesce edits until the gesture ends; on failure retry only on close.
		if (dirty && !saveFailed && drag < 0 && !mouseDown && !controllerDown && touchId == -1) saveColors();
	}

	function saveColors():Void
	{
		FlxG.save.data.arrowRGB = normalData;
		FlxG.save.data.arrowRGBPixel = pixelData;
		saveFailed = !FlxG.save.flush();
		if (saveFailed) message('音符颜色未能写入存档');
		else dirty = false;
	}
	function exitMenu():Void { FlxG.sound.play(Paths.sound('cancelMenu')); close(); }
	override public function close()
	{
		if (closing) return;
		finishHex(); cancelPointer();
		if (dirty) saveColors();
		closing = true;
		FlxG.mouse.visible = previousMouse;
		controls.controllerMode = oldControllerMode;
		super.close();
	}
	override function destroy():Void
	{
		if (!closing) { finishHex(); if (dirty) saveColors(); }
		ClientPrefs.toggleVolumeKeys(true);
		FlxG.mouse.visible = previousMouse;
		controls.controllerMode = oldControllerMode;
		super.destroy();
	}
}
