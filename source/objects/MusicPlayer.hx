package objects;

import flixel.group.FlxGroup;
import flixel.ui.FlxBar;
import flixel.util.FlxStringUtil;

import states.FreeplayState;
import ui.md3.FrostPanel;
import ui.md3.MD3Rounded;
import ui.md3.MD3Theme;

/**
 * 选曲页试听播放器 (MD3 卡片, 与设置页同一套版式):
 *   居中毛玻璃卡片: 标题 / 曲名 / 进度条 / 时间 / 倍速 / 操作提示
 * 逻辑(播放/暂停/快进/倍速/复位)与原版一致。
 */
@:access(states.FreeplayState)
class MusicPlayer extends FlxGroup
{
	public var instance:FreeplayState;

	public var playing(get, never):Bool;
	public var paused(get, never):Bool;
	public var slowerButton(get, never):FlxSprite;
	public var fasterButton(get, never):FlxSprite;

	public var playingMusic:Bool = false;
	public var curTime:Float;

	var card:FlxSprite;
	var captionText:FlxText;
	var songTxt:FlxText;
	var timeTxt:FlxText;
	var progressBar:FlxBar;
	var playbackTxt:FlxText;
	var hintTxt:FlxText;
	var slowerBtn:FlxSprite;
	var fasterBtn:FlxSprite;
	var slowerText:FlxText;
	var fasterText:FlxText;

	#if mobile
	var rewBtn:FlxSprite;
	var pauseBtn:FlxSprite;
	var fwdBtn:FlxSprite;
	var resetBtn:FlxSprite;
	var exitBtn:FlxSprite;
	var pauseBtnText:FlxText;
	var mobileButtons:Array<FlxSprite> = [];
	var mobileTexts:Array<FlxText> = [];
	#end

	var wasPlaying:Bool;

	var holdPitchTime:Float = 0;
	var playbackRate(default, set):Float = 1;

	// 卡片布局(居中)
	static inline var CARD_W:Float = 640;
	static inline var CARD_H:Float = 320;
	var cardX:Float;
	var cardY:Float;

	public function new(instance:FreeplayState)
	{
		super();

		this.instance = instance;

		cardX = (FlxG.width - CARD_W) / 2;
		cardY = (FlxG.height - CARD_H) / 2;

		card = new FlxSprite(cardX, cardY);
		card.pixels = FrostPanel.skin(CARD_W, CARD_H, 24);
		card.color = MD3Theme.surfaceContainer;
		card.alpha = FrostPanel.cardAlpha(1.0);
		add(card);

		captionText = new FlxText(cardX + 28, cardY + 20, 0, '试听', 14);
		captionText.setFormat(Paths.font('zhongwen.ttf'), 14, MD3Theme.onSurfaceVariant, flixel.text.FlxTextAlign.LEFT);
		add(captionText);

		songTxt = new FlxText(cardX + 28, cardY + 48, CARD_W - 56, "", 26);
		songTxt.setFormat(Paths.font('zhongwen.ttf'), 26, MD3Theme.onSurface, flixel.text.FlxTextAlign.CENTER);
		add(songTxt);

		playbackTxt = new FlxText(cardX + 28, cardY + 96, CARD_W - 56, '1.00x', 18);
		playbackTxt.setFormat(Paths.font('zhongwen.ttf'), 18, MD3Theme.onSurfaceVariant, flixel.text.FlxTextAlign.CENTER);
		add(playbackTxt);

		// 进度条: 圆角轨道 + 主色填充
		progressBar = new FlxBar(cardX + 28, cardY + 150, LEFT_TO_RIGHT, Std.int(CARD_W - 56), 10, null, "", 0, Math.POSITIVE_INFINITY);
		progressBar.createFilledBar(MD3Theme.primary, MD3Theme.surfaceContainerHigh, false);
		add(progressBar);

		timeTxt = new FlxText(cardX + 28, cardY + 172, CARD_W - 56, "", 16);
		timeTxt.setFormat(Paths.font('zhongwen.ttf'), 16, MD3Theme.onSurfaceVariant, flixel.text.FlxTextAlign.CENTER);
		add(timeTxt);

		slowerBtn = new FlxSprite(cardX + 174, cardY + 218);
		slowerBtn.pixels = MD3Rounded.createBitmap(82, 34, 12);
		slowerBtn.color = MD3Theme.secondaryContainer;
		add(slowerBtn);
		slowerText = new FlxText(slowerBtn.x, slowerBtn.y + 7, slowerBtn.width, '− 0.05x', 12);
		slowerText.setFormat(Paths.font('zhongwen.ttf'), 12, MD3Theme.onSecondaryContainer, flixel.text.FlxTextAlign.CENTER);
		add(slowerText);

		fasterBtn = new FlxSprite(cardX + CARD_W - 174 - 82, cardY + 218);
		fasterBtn.pixels = MD3Rounded.createBitmap(82, 34, 12);
		fasterBtn.color = MD3Theme.secondaryContainer;
		add(fasterBtn);
		fasterText = new FlxText(fasterBtn.x, fasterBtn.y + 7, fasterBtn.width, '+ 0.05x', 12);
		fasterText.setFormat(Paths.font('zhongwen.ttf'), 12, MD3Theme.onSecondaryContainer, flixel.text.FlxTextAlign.CENTER);
		add(fasterText);

		#if mobile
		var btnW:Float = 96;
		var btnH:Float = 36;
		var btnGap:Float = 10;
		var btnStartX:Float = cardX + (CARD_W - (btnW * 5 + btnGap * 4)) / 2;
		var btnY:Float = cardY + 262;
		rewBtn = makeControlButton(btnStartX, btnY, btnW, btnH, '后退');
		pauseBtn = makeControlButton(btnStartX + (btnW + btnGap), btnY, btnW, btnH, '暂停');
		fwdBtn = makeControlButton(btnStartX + (btnW + btnGap) * 2, btnY, btnW, btnH, '前进');
		resetBtn = makeControlButton(btnStartX + (btnW + btnGap) * 3, btnY, btnW, btnH, '复位');
		exitBtn = makeControlButton(btnStartX + (btnW + btnGap) * 4, btnY, btnW, btnH, '退出');
		pauseBtnText = mobileTexts[1];
		#end

		hintTxt = new FlxText(cardX + 28, cardY + 263, CARD_W - 56, '← → 快进/后退　·　↑ ↓ 倍速　·　R 复位　·　再点试听退出', 12);
		hintTxt.setFormat(Paths.font('zhongwen.ttf'), 12, MD3Theme.onSurfaceVariant, flixel.text.FlxTextAlign.CENTER);
		hintTxt.alpha = 0.8;
		add(hintTxt);

		applyVisible(false);
	}

	function applyVisible(v:Bool):Void
	{
		card.visible = v;
		captionText.visible = v;
		songTxt.visible = v;
		timeTxt.visible = v;
		progressBar.visible = v;
		playbackTxt.visible = v;
		hintTxt.visible = #if mobile false #else v #end;
		slowerBtn.visible = v;
		fasterBtn.visible = v;
		slowerText.visible = v;
		fasterText.visible = v;
		#if mobile
		for (btn in mobileButtons) btn.visible = v;
		for (txt in mobileTexts) txt.visible = v;
		#end
	}

	#if mobile
	function makeControlButton(x:Float, y:Float, w:Float, h:Float, label:String):FlxSprite
	{
		var btn:FlxSprite = new FlxSprite(x, y);
		btn.pixels = MD3Rounded.createBitmap(Std.int(w), Std.int(h), 12);
		btn.color = MD3Theme.secondaryContainer;
		add(btn);
		var txt:FlxText = new FlxText(x, y + 8, w, label, 13);
		txt.setFormat(Paths.font('zhongwen.ttf'), 13, MD3Theme.onSecondaryContainer, flixel.text.FlxTextAlign.CENTER);
		add(txt);
		mobileButtons.push(btn);
		mobileTexts.push(txt);
		return btn;
	}
	#end

	override function update(elapsed:Float)
	{
		super.update(elapsed);

		if (!playingMusic)
		{
			return;
		}

		var songName:String = instance.songs[FreeplayState.curSelected].songName;
		var songLabel:String = paused ? songName + '（已暂停）' : songName;
		if (songTxt.text != songLabel)
			songTxt.text = songLabel;

		positionSong();
		if (buttonJustPressed(fasterBtn)) changePlaybackRate(1);
		if (buttonJustPressed(slowerBtn)) changePlaybackRate(-1);

		#if mobile
		if (buttonJustPressed(rewBtn)) seekBy(-1000);
		if (buttonJustPressed(fwdBtn)) seekBy(1000);
		if (buttonJustPressed(pauseBtn)) pauseOrResume(paused);
		if (buttonJustPressed(resetBtn)) resetPreview();
		if (buttonJustPressed(exitBtn))
		{
			instance.doBack();
			return;
		}
		var pauseLabel:String = paused ? '继续' : '暂停';
		if (pauseBtnText != null && pauseBtnText.text != pauseLabel)
			pauseBtnText.text = pauseLabel;
		#end

		if (instance.controls.UI_LEFT_P)
		{
			if (playing)
				wasPlaying = true;

			pauseOrResume();

			curTime = FlxG.sound.music.time - 1000;
			instance.holdTime = 0;

			if (curTime < 0)
				curTime = 0;

			FlxG.sound.music.time = curTime;
			if (FreeplayState.vocals != null)
				FreeplayState.vocals.time = curTime;
		}
		if (instance.controls.UI_RIGHT_P)
		{
			if (playing)
				wasPlaying = true;

			pauseOrResume();

			curTime = FlxG.sound.music.time + 1000;
			instance.holdTime = 0;

			if (curTime > FlxG.sound.music.length)
				curTime = FlxG.sound.music.length;

			FlxG.sound.music.time = curTime;
			if (FreeplayState.vocals != null)
				FreeplayState.vocals.time = curTime;
		}

		updateTimeTxt();

		if(instance.controls.UI_LEFT || instance.controls.UI_RIGHT)
		{
			instance.holdTime += elapsed;
			if(instance.holdTime > 0.5)
			{
				curTime += 40000 * elapsed * (instance.controls.UI_LEFT ? -1 : 1);
			}

			var difference:Float = Math.abs(curTime - FlxG.sound.music.time);
			if(curTime + difference > FlxG.sound.music.length) curTime = FlxG.sound.music.length;
			else if(curTime - difference < 0) curTime = 0;

			FlxG.sound.music.time = curTime;
			if (FreeplayState.vocals != null)
				FreeplayState.vocals.time = curTime;

			updateTimeTxt();
		}

		if(instance.controls.UI_LEFT_R || instance.controls.UI_RIGHT_R)
		{
			FlxG.sound.music.time = curTime;
			if (FreeplayState.vocals != null)
				FreeplayState.vocals.time = curTime;

			if (wasPlaying)
			{
				pauseOrResume(true);
				wasPlaying = false;
			}

			updateTimeTxt();
		}
		if (instance.controls.UI_UP_P)
		{
			changePlaybackRate(1);
		}
		else if (instance.controls.UI_DOWN_P)
		{
			changePlaybackRate(-1);
		}
		if (instance.controls.UI_DOWN || instance.controls.UI_UP)
		{
			holdPitchTime += elapsed;
			if (holdPitchTime > 0.6)
			{
				playbackRate += 0.05 * (instance.controls.UI_UP ? 1 : -1);
				setPlaybackRate();
			}
		}
		if (FreeplayState.vocals != null && FlxG.sound.music.time > 5)
		{
			var difference:Float = Math.abs(FlxG.sound.music.time - FreeplayState.vocals.time);
			if (difference >= 5 && !paused)
			{
				pauseOrResume();
				FreeplayState.vocals.time = FlxG.sound.music.time;
				pauseOrResume(true);
			}
		}
		updatePlaybackTxt();

		if (instance.controls.RESET)
		{
			playbackRate = 1;
			setPlaybackRate();

			FlxG.sound.music.time = 0;
			if (FreeplayState.vocals != null)
				FreeplayState.vocals.time = 0;

			updateTimeTxt();
		}
	}

	function buttonJustPressed(button:FlxSprite):Bool
	{
		if (button == null || !button.visible) return false;
		var bx:Float = button.x - 8;
		var by:Float = button.y - 8;
		var bw:Float = button.width + 16;
		var bh:Float = button.height + 16;
		#if mobile
		for (touch in FlxG.touches.list)
			if (touch.justPressed && touch.x >= bx && touch.x <= bx + bw && touch.y >= by && touch.y <= by + bh) return true;
		#else
		if (FlxG.mouse.justPressed && FlxG.mouse.x >= bx && FlxG.mouse.x <= bx + bw && FlxG.mouse.y >= by && FlxG.mouse.y <= by + bh) return true;
		#end
		return false;
	}

	#if mobile
	public function isAnyControlPressed():Bool
	{
		if (!playingMusic) return false;
		if (buttonJustPressed(slowerBtn) || buttonJustPressed(fasterBtn)) return true;
		return buttonJustPressed(rewBtn) || buttonJustPressed(pauseBtn) || buttonJustPressed(fwdBtn)
			|| buttonJustPressed(resetBtn) || buttonJustPressed(exitBtn);
	}

	function seekBy(deltaMs:Float):Void
	{
		curTime = FlxG.sound.music.time + deltaMs;
		if (curTime < 0) curTime = 0;
		if (curTime > FlxG.sound.music.length) curTime = FlxG.sound.music.length;
		FlxG.sound.music.time = curTime;
		if (FreeplayState.vocals != null) FreeplayState.vocals.time = curTime;
		updateTimeTxt();
	}

	function resetPreview():Void
	{
		playbackRate = 1;
		setPlaybackRate();
		curTime = 0;
		FlxG.sound.music.time = 0;
		if (FreeplayState.vocals != null) FreeplayState.vocals.time = 0;
		updateTimeTxt();
		updatePlaybackTxt();
	}
	#end

	public function pauseOrResume(resume:Bool = false)
	{
		if (resume)
		{
			FlxG.sound.music.resume();

			if (FreeplayState.vocals != null)
				FreeplayState.vocals.resume();
		}
		else
		{
			FlxG.sound.music.pause();

			if (FreeplayState.vocals != null)
				FreeplayState.vocals.pause();
		}
		positionSong();
	}

	public function switchPlayMusic()
	{
		FlxG.autoPause = (!playingMusic && ClientPrefs.data.autoPause);
		active = visible = playingMusic;

		instance.setDetailPanelVisible(!playingMusic); //Hide Freeplay detail panel if playingMusic is true
		applyVisible(playingMusic);

		holdPitchTime = 0;
		instance.holdTime = 0;
		playbackRate = 1;
		setPlaybackRate();
		updatePlaybackTxt();

		if (playingMusic)
		{
			positionSong();

			progressBar.setRange(0, FlxG.sound.music.length);
			progressBar.setParent(FlxG.sound.music, "time");
			progressBar.numDivisions = 1600;

			updateTimeTxt();
		}
		else
		{
			progressBar.setRange(0, Math.POSITIVE_INFINITY);
			progressBar.setParent(null, "");
			progressBar.numDivisions = 0;

			instance.setDetailPanelVisible(true);
		}
		progressBar.updateBar();
	}

	function updatePlaybackTxt()
	{
		var text = "";
		if (playbackRate is Int)
			text = playbackRate + '.00';
		else
		{
			text = Std.string(FlxMath.roundDecimal(playbackRate, 2));
			if (text.indexOf('.') < 0) text += '.00';
			else if (text.length - text.indexOf('.') < 3) text += '0';
		}
		playbackTxt.text = '倍速 ' + text + 'x';
	}

	// 固定布局: 卡片已居中, 这里只做每帧的轻量同步(时间/进度由控件自己跟)
	function positionSong()
	{
		// 文字全部居中于卡片内, 不再随歌名长度漂移
	}

	// FlxText.text 赋值 = 全画布重光栅化, 每帧写就是每帧重建; 时间显示只精确到秒, 秒没变就不动
	var _lastTimeLabel:String = '';

	function updateTimeTxt()
	{
		var text = FlxStringUtil.formatTime(FlxG.sound.music.time / 1000, false) + ' / ' + FlxStringUtil.formatTime(FlxG.sound.music.length / 1000, false);
		if (text != _lastTimeLabel)
		{
			_lastTimeLabel = text;
			timeTxt.text = text;
		}
	}

	function setPlaybackRate()
	{
		FlxG.sound.music.pitch = playbackRate;
		if (FreeplayState.vocals != null)
			FreeplayState.vocals.pitch = playbackRate;
	}

	function changePlaybackRate(direction:Int):Void
	{
		holdPitchTime = 0;
		playbackRate += 0.05 * direction;
		setPlaybackRate();
		updatePlaybackTxt();
	}

	function get_playing():Bool
	{
		return FlxG.sound.music.playing;
	}

	function get_slowerButton():FlxSprite return slowerBtn;
	function get_fasterButton():FlxSprite return fasterBtn;

	function get_paused():Bool
	{
		@:privateAccess return FlxG.sound.music._paused;
	}

	function set_playbackRate(value:Float):Float
	{
		var value = FlxMath.roundDecimal(value, 2);
		if (value > 3)
			value = 3;
		else if (value <= 0.25)
			value = 0.25;
		return playbackRate = value;
	}
}
