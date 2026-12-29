package options;

import flixel.FlxG;
import flixel.FlxSprite;
import flixel.group.FlxGroup.FlxTypedGroup;
import flixel.math.FlxMath;
import flixel.math.FlxRect;
import flixel.text.FlxText;
import flixel.util.FlxColor;
import backend.StageData;
import backend.ClientPrefs;
import states.LoadingState;
import states.PlayState;
import states.MainMenuState;
import ui.md3.MD3Page;
import ui.md3.MD3Switch;
import ui.md3.FrostPanel;
import ui.md3.MD3Slider;
import ui.md3.MD3Theme;
import ui.md3.MD3Rounded;
import mobile.backend.utils.TouchMenuUtil;
import flixel.input.touch.FlxTouch;
import mobile.backend.utils.PopUp;
import openfl.net.FileReference;
import openfl.events.Event;
import openfl.events.IOErrorEvent;
import flash.net.FileFilter;

/**
 * 双面板设置屏(MD3 + 毛玻璃):
 *   左面板 = 分区列表(带图标 + 滑动选中胶囊; 三个工具页是独立界面)
 *   右面板 = 当前分区的选项卡片列表 + 底部说明(引号条样式)
 *   氛围   = 背景暗罩 + 顶部主色辉光 + 底部压暗
 * 动画:
 *   - 切分区: 标题滑入、强调线展开、选项逐行右滑淡入(stagger)、说明淡入
 *   - 换选项: 卡片高亮 + 左侧指示条平滑滑动, 列表上下滚动缓动
 * 触控: 点分类切换 / 点选项选中 / 点已选中确认 / 上下滑动逐项移动
 */
class OptionsState extends MusicBeatState
{
	public static var onPlayState:Bool = false;

	// ===== 分类定义 =====
	var inlineCats:Array<String> = ['视觉效果', 'FPS 专区', '游戏玩法', '脚本功能', '图像设置', '其他'];
	var specialCats:Array<String> = ['音符颜色', '按键设置', '延迟与连击校准'];
	var allCats:Array<String> = [];

	var curCat:Int = 0;
	var curSelected:Int = 0;
	var scrollOffset:Int = 0;
	var optionsByCat:Map<String, Array<Option>> = new Map();
	var optionsArray:Array<Option> = [];

	// ===== 布局常量 =====
	var panelY:Float = 84;
	var panelH:Float = 596;
	var leftX:Float = 36;
	var leftW:Float = 270;
	var rightX:Float = 330;
	var rowsStartY:Float = 132;
	var rowSpacing:Float = 56;
	var visibleRows:Int = 7;

	// ===== UI =====
	var bg:FlxSprite;
	var leftCard:FlxSprite;
	var rightCard:FlxSprite;
	var catTexts:FlxTypedGroup<FlxText>;
	var grpOptions:FlxTypedGroup<OptionNameText>;
	var grpCards:FlxTypedGroup<FlxSprite>;
	// 开关/滑条/值文字统一容器: 切分区时整组清空, 防止上一分区的控件残留屏幕
	var grpWidgets:FlxTypedGroup<FlxSprite>;
	var optionCards:Array<FlxSprite> = [];
	var switches:Array<MD3Switch> = [];
	var sliders:Array<MD3Slider> = [];
	var valueTexts:Array<FlxText> = [];
	// A5: 每行值文本的上次渲染值 —— 值没变就不重算字符串/不写 .text
	var valueTextLastVal:Array<Dynamic> = [];
	// A4: 滑条拖动落盘防抖 —— 拖动时每步都 saveSettings()(内部 flush 两个存档文件)会卡菜单
	var sliderSavePending:Bool = false;
	var sliderSaveTimer:Float = 0;
	var rightTitle:FlxText;
	var descText:FlxText;
	// 说明区: 引号条(3px 竖线按行数裁剪) + 文字, 比原来的实色方框更干净
	var descBar:FlxSprite;
	var descBarRect:FlxRect;

	// ===== 风格化: 分类胶囊 + 图标 + 选中指示条 + 错峰入场 =====
	var catPill:FlxSprite;		// 左侧分类选中胶囊(平滑滑动)
	var catIcons:FlxTypedGroup<FlxSprite>;
	var rowAccent:FlxSprite;	// 右侧选中行左侧指示条(平滑滑动)
	var headLine:FlxSprite;		// 右标题下的强调线(切换时展开)
	var catCount:FlxText;		// 右侧标题行末的"共 N 项"
	var pillY:Float = 0;
	var pillReady:Bool = false;
	var accentY:Float = 0;
	var accentA:Float = 0;
	var titleK:Float = 0;		// 标题入场进度 0→1
	var headK:Float = 0;		// 强调线展开进度 0→1
	var descK:Float = 1;		// 说明区淡入进度
	var enterK:Array<Float> = [];		// 每行入场进度 0→1
	var enterDelay:Array<Float> = [];	// 每行入场延迟(秒)
	var lineRect:FlxRect;		// 强调线裁剪矩形(复用, 避免每帧分配)

	// 右上角自绘返回按钮
	var backBtn:FlxSprite;
	var backIcon:FlxSprite;
	var backPressId:Int = -1;
	var backPressed:Bool = false;

	// 重置按钮(把当前选中的选项恢复默认值)
	var resetBtn:FlxSprite;
	var resetIcon:FlxSprite;
	var resetPressId:Int = -1;
	var resetPressed:Bool = false;

	// 自定义背景导入/恢复(读谱器玩法: backgrounds/menu.png)
	var bgImportBtn:FlxSprite;
	var bgImportIcon:FlxSprite;	// 自绘"图片"图标
	var bgImportPressId:Int = -1;
	var bgImportPressed:Bool = false;
	var _bgFile:FileReference;

	var changedMusic:Bool = false;
	var pendingGraphicsRebuild:Bool = false;
	var touchAcceptFlag:Bool = false;
	var touchValueFlag:Int = 0;
	var touchStartY:Float = 0;
	var touchTracking:Bool = false;
	var optTouchId:Int = -1;
	var optStartY:Float = 0;
	var optLastY:Float = 0;
	var optMoved:Bool = false;

	var curOption(get, never):Option;
	function get_curOption():Option
		return (optionsArray.length > 0 && curSelected >= 0 && curSelected < optionsArray.length) ? optionsArray[curSelected] : null;

	override function create():Void
	{
		#if DISCORD_ALLOWED
		DiscordClient.changePresence("Settings Menu", null);
		#end

		allCats = inlineCats.concat(specialCats);

		// 构建3个内嵌分类的选项
		optionsByCat.set('视觉效果', buildVisuals());
		optionsByCat.set('FPS 专区', buildFPS());
		optionsByCat.set('脚本功能', buildScriptFeatures());
		optionsByCat.set('游戏玩法', buildGameplay());
		optionsByCat.set('图像设置', buildGraphics());
		optionsByCat.set('其他', buildOther());

		// 背景: 菜单图 + 暗色罩(毛玻璃卡片需要透出背景才有"磨砂"感)
		var __bgG = Paths.menuBackground();
		bg = new FlxSprite(-80).loadGraphic(__bgG != null ? __bgG : Paths.image('menuBG'));	// 自定义背景(backgrounds/menu.png)优先	// 自定义背景(backgrounds/menu.png)优先
		bg.antialiasing = ClientPrefs.data.antialiasing;
		Paths.fitBackground(bg);	// 按屏幕铺满, 自定义背景尺寸不同也不会留黑边
		bg.scrollFactor.set();
		add(bg);
		var bgShade:FlxSprite = new FlxSprite().makeGraphic(1, 1, MD3Theme.surface);
		bgShade.scale.set(FlxG.width + 10, FlxG.height + 10);
		bgShade.updateHitbox();
		bgShade.screenCenter();
		bgShade.scrollFactor.set();
		bgShade.alpha = FrostPanel.shadeAlpha(0.78);
		add(bgShade);

		// ===== 氛围层: 顶部主色辉光 + 底部压暗(静态贴图, 只绘制一次) =====
		// 竖渐变只需要 8px 宽再横向拉伸, 省掉两张全屏尺寸的贴图内存
		var topGlow:FlxSprite = new FlxSprite(0, 0);
		topGlow.pixels = MD3Rounded.createVerticalGradient(8, Std.int(FlxG.height * 0.55), MD3Theme.primary, 0.12, 0.0);
		topGlow.origin.set(0, 0);
		topGlow.scale.x = FlxG.width / 8.0;
		topGlow.scrollFactor.set();
		add(topGlow);
		var botShade:FlxSprite = new FlxSprite(0, FlxG.height * 0.6);
		botShade.pixels = MD3Rounded.createVerticalGradient(8, Std.int(FlxG.height * 0.4) + 1, 0x000000, 0.0, 0.22);
		botShade.origin.set(0, 0);
		botShade.scale.x = FlxG.width / 8.0;
		botShade.scrollFactor.set();
		add(botShade);

		// 左面板(分区)
		leftCard = new FlxSprite(leftX, panelY);
		leftCard.pixels = FrostPanel.skin(leftW, panelH, 26);
		leftCard.color = MD3Theme.surfaceContainer;
		leftCard.alpha = FrostPanel.cardAlpha(1.0);
		add(leftCard);

		// 页标题(与选曲/暂停同一版式): 左上角标题 + 主色短线
		MD3Page.title(this, '设 置');

		// 左面板底部版本信息(与主菜单左下角呼应, 填充导航卡留白)
		var verText:FlxText = new FlxText(leftX + 24, panelY + panelH - 32, leftW - 48, backend.YukiVersion.DISPLAY, 13);
		verText.setFormat(Paths.font("zhongwen.ttf"), 13, MD3Theme.onSurfaceVariant, flixel.text.FlxTextAlign.LEFT);
		verText.alpha = 0.55;
		add(verText);

		// 分类选中胶囊: 在文字下层, 切换分类时平滑滑到新位置
		catPill = new FlxSprite(leftX + 20, panelY + 28);
		catPill.pixels = FrostPanel.skin(leftW - 34, 42, 21);
		catPill.color = MD3Theme.primaryContainer;
		catPill.alpha = 0.9;
		add(catPill);

		catIcons = new FlxTypedGroup<FlxSprite>();
		add(catIcons);
		for (i in 0...allCats.length)
		{
			var ic:FlxSprite = new FlxSprite(leftX + 30, 0);
			ic.pixels = catIconOf(allCats[i]);
			ic.color = MD3Theme.onSurfaceVariant;
			catIcons.add(ic);
		}

		catTexts = new FlxTypedGroup<FlxText>();
		add(catTexts);
		for (i in 0...allCats.length)
		{
			var label:FlxText = new FlxText(leftX + 58, 0, leftW - 78, (isSpecial(allCats[i]) ? allCats[i] + "  ›" : allCats[i]), 21);
			label.setFormat(Paths.font("zhongwen.ttf"), 21, MD3Theme.onSurfaceVariant, flixel.text.FlxTextAlign.LEFT);
			label.ID = i;
			catTexts.add(label);
		}

		// 右面板(选项)
		rightCard = new FlxSprite(rightX, panelY);
		rightCard.pixels = FrostPanel.skin(FlxG.width - rightX - 36, panelH, 26);
		rightCard.color = MD3Theme.surfaceContainer;
		rightCard.alpha = FrostPanel.cardAlpha(1.0);
		add(rightCard);

		rightTitle = new FlxText(rightX + 28, panelY + 14, 0, inlineCats[0], 24);
		rightTitle.setFormat(Paths.font("zhongwen.ttf"), 24, MD3Theme.primary, flixel.text.FlxTextAlign.LEFT);
		add(rightTitle);

		// 标题下的强调线(切换时从 0 展开) + 行末计数
		headLine = new FlxSprite(rightX + 28, panelY + 50);
		headLine.pixels = MD3Rounded.createBitmap(46, 3, 1);
		headLine.color = MD3Theme.primary;
		lineRect = FlxRect.get(0, 0, 46, 3);
		headLine.clipRect = lineRect;
		add(headLine);

		catCount = new FlxText(rightX + 28, panelY + 40, FlxG.width - rightX - 36 - 56, "", 15);
		catCount.setFormat(Paths.font("zhongwen.ttf"), 15, MD3Theme.onSurfaceVariant, flixel.text.FlxTextAlign.RIGHT);
		catCount.alpha = 0.8;
		add(catCount);

		grpCards = new FlxTypedGroup<FlxSprite>();
		add(grpCards);
		// 选中行左侧指示条: 跟着选中行平滑滑动
		rowAccent = new FlxSprite(rightX + 12, 0);
		rowAccent.pixels = MD3Rounded.createBitmap(4, 30, 2);
		rowAccent.color = MD3Theme.primary;
		rowAccent.alpha = 0;
		add(rowAccent);
		grpOptions = new FlxTypedGroup<OptionNameText>();
		add(grpOptions);
		grpWidgets = new FlxTypedGroup<FlxSprite>();
		add(grpWidgets);

		// 说明区: 左侧引号条 + 文字(替代原来的实色方框)
		descText = new FlxText(rightX + 52, panelY + panelH - 124, FlxG.width - rightX - 36 - 92, "", 18);
		descText.setFormat(Paths.font("zhongwen.ttf"), 18, MD3Theme.onSurfaceVariant, flixel.text.FlxTextAlign.LEFT);
		add(descText);
		descBar = new FlxSprite(rightX + 34, panelY + panelH - 120);
		descBar.pixels = MD3Rounded.createBitmap(3, 140, 1);
		descBar.color = MD3Theme.primary;
		descBar.alpha = 0.8;
		descBarRect = FlxRect.get(0, 0, 3, 0);
		descBar.clipRect = descBarRect;
		add(descBar);

		// 右上角自绘返回按钮(不用虚拟按键) —— 与暂停/玩法调整同尺寸 44
		backBtn = new FlxSprite(FlxG.width - MD3Page.MARGIN - MD3Page.BTN, MD3Page.BTN_TOP);
		backBtn.pixels = FrostPanel.skin(MD3Page.BTN, MD3Page.BTN, MD3Page.BTN / 2);
		backBtn.color = MD3Theme.surfaceContainerHigh;
		add(backBtn);
		backIcon = new FlxSprite(backBtn.x + 8, backBtn.y + 8);
		backIcon.pixels = MD3Rounded.createBackArrow(28, 3);
		backIcon.color = MD3Theme.onSurface;
		add(backIcon);

		// 重置按钮(返回键左侧): 选中任意一行后点它 = 该行恢复默认值
		// 间距72: 两个按钮±8的触控外扩区不能重叠, 否则可能同时触发重置和返回
		// 导入背景按钮(重置左边): 弹系统相册选图, 存为 backgrounds/menu.png
		bgImportBtn = new FlxSprite(backBtn.x - (MD3Page.BTN + MD3Page.BTN_GAP) * 2, MD3Page.BTN_TOP);
		bgImportBtn.pixels = FrostPanel.skin(MD3Page.BTN, MD3Page.BTN, MD3Page.BTN / 2);
		bgImportBtn.color = MD3Theme.surfaceContainerHigh;
		add(bgImportBtn);
		bgImportIcon = new FlxSprite(bgImportBtn.x + 8, bgImportBtn.y + 8);
		bgImportIcon.pixels = MD3Rounded.createImageIcon(28, 3);
		bgImportIcon.color = MD3Theme.onSurface;
		add(bgImportIcon);

		resetBtn = new FlxSprite(backBtn.x - (MD3Page.BTN + MD3Page.BTN_GAP), MD3Page.BTN_TOP);
		resetBtn.pixels = FrostPanel.skin(MD3Page.BTN, MD3Page.BTN, MD3Page.BTN / 2);
		resetBtn.color = MD3Theme.surfaceContainerHigh;
		add(resetBtn);
		resetIcon = new FlxSprite(resetBtn.x + 8, resetBtn.y + 8);
		resetIcon.pixels = MD3Rounded.createResetIcon(28, 3);
		resetIcon.color = MD3Theme.onSurface;
		add(resetIcon);

		// 主题切换重建后直接落回主题分区; 平时从第一个分类进
		var startCat:Int = reopenOnTheme ? allCats.indexOf('其他') : 0;
		reopenOnTheme = false;
		switchCategory(startCat >= 0 ? startCat : 0);
		ClientPrefs.saveSettings();
	}

	// ==================== 选项构建(逐字搬自三个设置页) ====================

	function buildVisuals():Array<Option>
	{
		var arr:Array<Option> = [];
		function addOption(o:Option) arr.push(o);

		var noteSkins:Array<String> = Mods.mergeAllTextsNamed('images/noteSkins/list.txt');
		if(noteSkins.length > 0)
		{
			if(!noteSkins.contains(ClientPrefs.data.noteSkin))
				ClientPrefs.data.noteSkin = ClientPrefs.defaultData.noteSkin;
			noteSkins.insert(0, ClientPrefs.defaultData.noteSkin);
			var option:Option = new Option('音符皮肤:', "选择你喜欢的音符皮肤。", 'noteSkin', 'string', noteSkins);
			addOption(option);
		}

		var noteSplashes:Array<String> = Mods.mergeAllTextsNamed('images/noteSplashes/list.txt');
		if(noteSplashes.length > 0)
		{
			if(!noteSplashes.contains(ClientPrefs.data.splashSkin))
				ClientPrefs.data.splashSkin = ClientPrefs.defaultData.splashSkin;
			noteSplashes.insert(0, ClientPrefs.defaultData.splashSkin);
			var option:Option = new Option('音符特效:', "选择音符特效样式，或直接关闭。", 'splashSkin', 'string', noteSplashes);
			addOption(option);
		}

		var option:Option = new Option('音符特效透明度', '音符特效的透明程度。', 'splashAlpha', 'percent');
		option.scrollSpeed = 1.6; option.minValue = 0.0; option.maxValue = 1; option.changeValue = 0.1; option.decimals = 1;
		addOption(option);

		var option:Option = new Option('隐藏HUD', '开启后隐藏大部分游戏界面元素。', 'hideHud', 'bool');
		addOption(option);

		var option:Option = new Option('时间条:', "时间条要显示什么内容？", 'timeBarType', 'string',
			['Time Left', 'Time Elapsed', 'Song Name', 'Disabled']);
		addOption(option);

		var option:Option = new Option('闪光效果', "如果你对闪光敏感，请关闭此项！", 'flashing', 'bool');
		addOption(option);

		var option:Option = new Option('镜头缩放', "关闭后，镜头不再随节拍缩放。", 'camZooms', 'bool');
		addOption(option);

		var option:Option = new Option('得分文字缩放', "关闭后，每次击中音符时\n得分文字不再缩放。", 'scoreZoom', 'bool');
		addOption(option);

		var option:Option = new Option('血条透明度', '血条与头像图标的透明程度。', 'healthBarAlpha', 'percent');
		option.scrollSpeed = 1.6; option.minValue = 0.0; option.maxValue = 1; option.changeValue = 0.1; option.decimals = 1;
		addOption(option);

		var option:Option = new Option('暂停界面音乐:', "暂停界面播放哪首音乐？", 'pauseMusic', 'string',
			['None', 'Breakfast', 'Tea Time']);
		addOption(option);
		option.onChange = onChangePauseMusic;

		#if CHECK_FOR_UPDATES
		var option:Option = new Option('检查更新', '正式版游戏中，开启后启动时会检查更新。', 'checkForUpdates', 'bool');
		addOption(option);
		#end

		#if DISCORD_ALLOWED
		var option:Option = new Option('Discord 状态展示', "关闭后不在Discord展示游戏状态，\n防止意外泄露隐私。", 'discordRPC', 'bool');
		addOption(option);
		#end

		return arr;
	}

	function buildGameplay():Array<Option>
	{
		var arr:Array<Option> = [];
		function addOption(o:Option) arr.push(o);

		var option:Option = new Option('下落模式', '开启后音符向下落，而不是向上。', 'downScroll', 'bool');
		addOption(option);

		var option:Option = new Option('居中模式', '开启后你的音符会居中显示。', 'middleScroll', 'bool');
		addOption(option);

		#if mobile
		var option:Option = new Option('隐藏判定框', '开启后判定框将不可见。', 'invisibleHitbox', 'bool');
		addOption(option);

		#if !ios
		var option:Option = new Option('隐藏暂停按钮', '开启后暂停按钮将不可见。', 'invisibleButtonPause', 'bool');
		addOption(option);
		#end
		#end

		var option:Option = new Option('对手音符', '关闭后隐藏对手的音符。', 'opponentStrums', 'bool');
		addOption(option);

		var option:Option = new Option('幽灵按键', "开启后，方向上没有音符时\n按键不会被判为Miss。", 'ghostTapping', 'bool');
		addOption(option);

		var option:Option = new Option('异步判定', "按真实按下时刻判定，而不是按哪一帧检测到。\n键盘用事件时刻，触屏回扣\"按下→轮询\"的延迟，\n大幅降低手感误差。", 'asyncJudgement', 'bool');

		addOption(option);

		var option:Option = new Option('自动暂停', "开启后，画面失去焦点时游戏自动暂停。", 'autoPause', 'bool');
		addOption(option);
		option.onChange = onChangeAutoPause;

		var option:Option = new Option('禁用重开键', "开启后按重开键将无效果。", 'noReset', 'bool');
		addOption(option);

		var option:Option = new Option('打击音效音量', '击中音符时会发出“Tick!”声，此项调整音量。', 'hitsoundVolume', 'percent');
		option.scrollSpeed = 1.6; option.minValue = 0.0; option.maxValue = 1; option.changeValue = 0.1; option.decimals = 1;
		addOption(option);
		option.onChange = onChangeHitsoundVolume;

		var option:Option = new Option('评价偏移', '调整击出“Sick!”评价所需的提前/延迟量。\n数值越大，判定越宽松。', 'ratingOffset', 'int');
		option.displayFormat = '%vms'; option.scrollSpeed = 20; option.minValue = -30; option.maxValue = 30;
		addOption(option);

		var option:Option = new Option('Sick! 判定窗口', '调整击出“Sick!”评价的\n时间窗口(毫秒)。', 'sickWindow', 'int');
		option.displayFormat = '%vms'; option.scrollSpeed = 15; option.minValue = 15; option.maxValue = 45;
		addOption(option);

		var option:Option = new Option('Good 判定窗口', '调整击出“Good”评价的\n时间窗口(毫秒)。', 'goodWindow', 'int');
		option.displayFormat = '%vms'; option.scrollSpeed = 30; option.minValue = 15; option.maxValue = 90;
		addOption(option);

		var option:Option = new Option('Bad 判定窗口', '调整击出“Bad”评价的\n时间窗口(毫秒)。', 'badWindow', 'int');
		option.displayFormat = '%vms'; option.scrollSpeed = 60; option.minValue = 15; option.maxValue = 135;
		addOption(option);

		var option:Option = new Option('安全帧数', '调整音符可提前或延后判定的帧数范围。', 'safeFrames', 'float');
		option.scrollSpeed = 5; option.minValue = 2; option.maxValue = 10; option.changeValue = 0.1;
		addOption(option);

		var option:Option = new Option('长条按单音符计', "开启后，Miss时长条不可继续按压，\n并按单个音符计分。", 'guitarHeroSustains', 'bool');
		addOption(option);

		return arr;
	}

	function buildGraphics():Array<Option>
	{
		var arr:Array<Option> = [];
		function addOption(o:Option) arr.push(o);

		#if !mobile
		var presetOpt:Option = new Option('画质预设:', "一键切换 PC 画质档位：\n性能优先 = 低画质 + 关抗锯齿/着色器\n均衡 = 恢复默认画质\n画质优先 = 开抗锯齿/着色器 + GPU 缓存\n部分项目在下次进歌或切换界面后完全生效。",
			'pcQualityPreset', 'string', ['自定义', '性能优先', '均衡', '画质优先']);
		presetOpt.onChange = onChangePcQualityPreset;
		addOption(presetOpt);
		#end

		var option:Option = new Option('低画质', '开启后减少背景细节，\n缩短加载时间并提升性能。', 'lowQuality', 'bool');
		addOption(option);

		var option:Option = new Option('抗锯齿', '关闭后禁用抗锯齿，提升性能，\n但画面边缘会更锐利。', 'antialiasing', 'bool');
		addOption(option);
		option.onChange = onChangeAntiAliasing;

		var option:Option = new Option('着色器', "关闭后禁用着色器。\n用于部分视觉效果，弱机开启较耗性能。", 'shaders', 'bool');
		addOption(option);

		var option:Option = new Option('毛玻璃界面', "菜单与暂停界面使用半透明磨砂卡片，\n关闭后退回实色卡片（更省电）。", 'frostUI', 'bool');
		option.onChange = onChangeFrostUI;
		addOption(option);

		var option:Option = new Option('GPU 缓存', "开启后用GPU缓存纹理，降低内存占用。\n显卡不行的话别开。", 'cacheOnGPU', 'bool');
		addOption(option);

		var option:Option = new Option('帧数补偿', '开启后掉帧时游戏保持正常速度，\n画面可能更卡但不会慢放。', 'frameCompensation', 'bool');
		option.onChange = onChangeFrameCompensation;
		addOption(option);

		#if !html5
		var option:Option = new Option('帧率上限', "顾名思义，不用多说了吧。", 'framerate', 'int');
		addOption(option);
		final refreshRate:Int = FlxG.stage.application.window.displayMode.refreshRate;
		option.minValue = 60;
		option.maxValue = 520;
		option.defaultValue = Std.int(FlxMath.bound(refreshRate, option.minValue, option.maxValue));
		option.displayFormat = '%v FPS';
		option.onChange = onChangeFramerate;
		#end

		return arr;
	}

	// ==================== 回调(搬自设置页) ====================

	function onChangeHitsoundVolume()
		FlxG.sound.play(Paths.sound('hitsound'), ClientPrefs.data.hitsoundVolume);

	function onChangeAutoPause()
		FlxG.autoPause = ClientPrefs.data.autoPause;

	function onChangeFramerate()
	{
		FlxG.drawFramerate = ClientPrefs.data.framerate;
		FlxG.updateFramerate = ClientPrefs.data.framerate;
	}

	// 毛玻璃开关切换后重铺当前界面所有卡片贴图(整state重建最省事且无残留)
	function onChangeFrostUI()
	{
		MusicBeatState.switchState(new OptionsState());
	}

	function onChangeFrameCompensation()
	{
		// 开=可变时间步(掉帧不慢放), 关=引擎默认固定步长
		FlxG.fixedTimestep = !ClientPrefs.data.frameCompensation;
	}

	function onChangeAntiAliasing()
	{
		for (sprite in members)
		{
			var sprite:FlxSprite = cast sprite;
			if(sprite != null && (sprite is FlxSprite) && !(sprite is FlxText))
				sprite.antialiasing = ClientPrefs.data.antialiasing;
		}
	}

	function onChangePcQualityPreset()
	{
		var preset:String = ClientPrefs.data.pcQualityPreset;
		if (preset == '自定义') return;
		if (preset == '性能优先')
		{
			ClientPrefs.data.lowQuality = true;
			ClientPrefs.data.antialiasing = false;
			ClientPrefs.data.shaders = false;
			ClientPrefs.data.cacheOnGPU = false;
		}
		else if (preset == '画质优先')
		{
			ClientPrefs.data.lowQuality = false;
			ClientPrefs.data.antialiasing = true;
			ClientPrefs.data.shaders = true;
			ClientPrefs.data.cacheOnGPU = true;
		}
		else
		{
			ClientPrefs.data.lowQuality = ClientPrefs.defaultData.lowQuality;
			ClientPrefs.data.antialiasing = ClientPrefs.defaultData.antialiasing;
			ClientPrefs.data.shaders = ClientPrefs.defaultData.shaders;
			ClientPrefs.data.cacheOnGPU = ClientPrefs.defaultData.cacheOnGPU;
		}
		ClientPrefs.saveSettings();
		onChangeAntiAliasing();
		pendingGraphicsRebuild = true;
	}

	function onChangePauseMusic()
	{
		if(ClientPrefs.data.pauseMusic == 'None')
			FlxG.sound.music.volume = 0;
		else
			FlxG.sound.playMusic(Paths.music(Paths.formatToSongPath(ClientPrefs.data.pauseMusic)));
		changedMusic = true;
	}

	// ==================== 分类与重建 ====================

	// ===== 脚本功能专区: 常用 modchart Lua 的原生化开关(设置后下一首歌生效) =====
	// ===== FPS 专区 =====
	function buildFPS():Array<Option>
	{
		var ret:Array<Option> = [];

		var showOpt:Option = new Option('显示 FPS 面板', '关闭后隐藏整个 FPS 显示面板。', 'showFPS', 'bool');
		showOpt.onChange = function() {
			if (Main.fpsVar != null)
			{
				Main.fpsVar.visible = ClientPrefs.data.showFPS;
				Main.fpsVar.applyPrefs();
			}
		};
		ret.push(showOpt);

		var rateOpt:Option = new Option('FPS 主数字', '显示当前帧率大字，低于目标帧率时会变色。', 'fpsShowRate', 'bool');
		rateOpt.onChange = refreshFPS;
		ret.push(rateOpt);

		var frameOpt:Option = new Option('1%低与帧时间', '显示最差 1% 帧的平均帧率与平均帧时间(ms)。', 'fpsShowFrameTime', 'bool');
		frameOpt.onChange = refreshFPS;
		ret.push(frameOpt);

		var memOpt:Option = new Option('内存与峰值', '显示当前内存占用与历史峰值。', 'fpsShowMemory', 'bool');
		memOpt.onChange = refreshFPS;
		ret.push(memOpt);

		var gcOpt:Option = new Option('GC 内存', '显示垃圾回收堆内存占用。', 'fpsShowGC', 'bool');
		gcOpt.onChange = refreshFPS;
		ret.push(gcOpt);

		var verOpt:Option = new Option('版本号', '显示引擎版本号。', 'fpsShowVersion', 'bool');
		verOpt.onChange = refreshFPS;
		ret.push(verOpt);

		var pawOpt:Option = new Option('猫爪装饰', '显示背景卡片右上角的猫爪印（需开启背景框）。', 'fpsShowPaw', 'bool');
		pawOpt.onChange = refreshFPS;
		ret.push(pawOpt);

		var bgOpt:Option = new Option('背景框', '开启显示圆角背景卡片；关闭后只显示悬浮文字。', 'fpsBackground', 'bool');
		bgOpt.onChange = refreshFPS;
		ret.push(bgOpt);

		var opacityOpt:Option = new Option('面板透明度', '调整 FPS 面板整体透明度，数值越低越透明。', 'fpsOpacity', 'percent');
		opacityOpt.minValue = 0.1;
		opacityOpt.maxValue = 1.0;
		opacityOpt.changeValue = 0.05;
		opacityOpt.decimals = 2;
		opacityOpt.onChange = refreshFPS;
		ret.push(opacityOpt);

		var scaleOpt:Option = new Option('面板大小', '调整 FPS 面板的整体大小，100% 为默认。', 'fpsScale', 'percent');
		scaleOpt.minValue = 0.5;
		scaleOpt.maxValue = 2.0;
		scaleOpt.changeValue = 0.05;
		scaleOpt.decimals = 2;
		scaleOpt.onChange = refreshFPS;
		ret.push(scaleOpt);

		var posOpt:Option = new Option('显示位置', '选择 FPS 面板贴靠屏幕的位置。', 'fpsPosition', 'string',
			['左上', '右上', '左下', '右下', '顶部居中', '底部居中']);
		posOpt.onChange = refreshFPS;
		ret.push(posOpt);

		var offXOpt:Option = new Option('水平偏移', '在所选位置基础上左右微调，单位为游戏像素。', 'fpsOffsetX', 'int');
		offXOpt.minValue = -400;
		offXOpt.maxValue = 400;
		offXOpt.changeValue = 10;
		offXOpt.displayFormat = '%vpx';
		offXOpt.onChange = refreshFPS;
		ret.push(offXOpt);

		var offYOpt:Option = new Option('垂直偏移', '在所选位置基础上上下微调，单位为游戏像素。', 'fpsOffsetY', 'int');
		offYOpt.minValue = -300;
		offYOpt.maxValue = 300;
		offYOpt.changeValue = 10;
		offYOpt.displayFormat = '%vpx';
		offYOpt.onChange = refreshFPS;
		ret.push(offYOpt);

		return ret;
	}

	function refreshFPS():Void
	{
		if (Main.fpsVar != null) Main.fpsVar.applyPrefs();
	}

	function buildScriptFeatures():Array<Option>
	{
		var ret:Array<Option> = [];
		ret.push(new Option('角色残影:', "角色唱箭头时在身后生成血条颜色的染色幻影并淡出(原 doubleNoteFade.lua)。下一首歌生效。",
			'scriptFeaturesGhostTrail', 'bool'));
		ret.push(new Option('KPS 统计:', "打歌时在屏幕角落显示四键按键次数、每秒按键数(KPS)与总键数。",
			'scriptFeaturesKpsCounter', 'bool'));
		var kpsOpacity:Option = new Option('KPS 透明度:', '调整小键盘统计面板整体透明度。', 'scriptFeaturesKpsOpacity', 'float');
		kpsOpacity.changeValue = 0.05;
		kpsOpacity.minValue = 0.25;
		kpsOpacity.maxValue = 1.0;
		kpsOpacity.decimals = 2;
		ret.push(kpsOpacity);
		ret.push(new Option('空格动作:', "打歌中按空格键让玩家角色做一次当前动作(电脑键盘适用)。",
			'scriptFeaturesSpaceAction', 'bool'));
		ret.push(new Option('游玩对手谱面:', "直接操控屏幕左侧原对手的谱面；原玩家谱面自动播放，不镜像箭头方向。下一首歌生效。",
			'scriptFeaturesOpponentMode', 'bool'));
		// 推条强度 0.0-5.0 滑条: 0=关闭, 值越大对手命中扣你血越多
		var pushOpt:Option = new Option('对手推条强度:', "对手命中音符时反向扣你的血。0.0 = 关闭，最大 5.0。立即生效。",
			'scriptFeaturesPushAmount', 'float');
		pushOpt.changeValue = 0.1;
		pushOpt.minValue = 0.0;
		pushOpt.maxValue = 5.0;
		pushOpt.decimals = 1;
		ret.push(pushOpt);
		// 平滑血条(从玩法调整挪过来): 血条显示缓动追真实血量, 判定仍用真实值
		ret.push(new Option('平滑血条:', "血条显示值平滑缓动，不再一格一格跳。判定与死亡仍按真实血量。",
			'scriptFeaturesSmoothHealth', 'bool'));
		// 时间条渐变(从视觉效果挪过来)
		ret.push(new Option('时间条渐变:', "时间条的颜色从对手色渐变到玩家色。",
			'timeBarGradient', 'bool'));
		return ret;
	}

	function buildOther():Array<Option>
	{
		var ret:Array<Option> = [];
		// 界面主题: 列表直接取自 MD3Theme.themeNames, 加新主题不用动这里
		var themeOpt:Option = new Option('界面主题:', "选择界面的配色主题，立即生效。",
			'uiTheme', 'string', MD3Theme.themeNames);
		themeOpt.onChange = onThemeChange;
		ret.push(themeOpt);

		// Compatibility mode: Auto = gather evidence from "APIs the mod's scripts use + chart format + health bar members"; if it cannot tell, stay on 0.7.3
		// The list comes from backend.CompatMode.VALUES (自动 / 0.6.3 / 0.7.3 / 1.0.4), so adding a version does not touch this code
		backend.CompatDetect.ensureMod();	// scan the current mod first so the status line has something to show
		var compatOpt:Option = new Option('兼容模式:', "模组脚本按哪个引擎版本的规则跑。\n" + backend.CompatDetect.statusLine(),
			'compatMode', 'string', backend.CompatMode.VALUES);
		compatOpt.onChange = function() {
			backend.CompatDetect.invalidate();	// changed manually: drop the old verdict and re-scan on the next song
			ClientPrefs.saveSettings();	// 下次加载歌曲脚本时生效
		};
		ret.push(compatOpt);

		// 性能诊断: 打开后下一首歌逐帧记录更新/绘制/等待/脚本耗时, 曲终自动关闭
		var perfOpt:Option = new Option('性能诊断:', "打开后下一首歌会把逐帧性能记录到 debug/perf_log.md，打完自动关闭。卡顿时开这个抓一份日志。",
			'perfDiag', 'bool');
		perfOpt.onChange = function() {
			ClientPrefs.saveSettings();
			backend.PerfProbe.setEnabled(ClientPrefs.data.perfDiag);
		};
		ret.push(perfOpt);

		var turboOpt:Option = new Option('Turbo 性能模式:', '启用密集谱面折叠、Botplay 批量结算和紧凑音符更新。\n开启后强制 Botplay，适合性能测试和自动游玩。下一首歌生效。', 'turboMode', 'bool');
		turboOpt.onChange = function() ClientPrefs.saveSettings();
		ret.push(turboOpt);
		return ret;
	}

	// 主题切换: 先应用新配色再整个界面重建, 重建后仍停在主题分区
	public static var reopenOnTheme:Bool = false;

	function onThemeChange():Void
	{
		MD3Theme.apply(ClientPrefs.data.uiTheme);
		ClientPrefs.saveSettings();
		reopenOnTheme = true;
		MusicBeatState.switchState(new OptionsState());
	}

	function isSpecial(cat:String):Bool return specialCats.contains(cat);

	// 左侧分类图标(自绘白色线条, 由 FlxSprite.color 染色)
	function catIconOf(cat:String):openfl.display.BitmapData
	{
		return switch (cat)
		{
			case '视觉效果': MD3Rounded.createIconSparkle(20, 2);
			case 'FPS 专区': MD3Rounded.createIconMonitor(20, 2);
			case '游戏玩法': MD3Rounded.createIconNote(20, 2);
			case '图像设置': MD3Rounded.createImageIcon(20, 2);
			case '其他': MD3Rounded.createIconStar(20, 2);
			case '音符颜色': MD3Rounded.createIconPalette(20, 2);
			case '按键设置': MD3Rounded.createIconKeyboard(20, 2);
			case '延迟与连击校准': MD3Rounded.createIconClock(20, 2);
			default: MD3Rounded.createIconStar(20, 2);
		}
	}

	function switchCategory(idx:Int):Void
	{
		ClientPrefs.saveSettings();
		var cat:String = allCats[idx];

		// 工具页(音符颜色 / 按键设置 / 延迟校准)是独立界面: 只打开它,
		// 不动左侧高亮和右侧内容 —— 返回后高亮仍停在当前正在看的这个分类上。
		if (isSpecial(cat))
		{
			openSpecial(cat);
			return;
		}

		curCat = idx;
		rebuildOptions(cat);
	}

	function openSpecial(cat:String):Void
	{
		switch (cat)
		{
			case '音符颜色': openSubState(new options.NotesSubState());
			case '按键设置': openSubState(new options.ControlsSubState());
			case '延迟与连击校准': MusicBeatState.switchState(new options.NoteOffsetState());
		}
	}

	function rebuildOptions(cat:String):Void
	{
		optionsArray = optionsByCat.get(cat);
		curSelected = 0;
		scrollOffset = 0;

		grpOptions.clear();
		grpCards.clear();
		grpWidgets.clear(); // 上一分区的开关/滑条/值文字整组移除
		// 控件数组按选项下标对齐, 类型不符的格子留 null(修复控件串行错位)
		switches = [for (i in 0...optionsArray.length) null];
		sliders = [for (i in 0...optionsArray.length) null];
		valueTexts = [for (i in 0...optionsArray.length) null];
		valueTextLastVal = [for (i in 0...optionsArray.length) null];
		optionCards = [];
		// 入场动画: 每行一个进度 + 错峰延迟(下标越大越晚出现)
		enterK = [for (i in 0...optionsArray.length) 0.0];
		enterDelay = [for (i in 0...optionsArray.length) 0.02 + i * 0.028];
		rightTitle.text = cat;
		catCount.text = '共 ' + optionsArray.length + ' 项';
		titleK = 0;
		headK = 0;
		descK = 0.2;

		for (i in 0...optionsArray.length)
		{
			var opt:Option = optionsArray[i];

			var optionText:OptionNameText = new OptionNameText(rightX + 66 + 34, rowsStartY + i * rowSpacing, opt.name, 20);
			optionText.isMenuItem = true;
			optionText.targetY = i;
			optionText.distancePerItem.y = rowSpacing;
			// 关掉它自带的 targetY 缓动: 否则它每帧先改 y, 这里再拉回, 两者打架会把行距撑大
			// (实测 56 → 83), 行就会压到说明区并溢出面板底部
			optionText.changeX = false;
			optionText.changeY = false;
			optionText.alpha = 0;
			grpOptions.add(optionText);

			var card:FlxSprite = new FlxSprite(rightX + 24 + 34, rowsStartY + i * rowSpacing - 9);
			card.pixels = FrostPanel.skin(FlxG.width - rightX - 36 - 48, 48, 20);
			card.color = MD3Theme.surfaceContainerHigh;
			card.alpha = 0;
			grpCards.add(card);
			optionCards.push(card);

			var widgetRight:Float = rightX + (FlxG.width - rightX - 36) - 96;
			if(opt.type == 'bool')
			{
				var sw:MD3Switch = new MD3Switch(widgetRight - 64, 0, opt.getValue() == true, function(v:Bool) {
					opt.setValue(v);
					opt.change();
					updateTextFrom(opt);
					ClientPrefs.saveSettings();
				});
				sw.directAlpha = true;	// 组透明度直接下发, 入场淡入才能生效
				sw.alpha = 0;
				switches[i] = sw;
				grpWidgets.add(sw);
			}
			else if(opt.type == 'int' || opt.type == 'float' || opt.type == 'percent')
			{
				var sl:MD3Slider = new MD3Slider(widgetRight - 430, 0, 280, opt.minValue, opt.maxValue, opt.changeValue, opt.decimals, opt.getValue());
				sl.onChange = function() {
					opt.setValue(sl.value);
					opt.change();
					updateTextFrom(opt);
					// 防抖: 拖动中不落盘, 停手 0.4s 后统一保存(goBack/destroy 仍会强制保存兜底)
					sliderSavePending = true;
					sliderSaveTimer = 0.4;
				};
				sl.directAlpha = true;
				sl.alpha = 0;
				sliders[i] = sl;
				grpWidgets.add(sl);
				var vTxt = new FlxText(widgetRight - 130, 0, 110, "", 18);
				vTxt.setFormat(Paths.font("zhongwen.ttf"), 18, MD3Theme.onSurfaceVariant, flixel.text.FlxTextAlign.RIGHT);
				vTxt.alpha = 0;
				valueTexts[i] = vTxt;
				grpWidgets.add(vTxt);
			}
			else
			{
				var vTxt = new FlxText(widgetRight - 220, 0, 210, "", 18);
				vTxt.setFormat(Paths.font("zhongwen.ttf"), 18, MD3Theme.onSurfaceVariant, flixel.text.FlxTextAlign.RIGHT);
				vTxt.alpha = 0;
				valueTexts[i] = vTxt;
				grpWidgets.add(vTxt);
			}
			updateTextFrom(opt);
		}
		// 切换分区时由触控那边播过切换音了, 这里不再叠一次
		changeSelection(0, false);
	}

	function updateTextFrom(option:Option):Void
	{
		if(option.type == 'keybind') return;
		var text:String = option.displayFormat;
		var val:Dynamic = option.getValue();
		if(option.type == 'percent') val *= 100;
		var def:Dynamic = option.defaultValue;
		option.text = text.replace('%v', val).replace('%d', def);
	}


	// ==================== 选择与确认 ====================

	function changeSelection(change:Int = 0, playSound:Bool = true):Void
	{
		if (optionsArray.length == 0) return;
		curSelected += change;
		if (curSelected < 0) curSelected = optionsArray.length - 1;
		else if (curSelected >= optionsArray.length) curSelected = 0;

		// 滚动窗口
		if (curSelected < scrollOffset) scrollOffset = curSelected;
		if (curSelected > scrollOffset + visibleRows - 1) scrollOffset = curSelected - visibleRows + 1;
		if (scrollOffset < 0) scrollOffset = 0;
		if (scrollOffset > optionsArray.length - visibleRows) scrollOffset = optionsArray.length - visibleRows;
		if (scrollOffset < 0) scrollOffset = 0;

		if (playSound) FlxG.sound.play(Paths.sound('scrollMenu'), 0.6);

		var curOpt = curOption;
		descText.text = (curOpt != null && curOpt.description != null) ? curOpt.description : '';
		descText.y = panelY + panelH - 124;
		// 说明区引号条: 高度跟随文字行数(用裁剪而不是重新生成贴图, 零 GC), 换说明时轻微淡入
		var dh:Float = descText.height;
		if (dh > 140) dh = 140;
		descBarRect.height = dh;
		descBar.clipRect = descBarRect;
		descBar.y = descText.y + 1;
		if (descK > 0.9) descK = 0.55;

		for (i in 0...grpOptions.members.length)
		{
			var item = grpOptions.members[i];
			item.targetY = i - scrollOffset;
		}
	}

	function acceptOption():Void
	{
		var curOpt = curOption;
		if (curOpt == null || nextAccept > 0) return;

		if (curOpt.type == 'bool')
		{
			if (switches[curSelected] != null) switches[curSelected].toggle();
			nextAccept = 5;
		}
		else if (curOpt.type == 'string')
		{
			stepValue(1);
		}
	}

	function stepValue(dir:Int):Void
	{
		var curOpt = curOption;
		if (curOpt == null) return;
		switch (curOpt.type)
		{
			case 'string':
				var num:Int = curOpt.curOption;
				num += dir;
				if(num < 0) num = curOpt.options.length - 1;
				else if(num >= curOpt.options.length) num = 0;
				curOpt.curOption = num;
				curOpt.setValue(curOpt.options[num]);
			case 'int' | 'float' | 'percent':
				var add:Dynamic = dir * curOpt.changeValue;
				var holdValue:Dynamic = curOpt.getValue() + add;
				if(holdValue < curOpt.minValue) holdValue = curOpt.minValue;
				else if (holdValue > curOpt.maxValue) holdValue = curOpt.maxValue;
				switch(curOpt.type)
				{
					case 'int':
						holdValue = Math.round(holdValue);
						curOpt.setValue(holdValue);
					case 'float' | 'percent':
						holdValue = FlxMath.roundDecimal(holdValue, curOpt.decimals);
						curOpt.setValue(holdValue);
				}
		}
		updateTextFrom(curOpt);
		curOpt.change();
		FlxG.sound.play(Paths.sound('scrollMenu'));
		nextAccept = 2;
	}

	function resetOption():Void
	{
		var leOption:Option = curOption;
		if (leOption == null) return;
		if (leOption.type != 'keybind')
		{
			leOption.setValue(leOption.defaultValue);
			if(leOption.type == 'string') leOption.curOption = leOption.options.indexOf(leOption.getValue());
			updateTextFrom(leOption);
		}
		leOption.change();
		FlxG.sound.play(Paths.sound('cancelMenu'));
		nextAccept = 5;
	}

	// ==================== update ====================

	var nextAccept:Int = 5;
	var holdTime:Float = 0;

	override function update(elapsed:Float)
	{
		super.update(elapsed);

		if (pendingGraphicsRebuild)
		{
			pendingGraphicsRebuild = false;
			if (allCats[curCat] == '图像设置') rebuildOptions('图像设置');
		}

		// A4: 滑条落盘防抖 —— 停止拖动 0.4s 后才真正写盘
		if (sliderSavePending)
		{
			sliderSaveTimer -= elapsed;
			if (sliderSaveTimer <= 0)
			{
				sliderSavePending = false;
				ClientPrefs.saveSettings();
			}
		}

		// ===== 入场动画: 标题 / 强调线 / 说明 淡入 =====
		if (titleK < 1)
		{
			titleK += (1 - titleK) * (1 - Math.exp(-elapsed * 15));
			if (titleK > 0.995) titleK = 1;
			rightTitle.alpha = titleK;
			rightTitle.x = rightX + 28 + (1 - titleK) * 18;
			catCount.alpha = 0.8 * titleK;
		}
		if (headK < 1)
		{
			headK += (1 - headK) * (1 - Math.exp(-elapsed * 13));
			if (headK > 0.995) headK = 1;
			lineRect.width = 46 * headK;
			headLine.clipRect = lineRect;	// 只在展开过程中重设裁剪, 收敛后不再每帧刷新
		}
		if (descK < 1)
		{
			descK += (1 - descK) * (1 - Math.exp(-elapsed * 16));
			if (descK > 0.995) descK = 1;
			descText.alpha = descK;
			descBar.alpha = 0.8 * descK;
		}

		// ===== 选项行: 错峰入场(右滑+淡入) + 滚动定位 + 选中高亮 =====
		for (i in 0...grpOptions.members.length)
		{
			var row = grpOptions.members[i];
			if (row == null) continue;
			var k:Float = enterK[i];
			if (k < 1)
			{
				if (enterDelay[i] > 0) enterDelay[i] -= elapsed;
				else
				{
					k += (1 - k) * (1 - Math.exp(-elapsed * 17));
					if (k > 0.995) k = 1;
					enterK[i] = k;
				}
			}
			row.targetY = i - scrollOffset;
			var rowY:Float = rowsStartY + row.targetY * rowSpacing;
			row.y = FlxMath.lerp(rowY, row.y, Math.exp(-elapsed * 14));
			row.x = rightX + 66 + (1 - k) * 34;
			var sel:Bool = (i == curSelected);
			row.alpha = (sel ? 1 : 0.58) * k;
			// 卡片高48, 底边不得越过说明框顶部, 避免盖住最后一行
			row.visible = (rowY >= panelY + 48 && rowY + 48 <= panelY + panelH - 132);
			if (optionCards[i] != null)
			{
				var card:FlxSprite = optionCards[i];
				card.x = rightX + 24 + (1 - k) * 34;
				card.y = row.y - 9;
				card.visible = row.visible;
				card.color = sel ? MD3Theme.primaryContainer : MD3Theme.surfaceContainerHigh;
				card.alpha = (sel ? 1.0 : FrostPanel.cardAlpha(0.65)) * k;
			}
		}

		// 选中行指示条: 平滑滑到当前选中行, 行不可见时淡出
		if (optionCards.length > 0 && curSelected >= 0 && curSelected < grpOptions.members.length
			&& grpOptions.members[curSelected] != null)
		{
			var srow = grpOptions.members[curSelected];
			accentY = FlxMath.lerp(accentY, srow.y, 1 - Math.exp(-elapsed * 16));
			var targetA:Float = srow.visible ? enterK[curSelected] : 0;
			accentA = FlxMath.lerp(accentA, targetA, 1 - Math.exp(-elapsed * 15));
		}
		else accentA = 0;
		rowAccent.y = accentY;
		rowAccent.alpha = accentA;

		// ===== 自绘控件跟随行 + 值同步 + 同步淡入 =====
		var widgetRight:Float = rightX + (FlxG.width - rightX - 36) - 96;
		for (i in 0...optionCards.length)
		{
			var row = grpOptions.members[i];
			if (row == null || optionsArray[i] == null) continue;
			var opt:Option = optionsArray[i];
			var k:Float = enterK[i];
			if (switches[i] != null)
			{
				switches[i].x = widgetRight - 64 + (1 - k) * 34;
				switches[i].y = row.y + 8;
				switches[i].visible = row.visible;
				if (switches[i].alpha != k) switches[i].alpha = k;
				switches[i].on = (opt.getValue() == true);
			}
			if (sliders[i] != null)
			{
				sliders[i].x = widgetRight - 430 + (1 - k) * 34;
				sliders[i].y = row.y + 18;
				sliders[i].visible = row.visible;
				if (sliders[i].alpha != k) sliders[i].alpha = k;
				if (!sliders[i].dragging) sliders[i].setValue(opt.getValue());
			}
			if (valueTexts[i] != null)
			{
				// 滑条轨道到 widgetRight-150 结束, 数值文字再往右会让 "100%" 压在轨道末端上
				var vtX:Float = (sliders[i] != null) ? widgetRight - 136 : widgetRight - 200;
				valueTexts[i].x = vtX + (1 - k) * 34;
				valueTexts[i].y = row.y + 14;
				valueTexts[i].visible = row.visible;
				// Option.text 是转发给 child(原版AttachedText)的代理, 本界面没有 child 会返回 null
				// 所以直接按 displayFormat 现算: %v=当前值 %d=默认值, percent 自动 x100
				// A5: 值没变就跳过 —— 旧写法每帧对每行做两次 String.replace + 写 .text
				var val:Dynamic = opt.getValue();
				if (opt.type == 'percent') val = FlxMath.roundDecimal(val * 100, opt.decimals);
				if (valueTextLastVal[i] != val)
				{
					valueTextLastVal[i] = val;
					var disp:String = opt.displayFormat;
					valueTexts[i].text = disp.replace('%v', Std.string(val)).replace('%d', Std.string(opt.defaultValue));
				}
				valueTexts[i].alpha = ((i == curSelected) ? 1 : 0.6) * k;
			}
		}

		// ===== 左侧分类: 选中胶囊平滑滑动 + 图标/文字配色 =====
		var pillTarget:Float = panelY + 28 + curCat * 56 - 8;
		if (!pillReady)
		{
			pillY = pillTarget;
			pillReady = true;
		}
		else pillY = FlxMath.lerp(pillY, pillTarget, 1 - Math.exp(-elapsed * 15));
		catPill.y = pillY;
		for (i in 0...catTexts.members.length)
		{
			var ct = catTexts.members[i];
			if (ct == null) continue;
			ct.y = panelY + 28 + i * 56;
			var sel:Bool = (i == curCat);
			ct.color = sel ? MD3Theme.primary : MD3Theme.onSurfaceVariant;
			ct.alpha = sel ? 1 : 0.78;
			var ic = catIcons.members[i];
			if (ic != null)
			{
				ic.y = ct.y + 3;
				ic.color = sel ? MD3Theme.primary : MD3Theme.onSurfaceVariant;
				ic.alpha = sel ? 1 : 0.7;
			}
		}

		// ===== 触控 =====
		#if mobile
		handleOptionsTouch();
		handleCategoryTouch();
		handleBackTouch();
		handleResetTouch();
		handleBgImportTouch();
		#else
		handleMouseMenu();
		#end

		// ===== 键盘/手柄 =====
		if (nextAccept <= 0)
		{
			if (controls.UI_UP_P) { changeSelection(-1); nextAccept = 3; }
			if (controls.UI_DOWN_P) { changeSelection(1); nextAccept = 3; }

			if (curOption != null)
			{
				if (curOption.type == 'bool')
				{
					if (controls.ACCEPT || touchAcceptFlag) { touchAcceptFlag = false; acceptOption(); }
				}
				else if (curOption.type == 'string' || curOption.type == 'int' || curOption.type == 'float' || curOption.type == 'percent')
				{
					if (controls.UI_LEFT_P) { stepValue(-1); nextAccept = 2; }
					else if (controls.UI_RIGHT_P || touchValueFlag != 0) { touchValueFlag = 0; stepValue(1); nextAccept = 2; }
					else if ((controls.UI_LEFT || controls.UI_RIGHT) && (curOption.type == 'int' || curOption.type == 'float' || curOption.type == 'percent'))
					{
						holdTime += elapsed;
						if (holdTime > 0.35) { holdTime = 0; stepValue(controls.UI_LEFT ? -1 : 1); nextAccept = 2; }
					}
					else holdTime = 0;
					if (controls.ACCEPT || touchAcceptFlag) { touchAcceptFlag = false; stepValue(1); }
				}
			}

			if (controls.RESET) resetOption();

			if (controls.ACCEPT || touchAcceptFlag)
			{
				touchAcceptFlag = false;
				var cat:String = allCats[curCat];
				if (isSpecial(cat)) openSpecial(cat);
				else acceptOption();
			}
		}
		if (nextAccept > 0) nextAccept -= 1;

		if (controls.BACK) goBack();
	}

	// ==================== 返回按钮 ====================

	function goBack():Void
	{
		ClientPrefs.saveSettings();
		FlxG.sound.play(Paths.sound('cancelMenu'));
		if (onPlayState)
		{
			// 从暂停页打开的设置: PlayState 已被销毁, 返回 = 重新开始这首歌(与原版一致)
			StageData.loadDirectory(PlayState.SONG);
			LoadingState.loadAndSwitchState(new PlayState());
			FlxG.sound.music.volume = 0;	// 静音设置页残留的暂停音乐, 等 PlayState 自己开曲
		}
		else
		{
			MusicBeatState.switchState(new MainMenuState());	// 音乐恢复由 destroy() 处理
		}
	}

	#if mobile
	/** 触控: 点开关直接切换; 点选项行=选中并直接动作(bool切换/字符串换值); 数值行交给滑条拖动 */
	function handleOptionsTouch():Void
	{
		for (touch in FlxG.touches.list)
		{
			// 只接右侧选项区, 左侧分类交给 handleCategoryTouch
			if (touch.justPressed && optTouchId == -1 && touch.x >= leftX + leftW)
			{
				optTouchId = touch.touchPointID;
				optStartY = touch.y;
				optLastY = touch.y;
				optMoved = false;
			}
			else if (touch.touchPointID == optTouchId)
			{
				if (touch.pressed)
				{
					if (!optMoved && Math.abs(touch.y - optStartY) > 24) optMoved = true;
					if (optMoved)
					{
						while (touch.y - optLastY > 55) { optLastY += 55; if (nextAccept <= 0) changeSelection(1); }
						while (optLastY - touch.y > 55) { optLastY -= 55; if (nextAccept <= 0) changeSelection(-1); }
					}
				}
				else if (touch.justReleased)
				{
					if (!optMoved) handleOptionTap(touch.x, touch.y);
					optTouchId = -1;
				}
			}
		}

		if (optTouchId != -1)
		{
			var still:Bool = false;
			for (t in FlxG.touches.list)
				if (t.touchPointID == optTouchId && (t.pressed || t.justPressed)) { still = true; break; }
			if (!still) { optTouchId = -1; optMoved = false; }
		}
	}

	/** 点按: 开关直接切换, 选项行选中并直接动作 */
	function handleOptionTap(tx:Float, ty:Float):Void
	{
		for (i in 0...switches.length)
		{
			var sw = switches[i];
			if (sw == null || !sw.visible) continue;
			if (hitBox(tx, ty, sw.x, sw.y, 64, 32, 10))
			{
				if (i != curSelected && nextAccept <= 0) changeSelection(i - curSelected);
				sw.toggle();
				return;
			}
		}
		for (i in 0...optionCards.length)
		{
			var card = optionCards[i];
			if (card == null || !card.visible) continue;
			if (hitBox(tx, ty, card.x, card.y, card.width, card.height))
			{
				if (i != curSelected && nextAccept <= 0) changeSelection(i - curSelected);
				var opt = optionsArray[i];
				if (opt != null && nextAccept <= 0)
				{
					if (opt.type == 'bool') acceptOption();
					else if (opt.type == 'string') stepValue(1);
				}
				return;
			}
		}
	}

	function hitBox(tx:Float, ty:Float, sx:Float, sy:Float, w:Float, h:Float, pad:Float = 6):Bool
	{
		return tx >= sx - pad && tx <= sx + w + pad && ty >= sy - pad && ty <= sy + h + pad;
	}

	function overReset(tx:Float, ty:Float):Bool
	{
		return tx >= resetBtn.x - 8 && tx <= resetBtn.x + resetBtn.width + 8
			&& ty >= resetBtn.y - 8 && ty <= resetBtn.y + resetBtn.height + 8;
	}

	function handleResetTouch():Void
	{
		for (touch in FlxG.touches.list)
		{
			if (touch.justPressed && overReset(touch.x, touch.y))
			{
				resetPressId = touch.touchPointID;
				resetPressed = true;
			}
			else if (resetPressId != -1 && touch.touchPointID == resetPressId)
			{
				if (touch.pressed) resetPressed = overReset(touch.x, touch.y);
				if (touch.justReleased)
				{
					if (overReset(touch.x, touch.y)) resetOption();
					resetPressId = -1;
					resetPressed = false;
				}
			}
		}
		if (resetPressId != -1)
		{
			var still:Bool = false;
			for (t in FlxG.touches.list)
				if (t.touchPointID == resetPressId && (t.pressed || t.justPressed)) { still = true; break; }
			if (!still) { resetPressId = -1; resetPressed = false; }
		}
		resetBtn.alpha = resetPressed ? 0.7 : 1;
		resetIcon.alpha = resetPressed ? 0.7 : 1;
	}
	#end

	// ==================== 导入背景按钮 ====================

	#if mobile
	function overBgImport(tx:Float, ty:Float):Bool
	{
		return tx >= bgImportBtn.x - 8 && tx <= bgImportBtn.x + bgImportBtn.width + 8
			&& ty >= bgImportBtn.y - 8 && ty <= bgImportBtn.y + bgImportBtn.height + 8;
	}

	function handleBgImportTouch():Void
	{
		for (touch in FlxG.touches.list)
		{
			if (touch.justPressed && overBgImport(touch.x, touch.y))
			{
				bgImportPressId = touch.touchPointID;
				bgImportPressed = true;
			}
			else if (bgImportPressId != -1 && touch.touchPointID == bgImportPressId)
			{
				if (touch.pressed) bgImportPressed = overBgImport(touch.x, touch.y);
				if (touch.justReleased)
				{
					if (overBgImport(touch.x, touch.y)) browseBackground();
					bgImportPressId = -1;
					bgImportPressed = false;
				}
			}
		}
		if (bgImportPressId != -1)
		{
			var still:Bool = false;
			for (t in FlxG.touches.list)
				if (t.touchPointID == bgImportPressId && (t.pressed || t.justPressed)) { still = true; break; }
			if (!still) { bgImportPressId = -1; bgImportPressed = false; }
		}
		bgImportBtn.alpha = bgImportPressed ? 0.7 : 1;
		bgImportIcon.alpha = bgImportPressed ? 0.7 : 1;
	}
	#end

	static var bgImportBusy:Bool = false;

	function browseBackground():Void
	{
		if (bgImportBusy) return;
		bgImportBusy = true;
		var imgFilter:FileFilter = new FileFilter('图片', '*.png;*.jpg;*.jpeg');
		_bgFile = new FileReference();
		_bgFile.addEventListener(Event.SELECT, onBgPicked);
		_bgFile.addEventListener(Event.CANCEL, onBgCancel);
		_bgFile.addEventListener(IOErrorEvent.IO_ERROR, onBgError);
		if (!_bgFile.browse([imgFilter]))
		{
			bgImportBusy = false;
			_bgFile = null;
		}
	}

	function onBgPicked(_:Event):Void
	{
		bgImportBusy = false;
		if (_bgFile == null) return;
		var bytes:haxe.io.Bytes = null;
		// 桌面 FileDialog 只填 __path 不会自动 load 到 data 字段; 直接按路径读文件, 兼容手机 data 读取
		#if sys
		if (_bgFile.__path != null && sys.FileSystem.exists(_bgFile.__path))
		{
			try { bytes = sys.io.File.getBytes(_bgFile.__path); } catch(e:Dynamic) {}
		}
		#end
		if (bytes == null) bytes = _bgFile.data;
		if (bytes == null)
		{
			_bgFile = null;
			showImportAlert('导入失败', '没有读到图片数据，请重试。');
			return;
		}
		try
		{
			// StorageSystem.getDirectory() 在桌面返回 Sys.getCwd() (末尾无斜杠), 用 Path.join 正确拼接
			var baseDir:String = mobile.backend.StorageSystem.getDirectory();
			var dir:String = haxe.io.Path.join([baseDir, 'backgrounds']);
			if (!sys.FileSystem.exists(dir)) sys.FileSystem.createDirectory(dir);
			var target:String = haxe.io.Path.join([dir, 'menu.png']);
			sys.io.File.saveBytes(target, bytes);
			Paths.resetCustomBackground();
			// resetCustomBackground 会销毁旧贴图, 当前界面的 bg 精灵还引用着它 ——
			// 不重新加载的话下一帧绘制就是空贴图, 直接崩在 FlxDrawQuadsItem.render
			var newBg = Paths.menuBackground();
			if (newBg != null)
			{
				bg.loadGraphic(newBg);
				bg.antialiasing = ClientPrefs.data.antialiasing;
				Paths.fitBackground(bg);
			}
			_bgFile = null;
			showImportAlert('导入成功', '背景已更新，返回主菜单即可看到新背景。\n删除游戏目录下 backgrounds/menu.png 可恢复默认。');
		}
		catch (e:Dynamic)
		{
			_bgFile = null;
			showImportAlert('导入失败', '写入文件出错：' + e);
		}
	}

	function showImportAlert(title:String, message:String):Void
	{
		// 引擎内报错界面(保存日志/返回主菜单), 不再用系统弹窗
		try { backend.ErrorReport.show(title, message); } catch(e:Dynamic) {}
	}

	function onBgCancel(_:Event):Void
	{
		bgImportBusy = false;
		_bgFile = null;
	}

	function onBgError(_:Event):Void
	{
		bgImportBusy = false;
		_bgFile = null;
		showImportAlert('导入失败', '读取文件出错。');
	}

	#if mobile
	function overBack(tx:Float, ty:Float):Bool
	{
		return tx >= backBtn.x - 8 && tx <= backBtn.x + backBtn.width + 8
			&& ty >= backBtn.y - 8 && ty <= backBtn.y + backBtn.height + 8;
	}

	function handleBackTouch():Void
	{
		for (touch in FlxG.touches.list)
		{
			if (touch.justPressed && overBack(touch.x, touch.y))
			{
				backPressId = touch.touchPointID;
				backPressed = true;
			}
			else if (backPressId != -1 && touch.touchPointID == backPressId)
			{
				if (touch.pressed) backPressed = overBack(touch.x, touch.y);
				if (touch.justReleased)
				{
					if (overBack(touch.x, touch.y)) goBack();
					backPressId = -1;
					backPressed = false;
				}
			}
		}
		if (backPressId != -1)
		{
			var still:Bool = false;
			for (t in FlxG.touches.list)
				if (t.touchPointID == backPressId && (t.pressed || t.justPressed)) { still = true; break; }
			if (!still) { backPressId = -1; backPressed = false; }
		}
		backBtn.alpha = backPressed ? 0.7 : 1;
		backIcon.alpha = backPressed ? 0.7 : 1;
	}
	#end

	#if mobile
	function handleCategoryTouch():Void
	{
		for (touch in FlxG.touches.list)
		{
			if (touch.justPressed)
			{
				touchTracking = true;
				touchStartY = touch.y;
			}
			else if (touch.justReleased && touchTracking)
			{
				touchTracking = false;
				if (Math.abs(touch.y - touchStartY) < 24)
				{
					for (i in 0...catTexts.members.length)
					{
						var ct = catTexts.members[i];
						if (ct == null) continue;
						var cy:Float = ct.y + ct.height / 2;
						if (touch.y >= cy - 26 && touch.y <= cy + 26 && touch.x >= leftX && touch.x <= leftX + leftW)
						{
							if (i != curCat) { FlxG.sound.play(Paths.sound('scrollMenu'), 0.6); switchCategory(i); }
							else if (isSpecial(allCats[i])) openSpecial(allCats[i]);
							break;
						}
					}
				}
			}
		}
	}
	#end

	#if !mobile
	var _mouseDragSlider:MD3Slider = null;
	var _mouseAdjustCooldown:Float = 0;

	function handleMouseMenu():Void
	{
		backend.PcMouseMenu.ensureMouseActive();
		FlxG.mouse.visible = true;
		_mouseAdjustCooldown = Math.max(0, _mouseAdjustCooldown - FlxG.elapsed);

		var refSpr:FlxSprite = (optionCards.length > 0 && optionCards[0] != null) ? optionCards[0] : backBtn;
		var p:flixel.math.FlxPoint = backend.PcMouseMenu.screenPos(refSpr);
		var mx:Float = p.x;
		var my:Float = p.y;

		// 滑条拖动(优先于行选中)
		if (_mouseDragSlider != null)
		{
			if (!FlxG.mouse.pressed)
				_mouseDragSlider = null;
			else
			{
				_mouseDragSlider.applyFromTouch(mx);
				return;
			}
		}

		if (FlxG.mouse.justPressed)
		{
			// 顶部右侧按钮: 返回 / 导入背景 / 重置当前项
			if (backend.PcMouseMenu.overPos(mx, my, backBtn)) { goBack(); return; }
			if (backend.PcMouseMenu.overPos(mx, my, resetBtn)) { resetOption(); return; }
			if (bgImportBtn != null && backend.PcMouseMenu.overPos(mx, my, bgImportBtn)) { browseBackground(); return; }

			// 左侧分类
			if (catTexts != null)
			{
				for (i in 0...catTexts.members.length)
				{
					var ct = catTexts.members[i];
					if (ct == null || !ct.visible) continue;
					if (mx >= leftX - 6 && mx <= leftX + leftW + 6 && my >= ct.y - 10 && my <= ct.y + ct.height + 10)
					{
						FlxG.sound.play(Paths.sound('scrollMenu'), 0.6);
						switchCategory(i);
						return;
					}
				}
			}

			// 右侧选项行
			for (i in 0...optionCards.length)
			{
				var card:FlxSprite = optionCards[i];
				if (card == null || !card.visible) continue;
				if (!backend.PcMouseMenu.overPos(mx, my, card, 4)) continue;

				if (nextAccept > 0) return;
				if (i != curSelected) changeSelection(i - curSelected);

				// 滑条区域命中: 开始拖动滑条
				if (sliders != null && i < sliders.length && sliders[i] != null)
				{
					var sl:MD3Slider = sliders[i];
					var cy:Float = sl.y + 5;
					if (mx >= sl.x - 24 && mx <= sl.x + 304 && my >= cy - 26 && my <= cy + 26)
					{
						_mouseDragSlider = sl;
						sl.applyFromTouch(mx);
						return;
					}
				}
				// 开关区域命中: 直接 toggle
				if (switches != null && i < switches.length && switches[i] != null)
				{
					var sw = switches[i];
					if (mx >= sw.x - 10 && mx <= sw.x + 74 && my >= sw.y - 10 && my <= sw.y + 42)
					{
						acceptOption();
						return;
					}
				}

				var opt:Option = (i < optionsArray.length) ? optionsArray[i] : null;
				if (opt != null)
				{
					if (opt.type == 'bool') acceptOption();
					else if (opt.type == 'string') stepValue(1);
					else if (opt.type == 'int' || opt.type == 'float' || opt.type == 'percent')
						stepValue((mx < card.x + card.width * 0.5) ? -1 : 1);
				}
				return;
			}
		}
		else if (FlxG.mouse.pressed)
		{
			// 鼠标按住左右方向微调数值
			var curOpt:Option = optionsArray[curSelected];
			if (_mouseAdjustCooldown <= 0 && curOpt != null
				&& (curOpt.type == 'int' || curOpt.type == 'float' || curOpt.type == 'percent'))
			{
				for (i in 0...optionCards.length)
				{
					var card:FlxSprite = optionCards[i];
					if (card != null && card.visible && i == curSelected && backend.PcMouseMenu.overPos(mx, my, card, 4))
					{
						stepValue((mx < card.x + card.width * 0.5) ? -1 : 1);
						_mouseAdjustCooldown = 0.15;
						return;
					}
				}
			}
		}
		else if (FlxG.mouse.justMoved && nextAccept <= 0)
		{
			// 悬停高亮选项行
			for (i in 0...optionCards.length)
			{
				var card:FlxSprite = optionCards[i];
				if (card == null || !card.visible) continue;
				if (backend.PcMouseMenu.overPos(mx, my, card, 2))
				{
					if (i != curSelected) changeSelection(i - curSelected);
					return;
				}
			}
		}
	}
	#end

	override function destroy():Void
	{
		ClientPrefs.saveSettings();
		if (changedMusic && !onPlayState) FlxG.sound.playMusic(Paths.music('freakyMenu'), 1, true);
		super.destroy();
	}
}
