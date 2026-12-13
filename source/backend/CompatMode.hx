package backend;

/**
	兼容模式查询(单一真源): 设置 → 其他 → 兼容模式
	- '1.0.4' : 按 Psych 1.0.4 的资源/文件名语义解析
	- '0.7.3' : 原生 0.7.3 语义
	- '自动'  : 基础语义保持 0.7.3, 脚本层按指纹自动补 1.0.4 函数(见 psychlua.Compat104)
**/
class CompatMode
{
	public static inline var AUTO:String = '自动';
	public static inline var OLD:String = '0.7.3';
	public static inline var NEW:String = '1.0.4';

	public static function current():String
	{
		if (ClientPrefs.data == null)
			return AUTO;
		var m:String = ClientPrefs.data.compatMode;
		return (m == null || m.length == 0) ? AUTO : m;
	}

	public static function is104():Bool
	{
		return current() == NEW;
	}
}
