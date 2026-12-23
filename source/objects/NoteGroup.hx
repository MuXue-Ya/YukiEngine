package objects;

import flixel.FlxCamera;
import flixel.group.FlxGroup.FlxTypedGroup;

/**
 * 按轨道分桶绘制的 Note 组(移植自 SeiunEngine NoteGroup):
 * Flixel 的合批只复用"当前批次"(比较 graphic/shader/blend/antialiasing),
 * Note 的生成顺序是轨道交错的, 逐条绘制会让批次每条都断开;
 * 按轨道重排后同轨连续绘制可复用批次。不同轨的 Note 不会互相重叠, 顺序变化看不出来。
 * 桶数组跨帧复用, 稳定后每帧零分配。
 */
@:access(flixel.FlxCamera)
class NoteGroup extends FlxTypedGroup<Note>
{
	/** 跨帧复用的轨道桶, 下标 = noteData(0-3)。 */
	var _laneBuckets:Array<Array<Note>> = [];

	/** 本帧每个桶里的 Note 数量; 绘制后清零, 桶本身保留。 */
	var _laneCounts:Array<Int> = [];

	public function new(?maxSize:Int = 0)
	{
		super(maxSize);
	}

	override public function draw():Void
	{
		var oldDefaultCameras:Array<FlxCamera> = FlxCamera._defaultCameras;
		if (cameras != null)
			FlxCamera._defaultCameras = cameras;

		// 单遍扫描: 按轨道分桶(桶内保持成员顺序)
		var i:Int = 0;
		while (i < length)
		{
			var note:Note = members[i++];
			if (note == null || !note.exists || !note.visible)
				continue;

			var lane:Int = note.noteData;
			if (lane < 0) lane = 0;
			while (_laneBuckets.length <= lane)
			{
				_laneBuckets.push([]);
				_laneCounts.push(0);
			}

			var bucket:Array<Note> = _laneBuckets[lane];
			var count:Int = _laneCounts[lane];
			if (count < bucket.length)
				bucket[count] = note;
			else
				bucket.push(note);
			_laneCounts[lane] = count + 1;
		}

		var laneCount:Int = _laneCounts.length;
		for (lane in 0...laneCount)
		{
			var count:Int = _laneCounts[lane];
			if (count < 1)
				continue;

			var bucket:Array<Note> = _laneBuckets[lane];
			for (j in 0...count)
				bucket[j].draw();
			_laneCounts[lane] = 0;
		}

		FlxCamera._defaultCameras = oldDefaultCameras;
	}
}
