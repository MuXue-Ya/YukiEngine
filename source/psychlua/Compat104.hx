#if LUA_ALLOWED
package psychlua;

#if sys
import sys.FileSystem;
import sys.io.File;
#end

import flixel.FlxG;
import flixel.FlxSprite;
import flixel.util.FlxColor;
import backend.Paths;
import backend.CompatMode;
import states.PlayState;

/**
	Psych Engine 1.0.4 compatibility layer

	The 0.7.3 core is missing the batch of Lua functions 1.0.4 added; this fills them in.
	Whether it is mounted is decided by psychlua.Compat104.enabledFor():

	- manual '0.7.3'             : off (native 0.7.3 behaviour)
	- manual '1.0.4'             : fully on, and the version global reports 1.0.4
	- '自动' + mod-level evidence : follow backend.CompatDetect's verdict
	- '自动' + no evidence        : then look at this script's own source for 1.0.4-only calls (MARKERS)

	Lua layer only; internal class differences referenced by HScript (.hx) mods are out of scope here.
**/
class Compat104
{
	/** 1.0.4 专有函数名(自动模式按源码里是否出现这些调用来判断) */
	public static var MARKERS:Array<String> = [
		'addToGroup(', 'updateScoreText(', 'setCameraScroll(', 'addCameraScroll(',
		'getCameraScrollX(', 'getCameraScrollY(', 'setCameraFollowPoint(', 'addCameraFollowPoint(',
		'getCameraFollowX(', 'getCameraFollowY(', 'loadMultipleFrames('
	];

	/** 源码里有没有 1.0.4 专有调用 */
	public static function sourceLooks104(src:String):Bool
	{
		if (src == null) return false;
		for (m in MARKERS)
			if (src.indexOf(m) >= 0) return true;
		return false;
	}

	/**
	 * Should this script run as 1.0.4?
	 *
	 * The global verdict is consulted first (manual choice / mod-level + song-level auto detection); only when it is
	 * "auto and undecided" do we fall back to per-script source inspection -- the weakest layer of evidence, which must not override the mod-level verdict.
	 */
	public static function enabledFor(funk:FunkinLua):Bool
	{
		if (CompatMode.is104()) return true;
		if (!CompatMode.isAuto()) return false;

		// Auto mode: when a mod-level/song-level verdict exists, follow it (current() is then not the 0.7.3 default)
		if (CompatMode.contextVersion() != null) return false;

		var srcText:String = (funk == null) ? null : funk.scriptName;
		#if sys
		if (srcText != null && srcText.length > 0 && FileSystem.exists(srcText))
		{
			try { srcText = File.getContent(srcText); } catch (e:Dynamic) {}
		}
		#end
		return sourceLooks104(srcText);
	}

	public static function implement(funk:FunkinLua, enabled:Bool):Void
	{
		if (!enabled) return;

		var lua:State = funk.lua;
		var game:PlayState = PlayState.instance;

		// 1.0.4 模式的脚本版本判断看到 v1.0.4(很多模组按版本分支)
		funk.set('version', '1.0.4');

		Lua_helper.add_callback(lua, "updateScoreText", function() {
			if (game != null) game.updateScoreText();
		});

		// 相机: 1.0.4 的 scroll 坐标是"画面中心"语义(0.7.3 是左上角)
		Lua_helper.add_callback(lua, "setCameraScroll", function(x:Float, y:Float) FlxG.camera.scroll.set(x - FlxG.width / 2, y - FlxG.height / 2));
		Lua_helper.add_callback(lua, "addCameraScroll", function(?x:Float = 0, ?y:Float = 0) FlxG.camera.scroll.add(x, y));
		Lua_helper.add_callback(lua, "getCameraScrollX", function() return FlxG.camera.scroll.x + FlxG.width / 2);
		Lua_helper.add_callback(lua, "getCameraScrollY", function() return FlxG.camera.scroll.y + FlxG.height / 2);

		if (game != null)
		{
			Lua_helper.add_callback(lua, "setCameraFollowPoint", function(x:Float, y:Float) game.camFollow.setPosition(x, y));
			Lua_helper.add_callback(lua, "addCameraFollowPoint", function(?x:Float = 0, ?y:Float = 0) {
				game.camFollow.x += x;
				game.camFollow.y += y;
			});
			Lua_helper.add_callback(lua, "getCameraFollowX", function() return game.camFollow.x);
			Lua_helper.add_callback(lua, "getCameraFollowY", function() return game.camFollow.y);
		}

		// 把已有对象塞进分组/数组(1.0.4 新增)
		Lua_helper.add_callback(lua, "addToGroup", function(group:String, tag:String, ?index:Int = -1) {
			var obj:FlxSprite = LuaUtils.getObjectDirectly(tag);
			if (obj == null || obj.destroy == null)
			{
				FunkinLua.luaTrace('addToGroup: Object $tag is not valid!', false, false, FlxColor.RED);
				return;
			}

			var groupOrArray:Dynamic = Reflect.getProperty(LuaUtils.getTargetInstance(), group);
			if (groupOrArray == null)
			{
				FunkinLua.luaTrace('addToGroup: Group/Array $group is not valid!', false, false, FlxColor.RED);
				return;
			}

			if (index < 0)
			{
				if (Std.isOfType(groupOrArray, Array))
					groupOrArray.push(obj);
				else
					groupOrArray.add(obj);
			}
			else groupOrArray.insert(index, obj);
		});

		// 多图合成一个动画帧集(1.0.4 新增, 依赖 Paths.getMultiAtlas)
		Lua_helper.add_callback(lua, "loadMultipleFrames", function(variable:String, images:Array<String>) {
			var split:Array<String> = variable.split('.');
			var spr:FlxSprite = LuaUtils.getObjectDirectly(split[0]);
			if (split.length > 1)
				spr = LuaUtils.getVarInArray(LuaUtils.getPropertyLoop(split), split[split.length - 1]);

			if (spr != null && images != null && images.length > 0)
				spr.frames = Paths.getMultiAtlas(images);
		});
	}
}
#end
