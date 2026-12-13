package backend;

/**
	运行日志环(供崩溃报告使用):
	- 全局接管 haxe.Log.trace, 把所有 trace 记进内存环(最多 600 行, 超了覆盖最旧)
	- Lua/HScript 错误、谱面加载、脚本装载等关键节点由调用方手动 add
	- 崩溃时把整环写进 crash 报告, 并额外落一份 debug/last_run.log
	不写磁盘的常规路径, 只做内存追加, 开销可忽略。
**/
class DebugLog
{
	public static var CAP:Int = 600;
	/** 关闭后 add/trace 都不再记录(调试排查时可开) */
	public static var enabled:Bool = true;

	static var buf:Array<String> = [];
	static var writeIdx:Int = 0;
	static var count:Int = 0;
	static var inited:Bool = false;
	static var inTrace:Bool = false;
	static var pendingFlush:Int = 0;

	/** 在 Main 里调用一次: 接管全局 trace */
	public static function init():Void
	{
		if (inited) return;
		inited = true;
		var original = haxe.Log.trace;
		haxe.Log.trace = function(v:Dynamic, ?infos:haxe.PosInfos):Void {
			if (enabled && !inTrace)
			{
				inTrace = true;
				try
				{
					var pos:String = '';
					if (infos != null && infos.fileName != null)
						pos = ' @' + infos.fileName + ':' + infos.lineNumber;
					addRaw('trace' + pos + ' ' + Std.string(v));
				}
				catch (e:Dynamic) {}
				inTrace = false;
			}
			original(v, infos);
		};
	}

	/** 带标签记录一行 */
	public static function add(tag:String, msg:String):Void
	{
		if (!enabled) return;
		addRaw('[' + tag + '] ' + msg);
	}

	static function addRaw(msg:String):Void
	{
		if (msg == null) return;
		if (msg.length > 2000) msg = msg.substr(0, 2000) + '...';
		var entry:String = stamp() + ' ' + msg;
		if (count < CAP)
		{
			buf.push(entry);
			count++;
		}
		else
		{
			buf[writeIdx] = entry;
			writeIdx = (writeIdx + 1) % CAP;
		}

		// 每 300 行落一次盘: 非崩溃退出(后台被杀/卡死)也能留下现场, 同时减少打歌中的磁盘写入
		pendingFlush++;
		if (pendingFlush >= 300)
		{
			pendingFlush = 0;
			flushToFile();
		}
	}

	static function stamp():String
	{
		var d:Date = Date.now();
		var ms:Int = Std.int((haxe.Timer.stamp() * 1000) % 1000);
		return '[' + d.getHours() + ':' + pad(d.getMinutes()) + ':' + pad(d.getSeconds()) + '.' + pad3(ms) + ']';
	}

	inline static function pad(v:Int):String return (v < 10 ? '0' : '') + v;
	inline static function pad3(v:Int):String return (v < 10 ? '00' : (v < 100 ? '0' : '')) + v;

	/** 最近 n 行(旧的在前) */
	public static function dump(?maxLines:Int = 300):String
	{
		if (maxLines > count) maxLines = count;
		var sb:StringBuf = new StringBuf();
		var start:Int = count - maxLines;
		for (i in start...count)
		{
			var idx:Int = (count < CAP) ? i : (writeIdx + i) % CAP;
			sb.add(buf[idx] + '\n');
		}
		return sb.toString();
	}

	/** 整环行数 */
	public static function size():Int return count;

	public static function clear():Void
	{
		buf = [];
		writeIdx = 0;
		count = 0;
		pendingFlush = 0;
	}

	/** 把当前环写到 debug/last_run.log(崩溃/定期各调一次) */
	public static function flushToFile():Void
	{
		#if sys
		try
		{
			var dir:String = #if mobile mobile.backend.StorageSystem.getDirectory() #else '' #end;
			var path:String = dir + 'debug';
			if (!FileSystem.exists(path)) FileSystem.createDirectory(path);
			var target:String = path + '/last_run.log';
			var all:String = dump(CAP);
			if (all.length > 0) sys.io.File.saveContent(target, all);
		}
		catch (e:Dynamic) {}
		#end
	}
}
