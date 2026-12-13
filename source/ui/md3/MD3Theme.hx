package ui.md3;

/**
	MD3 界面主题: 内置多套配色, 运行时通过 apply(name) 切换
	设置 → 主题 里切换, 选择保存在 ClientPrefs.data.uiTheme
**/
class MD3Theme
{
	/** 当前主题名(随 apply 更新) */
	public static var currentName:String = '猫耳娘紫';

	// ---- 当前生效配色(默认=猫耳娘紫) ----
	public static var surface:Int = 0xFF141218;
	public static var surfaceContainer:Int = 0xFF211F26;
	public static var surfaceContainerHigh:Int = 0xFF2B2930;
	public static var primary:Int = 0xFFCBA7F6;
	public static var onPrimary:Int = 0xFF3A1D6E;
	public static var primaryContainer:Int = 0xFF4A378F;
	public static var onPrimaryContainer:Int = 0xFFEADDFF;
	public static var onSurface:Int = 0xFFE6E0E9;
	public static var onSurfaceVariant:Int = 0xFFCAC4D0;
	public static var outline:Int = 0xFF938F99;

	/** 全部主题名, 顺序即设置里的轮换顺序 */
	public static var themeNames:Array<String> = ['猫耳娘紫', '墨玉绿', '樱粉', '深海蓝', '琥珀橙'];

	/** 按名字应用主题; 未知名字回落到默认 */
	public static function apply(name:String):Void
	{
		var c:Array<Int>;
		switch (name)
		{
			case '墨玉绿':
				// 深松绿底 + 薄荷青强调
				c = [0xFF10141A, 0xFF1A201F, 0xFF232B29, 0xFF7FD8BE, 0xFF0E3B2E, 0xFF27584A, 0xFFB8F1DE, 0xFFE1E6E3, 0xFFB4CCC3, 0xFF8A9E96];
			case '樱粉':
				// 暖灰底 + 樱粉强调
				c = [0xFF1A1416, 0xFF261E21, 0xFF322830, 0xFFFFB1C8, 0xFF5C1130, 0xFF8E495F, 0xFFFFD9E2, 0xFFEADFE1, 0xFFD2C2C6, 0xFF988C90];
			case '深海蓝':
				// 藏青底 + 天青强调
				c = [0xFF10151C, 0xFF191F27, 0xFF222A34, 0xFF9ACBFF, 0xFF0E3054, 0xFF1F4A73, 0xFFD0E4FF, 0xFFE0E4EA, 0xFFBFC8D4, 0xFF8C949E];
			case '琥珀橙':
				// 暖褐底 + 琥珀强调
				c = [0xFF191410, 0xFF261F19, 0xFF332A21, 0xFFFFBE79, 0xFF4A2800, 0xFF7A5326, 0xFFFFDCC0, 0xFFEAE1DA, 0xFFD3C4B6, 0xFF9A8D80];
			case _: // '猫耳娘紫' 及未知值
				// 紫灰深色系(默认)
				c = [0xFF141218, 0xFF211F26, 0xFF2B2930, 0xFFCBA7F6, 0xFF3A1D6E, 0xFF4A378F, 0xFFEADDFF, 0xFFE6E0E9, 0xFFCAC4D0, 0xFF938F99];
				name = '猫耳娘紫';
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
		currentName = name;
	}
}
