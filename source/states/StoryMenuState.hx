package states;

import backend.WeekData;
import backend.Highscore;
import backend.Song;

import flixel.math.FlxRect;

import substates.GameplayChangersSubstate;
import substates.ResetScoreSubState;

import ui.md3.MD3Page;
import ui.md3.MD3Rounded;
import ui.md3.MD3Theme;
import ui.md3.FrostPanel;
import mobile.backend.utils.TouchMenuUtil;

/**
 * 故事模式 (MD3, 版式照搬选曲页):
 *   左 = 周目列表(58 高行卡片/选中主色/未解锁标记/错峰入场/超长周目名自动压缩)
 *   右 = 详情卡: 周目名 + 曲目数 + 难度胶囊 + 曲目列表 + 本周分数 + 开始按钮
 *   触屏点选周目、点已选中开始; 键盘上下选周目/左右换难度/回车开始/ESC 返回/C 玩法调整
 * 逻辑(周数据/难度/锁关卡/载入流程)与原版一致。
 */
class StoryMenuState extends MusicBeatState
{
	public static var weekCompleted:Map<String, Bool> = new Map<String, Bool>();

	private static var lastDifficultyName:String = '';
	var curDifficulty:Int = 1;

	private static var curWeek:Int = 0;

	var loadedWeeks:Array<WeekData> = [];

	// ===== 布局(照选曲页) =====
	var listX:Float = 36;
	var rowW:Float = 764;
	var rowH:Float = 58;
	var rowGap:Float = 10;
	var listTop:Float = 92;
	var listBottom:Float = 644;
	static inline var VISIBLE_ROWS:Int = 8;

	var panelX:Float = 830;
	var panelW:Float = 414;
	var panelH:Float = 584;
	var panelY:Float = 100;

	// ===== MD3 元素 =====
	var titleText:FlxText;
	var backBtn:FlxSprite;
	var backIcon:FlxSprite;
	var panelCard:FlxSprite;
	var weekNameText:FlxText;
	var weekCountText:FlxText;
	var divider:FlxSprite;
	var diffChip:FlxSprite;
	var diffLBtn:FlxSprite;
	var diffRBtn:FlxSprite;
	var diffNameText:FlxText;
	var songCard:FlxSprite;
	var songText:FlxText;
	var scoreText:FlxText;
	var startBtn:FlxSprite;
	var startText:FlxText;
	var lockText:FlxText;
	var changersBtn:FlxSprite;
	var changersIcon:FlxSprite;
	var changersText:FlxText;

	var rowCards:Array<FlxSprite> = [];
	var rowTags:Array<FlxText> = [];
	var rowLabels:Array<FlxText> = [];
	var rowLocks:Array<FlxText> = [];

	// ===== 动画 =====
	var titleK:Float = 0;
	var panelK:Float = 0;
	var rowK:Array<Float> = [];
	var rowDelay:Array<Float> = [];
	var scrollOffset:Int = 0;

	var lerpScore:Int = 0;
	var intendedScore:Int = 0;
	var movedBack:Bool = false;
	var selectedWeek:Bool = false;
	var stopspamming:Bool = false;

	override function create()
	{
		Paths.clearStoredMemory();
		Paths.clearUnusedMemory();

		PlayState.isStoryMode = true;
		WeekData.reloadWeekFiles(true);
		if (curWeek >= WeekData.weeksList.length) curWeek = 0;
		persistentUpdate = persistentDraw = true;

		MD3Page.backdrop(this, 0.65);
		MD3Page.ambient(this);

		titleText = MD3Page.title(this, '故事模式');
		var backPair = MD3Page.backButton(this);
		backBtn = backPair.bg;
		backIcon = backPair.icon;

		// ===== 右详情卡 =====
		panelCard = new FlxSprite(panelX, panelY);
		panelCard.pixels = FrostPanel.skin(panelW, panelH, 24);
		panelCard.color = MD3Theme.surfaceContainer;
		panelCard.alpha = 0;
		add(panelCard);

		weekNameText = new FlxText(panelX + 16, panelY + 26, panelW - 32, '', 26);
		weekNameText.setFormat(Paths.font('zhongwen.ttf'), 26, MD3Theme.onSurface, flixel.text.FlxTextAlign.CENTER);
		add(weekNameText);

		weekCountText = new FlxText(panelX + 16, panelY + 64, panelW - 32, '', 13);
		weekCountText.setFormat(Paths.font('zhongwen.ttf'), 13, MD3Theme.onSurfaceVariant, flixel.text.FlxTextAlign.CENTER);
		add(weekCountText);

		divider = new FlxSprite(panelX + 26, panelY + 92).makeGraphic(Std.int(panelW - 52), 1, MD3Theme.outline);
		divider.alpha = 0.32;
		add(divider);

		var diffLabel:FlxText = new FlxText(panelX + 16, panelY + 102, panelW - 32, '难度', 12);
		diffLabel.setFormat(Paths.font('zhongwen.ttf'), 12, MD3Theme.onSurfaceVariant, flixel.text.FlxTextAlign.CENTER);
		add(diffLabel);

		diffChip = new FlxSprite(panelX + 40, panelY + 122);
		diffChip.pixels = FrostPanel.skin(panelW - 80, 52, 18);
		diffChip.color = MD3Theme.surfaceContainerHigh;
		diffChip.alpha = FrostPanel.cardAlpha(1.0);
		add(diffChip);

		diffLBtn = new FlxSprite(panelX + 40, panelY + 122).makeGraphic(52, 52, 0x00000000);
		add(diffLBtn);
		diffRBtn = new FlxSprite(panelX + panelW - 92, panelY + 122).makeGraphic(52, 52, 0x00000000);
		add(diffRBtn);

		var diffLText:FlxText = new FlxText(panelX + 40, panelY + 138, 52, '<', 20);
		diffLText.setFormat(Paths.font('zhongwen.ttf'), 20, MD3Theme.onSurfaceVariant, flixel.text.FlxTextAlign.CENTER);
		add(diffLText);
		var diffRText:FlxText = new FlxText(panelX + panelW - 92, panelY + 138, 52, '>', 20);
		diffRText.setFormat(Paths.font('zhongwen.ttf'), 20, MD3Theme.onSurfaceVariant, flixel.text.FlxTextAlign.CENTER);
		add(diffRText);

		diffNameText = new FlxText(panelX + 96, panelY + 138, panelW - 192, '', 20);
		diffNameText.setFormat(Paths.font('zhongwen.ttf'), 20, MD3Theme.onSurface, flixel.text.FlxTextAlign.CENTER);
		add(diffNameText);

		songCard = new FlxSprite(panelX + 16, panelY + 186);
		songCard.pixels = FrostPanel.skin(panelW - 32, 246, 16);
		songCard.color = MD3Theme.surfaceContainerHigh;
		songCard.alpha = FrostPanel.cardAlpha(1.0);
		add(songCard);

		var songLabel:FlxText = new FlxText(panelX + 28, panelY + 196, panelW - 56, '曲目', 12);
		songLabel.setFormat(Paths.font('zhongwen.ttf'), 12, MD3Theme.onSurfaceVariant, flixel.text.FlxTextAlign.LEFT);
		add(songLabel);

		songText = new FlxText(panelX + 28, panelY + 214, panelW - 56, '', 16);
		songText.setFormat(Paths.font('zhongwen.ttf'), 16, MD3Theme.onSurface, flixel.text.FlxTextAlign.LEFT);
		add(songText);

		scoreText = new FlxText(panelX + 16, panelY + 444, panelW - 32, '', 16);
		scoreText.setFormat(Paths.font('zhongwen.ttf'), 16, MD3Theme.onSurfaceVariant, flixel.text.FlxTextAlign.CENTER);
		add(scoreText);

		startBtn = new FlxSprite(panelX + 16, panelY + 486);
		startBtn.pixels = MD3Rounded.createBitmap(Std.int(panelW - 32), 64, 18);
		startBtn.color = MD3Theme.primary;
		add(startBtn);

		startText = new FlxText(panelX + 16, panelY + 504, panelW - 32, '开始游戏', 24);
		startText.setFormat(Paths.font('zhongwen.ttf'), 24, MD3Theme.onPrimary, flixel.text.FlxTextAlign.CENTER);
		add(startText);

		lockText = new FlxText(panelX + 16, panelY + 508, panelW - 32, '', 20);
		lockText.setFormat(Paths.font('zhongwen.ttf'), 20, MD3Theme.onPrimaryContainer, flixel.text.FlxTextAlign.CENTER);
		lockText.visible = false;
		add(lockText);

		// ===== 左下玩法调整入口(照选曲页) =====
		changersBtn = new FlxSprite(36, FlxG.height - 70);
		changersBtn.pixels = FrostPanel.skin(190, 48, 14);
		changersBtn.color = MD3Theme.surfaceContainerHigh;
		changersBtn.alpha = FrostPanel.cardAlpha(1.0);
		add(changersBtn);
		changersIcon = new FlxSprite(changersBtn.x + 12, changersBtn.y + 10);
		changersIcon.pixels = MD3Rounded.createIconSliders(28, 3);
		changersIcon.color = MD3Theme.onSurface;
		add(changersIcon);
		changersText = new FlxText(changersBtn.x + 48, changersBtn.y + 15, 0, '玩法调整', 16);
		changersText.setFormat(Paths.font('zhongwen.ttf'), 16, MD3Theme.onSurface);
		add(changersText);

		// ===== 周目行 =====
		var num:Int = 0;
		for (i in 0...WeekData.weeksList.length)
		{
			var weekFile:WeekData = WeekData.weeksLoaded.get(WeekData.weeksList[i]);
			var isLocked:Bool = weekIsLocked(WeekData.weeksList[i]);
			if(!isLocked || !weekFile.hiddenUntilUnlocked)
			{
				loadedWeeks.push(weekFile);

				var cy:Float = listTop + num * (rowH + rowGap);
				var card:FlxSprite = new FlxSprite(listX, cy);
				card.pixels = FrostPanel.skin(rowW, rowH, 14);
				card.color = MD3Theme.surfaceContainerHigh;
				card.alpha = 0;
				add(card);
				rowCards.push(card);

				// WEEK 序号(手机上一眼看得出第几周)
				var tag:FlxText = new FlxText(listX + 20, cy + 20, 84, 'WEEK ' + (num + 1), 14);
				tag.setFormat(Paths.font('zhongwen.ttf'), 14, MD3Theme.primary, flixel.text.FlxTextAlign.LEFT);
				tag.alpha = 0;
				add(tag);
				rowTags.push(tag);

				var label:FlxText = new FlxText(listX + 108, cy + 17, rowW - 300, (weekFile.storyName != null ? weekFile.storyName : WeekData.weeksList[i]), 20);
				label.setFormat(Paths.font('zhongwen.ttf'), 20, MD3Theme.onSurface);
				label.alpha = 0;
				add(label);
				// 超长周目名横向压缩(照选曲页做法), 避免文字溢出卡片
				label.scale.set(Math.min(1, (rowW - 300) / Math.max(1, label.width)), 1);
				rowLabels.push(label);

				var lk:FlxText = new FlxText(listX + rowW - 104, cy + 20, 88, '', 14);
				lk.setFormat(Paths.font('zhongwen.ttf'), 14, MD3Theme.onSurfaceVariant, flixel.text.FlxTextAlign.RIGHT);
				lk.alpha = 0;
				add(lk);
				rowLocks.push(lk);

				rowK.push(0);
				rowDelay.push(0.02 + num * 0.03);
				num++;
			}
		}

		if (curWeek >= loadedWeeks.length) curWeek = 0;

		Difficulty.resetList();
		changeWeek();
		changeDifficulty();

		super.create();
	}

	override function update(elapsed:Float)
	{
		// ===== 入场动画(照设置页): 标题淡入 / 详情卡淡入 / 行错峰右滑 =====
		if (titleK < 1)
		{
			titleK += (1 - titleK) * (1 - Math.exp(-elapsed * 15));
			if (titleK > 0.995) titleK = 1;
			titleText.alpha = titleK;
		}
		if (panelK < 1)
		{
			panelK += (1 - panelK) * (1 - Math.exp(-elapsed * 14));
			if (panelK > 0.995) panelK = 1;
			panelCard.alpha = FrostPanel.cardAlpha(0.92) * panelK;
			weekNameText.alpha = panelK;
			weekCountText.alpha = panelK * 0.85;
			divider.alpha = 0.32 * panelK;
			diffChip.alpha = FrostPanel.cardAlpha(1.0) * panelK;
			diffNameText.alpha = panelK;
			songCard.alpha = FrostPanel.cardAlpha(1.0) * panelK;
			songText.alpha = panelK;
			scoreText.alpha = panelK;
			startText.alpha = panelK;
		}
		for (i in 0...rowCards.length)
		{
			if (rowDelay[i] > 0)
			{
				rowDelay[i] -= elapsed;
				continue;
			}
			if (rowK[i] < 1)
			{
				rowK[i] += (1 - rowK[i]) * (1 - Math.exp(-elapsed * 17));
				if (rowK[i] > 0.995) rowK[i] = 1;
			}
		}
		layoutWeeks(elapsed);

		// 分数平滑
		lerpScore = Math.floor(FlxMath.lerp(intendedScore, lerpScore, Math.exp(-elapsed * 30)));
		if (Math.abs(intendedScore - lerpScore) < 10) lerpScore = intendedScore;
		scoreText.text = '本周分数: ' + lerpScore;

		if (!movedBack && !selectedWeek)
		{
			if (controls.UI_UP_P)
			{
				changeWeek(-1);
				changeDifficulty();
				FlxG.sound.play(Paths.sound('scrollMenu'));
			}
			if (controls.UI_DOWN_P)
			{
				changeWeek(1);
				changeDifficulty();
				FlxG.sound.play(Paths.sound('scrollMenu'));
			}

			if (controls.UI_RIGHT_P)
				changeDifficulty(1);
			else if (controls.UI_LEFT_P)
				changeDifficulty(-1);

			// 玩法调整入口(C 键; 手机点左下按钮)
			if(FlxG.keys.justPressed.CONTROL)
			{
				persistentUpdate = false;
				openSubState(new GameplayChangersSubstate());
			}
			else if(controls.RESET)
			{
				persistentUpdate = false;
				openSubState(new ResetScoreSubState('', curDifficulty, '', curWeek));
			}
			else if(controls.ACCEPT)
				selectWeek();

			#if mobile
			// 上下滑动换周目(同选曲页手势), 点按=选中/再点=开始
			TouchMenuUtil.update(rowCards, curWeek, touchChangeWeek, touchSelectWeek, touchAcceptWeek);
			handleTouch();
			#else
			if (!movedBack && !selectedWeek) handleMouseMenu();
			#end
		}

		if (controls.BACK && !movedBack && !selectedWeek)
		{
			FlxG.sound.play(Paths.sound('cancelMenu'));
			movedBack = true;
			MusicBeatState.switchState(new MainMenuState());
		}

		super.update(elapsed);
	}

	override function closeSubState()
	{
		persistentUpdate = true;
		changeWeek();
		changeDifficulty();
		super.closeSubState();
	}

	// ===== 周目行布局: 可视窗口内平滑滑动 =====
	function layoutWeeks(elapsed:Float):Void
	{
		if (loadedWeeks.length == 0) return;
		if (curWeek < scrollOffset) scrollOffset = curWeek;
		if (curWeek > scrollOffset + VISIBLE_ROWS - 1) scrollOffset = curWeek - VISIBLE_ROWS + 1;
		if (scrollOffset < 0) scrollOffset = 0;
		if (scrollOffset > loadedWeeks.length - VISIBLE_ROWS) scrollOffset = loadedWeeks.length - VISIBLE_ROWS;
		if (scrollOffset < 0) scrollOffset = 0;

		for (i in 0...rowCards.length)
		{
			var card:FlxSprite = rowCards[i];
			var slot:Int = i - scrollOffset;
			var vis:Bool = slot >= 0 && slot < VISIBLE_ROWS;
			card.visible = vis;
			rowTags[i].visible = vis;
			rowLabels[i].visible = vis;
			rowLocks[i].visible = vis;
			if (!vis) continue;

			var k:Float = rowK[i];
			var targetY:Float = listTop + slot * (rowH + rowGap);
			card.y = FlxMath.lerp(targetY, card.y, Math.exp(-elapsed * 16));
			rowTags[i].y = card.y + 20;
			rowLabels[i].y = card.y + 17;
			rowLocks[i].y = card.y + 20;
			var slide:Float = (1 - k) * 24;

			var sel:Bool = (i == curWeek);
			card.color = sel ? MD3Theme.primaryContainer : MD3Theme.surfaceContainerHigh;
			card.alpha = (sel ? 1.0 : FrostPanel.cardAlpha(0.85)) * k;
			card.x = listX + slide;
			rowTags[i].x = listX + 20 + slide;
			rowLabels[i].x = listX + 108 + slide;
			rowLocks[i].x = listX + rowW - 104 + slide;
			rowTags[i].alpha = (sel ? 1 : 0.75) * k;
			rowLabels[i].alpha = (sel ? 1 : 0.8) * k;
			rowTags[i].color = sel ? MD3Theme.onPrimaryContainer : MD3Theme.primary;
			rowLabels[i].color = sel ? MD3Theme.onPrimaryContainer : MD3Theme.onSurface;

			var locked:Bool = weekIsLocked(loadedWeeks[i].fileName);
			rowLocks[i].text = locked ? '未解锁' : '';
			rowLocks[i].alpha = 0.75 * k;
		}
	}

	function touchChangeWeek(d:Int):Void
	{
		if (d == 0) return;
		changeWeek(d);
		changeDifficulty();
		FlxG.sound.play(Paths.sound('scrollMenu'), 0.7);
	}

	function touchSelectWeek(i:Int):Void
	{
		if (i < 0 || i >= loadedWeeks.length || i == curWeek) return;
		curWeek = i;
		changeWeek(0);
		changeDifficulty();
		FlxG.sound.play(Paths.sound('scrollMenu'), 0.7);
	}

	function touchAcceptWeek():Void
	{
		if (!weekIsLocked(loadedWeeks[curWeek].fileName)) selectWeek();
		else FlxG.sound.play(Paths.sound('cancelMenu'));
	}

	#if !mobile
	function handleMouseMenu():Void
	{
		backend.PcMouseMenu.ensureMouseActive();
		FlxG.mouse.visible = true;
		// 滚轮切换周目
		if (FlxG.mouse.wheel != 0) touchChangeWeek(FlxG.mouse.wheel > 0 ? -1 : 1);

		if (FlxG.mouse.justPressed)
		{
			if (backend.PcMouseMenu.overIn(backBtn)) { FlxG.sound.play(Paths.sound('cancelMenu')); movedBack = true; MusicBeatState.switchState(new MainMenuState()); return; }
			if (backend.PcMouseMenu.overIn(diffLBtn)) { changeDifficulty(-1); FlxG.sound.play(Paths.sound('scrollMenu')); return; }
			if (backend.PcMouseMenu.overIn(diffRBtn)) { changeDifficulty(1); FlxG.sound.play(Paths.sound('scrollMenu')); return; }
			if (backend.PcMouseMenu.overIn(changersBtn)) { persistentUpdate = false; openSubState(new GameplayChangersSubstate()); return; }
			if (backend.PcMouseMenu.overIn(startBtn)) { touchAcceptWeek(); return; }
			for (i in 0...rowCards.length)
			{
				var c:FlxSprite = rowCards[i];
				if (c == null || !c.visible) continue;
				if (backend.PcMouseMenu.overIn(c, 4))
				{
					if (i != curWeek) touchSelectWeek(i);
					else touchAcceptWeek();
					return;
				}
			}
		}
		else if (FlxG.mouse.justMoved)
		{
			for (i in 0...rowCards.length)
			{
				var c:FlxSprite = rowCards[i];
				if (c == null || !c.visible) continue;
				if (backend.PcMouseMenu.overIn(c, 2) && i != curWeek) { touchSelectWeek(i); return; }
			}
		}
	}
	#end

	#if mobile
	function hitRect(tx:Float, ty:Float, spr:FlxSprite, pad:Float = 6):Bool
	{
		if (spr == null || !spr.visible) return false;
		return tx >= spr.x - pad && tx <= spr.x + spr.width + pad
			&& ty >= spr.y - pad && ty <= spr.y + spr.height + pad;
	}

	function handleTouch():Void
	{
		for (touch in FlxG.touches.list)
		{
			if (!touch.justPressed) continue;

			if (hitRect(touch.x, touch.y, backBtn))
			{
				FlxG.sound.play(Paths.sound('cancelMenu'));
				movedBack = true;
				MusicBeatState.switchState(new MainMenuState());
				return;
			}
			if (hitRect(touch.x, touch.y, diffLBtn)) { changeDifficulty(-1); FlxG.sound.play(Paths.sound('scrollMenu')); return; }
			if (hitRect(touch.x, touch.y, diffRBtn)) { changeDifficulty(1); FlxG.sound.play(Paths.sound('scrollMenu')); return; }
			if (hitRect(touch.x, touch.y, changersBtn))
			{
				persistentUpdate = false;
				openSubState(new GameplayChangersSubstate());
				return;
			}
			if (hitRect(touch.x, touch.y, startBtn))
			{
				if (!weekIsLocked(loadedWeeks[curWeek].fileName)) selectWeek();
				else FlxG.sound.play(Paths.sound('cancelMenu'));
				return;
			}
			for (i in 0...rowCards.length)
			{
				if (!hitRect(touch.x, touch.y, rowCards[i], 8)) continue;
				if (i == curWeek) touchAcceptWeek(); else touchSelectWeek(i);
				return;
			}

		}
	}
	#end

	// ===== 逻辑(与原版一致) =====

	function selectWeek()
	{
		if (!weekIsLocked(loadedWeeks[curWeek].fileName))
		{
			var songArray:Array<String> = [];
			var leWeek:Array<Dynamic> = loadedWeeks[curWeek].songs;
			for (i in 0...leWeek.length) {
				songArray.push(leWeek[i][0]);
			}

			try
			{
				PlayState.storyPlaylist = songArray;
				PlayState.isStoryMode = true;
				selectedWeek = true;

				var diffic = Difficulty.getFilePath(curDifficulty);
				if(diffic == null) diffic = '';

				PlayState.storyDifficulty = curDifficulty;

				PlayState.SONG = Song.loadFromJson(PlayState.storyPlaylist[0].toLowerCase() + diffic, PlayState.storyPlaylist[0].toLowerCase());
				PlayState.campaignScore = 0;
				PlayState.campaignMisses = 0;
			}
			catch(e:Dynamic)
			{
				trace('ERROR! $e');
				return;
			}

			if (stopspamming == false)
			{
				FlxG.sound.play(Paths.sound('confirmMenu'));
				if (curWeek < rowCards.length) rowCards[curWeek].color = MD3Theme.primary;
				stopspamming = true;
			}

			new FlxTimer().start(1, function(tmr:FlxTimer)
			{
				LoadingState.loadAndSwitchState(new PlayState(), true);
				FreeplayState.destroyFreeplayVocals();
			});

			#if (MODS_ALLOWED && DISCORD_ALLOWED)
			DiscordClient.loadModRPC();
			#end
		}
		else FlxG.sound.play(Paths.sound('cancelMenu'));
	}

	function changeDifficulty(change:Int = 0):Void
	{
		curDifficulty += change;

		if (curDifficulty < 0)
			curDifficulty = Difficulty.list.length-1;
		if (curDifficulty >= Difficulty.list.length)
			curDifficulty = 0;

		WeekData.setDirectoryFromWeek(loadedWeeks[curWeek]);

		var diff:String = Difficulty.getString(curDifficulty);
		diffNameText.text = diff.toUpperCase();
		lastDifficultyName = diff;

		#if !switch
		intendedScore = Highscore.getWeekScore(loadedWeeks[curWeek].fileName, curDifficulty);
		#end
	}

	function changeWeek(change:Int = 0):Void
	{
		curWeek += change;

		if (curWeek >= loadedWeeks.length)
			curWeek = 0;
		if (curWeek < 0)
			curWeek = loadedWeeks.length - 1;

		var leWeek:WeekData = loadedWeeks[curWeek];
		WeekData.setDirectoryFromWeek(leWeek);

		weekNameText.text = leWeek.storyName;
		PlayState.storyWeek = curWeek;

		Difficulty.loadFromWeek();
		var unlocked = !weekIsLocked(leWeek.fileName);
		startBtn.color = unlocked ? MD3Theme.primary : MD3Theme.surfaceContainerHigh;
		startText.visible = unlocked;
		lockText.text = unlocked ? '' : '未解锁';
		lockText.visible = !unlocked;

		if(Difficulty.list.contains(Difficulty.getDefault()))
			curDifficulty = Math.round(Math.max(0, Difficulty.defaultList.indexOf(Difficulty.getDefault())));
		else
			curDifficulty = 0;

		var newPos:Int = Difficulty.list.indexOf(lastDifficultyName);
		if(newPos > -1)
		{
			curDifficulty = newPos;
		}
		updateText();
	}

	function weekIsLocked(name:String):Bool {
		var leWeek:WeekData = WeekData.weeksLoaded.get(name);
		return (!leWeek.startUnlocked && leWeek.weekBefore.length > 0 && (!weekCompleted.exists(leWeek.weekBefore) || !weekCompleted.get(leWeek.weekBefore)));
	}

	function updateText()
	{
		var leWeek:WeekData = loadedWeeks[curWeek];
		var stringThing:Array<String> = [];
		for (i in 0...leWeek.songs.length) {
			stringThing.push(leWeek.songs[i][0]);
		}

		songText.text = '';
		for (i in 0...stringThing.length)
		{
			if (i > 0) songText.text += '\n';
			songText.text += stringThing[i].toUpperCase();
		}

		weekCountText.text = 'WEEK ' + (curWeek + 1) + ' · 共 ' + stringThing.length + ' 首';

		#if !switch
		intendedScore = Highscore.getWeekScore(loadedWeeks[curWeek].fileName, curDifficulty);
		#end
	}
}
