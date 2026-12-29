package states;

import flixel.math.FlxRect;
import flixel.util.FlxSort;
import ui.md3.FrostPanel;
import ui.md3.MD3Rounded;
import ui.md3.MD3Theme;
import ui.md3.MD3Page;

#if ACHIEVEMENTS_ALLOWED
/**
 * 成就页 (MD3): 版式/动画与选曲、制作组页保持一致 ——
 *   左 = 成就卡片列表(已解锁/进度 + 颜色条 + 错峰淡入 + 位置标记)
 *   右 = 详情面板(名字/说明/进度条/重置按钮)
 * 操作: 上下键或滑动切换, R/重置按钮清空进度, ESC 或左上角返回.
 */
class AchievementsMenuState extends MusicBeatState
{
	public var curSelected:Int = 0;
	public var options:Array<Dynamic> = [];

	// ===== 布局(与 Freeplay 同一套) =====
	var listX:Float = 36;
	var rowW:Float = 764;
	var rowH:Float = 58;
	var rowGap:Float = 10;
	var listY:Float = 232;
	var listTop:Float = 92;
	var listBottom:Float = 644;
	var _drawDistance:Int = 4;

	var panelX:Float = 830;
	var panelW:Float = 414;
	var panelH:Float = 584;
	var panelY:Float = 100;

	var cards:Array<FlxSprite> = [];
	var rowName:Array<FlxText> = [];
	var rowStatus:Array<FlxText> = [];
	var rowBar:Array<FlxSprite> = [];
	var rowK:Array<Float> = [];
	var rowDelay:Array<Float> = [];
	var rowSeen:Array<Bool> = [];

	var lerpSelected:Float = 0;
	var listAccent:FlxSprite;
	var accentPulse:Float = 0;

	// ===== 顶部 =====
	var backBtn:FlxSprite;
	var backIcon:FlxSprite;
	var titleText:FlxText;
	var titleLine:FlxSprite;
	var hintText:FlxText;

	// ===== 详情面板 =====
	var panelCard:FlxSprite;
	var detailName:FlxText;
	var detailDesc:FlxText;
	var progressLabel:FlxText;
	var progressValue:FlxText;
	var barTrack:FlxSprite;
	var barFill:FlxSprite;
	var barRect:FlxRect;
	var barW:Float = 334;
	var barH:Float = 10;
	var barK:Float = 0;
	var barTarget:Float = 0;
	var resetBtn:FlxSprite;
	var resetText:FlxText;
	var tipText:FlxText;
	var panelDivider:FlxSprite;
	var panelSprites:Array<FlxSprite> = [];
	var panelTexts:Array<FlxText> = [];
	var panelK:Float = 0;
	var detK:Float = 1;

	var bg:FlxSprite;
	var goingBack:Bool = false;

	inline function stride():Float return rowH + rowGap;

	override function create():Void
	{
		Paths.clearStoredMemory();
		Paths.clearUnusedMemory();

		#if DISCORD_ALLOWED
		DiscordClient.changePresence("Achievements Menu", null);
		#end

		// 成就列表(隐藏且未解锁的不显示)
		for (achievement => data in Achievements.achievements)
		{
			var unlocked:Bool = Achievements.isUnlocked(achievement);
			if (data.hidden != true || unlocked)
				options.push(makeAchievement(achievement, data, unlocked, data.mod));
		}
		options.sort(sortByID);
		if (curSelected >= options.length) curSelected = 0;

		// ===== 背景 =====
		var __bgG = Paths.menuBackground();
		bg = new FlxSprite().loadGraphic(__bgG != null ? __bgG : Paths.image('menuBG'));
		bg.antialiasing = ClientPrefs.data.antialiasing;
		Paths.fitBackground(bg);
		add(bg);

		var shade:FlxSprite = new FlxSprite().makeGraphic(1, 1, MD3Theme.surface);
		shade.scale.set(FlxG.width + 10, FlxG.height + 10);
		shade.updateHitbox();
		shade.screenCenter();
		shade.scrollFactor.set();
		shade.alpha = FrostPanel.shadeAlpha(0.7);
		add(shade);

		// ===== 顶部标题 =====
		var header = MD3Page.compactHeader(this, '成就');
		backBtn = header.bg;
		backIcon = header.icon;
		titleText = header.title;

		var unlockedN:Int = 0;
		for (o in options) if (o.unlocked) unlockedN++;
		hintText = new FlxText(36, 62, 0, '共 ' + options.length + ' 个 · 已解锁 ' + unlockedN + ' · 上下滑动切换', MD3Theme.TYPE_LABEL);
		hintText.setFormat(Paths.font('zhongwen.ttf'), MD3Theme.TYPE_LABEL, MD3Theme.onSurfaceVariant);
		hintText.alpha = 0.9;
		add(hintText);

		// ===== 列表 =====
		rowK = [for (i in 0...options.length) 0.0];
		rowDelay = [for (i in 0...options.length) 0.0];
		rowSeen = [for (i in 0...options.length) false];

		listAccent = new FlxSprite(listX - 16, listY + (rowH - 44) / 2);
		listAccent.pixels = MD3Rounded.createBitmap(4, 44, 2);
		listAccent.color = MD3Theme.primary;
		listAccent.origin.set(2, 22);
		add(listAccent);

		for (i in 0...options.length)
		{
			var opt = options[i];
			var cy:Float = listY + i * stride();

			var card:FlxSprite = new FlxSprite(listX, cy);
			card.pixels = FrostPanel.skin(rowW, rowH, 14);
			card.color = MD3Theme.surfaceContainer;
			card.alpha = 0;
			card.visible = card.active = false;
			add(card);
			cards.push(card);

			var bar:FlxSprite = new FlxSprite(listX + 16, cy + (rowH - 28) / 2);
			bar.pixels = MD3Rounded.createBitmap(4, 28, 2);
			bar.color = opt.unlocked ? MD3Theme.primary : MD3Theme.outline;
			bar.alpha = 0;
			bar.visible = false;
			add(bar);
			rowBar.push(bar);

			var nameT:FlxText = new FlxText(listX + 34, cy + 8, rowW - 200, opt.displayName, 20);
			nameT.setFormat(Paths.font('zhongwen.ttf'), 20, opt.unlocked ? MD3Theme.onSurface : MD3Theme.onSurfaceVariant);
			nameT.visible = nameT.active = false;
			add(nameT);
			rowName.push(nameT);

			var statusT:FlxText = new FlxText(listX + rowW - 224, cy + 19, 200, statusText(opt), 12);
			statusT.setFormat(Paths.font('zhongwen.ttf'), 12, opt.unlocked ? MD3Theme.primary : MD3Theme.onSurfaceVariant, RIGHT);
			statusT.visible = statusT.active = false;
			add(statusT);
			rowStatus.push(statusT);
		}

		// ===== 详情面板 =====
		panelCard = new FlxSprite(panelX, panelY);
		panelCard.pixels = FrostPanel.skin(panelW, panelH, 24);
		panelCard.color = MD3Theme.surfaceContainer;
		panelCard.alpha = 0;
		add(panelCard);
		panelSprites.push(panelCard);

		detailName = new FlxText(panelX + 16, panelY + 26, panelW - 32, '', 24);
		detailName.setFormat(Paths.font('zhongwen.ttf'), 24, MD3Theme.onSurface, CENTER);
		add(detailName);

		panelDivider = new FlxSprite(panelX + 26, panelY + 92).makeGraphic(Std.int(panelW - 52), 1, MD3Theme.outline);
		panelDivider.alpha = 0.32;
		add(panelDivider);

		var descLabel:FlxText = new FlxText(panelX + 16, panelY + 104, panelW - 32, '说明', 12);
		descLabel.setFormat(Paths.font('zhongwen.ttf'), 12, MD3Theme.onSurfaceVariant, CENTER);
		add(descLabel);
		panelTexts.push(descLabel);

		detailDesc = new FlxText(panelX + 26, panelY + 128, panelW - 52, '', 15);
		detailDesc.setFormat(Paths.font('zhongwen.ttf'), 15, MD3Theme.onSurface, CENTER);
		detailDesc.wordWrap = true;
		add(detailDesc);

		progressLabel = new FlxText(panelX + 40, panelY + 248, 120, '进度', 12);
		progressLabel.setFormat(Paths.font('zhongwen.ttf'), 12, MD3Theme.onSurfaceVariant);
		add(progressLabel);
		panelTexts.push(progressLabel);

		progressValue = new FlxText(panelX + 40, panelY + 246, barW, '', 13);
		progressValue.setFormat(Paths.font('zhongwen.ttf'), 13, MD3Theme.onSurface, RIGHT);
		add(progressValue);

		barTrack = new FlxSprite(panelX + 40, panelY + 272);
		barTrack.pixels = MD3Rounded.createBitmap(barW, barH, 5);
		barTrack.color = MD3Theme.surfaceContainerHigh;
		add(barTrack);
		panelSprites.push(barTrack);

		barFill = new FlxSprite(panelX + 40, panelY + 272);
		barFill.pixels = MD3Rounded.createBitmap(barW, barH, 5);
		barFill.color = MD3Theme.primary;
		barRect = FlxRect.get(0, 0, 0, barH);
		barFill.clipRect = barRect;
		add(barFill);
		panelSprites.push(barFill);

		tipText = new FlxText(panelX + 16, panelY + 462, panelW - 32, 'R 键 / 下方按钮 = 重置进度', MD3Theme.TYPE_LABEL);
		tipText.setFormat(Paths.font('zhongwen.ttf'), MD3Theme.TYPE_LABEL, MD3Theme.onSurfaceVariant, CENTER);
		tipText.alpha = 0.88;
		add(tipText);
		panelTexts.push(tipText);

		resetBtn = new FlxSprite(panelX + 16, panelY + 492);
		resetBtn.pixels = MD3Rounded.createBitmap(Std.int(panelW - 32), 64, 18);
		resetBtn.color = MD3Theme.surfaceContainerHigh;
		add(resetBtn);
		panelSprites.push(resetBtn);

		resetText = new FlxText(resetBtn.x, resetBtn.y + 20, panelW - 32, '重置进度', 20);
		resetText.setFormat(Paths.font('zhongwen.ttf'), 20, MD3Theme.onSurface, CENTER);
		add(resetText);
		panelTexts.push(resetText);

		lerpSelected = curSelected;
		refreshDetail();
		updateList(0);
		super.create();
	}

	function statusText(opt:Dynamic):String
	{
		if (opt.unlocked) return '已解锁';
		if (opt.maxProgress > 0)
			return CoolUtil.floorDecimal(opt.curProgress, opt.decProgress) + ' / ' + CoolUtil.floorDecimal(opt.maxProgress, opt.decProgress);
		return '未解锁';
	}

	function canReset(opt:Dynamic):Bool
	{
		return opt != null && (opt.unlocked || opt.curProgress > 0);
	}

	function refreshDetail():Void
	{
		if (options.length == 0) return;
		var opt = options[curSelected];
		detailName.text = opt.displayName;
		detailDesc.text = (opt.description != null) ? opt.description : '';

		var hasProgress:Bool = opt.maxProgress > 0;
		progressLabel.visible = progressValue.visible = barTrack.visible = barFill.visible = hasProgress;
		if (hasProgress)
		{
			progressValue.text = CoolUtil.floorDecimal(opt.curProgress, opt.decProgress) + ' / ' + CoolUtil.floorDecimal(opt.maxProgress, opt.decProgress);
			barTarget = Math.max(0, Math.min(1, opt.curProgress / opt.maxProgress));
		}
		else barTarget = 0;

		resetBtn.visible = resetText.visible = true;
		var can:Bool = canReset(opt);
		resetBtn.color = can ? MD3Theme.primaryContainer : MD3Theme.surfaceContainerHigh;
		resetText.color = can ? MD3Theme.onPrimaryContainer : MD3Theme.onSurfaceVariant;
		resetText.text = can ? '重置进度' : '暂无可重置';

		detK = 0.35;
	}

	// ===== 选择 =====
	function setSelected(i:Int):Void
	{
		if (i == curSelected || options.length == 0) return;
		curSelected = i;
		FlxG.sound.play(Paths.sound('scrollMenu'), 0.4);
		refreshDetail();
		accentPulse = 1;
	}

	function changeSelection(delta:Int):Void
	{
		if (options.length <= 1 || delta == 0) return;
		var i:Int = curSelected + delta;
		if (i < 0) i = options.length - 1;
		else if (i >= options.length) i = 0;
		setSelected(i);
	}

	function openReset():Void
	{
		if (options.length == 0 || subState != null) return;
		if (!canReset(options[curSelected]))
		{
			FlxG.sound.play(Paths.sound('cancelMenu'), 0.6);
			return;
		}
		openSubState(new ResetAchievementSubstate());
	}

	function goBack():Void
	{
		if (goingBack) return;
		goingBack = true;
		FlxG.sound.play(Paths.sound('cancelMenu'));
		MusicBeatState.switchState(new MainMenuState());
	}

	// 重置后由子状态回调: 刷新当前项
	public function refreshAfterReset():Void
	{
		var opt = options[curSelected];
		if (opt == null) return;
		rowName[curSelected].text = opt.displayName;
		rowName[curSelected].color = opt.unlocked ? MD3Theme.onSurface : MD3Theme.onSurfaceVariant;
		rowStatus[curSelected].text = statusText(opt);
		rowStatus[curSelected].color = opt.unlocked ? MD3Theme.primary : MD3Theme.onSurfaceVariant;
		rowBar[curSelected].color = opt.unlocked ? MD3Theme.primary : MD3Theme.outline;
		refreshDetail();
	}

	function updateList(elapsed:Float):Void
	{
		lerpSelected = FlxMath.lerp(curSelected, lerpSelected, Math.exp(-elapsed * 9.6));
		var st:Float = stride();
		for (i in 0...options.length)
		{
			var cy:Float = listY + (i - lerpSelected) * st;
			var inView:Bool = (cy >= listTop && cy + rowH <= listBottom);
			setRowVisible(i, inView);
			if (!inView) continue;

			var sel:Bool = (i == curSelected);
			cards[i].y = cy;
			rowName[i].y = cy + 8;
			rowStatus[i].y = cy + 19;
			if (rowBar[i] != null) rowBar[i].y = cy + (rowH - 28) / 2;

			if (rowDelay[i] > 0) rowDelay[i] -= elapsed;
			else if (rowK[i] < 1)
			{
				rowK[i] += (1 - rowK[i]) * (1 - Math.exp(-elapsed * 12));
				if (rowK[i] > 0.99) rowK[i] = 1;
			}
			var k:Float = rowK[i];

			var targetCol:Int = sel ? MD3Theme.primaryContainer : MD3Theme.surfaceContainer;
			cards[i].color = FlxColor.interpolate(cards[i].color, targetCol, 1 - Math.exp(-elapsed * 14));
			cards[i].alpha = (sel ? 1.0 : FrostPanel.cardAlpha(0.85)) * k;
			rowName[i].alpha = (sel ? 1 : 0.85) * k;
			rowStatus[i].alpha = (sel ? 0.9 : 0.55) * k;
			if (rowBar[i] != null) rowBar[i].alpha = (sel ? 1 : 0.45) * k;
		}
	}

	function setRowVisible(i:Int, v:Bool):Void
	{
		if (v && !cards[i].visible && !rowSeen[i])
		{
			rowSeen[i] = true;
			rowK[i] = 0;
			rowDelay[i] = Math.abs(i - curSelected) * 0.025;
		}
		cards[i].visible = cards[i].active = v;
		rowName[i].visible = rowName[i].active = v;
		rowStatus[i].visible = rowStatus[i].active = v;
		if (rowBar[i] != null)
		{
			rowBar[i].visible = v;
			rowBar[i].active = v;
		}
	}

	// ===== 更新 =====
	override function update(elapsed:Float):Void
	{
		if (FlxG.sound.music != null && FlxG.sound.music.volume < 0.7)
			FlxG.sound.music.volume += 0.5 * FlxG.elapsed;

		// 面板入场 / 详情淡入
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
		var swapA:Float = panelK * detK;
		detailName.alpha = swapA;
		detailDesc.alpha = swapA;
		progressValue.alpha = swapA;
		for (t in panelTexts)
			if (t != null) t.alpha = panelK;

		// 进度条缓动
		if (Math.abs(barK - barTarget) > 0.001)
		{
			barK = FlxMath.lerp(barK, barTarget, 1 - Math.exp(-elapsed * 10));
			barRect.width = barW * barK;
			barFill.clipRect = barRect;
		}

		// 选中位置标记脉冲
		if (accentPulse > 0)
		{
			accentPulse -= elapsed * 3.5;
			if (accentPulse < 0) accentPulse = 0;
			var sc:Float = 1 + 0.45 * accentPulse;
			listAccent.scale.set(sc, sc);
		}

		updateList(elapsed);

		if (!goingBack)
		{
			#if !mobile
			if (FlxG.mouse.wheel != 0
				&& FlxG.mouse.x >= listX && FlxG.mouse.x <= listX + rowW
				&& FlxG.mouse.y >= listTop && FlxG.mouse.y <= listBottom)
				changeSelection(FlxG.mouse.wheel > 0 ? -1 : 1);
			if (FlxG.mouse.justPressed) handleTap(FlxG.mouse.x, FlxG.mouse.y);
			#end
			if (options.length > 1)
			{
				if (controls.UI_UP_P || controls.UI_LEFT_P) changeSelection(-1);
				if (controls.UI_DOWN_P || controls.UI_RIGHT_P) changeSelection(1);
			}
			if (controls.RESET) openReset();
			if (controls.BACK) goBack();

			#if mobile
			handleTouch();
			#end
		}

		super.update(elapsed);
	}

	#if mobile
	var touchId:Int = -1;
	var touchStartY:Float = 0;
	var touchLastY:Float = 0;
	var touchMoved:Bool = false;

	function handleTouch():Void
	{
		for (touch in FlxG.touches.list)
		{
			if (touch.justPressed && touchId == -1)
			{
				touchId = touch.touchPointID;
				touchStartY = touchLastY = touch.y;
				touchMoved = false;
			}
			else if (touch.touchPointID == touchId)
			{
				if (touch.pressed)
				{
					if (!touchMoved && Math.abs(touch.y - touchStartY) > 24) touchMoved = true;
					if (touchMoved)
					{
						while (touch.y - touchLastY > 55) { touchLastY += 55; changeSelection(-1); }
						while (touchLastY - touch.y > 55) { touchLastY -= 55; changeSelection(1); }
					}
				}
				else if (touch.justReleased)
				{
					if (!touchMoved) handleTap(touch.x, touch.y);
					touchId = -1;
				}
			}
		}
		if (touchId != -1)
		{
			var still:Bool = false;
			for (t in FlxG.touches.list)
				if (t.touchPointID == touchId && (t.pressed || t.justPressed)) { still = true; break; }
			if (!still) touchId = -1;
		}
	}
	#end

	// Shared mouse/touch hit-test: PC builds must compile this path too.
	function handleTap(tx:Float, ty:Float):Void
	{
		if (tx >= backBtn.x - 8 && tx <= backBtn.x + backBtn.width + 8
			&& ty >= backBtn.y - 8 && ty <= backBtn.y + backBtn.height + 8)
		{
			goBack();
			return;
		}
		if (resetBtn.visible && tx >= resetBtn.x - 6 && tx <= resetBtn.x + resetBtn.width + 6
			&& ty >= resetBtn.y - 6 && ty <= resetBtn.y + resetBtn.height + 6)
		{
			openReset();
			return;
		}
		var st:Float = stride();
		for (i in 0...options.length)
		{
			var cy:Float = listY + (i - lerpSelected) * st;
			if (cy < listTop || cy + rowH > listBottom) continue;
			if (tx >= listX && tx <= listX + rowW && ty >= cy && ty <= cy + rowH)
			{
				setSelected(i);
				return;
			}
		}
	}

	function makeAchievement(achievement:String, data:Achievement, unlocked:Bool, mod:String = null)
	{
		return {
			name: achievement,
			displayName: unlocked ? data.name : '？？？',
			description: data.description,
			curProgress: data.maxScore > 0 ? Achievements.getScore(achievement) : 0,
			maxProgress: data.maxScore > 0 ? data.maxScore : 0,
			decProgress: data.maxScore > 0 ? data.maxDecimals : 0,
			unlocked: unlocked,
			ID: data.ID,
			mod: mod
		};
	}

	public static function sortByID(Obj1:Dynamic, Obj2:Dynamic):Int
		return FlxSort.byValues(FlxSort.ASCENDING, Obj1.ID, Obj2.ID);
}

/**
 * 重置成就确认框 (MD3): 半透明遮罩 + 毛玻璃卡片 + 两个圆角按钮
 */
class ResetAchievementSubstate extends MusicBeatSubstate
{
	var onYes:Bool = false;
	var yesBtn:FlxSprite;
	var noBtn:FlxSprite;
	var yesText:FlxText;
	var noText:FlxText;
	var card:FlxSprite;
	var inputDelay:Float = 0.22;
	var modalFinished:Bool = false;
	var pointerPoint:FlxPoint = FlxPoint.get();

	public function new()
	{
		super();

		var bg:FlxSprite = new FlxSprite().makeGraphic(FlxG.width, FlxG.height, FlxColor.BLACK);
		bg.alpha = 0;
		bg.scrollFactor.set();
		add(bg);
		FlxTween.tween(bg, {alpha: 0.6}, 0.25, {ease: FlxEase.quartInOut});

		var cardW:Float = 560;
		var cardH:Float = 300;
		var cx:Float = (FlxG.width - cardW) / 2;
		var cy:Float = (FlxG.height - cardH) / 2;

		card = new FlxSprite(cx, cy);
		card.pixels = FrostPanel.skin(cardW, cardH, 24);
		card.color = MD3Theme.surfaceContainerHigh;
		card.alpha = 0;
		card.scrollFactor.set();
		add(card);

		var title:FlxText = new FlxText(cx, cy + 28, cardW, '重置成就', 24);
		title.setFormat(Paths.font('zhongwen.ttf'), 24, MD3Theme.onSurface, CENTER);
		title.alpha = 0;
		title.scrollFactor.set();
		add(title);

		var state:AchievementsMenuState = cast FlxG.state;
		var achName:String = (state != null && state.options.length > 0) ? state.options[state.curSelected].displayName : '';
		var nameT:FlxText = new FlxText(cx + 24, cy + 84, cardW - 48, achName, 20);
		nameT.setFormat(Paths.font('zhongwen.ttf'), 20, MD3Theme.primary, CENTER);
		nameT.alpha = 0;
		nameT.scrollFactor.set();
		add(nameT);

		var ask:FlxText = new FlxText(cx + 24, cy + 122, cardW - 48, '确定要清空这个成就的进度吗？\n此操作不可恢复。', 14);
		ask.setFormat(Paths.font('zhongwen.ttf'), 14, MD3Theme.onSurfaceVariant, CENTER);
		ask.alpha = 0;
		ask.scrollFactor.set();
		add(ask);

		var btnW:Float = 220;
		var btnH:Float = 56;
		var gap:Float = 20;
		var totalW:Float = btnW * 2 + gap;
		var bx:Float = cx + (cardW - totalW) / 2;
		var by:Float = cy + 200;

		noBtn = new FlxSprite(bx, by);
		noBtn.pixels = MD3Rounded.createBitmap(Std.int(btnW), Std.int(btnH), 16);
		noBtn.color = MD3Theme.surfaceContainer;
		noBtn.alpha = 0;
		noBtn.scrollFactor.set();
		add(noBtn);
		noText = new FlxText(noBtn.x, noBtn.y + 16, btnW, '取消', 20);
		noText.setFormat(Paths.font('zhongwen.ttf'), 20, MD3Theme.onSurface, CENTER);
		noText.alpha = 0;
		noText.scrollFactor.set();
		add(noText);

		yesBtn = new FlxSprite(bx + btnW + gap, by);
		yesBtn.pixels = MD3Rounded.createBitmap(Std.int(btnW), Std.int(btnH), 16);
		yesBtn.color = MD3Theme.primary;
		yesBtn.alpha = 0;
		yesBtn.scrollFactor.set();
		add(yesBtn);
		yesText = new FlxText(yesBtn.x, yesBtn.y + 16, btnW, '重置', 20);
		yesText.setFormat(Paths.font('zhongwen.ttf'), 20, MD3Theme.onPrimary, CENTER);
		yesText.alpha = 0;
		yesText.scrollFactor.set();
		add(yesText);

		// 入场
		FlxTween.tween(card, {alpha: 0.95}, 0.2);
		FlxTween.tween(title, {alpha: 1}, 0.2);
		FlxTween.tween(nameT, {alpha: 1}, 0.2);
		FlxTween.tween(ask, {alpha: 1}, 0.2);
		FlxTween.tween(noBtn, {alpha: 1}, 0.2);
		FlxTween.tween(noText, {alpha: 1}, 0.2);
		FlxTween.tween(yesBtn, {alpha: 1}, 0.2);
		FlxTween.tween(yesText, {alpha: 1}, 0.2);
		refreshButtons();
	}

	override function update(elapsed:Float)
	{
		if (modalFinished) return;
		inputDelay -= elapsed;
		super.update(elapsed);
		if (inputDelay > 0) return;
		if (controls.BACK)
		{
			modalFinished = true;
			close();
			FlxG.sound.play(Paths.sound('cancelMenu'));
			return;
		}

		if (controls.UI_LEFT_P || controls.UI_RIGHT_P) toggle();
		if (controls.ACCEPT) { confirm(); return; }
		FlxG.mouse.getScreenPosition(FlxG.camera, pointerPoint);
		if (FlxG.mouse.justPressed)
		{
			if (hit(pointerPoint.x, pointerPoint.y, yesBtn)) { onYes = true; refreshButtons(); confirm(); return; }
			if (hit(pointerPoint.x, pointerPoint.y, noBtn)) { onYes = false; refreshButtons(); confirm(); return; }
		}
		for (touch in FlxG.touches.list)
		{
			if (!touch.justPressed) continue;
			touch.getScreenPosition(FlxG.camera, pointerPoint);
			if (hit(pointerPoint.x, pointerPoint.y, yesBtn)) { onYes = true; refreshButtons(); confirm(); return; }
			if (hit(pointerPoint.x, pointerPoint.y, noBtn)) { onYes = false; refreshButtons(); confirm(); return; }
		}
	}

	function toggle():Void
	{
		onYes = !onYes;
		refreshButtons();
		FlxG.sound.play(Paths.sound('scrollMenu'), 0.5);
	}

	function refreshButtons():Void
	{
		yesBtn.color = onYes ? MD3Theme.primary : MD3Theme.surfaceContainerHigh;
		yesText.color = onYes ? MD3Theme.onPrimary : MD3Theme.onSurfaceVariant;
		noBtn.color = onYes ? MD3Theme.surfaceContainerHigh : MD3Theme.primary;
		noText.color = onYes ? MD3Theme.onSurfaceVariant : MD3Theme.onPrimary;
	}

	function confirm():Void
	{
		if (modalFinished) return;
		modalFinished = true;
		if (onYes)
		{
			var state:AchievementsMenuState = cast FlxG.state;
			if (state != null && state.options.length > 0)
			{
				var option:Dynamic = state.options[state.curSelected];
				Achievements.variables.remove(option.name);
				Achievements.achievementsUnlocked.remove(option.name);
				option.unlocked = false;
				option.curProgress = 0;
				option.displayName = '？？？';
				Achievements.save();
				FlxG.save.flush();
				state.refreshAfterReset();
			}
			FlxG.sound.play(Paths.sound('cancelMenu'));
		}
		close();
	}

	override function destroy():Void
	{
		pointerPoint.put();
		super.destroy();
	}

	inline function hit(tx:Float, ty:Float, b:FlxSprite):Bool
	{
		return b != null && b.visible && tx >= b.x - 6 && tx <= b.x + b.width + 6 && ty >= b.y - 6 && ty <= b.y + b.height + 6;
	}
}
#end
