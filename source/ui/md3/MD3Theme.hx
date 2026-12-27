package ui.md3;

/**
	MD3 界面主题: 内置多套配色, 运行时通过 apply(name) 切换
	设置 → 主题 里切换, 选择保存在 ClientPrefs.data.uiTheme
**/
class MD3Theme
{
	/** 当前主题名(随 apply 更新) */
	public static var currentName:String = '猫耳奶油紫';

	// ---- 当前生效配色(默认=奶油底 + 薰衣草紫/樱花粉/薄荷绿) ----
	public static var surface:Int = 0xFFFFF9F4;
	public static var surfaceContainer:Int = 0xFFFFF3F1;
	public static var surfaceContainerHigh:Int = 0xFFF4EAF5;
	public static var surfaceBright:Int = 0xFFFFFFFF;
	public static var surfaceDim:Int = 0xFFE9E0E9;
	public static var primary:Int = 0xFF795B9F;
	public static var onPrimary:Int = 0xFFFFFFFF;
	public static var primaryContainer:Int = 0xFFEADCF8;
	public static var onPrimaryContainer:Int = 0xFF352347;
	public static var secondary:Int = 0xFFC76E8A;
	public static var onSecondary:Int = 0xFFFFFFFF;
	public static var secondaryContainer:Int = 0xFFF9DFE7;
	public static var onSecondaryContainer:Int = 0xFF512536;
	public static var tertiary:Int = 0xFF4B917C;
	public static var onTertiary:Int = 0xFFFFFFFF;
	public static var tertiaryContainer:Int = 0xFFDDF1E9;
	public static var onTertiaryContainer:Int = 0xFF1D3D33;
	public static var onSurface:Int = 0xFF332B38;
	public static var onSurfaceVariant:Int = 0xFF665C6C;
	public static var outline:Int = 0xFF887C8F;
	public static var outlineVariant:Int = 0xFFD9CEDD;
	public static var error:Int = 0xFFB44E58;
	public static var onError:Int = 0xFFFFFFFF;
	public static var errorContainer:Int = 0xFFFFE1E4;
	public static var success:Int = 0xFF39836C;
	public static inline var scrim:Int = 0xFF302638;
	public static inline var MOTION_SHORT:Float = 0.18;
	public static inline var MOTION_MEDIUM:Float = 0.24;
	// Game HUD uses a stable dark surface so notes and playfield keep their contrast.
	public static var hudSurface:Int = 0xE62B2533;
	public static var hudSurfaceHigh:Int = 0xF03A3042;
	public static var hudOutline:Int = 0xFF806F8D;
	public static var hudOnSurface:Int = 0xFFFFF8FF;
	public static var hudOnSurfaceVariant:Int = 0xFFE6DDEA;

	// Shape / spacing / type scale shared by the full engine UI.
	public static inline var CORNER_XS:Float = 8;
	public static inline var CORNER_SM:Float = 12;
	public static inline var CORNER_MD:Float = 16;
	public static inline var CORNER_LG:Float = 24;
	public static inline var CORNER_XL:Float = 32;
	public static inline var SPACE_XS:Float = 4;
	public static inline var SPACE_SM:Float = 8;
	public static inline var SPACE_MD:Float = 12;
	public static inline var SPACE_LG:Float = 16;
	public static inline var SPACE_XL:Float = 24;
	public static inline var TYPE_LABEL:Int = 12;
	public static inline var TYPE_BODY:Int = 16;
	public static inline var TYPE_TITLE:Int = 24;
	public static inline var TYPE_DISPLAY:Int = 32;

	/** 全部主题名, 顺序即设置里的轮换顺序 */
	public static var themeNames:Array<String> = ['猫耳奶油紫', '薄荷奶油', '樱花奶油', '雾蓝奶油', '蜜杏奶油'];

	public static function normalizeName(name:String):String
	{
		if (name == null || name.length == 0 || name == '猫耳娘紫') return '猫耳奶油紫';
		return switch (name)
		{
			case '墨玉绿': '薄荷奶油';
			case '樱粉': '樱花奶油';
			case '深海蓝': '雾蓝奶油';
			case '琥珀橙': '蜜杏奶油';
			case _: themeNames.contains(name) ? name : '猫耳奶油紫';
		};
	}

	/** 按名字应用主题; 未知名字回落到默认 */
	public static function apply(name:String):Void
	{
		name = normalizeName(name);
		// palette order: surface, container, high, primary, onPrimary, primaryContainer, onPrimaryContainer,
		// onSurface, onSurfaceVariant, outline, secondary, secondaryContainer, onSecondaryContainer,
		// tertiary, tertiaryContainer, onTertiaryContainer, outlineVariant, error, errorContainer, success.
		var c:Array<Int>;
		switch (name)
		{
			case '薄荷奶油':
				// 奶油底 + 薄荷绿主色 + 柔和莓粉辅色
				c = [0xFFFFFAF3, 0xFFF2F6EF, 0xFFE8F0E8, 0xFF397C68, 0xFFFFFFFF, 0xFFD7EEE4, 0xFF183D32, 0xFF2C352F, 0xFF59665D, 0xFF748279, 0xFFC56F8C, 0xFFF9E0E7, 0xFF512638, 0xFF8A6AAE, 0xFFEDE3F7, 0xFF39294A, 0xFFD1DED5, 0xFFB44E58, 0xFFFFE1E4, 0xFF39836C];
			case '樱花奶油':
				// 奶白底 + 樱花粉主色 + 薰衣草紫辅色
				c = [0xFFFFF8F7, 0xFFFFF0F1, 0xFFF6E7EF, 0xFFB65373, 0xFFFFFFFF, 0xFFF8DCE6, 0xFF4C2032, 0xFF392B33, 0xFF6D5963, 0xFF907B86, 0xFF795B9F, 0xFFEADCF8, 0xFF352347, 0xFF4B917C, 0xFFDDF1E9, 0xFF1D3D33, 0xFFE3CFD8, 0xFFB44E58, 0xFFFFE1E4, 0xFF39836C];
			case '雾蓝奶油':
				// 雾蓝奶油底 + 天青主色 + 薰衣草/薄荷点缀
				c = [0xFFF7FAFF, 0xFFEEF4FC, 0xFFE4EDF8, 0xFF4C78A8, 0xFFFFFFFF, 0xFFDCEBFA, 0xFF203A56, 0xFF293541, 0xFF586675, 0xFF758596, 0xFFB65F7B, 0xFFF8E0E7, 0xFF4A2633, 0xFF448675, 0xFFD9F0E7, 0xFF1A3B32, 0xFFD0DDEB, 0xFFB44E58, 0xFFFFE1E4, 0xFF39836C];
			case '蜜杏奶油':
				// 杏仁奶底 + 蜜杏主色 + 樱粉/薄荷点缀
				c = [0xFFFFFAF4, 0xFFFFF2E8, 0xFFF7E9DB, 0xFFAA6837, 0xFFFFFFFF, 0xFFF6E0CB, 0xFF482B19, 0xFF362F2A, 0xFF685C52, 0xFF897A6E, 0xFFB65373, 0xFFF8DCE6, 0xFF4C2032, 0xFF397C68, 0xFFD7EEE4, 0xFF183D32, 0xFFE6D7C7, 0xFFB44E58, 0xFFFFE1E4, 0xFF39836C];
			case _: // 默认主题
				// 奶油粉 × 薰衣草紫 × 薄荷绿(默认)
				c = [0xFFFFF9F4, 0xFFFFF3F1, 0xFFF4EAF5, 0xFF795B9F, 0xFFFFFFFF, 0xFFEADCF8, 0xFF352347, 0xFF332B38, 0xFF665C6C, 0xFF887C8F, 0xFFC76E8A, 0xFFF9DFE7, 0xFF512536, 0xFF4B917C, 0xFFDDF1E9, 0xFF1D3D33, 0xFFD9CEDD, 0xFFB44E58, 0xFFFFE1E4, 0xFF39836C];
				name = '猫耳奶油紫';
		}
		surface = c[0];
		surfaceContainer = c[1];
		surfaceContainerHigh = c[2];
		primary = c[3];
		onPrimary = c[4];
		primaryContainer = c[5];
		onPrimaryContainer = c[6];
		onSurface = c[7];
		onSurfaceVariant = c[8];
		outline = c[9];
		secondary = c[10];
		secondaryContainer = c[11];
		onSecondaryContainer = c[12];
		tertiary = c[13];
		tertiaryContainer = c[14];
		onTertiaryContainer = c[15];
		outlineVariant = c[16];
		error = c[17];
		errorContainer = c[18];
		success = c[19];
		surfaceBright = 0xFFFFFFFF;
		surfaceDim = MD3Theme.surfaceContainerHigh;
		currentName = name;
	}
}
