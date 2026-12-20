# Olympia v1.0.2 — 護衛模式 / Bodyguard mode

2026-12-21

## 繁體中文

**[直接下載 v1.0.2 ZIP](https://github.com/Olympia-ROZ/Olympia/releases/download/v1.0.2/Olympia-1.0.2-ROZ-20261221.zip)**

### 安裝

1. 關閉遊戲，完整備份 `AI\USER_AI` 資料夾。
2. 將 ZIP 內的 `AI` 資料夾放進遊戲根目錄，覆蓋三個 Lua 檔案。
3. 使用 `/hoai` 確認啟用自訂 AI，重新登入或召喚生命體以載入。

### 本次更新

- **預設護衛模式**：果凍優先攻擊正在鎖定主人的魔物，以普攻嘗試吸引仇恨。沒有受到攻擊時，會協助主人目前的目標、反擊自身威脅並處理副本目標。
- **多魔物護衛**：沒有固定數量上限，仍依有效可見範圍、地形與目標合法性選敵。持續鎖定主人的目標累積約 3 秒有效近戰護衛時間後，其他合格攻擊者可接替。目標轉向果凍的實際效果依遊戲判定。
- **兩種獨立模式**：`Alt+T` 一次跟隨，遊戲於不到 0.5 秒內收到兩次跟隨指令則切換主動狩獵，再雙擊切回護衛。主動模式優先與主人集火，也可搜尋未交戰的合法魔物。重新載入 AI 時回到護衛模式。
- **技能循環共用**：修正護衛期間阻礙善變的問題，接敵先普攻，善變施放後接回普攻。善變 Lv.5、2.85 秒間隔與 SP ≥ 200 保留，主人 HP < 80% 祈福 Lv.3、果凍 HP < 25% 優先祈福 Lv.4、SP ≥ 40、3 秒共用間隔。副本花、卵及植物排除規則沿用。
- **切換與診斷**：切換模式清除舊目標和追擊進度，保留技能冷卻及已失敗路徑紀錄。選用 LOG 新增 `mode_switch` 事件，常規掃描維持約 334 毫秒。問題回報請附上當時模式及 `AI\USER_AI` 內的 `.tsv` 記錄，完整方式見 README。

本版已完成 86/86 項離線專項測試與兩種模式的歷史回歸對照，安裝於開發端。實際仇恨轉移、複雜地形及長時間掛機仍待遊戲實測回報。v1.0.0 與 v1.0.1 原始發布包均保留供還原。

## English

**[Direct download v1.0.2 ZIP](https://github.com/Olympia-ROZ/Olympia/releases/download/v1.0.2/Olympia-1.0.2-ROZ-20261221.zip)**

### Installation

1. Close the game and back up the entire `AI\USER_AI` folder.
2. Merge the ZIP's `AI` folder into the game directory, replacing the three Lua files.
3. Use `/hoai` to select the custom AI, then log in again or resummon Vanilmirth to reload it.

### Changes

- **Bodyguard by default.** Vanilmirth prioritizes monsters currently targeting its owner and attempts to draw their aggro through normal attacks. When there are no owner threats, it can assist the owner's selected target, retaliate against its own attackers and handle dungeon objectives.
- **Multiple threats.** No fixed target count cap. Visibility, range, terrain and target eligibility still apply. After about three seconds of accumulated in-melee guarding time on a persistent threat, another eligible attacker can take a turn. Aggro transfer depends on actual game behavior.
- **Separate hunting and bodyguard modes.** Press `Alt+T` once to follow or twice in under 0.5 seconds to toggle active hunting. Double-press again to return to bodyguard. Active hunting prioritizes the owner's focus and can also seek eligible neutral monsters. Reloading the AI defaults to bodyguard.
- **Shared skill cycle.** Restores normal Caprice cycling during guard combat, with normal attacks before and after skills. Caprice Lv.5 retains the 2.85-second interval and SP ≥ 200. Chaotic Blessings remains Lv.3 when owner HP < 80%, Lv.4 priority when Vanilmirth HP < 25%, with SP ≥ 40 and a shared 3-second interval. Dungeon flower/egg and plant exclusions remain in effect.
- **Switching and diagnostics.** Mode changes clear the old target and pursuit while keeping skill cooldowns and failed route records. Optional logging now includes `mode_switch`; actor scans remain approximately 334 ms. For issues, include the current mode and the `.tsv` logs in `AI\USER_AI` as detailed in the README.

Passed 86/86 focused offline tests and historical regression comparisons for both modes. Installed on the development host. Actual aggro transfer, complex terrain and prolonged operation require in-game feedback. The original v1.0.0 and v1.0.1 release packages remain available for rollback.
