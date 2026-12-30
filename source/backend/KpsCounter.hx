package backend;

import flixel.FlxG;
import flixel.FlxSprite;
import flixel.graphics.FlxGraphic;
import flixel.group.FlxSpriteGroup;
import flixel.input.keyboard.FlxKey;
import flixel.text.FlxText;
import openfl.display.BitmapData;
import openfl.display.Shape;
import openfl.geom.Matrix;
import ui.md3.MD3Rounded;
import ui.md3.MD3Theme;

/** 四轨按键统计。显示状态由 PlayState 的判定输入喂入，校准页可复用静态预览。 */
class KpsCounter extends FlxSpriteGroup
{
	static inline var GAP:Int = 0;
	static inline var KEY_W:Int = 60;
	static inline var KEY_H:Int = 52;
	static inline var STATS_H:Int = 44;
	static inline var STATS_TOP:Int = KEY_H + GAP;
	static inline var STATS_W:Int = KEY_W * 2 + GAP;
	public static inline var WIDTH:Int = KEY_W * 4 + GAP * 3;
	public static inline var HEIGHT:Int = KEY_H + GAP + STATS_H;

	static inline var TRAIL_W:Int = 52;
	static inline var TRAIL_H:Int = 8;
	static inline var TRAIL_SPEED:Float = 120;
	static inline var TRAIL_ALPHA:Float = 0.35;
	static inline var TRAIL_GAP:Float = 2;
	static inline var TRAIL_MIN_H:Float = 5;
	static inline var TRAIL_MAX_HEIGHT:Float = 260;
	static inline var TRAIL_LIFE:Float = 2.0;
	static inline var TRAIL_FADE_TIME:Float = 0.6;
	static inline var MAX_TRAILS:Int = 16;

	static inline var CARD_FILL_ALPHA:Float = 0.88;
	static inline var CARD_BORDER_ALPHA:Float = 0.9;
	static inline var CARD_LIT_ALPHA:Float = 0.9;
	static var FALLBACK_LABELS:Array<String> = ['A', 'S', 'W', 'D'];
	static var LANE_BINDS:Array<String> = ['note_left', 'note_down', 'note_up', 'note_right'];

	var labels:Array<String> = [];
	var keyLitBDs:Array<BitmapData> = [];
	var keyHighlighted:Array<Bool> = [false, false, false, false];
	var overlayBD:BitmapData;
	var overlaySprite:FlxSprite;
	var overlayRect:openfl.geom.Rectangle;
	var countRaster:Array<FlxText> = [];
	var kpsRaster:FlxText;
	var totalRaster:FlxText;
	var countRasterDirty:Array<Bool> = [true, true, true, true];
	var kpsRasterDirty:Bool = true;
	var totalRasterDirty:Bool = true;
	var overlayDirty:Bool = false;
	var trailLayer:FlxSpriteGroup;
	var trailGraphic:FlxGraphic;
	var trailPool:Array<KpsTrail> = [];
	var laneTrails:Array<Array<KpsTrail>> = [[], [], [], []];
	var growing:Array<KpsTrail> = [null, null, null, null];
	var counts:Array<Int> = [0, 0, 0, 0];
	var heldNow:Array<Bool> = [false, false, false, false];
	var laneFlash:Array<Float> = [0, 0, 0, 0];
	var valuesDirty:Bool = false;
	var total:Int = 0;
	var recent:Array<Int> = [];
	var lastUpdateMs:Int = 0;
	var previewOnly:Bool;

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

	static function bakeRound(bd:BitmapData, x:Float, y:Float, w:Float, h:Float, radius:Float, color:FlxColor, alpha:Float):Void
	{
		var shape:Shape = new Shape();
		shape.graphics.beginFill(color, alpha);
		shape.graphics.drawRoundRect(x, y, w, h, radius * 2, radius * 2);
		shape.graphics.endFill();
		bd.draw(shape, null, null, null, null, true);
	}

	static function bakeText(bd:BitmapData, text:String, x:Float, y:Float, width:Float, size:Int, color:FlxColor):Void
	{
		var tf:FlxText = new FlxText(0, 0, width, text, size);
		tf.setFormat(Paths.font('zhongwen.ttf'), size, color, CENTER);
		tf.drawFrame(true);
		if (tf.graphic != null && tf.graphic.bitmap != null)
			bd.draw(tf.graphic.bitmap, new Matrix(1, 0, 0, 1, x, y), null, null, null, true);
		tf.destroy();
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
		trailGraphic = FlxG.bitmap.add(MD3Rounded.createBitmap(TRAIL_W, TRAIL_H, 4), false, 'kps_trail_shared');

		for (lane in 0...4)
			labels.push(resolveLabel(lane));

		// 静态卡片/字母/标题合批成一张贴图, 避免几十个 HUD 绘制调用拖慢手机帧率
		var panelBD:BitmapData = new BitmapData(WIDTH, HEIGHT, true, 0);
		for (lane in 0...4)
		{
			var left:Float = lane * (KEY_W + GAP);
			bakeRound(panelBD, left, 0, KEY_W, KEY_H, 10, MD3Theme.outline, CARD_BORDER_ALPHA);
			bakeRound(panelBD, left + 1, 1, KEY_W - 2, KEY_H - 2, 9, MD3Theme.surfaceBright, CARD_FILL_ALPHA);
			var letterSize:Int = labels[lane].length <= 2 ? 20 : (labels[lane].length <= 4 ? 14 : 11);
			bakeText(panelBD, labels[lane], left, 6, KEY_W, letterSize, MD3Theme.onSurface);
		}

		bakeRound(panelBD, 0, STATS_TOP, STATS_W, STATS_H, 10, MD3Theme.outline, CARD_BORDER_ALPHA);
		bakeRound(panelBD, 1, STATS_TOP + 1, STATS_W - 2, STATS_H - 2, 9, MD3Theme.surfaceBright, CARD_FILL_ALPHA);
		bakeText(panelBD, 'KPS', 0, STATS_TOP + 5, STATS_W, 11, MD3Theme.onSurfaceVariant);

		var totalX:Float = STATS_W + GAP;
		bakeRound(panelBD, totalX, STATS_TOP, STATS_W, STATS_H, 10, MD3Theme.outline, CARD_BORDER_ALPHA);
		bakeRound(panelBD, totalX + 1, STATS_TOP + 1, STATS_W - 2, STATS_H - 2, 9, MD3Theme.surfaceBright, CARD_FILL_ALPHA);
		bakeText(panelBD, 'TOTAL', totalX, STATS_TOP + 5, STATS_W, 11, MD3Theme.onSurfaceVariant);

		var panel:FlxSprite = new FlxSprite(0, 0);
		panel.pixels = panelBD;
		add(panel);

		for (lane in 0...4)
		{
			var letterSize:Int = labels[lane].length <= 2 ? 20 : (labels[lane].length <= 4 ? 14 : 11);
			var litBD:BitmapData = new BitmapData(KEY_W, KEY_H, true, 0);
			bakeRound(litBD, 0, 0, KEY_W, KEY_H, 10, MD3Theme.primary, CARD_LIT_ALPHA);
			bakeText(litBD, labels[lane], 0, 6, KEY_W, letterSize, MD3Theme.onPrimary);
			keyLitBDs.push(litBD);

			var countRasterText:FlxText = new FlxText(0, 0, KEY_W, Std.string(counts[lane]), 10);
			countRasterText.setFormat(Paths.font('zhongwen.ttf'), 10, MD3Theme.onSurfaceVariant, CENTER);
			countRaster.push(countRasterText);
		}

		kpsRaster = new FlxText(0, 0, STATS_W, '0', 18);
		kpsRaster.setFormat(Paths.font('zhongwen.ttf'), 18, MD3Theme.onSurface, CENTER);
		totalRaster = new FlxText(0, 0, STATS_W, Std.string(total), 18);
		totalRaster.setFormat(Paths.font('zhongwen.ttf'), 18, MD3Theme.onSurface, CENTER);

		// 高亮、按键次数、KPS/TOTAL 数值合成到一张动态贴图, 整个面板静止时只有 2 次绘制
		overlayBD = new BitmapData(WIDTH, HEIGHT, true, 0);
		overlayRect = new openfl.geom.Rectangle(0, 0, WIDTH, HEIGHT);
		overlaySprite = new FlxSprite(0, 0);
		overlaySprite.pixels = overlayBD;
		add(overlaySprite);
		redrawOverlay();
	}

	function redrawOverlay():Void
	{
		if (overlayBD == null) return;
		overlayBD.fillRect(overlayRect, 0x00000000);
		for (lane in 0...4)
		{
			var left:Float = lane * (KEY_W + GAP);
			if (keyHighlighted[lane])
				overlayBD.draw(keyLitBDs[lane], new Matrix(1, 0, 0, 1, left, 0), null, null, null, true);
			if (countRasterDirty[lane])
			{
				countRaster[lane].drawFrame(true);
				countRasterDirty[lane] = false;
			}
			overlayBD.draw(countRaster[lane].graphic.bitmap, new Matrix(1, 0, 0, 1, left, 32), null, null, null, true);
		}
		if (kpsRasterDirty)
		{
			kpsRaster.drawFrame(true);
			kpsRasterDirty = false;
		}
		if (totalRasterDirty)
		{
			totalRaster.drawFrame(true);
			totalRasterDirty = false;
		}
		overlayBD.draw(kpsRaster.graphic.bitmap, new Matrix(1, 0, 0, 1, 0, STATS_TOP + 19), null, null, null, true);
		overlayBD.draw(totalRaster.graphic.bitmap, new Matrix(1, 0, 0, 1, STATS_W, STATS_TOP + 19), null, null, null, true);
		overlaySprite.resetFrame();
		overlaySprite.dirty = true;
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
		valuesDirty = true;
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

	function acquireTrail():KpsTrail
	{
		var trail:KpsTrail = null;
		if (trailPool.length > 0)
			trail = trailPool.pop();
		else
		{
			var sprite:FlxSprite = new FlxSprite(0, 0, trailGraphic);
			sprite.visible = false;
			trailLayer.add(sprite);
			trail = new KpsTrail(sprite);
		}
		trail.height = TRAIL_MIN_H;
		trail.renderedHeight = -1;
		trail.bottom = y;
		trail.life = TRAIL_LIFE;
		trail.sprite.visible = true;
		trail.sprite.alpha = TRAIL_ALPHA;
		return trail;
	}

	function recycleTrail(trail:KpsTrail):Void
	{
		trail.sprite.visible = false;
		trail.sprite.scale.set(1, 1);
		trail.sprite.updateHitbox();
		trail.sprite.setPosition(x, y);
		trail.height = 0;
		trail.renderedHeight = -1;
		trail.bottom = 0;
		trail.life = 0;
		trailPool.push(trail);
	}

	function separateTrails(arr:Array<KpsTrail>):Void
	{
		if (arr.length == 0) return;
		var prevTop:Float = arr[0].bottom - arr[0].height;
		for (i in 1...arr.length)
		{
			var t:KpsTrail = arr[i];
			var maxBottom:Float = prevTop - TRAIL_GAP;
			if (t.bottom > maxBottom) t.bottom = maxBottom;
			prevTop = t.bottom - t.height;
		}
	}

	function updateTrails(elapsed:Float):Void
	{
		for (lane in 0...4)
		{
			var arr:Array<KpsTrail> = laneTrails[lane];
			var active:KpsTrail = growing[lane];
			if (heldNow[lane])
			{
				if (active == null)
				{
					active = acquireTrail();
					arr.insert(0, active);
					growing[lane] = active;
					// 新一段出现时把旧历史顶开, 保证最小间隔
					separateTrails(arr);
				}
				active.height = Math.min(TRAIL_MAX_HEIGHT, active.height + elapsed * TRAIL_SPEED);
				active.bottom = y;
				active.life = TRAIL_LIFE;
			}
			else if (active != null)
			{
				growing[lane] = null;
				active.bottom = y;
				active.life = TRAIL_LIFE;
			}

			// 新段贴着面板顶部, 松手后的旧段持续向上滚并淡出, 历史保留到升出/淡出
			var prevTop:Float = y - (active != null ? active.height : 0);
			var i:Int = 0;
			while (i < arr.length)
			{
				var t:KpsTrail = arr[i];
				if (t == active)
				{
					t.bottom = y;
					t.life = TRAIL_LIFE;
					t.sprite.alpha = TRAIL_ALPHA;
				}
				else
				{
					t.bottom -= elapsed * TRAIL_SPEED;
					t.life -= elapsed;
					if (t.life <= 0)
					{
						arr.splice(i, 1);
						recycleTrail(t);
						continue;
					}
					// 与上一段保持间隔, 不叠在一起
					var maxBottom:Float = prevTop - TRAIL_GAP;
					if (t.bottom > maxBottom) t.bottom = maxBottom;
					t.sprite.alpha = TRAIL_ALPHA * Math.min(1, t.life / TRAIL_FADE_TIME);
				}

				if (t.height < TRAIL_MIN_H) t.height = TRAIL_MIN_H;
				if (t.renderedHeight != t.height)
				{
					t.sprite.scale.set(1, t.height / TRAIL_H);
					t.sprite.updateHitbox();
					t.renderedHeight = t.height;
				}
				t.sprite.visible = true;
				t.sprite.setPosition(x + lane * (KEY_W + GAP) + (KEY_W - TRAIL_W) * 0.5, t.bottom - t.height);
				prevTop = t.bottom - t.height;
				i++;
			}

			while (arr.length > MAX_TRAILS)
				recycleTrail(arr.pop());
		}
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
			var kpsStr:String = Std.string(recent.length);
			if (kpsRaster.text != kpsStr)
			{
				kpsRaster.text = kpsStr;
				kpsRasterDirty = true;
				overlayDirty = true;
			}
		}
		// 同帧多次按键合并成每帧最多一次文本/贴图重绘
		if (valuesDirty)
		{
			valuesDirty = false;
			for (lane in 0...4)
			{
				var s:String = Std.string(counts[lane]);
				if (countRaster[lane].text != s)
				{
					countRaster[lane].text = s;
					countRasterDirty[lane] = true;
					overlayDirty = true;
				}
			}
			var ts:String = Std.string(total);
			if (totalRaster.text != ts)
			{
				totalRaster.text = ts;
				totalRasterDirty = true;
				overlayDirty = true;
			}
		}

		updateTrails(elapsed);

		for (lane in 0...4)
		{
			laneFlash[lane] = Math.max(0, laneFlash[lane] - elapsed);
			var highlighted:Bool = heldNow[lane] || laneFlash[lane] > 0;
			if (highlighted != keyHighlighted[lane])
			{
				keyHighlighted[lane] = highlighted;
				countRaster[lane].color = highlighted ? MD3Theme.onPrimary : MD3Theme.onSurfaceVariant;
				countRasterDirty[lane] = true;
				overlayDirty = true;
			}
		}

		if (overlayDirty)
		{
			overlayDirty = false;
			redrawOverlay();
		}
	}

	override function destroy():Void
	{
		flushCounts();
		trailPool.resize(0);
		for (raster in countRaster) raster.destroy();
		if (kpsRaster != null) kpsRaster.destroy();
		if (totalRaster != null) totalRaster.destroy();
		countRaster.resize(0);
		super.destroy();
	}
}

private class KpsTrail
{
	public var sprite:FlxSprite;
	public var height:Float = 0;
	public var renderedHeight:Float = -1;
	public var bottom:Float = 0;
	public var life:Float = 0;

	public function new(sprite:FlxSprite)
	{
		this.sprite = sprite;
	}
}
