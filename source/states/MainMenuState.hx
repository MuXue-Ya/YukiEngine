package states;

import flixel.addons.transition.FlxTransitionableState;
import flixel.text.FlxText;
import flixel.tweens.FlxEase;
import flixel.tweens.FlxTween;
import flixel.util.FlxTimer;
import states.editors.MasterEditorMenu;
import options.OptionsState;
import mobile.backend.utils.TouchMenuUtil;
import ui.md3.MD3Rounded;
import ui.md3.MD3Theme;
import ui.md3.FrostPanel;

/**
 * 主菜单 (MD3):
 *   左侧标题区(自绘猫耳随节拍弹跳 + 版本信息 + 支持作者小字)
 *   右侧 6 张入口卡片(自绘图标 + 中文名), 触控/虚拟按键/键盘均可操作
 * 跳转逻辑与原版完全一致。
 */
class MainMenuState extends MusicBeatState
{
	public static var psychEngineVersion:String = '0.7.3'; // This is also used for Discord RPC
	public static var curSelected:Int = 0;

	var optionShit:Array<String> = [
		'story_mode',
		'freeplay',
		#if MODS_ALLOWED 'mods', #end
		#if ACHIEVEMENTS_ALLOWED 'awards', #end
		'credits',
		'options'
	];

	var optionNames:Map<String, String> = [
		'story_mode' => '故事模式',
		'freeplay' => '自由游戏',
		'mods' => '模组管理',
		'awards' => '成就',
		'credits' => '制作组',
		'options' => '设置'
	];

	// 每行成员的平行数组(下标严格对应 optionShit)
	var cards:Array<FlxSprite> = [];
	var iconBases:Array<FlxSprite> = [];
	var icons:Array<FlxSprite> = [];
	var nameTexts:Array<FlxText> = [];
	var bars:Array<FlxSprite> = [];

	var ears:FlxSprite;
	var bow:FlxSprite;
	var titlePaw:FlxSprite;
	var donateText:FlxText;
	var editBtn:FlxSprite;
	var editIcon:FlxSprite;

	var selectedSomethin:Bool = false;

	override function create()
	{
		// 打歌退出路径的兜底清理(Freeplay->主菜单), 释放残留贴图与音频
		Paths.clearStoredMemory();
		Paths.clearUnusedMemory();
		PlayState.SONG = null;	// 静态谱面数据释放(此处的读取已有判空)

		#if MODS_ALLOWED
		Mods.pushGlobalMods();
		#end
		Mods.loadTopMod();

		#if DISCORD_ALLOWED
		// Updating Discord Rich Presence
		DiscordClient.changePresence("In the Menus", null);
		#end

		transIn = FlxTransitionableState.defaultTransIn;
		transOut = FlxTransitionableState.defaultTransOut;

		persistentUpdate = persistentDraw = true;

		// ===== 背景 + MD3 暗色罩层 =====
		var __bgG = Paths.menuBackground();
		var bg:FlxSprite = new FlxSprite(-80).loadGraphic(__bgG != null ? __bgG : Paths.image('menuBG'));	// 自定义背景(backgrounds/menu.png)优先	// 自定义背景(backgrounds/menu.png)优先
		bg.antialiasing = ClientPrefs.data.antialiasing;
		Paths.fitBackground(bg);	// 按屏幕铺满, 自定义背景尺寸不同也不会留黑边
		bg.scrollFactor.set();
		add(bg);

		var shade:FlxSprite = new FlxSprite().makeGraphic(1, 1, MD3Theme.surface);
		shade.scale.set(FlxG.width + 10, FlxG.height + 10);
		shade.updateHitbox();
		shade.screenCenter();
		shade.scrollFactor.set();
		shade.alpha = FrostPanel.shadeAlpha(0.65);
		add(shade);

		// ===== 左侧标题区 =====
		ears = new FlxSprite(64, 70);
		ears.pixels = MD3Rounded.createCatEars(150, 62);
		ears.color = MD3Theme.primary;
		add(ears);

		bow = new FlxSprite(214, 76);
		bow.pixels = MD3Rounded.createBowIcon(42);
		bow.color = MD3Theme.secondary;
		add(bow);

		var titleText:FlxText = new FlxText(48, 140, 0, 'YukiEngine', 52);
		titleText.setFormat(Paths.font('zhongwen.ttf'), 52, MD3Theme.onSurface);
		add(titleText);

		titlePaw = new FlxSprite(350, 154);
		titlePaw.pixels = MD3Rounded.createPawIcon(28);
		titlePaw.color = MD3Theme.primary;
		add(titlePaw);

		var subText:FlxText = new FlxText(48, 208, 0, backend.YukiVersion.DISPLAY + '  |  Psych Engine ' + psychEngineVersion, 16);
		subText.setFormat(Paths.font('zhongwen.ttf'), 16, MD3Theme.onSurfaceVariant);
		add(subText);

		var fnfVer:FlxText = new FlxText(48, FlxG.height - 30, 0, "Friday Night Funkin' v0.2.8", 14);
		fnfVer.setFormat(Paths.font('zhongwen.ttf'), 14, MD3Theme.onSurfaceVariant);
		fnfVer.scrollFactor.set();
		add(fnfVer);

		// 捐赠(决策点3A): 左下角小字按钮, 不占主列表
		donateText = new FlxText(48, FlxG.height - 58, 0, '支持作者', 16);
		donateText.setFormat(Paths.font('zhongwen.ttf'), 16, MD3Theme.primary);
		donateText.scrollFactor.set();
		add(donateText);

		// 右上角自绘编辑器按钮(替代原虚拟按键C的入口)
		editBtn = new FlxSprite(FlxG.width - 36 - 44, 18);
		editBtn.pixels = MD3Rounded.createBitmap(44, 44, 22);
		editBtn.color = MD3Theme.surfaceContainerHigh;
		add(editBtn);
		editIcon = new FlxSprite(editBtn.x + 8, editBtn.y + 8);
		editIcon.pixels = MD3Rounded.createIconMod(28, 3);
		editIcon.color = MD3Theme.onSurface;
		add(editIcon);

		// ===== 右侧入口卡片列表 =====
		var listX:Float = 460;
		var cardH:Float = 64;
		var gap:Float = 14;
		var cardW:Float = FlxG.width - listX - 36;
		var listH:Float = optionShit.length * cardH + (optionShit.length - 1) * gap;
		var listY:Float = (FlxG.height - listH) / 2;

		for (i in 0...optionShit.length)
		{
			var cy:Float = listY + i * (cardH + gap);

			var card:FlxSprite = new FlxSprite(listX, cy);
			card.pixels = FrostPanel.skin(cardW, cardH, 22);
			card.color = MD3Theme.surfaceContainer;
			card.alpha = FrostPanel.cardAlpha(0.85);
			add(card);
			cards.push(card);

			var iconBase:FlxSprite = new FlxSprite(listX + 10, cy + 10);
			iconBase.pixels = FrostPanel.skin(44, 44, 14);
			iconBase.color = MD3Theme.primaryContainer;
			add(iconBase);
			iconBases.push(iconBase);

			var icon:FlxSprite = new FlxSprite(listX + 18, cy + 18);
			icon.pixels = MD3Rounded.createMenuIcon(optionShit[i], 28, 3);
			icon.color = MD3Theme.onPrimaryContainer;
			add(icon);
			icons.push(icon);

			var nameStr:String = optionNames.get(optionShit[i]);
			if (nameStr == null) nameStr = optionShit[i];
			var nameT:FlxText = new FlxText(listX + 70, cy + (cardH - 26) / 2, 0, nameStr, 22);
			nameT.setFormat(Paths.font('zhongwen.ttf'), 22, MD3Theme.onSurface);
			add(nameT);
			nameTexts.push(nameT);

			var bar:FlxSprite = new FlxSprite(listX - 2, cy + 12);
			bar.pixels = MD3Rounded.createBitmap(4, 40, 2);
			bar.color = MD3Theme.primary;
			bar.visible = false;
			add(bar);
			bars.push(bar);
		}

		// 轻量入场: 小幅位移与短淡入, 避免长队列等待
		for (i in 0...optionShit.length)
		{
			var sel:Bool = (i == curSelected);
			var delay:Float = i * 0.018;
			animateIn(cards[i], sel ? 1.0 : FrostPanel.cardAlpha(0.9), delay);
			animateIn(iconBases[i], 1, delay);
			animateIn(icons[i], 1, delay);
			animateIn(nameTexts[i], sel ? 1 : 0.82, delay);
		}
		refreshSelection();

		#if ACHIEVEMENTS_ALLOWED
		// Unlocks "Freaky on a Friday Night" achievement if it's a Friday and between 18:00 PM and 23:59 PM
		var leDate = Date.now();
		if (leDate.getDay() == 5 && leDate.getHours() >= 18)
			Achievements.unlock('friday_night_play');

		#if MODS_ALLOWED
		Achievements.reloadList();
		#end
		#end

		// 虚拟按键已移除: 主菜单全触控操作(触控/键盘均可)

		super.create();
	}

	// 入场: 轻微右移后淡入
	function animateIn(spr:FlxSprite, targetAlpha:Float, delay:Float):Void
	{
		var tx:Float = spr.x;
		spr.x = tx + 16;
		spr.alpha = 0;
		FlxTween.tween(spr, {x: tx, alpha: targetAlpha}, 0.22, {startDelay: delay, ease: FlxEase.quadOut});
	}

	function refreshSelection():Void
	{
		for (i in 0...optionShit.length)
		{
			var sel:Bool = (i == curSelected);
			cards[i].color = sel ? MD3Theme.primaryContainer : MD3Theme.surfaceContainer;
			cards[i].alpha = sel ? 1.0 : FrostPanel.cardAlpha(0.85);
			bars[i].visible = sel;
			iconBases[i].color = sel ? MD3Theme.primary : MD3Theme.primaryContainer;
			icons[i].color = sel ? MD3Theme.onPrimary : MD3Theme.onPrimaryContainer;
			nameTexts[i].color = sel ? MD3Theme.onSurface : MD3Theme.onSurfaceVariant;
			nameTexts[i].alpha = sel ? 1 : 0.88;
		}
	}

	function changeItem(delta:Int = 0):Void
	{
		FlxG.sound.play(Paths.sound('scrollMenu'));
		curSelected += delta;
		if (curSelected >= optionShit.length) curSelected = 0;
		if (curSelected < 0) curSelected = optionShit.length - 1;
		refreshSelection();
	}

	function acceptItem():Void
	{
		if (selectedSomethin) return;	// 防止触控+按键同帧双重触发
		FlxG.sound.play(Paths.sound('confirmMenu'));
		selectedSomethin = true;

		// 选中卡片颜色脉冲, 其他行淡出
		cards[curSelected].color = MD3Theme.primary;
		nameTexts[curSelected].color = MD3Theme.onPrimary;
		for (i in 0...optionShit.length)
		{
			if (i == curSelected) continue;
			fadeRow(i, 0.12);
		}

		new FlxTimer().start(0.18, function(t:FlxTimer)
		{
			switch (optionShit[curSelected])
			{
				case 'story_mode':
					MusicBeatState.switchState(new StoryMenuState());
				case 'freeplay':
					MusicBeatState.switchState(new FreeplayState());

				#if MODS_ALLOWED
				case 'mods':
					MusicBeatState.switchState(new ModsMenuState());
				#end

				#if ACHIEVEMENTS_ALLOWED
				case 'awards':
					MusicBeatState.switchState(new AchievementsMenuState());
				#end

				case 'credits':
					MusicBeatState.switchState(new CreditsState());
				case 'options':
					MusicBeatState.switchState(new OptionsState());
					OptionsState.onPlayState = false;
					if (PlayState.SONG != null)
					{
						PlayState.SONG.arrowSkin = null;
						PlayState.SONG.splashSkin = null;
						PlayState.stageUI = 'normal';
					}
			}
		});
	}

	function fadeRow(i:Int, targetAlpha:Float):Void
	{
		// 先杀掉入场动画的补间, 避免两个补间拉扯同一属性
		FlxTween.cancelTweensOf(cards[i]);
		FlxTween.cancelTweensOf(iconBases[i]);
		FlxTween.cancelTweensOf(icons[i]);
		FlxTween.cancelTweensOf(nameTexts[i]);
		FlxTween.tween(cards[i], {alpha: targetAlpha}, 0.25, {ease: FlxEase.quadOut});
		FlxTween.tween(iconBases[i], {alpha: targetAlpha}, 0.25);
		FlxTween.tween(icons[i], {alpha: targetAlpha}, 0.25);
		FlxTween.tween(nameTexts[i], {alpha: targetAlpha}, 0.25);
		bars[i].visible = false;
	}

	override function beatHit():Void
	{
		super.beatHit();
		if (ears != null && !selectedSomethin) ears.scale.set(1.12, 1.12);
	}

	override function update(elapsed:Float)
	{
		if (FlxG.sound.music.volume < 0.8)
		{
			FlxG.sound.music.volume += 0.5 * elapsed;
			if (FreeplayState.vocals != null)
				FreeplayState.vocals.volume += 0.5 * elapsed;
		}

		// 猫耳弹跳回落
		if (ears != null && (ears.scale.x != 1 || ears.scale.y != 1))
			ears.scale.set(Math.max(1, ears.scale.x - elapsed * 1.2), Math.max(1, ears.scale.y - elapsed * 1.2));

		if (!selectedSomethin)
		{
			// 触屏点卡片=选中/再点确认; PC 鼠标可点击、悬停与滚轮切换
			#if mobile
			TouchMenuUtil.update(cards, curSelected, changeItem, function(i:Int) changeItem(i - curSelected), acceptItem);
			#else
			handleMouseMenu();
			#end

			#if mobile
			handleDonateTouch();
			handleEditTouch();
			#end

			if (controls.UI_UP_P)
				changeItem(-1);

			if (controls.UI_DOWN_P)
				changeItem(1);

			if (controls.BACK)
			{
				selectedSomethin = true;
				FlxG.sound.play(Paths.sound('cancelMenu'));
				MusicBeatState.switchState(new TitleState());
			}

			if (controls.ACCEPT)
				acceptItem();

			if (controls.justPressed('debug_1'))
			{
				selectedSomethin = true;
				MusicBeatState.switchState(new MasterEditorMenu());
			}
		}

		super.update(elapsed);
	}

	#if !mobile
	function handleMouseMenu():Void
	{
		if (FlxG.mouse.justMoved || FlxG.mouse.justPressed) FlxG.mouse.visible = true;
		FlxG.mouse.visible = true;
		if (FlxG.mouse.wheel != 0 && FlxG.mouse.x >= cards[0].x - 8
			&& FlxG.mouse.x <= cards[0].x + cards[0].width + 8
			&& FlxG.mouse.y >= cards[0].y - 12 && FlxG.mouse.y <= cards[cards.length - 1].y + cards[cards.length - 1].height + 12)
			changeItem(FlxG.mouse.wheel > 0 ? -1 : 1);

		if (FlxG.mouse.justPressed)
		{
			if (editBtn != null && FlxG.mouse.x >= editBtn.x - 8 && FlxG.mouse.x <= editBtn.x + editBtn.width + 8
				&& FlxG.mouse.y >= editBtn.y - 8 && FlxG.mouse.y <= editBtn.y + editBtn.height + 8)
			{
				selectedSomethin = true;
				MusicBeatState.switchState(new MasterEditorMenu());
				return;
			}
			if (donateText != null && FlxG.mouse.x >= donateText.x - 10 && FlxG.mouse.x <= donateText.x + donateText.width + 10
				&& FlxG.mouse.y >= donateText.y - 10 && FlxG.mouse.y <= donateText.y + donateText.height + 10)
			{
				CoolUtil.browserLoad('https://github.com/MuXue-Ya/YukiEngine');
				return;
			}
			for (i in 0...cards.length)
			{
				if (!FlxG.mouse.overlaps(cards[i])) continue;
				if (i == curSelected) acceptItem(); else changeItem(i - curSelected);
				return;
			}
		}
		else if (FlxG.mouse.justMoved)
		{
			for (i in 0...cards.length)
				if (i != curSelected && FlxG.mouse.overlaps(cards[i])) { changeItem(i - curSelected); return; }
		}
	}
	#end

	#if mobile
	function handleDonateTouch():Void
	{
		if (donateText == null) return;
		for (touch in FlxG.touches.list)
		{
			if (touch.justPressed
				&& touch.x >= donateText.x - 12 && touch.x <= donateText.x + donateText.width + 12
				&& touch.y >= donateText.y - 12 && touch.y <= donateText.y + donateText.height + 12)
			{
				CoolUtil.browserLoad('https://github.com/MuXue-Ya/YukiEngine');
			}
		}
	}
	function handleEditTouch():Void
	{
		if (editBtn == null) return;
		for (touch in FlxG.touches.list)
		{
			if (touch.justPressed
				&& touch.x >= editBtn.x - 8 && touch.x <= editBtn.x + editBtn.width + 8
				&& touch.y >= editBtn.y - 8 && touch.y <= editBtn.y + editBtn.height + 8)
			{
				selectedSomethin = true;
				MusicBeatState.switchState(new MasterEditorMenu());
			}
		}
	}
	#end
}
