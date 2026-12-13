package backend;

import backend.Song;
import backend.Section;
import objects.Note;

typedef BPMChangeEvent =
{
	var stepTime:Int;
	var songTime:Float;
	var bpm:Float;
	@:optional var stepCrochet:Float;
}

class Conductor
{
	public static var bpm(default, set):Float = 100;
	public static var crochet:Float = ((60 / bpm) * 1000); // beats in milliseconds
	public static var stepCrochet:Float = crochet / 4; // steps in milliseconds
	public static var songPosition:Float = 0;
	public static var offset:Float = 0;

	//public static var safeFrames:Int = 10;
	public static var safeZoneOffset:Float = 0; // is calculated in create(), is safeFrames in milliseconds

	public static var bpmChangeMap:Array<BPMChangeEvent> = [];

	public static function judgeNote(arr:Array<Rating>, diff:Float=0):Rating // die
	{
		var data:Array<Rating> = arr;
		for(i in 0...data.length-1) //skips last window (Shit)
			if (diff <= data[i].hitWindow)
				return data[i];

		return data[data.length - 1];
	}

	public static function getCrotchetAtTime(time:Float){
		var lastChange = getBPMFromSeconds(time);
		return lastChange.stepCrochet*4;
	}

	// B6: 复用兜底对象 —— 旧写法每次调用都 new 一个匿名结构(每帧调用, 纯 GC 压力)。
	// 约定: 返回值按只读使用(引擎内全部调用点均为只读)。
	static var _defaultChange:BPMChangeEvent = { stepTime: 0, songTime: 0, bpm: 100, stepCrochet: 0 };

	// P1: 单调查找缓存 —— 打歌时 songPosition 单调递增, 每帧的 getBPMFromSeconds不必重新线性扫全表。
	// 命中条件: 查询时间仍落在 [缓存段.songTime, 下一段.songTime) 内; seek/回退(时间小于缓存段起点)时重建。
	static var _bpmCacheIdx:Int = -1;

	public static function getBPMFromSeconds(time:Float){
		var map:Array<BPMChangeEvent> = Conductor.bpmChangeMap;

		// 快路径: 缓存仍然有效(时间在当前 BPM 段内)
		if (_bpmCacheIdx >= 0 && _bpmCacheIdx < map.length)
		{
			var seg:BPMChangeEvent = map[_bpmCacheIdx];
			var next:Float = (_bpmCacheIdx + 1 < map.length) ? map[_bpmCacheIdx + 1].songTime : Math.POSITIVE_INFINITY;
			if (time >= seg.songTime && time < next) return seg;
		}

		var lastChange:BPMChangeEvent = null;
		var lastIdx:Int = -1;
		for (i in 0...map.length)
		{
			if (time >= map[i].songTime)
			{
				lastChange = map[i];
				lastIdx = i;
			}
		}
		if (lastChange != null)
		{
			_bpmCacheIdx = lastIdx;	// 记录段索引供下帧快路径
			return lastChange;
		}

		_bpmCacheIdx = -1;
		_defaultChange.stepTime = 0;
		_defaultChange.songTime = 0;
		_defaultChange.bpm = bpm;
		_defaultChange.stepCrochet = stepCrochet;
		return _defaultChange;
	}

	public static function getBPMFromStep(step:Float){
		var map:Array<BPMChangeEvent> = Conductor.bpmChangeMap;
		var lastChange:BPMChangeEvent = null;
		for (i in 0...map.length)
		{
			if (map[i].stepTime<=step)
				lastChange = map[i];
		}
		if (lastChange != null) return lastChange;

		_defaultChange.stepTime = 0;
		_defaultChange.songTime = 0;
		_defaultChange.bpm = bpm;
		_defaultChange.stepCrochet = stepCrochet;
		return _defaultChange;
	}

	public static function beatToSeconds(beat:Float): Float{
		var step = beat * 4;
		var lastChange = getBPMFromStep(step);
		return lastChange.songTime + ((step - lastChange.stepTime) / (lastChange.bpm / 60)/4) * 1000; // TODO: make less shit and take BPM into account PROPERLY
	}

	public static function getStep(time:Float){
		var lastChange = getBPMFromSeconds(time);
		return lastChange.stepTime + (time - lastChange.songTime) / lastChange.stepCrochet;
	}

	public static function getStepRounded(time:Float){
		var lastChange = getBPMFromSeconds(time);
		return lastChange.stepTime + Math.floor(time - lastChange.songTime) / lastChange.stepCrochet;
	}

	public static function getBeat(time:Float){
		return getStep(time)/4;
	}

	public static function getBeatRounded(time:Float):Int{
		return Math.floor(getStepRounded(time)/4);
	}

	public static function mapBPMChanges(song:SwagSong)
	{
		bpmChangeMap = [];
		_bpmCacheIdx = -1;	// P1: 新谱面的 BPM 表, 旧缓存作废

		var curBPM:Float = song.bpm;
		var totalSteps:Int = 0;
		var totalPos:Float = 0;
		for (i in 0...song.notes.length)
		{
			if(song.notes[i].changeBPM && song.notes[i].bpm != curBPM)
			{
				curBPM = song.notes[i].bpm;
				var event:BPMChangeEvent = {
					stepTime: totalSteps,
					songTime: totalPos,
					bpm: curBPM,
					stepCrochet: calculateCrochet(curBPM)/4
				};
				bpmChangeMap.push(event);
			}

			var deltaSteps:Int = Math.round(getSectionBeats(song, i) * 4);
			totalSteps += deltaSteps;
			totalPos += ((60 / curBPM) * 1000 / 4) * deltaSteps;
		}
		trace("new BPM map BUDDY " + bpmChangeMap);
	}

	static function getSectionBeats(song:SwagSong, section:Int)
	{
		var val:Null<Float> = null;
		if(song.notes[section] != null) val = song.notes[section].sectionBeats;
		return val != null ? val : 4;
	}

	inline public static function calculateCrochet(bpm:Float){
		return (60/bpm)*1000;
	}

	public static function set_bpm(newBPM:Float):Float {
		bpm = newBPM;
		crochet = calculateCrochet(bpm);
		stepCrochet = crochet / 4;

		return bpm = newBPM;
	}
}