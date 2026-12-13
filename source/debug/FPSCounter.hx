package debug;

import backend.PerfProbe;
import backend.Paths;
import flixel.FlxG;
import openfl.display.Sprite;
import openfl.text.TextField;
import openfl.text.TextFormat;
import openfl.system.System;

/**
	引擎信息显示器: 纯文字四行, 无图表无卡片
	格式(花括号是实时数据, 版本行取 engineVersion):
	  帧数:{fps}FPS
	  内存{mem}MB/{峰值}MB
	  GC:{gc}MB
	  版本:...
**/
class FPSCounter extends Sprite
{
	/**
		The current frame rate, expressed using frames-per-second
	**/
	public var currentFPS(default, null):Int;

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
	static inline var TIMES_CAP:Int = 512;
	var times:Array<Float>;
	var timesHead:Int = 0;
	var timesCount:Int = 0;

	var lastGcMem:Float = 0;	// 上次采样的 GC 堆内存(用于检测回收事件)
	var memPeak:Float = 0;		// 内存历史峰值(斜杠右边显示的就是它)
	var textCooldown:Float = 0;	// 文字降频刷新计时(200ms 一刷)

	var fpsText:TextField;	// 帧数
	var memText:TextField;	// 内存
	var gcText:TextField;	// GC 堆占用
	var verText:TextField;	// 版本
	var baseColor:Int;

	public function new(x:Float = 10, y:Float = 10, color:Int = 0x000000)
	{
		super();

		this.x = x #if ios + 50 #end;
		this.y = y;
		baseColor = color;

		currentFPS = 0;
		mouseEnabled = false;
		mouseChildren = false;
		times = [];

		var fmt:TextFormat = new TextFormat(Paths.font('zhongwen.ttf'), 12, color);
		var lineH:Float = 18;

		fpsText = mkText(fmt, '帧数:0FPS', 0);
		memText = mkText(fmt, '内存0MB/0MB', lineH);
		gcText = mkText(fmt, 'GC:0MB', lineH * 2);
		verText = mkText(fmt, engineVersion, lineH * 3);
		addChild(fpsText);
		addChild(memText);
		addChild(gcText);
		addChild(verText);

		lastGcMem = getGcCurrent();

		#if mobile
		setScale();
		#end
	}

	function mkText(fmt:TextFormat, text:String, y:Float):TextField
	{
		var t:TextField = new TextField();
		t.selectable = false;
		t.mouseEnabled = false;
		t.defaultTextFormat = fmt;
		t.autoSize = LEFT;
		t.multiline = false;
		t.text = text;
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
	}

	public dynamic function updateText():Void { // so people can override it in hscript
		updateTexts();
	}

	dynamic function updateTexts():Void {
		fpsText.text = '帧数:${currentFPS}FPS';
		fpsText.textColor = (currentFPS < FlxG.drawFramerate * 0.5) ? 0xFFFF6B6B : baseColor;

		var memBytes:Float = memoryMegas;
		if (memBytes > memPeak)
			memPeak = memBytes;	// 记录历史峰值, 显示在斜杠右边
		memText.text = '内存' + fmtCap(memBytes) + '/' + fmtCap(memPeak);
		memText.textColor = baseColor;	// 纯显示, 不做变色

		gcText.text = 'GC:' + fmtCap(getGcCurrent());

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
		var finalScale:Float = (scale > 1) ? scale : 1;
		#else
		var finalScale:Float = (scale < 1 ? scale : 1);
		#end

		scaleX = scaleY = finalScale;
	}
	#end

	inline function get_memoryMegas():Float
		return cast(System.totalMemory, UInt);
}
