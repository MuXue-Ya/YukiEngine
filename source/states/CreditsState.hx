package states;

import ui.md3.FrostPanel;
import ui.md3.MD3Rounded;
import ui.md3.MD3Theme;
import ui.md3.MD3Page;

/**
 * 制作组 (MD3): 版式/动画与选曲页(FreeplayState)完全一致 ——
 *   左 = 名单卡片列表(选中行固定停靠 + 左侧色条 + 错峰淡入 + 位置标记)
 *   右 = 详情面板(名字/职责/链接 + 打开主页按钮), 不带头像
 * 操作: 上下键或滑动选人, 回车/再点一次打开链接, ESC 或左上角返回.
 */
class CreditsState extends MusicBeatState
{
	var creditsStuff:Array<Array<String>> = [];

	// ===== 布局(与 FreeplayState 同一套数字) =====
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

	// 渲染顺序: 空行丢掉, 组标题保留(只画文字不画卡片)
	var order:Array<Int> = [];
	var isHeader:Array<Bool> = [];

	var cards:Array<FlxSprite> = [];
	var nameTexts:Array<FlxText> = [];
	var subTexts:Array<FlxText> = [];
	var rowBar:Array<FlxSprite> = [];
	var rowK:Array<Float> = [];
	var rowDelay:Array<Float> = [];
	var rowSeen:Array<Bool> = [];

	var curSelected:Int = -1;	// creditsStuff 下标
	var selOrder:Int = 0;		// 在 order 里的位置
	var lerpSelected:Float = 0;
	var holdTime:Float = 0;
	var quitting:Bool = false;

	// ===== 顶部 =====
	var backBtn:FlxSprite;
	var backIcon:FlxSprite;
	var titleText:FlxText;
	var titleLine:FlxSprite;
	var hintText:FlxText;
	var listAccent:FlxSprite;
	var accentPulse:Float = 0;

	// ===== 详情面板 =====
	var panelCard:FlxSprite;
	var detailName:FlxText;
	var detailRole:FlxText;
	var detailLink:FlxText;
	var openBtn:FlxSprite;
	var openText:FlxText;
	var tipText:FlxText;
	var panelDivider:FlxSprite;
	var panelSprites:Array<FlxSprite> = [];
	var panelTexts:Array<FlxText> = [];
	var panelK:Float = 0;
	var detK:Float = 1;

	var bg:FlxSprite;

	inline function stride():Float return rowH + rowGap;

	override function create():Void
	{
		#if DISCORD_ALLOWED
		DiscordClient.changePresence("In the Menus", null);
		#end

		persistentUpdate = true;

		// ===== YukiEngine 制作组永远放最前面（即使有 mod 名单） =====
		creditsStuff.push(['YukiEngine 制作组']);
		creditsStuff.push(['慕雪',				'',					'YukiEngine 移植作者\n策划 / 程序 / UI 设计',	'https://github.com/MuXue-Ya/YukiEngine',	'CBA7F6']);
		creditsStuff.push(['DeepSeek',			'',					'AI 编程助手\n代码与性能优化协助',			'',											'4D6BFE']);
		creditsStuff.push(['GPT',				'',					'AI 编程助手\n代码与界面方案协助',			'',											'10A37F']);
		creditsStuff.push(['']);

		// ===== 模组制作名单 =====
		#if MODS_ALLOWED
		for (mod in Mods.parseList().enabled) pushModCreditsToList(mod);
		#end

		var defaultList:Array<Array<String>> = [ //名称 - 图标名 - 职责 - 链接 - 主题色
			['FNF 手机移植团队'],
			['StarNova',		'starnova',		'手机移植版主程序',		'https://youtube.com/@starnovaoficial', 		'AA4060'],
			['FNF BR',				'fnfbr',			'手机移植版主程序',						 'https://youtube.com/@fnf-br',		'A2DCF8'],
			['GaboXey',				'gaboxey',			'绘制制作组图标',						 'https://youtube.com/@gaboxey',		'775EF3'],
			[''],
			['Psych Engine 团队'],
			['Shadow Mario',		'shadowmario',		'Psych Engine 主程序与负责人',					 'https://ko-fi.com/shadowmario',		'444444'],
			['Riveren',				'riveren',			'Psych Engine 主美术 / 动画',						 'https://twitter.com/riverennn',		'14967B'],
			[''],
			['引擎前成员'],
			['bb-panzu',			'bb',				'Psych Engine 前程序员',							 'https://twitter.com/bbsub3',			'3E813A'],
			['shubs',				'',					'Psych Engine 前程序员\n（个人言行与项目无关）',	 '',									'A1A1A1'],
			[''],
			['引擎贡献者'],
			['CrowPlexus',			'crowplexus',		'输入系统 v3、大量协助与其他 PR',				 'https://twitter.com/crowplexus',		'A1A1A1'],
			['Keoiki',				'keoiki',			'音符溅射动画与拉丁字母',				 'https://twitter.com/Keoiki_',			'D2D2D2'],
			['SqirraRNG',			'sqirra',			'崩溃处理器与\n谱面编辑器波形基础代码', 'https://twitter.com/gedehari',		'E1843A'],
			['EliteMasterEric',		'mastereric',		'运行时着色器支持',									 'https://twitter.com/EliteMasterEric',	'FFBD40'],
			['PolybiusProxy',		'proxy',			'.MP4 视频加载库（hxCodec）',						 'https://twitter.com/polybiusproxy',	'DCD294'],
			['Tahir',				'tahir',			'实现与维护 SScript 及其他 PR',			 'https://twitter.com/tahirk618',		'A04397'],
			['iFlicky',				'flicky',			'Psync 与 Tea Time 作曲\n对白音效制作',	 'https://twitter.com/flicky_i',		'9E29CF'],
			['KadeDev',				'kade',				'修复谱面编辑器等问题及其他 PR',			 'https://twitter.com/kade0912',		'64A250'],
			['superpowers04',		'superpowers04',	'LuaJIT 分支',												 'https://twitter.com/superpowers04',	'B957ED'],
			['CheemsAndFriends',	'face',	'FlxAnimate 作者\n（图标之后补上，圣诞快乐！）',	 'https://twitter.com/CheemsnFriendos',	'A1A1A1'],
			[''],
			["FNF 原班人马"],
			['ninjamuffin99',		'ninjamuffin99',	'《Friday Night Funkin》程序员',						 'https://twitter.com/ninja_muffin99',	'CF2D2D'],
			['PhantomArcade',		'phantomarcade',	'《Friday Night Funkin》动画师',							 'https://twitter.com/PhantomArcade3K',	'FADC45'],
			['evilsk8r',			'evilsk8r',			'《Friday Night Funkin》美术',							 'https://twitter.com/evilsk8r',		'5ABD4B'],
			['kawaisprite',			'kawaisprite',		'《Friday Night Funkin》作曲',							 'https://twitter.com/kawaisprite',		'378FC7']
		];
		for (i in defaultList) creditsStuff.push(i);

		// ===== 渲染顺序 =====
		for (i in 0...creditsStuff.length)
		{
			var e = creditsStuff[i];
			if (e == null || e.length == 0 || e[0] == null || e[0].length == 0) continue;
			var header:Bool = unselectableCheck(i);
			order.push(i);
			isHeader.push(header);
			if (!header && curSelected < 0) curSelected = i;
		}
		if (curSelected < 0) curSelected = 0;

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

		// ===== 顶部标题(与选曲页同款) =====
		var header = MD3Page.compactHeader(this, '制作组');
		backBtn = header.bg;
		backIcon = header.icon;
		titleText = header.title;
		hintText = new FlxText(36, 62, 0, '', MD3Theme.TYPE_LABEL);
		hintText.setFormat(Paths.font('zhongwen.ttf'), MD3Theme.TYPE_LABEL, MD3Theme.onSurfaceVariant);
		hintText.alpha = 0.9;
		hintText.text = '共 ' + countEntries() + ' 人 · 上下滑动选人, 再点一次打开主页';
		add(hintText);

		// ===== 名单列表 =====
		rowK = [for (i in 0...order.length) 0.0];
		rowDelay = [for (i in 0...order.length) 0.0];
		rowSeen = [for (i in 0...order.length) false];

		listAccent = new FlxSprite(listX - 16, listY + (rowH - 44) / 2);
		listAccent.pixels = MD3Rounded.createBitmap(4, 44, 2);
		listAccent.color = MD3Theme.primary;
		listAccent.origin.set(2, 22);
		add(listAccent);

		for (oi in 0...order.length)
		{
			var idx:Int = order[oi];
			var e = creditsStuff[idx];
			var header:Bool = isHeader[oi];
			var cy:Float = listY + oi * stride();

			var card:FlxSprite = new FlxSprite(listX, cy);
			card.pixels = FrostPanel.skin(rowW, rowH, 14);
			card.color = MD3Theme.surfaceContainer;
			card.alpha = 0;
			card.visible = card.active = false;
			add(card);
			cards.push(card);

			var bar:FlxSprite = new FlxSprite(listX + 16, cy + (rowH - 28) / 2);
			bar.pixels = MD3Rounded.createBitmap(4, 28, 2);
			bar.color = safeColor(e);
			bar.alpha = 0;
			bar.visible = false;
			add(bar);
			rowBar.push(bar);

			var nameT:FlxText = new FlxText(listX + 34, cy + (header ? 18 : 8), rowW - 120, e[0], header ? 15 : 20);
			nameT.setFormat(Paths.font('zhongwen.ttf'), header ? 15 : 20,
				header ? MD3Theme.primary : MD3Theme.onSurface);
			nameT.visible = nameT.active = false;
			add(nameT);
			nameTexts.push(nameT);

			var subT:FlxText = new FlxText(listX + 34, cy + 31, rowW - 120, '', 11);
			subT.setFormat(Paths.font('zhongwen.ttf'), 11, MD3Theme.onSurfaceVariant);
			subT.visible = subT.active = false;
			if (!header)
			{
				var desc:String = (e[2] != null) ? e[2].split('\n')[0] : '';
				if (desc.length > 46) desc = desc.substr(0, 46) + '…';
				subT.text = desc;
			}
			add(subT);
			subTexts.push(subT);
		}

		// ===== 右侧详情面板(无头像, 与选曲页同尺寸) =====
		panelCard = new FlxSprite(panelX, panelY);
		panelCard.pixels = FrostPanel.skin(panelW, panelH, 24);
		panelCard.color = MD3Theme.surfaceContainer;
		panelCard.alpha = 0;
		add(panelCard);
		panelSprites.push(panelCard);

		detailName = new FlxText(panelX + 16, panelY + 26, panelW - 32, '', 26);
		detailName.setFormat(Paths.font('zhongwen.ttf'), 26, MD3Theme.onSurface, CENTER);
		add(detailName);

		panelDivider = new FlxSprite(panelX + 26, panelY + 92).makeGraphic(Std.int(panelW - 52), 1, MD3Theme.outline);
		panelDivider.alpha = 0.32;
		add(panelDivider);

		var roleLabel:FlxText = new FlxText(panelX + 16, panelY + 104, panelW - 32, '职责', 12);
		roleLabel.setFormat(Paths.font('zhongwen.ttf'), 12, MD3Theme.onSurfaceVariant, CENTER);
		add(roleLabel);
		panelTexts.push(roleLabel);

		detailRole = new FlxText(panelX + 26, panelY + 128, panelW - 52, '', 15);
		detailRole.setFormat(Paths.font('zhongwen.ttf'), 15, MD3Theme.onSurface, CENTER);
		detailRole.wordWrap = true;
		add(detailRole);

		detailLink = new FlxText(panelX + 26, panelY + 300, panelW - 52, '', 14);
		detailLink.setFormat(Paths.font('zhongwen.ttf'), 14, MD3Theme.primary, CENTER);
		detailLink.wordWrap = true;
		add(detailLink);

		tipText = new FlxText(panelX + 16, panelY + 462, panelW - 32, '回车 / 再点一次 = 打开链接', MD3Theme.TYPE_LABEL);
		tipText.setFormat(Paths.font('zhongwen.ttf'), MD3Theme.TYPE_LABEL, MD3Theme.onSurfaceVariant, CENTER);
		tipText.alpha = 0.88;
		add(tipText);
		panelTexts.push(tipText);

		openBtn = new FlxSprite(panelX + 16, panelY + 492);
		openBtn.pixels = MD3Rounded.createBitmap(Std.int(panelW - 32), 64, 18);
		openBtn.color = MD3Theme.primary;
		add(openBtn);
		panelSprites.push(openBtn);

		openText = new FlxText(openBtn.x, openBtn.y + 18, panelW - 32, '打开主页', 22);
		openText.setFormat(Paths.font('zhongwen.ttf'), 22, MD3Theme.onPrimary, CENTER);
		add(openText);
		panelTexts.push(openText);

		// 初始选中
		selOrder = Math.round(Math.max(0, order.indexOf(curSelected)));
		lerpSelected = selOrder;
		refreshDetail();
		updateList(0);
		super.create();
	}

	// 模组 credits 行字段可能不全, 统一兜底取色
	function safeColor(e:Array<String>):Int
	{
		var str:String = (e != null && e.length > 4 && e[4] != null) ? e[4] : 'A1A1A1';
		try
		{
			return CoolUtil.colorFromString(str);
		}
		catch (err:Dynamic)
		{
			return 0xFFA1A1A1;
		}
	}

	function countEntries():Int
	{
		var n:Int = 0;
		for (oi in 0...order.length) if (!isHeader[oi]) n++;
		return n;
	}

	// ===== 详情 =====
	function refreshDetail():Void
	{
		var e = creditsStuff[curSelected];
		if (e == null) return;
		detailName.text = (e[0] != null) ? e[0] : '';
		detailRole.text = (e[2] != null) ? e[2] : '';

		var link:String = (e.length > 3 && e[3] != null) ? e[3] : '';
		var hasLink:Bool = (link.length > 4);
		detailLink.visible = hasLink;
		detailLink.text = hasLink ? link : '';
		openBtn.color = hasLink ? MD3Theme.primary : MD3Theme.surfaceContainerHigh;
		openText.text = hasLink ? '打开主页' : '没有主页';
		openText.color = hasLink ? MD3Theme.onPrimary : MD3Theme.onSurfaceVariant;

		detK = 0.35;
	}

	// ===== 选择 =====
	function setSelected(i:Int):Void
	{
		if (i == curSelected) return;
		curSelected = i;
		// Math.max 返回 Float, 直接赋给 Int 会报 Float should be Int
		selOrder = order.indexOf(i);
		if (selOrder < 0) selOrder = 0;
		FlxG.sound.play(Paths.sound('scrollMenu'), 0.4);
		refreshDetail();
		accentPulse = 1;
	}

	function changeSelection(delta:Int):Void
	{
		if (delta == 0) return;
		var i:Int = curSelected;
		var guard:Int = 0;
		do
		{
			i += delta;
			if (i < 0) i = creditsStuff.length - 1;
			else if (i >= creditsStuff.length) i = 0;
			guard++;
		}
		while (unselectableCheck(i) && guard < creditsStuff.length);
		setSelected(i);
	}

	function openSelected():Void
	{
		var e = creditsStuff[curSelected];
		var link:String = (e != null && e.length > 3 && e[3] != null) ? e[3] : '';
		if (link.length > 4)
		{
			FlxG.sound.play(Paths.sound('confirmMenu'));
			CoolUtil.browserLoad(link);
		}
		else FlxG.sound.play(Paths.sound('cancelMenu'), 0.6);
	}

	function goBack():Void
	{
		if (quitting) return;
		quitting = true;
		FlxG.sound.play(Paths.sound('cancelMenu'));
		MusicBeatState.switchState(new MainMenuState());
	}

	// ===== 列表更新与动画(参数与选曲页一致) =====
	function updateList(elapsed:Float):Void
	{
		lerpSelected = FlxMath.lerp(selOrder, lerpSelected, Math.exp(-elapsed * 9.6));
		var st:Float = stride();
		for (oi in 0...order.length)
		{
			var cy:Float = listY + (oi - lerpSelected) * st;
			var inView:Bool = (cy >= listTop && cy + rowH <= listBottom);
			setRowVisible(oi, inView);
			if (!inView) continue;

			var header:Bool = isHeader[oi];
			var sel:Bool = (order[oi] == curSelected);
			cards[oi].y = cy;
			cards[oi].visible = !header;
			nameTexts[oi].y = cy + (header ? 18 : 8);
			subTexts[oi].y = cy + 31;
			if (rowBar[oi] != null) rowBar[oi].y = cy + (rowH - 28) / 2;

			// 错峰淡入
			if (rowDelay[oi] > 0) rowDelay[oi] -= elapsed;
			else if (rowK[oi] < 1)
			{
				rowK[oi] += (1 - rowK[oi]) * (1 - Math.exp(-elapsed * 12));
				if (rowK[oi] > 0.99) rowK[oi] = 1;
			}
			var k:Float = rowK[oi];

			if (!header)
			{
				var targetCol:Int = sel ? MD3Theme.primaryContainer : MD3Theme.surfaceContainer;
				cards[oi].color = FlxColor.interpolate(cards[oi].color, targetCol, 1 - Math.exp(-elapsed * 14));
				cards[oi].alpha = (sel ? 1.0 : FrostPanel.cardAlpha(0.85)) * k;
				nameTexts[oi].color = sel ? MD3Theme.onSurface : MD3Theme.onSurfaceVariant;
				nameTexts[oi].alpha = (sel ? 1 : 0.85) * k;
				subTexts[oi].alpha = (sel ? 0.85 : 0.5) * k;
				if (rowBar[oi] != null) rowBar[oi].alpha = (sel ? 1 : 0.45) * k;
			}
			else
			{
				nameTexts[oi].alpha = 0.9 * k;
				subTexts[oi].alpha = 0;
			}
		}
	}

	function setRowVisible(oi:Int, v:Bool):Void
	{
		if (v && !cards[oi].visible && !rowSeen[oi])
		{
			rowSeen[oi] = true;
			rowK[oi] = 0;
			rowDelay[oi] = Math.abs(oi - selOrder) * 0.025;
		}
		cards[oi].visible = cards[oi].active = v;
		nameTexts[oi].visible = nameTexts[oi].active = v;
		subTexts[oi].visible = subTexts[oi].active = v;
		if (rowBar[oi] != null)
		{
			rowBar[oi].visible = v;
			rowBar[oi].active = v;
		}
	}

	// ===== 更新 =====
	override function update(elapsed:Float):Void
	{
		if (FlxG.sound.music.volume < 0.7)
			FlxG.sound.music.volume += 0.5 * FlxG.elapsed;

		// 面板入场 / 详情淡入(速度与选曲页一致)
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
		detailRole.alpha = swapA;
		detailLink.alpha = swapA;
		for (t in panelTexts)
			if (t != null) t.alpha = panelK;

		// 选中位置标记脉冲
		if (accentPulse > 0)
		{
			accentPulse -= elapsed * 3.5;
			if (accentPulse < 0) accentPulse = 0;
			var sc:Float = 1 + 0.45 * accentPulse;
			listAccent.scale.set(sc, sc);
		}

		updateList(elapsed);

		if (!quitting)
		{
			#if !mobile
			if (FlxG.mouse.wheel != 0
				&& FlxG.mouse.x >= listX && FlxG.mouse.x <= listX + rowW
				&& FlxG.mouse.y >= listTop && FlxG.mouse.y <= listBottom)
				changeSelection(FlxG.mouse.wheel > 0 ? -1 : 1);
			if (FlxG.mouse.justPressed) handleTap(FlxG.mouse.x, FlxG.mouse.y);
			#end
			if (order.length > 1)
			{
				var shiftMult:Int = 1;
				if (FlxG.keys.pressed.SHIFT) shiftMult = 3;

				if (controls.UI_UP_P) { changeSelection(-shiftMult); holdTime = 0; }
				if (controls.UI_DOWN_P) { changeSelection(shiftMult); holdTime = 0; }

				if (controls.UI_DOWN || controls.UI_UP)
				{
					var checkLastHold:Int = Math.floor((holdTime - 0.5) * 10);
					holdTime += elapsed;
					var checkNewHold:Int = Math.floor((holdTime - 0.5) * 10);
					if (holdTime > 0.5 && checkNewHold - checkLastHold > 0)
						changeSelection((checkNewHold - checkLastHold) * (controls.UI_UP ? -shiftMult : shiftMult));
				}
			}

			if (controls.ACCEPT) openSelected();
			if (controls.BACK) goBack();

			#if mobile
			handleTouch();
			#end
		}

		super.update(elapsed);
	}

	#if mobile
	// 触控: 上下滑动逐项选人, 轻点 = 选中/打开(与选曲页同手感)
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
		if (hitBtn(tx, ty, openBtn))
		{
			openSelected();
			return;
		}
		var oi:Int = hitRow(tx, ty);
		if (oi >= 0 && !isHeader[oi])
		{
			if (order[oi] == curSelected) openSelected();
			else setSelected(order[oi]);
		}
	}

	inline function hitBtn(tx:Float, ty:Float, btn:FlxSprite):Bool
	{
		if (btn == null || !btn.visible) return false;
		return tx >= btn.x - 6 && tx <= btn.x + btn.width + 6 && ty >= btn.y - 6 && ty <= btn.y + btn.height + 6;
	}

	function hitRow(tx:Float, ty:Float):Int
	{
		if (tx < listX || tx > listX + rowW) return -1;
		var st:Float = stride();
		for (oi in 0...order.length)
		{
			var cy:Float = listY + (oi - lerpSelected) * st;
			if (cy < listTop || cy + rowH > listBottom) continue;
			if (ty >= cy && ty <= cy + rowH) return oi;
		}
		return -1;
	}

	#if MODS_ALLOWED
	function pushModCreditsToList(folder:String)
	{
		var creditsFile:String = null;
		if(folder != null && folder.trim().length > 0) creditsFile = Paths.mods(folder + '/data/credits.txt');
		else creditsFile = Paths.mods('data/credits.txt');

		if (FileSystem.exists(creditsFile))
		{
			var firstarray:Array<String> = File.getContent(creditsFile).split('\n');
			for(i in firstarray)
			{
				var arr:Array<String> = i.replace('\\n', '\n').split("::");
				if(arr.length >= 5) arr.push(folder);
				creditsStuff.push(arr);
			}
			creditsStuff.push(['']);
		}
	}
	#end

	private function unselectableCheck(num:Int):Bool
	{
		return num < 0 || num >= creditsStuff.length || creditsStuff[num] == null || creditsStuff[num].length <= 1;
	}
}
