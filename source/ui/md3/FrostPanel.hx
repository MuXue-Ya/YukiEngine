package ui.md3;

import flixel.FlxSprite;
import flixel.FlxG;
import backend.ClientPrefs;

/**
 * 毛玻璃(Frost)面板: 深色半透明圆角卡片 + 1px 高光描边 + 顶部微提亮,
 * 参考"读谱器"风格的圆角毛玻璃卡片。
 * 实现是静态贴图(生成一次 BitmapData), 零每帧开销; 开启 ClientPrefs.data.frostUI
 * 时使用半透明+描边, 关闭时退回原 MD3 实色卡片。
 * 用法: frost.pixels = FrostPanel.create(w, h, radius); frost.color = MD3Theme.surfaceContainer;
 *       (color 会在半透明底上再叠一层色调, 与 MD3 配色联动)
 */
class FrostPanel
{
	/** 半透明卡片的基准 alpha(卡片本体的不透明度) */
	public static inline var CARD_ALPHA:Float = 0.62;
	/** 全屏罩层的 alpha(压暗背景, 让白字可读) */
	public static inline var SHADE_ALPHA:Float = 0.42;

	/**
	 * 生成毛玻璃卡片贴图:
	 *   - 圆角矩形底: 白色(C FlxSprite.color 染色), alpha 由贴图自带 ~72%
	 *   - 1px 内描边: 亮白 ~22%(毛玻璃高光边)
	 *   - 顶部 8px 渐变提亮: 模拟磨砂玻璃上缘反光
	 */
	public static function create(w:Float, h:Float, radius:Float):openfl.display.BitmapData
	{
		var iw:Int = Math.round(w);
		var ih:Int = Math.round(h);
		var ir:Int = Math.round(radius);
		if (iw < 1) iw = 1;
		if (ih < 1) ih = 1;
		if (ir < 1) ir = 1;
		if (ir > Std.int(Math.min(iw, ih) / 2)) ir = Std.int(Math.min(iw, ih) / 2);

		var bd = new openfl.display.BitmapData(iw, ih, true, 0x00000000);
		var shape = new openfl.display.Shape();

		// 底: 半透明白(染色后成半透明深色卡)
		shape.graphics.beginFill(0xFFFFFF, 0.72);
		shape.graphics.drawRoundRect(0, 0, iw, ih, ir * 2, ir * 2);
		shape.graphics.endFill();

		// 顶部提亮: 圆角内的上缘渐变(裁剪在圆角内)
		shape.graphics.beginFill(0xFFFFFF, 0.10);
		shape.graphics.drawRoundRect(0, 0, iw, Math.max(ir, 8), ir * 2, ir * 2);
		shape.graphics.endFill();

		bd.draw(shape, null, null, null, null, true);

		// 内描边: 画一个大的圆角环, 用小圆角矩形 subtract 不方便, 直接描 1px 线段
		var edge = new openfl.display.Shape();
		edge.graphics.lineStyle(1, 0xFFFFFF, 0.22);
		edge.graphics.drawRoundRect(0.5, 0.5, iw - 1, ih - 1, ir * 2 - 1, ir * 2 - 1);
		edge.graphics.endFill();
		bd.draw(edge, null, null, null, null, true);

		return bd;
	}

	/** 按开关选择贴图: 开=毛玻璃半透明, 关=原 MD3 实色圆角 */
	public static function skin(w:Float, h:Float, radius:Float):openfl.display.BitmapData
	{
		if (ClientPrefs.data.frostUI) return create(w, h, radius);
		return MD3Rounded.createBitmap(w, h, radius);
	}

	/** 卡片应使用的 alpha: 毛玻璃=0.62 更透, 实色=1 */
	public static function cardAlpha(base:Float = 1.0):Float
	{
		return ClientPrefs.data.frostUI ? CARD_ALPHA : base;
	}

	/** 全屏罩层应使用的 alpha: 毛玻璃压轻一点让背景透出来 */
	public static function shadeAlpha(base:Float = 0.65):Float
	{
		return ClientPrefs.data.frostUI ? SHADE_ALPHA : base;
	}
}
