package options;

import flixel.FlxG;
import flixel.FlxSprite;
import flixel.text.FlxText;
import flixel.util.FlxColor;
import flixel.math.FlxMath;
import flixel.math.FlxPoint;
import flixel.input.keyboard.FlxKey;
import flixel.input.gamepad.FlxGamepadInputID;
import flixel.input.gamepad.FlxGamepad;
import flixel.util.FlxDestroyUtil;
import backend.ClientPrefs;
import backend.Controls;
import backend.InputFormatter;
import objects.Alphabet;
import ui.md3.MD3Page;
import ui.md3.MD3Theme;
import ui.md3.MD3Rounded;
import ui.md3.FrostPanel;

/**
 * 按键设置(MD3 版): 对齐设置/选曲页版式。
 * - 每个绑定行一张 48 高圆角卡片: 左侧动作名, 右侧两枚键位胶囊(键1/键2);
 * - 小节标题(NOTES/UI/音量/调试)为 13px 小字, 不占卡片;
 * - 右上角圆钮: 键盘/手柄模式切换 + 恢复默认;
 * - 改键态: 半透明面板显示动作名与槽位, 按新键生效, Esc 取消, Backspace 清除;
 * - 鼠标/触屏可点卡片行与键胶囊; 数据层(options/keyBinds/gamepadBinds)零改动。
 */
class ControlsSubState extends MusicBeatSubstate
{
	var options:Array<Dynamic> = [
		[true, 'NOTES'],
		[true, 'Left', 'note_left', '左箭头'],
		[true, 'Down', 'note_down', '下箭头'],
		[true, 'Up', 'note_up', '上箭头'],
		[true, 'Right', 'note_right', '右箭头'],
		[true],
		[true, 'UI'],
		[true, 'Left', 'ui_left', '界面左'],
		[true, 'Down', 'ui_down', '界面下'],
		[true, 'Up', 'ui_up', '界面上'],
		[true, 'Right', 'ui_right', '界面右'],
		[true],
		[true, 'Reset', 'reset', '重置'],
		[true, 'Accept', 'accept', '确认'],
		[true, 'Back', 'back', '返回'],
		[true, 'Pause', 'pause', '暂停'],
		[true],
		[true, '音量'],
		[false, '静音', 'volume_mute', '静音'],
		[false, '音量加', 'volume_up', '音量加'],
		[false, '音量减', 'volume_down', '音量减'],
		[true],
		[true, 'DEBUG'],
		[true, '调试键 1', 'debug_1', '调试键 1'],
		[true, '调试键 2', 'debug_2', '调试键 2']
	];

	static inline var ROW_H:Float = 48;
	static inline var ROW_GAP:Float = 10;
	static inline var ROW_W:Float = 620;
	static inline var ROW_X:Float = 90;
	static inline var LIST_TOP:Float = 84;
	static inline var VISIBLE_ROWS:Int = 8;
	static inline var KEY_PILL_W:Float = 130;
	static inline var KEY_PILL_H:Float = 34;
	static inline var PANEL_MARGIN:Float = 28;

	var curOptions:Array<Int>;
	var groupTitles:Map<Int, String> = new Map();	// myID -> 小节标题
	var scrollOffset:Int = 0;

	var onKeyboardMode:Bool = true;
	var binding:Bool = false;
	public var curSelected:Int = 0;
	public var curAlt:Bool = false;
	var holdingEsc:Float = 0;

	// MD3 绘制层
	var rowCards:Array<FlxSprite> = [];
	var rowLabels:Array<FlxText> = [];
	var pillSprites:Array<FlxSprite> = [];
	var pillTextRefs:Array<FlxText> = [];
	var pillSlot:Array<Int> = [];			// pillIdx -> 0/1 (精灵索引 = row*2+slot)
	var sectionTexts:Array<FlxText> = [];
	var sectionOfMyID:Map<Int, Int> = new Map();	// myID -> sectionTexts 下标
	var myIdToRow:Map<Int, Int> = new Map();		// myID -> 可绑定行序(-1=非行)

	var selectBar:FlxSprite;
	var modeIcon:FlxSprite;
	var resetIcon:FlxSprite;
	var hintText:FlxText;
	var mousePill:Null<Int> = null;

	// 改键态面板
	var bindPanel:FlxSprite;
	var bindCard:FlxSprite;
	var bindTitle:FlxText;
	var bindSlot:FlxText;
	var bindHint:FlxText;
	var pillFlash:Float = 0;
	var flashPill:Null<Int> = null;

	static var defaultKey:String = 'Reset to Default Keys';


	public function new()
	{
		super();

		options.push([true]);
		options.push([true]);
		options.push([true, defaultKey]);

		var bg:FlxSprite = new FlxSprite().makeGraphic(FlxG.width, FlxG.height, MD3Theme.surface);
		bg.scrollFactor.set();
		add(bg);
		var bar:FlxSprite = new FlxSprite(0, 0).makeGraphic(FlxG.width, 6, MD3Theme.primary);
		add(bar);

		MD3Page.title(this, '按键设置');
		hintText = MD3Page.hint(this, '↑↓ 选择 · ←→ 换槽位 · Enter 改键 · CTRL 键盘/手柄', FlxG.height - 40);

		// 右上角圆钮: 模式切换 + 恢复默认
		var bx:Float = FlxG.width - MD3Page.MARGIN - MD3Page.BTN;
		var pair = MD3Page.button(this, bx, MD3Page.BTN_TOP, null);
		modeIcon = pair.icon;
		modeIcon.pixels = keyIcon();
		var pair2 = MD3Page.button(this, bx - (MD3Page.BTN + MD3Page.BTN_GAP), MD3Page.BTN_TOP, null);
		resetIcon = pair2.icon;
		resetIcon.pixels = MD3Rounded.createResetIcon(28, 3);

		selectBar = new FlxSprite().makeGraphic(Std.int(ROW_W), Std.int(ROW_H), MD3Theme.primaryContainer);
		selectBar.alpha = 0.55;
		add(selectBar);

		buildRows();
		updateScroll(0, false);
		playModeIcon();

		#if mobile
		addVirtualPad('LEFT_FULL', 'A_B');
		#end
	}

	function keyIcon():openfl.display.BitmapData
	{
		// 简易键盘/手柄图标: 键盘=实心圆角块, 手柄=描边块
		return onKeyboardMode
			? MD3Rounded.createBitmap(28, 20, 4)
			: MD3Rounded.createIconStar(20, 2);
	}

	function playModeIcon():Void
	{
		modeIcon.color = onKeyboardMode ? MD3Theme.primary : MD3Theme.onSurfaceVariant;
	}

	function buildRows():Void
	{
		curOptions = [];
		var rowIdx:Int = 0;
		var myID:Int = 0;
		for (i in 0...options.length)
		{
			var option:Array<Dynamic> = options[i];
			if(!(option[0] || onKeyboardMode)) { myID++; continue; }
			if(option.length > 1)
			{
				var isDefaultKey:Bool = (option[1] == defaultKey);
				var isCentered:Bool = (option.length < 3);
				var isSection:Bool = (!isDefaultKey && isCentered);
				if (isSection)
				{
					// 小节标题
					var t:FlxText = new FlxText(ROW_X + 4, 0, ROW_W, option[1], 13);
					t.setFormat(Paths.font('zhongwen.ttf'), 13, MD3Theme.onSurfaceVariant);
					add(t);
					sectionTexts.push(t);
					sectionOfMyID.set(myID, sectionTexts.length - 1);
					groupTitles.set(myID, option[1]);
				}
				else if (isDefaultKey)
				{
					// 旧的整行重置不再作为列表行(右上角圆钮负责), 跳过
				}
				else
				{
					// 绑定行卡片
					var y:Float = 0;
					var card:FlxSprite = new FlxSprite(ROW_X, y);
					card.pixels = FrostPanel.skin(Std.int(ROW_W), Std.int(ROW_H), 14);
					card.color = MD3Theme.surfaceContainerHigh;
					add(card);
					rowCards.push(card);

					var label:FlxText = new FlxText(ROW_X + 20, 0, 260, option[3], 17);
					label.setFormat(Paths.font('zhongwen.ttf'), 17, MD3Theme.onSurface);
					add(label);
					rowLabels.push(label);

					// 两枚键位胶囊(顺序: row*2+slot)
					for (n in 0...2)
					{
						var px:Float = ROW_X + ROW_W - (KEY_PILL_W + 14) * (2 - n) - 18;
						var pb:FlxSprite = new FlxSprite(px, 0).makeGraphic(Std.int(KEY_PILL_W), Std.int(KEY_PILL_H), MD3Theme.surface);
						pb.alpha = 0.9;
						add(pb);
						pillSprites.push(pb);
						var pt:FlxText = new FlxText(px, 0, KEY_PILL_W, '', 14);
						pt.setFormat(Paths.font('zhongwen.ttf'), 14, MD3Theme.onSurface, flixel.text.FlxTextAlign.CENTER);
						add(pt);
						pillTextRefs.push(pt);
						pillSlot.push(n);
					}

					curOptions.push(i);
					myIdToRow.set(myID, rowIdx);
					rowIdx++;
				}
			}
			myID++;
		}
		// pill 精灵已按 (row, slot) 顺序创建: 索引 = row*2+slot, 直接用 pillSprites/pillTextRefs
		refreshPillTexts();
	}

	function refreshPillTexts():Void
	{
		if (curOptions == null) return;
		for (row in 0...curOptions.length)
		{
			var option:Array<Dynamic> = options[curOptions[row]];
			for (n in 0...2)
			{
				var key:String = keyNameOf(option[2], n);
				var pi:Int = row * 2 + n;
				if (pi < pillTextRefs.length && pillTextRefs[pi] != null)
					pillTextRefs[pi].text = key;
			}
		}
	}

	function keyNameOf(bindKey:String, slot:Int):String
	{
		if (onKeyboardMode)
		{
			var savKey:Array<Null<FlxKey>> = ClientPrefs.keyBinds.get(bindKey);
			return InputFormatter.getKeyName((savKey[slot] != null) ? savKey[slot] : NONE);
		}
		else
		{
			var savKey:Array<Null<FlxGamepadInputID>> = ClientPrefs.gamepadBinds.get(bindKey);
			return InputFormatter.getGamepadName((savKey[slot] != null) ? savKey[slot] : NONE);
		}
	}

	override function update(elapsed:Float)
	{
		super.update(elapsed);

		if (pillFlash > 0)
		{
			pillFlash -= elapsed;
			if (flashPill != null && flashPill < pillSprites.length && pillSprites[flashPill] != null)
			{
				var b:FlxSprite = pillSprites[flashPill];
				b.color = (pillFlash > 0) ? MD3Theme.primary : MD3Theme.surface;
			}
			if (pillFlash <= 0) flashPill = null;
		}

		if(!binding)
		{
			if(controls.BACK) { close(); return; }
			if(FlxG.keys.justPressed.CONTROL || FlxG.gamepads.anyJustPressed(LEFT_SHOULDER) || FlxG.gamepads.anyJustPressed(RIGHT_SHOULDER)
				|| (modeIcon != null && mouseHit(modeIcon))) swapMode();

			if (resetIcon != null && mouseHit(resetIcon))
			{
				ClientPrefs.resetKeys(!onKeyboardMode);
				ClientPrefs.reloadVolumeKeys();
				refreshPillTexts();
				FlxG.sound.play(Paths.sound('cancelMenu'));
				return;
			}

			if(FlxG.keys.justPressed.LEFT #if mobile || virtualPad.getButton('buttonLeft').justPressed #end || FlxG.gamepads.anyJustPressed(DPAD_LEFT)) updateAlt(true);
			else if(FlxG.keys.justPressed.RIGHT #if mobile || virtualPad.getButton('buttonRight').justPressed #end || FlxG.gamepads.anyJustPressed(DPAD_RIGHT)) updateAlt(true);
			if(FlxG.keys.justPressed.UP #if mobile || virtualPad.getButton('buttonUp').justPressed #end || FlxG.gamepads.anyJustPressed(DPAD_UP)) updateScroll(-1, true);
			else if(FlxG.keys.justPressed.DOWN #if mobile || virtualPad.getButton('buttonDown').justPressed #end || FlxG.gamepads.anyJustPressed(DPAD_DOWN)) updateScroll(1, true);

			// 鼠标: 悬停选行, 点击键胶囊进入改键
			handleMouse();

			if(FlxG.keys.justPressed.ENTER #if mobile || virtualPad.getButton('buttonA').justPressed #end || FlxG.gamepads.anyJustPressed(START) || FlxG.gamepads.anyJustPressed(A))
				startBinding(curAlt ? 1 : 0);
		}
		else
		{
			var altNum:Int = curAlt ? 1 : 0;
			var curOption:Array<Dynamic> = options[curOptions[curSelected]];
			if(FlxG.keys.pressed.ESCAPE || FlxG.gamepads.anyPressed(B))
			{
				holdingEsc += elapsed;
				if(holdingEsc > 0.5) { FlxG.sound.play(Paths.sound('cancelMenu')); closeBinding(); }
			}
			else if (FlxG.keys.pressed.BACKSPACE || FlxG.gamepads.anyPressed(BACK))
			{
				holdingEsc += elapsed;
				if(holdingEsc > 0.5)
				{
					ClientPrefs.keyBinds.get(curOption[2])[altNum] = NONE;
					ClientPrefs.clearInvalidKeys(curOption[2]);
					refreshPillTexts();
					FlxG.sound.play(Paths.sound('cancelMenu'));
					closeBinding();
				}
			}
			else
			{
				holdingEsc = 0;
				var changed:Bool = false;
				var curKeys:Array<FlxKey> = ClientPrefs.keyBinds.get(curOption[2]);
				var curButtons:Array<FlxGamepadInputID> = ClientPrefs.gamepadBinds.get(curOption[2]);

				if(onKeyboardMode)
				{
					if(FlxG.keys.justPressed.ANY || FlxG.keys.justReleased.ANY)
					{
						var keyPressed:Int = FlxG.keys.firstJustPressed();
						var keyReleased:Int = FlxG.keys.firstJustReleased();
						if (keyPressed > -1 && keyPressed != FlxKey.ESCAPE && keyPressed != FlxKey.BACKSPACE)
						{
							curKeys[altNum] = keyPressed;
							changed = true;
						}
						else if (keyReleased > -1 && (keyReleased == FlxKey.ESCAPE || keyReleased == FlxKey.BACKSPACE))
						{
							curKeys[altNum] = keyReleased;
							changed = true;
						}
					}
				}
				else if(FlxG.gamepads.anyJustPressed(ANY) || FlxG.gamepads.anyJustPressed(LEFT_TRIGGER) || FlxG.gamepads.anyJustPressed(RIGHT_TRIGGER) || FlxG.gamepads.anyJustReleased(ANY))
				{
					var keyPressed:Null<FlxGamepadInputID> = NONE;
					var keyReleased:Null<FlxGamepadInputID> = NONE;
					if(FlxG.gamepads.anyJustPressed(LEFT_TRIGGER)) keyPressed = LEFT_TRIGGER;
					else if(FlxG.gamepads.anyJustPressed(RIGHT_TRIGGER)) keyPressed = RIGHT_TRIGGER;
					else
					{
						for (i in 0...FlxG.gamepads.numActiveGamepads)
						{
							var gamepad:FlxGamepad = FlxG.gamepads.getByID(i);
							if(gamepad != null)
							{
								keyPressed = gamepad.firstJustPressedID();
								keyReleased = gamepad.firstJustReleasedID();
								if(keyPressed == null) keyPressed = NONE;
								if(keyReleased == null) keyReleased = NONE;
								if(keyPressed != NONE || keyReleased != NONE) break;
							}
						}
					}

					if (keyPressed != NONE && keyPressed != FlxGamepadInputID.BACK && keyPressed != FlxGamepadInputID.B)
					{
						curButtons[altNum] = keyPressed;
						changed = true;
					}
					else if (keyReleased != NONE && (keyReleased == FlxGamepadInputID.BACK || keyReleased == FlxGamepadInputID.B))
					{
						curButtons[altNum] = keyReleased;
						changed = true;
					}
				}

				if(changed)
				{
					if (onKeyboardMode)
					{
						if(curKeys[altNum] == curKeys[1 - altNum])
							curKeys[1 - altNum] = FlxKey.NONE;
					}
					else
					{
						if(curButtons[altNum] == curButtons[1 - altNum])
							curButtons[1 - altNum] = FlxGamepadInputID.NONE;
					}
					ClientPrefs.clearInvalidKeys(curOption[2]);
					refreshPillTexts();
					flashPill = curSelected * 2 + altNum;
					pillFlash = 0.35;
					FlxG.sound.play(Paths.sound('confirmMenu'));
					closeBinding();
				}
			}
		}
		super.update(elapsed);
	}

	function handleMouse():Void
	{
		var mx:Float = FlxG.mouse.x;
		var my:Float = FlxG.mouse.y;
		// 悬停选行
		for (row in 0...rowCards.length)
		{
			var c:FlxSprite = rowCards[row];
			if (c == null || !c.visible) continue;
			if (mx >= c.x && mx <= c.x + c.width && my >= c.y && my <= c.y + c.height)
			{
				if (row != curSelected) { curSelected = row; updateScroll(0, false); FlxG.sound.play(Paths.sound('scrollMenu')); }
				if (FlxG.mouse.justPressed)
				{
					// 点在键胶囊上: 进入对应槽位改键
					var pi:Int = mousePill;
					if (pi >= 0 && pi < pillSlot.length)
					{
						curAlt = (pillSlot[pi] == 1);
						startBinding(pillSlot[pi]);
					}
				}
				return;
			}
		}
		// 记录悬停胶囊
		mousePill = null;
		for (pi in 0...pillSprites.length)
		{
			var b:FlxSprite = pillSprites[pi];
			if (b == null || !b.visible) continue;
			if (mx >= b.x && mx <= b.x + b.width && my >= b.y && my <= b.y + b.height)
			{
				mousePill = pi;
				break;
			}
		}
	}

	function mouseHit(spr:FlxSprite):Bool
	{
		if (spr == null || !spr.visible) return false;
		return FlxG.mouse.justPressed && FlxG.mouse.x >= spr.x - 8 && FlxG.mouse.x <= spr.x + spr.width + 8
			&& FlxG.mouse.y >= spr.y - 8 && FlxG.mouse.y <= spr.y + spr.height + 8;
	}

	function startBinding(slot:Int):Void
	{
		if (curOptions == null || curOptions.length == 0) return;
		var opt:Array<Dynamic> = options[curOptions[curSelected]];
		if (opt == null || opt.length < 3) return;
		curAlt = (slot == 1);
		updateScroll(0, false);

		bindPanel = new FlxSprite().makeGraphic(FlxG.width, FlxG.height, 0xB0101015);
		add(bindPanel);
		bindCard = new FlxSprite(FlxG.width / 2 - 280, FlxG.height / 2 - 120);
		bindCard.pixels = FrostPanel.skin(560, 240, MD3Theme.CORNER_XL);
		bindCard.color = MD3Theme.surfaceContainerHigh;
		bindCard.alpha = FrostPanel.cardAlpha(1);
		add(bindCard);
		bindTitle = new FlxText(bindCard.x + 24, bindCard.y + 44, 512, '正在设置：' + opt[3], 24);
		bindTitle.setFormat(Paths.font('zhongwen.ttf'), 26, MD3Theme.onSurface, flixel.text.FlxTextAlign.CENTER);
		add(bindTitle);
		bindSlot = new FlxText(bindCard.x + 24, bindCard.y + 96, 512, '按任意键设置 · 槽位 ' + (curAlt ? '2' : '1'), 18);
		bindSlot.setFormat(Paths.font('zhongwen.ttf'), 20, MD3Theme.primary, flixel.text.FlxTextAlign.CENTER);
		add(bindSlot);
		bindHint = new FlxText(bindCard.x + 24, bindCard.y + 150, 512, '按住 Esc 取消 · 按住 Backspace 清除此键', 14);
		bindHint.setFormat(Paths.font('zhongwen.ttf'), 14, MD3Theme.onSurfaceVariant, flixel.text.FlxTextAlign.CENTER);
		add(bindHint);

		binding = true;
		holdingEsc = 0;
		ClientPrefs.toggleVolumeKeys(false);
		FlxG.sound.play(Paths.sound('scrollMenu'));
	}

	function closeBinding()
	{
		binding = false;
		if (bindPanel != null) { remove(bindPanel); bindPanel.destroy(); bindPanel = null; }
		if (bindCard != null) { remove(bindCard); bindCard.destroy(); bindCard = null; }
		if (bindTitle != null) { remove(bindTitle); bindTitle.destroy(); bindTitle = null; }
		if (bindSlot != null) { remove(bindSlot); bindSlot.destroy(); bindSlot = null; }
		if (bindHint != null) { remove(bindHint); bindHint.destroy(); bindHint = null; }
		ClientPrefs.reloadVolumeKeys();
	}

	function updateScroll(?move:Int = 0, sound:Bool = true):Void
	{
		if (move != 0)
		{
			curSelected += move;
			if(curSelected < 0) curSelected = curOptions.length - 1;
			else if (curSelected >= curOptions.length) curSelected = 0;
		}
		if (curSelected < 0) curSelected = 0;

		// 滚动窗口
		if (curSelected < scrollOffset) scrollOffset = curSelected;
		if (curSelected > scrollOffset + VISIBLE_ROWS - 1) scrollOffset = curSelected - VISIBLE_ROWS + 1;
		if (scrollOffset < 0) scrollOffset = 0;
		var maxOff:Int = curOptions.length - VISIBLE_ROWS;
		if (scrollOffset > maxOff) scrollOffset = maxOff;
		if (scrollOffset < 0) scrollOffset = 0;

		// 卡片/胶囊/小节标题定位
		for (row in 0...rowCards.length)
		{
			var slot:Int = row - scrollOffset;
			var vis:Bool = slot >= 0 && slot < VISIBLE_ROWS;
			rowCards[row].visible = vis;
			rowLabels[row].visible = vis;
			if (vis)
			{
				var y:Float = LIST_TOP + slot * (ROW_H + ROW_GAP);
				rowCards[row].y = y;
				rowLabels[row].y = y + (ROW_H - rowLabels[row].height) * 0.5;
				var sel:Bool = (row == curSelected);
				rowCards[row].color = sel ? MD3Theme.primaryContainer : MD3Theme.surfaceContainerHigh;
				rowLabels[row].color = sel ? MD3Theme.onPrimaryContainer : MD3Theme.onSurface;
				for (n in 0...2)
				{
					var pi:Int = row * 2 + n;
					var b:FlxSprite = (pi < pillSprites.length) ? pillSprites[pi] : null;
					var t:FlxText = (pi < pillTextRefs.length) ? pillTextRefs[pi] : null;
					if (b == null) continue;
					b.visible = vis;
					b.x = ROW_X + ROW_W - (KEY_PILL_W + 14) * (2 - n) - 18;
					b.y = y + (ROW_H - KEY_PILL_H) * 0.5;
					b.color = (sel && curAlt == (n == 1)) ? MD3Theme.primary : MD3Theme.surface;
					if (t != null) { t.visible = vis; t.x = b.x; t.y = b.y + (KEY_PILL_H - t.height) * 0.5; }
				}
			}
			else
			{
				for (n in 0...2)
				{
					var pi:Int = row * 2 + n;
					var b:FlxSprite = (pi < pillSprites.length) ? pillSprites[pi] : null;
					var t:FlxText = (pi < pillTextRefs.length) ? pillTextRefs[pi] : null;
					if (b != null) b.visible = false;
					if (t != null) t.visible = false;
				}
			}
		}

		// 小节标题: 依其 myID 对应的下一可见行的槽位定位(简化: 跟随滚动窗口)
		var myID:Int = 0;
		var rowIdx:Int = 0;
		for (i in 0...options.length)
		{
			var option:Array<Dynamic> = options[i];
			if(!(option[0] || onKeyboardMode)) { myID++; continue; }
			if (option.length > 1)
			{
				var isDefaultKey:Bool = (option[1] == defaultKey);
				var isCentered:Bool = (option.length < 3);
				var isSection:Bool = (!isDefaultKey && isCentered);
				if (isSection && sectionOfMyID.exists(myID))
				{
					var st:FlxText = sectionTexts[sectionOfMyID.get(myID)];
					var nearestRow:Int = rowIdx;
					var slot:Int = nearestRow - scrollOffset;
					st.visible = slot >= 0 && slot < VISIBLE_ROWS;
					var y:Float = LIST_TOP + slot * (ROW_H + ROW_GAP) - 22;
					if (slot < 0) y = LIST_TOP - 40 + slot * (ROW_H + ROW_GAP);
					st.x = ROW_X + 4;
					st.y = y;
				}
				if (!isDefaultKey && !isSection) rowIdx++;
			}
			myID++;
		}

		if (sound) FlxG.sound.play(Paths.sound('scrollMenu'));
	}

	function swapMode()
	{
		onKeyboardMode = !onKeyboardMode;
		curSelected = 0;
		curAlt = false;
		scrollOffset = 0;
		playModeIcon();
		// 重建列表(音量组仅手柄模式下可见性变化; 手柄/键盘键名全换)
		for (c in rowCards) remove(c, true);
		for (l in rowLabels) remove(l, true);
		for (p in pillSprites) if (p != null) remove(p, true);
		for (p in pillTextRefs) if (p != null) remove(p, true);
		for (t in sectionTexts) remove(t, true);
		rowCards.resize(0); rowLabels.resize(0); pillSprites.resize(0); pillTextRefs.resize(0);
		pillSlot.resize(0);
		sectionTexts.resize(0); sectionOfMyID.clear(); myIdToRow.clear();
		buildRows();
		updateScroll(0, false);
	}

	function updateAlt(?doSwap:Bool = false)
	{
		if(doSwap)
		{
			curAlt = !curAlt;
			FlxG.sound.play(Paths.sound('scrollMenu'));
		}
		updateScroll(0, false);
	}

	override function destroy()
	{
		ClientPrefs.saveSettings();
		super.destroy();
	}
}
