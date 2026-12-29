package ui.md3;

import flixel.FlxG;
import flixel.FlxSprite;
import flixel.group.FlxGroup.FlxTypedGroup;
import flixel.text.FlxText;
import flixel.text.FlxText.FlxTextAlign;
import objects.AttachedText;
import options.Option;
import options.OptionNameText;

/** One indexed BaseOptionsMenu row, keeping visual parts and the legacy Option.child together. */
class MD3OptionRow
{
	public var index(default, null):Int;
	public var label(default, null):OptionNameText;
	public var card(default, null):FlxSprite;
	public var toggle(default, null):MD3Switch;
	public var valueText(default, null):FlxText;
	public var legacyValue(default, null):AttachedText;

	public function new(index:Int, option:Option, label:OptionNameText,
		cardLayer:FlxTypedGroup<FlxSprite>, toggleLayer:FlxTypedGroup<MD3Switch>,
		legacyLayer:FlxTypedGroup<AttachedText>, valueLayer:FlxTypedGroup<FlxText>)
	{
		this.index = index;
		this.label = label;

		card = new FlxSprite(40, label.y - 14);
		card.pixels = FrostPanel.skin(FlxG.width - 80, 78, MD3Theme.CORNER_LG);
		card.color = MD3Theme.surfaceContainer;
		card.alpha = FrostPanel.cardAlpha(1);
		cardLayer.add(card);

		if (option.type == 'bool')
		{
			toggle = new MD3Switch(FlxG.width - 132, label.y + 12, Std.string(option.getValue()) == 'true');
			toggle.ID = index;
			toggleLayer.add(toggle);
		}
		else
		{
			label.x -= 80;
			label.startPosition.x -= 80;

			// Existing scripts and Option.text users still get their Alphabet-backed child.
			legacyValue = new AttachedText('' + option.getValue(), label.width + 60);
			legacyValue.sprTracker = label;
			legacyValue.copyAlpha = true;
			legacyValue.ID = index;
			legacyValue.visible = false;
			legacyLayer.add(legacyValue);
			option.child = legacyValue;

			valueText = new FlxText(FlxG.width - 390, label.y, 270, '', 18);
			valueText.setFormat(Paths.font('zhongwen.ttf'), 18, MD3Theme.onSurfaceVariant, FlxTextAlign.RIGHT);
			valueLayer.add(valueText);
		}
	}

	public function setValue(text:String):Void
	{
		if (valueText != null) valueText.text = text == null ? '' : text;
	}

	public function layout(rowY:Float, rowAlpha:Float, selected:Bool):Void
	{
		card.x = 40;
		card.y = rowY - 14;
		card.color = selected ? MD3Theme.primaryContainer : MD3Theme.surfaceContainer;
		card.alpha = FrostPanel.cardAlpha(selected ? 1 : 0.78) * rowAlpha;

		if (toggle != null)
		{
			toggle.x = FlxG.width - 132;
			toggle.y = rowY + 12;
			toggle.alpha = rowAlpha;
		}
		if (valueText != null)
		{
			valueText.x = FlxG.width - 390;
			valueText.y = rowY + (label.height - valueText.height) * 0.5;
			valueText.alpha = rowAlpha;
			valueText.color = selected ? MD3Theme.onPrimaryContainer : MD3Theme.onSurfaceVariant;
		}
	}
}
