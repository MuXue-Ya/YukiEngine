package backend;

import flixel.FlxG;
import flixel.FlxSprite;
import flixel.group.FlxSpriteGroup;
import flixel.input.keyboard.FlxKey;
import flixel.text.FlxText;
import flixel.util.FlxColor;
import ui.md3.MD3Rounded;

/** 四轨按键统计。显示状态由 PlayState 的判定输入喂入，校准页可复用静态预览。 */
class KpsCounter extends FlxSpriteGroup
{
	static inline var GAP:Int = 8;
	static inline var KEY_W:Int = 69;
	static inline var KEY_H:Int = 62;
	static inline var STATS_H:Int = 52;
	static inline var STATS_TOP:Int = KEY_H + GAP;
	static inline var STATS_W:Int = KEY_W * 2 + GAP;
	public static inline var WIDTH:Int = KEY_W * 4 + GAP * 3;
	public static inline var HEIGHT:Int = KEY_H + GAP + STATS_H;
	static inline var TRAIL_W:Int = 52;
	static inline var TRAIL_SPEED:Float = 120;
	static inline var TRAIL_FADE:Float = 0.4;
	static inline var TRAIL_ALPHA:Float = 0.35;
	static inline var MAX_TRAILS:Int = 8;

	static inline var PINK:Int = 0xFFFF7AB8;
	static inline var ON_PINK:Int = 0xFF2B1020;
	static inline var CARD_FILL:Int = 0xFF000000;
	static inline var CARD_BORDER:Int = 0xFFFFFFFF;
	static inline var TEXT_MAIN:Int = 0xFFFFFFFF;
	static inline var TEXT_DIM:Int = 0xFFB0B0B0;
	static inline var CARD_FILL_ALPHA:Float = 0.45;
	static inline var CARD_BORDER_ALPHA:Float = 0.65;
	static inline var CARD_LIT_ALPHA:Float = 0.85;
	static var FALLBACK_LABELS:Array<String> = ['A', 'S', 'W', 'D'];
	static var LANE_BINDS:Array<String> = ['note_left', 'note_down', 'note_up', 'note_right'];

	var labels:Array<String> = [];
	var keyFills:Array<FlxSprite> = [];
	var keyLits:Array<FlxSprite> = [];
	var keyLetters:Array<FlxText> = [];
	var keyCounts:Array<FlxText> = [];
	var keyHighlighted:Array<Bool> = [false, false, false, false];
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

	static function solidColor(c:Int):FlxColor
		return FlxColor.fromRGB((c >> 16) & 0xFF, (c >> 8) & 0xFF, c & 0xFF);

	static function resolveLabel(lane:Int):String
	{
		var binds:Array<FlxKey> = ClientPrefs.keyBinds.get(LANE_BINDS[lane]);
		if (binds != null)
		{
			for (k in binds)
			{
				if (k != FlxKey.NONE)
				{
					var name:String = InputFormatter.getKeyName(k);
					if (name != null && name.length > 0) return name;
				}
			}
		}
		return FALLBACK_LABELS[lane];
	}

	public function new(preview:Bool = false)
	{
		super();
		previewOnly = preview;
		var offset = ClientPrefs.data.kpsCounterOffset;
		x = FlxG.width - WIDTH - 16 + (offset != null && offset.length >= 2 ? offset[0] : 0);
		y = FlxG.height - HEIGHT - 76 + (offset != null && offset.length >= 2 ? offset[1] : 0);
		alpha = Math.max(0.25, Math.min(1.0, ClientPrefs.data.scriptFeaturesKpsOpacity));
		scrollFactor.set();

		if (ClientPrefs.data.kpsCounts != null && ClientPrefs.data.kpsCounts.length >= 4)
		{
			for (lane in 0...4)
			{
				var c:Int = ClientPrefs.data.kpsCounts[lane];
				if (c < 0) c = 0;
				counts[lane] = c;
				total += c;
			}
		}

		trailLayer = new FlxSpriteGroup();
		add(trailLayer);

		for (lane in 0...4)
		{
			var left:Float = lane * (KEY_W + GAP);
			labels.push(resolveLabel(lane));

			var border:FlxSprite = new FlxSprite(left, 0);
			border.pixels = MD3Rounded.createBitmap(KEY_W, KEY_H, 12);
			border.color = solidColor(CARD_BORDER);
			border.alpha = CARD_BORDER_ALPHA;
			add(border);

			var fill:FlxSprite = new FlxSprite(left + 1, 1);
			fill.pixels = MD3Rounded.createBitmap(KEY_W - 2, KEY_H - 2, 11);
			fill.color = solidColor(CARD_FILL);
			fill.alpha = CARD_FILL_ALPHA;
			add(fill);
			keyFills.push(fill);

			var lit:FlxSprite = new FlxSprite(left + 1, 1);
			lit.pixels = MD3Rounded.createBitmap(KEY_W - 2, KEY_H - 2, 11);
			lit.color = solidColor(PINK);
			lit.alpha = CARD_LIT_ALPHA;
			lit.visible = false;
			add(lit);
			keyLits.push(lit);

			var letterSize:Int = labels[lane].length <= 2 ? 22 : (labels[lane].length <= 4 ? 16 : 12);
			var letter:FlxText = new FlxText(left, 8, KEY_W, labels[lane], letterSize);
			letter.setFormat(Paths.font('zhongwen.ttf'), letterSize, solidColor(TEXT_MAIN), CENTER);
			letter.scrollFactor.set();
			add(letter);
			keyLetters.push(letter);

			var count:FlxText = new FlxText(left, 39, KEY_W, Std.string(counts[lane]), 11);
			count.setFormat(Paths.font('zhongwen.ttf'), 11, solidColor(TEXT_DIM), CENTER);
			count.scrollFactor.set();
			add(count);
			keyCounts.push(count);
		}

		var kpsBorder:FlxSprite = new FlxSprite(0, STATS_TOP);
		kpsBorder.pixels = MD3Rounded.createBitmap(STATS_W, STATS_H, 12);
		kpsBorder.color = solidColor(CARD_BORDER);
		kpsBorder.alpha = CARD_BORDER_ALPHA;
		add(kpsBorder);

		var kpsFill:FlxSprite = new FlxSprite(1, STATS_TOP + 1);
		kpsFill.pixels = MD3Rounded.createBitmap(STATS_W - 2, STATS_H - 2, 11);
		kpsFill.color = solidColor(CARD_FILL);
		kpsFill.alpha = CARD_FILL_ALPHA;
		add(kpsFill);

		var kpsLabel:FlxText = new FlxText(0, STATS_TOP + 6, STATS_W, 'KPS', 12);
		kpsLabel.setFormat(Paths.font('zhongwen.ttf'), 12, solidColor(TEXT_DIM), CENTER);
		kpsLabel.scrollFactor.set();
		add(kpsLabel);

		kpsText = new FlxText(0, STATS_TOP + 21, STATS_W, '0', 20);
		kpsText.setFormat(Paths.font('zhongwen.ttf'), 20, solidColor(TEXT_MAIN), CENTER);
		kpsText.scrollFactor.set();
		add(kpsText);

		var totalX:Float = STATS_W + GAP;
		var totalBorder:FlxSprite = new FlxSprite(totalX, STATS_TOP);
		totalBorder.pixels = MD3Rounded.createBitmap(STATS_W, STATS_H, 12);
		totalBorder.color = solidColor(CARD_BORDER);
		totalBorder.alpha = CARD_BORDER_ALPHA;
		add(totalBorder);

		var totalFill:FlxSprite = new FlxSprite(totalX + 1, STATS_TOP + 1);
		totalFill.pixels = MD3Rounded.createBitmap(STATS_W - 2, STATS_H - 2, 11);
		totalFill.color = solidColor(CARD_FILL);
		totalFill.alpha = CARD_FILL_ALPHA;
		add(totalFill);

		var totalLabel:FlxText = new FlxText(totalX, STATS_TOP + 6, STATS_W, 'TOTAL', 12);
		totalLabel.setFormat(Paths.font('zhongwen.ttf'), 12, solidColor(TEXT_DIM), CENTER);
		totalLabel.scrollFactor.set();
		add(totalLabel);

		totalText = new FlxText(totalX, STATS_TOP + 21, STATS_W, Std.string(total), 20);
		totalText.setFormat(Paths.font('zhongwen.ttf'), 20, solidColor(TEXT_MAIN), CENTER);
		totalText.scrollFactor.set();
		add(totalText);

		for (lane in 0...4) refreshKey(lane);
	}

	function refreshKey(lane:Int):Void
	{
		var lit:Bool = keyHighlighted[lane];
		keyFills[lane].visible = !lit;
		keyLits[lane].visible = lit;
		keyLetters[lane].color = lit ? solidColor(ON_PINK) : solidColor(TEXT_MAIN);
		keyCounts[lane].color = lit ? solidColor(ON_PINK) : solidColor(TEXT_DIM);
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
		keyCounts[lane].text = Std.string(counts[lane]);
		totalText.text = Std.string(total);
		ClientPrefs.data.kpsCounts = [counts[0], counts[1], counts[2], counts[3]];
	}

	public function flushCounts():Void
	{
		if (previewOnly) return;
		var saved:Array<Int> = [counts[0], counts[1], counts[2], counts[3]];
		ClientPrefs.data.kpsCounts = saved;
		Reflect.setField(FlxG.save.data, 'kpsCounts', saved.copy());
		FlxG.save.flush();
	}

	function spawnTrail(lane:Int):FlxSprite
	{
		var laneTrails = trails[lane];
		while (laneTrails.length >= MAX_TRAILS) removeTrail(lane, laneTrails[0]);
		var trail:FlxSprite = new FlxSprite(lane * (KEY_W + GAP) + (KEY_W - TRAIL_W) * 0.5, KEY_H);
		trail.pixels = MD3Rounded.createBitmap(TRAIL_W, 8, TRAIL_W * 0.5);
		trail.color = solidColor(PINK);
		trail.alpha = TRAIL_ALPHA;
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
			kpsText.text = Std.string(recent.length);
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
				active.setPosition(lane * (KEY_W + GAP) + (KEY_W - TRAIL_W) * 0.5, KEY_H - active.height);
			}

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
					trail.alpha = TRAIL_ALPHA * remaining / TRAIL_FADE;
				}
			}

			laneFlash[lane] = Math.max(0, laneFlash[lane] - elapsed);
			var highlighted:Bool = heldNow[lane] || laneFlash[lane] > 0;
			if (highlighted != keyHighlighted[lane])
			{
				keyHighlighted[lane] = highlighted;
				refreshKey(lane);
			}
		}
	}

	override function destroy():Void
	{
		flushCounts();
		fadeRemaining.clear();
		super.destroy();
	}
}
