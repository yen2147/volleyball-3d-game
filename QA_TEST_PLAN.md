# QA 測試計畫與結果

## 自動測試
| 測試 | 指令 | 驗證內容 |
| --- | --- | --- |
| 編譯檢查 | `./tools/check.sh` | 匯入專案並載入每個腳本，0 失敗才算過 |
| 規則單元測試 | `godot --headless --path . res://tests/logic_test.tscn` | 7 種舉球選擇與方向對應、二次球吊過網、搶接隊友的球、魚躍救球、熱血累積與發動、組合技 / 神之舉球（無攔網）、得分 / 發球權 / 輪轉、24 平與 Deuce、決勝局 15 分、換局換發與輪轉重置、比賽結束、球員升級、存檔 JSON 往返、生涯整季（含季後賽與晉級）、彈道求解與發球過網 |
| 介面流程測試 | `godot --headless --path . -- uitest ui_flow_test` | 從快速比賽、生涯、訓練進入比賽，暫停後「離開比賽」、打完比賽後是否回到正確畫面、生涯棄權判負 |
| AI 自動對戰 | `./tools/sim.sh <場數> <主難度> <客難度> <分數> <主隊> <客隊> [機器人σ]` | 整場比賽跑完、各種得分方式比例、平均觸球數、傳舉品質；給第 7 個參數時主隊由「時機機器人」模擬玩家操作（σ 為按鍵時機誤差秒數）；環境變數 `SIM_CONTROL=<0-5>` 讓機器人只操控該先發位置的球員（並印出舉給玩家的比例）；`SIM_QDBG=1` 列出沒被攻擊的快攻後續 |
| 立繪產生 | `python3 tools/portrait/make_portraits.py`（需 `pip install resvg-py`） | 重新產生 assets/portraits 的分層 PNG |
| 開發截圖 | `xvfb-run godot --rendering-driver opengl3 --path . -- uitest pose_shot|growth_shot|special_shot <out>` | 動作姿勢與地板（腳不穿地）、球員養成各分頁與組合技立繪動畫、比賽中必殺技立繪跳出 |
| 舉球選單截圖 | `xvfb-run godot --rendering-driver opengl3 --path . -- uitest set_menu_shot <png> [touch]` | 舉球訓練中舉球選單與落點標示 |
| 截圖檢查 | `xvfb-run godot --rendering-driver opengl3 --path . -- shots <dir> match|human|<screen>.gd` | 比賽與每個選單畫面渲染；`SHOT_TOUCH=1` 顯示觸控介面 |
| 瀏覽器煙霧測試 | `node tests/web/smoke.mjs <url> <dir> desktop|iphone`（`STEPS` 環境變數可點擊 / 按鍵 / 手指拖曳 swipe / 截圖） | Web 版載入時間、主控台錯誤、localStorage 存檔、實際點選進入比賽 |

## 最近一次結果（2026-12-13）
- 編譯檢查：0 失敗。規則單元測試：82 通過（含每日任務與主角評價） / 0 失敗（含 7 種舉球都能執行並由正確球員攻擊、方向對應）。介面流程測試：23 通過 / 0 失敗（含開賽前選擇操控球員）（2026-12-14 加入，含一局決勝結算、比賽中沒有選單背景殘留）。
- AI 對 AI（業餘 vs 業餘、25 分、4 場）：殺球約 50%、發球得分約 8%、發球失誤約 9%、攔網得分約 4%，其餘為擊球失誤與犯規；平均每回合 9.5 次觸球；比分接近（多場打到第三局）。
- 職業 / 傳奇對戰：每回合 12～13 次觸球，長回合變多。
- 玩家機器人（σ 0.07 秒）對業餘：互有勝負（1-2、0-2 都是一局之差）；σ 0.12（操作不穩的新手）對新手難度：1 勝 2 負、每局差距 2～5 分。
- Web（Chromium + SwiftShader 軟體渲染）：桌面 1280×720 與 iPhone 橫向 844×390（觸控模擬）都能載入（約 5 秒）、進入比賽、用觸控發球、打完一分、暫停選單可操作，主控台無錯誤，存檔寫入 localStorage。

## 手動檢查清單
- [ ] Mac Safari / Chrome：全螢幕切換、鍵盤與滑鼠、音效在第一次點擊後開始
- [ ] iPhone Safari：橫向、瀏海安全區、觸控搖桿與按鍵同時按、從主畫面啟動、背景回前景後音效
- [ ] 打完一整場生涯比賽並重新整理頁面，確認進度保留

## 未能驗證
- 沒有實體 iPhone 與 Safari / WebKit（容器無法安裝 WebKit），iPhone 只以 Chromium 行動模擬測試；實機效能、Safari 音訊解鎖、iOS 記憶體限制未實測。
- 測試環境為軟體渲染，無法量測真實 GPU 的 FPS。
