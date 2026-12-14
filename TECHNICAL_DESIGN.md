# 技術設計

## 平台
- Godot 4.7.2-stable，GDScript，Compatibility 渲染器（WebGL 2），Web 匯出 **單執行緒**（不需 COOP/COEP，GitHub Pages 可直接執行）。
- 自訂 HTML 外殼 `web/shell.html`：中文載入畫面、`viewport-fit=cover` 與安全區域 CSS 變數、直向提示、WebGL 失敗與 context lost 訊息。
- 存檔：`user://save.json`（Web 上為 IndexedDB）並同步寫入 `localStorage["spike_rise_save_v1"]`，讀取時取較新的一份。

## 目錄
```
scripts/core/   vb.gd（常數、球體物理、彈道求解）game.gd（輸入、畫面切換、獎勵）sfx.gd debug_shots.gd
scripts/data/   db.gd（球隊、技能、難度、成就資料）save.gd career.gd player_data.gd team_data.gd
scripts/match/  match.gd（比賽狀態機與規則）ball.gd athlete.gd team_ai.gd match_team.gd arena.gd camera_rig.gd drills.gd
scripts/ui/     ui_kit.gd touch_controls.gd match_screen.gd menu_backdrop.gd screens/*.gd
tests/          logic_test（規則單元測試）sim_runner（自動對戰）compile_check web/smoke.mjs（Playwright）
tools/          check.sh sim.sh build_web.sh build_font.py gen_audio.py
```

## 座標
X 為球場左右（邊線 ±4.5 m），Z 為長邊（網在 z=0，端線 ±9 m），主隊在 z>0。
球隊相對座標 (lx, d)：lx 為面向網時的右方，d 為離網距離，`VB.court_to_world` 轉換。

## 模擬
- 固定步長 1/120 秒（`VB.SIM_DT`），比賽邏輯與畫面分離；`Match.step()` 可在無畫面模式下以任意速度執行（自動測試用）。
- 球：重力 + 二次阻力（DRAG_K）+ 馬格努斯力（MAGNUS_K）+ 飄球的正弦側向力；`VB.simulate` 預測路徑，AI 與落點標記都用它。
  `solve_apex`（指定最高點，舉球 / 傳球）、`solve_speed`（指定球速並保證過網高度，扣球 / 發球）。碰網、網帶、標竿、地板各自處理。
- 規劃：每次觸球後 `replan()` 找出接球隊與第幾觸，`_find_contact` 沿預測路徑找每位球員能最早、最舒服到達的擊球點（必要時撲救），
  計分最低者接球。舉球後指定攻擊手的助跑與起跳時間；對手同時計算攔網人選與防守站位（`TeamAI.read_attack`）。
- 品質模型：每次觸球的品質 = 基礎 + 能力 × 難度係數 − 來球難度 + 時機修正 + 雜訊；品質決定下一顆球的偏差。
- 玩家：玩家球隊與 AI 共用同一套規劃，只是由玩家按鍵決定擊球時機與方向（`human` 旗標）。測試時以「時機機器人」模擬玩家。
- 熱血與必殺技：`Match.spirit / armed / combos`。`human_arm()` 進入準備，`_try_special(t, a, kind)` 在發球、接球、舉球、
  扣球、攔網、二次球時消耗並發出 `special` 事件；`_try_combo` 在舉球時檢查舉球員＋攻手的組合技。效果是乘在原本公式上
  （球速、精準、攔死率、一傳難度、跳過讀攔），所以 AI 與玩家共用。等級：`PlayerData.sp_lv`、`Save.data["combos"]`。
- 立繪：`tools/portrait/make_portraits.py` 以 SVG 畫出分層的動漫風半身像（後髮、皮膚、球衣、滾邊、眼白、虹膜、五官、高光、前髮），
  用開源的 resvg 轉成淺灰 PNG（`assets/portraits/`）；`Portrait` 在遊戲中依膚色、髮型 / 髮色、隊服顏色用 Modulate 上色並加上背號。
  放一張 `assets/portraits/custom/<球員 id>.png` 就會改用手繪立繪。`CutIn` 是大招跳出動畫（Tween 式的逐格位移與色帶繪製）。
- 姿勢保護：`Athlete._leg_depth` 依髖 / 膝角度算出腳底深度，站立姿勢時骨盆不會低到讓腳穿過地板。

## 畫面
- 球員為程序生成的膠囊 / 方塊人體，有姿勢系統（跑、滑步、接、舉、扣、攔、撲、慶祝），球衣顏色與背號。
- 觀眾用 MultiMesh + shader 動畫；畫質設定「流暢」關閉 MSAA、3D 解析度 0.85，「高畫質」開啟光暈與陰影。
- 中文字型為 Noto Sans TC 子集（只含遊戲用到的字），由 `tools/build_font.py` 掃描原始碼產生；`build_web.sh` 每次匯出前重建。

## 輸入
鍵盤 / 手把 / 滑鼠（InputMap 在 `game.gd` 建立），觸控用 `TouchControls`（多點觸控：左半邊浮動搖桿 + 右側按鍵）。
偵測到觸控螢幕（或第一次觸控事件）就顯示觸控介面並忽略模擬滑鼠事件。
