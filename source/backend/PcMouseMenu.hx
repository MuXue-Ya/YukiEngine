package backend;

import flixel.FlxG;
import flixel.FlxSprite;
import flixel.FlxCamera;
import flixel.math.FlxPoint;

/**
 * PC 鼠标菜单工具(仅桌面编译产生逻辑, mobile 下全部为空操作)。
 * 每个菜单类在自己的 update 内调用自身方法接鼠标, 不依赖 FlxG.touches。
 */
class PcMouseMenu
{
	static var _pt:FlxPoint = FlxPoint.get();

	/** 把鼠标当前位置换算到目标精灵所在相机的坐标系(兼容 UI 相机/子状态相机)。 */
	public static function screenPos(spr:FlxSprite = null):FlxPoint
	{
		var cam:FlxCamera = null;
		if (spr != null && spr.cameras != null && spr.cameras.length > 0 && spr.cameras[0] != null)
			cam = spr.cameras[0];
		if (cam == null && FlxG.cameras != null && FlxG.cameras.list.length > 0)
		{
			// 优先用最后的恒等相机(camOther)
			cam = FlxG.cameras.list[FlxG.cameras.list.length - 1];
		}
		return FlxG.mouse.getScreenPosition(cam, _pt);
	}

	public static function overPos(px:Float, py:Float, spr:FlxSprite, pad:Float = 6):Bool
	{
		if (spr == null || !spr.exists || !spr.visible) return false;
		return px >= spr.x - pad && px <= spr.x + spr.width + pad
			&& py >= spr.y - pad && py <= spr.y + spr.height + pad;
	}

	public static function overIn(spr:FlxSprite, pad:Float = 6):Bool
	{
		var p:FlxPoint = screenPos(spr);
		return overPos(p.x, p.y, spr, pad);
	}

	/** 鼠标点按钮时调用: 保证鼠标状态接管非 controllerMode, 并显示鼠标。 */
	public static function ensureMouseActive():Void
	{
		#if !mobile
		if (FlxG.mouse.justMoved || FlxG.mouse.justPressed)
		{
			if (Controls.instance != null) Controls.instance.controllerMode = false;
			FlxG.mouse.visible = true;
		}
		#end
	}
}
