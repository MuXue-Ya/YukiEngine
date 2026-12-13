package mobile.backend.input;
/*
 * 参考 Seiun Engine 的触摸时间戳管线实现 (Apache License 2.0),
 * 增加按触点 id 记录与查询, 供逐轨异步判定使用。
*/

import lime.ui.Touch;

/**
 * 真实触屏按下时刻登记: 订阅 lime.ui.Touch.onStart(需带 timestamp 透传补丁的 lime fork),
 * 每根手指按下时记录 SDL_GetTicks 毫秒 —— 与 System.getTimer() 完全同钟, 可直接喂给
 * PlayState.asyncSongTimeAt 做帧内精确插值。
 */
class TouchPressTime
{
	/** 最近一次触屏按下事件的引擎时刻(毫秒); 无记录/后端未透传时为 0 */
	public static var lastPressWall:Int = 0;

	/** 触点 id → 按下时刻: 多指同时按下时各轨道能拿到自己那一下的真实时刻 */
	static var wallById:Map<Int, Int> = new Map();

	static var pressCount:Int = 0;	// 防长期运行 map 无限增长(Haxe Map 没有 size)

	static var inited:Bool = false;

	public static function init():Void
	{
		if (inited) return;
		inited = true;
		Touch.onStart.add(onTouchStart);
	}

	public static function wallOf(id:Int):Int
	{
		return wallById.exists(id) ? wallById.get(id) : 0;
	}

	static function onTouchStart(touch:Touch):Void
	{
		var ts:Int = Std.int(touch.timestamp);
		if (ts <= 0) return;
		lastPressWall = ts;
		pressCount++;
		if (pressCount > 32)
		{
			pressCount = 0;
			wallById.clear();
		}
		wallById.set(touch.id, ts);
	}
}
