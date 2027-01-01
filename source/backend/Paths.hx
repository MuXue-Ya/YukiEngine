package backend;

import flixel.graphics.frames.FlxFrame.FlxFrameAngle;
import flixel.graphics.frames.FlxAtlasFrames;
import flixel.graphics.FlxGraphic;
import flixel.math.FlxRect;

import openfl.display.BitmapData;
import openfl.display3D.textures.RectangleTexture;
import openfl.utils.AssetType;
import openfl.utils.Assets as OpenFlAssets;
import openfl.geom.Rectangle;

#if sys
import sys.FileSystem;
import sys.io.File;
#end

#if ASTC_SUPPORT
import backend.astcsupport.openfl.display.ASTCBitmapData;
#end

import lime.utils.Assets;
import flash.media.Sound;

import haxe.Json;


#if MODS_ALLOWED
import backend.Mods;
import mobile.backend.StorageSystem;
#end

class Paths
{
	inline public static var SOUND_EXT = #if web "mp3" #else "ogg" #end;
	inline public static var VIDEO_EXT = "mp4";

	public static var pathCache:Map<String, String> = new Map();
	public static var fileExistsCache:Map<String, Bool> = new Map();
	static var missingImageCache:Map<String, Map<String, Bool>> = new Map();
	static var missingImageCount:Int = 0;
	static inline var MISSING_IMAGE_CACHE_MAX:Int = 1024;

	public static function excludeAsset(key:String) {
		if (!dumpExclusions.contains(key))
			dumpExclusions.push(key);
	}

	public static var dumpExclusions:Array<String> = ['assets/shared/music/freakyMenu.$SOUND_EXT'];
	
	public static function clearUnusedMemory() {
		clearMissingImageCache();
		// clear non local assets in the tracked assets list
		for (key in currentTrackedAssets.keys()) {
			// if it is not currently contained within the used local assets
			if (!localTrackedAssets.exists(key) && !dumpExclusions.contains(key)) {
				var obj = currentTrackedAssets.get(key);
				@:privateAccess
				if (obj != null) {
					// remove the key from all cache maps
					FlxG.bitmap._cache.remove(key);
					openfl.Assets.cache.removeBitmapData(key);
					currentTrackedAssets.remove(key);

					// and get rid of the object
					obj.persist = false; // make sure the garbage collector actually clears it up
					obj.destroyOnNoUse = true;
					obj.destroy();
				}
			}
		}

		pathCache.clear();
		fileExistsCache.clear();
		atlasFrameCache.clear();	// M1: 帧集合跟着图走, 图被销毁后缓存必须一起失效

		// 注: 不再强制 System.gc() —— 本机实测单次 GC 0.4~1.1s(见 Main.hx 注释),
		// 每次切界面都白送一次长暂停; 改由 setMinimumFreeSpace(48MB) 按需自然触发
	}

	// ===== 引擎底层(阶段 L): 纹理驻留管家(显存预算 + LRU) =====
	// 依据(第五轮 perf_log): 曲2 打歌 rss 1.9~2.6GB, 其中 30 张 GPU 化 mod 图集是大头。
	// 而 Paths.cacheBitmap 所有图都是 persist=true / destroyOnNoUse=false → 只能等切状态才释放;
	// 一首 5 分钟的歌里, 换掉的角色图集 / 没再用过的舞台变体就一直白占显存。
	// 策略(保守): ① 只看 Paths 自己记账的图 ② 只动 >=4MB ③ useCount==0(sprite 没在用, 反射读, 读不到就不动)
	// ④ 至少 5s 没被请求 ⑤ 显存超过 texBudgetMB 才动手, 按"最久没用"顺序释放到预算以内 ⑥ 同一张图 90s 内不重复回收(防抖动)
	public static var texLastUseMs:Map<String, Float> = new Map();
	public static var texEvictedMs:Map<String, Float> = new Map();
	public static var texMinMB:Float = 64;		// M2: 4→64 —— 音符图集(30MB 级)会被 mod 来回换, 回收=下次重新解码(实测害了 107ms)
	public static var texIdleSec:Float = 5;				// 至少闲置这么久才允许回收
	public static var texBudgetMB:Float = 800;			// 显存预算(超过就按 LRU 释放)
	public static var texCooldownSec:Float = 600;	// M2: 90→600 同一张图两次回收的最小间隔(防 mod 换皮肤造成的抖动)
	public static var texSweptMB:Float = 0;				// 累计回收(仅日志)
	public static var texSweepEnabled:Bool = true;
	static var texTickMs:Float = -100000;
	static var giantWarned:Map<String, Bool> = new Map();	// 巨图告警去重(每张只提一次)
	static var giantSeen:Map<String, Int> = new Map();		// 巨图连续观测次数(>=2 才敢释放, 防止"刚建好还没被引用"时误杀)

	public static function texTouch(file:String):Void
	{
		texLastUseMs.set(file, haxe.Timer.stamp() * 1000);
	}

	// 返回一行日志(空串=没动作); 由 MusicBeatState.update 每帧调, 内部 5s 节流
	public static function texHousekeeping(nowMs:Float):String
	{
		#if (cpp && mobile)
		if (!texSweepEnabled) return '';
		if (nowMs - texTickMs < 5000) return '';
		texTickMs = nowMs;

		var gpuTotalMB:Float = 0;
		var keys:Array<String> = [];
		@:privateAccess
		for (k in FlxG.bitmap._cache.keys())
		{
			var g:FlxGraphic = FlxG.bitmap._cache.get(k);
			if (g == null || g.bitmap == null) continue;
			if (!g.bitmap.readable) gpuTotalMB += g.bitmap.width * g.bitmap.height * 4 / 1048576;
			keys.push(k);
		}
		// ===== 病态巨图闸门(阶段 P) =====
		// 起因: 第七轮日志里 mod 造了一张 25600x14400 的"野位图"(1406MB, 不是经 Paths 加载的),
		// 直接把 hxcpp 堆顶到 1.6GB、rss 1.86GB, 打歌掉到 12~20fps。
		// 规则: 只看"不是 Paths 记账"的野位图(正常美术一律不碰), >=128MB 才管:
		//   没有 sprite 引用 -> 直接释放; 还有引用 -> 只告警一次(让作者去降采样)。
		var giantLog:String = '';
		@:privateAccess
		for (k in keys)
		{
			if (currentTrackedAssets.exists(k)) continue;
			var g:FlxGraphic = FlxG.bitmap._cache.get(k);
			if (g == null || g.bitmap == null) continue;
			var gw:Int = g.bitmap.width;
			var gh:Int = g.bitmap.height;
			var gmb:Float = gw * gh * 4 / 1048576;
			if (gmb < 128) continue;
			var guc:Dynamic = Reflect.getProperty(g, 'useCount');
			if (guc == null) continue;
			var seen:Int = (giantSeen.exists(k) ? giantSeen.get(k) : 0) + 1;
			giantSeen.set(k, seen);
			if (Std.int(guc) > 0)
			{
				if (!giantWarned.exists(k))
				{
					giantWarned.set(k, true);
					giantLog += '[巨图] ' + gw + 'x' + gh + '=' + Math.round(gmb) + 'MB 仍被 ' + Std.int(guc) + ' 个 sprite 引用(建议作者降采样) ';
				}
				continue;
			}
			if (seen < 2) continue;						// 只见过一次(可能刚建好/还没挂到 sprite 上) -> 下轮再看
			FlxG.bitmap._cache.remove(k);
			OpenFlAssets.cache.removeBitmapData(k);
			giantSeen.remove(k);
			g.persist = false;
			g.destroyOnNoUse = true;
			g.destroy();
			giantLog += '[巨图] 释放 ' + gw + 'x' + gh + '(约' + Math.round(gmb) + 'MB, 无引用) ';
		}

		if (gpuTotalMB <= texBudgetMB) return giantLog;		// 没超预算: 只回巨图那一行

		// 候选: 大图 + 有记账 + 闲置够久 + 没被 sprite 引用 + 不在冷却期, 按最近使用时间升序(最老先走)
		var cands:Array<{k:String, mb:Float, last:Float}> = [];
		for (k in keys)
		{
			var g:FlxGraphic = currentTrackedAssets.get(k);
			if (g == null || g.bitmap == null) continue;
			var mb:Float = g.bitmap.width * g.bitmap.height * 4 / 1048576;
			if (mb < texMinMB) continue;
			if (!texLastUseMs.exists(k)) continue;
			var last:Float = texLastUseMs.get(k);
			if (nowMs - last < texIdleSec * 1000) continue;
			if (texEvictedMs.exists(k) && nowMs - texEvictedMs.get(k) < texCooldownSec * 1000) continue;
			var uc:Dynamic = Reflect.getProperty(g, 'useCount');
			if (uc == null) return giantLog;			// 拿不到引用计数 → 这轮不回收(保守)
			if (Std.int(uc) > 0) continue;				// 还有 sprite 在用
			cands.push({k: k, mb: mb, last: last});
		}
		if (cands.length == 0) return giantLog;
		cands.sort(function(a, b) return (a.last < b.last) ? -1 : ((a.last > b.last) ? 1 : 0));

		var freed:Int = 0;
		var freedMB:Float = 0;
		var total:Float = gpuTotalMB;
		// FlxG.bitmap._cache 是私有字段, 每个访问点都要带 @:privateAccess(与本文件其余两处一致)
		@:privateAccess
		for (c in cands)
		{
			if (total <= texBudgetMB || freed >= 8) break;
			var g:FlxGraphic = currentTrackedAssets.get(c.k);
			if (g == null) continue;
			FlxG.bitmap._cache.remove(c.k);
			OpenFlAssets.cache.removeBitmapData(c.k);
			currentTrackedAssets.remove(c.k);
			texLastUseMs.remove(c.k);
			atlasFrameCache.remove(c.k);	// M1: 这张图的帧集合也一并失效
			texEvictedMs.set(c.k, nowMs);
			g.persist = false;
			g.destroyOnNoUse = true;
			g.destroy();
			freed++;
			freedMB += c.mb;
			total -= c.mb;
		}

		if (freed <= 0) return giantLog;
		texSweptMB += freedMB;
		return (giantLog.length > 0 ? giantLog + ' ' : '') + '纹理管家 回收 ' + freed + ' 张/' + Math.round(freedMB) + 'MB 显存=' + Math.round(gpuTotalMB)
			+ '→' + Math.round(total) + 'MB (预算=' + Math.round(texBudgetMB) + 'MB 累计=' + Math.round(texSweptMB) + 'MB)';
		#else
		return '';
		#end
	}

	// define the locally tracked assets
	// 改为 Map 去重: 旧 Array 每次 push 无判重, 一首歌能堆上万条重复项,
	// 而清理侧 contains() 是线性扫 → O(资产数×条目数) 的字符串比较雪崩
	public static var localTrackedAssets:Map<String, Bool> = new Map<String, Bool>();
	public static function clearStoredMemory() {
		clearMissingImageCache();
		// 先重置跟踪表: 否则上一状态的 Inst/Voices 等声音因 key 在表内而永远清不掉
		localTrackedAssets.clear();

		// clear anything not in the tracked assets list
		@:privateAccess
		for (key in FlxG.bitmap._cache.keys())
		{
			var obj = FlxG.bitmap._cache.get(key);
			if (obj != null && !currentTrackedAssets.exists(key))
			{
				openfl.Assets.cache.removeBitmapData(key);
				FlxG.bitmap._cache.remove(key);
				obj.destroy();
			}
		}

		// clear all sounds that are cached
		for (key => asset in currentTrackedSounds)
		{
			if (!localTrackedAssets.exists(key) && !dumpExclusions.contains(key) && asset != null)
			{
				Assets.cache.clear(key);
				currentTrackedSounds.remove(key);
			}
		}

		pathCache.clear();
		fileExistsCache.clear();
		atlasFrameCache.clear();	// M1: 同上

		#if !html5 openfl.Assets.cache.clear("songs"); #end
	}

	static public var currentLevel:String;
	static public function setCurrentLevel(name:String)
	{
		currentLevel = name.toLowerCase();
		clearMissingImageCache();
	}

	static function clearMissingImageCache():Void
	{
		missingImageCache.clear();
		missingImageCount = 0;
	}

	static function missingImageContext(library:String):String
	{
		var context:String = currentLevel == null ? '' : currentLevel;
		#if MODS_ALLOWED
		context += '|' + Mods.currentModDirectory + '|' + Mods.getGlobalMods().join(',');
		#end
		return (library == null ? '' : library) + '|' + context;
	}

	public static function getPath(file:String, ?type:AssetType = TEXT, ?library:Null<String> = null, ?modsAllowed:Bool = false):String
	{
		#if MODS_ALLOWED
		if(modsAllowed)
		{
			var customFile:String = file;
			if (library != null)
				customFile = '$library/$file';

			var modded:String = modFolders(customFile);
			if(FileSystem.exists(modded)) return modded;
		}
		#end

		if (library != null)
			return getLibraryPath(file, library);

		if (currentLevel != null)
		{
			var levelPath:String = '';
			if(currentLevel != 'shared') {
				levelPath = getLibraryPathForce(file, 'week_assets', currentLevel);
				if (OpenFlAssets.exists(levelPath, type))
					return levelPath;
			}
		}

		return getSharedPath(file);
	}

	static public function getLibraryPath(file:String, library = "shared")
	{
		return if (library == "shared") getSharedPath(file); else getLibraryPathForce(file, library);
	}

	inline static function getLibraryPathForce(file:String, library:String, ?level:String)
	{
		if(level == null) level = library;
		var returnPath = '$library:assets/$level/$file';
		return returnPath;
	}

	inline public static function getSharedPath(file:String = '')
	{
		return 'assets/shared/$file';
	}

	inline static public function txt(key:String, ?library:String)
	{
		return getPath('data/$key.txt', TEXT, library, CompatMode.is104());
	}

	inline static public function xml(key:String, ?library:String)
	{
		return getPath('data/$key.xml', TEXT, library, CompatMode.is104());
	}

	inline static public function json(key:String, ?library:String)
	{
		return getPath('data/$key.json', TEXT, library, CompatMode.is104());
	}

	inline static public function shaderFragment(key:String, ?library:String)
	{
		return getPath('shaders/$key.frag', TEXT, library, CompatMode.is104());
	}
	inline static public function shaderVertex(key:String, ?library:String)
	{
		return getPath('shaders/$key.vert', TEXT, library, CompatMode.is104());
	}
	inline static public function lua(key:String, ?library:String)
	{
		return getPath('$key.lua', TEXT, library, CompatMode.is104());
	}

	static public function video(key:String)
	{
		#if MODS_ALLOWED
		var file:String = modsVideo(key);
		if(FileSystem.exists(file)) {
			return file;
		}
		#end
		return 'assets/videos/$key.$VIDEO_EXT';
	}

	static public function sound(key:String, ?library:String):Sound
	{
		var sound:Sound = returnSound('sounds', key, library);
		return sound;
	}

	inline static public function soundRandom(key:String, min:Int, max:Int, ?library:String)
	{
		return sound(key + FlxG.random.int(min, max), library);
	}

	inline static public function music(key:String, ?library:String):Sound
	{
		var file:Sound = returnSound('music', key, library);
		return file;
	}

	inline static public function voices(song:String, postfix:String = null):Any
	{
		var songKey:String = '${formatToSongPath(song)}/Voices';
		if(postfix != null) songKey += '-' + postfix;
		// 选歌预载命中: 取走后台解码好的 Sound, 注册进正常缓存
		#if (cpp && mobile)
		var preV:Sound = backend.AudioPreload.take('songs:$songKey');
		if (preV != null)
		{
			var gpV:String = '$songKey.$SOUND_EXT';
			currentTrackedSounds.set(gpV, preV);
			localTrackedAssets.set(gpV, true);
			return preV;
		}
		#end
		var voices = returnSound(null, songKey, 'songs');
		return voices;
	}

	inline static public function inst(song:String):Any
	{
		var songKey:String = '${formatToSongPath(song)}/Inst';
		// 选歌预载命中: 取走后台解码好的 Sound, 注册进正常缓存
		#if (cpp && mobile)
		var preI:Sound = backend.AudioPreload.take('songs:$songKey');
		if (preI != null)
		{
			var gpI:String = '$songKey.$SOUND_EXT';
			currentTrackedSounds.set(gpI, preI);
			localTrackedAssets.set(gpI, true);
			return preI;
		}
		#end
		var inst = returnSound(null, songKey, 'songs');
		return inst;
	}

	// ===== B1 并行解码支持: 仅解析歌曲音频真实路径(不解码/不进缓存, 线程安全) =====
	// 只覆盖 mod 文件夹歌曲(可后台 Sound.fromFile); 嵌入 APK 资产返回 null(调用方回退主线程原路径)
	public static function songSoundFile(songKey:String):String
	{
		#if MODS_ALLOWED
		var file:String = modsSounds('songs', songKey);
		if (FileSystem.exists(file)) return file;
		#end
		return null;
	}

	// 供 LuaSoundScan: 把 lua 里的音效键解析为实际文件路径(找不到返回 null)
	public static function anySoundFile(key:String):String
	{
		#if MODS_ALLOWED
		var f:String = modsSounds('sounds', key);
		if (FileSystem.exists(f)) return f;
		f = modsSounds('music', key);
		if (FileSystem.exists(f)) return f;
		#end
		return null;
	}

	// ===== 打歌中首载诊断: 缓存未命中的解码超过阈值且处于打歌状态时, 记录到 PerfProbe =====
	static function logSlowLoad(kind:String, file:String, ms:Float):Void
	{
		if (ms < 50) return;
		var st:String = Type.getClassName(Type.getClass(flixel.FlxG.state));
		if (st == null || st.indexOf('PlayState') < 0) return;
		backend.PerfProbe.log('首载 ' + kind + ' ' + file.substr(file.lastIndexOf('/') + 1) + ' ' + Math.round(ms) + 'ms');
	}

	public static var currentTrackedAssets:Map<String, FlxGraphic> = [];

	// ===== 自定义菜单背景: <StorageSystem>/backgrounds/menu.png|jpg|jpeg (读谱器同款玩法) =====
	// 命中后与 Paths.image 一样进缓存/纹理管家, 生命周期与内置背景完全一致; 未命中返回 null 由调用方回退。
	static var customBgPath:String = null;

	/**
	 * 背景贴图按"铺满整屏"缩放并居中。
	 * 内置 menuBG 是 1280x720, 但导入的自定义背景尺寸千奇百怪, 以前固定乘 1.175 会留黑边;
	 * 这里取宽/高缩放比的较大者保证完全覆盖, 再留 2% 余量避免边缘露底。
	 */
	public static function fitBackground(spr:flixel.FlxSprite, pad:Float = 1.02):Void
	{
		if (spr == null || spr.frameWidth <= 0 || spr.frameHeight <= 0) return;
		var sx:Float = flixel.FlxG.width / spr.frameWidth;
		var sy:Float = flixel.FlxG.height / spr.frameHeight;
		var s:Float = (sx > sy ? sx : sy) * pad;
		spr.setGraphicSize(Std.int(spr.frameWidth * s), Std.int(spr.frameHeight * s));
		spr.updateHitbox();
		spr.screenCenter();
	}

	/** 导入新背景后调用: 清掉旧贴图缓存与路径缓存, 下次 menuBackground() 重新加载 */
	public static function resetCustomBackground():Void
	{
		customBgPath = null;
		var key:String = 'custom/menu';
		var g = currentTrackedAssets.get(key);
		if (g != null)
		{
			currentTrackedAssets.remove(key);
			localTrackedAssets.remove(key);
			flixel.FlxG.bitmap.remove(g);
		}
	}

	public static function menuBackground():FlxGraphic
	{
		#if MODS_ALLOWED
		if (customBgPath == null)
		{
			var base:String = StorageSystem.getDirectory() + 'backgrounds/';
			for (ext in ['png', 'jpg', 'jpeg'])
			{
				var f:String = base + 'menu.' + ext;
				if (FileSystem.exists(f)) { customBgPath = f; break; }
			}
			if (customBgPath == null) customBgPath = '';	// 找不到也缓存住, 避免每次切菜单都扫盘
		}
		if (customBgPath.length > 0)
		{
			var key:String = 'custom/menu';
			var cached = currentTrackedAssets.get(key);
			if (cached != null)
			{
				localTrackedAssets.set(key, true);
				texTouch(key);
				return cached;
			}
			try
			{
				var t0:Float = haxe.Timer.stamp() * 1000;
				var bmp:BitmapData = BitmapData.fromFile(customBgPath);
				if (bmp != null)
				{
					var g:FlxGraphic = FlxGraphic.fromBitmapData(bmp, false, key);
					g.persist = true;
					currentTrackedAssets.set(key, g);
					localTrackedAssets.set(key, true);
					logSlowLoad('自定义背景', customBgPath, haxe.Timer.stamp() * 1000 - t0);
					return g;
				}
			}
			catch (e:Dynamic)
			{
				customBgPath = '';	// 文件坏了就不再尝试
			}
		}
		#end
		return null;
	}
	
	static public function image(key:String, ?library:String = null, ?allowGPU:Bool = true):FlxGraphic
	{
		var missingContexts:Map<String, Bool> = missingImageCache.get(key);
		var missContext:String = null;
		if (missingContexts != null)
		{
			missContext = missingImageContext(library);
			if (missingContexts.exists(missContext)) return null;
		}
		var bitmap:BitmapData = null;
		var file:String = null;

		#if MODS_ALLOWED
		#if ASTC_SUPPORT
		var fileAstc:String = modFolders('images/' + key + '.astc');
		
		var cachedAstc = currentTrackedAssets.get(fileAstc);
		if (cachedAstc != null)
		{
			localTrackedAssets.set(fileAstc, true);
			texTouch(fileAstc);
			return cachedAstc;
		}
		else if (FileSystem.exists(fileAstc))
		{
			file = fileAstc;
			bitmap = ASTCBitmapData.fromBytes(File.getBytes(file));
		}
		#end

		if (bitmap == null)
		{
			var filePng:String = modsImages(key);
			var cachedPng = currentTrackedAssets.get(filePng);
			
			if (cachedPng != null)
			{
				localTrackedAssets.set(filePng, true);
				texTouch(filePng);
				return cachedPng;
			}
			else if (FileSystem.exists(filePng))
			{
				file = filePng;
				var t0:Float = haxe.Timer.stamp() * 1000;
				bitmap = BitmapData.fromFile(file);
				logSlowLoad('贴图', file, haxe.Timer.stamp() * 1000 - t0);
			}
		}
		#end

		if (bitmap == null)
		{
			var pathPng:String = getPath('images/$key.png', IMAGE, library);
			
			#if ASTC_SUPPORT
			var pathAstc:String = StringTools.replace(pathPng, '.png', '.astc');
			
			var cachedPathAstc = currentTrackedAssets.get(pathAstc);
			if (cachedPathAstc != null)
			{
				localTrackedAssets.set(pathAstc, true);
				texTouch(pathAstc);
				return cachedPathAstc;
			}
			else if (OpenFlAssets.exists(pathAstc))
			{
				file = pathAstc;
				bitmap = ASTCBitmapData.fromBytes(OpenFlAssets.getBytes(file));
			}
			#end
			
			if (bitmap == null)
			{
				var cachedPathPng = currentTrackedAssets.get(pathPng);
				if (cachedPathPng != null)
				{
					localTrackedAssets.set(pathPng, true);
					texTouch(pathPng);
					return cachedPathPng;
				}
				else if (OpenFlAssets.exists(pathPng, IMAGE))
				{
					file = pathPng;
					bitmap = OpenFlAssets.getBitmapData(file);
				}
				else
				{
					file = pathPng;
				}
			}
		}

		if (bitmap != null)
		{
			var retVal = cacheBitmap(file, bitmap, allowGPU);
			if (retVal != null) return retVal;
		}

		if (missingContexts == null)
		{
			missingContexts = new Map<String, Bool>();
			missingImageCache.set(key, missingContexts);
		}
		if (missContext == null) missContext = missingImageContext(library);
		if (!missingContexts.exists(missContext))
		{
			if (missingImageCount >= MISSING_IMAGE_CACHE_MAX) clearMissingImageCache();
			missingContexts = missingImageCache.get(key);
			if (missingContexts == null)
			{
				missingContexts = new Map<String, Bool>();
				missingImageCache.set(key, missingContexts);
			}
			missingContexts.set(missContext, true);
			missingImageCount++;
			trace('oh no its returning null NOOOO ($file)');
		}
		return null;
	}

	static public function cacheBitmap(file:String, ?bitmap:BitmapData = null, ?allowGPU:Bool = true)
	{
		if(bitmap == null)
		{
			#if MODS_ALLOWED
			if (FileSystem.exists(file))
			{
				#if ASTC_SUPPORT
				if (StringTools.endsWith(file, '.astc'))
					bitmap = ASTCBitmapData.fromBytes(File.getBytes(file));
				else
				#end
					bitmap = BitmapData.fromFile(file);
			}
			else
			#end
			{
				#if ASTC_SUPPORT
				if (StringTools.endsWith(file, '.astc'))
				{
					if (OpenFlAssets.exists(file))
						bitmap = ASTCBitmapData.fromBytes(OpenFlAssets.getBytes(file));
				}
				else
				#end
				{
					if (OpenFlAssets.exists(file, IMAGE))
						bitmap = OpenFlAssets.getBitmapData(file);
				}
			}

			if(bitmap == null) return null;
		}

		clearMissingImageCache();
		localTrackedAssets.set(file, true);
		texTouch(file);		// L1: 记账"这张图刚被请求", 供空闲回收判断

		var isAstc:Bool = false;
		#if ASTC_SUPPORT
		isAstc = StringTools.endsWith(file, '.astc');
		#end

		// 大图自动 GPU 化: 解码 >= 2MB 的贴图上传显存后丢弃 CPU 副本(不受 cacheOnGPU 开关影响)
		// 目标: mod 大图/excludes 未压缩图的堆占用; 小图维持原路径零风险; ASTC 本就零堆占用直接跳过
		var bigTex:Bool = bitmap.width * bitmap.height * 4 >= 2097152;
		if (allowGPU && !isAstc && (ClientPrefs.data.cacheOnGPU || bigTex))
		{
			var texture:RectangleTexture = FlxG.stage.context3D.createRectangleTexture(bitmap.width, bitmap.height, BGRA, true);
			texture.uploadFromBitmapData(bitmap);
            bitmap.image.data = null;
			bitmap.dispose();
			bitmap.disposeImage();
			bitmap = BitmapData.fromTexture(texture);
		}

		var newGraphic:FlxGraphic = FlxGraphic.fromBitmapData(bitmap, false, file);
		newGraphic.persist = true;
		newGraphic.destroyOnNoUse = false;
		currentTrackedAssets.set(file, newGraphic);
		
		return newGraphic;
	}

	/**
		去掉 UTF-8 BOM: 很多 Windows 工具/工具的导出 json 带 BOM,
		haxe.Json 遇到开头 U+FEFF 会直接抛 Invalid char。
	**/
	static public function stripBOM(text:String):String
	{
		if (text == null) return null;
		if (text.length > 0 && text.charCodeAt(0) == 0xFEFF)
			return text.substr(1);
		return text;
	}

	static public function getTextFromFile(key:String, ?ignoreMods:Bool = false):String
	{
		#if sys
		#if MODS_ALLOWED
		if (!ignoreMods && FileSystem.exists(modFolders(key)))
			return stripBOM(File.getContent(modFolders(key)));
		#end

		if (FileSystem.exists(getSharedPath(key)))
			return stripBOM(File.getContent(getSharedPath(key)));

		if (currentLevel != null)
		{
			var levelPath:String = '';
			if(currentLevel != 'shared') {
				levelPath = getLibraryPathForce(key, 'week_assets', currentLevel);
				if (FileSystem.exists(levelPath))
					return stripBOM(File.getContent(levelPath));
			}
		}
		#end
		var path:String = getPath(key, TEXT);
		if(OpenFlAssets.exists(path, TEXT)) return stripBOM(Assets.getText(path));
		return null;
	}

	inline static public function font(key:String)
	{
		#if MODS_ALLOWED
		var file:String = modsFont(key);
		if(FileSystem.exists(file)) {
			return file;
		}
		#end
		return 'assets/fonts/$key';
	}

	public static function fileExists(key:String, type:AssetType, ?ignoreMods:Bool = false, ?library:String = null)
	{
		// 同 modFolders: 文件是否存在取决于当前 mod 目录, 缓存键必须包含它
		var cacheKey:String = key + "_" + type + "_" + ignoreMods + "_" + library + "_" + modCacheContext();
		var cachedResult = fileExistsCache.get(cacheKey);
		if (cachedResult != null) return cachedResult;

		var exists:Bool = false;

		#if MODS_ALLOWED
		if(!ignoreMods)
		{
			for(mod in Mods.getGlobalMods()) {
				if (FileSystem.exists(mods('$mod/$key'))) {
					exists = true;
					break;
				}
			}

			if (!exists && (FileSystem.exists(mods(Mods.currentModDirectory + '/' + key)) || FileSystem.exists(mods(key))))
				exists = true;
			
			if (!exists && FileSystem.exists(mods('$key')))
				exists = true;
		}
		#end

		if(!exists && OpenFlAssets.exists(getPath(key, type, library, false))) {
			exists = true;
		}

		fileExistsCache.set(cacheKey, exists);
		return exists;
	}

	// ===== 图集帧缓存(阶段 M): 同一张图的 FlxAtlasFrames 只解析一次 =====
	// 依据(第六轮 perf_log, 曲 Infraction): mod 换音符皮肤时会把 30 多个 Note / 8 个 Strum 一起 loadGraphic,
	// 而老实现每次都 File.getContent(xml) + FlxAtlasFrames.fromSparrow 重新解析 + 重建整组 FlxFrame,
	// 于是出现 4 次 550~666ms 的冻结(日志里 upd=666/560/625/550)。
	// 帧集合本身不可变(parent 指向 FlxGraphic), 因此可安全复用; 图被回收/重建后 parent 变化 → 自动重建。
	static var atlasFrameCache:Map<String, FlxAtlasFrames> = new Map();

	static function atlasBuildLog(key:String, t0:Float):Void
	{
		#if mobile
		var cost:Float = haxe.Timer.stamp() * 1000 - t0;
		if (cost >= 30) backend.PerfProbe.log('图集 ' + key + ' 解析=' + Math.round(cost) + 'ms');
		#end
	}

	static public function getAtlas(key:String, ?library:String = null, ?allowGPU:Bool = true):FlxAtlasFrames
	{
		var useMod = false;
		var imageLoaded:FlxGraphic = image(key, library, allowGPU);

		var hit:FlxAtlasFrames = atlasFrameCache.get(key);
		if (hit != null && hit.parent == imageLoaded) return hit;

		var t0:Float = haxe.Timer.stamp() * 1000;
		var built:FlxAtlasFrames = null;
		var myXml:Dynamic = getPath('images/$key.xml', TEXT, library, true);
		if(OpenFlAssets.exists(myXml) #if MODS_ALLOWED || (FileSystem.exists(myXml) && (useMod = true)) #end )
		{
			#if MODS_ALLOWED
			built = FlxAtlasFrames.fromSparrow(imageLoaded, (useMod ? File.getContent(myXml) : myXml));
			#else
			built = FlxAtlasFrames.fromSparrow(imageLoaded, myXml);
			#end
		}
		else
		{
			var myJson:Dynamic = getPath('images/$key.json', TEXT, library, true);
			if(OpenFlAssets.exists(myJson) #if MODS_ALLOWED || (FileSystem.exists(myJson) && (useMod = true)) #end )
			{
				#if MODS_ALLOWED
				built = FlxAtlasFrames.fromTexturePackerJson(imageLoaded, (useMod ? File.getContent(myJson) : myJson));
				#else
				built = FlxAtlasFrames.fromTexturePackerJson(imageLoaded, myJson);
				#end
			}
		}
		if (built == null) return getPackerAtlas(key, library);	// 没 xml/json: 回退到 packer(那条路径自己会缓存)
		atlasFrameCache.set(key, built);
		atlasBuildLog(key, t0);
		return built;
	}

	// 1.0.4 兼容: 多张图/图集拼成一个动画帧集(loadMultipleFrames 用)
	static public function getMultiAtlas(keys:Array<String>, ?parentFolder:String = null, ?allowGPU:Bool = true):FlxAtlasFrames
	{
		var parentFrames:FlxAtlasFrames = getAtlas(keys[0].trim(), parentFolder, allowGPU);
		if (keys.length > 1)
		{
			var original:FlxAtlasFrames = parentFrames;
			parentFrames = new FlxAtlasFrames(parentFrames.parent);
			parentFrames.addAtlas(original, true);
			for (i in 1...keys.length)
			{
				var extraFrames:FlxAtlasFrames = getAtlas(keys[i].trim(), parentFolder, allowGPU);
				if (extraFrames != null)
					parentFrames.addAtlas(extraFrames, true);
			}
		}
		return parentFrames;
	}

	static public function getSparrowAtlas(key:String, ?library:String = null, ?allowGPU:Bool = true):FlxAtlasFrames
	{
		// 纯缓存快路径: 图集帧已解析、对应纹理仍在本实例的 Paths 跟踪表里且未被回收时直接返回,
		// 不走 Paths.image 的 mod 目录扫描(密集谱每行物化都调一次, 旧路径每次白查一串 mod 目录才命中图集)。
		var cachedFast:FlxAtlasFrames = atlasFrameCache.get(key);
		if (cachedFast != null && cachedFast.parent != null && cachedFast.parent.bitmap != null)
		{
			var trackedFile:String = cachedFast.parent.key;
			if (trackedFile != null && currentTrackedAssets.get(trackedFile) == cachedFast.parent)
			{
				localTrackedAssets.set(trackedFile, true);
				texTouch(trackedFile);
				return cachedFast;
			}
		}
		var imageLoaded:FlxGraphic = image(key, library, allowGPU);

		var hit:FlxAtlasFrames = atlasFrameCache.get(key);
		if (hit != null && hit.parent == imageLoaded) return hit;	// M1: 换皮肤/重复加载时不再重复解析 XML

		var t0:Float = haxe.Timer.stamp() * 1000;
		#if MODS_ALLOWED
		var xmlExists:Bool = false;

		var xml:String = modsXml(key);
		if(FileSystem.exists(xml)) xmlExists = true;

		var built:FlxAtlasFrames = FlxAtlasFrames.fromSparrow(imageLoaded, (xmlExists ? File.getContent(xml) : getPath('images/$key.xml', library)));
		#else
		var built:FlxAtlasFrames = FlxAtlasFrames.fromSparrow(imageLoaded, getPath('images/$key.xml', library));
		#end
		atlasFrameCache.set(key, built);
		atlasBuildLog(key, t0);
		return built;
	}

	static public function getPackerAtlas(key:String, ?library:String = null, ?allowGPU:Bool = true):FlxAtlasFrames
	{
		var imageLoaded:FlxGraphic = image(key, library, allowGPU);

		var hit:FlxAtlasFrames = atlasFrameCache.get(key);
		if (hit != null && hit.parent == imageLoaded) return hit;	// M1: 同上

		var t0:Float = haxe.Timer.stamp() * 1000;
		#if MODS_ALLOWED
		var txtExists:Bool = false;
		
		var txt:String = modsTxt(key);
		if(FileSystem.exists(txt)) txtExists = true;

		var built:FlxAtlasFrames = FlxAtlasFrames.fromSpriteSheetPacker(imageLoaded, (txtExists ? File.getContent(txt) : getPath('images/$key.txt', library)));
		#else
		var built:FlxAtlasFrames = FlxAtlasFrames.fromSpriteSheetPacker(imageLoaded, getPath('images/$key.txt', library));
		#end
		atlasFrameCache.set(key, built);
		atlasBuildLog(key, t0);
		return built;
	}

	inline static public function getAsepriteAtlas(key:String, ?library:String = null, ?allowGPU:Bool = true):FlxAtlasFrames
	{
		var imageLoaded:FlxGraphic = image(key, library, allowGPU);
		#if MODS_ALLOWED
		var jsonExists:Bool = false;

		var json:String = modsImagesJson(key);
		if(FileSystem.exists(json)) jsonExists = true;

		return FlxAtlasFrames.fromTexturePackerJson(imageLoaded, (jsonExists ? File.getContent(json) : getPath('images/$key.json', library)));
		#else
		return FlxAtlasFrames.fromTexturePackerJson(imageLoaded, getPath('images/$key.json', library));
		#end
	}

	inline static public function formatToSongPath(path:String) {
		// Psych 1.0.4: 空白(含 tab)逐字折叠为 '-', 再 trim; 0.7.3: 只换普通空格
		if (CompatMode.is104())
		{
			var invalidChars104 = ~/[~&;:<>#\s]/g;
			var hideChars104 = ~/[.,'"%?!]/g;
			return hideChars104.replace(invalidChars104.replace(path, '-'), '').trim().toLowerCase();
		}

		var invalidChars = ~/[~&\\;:<>#]/;
		var hideChars = ~/[.,'"%?!]/;

		var path = invalidChars.split(path.replace(' ', '-')).join("-");
		return hideChars.split(path).join("").toLowerCase();
	}

	public static var currentTrackedSounds:Map<String, Sound> = [];
	
	/** 预载并常驻一个音效/音乐: 进曲/回菜单都不再被 clearStoredMemory 清掉。
		用于倒数音效、暂停曲这类每局必用的小文件, 避免每首歌都重新解码(实测四个倒数音效 530ms)。 */
	public static function soundKeep(key:String, ?path:String = 'sounds', ?library:String):Sound
	{
		#if MODS_ALLOWED
		var modLibPath:String = '';
		if (library != null) modLibPath = '$library/';
		modLibPath += '$path';
		var file:String = modsSounds(modLibPath, key);
		if (FileSystem.exists(file))
		{
			excludeAsset(file);
			return returnSound(path, key, library);
		}
		#end
		var gotten:String = getPath('$path/$key.$SOUND_EXT', SOUND, library);
		gotten = gotten.substring(gotten.indexOf(':') + 1, gotten.length);
		excludeAsset(gotten);
		return returnSound(path, key, library);
	}

	public static function returnSound(path:Null<String>, key:String, ?library:String) {
		#if MODS_ALLOWED
		var modLibPath:String = '';
		if (library != null) modLibPath = '$library/';
		if (path != null) modLibPath += '$path';

		var file:String = modsSounds(modLibPath, key);
		if(FileSystem.exists(file)) {
			var cachedModSound = currentTrackedSounds.get(file);
			if(cachedModSound == null)
				cachedModSound = backend.LuaSoundScan.take(file);	// lua 扫描预载命中: 零停顿
			if(cachedModSound == null)
			{
				var t0:Float = haxe.Timer.stamp() * 1000;
				cachedModSound = Sound.fromFile(file);
				logSlowLoad('音频', file, haxe.Timer.stamp() * 1000 - t0);
				currentTrackedSounds.set(file, cachedModSound);
			}
			// 菜单曲常驻: 曲3 实测每首歌末回选曲时都要把 mod 版 freakyMenu 重新全解码一次
			// (1.4~2.3s, 是整份日志里最大的一次停顿), 因为 clearStoredMemory() 每次进状态都会清掉它。
			// 这份只解码一次后常驻(约 10~30MB, 在音频库/原生内存, 不进 hxcpp 堆、不参与 GC)。
			if (key == 'freakyMenu') excludeAsset(file);
			localTrackedAssets.set(file, true);
			return cachedModSound;
		}
		#end

		var gottenPath:String = '$key.$SOUND_EXT';
		if(path != null) gottenPath = '$path/$gottenPath';
		gottenPath = getPath(gottenPath, SOUND, library);
		gottenPath = gottenPath.substring(gottenPath.indexOf(':') + 1, gottenPath.length);
		
		var cachedSound = currentTrackedSounds.get(gottenPath);
		if(cachedSound == null)
		{
			var retKey:String = (path != null) ? '$path/$key' : key;
			retKey = ((path == 'songs') ? 'songs:' : '') + getPath('$retKey.$SOUND_EXT', SOUND, library);
			if(OpenFlAssets.exists(retKey, SOUND))
			{
				cachedSound = OpenFlAssets.getSound(retKey);
				currentTrackedSounds.set(gottenPath, cachedSound);
			}
		}
		localTrackedAssets.set(gottenPath, true);
		return cachedSound;
	}

	static function modCacheContext():String
	{
		#if MODS_ALLOWED
		return (Mods.currentModDirectory != null ? Mods.currentModDirectory : '') + '|' + Mods.getGlobalMods().join(',');
		#else
		return '';
		#end
	}

	#if MODS_ALLOWED
	inline static public function mods(key:String = '') {
		return #if mobile StorageSystem.getDirectory() + #end 'mods/' + key;
	}

	inline static public function modsFont(key:String) {
		return modFolders('fonts/' + key);
	}

	inline static public function modsJson(key:String) {
		return modFolders('data/' + key + '.json');
	}

	inline static public function modsVideo(key:String) {
		return modFolders('videos/' + key + '.' + VIDEO_EXT);
	}

	inline static public function modsSounds(path:String, key:String) {
		return modFolders(path + '/' + key + '.' + SOUND_EXT);
	}

	inline static public function modsImages(key:String) {
		return modFolders('images/' + key + '.png');
	}

	inline static public function modsXml(key:String) {
		return modFolders('images/' + key + '.xml');
	}

	inline static public function modsTxt(key:String) {
		return modFolders('images/' + key + '.txt');
	}

	inline static public function modsImagesJson(key:String) {
		return modFolders('images/' + key + '.json');
	}

	static public function modFolders(key:String) {
		// 缓存键必须带当前 mod 目录: 只按 key 缓存会在切换 mod 后复用上一个 mod 的路径/结果
		var cacheKey:String = modCacheContext() + '|' + key;
		var cachedPath = pathCache.get(cacheKey);
		if (cachedPath != null) return cachedPath;

		var basePath:String = #if mobile StorageSystem.getDirectory() + #end 'mods/';
		
		if(Mods.currentModDirectory != null && Mods.currentModDirectory.length > 0) {
			var fileToCheck:String = basePath + Mods.currentModDirectory + '/' + key;
			if(FileSystem.exists(fileToCheck)) {
				pathCache.set(cacheKey, fileToCheck);
				return fileToCheck;
			}
		}

		for(mod in Mods.getGlobalMods()){
			var fileToCheck:String = basePath + mod + '/' + key;
			if(FileSystem.exists(fileToCheck)) {
				pathCache.set(cacheKey, fileToCheck);
				return fileToCheck;
			}
		}
		
		var defaultPath:String = basePath + key;
		pathCache.set(cacheKey, defaultPath);
		return defaultPath;
	}
	#end

	#if flxanimate
	public static function loadAnimateAtlas(spr:FlxAnimate, folderOrImg:Dynamic, spriteJson:Dynamic = null, animationJson:Dynamic = null)
	{
		var changedAnimJson = false;
		var changedAtlasJson = false;
		var changedImage = false;
		
		if(spriteJson != null)
		{
			changedAtlasJson = true;
			spriteJson = stripBOM(File.getContent(spriteJson));
		}

		if(animationJson != null) 
		{
			changedAnimJson = true;
			animationJson = stripBOM(File.getContent(animationJson));
		}

		// is folder or image path
		if(Std.isOfType(folderOrImg, String))
		{
			var originalPath:String = folderOrImg;
			for (i in 0...10)
			{
				var st:String = '$i';
				if(i == 0) st = '';

				if(!changedAtlasJson)
				{
					spriteJson = getTextFromFile('images/$originalPath/spritemap$st.json');
					if(spriteJson != null)
					{
						changedImage = true;
						changedAtlasJson = true;
						folderOrImg = Paths.image('$originalPath/spritemap$st');
						break;
					}
				}
				else if(Paths.fileExists('images/$originalPath/spritemap$st.png', IMAGE))
				{
					changedImage = true;
					folderOrImg = Paths.image('$originalPath/spritemap$st');
					break;
				}
			}

			if(!changedImage)
			{
				changedImage = true;
				folderOrImg = Paths.image(originalPath);
			}

			if(!changedAnimJson)
			{
				changedAnimJson = true;
				animationJson = getTextFromFile('images/$originalPath/Animation.json');
			}
		}

		spr.loadAtlasEx(folderOrImg, spriteJson, animationJson);
	}
	#end
}
