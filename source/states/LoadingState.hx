package states;

import lime.app.Promise;
import lime.app.Future;

import flixel.FlxState;
import flixel.math.FlxRect;

import openfl.utils.Assets;
import lime.utils.Assets as LimeAssets;
import lime.utils.AssetLibrary;
import lime.utils.AssetManifest;

import backend.StageData;
import ui.md3.MD3Theme;
import ui.md3.MD3Rounded;
import ui.md3.FrostPanel;

import haxe.io.Path;

class LoadingState extends MusicBeatState
{
	inline static var MIN_TIME = 1.0;

	// Browsers will load create(), you can make your song load a custom directory there
	// If you're compiling to desktop (or something that doesn't use NO_PRELOAD_ALL), search for getNextState instead
	// I'd recommend doing it on both actually lol
	
	// TO DO: Make this easier
	
	var target:FlxState;
	var stopMusic = false;
	var directory:String;
	var callbacks:MultiCallback;
	var targetShit:Float = 0;

	function new(target:FlxState, stopMusic:Bool, directory:String)
	{
		super();
		this.target = target;
		this.stopMusic = stopMusic;
		this.directory = directory;
	}

	var background:FlxSprite;
	var logo:FlxSprite;
	var panel:FlxSprite;
	var titleText:FlxText;
	var detailText:FlxText;
	var versionText:FlxText;
	var waveform:Array<FlxSprite> = [];
	var loadBar:FlxSprite;
	var loadTrack:FlxSprite;
	var loadBarWidth:Float = 0;
	var loadBarRect:FlxRect;
	var loadingTime:Float = 0;
	override function create()
	{
		background = new FlxSprite().makeGraphic(FlxG.width, FlxG.height, 0xFF171321);
		add(background);

		var upperGlow:FlxSprite = new FlxSprite(0, 0).makeGraphic(FlxG.width, Std.int(FlxG.height * 0.42), MD3Theme.primary);
		upperGlow.alpha = 0.12;
		add(upperGlow);
		var lowerGlow:FlxSprite = new FlxSprite(0, Std.int(FlxG.height * 0.64)).makeGraphic(FlxG.width, Std.int(FlxG.height * 0.36), MD3Theme.tertiary);
		lowerGlow.alpha = 0.08;
		add(lowerGlow);

		logo = new FlxSprite().loadGraphic(Paths.image('logo'));
		logo.setGraphicSize(Std.int(Math.min(FlxG.width * 0.36, 350)));
		logo.updateHitbox();
		logo.screenCenter(X);
		logo.y = FlxG.height * 0.14;
		logo.antialiasing = ClientPrefs.data.antialiasing;
		add(logo);

		var panelWidth:Float = Math.min(820, FlxG.width - 48);
		var panelHeight:Float = 206;
		var panelX:Float = (FlxG.width - panelWidth) * 0.5;
		var panelY:Float = FlxG.height * 0.59;
		panel = new FlxSprite(panelX, panelY);
		panel.pixels = FrostPanel.skin(panelWidth, panelHeight, 28);
		panel.color = MD3Theme.surfaceContainer;
		panel.alpha = FrostPanel.cardAlpha(0.94);
		add(panel);

		titleText = new FlxText(panelX + 28, panelY + 22, panelWidth - 56, '正在载入', 28);
		titleText.setFormat(Paths.font('zhongwen.ttf'), 28, MD3Theme.onSurface, CENTER);
		add(titleText);

		detailText = new FlxText(panelX + 28, panelY + 60, panelWidth - 56, loadingDetail(), 15);
		detailText.setFormat(Paths.font('zhongwen.ttf'), 15, MD3Theme.onSurfaceVariant, CENTER);
		add(detailText);

		versionText = new FlxText(panelX + 28, panelY + panelHeight - 30, panelWidth - 56, backend.YukiVersion.DISPLAY, 12);
		versionText.setFormat(Paths.font('zhongwen.ttf'), 12, MD3Theme.onSurfaceVariant, CENTER);
		versionText.alpha = 0.72;
		add(versionText);

		var waveWidth:Float = Math.min(panelWidth - 88, 620);
		var waveGap:Float = 8;
		var waveBarWidth:Float = 8;
		var waveCount:Int = Std.int(Math.floor((waveWidth + waveGap) / (waveBarWidth + waveGap)));
		var waveTotalWidth:Float = waveCount * waveBarWidth + (waveCount - 1) * waveGap;
		var waveX:Float = (FlxG.width - waveTotalWidth) * 0.5;
		var waveY:Float = panelY + 98;
		for (i in 0...waveCount)
		{
			var wave:FlxSprite = new FlxSprite(waveX + i * (waveBarWidth + waveGap), waveY);
			wave.pixels = MD3Rounded.createBitmap(waveBarWidth, 22, 4);
			wave.color = (i % 3 == 0) ? MD3Theme.tertiary : MD3Theme.primary;
			wave.origin.set(waveBarWidth * 0.5, 11);
			wave.scale.y = 0.3;
			add(wave);
			waveform.push(wave);
		}

		loadBarWidth = Math.min(waveTotalWidth, panelWidth - 88);
		var barX:Float = (FlxG.width - loadBarWidth) / 2;
		var barY:Float = panelY + 131;
		loadTrack = new FlxSprite(barX, barY);
		loadTrack.pixels = FrostPanel.skin(loadBarWidth, 14, 7);
		loadTrack.color = MD3Theme.primaryContainer;
		add(loadTrack);

		loadBar = new FlxSprite(barX, barY);
		loadBar.pixels = MD3Rounded.createBitmap(loadBarWidth, 14, 7);
		loadBar.color = MD3Theme.primary;
		loadBarRect = FlxRect.get(0, 0, 0, 14);
		loadBar.clipRect = loadBarRect;
		add(loadBar);
		
		initSongsManifest().onComplete
		(
			function (lib)
			{
				callbacks = new MultiCallback(onLoad);
				var introComplete = callbacks.add("introComplete");
				if (PlayState.SONG != null) {
					checkLoadSong(getSongPath());
					if (PlayState.SONG.needsVoices)
						checkLoadSong(getVocalPath());
				}
				if(directory != null && directory.length > 0 && directory != 'shared') {
					checkLibrary('week_assets');
				}

				var fadeTime = 0.5;
				FlxG.camera.fade(FlxColor.fromInt(0xFF171321), fadeTime, true);
				new FlxTimer().start(fadeTime + MIN_TIME, function(_) introComplete());
			}
		);
	}
	
	function checkLoadSong(path:String)
	{
		if (!Assets.cache.hasSound(path))
		{
			var library = Assets.getLibrary("songs");
			final symbolPath = path.split(":").pop();
			// @:privateAccess
			// library.types.set(symbolPath, SOUND);
			// @:privateAccess
			// library.pathGroups.set(symbolPath, [library.__cacheBreak(symbolPath)]);
			var callback = callbacks.add("song:" + path);
			Assets.loadSound(path).onComplete(function (_) { callback(); });
		}
	}
	
	function checkLibrary(library:String) {
		trace(Assets.hasLibrary(library));
		if (Assets.getLibrary(library) == null)
		{
			@:privateAccess
			if (!LimeAssets.libraryPaths.exists(library))
				throw new haxe.Exception("Missing library: " + library);

			var callback = callbacks.add("library:" + library);
			Assets.loadLibrary(library).onComplete(function (_) { callback(); });
		}
	}
	
	override function update(elapsed:Float)
	{
		super.update(elapsed);
		loadingTime += elapsed;
		for (i in 0...waveform.length)
			waveform[i].scale.y = 0.3 + 0.7 * (0.5 + 0.5 * Math.sin(loadingTime * 3.2 - i * 0.34));

		if(callbacks != null) {
			targetShit = FlxMath.remapToRange(callbacks.numRemaining / callbacks.length, 1, 0, 0, 1);
			var currentProgress:Float = loadBarRect.width / loadBarWidth;
			currentProgress += (1 - Math.exp(-elapsed * 6)) * (targetShit - currentProgress);
			loadBarRect.width = loadBarWidth * currentProgress;
			loadBar.clipRect = loadBarRect;
			if (detailText != null) detailText.text = loadingDetail();
		}
	}

	function loadingDetail():String
	{
		if (callbacks == null) return '正在准备资源清单';
		if (PlayState.SONG != null) return '正在准备 ' + PlayState.SONG.song;
		return '正在整理引擎资源';
	}
	
	function onLoad()
	{
		if (stopMusic && FlxG.sound.music != null)
			FlxG.sound.music.stop();
		
		MusicBeatState.switchState(target);
	}
	
	static function getSongPath()
	{
		return Paths.inst(PlayState.SONG.song);
	}
	
	static function getVocalPath()
	{
		return Paths.voices(PlayState.SONG.song);
	}
	
	inline static public function loadAndSwitchState(target:FlxState, stopMusic = false)
	{
		MusicBeatState.switchState(getNextState(target, stopMusic));
	}
	
	static function getNextState(target:FlxState, stopMusic = false):FlxState
	{
		var directory:String = 'shared';
		var weekDir:String = StageData.forceNextDirectory;
		StageData.forceNextDirectory = null;

		if(weekDir != null && weekDir.length > 0 && weekDir != '') directory = weekDir;

		Paths.setCurrentLevel(directory);
		trace('Setting asset folder to ' + directory);

		var needsLoading:Bool = false;
		if (PlayState.SONG != null)
			needsLoading = !isSoundLoaded(getSongPath()) || (PlayState.SONG.needsVoices && !isSoundLoaded(getVocalPath()));
		if (directory != null && directory.length > 0 && directory != 'shared')
			needsLoading = needsLoading || !isLibraryLoaded('week_assets');

		if (needsLoading)
			return new LoadingState(target, stopMusic, directory);
		if (stopMusic && FlxG.sound.music != null)
			FlxG.sound.music.stop();
		
		return target;
	}
	
	static function isSoundLoaded(path:String):Bool
	{
		trace(path);
		return Assets.cache.hasSound(path);
	}
	
	static function isLibraryLoaded(library:String):Bool
	{
		return Assets.getLibrary(library) != null;
	}
	
	override function destroy()
	{
		super.destroy();
		
		callbacks = null;
	}
	
	static function initSongsManifest()
	{
		var id = "songs";
		var promise = new Promise<AssetLibrary>();

		var library = LimeAssets.getLibrary(id);

		if (library != null)
		{
			return Future.withValue(library);
		}

		var path = id;
		var rootPath = null;

		@:privateAccess
		var libraryPaths = LimeAssets.libraryPaths;
		if (libraryPaths.exists(id))
		{
			path = libraryPaths[id];
			rootPath = Path.directory(path);
		}
		else
		{
			if (StringTools.endsWith(path, ".bundle"))
			{
				rootPath = path;
				path += "/library.json";
			}
			else
			{
				rootPath = Path.directory(path);
			}
			@:privateAccess
			path = LimeAssets.__cacheBreak(path);
		}

		AssetManifest.loadFromFile(path, rootPath).onComplete(function(manifest)
		{
			if (manifest == null)
			{
				promise.error("Cannot parse asset manifest for library \"" + id + "\"");
				return;
			}

			var library = AssetLibrary.fromManifest(manifest);

			if (library == null)
			{
				promise.error("Cannot open library \"" + id + "\"");
			}
			else
			{
				@:privateAccess
				LimeAssets.libraries.set(id, library);
				library.onChange.add(LimeAssets.onChange.dispatch);
				promise.completeWith(Future.withValue(library));
			}
		}).onError(function(_)
		{
			promise.error("There is no asset library with an ID of \"" + id + "\"");
		});

		return promise.future;
	}
}

class MultiCallback
{
	public var callback:Void->Void;
	public var logId:String = null;
	public var length(default, null) = 0;
	public var numRemaining(default, null) = 0;
	
	var unfired = new Map<String, Void->Void>();
	var fired = new Array<String>();
	
	public function new (callback:Void->Void, logId:String = null)
	{
		this.callback = callback;
		this.logId = logId;
	}
	
	public function add(id = "untitled")
	{
		id = '$length:$id';
		length++;
		numRemaining++;
		var func:Void->Void = null;
		func = function ()
		{
			if (unfired.exists(id))
			{
				unfired.remove(id);
				fired.push(id);
				numRemaining--;
				
				if (logId != null)
					log('fired $id, $numRemaining remaining');
				
				if (numRemaining == 0)
				{
					if (logId != null)
						log('all callbacks fired');
					callback();
				}
			}
			else
				log('already fired $id');
		}
		unfired[id] = func;
		return func;
	}
	
	inline function log(msg):Void
	{
		if (logId != null)
			trace('$logId: $msg');
	}
	
	public function getFired() return fired.copy();
	public function getUnfired() return [for (id in unfired.keys()) id];
}
