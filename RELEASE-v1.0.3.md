# Olympia v1.0.3 — 薩滿之花修正 / Shaman Flower fix

2026-12-24

## 繁體中文

[直接下載 v1.0.3 ZIP](https://github.com/Olympia-ROZ/Olympia/releases/download/v1.0.3/Olympia-1.0.3-ROZ-20261224.zip)

- 修正獸人英雄副本的薩滿之花在近戰站位不合格時被略過。果凍優先以普攻清除可接近的花，再回頭打王。
- 若沒有合格站位，果凍會嘗試一次遊戲原生的移動或普攻指令。原地沒有進展時，會接回打王或其他可攻擊的目標。護衛和主動狩獵模式都適用。
- 開啟選用 LOG 後，記錄會保留用於近戰站位判斷的原始座標，供回報使用。

備份 `AI\USER_AI` 後解壓縮 ZIP，將 `AI` 資料夾放入遊戲根目錄。重新登入或重新召喚生命體以載入。護衛仍是預設模式，快速按兩次 `Alt+T` 可切換主動狩獵。舊版保留在 Releases。[v1.0.2 護衛版](https://github.com/Olympia-ROZ/Olympia/releases/tag/v1.0.2)

離線薩滿之花測試 11/11 通過，既有護衛、模式切換和技能測試 86/86 通過。可由原始碼根目錄以 `lua tests/orc_flower.lua` 重跑薩滿之花測試。實際副本仍待遊戲內驗證。

## English

[Direct download v1.0.3 ZIP](https://github.com/Olympia-ROZ/Olympia/releases/download/v1.0.3/Olympia-1.0.3-ROZ-20261224.zip)

- Fixes Vanilmirth skipping the Orc Hero's Shaman Flower when the client supplies no valid adjacent tile. It prioritizes reachable flowers with normal attacks and returns to the boss once the flowers are cleared.
- When no valid tile is available, Vanilmirth makes one native movement or attack attempt. If the approach stalls, it resumes combat with the boss or another eligible target. This applies in bodyguard and active hunting modes.
- Optional diagnostics include the original coordinates the client provides for the melee tile check.

Back up `AI\USER_AI`, then merge the ZIP's `AI` folder into the game directory. Log in again or resummon Vanilmirth to reload the AI. Bodyguard remains the default. Press `Alt+T` twice quickly to switch to active hunting. Previous releases remain available. [v1.0.2 Bodyguard Mode](https://github.com/Olympia-ROZ/Olympia/releases/tag/v1.0.2)

Passed 11/11 offline flower checks and 86/86 existing bodyguard, mode switching and skill checks. Run `lua tests/orc_flower.lua` from the source repository root to reproduce the focused checks. In-game dungeon validation is pending.
