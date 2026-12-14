package debug;

/**
	FPS 统计纯函数: 输入帧间隔(ms)数组, 输出 1%低帧率 / 平均帧时间。
	与渲染无关, 可用 --interp 做本地回归测试。
**/
class FpsStats
{
	/**
		1% 低帧率: 最差 1% 帧间隔的平均值换算成帧率。
		只挑选最差 k 个(k = max(1, floor(n/100)), 窗口 ≤512 时 k ≤ 5),
		不做整表排序, 每次调用是 O(k*n), 不会在刷新时产生帧时间尖峰。
		deltas 会被局部重排(调用方传临时缓冲)。
	**/
	public static function lowFps(deltas:Array<Float>, n:Int):Int
	{
		if (n <= 0) return 0;
		var worstCount:Int = Std.int(Math.max(1, Math.floor(n / 100)));
		var sum:Float = 0;
		for (k in 0...worstCount)
		{
			var maxIdx:Int = k;
			for (j in k + 1...n) if (deltas[j] > deltas[maxIdx]) maxIdx = j;
			if (maxIdx != k)
			{
				var tmp:Float = deltas[k];
				deltas[k] = deltas[maxIdx];
				deltas[maxIdx] = tmp;
			}
			sum += deltas[k];
		}
		var avgMs:Float = sum / worstCount;
		return avgMs <= 0 ? 0 : Math.ceil(1000 / avgMs);
	}

	/** 窗口内平均帧时间(ms); 保留 1 位小数的格式化交给 round1 */
	public static function avgMs(deltas:Array<Float>, n:Int):Float
	{
		if (n <= 0) return 0;
		var sum:Float = 0;
		for (i in 0...n) sum += deltas[i];
		return sum / n;
	}

	public static function round1(v:Float):Float
	{
		return Math.round(v * 10) / 10;
	}
}
