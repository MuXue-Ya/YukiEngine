YukiEngine 电脑版 (Windows 64-bit)
==================================

【运行方法】
1. 将 ZIP 完整解压到一个文件夹（例如 D:\Games\YukiEngine）。
2. 双击文件夹里的 YukiEngine.exe 运行。
   注意：不要只把 YukiEngine.exe 单独复制到桌面运行，旁边的 assets、
   libvlc.dll、plugins 等文件都是必须的。

【安装 MOD】
- 把 mod 解压到本目录下的 mods\ 文件夹中（和安卓版 .YukiEngine/mods 里的结构一样，
  里面通常能看到 pack.json 或 data、images、stages 等文件夹）。
- 启动游戏后在 Mods 菜单里确认对应 mod 已勾选/置顶。
- mod 列表开关文件为本目录下的 modsList.txt。

【操作方式】
- 方向键 / WASD：菜单选择（也可在设置-键位里自定义）
- 方向键 / Enter：打歌按键（默认键位，可在设置里修改）
- Esc / Enter：返回 / 暂停（依当前界面而定）
- 支持手柄与鼠标点击菜单。

【自定义菜单背景】
- 把图片命名为 menu.png，放进本目录下的 backgrounds\ 文件夹即可。

【存档与日志位置】
- 设置与存档（FlxSave）：Windows 系统目录 %APPDATA%\MuXue\YukiEngine
  （即 C:\Users\<你的用户名>\AppData\Roaming\MuXue\YukiEngine）。
- 运行日志：本目录下的 debug\last_run.log。
- 崩溃报告：本目录下的 crash\ 文件夹。

【常见问题】
- 过场视频无法播放：请确认 libvlc.dll、libvlccore.dll 以及 plugins 文件夹都在
  YukiEngine.exe 同级目录（本包已内置 VLC 解码库，无需安装 VLC）。
- 部分魔改 mod 依赖特定引擎函数，本版已兼容常见的 addGlitchEffect / clearEffects
  波浪特效接口；若个别脚本仍提示函数不存在，可看 debug\last_run.log 里的具体报错。
