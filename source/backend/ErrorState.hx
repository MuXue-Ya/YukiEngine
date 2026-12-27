package backend;

import flixel.FlxG;
import flixel.FlxSprite;
import flixel.text.FlxText;
import flixel.util.FlxColor;
import flixel.text.FlxText.FlxTextAlign;
import flixel.math.FlxPoint;
import flixel.math.FlxMath;

/**
 * 引擎内自绘报错界面(双端统一): 替代 lime window.alert / 原生弹窗。
 * Windows 下 window.alert 中文会变乱码且只显示一行; 本界面深色面板显示
 * 标题/详情, 长文可滚动; 按钮: [保存日志] [返回主菜单], 右上 X 仅关闭面板。
 * 用法: backend.ErrorReport.show(title, detail) —— 当前场景上以子状态覆盖。
 */
class ErrorState extends MusicBeatSubstate
{
	public static var openNow:Bool = false;

	var titleTxt:FlxText;
	var bodyTxt:FlxText;
	var bodyLabel:FlxText;
	var btnSave:FlxSprite;
	var btnSaveLabel:FlxText;
	var btnMenu:FlxSprite;
	var btnMenuLabel:FlxText;
	var btnClose:FlxSprite;
	var btnCloseLabel:FlxText;
	var saveHint:FlxText;
	var savedPath:String = null;
	var _title:String;
	var _detail:String;
	var _hint:String;
	var _allowReturn:Bool;
	var _baseBodyY:Float = 104;

	public function new(title:String, detail:String, ?hint:String = null, allowReturn:Bool = true)
	{
		super();
		_title = (title != null && title.length > 0) ? title : '出错了 / Error';
		_detail = (detail != null) ? detail : '';
		_hint = hint;
		_allowReturn = allowReturn;
	}

	override function create():Void
	{
		openNow = true;
		var W:Int = FlxG.width;
		var H:Int = FlxG.height;

		var bg:FlxSprite = new FlxSprite().makeGraphic(W, H, 0xE60F1015);
		add(bg);
		var bar:FlxSprite = new FlxSprite(0, 0).makeGraphic(W, 6, 0xFFE04B5C);
		add(bar);

		titleTxt = new FlxText(48, 30, W - 96, _title, 30);
		titleTxt.setFormat(Paths.font('zhongwen.ttf'), 30, 0xFFE04B5C, FlxTextAlign.LEFT);
		add(titleTxt);

		var sep:FlxSprite = new FlxSprite(48, 82).makeGraphic(W - 96, 2, 0xFF3A3A44);
		add(sep);

		var detailAll:String = _detail;
		if (_hint != null && _hint.length > 0) detailAll += '\n\n提示 / Hint: ' + _hint;
		bodyTxt = new FlxText(48, _baseBodyY, W - 96, detailAll, 16);
		bodyTxt.setFormat(Paths.font('zhongwen.ttf'), 16, 0xFFDDDDDD, FlxTextAlign.LEFT);
		bodyTxt.wordWrap = true;
		add(bodyTxt);

		var by:Int = H - 104;
		btnSave = new FlxSprite(48, by).makeGraphic(320, 56, 0xFF2D6CDF);
		btnSaveLabel = new FlxText(48, by, 320, '保存日志 / Save log', 18);
		btnSaveLabel.setFormat(Paths.font('zhongwen.ttf'), 18, 0xFFFFFFFF, FlxTextAlign.CENTER);
		btnSaveLabel.y = by + (56 - btnSaveLabel.height) * 0.5;
		add(btnSave);
		add(btnSaveLabel);

		btnMenu = new FlxSprite(48 + 340, by).makeGraphic(320, 56, 0xFF2A2A33);
		btnMenuLabel = new FlxText(48 + 340, by, 320, '返回主菜单 / Menu', 18);
		btnMenuLabel.setFormat(Paths.font('zhongwen.ttf'), 18, 0xFFFFFFFF, FlxTextAlign.CENTER);
		btnMenuLabel.y = by + (56 - btnMenuLabel.height) * 0.5;
		add(btnMenu);
		add(btnMenuLabel);

		if (_allowReturn)
		{
			var xb:Int = W - 48 - 64;
			btnClose = new FlxSprite(xb, 18).makeGraphic(64, 44, 0xFF44444E);
			btnCloseLabel = new FlxText(xb, 18, 64, 'X', 20);
			btnCloseLabel.setFormat(Paths.font('zhongwen.ttf'), 20, 0xFFCCCCCC, FlxTextAlign.CENTER);
			btnCloseLabel.y = 18 + (44 - btnCloseLabel.height) * 0.5;
			add(btnClose);
			add(btnCloseLabel);
		}

		saveHint = new FlxText(48, by + 62, Std.int(W - 96 - 240), '', 13);
		saveHint.setFormat(Paths.font('zhongwen.ttf'), 13, 0xFF8FD08F, FlxTextAlign.LEFT);
		add(saveHint);

		#if !mobile
		var keysHint:FlxText = new FlxText(0, by + 62, W - 96, 'Enter=保存  Esc=关闭', 13);
		keysHint.setFormat(Paths.font('zhongwen.ttf'), 13, 0xFF6E6E7A, FlxTextAlign.RIGHT);
		add(keysHint);
		#end

		cameras = [FlxG.cameras.list[FlxG.cameras.list.length - 1]];
	}

	override function update(elapsed:Float):Void
	{
		super.update(elapsed);

		// 长文本滚动(滚轮/方向键)
		if (bodyTxt != null)
		{
			var viewH:Float = FlxG.height - _baseBodyY - 140;
			var maxScroll:Float = Math.max(0, bodyTxt.height - viewH);
			if (maxScroll > 0)
			{
				if (FlxG.mouse.wheel != 0) _scrollV += FlxG.mouse.wheel * 24;
				#if !mobile
				if (FlxG.keys.pressed.UP) _scrollV += 260 * elapsed;
				if (FlxG.keys.pressed.DOWN) _scrollV -= 260 * elapsed;
				#end
				_scrollV = FlxMath.bound(_scrollV, -maxScroll, 0);
				bodyTxt.y = _baseBodyY + _scrollV;
			}
		}

		#if !mobile
		if (FlxG.keys.justPressed.ENTER) { doSave(); return; }
		if (FlxG.keys.justPressed.ESCAPE) { closePanel(); return; }
		#end

		if (pressedInside(btnSave)) doSave();
		else if (pressedInside(btnMenu)) doReturn();
		else if (pressedInside(btnClose)) closePanel();
	}

	var _scrollV:Float = 0;

	function doSave():Void
	{
		if (savedPath != null) return;
		try
		{
			var base:String = mobile.backend.StorageSystem.getDirectory();
			var dir:String = haxe.io.Path.join([base, 'debug']);
			if (!sys.FileSystem.exists(dir)) sys.FileSystem.createDirectory(dir);
			var stamp:String = DateTools.format(Date.now(), '%Y-%m-%d_%H%M%S');
			var path:String = haxe.io.Path.join([dir, 'error_' + stamp + '.txt']);
			var sb:StringBuf = new StringBuf();
			sb.add('YukiEngine 报错 / Error report\n');
			sb.add('时间 / Time: ' + Date.now().toString() + '\n');
			sb.add('标题 / Title: ' + _title + '\n\n');
			sb.add('==== 详情 / Detail ====\n');
			sb.add(_detail);
			sb.add('\n\n==== 最近运行日志 / Recent log ====\n');
			sb.add(backend.DebugLog.dump(300));
			sys.io.File.saveContent(path, sb.toString());
			savedPath = path;
			saveHint.text = '已保存 / Saved: ' + path;
			btnSaveLabel.text = '已保存 ✓';
		}
		catch (e:Dynamic)
		{
			saveHint.text = '保存失败 / Save failed: ' + e;
			saveHint.color = 0xFFE04B5C;
		}
	}

	function doReturn():Void
	{
		openNow = false;
		if (FlxG.sound.music != null) FlxG.sound.music.stop();
		MusicBeatState.switchState(new states.TitleState());
	}

	function closePanel():Void
	{
		openNow = false;
		close();
	}

	function pressedInside(b:FlxSprite):Bool
	{
		if (b == null || !b.visible) return false;
		if (FlxG.mouse.justPressed && pointIn(FlxG.mouse.x, FlxG.mouse.y, b)) return true;
		for (touch in FlxG.touches.list)
		{
			if (!touch.justPressed) continue;
			var p:FlxPoint = touch.getScreenPosition();
			if (pointIn(p.x, p.y, b)) return true;
		}
		return false;
	}

	inline function pointIn(x:Float, y:Float, b:FlxSprite):Bool
	{
		return x >= b.x && x <= b.x + b.width && y >= b.y && y <= b.y + b.height;
	}

	override function destroy():Void
	{
		openNow = false;
		super.destroy();
	}
}
