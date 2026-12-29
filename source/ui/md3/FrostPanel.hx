package ui.md3;

import backend.ClientPrefs;

/**
 * 主题面板的静态磨砂贴图。使用轻微透底、细描边和顶部高光。
 * 白底贴图由调用方染成主题表面色，关闭 frostUI 时使用实色圆角。
 * 用法: frost.pixels = FrostPanel.create(w, h, radius); frost.color = MD3Theme.surfaceContainer;
 *       (color 会在半透明底上再叠一层色调, 与 MD3 配色联动)
 */
class FrostPanel
{
	/** 半透明卡片的基准 alpha(卡片本体的不透明度) */
	public static inline var CARD_ALPHA:Float = 0.98;
	/** 浅色页面的背景覆盖透明度。 */
	public static inline var SHADE_ALPHA:Float = 0.94;

	/**
	 * 生成毛玻璃卡片贴图:
	 *   - 圆角矩形底: 白色，可由 FlxSprite.color 染色
	 *   - 1px 内描边: 淡紫灰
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

		// 底层保留少量透明度。
		shape.graphics.beginFill(0xFFFFFF, 0.96);
		shape.graphics.drawRoundRect(0, 0, iw, ih, ir * 2, ir * 2);
		shape.graphics.endFill();

		// 顶部提亮: 圆角内的上缘渐变(裁剪在圆角内)
		shape.graphics.beginFill(0xFFFFFF, 0.26);
		shape.graphics.drawRoundRect(0, 0, iw, Math.max(ir, 8), ir * 2, ir * 2);
		shape.graphics.endFill();

		bd.draw(shape, null, null, null, null, true);

		// 内描边: 画一个大的圆角环, 用小圆角矩形 subtract 不方便, 直接描 1px 线段
		var edge = new openfl.display.Shape();
		edge.graphics.lineStyle(1.2, 0xFF8FB8, 0.34);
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

	/** 基础透明度继续参与淡入与选中态，磨砂材质使用轻微透底。 */
	public static function cardAlpha(base:Float = 1.0):Float
	{
		return Math.max(0, Math.min(1, base)) * (ClientPrefs.data.frostUI ? CARD_ALPHA : 1);
	}

	/** 浅色表面覆盖背景对比，背景图保留轻微透出。 */
	public static function shadeAlpha(base:Float = 0.65):Float
	{
		return Math.min(1, Math.max(base, ClientPrefs.data.frostUI ? SHADE_ALPHA : 0.98));
	}
}
