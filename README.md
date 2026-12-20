# Olympia v1.0.0 — 原始正式發布 / Original release

2026-12-20 · 原始 R8.7.2（快速原生目標格接敵）版本。

## 繁體中文

RO 樂園的巴尼米樂斯（果凍）及進化型態專用 AI。提供普攻優先、自動善變 Lv.5（SP ≥ 200，與手動善變共用 2.85 秒）、主人 HP < 80% 混亂祈福 Lv.3、果凍 HP < 25% 優先祈福 Lv.4（SP ≥ 40，3 秒共用間隔）。支援主動／被動模式、野外主人鎖敵至 12 格、手動有效目標至 14 格，以及波利村、獸人英雄、古代黃金蟲副本優先級。包含有限次數的原生尋路替代、植物／蛋類自動善變排除與選用 LOG。

安裝時關閉遊戲，備份 `AI\USER_AI`，解壓本版 ZIP 將三個 Lua 檔案放入 `AI\USER_AI`，使用 `/hoai` 確認啟用自訂 AI，再重新登入或召喚生命體。原始 ZIP 包含繁中 README.txt。

此為已完成當時遊戲內可用性確認的原始發布包，保留供玩家比較及還原。複雜地形仍可能卡住；原版 544/577 離線回歸及 36/36 新專項測試的紀錄見 ZIP 內 README.txt。

## English

The original R8.7.2 standalone Vanilmirth AI release for RO 樂園, featuring immediate native monster-tile navigation. It provides normal-attack-first combat, automatic Caprice Lv.5 (SP ≥ 200, shared 2.85-second interval with manual Caprice), owner HP < 80% Chaotic Blessings Lv.3, and Vanilmirth HP < 25% Lv.4 priority (SP ≥ 40, shared 3-second interval). It includes active/passive modes, owner's field targets up to 12 cells, explicit valid manual targets up to 14 cells, dungeon priorities for Poring Village/Orc Hero/Ancient Golden Bug, bounded native path alternatives, plant/egg automatic-Caprice exclusions, and optional logs.

To install, close the game, back up `AI\USER_AI`, and merge the original release ZIP's three Lua files into the game's `AI\USER_AI` folder (`AI.lua`, `AI_EarlyCombat.lua` and `AI_ResummonLog.lua`). Use `/hoai` to select custom AI, then re-login or resummon Vanilmirth. The original ZIP contains the Traditional Chinese README.txt and optional logging marker.

This original release was confirmed usable in the game at the time and is preserved for comparison and rollback. Complex terrain can still stall movement. The original README.txt records 544/577 offline regression cases and 36/36 new focused cases passed.
