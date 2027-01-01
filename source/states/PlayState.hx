package states;

import backend.JudgeClock;
import backend.Highscore;
import backend.StageData;
import backend.WeekData;
import backend.Song;
import backend.Section;
import backend.Rating;

import flixel.FlxBasic;
import flixel.FlxObject;
import flixel.FlxSubState;
import flixel.addons.transition.FlxTransitionableState;
import flixel.util.FlxSort;
import flixel.util.FlxStringUtil;
import flixel.util.FlxSave;
import flixel.input.keyboard.FlxKey;
import flixel.animation.FlxAnimationController;
import lime.utils.Assets;
import lime.system.System;
import openfl.utils.Assets as OpenFlAssets;
import openfl.events.KeyboardEvent;
import haxe.Json;

import cutscenes.CutsceneHandler;
import cutscenes.DialogueBoxPsych;

import states.StoryMenuState;
import states.FreeplayState;
import states.editors.ChartingState;
import states.editors.CharacterEditorState;

import substates.PauseSubState;
import substates.GameOverSubstate;

#if !flash
import flixel.addons.display.FlxRuntimeShader;
import openfl.filters.ShaderFilter;
#end

#if VIDEOS_ALLOWED
#if (hxCodec >= "3.0.0") import hxcodec.flixel.FlxVideo as VideoHandler;
#elseif (hxCodec >= "2.6.1") import hxcodec.VideoHandler as VideoHandler;
#elseif (hxCodec == "2.6.0") import VideoHandler;
#else import vlc.MP4Handler as VideoHandler; #end
#end

import objects.Note.EventNote;
import objects.*;
import states.stages.objects.*;
#if LUA_ALLOWED
import psychlua.*;
#else
import psychlua.LuaUtils;
import psychlua.HScript;
#end

#if SScript
import tea.SScript;
#end

/**
 * This is where all the Gameplay stuff happens and is managed
 *
 * here's some useful tips if you are making a mod in source:
 *
 * If you want to add your stage to the game, copy states/stages/Template.hx,
 * and put your stage code there, then, on PlayState, search for
 * "switch (curStage)", and add your stage to that list.
 *
 * If you want to code Events, you can either code it on a Stage file or on PlayState, if you're doing the latter, search for:
 *
 * "function eventPushed" - Only called *one time* when the game loads, use it for precaching events that use the same assets, no matter the values
 * "function eventPushedUnique" - Called one time per event, use it for precaching events that uses different assets based on its values
 * "function eventEarlyTrigger" - Used for making your event start a few MILLISECONDS earlier
 * "function triggerEvent" - Called when the song hits your event's timestamp, this is probably what you were looking for
**/
class PlayState extends MusicBeatState
{
	public static var STRUM_X = 42;
	public static var STRUM_X_MIDDLESCROLL = -278;

	public static var ratingStuff:Array<Dynamic> = [
		['You Suck!', 0.2], //From 0% to 19%
		['Shit', 0.4], //From 20% to 39%
		['Bad', 0.5], //From 40% to 49%
		['Bruh', 0.6], //From 50% to 59%
		['Meh', 0.69], //From 60% to 68%
		['Nice', 0.7], //69%
		['Good', 0.8], //From 70% to 79%
		['Great', 0.9], //From 80% to 89%
		['Sick!', 1], //From 90% to 99%
		['Perfect!!', 1] //The value on this one isn't used actually, since Perfect is always "1"
	];

	//event variables
	private var isCameraOnForcedPos:Bool = false;

	public var boyfriendMap:Map<String, Character> = new Map<String, Character>();
	public var dadMap:Map<String, Character> = new Map<String, Character>();
	public var gfMap:Map<String, Character> = new Map<String, Character>();
	public var variables:Map<String, Dynamic> = new Map<String, Dynamic>();

	#if HSCRIPT_ALLOWED
	public var hscriptArray:Array<HScript> = [];
	public var instancesExclude:Array<String> = [];
	#end

	#if LUA_ALLOWED
	public var modchartTweens:Map<String, FlxTween> = new Map<String, FlxTween>();
	public var modchartSprites:Map<String, ModchartSprite> = new Map<String, ModchartSprite>();
	public var modchartTimers:Map<String, FlxTimer> = new Map<String, FlxTimer>();
	public var modchartSounds:Map<String, FlxSound> = new Map<String, FlxSound>();
	public var modchartTexts:Map<String, FlxText> = new Map<String, FlxText>();
	public var modchartSaves:Map<String, FlxSave> = new Map<String, FlxSave>();
	#end

	public var BF_X:Float = 770;
	public var BF_Y:Float = 100;
	public var DAD_X:Float = 100;
	public var DAD_Y:Float = 100;
	public var GF_X:Float = 400;
	public var GF_Y:Float = 130;

	public var songSpeedTween:FlxTween;
	public var songSpeed(default, set):Float = 1;
	public var songSpeedType:String = "multiplicative";
	public var noteKillOffset:Float = 350;

	public var playbackRate(default, set):Float = 1;

	public var boyfriendGroup:FlxSpriteGroup;
	public var dadGroup:FlxSpriteGroup;
	public var gfGroup:FlxSpriteGroup;
	public static var curStage:String = '';
	public static var stageUI:String = "normal";
	public static var isPixelStage(get, never):Bool;

	@:noCompletion
	static function get_isPixelStage():Bool
		return stageUI == "pixel" || stageUI.endsWith("-pixel");

	public static var SONG:SwagSong = null;
	public static var isStoryMode:Bool = false;
	public static var storyWeek:Int = 0;
	public static var storyPlaylist:Array<String> = [];
	public static var storyDifficulty:Int = 1;

	public var spawnTime:Float = 2000;

	public var inst:FlxSound;
	// Inst 后台解码: 谱面/脚本加载期间并行解码, 主线程在 startCallback 前 join(省掉进歌同步解码 ~633ms)
	var instBgMutex:sys.thread.Mutex = new sys.thread.Mutex();
	var instBgDone:Bool = true;
	var instBgStarted:Bool = false;
	var instBgSound:openfl.media.Sound = null;
	public var vocals:FlxSound;
	public var opponentVocals:FlxSound;

	public var dad:Character = null;
	public var gf:Character = null;
	public var boyfriend:Character = null;

	public var notes:NoteGroup;
	public var unspawnNotes:Array<Note> = [];

	// ===== 谱面数据层(窗口化生成): 平铺数据不实例化 Note, 滚动生成 =====
	public var chartTimes:Array<Float> = [];	// 排序后的判定时刻
	public var chartDataI:Array<Int> = [];		// 0-3 方向
	public var chartPress:Array<Bool> = [];		// mustPress
	public var chartOrigPress:Array<Bool> = [];	// 谱面原始玩家侧(脚本回调按它路由)
	public var chartSus:Array<Float> = [];		// sustainLength
	public var chartGf:Array<Bool> = [];		// gfNote
	public var chartType:Array<Dynamic> = [];	// noteType(原始 String/Int/null)
	public var chartDensity:Array<Int> = [];	// Turbo 折叠密度(未折叠时为空)
	var chartBotBulkPrefix:Array<Float> = [];	// Turbo 普通玩家 tap 的 Botplay 密度前缀和
	var chartWasTurboFolded:Bool = false;
	public var chartIdx:Int = 0;			// 下一个待实例化的行
	public var chartStepCrochet:Float = 0;	// 构建期快照: sustain 间距不随中途 BPM/rate 变化(对齐原版全量生成)
	public static inline var CHART_SPAWN_WINDOW:Float = 8000;	// 预生成窗口(ms), 覆盖 playbackRate/multSpeed 最坏情况
	public static inline var CHART_REFILL_CAP:Int = 256;	// 每帧最多实例化的谱面行数(移植 Seiun 物化预算思路; 极端谱面由超期跳过保底)
	public static inline var CHART_OVERDUE_MS:Float = 2000;	// 落后超过 2 秒的数据行直接跳过(不物化/不入组)
	public static inline var NOTE_SPAWN_BUDGET:Int = 256;	// 每帧最多从 unspawnNotes 搬进 notes 的音符数(Seiun spawn budget)
	public var noteLimit:Int = 2000;	// 同时存活的音符上限(Seiun noteLimit; 0=不限)
	public static inline var SUSTAIN_MAX_PIECES:Int = 512;	// 单个长按节最多展开的 sustain 小段数(超过截断, 防单行长按一帧建几千个 Note)
	public static inline var BOTPLAY_HIT_BUDGET:Int = 96;	// Botplay/对手侧每帧最多结算的命中数, 防一堆音符同时到期一帧打几千次 goodNoteHit
	public static inline var TURBO_FOLD_MIN_NOTES:Int = 20000;	// 超过此行数自动启用 Seiun Turbo 幽灵音符折叠
	public static inline var TURBO_FOLD_MIN_GAP_PX:Float = 4.0;
	public static inline var TURBO_FOLD_MAX_DENSITY:Int = 65536;
	public static inline var MAX_SPLASH_ALIVE:Int = 256;
	public static inline var SPLASH_FRAME_BUDGET:Int = 16;
	var turboModeActive:Bool = false;
	var splashBudget:Int = SPLASH_FRAME_BUDGET;

	// ===== Seiun 式箭头运行期优化 =====
	var _frameBotHits:Int = 0;
	var _frameOppHits:Int = 0;
	// Botplay 长按保持: 当前长按链尾段结束的歌曲时间(ms), 期间不因 sing 动画播完而回待机
	var _botHoldEnd:Float = 0;
	// 稳帧: 谱面物化/音符搬运的帧时间预算(超预算立即让出, 下一帧继续), 避免密集谱面每帧长时间卡住
	static inline var CHART_PHASE_BUDGET_MS:Float = 4.0;
	var _chartBudgetFrameMs:Float = 0;
	var _botBatchBudgetMs:Float = 0;
	// 脚本是否在监听 onSpawnNote(有监听才逐音符派发; 批量物化时避免每行都进 Lua/HScript 查表)
	var _spawnNoteHasLua:Bool = true;
	var _spawnNoteHasHScript:Bool = true;
	var _playerLaneCos:Array<Float> = [];
	var _playerLaneSin:Array<Float> = [];
	var _oppLaneCos:Array<Float> = [];
	var _oppLaneSin:Array<Float> = [];
	var _cullDistPlayer:Float = 2200;
	var _cullDistOpponent:Float = 2200;
	var _visHorizonMs:Float = 2000;
	var _noteSortLanes:Array<Array<Note>> = [[], [], [], []];
	var _noteSortSlots:Array<Array<Int>> = [[], [], [], []];
	var _noteSortCount:Array<Int> = [0, 0, 0, 0];
	var _noteSortNeedsValidation:Bool = false;
	/** Turbo/perf-mode living notes. Recycled taps are removed with swap-remove. */
	var _turboActiveNotes:Array<Note> = [];
	var _turboActiveNeedsRebuild:Bool = false;
	var _cmpNoteY:Note->Note->Int = null;
	var _cmpNoteYAsc:Note->Note->Int = null;
	// Botplay/对手侧同帧同轨只播一次 sing/confirm 动画(Seiun once-per-lane-per-frame)
	var _botCharAnim:Array<Bool> = [false, false, false, false, false, false, false, false];
	var _botStrumConfirm:Array<Bool> = [false, false, false, false];
	var _oppCharAnim:Array<Bool> = [false, false, false, false, false, false, false, false];
	var _oppStrumConfirm:Array<Bool> = [false, false, false, false];
	// Botplay 同帧多次命中只更新一次评价弹窗(Seiun bulkHit 的显示批量), 统计仍逐音符累计
	var _botPopupDirty:Bool = false;
	var _botPopupFlushing:Bool = false;
	var _botPopupNote:Note = null;
	var _botPopupImage:String = '';

	// 长按(sustain)链分帧生成状态: 一次 makeChartNote 只建主音符, 小段按 CHART_REFILL_CAP 分多帧展开
	var pendingHoldNote:Note = null;
	var pendingHoldTime:Float = 0;
	var pendingHoldData:Int = 0;
	var pendingHoldTotal:Int = 0;
	var pendingHoldNext:Int = 0;

	public var eventNotes:Array<EventNote> = [];
	public var evtIdx:Int = 0;			// 下一个待触发的事件行(索引推进, 替代 shift O(n))

	public var camFollow:FlxObject;
	private static var prevCamFollow:FlxObject;
    #if VIDEOS_ALLOWED public var videoSprite:Array<FunkinVideoSprite> = []; #end

	public var strumLineNotes:FlxTypedGroup<StrumNote>;
	public var opponentStrums:FlxTypedGroup<StrumNote>;
	public var playerStrums:FlxTypedGroup<StrumNote>;
	public var grpNoteSplashes:FlxTypedGroup<NoteSplash>;

	public var camZooming:Bool = false;
	public var camZoomingMult:Float = 1;
	public var camZoomingDecay:Float = 1;
	private var curSong:String = "";

	public var gfSpeed:Int = 1;
	public var health(default, set):Float = 1;
	// 平滑血条: 血条显示值缓动追真实 health(开关: 玩法调整-平滑血条; 死亡/判定仍用真实 health)
	public var smoothHealth:Float = 1;
	var smoothHealthOn:Bool = false;	// 平滑血条开关(玩法调整-平滑血条; 旧存档无此键视为开)
	// ===== 图标挤压(源码移植挤压.lua): 按血量三档衰减振荡, miss 静止; x 定位仍由 updateIconsPosition 管理 =====
	// 双振荡器: [0]=玩家 [1]=对手; 对手血量与玩家互补(玩家 100% = 对手 0%), 档位按各自血量取
	public var iconSquashT:Array<Float> = [0, 0];
	public var iconSquashAmp:Array<Float> = [0.3, 0.3];
	public var iconSquashFreq:Array<Float> = [18, 18];
	public var iconSquashDamp:Array<Float> = [7, 7];
	public var iconSwingAmp:Array<Float> = [0, 0];
	public var iconRotAmp:Array<Float> = [0, 0];
	public var iconRotFreq:Array<Float> = [0, 0];
	public var iconRestOffset:Array<Float> = [0, 0];
	public var iconCurRestOffset:Array<Float> = [0, 0];
	public var iconIsSquashing:Array<Bool> = [false, false];
	public var iconIsMissed:Bool = false;	// miss 静止(玩家行为, 双 icon 同停)
	var iconBaseY1:Float = 0;
	var iconBaseY2:Float = 0;
	var iconBaseH1:Float = 0;
	var iconBaseH2:Float = 0;
	public var combo:Int = 0;

	public var healthBar:Bar;
	public var timeBar:Bar;
	var songPercent:Float = 0;

	public var ratingsData:Array<Rating> = Rating.loadDefault();

	private var generatedMusic:Bool = false;
	public var endingSong:Bool = false;
	public var startingSong:Bool = false;
	private var updateTime:Bool = true;
	public static var changedDifficulty:Bool = false;
	public static var chartingMode:Bool = false;

	//Gameplay settings
	public var healthGain:Float = 1;
	public var healthLoss:Float = 1;

	public var guitarHeroSustains:Bool = false;
	public var instakillOnMiss:Bool = false;
	public var cpuControlled:Bool = false;
	public var practiceMode:Bool = false;

	public var botplaySine:Float = 0;
	public var botplayTxt:FlxText;

	public var iconP1:HealthIcon;
	public var iconP2:HealthIcon;
	public var camHUD:FlxCamera;
	public var camGame:FlxCamera;
	public var camOther:FlxCamera;
	public var cameraSpeed:Float = 1;

	public var songScore:Int = 0;
	public var songHits:Int = 0;
	public var songMisses:Int = 0;
	public var scoreTxt:FlxText;
	var timeTxt:FlxText;
	var scoreTxtTween:FlxTween;

	public static var campaignScore:Int = 0;
	public static var campaignMisses:Int = 0;
	public static var seenCutscene:Bool = false;
	public static var deathCounter:Int = 0;

	public var defaultCamZoom:Float = 1.05;

	// how big to stretch the pixel art assets
	public static var daPixelZoom:Float = 6;
	private var singAnimations:Array<String> = ['singLEFT', 'singDOWN', 'singUP', 'singRIGHT'];

	public var inCutscene:Bool = false;
	public var skipCountdown:Bool = false;
	var songLength:Float = 0;

	public var boyfriendCameraOffset:Array<Float> = null;
	public var opponentCameraOffset:Array<Float> = null;
	public var girlfriendCameraOffset:Array<Float> = null;

	#if DISCORD_ALLOWED
	// Discord RPC variables
	var storyDifficultyText:String = "";
	var detailsText:String = "";
	var detailsPausedText:String = "";
	#end

	//Achievement shit
	var keysPressed:Array<Int> = [];
	var boyfriendIdleTime:Float = 0.0;
	var boyfriendIdled:Bool = false;

	// Lua shit
	public static var instance:PlayState;
	#if LUA_ALLOWED public var luaArray:Array<FunkinLua> = []; #end

	#if (LUA_ALLOWED || HSCRIPT_ALLOWED)
	private var luaDebugGroup:FlxTypedGroup<psychlua.DebugLuaText>;
	#end
	public var introSoundsSuffix:String = '';

	// Less laggy controls
	private var keysArray:Array<String>;
	public var songName:String;
	// Opponent-play fallback when a song has no original opponent-side chart notes.
	var opponentModeHasOpponentNotes:Bool = true;

	inline function controlledCharacter():Character
		return backend.OpponentModeLogic.controlledNoteActorIsBoyfriend(ClientPrefs.data.scriptFeaturesOpponentMode) ? boyfriend : dad;

	public inline function gameOverSourceCharacter():Character
		return controlledCharacter();

	// ===== 异步判定: 单一音频时钟基准 =====
	// 不再维护"两帧点插值": 每帧 songPosition 推进/软对齐之后记一个 (引擎时刻) 基准点,
	// 按键到来时直接用"当前平滑歌曲时间 + 已流逝毫秒×回放速率 - 按下时刻距今毫秒×回放速率"算判定时刻。
	// 键盘事件在回调里实时查询, 触屏用 lime 透传的真实按下时刻(TouchPressTime)回扣轮询延迟。
	var asyncSyncWall:Int = 0;			// 本次 update 里歌曲时钟对齐完成的引擎时刻(毫秒)
	var touchPressWall:Int = 0;			// 本帧这次按下对应的真实触屏时刻(keysCheck 填, keyPressed 消费后归零)
	var judgeClock:JudgeClock = new JudgeClock();	// 事件时刻 → 歌曲时间(锁相环, 移植自 Seiun)

	/** 某个引擎时刻(毫秒)对应的歌曲时间; pressWall<=0 表示就是"现在" */
	inline function songTimeNow(pressWall:Int = 0):Float
	{
		var nowWall:Int = System.getTimer();
		var songNow:Float = Conductor.songPosition + (nowWall - asyncSyncWall) * playbackRate;
		if (pressWall <= 0) return songNow;
		var ageMs:Float = (nowWall - pressWall) * playbackRate;
		if (ageMs < 0) ageMs = 0;
		if (ageMs > 150) ageMs = 150;	// 安全上限: 超过 150ms 的旧按下记录不认
		return songNow - ageMs;
	}

	// Callbacks for stages
	public var startCallback:Void->Void = null;
	public var endCallback:Void->Void = null;

	override public function create()
	{
		//trace('Playback Rate: ' + playbackRate);
		// 设置里开着「性能诊断」时, 进曲立即开始记录(重启游戏后也生效)
		if (ClientPrefs.data.perfDiag && !backend.PerfProbe.enabled) backend.PerfProbe.setEnabled(true);

		Paths.clearStoredMemory();

		startCallback = startCountdown;
		endCallback = endSong;

		// for lua
		instance = this;

		PauseSubState.songName = null; //Reset to default
		playbackRate = ClientPrefs.getGameplaySetting('songspeed');

		keysArray = [
			'note_left',
			'note_down',
			'note_up',
			'note_right'
		];

		if(FlxG.sound.music != null)
			FlxG.sound.music.stop();

		// Gameplay settings
		healthGain = ClientPrefs.getGameplaySetting('healthgain');
		healthLoss = ClientPrefs.getGameplaySetting('healthloss');
		instakillOnMiss = ClientPrefs.getGameplaySetting('instakill');
		practiceMode = ClientPrefs.getGameplaySetting('practice');
		cpuControlled = ClientPrefs.getGameplaySetting('botplay');
		_botHoldEnd = 0;
		_spawnNoteHasLua = true;
		_spawnNoteHasHScript = true;
		turboModeActive = ClientPrefs.data.turboMode;
		if (turboModeActive) cpuControlled = true;
		guitarHeroSustains = ClientPrefs.data.guitarHeroSustains;

		// var gameCam:FlxCamera = FlxG.camera;
		camGame = initPsychCamera();
		camHUD = new FlxCamera();
		camOther = new FlxCamera();
		camHUD.bgColor.alpha = 0;
		camOther.bgColor.alpha = 0;

		FlxG.cameras.add(camHUD, false);
		FlxG.cameras.add(camOther, false);
		grpNoteSplashes = new FlxTypedGroup<NoteSplash>();

		persistentUpdate = true;
		persistentDraw = true;

		if (SONG == null)
			SONG = Song.loadFromJson('tutorial');

		backend.PerfProbe.loadMark('SONG 就绪(谱面已解析)');
		Conductor.mapBPMChanges(SONG);
		Conductor.bpm = SONG.bpm;


		#if DISCORD_ALLOWED
		// String that contains the mode defined here so it isn't necessary to call changePresence for each mode
		storyDifficultyText = Difficulty.getString();

		if (isStoryMode)
			detailsText = "Story Mode: " + WeekData.getCurrentWeek().weekName;
		else
			detailsText = "Freeplay";

		// String for when the game is paused
		detailsPausedText = "Paused - " + detailsText;
		#end

		GameOverSubstate.resetVariables();
		songName = Paths.formatToSongPath(SONG.song);
		if(SONG.stage == null || SONG.stage.length < 1) {
			SONG.stage = StageData.vanillaSongStage(songName);
		}
		curStage = SONG.stage;

		var stageData:StageFile = StageData.getStageFile(curStage);
		if(stageData == null) { //Stage couldn't be found, create a dummy stage for preventing a crash
			stageData = StageData.dummy();
		}

		defaultCamZoom = stageData.defaultZoom;

		stageUI = "normal";
		if (stageData.stageUI != null && stageData.stageUI.trim().length > 0)
			stageUI = stageData.stageUI;
		else {
			if (stageData.isPixelStage)
				stageUI = "pixel";
		}

		BF_X = stageData.boyfriend[0];
		BF_Y = stageData.boyfriend[1];
		GF_X = stageData.girlfriend[0];
		GF_Y = stageData.girlfriend[1];
		DAD_X = stageData.opponent[0];
		DAD_Y = stageData.opponent[1];

		if(stageData.camera_speed != null)
			cameraSpeed = stageData.camera_speed;

		boyfriendCameraOffset = stageData.camera_boyfriend;
		if(boyfriendCameraOffset == null) //Fucks sake should have done it since the start :rolling_eyes:
			boyfriendCameraOffset = [0, 0];

		opponentCameraOffset = stageData.camera_opponent;
		if(opponentCameraOffset == null)
			opponentCameraOffset = [0, 0];

		girlfriendCameraOffset = stageData.camera_girlfriend;
		if(girlfriendCameraOffset == null)
			girlfriendCameraOffset = [0, 0];

		boyfriendGroup = new FlxSpriteGroup(BF_X, BF_Y);
		dadGroup = new FlxSpriteGroup(DAD_X, DAD_Y);
		gfGroup = new FlxSpriteGroup(GF_X, GF_Y);

		switch (curStage)
		{
			case 'stage': new states.stages.StageWeek1(); //Week 1
			case 'spooky': new states.stages.Spooky(); //Week 2
			case 'philly': new states.stages.Philly(); //Week 3
			case 'limo': new states.stages.Limo(); //Week 4
			case 'mall': new states.stages.Mall(); //Week 5 - Cocoa, Eggnog
			case 'mallEvil': new states.stages.MallEvil(); //Week 5 - Winter Horrorland
			case 'school': new states.stages.School(); //Week 6 - Senpai, Roses
			case 'schoolEvil': new states.stages.SchoolEvil(); //Week 6 - Thorns
			case 'tank': new states.stages.Tank(); //Week 7 - Ugh, Guns, Stress
		}

		if(isPixelStage) {
			introSoundsSuffix = '-pixel';
		}

		add(gfGroup);
		add(dadGroup);
		add(boyfriendGroup);

		#if (LUA_ALLOWED || HSCRIPT_ALLOWED)
		luaDebugGroup = new FlxTypedGroup<psychlua.DebugLuaText>();
		luaDebugGroup.cameras = [camOther];
		add(luaDebugGroup);
		#end

		// Engine compatibility: identify the version once when the song starts, from "mod scripts + chart format" (only used in Auto mode).
		// Must happen before any script is loaded -- scripts start using CompatMode's verdict the moment they run.
		backend.CompatDetect.enterSong(Song.originalChartFormat);

		// "GLOBAL" + STAGE SCRIPTS
		// 0.7.3 loads these before characters/the chart exist; 1.0.4 defers them until both are built --
		// 1.0.4-style scripts access dad / boyfriend / notes at the top level, so loading early leaves them all null.
		#if (LUA_ALLOWED || HSCRIPT_ALLOWED)
		if (!backend.CompatMode.is104())
			loadGlobalAndStageScripts();
		#end

		if (!stageData.hide_girlfriend)
		{
			if(SONG.gfVersion == null || SONG.gfVersion.length < 1) SONG.gfVersion = 'gf'; //Fix for the Chart Editor
			gf = new Character(0, 0, SONG.gfVersion);
			startCharacterPos(gf);
			gf.scrollFactor.set(0.95, 0.95);
			gfGroup.add(gf);
			startCharacterScripts(gf.curCharacter);
			backend.PerfProbe.loadMark('角色 gf 构造完');
		}

		dad = new Character(0, 0, SONG.player2);
		startCharacterPos(dad, true);
		dadGroup.add(dad);
		startCharacterScripts(dad.curCharacter);
		backend.PerfProbe.loadMark('角色 dad 构造完');

		boyfriend = new Character(0, 0, SONG.player1, true);
		startCharacterPos(boyfriend);
		boyfriendGroup.add(boyfriend);
		startCharacterScripts(boyfriend.curCharacter);
		backend.PerfProbe.loadMark('角色 bf 构造完');

		var camPos:FlxPoint = FlxPoint.get(girlfriendCameraOffset[0], girlfriendCameraOffset[1]);
		if(gf != null)
		{
			camPos.x += gf.getGraphicMidpoint().x + gf.cameraPosition[0];
			camPos.y += gf.getGraphicMidpoint().y + gf.cameraPosition[1];
		}

		if(dad.curCharacter.startsWith('gf')) {
			dad.setPosition(GF_X, GF_Y);
			if(gf != null)
				gf.visible = false;
		}
		stagesFunc(function(stage:BaseStage) stage.createPost());

		comboGroup = new FlxSpriteGroup();
		add(comboGroup);
		noteGroup = new FlxTypedGroup<FlxBasic>();
		add(noteGroup);
		uiGroup = new FlxSpriteGroup();
		add(uiGroup);

		Conductor.songPosition = -5000 / Conductor.songPosition;
		var showTime:Bool = (ClientPrefs.data.timeBarType != 'Disabled') && !ClientPrefs.data.hideHud;	// P6: hideHud 时时间条/字一并隐藏
		timeTxt = new FlxText(STRUM_X + (FlxG.width / 2) - 248, 19, 400, "", 32);
		timeTxt.setFormat(Paths.font("zhongwen.ttf"), 32, FlxColor.WHITE, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		timeTxt.scrollFactor.set();
		timeTxt.alpha = 0;
		timeTxt.borderSize = 2;
		timeTxt.visible = updateTime = showTime;
		if(ClientPrefs.data.downScroll) timeTxt.y = FlxG.height - 44;
		if(ClientPrefs.data.timeBarType == 'Song Name') timeTxt.text = SONG.song;

		timeBar = new Bar(0, timeTxt.y + (timeTxt.height / 4), 'timeBar', function() return songPercent, 0, 1);
		timeBar.scrollFactor.set();
		timeBar.screenCenter(X);
		timeBar.alpha = 0;
		timeBar.visible = showTime;
		reloadTimeBarColors();
		uiGroup.add(timeBar);
		uiGroup.add(timeTxt);

		strumLineNotes = new FlxTypedGroup<StrumNote>();
		noteGroup.add(strumLineNotes);

		if(ClientPrefs.data.timeBarType == 'Song Name')
		{
			timeTxt.size = 24;
			timeTxt.y += 3;
		}

		var splash:NoteSplash = new NoteSplash(100, 100);
		grpNoteSplashes.add(splash);
		splash.alpha = 0.000001; //cant make it invisible or it won't allow precaching

		opponentStrums = new FlxTypedGroup<StrumNote>();
		playerStrums = new FlxTypedGroup<StrumNote>();

		generateSong(SONG.song);

		noteGroup.add(grpNoteSplashes);

		camFollow = new FlxObject(0, 0, 1, 1);
		camFollow.setPosition(camPos.x, camPos.y);
		camPos.put();

		if (prevCamFollow != null)
		{
			camFollow = prevCamFollow;
			prevCamFollow = null;
		}
		add(camFollow);

		FlxG.camera.follow(camFollow, LOCKON, 0);
		FlxG.camera.zoom = defaultCamZoom;
		FlxG.camera.snapToTarget();

		FlxG.worldBounds.set(0, 0, FlxG.width, FlxG.height);
		moveCameraSection();

		healthBar = new Bar(0, FlxG.height * (!ClientPrefs.data.downScroll ? 0.89 : 0.11), 'healthBar', function() return health, 0, 2);
		healthBar.screenCenter(X);
		healthBar.leftToRight = false;
		healthBar.scrollFactor.set();
		healthBar.visible = !ClientPrefs.data.hideHud;
		healthBar.alpha = ClientPrefs.data.healthBarAlpha;
		reloadHealthBarColors();
		uiGroup.add(healthBar);

		// 平滑血条: Bar.percent 由 valueFunction 驱动(Bar 内部已 bound 0-2), 显示缓动而判定/死亡用真实值
		// 平滑血条开关: 脚本功能区(旧玩法调整键兼容: 未在新区关闭且旧键未显式关闭时保持开)
		if (ClientPrefs.data.scriptFeaturesSmoothHealth && ClientPrefs.data.gameplaySettings.get('smoothhealth') != false)
		{
			healthBar.valueFunction = function() return smoothHealth;
			smoothHealthOn = true;
		}

		iconP1 = new HealthIcon(boyfriend.healthIcon, true);
		iconP1.y = healthBar.y - 75;
		iconP1.visible = !ClientPrefs.data.hideHud;
		iconP1.alpha = ClientPrefs.data.healthBarAlpha;
		uiGroup.add(iconP1);

		iconP2 = new HealthIcon(dad.healthIcon, false);
		iconP2.y = healthBar.y - 75;
		iconP2.visible = !ClientPrefs.data.hideHud;
		iconP2.alpha = ClientPrefs.data.healthBarAlpha;
		uiGroup.add(iconP2);

		// A7: 文本画布 1280→760 并用 OUTLINE_FAST —— 每次重绘从"整宽 9 遍光栅化"降到"约 4 遍小画布"
		scoreTxt = new FlxText(0, healthBar.y + 40, 760, "", 20);
		scoreTxt.setFormat(Paths.font("zhongwen.ttf"), 20, FlxColor.WHITE, CENTER, FlxTextBorderStyle.OUTLINE_FAST, FlxColor.BLACK);
		scoreTxt.scrollFactor.set();
		scoreTxt.screenCenter(X);
		scoreTxt.borderSize = 1.25;
		scoreTxt.visible = !ClientPrefs.data.hideHud;	// hideHud: 分数/失误/准确度栏一并隐藏, 只留箭头
		updateScore(false);
		uiGroup.add(scoreTxt);

		// 脚本功能: KPS 统计面板(勾选后显示在右下角)
		if (ClientPrefs.data.scriptFeaturesKpsCounter)
		{
			kpsCounter = new backend.KpsCounter();
			uiGroup.add(kpsCounter);
		}

		botplayTxt = new FlxText(400, timeBar.y + 55, FlxG.width - 800, "猫娘替你打喵", 32);
		botplayTxt.setFormat(Paths.font("zhongwen.ttf"), 32, FlxColor.WHITE, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		botplayTxt.scrollFactor.set();
		botplayTxt.borderSize = 1.25;
		botplayTxt.visible = cpuControlled && !ClientPrefs.data.hideHud;	// P6: botplay 提示属于 HUD, hideHud 时隐藏
		uiGroup.add(botplayTxt);
		if(ClientPrefs.data.downScroll)
			botplayTxt.y = timeBar.y - 78;

		uiGroup.cameras = [camHUD];
		noteGroup.cameras = [camHUD];
		comboGroup.cameras = [camHUD];
		backend.PerfProbe.loadMark('HUD 骨架完');

		startingSong = true;
		
		#if mobile
		var canCreatePause:Bool = true;
	
		#if !ios
		canCreatePause = !ClientPrefs.data.invisibleButtonPause;
		#end
	
		if (canCreatePause)
		{
			var pauseButton = new mobile.backend.PauseButton(0, 0, function()
			{
				var ret:Dynamic = callOnScripts('onPause', null, true);
				if(ret != LuaUtils.Function_Stop) {
					openPauseMenu();
				}
			});
			add(pauseButton);
		}
		
		addMobileControls(false, camOther);	// 复用恒等相机, 省一张全屏画布
		hitbox.visible = false;
		#end

		// ===== 窗口化兼容(旧式 mod 脚本): 带音符类型/事件脚本的谱面按原版全量实例化 =====
		// 旧式脚本在 onCreate 里遍历 unspawnNotes(原版为全量), 窗口化下 create 阶段为空数组,
		// 属性设置全部落空(表现为特殊箭头/事件 lua 失效)。检测到本谱存在此类脚本且谱面行数
		// 在阈值内时, 在脚本加载前一次性全量实例化, 完整复现旧版语义; 无脚本谱面仍走窗口化省内存。
		#if (LUA_ALLOWED || HSCRIPT_ALLOWED)
		if (generatedMusic && chartTimes.length > 0 && chartTimes.length <= 4000)
		{
			var legacyFill:Bool = false;
			#if MODS_ALLOWED
			for (nt in noteTypes)
				if (noteScriptExists('custom_notetypes/' + nt + '.lua') || noteScriptExists('custom_notetypes/' + nt + '.hx'))
				{
					legacyFill = true;
					break;
				}
			if (!legacyFill)
				for (ev in eventsPushed)
					if (noteScriptExists('custom_events/' + ev + '.lua') || noteScriptExists('custom_events/' + ev + '.hx'))
					{
						legacyFill = true;
						break;
					}
			#end
			if (legacyFill)
			{
				while (chartIdx < chartTimes.length)
				{
					makeChartNote(chartIdx);
					chartIdx++;
				}
				// 旧式路径一次性建完头，不会经过正常窗口化生成循环的 pendingHoldNote 续建。
				// makeChartNote 每遇到一个长按都会覆盖全局 pendingHoldNote，不在这里补尾的话，
				// 除最后一个长按外其余长按都只剩头、没有尾巴。
				var legacyHeads:Array<Note> = unspawnNotes.copy();
				for (head in legacyHeads)
				{
					if (head == null || head.sustainLength <= 0) continue;
					var floorSus:Int = Math.floor(head.sustainLength / chartStepCrochet);
					if (floorSus <= 0) continue;
					var totalPieces:Int = floorSus + 1;
					if (totalPieces > SUSTAIN_MAX_PIECES) totalPieces = SUSTAIN_MAX_PIECES;
					pendingHoldNote = head;
					// head.strumTime 已经加过 noteOffset；尾段必须用谱面原始时间，避免偏移叠加。
					pendingHoldTime = head.strumTime - ClientPrefs.data.noteOffset;
					pendingHoldData = head.noteData;
					pendingHoldTotal = totalPieces - 1;
					pendingHoldNext = 0;
					while (pendingHoldNext <= pendingHoldTotal)
					{
						makeChartSustain(pendingHoldNext);
						pendingHoldNext++;
					}
					pendingHoldNote = null;
				}
				pendingHoldNote = null;
				pendingHoldTotal = 0;
				pendingHoldNext = 0;
				unspawnNotes.sort(sortByTime);
			}
		}
		#end
		backend.PerfProbe.loadMark('谱面实例化完(兼容路径按需)');

		#if LUA_ALLOWED
		for (notetype in noteTypes)
			startLuasNamed('custom_notetypes/' + notetype + '.lua');
		for (event in eventsPushed)
			startLuasNamed('custom_events/' + event + '.lua');
		#end

		#if HSCRIPT_ALLOWED
		for (notetype in noteTypes)
			startHScriptsNamed('custom_notetypes/' + notetype + '.hx');
		for (event in eventsPushed)
			startHScriptsNamed('custom_events/' + event + '.hx');
		#end
		noteTypes = null;
		eventsPushed = null;

		if(eventNotes.length > 1)
		{
			for (event in eventNotes) event.strumTime -= eventEarlyTrigger(event);
			eventNotes.sort(sortByTime);
		}

		// SONG SPECIFIC SCRIPTS
		#if (LUA_ALLOWED || HSCRIPT_ALLOWED)
		for (folder in Mods.directoriesWithFile(Paths.getSharedPath(), 'data/$songName/'))
			for (file in FileSystem.readDirectory(folder))
			{
				#if LUA_ALLOWED
				if(file.toLowerCase().endsWith('.lua'))
					new FunkinLua(folder + file);
				#end

				#if HSCRIPT_ALLOWED
				if(file.toLowerCase().endsWith('.hx'))
					initHScript(folder + file);
				#end
			}
		#end
		// 1.0.4: characters and the chart are built, only now do the global/stage scripts load
		#if (LUA_ALLOWED || HSCRIPT_ALLOWED)
		if (backend.CompatMode.is104())
			loadGlobalAndStageScripts();
		#end

		backend.PerfProbe.loadMark('lua 脚本加载完');

		// lua 音效扫描预载: 收集脚本字面量音效键, 后台线程预解码(防打歌中动态解码 1-4s 主线程停顿)
		#if MODS_ALLOWED
		var scanPaths:Array<String> = [];
		for (scanLua in luaArray)
			scanPaths.push(scanLua.scriptName);
		backend.LuaSoundScan.reset();
		backend.LuaSoundScan.start(scanPaths);

		// 同一批脚本里的图集字面量预载: 避免打歌途中首次使用时解码+纹理上传造成 GPU 停顿
		backend.LuaImageScan.scan(scanPaths);
		#end

		// join Inst 后台解码(此时通常已解完, 和谱面/脚本加载重叠掉了原本的同步 633ms)
		if (instBgStarted)
		{
			while (true)
			{
				instBgMutex.acquire();
				var iDone:Bool = instBgDone;
				instBgMutex.release();
				if (iDone) break;
				Sys.sleep(0.002);
			}
			instBgMutex.acquire();
			var iSnd:openfl.media.Sound = instBgSound;
			instBgMutex.release();
			if (iSnd != null)
			{
				try { inst.loadEmbedded(iSnd); } catch (eJoin:Dynamic) {}
			}
		}
		if (inst.length <= 0)
		{
			try { inst.loadEmbedded(Paths.inst(SONG.song)); } catch (eInstFallback:Dynamic) {}
		}

		startCallback();
		RecalculateRating();

		FlxG.stage.addEventListener(KeyboardEvent.KEY_DOWN, onKeyPress);
		FlxG.stage.addEventListener(KeyboardEvent.KEY_UP, onKeyRelease);

		//PRECACHING THINGS THAT GET USED FREQUENTLY TO AVOID LAGSPIKES
		if(ClientPrefs.data.hitsoundVolume > 0) Paths.sound('hitsound');
		for (i in 1...4) Paths.sound('missnote$i');
		Paths.image('alphabet');

		// 音符溅射图集: 首次击中才加载实测卡 167ms(尖帧 209ms), 提前在加载阶段消化
		// 取法与 NoteSplash.setupNoteSplash 保持一致(自定义 splashSkin 优先, 否则默认皮肤+像素后缀)
		var splashSkin:String = (SONG.splashSkin != null && SONG.splashSkin.length > 0) ? SONG.splashSkin : (NoteSplash.defaultNoteSplash + NoteSplash.getSplashSkinPostfix());
		Paths.getSparrowAtlas(splashSkin);

		if (PauseSubState.songName != null)
			Paths.soundKeep(PauseSubState.songName, 'music');
		else if(Paths.formatToSongPath(ClientPrefs.data.pauseMusic) != 'none')
			Paths.soundKeep(Paths.formatToSongPath(ClientPrefs.data.pauseMusic), 'music');

		// 退出打歌要放的菜单曲: 不预载实测卡 265ms(尖帧 303ms)
		if (Paths.formatToSongPath(ClientPrefs.data.pauseMusic) != 'freakymenu')
			Paths.soundKeep('freakyMenu', 'music');

		resetRPC();

		callOnScripts('onCreatePost');

		cacheCountdown();
		cachePopUpScore();
		backend.PerfProbe.loadMark('预载完(音效/字母/暂停曲)');

		super.create();
		Paths.clearUnusedMemory();
		#if cpp
		// 进歌前把 create 阶段产生的临时垃圾清掉: 实测打歌开始 ~2s 时会来一次 422ms 的全量 GC
		// (perf_log: 40.5s GC -142.8MB 帧耗时=422ms), 正好卡在歌曲开头最要命的位置。
		// 这里在倒计时/开唱前主动收一次, 把这 400ms 放进加载阶段(此时本来就在黑屏过渡)。
		// 第八轮补充: Main 里把 minimumFreeSpace 抬到 160MB 之后, 这次回收会顺带让堆在加载屏里就长到位
		// (打歌中再出现 "堆+103.7MB / 待=84ms" 那种现扩堆就说明没长够), 所以这里顺便把预留值打出来。
		var __rsv0:Float = cpp.vm.Gc.memInfo64(cpp.vm.Gc.MEM_INFO_RESERVED) / 1048576;
		openfl.system.System.gc();
		var __rsv1:Float = cpp.vm.Gc.memInfo64(cpp.vm.Gc.MEM_INFO_RESERVED) / 1048576;
		backend.PerfProbe.log('[堆] 进歌回收 预留=' + Math.round(__rsv0) + '→' + Math.round(__rsv1)
			+ 'MB 当前=' + Math.round(cpp.vm.Gc.memInfo64(cpp.vm.Gc.MEM_INFO_CURRENT) / 1048576) + 'MB');
		#end
		backend.PerfProbe.loadMark('create 完成(含贴图缓存)');

		sanitizeSprites();	// 缺图/图集失败的精灵统一补空帧, 防第一次绘制就空引用闪退

		if(eventNotes.length < 1) checkEventNote();
	}

	function set_songSpeed(value:Float):Float
	{
		if(generatedMusic)
		{
			var ratio:Float = value / songSpeed; //funny word huh
			if(ratio != 1)
			{
				for (note in notes.members) note.resizeByRatio(ratio);
				for (note in unspawnNotes) note.resizeByRatio(ratio);
			}
		}
		songSpeed = value;
		noteKillOffset = Math.max(Conductor.stepCrochet, 350 / songSpeed * playbackRate);
		return value;
	}

	function set_playbackRate(value:Float):Float
	{
		#if FLX_PITCH
		if(generatedMusic)
		{
			vocals.pitch = value;
			opponentVocals.pitch = value;
			FlxG.sound.music.pitch = value;

			var ratio:Float = playbackRate / value; //funny word huh
			if(ratio != 1)
			{
				for (note in notes.members) note.resizeByRatio(ratio);
				for (note in unspawnNotes) note.resizeByRatio(ratio);
			}
		}
		playbackRate = value;
		FlxG.animationTimeScale = value;
		Conductor.safeZoneOffset = (ClientPrefs.data.safeFrames / 60) * 1000 * value;
		setOnScripts('playbackRate', playbackRate);
		#else
		playbackRate = 1.0; // ensuring -Crow
		#end
		return playbackRate;
	}

	#if (LUA_ALLOWED || HSCRIPT_ALLOWED)
	public function addTextToDebug(text:String, color:FlxColor) {
		var newText:psychlua.DebugLuaText = luaDebugGroup.recycle(psychlua.DebugLuaText);
		newText.text = text;
		newText.color = color;
		newText.disableTime = 6;
		newText.alpha = 1;
		newText.setPosition(10, 8 - newText.height);

		luaDebugGroup.forEachAlive(function(spr:psychlua.DebugLuaText) {
			spr.y += newText.height + 2;
		});
		luaDebugGroup.add(newText);

		Sys.println(text);
	}
	#end

	public function reloadHealthBarColors() {
		healthBar.setColors(FlxColor.fromRGB(dad.healthColorArray[0], dad.healthColorArray[1], dad.healthColorArray[2]),
			FlxColor.fromRGB(boyfriend.healthColorArray[0], boyfriend.healthColorArray[1], boyfriend.healthColorArray[2]));
	}

	// 时间条渐变: 对手颜色 -> 玩家颜色, 角色换了也跟着换
	public function reloadTimeBarColors() {
		if (timeBar == null || dad == null || boyfriend == null) return;
		if (!ClientPrefs.data.timeBarGradient) {
			timeBar.clearGradient();
			return;
		}
		timeBar.setGradient(FlxColor.fromRGB(dad.healthColorArray[0], dad.healthColorArray[1], dad.healthColorArray[2]),
			FlxColor.fromRGB(boyfriend.healthColorArray[0], boyfriend.healthColorArray[1], boyfriend.healthColorArray[2]));
	}

	public function addCharacterToList(newCharacter:String, type:Int) {
		switch(type) {
			case 0:
				if(!boyfriendMap.exists(newCharacter)) {
					var newBoyfriend:Character = new Character(0, 0, newCharacter, true);
					boyfriendMap.set(newCharacter, newBoyfriend);
					boyfriendGroup.add(newBoyfriend);
					startCharacterPos(newBoyfriend);
					newBoyfriend.alpha = 0.00001;
					startCharacterScripts(newBoyfriend.curCharacter);
				}

			case 1:
				if(!dadMap.exists(newCharacter)) {
					var newDad:Character = new Character(0, 0, newCharacter);
					dadMap.set(newCharacter, newDad);
					dadGroup.add(newDad);
					startCharacterPos(newDad, true);
					newDad.alpha = 0.00001;
					startCharacterScripts(newDad.curCharacter);
				}

			case 2:
				if(gf != null && !gfMap.exists(newCharacter)) {
					var newGf:Character = new Character(0, 0, newCharacter);
					newGf.scrollFactor.set(0.95, 0.95);
					gfMap.set(newCharacter, newGf);
					gfGroup.add(newGf);
					startCharacterPos(newGf);
					newGf.alpha = 0.00001;
					startCharacterScripts(newGf.curCharacter);
				}
		}
	}

	function startCharacterScripts(name:String)
	{
		// Lua
		#if LUA_ALLOWED
		var doPush:Bool = false;
		var luaFile:String = 'characters/$name.lua';
		#if MODS_ALLOWED
		var replacePath:String = Paths.modFolders(luaFile);
		if(FileSystem.exists(replacePath))
		{
			luaFile = replacePath;
			doPush = true;
		}
		else
		{
			luaFile = Paths.getSharedPath(luaFile);
			if(FileSystem.exists(luaFile))
				doPush = true;
		}
		#else
		luaFile = Paths.getSharedPath(luaFile);
		if(Assets.exists(luaFile)) doPush = true;
		#end

		if(doPush)
		{
			for (script in luaArray)
			{
				if(script.scriptName == luaFile)
				{
					doPush = false;
					break;
				}
			}
			if(doPush) new FunkinLua(luaFile);
		}
		#end

		// HScript
		#if HSCRIPT_ALLOWED
		var doPush:Bool = false;
		var scriptFile:String = 'characters/' + name + '.hx';
		#if MODS_ALLOWED
		var replacePath:String = Paths.modFolders(scriptFile);
		if(FileSystem.exists(replacePath))
		{
			scriptFile = replacePath;
			doPush = true;
		}
		else
		#end
		{
			scriptFile = Paths.getSharedPath(scriptFile);
			if(FileSystem.exists(scriptFile))
				doPush = true;
		}

		if(doPush)
		{
			if(SScript.global.exists(scriptFile))
				doPush = false;

			if(doPush) initHScript(scriptFile);
		}
		#end
	}

	// ===== 老版 Psych / OS-Engine Glitch 特效兼容 =====
	// 记录我们通过 Lua addGlitchEffect 挂到摄像机上的滤镜(effect -> 目标摄像机)
	var _camGlitchEffects:Array<{effect:shaders.GlitchEffect, filter:openfl.filters.ShaderFilter, cam:FlxCamera}> = [];
	// 记录挂到精灵上的 glitch shader(键为 sprite 引用; 不存 Map<FlxSprite,..> 也行, 用 parallel 数组避免 Map 弱键问题)
	var _spriteGlitchSprites:Array<FlxSprite> = [];
	var _spriteGlitchEffects:Array<shaders.GlitchEffect> = [];

	function resolveGlitchCamera(target:String):FlxCamera
	{
		switch (target.toLowerCase())
		{
			case 'camhud' | 'hud': return camHUD;
			case 'camgame' | 'game': return camGame;
			case 'camother' | 'other': return camOther;
		}
		return null;
	}

	function resolveGlitchSprite(target:String):FlxSprite
	{
		var sp:Dynamic = getLuaObject(target);
		if (sp == null)
		{
			var parts:Array<String> = target.split('.');
			if (parts.length > 1)
				sp = psychlua.LuaUtils.getVarInArray(psychlua.LuaUtils.getPropertyLoop(parts), parts[parts.length - 1]);
			else
				sp = psychlua.LuaUtils.getVarInArray(PlayState.instance, target);
		}
		if (sp != null && Std.isOfType(sp, FlxSprite)) return cast sp;
		return null;
	}

	function refreshCameraFilters(cam:FlxCamera):Void
	{
		if (cam == null) return;
		var list:Array<openfl.filters.BitmapFilter> = (cam.filters != null) ? cam.filters.copy() : [];
		var i:Int = list.length - 1;
		while (i >= 0)
		{
			var cur:openfl.filters.BitmapFilter = list[i];
			for (item in _camGlitchEffects)
			{
				if (item.filter == cur)
				{
					list.splice(i, 1);
					break;
				}
			}
			i--;
		}
		for (item in _camGlitchEffects)
			if (item.cam == cam) list.push(item.filter);
		cam.filters = list.length > 0 ? list : null;
	}

	public function addGlitchEffect(target:String, waveSpeed:Float, waveFrq:Float, waveAmp:Float):Bool
	{
		if (target == null || target == '') return false;
		var effect:shaders.GlitchEffect = new shaders.GlitchEffect(waveSpeed, waveFrq, waveAmp);
		var cam:FlxCamera = resolveGlitchCamera(target);
		if (cam != null)
		{
			var filter:openfl.filters.ShaderFilter = new openfl.filters.ShaderFilter(effect.filterShader);
			_camGlitchEffects.push({effect: effect, filter: filter, cam: cam});
			refreshCameraFilters(cam);
			return true;
		}

		var spr:FlxSprite = resolveGlitchSprite(target);
		if (spr != null)
		{
			spr.shader = effect.shader;
			var idx:Int = _spriteGlitchSprites.indexOf(spr);
			if (idx >= 0)
			{
				_spriteGlitchEffects[idx] = effect;
			}
			else
			{
				_spriteGlitchSprites.push(spr);
				_spriteGlitchEffects.push(effect);
			}
			return true;
		}
		return false;
	}

	public function clearCameraEffects(target:String):Bool
	{
		if (target == null || target == '') return false;
		var cam:FlxCamera = resolveGlitchCamera(target);
		if (cam != null)
		{
			var i:Int = _camGlitchEffects.length - 1;
			while (i >= 0)
			{
				if (_camGlitchEffects[i].cam == cam)
				{
					_camGlitchEffects.splice(i, 1);
				}
				i--;
			}
			refreshCameraFilters(cam);
			return true;
		}

		var spr:FlxSprite = resolveGlitchSprite(target);
		if (spr != null)
		{
			var idx:Int = _spriteGlitchSprites.indexOf(spr);
			if (idx >= 0)
			{
				_spriteGlitchSprites.splice(idx, 1);
				_spriteGlitchEffects.splice(idx, 1);
			}
			spr.shader = null;
			return true;
		}
		return false;
	}

	inline function updateGlitchEffects(elapsed:Float):Void
	{
		var dt:Float = elapsed * playbackRate;
		for (item in _camGlitchEffects)
			if (item.effect != null) item.effect.update(dt);
		for (eff in _spriteGlitchEffects)
			if (eff != null) eff.update(dt);
	}

	public function getLuaObject(tag:String, text:Bool=true):FlxSprite {
		#if LUA_ALLOWED
		if(modchartSprites.exists(tag)) return modchartSprites.get(tag);
		if(text && modchartTexts.exists(tag)) return modchartTexts.get(tag);
		if(variables.exists(tag)) return variables.get(tag);
		#end
		return null;
	}

	function startCharacterPos(char:Character, ?gfCheck:Bool = false) {
		if(gfCheck && char.curCharacter.startsWith('gf')) { //IF DAD IS GIRLFRIEND, HE GOES TO HER POSITION
			char.setPosition(GF_X, GF_Y);
			char.scrollFactor.set(0.95, 0.95);
			char.danceEveryNumBeats = 2;
		}
		char.x += char.positionArray[0];
		char.y += char.positionArray[1];
	}

	public function startVideo(name:String)
	{
		#if VIDEOS_ALLOWED
		inCutscene = true;

		var filepath:String = Paths.video(name);
		#if sys
		if(!FileSystem.exists(filepath))
		#else
		if(!OpenFlAssets.exists(filepath))
		#end
		{
			FlxG.log.warn('Couldnt find video file: ' + name);
			startAndEnd();
			return;
		}

		var video:VideoHandler = new VideoHandler();
			#if (hxCodec >= "3.0.0")
			// Recent versions
			video.play(filepath);
			video.onEndReached.add(function()
			{
				video.dispose();
				startAndEnd();
				return;
			}, true);
			#else
			// Older versions
			video.playVideo(filepath);
			video.finishCallback = function()
			{
				startAndEnd();
				return;
			}
			#end
		#else
		FlxG.log.warn('Platform not supported!');
		startAndEnd();
		return;
		#end
	}

	function startAndEnd()
	{
		if(endingSong)
			endSong();
		else
			startCountdown();
	}

	var dialogueCount:Int = 0;
	public var psychDialogue:DialogueBoxPsych;
	//You don't have to add a song, just saying. You can just do "startDialogue(DialogueBoxPsych.parseDialogue(Paths.json(songName + '/dialogue')))" and it should load dialogue.json
	public function startDialogue(dialogueFile:DialogueFile, ?song:String = null):Void
	{
		// TO DO: Make this more flexible, maybe?
		if(psychDialogue != null) return;

		if(dialogueFile.dialogue.length > 0) {
			inCutscene = true;
			psychDialogue = new DialogueBoxPsych(dialogueFile, song);
			psychDialogue.scrollFactor.set();
			if(endingSong) {
				psychDialogue.finishThing = function() {
					psychDialogue = null;
					endSong();
				}
			} else {
				psychDialogue.finishThing = function() {
					psychDialogue = null;
					startCountdown();
				}
			}
			psychDialogue.nextDialogueThing = startNextDialogue;
			psychDialogue.skipDialogueThing = skipDialogue;
			psychDialogue.cameras = [camHUD];
			add(psychDialogue);
		} else {
			FlxG.log.warn('Your dialogue file is badly formatted!');
			startAndEnd();
		}
	}

	var startTimer:FlxTimer;
	var finishTimer:FlxTimer = null;

	// For being able to mess with the sprites on Lua
	public var countdownReady:FlxSprite;
	public var countdownSet:FlxSprite;
	public var countdownGo:FlxSprite;
	public static var startOnTime:Float = 0;

	function cacheCountdown()
	{
		var introAssets:Map<String, Array<String>> = new Map<String, Array<String>>();
		var introImagesArray:Array<String> = switch(stageUI) {
			case "pixel": ['${stageUI}UI/ready-pixel', '${stageUI}UI/set-pixel', '${stageUI}UI/date-pixel'];
			case "normal": ["ready", "set" ,"go"];
			default: ['${stageUI}UI/ready', '${stageUI}UI/set', '${stageUI}UI/go'];
		}
		introAssets.set(stageUI, introImagesArray);
		var introAlts:Array<String> = introAssets.get(stageUI);
		for (asset in introAlts) Paths.image(asset);

		// 常驻: 每首歌都要用, 不随 clearStoredMemory 清掉(否则每首歌重新解码 ~530ms)
		Paths.soundKeep('intro3' + introSoundsSuffix);
		Paths.soundKeep('intro2' + introSoundsSuffix);
		Paths.soundKeep('intro1' + introSoundsSuffix);
		Paths.soundKeep('introGo' + introSoundsSuffix);
	}

	public function startCountdown()
	{
	    #if mobile
		hitbox.visible = true;
		#end
		if(startedCountdown) {
			callOnScripts('onStartCountdown');
			return false;
		}

		seenCutscene = true;
		inCutscene = false;
		var ret:Dynamic = callOnScripts('onStartCountdown', null, true);
		if(ret != LuaUtils.Function_Stop) {
			if (skipCountdown || startOnTime > 0) skipArrowStartTween = true;

			generateStaticArrows(0);
			generateStaticArrows(1);
			for (i in 0...playerStrums.length) {
				setOnScripts('defaultPlayerStrumX' + i, playerStrums.members[i].x);
				setOnScripts('defaultPlayerStrumY' + i, playerStrums.members[i].y);
			}
			for (i in 0...opponentStrums.length) {
				setOnScripts('defaultOpponentStrumX' + i, opponentStrums.members[i].x);
				setOnScripts('defaultOpponentStrumY' + i, opponentStrums.members[i].y);
				//if(ClientPrefs.data.middleScroll) opponentStrums.members[i].visible = false;
			}

			startedCountdown = true;
			Conductor.songPosition = -Conductor.crochet * 5;
			setOnScripts('startedCountdown', true);
			callOnScripts('onCountdownStarted', null);

			var swagCounter:Int = 0;
			if (startOnTime > 0) {
				clearNotesBefore(startOnTime);
				setSongTime(startOnTime - 350);
				return true;
			}
			else if (skipCountdown)
			{
				setSongTime(0);
				return true;
			}
			moveCameraSection();

			startTimer = new FlxTimer().start(Conductor.crochet / 1000 / playbackRate, function(tmr:FlxTimer)
			{
				characterBopper(tmr.loopsLeft);

				var introAssets:Map<String, Array<String>> = new Map<String, Array<String>>();
				var introImagesArray:Array<String> = switch(stageUI) {
					case "pixel": ['${stageUI}UI/ready-pixel', '${stageUI}UI/set-pixel', '${stageUI}UI/date-pixel'];
					case "normal": ["ready", "set" ,"go"];
					default: ['${stageUI}UI/ready', '${stageUI}UI/set', '${stageUI}UI/go'];
				}
				introAssets.set(stageUI, introImagesArray);

				var introAlts:Array<String> = introAssets.get(stageUI);
				var antialias:Bool = (ClientPrefs.data.antialiasing && !isPixelStage);
				var tick:Countdown = THREE;

				switch (swagCounter)
				{
					case 0:
						playIntroSound('intro3');
						tick = THREE;
					case 1:
						countdownReady = createCountdownSprite(introAlts[0], antialias);
						playIntroSound('intro2');
						tick = TWO;
					case 2:
						countdownSet = createCountdownSprite(introAlts[1], antialias);
						playIntroSound('intro1');
						tick = ONE;
					case 3:
						countdownGo = createCountdownSprite(introAlts[2], antialias);
						playIntroSound('introGo');
						tick = GO;
					case 4:
						tick = START;
				}

				notes.forEachAlive(function(note:Note) {
					if(ClientPrefs.data.opponentStrums || note.mustPress)
					{
						note.copyAlpha = false;
						note.alpha = note.multAlpha;
						if(ClientPrefs.data.middleScroll && !note.mustPress)
							note.alpha *= 0.35;
					}
				});

				stagesFunc(function(stage:BaseStage) stage.countdownTick(tick, swagCounter));
				callOnLuas('onCountdownTick', [swagCounter]);
				callOnHScript('onCountdownTick', [tick, swagCounter]);

				swagCounter += 1;
			}, 5);
		}
		return true;
	}

	/**
	 * 播放倒计时音效; 缺失资源时跳过而不是把 null 传给 FlxG.sound.play。
	 * 旧实现: 模组脚本把 introSoundsSuffix 设成 'pixel'(漏了前导 '-') 时拼出 intro3pixel,
	 * Paths.sound 返回 null → FlxSound.updateTransform 空引用崩溃(Paranoia 模组实测)。
	 */
	function playIntroSound(name:String):Void
	{
		var snd = Paths.sound(name + introSoundsSuffix);
		if (snd != null) FlxG.sound.play(snd, 0.6);
	}

	inline private function createCountdownSprite(image:String, antialias:Bool):FlxSprite
	{
		var spr:FlxSprite = new FlxSprite().loadGraphic(Paths.image(image));
		spr.cameras = [camHUD];
		spr.scrollFactor.set();
		spr.updateHitbox();

		if (PlayState.isPixelStage)
			spr.setGraphicSize(Std.int(spr.width * daPixelZoom));

		spr.screenCenter();
		spr.antialiasing = antialias;
		insert(members.indexOf(noteGroup), spr);
		FlxTween.tween(spr, {/*y: spr.y + 100,*/ alpha: 0}, Conductor.crochet / 1000, {
			ease: FlxEase.cubeInOut,
			onComplete: function(twn:FlxTween)
			{
				remove(spr);
				spr.destroy();
			}
		});
		return spr;
	}

	public function addBehindGF(obj:FlxBasic)
	{
		insert(members.indexOf(gfGroup), obj);
	}
	public function addBehindBF(obj:FlxBasic)
	{
		insert(members.indexOf(boyfriendGroup), obj);
	}
	public function addBehindDad(obj:FlxBasic)
	{
		insert(members.indexOf(dadGroup), obj);
	}

	public function clearNotesBefore(time:Float)
	{
		// 数据层同步: 跳过窗口之前尚未实例化的行(它们不再需要生成)
		while (chartIdx < chartTimes.length && chartTimes[chartIdx] - 350 < time)
			chartIdx++;

		var i:Int = unspawnNotes.length - 1;
		while (i >= 0) {
			var daNote:Note = unspawnNotes[i];
			if(daNote.strumTime - 350 < time)
			{
				daNote.active = false;
				daNote.visible = false;
				daNote.ignoreNote = true;

				daNote.kill();
				unspawnNotes.remove(daNote);
				if (turboModeActive) removeTurboActiveNote(daNote);
				daNote.recycle();	// C1: 跳过的时间段音符也回收进池
			}
			--i;
		}

		i = notes.length - 1;
		while (i >= 0) {
			var daNote:Note = notes.members[i];
			if(daNote.strumTime - 350 < time)
			{
				daNote.active = false;
				daNote.visible = false;
				daNote.ignoreNote = true;
				invalidateNote(daNote);
			}
			--i;
		}
	}

	// fun fact: Dynamic Functions can be overriden by just doing this
	// `updateScore = function(miss:Bool = false) { ... }
	// its like if it was a variable but its just a function!
	// cool right? -Crow

	// ===== A7: 评分文本限频渲染 =====
	// 每次命中都直接写 scoreTxt.text 会触发 FlxText 全画布重光栅化+纹理上传(约 4 遍描边)。
	// 这里把"拼字符串"留在命中时, "写文本"挪到 update 里限频(80ms), 连打段不再逐 hit 重绘。
	var scoreTxtPending:String = '';
	var scoreTxtDirty:Bool = false;
	var scoreTxtCooldown:Float = 0;
	// B9: 时间文本按秒缓存 —— 秒数没变就不重拼 formatTime
	var lastTimeSec:Int = -9999;

	// ===== B: 每帧脚本同步的变更检测 =====
	// 原本每帧固定 7 轮跨脚本边界写入(5×setOnScripts + 2×callOnScripts), 每轮都遍历全部脚本;
	// 其中 botPlay 整首不变、cameraX/Y 在镜头静止时不变化, 白跑。
	var syncedDecStep:Float = Math.NEGATIVE_INFINITY;
	var syncedDecBeat:Float = Math.NEGATIVE_INFINITY;
	var syncedCamX:Float = Math.NEGATIVE_INFINITY;
	var syncedCamY:Float = Math.NEGATIVE_INFINITY;
	var syncedBotPlay:Bool = false;
	var scriptArgs:Array<Dynamic> = [0.0];	// 复用参数数组(免每帧两次小数组分配)

	// 1.0.4 兼容: 只按当前分数立即重写评分文本, 不触发 preUpdateScore/onUpdateScore
	public function updateScoreText():Void
	{
		if (scoreTxt == null) return;
		var str:String = CoolUtil.ratingText(ratingName);
		if(totalPlayed != 0)
		{
			var percent:Float = CoolUtil.floorDecimal(ratingPercent * 100, 2);
			str += ' (${percent}%) - ${CoolUtil.ratingText(ratingFC)}';
		}
		scoreTxtPending = '得分: ${songScore}'
		+ (!instakillOnMiss ? ' | 失误: ${songMisses}' : "")
		+ ' | 评价: ${str}\n';
		scoreTxtDirty = true;
		scoreTxtCooldown = 0;
		flushScoreText(0.2);
	}

	public dynamic function updateScore(miss:Bool = false)
	{
		var ret:Dynamic = callOnScripts('preUpdateScore', [miss], true);
		if (ret == LuaUtils.Function_Stop)
			return;

		var str:String = CoolUtil.ratingText(ratingName);
		if(totalPlayed != 0)
		{
			var percent:Float = CoolUtil.floorDecimal(ratingPercent * 100, 2);
			str += ' (${percent}%) - ${CoolUtil.ratingText(ratingFC)}';
		}

		var tempScore:String = '得分: ${songScore}'
		+ (!instakillOnMiss ? ' | 失误: ${songMisses}' : "")
		+ ' | 评价: ${str}';
		// "tempScore" variable is used to prevent another memory leak, just in case
		// "\n" here prevents the text from being cut off by beat zooms
		// A7: 先挂起, 由 update() 限频落盘(见 flushScoreText)
		scoreTxtPending = '${tempScore}\n';
		scoreTxtDirty = true;

		if (!miss && !cpuControlled)
			doScoreBop();

		callOnScripts('onUpdateScore', [miss]);
	}

	// A7: 由 update() 每帧调用, 限频把挂起的评分文本写出去
	function flushScoreText(elapsed:Float):Void
	{
		if (!scoreTxtDirty) return;
		scoreTxtCooldown -= elapsed;
		if (scoreTxtCooldown > 0) return;
		scoreTxtCooldown = 0.08;
		scoreTxtDirty = false;
		scoreTxt.text = scoreTxtPending;
	}

	public dynamic function fullComboFunction()
	{
		var sicks:Int = ratingsData[0].hits;
		var goods:Int = ratingsData[1].hits;
		var bads:Int = ratingsData[2].hits;
		var shits:Int = ratingsData[3].hits;

		ratingFC = "";
		if(songMisses == 0)
		{
			if (bads > 0 || shits > 0) ratingFC = 'FC';
			else if (goods > 0) ratingFC = 'GFC';
			else if (sicks > 0) ratingFC = 'SFC';
		}
		else {
			if (songMisses < 10) ratingFC = 'SDCB';
			else ratingFC = 'Clear';
		}
	}

	public function doScoreBop():Void {
		if(!ClientPrefs.data.scoreZoom)
			return;

		if(scoreTxtTween != null)
			scoreTxtTween.cancel();

		scoreTxt.scale.x = 1.075;
		scoreTxt.scale.y = 1.075;
		scoreTxtTween = FlxTween.tween(scoreTxt.scale, {x: 1, y: 1}, 0.2, {
			onComplete: function(twn:FlxTween) {
				scoreTxtTween = null;
			}
		});
	}

	public function setSongTime(time:Float)
	{
		if(time < 0) time = 0;

		FlxG.sound.music.pause();
		vocals.pause();
		opponentVocals.pause();

		FlxG.sound.music.time = time;
		#if FLX_PITCH FlxG.sound.music.pitch = playbackRate; #end
		FlxG.sound.music.play();

		if (Conductor.songPosition <= vocals.length)
		{
			vocals.time = time;
			opponentVocals.time = time;
			#if FLX_PITCH
			vocals.pitch = playbackRate;
			opponentVocals.pitch = playbackRate;
			#end
		}
		vocals.play();
		opponentVocals.play();
		Conductor.songPosition = time;
	}

	public function startNextDialogue() {
		dialogueCount++;
		callOnScripts('onNextDialogue', [dialogueCount]);
	}

	public function skipDialogue() {
		callOnScripts('onSkipDialogue', [dialogueCount]);
	}

	function startSong():Void
	{
		startingSong = false;

		var tPlayStart:Float = haxe.Timer.stamp();
		@:privateAccess
		FlxG.sound.playMusic(inst._sound, 1, false);
		#if FLX_PITCH FlxG.sound.music.pitch = playbackRate; #end
		FlxG.sound.music.onComplete = finishSong.bind();
		vocals.play();
		opponentVocals.play();
		var alignWallMs:Float = (haxe.Timer.stamp() - tPlayStart) * 1000;

		// A: 三条音轨是"依次" play() 的, 启动有先后差(本机实测 vocals 恒定落后 inst ~46ms)。
		// 不纠正的话整首人声慢半拍: 听感偏 + 玩家跟着人声打会整体偏晚(实测判定均差 -21ms)。
		// 起播后立刻按伴奏的真实位置对齐一次(此时人声源刚起, 不会听到跳变)。
		// 后端可能来不及报 position(读到 0), 那就用实测的启动耗时兜底。
		var alignTo:Float = FlxG.sound.music.time;
		if (alignTo <= 0) alignTo = alignWallMs;
		if (alignTo > 200) alignTo = 0;	// 异常值保护
		if (vocals.length > 0) vocals.time = alignTo;
		if (opponentVocals.length > 0) opponentVocals.time = alignTo;
		#if mobile
		backend.PerfProbe.log('[音画] 起播对齐 music=' + Math.round(alignTo)
			+ ' 实测启动差=' + Math.round(alignWallMs) + 'ms'
			+ ' vocals=' + Math.round(vocals.time) + ' opp=' + Math.round(opponentVocals.time));
		#end

		if(startOnTime > 0) setSongTime(startOnTime - 500);
		startOnTime = 0;

		if(paused) {
			//trace('Oopsie doopsie! Paused sound');
			FlxG.sound.music.pause();
			vocals.pause();
			opponentVocals.pause();
		}

		// Song duration in a float, useful for the time left feature
		songLength = FlxG.sound.music.length;
		FlxTween.tween(timeBar, {alpha: 1}, 0.5, {ease: FlxEase.circOut});
		FlxTween.tween(timeTxt, {alpha: 1}, 0.5, {ease: FlxEase.circOut});

		#if DISCORD_ALLOWED
		// Updating Discord Rich Presence (with Time Left)
		if(autoUpdateRPC) DiscordClient.changePresence(detailsText, SONG.song + " (" + storyDifficultyText + ")", iconP2.getCharacter(), true, songLength);
		#end
		setOnScripts('songLength', songLength);
		callOnScripts('onSongStart');
	}

	var debugNum:Int = 0;
	private var noteTypes:Array<String> = [];
	private var eventsPushed:Array<String> = [];
	private function generateSong(dataPath:String):Void
	{
		// 进歌起点: 停掉后台预载线程, 音频解码由主线程独占(避免 IO/CPU 竞争拖慢加载)
		backend.AudioPreload.cancel();
		backend.PerfProbe.loadMark('generateSong 开始');
		// FlxG.log.add(ChartParser.parse());
		songSpeed = PlayState.SONG.speed;
		songSpeedType = ClientPrefs.getGameplaySetting('scrolltype');
		switch(songSpeedType)
		{
			case "multiplicative":
				songSpeed = SONG.speed * ClientPrefs.getGameplaySetting('scrollspeed');
			case "constant":
				songSpeed = ClientPrefs.getGameplaySetting('scrollspeed');
		}

		var songData = SONG;
		Conductor.bpm = songData.bpm;

		curSong = songData.song;

		vocals = new FlxSound();
		opponentVocals = new FlxSound();
		// ===== B1 并行解码: 主线程只解 Inst, vocals 走后台线程纯解码 =====
		// Sound.fromFile 后台线程安全(#94 验证; 教训10: 不碰 Paths 全局缓存即可); 后台解不出的(嵌入资产)回退主线程原路径
		var bgMutex:sys.thread.Mutex = new sys.thread.Mutex();
		var bgDone:Bool = true;
		var bgStarted:Bool = false;
		var bgPlayer:openfl.media.Sound = null;
		var bgPlain:openfl.media.Sound = null;
		var bgOpp:openfl.media.Sound = null;
		if (songData.needsVoices)
		{
			var songKeyB1:String = Paths.formatToSongPath(songData.song);
			var playerPostfix:String = (boyfriend.vocalsFile == null || boyfriend.vocalsFile.length < 1) ? 'Player' : boyfriend.vocalsFile;
			var oppPostfix:String = (dad.vocalsFile == null || dad.vocalsFile.length < 1) ? 'Opponent' : dad.vocalsFile;
			var bgFiles:Array<String> = [];
			var bgRoles:Array<Int> = [];	// 0=玩家声 1=无后缀兜底 2=对手声
			var fP:String = Paths.songSoundFile(songKeyB1 + '/Voices-' + playerPostfix);
			if (fP != null) { bgFiles.push(fP); bgRoles.push(0); }
			else
			{
				var fPlain:String = Paths.songSoundFile(songKeyB1 + '/Voices');
				if (fPlain != null) { bgFiles.push(fPlain); bgRoles.push(1); }
			}
			var fO:String = Paths.songSoundFile(songKeyB1 + '/Voices-' + oppPostfix);
			if (fO != null) { bgFiles.push(fO); bgRoles.push(2); }

			if (bgFiles.length > 0)
			{
				bgStarted = true;
				bgDone = false;
				sys.thread.Thread.create(function() {
					for (i in 0...bgFiles.length)
					{
						var s:openfl.media.Sound = null;
						try { s = openfl.media.Sound.fromFile(bgFiles[i]); }
						catch (eBg:Dynamic) { s = null; }
						bgMutex.acquire();
						switch (bgRoles[i]) { case 0: bgPlayer = s; case 1: bgPlain = s; default: bgOpp = s; }
						bgMutex.release();
					}
					bgMutex.acquire();
					bgDone = true;
					bgMutex.release();
				});
			}
		}

		// Inst: 起后台线程解码(和谱面构建/脚本加载重叠), 主线程在 startCallback 前再 join 挂载
		inst = new FlxSound();
		var instKey:String = Paths.formatToSongPath(songData.song) + '/Inst';
		var preInst:openfl.media.Sound = null;
		#if (cpp && mobile)
		preInst = backend.AudioPreload.take('songs:$instKey');	// 选歌页预载命中就直接用
		#end
		if (preInst != null)
		{
			instBgStarted = true;
			instBgDone = true;
			instBgSound = preInst;
		}
		else
		{
			var instFilePath:String = Paths.songSoundFile(instKey);
			if (instFilePath != null)
			{
				instBgStarted = true;
				instBgDone = false;
				sys.thread.Thread.create(function() {
					var s:openfl.media.Sound = null;
					try { s = openfl.media.Sound.fromFile(instFilePath); }
					catch (eInst:Dynamic) { s = null; }
					instBgMutex.acquire();
					instBgSound = s;
					instBgDone = true;
					instBgMutex.release();
				});
			}
		}

		// 等 vocals 后台解码完再挂载(通常此刻已就绪); 槽位为空回退主线程 Paths.voices(嵌入资产/解析分歧)
		try
		{
			if (songData.needsVoices)
			{
				if (bgStarted)
				{
					while (true)
					{
						bgMutex.acquire();
						var d:Bool = bgDone;
						bgMutex.release();
						if (d) break;
						Sys.sleep(0.002);
					}
					bgMutex.acquire();
					var pv:openfl.media.Sound = bgPlayer != null ? bgPlayer : bgPlain;
					var ov:openfl.media.Sound = bgOpp;
					bgMutex.release();
					if (pv == null) pv = Paths.voices(songData.song, (boyfriend.vocalsFile == null || boyfriend.vocalsFile.length < 1) ? 'Player' : boyfriend.vocalsFile);
					vocals.loadEmbedded(pv != null ? pv : Paths.voices(songData.song));
					if (ov == null) ov = Paths.voices(songData.song, (dad.vocalsFile == null || dad.vocalsFile.length < 1) ? 'Opponent' : dad.vocalsFile);
					if (ov != null) opponentVocals.loadEmbedded(ov);
				}
				else
				{
					// 后台没活干(嵌入资产歌曲): 主线程原路径
					var playerVocals = Paths.voices(songData.song, (boyfriend.vocalsFile == null || boyfriend.vocalsFile.length < 1) ? 'Player' : boyfriend.vocalsFile);
					vocals.loadEmbedded(playerVocals != null ? playerVocals : Paths.voices(songData.song));
					var oppVocals = Paths.voices(songData.song, (dad.vocalsFile == null || dad.vocalsFile.length < 1) ? 'Opponent' : dad.vocalsFile);
					if(oppVocals != null) opponentVocals.loadEmbedded(oppVocals);
				}
			}
		}
		catch(e:Dynamic) {}

		#if FLX_PITCH
		vocals.pitch = playbackRate;
		opponentVocals.pitch = playbackRate;
		#end
		FlxG.sound.list.add(vocals);
		FlxG.sound.list.add(opponentVocals);

		FlxG.sound.list.add(inst);
		backend.PerfProbe.loadMark('inst/voices 解码完');

		notes = new NoteGroup();	// 按轨道分桶绘制, 同轨连续可复用 Flixel 批次
		noteGroup.add(notes);
		Note.resetCounters();	// C1 诊断: 每歌归零, 结束时的[池]日志只统计本歌
		Note.clearSkinResolveCache();	// 换歌: arrowSkin 可能变, 皮肤解析缓存重建
		backend.GhostTrail.reset();	// 残影缓存/池每歌清空, 防跨曲污染

		var noteData:Array<SwagSection>;

		// NEW SHIT
		noteData = songData.notes;
		opponentModeHasOpponentNotes = false;
		for (section in noteData)
			if (backend.OpponentModeLogic.hasOriginalOpponentNotes(section.mustHitSection, section.sectionNotes))
			{
				opponentModeHasOpponentNotes = true;
				break;
			}
		var file:String = Paths.json(songName + '/events');
		#if MODS_ALLOWED
		if (FileSystem.exists(Paths.modsJson(songName + '/events')) || FileSystem.exists(file))
		#else
		if (OpenFlAssets.exists(file))
		#end
		{
			var eventsData:Array<Dynamic> = Song.loadFromJson('events', songName).events;
			for (event in eventsData) //Event Notes
				for (i in 0...event[1].length)
					makeEvent(event, i);
		}
		backend.PerfProbe.loadMark('事件加载完');

		// ===== 窗口化谱面: 数据层平铺(不实例化 Note), 按时间排序后滚动生成 =====
		chartStepCrochet = Conductor.stepCrochet;	// 构建期快照(原版全量生成时即此值)
		for (section in noteData)
		{
			for (songNotes in section.sectionNotes)
			{
				var daStrumTime:Float = songNotes[0];
				var daNoteData:Int = Std.int(songNotes[1] % 4);
				var gottaHitNote:Bool = section.mustHitSection;
				if (songNotes[1] > 3) gottaHitNote = !section.mustHitSection;

				// 脚本功能: 游玩对手谱面 —— 互换谱面归属, 保留原方向/原位置, 让玩家直接操控左侧对手轨道
				var originalPlayerSide:Bool = gottaHitNote;
				gottaHitNote = backend.OpponentModeLogic.mapMustPress(originalPlayerSide,
					ClientPrefs.data.scriptFeaturesOpponentMode, opponentModeHasOpponentNotes);

				chartTimes.push(daStrumTime);
				chartDataI.push(daNoteData);
				chartPress.push(gottaHitNote);
				chartOrigPress.push(originalPlayerSide);
				chartSus.push(songNotes[2]);
				chartGf.push(section.gfSection && (songNotes[1] < 4));
				var nt:Dynamic = songNotes[3];
				if (!Std.isOfType(nt, String)) nt = ChartingState.noteTypeList[nt]; //Backward compatibility + compatibility with Week 7 charts
				chartType.push(nt);
				if (!noteTypes.contains(nt)) noteTypes.push(nt);
			}
		}
		backend.PerfProbe.loadMark('谱面平铺完');
		{
			var n:Int = chartTimes.length;
			var order:Array<Int> = new Array<Int>();
			for (i in 0...n) order.push(i);
			order.sort(function(a:Int, b:Int):Int {
				var ta:Float = chartTimes[a]; var tb:Float = chartTimes[b];
				return ta < tb ? -1 : (ta > tb ? 1 : 0);
			});
			var t2:Array<Float> = []; var d2:Array<Int> = []; var p2:Array<Bool> = []; var op2:Array<Bool> = [];
			var s2:Array<Float> = []; var g2:Array<Bool> = []; var ty2:Array<Dynamic> = [];
			for (i in 0...n) {
				var k:Int = order[i];
				t2.push(chartTimes[k]); d2.push(chartDataI[k]); p2.push(chartPress[k]); op2.push(chartOrigPress[k]);
				s2.push(chartSus[k]); g2.push(chartGf[k]); ty2.push(chartType[k]);
			}
			chartTimes = t2; chartDataI = d2; chartPress = p2; chartOrigPress = op2;
			chartSus = s2; chartGf = g2; chartType = ty2;
		}
		// 大规模谱面: 物化前做 Seiun Turbo 幽灵音符折叠(同轨同侧屏幕间距<4px 的普通 tap 合并为一个代表,
		// noteDensity 记录合并数; 命中/漏接按密度计数), 避免密集段把生成/绘制预算压垮后箭头整段消失。
		if (turboModeActive || chartTimes.length > TURBO_FOLD_MIN_NOTES)
			foldDenseChart();
		backend.PerfProbe.log('[谱面] 数据行=' + chartTimes.length + ' 窗口化生成开启');
		backend.PerfProbe.loadMark('谱面数据构建完');
		for (event in songData.events) //Event Notes
			for (i in 0...event[1].length)
				makeEvent(event, i);

		generatedMusic = true;
	}

	/**
	 * Seiun TurboDensity 的适配版: 同轨同侧、屏幕像素间距 < 4px 的普通 tap 折叠成一个代表,
	 * 密度记录在 chartDensity / Note.noteDensity 中。
	 * - 长按头/尾、GF 音符、自定义 noteType 不折叠(各自语义保持), 并切断该轨锚点;
	 * - 保留每组最早音符作代表(与 Seiun 一致), 密度上限 65536;
	 * - 只在大谱面(> TURBO_FOLD_MIN_NOTES 行)自动启用, 普通谱面行为不变。
	 */
	private function foldDenseChart():Void
	{
		var count:Int = chartTimes.length;
		if (count < 2) return;

		var effSpeed:Float = songSpeed / Math.max(0.0001, playbackRate);
		var rate:Float = 0.45 * effSpeed;	// 每个谱面毫秒在屏幕上的像素距离
		if (!(rate > 0)) rate = 0.45;

		var anchor:Array<Int> = [];
		var anchorTime:Array<Float> = [];
		for (i in 0...8)
		{
			anchor.push(-1);
			anchorTime.push(0);
		}

		var outTimes:Array<Float> = [];
		var outData:Array<Int> = [];
		var outPress:Array<Bool> = [];
		var outOrig:Array<Bool> = [];
		var outSus:Array<Float> = [];
		var outGf:Array<Bool> = [];
		var outType:Array<Dynamic> = [];
		var outDensity:Array<Int> = [];

		var merged:Int = 0;
		for (i in 0...count)
		{
			var t:Float = chartTimes[i];
			var lane:Int = Std.int(Math.abs(chartDataI[i])) % 4;
			var press:Bool = chartPress[i];
			var slot:Int = lane + (press ? 4 : 0);
			var sus:Float = chartSus[i];
			var typ:Dynamic = chartType[i];
			var gf:Bool = chartGf[i];
			var simple:Bool = !gf && (sus <= 0) && (typ == null || Std.string(typ) == '');

			if (simple)
			{
				var ai:Int = anchor[slot];
				if (ai >= 0)
				{
					var dt:Float = t - anchorTime[slot];
					if (dt <= 1.0 || (TURBO_FOLD_MIN_GAP_PX > 0 && dt * rate < TURBO_FOLD_MIN_GAP_PX))
					{
						if (outDensity[ai] < TURBO_FOLD_MAX_DENSITY)
						{
							outDensity[ai]++;
							merged++;
							continue;
						}
					}
				}
			}

			var oi:Int = outTimes.length;
			outTimes.push(t);
			outData.push(chartDataI[i]);
			outPress.push(press);
			outOrig.push(chartOrigPress[i]);
			outSus.push(sus);
			outGf.push(gf);
			outType.push(typ);
			outDensity.push(1);
			if (simple)
			{
				anchor[slot] = oi;
				anchorTime[slot] = t;
			}
			else
			{
				anchor[slot] = -1;
			}
		}

		chartTimes = outTimes;
		chartDataI = outData;
		chartPress = outPress;
		chartOrigPress = outOrig;
		chartSus = outSus;
		chartGf = outGf;
		chartType = outType;
		chartDensity = outDensity;
		chartWasTurboFolded = true;
		chartBotBulkPrefix = [0];
		for (i in 0...chartTimes.length)
		{
			var noteType:Dynamic = chartType[i];
			var bulkable:Bool = chartPress[i] && !chartGf[i] && chartSus[i] <= 0
				&& (noteType == null || Std.string(noteType) == '');
			var density:Int = bulkable ? chartDensity[i] : 0;
			chartBotBulkPrefix.push(chartBotBulkPrefix[i] + density);
		}
		if (noteLimit < 4096) noteLimit = 4096;
		backend.PerfProbe.log('[谱面] Turbo折叠: ' + count + ' -> ' + outDensity.length + ' 行, 合并 ' + merged + ' 个重叠 tap');
	}

	// 窗口化生成: 把数据行实例化为 Note(含 sustain 链) —— 逻辑=原全量构建的逐行版本
	function makeChartNote(idx:Int):Void
	{
		var daStrumTime:Float = chartTimes[idx];
		var daNoteData:Int = chartDataI[idx];
		var gottaHitNote:Bool = chartPress[idx];
		var origPlayerSide:Bool = chartOrigPress[idx];

		var oldNote:Note = null;
		if (unspawnNotes.length > 0)
			oldNote = unspawnNotes[unspawnNotes.length - 1];

		// C1: 从对象池取音符(池空时才 new), 避免每音符构造/销毁的 GC 抖动
		var swagNote:Note = Note.obtain(daStrumTime, daNoteData, oldNote);
		swagNote.mustPress = gottaHitNote;
		swagNote.originalMustPress = origPlayerSide;
		swagNote.sustainLength = chartSus[idx];
		swagNote.gfNote = chartGf[idx];
		swagNote.noteType = chartType[idx];
		swagNote.noteDensity = (chartDensity.length > idx) ? chartDensity[idx] : 1;
		swagNote.scrollFactor.set();

		unspawnNotes.push(swagNote);

		// 长按链改为分帧生成: 一行超长 hold 原本会在这里同步建 floorSus+1 个 Note, 一次建几千个直接卡死
		final susLength:Float = swagNote.sustainLength / chartStepCrochet;
		final floorSus:Int = Math.floor(susLength);

		if(floorSus > 0) {
			var totalPieces:Int = floorSus + 1;
			if (totalPieces > SUSTAIN_MAX_PIECES) totalPieces = SUSTAIN_MAX_PIECES;	// 极端长按保护: 超过部分截断
			// 常规长度长条(<=128 段)一次性同步建完整根链, 避免分帧时头先上场、段还没生成而漏接;
			// 只有超长变态长条(>128 段)才走分帧续建防单帧卡顿。
			if (totalPieces <= 128)
			{
				pendingHoldNote = swagNote;
				pendingHoldTime = daStrumTime;
				pendingHoldData = daNoteData;
				for (i in 0...totalPieces)
					makeChartSustain(i);
				pendingHoldNote = null;
			}
			else
			{
				pendingHoldNote = swagNote;
				pendingHoldTime = daStrumTime;
				pendingHoldData = daNoteData;
				pendingHoldTotal = totalPieces - 1;
				pendingHoldNext = 0;
			}
		}

		// mustPress 负责最终命中侧; 保留 normal 左右轨道与 middle-scroll 的布局。
		if (ClientPrefs.data.scriptFeaturesOpponentMode && ClientPrefs.data.middleScroll)
			swagNote.x += STRUM_X - STRUM_X_MIDDLESCROLL;
		var noteOnRightSide:Bool = backend.OpponentModeLogic.noteOnRightSide(swagNote.mustPress,
			ClientPrefs.data.scriptFeaturesOpponentMode, opponentModeHasOpponentNotes);
		if (noteOnRightSide)
		{
			swagNote.x += FlxG.width / 2; // general offset
		}
		else if(ClientPrefs.data.middleScroll && !ClientPrefs.data.scriptFeaturesOpponentMode)
		{
			swagNote.x += 310;
			if(daNoteData > 1) //Up and Right
			{
				swagNote.x += FlxG.width / 2 + 25;
			}
		}
	}

	// 长按 sustain 链的一小段(由 generation block 每帧限量子调用)
	function makeChartSustain(susNote:Int):Void
	{
		var swagNote:Note = pendingHoldNote;
		if (swagNote == null) return;

		// oldNote 必须是本长按链的上一段(第一段是主音符): 不能取 unspawnNotes 最后一个,
		// 因为队列每帧排序后最后一个可能是别的行/更晚的长按尾, 会接错 prevNote 链。
		var oldNote:Note = (swagNote.tail.length > 0) ? swagNote.tail[swagNote.tail.length - 1] : swagNote;

		var sustainNote:Note = Note.obtain(pendingHoldTime + (chartStepCrochet * susNote), pendingHoldData, oldNote, true);
		sustainNote.mustPress = swagNote.mustPress;
		sustainNote.originalMustPress = swagNote.originalMustPress;
		sustainNote.gfNote = swagNote.gfNote;
		sustainNote.noteType = swagNote.noteType;
		sustainNote.scrollFactor.set();
		sustainNote.parent = swagNote;
		unspawnNotes.push(sustainNote);
		swagNote.tail.push(sustainNote);

		sustainNote.correctionOffset = swagNote.height / 2;
		if(!PlayState.isPixelStage)
		{
			if(oldNote.isSustainNote)
			{
				var fh:Float = (oldNote.frameHeight > 0) ? oldNote.frameHeight : Note.SUSTAIN_SIZE;
				oldNote.scale.y *= Note.SUSTAIN_SIZE / fh;
				oldNote.scale.y /= playbackRate;
				oldNote.updateHitbox();
			}

			if(ClientPrefs.data.downScroll)
				sustainNote.correctionOffset = 0;
		}
		else if(oldNote.isSustainNote)
		{
			oldNote.scale.y /= playbackRate;
			oldNote.updateHitbox();
		}

		if (ClientPrefs.data.scriptFeaturesOpponentMode && ClientPrefs.data.middleScroll)
			sustainNote.x += STRUM_X - STRUM_X_MIDDLESCROLL;
		var noteOnRightSide:Bool = backend.OpponentModeLogic.noteOnRightSide(sustainNote.mustPress,
			ClientPrefs.data.scriptFeaturesOpponentMode, opponentModeHasOpponentNotes);
		if (noteOnRightSide) sustainNote.x += FlxG.width / 2;
		else if(ClientPrefs.data.middleScroll && !ClientPrefs.data.scriptFeaturesOpponentMode)
		{
			sustainNote.x += 310;
			if(pendingHoldData > 1) //Up and Right
				sustainNote.x += FlxG.width / 2 + 25;
		}
	}

	// called only once per different event (Used for precaching)
	function eventPushed(event:EventNote) {
		eventPushedUnique(event);
		if(eventsPushed.contains(event.event)) {
			return;
		}

		stagesFunc(function(stage:BaseStage) stage.eventPushed(event));
		eventsPushed.push(event.event);
	}

	// called by every event with the same name
	function eventPushedUnique(event:EventNote) {
		switch(event.event) {
			case "Change Character":
				var charType:Int = 0;
				switch(event.value1.toLowerCase()) {
					case 'gf' | 'girlfriend' | '1':
						charType = 2;
					case 'dad' | 'opponent' | '0':
						charType = 1;
					default:
						var val1:Int = Std.parseInt(event.value1);
						if(Math.isNaN(val1)) val1 = 0;
						charType = val1;
				}

				var newCharacter:String = event.value2;
				addCharacterToList(newCharacter, charType);

			case 'Play Sound':
				Paths.sound(event.value1); //Precache sound
		}
		stagesFunc(function(stage:BaseStage) stage.eventPushedUnique(event));
	}

	function eventEarlyTrigger(event:EventNote):Float {
		var returnedValue:Null<Float> = callOnScripts('eventEarlyTrigger', [event.event, event.value1, event.value2, event.strumTime], true, [], [0]);
		if(returnedValue != null && returnedValue != 0 && returnedValue != LuaUtils.Function_Continue) {
			return returnedValue;
		}

		switch(event.event) {
			case 'Kill Henchmen': //Better timing so that the kill sound matches the beat intended
				return 280; //Plays 280ms before the actual position
		}
		return 0;
	}

	public static function sortByTime(Obj1:Dynamic, Obj2:Dynamic):Int
		return FlxSort.byValues(FlxSort.ASCENDING, Obj1.strumTime, Obj2.strumTime);

	function makeEvent(event:Array<Dynamic>, i:Int)
	{
		var subEvent:EventNote = {
			strumTime: event[0] + ClientPrefs.data.noteOffset,
			event: event[1][i][0],
			value1: event[1][i][1],
			value2: event[1][i][2]
		};
		eventNotes.push(subEvent);
		eventPushed(subEvent);
		callOnScripts('onEventPushed', [subEvent.event, subEvent.value1 != null ? subEvent.value1 : '', subEvent.value2 != null ? subEvent.value2 : '', subEvent.strumTime]);
	}

	public var skipArrowStartTween:Bool = false; //for lua
	private function generateStaticArrows(player:Int):Void
	{
		// 对手谱面模式要把可控轨道留在屏幕左侧, 不沿用 middleScroll 的居中偏移。
		var strumLineX:Float = (ClientPrefs.data.middleScroll && !ClientPrefs.data.scriptFeaturesOpponentMode) ? STRUM_X_MIDDLESCROLL : STRUM_X;
		var strumLineY:Float = ClientPrefs.data.downScroll ? (FlxG.height - 150) : 50;
		// player=0 是原对手左侧, player=1 是原玩家右侧; 对手谱面模式改由玩家直接控制左侧。
		var isControlledSide:Bool = ClientPrefs.data.scriptFeaturesOpponentMode ? (player == 0) : (player == 1);
		for (i in 0...4)
		{
			// FlxG.log.add(i);
			var targetAlpha:Float = 1;
			if (!isControlledSide)
			{
				if(!ClientPrefs.data.opponentStrums) targetAlpha = 0;
				else if(ClientPrefs.data.middleScroll) targetAlpha = 0.35;
			}

			var babyArrow:StrumNote = new StrumNote(strumLineX, strumLineY, i, player);
			babyArrow.downScroll = ClientPrefs.data.downScroll;
			if (!isStoryMode && !skipArrowStartTween)
			{
				//babyArrow.y -= 10;
				babyArrow.alpha = 0;
				FlxTween.tween(babyArrow, {/*y: babyArrow.y + 10,*/ alpha: targetAlpha}, 1, {ease: FlxEase.circOut, startDelay: 0.5 + (0.2 * i)});
			}
			else
				babyArrow.alpha = targetAlpha;

			// 保留左右两组轨道的标准位置; 只有原版 middleScroll 布局才额外挪动原对手组。
			if (!ClientPrefs.data.scriptFeaturesOpponentMode && player < 1 && ClientPrefs.data.middleScroll)
			{
				babyArrow.x += 310;
				if(i > 1) { //Up and Right
					babyArrow.x += FlxG.width / 2 + 25;
				}
			}
			if (isControlledSide) playerStrums.add(babyArrow);
			else opponentStrums.add(babyArrow);

			strumLineNotes.add(babyArrow);
			babyArrow.postAddedToGroup();
		}
	}

	override function openSubState(SubState:FlxSubState)
	{
		stagesFunc(function(stage:BaseStage) stage.openSubState(SubState));
		if (paused)
		{
			if (FlxG.sound.music != null)
			{
				FlxG.sound.music.pause();
				vocals.pause();
				opponentVocals.pause();
			}
			FlxTimer.globalManager.forEach(function(tmr:FlxTimer) if(!tmr.finished) tmr.active = false);
			FlxTween.globalManager.forEach(function(twn:FlxTween) if(!twn.finished) twn.active = false);
		}

		super.openSubState(SubState);
	}

	override function closeSubState()
	{
		super.closeSubState();
		
		stagesFunc(function(stage:BaseStage) stage.closeSubState());
		if (paused)
		{
			if (FlxG.sound.music != null && !startingSong)
			{
				resyncVocals('resume');
			}
			FlxTimer.globalManager.forEach(function(tmr:FlxTimer) if(!tmr.finished) tmr.active = true);
			FlxTween.globalManager.forEach(function(twn:FlxTween) if(!twn.finished) twn.active = true);

			#if VIDEOS_ALLOWED
			if(videoSprite.length > 0)
			for(video in videoSprite)
				if(video.exists)
				video.paused = false;
			#end

			paused = false;
			callOnScripts('onResume');
			resetRPC(startTimer != null && startTimer.finished);
		}
	}

	override public function onFocus():Void
	{
		if (health > 0 && !paused) resetRPC(Conductor.songPosition > 0.0);
		super.onFocus();
	}

	override public function onFocusLost():Void
	{
		#if DISCORD_ALLOWED
		if (health > 0 && !paused && autoUpdateRPC) DiscordClient.changePresence(detailsPausedText, SONG.song + " (" + storyDifficultyText + ")", iconP2.getCharacter());
		#end

		super.onFocusLost();
	}

	// Updating Discord Rich Presence.
	public var autoUpdateRPC:Bool = true; //performance setting for custom RPC things
	function resetRPC(?showTime:Bool = false)
	{
		#if DISCORD_ALLOWED
		if(!autoUpdateRPC) return;

		if (showTime)
			DiscordClient.changePresence(detailsText, SONG.song + " (" + storyDifficultyText + ")", iconP2.getCharacter(), true, songLength - Conductor.songPosition - ClientPrefs.data.noteOffset);
		else
			DiscordClient.changePresence(detailsText, SONG.song + " (" + storyDifficultyText + ")", iconP2.getCharacter());
		#end
	}

	function resyncVocals(source:String = 'step'):Void
	{
		if(finishTimer != null) return;
		if (source == 'resume')
		{
			lastStepResyncWall = System.getTimer();
			stepHardJumpLatched = false;
		}

		// 诊断: 记录每次重同步的偏差, 用于验证"人声卡"是否由高频 resync 引起
		#if mobile
		resyncCount++;
		backend.PerfProbe.log('[音画] resync #' + resyncCount + ' source=' + source
			+ ' music=' + Math.round(FlxG.sound.music.time)
			+ ' song=' + Math.round(Conductor.songPosition)
			+ ' vocals=' + Math.round(vocals.time)
			+ ' opp=' + Math.round(opponentVocals.time));
		#end

		vocals.pause();
		opponentVocals.pause();

		FlxG.sound.music.play();
		#if FLX_PITCH FlxG.sound.music.pitch = playbackRate; #end
		Conductor.songPosition = FlxG.sound.music.time;
		if (Conductor.songPosition <= vocals.length)
		{
			vocals.time = Conductor.songPosition;
			#if FLX_PITCH vocals.pitch = playbackRate; #end
		}

		if (Conductor.songPosition <= opponentVocals.length)
		{
			opponentVocals.time = Conductor.songPosition;
			#if FLX_PITCH opponentVocals.pitch = playbackRate; #end
		}
		vocals.play();
		opponentVocals.play();
	}

	public var paused:Bool = false;
	public var canReset:Bool = true;
	var startedCountdown:Bool = false;
	var canPause:Bool = true;
	var freezeCamera:Bool = false;
	var allowDebugKeys:Bool = true;

	override public function update(elapsed:Float)
	{
		if (_camGlitchEffects.length > 0 || _spriteGlitchEffects.length > 0)
			updateGlitchEffects(elapsed);
		if(!inCutscene && !paused && !freezeCamera) {
			FlxG.camera.followLerp = 2.4 * cameraSpeed * playbackRate;
			if(!startingSong && !endingSong && boyfriend.getAnimationName().startsWith('idle')) {
				boyfriendIdleTime += elapsed;
				if(boyfriendIdleTime >= 0.15) { // Kind of a mercy thing for making the achievement easier to get as it's apparently frustrating to some playerss
					boyfriendIdled = true;
				}
			} else {
				boyfriendIdleTime = 0;
			}
		}
		else FlxG.camera.followLerp = 0;
		// B: 复用参数数组, 免每帧 [elapsed] 小数组分配
		scriptArgs[0] = elapsed;
		#if mobile
		var __updScr0:Float = backend.PerfProbe.enabled ? haxe.Timer.stamp() * 1000 : 0;
		#end
		callOnScripts('onUpdate', scriptArgs);
		#if mobile
		if (__updScr0 > 0) backend.PerfProbe.addScriptMs(haxe.Timer.stamp() * 1000 - __updScr0);	// D2: 脚本回调耗时归因
		#end

		var __phaseSuper0:Float = backend.PerfProbe.enabled ? haxe.Timer.stamp() * 1000 : 0;
		super.update(elapsed);
		if (__phaseSuper0 > 0) backend.PerfProbe.addUpdatePhaseMs(0, haxe.Timer.stamp() * 1000 - __phaseSuper0);
		splashBudget = SPLASH_FRAME_BUDGET;	// 每帧 splash 配额(Seiun SPLASH_FRAME_BUDGET)

		var __phasePre0:Float = backend.PerfProbe.enabled ? haxe.Timer.stamp() * 1000 : 0;

		// 评分弹出超时: 停手后淡出(连打时原地刷新; 暂停时 songPosition 冻结→弹出同步冻结)
		if (popupActive && Conductor.songPosition >= popupExpireAt)
			fadePopupAll();

		flushScoreText(elapsed);	// A7: 评分文本限频落盘

		// B: 值没变就不跨脚本边界写(暂停时这两个值完全冻结, 原本每帧仍要遍历所有脚本)
		if (curDecStep != syncedDecStep)
		{
			syncedDecStep = curDecStep;
			setOnScripts('curDecStep', curDecStep);
		}
		if (curDecBeat != syncedDecBeat)
		{
			syncedDecBeat = curDecBeat;
			setOnScripts('curDecBeat', curDecBeat);
		}

		if(botplayTxt != null && botplayTxt.visible) {
			botplaySine += 180 * elapsed;
			botplayTxt.alpha = 1 - Math.sin((Math.PI * botplaySine) / 180);
		}

		if (controls.PAUSE #if android || FlxG.android.justReleased.BACK #end && startedCountdown && canPause)
		{
			var ret:Dynamic = callOnScripts('onPause', null, true);
			if(ret != LuaUtils.Function_Stop) {
				openPauseMenu();
			}
		}

		if(!endingSong && !inCutscene && allowDebugKeys)
		{
			if (controls.justPressed('debug_1'))
				openChartEditor();
			else if (controls.justPressed('debug_2'))
				openCharacterEditor();
		}

		if (healthBar.bounds.max != null && health > healthBar.bounds.max)
			health = healthBar.bounds.max;

		updateIconsScale(elapsed);	// 动态钩子保留(mod 可覆盖); 引擎内 beat 弹跳已被图标挤压替代
		updateIconsPosition();
		updateIconsSquashFx(elapsed);

		// 平滑血条追踪: 普通模式沿用 smoothHealthBar 脚本公式; 对手模式血量可降到 0 以下,
		// 负的 health/smoothHealth 会把显示值反向推高到满条, 改用 Seiun 的显示血量线性收敛
		if (smoothHealthOn)
		{
			if (ClientPrefs.data.scriptFeaturesOpponentMode || health <= 0)
				smoothHealth += (health - smoothHealth) * Math.min(1, elapsed * 8 * playbackRate);
			else if (smoothHealth <= 0.001 || Math.isNaN(smoothHealth)) smoothHealth = health;
			else smoothHealth = FlxMath.lerp(smoothHealth, health, (health / smoothHealth) * (elapsed * 8) * playbackRate);
		}

		if (startedCountdown && !paused)
		{
			Conductor.songPosition += FlxG.elapsed * 1000 * playbackRate;

			// 音画对齐: 由"积分到 ±25ms 再硬贴"改为"每帧向音频时钟软收敛"。
			// 硬贴会形成锯齿(perf_log 实测 |drift| 被夹在 15~25ms 且 >25ms 样本为 0),
			// 而 stepHit 用 20ms 判据判重同步 → 持续触发 resyncVocals()(vocals.pause()+play()),
			// 听感就是人声每 ~1s 断一次。软收敛稳态误差 <5ms, 既不会触发 resync, 判定时钟也更贴音频。
			if (!startingSong && FlxG.sound.music != null && FlxG.sound.music.playing)
			{
				var audioPos:Float = FlxG.sound.music.time;
				var clockDiff:Float = audioPos - Conductor.songPosition;
				if (Math.abs(clockDiff) > 200)	// 大跳(seek/恢复/严重掉帧)才硬贴
					Conductor.songPosition = audioPos;
				else
					Conductor.songPosition += clockDiff * 0.15;	// 软收敛, 时间常数约 0.1s

				// 人声跟随: 三条音轨是依次 play() 的, 起播后实测人声会稳定领先 36ms
				// (perf_log: v=+36ms 从 34s 一直持续到 53s), 而 stepHit 的重同步判据是 120ms, 根本修不到。
				// 起播 10s 内按 35ms 判据修(起播偏差是常数), 之后只修 >70ms 的明显错位,
				// 并限制总修正次数 + 冷却, 避免后端 position 回报滞后时反复 seek 打断人声。
				vocalsFollowTimer += FlxG.elapsed;
				var vTol:Float = (Conductor.songPosition < 10000) ? VOCALS_FOLLOW_TOL : 70;
				var vCooldown:Float = (Conductor.songPosition < 10000) ? 0.5 : 2.0;
				if (vocalsFollowTimer >= vCooldown && vocalsFixCount < 16)
				{
					vocalsFollowTimer = 0;
					if (vocals != null && vocals.length > 0)
					{
						var vDiff:Float = vocals.time - audioPos;
						// 大跳(歌曲结束 music.time 归零/seek)不是漂移, 硬修会把结尾人声拽没
						if (Math.abs(vDiff) > 3000) vDiff = 0;
						if (Math.abs(vDiff) > vTol)
						{
							vocals.time = audioPos;
							vocalsFixCount++;
							if (vocalsFixCount <= 8) backend.PerfProbe.log('[音画] 人声跟随 修正=' + Math.round(vDiff) + 'ms');
						}
					}
					if (opponentVocals != null && opponentVocals.length > 0)
					{
						var oDiff:Float = opponentVocals.time - audioPos;
						if (Math.abs(oDiff) > vTol && Math.abs(oDiff) < 3000) opponentVocals.time = audioPos;
					}
				}

				// 人声看门狗: 模组事件/视频/音频焦点切换后可能出现"人声停在 0/停住, 伴奏还在播"
				// (perf_log: v 从 7ms 掉到 -35596 后每秒再掉 1s, 一直滑到 -180s)。
				// 仅靠上面的偏移修正修不回来(偏移 >3000ms 被当作跳变跳过), 这里直接把它拉回伴奏位置并续播。
				if (vocals != null && vocals.length > 0)
				{
					var stalled:Bool = !vocals.playing || (vocals.time < 1 && audioPos > 5000);
					if (stalled)
					{
						vocals.time = audioPos;
						vocals.play();
						if (vocalsFixCount <= 8)
						{
							vocalsFixCount++;
							backend.PerfProbe.log('[音画] 人声停滞, 已贴回伴奏 ' + Math.round(audioPos) + 'ms');
						}
					}
				}
			}
		}

		if (startingSong)
		{
			if (startedCountdown && Conductor.songPosition >= 0)
				startSong();
			else if(!startedCountdown)
				Conductor.songPosition = -Conductor.crochet * 5;
		}
		else if (!paused && updateTime)
		{
			var curTime:Float = Math.max(0, Conductor.songPosition - ClientPrefs.data.noteOffset);
			songPercent = (curTime / songLength);

			var songCalc:Float = (songLength - curTime);
			if(ClientPrefs.data.timeBarType == 'Time Elapsed') songCalc = curTime;

			var secondsTotal:Int = Math.floor(songCalc / 1000);
			if(secondsTotal < 0) secondsTotal = 0;

			// B9: 秒数没变就不重拼 formatTime/不写 .text
			if(ClientPrefs.data.timeBarType != 'Song Name' && secondsTotal != lastTimeSec)
			{
				lastTimeSec = secondsTotal;
				timeTxt.text = FlxStringUtil.formatTime(secondsTotal, false);
			}
		}

		if (camZooming)
		{
			FlxG.camera.zoom = FlxMath.lerp(defaultCamZoom, FlxG.camera.zoom, Math.exp(-elapsed * 3.125 * camZoomingDecay * playbackRate));
			camHUD.zoom = FlxMath.lerp(1, camHUD.zoom, Math.exp(-elapsed * 3.125 * camZoomingDecay * playbackRate));
		}

		// D4: 纯调试监视, 正式包无 debugger 时无意义
		#if debug
		FlxG.watch.addQuick("secShit", curSection);
		FlxG.watch.addQuick("beatShit", curBeat);
		FlxG.watch.addQuick("stepShit", curStep);
		#end

		// RESET = Quick Game Over Screen
		if (!ClientPrefs.data.noReset && controls.RESET && canReset && !inCutscene && startedCountdown && !endingSong)
		{
			health = 0;
			trace("RESET = True");
		}
		doDeathCheck();

		// 每帧先按实际受体几何/镜头缩放刷新屏外剔除距离与可见生成视野, 再算每轨三角函数缓存
		if (generatedMusic && startedCountdown)
		{
			refreshNoteCullRanges(elapsed);
			refreshLaneTrigCaches();
		}

		if (__phasePre0 > 0) backend.PerfProbe.addUpdatePhaseMs(1, haxe.Timer.stamp() * 1000 - __phasePre0);
		var __phaseChart0:Float = backend.PerfProbe.enabled ? haxe.Timer.stamp() * 1000 : 0;
		// ===== 谱面窗口化(移植 Seiun 思路): 可见视野内才物化 + 超期行直接跳过 + 实例化/入组/存活上限 =====
		// 长按链也受这里的每帧物化预算约束: 一行超长 hold 不会再一次性建几千个 Note
		// Turbo 谱面按时间有序: 二分越过整段过期数据, 避免落后时每帧逐行扫描/结算。
		// 与旧逐行过期路径等价: 所有过期数据都会被丢弃, 仅普通玩家 Tap 需要计入 Botplay 命中密度。
		if (generatedMusic && chartWasTurboFolded && cpuControlled && pendingHoldNote == null && chartBotBulkPrefix.length == chartTimes.length + 1
			&& chartIdx < chartTimes.length)
		{
			var overdueBefore:Float = Conductor.songPosition - CHART_OVERDUE_MS;
			var low:Int = chartIdx;
			var high:Int = chartTimes.length;
			while (low < high)
			{
				var mid:Int = low + Std.int((high - low) / 2);
				if (chartTimes[mid] < overdueBefore) low = mid + 1 else high = mid;
			}
			if (low > chartIdx)
			{
				var bulkDensity:Int = Std.int(chartBotBulkPrefix[low] - chartBotBulkPrefix[chartIdx]);
				if (bulkDensity > 0) addBotBulkHit(bulkDensity);
				chartIdx = low;
			}
		}
		// 预算按 60fps 设计速率折算：高帧率不再成倍放大每秒的物化量；低帧率保持设计上限
		var __fpsScale:Float = elapsed * 60;
		if (generatedMusic && (chartIdx < chartTimes.length || pendingHoldNote != null))
		{
			var __pxPerMs:Float = 0.45 * songSpeed / playbackRate;
			if (__pxPerMs < 0.0001) __pxPerMs = 0.0001;
			// 预生成只比可见视野再提前一点(物化上限 256 行/帧), 避免为 3 秒前的不可见音符
			// 构建/排序海量 unspawnNotes(密集谱面队列/排序曾经是掉帧源)。
			var __preTime:Float = _visHorizonMs + 750.0;
			if (__preTime < 500) __preTime = 500;
			var __filled:Int = 0;
			var __skipped:Int = 0;
			var __needsSort:Bool = false;
			// 不走“卡了反而多补”的正反馈：预算不随 elapsed 超上限放大
			var __refillBudget:Int = Std.int(Math.min(CHART_REFILL_CAP, Math.max(8, CHART_REFILL_CAP * __fpsScale)));
			// 稳帧: 本帧谱面物化只允许吃 CHART_PHASE_BUDGET_MS, 到点立即停手(下一帧继续补), 不再出现几十 ms 的长帧
			var __chartDeadline:Float = haxe.Timer.stamp() * 1000 + CHART_PHASE_BUDGET_MS;
			var __chartStopped:Bool = false;

			// 先续建上一行未完成的长按 sustain 链(每帧最多 __refillBudget 段)
			if (pendingHoldNote != null)
			{
				if (pendingHoldNext <= pendingHoldTotal) __needsSort = true;
				while (pendingHoldNext <= pendingHoldTotal && __filled < __refillBudget)
				{
					makeChartSustain(pendingHoldNext);
					pendingHoldNext++;
					__filled++;
					if ((__filled & 7) == 0 && haxe.Timer.stamp() * 1000 >= __chartDeadline)
					{
						__chartStopped = true;
						break;
					}
				}
				if (pendingHoldNext > pendingHoldTotal)
					pendingHoldNote = null;
			}

			// 长按链没建完时先不生成后续谱面行, 保持 prevNote/tail 链顺序, 也避免超大 hold 把队列撑爆
			if (pendingHoldNote == null && !__chartStopped)
			{
				while (chartIdx < chartTimes.length)
				{
					var __t:Float = chartTimes[chartIdx];
					if (__t < Conductor.songPosition - CHART_OVERDUE_MS)
					{
						// Botplay 的进度承诺: 被超期跳过的普通玩家 tap 直接按最高评价计入,
						// 否则密集段后 combo/命中数与实际谱面脱节(Seiun bulkSettleNote 的简化版)。
						if (cpuControlled && chartPress[chartIdx] && !chartGf[chartIdx] && chartSus[chartIdx] <= 0)
						{
							var __skipType:Dynamic = chartType[chartIdx];
							if (__skipType == null || Std.string(__skipType) == '')
							{
								var __skipDen:Int = (chartDensity.length > chartIdx) ? chartDensity[chartIdx] : 1;
								addBotBulkHit(__skipDen);
							}
						}
						// 生成器落后/极端谱面: 这行已经不可能正常打, 数据层直接跳过(不 new Note, 不排序, 不入组)
						chartIdx++;
						__skipped++;
						if ((__skipped & 63) == 0 && haxe.Timer.stamp() * 1000 >= __chartDeadline) break;
						if (__skipped >= 4096) break;	// 每帧跳过上限, 防一次性扫 40 万行
						continue;
					}
					if (__t - Conductor.songPosition >= __preTime) break;
					makeChartNote(chartIdx);
					chartIdx++;
					__filled++;
					if (pendingHoldNote != null) __needsSort = true;
					if (pendingHoldNote != null || __filled >= __refillBudget) break;
					// 预算: 每行都查(单行物化在密集谱不便宜, 按 8 行查会把 deadline 形同虚设)。
					// 800ms 内的行是游玩必需, 无数量上限(数量由谱面密度×帧时长天然限定), 预算只限更远的预生成;
					// 上轮给保底加 32 行上限把追赶速度卡死, 落后 2 秒后全走过期批量计数 → 箭头全消失, 教训。
					if (haxe.Timer.stamp() * 1000 >= __chartDeadline
						&& __t - Conductor.songPosition > 800) break;
				}
			}
			// 只有生成过长按链/发生乱序时才需要排序；普通按时间推进的谱面行本来就是有序的
			if (__filled > 0 && __needsSort) unspawnNotes.sort(sortByTime);
		}

		// unspawnNotes 里超期的行(被上限挡住没来得及物化的)整批丢弃, 不让队列/排序无限膨胀
		// 长按链还在生成时不能丢, 否则 pendingHoldNote 指向的父 Note 会被回收复用
		if (unspawnNotes.length > 0 && pendingHoldNote == null)
		{
			var __drop:Int = 0;
			while (__drop < unspawnNotes.length && unspawnNotes[__drop].strumTime < Conductor.songPosition - CHART_OVERDUE_MS)
				__drop++;
			if (__drop > 0)
			{
				for (__di in 0...__drop)
				{
					var __dropNote:Note = unspawnNotes[__di];
					if (canBotBulkCountNote(__dropNote) && !__dropNote.wasGoodHit)
						addBotBulkHit((__dropNote.noteDensity > 0) ? __dropNote.noteDensity : 1);
					__dropNote.recycle();
				}
				unspawnNotes.splice(0, __drop);
			}
		}

		if (unspawnNotes[0] != null && pendingHoldNote == null)
		{
			var __time:Float = spawnTime * playbackRate;
			if(songSpeed < 1) __time /= songSpeed;
			if(unspawnNotes[0].multSpeed < 1) __time /= unspawnNotes[0].multSpeed;
			// 可见视野: 由 refreshNoteCullRanges 按真实受体几何/镜头缩放推导
			if (_visHorizonMs > 0 && __time > _visHorizonMs) __time = _visHorizonMs;

			var __spawned:Int = 0;
			var __unspawnCount:Int = unspawnNotes.length;
			var __spawnBudget:Int = Std.int(Math.min(NOTE_SPAWN_BUDGET, Math.max(8, NOTE_SPAWN_BUDGET * __fpsScale)));
			// 临近判定线的音符强制给额外名额，保证操作手感不被生成预算饿死
			var __hardDeadline:Float = Conductor.songPosition + Conductor.safeZoneOffset;
			var __hardExtra:Int = Std.int(Math.min(NOTE_SPAWN_BUDGET, Math.max(8, NOTE_SPAWN_BUDGET * __fpsScale)));
			while (__spawned < __unspawnCount
				&& notes.length < noteLimit
				&& (__spawned < __spawnBudget
					|| (unspawnNotes[__spawned].strumTime <= __hardDeadline && __spawned < __spawnBudget + __hardExtra))
				&& unspawnNotes[__spawned].strumTime - Conductor.songPosition < __time)
			{
				var dunceNote:Note = unspawnNotes[__spawned];
				notes.addFast(dunceNote);	// Seiun 式 O(1) 追加, 免 add() 的 indexOf/getFirstNull O(n) 扫描
				if (turboModeActive) addTurboActiveNote(dunceNote);
				dunceNote.spawned = true;
				var __noteIdx:Int = noteIndexFast(dunceNote);

				// 稳帧: 没有脚本监听 onSpawnNote 时不再逐音符派发(密集段每帧几百上千行, 每次 Lua/HScript 查表都很贵)
				if (_spawnNoteHasLua || _spawnNoteHasHScript)
				{
					#if LUA_ALLOWED
					if (_spawnNoteHasLua && luaArray.length > 0)
					#end
					callOnLuas('onSpawnNote', [__noteIdx, dunceNote.noteData, dunceNote.noteType, dunceNote.isSustainNote, dunceNote.strumTime]);
					if (_spawnNoteHasHScript)
						callOnHScript('onSpawnNote', [dunceNote]);
				}
				__spawned++;
			}
			// 一次移除本帧生成的前缀，避免每生成一个音符都 splice 一次 O(n) 搬移
			if (__spawned > 0) unspawnNotes.splice(0, __spawned);
		}
		if (__phaseChart0 > 0) backend.PerfProbe.addUpdatePhaseMs(2, haxe.Timer.stamp() * 1000 - __phaseChart0);
		if (backend.PerfProbe.enabled)
			backend.PerfProbe.noteCounts(notes != null ? notes.length : 0, unspawnNotes != null ? unspawnNotes.length : 0);

		// 异步判定基准: songPosition 本帧推进/软对齐完成后记一次引擎时刻, 并喂判定钟
		if (ClientPrefs.data.asyncJudgement)
		{
			asyncSyncWall = System.getTimer();
			if (FlxG.sound.music != null && FlxG.sound.music.playing && !paused)
				judgeClock.sample(asyncSyncWall, FlxG.sound.music.time, playbackRate);
		}

		if (generatedMusic)
		{
			var __phasePost0:Float = backend.PerfProbe.enabled ? haxe.Timer.stamp() * 1000 : 0;
			if(!inCutscene)
			{
				if(!cpuControlled)
					keysCheck();
				else
					playerDance();

				if(notes.length > 0)
				{
					#if mobile
					var __noteT0:Float = backend.PerfProbe.enabled ? haxe.Timer.stamp() * 1000 : 0;	// D2: 音符循环耗时单独计时
					#end
					// B3: 手写循环替代 forEachAlive(闭包) —— 每帧省两个闭包分配与回调间接开销
					// 语义对齐 flixel: 遍历 members 活元素; 回收采用 swap-remove, 当前元素被移走时
					// 尾部元素会填进同一槽位, 因此不推进下标(Seiun 的 activeNotes 同款补偿)。
					var noteMembers:Array<Note> = notes.members;
					if(startedCountdown)
					{
						var fakeCrochet:Float = (60 / SONG.bpm) * 1000;
						_frameBotHits = 0;
						_frameOppHits = 0;
						resetBotGateArrays();
						var __noScripts:Bool = hasNoScripts();
						_noteSortNeedsValidation = !__noScripts;
						if (turboModeActive && !__noScripts) _turboActiveNeedsRebuild = true;
						for (__lane in 0..._noteSortCount.length) _noteSortCount[__lane] = 0;
						var __ni:Int = 0;
						var __turboFastPath:Bool = turboModeActive && __noScripts;
						if (__turboFastPath && _turboActiveNeedsRebuild)
						{
							rebuildTurboActiveNotes();
							_turboActiveNeedsRebuild = false;
						}
						while (__ni < (__turboFastPath ? _turboActiveNotes.length : notes.length))
						{
							var daNote:Note = __turboFastPath ? _turboActiveNotes[__ni] : noteMembers[__ni];
							var __lenBefore:Int = notes.length;
							var __activeLenBefore:Int = __turboFastPath ? _turboActiveNotes.length : -1;
							if (daNote == null || !daNote.alive)
							{
								if (__turboFastPath) removeTurboActiveAt(__ni);
								if (!__turboFastPath) __ni++;
								continue;
							}
							// 已剔除音符: 只做廉价的"该恢复了没"检查, 不进完整更新(密集段 2000+ 音符大头在这)。
							// __back = 判定线到音符的当前距离; 距离仍大于剔除线 = 还该睡; 否则恢复走正常路径。
							if (daNote.culled)
							{
								var __dist:Float = (Conductor.songPosition - daNote.strumTime) * 0.45
									* (songSpeed / playbackRate) * daNote.multSpeed;
								if (__dist < 0) __dist = -__dist;
								if (__dist > (daNote.mustPress ? _cullDistPlayer : _cullDistOpponent)
									&& Conductor.songPosition <= noteKillOffset + daNote.strumTime)
								{
									if (!__turboFastPath) __ni++;
									continue;
								}
								daNote.culled = false;
								daNote.visible = true;
								daNote.active = true;
							}
							updateDaNote(daNote, fakeCrochet);
							if (notes.length != __lenBefore) _noteSortNeedsValidation = true;
							queueNoteForSort(daNote, noteMembers);
							if (__turboFastPath
								? (_turboActiveNotes.length == __activeLenBefore && __ni < _turboActiveNotes.length && _turboActiveNotes[__ni] == daNote)
								: (notes.length == __lenBefore && __ni < notes.length && noteMembers[__ni] == daNote))
								__ni++;
						}
						// 每帧只对被剔除后的可见音符排序(新生成/换位后仍保持绘制层次)
						fasterNoteSort(ClientPrefs.data.downScroll ? FlxSort.ASCENDING : FlxSort.DESCENDING);
					}
					else
					{
						for (i in 0...notes.length)
						{
							var daNote:Note = noteMembers[i];
							if(daNote == null || !daNote.alive) continue;
							daNote.canBeHit = false;
							daNote.wasGoodHit = false;
						}
					}
					#if mobile
					if (__noteT0 > 0) backend.PerfProbe.addNoteMs(haxe.Timer.stamp() * 1000 - __noteT0);
					#end
				}
				// Botplay: 本帧所有命中共享一次评价/连击弹窗刷新(避免每音符重建弹窗与 tween)
				if (_botPopupDirty) flushBotPopup();
			}
			checkEventNote();
			if (__phasePost0 > 0) backend.PerfProbe.addUpdatePhaseMs(3, haxe.Timer.stamp() * 1000 - __phasePost0);
		}

		#if debug
		if(!endingSong && !startingSong) {
			if (FlxG.keys.justPressed.ONE) {
				KillNotes();
				FlxG.sound.music.onComplete();
			}
			if(FlxG.keys.justPressed.TWO) { //Go 10 seconds into the future :O
				setSongTime(Conductor.songPosition + 10000);
				clearNotesBefore(Conductor.songPosition);
			}
		}
		#end

		// B: 变更检测 —— 镜头静止/机器人开关不变时不再每帧遍历所有脚本写全局
		if (camFollow.x != syncedCamX)
		{
			syncedCamX = camFollow.x;
			setOnScripts('cameraX', camFollow.x);
		}
		if (camFollow.y != syncedCamY)
		{
			syncedCamY = camFollow.y;
			setOnScripts('cameraY', camFollow.y);
		}
		if (cpuControlled != syncedBotPlay)
		{
			syncedBotPlay = cpuControlled;
			setOnScripts('botPlay', cpuControlled);
		}
		// 刷新 onSpawnNote 监听状态(脚本可能运行中注册/移除); 无监听时物化循环可整段跳过脚本派发
		refreshSpawnNoteListeners();
		scriptArgs[0] = elapsed;
		#if mobile
		var __postScr0:Float = backend.PerfProbe.enabled ? haxe.Timer.stamp() * 1000 : 0;
		#end
		callOnScripts('onUpdatePost', scriptArgs);
		#if mobile
		if (__postScr0 > 0) backend.PerfProbe.addScriptMs(haxe.Timer.stamp() * 1000 - __postScr0);	// D2: 脚本回调耗时归因
		#end

		// 低频全扫描补空帧: 自定义事件/脚本会在打歌中途新建精灵; 放在 update 最末尾,
		// 保证本帧新建的精灵在绘制之前被补上空帧(只在开局扫一次挡不住中途新增的)
		if (++sanitizeTimer >= 90)
		{
			sanitizeTimer = 0;
			sanitizeSprites();
		}
	}

	// Health icon updaters
	public dynamic function updateIconsScale(elapsed:Float)
	{
		// 原版 beat 弹跳已被图标挤压(updateIconsSquashFx)替代; 保留动态钩子供 mod 脚本覆盖
	}

	public dynamic function updateIconsPosition()
	{
		var iconOffset:Int = 26;
		iconP1.x = healthBar.barCenter + (150 * iconP1.scale.x - 150) / 2 - iconOffset;
		iconP2.x = healthBar.barCenter - (150 * iconP2.scale.x) / 2 - iconOffset * 2;
	}

	// ===== 图标挤压: 源码移植挤压.lua =====

	function startIconSquash(idx:Int, a:Float, f:Float, d:Float, sw:Float, rot:Float, rotF:Float, rest:Float):Void
	{
		iconSquashAmp[idx] = a; iconSquashFreq[idx] = f; iconSquashDamp[idx] = d;
		iconSwingAmp[idx] = sw; iconRotAmp[idx] = rot; iconRotFreq[idx] = rotF;
		iconRestOffset[idx] = rest;
		iconIsSquashing[idx] = true;
		iconSquashT[idx] = 0;
	}

	function startIconSquashByHp(idx:Int):Void
	{
		// 玩家血量 0-100; 对手血量与玩家互补(玩家 100% = 对手 0%), 档位按各自血量取
		var hp:Float = (idx == 0) ? health * 50 : 100 - health * 50;
		if (hp > 80) startIconSquash(idx, 0.35, 22, 5, 0, 12, 14, -3);
		else if (hp < 20) startIconSquash(idx, 0.50, 5, 12, 1.5, 0, 0, 7);
		else startIconSquash(idx, 0.30, 18, 7, 0, 0, 0, 0);
	}

	function resetIconsSquash():Void
	{
		iconP1.scale.set(1, 1);
		iconP1.angle = 0;
		iconP1.y = iconBaseY1 + iconCurRestOffset[0];
		iconP2.scale.set(1, 1);
		iconP2.angle = 0;
		iconP2.y = iconBaseY2 + iconCurRestOffset[1];
	}

	// 在 updateIconsPosition 之后调用: x 已被原版定位重置, swing 直接叠加不累积
	public dynamic function updateIconsSquashFx(elapsed:Float):Void
	{
		// 基准懒抓(首帧所有初始化已完成, scale=1)
		if (iconBaseH1 <= 0)
		{
			iconBaseY1 = iconP1.y; iconBaseH1 = iconP1.height;
			iconBaseY2 = iconP2.y; iconBaseH2 = iconP2.height;
		}

		if (iconIsMissed)
		{
			// miss 静止期间持续检查血量, 玩家血量掉破 20% 立刻解除
			if (health * 50 < 20) { iconIsMissed = false; startIconSquashByHp(0); startIconSquashByHp(1); }
			else
			{
				iconP1.scale.set(1, 1); iconP1.angle = 0; iconP1.y = iconBaseY1;
				iconP2.scale.set(1, 1); iconP2.angle = 0; iconP2.y = iconBaseY2;
				return;
			}
		}

		// B5: 两次直接调用替代每帧 [iconP1, iconP2] 数组分配
		applyIconSquash(iconP1, 0, elapsed, iconBaseY1, iconBaseH1);
		applyIconSquash(iconP2, 1, elapsed, iconBaseY2, iconBaseH2);
	}

	// 单个血条图标的挤压/静止偏移计算(从 updateIconsSquashFx 的循环体拆出)
	function applyIconSquash(spr:FlxSprite, i:Int, elapsed:Float, baseY:Float, baseH:Float):Void
	{
		// 静止偏移缓动(低血下坠/满血上浮), 两组各自独立
		iconCurRestOffset[i] += (iconRestOffset[i] - iconCurRestOffset[i]) * Math.min(1, 6 * elapsed);

		if (!iconIsSquashing[i])
		{
			spr.scale.set(1, 1); spr.angle = 0;
			spr.y = baseY + iconCurRestOffset[i];
			return;
		}

		iconSquashT[i] += elapsed;
		var env:Float = Math.exp(-iconSquashDamp[i] * iconSquashT[i]);
		var osc:Float = Math.cos(iconSquashFreq[i] * iconSquashT[i]);
		var mult:Float = 1 - iconSquashAmp[i] * env * osc;

		var off:Float = baseH * (1 - mult) * 0.5;
		var swing:Float = (iconSwingAmp[i] > 0) ? Math.sin(iconSquashT[i] * 80) * iconSwingAmp[i] * env : 0;
		var rot:Float = (iconRotAmp[i] > 0) ? Math.sin(iconSquashT[i] * iconRotFreq[i]) * iconRotAmp[i] * env : 0;

		spr.scale.set(1, mult);
		spr.updateHitbox();
		spr.x += swing;
		spr.y = baseY + off + iconCurRestOffset[i];
		spr.angle = (i == 0) ? rot : -rot;	// 角度对称

		if (env < 0.01)
		{
			iconIsSquashing[i] = false;
			spr.scale.set(1, 1); spr.angle = 0;
		}
	}

	var iconsAnimations:Bool = true;
	function set_health(value:Float):Float // You can alter how icon animations work here
	{
		// 血量始终夹在血条范围内: 对手模式下玩家命中会减血, 不夹下限会出现负血量,
		// 血条早就满格但对手推条要先把负血量补回 0, 低倍率看起来就像不推条。
		var minHealth:Float = (healthBar != null && healthBar.bounds != null) ? healthBar.bounds.min : 0;
		var maxHealth:Float = (healthBar != null && healthBar.bounds != null) ? healthBar.bounds.max : 2;
		if (value < minHealth) value = minHealth;
		if (value > maxHealth) value = maxHealth;

		if(!iconsAnimations || healthBar == null || !healthBar.enabled || healthBar.valueFunction == null)
		{
			health = value;
			return health;
		}

		// update health bar
		health = value;
		var newPercent:Null<Float> = FlxMath.remapToRange(FlxMath.bound(healthBar.valueFunction(), healthBar.bounds.min, healthBar.bounds.max), healthBar.bounds.min, healthBar.bounds.max, 0, 100);
		healthBar.percent = (newPercent != null ? newPercent : 0);

		// 三态图标(阶段 O): 领先(>80%) / 落后(<20%) / 正常;
		// 图标只有 2 帧时 setIconState 会自动退回"正常", 与老行为一致。
		iconP1.setIconState((healthBar.percent > 80) ? 2 : ((healthBar.percent < 20) ? 1 : 0));
		iconP2.setIconState((healthBar.percent < 20) ? 2 : ((healthBar.percent > 80) ? 1 : 0));
		return health;
	}

	function openPauseMenu()
	{
		FlxG.camera.followLerp = 0;
		persistentUpdate = false;
		persistentDraw = true;
		paused = true;

		#if VIDEOS_ALLOWED
		if(videoSprite.length > 0)
			for(video in videoSprite)
				if(video.exists)
					video.paused = true;
		#end

		if(FlxG.sound.music != null) {
			FlxG.sound.music.pause();
			vocals.pause();
			opponentVocals.pause();
		}
		if(!cpuControlled)
		{
			for (note in playerStrums)
				if(note.animation.curAnim != null && note.animation.curAnim.name != 'static')
				{
					note.playAnim('static');
					note.resetAnim = 0;
				}
		}
		openSubState(new PauseSubState());

		#if DISCORD_ALLOWED
		if(autoUpdateRPC) DiscordClient.changePresence(detailsPausedText, SONG.song + " (" + storyDifficultyText + ")", iconP2.getCharacter());
		#end
	}

	public function openChartEditor()
	{
		FlxG.camera.followLerp = 0;
		persistentUpdate = false;
		paused = true;
		if(FlxG.sound.music != null)
			FlxG.sound.music.stop();
		chartingMode = true;

		#if DISCORD_ALLOWED
		DiscordClient.changePresence("Chart Editor", null, null, true);
		DiscordClient.resetClientID();
		#end

		MusicBeatState.switchState(new ChartingState());
	}

	function openCharacterEditor()
	{
		FlxG.camera.followLerp = 0;
		persistentUpdate = false;
		paused = true;
		if(FlxG.sound.music != null)
			FlxG.sound.music.stop();
		#if DISCORD_ALLOWED DiscordClient.resetClientID(); #end
		MusicBeatState.switchState(new CharacterEditorState(SONG.player2));
	}

	public var isDead:Bool = false; //Don't mess with this on Lua!!!
	function doDeathCheck(?skipHealthCheck:Bool = false) {
		if (((skipHealthCheck && instakillOnMiss) || (ClientPrefs.data.scriptFeaturesOpponentMode ? health >= 2 : health <= 0)) && !practiceMode && !isDead)
		{
			var ret:Dynamic = callOnScripts('onGameOver', null, true);
			if(ret != LuaUtils.Function_Stop) {
				FlxG.animationTimeScale = 1;
				// SeiunEngine: GameOverSubstate always uses boyfriend (bf-dead).
				if (boyfriend != null) boyfriend.stunned = true;
				GameOverSubstate.deathSourceX = boyfriend.getScreenPosition().x;
				GameOverSubstate.deathSourceY = boyfriend.getScreenPosition().y;
				GameOverSubstate.deathSourceOffsetX = boyfriend.positionArray[0];
				GameOverSubstate.deathSourceOffsetY = boyfriend.positionArray[1];
				GameOverSubstate.deathSourceValid = true;
				GameOverSubstate.deathCharacterOverride = '';
				deathCounter++;

				paused = true;

				vocals.stop();
				opponentVocals.stop();
				FlxG.sound.music.stop();

				persistentUpdate = false;
				persistentDraw = false;
				FlxTimer.globalManager.clear();
				FlxTween.globalManager.clear();
				#if LUA_ALLOWED
				modchartTimers.clear();
				modchartTweens.clear();
				#end

				#if VIDEOS_ALLOWED
				if(videoSprite.length > 0)
					for(video in videoSprite)
						removeVideoSprite(video);
				#end

				openSubState(new GameOverSubstate());

				// MusicBeatState.switchState(new GameOverState(boyfriend.getScreenPosition().x, boyfriend.getScreenPosition().y));

				#if DISCORD_ALLOWED
				// Game Over doesn't get his its variable because it's only used here
				if(autoUpdateRPC) DiscordClient.changePresence("Game Over - " + detailsText, SONG.song + " (" + storyDifficultyText + ")", iconP2.getCharacter());
				#end
				isDead = true;
				return true;
			}
		}
		return false;
	}

	// 事件索引推进: 与谱面窗口化同模式, 事件多时避免每帧 shift 搬移 O(n)
	public function checkEventNote() {
		while(evtIdx < eventNotes.length) {
			var leStrumTime:Float = eventNotes[evtIdx].strumTime;
			if(Conductor.songPosition < leStrumTime) {
				return;
			}

			var value1:String = '';
			if(eventNotes[evtIdx].value1 != null)
				value1 = eventNotes[evtIdx].value1;

			var value2:String = '';
			if(eventNotes[evtIdx].value2 != null)
				value2 = eventNotes[evtIdx].value2;

			triggerEvent(eventNotes[evtIdx].event, value1, value2, leStrumTime);
			evtIdx++;
		}
	}

	public function triggerEvent(eventName:String, value1:String, value2:String, strumTime:Float) {
		// C: 事件打点 —— 用于把打歌中的大冻结/尖帧和具体事件对上
		// D3: 原假设"每首只有个位数到几十个"被曲3 打脸(1.4 万条); 改为 PerfProbe 侧限流+按秒聚合
		#if mobile
		backend.PerfProbe.eventMarker(eventName, value1, value2, strumTime);
		#end
		var flValue1:Null<Float> = Std.parseFloat(value1);
		var flValue2:Null<Float> = Std.parseFloat(value2);
		if(Math.isNaN(flValue1)) flValue1 = null;
		if(Math.isNaN(flValue2)) flValue2 = null;

		switch(eventName) {
			case 'Hey!':
				var value:Int = 2;
				switch(value1.toLowerCase().trim()) {
					case 'bf' | 'boyfriend' | '0':
						value = 0;
					case 'gf' | 'girlfriend' | '1':
						value = 1;
				}

				if(flValue2 == null || flValue2 <= 0) flValue2 = 0.6;

				if(value != 0) {
					if(dad.curCharacter.startsWith('gf')) { //Tutorial GF is actually Dad! The GF is an imposter!! ding ding ding ding ding ding ding, dindinding, end my suffering
						dad.playAnim('cheer', true);
						dad.specialAnim = true;
						dad.heyTimer = flValue2;
					} else if (gf != null) {
						gf.playAnim('cheer', true);
						gf.specialAnim = true;
						gf.heyTimer = flValue2;
					}
				}
				if(value != 1) {
					boyfriend.playAnim('hey', true);
					boyfriend.specialAnim = true;
					boyfriend.heyTimer = flValue2;
				}

			case 'Set GF Speed':
				if(flValue1 == null || flValue1 < 1) flValue1 = 1;
				gfSpeed = Math.round(flValue1);

			case 'Add Camera Zoom':
				if(ClientPrefs.data.camZooms && FlxG.camera.zoom < 1.35) {
					if(flValue1 == null) flValue1 = 0.015;
					if(flValue2 == null) flValue2 = 0.03;

					FlxG.camera.zoom += flValue1;
					camHUD.zoom += flValue2;
				}

			case 'Play Animation':
				//trace('Anim to play: ' + value1);
				var char:Character = dad;
				switch(value2.toLowerCase().trim()) {
					case 'bf' | 'boyfriend':
						char = boyfriend;
					case 'gf' | 'girlfriend':
						char = gf;
					default:
						if(flValue2 == null) flValue2 = 0;
						switch(Math.round(flValue2)) {
							case 1: char = boyfriend;
							case 2: char = gf;
						}
				}

				if (char != null)
				{
					char.playAnim(value1, true);
					char.specialAnim = true;
				}

			case 'Camera Follow Pos':
				if(camFollow != null)
				{
					isCameraOnForcedPos = false;
					if(flValue1 != null || flValue2 != null)
					{
						isCameraOnForcedPos = true;
						if(flValue1 == null) flValue1 = 0;
						if(flValue2 == null) flValue2 = 0;
						camFollow.x = flValue1;
						camFollow.y = flValue2;
					}
				}

			case 'Alt Idle Animation':
				var char:Character = dad;
				switch(value1.toLowerCase().trim()) {
					case 'gf' | 'girlfriend':
						char = gf;
					case 'boyfriend' | 'bf':
						char = boyfriend;
					default:
						var val:Int = Std.parseInt(value1);
						if(Math.isNaN(val)) val = 0;

						switch(val) {
							case 1: char = boyfriend;
							case 2: char = gf;
						}
				}

				if (char != null)
				{
					char.idleSuffix = value2;
					char.recalculateDanceIdle();
				}

			case 'Screen Shake':
				var valuesArray:Array<String> = [value1, value2];
				var targetsArray:Array<FlxCamera> = [camGame, camHUD];
				for (i in 0...targetsArray.length) {
					var split:Array<String> = valuesArray[i].split(',');
					var duration:Float = 0;
					var intensity:Float = 0;
					if(split[0] != null) duration = Std.parseFloat(split[0].trim());
					if(split[1] != null) intensity = Std.parseFloat(split[1].trim());
					if(Math.isNaN(duration)) duration = 0;
					if(Math.isNaN(intensity)) intensity = 0;

					if(duration > 0 && intensity != 0) {
						targetsArray[i].shake(intensity, duration);
					}
				}


			case 'Change Character':
				var charType:Int = 0;
				switch(value1.toLowerCase().trim()) {
					case 'gf' | 'girlfriend':
						charType = 2;
					case 'dad' | 'opponent':
						charType = 1;
					default:
						charType = Std.parseInt(value1);
						if(Math.isNaN(charType)) charType = 0;
				}

				switch(charType) {
					case 0:
						if(boyfriend.curCharacter != value2) {
							if(!boyfriendMap.exists(value2)) {
								addCharacterToList(value2, charType);
							}

							var lastAlpha:Float = boyfriend.alpha;
							boyfriend.alpha = 0.00001;
							boyfriend = boyfriendMap.get(value2);
							boyfriend.alpha = lastAlpha;
							iconP1.changeIcon(boyfriend.healthIcon);
						}
						setOnScripts('boyfriendName', boyfriend.curCharacter);

					case 1:
						if(dad.curCharacter != value2) {
							if(!dadMap.exists(value2)) {
								addCharacterToList(value2, charType);
							}

							var wasGf:Bool = dad.curCharacter.startsWith('gf-') || dad.curCharacter == 'gf';
							var lastAlpha:Float = dad.alpha;
							dad.alpha = 0.00001;
							dad = dadMap.get(value2);
							if(!dad.curCharacter.startsWith('gf-') && dad.curCharacter != 'gf') {
								if(wasGf && gf != null) {
									gf.visible = true;
								}
							} else if(gf != null) {
								gf.visible = false;
							}
							dad.alpha = lastAlpha;
							iconP2.changeIcon(dad.healthIcon);
						}
						setOnScripts('dadName', dad.curCharacter);

					case 2:
						if(gf != null)
						{
							if(gf.curCharacter != value2)
							{
								if(!gfMap.exists(value2)) {
									addCharacterToList(value2, charType);
								}

								var lastAlpha:Float = gf.alpha;
								gf.alpha = 0.00001;
								gf = gfMap.get(value2);
								gf.alpha = lastAlpha;
							}
							setOnScripts('gfName', gf.curCharacter);
						}
				}
				reloadHealthBarColors();
				reloadTimeBarColors();

			case 'Change Scroll Speed':
				if (songSpeedType != "constant")
				{
					if(flValue1 == null) flValue1 = 1;
					if(flValue2 == null) flValue2 = 0;

					var newValue:Float = SONG.speed * ClientPrefs.getGameplaySetting('scrollspeed') * flValue1;
					if(flValue2 <= 0)
						songSpeed = newValue;
					else
						songSpeedTween = FlxTween.tween(this, {songSpeed: newValue}, flValue2 / playbackRate, {ease: FlxEase.linear, onComplete:
							function (twn:FlxTween)
							{
								songSpeedTween = null;
							}
						});
				}

			case 'Set Property':
				try
				{
					var split:Array<String> = value1.split('.');
					if(split.length > 1) {
						LuaUtils.setVarInArray(LuaUtils.getPropertyLoop(split), split[split.length-1], value2);
					} else {
						LuaUtils.setVarInArray(this, value1, value2);
					}
				}
				catch(e:Dynamic)
				{
					var len:Int = e.message.indexOf('\n') + 1;
					if(len <= 0) len = e.message.length;
					#if (LUA_ALLOWED || HSCRIPT_ALLOWED)
					addTextToDebug('ERROR ("Set Property" Event) - ' + e.message.substr(0, len), FlxColor.RED);
					#else
					FlxG.log.warn('ERROR ("Set Property" Event) - ' + e.message.substr(0, len));
					#end
				}

			case 'Play Sound':
				if(flValue2 == null) flValue2 = 1;
				FlxG.sound.play(Paths.sound(value1), flValue2);
		}

		stagesFunc(function(stage:BaseStage) stage.eventCalled(eventName, value1, value2, flValue1, flValue2, strumTime));
		callOnScripts('onEvent', [eventName, value1, value2, strumTime]);
	}

	function moveCameraSection(?sec:Null<Int>):Void {
		if(sec == null) sec = curSection;
		if(sec < 0) sec = 0;

		if(SONG.notes[sec] == null) return;

		if (gf != null && SONG.notes[sec].gfSection)
		{
			camFollow.setPosition(gf.getMidpoint().x, gf.getMidpoint().y);
			camFollow.x += gf.cameraPosition[0] + girlfriendCameraOffset[0];
			camFollow.y += gf.cameraPosition[1] + girlfriendCameraOffset[1];
			tweenCamIn();
			callOnScripts('onMoveCamera', ['gf']);
			return;
		}

		var isDad:Bool = (SONG.notes[sec].mustHitSection != true);
		moveCamera(isDad);
		callOnScripts('onMoveCamera', [isDad ? 'dad' : 'boyfriend']);
	}

	var cameraTwn:FlxTween;
	public function moveCamera(isDad:Bool)
	{
		if(isDad)
		{
			camFollow.setPosition(dad.getMidpoint().x + 150, dad.getMidpoint().y - 100);
			camFollow.x += dad.cameraPosition[0] + opponentCameraOffset[0];
			camFollow.y += dad.cameraPosition[1] + opponentCameraOffset[1];
			tweenCamIn();
		}
		else
		{
			camFollow.setPosition(boyfriend.getMidpoint().x - 100, boyfriend.getMidpoint().y - 100);
			camFollow.x -= boyfriend.cameraPosition[0] - boyfriendCameraOffset[0];
			camFollow.y += boyfriend.cameraPosition[1] + boyfriendCameraOffset[1];

			if (songName == 'tutorial' && cameraTwn == null && FlxG.camera.zoom != 1)
			{
				cameraTwn = FlxTween.tween(FlxG.camera, {zoom: 1}, (Conductor.stepCrochet * 4 / 1000), {ease: FlxEase.elasticInOut, onComplete:
					function (twn:FlxTween)
					{
						cameraTwn = null;
					}
				});
			}
		}
	}

	public function tweenCamIn() {
		if (songName == 'tutorial' && cameraTwn == null && FlxG.camera.zoom != 1.3) {
			cameraTwn = FlxTween.tween(FlxG.camera, {zoom: 1.3}, (Conductor.stepCrochet * 4 / 1000), {ease: FlxEase.elasticInOut, onComplete:
				function (twn:FlxTween) {
					cameraTwn = null;
				}
			});
		}
	}

	public function finishSong(?ignoreNoteOffset:Bool = false):Void
	{
		updateTime = false;
		FlxG.sound.music.volume = 0;

		vocals.volume = 0;
		vocals.pause();
		opponentVocals.volume = 0;
		opponentVocals.pause();

		if(ClientPrefs.data.noteOffset <= 0 || ignoreNoteOffset) {
			endCallback();
		} else {
			finishTimer = new FlxTimer().start(ClientPrefs.data.noteOffset / 1000, function(tmr:FlxTimer) {
				endCallback();
			});
		}
	}


	public var transitioning = false;
	public function endSong()
	{
		if (transitioning) return false;
		//Should kill you if you tried to cheat
		if(!startingSong) {
			notes.forEach(function(daNote:Note) {
				if(daNote.strumTime < songLength - Conductor.safeZoneOffset) {
					health += backend.OpponentModeLogic.healthDelta(-0.05 * healthLoss, ClientPrefs.data.scriptFeaturesOpponentMode);
				}
			});
			for (daNote in unspawnNotes) {
				if(daNote.strumTime < songLength - Conductor.safeZoneOffset) {
					health += backend.OpponentModeLogic.healthDelta(-0.05 * healthLoss, ClientPrefs.data.scriptFeaturesOpponentMode);
				}
			}
			// 数据层: 尚未实例化的行同样参与结束扣血判定
			var ci:Int = chartIdx;
			while (ci < chartTimes.length) {
				if (chartTimes[ci] < songLength - Conductor.safeZoneOffset)
					health += backend.OpponentModeLogic.healthDelta(-0.05 * healthLoss, ClientPrefs.data.scriptFeaturesOpponentMode);
				ci++;
			}

			if(doDeathCheck()) {
				return false;
			}
		}
		
		#if mobile
		hitbox.visible = false;
		#end

		timeBar.visible = false;
		timeTxt.visible = false;
		canPause = false;
		endingSong = true;
		camZooming = false;
		inCutscene = false;
		updateTime = false;

		deathCounter = 0;
		seenCutscene = false;

		#if ACHIEVEMENTS_ALLOWED
		var weekNoMiss:String = WeekData.getWeekFileName() + '_nomiss';
		checkForAchievement([weekNoMiss, 'ur_bad', 'ur_good', 'hype', 'two_keys', 'toastie', 'debugger']);
		#end

		var ret:Dynamic = callOnScripts('onEndSong', null, true);
		if(ret != LuaUtils.Function_Stop && !transitioning)
		{
			#if !switch
			var percent:Float = ratingPercent;
			if(Math.isNaN(percent)) percent = 0;
			Highscore.saveScore(SONG.song, songScore, storyDifficulty, percent);
			#end
			playbackRate = 1;

			if (chartingMode)
			{
				openChartEditor();
				return false;
			}

			if (isStoryMode)
			{
				campaignScore += songScore;
				campaignMisses += songMisses;

				storyPlaylist.remove(storyPlaylist[0]);

				if (storyPlaylist.length <= 0)
				{
					// Save campaign completion before presenting the final-song result.
					if(!ClientPrefs.getGameplaySetting('practice') && !ClientPrefs.getGameplaySetting('botplay')) {
						StoryMenuState.weekCompleted.set(WeekData.weeksList[storyWeek], true);
						Highscore.saveWeekScore(WeekData.getWeekFileName(), campaignScore, storyDifficulty);

						FlxG.save.data.weekCompleted = StoryMenuState.weekCompleted;
						FlxG.save.flush();
					}
					changedDifficulty = false;
					showSongResult();
				}
				else
				{
					var difficulty:String = Difficulty.getFilePath();

					trace('LOADING NEXT SONG');
					trace(Paths.formatToSongPath(PlayState.storyPlaylist[0]) + difficulty);

					FlxTransitionableState.skipNextTransIn = true;
					FlxTransitionableState.skipNextTransOut = true;
					prevCamFollow = camFollow;

					backend.PerfProbe.loadMarkReset();
					PlayState.SONG = Song.loadFromJson(PlayState.storyPlaylist[0] + difficulty, PlayState.storyPlaylist[0]);
					backend.PerfProbe.loadMark('story 下一首 JSON解析完');
					FlxG.sound.music.stop();

					LoadingState.loadAndSwitchState(new PlayState());
				}
			}
			else
			{
				showSongResult();
			}
			transitioning = true;
		}
		return true;
	}
	function showSongResult():Void
	{
		transitioning = true;
		persistentUpdate = false;
		persistentDraw = true;
		openSubState(new substates.SongResultSubState(SONG.song, songScore, songMisses, ratingPercent, ratingName, function()
		{
			Mods.loadTopMod();
			#if DISCORD_ALLOWED DiscordClient.resetClientID(); #end
			FlxG.sound.playMusic(Paths.music('freakyMenu'));
			changedDifficulty = false;
			if (isStoryMode) MusicBeatState.switchState(new StoryMenuState());
			else MusicBeatState.switchState(new FreeplayState());
		}));
	}

	public function KillNotes() {
		while(notes.length > 0) {
			var daNote:Note = notes.members[0];
			daNote.active = false;
			daNote.visible = false;
			invalidateNote(daNote);
		}
		// C1: 未生成的音符也回收进池(旧实现直接丢引用, 这些对象只能等 GC)
		while (unspawnNotes.length > 0)
		{
			var daNote:Note = unspawnNotes.pop();
			if (daNote != null)
			{
				if (turboModeActive) removeTurboActiveNote(daNote);
				daNote.recycle();
			}
		}
		eventNotes = [];
		evtIdx = 0;
		// C1 诊断: 新建/复用计数, 下次日志可直接确认对象池是否生效
		backend.PerfProbe.log('[池] 音符 新建=' + Note.createdCount + ' 复用=' + Note.reusedCount + ' 池=' + Note.pool.length);
	}

	public var totalPlayed:Int = 0;
	public var totalNotesHit:Float = 0.0;

	public var showCombo:Bool = false;
	public var showComboNum:Bool = true;
	public var showRating:Bool = true;

	// Stores Ratings and Combo Sprites in a group
	public var comboGroup:FlxSpriteGroup;
	// Stores HUD Objects in a Group
	public var uiGroup:FlxSpriteGroup;
	// 脚本功能: KPS 统计面板
	public var kpsCounter:backend.KpsCounter;
	// Stores Note Objects in a Group
	public var noteGroup:FlxTypedGroup<FlxBasic>;

	private function cachePopUpScore()
	{
		var uiPrefix:String = '';
		var uiSuffix:String = '';
		if (stageUI != "normal")
		{
			uiPrefix = '${stageUI}UI/';
			if (PlayState.isPixelStage) uiSuffix = '-pixel';
		}

		for (rating in ratingsData)
			Paths.image(uiPrefix + rating.image + uiSuffix);
		for (i in 0...10)
			Paths.image(uiPrefix + 'num' + i + uiSuffix);
	}

	// ===== 评分弹出: 常驻精灵原地刷新(评价图 / COMBO 字 / 连击数字), 停手后统一淡出 =====
	// 不再有"堆叠/不堆叠"两套分支和对象池回收; 每类精灵整首歌只创建一次, 命中只换图/换数字。
	var popupTweens:Map<FlxSprite, Array<FlxTween>> = new Map();

	function regPopupTween(spr:FlxSprite, t:FlxTween):FlxTween
	{
		var arr:Array<FlxTween> = popupTweens.get(spr);
		if (arr == null) { arr = []; popupTweens.set(spr, arr); }
		arr.push(t);
		return t;
	}

	function killPopupTweens(spr:FlxSprite):Void
	{
		var arr:Array<FlxTween> = popupTweens.get(spr);
		if (arr == null) return;
		for (t in arr)
			if (t != null && t.active) t.cancel();
		popupTweens.remove(spr);
	}

	var popupRating:FlxSprite = null;
	var popupCombo:FlxSprite = null;
	var popupDigits:Array<FlxSprite> = [];
	var popupDigitKeys:Array<String> = [];
	var popupDigitBaseY:Array<Float> = [];
	var popupDigitScaleX:Array<Float> = [];
	var popupDigitScaleY:Array<Float> = [];
	var popupRatingKey:String = '';
	var popupComboKey:String = '';
	var popupRatingBaseY:Float = 0;
	var popupRatingScaleX:Float = 1;
	var popupRatingScaleY:Float = 1;
	var popupComboBaseY:Float = 0;
	var popupComboScaleX:Float = 1;
	var popupComboScaleY:Float = 1;
	var popupExpireAt:Float = 0;
	var popupActive:Bool = false;
	var popupTimeoutMs:Float = 600;	// 停手多久开始淡出(可调 400-1000)

	function initPopupSprites():Void
	{
		if (popupRating != null) return;
		popupRating = new FlxSprite();
		popupRating.visible = false;
		comboGroup.add(popupRating);
		popupCombo = new FlxSprite();
		popupCombo.visible = false;
		comboGroup.add(popupCombo);
		for (i in 0...10)	// 连击上限解开后最多 10 位(Int 上限), 数字精灵整首复用
		{
			var d:FlxSprite = new FlxSprite();
			d.visible = false;
			comboGroup.add(d);
			popupDigits.push(d);
			popupDigitKeys.push('');
			popupDigitBaseY.push(0);
			popupDigitScaleX.push(1);
			popupDigitScaleY.push(1);
		}
	}

	function fadePopupSprite(spr:FlxSprite):Void
	{
		if (spr == null || !spr.visible) return;
		killPopupTweens(spr);
		var target:FlxSprite = spr;
		regPopupTween(target, FlxTween.tween(target, {alpha: 0}, 0.2 / playbackRate, {
			onComplete: function(t:FlxTween) { target.visible = false; }
		}));
	}

	function fadePopupAll():Void
	{
		popupActive = false;
		if (popupRating == null) return;
		fadePopupSprite(popupRating);
		fadePopupSprite(popupCombo);
		for (d in popupDigits) fadePopupSprite(d);
	}

	private function popUpScore(note:Note = null):Void
	{
		var displayOnly:Bool = _botPopupFlushing;
		var __allocH:Float = backend.PerfProbe.enabled ? backend.PerfProbe.heapMB() : 0;	// C: 分配归因
		var daRating:Rating = null;
		if (!displayOnly)
		{
			// 判定直方图: 带符号偏差(正=按早, 负=按晚), 除以速率与判定窗口同尺度; botplay 不计
			if (!cpuControlled)
				backend.PerfProbe.onJudge((note.strumTime - Conductor.songPosition) / playbackRate, false);
			var noteDiff:Float = Math.abs(note.strumTime - Conductor.songPosition + ClientPrefs.data.ratingOffset);
			vocals.volume = 1;

			var score:Int = 350;

			//tryna do MS based judgment due to popular demand
			daRating = Conductor.judgeNote(ratingsData, noteDiff / playbackRate);
			var density:Int = (note.noteDensity > 0) ? note.noteDensity : 1;

			totalNotesHit += daRating.ratingMod * density;
			note.ratingMod = daRating.ratingMod;
			if(!note.ratingDisabled) daRating.hits += density;
			note.rating = daRating.name;
			score = daRating.score;

			if(daRating.noteSplash && !note.noteSplashData.disabled)
				spawnNoteSplashOnNote(note);

			if(!practiceMode && !cpuControlled) {
				songScore += score * density;
				if(!note.ratingDisabled)
				{
					songHits += density;
					totalPlayed += density;
					RecalculateRating(false);
				}
			}

			// Botplay 一帧可能命中几十上百个音符: 统计逐次累计, 但弹窗只在本帧末尾刷新一次。
			if (cpuControlled)
			{
				_botPopupDirty = true;
				_botPopupNote = note;
				_botPopupImage = daRating.image;
				return;
			}
		}
		else
		{
			vocals.volume = 1;
		}

		var placement:Float = FlxG.width * 0.35;

		var uiPrefix:String = "";
		var uiSuffix:String = '';
		var antialias:Bool = ClientPrefs.data.antialiasing;

		if (stageUI != "normal")
		{
			uiPrefix = '${stageUI}UI/';
			if (PlayState.isPixelStage) uiSuffix = '-pixel';
			antialias = !isPixelStage;
		}

		initPopupSprites();
		var hideHud:Bool = ClientPrefs.data.hideHud;
		var offX:Int = ClientPrefs.data.comboOffset[0];
		var offY:Int = ClientPrefs.data.comboOffset[1];
		var offNumX:Int = ClientPrefs.data.comboOffset[2];
		var offNumY:Int = ClientPrefs.data.comboOffset[3];

		// ---- 评价图: 只有图片变化时才 loadGraphic / 重算尺寸 ----
		var ratingKey:String = uiPrefix + (displayOnly ? _botPopupImage : daRating.image) + uiSuffix;
		if (popupRatingKey != ratingKey)
		{
			killPopupTweens(popupRating);
			popupRating.scale.set(1, 1);
			popupRating.loadGraphic(Paths.image(ratingKey));
			popupRating.screenCenter();
			popupRatingBaseY = popupRating.y - 60;
			if (!PlayState.isPixelStage) popupRating.setGraphicSize(Std.int(popupRating.width * 0.7));
			else popupRating.setGraphicSize(Std.int(popupRating.width * daPixelZoom * 0.85));
			popupRating.updateHitbox();
			popupRatingScaleX = popupRating.scale.x;
			popupRatingScaleY = popupRating.scale.y;
			popupRatingKey = ratingKey;
		}
		killPopupTweens(popupRating);
		popupRating.antialiasing = antialias;
		popupRating.visible = (!hideHud && showRating);
		popupRating.alpha = 1;
		popupRating.angle = 0;
		popupRating.scale.set(popupRatingScaleX, popupRatingScaleY);
		popupRating.x = placement - 40 + offX;
		popupRating.y = popupRatingBaseY - offY;

		// ---- combo 字样 ----
		var comboKey:String = uiPrefix + 'combo' + uiSuffix;
		if (popupComboKey != comboKey)
		{
			killPopupTweens(popupCombo);
			popupCombo.scale.set(1, 1);
			popupCombo.loadGraphic(Paths.image(comboKey));
			popupCombo.screenCenter();
			popupComboBaseY = popupCombo.y + 60;
			if (!PlayState.isPixelStage) popupCombo.setGraphicSize(Std.int(popupCombo.width * 0.7));
			else popupCombo.setGraphicSize(Std.int(popupCombo.width * daPixelZoom * 0.85));
			popupCombo.updateHitbox();
			popupComboScaleX = popupCombo.scale.x;
			popupComboScaleY = popupCombo.scale.y;
			popupComboKey = comboKey;
		}
		killPopupTweens(popupCombo);
		popupCombo.antialiasing = antialias;
		popupCombo.visible = (!hideHud && showCombo);
		popupCombo.alpha = 1;
		popupCombo.angle = 0;
		popupCombo.scale.set(popupComboScaleX, popupComboScaleY);
		popupCombo.y = popupComboBaseY - offY;

		// ---- 连击数字: 前 3 位补零, 1000 以上自动加位; 解掉 9999 上限后支持 5 位以上 ----
		var comboDigits:Int = 3;
		var comboProbe:Int = combo;
		while (comboProbe >= 1000)
		{
			comboDigits++;
			comboProbe = Std.int(comboProbe / 10);
		}
		var seperatedScore:Array<Int> = [];
		var divider:Int = 1;
		for (k in 0...(comboDigits - 1)) divider *= 10;
		for (k in 0...comboDigits)
		{
			seperatedScore.push(Math.floor(combo / divider) % 10);
			if (divider > 1) divider = Std.int(divider / 10);
		}

		var xThing:Float = 0;
		var numCount:Int = seperatedScore.length;
		for (i in 0...popupDigits.length)
		{
			var dSpr:FlxSprite = popupDigits[i];
			if (i >= numCount)
			{
				dSpr.visible = false;
				continue;
			}
			var digitVal:Int = seperatedScore[i];
			var digitKey:String = uiPrefix + 'num' + digitVal + uiSuffix;
			if (popupDigitKeys[i] != digitKey)
			{
				killPopupTweens(dSpr);
				dSpr.scale.set(1, 1);
				dSpr.loadGraphic(Paths.image(digitKey));
				dSpr.screenCenter();
				popupDigitBaseY[i] = dSpr.y + 80;
				if (!PlayState.isPixelStage) dSpr.setGraphicSize(Std.int(dSpr.width * 0.5));
				else dSpr.setGraphicSize(Std.int(dSpr.width * daPixelZoom));
				dSpr.updateHitbox();
				popupDigitScaleX[i] = dSpr.scale.x;
				popupDigitScaleY[i] = dSpr.scale.y;
				popupDigitKeys[i] = digitKey;
			}
			killPopupTweens(dSpr);
			dSpr.antialiasing = antialias;
			dSpr.visible = (!hideHud && showComboNum);
			dSpr.alpha = 1;
			dSpr.x = placement + (43 * i) - 90 + offNumX;
			dSpr.y = popupDigitBaseY[i] - offNumY;
			dSpr.scale.set(popupDigitScaleX[i], popupDigitScaleY[i]);
			if (dSpr.x > xThing) xThing = dSpr.x;
		}
		popupCombo.x = xThing + 50;

		// ---- Q 弹: 评价图与 combo 字随机初倾 + 果冻起手; 数字不动(与原版一致) ----
		if (popupRating.visible)
		{
			popupRating.angle = FlxG.random.float(-10, 10);
			popupRating.scale.set(popupRatingScaleX * 1.3, popupRatingScaleY * 0.8);
			regPopupTween(popupRating, FlxTween.tween(popupRating, {angle: 0}, 0.5 / playbackRate, {ease: FlxEase.elasticOut}));
			regPopupTween(popupRating, FlxTween.tween(popupRating.scale, {x: popupRatingScaleX, y: popupRatingScaleY}, 0.45 / playbackRate, {ease: FlxEase.backOut}));
		}
		if (popupCombo.visible)
		{
			popupCombo.angle = FlxG.random.float(-10, 10);
			popupCombo.scale.set(popupComboScaleX * 1.3, popupComboScaleY * 0.8);
			regPopupTween(popupCombo, FlxTween.tween(popupCombo, {angle: 0}, 0.5 / playbackRate, {ease: FlxEase.elasticOut}));
			regPopupTween(popupCombo, FlxTween.tween(popupCombo.scale, {x: popupComboScaleX, y: popupComboScaleY}, 0.45 / playbackRate, {ease: FlxEase.backOut}));
		}

		// ---- 停手超时淡出: 时间用 songPosition, 暂停时自动冻结 ----
		popupActive = true;
		popupExpireAt = Conductor.songPosition + popupTimeoutMs / playbackRate;
		if (__allocH > 0) backend.PerfProbe.addAlloc('弹窗', __allocH);	// C: 分配归因
	}

	/** Botplay 每帧结束时把本帧最后一次命中的评价/连击弹窗刷出来。 */
	private function flushBotPopup():Void
	{
		if (!_botPopupDirty) return;
		_botPopupDirty = false;
		var n:Note = _botPopupNote;
		_botPopupNote = null;
		_botPopupFlushing = true;
		popUpScore(n);
		_botPopupFlushing = false;
	}

	public var strumsBlocked:Array<Bool> = [];
	private function onKeyPress(event:KeyboardEvent):Void
	{

		var eventKey:FlxKey = event.keyCode;
		var key:Int = getKeyFromEvent(keysArray, eventKey);

		if (!controls.controllerMode)
		{
			#if debug
			//Prevents crash specifically on debug without needing to try catch shit
			@:privateAccess if (!FlxG.keys._keyListMap.exists(eventKey)) return;
			#end

			if(FlxG.keys.checkStatus(eventKey, JUST_PRESSED)) keyPressed(key);
		}
	}

	private function keyPressed(key:Int)
	{
		var pressWall:Int = touchPressWall;	// 先消费本轨按下时刻, 函数早退也不留脏值
		touchPressWall = 0;
		var controlledChar:Character = controlledCharacter();
		if(cpuControlled || paused || inCutscene || key < 0 || key >= playerStrums.length || !generatedMusic || endingSong || controlledChar.stunned) return;

		var ret:Dynamic = callOnScripts('onKeyPressPre', [key]);
		if(ret == LuaUtils.Function_Stop) return;

		// more accurate hit time for the ratings?
		var lastTime:Float = Conductor.songPosition;
		var asyncHit:Bool = false;
		var asyncSongTime:Float = 0;
		if(Conductor.songPosition >= 0)
		{
			// 异步判定: 事件本身带真实按下时刻 —— 键盘在本回调里查询(≈无延迟),
			// 触屏用 lime 透传的按下时刻回扣"按下→轮询"这段延迟, 直接换算成歌曲时间。
			#if mobile
			if (pressWall <= 0)
			{
				// 兜底: 没走触屏按钮(鼠标/合成按键/自定义脚本)时退回最近一次按下记录
				var tp:Int = mobile.backend.input.TouchPressTime.lastPressWall;
				var nowProbe:Int = System.getTimer();
				if (tp > 0 && tp <= nowProbe && nowProbe - tp <= 150)
					pressWall = tp;
			}
			#end
			if (ClientPrefs.data.asyncJudgement && asyncSyncWall != 0) {
				// 判定钟: 事件时刻直接映射到歌曲时间(锁相环平滑了音频钟的混音周期抖动)
				if (judgeClock.linked())
					asyncSongTime = judgeClock.songAt(pressWall > 0 ? pressWall : System.getTimer());
				else
					asyncSongTime = songTimeNow(pressWall);	// 钟还没锚定时退回单基准公式
				if (asyncSongTime > -350) {	// 倒计时期间(负时间)不启用
					Conductor.songPosition = asyncSongTime;
					asyncHit = true;
				}
			}
			if (!asyncHit) {
				// 兜底: 关闭异步判定时, 用当前音频时钟(不再做"半帧补偿")
				if (FlxG.sound.music != null)
					Conductor.songPosition = FlxG.sound.music.time;
			}
		}

		// obtain notes that the player can hit
		// B8: 单遍扫描维护最优两枚(替代 filter 造数组+闭包 再 sort), 排序规则与 sortHitNotes 一致
		var best:Note = null;
		var second:Note = null;
		var noteMembers:Array<Note> = notes.members;
		for (i in 0...noteMembers.length)
		{
			var n:Note = noteMembers[i];
			if (n == null || n.isSustainNote || n.noteData != key) continue;
			if (n.noteData >= 0 && n.noteData < strumsBlocked.length && strumsBlocked[n.noteData]) continue;
			if (!n.canBeHit || !n.mustPress || n.tooLate || n.wasGoodHit || n.blockHit) continue;

			if (best == null || notePrecedes(n, best))
			{
				second = best;
				best = n;
			}
			else if (second == null || notePrecedes(n, second))
			{
				second = n;
			}
		}

		var shouldMiss:Bool = !ClientPrefs.data.ghostTapping;

		if (best != null) {
			var funnyNote:Note = best; // front note

			if (second != null) {
				var doubleNote:Note = second;

				if (doubleNote.noteData == funnyNote.noteData) {
					// if the note has a 0ms distance (is on top of the current note), kill it
					if (Math.abs(doubleNote.strumTime - funnyNote.strumTime) < 1.0)
						invalidateNote(doubleNote);
					else if (doubleNote.strumTime < funnyNote.strumTime)
					{
						// replace the note if its ahead of time (or at least ensure "doubleNote" is ahead)
						funnyNote = doubleNote;
					}
				}
			}
			goodNoteHit(funnyNote);
		}
		else if(shouldMiss)
		{
			callOnScripts('onGhostTap', [key]);
			noteMissPress(key);
		}

		// Needed for the  "Just the Two of Us" achievement.
		//									- Shadow Mario
		if(!keysPressed.contains(key)) keysPressed.push(key);

		//more accurate hit time for the ratings? part 2 (Now that the calculations are done, go back to the time it was before for not causing a note stutter)
		Conductor.songPosition = lastTime;

		var spr:StrumNote = playerStrums.members[key];
		var blockedKey:Bool = (strumsBlocked != null && key < strumsBlocked.length && strumsBlocked[key] == true);
		if(!blockedKey && spr != null && spr.animation != null && spr.animation.curAnim != null && spr.animation.curAnim.name != 'confirm')
		{
			spr.playAnim('pressed');
			spr.resetAnim = 0;
		}
		// 脚本功能: KPS 统计
		if (kpsCounter != null) kpsCounter.onKeyPress(key);
		callOnScripts('onKeyPress', [key]);
	}

	public static function sortHitNotes(a:Note, b:Note):Int
	{
		if (a.lowPriority && !b.lowPriority)
			return 1;
		else if (!a.lowPriority && b.lowPriority)
			return -1;

		return FlxSort.byValues(FlxSort.ASCENDING, a.strumTime, b.strumTime);
	}

	// B8: 与 sortHitNotes 同规则的"a 是否应排在 b 前"(非 lowPriority 优先, 再按 strumTime 升序)
	static function notePrecedes(a:Note, b:Note):Bool
	{
		if (a.lowPriority != b.lowPriority) return !a.lowPriority;
		return a.strumTime < b.strumTime;
	}

	private function onKeyRelease(event:KeyboardEvent):Void
	{
		var eventKey:FlxKey = event.keyCode;
		var key:Int = getKeyFromEvent(keysArray, eventKey);
		if(!controls.controllerMode && key > -1) keyReleased(key);
	}

	private function keyReleased(key:Int)
	{
		if(cpuControlled || !startedCountdown || paused || key < 0 || key >= playerStrums.length) return;

		var ret:Dynamic = callOnScripts('onKeyReleasePre', [key]);
		if(ret == LuaUtils.Function_Stop) return;

		var spr:StrumNote = playerStrums.members[key];
		if(spr != null)
		{
			spr.playAnim('static');
			spr.resetAnim = 0;
		}
		callOnScripts('onKeyRelease', [key]);
	}

	public static function getKeyFromEvent(arr:Array<String>, key:FlxKey):Int
	{
		if(key != NONE)
		{
			for (i in 0...arr.length)
			{
				var note:Array<FlxKey> = Controls.instance.keyboardBinds[arr[i]];
				for (noteKey in note)
					if(key == noteKey)
						return i;
			}
		}
		return -1;
	}

	// Hold notes
	// B4: 定长状态数组(类字段复用, 免每帧 3 个数组分配) + 布尔聚合替代 contains(true)
	var holdStates:Array<Bool> = [false, false, false, false];
	var pressStates:Array<Bool> = [false, false, false, false];
	var releaseStates:Array<Bool> = [false, false, false, false];

	private function keysCheck():Void
	{
		// HOLDING
		var anyHeld:Bool = false;
		var anyPressed:Bool = false;
		var anyReleased:Bool = false;
		for (i in 0...keysArray.length)
		{
			var key:String = keysArray[i];
			holdStates[i] = controls.pressed(key);
			if(holdStates[i]) anyHeld = true;
			if(controls.controllerMode)
			{
				pressStates[i] = controls.justPressed(key);
				releaseStates[i] = controls.justReleased(key);
				if(pressStates[i]) anyPressed = true;
				if(releaseStates[i]) anyReleased = true;
			}
		}

		// KPS 小键盘高亮/长条直接用判定同一份 holdStates(手机多指与判定一致)
		if (kpsCounter != null)
			for (i in 0...keysArray.length)
				kpsCounter.setHeld(i, holdStates[i]);

		// TO DO: Find a better way to handle controller inputs, this should work for now
		if(controls.controllerMode && anyPressed)
			for (i in 0...keysArray.length)
				if(pressStates[i] && strumsBlocked[i] != true)
				{
					// 异步判定(轮询路径): 触屏/手柄的"按下"只能在帧轮询时被看到, 真实按下时刻在本帧内某处;
					// 用"上一帧基准→本帧基准"的中点作为按下时刻(帧内线性插值), 与旧半帧回扣等价但走统一异步管线
					#if mobile
					// 触屏: 用这一轨按钮记下的真实按下时刻(多指同帧按下也能各用各的)
					touchPressWall = (hitbox != null) ? hitbox.pressWallOf(i) : 0;
					#end
					keyPressed(i);
				}

		if (startedCountdown && !inCutscene && !controlledCharacter().stunned && generatedMusic)
		{
			if (notes.length > 0) {
				// 索引遍历替代迭代器(免每次迭代器对象分配), 空元素行为与原版一致
				var noteMembers:Array<Note> = notes.members;
				for (j in 0...noteMembers.length) {
					var n:Note = noteMembers[j];
					if (n == null || !n.alive) continue;
					if (n.noteData < 0 || n.noteData >= holdStates.length) continue;
					var canHit:Bool = (!strumsBlocked[n.noteData] && n.canBeHit
						&& n.mustPress && !n.tooLate && !n.wasGoodHit && !n.blockHit);

					if (guitarHeroSustains)
						canHit = canHit && n.parent != null && n.parent.wasGoodHit;

					if (canHit && n.isSustainNote) {
						var released:Bool = !holdStates[n.noteData];

						if (!released)
							goodNoteHit(n);
					}
				}
			}

			// 脚本功能: 空格动作 —— 按空格让玩家角色做一次当前动作
			var controlledChar:Character = controlledCharacter();
			if (ClientPrefs.data.scriptFeaturesSpaceAction && FlxG.keys.justPressed.SPACE
				&& controlledChar != null && controlledChar.exists && !cpuControlled)
				controlledChar.playAnim(controlledChar.getAnimationName(), true);

			if (!anyHeld || endingSong)
				playerDance();

			#if ACHIEVEMENTS_ALLOWED
			else checkForAchievement(['oversinging']);
			#end
		}

		// TO DO: Find a better way to handle controller inputs, this should work for now
		if((controls.controllerMode || strumsBlocked.contains(true)) && anyReleased)
			for (i in 0...keysArray.length)
				if(releaseStates[i] || strumsBlocked[i] == true)
					keyReleased(i);
	}

	var sanitizeTimer:Int = 0;
	var sanitizeLogs:Int = 0;
	override function draw():Void
	{
		// 绘制前兜底一次: 本帧内新加进树里的精灵也能被补成空帧, 不会拖到下一帧才修
		sanitizeSprites();
		super.draw();
	}

	/** 兜底: 缺图/图集加载失败会产生 frames==null(或 frame==null) 的精灵, FlxSprite.draw 会空引用闪退。
		给这类精灵补 1x1 空帧; Animate 角色图集无效时退回普通精灵绘制。
		注意: hxcpp 上 Reflect.field 读不到 FlxTypedSpriteGroup 的 members(getter), 必须按类型强转。 */
	function sanitizeSprites():Void
	{
		var top:flixel.group.FlxGroup.FlxTypedGroup<flixel.FlxBasic> = cast this;
		sanitizeList(top.members);
	}

	function sanitizeList(list:Array<flixel.FlxBasic>):Void
	{
		if (list == null) return;
		for (b in list)
		{
			if (b == null) continue;
			if (b == notes) continue;	// 音符组成员多且帧始终有效, 每帧扫描不值当
			var kind:Int = groupKindOf(b);
			if (kind == 2)
			{
				var sg:flixel.group.FlxSpriteGroup.FlxTypedSpriteGroup<flixel.FlxSprite> = cast b;
				sanitizeList(cast sg.members);
				continue;
			}
			if (kind == 1)
			{
				var g:flixel.group.FlxGroup.FlxTypedGroup<flixel.FlxBasic> = cast b;
				sanitizeList(g.members);
				continue;
			}
			if (!Std.isOfType(b, FlxSprite)) continue;
			var spr:FlxSprite = cast b;
			#if flxanimate
			if (Std.isOfType(spr, objects.Character))
			{
				var ch:objects.Character = cast spr;
				if (ch.isAnimateAtlas && (ch.atlas == null || ch.atlas.frames == null))
				{
					ch.isAnimateAtlas = false;
					ch.atlas = null;
				}
			}
			#end
			// Animate 角色用 atlas 自己绘制, frames 为 null 属正常, 不补
			if (Std.isOfType(spr, objects.Character) && (cast spr : objects.Character).isAnimateAtlas) continue;
			if (spr.frames == null || spr.frame == null)
			{
				if (sanitizeLogs < 20)
				{
					sanitizeLogs++;
					backend.DebugLog.add('sanitize', 'blanked ' + Type.getClassName(Type.getClass(spr)));
				}
				spr.makeGraphic(1, 1, 0x00000000);
			}
		}
	}

	/** 类名 → 组类型缓存 (1=FlxTypedGroup, 2=FlxTypedSpriteGroup, 0=非组)
		注意: hxcpp 上 Map 不能用 Class 当 key, 所以用类名字符串 */
	static var groupKindCache:Map<String, Int> = new Map();

	/** 是组就返回 1(普通 FlxTypedGroup) / 2(FlxTypedSpriteGroup), 否则 0 */
	static function groupKindOf(m:Dynamic):Int
	{
		var cls:Class<Dynamic> = Type.getClass(m);
		if (cls == null) return 0;
		var key:String = Type.getClassName(cls);
		if (key == null) return 0;
		if (groupKindCache.exists(key)) return groupKindCache.get(key);
		var kind:Int = 0;
		var c:Class<Dynamic> = cls;
		while (c != null)
		{
			var n:String = Type.getClassName(c);
			if (n == 'flixel.group.FlxTypedSpriteGroup') { kind = 2; break; }
			if (n == 'flixel.group.FlxTypedGroup') { kind = 1; break; }
			c = Type.getSuperClass(c);
		}
		groupKindCache.set(key, kind);
		return kind;
	}

	function noteMiss(daNote:Note):Void { //You didn't hit the key and let it go offscreen, also used by Hurt Notes
		// Dupe note remove: 反向扫描 + swap-remove 安全(尾部换位进来的元素已处理过)
		var mi:Int = notes.length - 1;
		while (mi >= 0)
		{
			var other:Note = notes.members[mi];
			if (other != null && daNote != other && daNote.mustPress && daNote.noteData == other.noteData
				&& daNote.isSustainNote == other.isSustainNote && Math.abs(daNote.strumTime - other.strumTime) < 1)
				invalidateNote(other);
			mi--;
		}

		noteMissCommon(daNote.noteData, daNote);
		if (!hasNoScripts())
		{
			var result:Dynamic = callOnLuas('noteMiss', [noteIndexFast(daNote), daNote.noteData, daNote.noteType, daNote.isSustainNote]);
			if(result != LuaUtils.Function_Stop && result != LuaUtils.Function_StopHScript && result != LuaUtils.Function_StopAll) callOnHScript('noteMiss', [daNote]);
		}
	}

	function noteMissPress(direction:Int = 1):Void //You pressed a key when there was no notes to press for this key
	{
		if(ClientPrefs.data.ghostTapping) return; //fuck it

		noteMissCommon(direction);
		FlxG.sound.play(Paths.soundRandom('missnote', 1, 3), FlxG.random.float(0.1, 0.2));
		callOnScripts('noteMissPress', [direction]);
	}

	function noteMissCommon(direction:Int, note:Note = null)
	{
		if (!cpuControlled) backend.PerfProbe.onJudge(0, true);	// 判定直方图: miss 计数

		// 图标挤压: miss 静止(lua noteMiss); 玩家低血量(<20%)不静止, 挤压继续
		if (health * 50 >= 20)
		{
			iconIsSquashing[0] = false;
			iconIsSquashing[1] = false;
			iconIsMissed = true;
			iconSquashT[0] = 0;
			iconSquashT[1] = 0;
			iconRestOffset[0] = 0;
			iconRestOffset[1] = 0;
			iconCurRestOffset[0] = 0;
			iconCurRestOffset[1] = 0;
			resetIconsSquash();
		}
		// score and data
		var subtract:Float = 0.05;
		if(note != null) subtract = note.missHealth;

		// GUITAR HERO SUSTAIN CHECK LOL!!!!
		if (note != null && guitarHeroSustains && note.parent == null) {
			if(note.tail.length > 0) {
				note.alpha = 0.35;
				for(childNote in note.tail) {
					childNote.alpha = note.alpha;
					childNote.missed = true;
					childNote.canBeHit = false;
					childNote.ignoreNote = true;
					childNote.tooLate = true;
				}
				note.missed = true;
				note.canBeHit = false;

				//subtract += 0.385; // you take more damage if playing with this gameplay changer enabled.
				// i mean its fair :p -Crow
				subtract *= note.tail.length + 1;
				// i think it would be fair if damage multiplied based on how long the sustain is -Tahir
			}

			if (note.missed)
				return;
		}
		if (note != null && guitarHeroSustains && note.parent != null && note.isSustainNote) {
			if (note.missed)
				return;

			var parentNote:Note = note.parent;
			if (parentNote.wasGoodHit && parentNote.tail.length > 0) {
				for (child in parentNote.tail) if (child != note) {
					child.missed = true;
					child.canBeHit = false;
					child.ignoreNote = true;
					child.tooLate = true;
				}
			}
		}

		if(instakillOnMiss)
		{
			vocals.volume = 0;
			opponentVocals.volume = 0;
			doDeathCheck(true);
		}

		var lastCombo:Int = combo;
		combo = 0;
		var density:Int = (note != null && note.noteDensity > 0) ? note.noteDensity : 1;

		var missDelta:Float = -subtract * healthLoss * density;
		health += backend.OpponentModeLogic.healthDelta(missDelta, ClientPrefs.data.scriptFeaturesOpponentMode);
		if(!practiceMode) songScore -= 10 * density;
		if(!endingSong) songMisses += density;
		totalPlayed += density;
		RecalculateRating(true);

		// The note owner determines which character reacts to a miss.
		var missBoyfriendSide:Bool = note == null ? !ClientPrefs.data.scriptFeaturesOpponentMode
			: backend.OpponentModeLogic.noteVocalIsBoyfriend(note.mustPress, ClientPrefs.data.scriptFeaturesOpponentMode);
		var char:Character = missBoyfriendSide ? boyfriend : dad;
		if((note != null && note.gfNote) || (SONG.notes[curSection] != null && SONG.notes[curSection].gfSection)) char = gf;

		if(char != null && (note == null || !note.noMissAnimation) && char.hasMissAnimations)
		{
			var suffix:String = '';
			if(note != null) suffix = note.animSuffix;

			var animToPlay:String = singAnimations[Std.int(Math.abs(Math.min(singAnimations.length-1, direction)))] + 'miss' + suffix;
			char.playAnim(animToPlay, true);

			if(char != gf && lastCombo > 5 && gf != null && gf.animOffsets.exists('sad'))
			{
				gf.playAnim('sad');
				gf.specialAnim = true;
			}
		}
		if (missBoyfriendSide) vocals.volume = 0 else opponentVocals.volume = 0;
	}

	function opponentNoteHit(note:Note):Void
	{
		var noteBoyfriendSide:Bool = backend.OpponentModeLogic.noteVocalIsBoyfriend(note.mustPress, ClientPrefs.data.scriptFeaturesOpponentMode);
		var noteActor:Character = note.gfNote ? gf : (noteBoyfriendSide ? boyfriend : dad);
		// 脚本功能: 角色残影(对手/GF侧)
		if (ClientPrefs.data.scriptFeaturesGhostTrail && !note.isSustainNote)
			backend.GhostTrail.onOpponentSing(noteActor, note.strumTime);
		if (!hasNoScripts())
		{
			// 对手模式: 自动侧是谱面原始玩家侧, 脚本回调按原始侧路由(否则特殊箭头脚本只监听 goodNoteHit 会收不到)
			var autoCallback:String = (ClientPrefs.data.scriptFeaturesOpponentMode && note.originalMustPress) ? 'goodNoteHitPre' : 'opponentNoteHitPre';
			var result:Dynamic = callOnLuas(autoCallback, [noteIndexFast(note), Math.abs(note.noteData), note.noteType, note.isSustainNote]);
			if(result != LuaUtils.Function_Stop && result != LuaUtils.Function_StopHScript && result != LuaUtils.Function_StopAll) callOnHScript(autoCallback, [note]);
		}

		if (songName != 'tutorial')
			camZooming = true;

		if(noteActor != null && note.noteType == 'Hey!' && noteActor.animOffsets.exists('hey')) {
			noteActor.playAnim('hey', true);
			noteActor.specialAnim = true;
			noteActor.heyTimer = 0.6;
		} else if(!note.noAnimation) {
			var altAnim:String = note.animSuffix;

			if (SONG.notes[curSection] != null)
				if (SONG.notes[curSection].altAnim && !SONG.notes[curSection].gfSection)
					altAnim = '-alt';

			var char:Character = noteActor;
			var animToPlay:String = singAnimations[Std.int(Math.abs(Math.min(singAnimations.length-1, note.noteData)))] + altAnim;
			if(note.gfNote) char = gf;

			if(char != null)
			{
				// 1.0.4: sustain notes prefer the '<anim>-hold' animation and do not restart it while hold / hold-loop is already playing
				// (0.7.3 restarts the sing animation for every sustain segment, which looks like the arm twitching throughout)
				var canPlay:Bool = true;
				if(note.isSustainNote && backend.CompatMode.is104())
				{
					var holdAnim:String = animToPlay + '-hold';
					if(char.animOffsets.exists(holdAnim)) animToPlay = holdAnim;
					var curAnim:String = char.getAnimationName();
					if(curAnim == holdAnim || curAnim == holdAnim + '-loop') canPlay = false;
				}

				var gateIdx:Int = (Std.int(Math.abs(note.noteData)) % 4) + ((char == gf) ? 4 : 0);
				if (!_oppCharAnim[gateIdx])
				{
					_oppCharAnim[gateIdx] = true;
					if(canPlay) char.playAnim(animToPlay, true);
				}
				char.holdTimer = 0;
			}
		}

		if (noteBoyfriendSide) vocals.volume = 1;
		else if (opponentVocals.length > 0) opponentVocals.volume = 1;
		else vocals.volume = 1;
		// 对手推条: 强度 0.0-5.0(脚本功能区); 0=关闭。保留 0.1 血, 不会把玩家推死
		{
			var pushAmt:Float = ClientPrefs.data.scriptFeaturesPushAmount;
			if (pushAmt > 0 && !(ClientPrefs.getGameplaySetting('opponentpush') == false))
			{
				// x1 必须能在玩家满命中回血后仍推动血条: 玩家每命中回复 0.023*healthGain,
				// 推条量先把这部分抵消掉, 再叠加 0.023*pushAmt 的净推动量, 否则 x1 会被完全抵消。
				var pushStep:Float = 0.023 * pushAmt + 0.023 * Math.max(0, healthGain);
				if (ClientPrefs.data.scriptFeaturesOpponentMode)
				{
					// 对手模式: 推条加血, 保留 0.1 血不推到死亡线 (2=100%)
					if (health < 1.9) health = Math.min(health + pushStep, 1.9);
				}
				else if (health > 0.1)
					health -= pushStep;
			}
		}
		var oppLane:Int = Std.int(Math.abs(note.noteData)) % 4;
		if (!_oppStrumConfirm[oppLane])
		{
			_oppStrumConfirm[oppLane] = true;
			strumPlayAnim(true, oppLane, Conductor.stepCrochet * 1.25 / 1000 / playbackRate);
		}
		note.hitByOpponent = true;
		
		if (!hasNoScripts())
		{
			var autoCallback2:String = (ClientPrefs.data.scriptFeaturesOpponentMode && note.originalMustPress) ? 'goodNoteHit' : 'opponentNoteHit';
			var result:Dynamic = callOnLuas(autoCallback2, [noteIndexFast(note), Math.abs(note.noteData), note.noteType, note.isSustainNote]);
			if(result != LuaUtils.Function_Stop && result != LuaUtils.Function_StopHScript && result != LuaUtils.Function_StopAll) callOnHScript(autoCallback2, [note]);
		}

		if (!note.isSustainNote) invalidateNote(note);
	}

	public function goodNoteHit(note:Note):Void
	{
		if(note.wasGoodHit) return;
		// Controlled notes animate the selected performer; normal play still uses boyfriend.
		var controlledChar:Character = controlledCharacter();
		if (ClientPrefs.data.scriptFeaturesGhostTrail && !note.isSustainNote)
			backend.GhostTrail.onPlayerSing(controlledChar, note.strumTime);
		if(cpuControlled && note.ignoreNote && !(ClientPrefs.data.scriptFeaturesOpponentMode && note.hitCausesMiss)) return;

		// 图标挤压: 接住箭头解除 miss 静止(lua goodNoteHit)
		if (iconIsMissed) { iconIsMissed = false; startIconSquashByHp(0); startIconSquashByHp(1); }

		var isSus:Bool = note.isSustainNote; //GET OUT OF MY HEAD, GET OUT OF MY HEAD, GET OUT OF MY HEAD
		var density:Int = (note.noteDensity > 0) ? note.noteDensity : 1;
		var leData:Int = Math.round(Math.abs(note.noteData));
		var leType:String = note.noteType;

		if (!hasNoScripts())
		{
			// 对手模式: 玩家控制的是谱面原始对手侧, 对应脚本回调名也按原始侧切换
			var hitPreCallback:String = (ClientPrefs.data.scriptFeaturesOpponentMode && !note.originalMustPress) ? 'opponentNoteHitPre' : 'goodNoteHitPre';
			var result:Dynamic = callOnLuas(hitPreCallback, [noteIndexFast(note), leData, leType, isSus]);
			if(result != LuaUtils.Function_Stop && result != LuaUtils.Function_StopHScript && result != LuaUtils.Function_StopAll) callOnHScript(hitPreCallback, [note]);
		}

		note.wasGoodHit = true;

		// Botplay 长按保持: 记录长按链结束时间, playerDance 在期间不把角色打回待机
		if (cpuControlled && !note.gfNote)
		{
			var holdEnd:Float = note.strumTime;
			if (note.isSustainNote && note.parent != null)
			{
				holdEnd = Math.max(holdEnd, note.parent.strumTime + note.parent.sustainLength);
				if (note.parent.tail.length > 0)
					holdEnd = Math.max(holdEnd, note.parent.tail[note.parent.tail.length - 1].strumTime);
			}
			else if (!note.isSustainNote && note.sustainLength > 0)
				holdEnd = note.strumTime + note.sustainLength;
			if (holdEnd > _botHoldEnd) _botHoldEnd = holdEnd;
		}

		// Botplay 大谱面时不逐个播放 hitsound(与原版限制一致), 否则一帧几十上百次 FlxG.sound.play 直接卡
		if (!cpuControlled && ClientPrefs.data.hitsoundVolume > 0 && !note.hitsoundDisabled)
			FlxG.sound.play(Paths.sound(note.hitsound), ClientPrefs.data.hitsoundVolume);

		if(note.hitCausesMiss) {
			if(!note.noMissAnimation) {
				switch(note.noteType) {
					case 'Hurt Note': //Hurt note
					var hurtAnim:String = controlledChar != null && controlledChar.animOffsets.exists('hurt') ? 'hurt'
						: singAnimations[Std.int(Math.abs(Math.min(singAnimations.length - 1, note.noteData)))] + 'miss' + note.animSuffix;
					if(controlledChar != null && controlledChar.animOffsets.exists(hurtAnim)) {
						controlledChar.playAnim(hurtAnim, true);
						controlledChar.specialAnim = true;
						}
				}
			}

			noteMiss(note);
			if(!note.noteSplashData.disabled && !note.isSustainNote) spawnNoteSplashOnNote(note);
			if(!note.isSustainNote) invalidateNote(note);
			return;
		}

		if(!note.noAnimation) {
			var animToPlay:String = singAnimations[Std.int(Math.abs(Math.min(singAnimations.length-1, note.noteData)))];

			var char:Character = note.gfNote ? gf : controlledChar;
			var animCheck:String = 'hey';
			if(note.gfNote)
			{
				char = gf;
				animCheck = 'cheer';
			}

			if(char != null)
			{
				var playAnimName:String = animToPlay + note.animSuffix;
				var canPlay:Bool = true;
				// 1.0.4: sustain notes prefer '<anim>-hold' and do not restart (see the note in opponentNoteHit)
				if(note.isSustainNote && backend.CompatMode.is104())
				{
					var holdAnim:String = playAnimName + '-hold';
					if(char.animOffsets.exists(holdAnim)) playAnimName = holdAnim;
					var curAnim:String = char.getAnimationName();
					if(curAnim == holdAnim || curAnim == holdAnim + '-loop') canPlay = false;
				}

				var gateIdx:Int = (Std.int(Math.abs(note.noteData)) % 4) + ((char == gf) ? 4 : 0);
				// Botplay 密集命中时同轨只触发一次动画, 避免一帧几十次 animation.play 重置
				if (!cpuControlled || !_botCharAnim[gateIdx])
				{
					if (cpuControlled) _botCharAnim[gateIdx] = true;
					if(canPlay) char.playAnim(playAnimName, true);
				}
				char.holdTimer = 0;

				if(note.noteType == 'Hey!') {
					if(char.animOffsets.exists(animCheck)) {
						char.playAnim(animCheck, true);
						char.specialAnim = true;
						char.heyTimer = 0.6;
					}
				}
			}
		}

		if(!cpuControlled)
		{
			var spr = playerStrums.members[note.noteData];
			if(spr != null) spr.playAnim('confirm', true);
		}
		else
		{
			var lane:Int = Std.int(Math.abs(note.noteData)) % 4;
			if (!_botStrumConfirm[lane])
			{
				_botStrumConfirm[lane] = true;
				strumPlayAnim(false, lane, Conductor.stepCrochet * 1.25 / 1000 / playbackRate);
			}
		}
		if (backend.OpponentModeLogic.noteVocalIsBoyfriend(note.mustPress, ClientPrefs.data.scriptFeaturesOpponentMode)) vocals.volume = 1;
		else if (opponentVocals.length > 0) opponentVocals.volume = 1;
		else vocals.volume = 1;

		if (!note.isSustainNote)
		{
			combo += density;
			popUpScore(note);
		}
		var gainHealth:Bool = true; // prevent health gain, *if* sustains are treated as a singular note
		if (guitarHeroSustains && note.isSustainNote) gainHealth = false;
		if (gainHealth)
			health += backend.OpponentModeLogic.healthDelta(note.hitHealth * healthGain * density,
				ClientPrefs.data.scriptFeaturesOpponentMode);

		if (!hasNoScripts())
		{
			var hitCallback:String = (ClientPrefs.data.scriptFeaturesOpponentMode && !note.originalMustPress) ? 'opponentNoteHit' : 'goodNoteHit';
			var result:Dynamic = callOnLuas(hitCallback, [noteIndexFast(note), leData, leType, isSus]);
			if(result != LuaUtils.Function_Stop && result != LuaUtils.Function_StopHScript && result != LuaUtils.Function_StopAll) callOnHScript(hitCallback, [note]);
		}

		if(!note.isSustainNote) invalidateNote(note);
	}

	#if VIDEOS_ALLOWED
	public function removeVideoSprite(video:FunkinVideoSprite):Void {
		if(members.contains(video))
			remove(video, true);
		else {
			forEachOfType(FlxSpriteGroup, function(group:FlxSpriteGroup){
				if(group.members.contains(video))
					group.remove(video, true);
			});
		}
		video.altDestroy();
	}
	#end

	/** 脚本回调用: O(1) 取 Note 在 notes.members 的下标, 缓存失效时回退 indexOf 并自愈。 */
	function noteIndexFast(note:Note):Int
	{
		if (note == null) return -1;
		var m:Array<Note> = notes.members;
		var idx:Int = note.memberIndex;
		if (idx >= 0 && idx < m.length && m[idx] == note) return idx;
		idx = m.indexOf(note);
		if (idx >= 0) note.memberIndex = idx;
		return idx;
	}

	/** 仅 Botplay 下的普通玩家 tap 才允许在数据层/过期路径按密度补记命中。 */
	function canBotBulkCountNote(note:Note):Bool
	{
		return cpuControlled && note != null && note.mustPress && !note.isSustainNote
			&& note.sustainLength <= 0 && !note.gfNote && !note.ignoreNote && !note.blockHit
			&& !note.hitCausesMiss && (note.noteType == null || note.noteType == '');
	}

	/** Botplay 过期/预算外的廉价结算: 只标记命中; 可选直接回收普通 tap, 不计动画/弹窗。 */
	function botSettleDueNote(note:Note):Void
	{
		if (note == null || note.wasGoodHit) return;
		note.wasGoodHit = true;
		if (!note.isSustainNote)
		{
			addBotBulkHit((note.noteDensity > 0) ? note.noteDensity : 1);
			invalidateNote(note);
		}
	}

	/**
	 * Botplay 数据层命中: 不创建 Note、不播动画/音效, 只把密度计入 combo 与最高评价统计。
	 * 弹窗在本帧末尾统一刷新(flushBotPopup); 统计口径与普通 botplay 命中一致。
	 */
	function addBotBulkHit(density:Int):Void
	{
		if (density <= 0) return;
		combo += density;
		var top:Rating = (ratingsData != null && ratingsData.length > 0) ? ratingsData[0] : null;
		var mod:Float = (top != null) ? top.ratingMod : 1.0;
		totalNotesHit += mod * density;
		if (top != null)
		{
			top.hits += density;
			_botPopupImage = top.image;
		}
		_botPopupDirty = true;
	}

	/**
	 * 每帧一个音符的更新(Seiun updateDaNote 移植):
	 * 屏外剔除 → 每轨三角缓存定位 → Botplay/对手自动命中 → 长按裁剪 → 超期 miss/回收。
	 * 命中/回收会 swap-remove 当前元素, 由外层 while 的 lenBefore/identity 补偿。
	 */
	function updateDaNote(daNote:Note, fakeCrochet:Float):Void
	{
		if (daNote == null || !daNote.alive) return;

		// 屏外剔除: 先按时间距离判断, 避免为看不见的音符做三角函数/裁剪/判定准备。
		// 已经过了 noteKillOffset 的必须继续走 miss/kill 路径。
		if (daNote.copyX && daNote.copyY && !daNote.inEditor)
		{
			if (!(Conductor.songPosition > noteKillOffset + daNote.strumTime))
			{
				var __dt:Float = Conductor.songPosition - daNote.strumTime;
				var __dist:Float = __dt * 0.45 * (songSpeed / playbackRate) * daNote.multSpeed;
				if (__dist < 0) __dist = -__dist;
				if (__dist > (daNote.mustPress ? _cullDistPlayer : _cullDistOpponent))
				{
					if (!daNote.culled)
					{
						daNote.culled = true;
						daNote.visible = false;
						daNote.active = false;
					}
					return;
				}
			}
		}
		if (daNote.culled)
		{
			daNote.culled = false;
			daNote.visible = true;
			daNote.active = true;
		}

		var strumGroup:FlxTypedGroup<StrumNote> = daNote.mustPress ? playerStrums : opponentStrums;
		var strumIdx:Int = daNote.noteData;
		var groupLen:Int = strumGroup.members.length;
		if (groupLen <= 0) return;
		if (strumIdx < 0 || strumIdx >= groupLen) strumIdx = Math.floor(Math.abs(strumIdx)) % groupLen;
		var strum:StrumNote = strumGroup.members[strumIdx];
		if (strum == null) return;

		var cosArr:Array<Float> = daNote.mustPress ? _playerLaneCos : _oppLaneCos;
		var sinArr:Array<Float> = daNote.mustPress ? _playerLaneSin : _oppLaneSin;
		var cosDir:Null<Float> = (strumIdx < cosArr.length) ? cosArr[strumIdx] : null;
		var sinDir:Null<Float> = (strumIdx < sinArr.length) ? sinArr[strumIdx] : null;
		daNote.followStrumNote(strum, fakeCrochet, songSpeed / playbackRate, cosDir, sinDir);

		// 屏幕外的音符不提交绘制(FlxGroup.draw 跳过 visible=false); 判定只用 strumTime。
		daNote.visible = (daNote.y > -400 && daNote.y < FlxG.height + 400);
		// Botplay 下越过受体上沿的普通箭头不提交绘制: 密集谱里未及时结算的音符不能冲到受体上方。
		if (cpuControlled && !daNote.isSustainNote)
		{
			if (strum.downScroll)
			{
				if (daNote.y > strum.y) daNote.visible = false;
			}
			else if (daNote.y < strum.y)
			{
				daNote.visible = false;
			}
		}

		if (daNote.mustPress)
		{
			if (cpuControlled && !daNote.blockHit)
			{
				var __due:Bool = daNote.strumTime <= Conductor.songPosition;
				if (!daNote.wasGoodHit)
				{
					if (daNote.canBeHit && (daNote.isSustainNote || __due))
					{
						// Botplay 每帧命中预算: 一堆音符同时到期时下一帧继续, 不会一帧打几千次 goodNoteHit
						if (_frameBotHits < BOTPLAY_HIT_BUDGET)
						{
							_frameBotHits++;
							goodNoteHit(daNote);
						}
						else if (!daNote.isSustainNote && !daNote.ignoreNote && !daNote.hitCausesMiss)
						{
							// 预算耗尽: 廉价结算, 避免音符滞留。
							// 只对普通 tap: 长按小段必须走 goodNoteHit(加血/连体判定), 廉价结算不加血。
							botSettleDueNote(daNote);
						}
					}
					else if (__due && !daNote.isSustainNote && !daNote.ignoreNote && !daNote.hitCausesMiss)
					{
						// 已经到时间但错过了 canBeHit 窗口(帧抖动/高密度/剔除边界):
						// 仍按过期判定直接结算回收, 不让它画在受体上方再飞走。
						// 长按小段除外: 它们早侧判定窗为 0(earlyHitMult=0), 到期帧 canBeHit 必为 false,
						// 这里若吞掉就永远不进 goodNoteHit → botplay 长条不持续加血/不播动画。
						botSettleDueNote(daNote);
					}
				}
			}
		}
		else if (daNote.wasGoodHit && !daNote.hitByOpponent && !daNote.ignoreNote)
		{
			if (_frameOppHits < BOTPLAY_HIT_BUDGET)
			{
				_frameOppHits++;
				opponentNoteHit(daNote);
			}
		}

		// 命中可能已经回收了当前 Note(普通 tap/tails); 回收后的字段不能再读写。
		if (!daNote.alive) return;

		if (daNote.isSustainNote && strum.sustainReduce) daNote.clipToStrumNote(strum);

		// Kill extremely late notes and cause misses
		if (Conductor.songPosition - daNote.strumTime > noteKillOffset)
		{
			if (daNote.mustPress && !cpuControlled && !daNote.ignoreNote && !endingSong && (daNote.tooLate || !daNote.wasGoodHit))
				noteMiss(daNote);
			// Botplay 卡预算/卡剔除时仍把过期 player tap 记作命中, 保证连击不因帧率波动而丢。
			if (canBotBulkCountNote(daNote) && !daNote.wasGoodHit)
				addBotBulkHit((daNote.noteDensity > 0) ? daNote.noteDensity : 1);

			daNote.active = daNote.visible = false;
			invalidateNote(daNote);
		}
	}

	/** 每轨 cos/sin 只需每帧算一次, 30+ 条音符不再重复 Math.cos/sin。 */
	function refreshLaneTrigCaches():Void
	{
		cacheLaneTrig(playerStrums, _playerLaneCos, _playerLaneSin);
		cacheLaneTrig(opponentStrums, _oppLaneCos, _oppLaneSin);
	}

	static function cacheLaneTrig(group:FlxTypedGroup<StrumNote>, cosOut:Array<Float>, sinOut:Array<Float>):Void
	{
		var members:Array<StrumNote> = group.members;
		var len:Int = members.length;
		if (cosOut.length < len) cosOut.resize(len);
		if (sinOut.length < len) sinOut.resize(len);
		for (i in 0...len)
		{
			var st:StrumNote = members[i];
			if (st == null) continue;
			var rad:Float = st.direction * Math.PI / 180;
			cosOut[i] = Math.cos(rad);
			sinOut[i] = Math.sin(rad);
		}
	}

	function resetBotGateArrays():Void
	{
		for (i in 0..._botCharAnim.length) _botCharAnim[i] = false;
		for (i in 0..._oppCharAnim.length) _oppCharAnim[i] = false;
		for (i in 0..._botStrumConfirm.length) _botStrumConfirm[i] = false;
		for (i in 0..._oppStrumConfirm.length) _oppStrumConfirm[i] = false;
	}

	/**
	 * 按真实受体几何/镜头缩放计算两侧屏外剔除距离, 并推导可见物化视野(ms)。
	 * 每帧一次即可; 比固定 FlxG.height+500 更紧, 低滚动速度/高节奏谱面不至于提前生成海量 Not
	 * 帧量化越界由随帧时间/滚动速度增大的 margin 兜底。
	 */
	function refreshNoteCullRanges(elapsed:Float):Void
	{
		var zoom:Float = (camHUD != null && camHUD.zoom > 0 && camHUD.zoom < 32) ? camHUD.zoom : 1;
		var viewTop:Float = (camHUD != null) ? camHUD.scroll.y : 0;
		var viewBottom:Float = viewTop + FlxG.height / zoom;
		var speedForPos:Float = songSpeed / Math.max(0.0001, playbackRate);
		var quantizeMs:Float = Math.max(120.0, elapsed * 1000 * 1.5);
		var cullMargin:Float = 140 + 0.45 * speedForPos * quantizeMs;
		_cullDistPlayer = noteCullDistFor(playerStrums, viewTop, viewBottom, cullMargin);
		_cullDistOpponent = noteCullDistFor(opponentStrums, viewTop, viewBottom, cullMargin);

		var cullMin:Float = Math.min(_cullDistPlayer, _cullDistOpponent);
		var speedFactor:Float = 0.45 * speedForPos;
		if (speedFactor <= 0.0001) speedFactor = 0.45;
		_visHorizonMs = Math.min(spawnTime * playbackRate, Math.max(120.0, (cullMin + cullMargin) / speedFactor));
	}

	static function noteCullDistFor(group:FlxTypedGroup<StrumNote>, viewTop:Float, viewBottom:Float, margin:Float):Float
	{
		var minY:Float = 1e9;
		var maxY:Float = -1e9;
		var members:Array<StrumNote> = group.members;
		for (i in 0...members.length)
		{
			var st:StrumNote = members[i];
			if (st == null) continue;
			if (st.y < minY) minY = st.y;
			if (st.y > maxY) maxY = st.y;
		}
		if (minY > maxY) return 2200; // 受体尚未就绪: 保守默认值

		var below:Float = viewBottom - maxY + margin;
		var above:Float = minY - viewTop + margin;
		var dist:Float = (below > above) ? below : above;
		var s0:StrumNote = members.length > 0 ? members[0] : null;
		var sinY:Float = (s0 == null) ? 1 : Math.abs(Math.sin(s0.direction * Math.PI / 180));
		return (sinY < 0.35) ? 1e12 : dist / sinY;
	}

	/** Seiun 绘制顺序: sustain 先画(在 tap 下面), 再按 y 排序(靠近判定线在上)。 */
	public static function noteDrawOrder(order:Int, a:Note, b:Note):Int
	{
		final la:Bool = a.isSustainNote;
		final lb:Bool = b.isSustainNote;
		if (la != lb) return la ? -1 : 1;
		return FlxSort.byY(order, a, b);
	}

	/** Sort visible notes within each lane; NoteGroup batches lanes separately for drawing. */
	function fasterNoteSort(order:Int):Void
	{
		var members:Array<Note> = notes.members;
		for (lane in 0..._noteSortCount.length)
		{
			var count:Int = _noteSortCount[lane];
			var bucket:Array<Note> = _noteSortLanes[lane];
			var laneSlots:Array<Int> = _noteSortSlots[lane];
			if (_noteSortNeedsValidation)
			{
				var write:Int = 0;
				for (read in 0...count)
				{
					var candidate:Note = bucket[read];
					if (candidate != null && candidate.alive && candidate.exists && candidate.visible
						&& candidate.memberIndex >= 0 && candidate.memberIndex < notes.length
						&& notes.members[candidate.memberIndex] == candidate)
					{
						bucket[write] = candidate;
						laneSlots[write] = candidate.memberIndex;
						write++;
					}
				}
				count = write;
				_noteSortCount[lane] = count;
			}
			if (count < 2) continue;
			if (_cmpNoteYAsc == null) _cmpNoteYAsc = function(a:Note, b:Note):Int return noteDrawOrderStable(FlxSort.ASCENDING, a, b);
			if (_cmpNoteY == null) _cmpNoteY = function(a:Note, b:Note):Int return noteDrawOrderStable(FlxSort.DESCENDING, a, b);
			var compare:Note->Note->Int = order == FlxSort.ASCENDING ? _cmpNoteYAsc : _cmpNoteY;
			var sorted:Bool = true;
			for (k in 1...count)
			{
				if (compare(bucket[k - 1], bucket[k]) > 0) { sorted = false; break; }
			}
			if (!sorted)
			{
				// PC's note Y order is almost always stable from frame to frame. Use an
				// allocation-free insertion pass for the few newly crossed notes; fall
				// back to the bounded O(n log n) heap path if a mod changes many speeds.
				sortDesktopNotePrefix(bucket, count, compare);
			}
			for (k in 0...count)
			{
				var note:Note = bucket[k];
				var slot:Int = laneSlots[k];
				if (note != null && note.alive && note.exists && slot >= 0 && slot < notes.length && notes.members[slot] != null)
				{
					notes.members[slot] = note;
					note.memberIndex = slot;
				}
			}
		}
		for (lane in 0..._noteSortCount.length)
		{
			var bucket:Array<Note> = _noteSortLanes[lane];
			for (i in _noteSortCount[lane]...bucket.length) bucket[i] = null;
			var slots:Array<Int> = _noteSortSlots[lane];
			for (i in _noteSortCount[lane]...slots.length) slots[i] = -1;
		}
		_noteSortNeedsValidation = false;
	}

	static function noteDrawOrderStable(order:Int, a:Note, b:Note):Int
	{
		var result:Int = noteDrawOrder(order, a, b);
		return result != 0 ? result : a.memberIndex - b.memberIndex;
	}

	/** Turbo's compact living list. It is used only for no-script gameplay, where members cannot be edited externally. */
	function addTurboActiveNote(note:Note):Void
	{
		if (!turboModeActive || note == null) return;
		if (note.activeIdx >= 0 && note.activeIdx < _turboActiveNotes.length && _turboActiveNotes[note.activeIdx] == note) return;
		note.activeIdx = _turboActiveNotes.length;
		_turboActiveNotes.push(note);
	}

	function removeTurboActiveNote(note:Note):Bool
	{
		if (note == null) return false;
		var idx:Int = note.activeIdx;
		if (idx < 0 || idx >= _turboActiveNotes.length || _turboActiveNotes[idx] != note) return false;
		removeTurboActiveAt(idx);
		return true;
	}

	function removeTurboActiveAt(idx:Int):Void
	{
		if (idx < 0 || idx >= _turboActiveNotes.length) return;
		var last:Note = _turboActiveNotes[_turboActiveNotes.length - 1];
		var removed:Note = _turboActiveNotes[idx];
		_turboActiveNotes.pop();
		if (last != removed)
		{
			_turboActiveNotes[idx] = last;
			last.activeIdx = idx;
		}
		if (removed != null) removed.activeIdx = -1;
	}

	function rebuildTurboActiveNotes():Void
	{
		if (!turboModeActive) return;
		for (oldNote in _turboActiveNotes)
			if (oldNote != null) oldNote.activeIdx = -1;
		_turboActiveNotes.resize(0);
		var members:Array<Note> = notes.members;
		for (i in 0...notes.length)
		{
			var note:Note = members[i];
			if (note != null && note.alive && note.exists)
			{
				note.activeIdx = _turboActiveNotes.length;
				_turboActiveNotes.push(note);
			}
			else if (note != null) note.activeIdx = -1;
		}
	}

	function queueNoteForSort(note:Note, members:Array<Note>):Void
	{
		if (note == null || !note.alive || !note.exists || !note.visible
			|| note.memberIndex < 0 || note.memberIndex >= notes.length || members[note.memberIndex] != note) return;
		var lane:Int = note.noteData < 0 ? 0 : note.noteData;
		while (lane >= _noteSortCount.length)
		{
			_noteSortLanes.push([]);
			_noteSortSlots.push([]);
			_noteSortCount.push(0);
		}
		var bucketIndex:Int = _noteSortCount[lane]++;
		var laneNotes:Array<Note> = _noteSortLanes[lane];
		var laneSlots:Array<Int> = _noteSortSlots[lane];
		if (bucketIndex < laneNotes.length) laneNotes[bucketIndex] = note else laneNotes.push(note);
		if (bucketIndex < laneSlots.length) laneSlots[bucketIndex] = note.memberIndex else laneSlots.push(note.memberIndex);
	}

	/** In-place heap sort for a lane bucket prefix; no per-frame temporary array allocation. */
	static function sortNotePrefix(items:Array<Note>, count:Int, compare:Note->Note->Int):Void
	{
		var start:Int = Std.int(count / 2) - 1;
		while (start >= 0)
		{
			var root:Int = start;
			while (root * 2 + 1 < count)
			{
				var child:Int = root * 2 + 1;
				if (child + 1 < count && compare(items[child], items[child + 1]) < 0) child++;
				if (compare(items[root], items[child]) >= 0) break;
				var swap:Note = items[root]; items[root] = items[child]; items[child] = swap;
				root = child;
			}
			start--;
		}
		var end:Int = count - 1;
		while (end > 0)
		{
			var swap:Note = items[end]; items[end] = items[0]; items[0] = swap;
			end--;
			var root:Int = 0;
			while (root * 2 + 1 <= end)
			{
				var child:Int = root * 2 + 1;
				if (child + 1 <= end && compare(items[child], items[child + 1]) < 0) child++;
				if (compare(items[root], items[child]) >= 0) break;
				swap = items[root]; items[root] = items[child]; items[child] = swap;
				root = child;
			}
		}
	}

	/** Desktop-only adaptive repair for lane order; Android keeps its own heap-only path. */
	static function sortDesktopNotePrefix(items:Array<Note>, count:Int, compare:Note->Note->Int):Void
	{
		var shifts:Int = 0;
		var shiftLimit:Int = count * 2;
		for (i in 1...count)
		{
			var note:Note = items[i];
			var j:Int = i;
			while (j > 0 && compare(items[j - 1], note) > 0)
			{
				items[j] = items[j - 1];
				j--;
				shifts++;
				if (shifts > shiftLimit)
				{
					items[j] = note;
					sortNotePrefix(items, count, compare);
					return;
				}
			}
			items[j] = note;
		}
	}

	public function invalidateNote(note:Note):Void {
		if (note == null) return;
		_noteSortNeedsValidation = true;
		if (turboModeActive && !removeTurboActiveNote(note)) _turboActiveNeedsRebuild = true;
		// 长条头与长条段不进对象池: 它们的 prevNote / parent / tail 仍被链上后续节点引用,
		// 若复用会被 resetForReuse() 把 wasGoodHit 重置为 false、tail 清空, 导致后续长条段接不住与空引用闪退。
		// 与原版一致直接销毁移除(wasGoodHit 等状态保留不变), 普通 tap 继续走对象池。
		if (note.isSustainNote || note.sustainLength > 0 || note.tail.length > 0)
		{
			note.kill();
			notes.removeFast(note);
			@:privateAccess
			{
				note.inPool = true;
				note.memberIndex = -1;
				note.activeIdx = -1;
				note.culled = false;
			}
			// 注意: 不清 tail / prevNote / parent / wasGoodHit, 保留给链上后续节点引用
			note.active = false;
			note.visible = false;
			note.destroy();
			return;
		}
		note.kill();
		notes.removeFast(note);
		note.recycle();	// C1: 回收进对象池(替代 destroy, 免每音符堆分配)
	}

	public function spawnNoteSplashOnNote(note:Note) {
		if(note != null) {
			var strum:StrumNote = playerStrums.members[note.noteData];
			if(strum != null)
				spawnNoteSplash(strum.x, strum.y, note.noteData, note);
		}
	}

	public function spawnNoteSplash(x:Float, y:Float, data:Int, ?note:Note = null) {
		// Seiun 式 splash 预算: 每帧最多 16 个、同时存活最多 256 个, 防密集命中刷爆 HUD
		if (splashBudget <= 0 || grpNoteSplashes.countLiving() >= MAX_SPLASH_ALIVE) return;
		splashBudget--;
		var splash:NoteSplash = grpNoteSplashes.recycle(NoteSplash);
		splash.setupNoteSplash(x, y, data, note);
		grpNoteSplashes.add(splash);
	}

	override function destroy() {
		_camGlitchEffects = [];
		_spriteGlitchSprites = [];
		_spriteGlitchEffects = [];
		// 性能诊断: 曲终自动关闭并落盘
		if (backend.PerfProbe.enabled)
		{
			backend.PerfProbe.setEnabled(false);
			ClientPrefs.data.perfDiag = false;
			ClientPrefs.saveSettings();
		}

		// Leaving the song: drop the song-level compatibility context and put the mod-level verdict back (otherwise the status line falls back to "unidentified" in the menu)
		backend.CompatDetect.leaveSong();

		// C1: 状态销毁前把剩余音符回收进池(旧实现随 group 一起 destroy), 下一首歌/重开可直接复用
		if (notes != null)
		{
			while (notes.length > 0)
			{
				var daNote:Note = notes.members[0];
				daNote.active = false;
				daNote.visible = false;
				notes.removeFast(daNote);
				daNote.recycle();
			}
		}
		if (unspawnNotes != null)
		{
			while (unspawnNotes.length > 0)
			{
				var daNote:Note = unspawnNotes.pop();
				if (daNote != null) daNote.recycle();
			}
		}
		// C1 诊断: 一趟打歌结束后新建/复用计数, 用于确认对象池生效
		backend.PerfProbe.log('[池] 音符 新建=' + Note.createdCount + ' 复用=' + Note.reusedCount + ' 池=' + Note.pool.length);

		#if LUA_ALLOWED
		for (lua in luaArray)
		{
			lua.call('onDestroy', []);
			lua.stop();
		}
		luaArray = [];
		FunkinLua.customFunctions.clear();
		#end

		#if HSCRIPT_ALLOWED
		for (script in hscriptArray)
			if(script != null)
			{
				script.call('onDestroy');
				script.destroy();
			}

		while (hscriptArray.length > 0)
			hscriptArray.pop();
		#end

		FlxG.stage.removeEventListener(KeyboardEvent.KEY_DOWN, onKeyPress);
		FlxG.stage.removeEventListener(KeyboardEvent.KEY_UP, onKeyRelease);
		FlxG.animationTimeScale = 1;
		#if FLX_PITCH FlxG.sound.music.pitch = 1; #end
		Note.globalRgbShaders = [];
		backend.NoteTypesConfig.clearNoteTypesData();
		// 音频对象挂在全局 FlxG.sound.list 上, 不随状态销毁 —— 显式释放(PCM/AL缓冲)
		if (vocals != null) { FlxG.sound.list.remove(vocals); vocals.destroy(); }
		if (opponentVocals != null) { FlxG.sound.list.remove(opponentVocals); opponentVocals.destroy(); }
		if (inst != null) { FlxG.sound.list.remove(inst); inst.destroy(); }
		// 小键盘累计计数落盘(退出曲目后保留)
		if (kpsCounter != null) kpsCounter.flushCounts();
		instance = null;
		super.destroy();
	}

	var lastStepHit:Int = -1;
	var resyncCount:Int = 0;	// 诊断: resync 次数写入 perf_log, 用来验证"人声卡"是否消失
	var lastStepResyncWall:Int = -10000;
	var stepHardJumpLatched:Bool = false;
	static inline var STEP_RESYNC_COOLDOWN_MS:Int = 500;
	static inline var STEP_RESYNC_HARD_JUMP_MS:Float = 500;
	var vocalsFollowTimer:Float = 0;						// 人声跟随: 检查间隔计时
	var vocalsFixCount:Int = 0;								// 修正次数(上限 16, 只写前 8 次日志)
	static inline var VOCALS_FOLLOW_TOL:Float = 35;			// 人声与伴奏偏差超过 35ms 才 seek
	override function stepHit()
	{
		if (SONG.needsVoices && FlxG.sound.music.time >= -ClientPrefs.data.noteOffset)
		{
			var timeSub:Float = Conductor.songPosition - Conductor.offset;
			// 阈值 20ms → 120ms: 20ms 判据与 update 的 25ms 死区重叠, 实测 |drift| 长期贴着 15~25ms,
			// 等于每 step 都可能判重同步; 而 resyncVocals() = vocals.pause()+time+play(), 每次都会打断人声流
			// (每秒 1 次以上即可闻"卡卡的")。人耳对音画不同步可容忍 ~100ms, 对音频中断零容忍,
			// 因此只在真正漂移时修, 放宽到 120ms。
			var syncTime:Float = Math.max(120, 120 * playbackRate);
			// 曲3 实测歌末: music 归零(=162ms) 而 vocals 仍停在 287260ms → 差值必然巨大 → resyncVocals()
			// 里的 "vocals.time = songPosition" 会把还在歌尾的人声硬拽回 0(与 I2 的"大跳不修"同一类事故)。
			// 判据: 单侧偏差 >3s 只可能是 seek/歌末/从头再来, 不是漂移 → 不修。
			var vocalJump:Float = (vocals.length > 0) ? Math.abs(vocals.time - timeSub) : 0;
			var oppJump:Float = (opponentVocals.length > 0) ? Math.abs(opponentVocals.time - timeSub) : 0;
			var musicDiff:Float = FlxG.sound.music.time - timeSub;
			var hasLargeJump:Bool = Math.abs(musicDiff) > STEP_RESYNC_HARD_JUMP_MS
				|| vocalJump > STEP_RESYNC_HARD_JUMP_MS || oppJump > STEP_RESYNC_HARD_JUMP_MS;
			if (!hasLargeJump) stepHardJumpLatched = false;
			if (vocalJump < 3000 && oppJump < 3000
			&& (Math.abs(musicDiff) > syncTime ||
			(vocals.length > 0 && vocalJump > syncTime) ||
			(opponentVocals.length > 0 && oppJump > syncTime)))
			{
				var wallNow:Int = System.getTimer();
				if ((hasLargeJump && !stepHardJumpLatched)
					|| (!hasLargeJump && wallNow - lastStepResyncWall >= STEP_RESYNC_COOLDOWN_MS))
				{
					lastStepResyncWall = wallNow;
					stepHardJumpLatched = hasLargeJump;
					resyncVocals('step');
				}
			}
		}

		super.stepHit();

		if(curStep == lastStepHit) {
			return;
		}

		lastStepHit = curStep;
		setOnScripts('curStep', curStep);
		callOnScripts('onStepHit');
	}

	var lastBeatHit:Int = -1;

	override function beatHit()
	{
		if(lastBeatHit >= curBeat) {
			//trace('BEAT HIT: ' + curBeat + ', LAST HIT: ' + lastBeatHit);
			return;
		}

		// 图标挤压: 每拍按各自血量起振(玩家/对手互补档位; miss 静止期间跳过; 原版 beat 弹跳已替代)
		if (!iconIsMissed) { startIconSquashByHp(0); startIconSquashByHp(1); }

		characterBopper(curBeat);

		super.beatHit();
		lastBeatHit = curBeat;

		setOnScripts('curBeat', curBeat);
		callOnScripts('onBeatHit');
	}

	public function characterBopper(beat:Int):Void
	{
		if (gf != null && beat % Math.round(gfSpeed * gf.danceEveryNumBeats) == 0 && !gf.getAnimationName().startsWith('sing') && !gf.stunned)
			gf.dance();
		if (boyfriend != null && beat % boyfriend.danceEveryNumBeats == 0 && !boyfriend.getAnimationName().startsWith('sing') && !boyfriend.stunned)
			boyfriend.dance();
		if (dad != null && beat % dad.danceEveryNumBeats == 0 && !dad.getAnimationName().startsWith('sing') && !dad.stunned)
			dad.dance();
	}

	public function playerDance():Void
	{
		var char:Character = controlledCharacter();
		if (char == null || char.isAnimationNull()) return;
		// Botplay 长按期间保持唱歌姿势(与手动按住一致): sing 动画播完或超过 holdTimer 也不回待机
		if (cpuControlled && Conductor.songPosition <= _botHoldEnd) return;
		var anim:String = char.getAnimationName();
		if (!anim.startsWith('sing') || anim.endsWith('miss')) return;
		var holdThreshold:Float = Conductor.stepCrochet * (0.0011 #if FLX_PITCH / FlxG.sound.music.pitch #end) * char.singDuration;
		// 长按动画(singX-hold / -hold-loop)播完不等于长按结束：只有尾巴暂停命中、holdTimer 超时后才回待机
		if (anim.endsWith('-hold') || anim.endsWith('-hold-loop'))
		{
			if (char.holdTimer > holdThreshold) char.dance();
			return;
		}
		if ((char.isAnimationFinished() || char.holdTimer > holdThreshold))
			char.dance();
	}

	override function sectionHit()
	{
		if (SONG.notes[curSection] != null)
		{
			if (generatedMusic && !endingSong && !isCameraOnForcedPos)
				moveCameraSection();

			if (camZooming && FlxG.camera.zoom < 1.35 && ClientPrefs.data.camZooms)
			{
				FlxG.camera.zoom += 0.015 * camZoomingMult;
				camHUD.zoom += 0.03 * camZoomingMult;
			}

			if (SONG.notes[curSection].changeBPM)
			{
				Conductor.bpm = SONG.notes[curSection].bpm;
				setOnScripts('curBpm', Conductor.bpm);
				setOnScripts('crochet', Conductor.crochet);
				setOnScripts('stepCrochet', Conductor.stepCrochet);
			}
			setOnScripts('mustHitSection', SONG.notes[curSection].mustHitSection);
			setOnScripts('altAnim', SONG.notes[curSection].altAnim);
			setOnScripts('gfSection', SONG.notes[curSection].gfSection);
		}
		super.sectionHit();

		setOnScripts('curSection', curSection);
		callOnScripts('onSectionHit');
	}

	#if (LUA_ALLOWED || HSCRIPT_ALLOWED)
	public function noteScriptExists(relPath:String):Bool
	{
		#if MODS_ALLOWED
		var p:String = Paths.modFolders(relPath);
		if (!FileSystem.exists(p)) p = Paths.getSharedPath(relPath);
		return FileSystem.exists(p);
		#else
		return OpenFlAssets.exists(Paths.getSharedPath(relPath));
		#end
	}
	#end

	#if (LUA_ALLOWED || HSCRIPT_ALLOWED)
	/** Loading of global scripts (scripts/) + stage scripts (stages/<stage>); the timing depends on the compatibility version, see create(). */
	function loadGlobalAndStageScripts():Void
	{
		for (folder in Mods.directoriesWithFile(Paths.getSharedPath(), 'scripts/'))
			for (file in FileSystem.readDirectory(folder))
			{
				#if LUA_ALLOWED
				if(file.toLowerCase().endsWith('.lua'))
					new FunkinLua(folder + file);
				#end

				#if HSCRIPT_ALLOWED
				if(file.toLowerCase().endsWith('.hx'))
					initHScript(folder + file);
				#end
			}

		#if LUA_ALLOWED
		startLuasNamed('stages/' + curStage + '.lua');
		#end

		#if HSCRIPT_ALLOWED
		startHScriptsNamed('stages/' + curStage + '.hx');
		#end
	}
	#end

	#if LUA_ALLOWED
	public function startLuasNamed(luaFile:String)
	{
		#if MODS_ALLOWED
		var luaToLoad:String = Paths.modFolders(luaFile);
		if(!FileSystem.exists(luaToLoad))
			luaToLoad = Paths.getSharedPath(luaFile);

		if(FileSystem.exists(luaToLoad))
		#elseif sys
		var luaToLoad:String = Paths.getSharedPath(luaFile);
		if(OpenFlAssets.exists(luaToLoad))
		#end
		{
			for (script in luaArray)
				if(script.scriptName == luaToLoad) return false;

			new FunkinLua(luaToLoad);
			return true;
		}
		return false;
	}
	#end

	#if HSCRIPT_ALLOWED
	public function startHScriptsNamed(scriptFile:String)
	{
		#if MODS_ALLOWED
		var scriptToLoad:String = Paths.modFolders(scriptFile);
		if(!FileSystem.exists(scriptToLoad))
			scriptToLoad = Paths.getSharedPath(scriptFile);
		#else
		var scriptToLoad:String = Paths.getSharedPath(scriptFile);
		#end

		if(FileSystem.exists(scriptToLoad))
		{
			if (SScript.global.exists(scriptToLoad)) return false;

			initHScript(scriptToLoad);
			return true;
		}
		return false;
	}

	public function initHScript(file:String)
	{
		try
		{
			var newScript:HScript = new HScript(null, file);
			if(newScript.parsingException != null)
			{
				addTextToDebug('ERROR ON LOADING: ${newScript.parsingException.message}', FlxColor.RED);
				newScript.destroy();
				return;
			}

			hscriptArray.push(newScript);
			if(newScript.exists('onCreate'))
			{
				var callValue = newScript.call('onCreate');
				if(!callValue.succeeded)
				{
					for (e in callValue.exceptions)
					{
						if (e != null)
						{
							var len:Int = e.message.indexOf('\n') + 1;
							if(len <= 0) len = e.message.length;
								addTextToDebug('ERROR ($file: onCreate) - ${e.message.substr(0, len)}', FlxColor.RED);
						}
					}

					newScript.destroy();
					hscriptArray.remove(newScript);
					trace('failed to initialize tea interp!!! ($file)');
				}
				else trace('initialized tea interp successfully: $file');
			}

		}
		catch(e)
		{
			var len:Int = e.message.indexOf('\n') + 1;
			if(len <= 0) len = e.message.length;
			addTextToDebug('ERROR - ' + e.message.substr(0, len), FlxColor.RED);
			var newScript:HScript = cast (SScript.global.get(file), HScript);
			if(newScript != null)
			{
				newScript.destroy();
				hscriptArray.remove(newScript);
			}
		}
	}
	#end

	public function callOnScripts(funcToCall:String, args:Array<Dynamic> = null, ignoreStops = false, exclusions:Array<String> = null, excludeValues:Array<Dynamic> = null):Dynamic {
		var returnVal:Dynamic = LuaUtils.Function_Continue;
		// B2: 无脚本时零开销短路(每帧 2 次以上的调用原本仍会分配 3 个默认数组)
		if (hasNoScripts()) return returnVal;
		if(args == null) args = EMPTY_ARGS;
		if(exclusions == null) exclusions = EMPTY_EXCLUSIONS;
		if(excludeValues == null) excludeValues = DEFAULT_EXCLUDE_VALUES;	// P2: 共享只读默认表, 免每调用一配

		var result:Dynamic = callOnLuas(funcToCall, args, ignoreStops, exclusions, excludeValues);
		if(result == null || excludeValues.contains(result)) result = callOnHScript(funcToCall, args, ignoreStops, exclusions, excludeValues);
		return result;
	}

	public function callOnLuas(funcToCall:String, args:Array<Dynamic> = null, ignoreStops = false, exclusions:Array<String> = null, excludeValues:Array<Dynamic> = null):Dynamic {
		var returnVal:Dynamic = LuaUtils.Function_Continue;
		#if LUA_ALLOWED
		if(args == null) args = EMPTY_ARGS;
		if(exclusions == null) exclusions = EMPTY_EXCLUSIONS;
		if(excludeValues == null) excludeValues = DEFAULT_EXCLUDE_VALUES;	// P2: 共享只读默认表

		// P3: closed 清理数组只在真有已关闭脚本时才分配(绝大多数调用为空跑)
		var arr:Array<FunkinLua> = null;
		for (script in luaArray)
		{
			if(script.closed)
			{
				if(arr == null) arr = [];
				arr.push(script);
				continue;
			}

			if(exclusions.contains(script.scriptName))
				continue;

			#if mobile
			var __luT0:Float = backend.PerfProbe.enabled ? haxe.Timer.stamp() * 1000 : 0;
			#end
			var myValue:Dynamic = script.call(funcToCall, args);
			#if mobile
			if (__luT0 > 0)
			{
				var __luMs:Float = haxe.Timer.stamp() * 1000 - __luT0;
				if (__luMs >= 20)	// M3: 点名"哪个脚本的哪个回调"吃了这一帧(≥20ms 才记)
					backend.PerfProbe.log('脚本 ' + Math.round(__luMs) + 'ms ' + script.scriptName + ' :: ' + funcToCall);
			}
			#end
			if((myValue == LuaUtils.Function_StopLua || myValue == LuaUtils.Function_StopAll) && !excludeValues.contains(myValue) && !ignoreStops)
			{
				returnVal = myValue;
				break;
			}

			if(myValue != null && !excludeValues.contains(myValue))
				returnVal = myValue;

			if(script.closed)
			{
				if(arr == null) arr = [];
				arr.push(script);
			}
		}

		if(arr != null)
			for (script in arr)
				luaArray.remove(script);
		#end
		return returnVal;
	}

	public function callOnHScript(funcToCall:String, args:Array<Dynamic> = null, ?ignoreStops:Bool = false, exclusions:Array<String> = null, excludeValues:Array<Dynamic> = null):Dynamic {
		var returnVal:Dynamic = LuaUtils.Function_Continue;

		#if HSCRIPT_ALLOWED
		if(exclusions == null) exclusions = EMPTY_EXCLUSIONS;
		// P2: 默认走共享表; 只有调用方自带 excludeValues 时才 push Continue(旧语义), 共享表永不被写
		if(excludeValues == null) excludeValues = DEFAULT_EXCLUDE_VALUES;
		else if(excludeValues.indexOf(LuaUtils.Function_Continue) < 0) excludeValues.push(LuaUtils.Function_Continue);

		var len:Int = hscriptArray.length;
		if (len < 1)
			return returnVal;
		for(i in 0...len) {
			var script:HScript = hscriptArray[i];
			if(script == null || !script.exists(funcToCall) || exclusions.contains(script.origin))
				continue;

			var myValue:Dynamic = null;
			try {
				var callValue = script.call(funcToCall, args);
				if(!callValue.succeeded)
				{
					var e = callValue.exceptions[0];
					if(e != null)
					{
						var len:Int = e.message.indexOf('\n') + 1;
						if(len <= 0) len = e.message.length;
						addTextToDebug('ERROR (${callValue.calledFunction}) - ' + e.message.substr(0, len), FlxColor.RED);
					}
				}
				else
				{
					myValue = callValue.returnValue;
					if((myValue == LuaUtils.Function_StopHScript || myValue == LuaUtils.Function_StopAll) && !excludeValues.contains(myValue) && !ignoreStops)
					{
						returnVal = myValue;
						break;
					}

					if(myValue != null && !excludeValues.contains(myValue))
						returnVal = myValue;
				}
			}
		}
		#end

		return returnVal;
	}

	// B2: 共享空排除表(exclusions 在全部调用链里只读, 不含 mutate), 免每帧反复 new []
	static var EMPTY_EXCLUSIONS:Array<String> = [];

	// P2: 共享默认排除值表(只读: 调用链里只 contains; callOnHScript 自己的默认仍独立新建+push, 不共享)
	static var DEFAULT_EXCLUDE_VALUES:Array<Dynamic> = [LuaUtils.Function_Continue];

	// P2: 共享空参数表(args 在脚本调用链里只读遍历)
	static var EMPTY_ARGS:Array<Dynamic> = [];

	// B2: 是否无任何脚本(条件编译兼容只开 LUA/HSCRIPT 其一的配置)
	/** 检测当前是否有 Lua/HScript 定义了 onSpawnNote; 没有则物化循环无需逐音符派发脚本回调。 */
	function refreshSpawnNoteListeners():Void
	{
		_spawnNoteHasLua = false;
		#if LUA_ALLOWED
		if (luaArray.length > 0)
		{
			for (i in 0...luaArray.length)
			{
				var sc:FunkinLua = luaArray[i];
				if (sc == null || sc.closed) continue;
				if (sc.callbacks.exists('onSpawnNote'))
				{
					_spawnNoteHasLua = true;
					break;
				}
				if (sc.lua != null)
				{
					Lua.getglobal(sc.lua, 'onSpawnNote');
					var __t:Int = Lua.type(sc.lua, -1);
					Lua.pop(sc.lua, 1);
					if (__t == Lua.LUA_TFUNCTION)
					{
						_spawnNoteHasLua = true;
						break;
					}
				}
			}
		}
		#end
		_spawnNoteHasHScript = false;
		#if HSCRIPT_ALLOWED
		if (hscriptArray.length > 0)
		{
			for (i in 0...hscriptArray.length)
			{
				var sc:HScript = hscriptArray[i];
				if (sc != null && sc.exists('onSpawnNote'))
				{
					_spawnNoteHasHScript = true;
					break;
				}
			}
		}
		#end
	}

	function hasNoScripts():Bool
	{
		#if LUA_ALLOWED
			#if HSCRIPT_ALLOWED
			return luaArray.length == 0 && hscriptArray.length == 0;
			#else
			return luaArray.length == 0;
			#end
		#else
			#if HSCRIPT_ALLOWED
			return hscriptArray.length == 0;
			#else
			return true;
			#end
		#end
	}

	public function setOnScripts(variable:String, arg:Dynamic, exclusions:Array<String> = null) {
		// B2: 无脚本时零开销短路(每帧 5 次调用, 无脚本时原本仍各分配一次数组)
		if (hasNoScripts()) return;
		if(exclusions == null) exclusions = EMPTY_EXCLUSIONS;
		setOnLuas(variable, arg, exclusions);
		setOnHScript(variable, arg, exclusions);
	}

	public function setOnLuas(variable:String, arg:Dynamic, exclusions:Array<String> = null) {
		#if LUA_ALLOWED
		if(exclusions == null) exclusions = [];
		for (script in luaArray) {
			if(exclusions.contains(script.scriptName))
				continue;

			script.set(variable, arg);
		}
		#end
	}

	public function setOnHScript(variable:String, arg:Dynamic, exclusions:Array<String> = null) {
		#if HSCRIPT_ALLOWED
		if(exclusions == null) exclusions = [];
		for (script in hscriptArray) {
			if(exclusions.contains(script.origin))
				continue;

			if(!instancesExclude.contains(variable))
				instancesExclude.push(variable);
			script.set(variable, arg);
		}
		#end
	}

	function strumPlayAnim(isDad:Bool, id:Int, time:Float) {
		var spr:StrumNote = null;
		if(isDad) {
			spr = opponentStrums.members[id];
		} else {
			spr = playerStrums.members[id];
		}

		if(spr != null) {
			spr.playAnim('confirm', true);
			spr.resetAnim = time;
		}
	}

	public var ratingName:String = '?';
	public var ratingPercent:Float;
	public var ratingFC:String;
	public function RecalculateRating(badHit:Bool = false) {
		setOnScripts('score', songScore);
		setOnScripts('misses', songMisses);
		setOnScripts('hits', songHits);
		setOnScripts('combo', combo);

		var ret:Dynamic = callOnScripts('onRecalculateRating', null, true);
		if(ret != LuaUtils.Function_Stop)
		{
			ratingName = '?';
			if(totalPlayed != 0) //Prevent divide by 0
			{
				// Rating Percent
				ratingPercent = Math.min(1, Math.max(0, totalNotesHit / totalPlayed));
				//trace((totalNotesHit / totalPlayed) + ', Total: ' + totalPlayed + ', notes hit: ' + totalNotesHit);

				// Rating Name
				ratingName = ratingStuff[ratingStuff.length-1][0]; //Uses last string
				if(ratingPercent < 1)
					for (i in 0...ratingStuff.length-1)
						if(ratingPercent < ratingStuff[i][1])
						{
							ratingName = ratingStuff[i][0];
							break;
						}
			}
			fullComboFunction();
		}
		updateScore(badHit); // score will only update after rating is calculated, if it's a badHit, it shouldn't bounce
		setOnScripts('rating', ratingPercent);
		setOnScripts('ratingName', ratingName);
		setOnScripts('ratingFC', ratingFC);
	}

	#if ACHIEVEMENTS_ALLOWED
	private function checkForAchievement(achievesToCheck:Array<String> = null)
	{
		if(chartingMode) return;

		var usedPractice:Bool = (ClientPrefs.getGameplaySetting('practice') || ClientPrefs.getGameplaySetting('botplay'));
		if(cpuControlled) return;

		for (name in achievesToCheck) {
			if(!Achievements.exists(name)) continue;

			var unlock:Bool = false;
			if (name != WeekData.getWeekFileName() + '_nomiss') // common achievements
			{
				switch(name)
				{
					case 'ur_bad':
						unlock = (ratingPercent < 0.2 && !practiceMode);

					case 'ur_good':
						unlock = (ratingPercent >= 1 && !usedPractice);

					case 'oversinging':
						unlock = (boyfriend.holdTimer >= 10 && !usedPractice);

					case 'hype':
						unlock = (!boyfriendIdled && !usedPractice);

					case 'two_keys':
						unlock = (!usedPractice && keysPressed.length <= 2);

					case 'toastie':
						unlock = (!ClientPrefs.data.cacheOnGPU && !ClientPrefs.data.shaders && ClientPrefs.data.lowQuality && !ClientPrefs.data.antialiasing);

					case 'debugger':
						unlock = (songName == 'test' && !usedPractice);
				}
			}
			else // any FC achievements, name should be "weekFileName_nomiss", e.g: "week3_nomiss";
			{
				if(isStoryMode && campaignMisses + songMisses < 1 && Difficulty.getString().toUpperCase() == 'HARD'
					&& storyPlaylist.length <= 1 && !changedDifficulty && !usedPractice)
					unlock = true;
			}

			if(unlock) Achievements.unlock(name);
		}
	}
	#end

	#if (!flash && sys)
	public var runtimeShaders:Map<String, Array<String>> = new Map<String, Array<String>>();
	public function createRuntimeShader(name:String):FlxRuntimeShader
	{
		if(!ClientPrefs.data.shaders) return new FlxRuntimeShader();

		#if (!flash && MODS_ALLOWED && sys)
		if(!runtimeShaders.exists(name) && !initLuaShader(name))
		{
			FlxG.log.warn('Shader $name is missing!');
			return new FlxRuntimeShader();
		}

		var arr:Array<String> = runtimeShaders.get(name);
		return new FlxRuntimeShader(arr[0], arr[1]);
		#else
		FlxG.log.warn("Platform unsupported for Runtime Shaders!");
		return null;
		#end
	}

	public function initLuaShader(name:String, ?glslVersion:Int = 120)
	{
		if(!ClientPrefs.data.shaders) return false;

		#if (MODS_ALLOWED && !flash && sys)
		if(runtimeShaders.exists(name))
		{
			FlxG.log.warn('Shader $name was already initialized!');
			return true;
		}

		for (folder in Mods.directoriesWithFile(Paths.getSharedPath(), 'shaders/'))
		{
			var frag:String = folder + name + '.frag';
			var vert:String = folder + name + '.vert';
			var found:Bool = false;
			if(FileSystem.exists(frag))
			{
				frag = File.getContent(frag);
				found = true;
			}
			else frag = null;

			if(FileSystem.exists(vert))
			{
				vert = File.getContent(vert);
				found = true;
			}
			else vert = null;

			if(found)
			{
				runtimeShaders.set(name, [frag, vert]);
				//trace('Found shader $name!');
				return true;
			}
		}
			#if (LUA_ALLOWED || HSCRIPT_ALLOWED)
			addTextToDebug('Missing shader $name .frag AND .vert files!', FlxColor.RED);
			#else
			FlxG.log.warn('Missing shader $name .frag AND .vert files!');
			#end
		#else
		FlxG.log.warn('This platform doesn\'t support Runtime Shaders!');
		#end
		return false;
	}
	#end
}
