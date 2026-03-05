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

