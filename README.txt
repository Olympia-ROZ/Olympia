Olympia 1.0.4 | RO 樂園果凍生命體 AI | 2026-12-29

主動狩獵保留護衛；換圖、瞬移後記住模式；善變與祈福獨立冷卻；瞬移後重新索敵，重載後自動善變等待 2.85 秒。171 項離線測試通過，實戰仍待驗證。
Owner protection in active hunting, persistent mode preference, independent skill cooldowns, fresh targeting after teleportation and a 2.85-second automatic Caprice warm-up on reload. All 171 offline checks passed; in-game validation is pending.

完整繁體中文安裝、設定及問題回報：README.zh-TW.md
Complete English installation, features and troubleshooting: README.en.md
中英文更新紀錄 / Bilingual release history: CHANGELOG.md

快速安裝
1. 關閉遊戲，備份原有 AI\USER_AI 資料夾。
2. 將發布 ZIP 的 AI 資料夾放入遊戲根目錄，確認三個 Lua 檔案都位於 AI\USER_AI。
3. 在遊戲中使用 /hoai 確認啟用使用者自訂 AI，再重新登入或召喚生命體以載入。
4. 還原官方 AI 可用 /hoai 切換；完整還原請關閉遊戲後恢復備份。

安裝檔案
AI\USER_AI\AI.lua
AI\USER_AI\AI_EarlyCombat.lua
AI\USER_AI\AI_ResummonLog.lua

Quick installation
1. Close the game and back up the entire AI\USER_AI folder.
2. Merge the release ZIP's AI folder into your game installation. Place all three listed Lua files directly in AI\USER_AI.
3. Use /hoai to select the game's user-customized AI, then log in again or resummon Vanilmirth to reload it.
4. To roll back, toggle /hoai back to the official AI, or close the game and restore your backup.

模式切換 / Mode switching
預設護衛模式，Alt+T 一次跟隨，0.5 秒內兩次切換主動狩獵，再雙擊切回護衛。兩種模式均護主，選擇可跨圖保存，善變 2.85 秒和祈福 3 秒分開計時。
Bodyguard mode is the default. Use Alt+T once to follow or twice in under 0.5 seconds to toggle active hunting. Both modes protect the owner and the preference persists across map changes. Caprice and Chaotic Blessings have independent 2.85-second and 3-second cooldowns.

LOG 預設關閉 / Diagnostic logs are disabled by default.
