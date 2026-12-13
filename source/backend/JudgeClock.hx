package backend;
/*
 * 移植/改写自 Seiun Engine (https://github.com/mohong2/FNF-SeiunEngine) 的 JudgeClock,
 * Apache License 2.0. 修改: 注释与接入方式为 YukiEngine 调整, 算法语义保持一致。
*/

/**
	判定钟(移植自 SeiunEngine 的 JudgeClock 思路):
	把「按键/触屏事件自己的时间戳」换算成歌曲时间。

	普通判定读 Conductor.songPosition(这一帧的时间), 按键却发生在帧之前(最多一个逻辑步),
	同一次物理按键的判定值会随帧率抖动。异步判定用事件时间戳(与 System.getTimer 同钟)
	把"按下那一刻"还原出来。

	换算不直接拿音频钟做锚点: FlxSound.time 按混音周期量化, 残差可达 ~17ms, 直接当锚点会
	把锯齿搬进判定。这里用一阶锁相环:
	  - 每帧采一次 (nowTick, 音频位置), 算预测残差;
	  - 残差按比例并回锚点, 单次修正上限 MAX_CORRECTION_MS, 公布的钟不跳变;
	  - 残差超过 HARD_RELINK_MS(seek/变速/暂停恢复/重开)时直接重锚。
	稳态下锚点收敛到音频钟读数均值, 只去掉"事件到逻辑步"的 0~16.7ms。

	用法:
	  - 每帧歌曲时钟对齐后 judgeClock.sample(System.getTimer(), FlxG.sound.music.time, playbackRate);
	  - 按键到来时 judgeClock.songAt(事件时刻毫秒)。
**/
class JudgeClock
{
	/** 残差超过这么多毫秒就认为位置被挪动过, 直接重锚 */
	public static inline var HARD_RELINK_MS:Float = 100;
	/** 每次采样的修正上限(ms) */
	public static inline var MAX_CORRECTION_MS:Float = 0.5;
	/** 残差并回锚点的比例 */
	public static inline var RESIDUAL_GAIN:Float = 0.05;
	/** 两次采样间隔超过这么多毫秒视为停顿(暂停/卡顿/后台), 重锚 */
	public static inline var MAX_SAMPLE_GAP_MS:Float = 250;

	var _linked:Bool = false;
	var _anchorTick:Float = 0;
	var _anchorSong:Float = 0;
	var _rate:Float = 1;

	/** 重锚次数(诊断) */
	public var relinks:Int = 0;
	/** 最近一次采样残差(ms, 诊断) */
	public var lastResidual:Float = 0;
	/** 残差绝对值峰值(ms, 诊断) */
	public var maxAbsResidual:Float = 0;
	/** 采样次数(诊断) */
	public var samples:Int = 0;

	public function new() {}

	public inline function linked():Bool return _linked;
	public inline function rate():Float return _rate;

	/** 丢掉锚点: 之后第一帧会重新锚定 */
	public function reset():Void
	{
		_linked = false;
	}

	/**
		nowTick 与事件时间戳必须同域(System.getTimer 毫秒);
		audioPos 是当前音乐播放位置(FlxG.sound.music.time)。
	**/
	public function sample(nowTick:Float, audioPos:Float, rate:Float):Void
	{
		var gap:Float = nowTick - _anchorTick;
		if (!_linked || gap < 0 || gap > MAX_SAMPLE_GAP_MS || rate != _rate)
		{
			link(nowTick, audioPos, rate);
			return;
		}

		var predicted:Float = songAt(nowTick);
		var residual:Float = audioPos - predicted;
		lastResidual = residual;

		var magnitude:Float = residual < 0 ? -residual : residual;
		if (magnitude > maxAbsResidual) maxAbsResidual = magnitude;

		if (magnitude > HARD_RELINK_MS)
		{
			link(nowTick, audioPos, rate);
			return;
		}

		var correction:Float = residual * RESIDUAL_GAIN;
		if (correction > MAX_CORRECTION_MS) correction = MAX_CORRECTION_MS;
		else if (correction < -MAX_CORRECTION_MS) correction = -MAX_CORRECTION_MS;

		_anchorSong = predicted + correction;
		_anchorTick = nowTick;
		samples++;
	}

	/** 事件时间戳(System.getTimer 毫秒域) → 歌曲时间 */
	public inline function songAt(tick:Float):Float
	{
		return _anchorSong + (tick - _anchorTick) * _rate;
	}

	inline function link(nowTick:Float, audioPos:Float, rate:Float):Void
	{
		_linked = true;
		_anchorTick = nowTick;
		_anchorSong = audioPos;
		_rate = rate;
		relinks++;
	}
}
