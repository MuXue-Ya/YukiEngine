package backend;

#if mobile
import sys.FileSystem;
import sys.io.File;
#end

/**
 * Temporary startup trace used to diagnose early launch exits without logcat.
 * Every mark is written synchronously so the last line survives a hard crash.
 */
class BootTrace
{
	#if mobile
	static var started:Bool = false;

	public static function mark(stage:String):Void
	{
		try
		{
			var dir:String = '/sdcard/.YukiEngine/debug';
			if (!FileSystem.exists('/sdcard/.YukiEngine'))
				FileSystem.createDirectory('/sdcard/.YukiEngine');
			if (!FileSystem.exists(dir))
				FileSystem.createDirectory(dir);
			var path:String = dir + '/boot.log';
			if (!started)
			{
				started = true;
				File.saveContent(path, '');
			}
			var out = File.append(path, false);
			out.writeString('[' + Std.string(Date.now()) + ' ' + Std.string(haxe.Timer.stamp()) + '] ' + stage + '\n');
			out.close();
		}
		catch (e:Dynamic) {}
	}
	#else
	public static inline function mark(stage:String):Void {}
	#end
}
