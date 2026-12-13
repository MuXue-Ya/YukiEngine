# YukiEngine

> **特别感谢 [SeiunEngine](https://github.com/mohong2/FNF-SeiunEngine) 的作者 mo_hong。**
> 本项目的触控输入（快速轻点不丢、逐触点/逐轨真实按下时刻）与异步判定所用的
> **JudgeClock 锁相环判定钟**，以及 Psych 1.0.4 兼容层的设计思路，均移植或借鉴自 SeiunEngine。
> 没有这份开源实现，这部分不会这么快落地。

**SeiunEngine 仓库：<https://github.com/mohong2/FNF-SeiunEngine>**

> 本项目仓库：<https://github.com/MuXue-Ya/YukiEngine>
> 旧仓库与历史存档：<https://github.com/MuXue-Ya/YukiEngine-Old>

---

YukiEngine 是基于 **Psych Engine 0.7.3** 的个人 Android 移植版，面向手机触屏与中文玩家做了大量改造：
MD3 深色界面、可切换主题、逐触点触控、锁相环判定钟、1.0.x 谱面/脚本兼容、崩溃日志体系。

## 特性

### 界面
- 全界面 **MD3 深色 UI**（主菜单 / 选曲 / 故事 / 模组 / 成就 / 制作组 / 设置 / 暂停 / 标题）
- **主题系统**：猫耳娘紫、墨玉绿、樱粉、深海蓝、琥珀橙，设置里即时切换
- 设置分区：视觉效果 / 游戏玩法 / 图像设置 / **其他（主题 + 兼容模式）**
- 左上 FPS 面板：帧数 / 内存（当前·峰值）/ GC / 版本，全部实时

### 触控与判定
- 触屏使用 **lime 定制 fork 透传的 SDL 时间戳**，按触点记录真实按下时刻
- 快速轻点（按下与松开同帧）不会被吞
- 异步判定走 **JudgeClock 一阶锁相环**：事件时刻直接换算成歌曲时间，平滑混音周期抖动
- 旧的「判定补偿」已移除；判定偏移仍可在设置里微调

### 兼容
- **Psych 0.7.3**：原生行为
- **Psych 1.0.x**：
  - 谱面无 `{"song": {...}}` 外壳、`psych_v1` 归一化音符逆变换、独立 `events.json`
  - 补齐 1.0.4 新增的 12 个 Lua 函数，`version` 回报 `1.0.4`
  - 1.0.4 资源查找顺序（模组优先）、`formatToSongPath` 空白折叠规则、`startTween` 回调 tag
  - 向 Lua 暴露 `compatEngine` 变量
- 设置 → 其他 → **兼容模式：自动 / 0.7.3 / 1.0.4**

### 稳定性与性能
- 崩溃报告：设备 / 内存 / 当前歌曲与谱面进度 / **缺帧精灵清单** / 最近 300 行运行日志
- 运行日志环形缓冲（`debug/last_run.log`），非崩溃退出也留现场
- 空帧精灵兜底、Animate 图集有效性校验、UTF-8 BOM 统一清理
- 窗口化谱面、音符对象池、ASTC 贴图压缩、毛玻璃可关

## 构建

GitHub Actions 自动构建（推送 `master` 触发）：

- 产物：Actions 里的 `YukiEngine-Android`（APK），同时发布到 **`ci-latest` Release** 直链下载
- 直链：`https://github.com/MuXue-Ya/YukiEngine/releases/download/ci-latest/YukiEngine-release.apk`

本地构建（Haxe 4.3.7）：

```sh
haxelib setup .haxelib
haxe -cp ./setup -main Main --interp
haxelib run lime build android -release
```

## 安装

下载 Release 中的 APK 直接安装（Android 8.0+）。首次启动会把数据目录迁移到 `.YukiEngine/`。

## 致谢

- **ShadowMario / Psych Engine**：本项目的上游引擎
- **mo_hong / [SeiunEngine](https://github.com/mohong2/FNF-SeiunEngine)**：触控逻辑、JudgeClock 判定钟、1.0.4 兼容方案
- **sqirra-rng**：崩溃处理器
- **StarNova / Cream.BR**：移动端 Hitbox 基础实现
- **HaxeFlixel / openfl / lime**：运行环境

## 许可

本项目遵循 Apache License 2.0，详见 [LICENSE](LICENSE)。
本项目包含移植自 SeiunEngine 的代码（JudgeClock 判定钟、触控时间戳/快速轻点逻辑、1.0.x 兼容层设计），
按照 Apache-2.0 第 4 条，相关归属与修改说明见 [NOTICE](NOTICE)，移植文件头也带有出处声明。
