package backend;

import flixel.FlxG;
import flixel.FlxSprite;
import flixel.group.FlxSpriteGroup;
import flixel.text.FlxText;
import flixel.util.FlxColor;
import ui.md3.MD3Rounded;

/** 四轨按键统计。显示状态由 PlayState 的判定输入喂入，校准页可复用静态预览。 */
class KpsCounter extends FlxSpriteGroup
{
	public static inline var WIDTH:Int = 300;
	public static inline var HEIGHT:Int = 132;
	static inline var PADDING:Int = 10;
	static inline var KEY_W:Int = 64;
	static inline var KEY_H:Int = 56;
	static inline var KEY_GAP:Int = 8;
	static inline var KEY_TOP:Int = 10;
	static inline var KEY_SHADOW:Int = 4;
	static inline var STATS_TOP:Int = 78;
	static inline var STATS_H:Int = 44;
	static inline var STATS_GAP:Int = 8;
	static inline var TRAIL_W:Int = KEY_W;
	static inline var TRAIL_SPEED:Float = 120;
	static inline var TRAIL_FADE:Float = 0.4;
	static inline var TRAIL_ALPHA:Float = 0.55;
	static inline var MAX_TRAILS:Int = 8;
	static var LABELS:Array<String> = ['A', 'S', 'W', 'D'];
	static inline var PINK:Int = 0xFFFF7AB8;
	static inline var ON_PINK:Int = 0xFF2B1020;
	static inline var KEY_IDLE:Int = 0xFF161616;
	static inline var KEY_TEXT_IDLE:Int = 0xFFFFFFFF;
	static inline var KEY_LABEL_IDLE:Int = 0xFF9A9A9A;
	static inline var TILE_BG:Int = 0xFF121212;
	static inline var TILE_LABEL:Int = 0xFF9A9A9A;
	static inline var TILE_VALUE:Int = 0xFFFFFFFF;

	var keyLetters:Array<FlxText> = [];
	var keyCounts:Array<FlxText> = [];
	var keyBgs:Array<FlxSprite> = [];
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
				counts[lane] = Math.max(0, ClientPrefs.data.kpsCounts[lane]);
				total += counts[lane];
			}
		}

		var edge:FlxSprite = new FlxSprite();
		edge.pixels = MD3Rounded.createBitmap(WIDTH, HEIGHT, 18);
		edge.color = 0xFF3A3A3A;
		edge.alpha = 0.8;
		add(edge);

		var panel:FlxSprite = new FlxSprite(1, 1);
		panel.pixels = MD3Rounded.createBitmap(WIDTH - 2, HEIGHT - 2, 17);
		panel.color = 0xFF000000;
		panel.alpha = 0.6;
		add(panel);

		trailLayer = new FlxSpriteGroup();
		add(trailLayer);

		for (lane in 0...4)
		{
			var left:Float = PADDING + lane * (KEY_W + KEY_GAP);

			var shadow:FlxSprite = new FlxSprite(left, KEY_TOP + KEY_SHADOW);
			shadow.pixels = MD3Rounded.createBitmap(KEY_W, KEY_H, 12);
			shadow.color = 0xFF000000;
			shadow.alpha = 0.6;
			add(shadow);

			var card:FlxSprite = new FlxSprite(left, KEY_TOP);
			card.pixels = MD3Rounded.createBitmap(KEY_W, KEY_H, 12);
			card.color = solidColor(KEY_IDLE);
			card.alpha = 0.92;
			add(card);
			keyBgs.push(card);

			var letter:FlxText = new FlxText(left, KEY_TOP + 5, KEY_W, LABELS[lane], 10);
			letter.setFormat(Paths.font('zhongwen.ttf'), 10, solidColor(KEY_LABEL_IDLE), CENTER);
			letter.scrollFactor.set();
			add(letter);
			keyLetters.push(letter);

			var count:FlxText = new FlxText(left, KEY_TOP + 20, KEY_W, '0', 20);
			count.setFormat(Paths.font('zhongwen.ttf'), 20, solidColor(KEY_TEXT_IDLE), CENTER);
			count.scrollFactor.set();
			add(count);
			keyCounts.push(count);
		}

		var statsWidth:Int = Std.int((WIDTH - PADDING * 2 - STATS_GAP) * 0.5);
		var statsX2:Int = PADDING + statsWidth + STATS_GAP;

		var kpsBg:FlxSprite = new FlxSprite(PADDING, STATS_TOP);
		kpsBg.pixels = MD3Rounded.createBitmap(statsWidth, STATS_H, 12);
		kpsBg.color = solidColor(TILE_BG);
		kpsBg.alpha = 0.82;
		add(kpsBg);

		var kpsLabel:FlxText = new FlxText(PADDING + 12, STATS_TOP + 4, statsWidth - 24, 'KPS', 10);
		kpsLabel.setFormat(Paths.font('zhongwen.ttf'), 10, solidColor(TILE_LABEL), LEFT);
		kpsLabel.scrollFactor.set();
		add(kpsLabel);

		kpsText = new FlxText(PADDING + 12, STATS_TOP + 18, statsWidth - 24, '0', 19);
		kpsText.setFormat(Paths.font('zhongwen.ttf'), 19, solidColor(TILE_VALUE), LEFT);
		kpsText.scrollFactor.set();
		add(kpsText);

		var totalBg:FlxSprite = new FlxSprite(statsX2, STATS_TOP);
		totalBg.pixels = MD3Rounded.createBitmap(statsWidth, STATS_H, 12);
		totalBg.color = solidColor(TILE_BG);
		totalBg.alpha = 0.82;
		add(totalBg);

		var totalLabel:FlxText = new FlxText(statsX2 + 12, STATS_TOP + 4, statsWidth - 24, '总按键', 10);
		totalLabel.setFormat(Paths.font('zhongwen.ttf'), 10, solidColor(TILE_LABEL), LEFT);
		totalLabel.scrollFactor.set();
		add(totalLabel);

		totalText = new FlxText(statsX2 + 12, STATS_TOP + 18, statsWidth - 24, '0', 19);
		totalText.setFormat(Paths.font('zhongwen.ttf'), 19, solidColor(TILE_VALUE), LEFT);
		totalText.scrollFactor.set();
		add(totalText);

		for (lane in 0...4) refreshKey(lane);
		totalText.text = Std.string(total);
	}

	function refreshKey(lane:Int):Void
	{
		var lit:Bool = keyHighlighted[lane];
		var left:Float = PADDING + lane * (KEY_W + KEY_GAP);
		var shift:Float = lit ? 2 : 0;

		var card:FlxSprite = keyBgs[lane];
		card.y = KEY_TOP + shift;
		card.color = lit ? solidColor(PINK) : solidColor(KEY_IDLE);

		var letter:FlxText = keyLetters[lane];
		letter.x = left;
		letter.y = KEY_TOP + 5 + shift;
		letter.color = lit ? solidColor(ON_PINK) : solidColor(KEY_LABEL_IDLE);

		var count:FlxText = keyCounts[lane];
		var s:String = Std.string(counts[lane]);
		var size:Int = s.length <= 3 ? 20 : (s.length == 4 ? 16 : 13);
		count.text = s;
		count.x = left;
		count.setFormat(Paths.font('zhongwen.ttf'), size, lit ? solidColor(ON_PINK) : solidColor(KEY_TEXT_IDLE), CENTER);
		count.y = KEY_TOP + 20 + shift + (32 - count.height) * 0.5;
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
		ClientPrefs.data.kpsCounts = [counts[0], counts[1], counts[2], counts[3]];
		refreshKey(lane);
		totalText.text = Std.string(total);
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
		var trail:FlxSprite = new FlxSprite(PADDING + lane * (KEY_W + KEY_GAP) + (KEY_W - TRAIL_W) * 0.5, KEY_TOP + KEY_H);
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
				active.setPosition(PADDING + lane * (KEY_W + KEY_GAP) + (KEY_W - TRAIL_W) * 0.5, KEY_TOP + KEY_H - active.height);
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
