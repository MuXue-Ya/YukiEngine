package backend;

import flixel.FlxG;
import flixel.FlxSprite;
import flixel.group.FlxSpriteGroup;
import flixel.text.FlxText;
import ui.md3.MD3Rounded;
import ui.md3.MD3Theme;

/** 四轨按键统计。显示状态由 PlayState 的判定输入喂入，校准页可复用静态预览。 */
class KpsCounter extends FlxSpriteGroup
{
	public static inline var WIDTH:Int = 280;
	public static inline var HEIGHT:Int = 96;
	static inline var CELL_W:Int = 70;
	static inline var CELL_H:Int = 44;
	static inline var GAP:Int = 8;
	static inline var TRAIL_SPEED:Float = 120;
	static inline var TRAIL_FADE:Float = 0.4;
	static inline var MAX_TRAILS:Int = 8;
	static var LABELS:Array<String> = ['A', 'S', 'W', 'D'];

	var keyTexts:Array<FlxText> = [];
	var keyBgs:Array<FlxSprite> = [];
	var keyBorders:Array<FlxSprite> = [];
	var trailLayer:FlxSpriteGroup;
	var counts:Array<Int> = [0, 0, 0, 0];
	var heldNow:Array<Bool> = [false, false, false, false];
	var laneFlash:Array<Float> = [0, 0, 0, 0];
	var trails:Array<Array<FlxSprite>> = [[], [], [], []];
	var growing:Array<FlxSprite> = [null, null, null, null];
	var fadeRemaining:Map<FlxSprite, Float> = new Map();
	var kpsText:FlxText;
	var totalText:FlxText;
	var total:Int = 0;
	var recent:Array<Int> = [];
	var lastUpdateMs:Int = 0;
	var previewOnly:Bool;

	public function new(preview:Bool = false)
	{
		super();
		previewOnly = preview;
		var offset = ClientPrefs.data.kpsCounterOffset;
		x = FlxG.width - WIDTH - 16 + (offset != null && offset.length >= 2 ? offset[0] : 0);
		y = FlxG.height - HEIGHT - 76 + (offset != null && offset.length >= 2 ? offset[1] : 0);
		alpha = Math.max(0.25, Math.min(1.0, ClientPrefs.data.scriptFeaturesKpsOpacity));
		scrollFactor.set();
		trailLayer = new FlxSpriteGroup();
		add(trailLayer);

		for (lane in 0...4)
		{
			var left:Float = lane * CELL_W;
			var border:FlxSprite = new FlxSprite(left, 0);
			border.makeGraphic(CELL_W, CELL_H, MD3Theme.outline);
			add(border);
			keyBorders.push(border);
			var card:FlxSprite = new FlxSprite(left + 1, 1);
			card.makeGraphic(CELL_W - 2, CELL_H - 2, MD3Theme.surfaceContainerHigh);
			add(card);
			keyBgs.push(card);
			var text:FlxText = new FlxText(left + 4, 0, CELL_W - 8, LABELS[lane] + '\n0', 14);
			text.setFormat(Paths.font('zhongwen.ttf'), 14, MD3Theme.onSurface, CENTER);
			text.y = (CELL_H - text.height) * 0.5;
			add(text);
			keyTexts.push(text);
		}

		var statsWidth:Int = Std.int((WIDTH - GAP) * 0.5);
		var kpsBg:FlxSprite = new FlxSprite(0, CELL_H + GAP);
		kpsBg.pixels = MD3Rounded.createBitmap(statsWidth, CELL_H, MD3Theme.CORNER_SM);
		kpsBg.color = MD3Theme.primaryContainer;
		add(kpsBg);
		kpsText = new FlxText(4, CELL_H + GAP, statsWidth - 8, 'KPS\n0', 14);
		kpsText.setFormat(Paths.font('zhongwen.ttf'), 14, MD3Theme.onPrimaryContainer, CENTER);
		kpsText.y += (CELL_H - kpsText.height) * 0.5;
		add(kpsText);

		var totalBg:FlxSprite = new FlxSprite(statsWidth + GAP, CELL_H + GAP);
		totalBg.pixels = MD3Rounded.createBitmap(statsWidth, CELL_H, MD3Theme.CORNER_SM);
		totalBg.color = MD3Theme.secondaryContainer;
		add(totalBg);
		totalText = new FlxText(statsWidth + GAP + 4, CELL_H + GAP, statsWidth - 8, '总按键\n0', 14);
		totalText.setFormat(Paths.font('zhongwen.ttf'), 14, MD3Theme.onSecondaryContainer, CENTER);
		totalText.y += (CELL_H - totalText.height) * 0.5;
		add(totalText);
	}

	public function setHeld(lane:Int, held:Bool):Void
	{
		if (lane >= 0 && lane < 4 && !previewOnly) heldNow[lane] = held;
	}

	public function onKeyPress(lane:Int):Void
	{
		if (previewOnly || lane < 0 || lane >= 4) return;
		counts[lane]++;
		total++;
		recent.push(FlxG.game.ticks);
		laneFlash[lane] = 0.18;
		keyTexts[lane].text = LABELS[lane] + '\n' + counts[lane];
		totalText.text = '总按键\n' + total;
	}

	function spawnTrail(lane:Int):FlxSprite
	{
		var laneTrails = trails[lane];
		while (laneTrails.length >= MAX_TRAILS) removeTrail(lane, laneTrails[0]);
		var trail:FlxSprite = new FlxSprite(keyBgs[lane].x + 8, keyBgs[lane].y + keyBgs[lane].height);
		trail.makeGraphic(CELL_W - 16, 8, MD3Theme.secondary);
		trail.alpha = 0.9;
		trailLayer.add(trail);
		laneTrails.push(trail);
		return trail;
	}

	function clearDetachedTrails(lane:Int):Void
	{
		var laneTrails:Array<FlxSprite> = trails[lane];
		var index:Int = laneTrails.length;
		while (index > 0)
		{
			var trail:FlxSprite = laneTrails[--index];
			if (trail != growing[lane]) removeTrail(lane, trail);
		}
	}

	function removeTrail(lane:Int, trail:FlxSprite):Void
	{
		trails[lane].remove(trail);
		fadeRemaining.remove(trail);
		trailLayer.remove(trail, true);
		trail.destroy();
	}

	override function update(elapsed:Float):Void
	{
		super.update(elapsed);
		var desiredAlpha:Float = Math.max(0.25, Math.min(1.0, ClientPrefs.data.scriptFeaturesKpsOpacity));
		if (alpha != desiredAlpha) alpha = desiredAlpha;
		if (previewOnly) return;
		var now:Int = FlxG.game.ticks;
		while (recent.length > 0 && now - recent[0] > 1000) recent.shift();
		if (now - lastUpdateMs >= 250)
		{
			lastUpdateMs = now;
			kpsText.text = 'KPS\n' + recent.length;
		}

		for (lane in 0...4)
		{
			if (heldNow[lane] && growing[lane] == null)
			{
				clearDetachedTrails(lane);
				growing[lane] = spawnTrail(lane);
			}
			if (!heldNow[lane] && growing[lane] != null)
			{
				fadeRemaining.set(growing[lane], TRAIL_FADE);
				growing[lane] = null;
			}
			var active:FlxSprite = growing[lane];
			if (active != null)
			{
				active.scale.y = Math.min(FlxG.height / 8, active.scale.y + elapsed * TRAIL_SPEED / 8);
				active.updateHitbox();
				active.setPosition(keyBgs[lane].x + 8, keyBgs[lane].y + keyBgs[lane].height - active.height);
			}

			// Detached trails keep their own fade while a new press starts another trail.
			var index:Int = trails[lane].length;
			while (index > 0)
			{
				var trail:FlxSprite = trails[lane][--index];
				if (trail == active) continue;
				var remaining:Float = fadeRemaining.exists(trail) ? fadeRemaining.get(trail) - elapsed : 0;
				if (remaining <= 0) removeTrail(lane, trail);
				else
				{
					fadeRemaining.set(trail, remaining);
					if (trail != active) trail.y -= elapsed * TRAIL_SPEED;
					trail.alpha = 0.9 * remaining / TRAIL_FADE;
				}
			}

			laneFlash[lane] = Math.max(0, laneFlash[lane] - elapsed);
			var highlighted:Bool = heldNow[lane] || laneFlash[lane] > 0;
			keyBorders[lane].color = highlighted ? MD3Theme.tertiary : MD3Theme.outline;
			keyBgs[lane].color = highlighted ? MD3Theme.tertiary : MD3Theme.surfaceContainerHigh;
			keyTexts[lane].color = highlighted ? MD3Theme.onTertiaryContainer : MD3Theme.onSurface;
		}
	}

	override function destroy():Void
	{
		fadeRemaining.clear();
		super.destroy();
	}
}
