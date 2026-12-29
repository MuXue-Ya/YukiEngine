package ui.md3;

/**
 * 主题面板的实色圆角贴图。保留 FrostPanel API，供各界面统一调用。
 */
class FrostPanel
{
	public static inline var CARD_ALPHA:Float = 0.93;
	public static inline var SHADE_ALPHA:Float = 0.90;

	public static function skin(w:Float, h:Float, radius:Float):openfl.display.BitmapData
	{
		return MD3Rounded.createBitmap(w, h, radius);
	}

	public static function cardAlpha(base:Float = 1.0):Float
	{
		return Math.max(0, Math.min(1, base)) * CARD_ALPHA;
	}

	public static function shadeAlpha(base:Float = 0.65):Float
	{
		return Math.min(1, Math.max(base, SHADE_ALPHA));
	}
}
