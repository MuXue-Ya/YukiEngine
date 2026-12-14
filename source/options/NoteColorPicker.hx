package options;

/** HSV editing state. RGB is the stored format, but dragging never round-trips through quantized RGB. */
class NoteColorPicker
{
	public var hue(default, null):Float = 0;
	public var saturation(default, null):Float = 0;
	public var brightness(default, null):Float = 1;

	public function new(color:Int) select(color);

	public function select(color:Int):Void
	{
		var r = ((color >>> 16) & 255) / 255.0;
		var g = ((color >>> 8) & 255) / 255.0;
		var b = (color & 255) / 255.0;
		var high = Math.max(r, Math.max(g, b));
		var delta = high - Math.min(r, Math.min(g, b));
		brightness = high;
		saturation = high == 0 ? 0 : delta / high;
		hue = delta == 0 ? 0 : normalize(60 * (high == r ? (g - b) / delta : high == g ? 2 + (b - r) / delta : 4 + (r - g) / delta));
	}

	// Coordinates normalized to the wheel radius. Red is at the top; hue advances clockwise.
	public function pickWheel(x:Float, y:Float):Void
	{
		saturation = clamp(Math.sqrt(x * x + y * y));
		if (saturation > 0) hue = normalize(Math.atan2(x, -y) * 180 / Math.PI);
		// Picking a hue from black should show that hue immediately. Black is still selectable via the slider.
		if (brightness == 0) brightness = 1;
	}

	public function setBrightness(value:Float):Void brightness = clamp(value);
	public function color():Int return rgb(hue, saturation, brightness);

	public static function rgb(h:Float, s:Float, v:Float):Int
	{
		var sector = normalize(h) / 60;
		var c = v * s;
		var x = c * (1 - Math.abs(sector % 2 - 1));
		var m = v - c;
		var r = m;
		var g = m;
		var b = m;
		switch (Std.int(sector))
		{
			case 0: r += c; g += x;
			case 1: r += x; g += c;
			case 2: g += c; b += x;
			case 3: g += x; b += c;
			case 4: r += x; b += c;
			case 5: r += c; b += x;
		}
		return 0xFF000000 | (Math.round(r * 255) << 16) | (Math.round(g * 255) << 8) | Math.round(b * 255);
	}

	public static function parseHex(text:String):Null<Int>
	{
		if (text == null) return null;
		var hex = StringTools.trim(text).toUpperCase();
		if (StringTools.startsWith(hex, '#')) hex = hex.substr(1);
		else if (StringTools.startsWith(hex, '0X')) hex = hex.substr(2);
		if (!~/^[0-9A-F]{6}$/.match(hex)) return null;
		return 0xFF000000 | Std.parseInt('0x' + hex);
	}

	static inline function clamp(v:Float):Float return Math.max(0, Math.min(1, v));
	static inline function normalize(h:Float):Float return (h % 360 + 360) % 360;
}
