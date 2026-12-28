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
class AndroidMouseBridge
{
	#if FLX_TOUCH
	static inline var MOUSE_TOUCH_ID:Int = 99991;
	static var _touch:FlxTouch = null;
	static var _inList:Bool = false;
	static var _inited:Bool = false;
	static var _wasDown:Bool = false;
	static var _lastState:flixel.FlxState = null;
	static var _lastSubState:flixel.FlxState = null;
	static var _tracedPre:Bool = false;
	static var _tracedPost:Bool = false;

	public static function init():Void
	{
		if (_inited) return;
		_inited = true;
		BootTrace.mark('AndroidMouseBridge.init enter');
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
	 * FlxGame 的 state switch 和 FlxState 的 substate switch 都会调用
	 * FlxG.inputs.onStateSwitch(), 把当时在列表里的触点放入回收池。
	 * 如果鼠标桥继续持有那个 FlxTouch 对象, 真手指复用它后就会被鼠标桥从列表里删掉,
	 * 表现为"三指只认两指、四指只认三指"。
	 * 在跨帧边界前丢弃引用即可: 对象归 FlxTouchManager 回收, 鼠标桥下一帧再建新的合成触点。
	 */
	static function syncInputOwner():Void
	{
		var st:flixel.FlxState = FlxG.state;
		var sub:flixel.FlxState = (st != null) ? st.subState : null;
		var stateChanged:Bool = st != _lastState;
		var subChanged:Bool = sub != _lastSubState;
		if (stateChanged || subChanged)
		{
			_touch = null;
			_inList = false;
			if (stateChanged) _wasDown = false;
			_lastState = st;
			_lastSubState = sub;
		}
	}

	static function onPreUpdate():Void
	{
		if (!_tracedPre)
		{
			_tracedPre = true;
			BootTrace.mark('bridge first preUpdate');
		}
		syncInputOwner();
		removeFromList();
	}

	static function onPostUpdate():Void
	{
		if (!_tracedPost)
		{
			_tracedPost = true;
			BootTrace.mark('bridge first postUpdate');
		}
		try
		{
			if (FlxG.touches == null) return;
			syncInputOwner();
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
