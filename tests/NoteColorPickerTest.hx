import options.NoteColorPicker;

// Run from the repository root: sh tests/note-color-picker.sh
class NoteColorPickerTest
{
	static function expect(condition:Bool, name:String):Void
	{
		if (!condition) throw name;
	}

	static function main():Void
	{
		var picker = new NoteColorPicker(0xFF000000);
		expect(picker.color() == 0xFF000000, 'black remains valid');
		picker.pickWheel(Math.sqrt(3) / 2, 0.5);
		expect(picker.color() == 0xFF00FF00, 'wheel picks green from black');
		picker.setBrightness(-1);
		expect(picker.color() == 0xFF000000, 'brightness clamps to black');
		picker.setBrightness(0.5);
		expect(picker.color() == 0xFF008000, 'restoring brightness preserves hue and saturation');
		picker.setBrightness(4);
		expect(picker.color() == 0xFF00FF00, 'brightness caps at one');
		picker.pickWheel(0, 4);
		expect(picker.color() == 0xFF00FFFF, 'drag beyond the wheel clamps to the rim');
		picker.pickWheel(0, 0);
		expect(picker.color() == 0xFFFFFFFF, 'wheel center picks gray or white');
		for (r in 0...16) for (g in 0...16) for (b in 0...16)
		{
			var color = 0xFF000000 | (r * 17 << 16) | (g * 17 << 8) | b * 17;
			picker.select(color);
			expect(picker.color() == color, 'RGB/HSV round trip: ' + StringTools.hex(color, 8));
		}
		for (valid in [' #c24b99 ', '0xC24B99', 'C24B99'])
			expect(NoteColorPicker.parseHex(valid) == 0xFFC24B99, 'hex accepts ' + valid);
		expect(NoteColorPicker.parseHex('#000000') == 0xFF000000, 'black hex is not rejected');
		for (invalid in [null, '', '#FFF', '#12GG00', 'FFC24B99', 'prefix #C24B99'])
			expect(NoteColorPicker.parseHex(invalid) == null, 'hex rejects ' + invalid);
		Sys.println('PASS: 4096 RGB/HSV round trips, black recovery, brightness bounds, and HEX parsing');
	}
}
