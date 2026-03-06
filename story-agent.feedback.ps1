[CmdletBinding()]
param(
  [Parameter(Mandatory = $true, Position = 0)]
  [ValidateRange(1, 3)]
  [int]$Round,
  [string]$WorkingDirectory = $PSScriptRoot,
  [string]$CodexCli = $(if ($env:CODEX_CLI_PATH) { $env:CODEX_CLI_PATH } else { "codex" }),
  [string]$Model = $(if ($env:CODEX_STORY_MODEL) { $env:CODEX_STORY_MODEL } else { "gpt-5" }),
  [int]$MaxRetries = 2
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$resolvedWorkingDirectory = (Resolve-Path -LiteralPath $WorkingDirectory).Path
$storybookDirectory = Join-Path $resolvedWorkingDirectory "storybook"
$storyConfigPath = Join-Path $storybookDirectory "story-config.json"
$blueprintOutputPath = Join-Path $storybookDirectory "blueprint.json"
$chapterTodosPath = Join-Path $storybookDirectory "chapter-todos.json"
$draftChaptersDirectory = Join-Path $storybookDirectory "draft"
$chapterMemoryPath = Join-Path $storybookDirectory "chapter-memory.json"

$commonScriptPath = Join-Path $PSScriptRoot "story-agent.revision.common.ps1"
if (-not (Test-Path -LiteralPath $commonScriptPath)) {
  throw "找不到必要檔案：$commonScriptPath。請確認 revision common script 存在。"
}
. $commonScriptPath

function Get-FeedbackPrompt {
  param([Parameter(Mandatory = $true)][pscustomobject]$Context)

  $sourceReaderMemoryLine = "- 讀者記憶：本輪無前次記憶，請以空白初始狀態開始，但必須使用固定讀者設定。"
  if (-not [string]::IsNullOrWhiteSpace($Context.SourceReaderMemoryPath)) {
    $sourceReaderMemoryLine = "- 讀者記憶：``$($Context.SourceReaderMemoryPath)``"
  }

  @"
你是「DreamMaker 讀者回饋 Agent」。

請在工作目錄中直接操作檔案，為第 $($Context.Round) 輪修訂產出完整讀者回饋，並遵守以下規則：
1. 讀取故事來源：
   - 藍圖：``$($Context.SourceBlueprintPath)``
   - Todo：``$($Context.SourceTodoPath)``
   - 故事記憶：``$($Context.SourceMemoryPath)``
   - 章節目錄：``$($Context.SourceChaptersDirectory)``
2. 讀取固定讀者設定：``$($Context.ReaderProfilesPath)``
3. $sourceReaderMemoryLine
4. 以五名 20-30 歲女性虛構讀者組成的讀書會形式輸出回饋，所有文字使用繁體中文。
5. 五名讀者不是每輪重置；必須保留各自的人設與閱讀偏好，不得互相混淆。
6. 必須全書重看，涵蓋第 1 章到第 $($Context.ChapterCount) 章，不可漏章。
7. 每章都要有：
   - 一句話感想
   - 優點
   - 問題點
   - 建議
8. 若建議涉及「想讓某資訊更早出現」，必須明確標示是：
   - 「更早鋪線索」
   - 或「更早正式揭露」
   不得模糊帶過。
9. 回饋可具體指出問題，但不能直接變成改文命令；應寫成讀者觀察與建議。
10. 請直接覆寫兩個檔案：
   - 回饋 Markdown：``$($Context.ReaderFeedbackPath)``
   - 讀者記憶 JSON：``$($Context.ReaderMemoryPath)``

Markdown 必要結構：
# Round $($Context.Round) Reader Feedback
## Review Scope
- source: $($Context.SourceLabel)
- chapters: 1-$($Context.ChapterCount)

## Reader Personas
- A: ...
- B: ...
- C: ...
- D: ...
- E: ...

## Chapter 01
### 一句話感想
...
### A
- 優點：...
- 問題點：...
- 建議：...
### B
...

...依序到最後一章...

## 全書總結
### 最受歡迎的部分
### 最需要加強的部分
### 最值得保留的伏筆/描寫手法
### 下次創作可直接借鑑的技巧
### 若要二刷/改稿，最優先調整的 3 件事

reader-memory.json 必要結構：
{
  "round": $($Context.Round),
  "sourceLabel": "$($Context.SourceLabel)",
  "readers": [
    {
      "id": "A",
      "displayName": "A",
      "summary": "22 歲，嗑 CP 型，重 chemistry、名場面、情緒張力。",
      "carryoverFocus": ["這位讀者跨輪持續關注的重點"],
      "chapterMemory": [
        {
          "chapter": 1,
          "standoutMoments": ["這位讀者最記得的畫面"],
          "concerns": ["這位讀者仍在意的問題"],
          "expectations": ["對後續章節或修訂的期待"]
        }
      ],
      "globalView": {
        "favoriteStrengths": ["整體強項"],
        "persistentConcerns": ["整體疑慮"],
        "revisionPriorities": ["下輪最想優先改善的點"]
      }
    }
  ]
}

額外要求：
- 五名讀者的 chapterMemory 必須彼此獨立，不得共用措辭或混成一份集體記憶。
- 若有上一輪 reader-memory.json，必須延續各自的 carryoverFocus / persistentConcerns / expectations，再根據本輪完整重讀做修正。
- 讀者記憶是「該讀者怎麼看這部作品」的延續，不是故事世界觀記憶，不能寫成角色知情資訊表。

完成後請只回覆：
- 「讀者回饋產生完成」
- 一段 3 行內摘要（輪次、總章數、最關鍵的 2-3 個修訂方向）
"@
}

try {
  if (-not (Get-Command $CodexCli -ErrorAction SilentlyContinue)) {
    throw "找不到 Codex CLI：$CodexCli。請先安裝並確認命令可執行。"
  }

  $context = Get-RevisionRoundContext -Round $Round

  Write-AgentLog "開始執行 revision feedback round $Round ..."
  Ensure-Directory -Path $storybookDirectory
  Ensure-Directory -Path $context.RoundDirectory
  Ensure-ReaderProfilesFile -Path $context.ReaderProfilesPath
  Ensure-FileExists -Path $context.ReaderProfilesPath -Hint "讀者設定檔建立失敗。"
  Ensure-FileExists -Path $context.SourceBlueprintPath -Hint "請先完成故事生成，並確認來源藍圖存在。"
  Ensure-FileExists -Path $context.SourceTodoPath -Hint "請先完成故事生成，並確認來源 Todo 存在。"
  Ensure-FileExists -Path $context.SourceMemoryPath -Hint "請先完成故事生成，並確認來源記憶存在。"

  if (-not [string]::IsNullOrWhiteSpace($context.SourceReaderMemoryPath)) {
    Ensure-FileExists -Path $context.SourceReaderMemoryPath -Hint "請確認上一輪 reader-memory.json 存在。"
  }

  for ($i = 1; $i -le $context.ChapterCount; $i++) {
    $chapterPath = Get-ChapterFilePath -Directory $context.SourceChaptersDirectory -ChapterIndex $i
    Ensure-FileExists -Path $chapterPath -Hint "請確認來源章節目錄已完整。"
  }

  Invoke-CodexStage -Stage ("feedback-round-{0}" -f $Round) -Prompt (Get-FeedbackPrompt -Context $context)
  Ensure-FileExists -Path $context.ReaderFeedbackPath -Hint "Codex 未產出 reader-feedback.md，請檢查上方 log。"
  Ensure-FileExists -Path $context.ReaderMemoryPath -Hint "Codex 未產出 reader-memory.json，請檢查上方 log。"
  Write-AgentLog "revision feedback round $Round 完成。"
}
catch {
  Write-AgentLog "Fatal error: $($_.Exception.Message)"
  exit 1
}

