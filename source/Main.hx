package;

import debug.FPSCounter;
import flixel.graphics.FlxGraphic;
import flixel.FlxGame;
import flixel.FlxState;
import haxe.io.Path;
import openfl.Assets;
import openfl.Lib;
import openfl.display.Sprite;
import openfl.events.Event;
import openfl.display.StageScaleMode;
import lime.app.Application;
#if mobile
import mobile.backend.MobileUtil;
#end
import states.TitleState;
#if linux
import lime.graphics.Image;
#end
// crash handler stuff
#if CRASH_HANDLER
import openfl.events.UncaughtErrorEvent;
import haxe.CallStack;
import haxe.io.Path;
#end

#if linux
@:cppInclude('./external/gamemode_client.h')
@:cppFileCode('
	#define GAMEMODE_AUTO
')
#end
class Main extends Sprite
{
	var game = {
		width: 1280, // WINDOW width
		height: 720, // WINDOW height
		initialState: TitleState, // initial game state
		zoom: -1.0, // game state bounds
		framerate: 60, // default framerate
		skipSplash: true, // if the default flixel splash screen should be skipped
		startFullscreen: false // if the game should start at fullscreen mode
	};

	public static var fpsVar:FPSCounter;

	// You can pretty much ignore everything from here on - your code should go in your states.

	public static function main():Void
	{
		backend.BootTrace.mark('Haxe main enter');
		Lib.current.addChild(new Main());
	}

	public function new()
	{
		super();
		backend.BootTrace.mark('Main.new after super');

		// ===== GC 调参: hxcpp 裸默认在 300-450MB 堆+10-20MB/s 分配率下 0.4-1.1s/次 GC(P90 暂停 43ms)≈尖帧风暴 =====
		// 拉大余量换平滑: 预计 GC 频率降 5-10x; 代价=堆多占 100-300MB(5GB 机器可承受)
		// 第二轮(实测 perf_log): 打歌时堆 400-570MB、每 ~15s 一次回收 130-160MB、单次停顿 60-90ms(音频同时静音)。
		// 抬到 96MB 后回收间隔约翻倍(每次仍 ~60-90ms, 但次数减半) → 每分钟总停顿明显下降。
		// 第七轮(实测 perf_log, 61fps 基线): 打歌中仍有两类内存停顿 ——
		//   ① 进歌头 2 秒 "堆+103.7MB" 那帧 待=84ms(连带后面两帧 80/90ms), 就是现扩堆;
		//   ② 每 ~20s 一次 12~17ms 的小回收。
		// 把空闲余量再抬一档, 让堆在【加载屏】里就长到位, 打歌中不再现扩; 同时回收次数再降一半。
		// 代价: 预留多占 ~64MB(曲2 实测堆 345MB → 预留约 505MB, 5GB 机器可承受)。
		#if cpp
		// SeiunEngine hxcpp fork: 强制回收会释放全空块组, 堆不再只涨不缩, 水位降回 96MB/40% 省 RSS
		cpp.vm.Gc.setMinimumFreeSpace(96 * 1024 * 1024);
		cpp.vm.Gc.setTargetFreeSpacePercentage(40);
		#end
		backend.BootTrace.mark('GC settings done');

        #if mobile
		StorageSystem.getPermissions();
		backend.BootTrace.mark('permissions done');
		StorageSystem.migrateLegacyDirectory();
		backend.BootTrace.mark('legacy migration done');
		var __dataDir:String = StorageSystem.getDirectory();
		try
		{
			if (!FileSystem.exists(__dataDir)) FileSystem.createDirectory(__dataDir);
			Sys.setCwd(__dataDir);
		}
		catch (e:Dynamic)
		{
			PopUp.showAlert("Storage Error", "Cannot access storage. Please grant permission and restart the game.", "OK");
			lime.system.System.exit(0);
		}
		// 真实触屏按下时刻登记(配合 lime-modified 的 timestamp 透传, 供异步判定使用)
		mobile.backend.input.TouchPressTime.init();
		backend.BootTrace.mark('TouchPressTime init done');

		// 运行日志环: 接管全局 trace, 崩溃报告会附带最近 600 行
		backend.DebugLog.init();
		backend.BootTrace.mark('DebugLog init done');

		FlxG.signals.preUpdate.add(function()
		{
			MobileUtil.updateInputMethod();
		});
		backend.AndroidMouseBridge.init();
		backend.BootTrace.mark('AndroidMouseBridge init done');

		// 性能探测点: 默认关闭(只保留崩溃处理器写 crash/*.txt), 关闭时不注册每帧信号
		backend.PerfProbe.init();
		backend.BootTrace.mark('PerfProbe init done');
		// 信号常驻注册: onXxx 内部会按 enabled 早退, 开销只有一次函数调用;
		// 这样设置里随时可以打开「性能诊断」而不必重启游戏
		FlxG.signals.preUpdate.add(function() { backend.PerfProbe.onPreUpdate(); });
		FlxG.signals.postUpdate.add(function() { backend.PerfProbe.onPostUpdate(); });
		FlxG.signals.preDraw.add(function() { backend.PerfProbe.onPreDraw(); });
		FlxG.signals.postDraw.add(function() { backend.PerfProbe.onPostDraw(); });
		backend.BootTrace.mark('Main.new signals done');
		#end

		if (stage != null)
		{
			backend.BootTrace.mark('calling init()');
			init();
		}
		else
		{
			addEventListener(Event.ADDED_TO_STAGE, init);
		}
	}

	private function init(?E:Event):Void
	{
		if (hasEventListener(Event.ADDED_TO_STAGE))
		{
			removeEventListener(Event.ADDED_TO_STAGE, init);
		}

		setupGame();
	}

	private function setupGame():Void
	{
		backend.BootTrace.mark('setupGame enter');
		#if desktop
		var stageWidth:Int = Lib.current.stage.stageWidth;
		var stageHeight:Int = Lib.current.stage.stageHeight;

		if (game.zoom == -1.0)
		{
			var ratioX:Float = stageWidth / game.width;
			var ratioY:Float = stageHeight / game.height;
			game.zoom = Math.min(ratioX, ratioY);
			game.width = Math.ceil(stageWidth / game.zoom);
			game.height = Math.ceil(stageHeight / game.zoom);
		}
		#end

		#if LUA_ALLOWED Lua.set_callbacks_function(cpp.Callable.fromStaticFunction(psychlua.CallbackHandler.call)); #end
		Controls.instance = new Controls();
		backend.BootTrace.mark('Controls created');
		ClientPrefs.loadDefaultKeys();
		backend.BootTrace.mark('ClientPrefs keys loaded');
		#if ACHIEVEMENTS_ALLOWED Achievements.load(); #end
		backend.BootTrace.mark('Achievements loaded');
		backend.BootTrace.mark('before FlxGame addChild');
		#if mobile
		// Android 的 SDL 主循环在部分机型上不遵守 stage.frameRate(尤其 vl sync 关闭时),
		// 先放一个无画面的限帧节点, 在每个原生帧最前面按用户帧率休眠补齐间隔。
		addChild(new MobileFrameLimiter());
		#end
		addChild(new FlxGame(game.width, game.height, game.initialState, #if (flixel < "5.0.0") game.zoom, #end game.framerate, game.framerate,
			game.skipSplash, game.startFullscreen));
		backend.BootTrace.mark('FlxGame addChild done');

		fpsVar = new FPSCounter(10, 3, 0xFFFFFF);
		addChild(fpsVar);
		Lib.current.stage.align = "tl";
		Lib.current.stage.scaleMode = StageScaleMode.NO_SCALE;

		// 从后台回来: 部分机型/驱动会把帧率或交换间隔重置(实测 250 → 120),
		// 这里重新把用户帧率设置打回去; 也覆盖多次切后台。
		Lib.current.stage.addEventListener(Event.ACTIVATE, onStageActivate);
		if (fpsVar != null)
		{
			fpsVar.visible = ClientPrefs.data.showFPS;
			fpsVar.applyPrefs();
		}

		#if linux
		var icon = Image.fromFile("icon.png");
		Lib.current.stage.window.setIcon(icon);
		#end

		#if html5
		FlxG.autoPause = false;
		FlxG.mouse.visible = false;
		#end

		#if android
		FlxG.android.preventDefaultKeys = [BACK];
		#end

		#if CRASH_HANDLER
		Lib.current.loaderInfo.uncaughtErrorEvents.addEventListener(UncaughtErrorEvent.UNCAUGHT_ERROR, onCrash);
		#end
		backend.BootTrace.mark('crash handler registered');

		// 启动时按"不限帧"配置一次(vsync=false), 与 Project.xml 对齐
		applyFramerateAndVsync();
		// 切后台再回来: 驱动重建 EGL 表面时可能把 swap interval 重置为 1(vsync),
		// 表现是帧率从 250 掉到 120 且回不来。回来后连续几帧重新关 vsync + 重设帧率。
		FlxG.signals.postUpdate.add(function() {
			if (vsyncFixFrames > 0)
			{
				vsyncFixFrames--;
				applyFramerateAndVsync();
			}
		});

		#if DISCORD_ALLOWED
		DiscordClient.prepare();
		#end

		// shader coords fix
		FlxG.signals.gameResized.add(function(w, h)
		{
			if (FlxG.cameras != null)
			{
				for (cam in FlxG.cameras.list)
				{
					if (cam != null && cam.filters != null)
						resetSpriteCache(cam.flashSprite);
				}
			}

			if (FlxG.game != null)
				resetSpriteCache(FlxG.game);
		});
	}

	static function resetSpriteCache(sprite:Sprite):Void
	{
		@:privateAccess {
			sprite.__cacheBitmap = null;
			sprite.__cacheBitmapData = null;
		}
	}

	// Code was entirely made by sqirra-rng for their fnf engine named "Izzy Engine", big props to them!!!
	// very cool person for real they don't get enough credit for their work
	#if CRASH_HANDLER
	// ===== 崩溃报告辅助: 列出缺帧精灵 =====
	static var nulFound:Int = 0;	// 缺帧精灵已记录条数(限制报告体积)

	/** 顶层成员清单: 崩溃报告里 state/11 这类下标到底对应哪个组 */
	static function collectTopMembers():String
	{
		var sb:StringBuf = new StringBuf();
		try
		{
			var mem:Array<Dynamic> = groupMembersOf(FlxG.state);
			if (mem == null) return '';
			var n:Int = 0;
			for (i in 0...mem.length)
			{
				var m:Dynamic = mem[i];
				var cls:String = 'null';
				if (m != null)
				{
					try { cls = Type.getClassName(Type.getClass(m)); } catch (e:Dynamic) {}
				}
				sb.add('  ' + i + ':' + cls + '\n');
				if (++n >= 40) break;
			}
		}
		catch (e:Dynamic) {}
		return sb.toString();
	}

	static function collectNullFrameSprites():String
	{
		nulFound = 0;
		var sb:StringBuf = new StringBuf();
		walkState(FlxG.state, "state", sb, 0);
		return sb.toString();
	}

	static function walkState(obj:Dynamic, path:String, sb:StringBuf, depth:Int):Void
	{
		if (obj == null || depth > 8 || nulFound >= 40) return;
		var mem:Array<Dynamic> = groupMembersOf(obj);
		if (mem == null) return;
		for (i in 0...mem.length)
		{
			var m:Dynamic = mem[i];
			if (m == null) continue;
			var cls:String = "?";
			try { cls = Type.getClassName(Type.getClass(m)); } catch (e:Dynamic) {}
			var child:String = path + '/' + i + ':' + cls;
			var sub:Array<Dynamic> = groupMembersOf(m);
			if (sub != null)
			{
				walkState(m, child, sb, depth + 1);
				continue;
			}
			if (!Std.isOfType(m, flixel.FlxSprite)) continue;
			var spr:FlxSprite = cast m;
			if ((spr.frames == null || spr.frame == null) && nulFound < 40)
			{
				nulFound++;
				var extra:String = '';
				if (Std.isOfType(spr, objects.Character))
				{
					var ch:objects.Character = cast spr;
					extra = ch.isAnimateAtlas ? ' (animate)' : ' (sparrow)';
				}
				sb.add('  - ' + child + (spr.visible ? '' : ' (hidden)') + extra + '\n');
			}
		}
	}

	/** 取组成员: FlxTypedGroup 是普通字段, FlxTypedSpriteGroup 是 getter(hxcpp Reflect.field 读不到) */
	static function groupMembersOf(o:Dynamic):Array<Dynamic>
	{
		var c:Class<Dynamic> = Type.getClass(o);
		while (c != null)
		{
			var n:String = Type.getClassName(c);
			if (n == 'flixel.group.FlxTypedSpriteGroup')
			{
				var sg:flixel.group.FlxSpriteGroup.FlxTypedSpriteGroup<flixel.FlxSprite> = cast o;
				return cast sg.members;
			}
			if (n == 'flixel.group.FlxTypedGroup')
			{
				var g:flixel.group.FlxGroup.FlxTypedGroup<flixel.FlxBasic> = cast o;
				return cast g.members;
			}
			c = Type.getSuperClass(c);
		}
		return null;
	}

	// 从后台回来的修复窗口: 连续 6 帧重设 vsync/帧率, 覆盖"表面刚重建还没生效"的情况
	static var vsyncFixFrames:Int = 0;

	function onStageActivate(e:Event):Void
	{
		vsyncFixFrames = 6;
		applyFramerateAndVsync();
	}

	/** 关掉垂直同步(swap interval = 0)并重新应用用户帧率设置 */
	function applyFramerateAndVsync():Void
	{
		try
		{
			var win = Lib.application.window;
			if (win != null) win.vsync = false;	// lime: 运行时调用 lime_window_set_vsync
		}
		catch (eVsync:Dynamic) {}

		if (ClientPrefs.data == null) return;
		var f:Int = ClientPrefs.data.framerate;
		if (f > 0)
		{
			FlxG.updateFramerate = f;
			FlxG.drawFramerate = f;
		}
	}

	function onCrash(e:UncaughtErrorEvent):Void
	{
		backend.BootTrace.mark('CRASH handler entered: ' + Std.string(e.error).substr(0, 160));
		var errMsg:String = "";
		var path:String;
		var callStack:Array<StackItem> = CallStack.exceptionStack(true);
		var dateNow:String = Date.now().toString();

		dateNow = dateNow.replace(" ", "_");
		dateNow = dateNow.replace(":", "'");

		path = "crash/" + "YukiEngine_" + dateNow + ".txt";

		var errorStr:String = Std.string(e.error);
		var firstStack:String = '';
		var stackStr:String = '';

		for (stackItem in callStack)
		{
			switch (stackItem)
			{
				case FilePos(si, file, line, column):
					var prefix:String = '';
					if (si != null)
						prefix = Std.string(si) + " / ";
					// E1: 原先同一作用域里声明了两次 lineStr(release 会编译报错)
					var lineStr:String = "  at " + prefix + file + " (line " + line + ")";
					stackStr += lineStr + "\n";
					if (firstStack == '') firstStack = prefix + file + " (line " + line + ")";
				default:
					Sys.println(stackItem);
			}
		}

		errMsg += "====== YukiEngine 崩溃报告 / Crash Report ======\n\n";
		errMsg += "时间 / Time: " + Date.now().toString() + "\n";
		errMsg += "版本 / Version: " + backend.YukiVersion.DISPLAY + " (based on Psych Engine 0.7.3 Mobile)\n";

		#if mobile
		// 设备信息(读系统属性, 失败则跳过)
		var devModel:String = '';
		var devAndroid:String = '';
		try {
			var inp = sys.io.File.read("/system/build.prop", false);
			// E2: 原先 while(true) 从不读流、line 从未赋值 → 崩溃处理直接死循环卡死
			try {
				while (!inp.eof())
				{
					var line:String = inp.readLine();
					if (devModel == '' && StringTools.startsWith(line, "ro.product.model="))
						devModel = line.substr("ro.product.model=".length).trim();
					else if (devAndroid == '' && StringTools.startsWith(line, "ro.build.version.release="))
						devAndroid = line.substr("ro.build.version.release=".length).trim();
					if (devModel != '' && devAndroid != '') break;	// 两个字段都拿到就提前收工
				}
			} catch (eRead:Dynamic) {}	// eof/IO 异常都兜住, 保证 close
			inp.close();
		} catch (devE:Dynamic) {}
		errMsg += "设备 / Device: " + (devModel != '' ? devModel : 'unknown');
		if (devAndroid != '') errMsg += " (Android " + devAndroid + ")";
		errMsg += "\n";
		#end

		try {
			errMsg += "当前界面 / Current State: " + Type.getClassName(Type.getClass(FlxG.state)) + "\n";
			if (FlxG.state.subState != null)
				errMsg += "子界面 / Substate: " + Type.getClassName(Type.getClass(FlxG.state.subState)) + "\n";
		} catch (stE:Dynamic) {}
		try {
			if (Main.fpsVar != null)
				errMsg += "帧数 / FPS: " + Main.fpsVar.currentFPS
					+ " | 内存 / Memory: " + flixel.util.FlxStringUtil.formatBytes(Main.fpsVar.memoryMegas) + "\n";
		} catch (fpsE:Dynamic) {}
		#if MODS_ALLOWED
		try {
			var enabledMods:Array<String> = [];
			for (m in Mods.parseList().enabled) enabledMods.push(m);
			if (enabledMods.length > 0)
				errMsg += "已启用Mod / Enabled Mods: " + enabledMods.join(', ') + "\n";
		} catch (modE:Dynamic) {}
		#end

				// 运行环境: GC 水位 + 画面尺寸
		try
		{
			#if cpp
			errMsg += "GC: 当前=" + Math.round(cpp.vm.Gc.memInfo64(cpp.vm.Gc.MEM_INFO_CURRENT) / 1048576)
				+ "MB 预留=" + Math.round(cpp.vm.Gc.memInfo64(cpp.vm.Gc.MEM_INFO_RESERVED) / 1048576)
				+ "MB\n";
			#end
			errMsg += "画面 / Screen: " + (FlxG.stage != null ? FlxG.stage.stageWidth + "x" + FlxG.stage.stageHeight : "?")
				+ " | 游戏分辨率: " + FlxG.width + "x" + FlxG.height + "\n";
		} catch (envE:Dynamic) {}

		// 打歌上下文
		try
		{
			var ps:states.PlayState = states.PlayState.instance;
			if (ps != null)
			{
				errMsg += "歌曲 / Song: " + (states.PlayState.SONG != null ? states.PlayState.SONG.song : "?")
					+ " | 难度: " + states.PlayState.storyDifficulty
					+ " | 舞台: " + (states.PlayState.SONG != null ? states.PlayState.SONG.stage : "?") + "\n";
				errMsg += "歌曲时钟: " + Math.round(Conductor.songPosition) + "ms"
					+ " | 回放速率: " + ps.playbackRate
					+ " | 谱面进度: " + ps.chartIdx + " 行已生成 / " + ps.unspawnNotes.length + " 待生成\n";
				errMsg += "生命值: " + Math.round(ps.health * 100) / 100 + " | 分数: " + ps.songScore
					+ " | 失误: " + ps.songMisses + "\n";
			}
		} catch (psE:Dynamic) {}

		errMsg += "\n错误 / Error: " + errorStr + "\n";
		errMsg += "堆栈 / Stack:\n" + stackStr;

		// 缺帧精灵清单: 一旦被绘制就是 FlxSprite.draw 空引用, 崩溃报告直接点名
		try
		{
			var topMembers:String = collectTopMembers();
			var nullFrames:String = collectNullFrameSprites();
			errMsg += "\n顶层成员 / Top-level members:\n" + (topMembers.length > 0 ? topMembers : "  (无)\n");
			errMsg += "\n缺帧精灵 / Null-frame sprites:\n" + (nullFrames.length > 0 ? nullFrames : "  (无)\n");
		} catch (nfE:Dynamic) {}

		// 最近运行日志(Lua/HScript 报错、谱面/脚本加载记录)
		try
		{
			errMsg += "\n最近日志 / Recent log (" + backend.DebugLog.size() + " 行):\n";
			errMsg += backend.DebugLog.dump(300);
		} catch (logE:Dynamic) {}

		errMsg += "\n---------- 中文说明 ----------\n";
		errMsg += "游戏遇到了严重错误，已经崩溃关闭。\n";
		errMsg += "本日志已保存，可发送给开发者帮助定位问题。\n";
		errMsg += "日志位置 / Log path: " + (#if mobile StorageSystem.getDirectory() + #end "crash/") + "\n";

		errMsg += "\n---------- English ----------\n";
		errMsg += "The game has encountered a fatal error and crashed.\n";
		errMsg += "This log has been saved — please send it to the developer to help fix the issue.\n";
		errMsg += "Report it on GitHub: https://github.com/MuXue-Ya/YukiEngine\n";
		errMsg += "\n> Crash Handler written by: sqirra-rng | Enhanced by YukiEngine";

		if (!FileSystem.exists(#if mobile StorageSystem.getDirectory() + #end "crash"))
			FileSystem.createDirectory(#if mobile StorageSystem.getDirectory() + #end "crash");

		backend.DebugLog.add("crash", errorStr);
		backend.DebugLog.flushToFile();
		File.saveContent(#if mobile StorageSystem.getDirectory() + #end path, errMsg + "\n");

		Sys.println(errMsg);
		Sys.println("Crash dump saved in " + Path.normalize(path));

		// 自定义崩溃界面: 显示错误与位置, 底部给反馈链接与返回菜单; 切换失败则退回弹窗
		try
		{
			if (!states.CrashState.crashScreenShown)
			{
				var screenInfo:String = "";
				screenInfo += "错误 / Error\n" + errorStr + "\n\n";
				if (firstStack != '') screenInfo += "位置 / At\n" + firstStack + "\n\n";
				try
				{
					if (states.PlayState.SONG != null && states.PlayState.SONG.song != null)
						screenInfo += "歌曲 / Song: " + states.PlayState.SONG.song + "\n";
				} catch (songE:Dynamic) {}
				screenInfo += "\n详细堆栈已写入崩溃日志，可点下方按钮反馈。";

				states.CrashState.crashScreenShown = true;
				FlxG.switchState(new states.CrashState(screenInfo, (#if mobile StorageSystem.getDirectory() + #end "crash/") + path));
				return;
			}
		}
		catch (csE:Dynamic)
		{
			states.CrashState.crashScreenShown = false;
		}

		// 弹窗只显示简短摘要(完整内容在日志文件里)
		var shortMsg:String = "";
		shortMsg += "中文：游戏遇到严重错误，即将关闭。\n";
		if (firstStack != '') shortMsg += "错误 / Error: " + errorStr + "\n位置 / At: " + firstStack + "\n";
		else shortMsg += "错误 / Error: " + errorStr + "\n";
		shortMsg += "详细日志 / Full log:\n" + (#if mobile StorageSystem.getDirectory() + #end "crash/") + "\n\n";
		shortMsg += "English: A fatal error occurred. The game will close.\n";
		shortMsg += "See the log file above for full details.";

		// 引擎内自绘报错界面: 带保存日志/返回主菜单按钮, 双端统一
		try
		{
			backend.ErrorReport.show("YukiEngine 崩溃 / Crash", shortMsg);
		}
		catch (eAlert:Dynamic) {}
		#if DISCORD_ALLOWED
		DiscordClient.shutdown();
		#end
		Sys.exit(1);
	}
	#end
}

#if mobile
private class MobileFrameLimiter extends openfl.display.Sprite
{
	// 稳帧限帧器: 锚定网格式 —— 下一帧的截止时间按"上一帧截止 + 帧间隔"推进, 只补
	// 慢帧欠下的债, 不重置基准。旧实现每帧拿"上一帧实际时刻"当基准, 一旦某帧略慢,
	// 后续所有帧都跟着偏移, 表现为 fps 在 217~241 之间持续漂移。
	var nextDeadline:Float = 0;
	static inline var MAX_CATCHUP:Float = 0.050;	// 欠账最多补 50ms, 长卡顿后直接回正不连发快帧

	private override function __enterFrame(deltaTime:Float):Void
	{
		var target:Int = ClientPrefs.data != null ? ClientPrefs.data.framerate : 0;
		if (target <= 0)
		{
			nextDeadline = 0;
			return;
		}

		var now:Float = haxe.Timer.stamp();
		var interval:Float = 1.0 / target;
		if (nextDeadline <= 0 || now - nextDeadline > 1.0)
		{
			// 首帧/长时间暂停: 重建基准
			nextDeadline = now + interval;
			return;
		}
		if (now < nextDeadline)
		{
			var wait:Float = nextDeadline - now;
			if (wait > 0.0002)
			{
				Sys.sleep(wait);
				now = haxe.Timer.stamp();
			}
			// 睡过头了也把 deadline 推进一格, 不重置
		}
		nextDeadline += interval;
		if (now - nextDeadline > MAX_CATCHUP) nextDeadline = now + interval;
	}
}
#end
