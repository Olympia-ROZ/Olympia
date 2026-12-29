# Olympia v1.0.4 — 瞬移、護衛與技能冷卻 / Teleport, Bodyguard and Skill Cooldowns

## 繁體中文

[直接下載 v1.0.4 ZIP](https://github.com/Olympia-ROZ/Olympia/releases/download/v1.0.4/Olympia-1.0.4-ROZ-20261229.zip)

### 修正與改善

- **主動狩獵也會護衛主人。** 修正切換主動模式後，果凍只狩獵而不優先吸引正在攻擊主人的魔物。兩種模式共用護衛、仇恨目標辨識及輪候機制；主動模式另外允許搜尋中立魔物。切換模式保留技能冷卻與已累積的護衛輪候進度。
- **保留跨地圖的模式選擇。** 解決瞬移、過圖或 AI 重載時回到預設護衛模式的問題。以主人為單位保存已選擇的模式，生命體 ID 變更時仍可恢復。首次使用或沒有有效紀錄時預設護衛。
- **善變與混亂祈福獨立冷卻。** 修正主人或果凍低血量時，自動善變一直被禁止的問題。兩項技能同時就緒時優先祈福；祈福進入 3 秒冷卻後，果凍若 SP ≥ 200，仍可按 2.85 秒間隔施放善變 Lv.5，並在技能之間繼續普攻。祈福仍可使用低於 200 的 SP（最低 40）。
- **瞬移後重新索敵。** 同一個 AI 執行期間偵測到主人座標突然跳躍超過 12 格時，清除舊目標、追擊路徑與索敵快取，重新取得可見魔物清單；兩項技能已知的冷卻時間仍保留。索敵資料取得失敗時暫停自動善變。
- **重載後的善變冷卻保護。** 新 Lua VM 無法得知上一次善變的確切施放時間，因此首次有效戰鬥回合起保守等待 2.85 秒再允許自動善變。期間仍可索敵、移動、普攻、手動善變及緊急祈福，後續技能間隔維持原設定。

### 安裝與操作

關閉所有遊戲視窗，完整備份 `AI/USER_AI`，解壓縮 ZIP 後將 `AI` 資料夾合併進遊戲根目錄，覆蓋三個 Lua 檔案。使用 `/hoai` 確認啟用自訂 AI，重新登入或重新召喚生命體。單次 `Alt+T` 跟隨，500 毫秒內連按兩次切換主動狩獵與護衛模式。已有模式設定的玩家會恢復其有效紀錄。

### 測試與已知限制

171 項離線測試全部通過，涵蓋瞬移、雙技能冷卻、模式記憶、護衛輪候、副本花與蛋優先級及既有戰鬥回歸。已完成開發端安裝檔案核對。原始碼根目錄執行 `lua tests/run_v104.lua` 可重跑本次 34 項專項測試，`lua tests/orc_flower.lua` 可重跑 11 項副本測試。瞬移後表情符號是否完全改善、技能是否命中及仇恨轉移，仍依遊戲判定並待實測確認。新 Lua VM 的祈福仍可即時急救，其上次施放時間無法跨 VM 保留。

[繁體中文完整教學](README.zh-TW.md) · [所有發布版本](https://github.com/Olympia-ROZ/Olympia/releases)

## English

[Direct download v1.0.4 ZIP](https://github.com/Olympia-ROZ/Olympia/releases/download/v1.0.4/Olympia-1.0.4-ROZ-20261229.zip)

### Fixes and improvements

- **Owner protection in active hunting.** Fixes active mode neglecting monsters targeting the owner. Both modes share bodyguard targeting and rotation; active mode also enables neutral-monster hunting. Mode toggles retain skill cooldowns and accumulated guard rotation progress.
- **Mode persistence across map changes.** Fixes the mode reverting to bodyguard after teleporting, changing maps or reloading the AI. The completed selection is stored per owner and can be restored even if the Homunculus actor ID changes. Bodyguard is the default when no valid preference exists.
- **Independent Caprice and Chaotic Blessings cooldowns.** Fixes automatic Caprice staying disabled while either HP threshold remains low. Chaotic Blessings has priority when both skills are due. While it is on its 3-second cooldown, Caprice Lv.5 can continue at its 2.85-second interval with SP ≥ 200, with normal attacks between skills. Healing may use the reserved SP below 200, down to its 40-SP threshold.
- **Fresh targeting after teleportation.** When the owner moves more than 12 cells between callbacks within the same AI instance, Olympia clears the old target, pursuit route and actor cache, then refreshes visible monsters. Both known skill cooldown timestamps are retained. Automatic Caprice is paused when the actor-list refresh fails.
- **Caprice protection after AI reload.** A new Lua VM cannot know the exact previous Caprice timestamp. Automatic Caprice therefore waits up to one 2.85-second interval after the first usable combat callback. Targeting, movement, normal attacks, manual Caprice and emergency healing remain available. The normal skill intervals are unchanged thereafter.

### Installation and controls

Close all game clients and back up `AI/USER_AI`. Merge the ZIP's `AI` folder into the game directory, replacing all three Lua files. Use `/hoai` to select the custom AI and log in again or resummon Vanilmirth. Press `Alt+T` once to follow, or twice within 500 ms to toggle active hunting and bodyguard. An existing valid mode preference is restored.

### Testing and known limitations

All 171 offline checks passed, covering teleportation, independent skill cooldowns, mode persistence, guard rotation, dungeon flower and egg priorities, and existing combat regressions. The development installation has been verified against the tested files. Run `lua tests/run_v104.lua` from the source repository root to reproduce 34 targeted checks, or `lua tests/orc_flower.lua` for 11 dungeon checks. The on-screen emoticon after teleportation, successful skill execution and actual aggro transfer still require in-game verification. Emergency healing remains immediately available in a new Lua VM, whose previous Chaotic Blessings timestamp cannot be carried across the reload.

[English user guide](README.en.md) · [All releases](https://github.com/Olympia-ROZ/Olympia/releases)
