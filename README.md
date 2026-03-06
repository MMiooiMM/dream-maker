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
├── story-agent.all.ps1            # 依序呼叫 blueprint/todo/chapter 三支腳本
├── story-agent.feedback.ps1       # 生成讀者回饋（revision-round-N/reader-feedback.md）
├── story-agent.revision-plan.ps1  # 生成修訂計畫 + 一致性風險分析
├── story-agent.revise.ps1         # 依 approved 修訂項更新 round-N 藍圖 / Todo / 章節 / 記憶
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
    ├── blueprint.json             # AI 產出的章節寫作藍圖
    ├── chapter-todos.json         # AI 產出的各章 Todo List
    ├── chapter-memory.json        # AI 維護的跨章記憶（自動更新）
    ├── blueprint.round-1~3.json   # 各輪修訂後藍圖
    ├── chapter-todos.round-1~3.json
    ├── chapter-memory.round-1~3.json
    ├── revision-round-1~3/
    │   ├── reader-feedback.md     # 該輪全書讀者回饋
    │   ├── revision-plan.json     # 該輪受控修訂計畫（需人工確認 approvalStatus）
    │   ├── consistency-report.json # 修訂前/後一致性檢查
    │   └── chapters/              # 該輪修訂後的完整章節副本
    └── chapters/
        ├── chapter-01.md
        ├── chapter-02.md
        └── ...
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
[5] storybook/chapters/chapter-01~N.md（完整小說；N 依 chapterCount，預設 12）
       ↓（可選）三輪讀者回饋修訂流程
[6] storybook/revision-round-N/reader-feedback.md（全書讀者回饋）
       ↓ pwsh -File .\story-agent.revision-plan.ps1 N
[7] storybook/revision-round-N/revision-plan.json（待人工確認）
       ↓ 手動將 approvalStatus 設為 approved / rejected
[8] storybook/blueprint.round-N.json + chapter-todos.round-N.json + revision-round-N/chapters/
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

# 生成單一章節
pwsh -File .\story-agent.chapter.ps1 1

# 批次生成全部章節（依 storybook/story-config.json 的 chapterCount，未設定時預設 12 章）
pwsh -File .\story-agent.chapter.ps1 all

# 一次跑完整流程（blueprint -> todo -> chapter all）
pwsh -File .\story-agent.all.ps1
```
### Step 6-8 — 三輪讀者回饋修訂流程（半自動）

這條流程是在完整故事生成後使用，固定最多做 3 輪。每一輪都會：
- 先全書重看，生成 `reader-feedback.md`
- 再把自然語言回饋轉成受控的 `revision-plan.json`
- 必須人工確認 `approvalStatus`
- 最後才依 approved 項目更新該輪藍圖、Todo、章節與記憶

關鍵原則：
- 不能直接把讀者回饋拿去改正文
- 任何修訂都要先經過 `revision-plan.json`
- 若回饋涉及「想讓某資訊更早出現」，預設只能補線索，不能直接提前正式揭露
- 修訂一律先更新藍圖層，再更新章節層

```bash
# 第 1 輪：生成全書讀者回饋
pwsh -File .\story-agent.feedback.ps1 1

# 第 1 輪：生成修訂計畫 + 一致性風險分析
pwsh -File .\story-agent.revision-plan.ps1 1

# 手動編輯 storybook/revision-round-1/revision-plan.json
# 將每個 item 的 approvalStatus 從 pending 改為 approved 或 rejected

# 第 1 輪：執行 approved 修訂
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
- round 1：讀取原始 `blueprint.json` / `chapter-todos.json` / `chapter-memory.json` / `storybook/chapters/`
- round 2：讀取 `blueprint.round-1.json` / `chapter-todos.round-1.json` / `chapter-memory.round-1.json` / `storybook/revision-round-1/chapters/`
- round 3：讀取第 2 輪輸出

每輪主要產物：
- `storybook/revision-round-N/reader-feedback.md`
- `storybook/revision-round-N/revision-plan.json`
- `storybook/revision-round-N/consistency-report.json`
- `storybook/blueprint.round-N.json`
- `storybook/chapter-todos.round-N.json`
- `storybook/chapter-memory.round-N.json`
- `storybook/revision-round-N/chapters/chapter-01~N.md`

`story-agent.revise.ps1` 會拒絕下列情況：
- `revision-plan.json` 尚有 `pending`
- 沒有任何 `approved` 修訂項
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


