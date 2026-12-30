# Frosthold (working title)

Original single-player snow-survival city game for desktop, inspired by the
system structure of survival city-builders. All names, art, text and numbers
are original placeholders. The in-game title "霜境" is a working title.

## Stack

- Godot 4.8 + GDScript
- Game definitions in JSON under `data/`
- Local JSON saves in the user data directory

## Run

Open this folder in Godot 4 and press Run, or from a terminal:

```sh
/Applications/Godot.app/Contents/MacOS/Godot --path .
```

## Controls

- Main menu: 继续游戏 / 新游戏 / 设置 / 退出
- City: click buildings on the 2D top-down map; Space pause, Tab speed, Esc menu
- City top bar: 英雄 / 招募 / 探险 / 部队 / 世界 / 研习 / 任务
- Research (研习所): three trees 发展 / 经济 / 战斗; one research at a time; tech level cannot exceed the study hall level
- Quests: 章节任务, 每日任务 (reset each in-game day), 成长目标; the city shows a short-term tracker
- Heroes: level up with hero XP, star up with shards from duplicate recruitment
- Exploration: place up to 5 heroes (front row 2, back row 3), auto battle, claim idle rewards
- Troops: train infantry / lancer / marksman at three barracks; wounded heal in 归息所
- World map: send marches to gather or fight beasts; battle reports after fights
- Building panel: upgrade/build, assign survivors, hearth on/off and max power
- Closing the window saves the active game

## Saves

- Game save: `user://saves/slot_1.json` (save version 2; phase 3/4/5 add optional sections, older saves load with defaults)
- Settings: `user://settings.json`

On macOS `user://` is `~/Library/Application Support/Godot/app_userdata/Frosthold/`.

## Checks

```sh
G=/Applications/Godot.app/Contents/MacOS/Godot
$G --headless --path . res://tests/phase1_boot.tscn -- --mode=fresh
$G --headless --path . res://tests/phase1_boot.tscn -- --mode=reload
$G --headless --path . res://tests/phase2_boot.tscn
$G --headless --path . res://tests/phase3_boot.tscn
$G --headless --path . res://tests/phase4_boot.tscn
$G --path . res://tests/phase4_visual_boot.tscn
$G --headless --path . res://tests/phase5_boot.tscn
$G --path . res://tests/phase5_visual_boot.tscn
```

## Scope

Single-player only. Alliance, rallies, reinforcements, alliance events and
attacks on other players are out of scope for now.
