# DreamMaker 📖✨

> 視覺化設定故事，AI 自動生成小說

DreamMaker 是一套「**設定器 + 生成器**」的完整創作系統：

- **Web 設定器**（根目錄前端）— 像遊戲一樣，透過選項式操作打造故事章節配置（含配角身分與初始關係設定）
- **PowerShell 生成 Agent**（`story-agent.*.ps1`）— 讀取設定，透過 Codex CLI 依序生成寫作藍圖、章節 Todo、完整小說章節

---

## 🗂 目錄結構

```
DreamMaker/
├── src/                           # React 前端原始碼
├── public/                        # 前端靜態資源
├── package.json                   # 前端指令（npm run dev / build / lint）
├── vite.config.ts                 # Vite 設定
├── story-agent.blueprint.ps1      # 生成 storybook/blueprint.json
├── story-agent.todo.ps1           # 生成 storybook/chapter-todos.json
├── story-agent.chapter.ps1        # 生成單章或全部章節正文 + chapter-memory.json
├── story-agent.all.ps1            # 依序呼叫生成 + 3 輪自動讀者回饋修訂流程
├── story-agent.feedback.ps1       # 生成讀者回饋（revision-round-N/reader-feedback.md）
├── story-agent.revision-plan.ps1  # AI 自主產生修訂計畫 + 一致性風險分析
├── story-agent.revise.ps1         # 依 AI 核准修訂項更新 round-N 藍圖 / Todo / 章節 / 記憶
├── story-agent.resume.ps1         # 從中斷點續跑，略過已完成輸出
├── story-agent.revision.common.ps1 # 修訂流程共用函式
├── shared/story-config/           # 前後端共用資料（JSON 格式）
│   ├── blocks.json                # 事件區塊定義（30+ 個）
│   ├── options.json               # 所有下拉選項（世界觀、角色、基調等）
│   ├── templates.json             # 故事模板定義
│   ├── chapter-positions.json     # 章節定位標籤
│   ├── resources.json             # 角色資源定義
│   └── traits.json                # 性格特質定義
├── docs/
│   ├── story-generator-web.md     # Web 設定器詳細說明
│   └── abo-world.md               # ABO 世界觀說明
└── storybook/                     # 創作工作目錄（執行 Agent 後的輸出）
    ├── story-config.json          # 從 Web 匯出的故事設定
    ├── reader-profiles.json      # 固定五名讀者設定（建立後持續沿用）
    ├── blueprint.json             # AI 產出的章節寫作藍圖
    ├── chapter-todos.json         # AI 產出的各章 Todo List
    ├── chapter-memory.json        # 初稿層的跨章記憶（對應 draft/）
    ├── draft/                     # 第一次生成、尚未經讀者回饋修訂的初稿
    │   ├── chapter-01.md
    │   ├── chapter-02.md
    │   └── ...
    ├── chapters/                  # 目前最新可閱讀版（最新完成修訂輪次會同步到這裡）
    │   ├── chapter-01.md
    │   ├── chapter-02.md
    │   └── ...
    ├── blueprint.round-1~3.json   # 各輪修訂後藍圖
    ├── chapter-todos.round-1~3.json
    ├── chapter-memory.round-1~3.json
    ├── revision-round-1~3/
    │   ├── reader-feedback.md     # 該輪全書讀者回饋
    │   ├── reader-memory.json     # 該輪五名讀者各自的閱讀記憶
    │   ├── revision-plan.json     # 該輪 AI 自主核准 / 拒絕的修訂計畫
    │   ├── consistency-report.json # 修訂前/後一致性檢查
    │   └── chapters/              # 該輪修訂後的完整章節副本
```


---

## 🔄 完整工作流程

```
[1] Web 設定器：打開瀏覽器，視覺化設定故事
       ↓ 匯出 JSON
[2] storybook/story-config.json
       ↓ pwsh -File .\story-agent.blueprint.ps1
[3] storybook/blueprint.json（章節寫作藍圖）
       ↓ pwsh -File .\story-agent.todo.ps1
[4] storybook/chapter-todos.json（各章細部 Todo）
       ↓ pwsh -File .\story-agent.chapter.ps1 all
[5] storybook/draft/chapter-01~N.md（第一次生成的未審查初稿；N 依 chapterCount，預設 12）
       ↓ 內建三輪讀者回饋自動修訂流程（`story-agent.all.ps1` 會自動執行）
[6] storybook/revision-round-N/reader-feedback.md + reader-memory.json（全書讀者回饋 + 五名讀者個別記憶）
       ↓ pwsh -File .\story-agent.revision-plan.ps1 N
[7] storybook/revision-round-N/revision-plan.json（AI 自主核准 / 拒絕）
       ↓ pwsh -File .\story-agent.revise.ps1 N
[8] storybook/chapters/chapter-01~N.md（目前最新修訂版） + storybook/blueprint.round-N.json + chapter-todos.round-N.json + revision-round-N/chapters/
```

### Step 1 — Web 設定器（根目錄）

```bash
npm install
npm run dev
# 開啟 http://localhost:5173
```

完成設定後，點擊「匯出」→「JSON」，將 `story-config.json` 下載至 `storybook/` 目錄。
「⚡ 一鍵生成配置」會以相遇型開場事件錨定第一章，並採較低鉤子密度策略（不強制每章都放章尾鉤子）。

### Step 2-5 — PowerShell Story Agent

**環境需求：**
- PowerShell 7+
- Codex CLI（`codex` 指令可執行）
- 已完成 Codex 登入（例如 `codex login`）
- 可連線到模型服務（`codex exec` 需要網路）

**可選環境變數：**
- `CODEX_CLI_PATH`：指定 Codex CLI 執行檔路徑
- `CODEX_STORY_MODEL`：指定模型（預設 `gpt-5`）

```bash
# 生成章節寫作藍圖（需 storybook/story-config.json）
pwsh -File .\story-agent.blueprint.ps1

# 生成各章 Todo List（需 storybook/blueprint.json）
pwsh -File .\story-agent.todo.ps1

# 生成單一章節初稿（輸出到 storybook/draft/）
pwsh -File .\story-agent.chapter.ps1 1

# 批次生成全部章節初稿（輸出到 storybook/draft/；依 storybook/story-config.json 的 chapterCount，未設定時預設 12 章）
pwsh -File .\story-agent.chapter.ps1 all

# 若前次生成在中途被中斷，可略過已完成章節後續跑
pwsh -File .\story-agent.chapter.ps1 all -SkipExisting

# 一次跑完整流程（blueprint -> todo -> chapter all -> round 1~3 feedback/plan/revise）
pwsh -File .\story-agent.all.ps1

# 從中斷點續跑完整流程（略過已存在的 blueprint / todo / 已完成章節 / 已完成輪次）
pwsh -File .\story-agent.resume.ps1
```

閱讀規則：
- `storybook/draft/`：第一次生成的未審查初稿
- `storybook/chapters/`：目前最新修訂版，平常直接讀這裡

`story-agent.resume.ps1` 適合處理下列情況：
- 故事生成跑到一半被中斷
- Codex CLI 因網路、額度或手動停止而未完成
- 不想重跑已經成功產出的章節或已完成的修訂輪次
### Step 6-8 — 三輪讀者回饋修訂流程（全自動）

這條流程已整合進 `story-agent.all.ps1`，單跑 `all` 就會在故事生成後自動完成最多 3 輪修訂。若要拆開執行，也可以逐輪單獨跑。每一輪都會：
- 先全書重看，生成 `reader-feedback.md` 與 `reader-memory.json`
- 再把自然語言回饋轉成受控的 `revision-plan.json`
- 由 AI 自主判定每個修訂項是 `approved` 或 `rejected`
- 最後依 AI 核准的項目更新該輪藍圖、Todo、章節與記憶

關鍵原則：
- 不能直接把讀者回饋拿去改正文
- 任何修訂都要先經過 `revision-plan.json`，但不需要人工批准
- 五名讀者的人設固定在 `reader-profiles.json`，每輪會延續各自上一輪的閱讀記憶，不重新洗牌
- 若回饋涉及「想讓某資訊更早出現」，預設只能補線索，不能直接提前正式揭露
- 修訂一律先更新藍圖層，再更新章節層

```bash
# 第 1 輪：生成全書讀者回饋
pwsh -File .\story-agent.feedback.ps1 1

# 第 1 輪：生成修訂計畫 + 一致性風險分析
pwsh -File .\story-agent.revision-plan.ps1 1

# 第 1 輪：修訂計畫已由 AI 自主判定 approvalStatus
# 可直接執行 revise，不需要人工介入

# 第 1 輪：執行 AI 核准修訂
pwsh -File .\story-agent.revise.ps1 1

# 第 2 輪：以上三步改成 round = 2
pwsh -File .\story-agent.feedback.ps1 2
pwsh -File .\story-agent.revision-plan.ps1 2
pwsh -File .\story-agent.revise.ps1 2

# 第 3 輪：以上三步改成 round = 3
pwsh -File .\story-agent.feedback.ps1 3
pwsh -File .\story-agent.revision-plan.ps1 3
pwsh -File .\story-agent.revise.ps1 3
```

每輪來源規則：
- round 1：讀取原始 `blueprint.json` / `chapter-todos.json` / `chapter-memory.json` / `storybook/draft/`，讀者初始設定來自 `reader-profiles.json`
- round 2：讀取 `blueprint.round-1.json` / `chapter-todos.round-1.json` / `chapter-memory.round-1.json` / `storybook/revision-round-1/chapters/`，並延續 `storybook/revision-round-1/reader-memory.json`
- round 3：讀取第 2 輪輸出

每輪主要產物：
- `storybook/reader-profiles.json`
- `storybook/revision-round-N/reader-feedback.md`
- `storybook/revision-round-N/reader-memory.json`
- `storybook/revision-round-N/revision-plan.json`
- `storybook/revision-round-N/consistency-report.json`
- `storybook/blueprint.round-N.json`
- `storybook/chapter-todos.round-N.json`
- `storybook/chapter-memory.round-N.json`
- `storybook/revision-round-N/chapters/chapter-01~N.md`
- `storybook/chapters/chapter-01~N.md`（目前最新修訂版）

`story-agent.revise.ps1` 會拒絕或自動降級處理下列情況：
- `revision-plan.json` 出現 `pending`（自動流程不允許）
- 若沒有任何 `approved` 修訂項，會直接沿用上一版本並產生 no-op consistency report
- 嘗試執行時找不到上一輪的來源藍圖 / Todo / 記憶 / 章節副本

---

## 🛠 技術棧

| 部分 | 工具 |
|------|------|
| Web 設定器 | React 18 + TypeScript + Vite |
| UI | TailwindCSS + @dnd-kit |
| 狀態管理 | Zustand |
| 圖表 | Recharts |
| 本地儲存 | IndexedDB (Dexie.js) |
| CLI 生成器 | PowerShell |
| AI 模型 | GPT-5（via Codex CLI） |

---

## 📖 詳細說明

- [Web 設定器說明](docs/story-generator-web.md)
- [ABO 世界觀說明](docs/abo-world.md)

---

## 📝 License

MIT



