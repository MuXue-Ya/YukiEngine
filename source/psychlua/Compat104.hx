#if LUA_ALLOWED
package psychlua;

import flixel.FlxG;
import flixel.FlxSprite;
import flixel.util.FlxColor;
import backend.Paths;
import states.PlayState;

/**
	Psych Engine 1.0.4 兼容层

	0.7.3 内核缺 1.0.4 新增的这批 Lua 函数, 这里补齐。
	是否挂载由 FunkinLua 按 ClientPrefs.data.compatMode 判定后传进来:
	- '0.7.3' : 关闭(0.7.3 原生行为)
	- '1.0.4' : 全开, 且 version 全局回报 1.0.4
	- '自动'  : 脚本源码里出现 1.0.4 专有调用才开

	只补 Lua 层; HScript(.hx) 模组引用的内部类差异不在这里处理。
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
