Olympia 1.0.3 | RO 樂園果凍生命體 AI | 2026-12-24

修正獸人副本的薩滿之花因近戰站位判定被略過。花仍以普攻處理。
Fixes Vanilmirth skipping the Orc Hero's Shaman Flower. It uses normal attacks on flowers.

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
預設護衛模式，Alt+T 一次跟隨，0.5 秒內兩次切換主動狩獵，再雙擊切回護衛。兩種模式共用技能冷卻。
Bodyguard mode is the default. Use Alt+T once to follow, or twice in under 0.5 seconds to toggle active hunting and back. Both modes share skill cooldowns.

LOG 預設關閉 / Diagnostic logs are disabled by default.
