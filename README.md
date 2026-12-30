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
- City: 暂停 and 速度 buttons, or Space (pause) and Tab (speed)
- Esc or 返回主菜单 returns to the menu and saves
- Closing the window saves the active game

## Saves

- Game save: `user://saves/slot_1.json`
- Settings: `user://settings.json`

On macOS `user://` is `~/Library/Application Support/Godot/app_userdata/Frosthold/`.

## Checks

```sh
G=/Applications/Godot.app/Contents/MacOS/Godot
$G --headless --path . res://tests/phase1_boot.tscn -- --mode=fresh
$G --headless --path . res://tests/phase1_boot.tscn -- --mode=reload
```

## Scope

Single-player only. Alliance, rallies, reinforcements, alliance events and
attacks on other players are out of scope for now.
