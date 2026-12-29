# Olympia — Changelog / 更新紀錄

## v1.0.4 — 2026-12-29

- 主動狩獵模式保留護衛與輪候。Owner protection and guard rotation remain active in hunting mode.
- 按主人保存有效戰鬥模式，瞬移、換圖及重載後恢復。Save mode per owner across teleportation, map changes and AI reloads.
- 善變 2.85 秒及祈福 3 秒獨立冷卻，祈福優先但冷卻期間仍可善變。Independent Caprice and healing cooldowns; due healing has priority without blocking Caprice throughout low HP.
- 瞬移後清舊目標、重掃索敵資料，失敗時暫停自動善變。Clear stale targeting after relocation, refresh the actor list and pause automatic Caprice on a failed refresh.
- 新 Lua VM 首個有效戰鬥回合起保護自動善變 2.85 秒，普攻、跟隨、手動善變及急救維持。New Lua VM waits one 2.85-second interval before automatic Caprice, while basic combat, manual Caprice and emergency healing remain available.
- 171/171 項離線測試通過，實際瞬移表情與仇恨轉移仍待驗證。All 171 offline checks passed; in-game emoticons and actual aggro transfer remain to be verified. [完整發布說明 / Full release notes](RELEASE-v1.0.4.md)

## v1.0.3 — 2026-12-24

- 薩滿之花可見但沒有合格近戰站位時，果凍會有限度地接近或普攻。無進展時會恢復攻擊其他有效目標。選用 LOG 會記下用於判定的原始座標。
- Vanilmirth makes a bounded native approach when a visible Shaman Flower has no accepted melee tile. If it stalls, combat resumes against other eligible targets. Optional diagnostics record the original coordinates returned by the client.
- 離線薩滿之花情境 11/11，既有護衛、模式切換和技能回歸 86/86。實際副本驗證待確認。 Passed 11/11 focused flower checks and 86/86 existing mode, bodyguard and skill checks offline. In-game dungeon validation is pending.

## v1.0.2 — 2026-12-21

### 繁體中文

- **護衛模式預設啟用。** 辨識正鎖定主人的可見魔物，優先接敵並普攻。主人沒有受到攻擊時，果凍仍可以協助主人已鎖定的魔物、反擊自身威脅和執行副本目標。未交戰的中立魔物留待主動狩獵模式處理。
- **多目標護衛。** 沒有固定魔物數量上限，沿用野外 12 格及副本 8 格有效範圍。若目標持續鎖定主人，累積約 3 秒有效近戰護衛時間後可讓其他合格目標接替，之後再輪回。仇恨轉移以遊戲回報的目標變更判定，實際效果取決於遊戲。
- **主動與護衛分離。** 單次 `Alt+T` 為跟隨，不到 0.5 秒的兩次跟隨指令切換模式，每兩次為一組。主動模式可自動狩獵並優先主人已鎖定的魔物。重新載入 AI 時回到護衛模式。
- **共用技能循環。** 護衛也能正常接續普攻與善變，維持善變 Lv.5、2.85 秒、SP ≥ 200、祈福原有血線及 3 秒間隔。切換模式清除舊目標及追擊進度，保留技能冷卻及已失敗路徑的重試紀錄。
- **診斷。** 選用 LOG 增加 `mode_switch` 事件，可確認當時是護衛或主動模式。常規魔物掃描仍約 334 毫秒。

此版完成 86/86 項離線專項測試及兩種模式的歷史回歸對照，已安裝於開發端。實際仇恨轉移、卡位與遊戲長時間運行效果仍待玩家回報。v1.0.0 與 v1.0.1 保留供還原。

### English

- **Bodyguard mode by default.** Prioritizes visible monsters currently targeting the owner and engages them with normal attacks. With no owner threat, Vanilmirth can assist the owner's selected monster, retaliate against its own attackers and handle dungeon objectives. Neutral hunting is available in active mode.
- **Multiple threats.** There is no fixed target count cap. The existing 12-cell field and 8-cell dungeon ranges apply. After about three seconds of accumulated in-melee guarding time without an observed target change, another eligible threat can take a turn. Actual aggro transfer depends on the game.
- **Separate active hunting and bodyguard modes.** Press `Alt+T` once to follow or twice in under 0.5 seconds to toggle modes, one toggle per pair. Active hunting prioritizes the owner's target and can engage neutral monsters. Reloading the AI defaults to bodyguard.
- **Shared combat cycle.** Bodyguard retains normal attacks and Caprice Lv.5, the 2.85-second cooldown and SP ≥ 200, plus the existing HP-based Chaotic Blessings and 3-second interval. Switching mode clears old target and pursuit state while retaining skill cooldowns and consumed path failure budgets.
- **Diagnostics.** Optional logging records a `mode_switch` event identifying the current mode. Regular actor scanning remains approximately 334 ms.

Passed 86/86 focused offline tests and historical regression comparisons for both modes. Installed on the development host. In-game aggro transfer, terrain behavior and prolonged operation remain subject to player testing. v1.0.0 and v1.0.1 remain available for rollback.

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
