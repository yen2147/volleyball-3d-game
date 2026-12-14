# Spike Rise 衝天排球

原創 3D 六人制排球遊戲，以 Godot 4.7 製作，匯出為 WebAssembly，直接在瀏覽器遊玩。
支援 Mac 瀏覽器（鍵盤 + 滑鼠，視窗或全螢幕）與 iPhone Safari（橫向觸控）。進度存在瀏覽器本機。

**線上遊玩：** https://yen2147.github.io/volleyball-3d-game/

## 遊戲內容

- 熱血值、必殺技（每個位置專屬招式）與舉球員 × 攻手的組合技，搭配慢動作與特效。
- 必殺技與升級時的立繪跳出動畫（每位球員依膚色、髮型、隊服自動上色）。
- 球員養成：立繪 / 3D 模型、能力雷達圖、金幣特訓、技能點升級必殺技、解鎖組合技。
- 比賽左下角輪轉圖示、單人操控的主角評價（S/A/B/C）、主畫面每日任務。
- 完整 6 對 6 排球：發球（飄球 / 跳發）、接發、舉球（四種攻擊選擇）、扣球 / 吊球、攔網、防守撲救、輪轉、換發、決勝局。
- 真實的球體物理：重力、空氣阻力、上旋（馬格努斯力）、飄球晃動，球會碰網、擦網、碰標竿、出界。
- 球隊 AI：接發陣型、舉球選擇、讀攔、防守站位、補位，四種難度（新手 / 業餘 / 職業 / 傳奇）。
- 模式：新手教學、訓練中心（6 項訓練與星等）、快速比賽、生涯聯賽（三個等級、例行賽 + 季後賽）、錦標賽（8 隊淘汰）、球隊管理（陣容、訓練、技能、球員市場）、20 項成就。

## 操作

| 動作 | Mac 鍵盤 | iPhone 觸控 |
| --- | --- | --- |
| 移動 / 瞄準 / 選擇攻擊方向 | WASD 或方向鍵 | 左半邊拖曳（浮動搖桿） |
| 擊球（接、舉、扣、發） | J / 空白鍵 / 滑鼠左鍵 | 橘色鍵 |
| 跳躍（扣球起跳、攔網、跳發） | K / Shift / 滑鼠右鍵 | 藍色鍵 |
| 吊球 / 二次球吊過網 | L | 吊球鍵 |
| 魚躍救球 | K（沒有扣球 / 攔網時） | 藍色鍵 |
| 我來接（搶隊友的球） | J | 橘色鍵 |
| 發動必殺技（熱血滿時） | I / U | 「必殺」金色鍵 |
| 暫停 | Esc / P | 右上角暫停鍵 |

接球時看腳下的光圈縮到最小時按擊球，時機越準品質越好；設定裡可開啟「接球輔助」。

## 開發

需要 Godot 4.7.2（`godot` 在 PATH 上）與 Web 匯出範本。

```sh
./tools/check.sh                       # 匯入 + 全部腳本編譯檢查
godot --headless --path . res://tests/logic_test.tscn   # 規則與資料單元測試
./tools/sim.sh 3 1 1 25 academy steel  # AI 對 AI 自動比賽統計
./tools/build_web.sh                   # 重建字型子集 → 匯出到 build/web
node tests/web/smoke.mjs http://localhost:8060/ /tmp/out iphone   # 瀏覽器煙霧測試
```

更多：`GAME_DESIGN.md`、`TECHNICAL_DESIGN.md`、`QA_TEST_PLAN.md`、`DECISIONS.md`、`CURRENT_PROGRESS.md`。

## 授權與素材

程式、3D 模型（程序生成）、立繪（tools/portrait 以程式繪製的 SVG，resvg 轉檔）、貼圖、音效與音樂皆為本專案原創或程式生成。
曙光隊 8 位球員的立繪（assets/portraits/custom）由開源模型 Animagine XL 4.0（CreativeML Open RAIL++-M，可商用）在本機生成，候選原圖在 `portraits-ai` 分支。
字型為 Noto Sans TC（SIL Open Font License 1.1），見 `assets/fonts/OFL.txt`。
