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
@:access(flixel.group.FlxGroup)
class NoteGroup extends FlxTypedGroup<Note>
{
	/** 跨帧复用的轨道桶, 下标 = noteData(0-3)。 */
	var _laneBuckets:Array<Array<Note>> = [];

	/** 本帧每个桶里的 Note 数量; 绘制后清零, 桶本身保留。 */
	var _laneCounts:Array<Int> = [];

	/** 按轨道维护的存活成员(紧凑数组, swap-remove O(1)); key = note.noteData。 */
	public var laneNotes:Map<Int, Array<Note>> = new Map<Int, Array<Note>>();

	public function new(?maxSize:Int = 0)
	{
		super(maxSize);
	}

	inline function laneArray(lane:Int, create:Bool = true):Array<Note>
	{
		var arr:Array<Note> = laneNotes.get(lane);
		if (arr == null && create)
		{
			arr = [];
			laneNotes.set(lane, arr);
		}
		return arr;
	}

	inline function laneIndexOf(arr:Array<Note>, note:Note):Int
	{
		var idx:Int = note.activeIdx;
		if (idx >= 0 && idx < arr.length && arr[idx] == note) return idx;
		idx = arr.indexOf(note);
		return idx;
	}

	function laneAdd(note:Note):Void
	{
		if (note == null) return;
		var arr:Array<Note> = laneArray(note.noteData);
		if (laneIndexOf(arr, note) >= 0) return;
		note.activeIdx = arr.length;
		arr.push(note);
	}

	function laneRemove(note:Note):Void
	{
		if (note == null) return;
		var arr:Array<Note> = laneArray(note.noteData, false);
		if (arr == null) return;
		var idx:Int = laneIndexOf(arr, note);
		if (idx < 0) { note.activeIdx = -1; return; }
		var lastIdx:Int = arr.length - 1;
		var last:Note = arr[lastIdx];
		arr.pop();
		if (idx != lastIdx)
		{
			arr[idx] = last;
			if (last != null) last.activeIdx = idx;
		}
		note.activeIdx = -1;
	}

	override public function add(basic:Note):Note
	{
		if (basic == null) return super.add(basic);
		var foundIdx:Int = members.indexOf(basic);
		if (foundIdx >= 0)
		{
			basic.memberIndex = foundIdx;
			return basic;
		}
		var index:Int = getFirstNull();
		if (index != -1)
		{
			members[index] = basic;
			if (index >= length) length = index + 1;
			basic.memberIndex = index;
			laneAdd(basic);
			if (_memberAdded != null) _memberAdded.dispatch(basic);
			return basic;
		}
		if (maxSize > 0 && length >= maxSize) return basic;
		basic.memberIndex = members.length;
		members.push(basic);
		length++;
		laneAdd(basic);
		if (_memberAdded != null) _memberAdded.dispatch(basic);
		return basic;
	}

	override public function insert(position:Int, object:Note):Note
	{
		var ret:Note = super.insert(position, object);
		if (object != null)
		{
			laneAdd(object);
			var m:Array<Note> = members;
			for (i in 0...m.length)
				if (m[i] != null) m[i].memberIndex = i;
		}
		return ret;
	}

	override public function replace(oldObject:Note, newObject:Note):Note
	{
		laneRemove(oldObject);
		var ret:Note = super.replace(oldObject, newObject);
		if (ret != null && newObject != null)
		{
			laneAdd(newObject);
			newObject.memberIndex = oldObject.memberIndex;
		}
		return ret;
	}

	override public function remove(basic:Note, splice:Bool = false):Note
	{
		if (basic == null) return null;
		laneRemove(basic);
		var index:Int = basic.memberIndex;
		if (index < 0 || index >= length || members[index] != basic)
			index = members.indexOf(basic);
		if (index < 0) return null;
		if (splice)
		{
			members.splice(index, 1);
			length--;
			var m:Array<Note> = members;
			for (i in index...m.length)
				if (m[i] != null) m[i].memberIndex = i;
		}
		else
		{
			members[index] = null;
		}
		basic.memberIndex = -1;
		if (_memberRemoved != null) _memberRemoved.dispatch(basic);
		return basic;
	}

	override public function clear():Void
	{
		for (n in members)
			if (n != null) n.activeIdx = -1;
		for (arr in laneNotes) arr.resize(0);
		super.clear();
	}

	/**
	 * O(1) 追加: 核心物化路径里每个 Note 都是新从对象池取的, 不可能重复;
	 * 标准 FlxGroup.add 的 members.indexOf 去重扫描 + getFirstNull O(n) 扫描在数千存活音符时是主要 CPU 开销。
	 * 直接 push 并维护 length/memberIndex, 与 FlxGroup.update/draw 的语义一致。
	 */
	@:privateAccess
	public function addFast(note:Note):Void
	{
		if (note == null) return;
		laneAdd(note);
		members.push(note);
		length = members.length;
		note.memberIndex = length - 1;
	}

	/**
	 * O(1) swap-remove: 用尾部元素填补当前槽位后 pop, 不再 indexOf + splice。
	 * 音符绘制顺序每帧都会由 PlayState 的 fasterNoteSort 重排, 所以尾部换位不影响观感;
	 * 被换位的 Note.memberIndex 同步修正, 脚本下标走 noteIndexFast 缓存。
	 */
	@:privateAccess
	public function removeFast(note:Note):Bool
	{
		if (note == null) return false;
		var idx:Int = note.memberIndex;
		if (idx < 0 || idx >= length || members[idx] != note)
		{
			idx = members.indexOf(note);
			if (idx < 0) return false;
		}

		laneRemove(note);
		var lastIdx:Int = length - 1;
		var last:Note = members[lastIdx];
		note.memberIndex = -1;
		members.pop();
		length = lastIdx;
		if (idx != lastIdx)
		{
			members[idx] = last;
			if (last != null) last.memberIndex = idx;
		}
		return true;
	}

	/** 排序后重建 memberIndex 缓存(一次 O(n) 扫描)。 */
	public function rebuildMemberIndexes():Void
	{
		var m:Array<Note> = members;
		var len:Int = length;
		for (i in 0...len)
		{
			var n:Note = m[i];
			if (n != null) n.memberIndex = i;
		}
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
