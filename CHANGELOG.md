# Olympia — Changelog / 更新紀錄

## v1.0.1 — 2026-12-20

### 繁體中文

本次更新改善果凍轉火、隘口尋路與主人附近卡位。更新方式與 v1.0.0 相同，請關閉遊戲，備份 `AI\USER_AI`，並覆蓋三個 Lua 檔案後重新載入自訂 AI。

- **追擊與轉火。** 每個主人焦點獨立累計實際追擊時間，轉火、手動控制及技能造成的暫停不會將舊目標的時限帶到新目標。連續追擊停滯時仍可優先反擊附近真實威脅。
- **回位。** 追擊主人鎖定的魔物失敗後，果凍在主人附近可先送一次原生跟隨，仍無進展時再走向主人實際座標。改善果凍停在主人兩格、回位狀態遲遲不能解除的情況，同一次失敗路徑的回位及重試均有明確上限。
- **隘口備援。** 合法原生魔物座標仍會立即嘗試移動。該移動確實停滯約 1.05 秒後，若之前已略過原生攻擊尋路，則補送一次直接 `Attack` 探測。未見進展約 350 毫秒後進入原有回位或反擊。有進展時由客戶端繼續尋路，直到近戰或再次停滯。有些隘口仍可能無法通行。
- **指令仲裁。** 手動目標由新可見清單驗證，保留新點選的首次更新寬限。連續跟隨指令以兩次為一組切換。重複已完成的短距跟隨／待命可讓急救取得一次行動機會，之後恢復原控制。全新的地面移動依舊立即執行，因此連續移動仍可能延後急救。同一目標的攻擊點擊可能延續已預約的手動善變。
- **技能與搜尋設定。** 維持普攻優先、自動善變 Lv.5 及 SP ≥ 200，手動／自動善變共用 2.85 秒。主人 HP < 80% 祈福 Lv.3，果凍 HP < 25% 時優先 Lv.4，SP ≥ 40、共用 3 秒。普通掃描維持 334 毫秒，野外、手動、副本及植物排除規則沿用 v1.0.0。
- **診斷。** 選用 LOG 可提供原生攻擊探測及跟隨／精確回位資訊，方便回報停滯問題。

玩家已完成遊戲內可用性確認。獨立離線回歸 631/664 通過，33 項延續已有的測試差異（30 項為早期已調整的行為預期，3 項為既有差異），未新增失敗。新隘口、回位及安全性測試也已通過；客戶端實際尋路與命中仍依地形及遊戲判定。

### English

This update improves target switching, choke-point navigation, and recovery near the owner. Back up `AI\USER_AI`, replace the three Lua files with this release while the game is closed, and reload your custom AI.

- **Pursuit and target switching.** Each owner's target has its own active pursuit timer. Changing targets, manual control or an interrupting skill does not carry an old target's deadline into a new target. Nearby actual threats can take priority during a prolonged stall.
- **Return and recovery.** A failed melee pursuit near the owner can use one native Follow, then one exact-owner-tile Move if progress still stalls. This also improves cases where the return state remains active at two cells from a stationary owner. Each failed route keeps bounded recovery and retry limits.
- **Choke-point fallback.** A legal native monster-tile destination remains immediate. If that walk genuinely stalls for about 1.05 seconds and a native Attack probe was skipped, Olympia tries a single direct `Attack` command. No progress for about 350 ms ends the probe and resumes the existing return/defense logic. Observed movement can continue through the client until melee range or another stall. Some choke points can still be impassable.
- **Command arbitration.** Manual targets are checked against a usable fresh visibility list, with a short grace period for new clicks. Follow mode toggles once per pair of commands. Repeated, already-completed short-distance Follow/Hold commands can yield one action slot to emergency healing and then resume. Fresh ground-move destinations retain immediate priority, so continuous manual movement can still delay healing. Same-target Attack clicks may preserve a pending manual Caprice request.
- **Skill and targeting settings.** Normal attacks remain the default, automatic Caprice remains Lv.5 with SP ≥ 200, and manual/automatic Caprice share a 2.85-second interval. Owner HP < 80% triggers Chaotic Blessings Lv.3, Vanilmirth HP < 25% prioritizes Lv.4, with SP ≥ 40 and a shared 3-second interval. Ordinary actor scanning stays at 334 ms with the same field, manual, dungeon and plant-exclusion rules as v1.0.0.
- **Diagnostics.** The optional combat log includes native Attack probe and Follow/exact-return information for troubleshooting stalled movement.

A player confirmed the version is usable in the game. Independent offline regression testing passed 631/664 cases, with the same 33 historical differences (30 earlier revised behavior expectations and three existing discrepancies) and no newly failing cases. Additional choke-point, recovery and safety tests passed. Actual client pathfinding and attack results remain subject to terrain and game mechanics.

## v1.0.0 — 2026-12-20

### 繁體中文

原始正式發布版。提供普攻優先、共用善變間隔、依 HP 急救、主動／被動模式、野外 12 格主人鎖敵、手動控制、波利村／獸人英雄／古代黃金蟲副本優先級、植物／蛋類自動善變排除、快速原生目標格接敵及選用診斷 LOG。原始發布包保留供比較或還原。

### English

The original public release, with normal-attack-first combat, a shared Caprice interval, HP-based emergency healing, active/passive modes, 12-cell owner's field targeting, manual control, dungeon priorities for Poring Village/Orc Hero/Ancient Golden Bug, plant/egg automatic-Caprice exclusions, immediate native monster-tile navigation, and optional diagnostics. The original release remains available for comparison or rollback.
