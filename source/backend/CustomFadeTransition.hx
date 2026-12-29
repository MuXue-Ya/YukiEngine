package backend;


/** 简洁黑场淡入淡出；业务状态在黑场完全覆盖后切换。 */
class CustomFadeTransition extends MusicBeatSubstate
{
	public static var finishCallback:Void->Void;
	public static var isSwitching(default, null):Bool = false;

	var isTransIn:Bool;
	var transCam:FlxCamera;
	var wash:FlxSprite;
	var duration:Float;
	var elapsedTime:Float = 0;
	var completed:Bool = false;
	var coverWidth:Int = 0;
	var coverHeight:Int = 0;

	public function new(duration:Float, isTransIn:Bool)
	{
		super();
		this.duration = Math.max(0, duration);
		this.isTransIn = isTransIn;
		if (!isTransIn) isSwitching = true;
	}

	override function create():Void
	{
		ensureCamera();
		wash = new FlxSprite().makeGraphic(1, 1, 0xFF000000);
		wash.scrollFactor.set();
		add(wash);

		refreshVisuals(0);
		super.create();
	}

	function ensureCamera():Void
	{
		// A scene may reset the camera list while this substate is opening.
		if (transCam == null || transCam.flashSprite == null)
		{
			transCam = new FlxCamera(0, 0, FlxG.width, FlxG.height, 1);
			transCam.bgColor = 0;
			FlxG.cameras.add(transCam, false);
			cameras = [transCam];
		}
		else if (FlxG.cameras.list.indexOf(transCam) < 0)
			FlxG.cameras.add(transCam, false);
	}

	function refreshVisuals(progress:Float):Void
	{
		var eased:Float = progress * progress * (3 - 2 * progress);
		var coverage:Float = isTransIn ? 1 - eased : eased;
		wash.alpha = coverage;
		if (coverWidth != FlxG.width || coverHeight != FlxG.height)
		{
			coverWidth = FlxG.width;
			coverHeight = FlxG.height;
			transCam.setSize(coverWidth, coverHeight);
			wash.scale.set(coverWidth + 8, coverHeight + 8);
			wash.updateHitbox();
			wash.screenCenter();
		}
	}

	override function update(elapsed:Float):Void
	{
		if (completed) return;
		ensureCamera();
		super.update(elapsed);
		elapsedTime += elapsed;
		var progress:Float = duration > 0 ? Math.min(1, elapsedTime / duration) : 1;
		refreshVisuals(progress);
		if (progress < 1) return;

		completed = true;
		// Only outgoing transitions own the state-switch callback.
		var callback:Void->Void = null;
		if (!isTransIn)
		{
			callback = finishCallback;
			finishCallback = null;
			isSwitching = false;
		}
		close();
		if (callback != null) callback();
	}

	override function destroy():Void
	{
		if (!isTransIn)
		{
			isSwitching = false;
			if (!completed) finishCallback = null;
		}
		if (transCam != null && transCam.flashSprite != null)
		{
			if (FlxG.cameras.list.indexOf(transCam) >= 0) FlxG.cameras.remove(transCam, true);
			else transCam.destroy();
		}
		transCam = null;
		super.destroy();
	}
}
