package options;

import backend.StageData;
import backend.KpsCounter;
import objects.Character;
import objects.Bar;
import flixel.math.FlxRect;
import flixel.addons.display.shapes.FlxShapeCircle;
import ui.md3.MD3Page;
import ui.md3.MD3Rounded;
import ui.md3.MD3Theme;
import ui.md3.FrostPanel;

import states.stages.StageWeek1 as BackgroundStage;

class NoteOffsetState extends MusicBeatState
{
	var stageDirectory:String = 'week1';
	var boyfriend:Character;
	var gf:Character;

	public var camHUD:FlxCamera;
	public var camGame:FlxCamera;
	public var camOther:FlxCamera;

	var coolText:FlxText;
	var rating:FlxSprite;
	var comboNums:FlxSpriteGroup;
	var dumbTexts:FlxTypedGroup<FlxText>;

	var barPercent:Float = 0;
	var delayMin:Int = -500;
	var delayMax:Int = 500;
	var timeBar:Bar;
	var timeTxt:FlxText;
	var beatText:Alphabet;
	var beatTween:FlxTween;

	var changeModeText:FlxText;
	var backButton:FlxSprite;
	var modeButton:FlxSprite;
	var modeButtonIcon:FlxSprite;
	var headerCard:FlxSprite;
	var offsetPanel:FlxSprite;
	var offsetTrack:FlxSprite;
	var offsetFill:FlxSprite;
	var offsetThumb:FlxSprite;
	var offsetScaleText:FlxText;
	var offsetFillRect:FlxRect = new FlxRect();
	var lastOffsetVisualValue:Float = Math.NaN;
	var modePointer:FlxPoint = new FlxPoint();
	var offsetDragging:Bool = false;
	var offsetTouchId:Int = -1;
	var offsetTouchDragging:Bool = false;

	var holdTime:Float = 0;
	var onComboMenu:Bool = true;
	var holdingObjectType:Null<Bool> = null;
	var kpsPreview:KpsCounter = null;
	var holdingKps:Bool = false;
	var startKpsOffset:FlxPoint = FlxPoint.get();
	var startKpsMouse:FlxPoint = FlxPoint.get();
	var startMousePos:FlxPoint = new FlxPoint();
	var startComboOffset:FlxPoint = new FlxPoint();

	var controllerPointer:FlxSprite;
	var _lastControllerMode:Bool = false;

	override public function create()
	{
		#if DISCORD_ALLOWED
		DiscordClient.changePresence("Delay/Combo Offset Menu", null);
		#end

		// Cameras
		camGame = initPsychCamera();

		camHUD = new FlxCamera();
		camHUD.bgColor.alpha = 0;
		FlxG.cameras.add(camHUD, false);

		camOther = new FlxCamera();
		camOther.bgColor.alpha = 0;
		FlxG.cameras.add(camOther, false);

		FlxG.camera.scroll.set(120, 130);

		persistentUpdate = true;
		FlxG.sound.pause();

		// Stage
		Paths.setCurrentLevel(stageDirectory);
		new BackgroundStage();

		// Characters
		gf = new Character(400, 130, 'gf');
		gf.x += gf.positionArray[0];
		gf.y += gf.positionArray[1];
		gf.scrollFactor.set(0.95, 0.95);
		boyfriend = new Character(770, 100, 'bf', true);
		boyfriend.x += boyfriend.positionArray[0];
		boyfriend.y += boyfriend.positionArray[1];
		add(gf);
		add(boyfriend);

		// Combo stuff
		coolText = new FlxText(0, 0, 0, '', 32);
		coolText.screenCenter();
		coolText.x = FlxG.width * 0.35;

		rating = new FlxSprite().loadGraphic(Paths.image('sick'));
		rating.cameras = [camHUD];
		rating.antialiasing = ClientPrefs.data.antialiasing;
		rating.setGraphicSize(Std.int(rating.width * 0.7));
		rating.updateHitbox();
		
		add(rating);

		comboNums = new FlxSpriteGroup();
		comboNums.cameras = [camHUD];
		add(comboNums);

		// KPS 面板预览(脚本功能开启时显示): 与连击一样可拖拽定位置
		if (ClientPrefs.data.scriptFeaturesKpsCounter)
		{
			kpsPreview = new KpsCounter(true);
			kpsPreview.cameras = [camHUD];
			add(kpsPreview);
		}

		var seperatedScore:Array<Int> = [];
		for (i in 0...3)
		{
			seperatedScore.push(FlxG.random.int(0, 9));
		}

		var daLoop:Int = 0;
		for (i in seperatedScore)
		{
			var numScore:FlxSprite = new FlxSprite(43 * daLoop).loadGraphic(Paths.image('num' + i));
			numScore.cameras = [camHUD];
			numScore.antialiasing = ClientPrefs.data.antialiasing;
			numScore.setGraphicSize(Std.int(numScore.width * 0.5));
			numScore.updateHitbox();
			comboNums.add(numScore);
			daLoop++;
		}

		dumbTexts = new FlxTypedGroup<FlxText>();
		dumbTexts.cameras = [camHUD];
		add(dumbTexts);
		createTexts();

		repositionCombo();

		// Note delay stuff
		beatText = new Alphabet(0, 0, 'Beat Hit!', true);
		beatText.setScale(0.6, 0.6);
		beatText.x += 260;
		beatText.alpha = 0;
		beatText.acceleration.y = 250;
		beatText.visible = false;
		add(beatText);
		
		timeTxt = new FlxText(0, 600, FlxG.width, "", 32);
		timeTxt.setFormat(Paths.font("zhongwen.ttf"), 32, FlxColor.WHITE, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		timeTxt.scrollFactor.set();
		timeTxt.borderSize = 2;
		timeTxt.visible = false;
		timeTxt.cameras = [camHUD];

		barPercent = ClientPrefs.data.noteOffset;
		updateNoteDelay();
		
		timeBar = new Bar(0, timeTxt.y + (timeTxt.height / 3), 'healthBar', function() return barPercent, delayMin, delayMax);
		timeBar.scrollFactor.set();
		timeBar.screenCenter(X);
		timeBar.visible = false;
		timeBar.cameras = [camHUD];
		timeBar.leftBar.color = FlxColor.LIME;

		add(timeBar);
		add(timeTxt);

		///////////////////////

		headerCard = new FlxSprite(24, 12);
		headerCard.pixels = FrostPanel.skin(FlxG.width - 48, 52, MD3Theme.CORNER_LG);
		headerCard.color = MD3Theme.surfaceContainer;
		headerCard.alpha = FrostPanel.cardAlpha(0.96);
		headerCard.cameras = [camHUD];
		add(headerCard);

		changeModeText = new FlxText(36, 20, FlxG.width - 230, "", 22);
		changeModeText.setFormat(Paths.font("zhongwen.ttf"), 22, MD3Theme.onSurface, CENTER);
		changeModeText.scrollFactor.set();
		changeModeText.cameras = [camHUD];
		add(changeModeText);

		var backPair = MD3Page.backButton(this);
		backButton = backPair.bg;
		backButton.cameras = [camHUD];
		backPair.icon.cameras = [camHUD];
		var modePair = MD3Page.button(this, backButton.x - MD3Page.BTN - MD3Page.BTN_GAP, MD3Page.BTN_TOP,
			MD3Rounded.createIconClock(26, 2));
		modeButton = modePair.bg;
		modeButtonIcon = modePair.icon;
		modeButton.cameras = [camHUD];
		modeButtonIcon.cameras = [camHUD];

		var offsetY:Float = FlxG.height - 90;
		var offsetTrackWidth:Int = Std.int(Math.max(1, Math.min(520, FlxG.width - 80)));
		var offsetPanelWidth:Int = offsetTrackWidth + 52;
		offsetPanel = new FlxSprite((FlxG.width - offsetPanelWidth) / 2, offsetY - 38);
		offsetPanel.pixels = FrostPanel.skin(offsetPanelWidth, 54, MD3Theme.CORNER_MD);
		offsetPanel.color = MD3Theme.surfaceBright;
		offsetPanel.alpha = FrostPanel.cardAlpha(0.98);
		offsetPanel.cameras = [camHUD];
		add(offsetPanel);
		offsetScaleText = new FlxText((FlxG.width - offsetTrackWidth - 32) / 2, offsetY - 26, offsetTrackWidth + 32, '', 14);
		offsetScaleText.setFormat(Paths.font('zhongwen.ttf'), 14, MD3Theme.onSurfaceVariant, CENTER);
		offsetScaleText.cameras = [camHUD];
		add(offsetScaleText);
		offsetTrack = new FlxSprite((FlxG.width - offsetTrackWidth) / 2, offsetY);
		offsetTrack.pixels = MD3Rounded.createBitmap(offsetTrackWidth, 10, 5);
		offsetTrack.color = MD3Theme.primaryContainer;
		offsetTrack.cameras = [camHUD];
		add(offsetTrack);
		offsetFill = new FlxSprite(offsetTrack.x, offsetTrack.y);
		offsetFill.pixels = MD3Rounded.createBitmap(offsetTrackWidth, 10, 5);
		offsetFill.color = MD3Theme.primary;
		offsetFill.cameras = [camHUD];
		add(offsetFill);
		offsetThumb = new FlxSprite();
		offsetThumb.pixels = MD3Rounded.createBitmap(24, 24, 12);
		offsetThumb.color = MD3Theme.primary;
		offsetThumb.cameras = [camHUD];
		add(offsetThumb);
		
		controllerPointer = new FlxShapeCircle(0, 0, 20, {thickness: 0}, MD3Theme.primary);
		controllerPointer.offset.set(20, 20);
		controllerPointer.screenCenter();
		controllerPointer.alpha = 0.6;
		controllerPointer.cameras = [camHUD];
		add(controllerPointer);
		
		#if mobile
		addVirtualPad('LEFT_RIGHT', 'A_B_C');
		addVirtualPadCamera();
		#end
		
		updateMode();
		_lastControllerMode = true;

		Conductor.bpm = 128.0;
		FlxG.sound.playMusic(Paths.music('offsetSong'), 1, true);

		super.create();
	}

	override public function update(elapsed:Float)
	{
		var addNum:Int = 1;
		if(FlxG.keys.pressed.SHIFT || FlxG.gamepads.anyPressed(LEFT_SHOULDER))
		{
			if(onComboMenu)
				addNum = 10;
			else
				addNum = 3;
		}

		if(FlxG.gamepads.anyJustPressed(ANY)) controls.controllerMode = true;
		else if(FlxG.mouse.justPressed) controls.controllerMode = false;

		if(controls.controllerMode != _lastControllerMode)
		{
			//trace('changed controller mode');
			FlxG.mouse.visible = !controls.controllerMode;
			controllerPointer.visible = controls.controllerMode;

			// changed to controller mid state
			if(controls.controllerMode)
			{
				var mousePos = FlxG.mouse.getScreenPosition(camHUD);
				controllerPointer.x = mousePos.x;
				controllerPointer.y = mousePos.y;
			}
			updateMode();
			_lastControllerMode = controls.controllerMode;
		}

		if(onComboMenu)
		{
			if(FlxG.keys.justPressed.ANY || FlxG.gamepads.anyJustPressed(ANY))
			{
				var controlArray:Array<Bool> = null;
				if(!controls.controllerMode)
				{
					controlArray = [
						FlxG.keys.justPressed.LEFT,
						FlxG.keys.justPressed.RIGHT,
						FlxG.keys.justPressed.UP,
						FlxG.keys.justPressed.DOWN,
					
						FlxG.keys.justPressed.A,
						FlxG.keys.justPressed.D,
						FlxG.keys.justPressed.W,
						FlxG.keys.justPressed.S
					];
				}
				else
				{
					controlArray = [
						FlxG.gamepads.anyJustPressed(DPAD_LEFT),
						FlxG.gamepads.anyJustPressed(DPAD_RIGHT),
						FlxG.gamepads.anyJustPressed(DPAD_UP),
						FlxG.gamepads.anyJustPressed(DPAD_DOWN),
					
						FlxG.gamepads.anyJustPressed(RIGHT_STICK_DIGITAL_LEFT),
						FlxG.gamepads.anyJustPressed(RIGHT_STICK_DIGITAL_RIGHT),
						FlxG.gamepads.anyJustPressed(RIGHT_STICK_DIGITAL_UP),
						FlxG.gamepads.anyJustPressed(RIGHT_STICK_DIGITAL_DOWN)
					];
				}

				if(controlArray.contains(true))
				{
					for (i in 0...controlArray.length)
					{
						if(controlArray[i])
						{
							switch(i)
							{
								case 0:
									ClientPrefs.data.comboOffset[0] -= addNum;
								case 1:
									ClientPrefs.data.comboOffset[0] += addNum;
								case 2:
									ClientPrefs.data.comboOffset[1] += addNum;
								case 3:
									ClientPrefs.data.comboOffset[1] -= addNum;
								case 4:
									ClientPrefs.data.comboOffset[2] -= addNum;
								case 5:
									ClientPrefs.data.comboOffset[2] += addNum;
								case 6:
									ClientPrefs.data.comboOffset[3] += addNum;
								case 7:
									ClientPrefs.data.comboOffset[3] -= addNum;
							}
						}
					}
					repositionCombo();
				}
			}
			
			// controller things
			var analogX:Float = 0;
			var analogY:Float = 0;
			var analogMoved:Bool = false;
			var gamepadPressed:Bool = false;
			var gamepadReleased:Bool = false;
			if(controls.controllerMode)
			{
				for (gamepad in FlxG.gamepads.getActiveGamepads())
				{
					analogX = gamepad.getXAxis(LEFT_ANALOG_STICK);
					analogY = gamepad.getYAxis(LEFT_ANALOG_STICK);
					analogMoved = (analogX != 0 || analogY != 0);
					if(analogMoved) break;
				}
				controllerPointer.x = Math.max(0, Math.min(FlxG.width, controllerPointer.x + analogX * 1000 * elapsed));
				controllerPointer.y = Math.max(0, Math.min(FlxG.height, controllerPointer.y + analogY * 1000 * elapsed));
				gamepadPressed = !FlxG.gamepads.anyJustPressed(START) && controls.ACCEPT;
				gamepadReleased = !FlxG.gamepads.anyJustReleased(START) && controls.justReleased('accept');
			}
			//

			// probably there's a better way to do this but, oh well.
			if (FlxG.mouse.justPressed || gamepadPressed)
			{
				holdingObjectType = null;
				if(!controls.controllerMode)
					FlxG.mouse.getScreenPosition(camHUD, startMousePos);
				else
					controllerPointer.getScreenPosition(startMousePos, camHUD);

				if (startMousePos.x - comboNums.x >= 0 && startMousePos.x - comboNums.x <= comboNums.width &&
					startMousePos.y - comboNums.y >= 0 && startMousePos.y - comboNums.y <= comboNums.height)
				{
					holdingObjectType = true;
					startComboOffset.x = ClientPrefs.data.comboOffset[2];
					startComboOffset.y = ClientPrefs.data.comboOffset[3];
					//trace('yo bro');
				}
				else if (startMousePos.x - rating.x >= 0 && startMousePos.x - rating.x <= rating.width &&
						 startMousePos.y - rating.y >= 0 && startMousePos.y - rating.y <= rating.height)
				{
					holdingObjectType = false;
					startComboOffset.x = ClientPrefs.data.comboOffset[0];
					startComboOffset.y = ClientPrefs.data.comboOffset[1];
					//trace('heya');
				}
				else if (onComboMenu && kpsPreview != null && startMousePos.x - kpsPreview.x >= 0 && startMousePos.x - kpsPreview.x <= kpsPreview.width &&
						 startMousePos.y - kpsPreview.y >= 0 && startMousePos.y - kpsPreview.y <= kpsPreview.height)
				{
					holdingKps = true;
					startKpsOffset.set(ClientPrefs.data.kpsCounterOffset[0], ClientPrefs.data.kpsCounterOffset[1]);
					startKpsMouse.set(startMousePos.x, startMousePos.y);
				}
			}
			if(FlxG.mouse.justReleased || gamepadReleased) {
				holdingObjectType = null;
				if (holdingKps) { holdingKps = false; ClientPrefs.saveSettings(); }
				//trace('dead');
			}

			if(holdingObjectType != null)
			{
				if(FlxG.mouse.justMoved || analogMoved)
				{
					var mousePos:FlxPoint = null;
					if(!controls.controllerMode)
						mousePos = FlxG.mouse.getScreenPosition(camHUD);
					else
						mousePos = controllerPointer.getScreenPosition(camHUD);

					var addNum:Int = holdingObjectType ? 2 : 0;
					ClientPrefs.data.comboOffset[addNum + 0] = Math.round((mousePos.x - startMousePos.x) + startComboOffset.x);
					ClientPrefs.data.comboOffset[addNum + 1] = -Math.round((mousePos.y - startMousePos.y) - startComboOffset.y);
					repositionCombo();
				}
			}

			// KPS 面板拖拽(脚本功能): 与连击拖拽同手感, 松手保存
			if (onComboMenu && holdingKps && kpsPreview != null && (FlxG.mouse.justMoved || analogMoved))
			{
				var kpsMouse:FlxPoint = (!controls.controllerMode)
					? FlxG.mouse.getScreenPosition(camHUD)
					: controllerPointer.getScreenPosition(camHUD);
				ClientPrefs.data.kpsCounterOffset[0] = Math.round((kpsMouse.x - startKpsMouse.x) + startKpsOffset.x);
				ClientPrefs.data.kpsCounterOffset[1] = Math.round((kpsMouse.y - startKpsMouse.y) + startKpsOffset.y);
				repositionKps();
			}

			if(controls.RESET #if mobile || virtualPad.getButton('buttonC').justPressed #end)
			{
				for (i in 0...ClientPrefs.data.comboOffset.length)
				{
					ClientPrefs.data.comboOffset[i] = 0;
				}
				ClientPrefs.data.kpsCounterOffset[0] = 0;
				ClientPrefs.data.kpsCounterOffset[1] = 0;
				ClientPrefs.saveSettings();
				repositionCombo();
			}
		}
		else
		{
			if(controls.UI_LEFT_P)
			{
				barPercent = Math.max(delayMin, Math.min(ClientPrefs.data.noteOffset - 1, delayMax));
				updateNoteDelay();
			}
			else if(controls.UI_RIGHT_P)
			{
				barPercent = Math.max(delayMin, Math.min(ClientPrefs.data.noteOffset + 1, delayMax));
				updateNoteDelay();
			}

			var mult:Int = 1;
			if(controls.UI_LEFT || controls.UI_RIGHT)
			{
				holdTime += elapsed;
				if(controls.UI_LEFT) mult = -1;
			}

			if(controls.UI_LEFT_R || controls.UI_RIGHT_R) holdTime = 0;

			if(holdTime > 0.5)
			{
				barPercent += 100 * addNum * elapsed * mult;
				barPercent = Math.max(delayMin, Math.min(barPercent, delayMax));
				updateNoteDelay();
			}

			if(controls.RESET)
			{
				holdTime = 0;
				barPercent = 0;
				updateNoteDelay();
			}
		}

		if((!controls.controllerMode && controls.ACCEPT && !FlxG.mouse.justPressed) ||
		(controls.controllerMode && FlxG.gamepads.anyJustPressed(START)))
		{
			onComboMenu = !onComboMenu;
			updateMode();
		}

		if(controls.BACK)
		{
			leaveOffsetMenu();
			return;
		}

		// All calibration-page hit tests use this page's HUD camera, not the game camera.
		FlxG.mouse.getScreenPosition(camHUD, modePointer);
		if (FlxG.mouse.justPressed && hit(modePointer.x, modePointer.y, backButton, 8))
		{
			leaveOffsetMenu();
			return;
		}
		if (FlxG.mouse.justPressed && hit(modePointer.x, modePointer.y, modeButton, 8))
		{
			onComboMenu = !onComboMenu;
			updateMode();
		}
		if (FlxG.mouse.justPressed && !onComboMenu && hit(modePointer.x, modePointer.y, offsetTrack, 20))
		{
			offsetDragging = true;
			setOffsetFromX(modePointer.x);
		}
		if (offsetDragging)
		{
			if (FlxG.mouse.pressed && !onComboMenu) setOffsetFromX(modePointer.x);
			else if (!FlxG.mouse.pressed)
			{
				offsetDragging = false;
				ClientPrefs.saveSettings();
			}
		}
		#if mobile
		for (touch in FlxG.touches.list)
		{
			touch.getScreenPosition(camHUD, modePointer);
			if (touch.justPressed && offsetTouchId == -1)
			{
				if (hit(modePointer.x, modePointer.y, backButton, 8))
				{
					leaveOffsetMenu();
					return;
				}
				if (hit(modePointer.x, modePointer.y, modeButton, 8))
				{
					onComboMenu = !onComboMenu;
					updateMode();
				}
				if (!onComboMenu && hit(modePointer.x, modePointer.y, offsetTrack, 20))
				{
					offsetTouchId = touch.touchPointID;
					offsetTouchDragging = true;
					setOffsetFromX(modePointer.x);
				}
				else if (onComboMenu && kpsPreview != null && hit(modePointer.x, modePointer.y, kpsPreview, 0))
				{
					offsetTouchId = touch.touchPointID;
					offsetTouchDragging = false;
					holdingKps = true;
					startKpsOffset.set(ClientPrefs.data.kpsCounterOffset[0], ClientPrefs.data.kpsCounterOffset[1]);
					startKpsMouse.set(modePointer.x, modePointer.y);
				}
			}
			if (touch.touchPointID == offsetTouchId)
			{
				if (touch.pressed)
				{
					if (offsetTouchDragging && !onComboMenu) setOffsetFromX(modePointer.x);
					if (holdingKps && onComboMenu && kpsPreview != null)
					{
						ClientPrefs.data.kpsCounterOffset[0] = Math.round(modePointer.x - startKpsMouse.x + startKpsOffset.x);
						ClientPrefs.data.kpsCounterOffset[1] = Math.round(modePointer.y - startKpsMouse.y + startKpsOffset.y);
						repositionKps();
					}
				}
				if (touch.justReleased)
				{
					if (holdingKps || offsetTouchDragging) ClientPrefs.saveSettings();
					holdingKps = false;
					offsetTouchDragging = false;
					offsetTouchId = -1;
				}
			}
		}
		#end
		updateOffsetVisual();

		Conductor.songPosition = FlxG.sound.music.time;
		super.update(elapsed);
	}

	var zoomTween:FlxTween;
	var lastBeatHit:Int = -1;
	override public function beatHit()
	{
		super.beatHit();

		if(lastBeatHit == curBeat)
		{
			return;
		}

		if(curBeat % 2 == 0)
		{
			boyfriend.dance();
			gf.dance();
		}
		
		if(curBeat % 4 == 2)
		{
			FlxG.camera.zoom = 1.15;

			if(zoomTween != null) zoomTween.cancel();
			zoomTween = FlxTween.tween(FlxG.camera, {zoom: 1}, 1, {ease: FlxEase.circOut, onComplete: function(twn:FlxTween)
				{
					zoomTween = null;
				}
			});

			beatText.alpha = 1;
			beatText.y = 320;
			beatText.velocity.y = -150;
			if(beatTween != null) beatTween.cancel();
			beatTween = FlxTween.tween(beatText, {alpha: 0}, 1, {ease: FlxEase.sineIn, onComplete: function(twn:FlxTween)
				{
					beatTween = null;
				}
			});
		}

		lastBeatHit = curBeat;
	}

	function repositionCombo()
	{
		rating.screenCenter();
		rating.x = coolText.x - 40 + ClientPrefs.data.comboOffset[0];
		rating.y -= 60 + ClientPrefs.data.comboOffset[1];

		comboNums.screenCenter();
		comboNums.x = coolText.x - 90 + ClientPrefs.data.comboOffset[2];
		comboNums.y += 80 - ClientPrefs.data.comboOffset[3];
		reloadTexts();
		repositionKps();
	}

	/** KPS 预览面板位置 = 默认右下角(与打歌内 KpsCounter 布局一致) + 用户偏移 */
	function repositionKps()
	{
		if (kpsPreview == null) return;
		var offX:Int = 0;
		var offY:Int = 0;
		if (ClientPrefs.data.kpsCounterOffset != null && ClientPrefs.data.kpsCounterOffset.length >= 2)
		{
			offX = ClientPrefs.data.kpsCounterOffset[0];
			offY = ClientPrefs.data.kpsCounterOffset[1];
		}
		kpsPreview.x = FlxG.width - KpsCounter.WIDTH - 16 + offX;
		kpsPreview.y = FlxG.height - KpsCounter.HEIGHT - 76 + offY;
	}

	function createTexts()
	{
		for (i in 0...4)
		{
			var text:FlxText = new FlxText(10, 48 + (i * 30), 0, '', 24);
			text.setFormat(Paths.font("zhongwen.ttf"), 24, FlxColor.WHITE, LEFT, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
			text.scrollFactor.set();
			text.borderSize = 2;
			dumbTexts.add(text);
			text.cameras = [camHUD];

			if(i > 1)
			{
				text.y += 24;
			}
		}
	}

	function reloadTexts()
	{
		for (i in 0...dumbTexts.length)
		{
			switch(i)
			{
				case 0: dumbTexts.members[i].text = 'Rating Offset:';
				case 1: dumbTexts.members[i].text = '[' + ClientPrefs.data.comboOffset[0] + ', ' + ClientPrefs.data.comboOffset[1] + ']';
				case 2: dumbTexts.members[i].text = 'Numbers Offset:';
				case 3: dumbTexts.members[i].text = '[' + ClientPrefs.data.comboOffset[2] + ', ' + ClientPrefs.data.comboOffset[3] + ']';
			}
		}
	}

	function updateNoteDelay()
	{
		ClientPrefs.data.noteOffset = Math.round(barPercent);
		timeTxt.text = 'Current offset: ' + Math.floor(barPercent) + ' ms';
		updateOffsetVisual();
	}

	function leaveOffsetMenu():Void
	{
		if (zoomTween != null) zoomTween.cancel();
		if (beatTween != null) beatTween.cancel();
		ClientPrefs.saveSettings();
		persistentUpdate = false;
		MusicBeatState.switchState(new options.OptionsState());
		if (OptionsState.onPlayState)
		{
			if (ClientPrefs.data.pauseMusic != 'None')
				FlxG.sound.playMusic(Paths.music(Paths.formatToSongPath(ClientPrefs.data.pauseMusic)));
			else FlxG.sound.music.volume = 0;
		}
		else FlxG.sound.playMusic(Paths.music('freakyMenu'));
		FlxG.mouse.visible = false;
	}

	function hit(px:Float, py:Float, sprite:FlxSprite, padding:Float = 0):Bool
	{
		return sprite != null && sprite.visible && px >= sprite.x - padding && px <= sprite.x + sprite.width + padding
			&& py >= sprite.y - padding && py <= sprite.y + sprite.height + padding;
	}

	function setOffsetFromX(px:Float):Void
	{
		barPercent = Math.round(FlxMath.bound((px - offsetTrack.x) / offsetTrack.width, 0, 1) * (delayMax - delayMin) + delayMin);
		updateNoteDelay();
	}

	function updateOffsetVisual():Void
	{
		if (offsetTrack == null || offsetFill == null || offsetThumb == null || offsetScaleText == null) return;
		if (lastOffsetVisualValue == barPercent) return;
		lastOffsetVisualValue = barPercent;
		var ratio:Float = FlxMath.bound((barPercent - delayMin) / (delayMax - delayMin), 0, 1);
		offsetFillRect.set(0, 0, offsetTrack.width * ratio, offsetTrack.height);
		offsetFill.clipRect = offsetFillRect;
		offsetFill.clipRect = offsetFill.clipRect;
		offsetThumb.setPosition(offsetTrack.x + offsetTrack.width * ratio - offsetThumb.width / 2, offsetTrack.y + (offsetTrack.height - offsetThumb.height) / 2);
		offsetScaleText.text = '−500 毫秒    当前值：' + Math.round(barPercent) + ' ms    +500 毫秒';
	}

	function updateMode()
	{
		rating.visible = onComboMenu;
		comboNums.visible = onComboMenu;
		dumbTexts.visible = onComboMenu;
		
		timeBar.visible = false;
		timeTxt.visible = false;
		offsetPanel.visible = !onComboMenu;
		offsetScaleText.visible = !onComboMenu;
		offsetTrack.visible = !onComboMenu;
		offsetFill.visible = !onComboMenu;
		offsetThumb.visible = !onComboMenu;
		#if mobile virtualPad.getButton('buttonLeft').visible = virtualPad.getButton('buttonRight').visible = !onComboMenu; #end
		beatText.visible = !onComboMenu;

		controllerPointer.visible = false;
		FlxG.mouse.visible = false;
		if(onComboMenu)
		{
			FlxG.mouse.visible = !controls.controllerMode;
			controllerPointer.visible = controls.controllerMode;
		}

		changeModeText.text = onComboMenu ? '连击偏移' : '音符延迟';
	}
}
