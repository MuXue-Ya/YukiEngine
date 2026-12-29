package states.editors;

import backend.WeekData;

import objects.Character;

import states.MainMenuState;
import states.FreeplayState;
import ui.md3.MD3Theme;
import ui.md3.MD3Page;
import ui.md3.MD3Rounded;
import mobile.backend.utils.TouchMenuUtil;

class MasterEditorMenu extends MusicBeatState
{
	var options:Array<String> = [
		'Chart Editor',
		'Character Editor',
		'Week Editor',
		'Menu Character Editor',
		'Dialogue Editor',
		'Dialogue Portrait Editor',
		'Note Splash Debug'
	];
	private var grpTexts:FlxTypedGroup<FlxText>;
	private var optionCards:Array<FlxSprite> = [];
	private var headerBack:FlxSprite;
	private var directories:Array<String> = [null];
	private var optionLabels:Array<String> = ['谱面编辑器', '角色编辑器', '周目编辑器', '菜单角色', '对话编辑器', '对话头像编辑器', '音符溅射调试'];

	private var curSelected = 0;
	private var curDirectory = 0;
	private var switching:Bool = false;
	private var directoryTxt:FlxText;
	#if MODS_ALLOWED
	var directoryBG:FlxSprite;
	#end

	override function create()
	{
		FlxG.camera.bgColor = MD3Theme.surface;
		#if DISCORD_ALLOWED
		// Updating Discord Rich Presence
		DiscordClient.changePresence("Editors Main Menu", null);
		#end

		MD3Page.backdrop(this, 0.94);
		MD3Page.ambient(this);
		var header = MD3Page.compactHeader(this, '编辑器');
		headerBack = header.bg;
		MD3Page.card(this, 56, 132, 760, 484, MD3Theme.CORNER_LG, MD3Theme.surfaceContainer, 0.96);

		grpTexts = new FlxTypedGroup<FlxText>();

		for (i in 0...options.length)
		{
			var rowY:Float = 156 + i * 62;
			var rowBg:FlxSprite = new FlxSprite(76, rowY);
			rowBg.pixels = MD3Rounded.createBitmap(720, 52, MD3Theme.CORNER_MD);
			rowBg.color = i == curSelected ? MD3Theme.primaryContainer : MD3Theme.surfaceContainerHigh;
			rowBg.alpha = 0.96;
			rowBg.scrollFactor.set();
			optionCards.push(rowBg);
			add(rowBg);
			var rowText:FlxText = new FlxText(100, rowY + 9, 660, optionLabels[i], 24);
			rowText.setFormat(Paths.font('zhongwen.ttf'), 24, i == curSelected ? MD3Theme.onPrimaryContainer : MD3Theme.onSurface);
			rowText.scrollFactor.set();
			grpTexts.add(rowText);
		}
		add(grpTexts);
		
		#if MODS_ALLOWED
		directoryBG = new FlxSprite(36, FlxG.height - 54);
		directoryBG.pixels = MD3Rounded.createBitmap(FlxG.width - 72, 42, MD3Theme.CORNER_MD);
		directoryBG.color = MD3Theme.primaryContainer;
		directoryBG.alpha = 0.96;
		add(directoryBG);

		directoryTxt = new FlxText(directoryBG.x, directoryBG.y + 4, FlxG.width, '', 32);
		directoryTxt.setFormat(Paths.font("zhongwen.ttf"), 18, MD3Theme.onPrimaryContainer, CENTER);
		directoryTxt.scrollFactor.set();
		add(directoryTxt);
		
		for (folder in Mods.getModDirectories())
		{
			directories.push(folder);
		}

		var found:Int = directories.indexOf(Mods.currentModDirectory);
		if(found > -1) curDirectory = found;
		changeDirectory();
		#end
		changeSelection();
		
		FlxG.mouse.visible = true;
		super.create();
	}

	override function update(elapsed:Float)
	{
		if (controls.UI_UP_P)
		{
			changeSelection(-1);
		}
		if (controls.UI_DOWN_P)
		{
			changeSelection(1);
		}
		#if MODS_ALLOWED
		if(controls.UI_LEFT_P)
		{
			changeDirectory(-1);
		}
		if(controls.UI_RIGHT_P)
		{
			changeDirectory(1);
		}
		#end

		if (controls.BACK)
		{
			MusicBeatState.switchState(new MainMenuState());
		}
		if (FlxG.mouse.overlaps(headerBack) && FlxG.mouse.justPressed)
		{
			MusicBeatState.switchState(new MainMenuState());
			return;
		}

		var clickAccept:Bool = false;
		#if !mobile
		for (i in 0...optionCards.length)
		{
			if (FlxG.mouse.overlaps(optionCards[i]))
			{
				if (curSelected != i) changeSelection(i - curSelected);
				if (FlxG.mouse.justPressed)
				{
					curSelected = i;
					clickAccept = true;
				}
			}
		}
		#else
		for (touch in FlxG.touches.list)
		{
			if (!touch.justPressed) continue;
			if (headerBack != null && touch.x >= headerBack.x && touch.x <= headerBack.x + headerBack.width
				&& touch.y >= headerBack.y && touch.y <= headerBack.y + headerBack.height)
			{
				MusicBeatState.switchState(new MainMenuState());
				return;
			}
			#if MODS_ALLOWED
			if (directoryBG != null && touch.x >= directoryBG.x && touch.x <= directoryBG.x + directoryBG.width
				&& touch.y >= directoryBG.y && touch.y <= directoryBG.y + directoryBG.height)
			{
				changeDirectory(touch.x < FlxG.width * 0.5 ? -1 : 1);
			}
			#end
		}
		TouchMenuUtil.update(optionCards, curSelected,
			function(d:Int) changeSelection(d),
			function(i:Int) { if (i != curSelected) changeSelection(i - curSelected); acceptCurrent(); },
			acceptCurrent);
		#end
		if (controls.ACCEPT || clickAccept)
		{
			acceptCurrent();
		}
		
		for (i in 0...optionCards.length)
		{
			optionCards[i].color = i == curSelected ? MD3Theme.primaryContainer : MD3Theme.surfaceContainerHigh;
			grpTexts.members[i].color = i == curSelected ? MD3Theme.onPrimaryContainer : MD3Theme.onSurface;
		}
		super.update(elapsed);
	}

	function acceptCurrent():Void
	{
		if (switching) return;
		switching = true;
		switch(options[curSelected]) {
			case 'Chart Editor'://felt it would be cool maybe
				LoadingState.loadAndSwitchState(new ChartingState(), false);
			case 'Character Editor':
				LoadingState.loadAndSwitchState(new CharacterEditorState(Character.DEFAULT_CHARACTER, false));
			case 'Week Editor':
				MusicBeatState.switchState(new WeekEditorState());
			case 'Menu Character Editor':
				MusicBeatState.switchState(new MenuCharacterEditorState());
			case 'Dialogue Editor':
				LoadingState.loadAndSwitchState(new DialogueEditorState(), false);
			case 'Dialogue Portrait Editor':
				LoadingState.loadAndSwitchState(new DialogueCharacterEditorState(), false);
			case 'Note Splash Debug':
				MusicBeatState.switchState(new NoteSplashDebugState());
		}
		FlxG.sound.music.volume = 0;
		FreeplayState.destroyFreeplayVocals();
	}

	function changeSelection(change:Int = 0)
	{
		FlxG.sound.play(Paths.sound('scrollMenu'), 0.4);

		curSelected += change;

		if (curSelected < 0)
			curSelected = options.length - 1;
		if (curSelected >= options.length)
			curSelected = 0;
		for (i in 0...optionCards.length)
		{
			optionCards[i].color = i == curSelected ? MD3Theme.primaryContainer : MD3Theme.surfaceContainerHigh;
			grpTexts.members[i].color = i == curSelected ? MD3Theme.onPrimaryContainer : MD3Theme.onSurface;
		}
	}

	#if MODS_ALLOWED
	function changeDirectory(change:Int = 0)
	{
		FlxG.sound.play(Paths.sound('scrollMenu'), 0.4);

		curDirectory += change;

		if(curDirectory < 0)
			curDirectory = directories.length - 1;
		if(curDirectory >= directories.length)
			curDirectory = 0;
	
		WeekData.setDirectoryFromWeek();
		if(directories[curDirectory] == null || directories[curDirectory].length < 1)
			directoryTxt.text = '< No Mod Directory Loaded >';
		else
		{
			Mods.currentModDirectory = directories[curDirectory];
			directoryTxt.text = '< Loaded Mod Directory: ' + Mods.currentModDirectory + ' >';
		}
		directoryTxt.text = directoryTxt.text.toUpperCase();
	}
	#end
}
