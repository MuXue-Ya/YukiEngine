package states;

import backend.WeekData;
import backend.Highscore;
import backend.Song;

import objects.MusicPlayer;

import substates.GameplayChangersSubstate;
import substates.ResetScoreSubState;

#if mobile
import mobile.backend.MobileUtil;
import mobile.backend.utils.TouchMenuUtil;
#end

import ui.md3.MD3Rounded;
import ui.md3.MD3Page;
import ui.md3.MD3Theme;
import ui.md3.FrostPanel;

import flixel.input.touch.FlxTouch;
import flixel.math.FlxMath;
import openfl.utils.AssetType;

/**
 * 自由游戏 (MD3):
 *   左侧歌曲卡片列表(滚动窗口) + 右侧详情面板(图标/难度分段/个人最佳/试听/清分) + ▶开始
 * 逻辑(周加载/难度/试听/清分/载入流程)与原版一致, 仅重写 UI 层。
 */
class FreeplayState extends MusicBeatState
{
	var songs:Array<SongMetadata> = [];

	// UI布局常量
	var listX:Float = 36;
	var rowW:Float = 764;
	var rowH:Float = 58;
	var rowGap:Float = 10;
	var listY:Float = 232;	// 选中卡片的纵向位置(过高压回按钮)
	var listTop:Float = 92;	// 列表可视区上边界(别盖住标题)
	var listBottom:Float = 644;	// 列表可视区下边界(别盖住玩法调整按钮)
	var _drawDistance:Int = 4;

	private static var curSelected:Int = 0;
	var lerpSelected:Float = 0;
	var curDifficulty:Int = -1;
	private static var lastDifficultyName:String = Difficulty.getDefault();

	// 歌曲行平行数组
	var cards:Array<FlxSprite> = [];
	var nameTexts:Array<FlxText> = [];
	var bestTexts:Array<FlxText> = [];
	var rowSubTexts:Array<FlxText> = [];
	var rowAccTexts:Array<FlxText> = [];
	var rowIconBases:Array<FlxSprite> = [];
	var rowIconPlates:Array<FlxSprite> = [];
	var rowIconSprites:Array<FlxSprite> = [];
	var rowOutlines:Array<FlxSprite> = [];
	var _lastVisibles:Array<Int> = [];

	// 详情面板
	var panelX:Float = 830;
	var panelW:Float = 414;
	var panelH:Float = 584;
	var panelY:Float = 100;
	var songNameText:FlxText;
	var charNameText:FlxText;
	var diffNameText:FlxText;
	var diffLBtn:FlxSprite;
	var diffRBtn:FlxSprite;
	var bestValueText:FlxText;
	var ratingText:FlxText;
	var listenBtn:FlxSprite;
	var resetBtn:FlxSprite;
	var playBtn:FlxSprite;
	var panelCard:FlxSprite;
	var listenText:FlxText;
	var detailIconBase:FlxSprite;
	var detailIconPlate:FlxSprite;
	var detailIcon:FlxSprite;
	var detailIconLabel:FlxText;

	var changersText:FlxText;
	var changersBtn:FlxSprite;
	var changersIcon:FlxSprite;
	var panelExtras:Array<FlxText> = [];	// 面板伴生文字(随面板显隐)
	var backBtn:FlxSprite;
	var backIcon:FlxSprite;
	var lerpScore:Int = 0;
	var lerpRating:Float = 0;
	var intendedScore:Int = 0;
	var intendedRating:Float = 0;
	// A6: 上次渲染的分数/准确率 —— lerp 稳定后不再每帧重算字符串与重光栅化文本
	var lastRenderedScore:Int = -1;
	var lastRenderedRating:Float = Math.NaN;

	private var instPlaying:Int = -1;
	public static var vocals:FlxSound = null;
	var holdTime:Float = 0;

	// ===== 顶部标题与列表装饰 =====
	var rowBar:Array<FlxSprite> = [];		// 每行的歌曲主题色小竖条
	var rowK:Array<Float> = [];			// 行出现进度 0→1
	var rowSeen:Array<Bool> = [];			// 该行是否已经出现过(只有第一次出现才做淡入)
	var rowDelay:Array<Float> = [];		// 行出现延迟(秒)
	var titleText:FlxText;
	var hintText:FlxText;
	var titleLine:FlxSprite;
	var listAccent:FlxSprite;			// 选中位置标记(固定, 卡片从上面滚过)

	// ===== 详情面板装饰与动画 =====
	var diffChip:FlxSprite;			// 难度分段底
	var statBestCard:FlxSprite;
	var statAccCard:FlxSprite;
	var panelDivider:FlxSprite;
	var panelSprites:Array<FlxSprite> = [];
	var panelK:Float = 0;				// 面板入场 0→1
	var detK:Float = 1;				// 详情内容刷新淡入
	var accentPulse:Float = 0;			// 选中标记脉冲

	var bg:FlxSprite;
	var intendedColor:Int;
	var colorTween:FlxTween;

	var missingTextBG:FlxSprite;
	var missingText:FlxText;

	var player:MusicPlayer;

	override function create()
	{
		// 打歌退出后的落点: 清掉 PlayState 残留(贴图缓存 persist/音符PCM/GL纹理), 对齐 StoryMenuState 模式
		Paths.clearStoredMemory();
		Paths.clearUnusedMemory();
		PlayState.SONG = null;	// 静态谱面数据释放(下次进歌重新 loadFromJson)

		persistentUpdate = true;
		PlayState.isStoryMode = false;
		WeekData.reloadWeekFiles(false);

		#if DISCORD_ALLOWED
		// Updating Discord Rich Presence
		DiscordClient.changePresence("In the Menus", null);
		#end

		for (i in 0...WeekData.weeksList.length) {
			if(weekIsLocked(WeekData.weeksList[i])) continue;

			var leWeek:WeekData = WeekData.weeksLoaded.get(WeekData.weeksList[i]);
			if (leWeek == null) continue;
			var leSongs:Array<String> = [];
			var leChars:Array<String> = [];

			for (j in 0...leWeek.songs.length)
			{
				leSongs.push(leWeek.songs[j][0]);
				leChars.push(leWeek.songs[j][1]);
			}

			WeekData.setDirectoryFromWeek(leWeek);
			for (song in leWeek.songs)
			{
				var colors:Array<Int> = song[2];
				if(colors == null || colors.length < 3)
				{
					colors = [146, 113, 253];
				}
				addSong(song[0], i, song[1], FlxColor.fromRGB(colors[0], colors[1], colors[2]));
				songs[songs.length - 1].weekName = leWeek.weekName;
			}
		}
		Mods.loadTopMod();

		// 没有可用歌曲直接回主菜单，避免 songs[curSelected] 空引用
		if (songs.length == 0)
		{
			FlxG.switchState(new MainMenuState());
			return;
		}
		// curSelected 是跨次进入保留的静态字段，mod/周目变化后可能越界，先校正再建详情面板
		if (curSelected < 0 || curSelected >= songs.length) curSelected = 0;

		// ===== 背景 + 罩层 =====
		var __bgG = Paths.menuBackground();
		bg = new FlxSprite().loadGraphic(__bgG != null ? __bgG : Paths.image('menuDesat'));	// 自定义背景(backgrounds/menu.png)优先	// 自定义背景(backgrounds/menu.png)优先
		bg.antialiasing = ClientPrefs.data.antialiasing;
		Paths.fitBackground(bg);	// 按屏幕铺满, 自定义背景尺寸不同也不会留黑边
		add(bg);

		var shade:FlxSprite = new FlxSprite().makeGraphic(1, 1, MD3Theme.surface);
		shade.scale.set(FlxG.width + 10, FlxG.height + 10);
		shade.updateHitbox();
		shade.screenCenter();
		shade.scrollFactor.set();
		shade.alpha = FrostPanel.shadeAlpha(0.65);
		add(shade);

		// 右上角返回按钮(‹): 试听中=停止试听, 否则回主菜单 —— 与设置/暂停同一位置
		backBtn = new FlxSprite(FlxG.width - MD3Page.MARGIN - MD3Page.BTN, MD3Page.BTN_TOP);
		backBtn.pixels = FrostPanel.skin(MD3Page.BTN, MD3Page.BTN, MD3Page.BTN / 2);
		backBtn.color = MD3Theme.surfaceContainerHigh;
		add(backBtn);
		backIcon = new FlxSprite(backBtn.x + 8, backBtn.y + 8);
		backIcon.pixels = MD3Rounded.createBackArrow(28, 3);
		backIcon.color = MD3Theme.onSurface;
		add(backIcon);

		// ===== 标题区(与设置/暂停/玩法调整同一版式) =====
		titleText = MD3Page.title(this, '自由游戏');
		titleLine = null;	// 强调线由 MD3Page.title 统一生成
		hintText = new FlxText(36, 56, 0, '', MD3Theme.TYPE_LABEL);
		hintText.setFormat(Paths.font('zhongwen.ttf'), MD3Theme.TYPE_LABEL, MD3Theme.onSurfaceVariant);
		hintText.alpha = 0.9;
		hintText.text = '共 ' + songs.length + ' 首 · 上下滑动选歌, 再点一次开始';
		add(hintText);

		// ===== 歌曲卡片列表 =====
		rowK = [for (i in 0...songs.length) 0.0];
		rowDelay = [for (i in 0...songs.length) 0.0];
		rowSeen = [for (i in 0...songs.length) false];

		// 选中位置标记: 固定在选中行的位置, 卡片从它上面滚过去
		listAccent = new FlxSprite(listX - 16, listY + (rowH - 44) / 2);
		listAccent.pixels = MD3Rounded.createBitmap(4, 44, 2);
		listAccent.color = MD3Theme.primary;
		listAccent.origin.set(2, 22);
		add(listAccent);

		for (i in 0...songs.length)
		{
			var cy:Float = listY + i * (rowH + rowGap);

			// 选中高亮描边: 放在卡片后面, 只露出 2px 的粉色边
			var outline:FlxSprite = new FlxSprite(listX - 2, cy - 2);
			outline.pixels = FrostPanel.skin(rowW + 4, rowH + 4, 16);
			outline.color = MD3Theme.primary;
			outline.alpha = 0;
			outline.visible = outline.active = false;
			add(outline);
			rowOutlines.push(outline);

			var card:FlxSprite = new FlxSprite(listX, cy);
			card.pixels = FrostPanel.skin(rowW, rowH, 14);
			card.color = MD3Theme.surfaceContainer;
			card.alpha = 0;
			card.visible = card.active = false;
			add(card);
			cards.push(card);

			// 歌曲主题色小竖条(周配色), 让列表一眼能区分不同周
			var bar:FlxSprite = new FlxSprite(listX + 16, cy + (rowH - 28) / 2);
			bar.pixels = MD3Rounded.createBitmap(4, 28, 2);
			bar.color = songs[i].color;
			bar.alpha = 0;
			bar.visible = false;
			add(bar);
			rowBar.push(bar);

			// 歌曲图标: 浅色圆角贴纸徽章(外框周色/选中主色 + 浅色内板 + 角色图)
			var iconBase:FlxSprite = new FlxSprite(listX + 24, cy + 6);
			iconBase.pixels = MD3Rounded.createBitmap(46, 46, 13);
			iconBase.color = (i == curSelected) ? MD3Theme.primary : songs[i].color;
			iconBase.visible = iconBase.active = false;
			add(iconBase);
			rowIconBases.push(iconBase);

			var iconPlate:FlxSprite = new FlxSprite(iconBase.x + 3, iconBase.y + 3);
			iconPlate.pixels = MD3Rounded.createBitmap(40, 40, 10);
			iconPlate.color = pastelColor(songs[i].color);
			iconPlate.visible = iconPlate.active = false;
			add(iconPlate);
			rowIconPlates.push(iconPlate);

			var iconSpr:FlxSprite = new FlxSprite();
			applyIconGraphic(iconSpr, songs[i].songCharacter, 42, songs[i].folder);
			iconSpr.x = iconBase.x + (46 - iconSpr.width) / 2;
			iconSpr.y = iconBase.y + (46 - iconSpr.height) / 2;
			iconSpr.visible = iconSpr.active = false;
			add(iconSpr);
			rowIconSprites.push(iconSpr);

			var nameT:FlxText = new FlxText(listX + 82, cy + 7, 0, songs[i].songName, 20);
			nameT.setFormat(Paths.font('zhongwen.ttf'), 20, MD3Theme.onSurface);
			nameT.scale.set(Math.min(1, 440 / Math.max(1, nameT.width)), 1);	// 超宽歌名压缩
			nameT.visible = nameT.active = false;
			add(nameT);
			nameTexts.push(nameT);

			var subT:FlxText = new FlxText(listX + 82, cy + 31, 0, songSubtitle(songs[i]), 11);
			subT.setFormat(Paths.font('zhongwen.ttf'), 11, MD3Theme.onSurfaceVariant);
			subT.scale.set(Math.min(1, 380 / Math.max(1, subT.width)), 1);
			subT.visible = subT.active = false;
			add(subT);
			rowSubTexts.push(subT);

			var bestT:FlxText = new FlxText(listX + rowW - 180, cy + 9, 164, '', 13);
			bestT.setFormat(Paths.font('zhongwen.ttf'), 13, MD3Theme.onSurfaceVariant, RIGHT);
			bestT.visible = bestT.active = false;
			add(bestT);
			bestTexts.push(bestT);

			var accT:FlxText = new FlxText(listX + rowW - 180, cy + 30, 164, '', 11);
			accT.setFormat(Paths.font('zhongwen.ttf'), 11, MD3Theme.onSurfaceVariant, RIGHT);
			accT.visible = accT.active = false;
			add(accT);
			rowAccTexts.push(accT);
		}
		WeekData.setDirectoryFromWeek();

		// ===== 右侧详情面板 =====
		panelCard = new FlxSprite(panelX, panelY);
		panelCard.pixels = FrostPanel.skin(panelW, panelH, 24);
		panelCard.color = MD3Theme.surfaceContainer;
		panelCard.alpha = 0;
		add(panelCard);
		panelSprites.push(panelCard);

		// 当前歌曲大图标(贴纸徽章)
		detailIconBase = new FlxSprite(panelX + 24, panelY + 20);
		detailIconBase.pixels = MD3Rounded.createBitmap(64, 64, 18);
		detailIconBase.color = MD3Theme.primary;
		add(detailIconBase);
		panelSprites.push(detailIconBase);

		detailIconPlate = new FlxSprite(detailIconBase.x + 4, detailIconBase.y + 4);
		detailIconPlate.pixels = MD3Rounded.createBitmap(56, 56, 14);
		detailIconPlate.color = pastelColor(songs[curSelected].color);
		add(detailIconPlate);
		panelSprites.push(detailIconPlate);

		detailIcon = new FlxSprite();
		applyIconGraphic(detailIcon, songs[curSelected].songCharacter, 58, songs[curSelected].folder);
		detailIcon.x = detailIconBase.x + (detailIconBase.width - detailIcon.width) / 2;
		detailIcon.y = detailIconBase.y + (detailIconBase.height - detailIcon.height) / 2;
		add(detailIcon);
		panelSprites.push(detailIcon);

		detailIconLabel = new FlxText(panelX + 96, panelY + 22, panelW - 120, '正在选中', 11);
		detailIconLabel.setFormat(Paths.font('zhongwen.ttf'), 11, MD3Theme.onSurfaceVariant, LEFT);
		add(detailIconLabel);
		panelExtras.push(detailIconLabel);

		songNameText = new FlxText(panelX + 96, panelY + 40, panelW - 120, songs[curSelected].songName, 28);
		songNameText.setFormat(Paths.font('zhongwen.ttf'), 28, MD3Theme.onSurface, LEFT);
		add(songNameText);

		charNameText = new FlxText(panelX + 98, panelY + 80, panelW - 122, '', 12);
		charNameText.setFormat(Paths.font('zhongwen.ttf'), 12, MD3Theme.onSurfaceVariant, LEFT);
		add(charNameText);

		panelDivider = new FlxSprite(panelX + 26, panelY + 112).makeGraphic(Std.int(panelW - 52), 1, MD3Theme.outline);
		panelDivider.alpha = 0.32;
		add(panelDivider);

		var diffLabel:FlxText = new FlxText(panelX + 24, panelY + 124, panelW - 48, '难度', MD3Theme.TYPE_LABEL);
		diffLabel.setFormat(Paths.font('zhongwen.ttf'), MD3Theme.TYPE_LABEL, MD3Theme.onSurfaceVariant, LEFT);
		add(diffLabel);
		panelExtras.push(diffLabel);

		// 难度分段控件: 一条胶囊底 + 左右箭头 + 中间难度名
		diffChip = new FlxSprite(panelX + 40, panelY + 146);
		diffChip.pixels = FrostPanel.skin(panelW - 80, 52, 18);
		diffChip.color = MD3Theme.surfaceContainerHigh;
		add(diffChip);
		panelSprites.push(diffChip);

		// 箭头用透明热区(有尺寸可点, 不画东西), 视觉由文本箭头承担
		diffLBtn = new FlxSprite(panelX + 40, panelY + 146).makeGraphic(52, 52, 0x00000000);
		add(diffLBtn);
		diffRBtn = new FlxSprite(panelX + panelW - 92, panelY + 146).makeGraphic(52, 52, 0x00000000);
		add(diffRBtn);

		var diffLText:FlxText = new FlxText(panelX + 40, panelY + 162, 52, '<', 20);
		diffLText.setFormat(Paths.font('zhongwen.ttf'), 20, MD3Theme.onSurfaceVariant, CENTER);
		add(diffLText);
		panelExtras.push(diffLText);
		var diffRText:FlxText = new FlxText(panelX + panelW - 92, panelY + 162, 52, '>', 20);
		diffRText.setFormat(Paths.font('zhongwen.ttf'), 20, MD3Theme.onSurfaceVariant, CENTER);
		add(diffRText);
		panelExtras.push(diffRText);

		diffNameText = new FlxText(panelX + 96, panelY + 162, panelW - 192, '', 20);
		diffNameText.setFormat(Paths.font('zhongwen.ttf'), 20, MD3Theme.onSurface, CENTER);
		add(diffNameText);

		// 两块统计卡: 最佳成绩 / 准确率
		var statW:Float = (panelW - 32 - 12) / 2;
		var statBestX:Float = panelX + 16;
		var statAccX:Float = panelX + 16 + statW + 12;

		statBestCard = new FlxSprite(statBestX, panelY + 210);
		statBestCard.pixels = FrostPanel.skin(statW, 98, 16);
		statBestCard.color = MD3Theme.surfaceContainerHigh;
		add(statBestCard);
		panelSprites.push(statBestCard);

		var bestLabel:FlxText = new FlxText(statBestX, panelY + 222, statW, '最佳成绩', MD3Theme.TYPE_LABEL);
		bestLabel.setFormat(Paths.font('zhongwen.ttf'), MD3Theme.TYPE_LABEL, MD3Theme.onSurfaceVariant, CENTER);
		add(bestLabel);
		panelExtras.push(bestLabel);

		bestValueText = new FlxText(statBestX, panelY + 244, statW, '0', 30);
		bestValueText.setFormat(Paths.font('zhongwen.ttf'), 30, MD3Theme.onSurface, CENTER);
		add(bestValueText);

		statAccCard = new FlxSprite(statAccX, panelY + 210);
		statAccCard.pixels = FrostPanel.skin(statW, 98, 16);
		statAccCard.color = MD3Theme.surfaceContainerHigh;
		add(statAccCard);
		panelSprites.push(statAccCard);

		var accLabel:FlxText = new FlxText(statAccX, panelY + 222, statW, '准确率', MD3Theme.TYPE_LABEL);
		accLabel.setFormat(Paths.font('zhongwen.ttf'), MD3Theme.TYPE_LABEL, MD3Theme.onSurfaceVariant, CENTER);
		add(accLabel);
		panelExtras.push(accLabel);

		ratingText = new FlxText(statAccX, panelY + 250, statW, '0.00%', 24);
		ratingText.setFormat(Paths.font('zhongwen.ttf'), 24, MD3Theme.onSurface, CENTER);
		add(ratingText);

		// 试听 / 清分
		listenBtn = new FlxSprite(panelX + 16, panelY + 326);
		listenBtn.pixels = FrostPanel.skin(statW, 48, 14);
		listenBtn.color = MD3Theme.surfaceContainerHigh;
		add(listenBtn);
		panelSprites.push(listenBtn);

		listenText = new FlxText(0, 0, 0, '试听', 18);
		listenText.setFormat(Paths.font('zhongwen.ttf'), 18, MD3Theme.onSurface, CENTER);
		listenText.setPosition(listenBtn.x + (listenBtn.width - listenText.width) / 2, listenBtn.y + 14);
		add(listenText);
		panelExtras.push(listenText);

		resetBtn = new FlxSprite(statAccX, panelY + 326);
		resetBtn.pixels = FrostPanel.skin(statW, 48, 14);
		resetBtn.color = MD3Theme.surfaceContainerHigh;
		add(resetBtn);
		panelSprites.push(resetBtn);

		var resetText:FlxText = new FlxText(0, 0, 0, '清分数', 18);
		resetText.setFormat(Paths.font('zhongwen.ttf'), 18, MD3Theme.onSurface, CENTER);
		resetText.setPosition(resetBtn.x + (resetBtn.width - resetText.width) / 2, resetBtn.y + 14);
		add(resetText);
		panelExtras.push(resetText);

		// 底部操作提示
		var playHint:FlxText = new FlxText(panelX + 16, panelY + 462, panelW - 32, '空格 试听　·　回车 开始　·　ESC 返回', 12);
		playHint.setFormat(Paths.font('zhongwen.ttf'), 14, MD3Theme.onSurfaceVariant, CENTER);
		playHint.alpha = 0.9;
		add(playHint);
		panelExtras.push(playHint);

		// ▶ 开始大按钮
		playBtn = new FlxSprite(panelX + 16, panelY + 492);
		playBtn.pixels = MD3Rounded.createBitmap(Std.int(panelW - 32), 64, 18);
		playBtn.color = MD3Theme.primary;
		add(playBtn);
		panelSprites.push(playBtn);

		var playText:FlxText = new FlxText(0, 0, 0, '开始', 24);
		playText.setFormat(Paths.font('zhongwen.ttf'), 24, MD3Theme.onPrimary, CENTER);
		playText.setPosition(playBtn.x + (playBtn.width - playText.width) / 2, playBtn.y + 18);
		add(playText);
		panelExtras.push(playText);

		// 缺文件提示(保留)
		missingTextBG = new FlxSprite().makeGraphic(FlxG.width, FlxG.height, FlxColor.BLACK);
		missingTextBG.alpha = 0.6;
		missingTextBG.visible = false;
		add(missingTextBG);

		missingText = new FlxText(50, 0, FlxG.width - 100, '', 24);
		missingText.setFormat(Paths.font('zhongwen.ttf'), 24, FlxColor.WHITE, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		missingText.scrollFactor.set();
		missingText.visible = false;
		add(missingText);

		// ⚙ 玩法调整(左下角按钮: 流速/回血量/Botplay/练习模式等)
		changersBtn = new FlxSprite(36, FlxG.height - 70);
		changersBtn.pixels = FrostPanel.skin(190, 48, 14);
		changersBtn.color = MD3Theme.surfaceContainerHigh;
		add(changersBtn);
		changersIcon = new FlxSprite(changersBtn.x + 12, changersBtn.y + 10);
		changersIcon.pixels = MD3Rounded.createIconSliders(28, 3);
		changersIcon.color = MD3Theme.onSurface;
		add(changersIcon);
		changersText = new FlxText(changersBtn.x + 48, changersBtn.y + 15, 0, '玩法调整', 16);
		changersText.setFormat(Paths.font('zhongwen.ttf'), 16, MD3Theme.onSurface);
		add(changersText);

		player = new MusicPlayer(this);
		add(player);

		if(curSelected >= songs.length) curSelected = 0;
		bg.color = songs[curSelected].color;
		intendedColor = bg.color;
		lerpSelected = curSelected;

		curDifficulty = Math.round(Math.max(0, Difficulty.defaultList.indexOf(lastDifficultyName)));

		refreshDetail();
		refreshRowScores();
		changeSelection(0, false);
		updateCards(0);
		super.create();
	}

	override function closeSubState() {
		changeSelection(0, false);
		persistentUpdate = true;
		refreshRowScores();
		super.closeSubState();
	}

	public function addSong(songName:String, weekNum:Int, songCharacter:String, color:Int)
	{
		songs.push(new SongMetadata(songName, weekNum, songCharacter, color));
	}

	function weekIsLocked(name:String):Bool {
		var leWeek:WeekData = WeekData.weeksLoaded.get(name);
		if (leWeek == null) return true;
		return (!leWeek.startUnlocked && leWeek.weekBefore != null && leWeek.weekBefore.length > 0 && (!StoryMenuState.weekCompleted.exists(leWeek.weekBefore) || !StoryMenuState.weekCompleted.get(leWeek.weekBefore)));
	}

	// ===== 触控按钮(mobile) =====
	#if mobile
	function handlePanelTouch():Void
	{
		if (missingTextBG.visible) return;
		for (touch in FlxG.touches.list)
		{
			if (!touch.justPressed) continue;
			if (hitBtn(touch, diffLBtn) && !player.playingMusic) { changeDiff(-1); _updateSongLastDifficulty(); }
			else if (hitBtn(touch, diffRBtn) && !player.playingMusic) { changeDiff(1); _updateSongLastDifficulty(); }
			else if (hitBtn(touch, listenBtn)) toggleListen();
			else if (hitBtn(touch, resetBtn) && !player.playingMusic) openResetScore();
			else if (hitBtn(touch, playBtn) && !player.playingMusic) startSong();
			else if (hitBtn(touch, changersBtn) && !player.playingMusic) openChangers();
		}
	}

	function hitBtn(touch:FlxTouch, btn:FlxSprite):Bool
	{
		if (btn == null || !btn.visible) return false;
		return touch.x >= btn.x - 8 && touch.x <= btn.x + btn.width + 8
			&& touch.y >= btn.y - 8 && touch.y <= btn.y + btn.height + 8;
	}

	#end

	/** Freeplay MusicPlayer 倍速按钮命中: 触屏和桌面指针共用。 */
	public function isRateButtonPressed(button:FlxSprite):Bool
	{
		if (button == null || player == null || !player.playingMusic || !button.visible) return false;
		#if mobile
		for (touch in FlxG.touches.list)
			if (touch.justPressed && hitBtn(touch, button)) return true;
		#else
		if (FlxG.mouse.justPressed && FlxG.mouse.x >= button.x - 8 && FlxG.mouse.x <= button.x + button.width + 8
			&& FlxG.mouse.y >= button.y - 8 && FlxG.mouse.y <= button.y + button.height + 8) return true;
		#end
		return false;
	}

	#if mobile
	function previewRateButtonTouched():Bool
	{
		return player != null && player.playingMusic
			&& (isRateButtonPressed(player.slowerButton) || isRateButtonPressed(player.fasterButton));
	}
	#end

	// ===== 原版逻辑: 触发函数化(供键盘与触控共用) =====

	function openChangers():Void
	{
		persistentUpdate = false;
		openSubState(new GameplayChangersSubstate());
	}

	function toggleListen():Void
	{
		if(instPlaying != curSelected && !player.playingMusic)
		{
			destroyFreeplayVocals();
			FlxG.sound.music.volume = 0;

			Mods.currentModDirectory = songs[curSelected].folder;
			var poop:String = Highscore.formatSong(songs[curSelected].songName.toLowerCase(), curDifficulty);
			PlayState.SONG = Song.loadFromJson(poop, songs[curSelected].songName.toLowerCase());
			if (PlayState.SONG.needsVoices)
			{
				vocals = new FlxSound().loadEmbedded(Paths.voices(PlayState.SONG.song));
				FlxG.sound.list.add(vocals);
				vocals.persist = true;
				vocals.looped = true;
			}
			else if (vocals != null)
			{
				vocals.stop();
				vocals.destroy();
				vocals = null;
			}

			FlxG.sound.playMusic(Paths.inst(PlayState.SONG.song), 0.8);
			if(vocals != null) //Sync vocals to Inst
			{
				vocals.play();
				vocals.volume = 0.8;
			}
			instPlaying = curSelected;

			player.playingMusic = true;
			player.curTime = 0;
			player.switchPlayMusic();
		}
		else if (instPlaying == curSelected && player.playingMusic)
		{
			player.pauseOrResume(player.paused);
		}
	}

	function startSong():Void
	{
		if (player.playingMusic) return;
		persistentUpdate = false;
		var songLowercase:String = Paths.formatToSongPath(songs[curSelected].songName);
		var poop:String = Highscore.formatSong(songLowercase, curDifficulty);
		try
		{
			backend.PerfProbe.loadMarkReset();
			PlayState.SONG = Song.loadFromJson(poop, songLowercase);
			backend.PerfProbe.loadMark('谱面JSON解析完(选曲点歌)');
			PlayState.isStoryMode = false;
			PlayState.storyDifficulty = curDifficulty;

			if(colorTween != null) {
				colorTween.cancel();
			}
		}
		catch(e:Dynamic)
		{
			var errorStr:String = e.toString();
			if(errorStr.startsWith('[file_contents,assets/data/')) errorStr = 'Missing file: ' + errorStr.substring(34, errorStr.length-1); //Missing chart
			missingText.text = 'ERROR WHILE LOADING CHART:\n$errorStr';
			missingText.screenCenter(Y);
			missingText.visible = true;
			missingTextBG.visible = true;
			FlxG.sound.play(Paths.sound('cancelMenu'));

			updateCards(0);
			super.update(0);
			return;
		}
		LoadingState.loadAndSwitchState(new PlayState());

		FlxG.sound.music.volume = 0;

		destroyFreeplayVocals();
		#if (MODS_ALLOWED && DISCORD_ALLOWED)
		DiscordClient.loadModRPC();
		#end
	}

	function openResetScore():Void
	{
		persistentUpdate = false;
		openSubState(new ResetScoreSubState(songs[curSelected].songName, curDifficulty, songs[curSelected].songCharacter));
		FlxG.sound.play(Paths.sound('scrollMenu'));
	}

	function doBack():Void
	{
		if (player.playingMusic)
		{
			// 试听中: 停止试听, 恢复菜单音乐(留在本页)
			FlxG.sound.music.stop();
			destroyFreeplayVocals();
			FlxG.sound.music.volume = 0;
			instPlaying = -1;

			player.playingMusic = false;
			player.switchPlayMusic();

			FlxG.sound.playMusic(Paths.music('freakyMenu'), 0);
			FlxTween.tween(FlxG.sound.music, {volume: 1}, 1);
		}
		else
		{
			persistentUpdate = false;
			if(colorTween != null) {
				colorTween.cancel();
			}
			FlxG.sound.play(Paths.sound('cancelMenu'));
			MusicBeatState.switchState(new MainMenuState());
		}
	}

	public static function destroyFreeplayVocals() {
		if(vocals != null) {
			vocals.stop();
			vocals.destroy();
		}
		vocals = null;
	}

	function changeDiff(change:Int = 0)
	{
		if (player.playingMusic)
			return;

		if (Difficulty.list == null || Difficulty.list.length == 0) Difficulty.resetList();

		curDifficulty += change;

		if (curDifficulty < 0)
			curDifficulty = Difficulty.list.length-1;
		if (curDifficulty >= Difficulty.list.length)
			curDifficulty = 0;

		#if !switch
		intendedScore = Highscore.getScore(songs[curSelected].songName, curDifficulty);
		intendedRating = Highscore.getRating(songs[curSelected].songName, curDifficulty);
		#end

		var diffName:String = Difficulty.getString(curDifficulty);
		if (diffName == null) diffName = Difficulty.getDefault();
		lastDifficultyName = diffName;
		diffNameText.text = diffName.toUpperCase();

		refreshDetail();
		refreshRowScores();
		detK = 0.6;
		missingText.visible = false;
		missingTextBG.visible = false;
	}

	// ===== 选择(原版逻辑, 视觉部分换新UI) =====

	function changeSelection(change:Int = 0, playSound:Bool = true)
	{
		if (player.playingMusic)
			return;

		_updateSongLastDifficulty();
		if(playSound) FlxG.sound.play(Paths.sound('scrollMenu'), 0.4);

		var lastList:Array<String> = Difficulty.list;
		curSelected += change;

		if (curSelected < 0)
			curSelected = songs.length - 1;
		if (curSelected >= songs.length)
			curSelected = 0;

		var newColor:Int = songs[curSelected].color;
		if(newColor != intendedColor) {
			if(colorTween != null) {
				colorTween.cancel();
			}
			intendedColor = newColor;
			colorTween = FlxTween.color(bg, 1, bg.color, intendedColor, {
				onComplete: function(twn:FlxTween) {
					colorTween = null;
				}
			});
		}

		refreshListVisuals();
		detK = 0.45;		// 详情内容重新淡入
		accentPulse = 1;

		Mods.currentModDirectory = songs[curSelected].folder;
		PlayState.storyWeek = songs[curSelected].week;
		Difficulty.loadFromWeek();

		// 选歌预载: 后台线程预解码本曲音频, 点歌时 Paths.inst/voices 直接命中
		backend.AudioPreload.preload(songs[curSelected].songName);

		var savedDiff:String = songs[curSelected].lastDifficulty;
		var lastDiff:Int = Difficulty.list.indexOf(lastDifficultyName);
		if(savedDiff != null && !lastList.contains(savedDiff) && Difficulty.list.contains(savedDiff))
			curDifficulty = Math.round(Math.max(0, Difficulty.list.indexOf(savedDiff)));
		else if(lastDiff > -1)
			curDifficulty = lastDiff;
		else if(Difficulty.list.contains(Difficulty.getDefault()))
			curDifficulty = Math.round(Math.max(0, Difficulty.defaultList.indexOf(Difficulty.getDefault())));
		else
			curDifficulty = 0;

		changeDiff();
		_updateSongLastDifficulty();
	}

	function refreshListVisuals():Void
	{
		// 卡片颜色/透明度在 updateCards 里逐帧缓动(选中要滑过去, 直接切会很跳)
		for (i in 0...cards.length)
		{
			var sel:Bool = (i == curSelected);
			nameTexts[i].color = sel ? MD3Theme.onSurface : MD3Theme.onSurfaceVariant;
			rowAccTexts[i].color = sel ? MD3Theme.primary : MD3Theme.onSurfaceVariant;
		}
	}

	inline private function _updateSongLastDifficulty()
	{
		songs[curSelected].lastDifficulty = Difficulty.getString(curDifficulty);
	}

	public function setDetailPanelVisible(v:Bool):Void
	{
		panelCard.visible = v;
		panelDivider.visible = v;
		songNameText.visible = v;
		charNameText.visible = v;
		diffLBtn.visible = v;
		diffRBtn.visible = v;
		diffNameText.visible = v;
		bestValueText.visible = v;
		ratingText.visible = v;
		for (sp in panelSprites)
			if (sp != null) sp.visible = v;
		for (t in panelExtras)
			if (t != null) t.visible = v;
	}

	/** 把歌曲主题色调成浅色贴纸内板。 */
	static function pastelColor(color:Int, whiteRatio:Float = 0.86):Int
	{
		var r:Int = (color >> 16) & 0xFF;
		var g:Int = (color >> 8) & 0xFF;
		var b:Int = color & 0xFF;
		var w:Float = 1 - whiteRatio;
		return FlxColor.fromRGB(Std.int(255 * whiteRatio + r * w), Std.int(255 * whiteRatio + g * w), Std.int(255 * whiteRatio + b * w));
	}

	function songSubtitle(song:SongMetadata):String
	{
		var weekNum:Int = song.week + 1;
		if (song.weekName != null && song.weekName.length > 0)
			return 'Week ' + weekNum + ' · ' + song.weekName;
		return 'Week ' + weekNum + ' · ' + song.songCharacter;
	}

	/** 按 HealthIcon 同一套路径规则取角色图标，只显示第一帧，不播放动画。 */
	function applyIconGraphic(spr:FlxSprite, char:String, artSize:Float, ?modFolder:String = null):Void
	{
		if (char == null || char.length < 1) char = 'face';
		// 图标必须从歌曲所属 mod 加载: Freeplay 建列表时当前 mod 目录已被 loadTopMod 重置成第一个启用 mod,
		// 直接查会找不到其它 mod 的图标而全部回退成默认笑脸。
		var prevMod:String = Mods.currentModDirectory;
		if (modFolder != null && modFolder.length > 0) Mods.currentModDirectory = modFolder;
		var name:String = 'icons/' + char;
		if (!Paths.fileExists('images/' + name + '.png', IMAGE)) name = 'icons/icon-' + char;
		if (!Paths.fileExists('images/' + name + '.png', IMAGE)) name = 'icons/icon-face';
		var graphic = Paths.image(name, null, true);
		Mods.currentModDirectory = prevMod;
		var fw2:Float = graphic.width / 2;
		var fw3:Float = graphic.width / 3;
		var gh:Float = graphic.height;
		var frameW:Float = fw2;
		if (Math.abs(fw2 - gh) > gh * 0.20 && Math.abs(fw3 - gh) <= gh * 0.10) frameW = fw3;
		spr.loadGraphic(graphic, true, Std.int(frameW), Math.floor(gh));
		spr.antialiasing = char.endsWith('-pixel') ? false : ClientPrefs.data.antialiasing;
		spr.setGraphicSize(Std.int(artSize), Std.int(artSize));
		spr.updateHitbox();
	}

	function refreshDetail():Void
	{
		var song:SongMetadata = songs[curSelected];
		songNameText.scale.set(1, 1);
		songNameText.text = song.songName;
		songNameText.scale.set(Math.min(1, 268 / Math.max(1, songNameText.width)), 1);
		charNameText.scale.set(1, 1);
		charNameText.text = songSubtitle(song);
		charNameText.scale.set(Math.min(1, 268 / Math.max(1, charNameText.width)), 1);
		if (detailIcon != null)
		{
			applyIconGraphic(detailIcon, song.songCharacter, 58, song.folder);
			detailIcon.x = detailIconBase.x + (detailIconBase.width - detailIcon.width) / 2;
			detailIcon.y = detailIconBase.y + (detailIconBase.height - detailIcon.height) / 2;
			detailIconPlate.color = pastelColor(song.color);
		}
	}

	function refreshRowScores():Void
	{
		for (i in 0...songs.length)
		{
			bestTexts[i].text = Std.string(Highscore.getScore(songs[i].songName, curDifficulty));
			var acc:Float = CoolUtil.floorDecimal(Highscore.getRating(songs[i].songName, curDifficulty) * 100, 2);
			var accStr:String = Std.string(acc);
			if (accStr.indexOf('.') < 0) accStr += '.00';
			else if (accStr.length - accStr.indexOf('.') < 3) accStr += '0';
			rowAccTexts[i].text = 'ACC ' + accStr + '%';
		}
	}

	// ===== 滚动窗口(原 updateTexts 的卡片版) =====

	public function updateCards(elapsed:Float = 0.0)
	{
		lerpSelected = FlxMath.lerp(curSelected, lerpSelected, Math.exp(-elapsed * 9.6));
		for (i in _lastVisibles)
			setRowVisible(i, false);
		_lastVisibles = [];

		var minIdx:Int = Math.round(Math.max(0, Math.min(songs.length, lerpSelected - _drawDistance)));
		var maxIdx:Int = Math.round(Math.max(0, Math.min(songs.length, lerpSelected + _drawDistance)));
		for (i in minIdx...maxIdx)
		{
			var cy:Float = listY + (i - lerpSelected) * (rowH + rowGap);
			// 列表可视区裁剪: 滚出上下边界的行直接隐藏, 不会盖住标题和左下按钮
			// 完整落在可视区内才显示, 半截的卡片会压到标题或左下按钮
			var inView:Bool = (cy >= listTop && cy + rowH <= listBottom);
			setRowVisible(i, inView);
			if (!inView)
			{
				_lastVisibles.push(i);
				continue;
			}
			cards[i].y = cy;
			if (rowOutlines[i] != null) rowOutlines[i].y = cy - 2;
			nameTexts[i].y = cy + 7;
			rowSubTexts[i].y = cy + 31;
			bestTexts[i].y = cy + 9;
			rowAccTexts[i].y = cy + 30;
			if (rowBar[i] != null) rowBar[i].y = cy + (rowH - 28) / 2;
			if (rowIconBases[i] != null)
			{
				rowIconBases[i].y = cy + 6;
				rowIconPlates[i].y = cy + 9;
				rowIconSprites[i].y = rowIconBases[i].y + (46 - rowIconSprites[i].height) / 2;
			}
			_lastVisibles.push(i);

			// 出现动画
			if (rowDelay[i] > 0) rowDelay[i] -= elapsed;
			else if (rowK[i] < 1)
			{
				rowK[i] += (1 - rowK[i]) * (1 - Math.exp(-elapsed * 12));
				if (rowK[i] > 0.99) rowK[i] = 1;
			}

			var k:Float = rowK[i];
			var sel:Bool = (i == curSelected);
			cards[i].alpha = (sel ? 1.0 : FrostPanel.cardAlpha(0.85)) * k;
			// 选中卡片颜色平滑过渡(不是硬切), 滚动时看着更顺
			var targetCol:Int = sel ? MD3Theme.primaryContainer : MD3Theme.surfaceContainer;
			cards[i].color = FlxColor.interpolate(cards[i].color, targetCol, 1 - Math.exp(-elapsed * 14));
			nameTexts[i].alpha = (sel ? 1 : 0.8) * k;
			rowSubTexts[i].alpha = (sel ? 0.9 : 0.75) * k;
			bestTexts[i].alpha = (sel ? 0.9 : 0.58) * k;
			rowAccTexts[i].alpha = (sel ? 1 : 0.65) * k;
			if (rowBar[i] != null) rowBar[i].alpha = (sel ? 1 : 0.45) * k;
			if (rowIconBases[i] != null)
			{
				var iconCol:Int = sel ? MD3Theme.primary : songs[i].color;
				rowIconBases[i].color = FlxColor.interpolate(rowIconBases[i].color, iconCol, 1 - Math.exp(-elapsed * 14));
				rowIconBases[i].alpha = k;
				rowIconPlates[i].alpha = k;
				rowIconSprites[i].alpha = k;
			}
			if (rowOutlines[i] != null) rowOutlines[i].alpha = sel ? k : 0;
		}
	}

	function setRowVisible(i:Int, v:Bool):Void
	{
		if (v && !cards[i].visible && !rowSeen[i])
		{
			// 第一次出现: 从透明淡入, 离选中行越远出现得越晚(错峰)
			rowSeen[i] = true;
			rowK[i] = 0;
			rowDelay[i] = Math.abs(i - curSelected) * 0.025;
		}
		cards[i].visible = cards[i].active = v;
		if (rowOutlines[i] != null) rowOutlines[i].visible = rowOutlines[i].active = v;
		nameTexts[i].visible = nameTexts[i].active = v;
		rowSubTexts[i].visible = rowSubTexts[i].active = v;
		bestTexts[i].visible = bestTexts[i].active = v;
		rowAccTexts[i].visible = rowAccTexts[i].active = v;
		if (rowBar[i] != null)
		{
			rowBar[i].visible = v;
			rowBar[i].active = v;
		}
		if (rowIconBases[i] != null)
		{
			rowIconBases[i].visible = rowIconBases[i].active = v;
			rowIconPlates[i].visible = rowIconPlates[i].active = v;
			rowIconSprites[i].visible = rowIconSprites[i].active = v;
		}
	}

	override function update(elapsed:Float)
	{
		if (FlxG.sound.music.volume < 0.7)
		{
			FlxG.sound.music.volume += 0.5 * FlxG.elapsed;
		}

		// ===== 面板入场 / 详情刷新淡入 =====
		if (panelK < 1)
		{
			panelK += (1 - panelK) * (1 - Math.exp(-elapsed * 9));
			if (panelK > 0.995) panelK = 1;
			for (sp in panelSprites)
				if (sp != null && sp != panelCard) sp.alpha = panelK;
			panelCard.alpha = FrostPanel.cardAlpha(0.9) * panelK;
			panelDivider.alpha = 0.32 * panelK;
		}
		if (detK < 1)
		{
			detK += (1 - detK) * (1 - Math.exp(-elapsed * 14));
			if (detK > 0.995) detK = 1;
		}
		// 只让"会变的内容"跟着换歌淡入; 按钮/提示文字不跟着闪, 免得点一下就抖
		var swapA:Float = panelK * detK;
		songNameText.alpha = swapA;
		charNameText.alpha = swapA;
		bestValueText.alpha = swapA;
		ratingText.alpha = swapA;
		diffNameText.alpha = swapA;
		if (detailIconBase != null)
		{
			detailIconBase.alpha = swapA;
			detailIconPlate.alpha = swapA;
			detailIcon.alpha = swapA;
		}
		for (t in panelExtras)
			if (t != null) t.alpha = panelK;

		// 选中位置标记: 换歌时轻轻弹一下
		if (accentPulse > 0)
		{
			accentPulse -= elapsed * 3.5;
			if (accentPulse < 0) accentPulse = 0;
			var sc:Float = 1 + 0.45 * accentPulse;
			listAccent.scale.set(sc, sc);
		}

		lerpScore = Math.floor(FlxMath.lerp(intendedScore, lerpScore, Math.exp(-elapsed * 24)));
		lerpRating = FlxMath.lerp(intendedRating, lerpRating, Math.exp(-elapsed * 12));

		if (Math.abs(lerpScore - intendedScore) <= 10)
			lerpScore = intendedScore;
		if (Math.abs(lerpRating - intendedRating) <= 0.01)
			lerpRating = intendedRating;

		// 试听按钮动态标签: 未播=试听, 播放中=暂停, 已暂停=继续
		var listenLabel:String = (instPlaying == curSelected && player.playingMusic) ? (player.paused ? '继续试听' : '暂停') : '试听';
		if (listenText.text != listenLabel)
		{
			listenText.text = listenLabel;
			listenText.x = listenBtn.x + (listenBtn.width - listenText.width) / 2;
		}

		if (!player.playingMusic)
		{
			// A6: 只在数值真的变化时重建字符串/写 .text —— lerp 结束后这里原是每帧全量重算
			if (lastRenderedScore != lerpScore)
			{
				lastRenderedScore = lerpScore;
				bestValueText.text = '' + lerpScore;
			}
			if (lastRenderedRating != lerpRating)
			{
				lastRenderedRating = lerpRating;
				var ratingSplit:Array<String> = Std.string(CoolUtil.floorDecimal(lerpRating * 100, 2)).split('.');
				if(ratingSplit.length < 2) { //No decimals, add an empty space
					ratingSplit.push('');
				}

				while(ratingSplit[1].length < 2) { //Less than 2 decimals in it, add decimals then
					ratingSplit[1] += '0';
				}
				ratingText.text = ratingSplit.join('.') + '%';
			}

			if(songs.length > 1)
			{
				if(FlxG.keys.justPressed.HOME)
				{
					curSelected = 0;
					changeSelection();
					holdTime = 0;
				}
				else if(FlxG.keys.justPressed.END)
				{
					curSelected = songs.length - 1;
					changeSelection();
					holdTime = 0;
				}
				if (controls.UI_UP_P)
				{
					changeSelection(-1);
					holdTime = 0;
				}
				if (controls.UI_DOWN_P)
				{
					changeSelection(1);
					holdTime = 0;
				}

				if(controls.UI_DOWN || controls.UI_UP)
				{
					var checkLastHold:Int = Math.floor((holdTime - 0.5) * 10);
					holdTime += elapsed;
					var checkNewHold:Int = Math.floor((holdTime - 0.5) * 10);

					if(holdTime > 0.5 && checkNewHold - checkLastHold > 0)
						changeSelection((checkNewHold - checkLastHold) * (controls.UI_UP ? -1 : 1));
				}

				#if mobile
				if(FlxG.mouse.wheel != 0)
				{
					FlxG.sound.play(Paths.sound('scrollMenu'), 0.2);
					changeSelection(-FlxG.mouse.wheel, false);
				}
				#end
			}

			if (controls.UI_LEFT_P)
			{
				changeDiff(-1);
				_updateSongLastDifficulty();
			}
			else if (controls.UI_RIGHT_P)
			{
				changeDiff(1);
				_updateSongLastDifficulty();
			}
		}

		if (controls.BACK)
			doBack();

		if(FlxG.keys.justPressed.CONTROL && !player.playingMusic)
			openChangers();
		else if(FlxG.keys.justPressed.SPACE)
			toggleListen();
		else if (controls.ACCEPT && !player.playingMusic)
			startSong();
		else if(controls.RESET && !player.playingMusic)
			openResetScore();

		#if mobile
		for (touch in FlxG.touches.list)
		{
			if (touch.justPressed
				&& touch.x >= backBtn.x - 8 && touch.x <= backBtn.x + backBtn.width + 8
				&& touch.y >= backBtn.y - 8 && touch.y <= backBtn.y + backBtn.height + 8)
				doBack();
		}
		handlePanelTouch();
		// 屏幕触控选歌: 试听播放器打开时列表不响应，避免点播放器按钮/空白处误切歌
		if (!player.playingMusic && !previewRateButtonTouched())
			TouchMenuUtil.update(cards, curSelected, function(i:Int) changeSelection(i, false), function(i:Int) changeSelection(i - curSelected, false), startSong);
		#else
		handleMouseMenu();
		#end

		updateCards(elapsed);
		super.update(elapsed);
	}

	#if !mobile
	function handleMouseMenu():Void
	{
		backend.PcMouseMenu.ensureMouseActive();
		FlxG.mouse.visible = true;
		if (missingTextBG != null && missingTextBG.visible) return;
		if (player != null && player.playingMusic) return;

		if (FlxG.mouse.wheel != 0) changeSelection(-FlxG.mouse.wheel, false);

		if (FlxG.mouse.justPressed)
		{
			if (backBtn != null && backend.PcMouseMenu.overIn(backBtn)) { doBack(); return; }
			if (diffLBtn != null && backend.PcMouseMenu.overIn(diffLBtn)) { changeDiff(-1); _updateSongLastDifficulty(); return; }
			if (diffRBtn != null && backend.PcMouseMenu.overIn(diffRBtn)) { changeDiff(1); _updateSongLastDifficulty(); return; }
			if (listenBtn != null && backend.PcMouseMenu.overIn(listenBtn)) { toggleListen(); return; }
			if (resetBtn != null && backend.PcMouseMenu.overIn(resetBtn)) { openResetScore(); return; }
			if (playBtn != null && backend.PcMouseMenu.overIn(playBtn)) { startSong(); return; }
			if (changersBtn != null && backend.PcMouseMenu.overIn(changersBtn)) { openChangers(); return; }
			for (i in 0...cards.length)
			{
				var c:FlxSprite = cards[i];
				if (c == null || !c.exists || !c.visible) continue;
				if (backend.PcMouseMenu.overIn(c, 4))
				{
					if (i != curSelected) changeSelection(i - curSelected, false);
					else startSong();
					return;
				}
			}
		}
		else if (FlxG.mouse.justMoved)
		{
			for (i in 0...cards.length)
			{
				var c:FlxSprite = cards[i];
				if (c == null || !c.exists || !c.visible) continue;
				if (backend.PcMouseMenu.overIn(c, 2) && i != curSelected) { changeSelection(i - curSelected, false); return; }
			}
		}
	}
	#end

	override function destroy():Void
	{
		super.destroy();

		FlxG.autoPause = ClientPrefs.data.autoPause;
		if (!FlxG.sound.music.playing)
			FlxG.sound.playMusic(Paths.music('freakyMenu'));
	}
}

class SongMetadata
{
	public var songName:String = "";
	public var week:Int = 0;
	public var songCharacter:String = "";
	public var weekName:String = "";
	public var color:Int = -7179779;
	public var folder:String = "";
	public var lastDifficulty:String = null;

	public function new(song:String, week:Int, songCharacter:String, color:Int)
	{
		this.songName = song;
		this.week = week;
		this.songCharacter = songCharacter;
		this.color = color;
		this.folder = Mods.currentModDirectory;
		if(this.folder == null) this.folder = '';
	}
}
