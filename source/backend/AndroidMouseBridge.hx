package backend;

#if android
import flixel.FlxG;
import flixel.input.touch.FlxTouch;
import flixel.input.FlxInput.FlxInputState;

/**
 * Android 外接鼠标桥接(仅在 Android 编译, 手指触屏完全不受影响)。
 * - 菜单/暂停/非实战界面显示系统鼠标指针; 打歌实战画面自动隐藏不挡视线。
 * - 把外接鼠标左键合成为一个 FlxTouch 放进 FlxG.touches.list,
 *   让原本只读 FlxG.touches 的菜单(标题/主菜单/设置/选曲/滑条等)直接支持鼠标点击。
 * 时序: preUpdate 先从 list 临时摘除(防止 FlxTouchManager.update 改写状态),
 *       postUpdate 按本帧鼠标状态写定 current/last 再放回 list 开头,
 *       下一帧菜单 update 读取时状态准确(仅一帧 justPressed/justReleased)。
 */
@:access(flixel.input.touch.FlxTouch)
@:access(flixel.input.touch.FlxTouchManager)
class AndroidMouseBridge
{
	#if FLX_TOUCH
	static inline var MOUSE_TOUCH_ID:Int = 99991;
	static var _touch:FlxTouch = null;
	static var _inList:Bool = false;
	static var _inited:Bool = false;
	static var _wasDown:Bool = false;
	static var _lastState:flixel.FlxState = null;

	public static function init():Void
	{
		if (_inited) return;
		_inited = true;
		FlxG.signals.preUpdate.add(onPreUpdate);
		FlxG.signals.postUpdate.add(onPostUpdate);
	}

	static inline function inGameplayNoMenu():Bool
	{
		if (FlxG.state == null) return false;
		if (Std.isOfType(FlxG.state, states.PlayState))
			return (FlxG.state.subState == null);
		if (Std.isOfType(FlxG.state, states.editors.EditorPlayState)) return true;
		return false;
	}

	static function removeFromList():Void
	{
		if (!_inList || _touch == null) return;
		var list:Array<FlxTouch> = FlxG.touches.list;
		var idx:Int = list.indexOf(_touch);
		if (idx >= 0) list.splice(idx, 1);
		_inList = false;
	}

	static function addToList():Void
	{
		if (_inList || _touch == null) return;
		FlxG.touches.list.unshift(_touch);
		_inList = true;
	}

	/**
	 * 我们注入的合成触点只能归自己管, 绝不能进入 FlxTouchManager 的回收池/缓存:
	 * 切场景时 FlxTouchManager.reset() 会把 list 里所有触点(含我们注入的)塞进 _inactiveTouches,
	 * 打歌时它被当成真手指回收, 随后这里每帧把它改回 RELEASED/鼠标坐标 → 那根手指直接失效
	 * (表现: 三指只认两指、四指只认三指)。这里每帧把它从池里摘掉; 若已被真手指接手则让给真手指。
	 */
	static function sanitizeTouch():Void
	{
		if (_touch == null) return;
		try
		{
			var mgr = FlxG.touches;
			if (mgr == null) return;

			// FlxG.inputs.onStateSwitch() 会把 list 里的合成鼠标触点也放进 inactive pool。
			// 真手指若在下一帧前复用了它，manager 会把它登记进 _touchesCache；此时它已是
			// 真手指的 FlxTouch，必须先识别并放手，不能再被鼠标桥改坐标/改按下状态/从 list 摘掉。
			var cache:Map<Int, FlxTouch> = mgr._touchesCache;
			if (cache != null)
			{
				// SDL touch IDs are device-defined; a real finger may reuse this object under a
				// different ID. Compare object identity across the whole cache, not only our old ID.
				for (k in cache.keys())
				{
					if (cache.get(k) == _touch)
					{
						_touch = null;
						_inList = false;
						_wasDown = false;
						return;
					}
				}
			}

			var pool:Array<FlxTouch> = mgr._inactiveTouches;
			if (pool != null)
			{
				var i:Int = pool.indexOf(_touch);
				while (i >= 0)
				{
					pool.splice(i, 1);
					i = pool.indexOf(_touch);
				}
			}

		}
		catch (e:Dynamic) {}
	}

	static function onPreUpdate():Void
	{
		// 先检查所有权，再摘除；如果鼠标触点已被真手指复用，不能误删那根真触点。
		sanitizeTouch();
		removeFromList();
		sanitizeTouch();
	}

	static function onPostUpdate():Void
	{
		try
		{
			if (FlxG.touches == null) return;
			// onStateSwitch 的 reset 可能刚把旧合成触点回收到池里，也可能已被真实触摸复用。
			sanitizeTouch();
			// 场景切换时清空残留按下状态, 防止旧触点卡成"一直按住"
			if (FlxG.state != _lastState)
			{
				_lastState = FlxG.state;
				_wasDown = false;
				if (_touch != null)
				{
					removeFromList();
					_touch.input.reset();
				}
				sanitizeTouch();
			}
			var noMenu:Bool = inGameplayNoMenu();

			// 指针显隐: 菜单/暂停界面显示, 打歌实战隐藏; 光标位置跟随鼠标
			if (!noMenu)
			{
				if (!FlxG.mouse.visible) FlxG.mouse.visible = true;
			}
			else if (FlxG.mouse.visible)
			{
				FlxG.mouse.visible = false;
			}

			if (_touch == null)
				_touch = new FlxTouch(0, 0, MOUSE_TOUCH_ID, 1.0);

			// 用主相机把鼠标舞台位置转换成触点标准坐标(与真实 touch.setXY 结果一致)
			var p:flixel.math.FlxPoint = FlxG.mouse.getScreenPosition(FlxG.camera);
			_touch.setXY(Std.int(p.x), Std.int(p.y));
			p.put();

			if (noMenu)
			{
				_touch.input.current = RELEASED;
				_touch.input.last = RELEASED;
				_wasDown = false;
				sanitizeTouch();
				return;
			}

			var down:Bool = FlxG.mouse.pressed;
			if (down)
			{
				if (_wasDown) _touch.input.current = PRESSED;
				else _touch.input.current = JUST_PRESSED;
				_touch.input.last = _wasDown ? PRESSED : RELEASED;
				_touch.pressure = 1.0;
				addToList();
			}
			else
			{
				if (_wasDown)
				{
					_touch.input.current = JUST_RELEASED;
					_touch.input.last = PRESSED;
					_touch.pressure = 0;
					addToList();
				}
				else
				{
					_touch.input.current = RELEASED;
					_touch.input.last = RELEASED;
					_touch.pressure = 0;
					removeFromList();
				}
			}
			_wasDown = down;
		}
		catch (e:Dynamic) {}
	}
	#end
}
#end
