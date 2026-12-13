package backend;

// ===== Lua 图像预载扫描: 进歌时收集脚本里 makeLuaSprite / makeAnimatedLuaSprite 的字面量图集键, 在加载阶段预载 =====
// 动机: 脚本中途中动态加载图片会做 PNG 解码 + GPU 纹理上传, 首帧会出现几十毫秒的等待(GPU 同步),
//       表现为打歌中偶尔"顿一下"。加载阶段本来就在黑屏过渡, 把这一步放到那里最划算。
// 只识别字面量参数; 变量拼接/运行时生成的键保持原按需加载路径, 无回归。
// 注意: 必须在主线程调用(纹理创建不能跨线程), 因此不做后台线程, 只在 PlayState.create 里顺序预载。
class LuaImageScan
{
	public static function scan(scriptPaths:Array<String>):Void
	{
		#if MODS_ALLOWED
		var reSprite:EReg = new EReg("(?:makeLuaSprite)\\s*\\(\\s*[\"'][^\"']*[\"']\\s*,\\s*[\"']([^\"']+)[\"']", "g");
		var reAnim:EReg = new EReg("(?:makeAnimatedLuaSprite)\\s*\\(\\s*[\"'][^\"']*[\"']\\s*,\\s*[\"']([^\"']+)[\"']", "g");
		var seen:Map<String, Bool> = new Map();
		for (p in scriptPaths)
		{
			if (p == null) continue;
			var txt:String = null;
			try { txt = sys.io.File.getContent(p); } catch (e:Dynamic) { continue; }
			collect(txt, reSprite, seen, false);
			collect(txt, reAnim, seen, true);
		}
		#end
	}

	static function collect(txt:String, re:EReg, seen:Map<String, Bool>, animated:Bool):Void
	{
		while (re.match(txt))
		{
			var key:String = re.matched(1);
			txt = re.matchedRight();
			if (key == null || key.length < 1 || seen.exists(key)) continue;
			seen.set(key, true);
			try
			{
				if (animated) Paths.getSparrowAtlas(key);
				else Paths.image(key);
			}
			catch (e:Dynamic) {}
		}
	}
}
