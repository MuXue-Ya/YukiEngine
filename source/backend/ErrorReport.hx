package backend;

import flixel.FlxG;

/**
 * 报错面板静态入口: 优先以子状态覆盖当前界面(游戏状态不中断);
 * 同一面板已打开时忽略重复弹出; 无法挂子状态时整页切换兜底。
 */
class ErrorReport
{
	public static function show(title:String, detail:String, ?hint:String = null, allowReturn:Bool = true):Void
	{
		if (backend.ErrorState.openNow) return;
		var sub:backend.ErrorState = new backend.ErrorState(title, detail, hint, allowReturn);
		try
		{
			var st:flixel.FlxState = FlxG.state;
			if (st == null || !st.exists) throw 'no state';
			// 打歌实战中报错先停住更新, 防止面板后面游戏还在跑
			if (states.PlayState.instance != null && !states.PlayState.instance.isDead)
			{
				states.PlayState.instance.persistentUpdate = false;
				states.PlayState.instance.paused = true;
			}
			st.openSubState(sub);
			return;
		}
		catch (e:Dynamic) {}
		try
		{
			FlxG.switchState(sub);
			return;
		}
		catch (e2:Dynamic) {}
		// 最终兜底: 原生弹窗(至少不无声死掉)
		#if android
		mobile.backend.utils.PopUp.showAlert(title, detail);
		#else
		lime.app.Application.current.window.alert(detail, title);
		#end
	}
}
