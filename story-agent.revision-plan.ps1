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

function Get-RevisionPlanPrompt {
  param([Parameter(Mandatory = $true)][pscustomobject]$Context)

  @"
你是「DreamMaker 修訂計畫 Agent」。

請在工作目錄中直接操作檔案，為第 $($Context.Round) 輪修訂建立受控修訂計畫，並遵守以下規則：
1. 讀取：
   - 讀者回饋：``$($Context.ReaderFeedbackPath)``
   - 讀者記憶：``$($Context.ReaderMemoryPath)``
   - 來源藍圖：``$($Context.SourceBlueprintPath)``
   - 來源 Todo：``$($Context.SourceTodoPath)``
   - 來源記憶：``$($Context.SourceMemoryPath)``
   - 來源章節目錄：``$($Context.SourceChaptersDirectory)``
2. 將自然語言回饋拆解成可執行但受控的修訂項，寫入：``$($Context.RevisionPlanPath)``
3. 同時完成跨章影響分析，寫入：``$($Context.ConsistencyReportPath)``
4. 所有文字使用繁體中文；JSON 必須合法。
5. 不需要人工審核；你必須自行為每個修訂項決定 approvalStatus = approved 或 rejected，並給出理由。

revision-plan.json 必要結構：
{
  "round": $($Context.Round),
  "sourceLabel": "$($Context.SourceLabel)",
  "items": [
    {
      "feedbackId": "R$($Context.Round)-001",
      "type": "clarity|pacing|foreshadowing|motivation|payoff|prose",
      "requestedChange": "自然語言描述需求",
      "targetChapters": [1, 2],
      "protectedChapters": [3, 10],
      "mustKeepEvents": ["不可改動或不可移章的事件"],
      "mustKeepReveals": ["不可提前或延後的揭露"],
      "allowedAdjustment": "僅允許補線索/補動機/補過渡等可做範圍",
      "impactLevel": "local|adjacent|global",
      "requiresBlueprintUpdate": true,
      "approvalStatus": "approved|rejected",
      "approvalReason": "AI 自主判定核准或拒絕的理由"
    }
  ]
}

一致性與影響分析規則：
- 只改文句表達、不動事件時序：impactLevel = local
- 動到伏筆鋪陳或角色動機：至少 impactLevel = adjacent
- 動到真相、反派、核心誤會、關係節點：impactLevel = global
- 若回饋類似「讓兇手早點出現」，預設只能轉譯為：
  - 更早出現可疑痕跡
  - 更早出現被遮蔽的存在感
  - 更早出現讀者可辨識但角色不可確認的線索
- 不得轉譯成：
  - 提前露臉
  - 提前點名
  - 提前讓主角確認身分
  - 提前讓證據完成閉環

approvalStatus 自主判定原則：
- approved：能在不破壞既有事件鏈、揭露時機、角色知情邊界下落地
- rejected：若需求本質上需要改動核心事件發生章節、正式揭露章節、主角色知情順序，或會使前後章矛盾
- 若可局部滿足回饋，必須改寫 allowedAdjustment，把需求收斂到安全範圍後再 approved，而不是直接照原句執行

consistency-report.json 必要結構：
{
  "round": $($Context.Round),
  "phase": "pre-revision",
  "sourceLabel": "$($Context.SourceLabel)",
  "checks": [
    {
      "feedbackId": "R$($Context.Round)-001",
      "requestedChange": "...",
      "impactedChapters": [1, 2],
      "proposedStatus": "approved|rejected",
      "checkResults": {
        "eventTiming": "pass|warn|fail",
        "revealTiming": "pass|warn|fail",
        "knowledgeBoundary": "pass|warn|fail",
        "memoryAlignment": "pass|warn|fail",
        "hookContinuity": "pass|warn|fail"
      },
      "blockingRisks": ["若直接照回饋改會造成的風險"],
      "recommendedGuardrails": ["這項修訂的保護欄"]
    }
  ],
  "globalRisks": ["全輪次的重要風險"],
  "notes": ["AI 自主審核結論"]
}

額外要求：
- 不得輸出 pending。
- 必須把含糊建議拆成精準限制，尤其是揭露時機、真相線、角色知情邊界。
- 若某建議與主事件鏈衝突，也要保留在 plan 中，但 approvalStatus 應為 rejected 或改寫 allowedAdjustment 後 approved。
- 請明確區分「正式揭露」與「僅補線索」。

完成後請只回覆：
- 「修訂計畫產生完成」
- 一段 3 行內摘要（輪次、approved/rejected 數量、最高風險）
"@
}

try {
  if (-not (Get-Command $CodexCli -ErrorAction SilentlyContinue)) {
    throw "找不到 Codex CLI：$CodexCli。請先安裝並確認命令可執行。"
  }

  $context = Get-RevisionRoundContext -Round $Round

  Write-AgentLog "開始執行 revision planning round $Round ..."
  Ensure-Directory -Path $context.RoundDirectory
  Ensure-FileExists -Path $context.ReaderFeedbackPath -Hint "請先執行 story-agent.feedback.ps1。"
  Ensure-FileExists -Path $context.ReaderMemoryPath -Hint "請先執行 story-agent.feedback.ps1，並確認 reader-memory.json 已產出。"
  Ensure-FileExists -Path $context.SourceBlueprintPath -Hint "請確認來源藍圖存在。"
  Ensure-FileExists -Path $context.SourceTodoPath -Hint "請確認來源 Todo 存在。"
  Ensure-FileExists -Path $context.SourceMemoryPath -Hint "請確認來源記憶存在。"

  for ($i = 1; $i -le $context.ChapterCount; $i++) {
    $chapterPath = Get-ChapterFilePath -Directory $context.SourceChaptersDirectory -ChapterIndex $i
    Ensure-FileExists -Path $chapterPath -Hint "請確認來源章節已完整產出。"
  }

  Invoke-CodexStage -Stage ("revision-plan-round-{0}" -f $Round) -Prompt (Get-RevisionPlanPrompt -Context $context)
  Ensure-FileExists -Path $context.RevisionPlanPath -Hint "Codex 未產出 revision-plan.json，請檢查上方 log。"
  Ensure-FileExists -Path $context.ConsistencyReportPath -Hint "Codex 未產出 consistency-report.json，請檢查上方 log。"
  Write-AgentLog "revision planning round $Round 完成。"
}
catch {
  Write-AgentLog "Fatal error: $($_.Exception.Message)"
  exit 1
}

