package ui.md3;

import flixel.FlxG;
import flixel.FlxState;
import flixel.FlxSprite;
import flixel.text.FlxText;
import backend.ClientPrefs;
import backend.Paths;

/**
 * 引擎菜单页统一版式组件。
 * 全引擎的菜单/子菜单共用同一套页头、按钮、提示与氛围层:
 *   - 页标题: 左上角 (36,14) 26px + 主色短强调线
 *   - 图标按钮: 右上角 44px 圆形, 间距 20, 靠右 36
 *   - 底部提示: 居中 14px (仅内容区放得下的页面)
 *   - 背景: 菜单背景图 + 暗罩(毛玻璃开关联动); 子状态只用暗罩+氛围层
 * 目的: 暂停/玩法调整/设置/选曲/主菜单的标题、按钮、字号、间距一致。
 */
class MD3Page
{
	/** 页面左右边距 */
	public static inline var MARGIN:Float = 36;
	/** 页标题 */
	public static inline var TITLE_X:Float = 36;
	public static inline var TITLE_Y:Float = 18;
	public static inline var TITLE_SIZE:Int = 24;
	/** 标题下主色强调线 */
	public static inline var LINE_W:Float = 30;
	public static inline var LINE_H:Float = 3;
	/** 右上角圆形图标按钮 */
	public static inline var BTN:Float = 44;
	public static inline var BTN_TOP:Float = 18;
	public static inline var BTN_GAP:Float = 20;
	/** 底部操作提示 */
	public static inline var HINT_SIZE:Int = 14;

	/** 统一页头标题(左对齐的高密度标题, 供完整MD3页使用) */
	public static function headerTitle(parent:FlxState, text:String, ?x:Float, ?y:Float):FlxText
	{
		return title(parent, text, x, y);
	}

	/** 左上标题和右上返回按钮，返回对象供界面处理点击。 */
	public static function compactHeader(parent:FlxState, text:String):{bg:FlxSprite, icon:FlxSprite, title:FlxText}
	{
		var pair = backButton(parent);
		var titleText:FlxText = headerTitle(parent, text);
		return {bg: pair.bg, icon: pair.icon, title: titleText};
	}

	/** 通用卡片底层, 一次性应用统一圆角/材质/主题 token。 */
	public static function card(parent:FlxState, x:Float, y:Float, w:Float, h:Float,
		?radius:Float, ?color:Int, ?alpha:Float):FlxSprite
	{
		var r:Float = (radius == null) ? MD3Theme.CORNER_MD : radius;
		var c:FlxSprite = new FlxSprite(x, y);
		c.pixels = FrostPanel.skin(w, h, r);
		c.color = (color == null) ? MD3Theme.surfaceContainer : color;
		c.alpha = (alpha == null) ? FrostPanel.cardAlpha(1) : alpha;
		parent.add(c);
		return c;
	}

	/** 标准行动按钮(主色、圆角、文字 token), 返回 hitbox 与 label。 */
	public static function actionButton(parent:FlxState, x:Float, y:Float, w:Float, h:Float, text:String,
		?onPressColor:Int, ?labelSize:Int):{bg:FlxSprite, label:FlxText}
	{
		var buttonColor:Int = (onPressColor == null) ? MD3Theme.primary : onPressColor;
		var labelColor:Int = buttonColor == MD3Theme.secondaryContainer ? MD3Theme.onSecondaryContainer
			: buttonColor == MD3Theme.errorContainer ? MD3Theme.error
			: buttonColor == MD3Theme.error ? MD3Theme.onError
			: buttonColor == MD3Theme.primary ? MD3Theme.onPrimary : MD3Theme.onSurface;
		var bg:FlxSprite = new FlxSprite(x, y);
		bg.pixels = MD3Rounded.createBitmap(w, h, Math.min(h / 2, MD3Theme.CORNER_LG));
		bg.color = buttonColor;
		parent.add(bg);
		var gloss:FlxSprite = new FlxSprite(x + 8, y + Math.max(3, h * 0.12));
		gloss.pixels = MD3Rounded.createBitmap(w - 16, Math.max(4, h * 0.28), Math.max(2, h * 0.14));
		gloss.color = 0xFFFFFFFF;
		gloss.alpha = 0.22;
		parent.add(gloss);
		var size:Int = (labelSize == null) ? MD3Theme.TYPE_BODY : labelSize;
		var label:FlxText = new FlxText(x + MD3Theme.SPACE_SM, y, w - MD3Theme.SPACE_SM * 2, text, size);
		label.setFormat(Paths.font('zhongwen.ttf'), size, labelColor, flixel.text.FlxTextAlign.CENTER);
		label.y = y + (h - label.height) / 2;
		parent.add(label);
		return {bg: bg, label: label};
	}

	/** 页标题 + 主色强调线; 返回新建的标题文字(用于定位角标) */
	public static function title(parent:FlxState, text:String, ?x:Float, ?y:Float, ?size:Int):FlxText
	{
		var tx:Float = (x == null) ? TITLE_X : x;
		var ty:Float = (y == null) ? TITLE_Y : y;
		var ts:Int = (size == null) ? TITLE_SIZE : size;

		var t:FlxText = new FlxText(tx, ty, 0, text, ts);
		t.setFormat(Paths.font('zhongwen.ttf'), ts, MD3Theme.onSurface);
		parent.add(t);

		var line:FlxSprite = new FlxSprite(tx + 1, ty + ts + 10);
		line.pixels = MD3Rounded.createBitmap(Std.int(LINE_W), Std.int(LINE_H), 1);
		line.color = MD3Theme.primary;
		line.alpha = 0.8;
		parent.add(line);

		var paw:FlxSprite = new FlxSprite(tx + Math.max(LINE_W, t.width) + 12, ty + ts + 4);
		paw.pixels = MD3Rounded.createPawIcon(16);
		paw.color = MD3Theme.primary;
		paw.alpha = 0.9;
		parent.add(paw);
		return t;
	}

	/** 底部操作提示(居中, 内容区放得下的页面才用) */
	public static function hint(parent:FlxState, text:String, ?y:Float):FlxText
	{
		var hy:Float = (y == null) ? FlxG.height - 40 : y;
		var t:FlxText = new FlxText(0, hy, FlxG.width, text, HINT_SIZE);
		t.setFormat(Paths.font('zhongwen.ttf'), HINT_SIZE, MD3Theme.onSurfaceVariant, flixel.text.FlxTextAlign.CENTER);
		parent.add(t);
		return t;
	}

	/**
	 * 圆形图标按钮: 底卡 + 自绘图标(居中)。
	 * 返回底卡精灵作为点击判定目标; 需要整体淡出时同时改 bg 与 icon 的 alpha。
	 */
	public static function button(parent:FlxState, x:Float, y:Float, icon:openfl.display.BitmapData, ?size:Float, ?bgColor:Int, ?iconColor:Int):{bg:FlxSprite, icon:FlxSprite}
	{
		var s:Float = (size == null) ? BTN : size;

		var circle:FlxSprite = new FlxSprite(x, y);
		circle.pixels = FrostPanel.skin(s, s, s / 2);
		circle.color = (bgColor == null) ? MD3Theme.surfaceContainerHigh : bgColor;
		parent.add(circle);

		var bitmap = icon == null ? new openfl.display.BitmapData(28, 28, true, 0) : icon;
		var ic:FlxSprite = new FlxSprite(x + (s - bitmap.width) / 2, y + (s - bitmap.height) / 2);
		ic.pixels = bitmap;
		ic.color = (iconColor == null) ? MD3Theme.onSurface : iconColor;
		parent.add(ic);

		return {bg: circle, icon: ic};
	}

	/** 右上角返回按钮 */
	public static function backButton(parent:FlxState):{bg:FlxSprite, icon:FlxSprite}
	{
		return button(parent, FlxG.width - MARGIN - BTN, BTN_TOP, MD3Rounded.createBackArrow(28, 3));
	}

	/** 菜单背景图 + 暗罩(毛玻璃开启时更透, 让背景透出来) */
	public static function backdrop(parent:FlxState, ?shadeAlpha:Float):Void
	{
		var bgPath = Paths.menuBackground();
		var bg:FlxSprite = new FlxSprite(-80).loadGraphic(bgPath != null ? bgPath : Paths.image('menuBG'));
		bg.antialiasing = ClientPrefs.data.antialiasing;
		Paths.fitBackground(bg);
		bg.scrollFactor.set();
		parent.add(bg);

		var shade:FlxSprite = new FlxSprite().makeGraphic(1, 1, MD3Theme.surface);
		shade.scale.set(FlxG.width + 10, FlxG.height + 10);
		shade.updateHitbox();
		shade.screenCenter();
		shade.scrollFactor.set();
		shade.alpha = FrostPanel.shadeAlpha(shadeAlpha == null ? 0.78 : shadeAlpha);
		parent.add(shade);
	}

	/** 氛围层: 顶部主色辉光 + 底部压暗(静态贴图, 零每帧开销) */
	public static function ambient(parent:FlxState):Void
	{
		var topGlow:FlxSprite = new FlxSprite(0, 0);
		topGlow.pixels = MD3Rounded.createVerticalGradient(8, Std.int(FlxG.height * 0.55), MD3Theme.primary, 0.16, 0.0);
		topGlow.origin.set(0, 0);
		topGlow.scale.x = FlxG.width / 8.0;
		topGlow.scrollFactor.set();
		parent.add(topGlow);

		var botShade:FlxSprite = new FlxSprite(0, FlxG.height * 0.6);
		botShade.pixels = MD3Rounded.createVerticalGradient(8, Std.int(FlxG.height * 0.4) + 1, MD3Theme.secondary, 0.0, 0.07);
		botShade.origin.set(0, 0);
		botShade.scale.x = FlxG.width / 8.0;
		botShade.scrollFactor.set();
		parent.add(botShade);

		var blobA:FlxSprite = new FlxSprite(FlxG.width - 210, -90);
		blobA.pixels = MD3Rounded.createBitmap(360, 360, 180);
		blobA.color = MD3Theme.primaryContainer;
		blobA.alpha = 0.55;
		blobA.scrollFactor.set();
		parent.add(blobA);

		var blobB:FlxSprite = new FlxSprite(-120, FlxG.height - 200);
		blobB.pixels = MD3Rounded.createBitmap(320, 320, 160);
		blobB.color = MD3Theme.secondaryContainer;
		blobB.alpha = 0.5;
		blobB.scrollFactor.set();
		parent.add(blobB);

		var blobC:FlxSprite = new FlxSprite(FlxG.width * 0.38, FlxG.height - 160);
		blobC.pixels = MD3Rounded.createBitmap(220, 220, 110);
		blobC.color = MD3Theme.tertiaryContainer;
		blobC.alpha = 0.35;
		blobC.scrollFactor.set();
		parent.add(blobC);

		var ambPaw:FlxSprite = new FlxSprite(FlxG.width - 118, FlxG.height - 96);
		ambPaw.pixels = MD3Rounded.createPawIcon(64);
		ambPaw.color = MD3Theme.primaryContainer;
		ambPaw.alpha = 0.85;
		ambPaw.angle = -18;
		ambPaw.scrollFactor.set();
		parent.add(ambPaw);
	}
}
