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
$chaptersDirectory = Join-Path $storybookDirectory "chapters"
$chapterMemoryPath = Join-Path $storybookDirectory "chapter-memory.json"

$commonScriptPath = Join-Path $PSScriptRoot "story-agent.revision.common.ps1"
if (-not (Test-Path -LiteralPath $commonScriptPath)) {
  throw "找不到必要檔案：$commonScriptPath。請確認 revision common script 存在。"
}
. $commonScriptPath

function Get-RevisionPlanSummary {
  param([Parameter(Mandatory = $true)][string]$Path)

  $raw = Get-Content -Raw -Path $Path
  if ([string]::IsNullOrWhiteSpace($raw)) {
    throw "revision-plan.json 為空，請先產生修訂計畫。"
  }

  try {
    $plan = $raw | ConvertFrom-Json -ErrorAction Stop
  }
  catch {
    throw "無法解析 revision-plan.json。原因: $($_.Exception.Message)"
  }

  if ($null -eq $plan.items -or @($plan.items).Count -eq 0) {
    throw "revision-plan.json 未包含任何修訂項目。"
  }

  $pendingItems = @($plan.items | Where-Object { $_.approvalStatus -eq "pending" })
  if ($pendingItems.Count -gt 0) {
    throw "revision-plan.json 尚有 pending 項目；自動流程不允許 pending。"
  }

  $approvedItems = @($plan.items | Where-Object { $_.approvalStatus -eq "approved" })
  $rejectedItems = @($plan.items | Where-Object { $_.approvalStatus -eq "rejected" })

  return [pscustomobject]@{
    ApprovedCount = $approvedItems.Count
    RejectedCount = $rejectedItems.Count
    ApprovedItems = $approvedItems
  }
}

function Initialize-RoundOutputsFromSource {
  param([Parameter(Mandatory = $true)][pscustomobject]$Context)

  Copy-Item -LiteralPath $Context.SourceBlueprintPath -Destination $Context.BlueprintRoundPath -Force
  Copy-Item -LiteralPath $Context.SourceTodoPath -Destination $Context.ChapterTodosRoundPath -Force
  Copy-Item -LiteralPath $Context.SourceMemoryPath -Destination $Context.ChapterMemoryRoundPath -Force
  Copy-ChapterSet -SourceDirectory $Context.SourceChaptersDirectory -DestinationDirectory $Context.RevisionChaptersDirectory -ChapterCount $Context.ChapterCount
}

function Publish-LatestChapters {
  param([Parameter(Mandatory = $true)][pscustomobject]$Context)

  Copy-ChapterSet -SourceDirectory $Context.RevisionChaptersDirectory -DestinationDirectory $chaptersDirectory -ChapterCount $Context.ChapterCount
}

function Write-NoOpConsistencyReport {
  param(
    [Parameter(Mandatory = $true)][pscustomobject]$Context,
    [Parameter(Mandatory = $true)][pscustomobject]$PlanSummary
  )

  $report = [ordered]@{
    round = $Context.Round
    phase = "post-revision"
    sourceLabel = $Context.SourceLabel
    checks = @()
    summary = [ordered]@{
      approvedCount = $PlanSummary.ApprovedCount
      appliedCount = 0
      rejectedCount = $PlanSummary.RejectedCount
      warningCount = 0
      failureCount = 0
    }
    globalFindings = @(
      "本輪沒有任何 approved 修訂項，已自動沿用上一版本輸出。",
      "藍圖、Todo、章節與記憶已從來源版本完整複製。"
    )
  }

  $json = $report | ConvertTo-Json -Depth 10
  Set-Content -LiteralPath $Context.ConsistencyReportPath -Value $json -Encoding UTF8
}

function Get-RevisePrompt {
  param([Parameter(Mandatory = $true)][pscustomobject]$Context)

  @"
你是「DreamMaker 修訂執行 Agent」。

請在工作目錄中直接操作檔案，為第 $($Context.Round) 輪完成受控修訂，並嚴格遵守以下順序與限制：
1. 讀取：
   - 修訂計畫：``$($Context.RevisionPlanPath)``
   - 讀者回饋：``$($Context.ReaderFeedbackPath)``
   - 讀者記憶：``$($Context.ReaderMemoryPath)``
   - 來源藍圖：``$($Context.SourceBlueprintPath)``
   - 來源 Todo：``$($Context.SourceTodoPath)``
   - 來源記憶：``$($Context.SourceMemoryPath)``
   - 來源章節目錄：``$($Context.SourceChaptersDirectory)``
2. 只執行 approvalStatus = approved 的項目；rejected 項目只能記錄，不得落地。
3. 修訂順序必須是：
   - 先更新藍圖：``$($Context.BlueprintRoundPath)``
   - 再更新 Todo：``$($Context.ChapterTodosRoundPath)``
   - 再更新章節：``$($Context.RevisionChaptersDirectory)``
   - 最後更新記憶：``$($Context.ChapterMemoryRoundPath)``
4. 章節目錄 ``$($Context.RevisionChaptersDirectory)`` 中已經有完整來源章節副本；你只能覆寫受影響章與必要相鄰章，不得刪除其他章節。
5. 任何修訂都不得違反下列保護欄：
   - 不得改動 mustKeepEvents 所在章節與事件順序
   - 不得提前或延後 mustKeepReveals
   - 不得讓角色比原設計更早知道不該知道的資訊
   - 不得破壞相鄰章 opening/ending hook 的銜接
6. 若某 approved 項目與既有限制衝突，必須優先保護既有事件鏈，並在 consistency report 中記錄為 fail 或 warn，不得硬改。
7. 完成修訂後，覆寫：``$($Context.ConsistencyReportPath)``，phase 必須為 post-revision，並包含：
   - 事件時序檢查
   - 揭露時機檢查
   - 角色知情邊界檢查
   - memory 對齊檢查
   - hook 銜接檢查
   - approved / rejected 項目的落地狀態

post-revision consistency-report.json 必要結構：
{
  "round": $($Context.Round),
  "phase": "post-revision",
  "sourceLabel": "$($Context.SourceLabel)",
  "checks": [
    {
      "feedbackId": "R$($Context.Round)-001",
      "status": "pass|warn|fail",
      "appliedChapters": [1, 2],
      "verification": {
        "eventTiming": "pass|warn|fail",
        "revealTiming": "pass|warn|fail",
        "knowledgeBoundary": "pass|warn|fail",
        "memoryAlignment": "pass|warn|fail",
        "hookContinuity": "pass|warn|fail"
      },
      "notes": ["這項修訂實際如何落地或為何被限制"]
    }
  ],
  "summary": {
    "approvedCount": 0,
    "appliedCount": 0,
    "rejectedCount": 0,
    "warningCount": 0,
    "failureCount": 0
  },
  "globalFindings": ["全書回歸檢查結論"]
}

完成後請只回覆：
- 「第 $($Context.Round) 輪修訂完成」
- 一段 3 行內摘要（本輪實際改動章節、最高風險、是否通過全書回歸檢查）
"@
}

try {
  if (-not (Get-Command $CodexCli -ErrorAction SilentlyContinue)) {
    throw "找不到 Codex CLI：$CodexCli。請先安裝並確認命令可執行。"
  }

  $context = Get-RevisionRoundContext -Round $Round

  Write-AgentLog "開始執行 revision round $Round ..."
  Ensure-Directory -Path $context.RoundDirectory
  Ensure-FileExists -Path $context.RevisionPlanPath -Hint "請先執行 story-agent.revision-plan.ps1。"
  Ensure-FileExists -Path $context.ReaderFeedbackPath -Hint "請先執行 story-agent.feedback.ps1。"
  Ensure-FileExists -Path $context.ReaderMemoryPath -Hint "請先執行 story-agent.feedback.ps1，並確認 reader-memory.json 已產出。"
  Ensure-FileExists -Path $context.SourceBlueprintPath -Hint "請確認來源藍圖存在。"
  Ensure-FileExists -Path $context.SourceTodoPath -Hint "請確認來源 Todo 存在。"
  Ensure-FileExists -Path $context.SourceMemoryPath -Hint "請確認來源記憶存在。"

  $planSummary = Get-RevisionPlanSummary -Path $context.RevisionPlanPath
  Initialize-RoundOutputsFromSource -Context $context

  if ($planSummary.ApprovedCount -eq 0) {
    Write-NoOpConsistencyReport -Context $context -PlanSummary $planSummary
    Publish-LatestChapters -Context $context
    Write-AgentLog "revision round $Round 無 approved 項目，已沿用來源版本。"
    return
  }

  Invoke-CodexStage -Stage ("revise-round-{0}" -f $Round) -Prompt (Get-RevisePrompt -Context $context)

  Ensure-FileExists -Path $context.BlueprintRoundPath -Hint "Codex 未產出 blueprint.round-$Round.json，請檢查上方 log。"
  Ensure-FileExists -Path $context.ChapterTodosRoundPath -Hint "Codex 未產出 chapter-todos.round-$Round.json，請檢查上方 log。"
  Ensure-FileExists -Path $context.ChapterMemoryRoundPath -Hint "Codex 未產出 chapter-memory.round-$Round.json，請檢查上方 log。"
  Ensure-FileExists -Path $context.ConsistencyReportPath -Hint "Codex 未更新 consistency-report.json，請檢查上方 log。"

  for ($i = 1; $i -le $context.ChapterCount; $i++) {
    $chapterPath = Get-ChapterFilePath -Directory $context.RevisionChaptersDirectory -ChapterIndex $i
    Ensure-FileExists -Path $chapterPath -Hint "第 $i 章在 revision round $Round 後遺失。"
  }

  Publish-LatestChapters -Context $context
  Write-AgentLog "revision round $Round 完成。"
}
catch {
  Write-AgentLog "Fatal error: $($_.Exception.Message)"
  exit 1
}
