package states;

import flixel.FlxG;
import flixel.FlxSprite;
import flixel.FlxState;
import flixel.text.FlxText;
import flixel.text.FlxText.FlxTextAlign;
import flixel.math.FlxPoint;

/**
 * 崩溃界面: 显示错误信息、出问题的位置、日志路径;
 * 底部两个按钮 —— "前往 GitHub 反馈" / "返回菜单"。
 * 由 Main.onCrash 在写完崩溃日志后切入 (切换失败时退回原来的弹窗)。
 */
class CrashState extends FlxState
{
	public static var crashScreenShown:Bool = false;

	static inline var FEEDBACK_URL:String = 'https://github.com/MuXue-Ya/YukiEngine/issues';
	static inline var BG_COLOR:Int = 0xFF0F1015;
	static inline var ACCENT:Int = 0xFFE04B5C;

	var info:String;
	var logPath:String;
	var btnFeedback:FlxSprite;
	var btnMenu:FlxSprite;

	var btnW:Float = 420;
	var btnH:Float = 76;

	public function new(info:String, logPath:String)
	{
		super();
		this.info = info;
		this.logPath = logPath;
	}

	override function create():Void
	{
		super.create();

		var W:Int = FlxG.width;
		var H:Int = FlxG.height;

		var bg:FlxSprite = new FlxSprite().makeGraphic(W, H, BG_COLOR);
		add(bg);

		var bar:FlxSprite = new FlxSprite(0, 0).makeGraphic(W, 6, ACCENT);
		add(bar);

		var title:FlxText = new FlxText(48, 40, 0, '出错了 / Crashed');
		title.setFormat(Paths.font('zhongwen.ttf'), 36, ACCENT, FlxTextAlign.LEFT);
		add(title);

		var body:FlxText = new FlxText(48, 104, W - 96, info);
		body.setFormat(Paths.font('zhongwen.ttf'), 17, 0xFFDDDDDD, FlxTextAlign.LEFT);
		body.wordWrap = true;
		add(body);

		var logTxt:FlxText = new FlxText(48, H - 196, W - 96, '日志 / Log: ' + logPath);
		logTxt.setFormat(Paths.font('zhongwen.ttf'), 13, 0xFF8A8A96, FlxTextAlign.LEFT);
		logTxt.wordWrap = true;
		add(logTxt);

		var btnY:Float = H - 120;
		btnFeedback = makeButton(48, btnY, '前往 GitHub 反馈', 0xFF2D6CDF);
		btnMenu = makeButton(48 + btnW + 24, btnY, '返回菜单', 0xFF2A2A33);

		#if !mobile
		// 桌面端也能操作
		addTextHint('Enter 反馈    Esc 返回菜单', W - 340, btnY + btnH + 14);
		#end
	}

	function addTextHint(text:String, x:Float, y:Float):Void
	{
		var t:FlxText = new FlxText(x, y, 0, text);
		t.setFormat(Paths.font('zhongwen.ttf'), 13, 0xFF6E6E7A, FlxTextAlign.LEFT);
		add(t);
	}

	function makeButton(x:Float, y:Float, label:String, color:Int):FlxSprite
	{
		var b:FlxSprite = new FlxSprite(x, y).makeGraphic(Std.int(btnW), Std.int(btnH), color);
		add(b);
		var t:FlxText = new FlxText(x, y, btnW, label);
		t.setFormat(Paths.font('zhongwen.ttf'), 22, 0xFFFFFFFF, FlxTextAlign.CENTER);
		t.y = y + (btnH - t.height) * 0.5;
		add(t);
		return b;
	}

	override function update(elapsed:Float):Void
	{
		super.update(elapsed);

		#if !mobile
		if (FlxG.keys.justPressed.ENTER) { openFeedback(); return; }
		if (FlxG.keys.justPressed.ESCAPE) { goMenu(); return; }
		#end

		if (pressedInside(btnFeedback)) openFeedback();
		else if (pressedInside(btnMenu)) goMenu();
	}

	/** 鼠标/触屏点是否落在按钮上 (用屏幕坐标, 默认相机不滚动) */
	function pressedInside(b:FlxSprite):Bool
	{
		if (b == null) return false;
		if (FlxG.mouse.justPressed && pointIn(FlxG.mouse.x, FlxG.mouse.y, b))
			return true;
		for (touch in FlxG.touches.list)
		{
			if (!touch.justPressed) continue;
			var p:FlxPoint = touch.getScreenPosition();
			if (pointIn(p.x, p.y, b)) return true;
		}
		return false;
	}

	inline function pointIn(x:Float, y:Float, b:FlxSprite):Bool
	{
		return x >= b.x && x <= b.x + b.width && y >= b.y && y <= b.y + b.height;
	}

	function openFeedback():Void
	{
		crashScreenShown = false;
		lime.system.System.openURL(FEEDBACK_URL);
	}

	function goMenu():Void
	{
		crashScreenShown = false;
		if (FlxG.sound.music != null) FlxG.sound.music.stop();
		FlxG.switchState(new TitleState());
	}
}
