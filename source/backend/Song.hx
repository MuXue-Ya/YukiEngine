package backend;

import haxe.Json;
import lime.utils.Assets;

import backend.Section;

typedef SwagSong =
{
	var song:String;
	var notes:Array<SwagSection>;
	var events:Array<Dynamic>;
	var bpm:Float;
	var needsVoices:Bool;
	var speed:Float;

	var player1:String;
	var player2:String;
	var gfVersion:String;
	var stage:String;

	@:optional var format:String;	// 'psych_v1' 等: Psych 1.0.x 谱面标记
	@:optional var offset:Float;	// Psych 1.0.x 谱面偏移(毫秒)

	@:optional var gameOverChar:String;
	@:optional var gameOverSound:String;
	@:optional var gameOverLoop:String;
	@:optional var gameOverEnd:String;
	
	@:optional var disableNoteRGB:Bool;

	@:optional var arrowSkin:String;
	@:optional var splashSkin:String;
}

class Song
{
	public var song:String;
	public var notes:Array<SwagSection>;
	public var events:Array<Dynamic>;
	public var bpm:Float;
	public var needsVoices:Bool = true;
	public var arrowSkin:String;
	public var splashSkin:String;
	public var gameOverChar:String;
	public var gameOverSound:String;
	public var gameOverLoop:String;
	public var gameOverEnd:String;
	public var disableNoteRGB:Bool = false;
	public var speed:Float = 1;
	public var stage:String;
	public var player1:String = 'bf';
	public var player2:String = 'dad';
	public var gfVersion:String = 'gf';

	/**
		The format string originally written in the chart file ('psych_v1' = written by 1.0.4; older charts have 'unknown'/null).

		convertPsychV1() deletes format once it has converted, after which "a native 1.0.4 chart" and
		"an old chart this engine upgraded" become indistinguishable. Engine detection wants the former, so keep a copy before it is deleted.
	**/
	public static var originalChartFormat:String = null;

	private static function onLoadJson(songJson:Dynamic) // Convert old charts to newest format
	{
		if (songJson == null) return;

		// 事件文件(events.json)里没有 notes, 不能走下面的谱面字段修补
		var hasNotes:Bool = Reflect.hasField(songJson, 'notes');

		if(hasNotes && songJson.gfVersion == null)
		{
			songJson.gfVersion = songJson.player3;
			if (Reflect.hasField(songJson, 'player3')) songJson.player3 = null;
		}

		if(hasNotes && songJson.events == null)
		{
			songJson.events = [];
			for (secNum in 0...songJson.notes.length)
			{
				var sec:SwagSection = songJson.notes[secNum];

				var i:Int = 0;
				var notes:Array<Dynamic> = sec.sectionNotes;
				var len:Int = notes.length;
				while(i < len)
				{
					var note:Array<Dynamic> = notes[i];
					if(note[1] < 0)
					{
						songJson.events.push([note[0], [[note[2], note[3], note[4]]]]);
						notes.remove(note);
						len = notes.length;
					}
					else i++;
				}
			}
		}

		convertPsychV1(songJson);
	}

	/**
		兼容 Psych Engine 1.0.x 保存的谱面(psych_v1):
		1.0.x 存盘时音符已经归一化成"0-3=玩家 / 4-7=对手"(与分区无关),
		而 0.7.3 系按"相对当前分区"读取, 这里逆变换回去, 否则对手小节左右会反。
		顺便: sectionBeats 缺省补 4; 谱面自带 offset 时把音符/事件时间前移(等价 1.0.x 的 Conductor.offset)。
		转换完删掉 format/offset 标记, 避免本引擎编辑器再存盘后二次转换。
	**/
	static function convertPsychV1(songJson:Dynamic):Void
	{
		var sections:Array<Dynamic> = songJson.notes;
		if (sections == null) return;

		var fmt:Dynamic = songJson.format;
		var isPsychV1:Bool = (fmt != null && Std.isOfType(fmt, String) && (fmt:String).startsWith('psych_v1'));
		// The raw value before normalisation: backend.CompatDetect uses it to tell "this chart was written by 1.0.4".
		originalChartFormat = (fmt == null) ? null : Std.string(fmt);
		var offset:Float = 0;
		if (isPsychV1 && songJson.offset != null) offset = songJson.offset;

		for (sec in sections)
		{
			if (sec == null) continue;
			if (sec.sectionBeats == null || Math.isNaN(sec.sectionBeats))
				sec.sectionBeats = 4;
			if (!isPsychV1) continue;

			var mustHit:Bool = (sec.mustHitSection == true);
			var notes:Array<Dynamic> = sec.sectionNotes;
			if (notes == null) continue;
			for (note in notes)
			{
				if (note == null) continue;
				var rawData:Int = Std.int(note[1]);
				if (rawData < 0) continue;	// 老格式夹带的事件音符, 不动
				var isPlayer:Bool = rawData < 4;
				note[1] = (rawData % 4) + ((isPlayer == mustHit) ? 0 : 4);
				if (offset != 0) note[0] = note[0] - offset;
			}
		}

		var events:Array<Dynamic> = songJson.events;
		if (isPsychV1 && offset != 0 && events != null)
		{
			for (event in events)
				if (event != null) event[0] = event[0] - offset;
		}

		// 已经转成本引擎的原生写法, 去掉 1.0.x 标记, 防止编辑器存盘后再次逆变换
		if (isPsychV1)
		{
			Reflect.deleteField(songJson, 'format');
			Reflect.deleteField(songJson, 'offset');
		}
	}

	public function new(song, notes, bpm)
	{
		this.song = song;
		this.notes = notes;
		this.bpm = bpm;
	}

	public static function loadFromJson(jsonInput:String, ?folder:String):SwagSong
	{
		var rawJson = null;
		
		var formattedFolder:String = Paths.formatToSongPath(folder);
		var formattedSong:String = Paths.formatToSongPath(jsonInput);
		#if MODS_ALLOWED
		var moddyFile:String = Paths.modsJson(formattedFolder + '/' + formattedSong);
		if(FileSystem.exists(moddyFile)) {
			rawJson = File.getContent(moddyFile).trim();
		}
		#end

		if(rawJson == null) {
			var path:String = Paths.json(formattedFolder + '/' + formattedSong);

			#if MODS_ALLOWED
			if(FileSystem.exists(path))
				rawJson = File.getContent(path).trim();
			else
			#end
				rawJson = Assets.getText(Paths.json(formattedFolder + '/' + formattedSong)).trim();
		}

		rawJson = Paths.stripBOM(rawJson);

		while (!rawJson.endsWith("}"))
		{
			rawJson = rawJson.substr(0, rawJson.length - 1);
			// LOL GOING THROUGH THE BULLSHIT TO CLEAN IDK WHATS STRANGE
		}

		// FIX THE CASTING ON WINDOWS/NATIVE
		// Windows???
		// trace(songData);

		// trace('LOADED FROM JSON: ' + songData.notes);
		/* 
			for (i in 0...songData.notes.length)
			{
				trace('LOADED FROM JSON: ' + songData.notes[i].sectionNotes);
				// songData.notes[i].sectionNotes = songData.notes[i].sectionNotes
			}

				daNotes = songData.notes;
				daSong = songData.song;
				daBpm = songData.bpm; */

		var songJson:Dynamic = parseJSONshit(rawJson);
		if(jsonInput != 'events') StageData.loadDirectory(songJson);
		onLoadJson(songJson);
		backend.DebugLog.add('chart', 'loaded ' + jsonInput + ' (folder=' + folder + ')');
		return songJson;
	}

	public static function parseJSONshit(rawJson:String):SwagSong
	{
		var parsed:Dynamic = Json.parse(rawJson);
		// Psych 0.7.x 谱面在 {"song": {...}} 外壳里; Psych 1.0.x 编辑器直接把 SONG 对象存到顶层.
		// 只有 song 字段是对象时才拆外壳 —— 是字符串时它只是歌名, 拆了就会把歌名当谱面
		// (hxcpp 上表现为 Invalid field:gfVersion).
		if (parsed != null && Reflect.hasField(parsed, 'song') && !Std.isOfType(Reflect.field(parsed, 'song'), String))
			parsed = Reflect.field(parsed, 'song');
		return cast parsed;
	}
}
