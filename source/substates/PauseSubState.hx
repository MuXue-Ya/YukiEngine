package substates;

import backend.Highscore;
import backend.Song;

import flixel.addons.transition.FlxTransitionableState;

import flixel.FlxBasic;
import flixel.math.FlxPoint;
import flixel.util.FlxStringUtil;

import states.StoryMenuState;
import states.FreeplayState;
import options.OptionsState;
import ui.md3.MD3Page;
import ui.md3.MD3Rounded;
import ui.md3.MD3Theme;
import ui.md3.MD3Switch;
import ui.md3.FrostPanel;

/**
 * 暂停 (MD3 双面板, 与设置/选曲同一套版式):
 *   左=菜单列表(继续/重开/难度/打谱/设置/退出), 右=歌曲信息+计数+评分。
 * 统一版式: 左上页标题+主色短线, 右上子页返回圆钮, 底部操作提示,
 *           行卡片 48 高/圆角 14/行距 58, 与设置页行卡片同规格。
 * 输入: 键盘、手柄、虚拟按键和直接点按，共用 camOther 屏幕坐标。
 * 关键修复: 子状态内 sprites 默认仍渲染在 camGame(游戏相机,带滚动/缩放)上,
 *          必须显式把每个成员挂到 camOther(恒等相机) —— applyCamAll(), 否则面板跟随相机偏移。
 */
class PauseSubState extends MusicBeatSubstate
{
	// ===== 三页列表(内部键保留英文原串, 显示走 labelOf) =====
	var menuItems:Array<String> = [];
	var menuItemsOG:Array<String> = [];
	var difficultyChoices:Array<String> = [];
	var chartChoices:Array<String> = ['Leave Charting Mode', 'Skip Time', 'Toggle Practice Mode', 'Toggle Botplay', 'BACK'];
	var curPage:Int = 0;	// 0=主列表 1=难度 2=打谱
	var curSelected:Int = 0;

	var pauseMusic:FlxSound;
	var curTime:Float = Math.max(0, Conductor.songPosition);
	var skipRowIdx:Int = -1;

	// ===== MD3 元素 =====
	var pageCam:FlxCamera;
	var pointerPoint:FlxPoint = FlxPoint.get();
	var rowMembers:Array<Array<FlxBasic>> = [];
	var firstVisibleRow:Int = 0;
	var leaving:Bool = false;
	var bg:FlxSprite;
	var titleText:FlxText;
	var badgeCard:FlxSprite;
	var badgeText:FlxText;
	var hintText:FlxText;
	var backBtn:FlxSprite;
	var backIcon:FlxSprite;

	var rowCards:Array<FlxSprite> = [];
	var rowOutlines:Array<FlxSprite> = [];
	var rowLabels:Array<FlxText> = [];
	var rowValues:Array<FlxText> = [];
	var rowSwitches:Array<MD3Switch> = [];
	var rowDecL:Array<FlxSprite> = [];
	var rowDecR:Array<FlxSprite> = [];
	var allRowMembers:Array<FlxBasic> = [];

	// ===== 版式常量(与 MD3Page 对齐) =====
	static inline var PANEL_Y:Float = 92;
	static inline var PANEL_H:Float = 560;
	static inline var LEFT_X:Float = 36;
	static inline var LEFT_W:Float = 520;
	static inline var RIGHT_X:Float = 572;
	static inline var RIGHT_W:Float = 672;
	static inline var ROW_X:Float = 56;
	static inline var ROW_W:Float = 480;
	static inline var ROW_H:Float = 48;
	static inline var ROW_PITCH:Float = 58;
	static inline var ROW_TOP:Float = 136;

	// 右侧信息面板
	var infoValues:Array<FlxText> = [];

	var missingTextBG:FlxSprite;
	var missingText:FlxText;

	public static var songName:String = null;

	override function create()
	{
		pageCam = PlayState.instance != null ? PlayState.instance.camOther : FlxG.camera;
		cameras = [pageCam];

		// 保险: 强制主状态进入暂停(万一有路径绕过 openPauseMenu 的设置)
		if (PlayState.instance != null)
		{
			PlayState.instance.persistentUpdate = false;
			PlayState.instance.paused = true;
			if (FlxG.sound.music != null && FlxG.sound.music.playing) FlxG.sound.music.pause();
			if (PlayState.instance.vocals != null) PlayState.instance.vocals.pause();
			if (PlayState.instance.opponentVocals != null) PlayState.instance.opponentVocals.pause();
		}
		backend.PerfProbe.log('[暂停] open persistentUpdate=' + FlxG.state.persistentUpdate
			+ ' paused=' + (PlayState.instance != null && PlayState.instance.paused)
			+ ' musicPlaying=' + (FlxG.sound.music != null && FlxG.sound.music.playing));

		buildMainList();

		for (i in 0...Difficulty.list.length)
			difficultyChoices.push(Difficulty.getString(i));
		difficultyChoices.push('BACK');

		pauseMusic = new FlxSound();
		try
		{
			var pauseSong:String = getPauseSong();
			if(pauseSong != null) pauseMusic.loadEmbedded(Paths.music(pauseSong), true, true);
		}
		catch(e:Dynamic) {}
		pauseMusic.volume = 0;
		pauseMusic.play(false, FlxG.random.int(0, Std.int(pauseMusic.length / 2)));

		FlxG.sound.list.add(pauseMusic);

		// 暂停底罩: 打歌画面本身就是"背景"(毛玻璃时压轻让游戏画面透出来)
		bg = new FlxSprite().makeGraphic(FlxG.width, FlxG.height, MD3Theme.surface);
		bg.alpha = 0;
		add(bg);
		FlxTween.tween(bg, {alpha: FrostPanel.shadeAlpha(0.88)}, 0.25, {ease: FlxEase.quartOut});
		MD3Page.ambient(this);

		// ===== 统一页头: 标题 + 主色短线 + 子页返回圆钮 =====
		titleText = MD3Page.title(this, '已暂停');

		var badgeX:Float = titleText.x + titleText.width + 40;
		badgeCard = new FlxSprite(badgeX, 16);
		badgeCard.pixels = FrostPanel.skin(96, 30, 15);
		badgeCard.color = MD3Theme.primaryContainer;
		badgeCard.alpha = 0.92;
		add(badgeCard);
		badgeText = new FlxText(badgeX, 22, 96, '', 14);
		badgeText.setFormat(Paths.font('zhongwen.ttf'), 14, MD3Theme.onPrimaryContainer, flixel.text.FlxTextAlign.CENTER);
		add(badgeText);
		updateBadge();

		// 右上只留子页返回圆钮(主列表的"继续"就在列表第一行, 不再重复放一个按钮)
		var backPair = MD3Page.button(this, FlxG.width - MD3Page.MARGIN - MD3Page.BTN, MD3Page.BTN_TOP, MD3Rounded.createBackArrow(28, 3));
		backBtn = backPair.bg;
		backIcon = backPair.icon;

		// ===== 左面板: 菜单 =====
		var leftPanel:FlxSprite = new FlxSprite(LEFT_X, PANEL_Y);
		leftPanel.pixels = FrostPanel.skin(LEFT_W, PANEL_H, 22);
		leftPanel.color = MD3Theme.surfaceContainer;
		leftPanel.alpha = FrostPanel.cardAlpha(1.0);
		add(leftPanel);
		var leftCap:FlxText = new FlxText(ROW_X, PANEL_Y + 12, 0, '菜单', 14);
		leftCap.setFormat(Paths.font('zhongwen.ttf'), 14, MD3Theme.onSurfaceVariant);
		leftCap.alpha = 0.9;
		add(leftCap);

		// ===== 右面板: 歌曲信息/计数/评分 =====
		var rightPanel:FlxSprite = new FlxSprite(RIGHT_X, PANEL_Y);
		rightPanel.pixels = FrostPanel.skin(RIGHT_W, PANEL_H, 22);
		rightPanel.color = MD3Theme.surfaceContainer;
		rightPanel.alpha = FrostPanel.cardAlpha(1.0);
		add(rightPanel);
		var rightCap:FlxText = new FlxText(RIGHT_X + 20, PANEL_Y + 12, 0, '歌曲信息', 14);
		rightCap.setFormat(Paths.font('zhongwen.ttf'), 14, MD3Theme.onSurfaceVariant);
		rightCap.alpha = 0.9;
		add(rightCap);
		buildInfoPanel();

		hintText = MD3Page.hint(this, '点击操作 · ↑↓ 选择 · 确认执行 · 返回继续', FlxG.height - 44);

		// 谱面加载失败浮层(原版语义, 加在面板之上)
		missingTextBG = new FlxSprite().makeGraphic(1, 1, MD3Theme.surfaceContainer);
		missingTextBG.scale.set(FlxG.width, FlxG.height);
		missingTextBG.updateHitbox();
		missingTextBG.alpha = 0.98;
		missingTextBG.visible = false;
		add(missingTextBG);

		missingText = new FlxText(50, 0, FlxG.width - 100, '', 24);
		missingText.setFormat(Paths.font("zhongwen.ttf"), 20, MD3Theme.onSurface, CENTER);
		missingText.scrollFactor.set();
		missingText.visible = false;
		add(missingText);

		goMainList();

		#if mobile
		// 暂停菜单恢复虚拟按键(触控在子状态里坐标不可靠, 按钮是稳的)
		addVirtualPad(PlayState.chartingMode ? 'LEFT_FULL' : 'UP_DOWN', 'A_B');
		if (virtualPad != null) virtualPad.cameras = [pageCam];
		#end

		// 关键: 本子状态所有成员显式挂到恒等相机(默认会落在 camGame 上跟随相机偏移)
		applyCamAll();
		cameras = [pageCam];

		super.create();
	}

	function getPauseSong()
	{
		var formattedSongName:String = (songName != null ? Paths.formatToSongPath(songName) : '');
		var formattedPauseMusic:String = Paths.formatToSongPath(ClientPrefs.data.pauseMusic);
		if(formattedSongName == 'none' || (formattedSongName != 'none' && formattedPauseMusic == 'none')) return null;

		return (formattedSongName != '') ? formattedSongName : formattedPauseMusic;
	}

	// ===== 列表构建 =====

	function buildMainList():Void
	{
		var list:Array<String> = ['Resume', 'Restart Song', 'Chart Editor'];
		if(Difficulty.list.length >= 2) list.push('Change Difficulty');
		if(PlayState.chartingMode) list.push('Charting Tools');
		list.push('Options');
		list.push('Exit to menu');
		menuItemsOG = list;
	}

	function labelOf(key:String):String
	{
		return switch (key)
		{
			case 'Resume': '继续';
			case 'Restart Song': '重开本曲';
			case 'Chart Editor': '图表编辑器';
			case 'Change Difficulty': '调整难度';
			case 'Charting Tools': '打谱工具';
			case 'Options': '设置';
			case 'Exit to menu': '退出到菜单';
			case 'Leave Charting Mode': '离开打谱模式';
			case 'Skip Time': '跳转时间';
			case 'Toggle Practice Mode': '练习模式';
			case 'Toggle Botplay': '猫娘替你打喵';
			case 'BACK': '返回';
			default: key;
		}
	}

	function updateBadge():Void
	{
		var show:Bool = false;
		if (PlayState.chartingMode) { badgeText.text = '打谱模式'; show = true; }
		else if (PlayState.instance != null && PlayState.instance.practiceMode) { badgeText.text = '练习模式'; show = true; }
		badgeText.visible = show;
		badgeCard.visible = show;
	}

	function goMainList():Void { curPage = 0; menuItems = menuItemsOG; regenMenu(); }
	function goDiffList():Void
	{
		curPage = 1; menuItems = difficultyChoices; regenMenu();
		// 预选当前难度(而非第一行), 避免误按即刻换难度重开
		if (PlayState.storyDifficulty >= 0 && PlayState.storyDifficulty < menuItems.length - 1)
		{
			curSelected = PlayState.storyDifficulty;
			recolorRows();
		}
	}
	function goChartList():Void { curPage = 2; menuItems = chartChoices; regenMenu(); }

	function onBack():Void
	{
		if (leaving) return;
		if (curPage != 0) { FlxG.sound.play(Paths.sound('cancelMenu')); backend.PerfProbe.log('[暂停] back->主列表'); goMainList(); return; }
		backend.PerfProbe.log('[暂停] close 原因=BACK/继续');
		leaving = true;
		close();
	}

	var holdTime:Float = 0;
	var cantUnpause:Float = 0.18;
	var heartbeatT:Float = 0;
	override function update(elapsed:Float)
	{
		if (leaving) return;
		// D2: 心跳降为 10s 一次 —— 原本每秒写日志并带动每 2s 落盘, 暂停菜单挂机时是周期性 I/O
		heartbeatT += elapsed;
		if (heartbeatT >= 10)
		{
			heartbeatT = 0;
			backend.PerfProbe.log('[暂停] 心跳 persistentUpdate=' + FlxG.state.persistentUpdate
				+ ' paused=' + (PlayState.instance != null && PlayState.instance.paused)
				+ ' songPos=' + Math.round(Conductor.songPosition)
				+ ' musicPlaying=' + (FlxG.sound.music != null && FlxG.sound.music.playing));
		}

		cantUnpause -= elapsed;
		if (pauseMusic.volume < 0.5)
			pauseMusic.volume += 0.01 * elapsed;

		super.update(elapsed);
		if (cantUnpause > 0) return;
		if (missingText.visible)
		{
			var dismiss:Bool = controls.BACK || controls.ACCEPT || FlxG.mouse.justPressed;
			for (touch in FlxG.touches.list) if (touch.justPressed) dismiss = true;
			if (dismiss)
			{
				missingText.visible = false;
				missingTextBG.visible = false;
			}
			return;
		}
		if (handlePointer()) return;

		#if android
		if (FlxG.android.justReleased.BACK) { onBack(); return; }
		#end
		if (controls.BACK) { onBack(); return; }

		if (menuItems[curSelected] == 'Skip Time')
		{
			if (controls.UI_LEFT_P)
			{
				FlxG.sound.play(Paths.sound('scrollMenu'), 0.4);
				curTime -= 1000;
				holdTime = 0;
			}
			if (controls.UI_RIGHT_P)
			{
				FlxG.sound.play(Paths.sound('scrollMenu'), 0.4);
				curTime += 1000;
				holdTime = 0;
			}

			if(controls.UI_LEFT || controls.UI_RIGHT)
			{
				holdTime += elapsed;
				if(holdTime > 0.5)
				{
					curTime += 45000 * elapsed * (controls.UI_LEFT ? -1 : 1);
				}

				wrapSkipTime();
				updateSkipTimeText();
			}
		}

		if (controls.UI_UP_P)
			changeSelection(-1);
		if (controls.UI_DOWN_P)
			changeSelection(1);

		if (controls.ACCEPT && cantUnpause <= 0)
			activateCurrent();

	}



	function handlePointer():Bool
	{
		#if !mobile
		backend.PcMouseMenu.ensureMouseActive();
		FlxG.mouse.visible = true;
		#end
		FlxG.mouse.getScreenPosition(pageCam, pointerPoint);
		if (FlxG.mouse.wheel != 0 && pointerPoint.x >= LEFT_X && pointerPoint.x <= LEFT_X + LEFT_W
			&& pointerPoint.y >= PANEL_Y && pointerPoint.y <= PANEL_Y + PANEL_H)
			changeSelection(FlxG.mouse.wheel > 0 ? -1 : 1);
		if (FlxG.mouse.justPressed && handleTap(pointerPoint.x, pointerPoint.y)) return true;
		for (touch in FlxG.touches.list)
		{
			if (!touch.justPressed) continue;
			#if mobile
			if (virtualPad != null && touch.overlaps(virtualPad, pageCam)) continue;
			#end
			touch.getScreenPosition(pageCam, pointerPoint);
			if (handleTap(pointerPoint.x, pointerPoint.y)) return true;
		}
		return false;
	}

	function handleTap(px:Float, py:Float):Bool
	{
		if (pointIn(px, py, backBtn))
		{
			onBack();
			return true;
		}
		for (i in 0...rowCards.length)
		{
			if (!pointIn(px, py, rowCards[i])) continue;
			if (i != curSelected) selectTo(i);
			if (menuItems[i] == 'Skip Time')
			{
				if (pointIn(px, py, rowDecL[i])) curTime -= 1000;
				else if (pointIn(px, py, rowDecR[i])) curTime += 1000;
				else { activateCurrent(); return true; }
				wrapSkipTime();
				updateSkipTimeText();
				FlxG.sound.play(Paths.sound('scrollMenu'), 0.4);
			}
			else activateCurrent();
			return true;
		}
		return false;
	}

	function pointIn(px:Float, py:Float, sprite:FlxSprite):Bool
	{
		return sprite != null && sprite.visible && px >= sprite.x - 4 && px <= sprite.x + sprite.width + 4
			&& py >= sprite.y - 4 && py <= sprite.y + sprite.height + 4;
	}

	// ===== 动作(键盘ACCEPT/虚拟按键共用; 语义=原版) =====

	function activateCurrent():Void
	{
		var daSelected:String = menuItems[curSelected];
		backend.PerfProbe.log('[暂停] 确认 页=' + curPage + ' 行=' + curSelected + ' 键=' + daSelected);

		if (curPage == 1)	// 难度子页
		{
			if (daSelected == 'BACK') { goMainList(); return; }
			try
			{
				var name:String = PlayState.SONG.song;
				var poop = Highscore.formatSong(name, curSelected);
				PlayState.SONG = Song.loadFromJson(poop, name);
				PlayState.storyDifficulty = curSelected;
				leaving = true;
				MusicBeatState.resetState();
				FlxG.sound.music.volume = 0;
				PlayState.changedDifficulty = true;
				PlayState.chartingMode = false;
			}
			catch(e:Dynamic)
			{
				trace('ERROR! $e');

				var errorStr:String = e.toString();
				if(errorStr.startsWith('[file_contents,assets/data/')) errorStr = 'Missing file: ' + errorStr.substring(27, errorStr.length-1); //Missing chart
				missingText.text = 'ERROR WHILE LOADING CHART:\n$errorStr';
				missingText.screenCenter(Y);
				missingText.visible = true;
				missingTextBG.visible = true;
				remove(missingTextBG, true); add(missingTextBG);
				remove(missingText, true); add(missingText);
				FlxG.sound.play(Paths.sound('cancelMenu'));
			}
			return;
		}

		switch (daSelected)
		{
			case "Resume":
				leaving = true;
				backend.PerfProbe.log('[暂停] close 原因=继续');
				close();
			case 'Change Difficulty':
				goDiffList();
			case 'Charting Tools':
				goChartList();
			case 'Toggle Practice Mode':
				PlayState.instance.practiceMode = !PlayState.instance.practiceMode;
				PlayState.changedDifficulty = true;
				syncSwitchVisuals();
				updateBadge();
				updateInfoPanel();
			case "Restart Song":
				leaving = true;
				restartSong();
			case "Chart Editor":
				leaving = true;
				PlayState.instance.openChartEditor();
			case "Leave Charting Mode":
				restartSong();
				PlayState.chartingMode = false;
			case 'Skip Time':
				applySkipTime();
			case 'End Song':
				close();
				PlayState.instance.notes.clear();
				PlayState.instance.unspawnNotes = [];
				PlayState.instance.finishSong(true);
			case 'Toggle Botplay':
				PlayState.instance.cpuControlled = !PlayState.instance.cpuControlled;
				PlayState.changedDifficulty = true;
				PlayState.instance.botplayTxt.visible = PlayState.instance.cpuControlled;
				PlayState.instance.botplayTxt.alpha = 1;
				PlayState.instance.botplaySine = 0;
				syncSwitchVisuals();
				updateBadge();
				updateInfoPanel();
			case 'Options':
				leaving = true;
				PlayState.instance.paused = true; // For lua
				PlayState.instance.vocals.volume = 0;
				MusicBeatState.switchState(new OptionsState());
				if(ClientPrefs.data.pauseMusic != 'None')
				{
					FlxG.sound.playMusic(Paths.music(Paths.formatToSongPath(ClientPrefs.data.pauseMusic)), pauseMusic.volume);
					FlxTween.tween(FlxG.sound.music, {volume: 1}, 0.8);
					FlxG.sound.music.time = pauseMusic.time;
				}
				OptionsState.onPlayState = true;
			case "Exit to menu":
				leaving = true;
				#if DISCORD_ALLOWED DiscordClient.resetClientID(); #end
				PlayState.deathCounter = 0;
				PlayState.seenCutscene = false;

				Mods.loadTopMod();
				if(PlayState.isStoryMode)
					MusicBeatState.switchState(new StoryMenuState());
				else
					MusicBeatState.switchState(new FreeplayState());

				FlxG.sound.playMusic(Paths.music('freakyMenu'));
				PlayState.changedDifficulty = false;
				PlayState.chartingMode = false;
				FlxG.camera.followLerp = 0;
		}
	}

	function applySkipTime():Void
	{
		if(curTime < Conductor.songPosition)
		{
			PlayState.startOnTime = curTime;
			restartSong(true);
		}
		else
		{
			if (curTime != Conductor.songPosition)
			{
				PlayState.instance.clearNotesBefore(curTime);
				PlayState.instance.setSongTime(curTime);
			}
			close();
		}
	}

	function wrapSkipTime():Void
	{
		if(FlxG.sound.music.length > 0)
		{
			if(curTime >= FlxG.sound.music.length) curTime -= FlxG.sound.music.length;
			else if(curTime < 0) curTime += FlxG.sound.music.length;
		}
		else if(curTime < 0) curTime = 0;
	}

	public static function restartSong(noTrans:Bool = false)
	{
		PlayState.instance.paused = true; // For lua
		FlxG.sound.music.volume = 0;
		PlayState.instance.vocals.volume = 0;

		if(noTrans)
		{
			FlxTransitionableState.skipNextTransIn = true;
			FlxTransitionableState.skipNextTransOut = true;
		}
		MusicBeatState.resetState();
	}

	override function destroy()
	{
		if (pauseMusic != null) pauseMusic.destroy();
		pointerPoint.put();

		super.destroy();
	}

	// ===== 视觉 =====

	function changeSelection(change:Int = 0):Void
	{
		curSelected += change;
		if (curSelected < 0)
			curSelected = menuItems.length - 1;
		if (curSelected >= menuItems.length)
			curSelected = 0;
		if (change != 0)
			FlxG.sound.play(Paths.sound('scrollMenu'), 0.4);
		recolorRows();
		if (menuItems[curSelected] == 'Skip Time')
		{
			curTime = Math.max(0, Conductor.songPosition);
			updateSkipTimeText();
		}
		missingText.visible = false;
		missingTextBG.visible = false;
	}

	function recolorRows():Void
	{
		layoutRows();
		for (j in 0...rowCards.length)
		{
			var sel:Bool = (j == curSelected);
			rowCards[j].color = sel ? MD3Theme.primaryContainer : MD3Theme.surfaceContainerHigh;
			rowCards[j].alpha = sel ? 1.0 : FrostPanel.cardAlpha(0.85);
			if (j < rowOutlines.length && rowOutlines[j] != null)
				rowOutlines[j].alpha = sel ? 1.0 : 0.0;
			if (j < rowLabels.length && rowLabels[j] != null)
				rowLabels[j].color = sel ? MD3Theme.onPrimaryContainer : MD3Theme.onSurface;
		}
	}

	function selectTo(i:Int):Void
	{
		if (i < 0 || i >= rowCards.length) return;
		FlxG.sound.play(Paths.sound('scrollMenu'), 0.4);
		curSelected = i;
		recolorRows();
		missingText.visible = false;
		missingTextBG.visible = false;
	}

	function regenMenu():Void
	{
		for (obj in allRowMembers)
		{
			remove(obj, true);
			obj.destroy();
		}
		allRowMembers.resize(0);
		rowCards.resize(0);
		rowOutlines.resize(0);
		rowMembers.resize(0);
		firstVisibleRow = 0;
		rowLabels.resize(0);
		rowValues.resize(0);
		rowSwitches.resize(0);
		rowDecL.resize(0);
		rowDecR.resize(0);
		skipRowIdx = -1;

		// 返回圆钮: 子页才显示(主列表的"返回"=继续)
		backBtn.visible = (curPage != 0);
		backIcon.visible = (curPage != 0);

		for (i in 0...menuItems.length)
		{
			var rowStart:Int = allRowMembers.length;
			var key:String = menuItems[i];
			var cy:Float = ROW_TOP + i * ROW_PITCH;

			// 选中描边放在卡片后面, 露出 2px 边框
			var outline:FlxSprite = new FlxSprite(ROW_X - 2, cy - 2);
			outline.pixels = MD3Rounded.createBitmap(ROW_W + 4, ROW_H + 4, 16);
			outline.color = MD3Theme.primary;
			outline.alpha = 0;
			add(outline);
			allRowMembers.push(outline);
			rowOutlines.push(outline);

			var card:FlxSprite = new FlxSprite(ROW_X, cy);
			card.pixels = FrostPanel.skin(ROW_W, ROW_H, 14);
			card.color = MD3Theme.surfaceContainerHigh;
			add(card);
			allRowMembers.push(card);
			rowCards.push(card);

			// 难度子页: 原始难度名 + 返回; 其余页: labelOf 中文
			var labelText:String = (curPage == 1 && key != 'BACK') ? key : labelOf(key);
			var label:FlxText = new FlxText(ROW_X + 20, cy + 13, ROW_W - 160, labelText, 18);
			label.setFormat(Paths.font('zhongwen.ttf'), 18, MD3Theme.onSurface);
			add(label);
			allRowMembers.push(label);
			rowLabels.push(label);

			if (key == 'Toggle Practice Mode' || key == 'Toggle Botplay')
			{
				var sw:MD3Switch = new MD3Switch(ROW_X + ROW_W - 76, cy + 8,
					(key == 'Toggle Practice Mode') ? PlayState.instance.practiceMode : PlayState.instance.cpuControlled, null);
				add(sw);
				allRowMembers.push(sw);
				rowSwitches.push(sw);
				rowValues.push(null);
				rowDecL.push(null);
				rowDecR.push(null);
			}
			else if (key == 'Skip Time')
			{
				skipRowIdx = i;
				rowSwitches.push(null);
				var valT:FlxText = new FlxText(240, cy + 13, 200, '', 16);
				valT.setFormat(Paths.font('zhongwen.ttf'), 16, MD3Theme.onSurfaceVariant, flixel.text.FlxTextAlign.RIGHT);
				add(valT);
				allRowMembers.push(valT);
				rowValues.push(valT);

				var decL:FlxSprite = new FlxSprite(ROW_X + ROW_W - 84, cy + 8);
				decL.pixels = MD3Rounded.createBitmap(32, 32, 8);
				decL.color = MD3Theme.primaryContainer;
				add(decL);
				allRowMembers.push(decL);
				rowDecL.push(decL);
				var decLText:FlxText = new FlxText(0, 0, 0, '<', 14);
				decLText.setFormat(Paths.font('zhongwen.ttf'), 14, MD3Theme.onPrimaryContainer, CENTER);
				decLText.setPosition(decL.x + (32 - decLText.width) / 2, decL.y + 7);
				add(decLText);
				allRowMembers.push(decLText);

				var decR:FlxSprite = new FlxSprite(ROW_X + ROW_W - 44, cy + 8);
				decR.pixels = MD3Rounded.createBitmap(32, 32, 8);
				decR.color = MD3Theme.primaryContainer;
				add(decR);
				allRowMembers.push(decR);
				rowDecR.push(decR);
				var decRText:FlxText = new FlxText(0, 0, 0, '>', 14);
				decRText.setFormat(Paths.font('zhongwen.ttf'), 14, MD3Theme.onPrimaryContainer, CENTER);
				decRText.setPosition(decR.x + (32 - decRText.width) / 2, decR.y + 7);
				add(decRText);
				allRowMembers.push(decRText);

				updateSkipTimeText();
			}
			else
			{
				rowSwitches.push(null);
				rowValues.push(null);
				rowDecL.push(null);
				rowDecR.push(null);
			}
			rowMembers.push(allRowMembers.slice(rowStart));
		}

		curSelected = 0;
		recolorRows();
		applyCamAll();
	}


	function layoutRows():Void
	{
		var visibleRows:Int = Std.int((PANEL_Y + PANEL_H - ROW_TOP - ROW_H) / ROW_PITCH) + 1;
		if (curSelected < firstVisibleRow) firstVisibleRow = curSelected;
		if (curSelected >= firstVisibleRow + visibleRows) firstVisibleRow = curSelected - visibleRows + 1;
		for (i in 0...rowCards.length)
		{
			var rowY:Float = ROW_TOP + (i - firstVisibleRow) * ROW_PITCH;
			var deltaY:Float = rowY - rowCards[i].y;
			var inView:Bool = i >= firstVisibleRow && i < firstVisibleRow + visibleRows;
			for (member in rowMembers[i])
			{
				member.visible = inView;
				if (Std.isOfType(member, FlxSprite))
				{
					var sprite:FlxSprite = cast member;
					sprite.y += deltaY;
				}
			}
		}
	}

	// ===== 右侧信息面板 =====

	function buildInfoPanel():Void
	{
		var labels:Array<String> = ['曲名', '难度', '进度', '得分', '失误', '死亡次数', '评分', '模式'];
		for (i in 0...labels.length)
		{
			var ly:Float = PANEL_Y + 48 + i * 52;
			var l:FlxText = new FlxText(RIGHT_X + 20, ly, 0, labels[i], 16);
			l.setFormat(Paths.font('zhongwen.ttf'), 16, MD3Theme.onSurfaceVariant);
			add(l);

			var v:FlxText = new FlxText(RIGHT_X + 180, ly, RIGHT_W - 200, '', 16);
			v.setFormat(Paths.font('zhongwen.ttf'), 16, MD3Theme.onSurface, flixel.text.FlxTextAlign.RIGHT);
			add(v);
			infoValues.push(v);
		}
		updateInfoPanel();
	}

	function updateInfoPanel():Void
	{
		if (infoValues.length < 8 || PlayState.instance == null) return;
		infoValues[0].text = PlayState.SONG.song;
		infoValues[1].text = Difficulty.getString();
		infoValues[2].text = FlxStringUtil.formatTime(Math.max(0, Math.floor(Conductor.songPosition / 1000)), false)
			+ ' / ' + FlxStringUtil.formatTime(Math.max(0, Math.floor(FlxG.sound.music.length / 1000)), false);
		infoValues[3].text = Std.string(PlayState.instance.songScore);
		infoValues[4].text = Std.string(PlayState.instance.songMisses);
		infoValues[5].text = Std.string(PlayState.deathCounter);
		if (PlayState.instance.totalPlayed > 0)
			infoValues[6].text = CoolUtil.ratingText(PlayState.instance.ratingName) + ' ' + CoolUtil.floorDecimal(PlayState.instance.ratingPercent * 100, 2) + '%';
		else
			infoValues[6].text = '—';
		var modeStr:String = '';
		if (PlayState.chartingMode) modeStr += '打谱:开 ';
		modeStr += '练习:' + (PlayState.instance.practiceMode ? '开' : '关');
		modeStr += ' 猫娘替你打喵:' + (PlayState.instance.cpuControlled ? '开' : '关');
		infoValues[7].text = modeStr;
	}

	function updateSkipTimeText():Void
	{
		if (skipRowIdx < 0 || skipRowIdx >= rowValues.length || rowValues[skipRowIdx] == null) return;
		rowValues[skipRowIdx].text = FlxStringUtil.formatTime(Math.max(0, Math.floor(curTime / 1000)), false) + ' / '
			+ FlxStringUtil.formatTime(Math.max(0, Math.floor(FlxG.sound.music.length / 1000)), false);
	}

	function syncSwitchVisuals():Void
	{
		for (i in 0...menuItems.length)
		{
			if (rowSwitches[i] == null) continue;
			var key:String = menuItems[i];
			if (key == 'Toggle Practice Mode') rowSwitches[i].on = PlayState.instance.practiceMode;
			else if (key == 'Toggle Botplay') rowSwitches[i].on = PlayState.instance.cpuControlled;
		}
	}

	// ===== 相机修复: 子状态成员默认渲染在 camGame 上(带滚动/缩放) —— 显式挂到恒等相机 =====

	function applyCamAll():Void
	{
		for (m in members)
		{
			if (m == null) continue;
			#if mobile
			if (m == virtualPad) continue;	// 虚拟按键有自己的相机
			#end
			applyCam(m);
		}
	}

	function applyCam(m:FlxBasic):Void
	{
		m.cameras = [pageCam];
		if ((m is FlxSpriteGroup))
		{
			var g:FlxSpriteGroup = cast m;
			for (child in g.members)
				if (child != null) child.cameras = [pageCam];
		}
	}
}
