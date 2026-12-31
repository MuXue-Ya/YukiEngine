package ui.md3;

import flixel.FlxSprite;
import flixel.addons.ui.FlxUICheckBox;
import flixel.addons.ui.FlxUIDropDownMenu;
import flixel.addons.ui.FlxUIGroup;
import flixel.addons.ui.FlxInputText;
import flixel.addons.ui.FlxUIInputText;
import flixel.addons.ui.FlxUINumericStepper;
import flixel.addons.ui.FlxUISlider;
import flixel.addons.ui.FlxUITabMenu;
import flixel.addons.ui.FlxUIButton;
import flixel.addons.ui.FlxUI9SliceSprite;
import flixel.addons.ui.FlxUITypedButton;
import flixel.text.FlxText;
import flixel.util.FlxColor;
import flixel.ui.FlxButton;
import openfl.display.BitmapData;
import openfl.display.Shape;
import openfl.geom.Rectangle;

/** Material 3 styling for existing FlxUI editor controls. */
class MD3EditorSkin
{
	static inline var FONT:String = 'zhongwen.ttf';

	/** Keep the stock FlxUI event graph and callbacks; only replace presentation. */
	public static function styleTabMenu(menu:FlxUITabMenu):Void
	{
		if (menu == null) return;
		var w:Float = menu.width;
		var h:Float = menu.getBack().height;
		var r:Int = Std.int(Math.min(MD3Theme.CORNER_MD, Math.min(w, h) / 2));
		var skinId:String = 'md3_editor_bg_' + Std.int(w) + 'x' + Std.int(h) + '_' + r;
		var skin = new FlxUI9SliceSprite(0, 0, MD3Rounded.createBitmap(w, h, r), new Rectangle(0, 0, w, h), [r, r, Std.int(w) - r, Std.int(h) - r],
			FlxUI9SliceSprite.TILE_NONE, false, skinId);
		skin.color = MD3Theme.surfaceContainer;
		menu.replaceBack(skin);
		// FlxUITabMenu.replaceBack 只替换 members，不同步私有 _back；之后 stackTabs 会把已销毁的旧背景重新加回成员并触发空帧崩溃
		@:privateAccess menu._back = skin;
		// 编辑器面板叠在手绘背景上, 半透明会透出底图看起来像错位 —— 保持不透明
		skin.alpha = 1.0;

		for (i in 0...menu.numTabs)
		{
			var tab:FlxUIButton = cast menu.getTab(null, i);
			if (tab != null) styleTab(tab, w / Math.max(1, menu.numTabs));
		}

		for (i in 0...menu.numTabs)
		{
			var tabGroup = menu.getTabGroup(null, i);
			if (tabGroup != null)
				for (child in tabGroup.members)
					if (child != null) styleNode(child);
		}
	}

	public static function styleNode(node:FlxSprite):Void
	{
		if (node == null) return;
		if (Std.isOfType(node, FlxUIInputText))
			styleInput(cast node);
		else if (Std.isOfType(node, FlxInputText))
			styleRawInput(cast node);
		else if (Std.isOfType(node, FlxUICheckBox))
			styleCheckBox(cast node);
		else if (Std.isOfType(node, FlxUINumericStepper))
			styleStepper(cast node);
		else if (Std.isOfType(node, FlxUIDropDownMenu))
			styleDropDown(cast node);
		else if (Std.isOfType(node, FlxUISlider))
			styleSlider(cast node);
		else if (Std.isOfType(node, FlxButton))
			styleButton(cast node);
		else if (Std.isOfType(node, FlxUIButton))
			styleUIButton(cast node);
		else if (Std.isOfType(node, FlxUIGroup))
		{
			var group:FlxUIGroup = cast node;
			for (child in group.members)
				if (child != null) styleNode(child);
		}
		else if (Std.isOfType(node, FlxText))
			styleText(cast node, MD3Theme.onSurfaceVariant, 13);
	}

	public static function styleText(text:FlxText, ?color:Int, size:Int = 14):Void
	{
		if (color == null) color = MD3Theme.onSurface;
		text.font = Paths.font(FONT);
		text.size = size;
		text.color = color;
	}

	static function styleInput(input:FlxUIInputText):Void
	{
		styleRawInput(input);
	}

	static function styleRawInput(input:FlxInputText):Void
	{
		input.background = true;
		input.backgroundColor = MD3Theme.surfaceBright;
		input.fieldBorderColor = MD3Theme.outlineVariant;
		input.fieldBorderThickness = 1;
		input.color = MD3Theme.onSurface;
		input.caretColor = MD3Theme.primary;
		input.font = Paths.font(FONT);
		input.size = 14;
	}

	static function styleCheckBox(check:FlxUICheckBox):Void
	{
		if (check.box != null)
		{
			check.box.pixels = checkboxBitmap();
			check.box.setGraphicSize(16, 16);
			check.box.updateHitbox();
			check.box.color = MD3Theme.outline;
		}
		if (check.mark != null)
		{
			check.mark.color = MD3Theme.primary;
			check.mark.setGraphicSize(12, 12);
			check.mark.updateHitbox();
		}
		if (check.button != null && check.button.label != null)
			styleText(check.button.label, MD3Theme.onSurface, 13);
	}

	static function styleStepper(stepper:FlxUINumericStepper):Void
	{
		for (child in stepper.members)
		{
			if (child == null) continue;
			if (Std.isOfType(child, FlxInputText)) styleRawInput(cast child);
			else if (Std.isOfType(child, FlxUITypedButton))
			{
				var button:FlxUITypedButton<FlxSprite> = cast child;
				button.color = MD3Theme.primaryContainer;
				if (button.label != null) button.label.color = MD3Theme.onPrimaryContainer;
			}
		}
	}

	static function styleDropDown(drop:FlxUIDropDownMenu):Void
	{
		if (drop.header != null)
		{
			var back:FlxSprite = drop.header.background;
			if (back != null)
			{
				back.pixels = MD3Rounded.createBitmap(back.width, back.height, 8);
				back.color = MD3Theme.surfaceBright;
			}
			if (drop.header.text != null) styleText(drop.header.text, MD3Theme.onSurface, 13);
			if (drop.header.button != null) drop.header.button.color = MD3Theme.primaryContainer;
		}
		if (drop.dropPanel != null)
		{
			drop.dropPanel.pixels = MD3Rounded.createBitmap(drop.dropPanel.width, drop.dropPanel.height, 8);
			drop.dropPanel.color = MD3Theme.surfaceContainerHigh;
		}
		for (item in drop.list)
			if (item != null) styleUIButton(item);
	}

	static function styleSlider(slider:FlxUISlider):Void
	{
		if (slider.body != null) slider.body.color = MD3Theme.outlineVariant;
		if (slider.handle != null) slider.handle.color = MD3Theme.primary;
		if (slider.nameLabel != null) styleText(slider.nameLabel, MD3Theme.onSurface, 13);
		if (slider.minLabel != null) styleText(slider.minLabel, MD3Theme.onSurfaceVariant, 11);
		if (slider.maxLabel != null) styleText(slider.maxLabel, MD3Theme.onSurfaceVariant, 11);
		if (slider.valueLabel != null) styleText(slider.valueLabel, MD3Theme.primary, 12);
	}

	static function styleTab(tab:FlxUIButton, width:Float):Void
	{
		var w:Int = Std.int(Math.max(64, width));
		var h:Int = Std.int(Math.max(28, tab.height));
		var r:Int = Std.int(Math.min(12, h / 2));
		var colors:Array<Int> = [MD3Theme.surfaceContainerHigh, MD3Theme.secondaryContainer, MD3Theme.surfaceDim,
			MD3Theme.primaryContainer, MD3Theme.primaryContainer, MD3Theme.primary];
		tab.loadGraphic(stateSheet(w, h, r, colors), true, w, h);
		tab.animation.destroyAnimations();
		tab.animation.add('normal', [0]);
		tab.animation.add('highlight', [1]);
		tab.animation.add('pressed', [2]);
		tab.animation.add('normal_toggled', [3]);
		tab.animation.add('highlight_toggled', [4]);
		tab.animation.add('pressed_toggled', [5]);
		tab.updateStatusAnimation();
		tab.color = FlxColor.WHITE;
		tab.up_color = MD3Theme.onSurfaceVariant;
		tab.over_color = MD3Theme.onSurface;
		tab.down_color = MD3Theme.onPrimary;
		tab.up_toggle_color = MD3Theme.onPrimaryContainer;
		tab.over_toggle_color = MD3Theme.onPrimaryContainer;
		tab.down_toggle_color = MD3Theme.onPrimary;
		if (tab.label != null) styleText(tab.label, MD3Theme.onSurfaceVariant, 13);
		if (tab.toggle_label != null && Std.isOfType(tab.toggle_label, FlxText))
			styleText(cast tab.toggle_label, MD3Theme.onPrimaryContainer, 13);
	}

	static function styleUIButton(button:FlxUIButton):Void
	{
		var w:Int = Std.int(Math.max(80, button.width));
		var h:Int = Std.int(Math.max(26, button.height));
		var r:Int = Std.int(Math.min(10, h / 2));
		var colors:Array<Int> = [MD3Theme.primaryContainer, MD3Theme.secondaryContainer, MD3Theme.primary];
		button.loadGraphic(stateSheet(w, h, r, colors), true, w, h);
		button.animation.destroyAnimations();
		button.animation.add('normal', [0]);
		button.animation.add('highlight', [1]);
		button.animation.add('pressed', [2]);
		button.updateStatusAnimation();
		button.color = FlxColor.WHITE;
		button.up_color = MD3Theme.onPrimaryContainer;
		button.over_color = MD3Theme.onSecondaryContainer;
		button.down_color = MD3Theme.onPrimary;
		if (button.label != null) styleText(button.label, MD3Theme.onPrimaryContainer, 13);
	}

	static function checkboxBitmap():BitmapData
	{
		var size:Int = 16;
		var bmp = new BitmapData(size, size, true, 0x00000000);
		var shape = new Shape();
		shape.graphics.lineStyle(1.5, 0xFFFFFF, 1);
		shape.graphics.drawRoundRect(1, 1, size - 2, size - 2, 5, 5);
		bmp.draw(shape, null, null, null, null, true);
		return bmp;
	}

	static function styleButton(button:FlxButton):Void
	{
		var w:Int = Std.int(Math.max(24, button.width));
		var h:Int = Std.int(Math.max(26, button.height));
		var r:Int = Std.int(Math.min(10, h / 2));
		var bmp = new BitmapData(w, h * 3, true, 0x00000000);
		var shape = new Shape();
		var colors:Array<Int> = [MD3Theme.primaryContainer, MD3Theme.secondaryContainer, MD3Theme.primary];
		for (i in 0...colors.length)
		{
			shape.graphics.beginFill(colors[i], 1);
			shape.graphics.drawRoundRect(0, i * h, w, h, r * 2, r * 2);
			shape.graphics.endFill();
		}
		bmp.draw(shape, null, null, null, null, true);
		button.loadGraphic(bmp, true, w, h);
		button.label.color = MD3Theme.onPrimaryContainer;
		button.label.font = Paths.font(FONT);
		button.label.size = 13;
	}

	static function stateSheet(w:Int, h:Int, r:Int, colors:Array<Int>):BitmapData
	{
		var bmp = new BitmapData(w, h * colors.length, true, 0x00000000);
		var shape = new Shape();
		for (i in 0...colors.length)
		{
			shape.graphics.beginFill(colors[i], 1);
			shape.graphics.drawRoundRect(0, i * h, w, h, r * 2, r * 2);
			shape.graphics.endFill();
		}
		bmp.draw(shape, null, null, null, null, true);
		return bmp;
	}

}
