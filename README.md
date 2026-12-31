# Frosthold（工作标题：霜境）

Frosthold 是一款原创的单机雪地生存城镇游戏，面向桌面电脑。玩法结构参考生存类城镇建设游戏，但名称、美术、文本和数值都是本项目自己的占位内容，不使用原作素材。

当前版本只做单机。联盟、集结、增援、联盟活动和攻击其他玩家暂不在范围内，也不会用电脑对手去模拟这些玩法。

城镇画面是斜视角的 3D 低多边形雪镇。城镇位于峡谷坑底，周围是岩壁边缘，镇内有钓鱼小屋和码头。峡谷边缘仍在按参考图继续打磨，目前还没有做到参考图那种不规则的积雪岩壁。

## 技术栈

- 引擎：Godot 4.8，脚本语言 GDScript
- 渲染：GL Compatibility
- 游戏数据：`data/` 下的 JSON
- 界面语言：简体中文，文案在 `localization/`
- 存档：用户数据目录中的本地 JSON
- 桌面导出：macOS 与 Windows

## 目录

| 路径 | 内容 |
| --- | --- |
| `project.godot` | 工程配置，主场景是 `scenes/main_menu.tscn` |
| `scenes/` | 主菜单、城镇、英雄、部队、世界地图、研习、任务等场景 |
| `src/core/` | 时钟、数据加载、存档、设置、音频、桌面窗口 |
| `src/sim/` | 城镇、英雄、探险、部队、行军、研习、任务、签到、霜灯情报 |
| `src/ui/` | 各界面。城镇 3D 画面在 `src/ui/city_view/` |
| `data/` | 建筑、资源、英雄、部队、研习、任务、天气、世界地图等定义 |
| `assets/kenney/` | Kenney 的 CC0 低多边形模型 |
| `localization/` | 中英文字符串 |
| `tests/` | 各阶段检查和截图脚本 |
| `docs/` | 命名、路线图、美术来源 |
| `export/` | 本地导出产物，不纳入 git |

## 已实现的玩法

- 主菜单：继续游戏、新游戏、设置、退出。
- 城镇生存：食物、木材、燃料、金属四种资源；幸存者；昼夜和暴风雪；暖核供暖与燃料消耗。
- 建筑：建造、升级、给幸存者派工。暖核可以开关，也可以开最大功率。
- 幸存者状态：温度、床位、炊房和食物会影响士气，士气再影响产出。
- 英雄：升级、升星、招募。重复英雄会变成碎片。
- 探险：最多上阵 5 名英雄，前排 2、后排 3，自动战斗，并可领取挂机奖励。已通关的最高关卡每天最多扫荡 5 次。
- 部队：盾营、矛营、弓营分别训练步兵、枪骑兵、射手。兵种分新兵、戍卫、精锐。伤兵在归息所治疗。可训练的部队可以晋升到下一阶。
- 世界地图：派出队伍采集或打野兽，战后生成战报。世界地图保留最近 10 条战报。
- 研习所：发展、经济、战斗三棵科技树。同时只能研究一项，科技等级不能超过研习所等级。
- 任务：章节任务、每日任务、成长目标、霜灯情报。城镇上有短期任务追踪。
- 仓储库：提高全部资源的存储上限。
- 一键派工：把空闲幸存者分配到还没满员的岗位。
- 签到：按本地日历记录连续登录，7 天一轮。
- 第二建造队列：通过研习「并进营造」解锁，两个建造任务可以同时推进。
- 英雄装备：武器、护甲、护符可以升级，提高探险属性，并对出征有少量帮助。
- 新手引导、设置（分辨率、全屏、音量、快捷键）、暂停、倍速、存档备份。

## 建筑

| id | 名称 | 作用 |
| --- | --- | --- |
| `hearth` | 暖核 | 核心供暖建筑 |
| `bunkhouse` | 木屋 | 幸存者住所 |
| `kitchen` | 炊房 | 食物相关 |
| `infirmary_hut` | 药庐 | 治疗幸存者 |
| `lumber_camp` | 伐木场 | 生产木材 |
| `fuel_pit` | 燃料坑 | 生产燃料 |
| `ore_pit` | 矿坑 | 生产金属 |
| `hunting_lodge` | 狩猎屋 | 生产食物 |
| `march_hall` | 行军厅 | 行军相关 |
| `shield_barracks` | 盾营 | 训练步兵 |
| `spear_barracks` | 矛营 | 训练枪骑兵 |
| `bow_barracks` | 弓营 | 训练射手 |
| `rest_ward` | 归息所 | 治疗伤兵 |
| `study_hall` | 研习所 | 研究科技 |
| `storehouse` | 仓储库 | 提高存储上限 |

兵种克制：步兵克枪骑兵，枪骑兵克射手，射手克步兵。

英雄暂用名：岑岳、洛川、栖迟、衡山、朔野、澄音、砺川、照野、疏星。详见 `docs/naming.md`。

## 运行

用 Godot 4.8 打开本目录并运行，或在终端执行：

```sh
/Applications/Godot.app/Contents/MacOS/Godot --path .
```

Windows 上把 Godot 路径换成对应的可执行文件即可。

已导出的桌面包在本地 `export/` 中，不随仓库上传：

- macOS：`export/macos/Frosthold.app`，以及 `export/macos/Frosthold.zip`
- Windows：`export/windows/Frosthold.exe`

## 操作

- 主菜单：继续游戏 / 新游戏 / 设置 / 退出
- 城镇：点击建筑打开面板。空格暂停，Tab 切换速度，Esc 打开菜单
- 鼠标：滚轮或触控板双指捏合缩放（有远近限制），左键拖动或右键/中键拖动平移（有范围限制），悬停会高亮建筑
- 快捷键：H 英雄，G 招募，E 探险，T 部队，W 世界地图，R 研习，Q 任务
- F1 引导，F2 设置，F5 或 Cmd/Ctrl+S 保存，F11 或 Alt+Enter 全屏，Home 重置城镇视角，`+` / `-` 缩放
- 城镇顶栏：英雄 / 招募 / 探险 / 部队 / 世界 / 研习 / 任务
- 关闭窗口时会保存当前游戏

## 存档

- 游戏存档：`user://saves/slot_1.json`，当前存档版本为 4。后续阶段增加的字段是可选的，旧存档会用默认值载入。
- 设置：`user://settings.json`，包括分辨率、全屏、主音量、音乐和音效。
- 上一份完好存档备份：`user://saves/slot_1.backup.json`。存档损坏时会改从备份读取；如果开始新游戏，损坏文件会保留为 `slot_1.broken.json`。
- 新手引导进度存在存档的 `tutorial` 字段中。更早阶段的存档载入后，引导会标记为已完成。

macOS 上 `user://` 对应 `~/Library/Application Support/Godot/app_userdata/Frosthold/`。

## 检查

阶段检查请跑对应的 boot 场景。直接运行 `phase1_check.tscn` 可能无法正常退出。

```sh
G=/Applications/Godot.app/Contents/MacOS/Godot
# 这些检查会写存档。若要避开自己的存档，先把 HOME 指到单独的测试目录。
$G --headless --path . res://tests/phase1_boot.tscn -- --mode=fresh
$G --headless --path . res://tests/phase1_boot.tscn -- --mode=reload
$G --headless --path . res://tests/phase2_boot.tscn
$G --headless --path . res://tests/phase3_boot.tscn
$G --headless --path . res://tests/phase4_boot.tscn
$G --path . res://tests/phase4_visual_boot.tscn
$G --headless --path . res://tests/phase5_boot.tscn
$G --path . res://tests/phase5_visual_boot.tscn
$G --headless --path . res://tests/phase6_boot.tscn
$G --headless --path . res://tests/phase7_boot.tscn
$G --headless --path . res://tests/phase8_boot.tscn
$G --path . res://tests/phase6_visual_boot.tscn
$G --path . res://tests/phase9_visual_boot.tscn
```

## 导出

需要安装 Godot 4.8 的导出模板。产物写到 `export/`，该目录已被 git 忽略。

```sh
G=/Applications/Godot.app/Contents/MacOS/Godot
$G --headless --path . --export-release "macOS" export/macos/Frosthold.zip
$G --headless --path . --export-release "Windows Desktop" export/windows/Frosthold.exe
```

## 音频

音效在启动时由代码合成，见 `src/core/audio_manager.gd`，包括按钮点击、确认、返回和较轻的风声。没有使用第三方音频文件。

## 美术

城镇建筑是本项目用 Godot 基础网格搭建的原创低多边形模型，包括暖核、炊房、伐木场、木屋和兵营等，不是从其他游戏复制的。

部分树木、岩石、木屋配件和道具来自 Kenney 的 CC0 套件，来源记录在 `docs/art-credits.md`。

早期的平面 2D 俯视城镇草稿已经弃用。现在的城镇画面是 3D 斜视角。

## 进度

- 阶段 1：工程骨架、菜单、城镇场景、时钟、数据加载、存档。已完成。
- 阶段 2：城镇生存循环、资源、幸存者、昼夜和暴风雪、建筑升级。已完成。当时城镇还是 2D 俯视。
- 阶段 3：英雄、招募、探险战斗和挂机奖励。已完成。
- 阶段 4：部队、出征、世界地图和战报。已完成。
- 阶段 5：研习、任务和前期节奏。已完成。
- 阶段 6：新手引导、设置、快捷键、生成音效、存档备份、桌面导出。已完成。
- 阶段 7：士气、探险扫荡、部队晋升、霜灯情报、仓储库、一键派工、战报记录。已完成。
- 阶段 8：每日签到、第二建造队列、英雄装备。已完成。
- 之后：城镇改为 3D 斜视角，并放入峡谷。峡谷边缘仍在调整。

暂不做：联盟和其他组队玩法、攻击其他玩家、付费，以及中后期系统。

## 仓库

远程仓库：https://github.com/LiJiaPeng001/whiteout-survival-pc
