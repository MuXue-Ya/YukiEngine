package states;

import lime.app.Promise;
import lime.app.Future;

import flixel.FlxState;
import flixel.math.FlxRect;
import flixel.addons.transition.FlxTransitionableState;

import openfl.utils.Assets;
import lime.utils.Assets as LimeAssets;
import lime.utils.AssetLibrary;
import lime.utils.AssetManifest;

import backend.StageData;
import ui.md3.MD3Theme;
import ui.md3.MD3Rounded;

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
	var titleText:FlxText;
	var detailText:FlxText;
	var versionText:FlxText;
	var loadBar:FlxSprite;
	var loadTrack:FlxSprite;
	var loadBarWidth:Float = 0;
	var loadBarRect:FlxRect;
	override function create()
	{
		background = new FlxSprite().makeGraphic(FlxG.width, FlxG.height, MD3Theme.surface);
		add(background);
		titleText = new FlxText(0, FlxG.height * 0.43, FlxG.width, '正在载入', 28);
		titleText.setFormat(Paths.font('zhongwen.ttf'), 28, MD3Theme.onSurface, CENTER);
		add(titleText);

		var ears:FlxSprite = new FlxSprite((FlxG.width - 64) / 2, titleText.y - 38);
		ears.pixels = MD3Rounded.createCatEars(64, 28);
		ears.color = MD3Theme.primary;
		add(ears);

		detailText = new FlxText(24, FlxG.height * 0.49, FlxG.width - 48, loadingDetail(), 15);
		detailText.setFormat(Paths.font('zhongwen.ttf'), 15, MD3Theme.onSurfaceVariant, CENTER);
		add(detailText);

		versionText = new FlxText(24, FlxG.height * 0.62, FlxG.width - 48, backend.YukiVersion.DISPLAY, 12);
		versionText.setFormat(Paths.font('zhongwen.ttf'), 12, MD3Theme.onSurfaceVariant, CENTER);
		add(versionText);
		loadBarWidth = Math.max(1, Math.min(620, FlxG.width - 96));
		var barX:Float = (FlxG.width - loadBarWidth) / 2;
		var barY:Float = FlxG.height * 0.56;
		loadTrack = new FlxSprite(barX, barY);
		loadTrack.pixels = MD3Rounded.createBitmap(loadBarWidth, 12, 6);
		loadTrack.color = MD3Theme.primaryContainer;
		add(loadTrack);

		loadBar = new FlxSprite(barX, barY);
		loadBar.pixels = MD3Rounded.createBitmap(loadBarWidth, 12, 6);
		loadBar.color = MD3Theme.primary;
		loadBarRect = FlxRect.get(0, 0, 0, 12);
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
				FlxG.camera.fade(FlxColor.WHITE, fadeTime, true);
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
			Assets.loadSound(path).onComplete(function (_) { callback(); }).onError(function (error)
			{
				trace('[LoadingState] sound load failed, continuing with fallback: ' + path + ' :: ' + error);
				callback();
			});
		}
	}
	
	function checkLibrary(library:String)
	{
		if (Assets.getLibrary(library) != null) return;
		@:privateAccess
		if (!LimeAssets.libraryPaths.exists(library))
		{
			trace('[LoadingState] library is not registered, falling back to shared assets: ' + library);
			return;
		}

		var callback = callbacks.add("library:" + library);
		Assets.loadLibrary(library).onComplete(function (_) { callback(); }).onError(function (error)
		{
			trace('[LoadingState] library load failed, falling back to shared assets: ' + library + ' :: ' + error);
			callback();
		});
	}
	
	override function update(elapsed:Float)
	{
		super.update(elapsed);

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

		// LoadingState is the only loading UI; do not show CustomFadeTransition on either side of this switch.
		FlxTransitionableState.skipNextTransIn = true;
		FlxTransitionableState.skipNextTransOut = true;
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
		var nextState:FlxState = getNextState(target, stopMusic);
		if (Std.isOfType(nextState, LoadingState))
			FlxTransitionableState.skipNextTransIn = true;
		MusicBeatState.switchState(nextState);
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
		if (directory != null && directory.length > 0 && directory != 'shared' && isLibraryRegistered('week_assets'))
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

	static function isLibraryRegistered(library:String):Bool
	{
		@:privateAccess
		return LimeAssets.libraryPaths.exists(library);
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
