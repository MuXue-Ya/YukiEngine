package debug;

import backend.PerfProbe;
import backend.Paths;
import backend.ClientPrefs;
import flixel.FlxG;
import ui.md3.MD3Theme;
import openfl.display.Bitmap;
import openfl.display.Sprite;
import openfl.text.TextField;
import openfl.text.TextFormat;
import openfl.system.System;

/**
	引擎信息显示器: MD3 半透明圆角卡 + 实时数据
	行1 帧率(大字, 低于目标帧率变色) 行2 1%低/平均帧时间 行3 内存/峰值 行4 GC 行5 版本
	采样全部来自既有环形时间窗, 统计逻辑抽在 FpsStats(纯函数, 有单测)。
**/
class FPSCounter extends Sprite
{
	/**
		The current frame rate, expressed using frames-per-second
	**/
	public var currentFPS(default, null):Int;

	/** 窗口内最差 1% 帧的平均帧率(掉帧感知) */
	public var currentLowFPS(default, null):Int;

	/** 窗口内平均帧时间(ms) */
	public var frameMsAvg(default, null):Float;

	/**
		The current memory usage (WARNING: this is NOT your total program memory usage, rather it shows the garbage collector memory)
	**/
	public var memoryMegas(get, never):Float;

	static inline var MB:Float = 1048576;		// 1MB 的字节数
	static inline var GB:Float = 1073741824;	// 1GB 的字节数

	// 容量格式化: <1GB 显示 MB, >=1GB 显示 GB(保留1位小数), 单位大写
	static function fmtCap(bytes:Float):String
	{
		return (bytes >= GB)
			? (Math.round(bytes / GB * 10) / 10) + 'GB'
			: Std.int(bytes / MB) + 'MB';
	}

	public static var engineVersion:String = backend.YukiVersion.DISPLAY;	// 版本行, 统一取 backend.YukiVersion

	// FPS 环形时间窗(替代 push+shift 的 O(n) 搬移); 容量必须大于最高刷新率, 否则高刷屏会顶满封顶显示
	static inline var TIMES_CAP:Int = 1024;
	static inline var PAD:Int = 10;				// 卡片内边距
	static inline var LINE_H:Float = 18;		// 普通行高
	static inline var FPS_SIZE:Int = 17;		// 帧率行字号

	var times:Array<Float>;
	var timesHead:Int = 0;
	var timesCount:Int = 0;
	var deltasBuf:Array<Float>;					// 预分配复用, 统计时零分配

	var lastGcMem:Float = 0;	// 上次采样的 GC 堆内存(用于检测回收事件)
	var memPeak:Float = 0;		// 内存历史峰值(斜杠右边显示的就是它)
	var textCooldown:Float = 0;	// 文字降频刷新计时(200ms 一刷)

	var fpsText:TextField;	// 帧率(大字)
	var lowText:TextField;	// 1%低 / 平均帧时间
	var memText:TextField;	// 内存
	var gcText:TextField;	// GC 堆占用
	var verText:TextField;	// 版本
	var baseColor:Int;
	var card:Bitmap;
	var cardW:Int = 0;
	var cardH:Int = 0;
	var themeSig:String = '';
	var cfgSig:String = '';
	var fitScale:Float = 1;

	public function new(x:Float = 10, y:Float = 10, color:Int = 0xFFFFFF)
	{
		super();

		this.x = x #if ios + 50 #end;
		this.y = y;
		baseColor = color;

		currentFPS = 0;
		currentLowFPS = 0;
		frameMsAvg = 0;
		mouseEnabled = false;
		mouseChildren = false;
		times = [];
		deltasBuf = [for (i in 0...TIMES_CAP) 0.0];

		var fmt:TextFormat = new TextFormat(Paths.font('zhongwen.ttf'), 12, MD3Theme.onSurfaceVariant);
		var bigFmt:TextFormat = new TextFormat(Paths.font('zhongwen.ttf'), FPS_SIZE, MD3Theme.onSurface, true);

		fpsText = mkText(bigFmt, '0 FPS', PAD, PAD - 3);
		lowText = mkText(fmt, '', PAD, PAD + 24);
		memText = mkText(fmt, '', PAD, PAD + 24 + LINE_H);
		gcText = mkText(fmt, '', PAD, PAD + 24 + LINE_H * 2);
		verText = mkText(fmt, engineVersion, PAD, PAD + 24 + LINE_H * 3);

		// 先填一次真实文本, 再按文本宽度做底卡(否则初始空串会把卡片做窄)
		lastGcMem = getGcCurrent();
		updateTexts();

		// 底卡尺寸按初始文本宽度取最大值(数字位数变化不大, 留 36px 余量)
		var w:Int = Std.int(Math.max(Math.max(fpsText.width, lowText.width),
			Math.max(Math.max(memText.width, gcText.width), verText.width))) + PAD * 2 + 36;
		if (w < 200) w = 200;
		var h:Int = Std.int(PAD + 24 + LINE_H * 3 + 16 + PAD * 0.6);
		cardW = w;
		cardH = h;
		card = new Bitmap(makeCard(w, h, true));
		addChild(card);
		addChild(fpsText);
		addChild(lowText);
		addChild(memText);
		addChild(gcText);
		addChild(verText);

		#if mobile
		setScale();
		#end
		applyPrefs();
	}

	/** 应用「设置 → FPS 专区」里的显示项目/透明度/位置配置。 */
	public function applyPrefs():Void
	{
		if (ClientPrefs.data == null) return;
		var op:Float = ClientPrefs.data.fpsOpacity;
		if (Math.isNaN(op)) op = 0.85;
		if (op < 0.1) op = 0.1;
		else if (op > 1) op = 1;
		alpha = op;
		applyScale();
		layoutPanel();
		applyPosition();
	}

	function userScale():Float
	{
		if (ClientPrefs.data == null) return 1;
		var s:Float = ClientPrefs.data.fpsScale;
		if (!Math.isFinite(s)) s = 1;
		if (s < 0.5) s = 0.5;
		else if (s > 2.0) s = 2.0;
		return s;
	}

	function applyScale():Void
	{
		var s:Float = fitScale * userScale();
		scaleX = scaleY = s;
	}

	function layoutPanel():Void
	{
		if (ClientPrefs.data == null) return;
		var d = ClientPrefs.data;
		var any:Bool = false;
		var maxW:Float = 0;
		var y:Float = PAD;

		fpsText.visible = d.fpsShowRate;
		if (d.fpsShowRate)
		{
			fpsText.x = PAD;
			fpsText.y = PAD - 3;
			any = true;
			if (fpsText.width > maxW) maxW = fpsText.width;
			y = PAD + 24;
		}
		lowText.visible = d.fpsShowFrameTime;
		if (d.fpsShowFrameTime)
		{
			lowText.x = PAD;
			lowText.y = y;
			any = true;
			if (lowText.width > maxW) maxW = lowText.width;
			y += LINE_H;
		}
		memText.visible = d.fpsShowMemory;
		if (d.fpsShowMemory)
		{
			memText.x = PAD;
			memText.y = y;
			any = true;
			if (memText.width > maxW) maxW = memText.width;
			y += LINE_H;
		}
		gcText.visible = d.fpsShowGC;
		if (d.fpsShowGC)
		{
			gcText.x = PAD;
			gcText.y = y;
			any = true;
			if (gcText.width > maxW) maxW = gcText.width;
			y += LINE_H;
		}
		verText.visible = d.fpsShowVersion;
		if (d.fpsShowVersion)
		{
			verText.x = PAD;
			verText.y = y;
			any = true;
			if (verText.width > maxW) maxW = verText.width;
			y += LINE_H;
		}

		var showPaw:Bool = d.fpsShowPaw;
		var w:Int;
		var h:Int;
		if (!any)
		{
			w = showPaw ? 64 : 32;
			h = showPaw ? 52 : 32;
		}
		else
		{
			w = Std.int(maxW) + PAD * 2 + (showPaw ? 36 : 0);
			var minW:Int = showPaw ? 200 : 160;
			if (w < minW) w = minW;
			h = Std.int(y + 6);
			if (h < 36) h = 36;
		}

		var sig:String = w + 'x' + h + '|' + (showPaw ? '1' : '0');
		if (card != null && (cardW != w || cardH != h || cfgSig != sig))
		{
			cardW = w;
			cardH = h;
			cfgSig = sig;
			card.bitmapData = makeCard(w, h, showPaw);
		}
		if (card != null) card.visible = d.fpsBackground && (any || showPaw);
	}

	function applyPosition():Void
	{
		if (ClientPrefs.data == null || cardW <= 0 || cardH <= 0) return;
		var d = ClientPrefs.data;
		var sx:Float = scaleX > 0 ? scaleX : 1;
		var sy:Float = scaleY > 0 ? scaleY : 1;
		var sw:Float = FlxG.width;
		var sh:Float = FlxG.height;
		try
		{
			if (FlxG.stage != null && FlxG.stage.window != null)
			{
				sw = FlxG.stage.window.width;
				sh = FlxG.stage.window.height;
			}
			else if (FlxG.stage != null)
			{
				sw = FlxG.stage.stageWidth;
				sh = FlxG.stage.stageHeight;
			}
		}
		catch (e:Dynamic) {}

		var cw:Float = cardW * sx;
		var ch:Float = cardH * sy;
		var margin:Float = 10;
		var topM:Float = 3;
		#if ios
		margin += 50;
		#end
		var px:Float = margin;
		var py:Float = topM;
		switch (d.fpsPosition)
		{
			case '右上':
				px = sw - cw - 10;
			case '左下':
				px = margin;
				py = sh - ch - 10;
			case '右下':
				px = sw - cw - 10;
				py = sh - ch - 10;
			case '顶部居中':
				px = (sw - cw) * 0.5;
			case '底部居中':
				px = (sw - cw) * 0.5;
				py = sh - ch - 10;
			default:
				px = margin;
				py = topM;
		}
		x = px + d.fpsOffsetX * sx;
		y = py + d.fpsOffsetY * sy;
	}

	/** 猫爪软糖风格底卡: 奶油面板 + 粉色描边 + 可选猫爪印 */
	function makeCard(w:Int, h:Int, showPaw:Bool):openfl.display.BitmapData
	{
		if (w < 8) w = 8;
		if (h < 8) h = 8;
		var bd = new openfl.display.BitmapData(w, h, true, 0x00000000);
		var shape = new openfl.display.Shape();
		shape.graphics.beginFill(MD3Theme.surfaceContainer & 0xFFFFFF, 1.0);
		shape.graphics.drawRoundRect(0, 0, w, h, 22, 22);
		shape.graphics.endFill();
		shape.graphics.lineStyle(2, MD3Theme.outline, 0.95);
		shape.graphics.drawRoundRect(1, 1, w - 2, h - 2, 22, 22);
		shape.graphics.endFill();
		if (showPaw)
		{
			var cx:Float = w - 26;
			var cy:Float = 24;
			shape.graphics.beginFill(MD3Theme.primary, 0.95);
			shape.graphics.drawEllipse(cx - 7, cy - 2, 14, 10);
			shape.graphics.drawCircle(cx - 8, cy - 7, 3.2);
			shape.graphics.drawCircle(cx - 3, cy - 10, 3.2);
			shape.graphics.drawCircle(cx + 3, cy - 10, 3.2);
			shape.graphics.drawCircle(cx + 8, cy - 7, 3.2);
			shape.graphics.endFill();
		}
		bd.draw(shape, null, null, null, null, true);
		return bd;
	}

	function refreshTheme():Void
	{
		var sig:String = MD3Theme.currentName + '|' + MD3Theme.surfaceContainer + '|' + MD3Theme.primary + '|' + MD3Theme.outline + '|' + MD3Theme.onSurface;
		if (sig == themeSig) return;
		themeSig = sig;
		baseColor = MD3Theme.onSurface;
		if (card != null && cardW > 0 && cardH > 0)
			card.bitmapData = makeCard(cardW, cardH, ClientPrefs.data == null || ClientPrefs.data.fpsShowPaw);
	}

	function mkText(fmt:TextFormat, text:String, x:Float, y:Float):TextField
	{
		var t:TextField = new TextField();
		t.selectable = false;
		t.mouseEnabled = false;
		t.defaultTextFormat = fmt;
		t.autoSize = LEFT;
		t.multiline = false;
		t.text = text;
		t.x = x;
		t.y = y;
		return t;
	}

	// Event Handlers
	private override function __enterFrame(deltaTime:Float):Void
	{
		// 隐藏时彻底不干活(不采样/不做原生尺寸查询)
		if (!visible) return;

		final now:Float = haxe.Timer.stamp() * 1000;
		if (timesCount < TIMES_CAP)
		{
			times[(timesHead + timesCount) % TIMES_CAP] = now;
			timesCount++;
		}
		else
		{
			times[timesHead] = now;
			timesHead = (timesHead + 1) % TIMES_CAP;
		}
		while (timesCount > 0 && times[timesHead] < now - 1000)
		{
			timesHead = (timesHead + 1) % TIMES_CAP;
			timesCount--;
		}

		currentFPS = timesCount;

		// 文字每 200ms 刷一次, 平时只累积计时
		textCooldown += deltaTime;
		if (textCooldown >= 200)
		{
			textCooldown = 0;
			updateTexts();
		}
		#if mobile setScale(); #end
		applyPosition();
	}

	public dynamic function updateText():Void { // so people can override it in hscript
		updateTexts();
	}

	dynamic function updateTexts():Void {
		refreshTheme();
		// 环形窗口内相邻时间戳即帧间隔; 统计抽到 FpsStats(可单测)
		if (timesCount > 8)
		{
			var n:Int = timesCount - 1;
			for (i in 0...n)
			{
				var d:Float = times[(timesHead + i + 1) % TIMES_CAP] - times[(timesHead + i) % TIMES_CAP];
				// 挂起恢复/断点等异常间隔封顶 1s, 不让 1%low 被一个间隔拖垮
				if (d < 0 || d > 1000) d = 1000;
				deltasBuf[i] = d;
			}
			currentLowFPS = FpsStats.lowFps(deltasBuf, n);
			frameMsAvg = FpsStats.avgMs(deltasBuf, n);
		}
		else
		{
			currentLowFPS = currentFPS;
			frameMsAvg = currentFPS > 0 ? 1000 / currentFPS : 0;
		}

		fpsText.text = currentFPS + ' FPS';
		var target:Int = FlxG.drawFramerate > 0 ? FlxG.drawFramerate : 60;
		fpsText.textColor = (currentFPS < target * 0.5) ? MD3Theme.error
			: (currentFPS < target * 0.9) ? 0xFFC77F12
			: MD3Theme.onSurface;

		lowText.text = '1%低 ' + currentLowFPS + ' · 帧 ' + FpsStats.round1(frameMsAvg) + 'ms';
		lowText.textColor = currentLowFPS < target * 0.5 ? MD3Theme.error : MD3Theme.onSurface;

		var memBytes:Float = memoryMegas;
		if (memBytes > memPeak)
			memPeak = memBytes;	// 记录历史峰值, 显示在斜杠右边
		memText.text = '内存 ' + fmtCap(memBytes) + ' / 峰值 ' + fmtCap(memPeak);
		memText.textColor = MD3Theme.onSurfaceVariant;

		gcText.text = 'GC ' + fmtCap(getGcCurrent());
		gcText.textColor = MD3Theme.onSurfaceVariant;
		verText.textColor = MD3Theme.primary;

		// GC 回收检测: 堆内存显著下降(>=2MB)视为一次回收, 事件走探针(默认关闭)
		var curMem:Float = getGcCurrent();
		var drop:Float = lastGcMem - curMem;
		lastGcMem = curMem;
		if (drop >= 2 * MB)
		{
			PerfProbe.onGc(drop);
		}
	}

	// GC 当前堆内存(含未回收垃圾, 锯齿波动); 非cpp目标退化为总内存
	inline function getGcCurrent():Float
	{
		#if cpp
		return cpp.vm.Gc.memInfo64(cpp.vm.Gc.MEM_INFO_CURRENT);
		#else
		return memoryMegas;
		#end
	}

	#if mobile
	public inline function setScale(?scale:Float):Void
	{
		if (scale == null)
		{
			var screenW:Float = FlxG.stage.window.width;
			var screenH:Float = FlxG.stage.window.height;
			scale = Math.min(screenW / FlxG.width, screenH / FlxG.height);
		}

		#if android
		fitScale = (scale > 1) ? scale : 1;
		#else
		fitScale = (scale < 1 ? scale : 1);
		#end
		applyScale();
	}
	#end

	inline function get_memoryMegas():Float
		return cast(System.totalMemory, UInt);
}
