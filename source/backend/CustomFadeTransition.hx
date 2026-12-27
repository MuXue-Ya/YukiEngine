package backend;

import flixel.util.FlxGradient;

class CustomFadeTransition extends MusicBeatSubstate {
	public static var finishCallback:Void->Void;
	var isTransIn:Bool = false;
	var transBlack:FlxSprite;
	var transGradient:FlxSprite;
	var transCam:flixel.FlxCamera;

	var duration:Float;
	public function new(duration:Float, isTransIn:Bool)
	{
		this.duration = duration;
		this.isTransIn = isTransIn;
		super();
	}

	override function create()
	{
		// 专用最顶层转场相机: 防止 MusicBeatState.initPsychCamera() 的 FlxG.cameras.reset() 把转场相机清掉
		if (transCam == null)
		{
			transCam = new flixel.FlxCamera(0, 0, Std.int(FlxG.width), Std.int(FlxG.height), 1);
			transCam.bgColor.alpha = 0;
			FlxG.cameras.add(transCam, false);
		}
		cameras = [transCam];
		var width:Int = Std.int(FlxG.width / Math.max(transCam.zoom, 0.001));
		var height:Int = Std.int(FlxG.height / Math.max(transCam.zoom, 0.001));
		transGradient = FlxGradient.createGradientFlxSprite(1, height, (isTransIn ? [0x0, FlxColor.BLACK] : [FlxColor.BLACK, 0x0]));
		transGradient.scale.x = width;
		transGradient.updateHitbox();
		transGradient.scrollFactor.set();
		transGradient.screenCenter(X);
		add(transGradient);

		transBlack = new FlxSprite().makeGraphic(1, 1, FlxColor.BLACK);
		transBlack.scale.set(width, height + 400);
		transBlack.updateHitbox();
		transBlack.scrollFactor.set();
		transBlack.screenCenter(X);
		add(transBlack);

		if(isTransIn)
			transGradient.y = transBlack.y - transBlack.height;
		else
			transGradient.y = -transGradient.height;

		super.create();
	}

	override function update(elapsed:Float) {
		// 自检: 若界面代码中途执行了 FlxG.cameras.reset() 导致专用转场相机被移除, 立即重新挂到最顶层
		if (transCam != null)
		{
			if (FlxG.cameras.list.indexOf(transCam) < 0)
				FlxG.cameras.add(transCam, false);
			if (cameras == null || cameras.length != 1 || cameras[0] != transCam)
				cameras = [transCam];
		}
		super.update(elapsed);

		final height:Float = FlxG.height * Math.max((transCam != null ? transCam.zoom : 1), 0.001);
		final targetPos:Float = transGradient.height + 50 * Math.max((transCam != null ? transCam.zoom : 1), 0.001);
		if(duration > 0)
			transGradient.y += (height + targetPos) * elapsed / duration;
		else
			transGradient.y = (targetPos) * elapsed;

		if(isTransIn)
			transBlack.y = transGradient.y + transGradient.height;
		else
			transBlack.y = transGradient.y - transBlack.height;

		if(transGradient.y >= targetPos)
		{
			close();
			if(finishCallback != null) finishCallback();
			finishCallback = null;
		}
	}

	override function destroy():Void
	{
		if (transCam != null)
		{
			FlxG.cameras.remove(transCam, true);
			transCam = null;
		}
		super.destroy();
	}
}
