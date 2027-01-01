package objects;

import backend.animation.PsychAnimationController;
import backend.NoteTypesConfig;

import shaders.RGBPalette;
import shaders.RGBPalette.RGBShaderReference;

import objects.StrumNote;

import flixel.FlxG;
import flixel.graphics.frames.FlxFrame.FlxFrameAngle;
import flixel.graphics.frames.FlxFrame.FlxFrameType;
import flixel.math.FlxMatrix;
import flixel.math.FlxRect;
import openfl.geom.ColorTransform;

using StringTools;
using flixel.util.FlxColorTransformUtil;

typedef EventNote = {
	strumTime:Float,
	event:String,
	value1:String,
	value2:String
}

typedef NoteSplashData = {
	disabled:Bool,
	texture:String,
	useGlobalShader:Bool, //breaks r/g/b/a but makes it copy default colors for your custom note
	useRGBShader:Bool,
	antialiasing:Bool,
	r:FlxColor,
	g:FlxColor,
	b:FlxColor,
	a:Float
}

/**
 * The note object used as a data structure to spawn and manage notes during gameplay.
 * 
 * If you want to make a custom note type, you should search for: "function set_noteType"
**/
class Note extends FlxSprite
{
	public var extraData:Map<String, Dynamic> = new Map<String, Dynamic>();

	public var strumTime:Float = 0;
	public var noteData:Int = 0;

	public var mustPress:Bool = false;
	public var originalMustPress:Bool = false;	// 谱面原始侧: 对手模式翻转 mustPress 后仍保留脚本回调的原始归属
	public var canBeHit:Bool = false;
	public var tooLate:Bool = false;

	public var wasGoodHit:Bool = false;
	public var missed:Bool = false;

	public var ignoreNote:Bool = false;
	public var hitByOpponent:Bool = false;
	public var noteWasHit:Bool = false;
	public var prevNote:Note;
	public var nextNote:Note;

	public var spawned:Bool = false;
	// ===== Seiun 式音符运行期优化字段 =====
	// memberIndex: 在 notes.members 里的下标缓存(脚本回调不再 O(n) indexOf)
	// activeIdx: 在存活紧凑列表里的下标(swap-remove O(1) 维护)
	// culled: 当前因屏外剔除而暂停 active/visible
	public var memberIndex:Int = -1;
	public var activeIdx:Int = -1;
	public var culled:Bool = false;
	/** Turbo 折叠后的原始音符数量(1=未折叠); 命中/漏接按数量计入 combo/评分 */
	public var noteDensity:Int = 1;

	public var tail:Array<Note> = []; // for sustains
	public var parent:Note;
	public var blockHit:Bool = false; // only works for player

	public var sustainLength:Float = 0;
	public var isSustainNote:Bool = false;
	public var noteType(default, set):String = null;

	public var eventName:String = '';
	public var eventLength:Int = 0;
	public var eventVal1:String = '';
	public var eventVal2:String = '';

	public var rgbShader:RGBShaderReference;
	public static var globalRgbShaders:Array<RGBPalette> = [];
	public var inEditor:Bool = false;

	public var animSuffix:String = '';
	public var gfNote:Bool = false;
	public var earlyHitMult:Float = 1;
	public var lateHitMult:Float = 1;
	public var lowPriority:Bool = false;

	public static var SUSTAIN_SIZE:Int = 44;
	public static var swagWidth:Float = 160 * 0.7;
	public static var colArray:Array<String> = ['purple', 'blue', 'green', 'red'];
	public static var defaultNoteSkin(default, never):String = 'noteSkins/NOTE_assets';

	public var noteSplashData:NoteSplashData = {
		disabled: false,
		texture: null,
		antialiasing: !PlayState.isPixelStage,
		useGlobalShader: false,
		useRGBShader: (PlayState.SONG != null) ? !(PlayState.SONG.disableNoteRGB == true) : true,
		r: -1,
		g: -1,
		b: -1,
		a: ClientPrefs.data.splashAlpha
	};

	public var offsetX:Float = 0;
	public var offsetY:Float = 0;
	public var offsetAngle:Float = 0;
	public var multAlpha:Float = 1;
	public var multSpeed(default, set):Float = 1;

	public var copyX:Bool = true;
	public var copyY:Bool = true;
	public var copyAngle:Bool = true;
	public var copyAlpha:Bool = true;

	public var hitHealth:Float = 0.023;
	public var missHealth:Float = 0.0475;
	public var rating:String = 'unknown';
	public var ratingMod:Float = 0; //9 = unknown, 0.25 = shit, 0.5 = bad, 0.75 = good, 1 = sick
	public var ratingDisabled:Bool = false;

	public var texture(default, set):String = null;

	public var noAnimation:Bool = false;
	public var noMissAnimation:Bool = false;
	public var hitCausesMiss:Bool = false;
	public var distance:Float = 2000; //plan on doing scroll directions soon -bb

	public var hitsoundDisabled:Bool = false;
	public var hitsoundChartEditor:Bool = true;
	public var hitsound:String = 'hitsound';

	private function set_multSpeed(value:Float):Float {
		resizeByRatio(value / multSpeed);
		multSpeed = value;
		//trace('fuck cock');
		return value;
	}

	public function resizeByRatio(ratio:Float) //haha funny twitter shit
	{
		if(isSustainNote && animation.curAnim != null && !animation.curAnim.name.endsWith('end'))
		{
			scale.y *= ratio;
			updateHitbox();
		}
	}

	private function set_texture(value:String):String {
		if(texture != value) reloadNote(value);

		texture = value;
		return value;
	}

	public function defaultRGB()
	{
		if (rgbShader == null || ClientPrefs.data == null) return;
		var arr:Array<FlxColor> = (noteData >= 0 && noteData < ClientPrefs.data.arrowRGB.length) ? ClientPrefs.data.arrowRGB[noteData] : null;
		if(PlayState.isPixelStage && noteData >= 0 && noteData < ClientPrefs.data.arrowRGBPixel.length) arr = ClientPrefs.data.arrowRGBPixel[noteData];
		if (arr != null && arr.length >= 3)
		{
			rgbShader.r = arr[0];
			rgbShader.g = arr[1];
			rgbShader.b = arr[2];
		}
	}

	private function set_noteType(value:String):String {
		if (noteSplashData != null)
			noteSplashData.texture = PlayState.SONG != null ? PlayState.SONG.splashSkin : 'noteSplashes';
		if (rgbShader != null) defaultRGB();

		if(noteData > -1 && noteType != value) {
			switch(value) {
				case 'Hurt Note':
					ignoreNote = mustPress;
					//reloadNote('HURTNOTE_assets');
					//this used to change the note texture to HURTNOTE_assets.png,
					//but i've changed it to something more optimized with the implementation of RGBPalette:

					// note colors
					rgbShader.r = 0xFF101010;
					rgbShader.g = 0xFFFF0000;
					rgbShader.b = 0xFF990022;

					// splash data and colors
					noteSplashData.r = 0xFFFF0000;
					noteSplashData.g = 0xFF101010;
					noteSplashData.texture = 'noteSplashes/noteSplashes-electric';

					// gameplay data
					lowPriority = true;
					missHealth = isSustainNote ? 0.25 : 0.1;
					hitCausesMiss = true;
					hitsound = 'cancelMenu';
					hitsoundChartEditor = false;
				case 'Alt Animation':
					animSuffix = '-alt';
				case 'No Animation':
					noAnimation = true;
					noMissAnimation = true;
				case 'GF Sing':
					gfNote = true;
			}
			if (value != null && value.length > 1) NoteTypesConfig.applyNoteTypeData(this, value);
			if (hitsound != 'hitsound' && ClientPrefs.data.hitsoundVolume > 0) Paths.sound(hitsound); //precache new sound for being idiot-proof
			noteType = value;
		}
		return value;
	}

	public function new(strumTime:Float, noteData:Int, ?prevNote:Note, ?sustainNote:Bool = false, ?inEditor:Bool = false, ?createdFrom:Dynamic = null)
	{
		super();

		animation = new PsychAnimationController(this);
		antialiasing = ClientPrefs.data.antialiasing;

		initNote(strumTime, noteData, prevNote, sustainNote, inEditor, createdFrom);
	}

	// ===== C1: 音符对象池 =====
	// 旧实现每个音符 new Note(内含 PsychAnimationController + RGBShaderReference + 多次变换重置),
	// 命中/漏接后又 destroy(); 一首歌上千次 new/destroy → hxcpp 堆分配与 GC 停顿(全局停顿会连音频线程一起冻)。
	// 现在命中改为回收复用, 只重置状态并把引用指回共享调色板。
	public static var pool:Array<Note> = [];
	static inline var POOL_MAX:Int = 2048;	// 峰值同屏音符量级(密集谱面), 超出则真实销毁
	var inPool:Bool = false;	// 防双回收: 同一对象被 push 两次会让两个音符共用同一实例
	public static var createdCount:Int = 0;	// 诊断: 真正 new 出来的音符数
	public static var reusedCount:Int = 0;	// 诊断: 从池里复用的次数
	// 计数是开机累计值; 每首歌开局归零, [池] 日志才能反映本歌是否真的复用
	public static function resetCounters():Void
	{
		createdCount = 0;
		reusedCount = 0;
		// 每首歌重建图集帧序列缓存, 防止换歌/换 mod 皮肤后复用旧图集的帧号
		if (noteAnimFrames != null) noteAnimFrames.clear();
	}

	public static function obtain(strumTime:Float, noteData:Int, ?prevNote:Note, ?sustainNote:Bool = false, ?inEditor:Bool = false, ?createdFrom:Dynamic = null):Note
	{
		#if cpp
		var __h0:Float = backend.PerfProbe.enabled ? backend.PerfProbe.heapMB() : 0;	// C: 分配归因
		#end
		var n:Note = null;
		if (pool.length > 0) n = pool.pop();
		if (n == null)
		{
			createdCount++;
			n = new Note(strumTime, noteData, prevNote, sustainNote, inEditor, createdFrom);
		}
		else
		{
			reusedCount++;
			n.initNote(strumTime, noteData, prevNote, sustainNote, inEditor, createdFrom);
		}
		#if cpp
		if (__h0 > 0) backend.PerfProbe.addAlloc('音符', __h0);
		#end
		return n;
	}

	// 回收: 替代 gameplay 里的 destroy()
	public function recycle():Void
	{
		if (inPool) return;
		inPool = true;

		memberIndex = -1;
		activeIdx = -1;
		culled = false;
		noteDensity = 1;
		kill();
		active = false;
		visible = false;
		// 尽早断引用: 否则池中对象会把整条 sustain 链/谱面对象钉在内存里
		if (tail.length > 0) tail.resize(0);
		prevNote = null;
		nextNote = null;
		parent = null;
		extraData.clear();

		if (pool.length >= POOL_MAX)
		{
			destroy();
			return;
		}
		pool.push(this);
	}

	// 状态复位(对象池复用时清掉上一次生命周期的残留)
	function resetForReuse():Void
	{
		// --- FlxSprite 基础 ---
		revive();
		inPool = false;
		active = true;
		visible = true;
		memberIndex = -1;
		activeIdx = -1;
		culled = false;
		noteDensity = 1;
		alpha = 1;
		color = 0xFFFFFFFF;
		blend = null;
		// 注意顺序: multSpeed 的 setter 会经 resizeByRatio 改 scale.y, 必须先于 scale 复位
		multSpeed = 1;
		scale.set(1, 1);
		angle = 0;
		flipX = false;
		flipY = false;
		offset.set(0, 0);
		antialiasing = ClientPrefs.data.antialiasing;

		// --- 判定/生命周期 ---
		canBeHit = false;
		originalMustPress = false;
		tooLate = false;
		wasGoodHit = false;
		missed = false;
		ignoreNote = false;
		hitByOpponent = false;
		noteWasHit = false;
		spawned = false;
		blockHit = false;
		parent = null;
		nextNote = null;
		sustainLength = 0;
		earlyHitMult = 1;
		lateHitMult = 1;
		lowPriority = false;

		// --- 表现/音效 ---
		animSuffix = '';
		gfNote = false;
		noAnimation = false;
		noMissAnimation = false;
		hitCausesMiss = false;
		hitHealth = 0.023;
		missHealth = 0.0475;
		rating = 'unknown';
		ratingMod = 0;
		ratingDisabled = false;
		hitsound = 'hitsound';
		hitsoundDisabled = false;
		hitsoundChartEditor = true;
		offsetX = 0;
		offsetY = 0;
		offsetAngle = 0;
		multAlpha = 1;
		copyX = true;
		copyY = true;
		copyAngle = true;
		copyAlpha = true;
		correctionOffset = 0;
		originalHeight = 6;
		distance = 2000;
		_lastNoteOffX = 0;
		extraData.clear();

		// --- 溅射配置(就地复位, 不重新分配结构体) ---
		noteSplashData.disabled = false;
		noteSplashData.texture = null;
		noteSplashData.antialiasing = !PlayState.isPixelStage;
		noteSplashData.useGlobalShader = false;
		noteSplashData.useRGBShader = (PlayState.SONG != null) ? !(PlayState.SONG.disableNoteRGB == true) : true;
		noteSplashData.r = -1;
		noteSplashData.g = -1;
		noteSplashData.b = -1;
		noteSplashData.a = ClientPrefs.data.splashAlpha;

		// 类型复位: 必须让它与后续 makeChartNote 的赋值不同, 否则 setter 的 noteType != value 会跳过,
		// 导致 '-alt' 等派生字段不生效。三点约束:
		//   1) 首次构造时 rgbShader 还是 null(此时 noteData 也是默认 0), 走 setter 会在 defaultRGB() 里空引用 → 只在复用(已存在)时清
		//   2) 已经是 '' 时不再赋值, 否则白白触发 set_noteType 里的 defaultRGB()(每次 3 个小数组)
		//   3) 派生字段(ignoreNote/lowPriority/animSuffix/hitsound...)已在上面逐项复位, 所以空类型跳过 setter 是安全的
		if (rgbShader != null && noteType != null && noteType != '') noteType = '';
	}

	// 构造与复用共用: 顺序敏感 —— 先复位 → 再按 skin 重建帧/动画 → 最后定位
	function initNote(strumTime:Float, noteData:Int, ?prevNote:Note, ?sustainNote:Bool = false, ?inEditor:Bool = false, ?createdFrom:Dynamic = null):Void
	{
		resetForReuse();

		if(createdFrom == null) createdFrom = PlayState.instance;

		if (prevNote == null)
			prevNote = this;

		this.prevNote = prevNote;
		isSustainNote = sustainNote;
		this.inEditor = inEditor;
		this.moves = false;

		// 绝对赋值(对象池复用时 x/y 带着上一次的值)
		x = (ClientPrefs.data.middleScroll ? PlayState.STRUM_X_MIDDLESCROLL : PlayState.STRUM_X) + 50;
		// MAKE SURE ITS DEFINITELY OFF SCREEN?
		y = -2000;
		this.strumTime = strumTime;
		if(!inEditor) this.strumTime += ClientPrefs.data.noteOffset;

		this.noteData = noteData;

		if(noteData > -1) {
			// 池复用时 texture 已经是 '', 赋值不会触发 set_texture → 显式重建;
			// 首次构造/换皮肤时交给 setter 重建(它只在 texture != value 时触发)
			if (texture == '') reloadNote('');
			else texture = '';
			if (rgbShader == null)
				rgbShader = new RGBShaderReference(this, initializeGlobalRGBShader(noteData));
			else
				rgbShader.reload(initializeGlobalRGBShader(noteData));	// 指回共享调色板, 丢弃上一次的私有副本
			rgbShader.enabled = !(PlayState.SONG != null && PlayState.SONG.disableNoteRGB);

			x += swagWidth * (noteData);
			if(!isSustainNote && noteData < colArray.length) { //Doing this 'if' check to fix the warnings on Senpai songs
				var animToPlay:String = '';
				animToPlay = colArray[noteData % colArray.length];
				animation.play(animToPlay + 'Scroll', true);
			}
		}

		// trace(prevNote);

		if(prevNote != null)
			prevNote.nextNote = this;

		if (isSustainNote && prevNote != null)
		{
			alpha = 0.6;
			multAlpha = 0.6;
			hitsoundDisabled = true;
			if(ClientPrefs.data.downScroll) flipY = true;

			offsetX += width / 2;
			copyAngle = false;

			animation.play(colArray[noteData % colArray.length] + 'holdend', true);

			updateHitbox();

			offsetX -= width / 2;

			if (PlayState.isPixelStage)
				offsetX += 30;

			if (prevNote.isSustainNote)
			{
				prevNote.animation.play(colArray[prevNote.noteData % colArray.length] + 'hold');

				prevNote.scale.y *= Conductor.stepCrochet / 100 * 1.05;
				if(createdFrom != null && createdFrom.songSpeed != null) prevNote.scale.y *= createdFrom.songSpeed;

				if(PlayState.isPixelStage) {
					prevNote.scale.y *= 1.19;
					prevNote.scale.y *= (6 / height); //Auto adjust note size
				}
				prevNote.updateHitbox();
				// prevNote.setGraphicSize();
			}

			if(PlayState.isPixelStage)
			{
				scale.y *= PlayState.daPixelZoom;
				updateHitbox();
			}
			earlyHitMult = 0;
		}
		else if(!isSustainNote)
		{
			centerOffsets();
			centerOrigin();
		}
		x += offsetX;

		// 上一世若是被裁剪的 sustain, 不清会整根不可见(必须放在帧/动画重建之后,
		// 否则 Note.set_clipRect 会用旧帧表的 frameIndex 取帧)
		if (clipRect != null) clipRect = null;
	}

	public static function initializeGlobalRGBShader(noteData:Int)
	{
		var idx:Int = (noteData >= 0 && noteData < 64) ? noteData : (Std.int(Math.abs(noteData)) % 4);
		while (globalRgbShaders.length <= idx) globalRgbShaders.push(null);
		if(globalRgbShaders[idx] == null)
		{
			var newRGB:RGBPalette = new RGBPalette();
			globalRgbShaders[idx] = newRGB;
			var arr:Array<FlxColor> = (!PlayState.isPixelStage) ? ClientPrefs.data.arrowRGB[idx % ClientPrefs.data.arrowRGB.length] : ClientPrefs.data.arrowRGBPixel[idx % ClientPrefs.data.arrowRGBPixel.length];
			if (arr != null && arr.length >= 3)
			{
				newRGB.r = arr[0];
				newRGB.g = arr[1];
				newRGB.b = arr[2];
			}
		}
		return globalRgbShaders[idx];
	}

	// 皮肤路径自动纠错: 谱面常把 arrowSkin 写成 "NOTE_assets"(漏了 noteSkins/ 前缀),
	// 原逻辑找不到图直接返回 null 导致箭头变黑块。这里自动补 noteSkins/ 前缀, 再不行回退默认皮肤。
	// 皮肤解析缓存: 密集谱每行物化都会调 resolveNoteSkinKey, 旧实现每次 1~3 次 Paths.fileExists
	// (缓存键拼接 + modFolders 扫盘)。同一首歌内 arrowSkin 不变, 按输入缓存后整歌只剩几次查询。
	static var _skinResolveCache:Map<String, String> = new Map<String, String>();

	public static function resolveNoteSkinKey(rawSkin:String, isPixel:Bool = false):String
	{
		var cacheKey:String = (isPixel ? 'p|' : 'n|') + (rawSkin != null ? rawSkin : '');
		var hit:String = _skinResolveCache.get(cacheKey);
		if (hit != null) return hit;
		var fallback:String = isPixel ? defaultNoteSkin : defaultNoteSkin;
		var key:String = (rawSkin != null) ? StringTools.trim(rawSkin) : '';
		if (key.length == 0) return cacheSkinResolve(cacheKey, fallback);
		var prefix:String = isPixel ? 'pixelUI/' : '';
		if (Paths.fileExists('images/' + prefix + key + '.png', IMAGE)) return cacheSkinResolve(cacheKey, key);
		// 无目录前缀时尝试 noteSkins/ 子目录
		if (key.indexOf('/') < 0)
		{
			var sub:String = 'noteSkins/' + key;
			if (Paths.fileExists('images/' + prefix + sub + '.png', IMAGE)) return cacheSkinResolve(cacheKey, sub);
		}
		// 回退默认皮肤
		if (Paths.fileExists('images/' + prefix + fallback + '.png', IMAGE)) return cacheSkinResolve(cacheKey, fallback);
		return cacheSkinResolve(cacheKey, fallback);
	}

	static function cacheSkinResolve(cacheKey:String, value:String):String
	{
		_skinResolveCache.set(cacheKey, value);
		return value;
	}


	var _lastNoteOffX:Float = 0;
	static var _lastValidChecked:String; //optimization
	// Seiun 图集帧序列缓存: 复用 Note 时不重复扫描整张图集前缀, 只 add 已缓存的帧序号
	static var noteAnimFrames:Map<String, Array<Int>> = new Map<String, Array<Int>>();
	var _animCacheKey:String = '';
	public var originalHeight:Float = 6;
	public var correctionOffset:Float = 0; //dont mess with this
	public function reloadNote(texture:String = '', postfix:String = '') {
		if(texture == null) texture = '';
		if(postfix == null) postfix = '';

		var skin:String = texture + postfix;
		if(texture.length < 1) {
			skin = PlayState.SONG != null ? PlayState.SONG.arrowSkin : null;
			if(skin == null || skin.length < 1)
				skin = defaultNoteSkin + postfix;
		}
		skin = resolveNoteSkinKey(skin, PlayState.isPixelStage);

		var animName:String = null;
		if(animation.curAnim != null) {
			animName = animation.curAnim.name;
		}

		var skinPixel:String = skin;
		var lastScaleY:Float = scale.y;
		var skinPostfix:String = getNoteSkinPostfix();
		var customSkin:String = skin + skinPostfix;
		var path:String = PlayState.isPixelStage ? 'pixelUI/' : '';
		if(customSkin == _lastValidChecked || Paths.fileExists('images/' + path + customSkin + '.png', IMAGE))
		{
			skin = customSkin;
			_lastValidChecked = customSkin;
		}
		else skinPostfix = '';

		if(PlayState.isPixelStage) {
			_animCacheKey = skinPixel + skinPostfix + '::p' + (isSustainNote ? '::s' : '::n');
			if(isSustainNote) {
				var graphic = Paths.image('pixelUI/' + skinPixel + 'ENDS' + skinPostfix);
				loadGraphic(graphic, true, Math.floor(graphic.width / 4), Math.floor(graphic.height / 2));
				originalHeight = graphic.height / 2;
			} else {
				var graphic = Paths.image('pixelUI/' + skinPixel + skinPostfix);
				loadGraphic(graphic, true, Math.floor(graphic.width / 4), Math.floor(graphic.height / 5));
			}
			setGraphicSize(Std.int(width * PlayState.daPixelZoom));
			loadPixelNoteAnims();
			antialiasing = false;

			if(isSustainNote) {
				offsetX += _lastNoteOffX;
				_lastNoteOffX = (width - 7) * (PlayState.daPixelZoom / 2);
				offsetX -= _lastNoteOffX;
			}
		} else {
			var atlas = Paths.getSparrowAtlas(skin);
			var targetKey:String = skin + '::t' + (isSustainNote ? '::s' : '::n');
			_animCacheKey = targetKey;
			if (frames == atlas && frames != null)
			{
				// 同一张图集、同一类型：复用已有动画，只补缺少的动画。
				// 关键：必须比较 frames 与 atlas，换歌/换皮肤后旧池对象的图集对象可能已重建，
				// 只比缓存 key 会继续用旧帧，继而画成黑块。
				ensureNoteAnims();
				animation.curAnim = null;
				if (frames.numFrames > 0) frame = frames.frames[0];
				resetSizeFromFrame();
				centerOrigin();
				animation.frameIndex = 0;
				setGraphicSize(Std.int(frameWidth * 0.7));
				updateHitbox();
				if (!isSustainNote)
				{
					centerOffsets();
					centerOrigin();
				}
				if (isSustainNote) scale.y = lastScaleY;
				updateHitbox();
				if (animName != null && animation.exists(animName))
					animation.play(animName, true);
				return;
			}
			// 完整重建路径：图集变化或首次使用
			frames = atlas;
			loadNoteAnims();
			if(!isSustainNote)
			{
				centerOffsets();
				centerOrigin();
			}
		}
		if(isSustainNote) {
			scale.y = lastScaleY;
		}
		updateHitbox();

		if(animName != null)
			animation.play(animName, true);
	}

	inline function ensureAnim(name:String, prefix:String, frameRate:Float, doLoop:Bool):Void
	{
		if (!animation.exists(name))
			addCachedAnimByPrefix(name, prefix, frameRate, doLoop);
	}

	function ensureNoteAnims():Void
	{
		if (isSustainNote)
		{
			ensureAnim('purpleholdend', 'pruple end hold', 24, true);
			if (noteData >= 0 && noteData < colArray.length)
			{
				var col:String = colArray[noteData];
				ensureAnim(col + 'holdend', col + ' hold end', 24, true);
				ensureAnim(col + 'hold', col + ' hold piece', 24, true);
			}
		}
		else if (noteData >= 0 && noteData < colArray.length)
			ensureAnim(colArray[noteData] + 'Scroll', colArray[noteData] + '0', 30, true);
	}

	public static function getNoteSkinPostfix()
	{
		var skin:String = '';
		if(ClientPrefs.data.noteSkin != ClientPrefs.defaultData.noteSkin)
			skin = '-' + ClientPrefs.data.noteSkin.trim().toLowerCase().replace(' ', '_');
		return skin;
	}

	function loadNoteAnims() {
		if (isSustainNote)
		{
			addCachedAnimByPrefix('purpleholdend', 'pruple end hold', 24, true); // this fixes some retarded typo from the original note .FLA
			addCachedAnimByPrefix(colArray[noteData] + 'holdend', colArray[noteData] + ' hold end', 24, true);
			addCachedAnimByPrefix(colArray[noteData] + 'hold', colArray[noteData] + ' hold piece', 24, true);
		}
		else addCachedAnimByPrefix(colArray[noteData] + 'Scroll', colArray[noteData] + '0', 30, true);

		setGraphicSize(Std.int(width * 0.7));
		updateHitbox();
	}

	function loadPixelNoteAnims() {
		if(isSustainNote)
		{
			addCachedPixelAnim(colArray[noteData] + 'holdend', [noteData + 4], 24, true);
			addCachedPixelAnim(colArray[noteData] + 'hold', [noteData], 24, true);
		} else addCachedPixelAnim(colArray[noteData] + 'Scroll', [noteData + 4], 24, true);
	}

	inline function addCachedAnimByPrefix(name:String, prefix:String, frameRate:Float = 24, doLoop:Bool = true):Void
	{
		var key:String = (_animCacheKey != null ? _animCacheKey : '') + '::' + name;
		var cached:Array<Int> = noteAnimFrames.get(key);
		if (cached == null)
		{
			animation.addByPrefix(name, prefix, frameRate, doLoop);
			var anim = animation.getByName(name);
			if (anim != null)
			{
				cached = anim.frames.copy();
				noteAnimFrames.set(key, cached);
			}
			return;
		}
		animation.add(name, cached, frameRate, doLoop);
	}

	inline function addCachedPixelAnim(name:String, pixelFrames:Array<Int>, frameRate:Float = 24, doLoop:Bool = true):Void
	{
		var key:String = (_animCacheKey != null ? _animCacheKey : '') + '::pix::' + name;
		var cached:Array<Int> = noteAnimFrames.get(key);
		if (cached == null)
		{
			cached = pixelFrames.copy();
			noteAnimFrames.set(key, cached);
		}
		animation.add(name, cached, frameRate, doLoop);
	}

	override function update(elapsed:Float)
	{
		// 单帧音符不需要每帧跑 FlxSprite 动画更新; 多帧皮肤仍保留动画。
		if (animation.curAnim != null && animation.curAnim.numFrames > 1)
			super.update(elapsed);

		if (mustPress)
		{
			canBeHit = (strumTime > Conductor.songPosition - (Conductor.safeZoneOffset * lateHitMult) &&
						strumTime < Conductor.songPosition + (Conductor.safeZoneOffset * earlyHitMult));

			if (strumTime < Conductor.songPosition - Conductor.safeZoneOffset && !wasGoodHit)
				tooLate = true;
		}
		else
		{
			canBeHit = false;

			if (strumTime < Conductor.songPosition + (Conductor.safeZoneOffset * earlyHitMult))
			{
				if((isSustainNote && prevNote != null && prevNote.wasGoodHit) || strumTime <= Conductor.songPosition)
					wasGoodHit = true;
			}
		}

		// L2: tooLate 压暗只发生一次 —— 旧写法每帧对每个 miss 长条重写 alpha setter(FlxSprite setter 带脏检查/重算)
		if (tooLate && !inEditor && alpha != 0.3 && alpha > 0.3)
			alpha = 0.3;
	}

	override public function destroy()
	{
		super.destroy();
		_lastValidChecked = '';
	}

	/** 换歌/谱面 arrowSkin 变化时调用: 清掉皮肤解析缓存(路径存在性可能随 mod 变化)。 */
	public static function clearSkinResolveCache():Void
	{
		_skinResolveCache.clear();
	}

	public function followStrumNote(myStrum:StrumNote, fakeCrochet:Float, songSpeed:Float = 1, ?cosDir:Null<Float>, ?sinDir:Null<Float>)
	{
		var strumX:Float = myStrum.x;
		var strumY:Float = myStrum.y;
		var strumAngle:Float = myStrum.angle;
		var strumAlpha:Float = myStrum.alpha;
		var strumDirection:Float = myStrum.direction;

		distance = (0.45 * (Conductor.songPosition - strumTime) * songSpeed * multSpeed);
		if (!myStrum.downScroll) distance *= -1;

		var dirCos:Float;
		var dirSin:Float;
		if (cosDir != null && sinDir != null)
		{
			dirCos = cosDir;
			dirSin = sinDir;
		}
		else
		{
			var angleDir:Float = strumDirection * Math.PI / 180;
			dirCos = (cosDir != null) ? cosDir : Math.cos(angleDir);
			dirSin = (sinDir != null) ? sinDir : Math.sin(angleDir);
		}
		if (copyAngle)
			angle = strumDirection - 90 + strumAngle + offsetAngle;

		if(copyAlpha)
			alpha = strumAlpha * multAlpha;

		if(copyX)
			x = strumX + offsetX + dirCos * distance;

		if(copyY)
		{
			y = strumY + offsetY + correctionOffset + dirSin * distance;
			if(myStrum.downScroll && isSustainNote)
			{
				if(PlayState.isPixelStage)
				{
					y -= PlayState.daPixelZoom * 9.5;
				}
				y -= (frameHeight * scale.y) - (Note.swagWidth / 2);
			}
		}
	}

	// ===== Seiun 快速绘制: 普通 tap 直接按矩阵入当前 QuadBatch =====
	// 原 FlxSprite.draw 会逐相机做 isOnScreen(构造矩形/变换)、走 drawComplex 的
	// prepareMatrix/translate/scale/rotate 全流程。这里把"无旋转、等比缩放、
	// 单相机、无裁剪/翻转"的常见音符直接算最终矩阵, 跳过中间的查表与对象方法。
	static var _fastDrawMatrix:FlxMatrix = new FlxMatrix();

	override function draw():Void
	{
		if (!alive || !exists || !visible) return;
		if (FlxG.renderTile && !pixelPerfectPosition && cameras != null && cameras.length == 1
			&& !isPixelPerfectRender(cameras[0])
			&& alpha > 0 && angle == 0 && scale.x == scale.y && scale.x != 0
			&& !isSustainNote && sustainLength <= 0 && clipRect == null
			&& !flipX && !flipY && blend == null)
		{
			@:privateAccess
			{
				checkEmptyFrame();
				if (alpha > 0 && _frame != null && _frame.type != FlxFrameType.EMPTY && _frame.parent != null && _frame.parent.bitmap != null
					&& frames != null
					&& _frame.angle == FlxFrameAngle.ANGLE_0 && !_frame.flipX && !_frame.flipY
					&& (animation.curAnim == null || (!animation.curAnim.flipX && !animation.curAnim.flipY)))
				{
					if (dirty)
						calcFrame(useFramePixels);

					final cam:FlxCamera = cameras[0];
					if (cam.visible && cam.exists)
					{
						final s:Float = scale.x;
						final sx:Float = x - cam.scroll.x * scrollFactor.x - offset.x;
						final sy:Float = y - cam.scroll.y * scrollFactor.y - offset.y;
						// 与 drawComplex(angle=0 无翻转) 的矩阵结果一致
						final dx:Float = sx + origin.x * (1 - s);
						final dy:Float = sy + origin.y * (1 - s);
						if (dx + width > cam.viewOffsetX && dx < cam.viewOffsetWidth
							&& dy + height > cam.viewOffsetY && dy < cam.viewOffsetHeight)
						{
							_fastDrawMatrix.identity();
							_fastDrawMatrix.scale(s, s);
							_fastDrawMatrix.translate(dx + _frame.offset.x * s, dy + _frame.offset.y * s);

							final ct:ColorTransform = colorTransform;
							final isColored:Bool = (ct != null && ct.hasRGBMultipliers());
							final hasOffsets:Bool = (ct != null && ct.hasRGBAOffsets());
							// Yuki 的箭头始终挂 lane 共享 RGB 着色器, 这里把 shader 一并传入批次;
							// NoteGroup 按轨分组后同一轨道的 shader 相同, 仍可连续合批。
							final item = cam.startQuadBatch(_frame.parent, isColored, hasOffsets, blend, antialiasing, shader);
							if (item != null) item.addQuad(_frame, _fastDrawMatrix, ct);
						}
					}
					return;
				}
			}
		}
		super.draw();
	}

	public function clipToStrumNote(myStrum:StrumNote)
	{
		if (myStrum == null) return;
		var center:Float = myStrum.y + offsetY + Note.swagWidth / 2;
		var prevHit:Bool = (prevNote != null && prevNote.wasGoodHit);
		if(isSustainNote && (mustPress || !ignoreNote) &&
			(!mustPress || (wasGoodHit || (prevHit && !canBeHit))))
		{
			if (scale.y == 0 || scale.x == 0 || !Math.isFinite(scale.y) || !Math.isFinite(scale.x)) return;
			var swagRect:FlxRect = clipRect;
			if(swagRect == null) swagRect = new FlxRect(0, 0, frameWidth, frameHeight);

			if (myStrum.downScroll)
			{
				if(y - offset.y * scale.y + height >= center)
				{
					swagRect.width = frameWidth;
					swagRect.height = (center - y) / scale.y;
					swagRect.y = frameHeight - swagRect.height;
				}
			}
			else if (y + offset.y * scale.y <= center)
			{
				swagRect.y = (center - y) / scale.y;
				swagRect.width = width / scale.x;
				swagRect.height = (height / scale.y) - swagRect.y;
			}
			// 防异常裁剪尺寸导致 GPU 渲染崩溃
			if (!Math.isFinite(swagRect.x) || !Math.isFinite(swagRect.y) || !Math.isFinite(swagRect.width) || !Math.isFinite(swagRect.height)) return;
			if (swagRect.width < 0 || swagRect.height < 0) return;
			clipRect = swagRect;
		}
	}

	@:noCompletion
	override function set_clipRect(rect:FlxRect):FlxRect
	{
		clipRect = rect;

		if (frames != null && frames.frames != null)
		{
			var fi:Int = animation.frameIndex;
			if (fi >= 0 && fi < frames.frames.length && frames.frames[fi] != null)
				frame = frames.frames[fi];
		}

		return rect;
	}
}
