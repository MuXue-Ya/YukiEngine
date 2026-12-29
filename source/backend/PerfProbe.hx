package backend;

import haxe.Timer;
import flixel.FlxG;
import flixel.FlxState;
import flixel.graphics.FlxGraphic;

#if sys
import sys.FileSystem;
import sys.io.File;
#end

/**
 * 轻量性能探测点:
 *   - 钩住 preUpdate/postUpdate/preDraw/postDraw 信号, 分段测量每帧"更新/绘制"耗时
 *   - 按秒汇总: 真实fps / 更新均值与峰值 / 绘制均值与峰值 / GC次数
 *   - 尖帧(>40ms)逐条记录(每秒最多10条, 防刷屏)
 *   - GC 事件由 FPSCounter 回调, 带当帧耗时
 *   - 状态切换逐条记录
 * 日志: <StorageSystem目录>/debug/perf_log.md (Markdown 表格), 每次启动重建。
 * 全程原生计时(haxe.Timer.stamp), 无每帧堆分配; 每约2秒批量落盘一次。
 * 注意: 固定步长模式下 preUpdate 每逻辑步触发一次, frameMs 为步间隔; 帧数补偿开启时=真实帧间隔。
 */
class PerfProbe
{
	// 性能日志默认关闭: 不再写 perf_log.md, 只在崩溃时由 Main 的 CRASH_HANDLER 写 crash/*.txt
	public static var enabled:Bool = false;

	static var lastPreMs:Float = -1;	// 上一帧 preUpdate 时间戳
	static var lastFrameHeap:Float = -1;	// 上一帧 CURRENT(尖帧归因: 真分配 vs GC/堆扩块)
	static var allocUpdAcc:Float = 0;		// 本秒 更新段分配(MB)
	static var allocDrawAcc:Float = 0;		// 本秒 绘制段分配(MB)
	static var frameCurStart:Float = -1;	// 本帧开始时的 CURRENT
	static var drawCurStart:Float = -1;		// 绘制开始时的 CURRENT
	static var updStartMs:Float = 0;	// 更新段开始
	static var drawStartMs:Float = 0;	// 绘制段开始
	static var frameMs:Float = 0;		// 当前帧(步)总耗时

	static var secFrames:Int = 0;
	static var updSum:Float = 0;
	static var updMax:Float = 0;
	static var drawSum:Float = 0;
	static var drawMax:Float = 0;
	static var secStartMs:Float = 0;
	static var gcSec:Int = 0;
	static var spikeSec:Int = 0;

	// D2: "待" = 上一帧绘制结束 → 本帧开始的间隔 = present/eglSwapBuffers(GPU)/系统调度等待
	// 判读: upd+draw 小、待 大 → 卡在渲染侧(重 mod 曲), 再优化 CPU 无用; 反之才是逻辑卡
	static var lastPostDrawMs:Float = -1;
	static var waitSum:Float = 0;
	static var waitMax:Float = 0;
	// 逐帧拆解(上一帧的 upd/draw), 供尖帧行直接写出"这一帧卡在哪一段"
	static var lastUpdMs:Float = 0;
	static var lastDrawMs:Float = 0;
	static var waitFrameMs:Float = 0;
	// D2: 脚本回调(Lua/HScript onUpdate+onUpdatePost)耗时 —— 曲3 update 8ms 里到底有多少是 mod 脚本
	static var scriptSum:Float = 0;
	static var scriptMax:Float = 0;
	// D2: 音符循环(每帧遍历存活音符)耗时 —— 曲3(7567 音符)update 里的另一半嫌疑
	static var noteSum:Float = 0;
	static var noteMax:Float = 0;
	// Update-stage timers, aggregated once per second. Note/script timers are reported separately.
	// 0=super/group, 1=pre-chart logic, 2=chart materialisation, 3=post-chart gameplay.
	static var phaseSum:Array<Float> = [0, 0, 0, 0];
	static var phaseMax:Array<Float> = [0, 0, 0, 0];
	static var peakResidentNotes:Int = 0;
	static var peakUnspawnNotes:Int = 0;
	static var segWaitMs:Float = 0;
	static var segScriptMs:Float = 0;
	static var segNoteMs:Float = 0;

	// D3: 事件打点聚合(见 eventMarker)
	static inline var EVT_LOG_EACH:Int = 8;		// 每个事件名前 N 次逐条记录, 之后只计数
	static var evtCounts:Map<String, Int> = new Map();
	static var evtSecCounts:Map<String, Int> = new Map();

	static var lastStateRef:FlxState = null;
	static var segLabel:String = '';	// 当前段的标签(进入该状态时的短名, 修复段小结 off-by-one)
	static var startMs:Float = 0;

	static var filePath:String = null;
	static var summariesSinceFlush:Int = 0;
	static var lastBreakMs:Float = -100000;
	// D1: 内存分解(贴图缓存遍历+/proc 读取)开关, 默认关避免周期性尖帧
	public static var memBreakdown:Bool = true;	// 临时: 内存体检开启, 排查完改回 false
	// 供 FPS 卡片显示的上一秒平均更新/绘制耗时(ms)
	public static var lastUpdAvg:Float = 0;
	public static var lastDrawAvg:Float = 0;

	// 段级聚合(状态切换时输出小结) + 全场累计
	static var segStartMs:Float = 0;
	static var segFrames:Int = 0;
	static var segMemPeak:Float = 0;
	static var segJudgeN:Int = 0;
	static var segJudgeSum:Float = 0;
	static var segJudgeMiss:Int = 0;
	static var gcTotalMB:Float = 0;
	static var gcTotalCnt:Int = 0;
	static var spikeTotal:Int = 0;
	static var spikeMaxMs:Int = 0;

	// 分配速率(批次E 归因): GC 回收量 + 堆增量 反推每秒分配(MB/s)
	static var lastAllocUsageMB:Float = -1;
	static var lastAllocMs:Float = 0;
	static var gcFreedAccumMB:Float = 0;
	static var allocSegMB:Float = 0;
	static var allocSegSecs:Float = 0;

	/** 运行时开关(设置 → 其他 → 性能诊断): 打开时重建日志, 关闭时落盘 */
	public static function setEnabled(on:Bool):Void
	{
		if (!on)
		{
			if (!enabled) return;
			enabled = false;
			flush();
			return;
		}
		if (enabled) return;
		enabled = true;
		init();
	}

	public static function init():Void
	{
		if (!enabled) return;
		for (i in 0...phaseSum.length) { phaseSum[i] = 0; phaseMax[i] = 0; }
		peakResidentNotes = 0;
		peakUnspawnNotes = 0;
		#if sys
		try
		{
			var baseDir:String = mobile.backend.StorageSystem.getDirectory();
			var dir:String = haxe.io.Path.join([baseDir, 'debug']);
			if (!FileSystem.exists(dir)) FileSystem.createDirectory(dir);
			filePath = haxe.io.Path.join([dir, 'perf_log.md']);
			File.saveContent(filePath, '');	// 每次启动重建, 一份日志对应一次运行
			fileHead = [];
			fileHead.push('# YukiEngine 性能日志');
			fileHead.push('');
			fileHead.push('> 怎么读：每张表只出现在自己的小节下，表内按时间先后排列。最常看三处——');
			fileHead.push('> 1)「段小结」：每个界面（标题/主菜单/选曲/打歌）一段的总账，先看这里；');
			fileHead.push('> 2)「每秒采样」：具体卡在哪一秒，看那一行的更新/绘制/等待谁最大；');
			fileHead.push('> 3)「尖帧」：超过 40ms 的帧逐帧列出，并写清卡在逻辑、渲染还是等垂直同步。');
			fileHead.push('> 时间列 = 启动后经过的秒数。更新 = 游戏逻辑，绘制 = 渲染，等待 = 等垂直同步（大 = CPU 在等 GPU）。');
			fileHead.push('> 阶段ms(super/pre/chart/post) = 各更新阶段每帧均值/峰值；Note/脚本另列；音符数 = resident/unspawn 每秒峰值。');
			fileHead.push('');
			pushBootInfo();
			mdDirty = true;	// 保证启动头先落一次盘
			flush();
		}
		catch (e:Dynamic)
		{
			filePath = null;
			enabled = false;
		}
		#end
	}

	// 启动头: 设备/系统/屏幕/内存/引擎, 以后日志一眼认出环境
	static function pushBootInfo():Void
	{
		// 设备信息走 /system/build.prop(普通文件全 Android 可读), 不依赖 JNI
		try
		{
			var prop:String = readProcFile('/system/build.prop');
			var model:String = readPropLine(prop, 'ro.product.model');
			var market:String = readPropLine(prop, 'ro.product.marketname');
			var ver:String = readPropLine(prop, 'ro.build.version.release');
			pushMdRow('env', ['设备', (market != null && market.length > 0) ? market : model]);
			if (ver != null && ver.length > 0) pushMdRow('env', ['系统', 'Android ' + ver]);
		}
		catch (e:Dynamic) {}
		try
		{
			var w:Int = FlxG.stage.application.window.width;
			var h:Int = FlxG.stage.application.window.height;
			var hz:Float = FlxG.stage.application.window.displayMode.refreshRate;
			pushMdRow('env', ['屏幕', w + 'x' + h + ' @' + Math.round(hz) + 'Hz']);
		}
		catch (e2:Dynamic) {}
		try
		{
			var mi:String = readProcFile('/proc/meminfo');
			var idx:Int = mi.indexOf('MemTotal:');
			if (idx >= 0)
			{
				var endIdx:Int = mi.indexOf('kB', idx);
				var kb:Float = Std.parseFloat(mi.substr(idx + 9, endIdx - idx - 9));
				if (!Math.isNaN(kb) && kb > 0) pushMdRow('env', ['总内存', Math.round(kb / 1048576) + 'GB']);
			}
		}
		catch (e3:Dynamic) {}
		#if (sys && !mobile)
		try
		{
			pushMdRow('env', ['系统', Sys.systemName()]);
		}
		catch (eSys:Dynamic) {}
		#end
		pushMdRow('env', ['引擎', backend.YukiVersion.DISPLAY + ' / Psych Engine 0.7.3']);
	}

	// ===== 每帧钩子(由 Main.hx 注册到 FlxG.signals) =====

	public static function onPreUpdate():Void
	{
		if (!enabled) return;
		var now:Float = Timer.stamp() * 1000;
		if (startMs <= 0) startMs = now;
		if (secStartMs <= 0) secStartMs = now;
		if (segStartMs <= 0) segStartMs = now;

		if (lastPreMs > 0)
		{
			frameMs = now - lastPreMs;
			// 待: 上一帧 postDraw 之后的空档(不含脚本/引擎逻辑)
			waitFrameMs = 0;
			if (lastPostDrawMs > 0)
			{
				waitFrameMs = now - lastPostDrawMs;
				if (waitFrameMs > 0 && waitFrameMs < 5000) { waitSum += waitFrameMs; if (waitFrameMs > waitMax) waitMax = waitFrameMs; }
			}
			lastPostDrawMs = -1;
			// 堆增量: 区分"GC 扫堆卡顿"与"堆扩块卡顿"(实测每 ~4s 一次 +32MB 的尖帧)
			var heapTag:String = '';
			#if cpp
			var hNow:Float = curMBv();
			frameCurStart = hNow;
			if (lastFrameHeap >= 0)
			{
				var dh:Float = hNow - lastFrameHeap;
				if (dh > 2 || dh < -2) heapTag = ' 堆' + (dh > 0 ? '+' : '') + r1(dh) + 'MB';
			}
			lastFrameHeap = hNow;
			#end
			if (frameMs > 40 && frameMs < 5000 && spikeSec < 10)
			{
				// 逐帧归因: frameMs = 上一帧 upd + draw + 待, 三者谁大就是谁卡的(不再靠事后统计猜)
				pushMdRow('spike', [fmt(now), shortState(curStateName()), '' + Math.round(frameMs),
					r1(lastUpdMs), r1(lastDrawMs), r1(waitFrameMs), heapTag.length > 0 ? heapTag.substr(2) : '-']);
				spikeSec++;
				spikeTotal++;
				if (Math.round(frameMs) > spikeMaxMs) spikeMaxMs = Math.round(frameMs);
			}
		}
		lastPreMs = now;
		updStartMs = now;
		secFrames++;

		// 状态切换检测(按引用比较, 零分配)
		var st:FlxState = FlxG.state;
		if (st != lastStateRef)
		{
			if (lastStateRef != null) pushSegSummary(now);
			lastStateRef = st;
			segLabel = shortState(curStateName());	// 本段标签 = 刚进入的状态(修复段小结 off-by-one)
		}

			// 按秒汇总
		if (now - secStartMs >= 1000)
		{
			var sec:Float = (now - secStartMs) / 1000;
			var updAvg:Float = updSum / Math.max(1, secFrames);
			var drawAvg:Float = drawSum / Math.max(1, secFrames);
			// 供 FPS 卡片显示(每秒刷新)
			lastUpdAvg = updAvg;
			lastDrawAvg = drawAvg;
			var memLine:String = '';
			var memCell:String = '-';
			var usageMB:Float = 0;
			var allocSplit:String = '';
			#if cpp
			// 内存分解: 存活(上次回收时的估算) / 当前占用(含未回收垃圾) / 已预留
			// 坑: 只看 USAGE 会被"堆扩块"骗到(它不含垃圾), 分配速率必须用 CURRENT 算
			usageMB = Math.round(cpp.vm.Gc.memInfo64(cpp.vm.Gc.MEM_INFO_USAGE) / 104857.6) / 10;
			var curNow:Float = Math.round(cpp.vm.Gc.memInfo64(cpp.vm.Gc.MEM_INFO_CURRENT) / 104857.6) / 10;
			var rsvMB:Float = Math.round(cpp.vm.Gc.memInfo64(cpp.vm.Gc.MEM_INFO_RESERVED) / 104857.6) / 10;
			memLine = ' mem=' + usageMB + '/' + curNow + '/' + rsvMB + 'MB';
			memCell = usageMB + '/' + curNow + '/' + rsvMB;
			// 分配速率: (GC回收 + 净增量)/时长 —— 用 CURRENT(含垃圾)才是真实分配量
			if (lastAllocUsageMB >= 0)
			{
				var dt:Float = (now - lastAllocMs) / 1000;
				if (dt > 0.2)
				{
					var allocMB:Float = gcFreedAccumMB + (curNow - lastAllocUsageMB);
					if (allocMB < 0) allocMB = 0;
					memLine += ' 分配=' + Math.round(allocMB / dt) + 'MB/s';
					allocSegMB += allocMB;
					allocSegSecs += dt;
				}
			}
			lastAllocUsageMB = curNow; lastAllocMs = now; gcFreedAccumMB = 0;
			// 分配落在哪一段: 更新(游戏逻辑/脚本) vs 绘制(引擎/渲染) —— 找出 10MB/s 的源头
			if (allocUpdAcc + allocDrawAcc > 0.01)
				allocSplit = ' 分帧:更新=' + r1(allocUpdAcc / sec) + ' 绘制=' + r1(allocDrawAcc / sec);
			allocUpdAcc = 0;
			allocDrawAcc = 0;
			#end
			// 判定直方图(本秒玩家击中偏差分布)
			var judgeLine:String = '';
			if (judgeCount > 0)
			{
				var jAvg:Float = judgeSum / judgeCount;
				judgeLine = ' 判定=' + judgeCount + ' 均差=' + (jAvg >= 0 ? '+' : '') + Math.round(jAvg)
					+ 'ms 准=' + judgeBuckets[2] + ' 早=' + (judgeBuckets[3] + judgeBuckets[4])
					+ ' 晚=' + (judgeBuckets[1] + judgeBuckets[0]);
				if (judgeMissCount > 0) judgeLine += ' miss=' + judgeMissCount;
			}
			else if (judgeMissCount > 0) judgeLine = ' 判定miss=' + judgeMissCount;

			var remark:String = StringTools.trim(allocSplit + phaseLine() + noteCountLine() + allocLine() + driftLine() + judgeLine + eventSecLine());
			pushMdRow('sec', [fmt(now), shortState(curStateName()), '' + Math.round(secFrames / sec),
				r1(updAvg) + '/' + r1(updMax), r1(drawAvg) + '/' + r1(drawMax),
				r1(waitSum / Math.max(1, secFrames)) + '/' + r1(waitMax),
				r1(scriptSum / Math.max(1, secFrames)), r1(noteSum / Math.max(1, secFrames)),
				'' + gcSec, memCell, remark.length > 0 ? remark : '-']);

			// 段级累加(清零前)
			segFrames += secFrames;
			segWaitMs += waitSum;
			segScriptMs += scriptSum;
			segNoteMs += noteSum;
			#if cpp
			if (usageMB > segMemPeak) segMemPeak = usageMB;
			#end
			segJudgeN += judgeCount;
			segJudgeSum += judgeSum;
			segJudgeMiss += judgeMissCount;

			secFrames = 0; updSum = 0; updMax = 0; drawSum = 0; drawMax = 0;
			waitSum = 0; waitMax = 0; scriptSum = 0; scriptMax = 0; noteSum = 0; noteMax = 0;
			gcSec = 0; spikeSec = 0;
			judgeCount = 0; judgeMissCount = 0; judgeSum = 0;
			for (i in 0...judgeBuckets.length) judgeBuckets[i] = 0;
			secStartMs = now;
			for (i in 0...phaseSum.length) { phaseSum[i] = 0; phaseMax[i] = 0; }
			peakResidentNotes = 0;
			peakUnspawnNotes = 0;
			summariesSinceFlush++;
			if (summariesSinceFlush >= 10) flush();	// 约10秒落盘一次(整篇重写, 太频繁没必要)

			// 内存分解: 每10秒定位堆里的大头(普通贴图/ASTC/资源跟踪量)
			// D1: 默认关闭 —— 该函数每 10s 遍历整个贴图缓存+读 /proc(1~5ms I/O), 是周期性尖帧的可疑来源;
			//     需要内存归因时把 memBreakdown 置 true(或挂到调试开关)
			if (memBreakdown && now - lastBreakMs >= 10000) { lastBreakMs = now; pushMemBreakdown(now); }
		}
	}

	// 段小结: 一个状态结束时输出该段整体表现 + 全场累计
	static function pushSegSummary(now:Float):Void
	{
		var segSec:Float = (now - segStartMs) / 1000;
		if (segStartMs <= 0 || segSec < 3) return;	// 段太短(切屏抖动)不输出

		var segName:String = (segLabel != null && segLabel.length > 0 ? segLabel : shortState(curStateName()));
		var judgeCell:String = '-';
		if (segJudgeN > 0)
		{
			var avg:Float = segJudgeSum / segJudgeN;
			judgeCell = segJudgeN + '次/均差' + (avg >= 0 ? '+' : '') + Math.round(avg) + 'ms'
				+ (segJudgeMiss > 0 ? '/miss' + segJudgeMiss : '');
		}
		// 拆成三列分别写, 不再把"待均/脚本均/音符均"塞进同一个格子
		var waitCell:String = '-';
		var scriptCell:String = '-';
		var noteCell:String = '-';
		if (segFrames > 0)
		{
			waitCell = r1(segWaitMs / segFrames);
			scriptCell = r1(segScriptMs / segFrames);
			noteCell = r1(segNoteMs / segFrames);
		}
		pushMdRow('seg', [segName, '' + Math.round(segSec), '' + Math.round(segFrames / Math.max(1, segSec)),
			'' + Math.round(segMemPeak), judgeCell,
			gcTotalCnt > 0 ? gcTotalCnt + '次/' + Math.round(gcTotalMB) + 'MB' : '-',
			allocSegSecs > 3 ? '' + Math.round(allocSegMB / allocSegSecs) : '-',
			spikeTotal > 0 ? spikeTotal + '次/' + spikeMaxMs + 'ms' : '-',
			waitCell, scriptCell, noteCell]);

		// D3: 本段事件统计(高频事件不再逐条刷屏, 总量在这里给)
		if (evtCounts.keys().hasNext())
		{
			var shown:Int = 0;
			for (k => v in evtCounts)
			{
				pushMdRow('evstat', [segName, k, '' + v]);
				shown++;
				if (shown >= 12) break;	// 只列前 12 个名字, 防日志行长失控
			}
			evtCounts.clear();
		}

		flush();	// 段结束时落一次盘, 切歌/退歌后打开日志就能看到完整这一段

		segStartMs = now; segFrames = 0; segMemPeak = 0;
		segWaitMs = 0; segScriptMs = 0; segNoteMs = 0;
		segJudgeN = 0; segJudgeSum = 0; segJudgeMiss = 0;
		allocSegMB = 0; allocSegSecs = 0;
		spikeTotal = 0; spikeMaxMs = 0;		// 尖峰统计按段重置(此前跨段累计易误判)
		gcTotalCnt = 0; gcTotalMB = 0;		// GC 统计按段重置
	}

	public static function onPostUpdate():Void
	{
		if (!enabled) return;
		var now:Float = Timer.stamp() * 1000;
		var d:Float = now - updStartMs;
		lastUpdMs = d;
		updSum += d;
		if (d > updMax) updMax = d;
		#if cpp
		if (frameCurStart >= 0)
		{
			var cEnd:Float = curMBv();
			if (cEnd > frameCurStart) allocUpdAcc += cEnd - frameCurStart;
		}
		#end
	}

	public static function onPreDraw():Void
	{
		if (!enabled) return;
		drawStartMs = Timer.stamp() * 1000;
		#if cpp
		drawCurStart = curMBv();
		#end
	}

	public static function onPostDraw():Void
	{
		if (!enabled) return;
		var now:Float = Timer.stamp() * 1000;
		lastPostDrawMs = now;
		var d:Float = now - drawStartMs;
		lastDrawMs = d;
		drawSum += d;
		if (d > drawMax) drawMax = d;
		#if cpp
		if (drawCurStart >= 0)
		{
			var cEnd:Float = curMBv();
			if (cEnd > drawCurStart) allocDrawAcc += cEnd - drawCurStart;
		}
		#end
	}

	// ===== GC 事件(FPSCounter 检测到堆内存显著下降时回调) =====

	public static function onGc(dropBytes:Float):Void
	{
		if (!enabled) return;
		gcSec++;
		gcTotalCnt++;
		gcTotalMB += dropBytes / 1048576;
		gcFreedAccumMB += dropBytes / 1048576;
		pushMdRow('flow', [fmt(Timer.stamp() * 1000), 'GC',
			'-' + r1(dropBytes / 1048576) + 'MB 帧耗时=' + Math.round(frameMs) + 'ms state=' + curStateName()]);
	}

	// ===== 外部日志入口(如触控诊断): 复用缓冲与约2秒落盘节奏 =====

	public static function log(line:String):Void
	{
		if (!enabled) return;
		// 外部行(如 "[首载] 贴图 xx.png 103ms")拆成 流水表 时间/类别/内容 三列
		var tag:String = '';
		var rest:String = line;
		if (line.length > 2 && line.charCodeAt(0) == '['.code)
		{
			var end:Int = line.indexOf(']');
			if (end > 0)
			{
				tag = line.substr(1, end - 1);
				rest = line.substr(end + 1);
				if (StringTools.startsWith(rest, ' ')) rest = rest.substr(1);
			}
		}
		if (tag.length > 0) pushMdRow('flow', [fmt(Timer.stamp() * 1000), tag, rest]);
		else pushMdRow('flow', ['-', '-', line]);
	}

	// ===== 脚本回调计时: PlayState 在 callOnScripts(onUpdate/onUpdatePost) 前后打点 =====

	public static function addScriptMs(ms:Float):Void
	{
		if (!enabled || ms <= 0) return;
		scriptSum += ms;
		if (ms > scriptMax) scriptMax = ms;
	}

	// ===== 音符循环计时: PlayState 每帧遍历存活音符前后打点 =====

	public static function addNoteMs(ms:Float):Void
	{
		if (!enabled || ms <= 0) return;
		noteSum += ms;
		if (ms > noteMax) noteMax = ms;
	}

	/** Add one measured update stage (0=super/group, 1=pre-chart, 2=chart materialisation, 3=post-chart). */
	public static function addUpdatePhaseMs(id:Int, ms:Float):Void
	{
		if (!enabled || ms <= 0 || id < 0 || id >= phaseSum.length) return;
		phaseSum[id] += ms;
		if (ms > phaseMax[id]) phaseMax[id] = ms;
	}

	/** Peak counts only; caller passes already-available lengths, so no extra group scan is needed. */
	public static function noteCounts(resident:Int, unspawn:Int):Void
	{
		if (!enabled) return;
		if (resident > peakResidentNotes) peakResidentNotes = resident;
		if (unspawn > peakUnspawnNotes) peakUnspawnNotes = unspawn;
	}

	static function phaseLine():String
	{
		var frames:Float = Math.max(1, secFrames);
		return ' 阶段ms(super=' + r1(phaseSum[0] / frames) + '/' + r1(phaseMax[0])
			+ ',pre=' + r1(phaseSum[1] / frames) + '/' + r1(phaseMax[1])
			+ ',chart=' + r1(phaseSum[2] / frames) + '/' + r1(phaseMax[2])
			+ ',post=' + r1(phaseSum[3] / frames) + '/' + r1(phaseMax[3]) + ')';
	}

	static function noteCountLine():String
		return ' 峰值音符=' + peakResidentNotes + ' 未生成=' + peakUnspawnNotes;

	// ===== 事件打点: 高频事件不逐条刷日志 =====
	// 实测曲3(重 mod)一首歌 1.4 万条事件("Camera Follow Pos" 每 ~21ms 一条), 逐条写会让日志涨到 1.5 万行/首,
	// 且每条都要拼字符串; 规则: 每个名字前 EVT_LOG_EACH 次逐条记录(留原始时间戳做归因),
	// 之后只往上抛"本秒聚合", 段小结时再给一次总数。

	public static function eventMarker(name:String, value1:String, value2:String, strumTime:Float):Void
	{
		if (!enabled) return;
		var n:Int = (evtCounts.exists(name) ? evtCounts.get(name) : 0) + 1;
		evtCounts.set(name, n);
		evtSecCounts.set(name, (evtSecCounts.exists(name) ? evtSecCounts.get(name) : 0) + 1);
		if (n <= EVT_LOG_EACH)
			pushMdRow('event', [fmt(Timer.stamp() * 1000), name, value1, value2, Math.round(strumTime) + 'ms']);
	}

	// 本秒聚合(取用即清空); 无事件返回空串, 不占日志行
	static function eventSecLine():String
	{
		if (!evtSecCounts.keys().hasNext()) return '';
		var s:String = ' 事件:';
		for (k => v in evtSecCounts) s += k + '=' + v + ' ';
		evtSecCounts.clear();
		return s;
	}

	// ===== 进歌耗时分解: 各阶段相对打点(点歌时 reset, 跨状态累计毫秒) =====

	public static var loadMarkT0:Float = 0;

	public static function loadMark(label:String):Void
	{
		if (!enabled) return;
		#if sys
		var now:Float = Timer.stamp() * 1000;
		if (loadMarkT0 <= 0) loadMarkT0 = now;
		pushMdRow('flow', ['+' + r1(now - loadMarkT0) + 'ms', '进歌', label]);
		#end
	}

	public static function loadMarkReset():Void
	{
		loadMarkT0 = 0;
	}

	// ===== 内部 =====

	// ===== 分配归因(诊断) =====
	// 用法: var h0 = PerfProbe.heapMB(); ...热点代码...; PerfProbe.addAlloc("溅射", h0);
	// 每秒汇总行会输出 "分:标签=MB ...", 用来定位周期性堆增长来自哪里
	static var allocLabels:Map<String, Float> = new Map<String, Float>();

	#if cpp
	public static inline function heapMB():Float
		return cpp.vm.Gc.memInfo64(cpp.vm.Gc.MEM_INFO_USAGE) / 1048576.0;

	// CURRENT = 当前实际占用(含未回收垃圾), 只有它能反映真实分配量
	public static inline function curMBv():Float
		return cpp.vm.Gc.memInfo64(cpp.vm.Gc.MEM_INFO_CURRENT) / 1048576.0;
	#else
	public static inline function heapMB():Float return 0;
	public static inline function curMBv():Float return 0;
	#end

	public static inline function addAlloc(label:String, h0:Float):Void
	{
		#if cpp
		var d:Float = heapMB() - h0;
		if (d > 0.05)	// 忽略 50KB 以下噪声
			allocLabels.set(label, (allocLabels.exists(label) ? allocLabels.get(label) : 0) + d);
		#end
	}

	static function allocLine():String
	{
		var s:String = '';
		for (k => v in allocLabels) s += k + '=' + r1(v) + ' ';
		if (s.length < 1) return '';
		allocLabels.clear();
		return ' 分:' + s;
	}

	// ===== Markdown 输出 =====
	// 旧实现是"第一次出现某表时写节标题，之后所有行一律 append 到文件末尾"，
	// 结果后面再来的旧表行会掉进最后一个节里：谱面事件表混进 fps/内存/GC 行，完全读不懂。
	// 现在每张表单独缓冲行，落盘时按固定节序整篇重写 —— 每张表只会出现在自己的小节下。

	static var fileHead:Array<String> = [];	// 文件开头的说明
	static var mdRows:Map<String, Array<String>> = new Map();	// 表名 → 该表的行
	static var mdTrimmed:Map<String, Int> = new Map();	// 表名 → 被裁掉的早期行数
	static var mdDirty:Bool = false;
	static var mdSections:Array<String> = ['env', 'seg', 'sec', 'spike', 'event', 'evstat', 'flow', 'mem'];

	// 每张表保留最近多少行(行太多会拖慢整篇重写, 也给文件大小封顶)
	static function mdCapOf(table:String):Int
	{
		return switch (table)
		{
			case 'env': 12;
			case 'seg': 80;
			case 'sec': 1200;	// 约 20 分钟每秒采样, 再往前只留最近的
			case 'spike': 400;
			case 'event': 200;
			case 'evstat': 200;
			case 'flow': 600;
			case 'mem': 120;
			default: 200;
		}
	}

	static function mdHeaderOf(table:String):String
	{
		return switch (table)
		{
			case 'env': '## 环境\n\n设备与引擎基本信息。\n\n| 项目 | 值 |\n| --- | --- |';
			case 'seg': '## 段小结\n\n每切换一个界面（标题 / 主菜单 / 选曲 / 打歌 …）输出一行，讲这一段的整体表现。\n- 判定：这一段打中多少次、平均偏差几毫秒、miss 几次\n- GC：回收几次 / 一共回收多少 MB；尖帧：超过 40ms 的帧数 / 其中最大耗时\n- 等待 / 脚本 / 音符：段内每帧的平均耗时（ms），含义同「每秒采样」\n\n| 界面段 | 时长(s) | 平均fps | 内存峰值(MB) | 判定(次数/平均偏差) | GC(次数/共回收) | 分配速率(MB/s) | 尖帧(次数/峰值) | 等待均ms | 脚本均ms | 音符均ms |\n| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |';
			case 'sec': '## 每秒采样\n\n每行 = 1 秒的汇总。卡在哪一秒，就看这一行的更新 / 绘制 / 等待谁最大。\n- 更新ms 均/峰：游戏逻辑（含 mod 脚本）每帧耗时，均值/峰值\n- 绘制ms 均/峰：渲染每帧耗时，均值/峰值\n- 等待ms 均/峰：等垂直同步的空档（大 = CPU 在等 GPU，优化逻辑没用）\n- 脚本ms / 音符ms：Lua·HScript 回调 / 音符循环每帧平均耗时\n- GC次：本秒回收次数；内存MB：存活/当前(含垃圾)/已预留\n- 备注：音画漂移 drift、判定分布、事件聚合等附加信息\n\n| 时间 | 状态 | fps | 更新ms 均/峰 | 绘制ms 均/峰 | 等待ms 均/峰 | 脚本ms | 音符ms | GC次 | 内存MB 存活/当前/预留 | 备注 |\n| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |';
			case 'spike': '## 尖帧\n\n超过 40ms 的帧逐帧列出（每秒最多 10 条），一行 = 一帧，能直接看出这一帧卡在哪段。\n- 耗时ms = 这一帧总时长；更新ms = 逻辑段；绘制ms = 渲染段；等待ms = 等垂直同步\n- 堆增量MB = 这一帧堆内存净增减（正 = 大量分配，负 = 正好回收）\n\n| 时间 | 状态 | 耗时ms | 更新ms | 绘制ms | 等待ms | 堆增量MB |\n| --- | --- | --- | --- | --- | --- | --- |';
			case 'evstat': '## 事件统计\n\n每个界面段内谱面事件的触发次数（每段最多列 12 个）。\n\n| 界面段 | 事件名 | 触发次数 |\n| --- | --- | --- |';
			case 'event': '## 谱面事件\n\n每个事件名最多逐条记录前 ' + EVT_LOG_EACH + ' 次（更多次数只在「事件统计」里计数）。\n- 事件名：谱面事件类型\n- 参数1 / 参数2：事件自带参数，含义随事件名不同，常见对照见下\n- 谱面位置ms：该事件在歌曲时间轴上的毫秒位置\n\n参数对照（引擎内置事件）：\n\n| 事件名 | 参数1 | 参数2 |\n| --- | --- | --- |\n| Play Animation | 动画名 | 角色（bf / gf / dad，或 1=bf、2=gf） |\n| Change Character | 角色（bf / dad / gf） | 换成的新角色名 |\n| Alt Idle Animation | 角色（bf / dad / gf） | idle 后缀（空 = 恢复默认） |\n| Add Camera Zoom | 游戏相机缩放增量 | HUD 相机缩放增量 |\n| Camera Follow Pos | 镜头 X 坐标 | 镜头 Y 坐标 |\n| Change Scroll Speed | 滚动速度倍率 | 过渡时长（秒，0 = 立即生效） |\n\nmod 自定义事件（Asbel / Flash Camera / HideUI 等）的参数含义看对应 mod 脚本。\n\n| 时间 | 事件名 | 参数1 | 参数2 | 谱面位置ms |\n| --- | --- | --- | --- | --- |';
			case 'flow': '## 流水\n\n一次性记录，按发生先后排列。看「类别」列区分：\n- 进歌：进歌流程各阶段耗时（时间列是 +xxxms，相对点歌时刻）\n- 首载：贴图 / 音频第一次解码耗时\n- GC：一次堆回收，内容 = 回收量 + 当帧耗时 + 所在状态\n- 音画：起播对齐实测偏差\n- 堆：进歌结束时的堆回收情况\n\n| 时间 | 类别 | 内容 |\n| --- | --- | --- |';
			case 'mem': '## 内存分解\n\n每 10 秒一次的内存体检，回答"这些内存到底是谁占的"。\n- 堆内贴图：进 hxcpp 堆的普通位图（张数 / 估算 MB）\n- GPU化：上传显存、数据不在堆但照样占 RSS 的纹理\n- ASTC：压缩纹理张数；跟踪图/音：Paths 记录的资源数\n- 曲目 与 RSS-MB：当前歌曲名与进程真实内存\n- 堆外MB 构成：RSS 减堆之后的占用（显存 ≈ GPU 纹理，音频 ≈ PCM，其他 = 驱动/系统）\n- 堆内大图Top：单张 ≥4MB 的图前 5；显存大图Top：单张 ≥8MB 的显存图前 5\n- 常驻对象：打歌中的音符 / 未生成音符 / 事件 / 当前角色\n\n| 时间 | 堆内贴图 张/MB | GPU化 张/约MB | ASTC张 | 跟踪图/音 | 音频 轨/MB | 曲目 与 RSS-MB | 堆外MB 构成 | 堆内大图Top | 显存大图Top | 常驻对象 |\n| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |';
			default: null;
		}
	}

	static function pushMdRow(table:String, cells:Array<String>):Void
	{
		if (!enabled) return;
		if (mdSections.indexOf(table) < 0) return;	// 表名白名单, 避免每行都拼一遍表头
		var line:String = '';
		for (c in cells)
			line += '| ' + StringTools.replace(c == null ? '-' : c, '|', '/') + ' ';
		line += '|';
		var rows:Array<String> = mdRows.get(table);
		if (rows == null)
		{
			rows = [];
			mdRows.set(table, rows);
		}
		rows.push(line);
		var cap:Int = mdCapOf(table);
		if (cap > 0 && rows.length > cap)
		{
			var over:Int = rows.length - cap;
			rows.splice(0, over);
			mdTrimmed.set(table, (mdTrimmed.exists(table) ? mdTrimmed.get(table) : 0) + over);
		}
		mdDirty = true;
	}

	static function flush():Void
	{
		#if sys
		if (filePath == null || !mdDirty) return;
		#if cpp
		var h0:Float = heapMB();
		#end
		try
		{
			var sb:StringBuf = new StringBuf();
			for (line in fileHead)
			{
				sb.add(line);
				sb.add('\n');
			}
			for (table in mdSections)
			{
				var rows:Array<String> = mdRows.get(table);
				if (rows == null || rows.length == 0) continue;
				var head:String = mdHeaderOf(table);
				if (head == null) continue;
				sb.add(head);
				sb.add('\n');	// 表头行和第一行数据之间不能有空行, 否则 Markdown 表格会被截断
				for (row in rows)
				{
					sb.add(row);
					sb.add('\n');
				}
				var trimmed:Int = (mdTrimmed.exists(table) ? mdTrimmed.get(table) : 0);
				if (trimmed > 0)
				{
					sb.add('\n（本表只保留最近 ' + rows.length + ' 行，更早的 ' + trimmed + ' 行已省略）\n');
				}
				sb.add('\n');
			}
			File.saveContent(filePath, sb.toString());
			mdDirty = false;
			summariesSinceFlush = 0;
		}
		catch (e:Dynamic)
		{
			enabled = false;	// 写盘出错就停用, 避免反复异常
		}
		#if cpp
		addAlloc('日志', h0);
		#end
		#end
	}

	static function fmt(nowMs:Float):String
	{
		return r1((nowMs - startMs) / 1000) + 's';
	}

	static function r1(v:Float):String
	{
		return '' + (Math.round(v * 10) / 10);
	}

	// 状态名中文短名
	static function shortState(full:String):String
	{
		var s:String = full;
		s = StringTools.replace(s, 'CustomFadeTransition', '过渡');
		s = StringTools.replace(s, 'GameplayChangersSubstate', '玩法面板');
		s = StringTools.replace(s, 'PauseSubState', '暂停');
		s = StringTools.replace(s, 'GameoverState', '败北');
		s = StringTools.replace(s, 'TitleState', '标题');
		s = StringTools.replace(s, 'MainMenuState', '主菜单');
		s = StringTools.replace(s, 'FreeplayState', '选曲');
		s = StringTools.replace(s, 'StoryMenuState', '故事');
		s = StringTools.replace(s, 'OptionsState', '设置');
		s = StringTools.replace(s, 'PlayState', '打歌');
		s = StringTools.replace(s, 'ChartingState', '编辑器');
		s = StringTools.replace(s, 'State', '');
		s = StringTools.replace(s, 'SubState', '');
		return s;
	}

	static inline function curStateName():String
	{
		var n:String = Type.getClassName(Type.getClass(FlxG.state));
		var name:String = (n != null) ? n.substr(n.lastIndexOf('.') + 1) : 'null';
		if (FlxG.state.subState != null)
		{
			var sn:String = Type.getClassName(Type.getClass(FlxG.state.subState));
			name += '+' + ((sn != null) ? sn.substr(sn.lastIndexOf('.') + 1) : 'SubState');
		}
		return name;
	}

	// ===== 内存分解(每10秒): 普通BitmapData按RGBA估堆占用, ASTC只计张数(数据在显存) =====

	static function pushMemBreakdown(nowMs:Float):Void
	{
		#if cpp
		var texCnt:Int = 0;
		var texMB:Float = 0;
		var bigTex:Array<{n:String, mb:Float}> = [];
		var astcCnt:Int = 0;
		var gpuCnt:Int = 0;
		// 显存侧估算: GPU 化纹理(README: 数据在 GL, 不进 hxcpp 堆)照样占 rss,
		// 曲2 实测 rss 1.9~2.6GB 而堆只有 300MB —— 这部分必须单独算, 否则"堆外"永远是个黑盒
		var gpuMB:Float = 0;
		var gpuBig:Array<{n:String, mb:Float}> = [];
		var shortKey = function(k:String):String
		{
			var s2:String = k;
			var sl:Int = s2.lastIndexOf('/');
			if (sl >= 0) s2 = s2.substr(sl + 1);
			return s2;
		};
		@:privateAccess
		for (key in FlxG.bitmap._cache.keys())
		{
			var g:FlxGraphic = FlxG.bitmap._cache.get(key);
			if (g == null || g.bitmap == null) continue;
			#if ASTC_SUPPORT
			if (Std.isOfType(g.bitmap, backend.astcsupport.openfl.display.ASTCBitmapData)) { astcCnt++; continue; }
			#end
			if (!g.bitmap.readable)	// GPU化纹理: 数据在GL, 零堆占用 —— 但显存照样进 rss
			{
				gpuCnt++;
				var gmb:Float = g.bitmap.width * g.bitmap.height * 4 / 1048576;
				gpuMB += gmb;
				if (gmb >= 8) gpuBig.push({n: shortKey(key), mb: gmb});
				continue;
			}
			texCnt++;
			var oneMB:Float = g.bitmap.width * g.bitmap.height * 4 / 1048576;
			texMB += oneMB;
			// 堆里最大的 5 张图: "占内存怎么压" 的直接依据
			if (oneMB >= 4)
			{
				var shortName:String = key;
				var slash:Int = shortName.lastIndexOf('/');
				if (slash >= 0) shortName = shortName.substr(slash + 1);
				bigTex.push({n: shortName, mb: oneMB});
			}
		}
		bigTex.sort(function(a, b) return (a.mb > b.mb) ? -1 : ((a.mb < b.mb) ? 1 : 0));
		var bigLine:String = '';
		var bigN:Int = bigTex.length < 5 ? bigTex.length : 5;
		for (i in 0...bigN) bigLine += ' ' + bigTex[i].n + '=' + Math.round(bigTex[i].mb) + 'MB';
		bigTex.resize(0);
		// 显存侧 Top5(>=8MB): 曲2 那 1.5~2.2GB 堆外到底是哪几张图撑起来的
		gpuBig.sort(function(a, b) return (a.mb > b.mb) ? -1 : ((a.mb < b.mb) ? 1 : 0));
		var gpuLine:String = '';
		var gpuN:Int = gpuBig.length < 5 ? gpuBig.length : 5;
		for (i in 0...gpuN) gpuLine += ' ' + gpuBig[i].n + '=' + Math.round(gpuBig[i].mb) + 'MB';
		gpuBig.resize(0);
		var rssMB:Float = readRssMB();
		// 音频 PCM 驻留估算: lime Android 解码为 44.1kHz/16bit/立体声 = 176.4 B/ms = 0.00016822 MB/ms
		var audioCnt:Int = 0;
		var audioMB:Float = 0;
		@:privateAccess
		{
			if (FlxG.sound.music != null && FlxG.sound.music._sound != null)
			{
				audioCnt++;
				audioMB += FlxG.sound.music._sound.length * 0.00016822;
			}
			for (snd in FlxG.sound.list)
			{
				if (snd != null && snd._sound != null)
				{
					audioCnt++;
					audioMB += snd._sound.length * 0.00016822;
				}
			}
		}
		var rssKnown:Bool = rssMB >= 0;
		var outsideMB:Float = rssKnown ? rssMB - cpp.vm.Gc.memInfo64(cpp.vm.Gc.MEM_INFO_RESERVED) / 1048576.0 : -1;
		var residentCell:String = '-';
		var ps:states.PlayState = states.PlayState.instance;
		if (ps != null)
		{
			@:privateAccess
			residentCell = '音符=' + ps.notes.members.length + ' 未生成=' + ps.unspawnNotes.length
				+ ' 事件=' + ps.eventNotes.length
				+ ' 角色=' + (ps.boyfriend != null ? ps.boyfriend.curCharacter : '-') + '/' + (ps.dad != null ? ps.dad.curCharacter : '-');
		}
		pushMdRow('mem', [fmt(nowMs),
			texCnt + '张/' + Math.round(texMB) + 'MB',
			gpuCnt + '张/~' + Math.round(gpuMB) + 'MB', '' + astcCnt,
			Lambda.count(Paths.currentTrackedAssets) + '/' + Lambda.count(Paths.currentTrackedSounds),
			audioCnt + '轨/~' + Math.round(audioMB) + 'MB',
			(states.PlayState.SONG != null ? states.PlayState.SONG.song : '-')
				+ (rssKnown ? ' rss=' + Math.round(rssMB) + 'MB' : ''),
			rssKnown ? (Math.round(outsideMB) + 'MB(显存≈' + Math.round(gpuMB) + ' 音≈' + Math.round(audioMB)
				+ ' 其他≈' + Math.round(outsideMB - gpuMB - audioMB) + ')') : '-',
			bigLine.length > 0 ? StringTools.trim(bigLine) : '-',
			gpuLine.length > 0 ? StringTools.trim(gpuLine) : '-',
			residentCell]);
		#end
	}

	// 进程真实内存(VmRSS): 含音频PCM/GPU驱动等 hxcpp堆之外的开销, 差值=堆外占用
	// 注意: /proc 文件 size=0, lime 按大小读会得到空串 —— 必须用 FileInput 流式读
	static var rssFailLogged:Bool = false;

	static function readRssMB():Float
	{
		#if (cpp && mobile)
		try
		{
			var s:String = readProcFile('/proc/self/status');
			var idx:Int = s.indexOf('VmRSS:');
			if (idx >= 0)
			{
				var endIdx:Int = s.indexOf('kB', idx);
				if (endIdx > idx)
				{
					var v:Float = Std.parseFloat(s.substr(idx + 6, endIdx - idx - 6));
					if (!Math.isNaN(v) && v >= 0) return v / 1024;
				}
			}
		}
		catch (e:Dynamic) {}
		try
		{
			var stat:String = readProcFile('/proc/self/stat');
			var closeIdx:Int = stat.lastIndexOf(')');
			if (closeIdx >= 0)
			{
				var parts:Array<String> = stat.substr(closeIdx + 2).split(' ');
				if (parts.length > 22)
				{
					var pages:Float = Std.parseFloat(parts[22]);
					if (!Math.isNaN(pages) && pages > 0) return pages * 4096 / 1048576;
				}
			}
		}
		catch (e2:Dynamic) {}
		if (!rssFailLogged)
		{
			rssFailLogged = true;
			pushMdRow('flow', ['-', 'rss', '进程内存读取失败(两种途径均不可用)']);
		}
		#end
		#if cpp
		try
		{
			var tm:Float = openfl.system.System.totalMemory / 1048576.0;
			if (tm > 0) return tm;
		}
		catch (eTm:Dynamic) {}
		#end
		return -1;
	}

	static function readProcFile(path:String):String
	{
		var input:sys.io.FileInput = sys.io.File.read(path, false);
		var bytes = input.readAll();
		input.close();
		return bytes.toString();
	}

	// 从 build.prop 类文本取 key= 行的值
	static function readPropLine(content:String, key:String):String
	{
		var idx:Int = content.indexOf(key + '=');
		if (idx < 0) return null;
		var endIdx:Int = content.indexOf('\n', idx);
		if (endIdx < 0) endIdx = content.length;
		return content.substr(idx + key.length + 1, endIdx - idx - key.length - 1);
	}

	// ===== 判定直方图(玩家击中偏差, 按秒聚合) =====
	// 约定: rawDiff = note.strumTime - songPosition (正=按早, 负=按晚), 已除以 playbackRate 与判定窗口同尺度
	static var judgeCount:Int = 0;
	static var judgeMissCount:Int = 0;
	static var judgeSum:Float = 0;
	static var judgeBuckets:Array<Int> = [0,0,0,0,0];	// [晚>90, 晚45-90, ±45准, 早45-90, 早>90]

	public static function onJudge(rawDiff:Float, miss:Bool = false):Void
	{
		if (!enabled) return;
		if (miss) { judgeMissCount++; return; }
		judgeCount++;
		judgeSum += rawDiff;
		if (rawDiff <= -90) judgeBuckets[0]++;
		else if (rawDiff < -45) judgeBuckets[1]++;
		else if (rawDiff <= 45) judgeBuckets[2]++;
		else if (rawDiff <= 90) judgeBuckets[3]++;
		else judgeBuckets[4]++;
	}

	// 音画时钟漂移: music.time(音频真实位置) - Conductor.songPosition(谱面时钟)
	// 正值=谱面时钟落后(音符会晚到), 持续增大=谱面被"放慢"的直接证据; rate=回放速度(gameplaySettings 持久化)
	// v= 人声轨与伴奏轨的位置差(vocals.time - music.time): |v| 大了才会触发 stepHit 的人声重同步
	static function driftLine():String
	{
		#if cpp
		var ps = states.PlayState.instance;
		if (ps == null || FlxG.sound.music == null || !FlxG.sound.music.playing) return '';
		@:privateAccess if (!ps.generatedMusic) return '';
		var drift:Float = FlxG.sound.music.time - Conductor.songPosition;
		var vocalDelta:Float = 0;
		if (ps.vocals != null && ps.vocals.length > 0) vocalDelta = ps.vocals.time - FlxG.sound.music.time;
		return ' drift=' + Math.round(drift) + 'ms v=' + Math.round(vocalDelta) + 'ms rate=' + r1(ps.playbackRate);
		#end
		return '';
	}
}
