package options;

import ui.md3.MD3Theme;
import ui.md3.MD3Rounded;
import ui.md3.MD3Page;
import ui.md3.MD3Switch;
import ui.md3.FrostPanel;
import mobile.backend.utils.TouchMenuUtil;

import flixel.input.keyboard.FlxKey;
import flixel.input.gamepad.FlxGamepad;
import flixel.input.gamepad.FlxGamepadInputID;
import flixel.input.gamepad.FlxGamepadManager;

import objects.CheckboxThingie;
import objects.AttachedText;
import options.Option;
import backend.InputFormatter;

class BaseOptionsMenu extends MusicBeatSubstate
{
	private var curOption:Option = null;
	private var curSelected:Int = 0;
	private var optionsArray:Array<Option>;

	private var grpOptions:FlxTypedGroup<OptionNameText>;
	private var grpCards:FlxTypedGroup<FlxSprite>;
	private var optionCards:Array<FlxSprite> = [];
	private var optionRows:Array<ui.md3.MD3OptionRow> = [];
	private var touchAcceptFlag:Bool = false;
	private var touchValueFlag:Int = 0;
	private var switchGroup:FlxTypedGroup<MD3Switch>;
	private var switches:Array<MD3Switch> = [];
	private var grpTexts:FlxTypedGroup<AttachedText>;
	private var grpValueTexts:FlxTypedGroup<FlxText>;

	private var descBox:FlxSprite;
	private var descText:FlxText;
	private var backButton:FlxSprite;

	public var title:String;
	public var rpcTitle:String;

	public var bg:FlxSprite;
	public function new()
	{
		super();

		if(title == null) title = 'Options';
		if(rpcTitle == null) rpcTitle = 'Options Menu';
		if(optionsArray == null) optionsArray = [];
		
		#if DISCORD_ALLOWED
		DiscordClient.changePresence(rpcTitle, null);
		#end
		
		bg = new FlxSprite().makeGraphic(1, 1, MD3Theme.surface);
		bg.scale.set(FlxG.width + 10, FlxG.height + 10);
		bg.updateHitbox();
		bg.screenCenter();
		add(bg);

		// MD3 卡片层(在文字下层)
		grpCards = new FlxTypedGroup<FlxSprite>();
		add(grpCards);

		// avoids lagspikes while scrolling through menus!
		grpOptions = new FlxTypedGroup<OptionNameText>();
		add(grpOptions);

		grpTexts = new FlxTypedGroup<AttachedText>();
		add(grpTexts);
		grpValueTexts = new FlxTypedGroup<FlxText>();
		add(grpValueTexts);

		switchGroup = new FlxTypedGroup<MD3Switch>();
		add(switchGroup);

		descBox = new FlxSprite().makeGraphic(1, 1, MD3Theme.surfaceContainerHigh);
		descBox.alpha = 0.95;
		add(descBox);

		// MD3 统一页头(与设置/按键/校准相同返回胶囊与标题坐标)
		var header = MD3Page.compactHeader(this, title);
		backButton = header.bg;

		descText = new FlxText(64, 600, FlxG.width - 128, "", MD3Theme.TYPE_BODY);
		descText.setFormat(Paths.font("zhongwen.ttf"), MD3Theme.TYPE_BODY, MD3Theme.onSurfaceVariant, CENTER);
		descText.scrollFactor.set();
		add(descText);

		for (i in 0...optionsArray.length)
		{
			var optionText:OptionNameText = new OptionNameText(290, 260, optionsArray[i].name);
			optionText.isMenuItem = true;
			/*optionText.forceX = 300;
			optionText.yMult = 90;*/
			optionText.targetY = i;
			grpOptions.add(optionText);
			var optionRow = new ui.md3.MD3OptionRow(i, optionsArray[i], optionText, grpCards, switchGroup, grpTexts, grpValueTexts);
			optionRows.push(optionRow);
			optionCards.push(optionRow.card);
			switches.push(optionRow.toggle);
			//optionText.snapToPosition(); //Don't ignore me when i ask for not making a fucking pull request to uncomment this line ok
			updateTextFrom(optionsArray[i]);
		}
		
		#if mobile
		addVirtualPad('LEFT_FULL', 'A_B');
		#end

		if (optionsArray.length > 0) changeSelection();
		else
		{
			curOption = null;
			descText.text = '';
			grpOptions.clear();
		}
		reloadCheckboxes();
	}

	public function addOption(option:Option) {
		if(optionsArray == null || optionsArray.length < 1) optionsArray = [];
		optionsArray.push(option);
		return option;
	}

	var nextAccept:Int = 5;
	var holdTime:Float = 0;
	var holdValue:Float = 0;

	var bindingKey:Bool = false;
	var holdingEsc:Float = 0;
	var bindingBlack:FlxSprite;
	var bindingText:FlxText;
	var bindingText2:FlxText;
	var bindingCard:FlxSprite;
	override function update(elapsed:Float)
	{
		super.update(elapsed);

		// MD3 卡片跟随行位置 + 选中高亮
		for (i in 0...optionCards.length)
		{
			var row = grpOptions.members[i];
			if (row == null) continue;
			optionRows[i].layout(row.y, row.alpha, i == curSelected);
		}

		#if mobile
		TouchMenuUtil.update(grpOptions.members, curSelected,
			function(d:Int) changeSelection(d),
			function(i:Int) { if (!bindingKey && nextAccept <= 0) changeSelection(i - curSelected); },
			function() {
				if (bindingKey || nextAccept > 0) return;
				var opt = optionsArray[curSelected];
				if (opt != null && (opt.type == 'int' || opt.type == 'float' || opt.type == 'percent' || opt.type == 'string'))
					touchValueFlag = 1;
				else
					touchAcceptFlag = true;
			}
		);
		#end

		#if !mobile
		handleMouseMenu();
		if (bindingKey)
		{
			bindingKeyUpdate(elapsed);
			return;
		}
		#end

		if(bindingKey)
		{
			bindingKeyUpdate(elapsed);
			return;
		}
		if (curOption == null || optionsArray == null || optionsArray.length == 0) return;

		if (controls.UI_UP_P)
		{
			changeSelection(-1);
		}
		if (controls.UI_DOWN_P)
		{
			changeSelection(1);
		}

		var pointerAccept:Bool = false;
		var pointerX:Float = 0;
		var pointerY:Float = 0;
		#if !mobile
		if (FlxG.mouse.justPressed)
		{
			var ref:FlxSprite = (optionCards.length > 0) ? optionCards[0] : backButton;
			var pointerCamera:FlxCamera = (ref != null && ref.cameras != null && ref.cameras.length > 0) ? ref.cameras[0] : FlxG.camera;
			var point:FlxPoint = FlxG.mouse.getScreenPosition(pointerCamera);
			pointerX = point.x;
			pointerY = point.y;
			point.put();
		}
		#end
		for (toggle in switches)
		{
			if (toggle == null || !toggle.visible) continue;
			var hit:Bool = false;
			#if !mobile
			if (FlxG.mouse.justPressed && FlxG.mouse.x >= toggle.x - 12 && FlxG.mouse.x <= toggle.x + toggle.width + 12
				&& FlxG.mouse.y >= toggle.y - 8 && FlxG.mouse.y <= toggle.y + toggle.height + 8) hit = true;
			#end
			if (hit)
			{
				var diff:Int = toggle.ID - curSelected;
				if (diff != 0) changeSelection(diff);
				pointerAccept = true;
				break;
			}
		}

		if (controls.BACK) {
			close();
			FlxG.sound.play(Paths.sound('cancelMenu'));
		}

		if(nextAccept <= 0)
		{
			if(curOption.type == 'bool')
			{
				if(controls.ACCEPT || touchAcceptFlag || pointerAccept)
				{
					touchAcceptFlag = false;
					FlxG.sound.play(Paths.sound('scrollMenu'));
					curOption.setValue((curOption.getValue() == true) ? false : true);
					curOption.change();
					reloadCheckboxes();
				}
			}
			else
			{
				if(curOption.type == 'keybind')
				{
					if(controls.ACCEPT || touchAcceptFlag)
					{
						touchAcceptFlag = false;
						bindingBlack = new FlxSprite().makeGraphic(1, 1, MD3Theme.scrim);
						bindingBlack.scale.set(FlxG.width, FlxG.height);
						bindingBlack.updateHitbox();
						bindingBlack.alpha = 0.48;
						add(bindingBlack);

						bindingCard = new FlxSprite(FlxG.width / 2 - 280, FlxG.height / 2 - 112);
						bindingCard.pixels = FrostPanel.skin(560, 224, MD3Theme.CORNER_XL);
						bindingCard.color = MD3Theme.surfaceContainerHigh;
						bindingCard.alpha = FrostPanel.cardAlpha(1);
						add(bindingCard);

						bindingText = new FlxText(bindingCard.x + 32, bindingCard.y + 42, 496, "正在设置：" + curOption.name, 24);
						bindingText.setFormat(Paths.font("zhongwen.ttf"), 24, MD3Theme.onSurface, CENTER);
						add(bindingText);
						
						bindingText2 = new FlxText(bindingCard.x + 32, bindingCard.y + 104, 496, "请按下新按键\n按住 Esc 取消 · 按住 Backspace 清除", 17);
						bindingText2.setFormat(Paths.font("zhongwen.ttf"), 17, MD3Theme.onSurfaceVariant, CENTER);
						add(bindingText2);
	
						bindingKey = true;
						holdingEsc = 0;
						ClientPrefs.toggleVolumeKeys(false);
						FlxG.sound.play(Paths.sound('scrollMenu'));
					}
				}
				else if(controls.UI_LEFT || controls.UI_RIGHT || touchValueFlag != 0)
				{
					var touchDir:Int = touchValueFlag;
					if (touchDir != 0) { touchValueFlag = 0; holdTime = 0; }
					var pressed = (controls.UI_LEFT_P || controls.UI_RIGHT_P || touchDir != 0);
					if(holdTime > 0.5 || pressed)
					{
						if(pressed)
						{
							var add:Dynamic = null;
							if(curOption.type != 'string')
								add = (touchDir != 0) ? (touchDir * curOption.changeValue) : (controls.UI_LEFT ? -curOption.changeValue : curOption.changeValue);

							switch(curOption.type)
							{
								case 'int' | 'float' | 'percent':
									holdValue = curOption.getValue() + add;
									if(holdValue < curOption.minValue) holdValue = curOption.minValue;
									else if (holdValue > curOption.maxValue) holdValue = curOption.maxValue;

									switch(curOption.type)
									{
										case 'int':
											holdValue = Math.round(holdValue);
											curOption.setValue(holdValue);

										case 'float' | 'percent':
											holdValue = FlxMath.roundDecimal(holdValue, curOption.decimals);
											curOption.setValue(holdValue);
									}

								case 'string':
									var num:Int = curOption.curOption; //lol
									if(touchDir < 0 || controls.UI_LEFT_P) --num;
									else num++;

									if(num < 0)
										num = curOption.options.length - 1;
									else if(num >= curOption.options.length)
										num = 0;

									curOption.curOption = num;
									curOption.setValue(curOption.options[num]); //lol
									//trace(curOption.options[num]);
							}
							updateTextFrom(curOption);
							curOption.change();
							FlxG.sound.play(Paths.sound('scrollMenu'));
						}
						else if(curOption.type != 'string')
						{
							holdValue += curOption.scrollSpeed * elapsed * (controls.UI_LEFT ? -1 : 1);
							if(holdValue < curOption.minValue) holdValue = curOption.minValue;
							else if (holdValue > curOption.maxValue) holdValue = curOption.maxValue;

							switch(curOption.type)
							{
								case 'int':
									curOption.setValue(Math.round(holdValue));
								
								case 'float' | 'percent':
									curOption.setValue(FlxMath.roundDecimal(holdValue, curOption.decimals));
							}
							updateTextFrom(curOption);
							curOption.change();
						}
					}

					if(curOption.type != 'string')
						holdTime += elapsed;
				}
				else if(controls.UI_LEFT_R || controls.UI_RIGHT_R)
				{
					if(holdTime > 0.5) FlxG.sound.play(Paths.sound('scrollMenu'));
					holdTime = 0;
				}
			}

			if(controls.RESET)
			{
				var leOption:Option = optionsArray[curSelected];
				if(leOption.type != 'keybind')
				{
					leOption.setValue(leOption.defaultValue);
					if(leOption.type != 'bool')
					{
						if(leOption.type == 'string') leOption.curOption = leOption.options.indexOf(leOption.getValue());
						updateTextFrom(leOption);
					}
				}
				else
				{
					leOption.setValue(!Controls.instance.controllerMode ? leOption.defaultKeys.keyboard : leOption.defaultKeys.gamepad);
					updateBind(leOption);
				}
				leOption.change();
				FlxG.sound.play(Paths.sound('cancelMenu'));
				reloadCheckboxes();
			}
		}

		if(nextAccept > 0) {
			nextAccept -= 1;
		}
	}

	function bindingKeyUpdate(elapsed:Float)
	{
		if(FlxG.keys.pressed.ESCAPE || FlxG.gamepads.anyPressed(B))
		{
			holdingEsc += elapsed;
			if(holdingEsc > 0.5)
			{
				FlxG.sound.play(Paths.sound('cancelMenu'));
				closeBinding();
			}
		}
		else if (FlxG.keys.pressed.BACKSPACE || FlxG.gamepads.anyPressed(BACK))
		{
			holdingEsc += elapsed;
			if(holdingEsc > 0.5)
			{
				if (!controls.controllerMode) curOption.keys.keyboard = NONE;
				else curOption.keys.gamepad = NONE;
				updateBind(!controls.controllerMode ? InputFormatter.getKeyName(NONE) : InputFormatter.getGamepadName(NONE));
				FlxG.sound.play(Paths.sound('cancelMenu'));
				closeBinding();
			}
		}
		else
		{
			holdingEsc = 0;
			var changed:Bool = false;
			if(!controls.controllerMode)
			{
				if(FlxG.keys.justPressed.ANY || FlxG.keys.justReleased.ANY)
				{
					var keyPressed:FlxKey = cast (FlxG.keys.firstJustPressed(), FlxKey);
					var keyReleased:FlxKey = cast (FlxG.keys.firstJustReleased(), FlxKey);

					if(keyPressed != NONE && keyPressed != ESCAPE && keyPressed != BACKSPACE)
					{
						changed = true;
						curOption.keys.keyboard = keyPressed;
					}
					else if(keyReleased != NONE && (keyReleased == ESCAPE || keyReleased == BACKSPACE))
					{
						changed = true;
						curOption.keys.keyboard = keyReleased;
					}
				}
			}
			else if(FlxG.gamepads.anyJustPressed(ANY) || FlxG.gamepads.anyJustPressed(LEFT_TRIGGER) || FlxG.gamepads.anyJustPressed(RIGHT_TRIGGER) || FlxG.gamepads.anyJustReleased(ANY))
			{
				var keyPressed:FlxGamepadInputID = NONE;
				var keyReleased:FlxGamepadInputID = NONE;
				if(FlxG.gamepads.anyJustPressed(LEFT_TRIGGER))
					keyPressed = LEFT_TRIGGER; //it wasnt working for some reason
				else if(FlxG.gamepads.anyJustPressed(RIGHT_TRIGGER))
					keyPressed = RIGHT_TRIGGER; //it wasnt working for some reason
				else
				{
					for (i in 0...FlxG.gamepads.numActiveGamepads)
					{
						var gamepad:FlxGamepad = FlxG.gamepads.getByID(i);
						if(gamepad != null)
						{
							keyPressed = gamepad.firstJustPressedID();
							keyReleased = gamepad.firstJustReleasedID();
							if(keyPressed != NONE || keyReleased != NONE) break;
						}
					}
				}

				if(keyPressed != NONE && keyPressed != FlxGamepadInputID.BACK && keyPressed != FlxGamepadInputID.B)
				{
					changed = true;
					curOption.keys.gamepad = keyPressed;
				}
				else if(keyReleased != NONE && (keyReleased == FlxGamepadInputID.BACK || keyReleased == FlxGamepadInputID.B))
				{
					changed = true;
					curOption.keys.gamepad = keyReleased;
				}
			}

			if(changed)
			{
				var key:String = null;
				if(!controls.controllerMode)
				{
					if(curOption.keys.keyboard == null) curOption.keys.keyboard = 'NONE';
					curOption.setValue(curOption.keys.keyboard);
					key = InputFormatter.getKeyName(FlxKey.fromString(curOption.keys.keyboard));
				}
				else
				{
					if(curOption.keys.gamepad == null) curOption.keys.gamepad = 'NONE';
					curOption.setValue(curOption.keys.gamepad);
					key = InputFormatter.getGamepadName(FlxGamepadInputID.fromString(curOption.keys.gamepad));
				}
				updateBind(key);
				FlxG.sound.play(Paths.sound('confirmMenu'));
				closeBinding();
			}
		}
	}

	final MAX_KEYBIND_WIDTH = 320;
	function updateBind(?text:String = null, ?option:Option = null)
	{
		if(option == null) option = curOption;
		if(text == null)
		{
			text = option.getValue();
			if(text == null) text = 'NONE';

			if(!controls.controllerMode)
				text = InputFormatter.getKeyName(FlxKey.fromString(text));
			else
				text = InputFormatter.getGamepadName(FlxGamepadInputID.fromString(text));
		}

		var bind:AttachedText = cast option.child;
		var attach:AttachedText = new AttachedText(text, bind.offsetX);
		attach.sprTracker = bind.sprTracker;
		attach.copyAlpha = true;
		attach.ID = bind.ID;
		attach.visible = false;
		playstationCheck(attach);
		attach.scaleX = Math.min(1, MAX_KEYBIND_WIDTH / attach.width);
		attach.x = bind.x;
		attach.y = bind.y;

		option.child = attach;
		grpTexts.insert(grpTexts.members.indexOf(bind), attach);
		grpTexts.remove(bind);
		bind.destroy();
		syncValueText(option);
	}

	function playstationCheck(alpha:Alphabet)
	{
		if(!controls.controllerMode) return;

		var gamepad:FlxGamepad = FlxG.gamepads.firstActive;
		var model:FlxGamepadModel = gamepad != null ? gamepad.detectedModel : UNKNOWN;
		var letter = alpha.letters[0];
		if(model == PS4)
		{
			switch(alpha.text)
			{
				case '[', ']': //Square and Triangle respectively
					letter.image = 'alphabet_playstation';
					letter.updateHitbox();
					
					letter.offset.x += 4;
					letter.offset.y -= 5;
			}
		}
	}

	#if !mobile
	function handleMouseMenu():Void
	{
		backend.PcMouseMenu.ensureMouseActive();
		FlxG.mouse.visible = true;

		var refSpr:FlxSprite = (optionCards.length > 0 && optionCards[0] != null) ? optionCards[0] : null;
		var p:flixel.math.FlxPoint = backend.PcMouseMenu.screenPos(refSpr);
		var mx:Float = p.x, my:Float = p.y;
		p.put();

		if (FlxG.mouse.justPressed && nextAccept <= 0)
		{
			if (backButton != null && backend.PcMouseMenu.overPos(mx, my, backButton, 4))
			{
				close();
				FlxG.sound.play(Paths.sound('cancelMenu'));
				return;
			}
			if (optionsArray == null || optionsArray.length == 0) return;
			// 先检查当前选中行右侧按钮 / 复选框
			for (i in 0...optionCards.length)
			{
				var card:FlxSprite = optionCards[i];
				if (card == null || !card.visible || card.width < 20) continue;
				if (!backend.PcMouseMenu.overPos(mx, my, card, 4)) continue;
				if (i != curSelected) changeSelection(i - curSelected);
				if (nextAccept > 0 || bindingKey) return;
				touchAcceptFlag = false;
				touchValueFlag = 0;
				var opt:Option = optionsArray[i];
				if (opt == null) return;
				if (opt.type == 'bool' || opt.type == 'keybind')
					touchAcceptFlag = true;
				else
				{
					// 左半边减 / 右半边加
					touchValueFlag = (mx < card.x + card.width * 0.55) ? -1 : 1;
				}
				return;
			}
		}
		else if (FlxG.mouse.justMoved && !bindingKey && nextAccept <= 0)
		{
			for (i in 0...optionCards.length)
			{
				var card:FlxSprite = optionCards[i];
				if (card == null || !card.visible || card.width < 20) continue;
				if (backend.PcMouseMenu.overPos(mx, my, card, 2) && i != curSelected)
				{
					changeSelection(i - curSelected);
					return;
				}
			}
		}
	}
	#end

	function closeBinding()
	{
		bindingKey = false;
		if (bindingBlack != null) { remove(bindingBlack); bindingBlack.destroy(); bindingBlack = null; }
		if (bindingCard != null) { remove(bindingCard); bindingCard.destroy(); bindingCard = null; }
		if (bindingText != null) { remove(bindingText); bindingText.destroy(); bindingText = null; }
		if (bindingText2 != null) { remove(bindingText2); bindingText2.destroy(); bindingText2 = null; }
		ClientPrefs.toggleVolumeKeys(true);
	}

	function updateTextFrom(option:Option) {
		if(option.type == 'keybind')
		{
			updateBind(option);
			return;
		}

		var text:String = option.displayFormat;
		var val:Dynamic = option.getValue();
		if(option.type == 'percent') val *= 100;
		var def:Dynamic = option.defaultValue;
		option.text = text.replace('%v', val).replace('%d', def);
		syncValueText(option);
	}

	function syncValueText(option:Option):Void
	{
		if (option == null) return;
		var index:Int = optionsArray.indexOf(option);
		if (index >= 0 && index < optionRows.length) optionRows[index].setValue(option.text);
	}
	
	function changeSelection(change:Int = 0)
	{
		if (optionsArray == null || optionsArray.length == 0)
		{
			curOption = null;
			descText.text = '';
			return;
		}
		curSelected += change;
		if (curSelected < 0)
			curSelected = optionsArray.length - 1;
		else if (curSelected >= optionsArray.length)
			curSelected = 0;

		descText.text = optionsArray[curSelected].description;
		descText.screenCenter(Y);
		descText.y += 270;

		var bullShit:Int = 0;

		for (item in grpOptions.members)
		{
			item.targetY = bullShit - curSelected;
			bullShit++;

			item.alpha = 0.6;
			if (item.targetY == 0) item.alpha = 1;
		}
		for (text in grpTexts)
		{
			text.alpha = 0.6;
			if(text.ID == curSelected) text.alpha = 1;
		}

		descBox.setPosition(descText.x - 10, descText.y - 10);
		descBox.setGraphicSize(Std.int(descText.width + 20), Std.int(descText.height + 25));
		descBox.updateHitbox();

		curOption = optionsArray[curSelected]; //shorter lol
		FlxG.sound.play(Paths.sound('scrollMenu'));
	}

	function reloadCheckboxes()
		for (toggle in switches)
			if (toggle != null) toggle.on = Std.string(optionsArray[toggle.ID].getValue()) == 'true'; // String conversion is required by Mod Settings Menu values.
}
