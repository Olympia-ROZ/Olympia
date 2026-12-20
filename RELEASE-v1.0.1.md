# Olympia v1.0.1 — 追擊與卡位恢復更新 / Pursuit and terrain recovery update

2026-12-20

## 繁體中文

- 每個主人鎖定目標獨立計算追擊時間，轉火後不再直接沿用舊目標的停滯期限。
- 追擊主人鎖定的魔物失敗後，若果凍在靜止主人附近，可先原生跟隨一次，再嘗試一次走到主人實際座標。改善停在兩格附近而無法解除回位的情況。
- 保留原生魔物格的立即接敵。該移動確實停滯約 1.05 秒且先前尚未使用原生攻擊探測時，追加一次原生 `Attack`，讓客戶端有額外尋路機會。無進展約 350 毫秒後恢復原有回位與反擊；有實際進展時繼續觀察至近戰或再次停滯。
- 改善手動技能可見性驗證、兩次跟隨的模式切換配對，以及重複短距跟隨／待命時的急救優先級。持續送出全新手動移動目的地仍可能延後急救。
- 沿用原本普攻優先、善變 2.85 秒、祈福 3 秒、HP／SP 門檻、野外及副本規則；常規掃描維持 334 毫秒。

下載本版 ZIP，關閉遊戲，備份 `AI\USER_AI`，再覆蓋三個 Lua 檔案。使用 `/hoai` 確認自訂 AI 已啟用並重新載入生命體。完整中英文使用說明及問題回報方式包含於本次文件。

本版已完成遊戲內可用性確認。獨立離線回歸測試 631/664 項通過，33 項延續既有差異（30 項涉及早期已調整的行為預期、3 項為既有差異），未新增失敗。新隘口、回位與安全性測試通過。實際地形仍可能無法通行。

## English

- Each owner's target has its own pursuit timer. Switching targets no longer transfers the old target's stall deadline directly to the new target.
- After a failed pursuit of the owner's selected monster near a stationary owner, Vanilmirth can attempt one native Follow and one exact-owner-tile Move. This also addresses a return state that could remain stuck at two cells from the owner.
- Immediate native monster-tile movement remains. After a genuine 1.05-second stall on that walk, when the Attack probe has not already run, one direct native `Attack` gives the client an additional pathfinding opportunity. About 350 ms without progress resumes the existing return and defense behavior. Observed movement can continue until melee or another stall.
- Improved manual target visibility checks, paired Follow toggling, and emergency healing priority during repeated short-distance Follow/Hold commands. Continuously sending new manual movement destinations can still delay emergency healing.
- Keeps normal-attack-first combat, the 2.85-second Caprice interval, 3-second Chaotic Blessings interval, HP/SP thresholds, field and dungeon rules, and the standard 334 ms actor scan interval.

Download this release ZIP, close the game, back up `AI\USER_AI`, replace the three Lua files, and use `/hoai` to confirm the custom AI is selected. Reload your Homunculus AI. Complete installation and troubleshooting instructions are included in Traditional Chinese and English.

This version has been confirmed usable in the game. Independent offline regression testing passed 631/664 cases, with the same 33 historical differences (30 earlier revised behavior expectations and three existing discrepancies) and no new failing cases. Additional choke-point, recovery and safety tests passed. Actual pathfinding can still fail on certain terrain.
