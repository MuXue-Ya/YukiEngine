# YukiEngine

## 致谢

> **特别感谢 [SeiunEngine](https://github.com/mohong2/FNF-SeiunEngine) 的作者 mo_hong。**
> 本项目的触控输入（快速轻点不丢、逐触点/逐轨真实按下时刻）、异步判定所用的
> **JudgeClock 锁相环判定钟**、音符运行期优化思路，以及 Psych 1.0.4 兼容层的设计，
> 均移植或借鉴自 SeiunEngine。没有这份开源实现，这些功能不会这么快落地。
>
> SeiunEngine 仓库：<https://github.com/mohong2/FNF-SeiunEngine>

- **ShadowMario / Psych Engine**：本项目的上游引擎
- **mo_hong / SeiunEngine**：触控逻辑、JudgeClock 判定钟、三版本兼容层、音符与谱面优化思路
- **sqirra-rng**：崩溃处理器
- **StarNova / Cream.BR**：移动端 Hitbox 基础实现
- **HaxeFlixel / OpenFL / Lime**：运行环境
- 感谢所有测试、反馈和提出建议的玩家与群友

## 项目介绍

YukiEngine 是基于 **Psych Engine 0.7.3** 的 FNF 引擎，面向 **Android 触屏**与**中文玩家**做了大量重构，同时提供 **PC 版**。

- 项目仓库：<https://github.com/MuXue-Ya/YukiEngine>
- 旧仓库与历史存档：<https://github.com/MuXue-Ya/YukiEngine-Old>

### 当前特性

- **界面**：全界面 MD3 卡片 UI，主题系统（猫耳娘紫、墨玉绿、樱粉、深海蓝、琥珀橙、猫糖果主题），FPS 面板完整设置，Freeplay 经典双栏 + 贴纸图标，玩法调整卡片网格，暂停菜单高亮，音乐播放器触控按钮。
- **触控与判定**：逐触点真实按下时刻、快速轻点不丢、多指触控、JudgeClock 锁相环判定钟、手机触控桥接。
- **兼容**：Psych 0.7.3 原生、0.6.3 / 1.0.4 兼容模式；1.0.x 谱面格式、Lua 函数、资源查找顺序和启动时序兼容。
- **玩法与脚本**：对手模式、Botplay、练习模式、平滑血条、对手推条倍率、角色残影 GhostTrail、KPS 小键盘、空格动作、打谱与角色编辑器。
- **性能与稳定性**：窗口化谱面、超期行跳过、Turbo 大谱面折叠、音符对象池、安全音符复用缓存、密集段物化预算与判定线硬截止、屏幕外剔除、按轨绘制、移动端软件限帧、崩溃日志与缺帧兜底、`debug/perf_log.md` 逐帧性能诊断。

## 更新时间线

### v1.0 正式版（2026-12-13）

YukiEngine 首个公开里程碑，基于 Psych Engine 0.7.3 的 Android 移植版：

- 三版本兼容层（0.6.3 / 0.7.3 / 1.0.4）：通过脚本 API 指纹、谱面原始 format、血条成员等多条证据判定；支持模组级/歌曲级上下文，进曲后锁定。
- 1.0.4 行为细节：全局/舞台脚本延后到角色和谱面建好后加载，sustain 优先 `-hold` 动画，setHealth 默认值，tween/计时器返回值，鼠标/相机默认参数，`keyJustPressed` 名称 trim，Aseprite/JSON 图集支持。
- 触控与判定：逐触点真实按下时刻、快速轻点不丢、JudgeClock 一阶锁相环判定钟。
- 界面：MD3 深色 UI、五套主题、FPS 面板、设置「其他」区（主题 + 兼容模式）。
- 崩溃处理：自绘崩溃界面（错误、位置、日志路径、GitHub 反馈、返回菜单），崩溃报告含顶层成员、缺帧精灵清单和最近运行日志；`debug/last_run.log` 环形日志。
- 稳定性与性能：缺帧精灵兜底与跳过绘制、窗口化谱面、音符对象池、ASTC 贴图压缩、毛玻璃可关。

### v1.0 → v1.0.1 期间（2026-12-13 ~ 2026-12-23）

- 新增逐帧性能诊断 `debug/perf_log.md`，记录每秒更新/绘制/等待、尖帧、阶段耗时、内存与音画同步。
- 扫描 Lua 脚本字面量图集并在加载阶段预载；Inst 改为后台解码；倒数音效和暂停曲常驻预载。
- 人声看门狗：人声停住或被归零时贴回伴奏并续播。
- 屏幕外音符跳过绘制；FPS 面板、Mod 管理器、触屏音符颜色编辑器升级。
- 版本号统一为 v1.0，新增对手推条；修复回前台帧率从 250 掉到 120、垂直同步被重置。
- APK 显式 v1+v2+v3 重签并校验签名；移除损坏的 Actions artifact 上传通道。
- `v1.0-final` 开发里程碑：MD3 FPS 面板、Mod 管理器、触屏音符颜色编辑器完成。

### v1.0.1（2026-12-23）

- 评分弹出改为常驻精灵原地刷新，删除「连击叠加」设置开关。
- 移植 SeiunEngine 音符管线优化：可见视野物化、超期数据层跳过、存活与每帧生成上限、屏外剔除、按轨分桶绘制。
- 图表编辑器单节渲染上限 1500，避免超大谱面进入编辑器时一次实例化几十万音符。
- 包含此前 master 的 MD3 FPS 面板、Mod 管理器、触屏音符颜色编辑器等改进。

### v1.0.2（2026-12-23）

- 解除连击 9999 上限，连击数字支持 5 位以上。
- 长按链改为分帧生成（单条长按最多 512 段），避免超长 hold 一帧创建几千个 Note。
- Botplay 每帧最多结算 96 个命中，且 Botplay 下不再逐音符播放 hitsound。
- NoteSplash 每帧最多 16 个、同时存活最多 256 个。
- 优化四轨铺满等大量音符场景的卡顿。

### v1.0.3（2026-12-25）

- 超大谱面自动 Turbo 折叠：超过 2 万行时按屏幕像素合并同轨重叠 tap，连击/评价按密度计入。
- 音符运行期优化：快速绘制、对象池、可见范围实例化、轨道缓存、屏外剔除、按轨分桶。
- Botplay 过期音符立即结算，越过受体的普通箭头不再绘制，长按尾段继续裁剪。
- 修复旧式兼容路径（custom_events / custom_notetypes）里长按只有最后一个尾段生成的问题。
- 删除设置里重复的「帧数补偿」选项；回退导致录屏/降帧丢箭头的物化实验。

### v1.0.4（2026-12-28）

- 新增脚本功能区：角色残影 GhostTrail、KPS 统计、空格动作、游玩对手谱面。
- 新增平滑血条、对手推条强度 0–5、时间条渐变；KPS 校准页可拖拽定位。
- GhostTrail 按 doubleNoteFade 语义重写：多残影并存、上一动作、角色身后、hardlight、血条色 +50。
- KPS 面板加入按键高亮和长按拖条，改用判定同源 `holdStates`，支持手机多指。
- 按键设置 MD3 化：卡片行、键位胶囊、改键面板、鼠标点选。
- 自绘崩溃/报错界面：保存日志、返回主菜单、GitHub 反馈；崩溃报告补充顶层成员与缺帧精灵清单。
- 修复外接鼠标和鼠标合成触点、相机重置吞掉转场、`arrowSkin` 漏写 `noteSkins/` 前缀导致黑箭头、对象池颜色未复位。
- APK 显式重签并校验 v1/v2/v3 签名；触摸桥接加固，修复多指/触摸丢失。
- 音频预载、Inst 后台解码、屏幕外音符跳过绘制；回前台恢复帧率和 vsync。

### v1.0.5 重构版（2026-12-30）

**性能与稳定性**

- 安全音符复用缓存：同一图集复用时不再完整重载图集和动画，懒加载缺失动画，并正确恢复第 0 帧、`frameWidth` 缩放、`offsetX` 与长按 `scale.y`；修复复用后箭头缩小、长按分段和跨歌黑块。
- 单帧音符跳过无意义的逐帧动画更新，定位复用轨道 sin/cos，降低密集段音符循环耗时。
- 移动端加入软件限帧，修复设置 250 帧实际跑到 331 帧；帧率上限支持 60–520。
- 密集谱面继续采用窗口化物化、超期行跳过、Turbo 折叠路径、按帧时间缩放生成预算与判定线硬截止。
- PC 版启用性能诊断落盘、纹理回收、加载加速和画质预设。
- KPS 小键盘改为合批 HUD：静态面板、动态数值、高亮合并绘制；拖条进入对象池，修复打开后掉 80 多帧。

**玩法与修复**

- 对手模式重构：左右角色/箭头归属、自动侧 BF 待机、血量显示、死亡判定、对手推条、暂停选中高亮修复。
- 对手推条 x1 具有净推动效果，倍率越高越强；血量夹在 0–2，修复血量无限变成负数导致血条卡满。
- Botplay 长按动画保持；修复 Loading 转场被提前打断、音符黑块/缩小/长按分段、暂停选择无高亮。
- `arrowSkin` 默认皮肤回退修复；Android 鼠标/触控桥接、多指漏按、外部鼠标场景切换修复。

**界面与体验**

- Freeplay 改为经典双栏 + 贴纸徽章图标，带选曲详情、最佳分/ACC 和粉色选中描边。
- 玩法调整改为图标卡片网格；暂停菜单补齐选中描边。
- 音乐播放器新增手机触控按钮（上一首、暂停、下一首、复位、退出）。
- KPS 小键盘重新设计：卡片更紧凑、计数持久化、按键高亮、长按拖条与判定同源；拖条持续上滚、保留历史且不重叠；校准页可拖拽定位。
- 移除没有实际效果的毛玻璃开关；卡片轻微透明；选中项统一粉色描边。
- 猫糖果主题扩展到全部界面；FPS 面板新增内容项、透明度、大小、位置、偏移等设置。
- 全界面统一简洁黑场淡入淡出转场；修复打谱编辑器标签页、触屏滑动菜单、中文字体/输入框绘制。
- 制作组名单将 YukiEngine 制作组置顶：慕雪 → DeepSeek → GPT（GPT 为白色）。

## 下载

- **v1.0.5 发布页**：<https://github.com/MuXue-Ya/YukiEngine/releases/tag/v1.0.5>
- **Android APK**：<https://github.com/MuXue-Ya/YukiEngine/releases/download/v1.0.5/YukiEngine-v1.0.5.apk>
- **PC Windows x64**：<https://github.com/MuXue-Ya/YukiEngine/releases/download/v1.0.5/YukiEngine-PC-Windows-x64.zip>
- **PC 校验文件**：<https://github.com/MuXue-Ya/YukiEngine/releases/download/v1.0.5/YukiEngine-PC-Windows-x64.zip.sha256>
- **最新自动构建**：
  - APK：<https://github.com/MuXue-Ya/YukiEngine/releases/download/ci-latest/YukiEngine-release.apk>
  - PC：<https://github.com/MuXue-Ya/YukiEngine/releases/download/pc-latest/YukiEngine-PC-Windows-x64.zip>

## 安装

- **Android 8.0+**：下载 APK 直接安装；首次启动会把数据目录迁移到 `.YukiEngine/`。
- **PC Windows x64**：解压 ZIP 后运行 `YukiEngine.exe`（不要只复制 exe 单独运行）；mod 放进解压目录下的 `mods/` 文件夹。

## 构建

GitHub Actions 自动构建（推送 `master` / `pc` 分支触发）：

- Android 产物发布到 `ci-latest` Release，同时为每个正式版本创建版本 Release。
- PC 产物发布到 `pc-latest` Release，并随正式版本发布到对应版本 Release。

本地构建（Haxe 4.3.7）：

```sh
haxelib setup .haxelib
haxe -cp ./setup -main Main --interp
haxelib run lime build android -release
```

PC 版构建：

```sh
haxelib install hmm --quiet
haxelib run hmm setup
haxelib run hmm install
haxelib run lime build windows -release
```

## 许可

本项目遵循 Apache License 2.0，详见 [LICENSE](LICENSE)。
本项目包含移植自 SeiunEngine 的代码（JudgeClock 判定钟、触控时间戳/快速轻点逻辑、1.0.x 兼容层设计、音符优化思路等），
按照 Apache-2.0 第 4 条，相关归属与修改说明见 [NOTICE](NOTICE)，移植文件头也带有出处声明。
