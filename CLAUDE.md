# CLAUDE.md — 給 AI 助手的專案說明

Spike Rise 衝天排球：Godot 4.7.2 / GDScript 的 3D 六人制排球網頁遊戲。使用者寫繁體中文，遊戲內文字也全為繁體中文。

## 必讀
- 設計：GAME_DESIGN.md；架構：TECHNICAL_DESIGN.md；測試：QA_TEST_PLAN.md；決策：DECISIONS.md；進度：CURRENT_PROGRESS.md。改動後同步更新相關文件。

## 指令
- `./tools/check.sh` — 編譯檢查（新增 `class_name` 腳本後需要它的 import 步驟）
- `godot --headless --path . res://tests/logic_test.tscn` — 規則單元測試
- `./tools/sim.sh 3 1 1 25 academy steel [σ]` — AI 自動對戰（球隊 id 見 `DB.TEAM_DEFS`，`dawn` 是玩家隊不能用）
- `./tools/build_web.sh` — 重建字型子集並匯出到 build/web（新增任何中文字串後一定要重建，否則 Web 版缺字）
- 部署：把 build/web 內容推到 `gh-pages` 分支根目錄（含 `.nojekyll`）

## 注意
- GDScript 對 Variant 的 `:=` 型別推斷可能是硬錯誤，從 Dictionary 取值請寫明型別。
- Autoload（DB、Save、Sfx、Game）在 `-s` 腳本中不可用，測試請寫成場景。
- 新建 Control 用 `set_anchors_and_offsets_preset`，只設 anchors 會得到 0 大小（觸控介面曾因此不顯示）。
- `Match.step()` 在無畫面模式可直接呼叫；`visual=false` 時會發出 `noplan` / `missinfo` 除錯事件給 sim_runner。
- `Game.start_match` 會把原畫面移出場景樹直到回呼結束；不要只隱藏（3D 背景仍會渲染）。
- 介面流程測試：`godot --headless --path . -- uitest ui_flow_test`。
- 匯出的 pck 檔名含雜湊（build_web.sh 處理），部署時要先清空 gh-pages 舊檔。
- 不要把任何密碼或 Token 寫進 repo。
