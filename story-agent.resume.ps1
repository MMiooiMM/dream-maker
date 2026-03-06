[CmdletBinding()]
param(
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
$chapterMemoryPath = Join-Path $storybookDirectory "chapter-memory.json"
$draftChaptersDirectory = Join-Path $storybookDirectory "draft"
$blueprintScript = Join-Path $PSScriptRoot "story-agent.blueprint.ps1"
$todoScript = Join-Path $PSScriptRoot "story-agent.todo.ps1"
$chapterScript = Join-Path $PSScriptRoot "story-agent.chapter.ps1"
$feedbackScript = Join-Path $PSScriptRoot "story-agent.feedback.ps1"
$revisionPlanScript = Join-Path $PSScriptRoot "story-agent.revision-plan.ps1"
$reviseScript = Join-Path $PSScriptRoot "story-agent.revise.ps1"

function Write-AgentLog {
  param([Parameter(Mandatory = $true)][string]$Message)
  $timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
  Write-Host "[$timestamp] $Message"
}

function Ensure-FileExists {
  param(
    [Parameter(Mandatory = $true)][string]$Path,
    [Parameter(Mandatory = $true)][string]$Hint
  )

  if (-not (Test-Path -LiteralPath $Path)) {
    throw "找不到必要檔案：$Path。$Hint"
  }
}

function Get-ConfiguredChapterCount {
  $fallbackChapterCount = 12

  if (-not (Test-Path -LiteralPath $storyConfigPath)) {
    return $fallbackChapterCount
  }

  try {
    $raw = Get-Content -Raw -Path $storyConfigPath
    if ([string]::IsNullOrWhiteSpace($raw)) {
      return $fallbackChapterCount
    }

    $config = $raw | ConvertFrom-Json -ErrorAction Stop
    $value = $null

    if ($null -ne $config.PSObject.Properties['chapterCount']) {
      $value = $config.chapterCount
    }
    elseif (
      $null -ne $config.PSObject.Properties['story'] -and
      $null -ne $config.story -and
      $null -ne $config.story.PSObject.Properties['chapterCount']
    ) {
      $value = $config.story.chapterCount
    }

    if ($null -eq $value) {
      return $fallbackChapterCount
    }

    $parsed = 0
    if ([int]::TryParse([string]$value, [ref]$parsed) -and $parsed -ge 1) {
      return $parsed
    }
  }
  catch {
    Write-Warning "無法解析 $storyConfigPath，改用預設章節數 $fallbackChapterCount。原因: $($_.Exception.Message)"
  }

  return $fallbackChapterCount
}

function Get-ChapterFilePath {
  param(
    [Parameter(Mandatory = $true)][string]$Directory,
    [Parameter(Mandatory = $true)][int]$ChapterIndex
  )

  return Join-Path $Directory ("chapter-{0:D2}.md" -f $ChapterIndex)
}

function Test-BaseChaptersComplete {
  param([Parameter(Mandatory = $true)][int]$ChapterCount)

  if (-not (Test-Path -LiteralPath $chapterMemoryPath)) {
    return $false
  }

  try {
    $memory = Get-Content -Raw -Path $chapterMemoryPath | ConvertFrom-Json -ErrorAction Stop
  }
  catch {
    return $false
  }

  $chapterNumbers = @()
  if ($null -ne $memory.chapters) {
    $chapterNumbers = @($memory.chapters | ForEach-Object { [int]$_.chapter })
  }

  for ($i = 1; $i -le $ChapterCount; $i++) {
    if ($chapterNumbers -notcontains $i) {
      return $false
    }

    $chapterPath = Get-ChapterFilePath -Directory $draftChaptersDirectory -ChapterIndex $i
    if (-not (Test-Path -LiteralPath $chapterPath)) {
      return $false
    }
  }

  return $true
}

function Test-RevisionFeedbackComplete {
  param([Parameter(Mandatory = $true)][int]$Round)

  $roundDirectory = Join-Path $storybookDirectory ("revision-round-{0}" -f $Round)
  $readerFeedbackPath = Join-Path $roundDirectory "reader-feedback.md"
  $readerMemoryPath = Join-Path $roundDirectory "reader-memory.json"

  return (Test-Path -LiteralPath $readerFeedbackPath) -and (Test-Path -LiteralPath $readerMemoryPath)
}

function Test-RevisionPlanComplete {
  param([Parameter(Mandatory = $true)][int]$Round)

  $roundDirectory = Join-Path $storybookDirectory ("revision-round-{0}" -f $Round)
  $revisionPlanPath = Join-Path $roundDirectory "revision-plan.json"

  return (Test-Path -LiteralPath $revisionPlanPath)
}

function Test-RevisionApplyComplete {
  param(
    [Parameter(Mandatory = $true)][int]$Round,
    [Parameter(Mandatory = $true)][int]$ChapterCount
  )

  $roundDirectory = Join-Path $storybookDirectory ("revision-round-{0}" -f $Round)
  $revisionChaptersDirectory = Join-Path $roundDirectory "chapters"
  $consistencyReportPath = Join-Path $roundDirectory "consistency-report.json"
  $blueprintRoundPath = Join-Path $storybookDirectory ("blueprint.round-{0}.json" -f $Round)
  $chapterTodosRoundPath = Join-Path $storybookDirectory ("chapter-todos.round-{0}.json" -f $Round)
  $chapterMemoryRoundPath = Join-Path $storybookDirectory ("chapter-memory.round-{0}.json" -f $Round)

  if (
    -not (Test-Path -LiteralPath $blueprintRoundPath) -or
    -not (Test-Path -LiteralPath $chapterTodosRoundPath) -or
    -not (Test-Path -LiteralPath $chapterMemoryRoundPath) -or
    -not (Test-Path -LiteralPath $consistencyReportPath)
  ) {
    return $false
  }

  for ($i = 1; $i -le $ChapterCount; $i++) {
    $chapterPath = Get-ChapterFilePath -Directory $revisionChaptersDirectory -ChapterIndex $i
    if (-not (Test-Path -LiteralPath $chapterPath)) {
      return $false
    }
  }

  return $true
}

function Invoke-AgentScript {
  param(
    [Parameter(Mandatory = $true)][string]$ScriptPath,
    [Parameter(Mandatory = $true)][string]$Name,
    [Parameter(Mandatory = $false)][string[]]$Arguments
  )

  Write-AgentLog "開始執行 $Name ..."
  & pwsh -NoProfile -File $ScriptPath @Arguments
  if ($LASTEXITCODE -ne 0) {
    throw "$Name 執行失敗（exit code = $LASTEXITCODE）。"
  }
  Write-AgentLog "$Name 完成。"
}

try {
  Ensure-FileExists -Path $storyConfigPath -Hint "請先從 Web 設定器匯出 story-config.json 到 storybook/。"
  Ensure-FileExists -Path $blueprintScript -Hint "請確認 story-agent.blueprint.ps1 存在。"
  Ensure-FileExists -Path $todoScript -Hint "請確認 story-agent.todo.ps1 存在。"
  Ensure-FileExists -Path $chapterScript -Hint "請確認 story-agent.chapter.ps1 存在。"
  Ensure-FileExists -Path $feedbackScript -Hint "請確認 story-agent.feedback.ps1 存在。"
  Ensure-FileExists -Path $revisionPlanScript -Hint "請確認 story-agent.revision-plan.ps1 存在。"
  Ensure-FileExists -Path $reviseScript -Hint "請確認 story-agent.revise.ps1 存在。"

  $chapterCount = Get-ConfiguredChapterCount
  $commonArgs = @(
    "-WorkingDirectory", $resolvedWorkingDirectory,
    "-CodexCli", $CodexCli,
    "-Model", $Model,
    "-MaxRetries", "$MaxRetries"
  )

  if (-not (Test-Path -LiteralPath $blueprintOutputPath)) {
    Invoke-AgentScript -ScriptPath $blueprintScript -Name "blueprint" -Arguments $commonArgs
  }
  else {
    Write-AgentLog "略過 blueprint：已存在 $blueprintOutputPath"
  }

  if (-not (Test-Path -LiteralPath $chapterTodosPath)) {
    Invoke-AgentScript -ScriptPath $todoScript -Name "todo" -Arguments $commonArgs
  }
  else {
    Write-AgentLog "略過 todo：已存在 $chapterTodosPath"
  }

  if (Test-BaseChaptersComplete -ChapterCount $chapterCount) {
    Write-AgentLog "略過 chapter all：主章節與 chapter-memory.json 已完整。"
  }
  else {
    Invoke-AgentScript -ScriptPath $chapterScript -Name "chapter all (resume)" -Arguments (@("all", "-SkipExisting") + $commonArgs)
  }

  foreach ($round in 1..3) {
    if (Test-RevisionApplyComplete -Round $round -ChapterCount $chapterCount) {
      Write-AgentLog "略過 round $round：修訂輸出已完整。"
      continue
    }

    if (-not (Test-RevisionFeedbackComplete -Round $round)) {
      Invoke-AgentScript -ScriptPath $feedbackScript -Name ("feedback round {0}" -f $round) -Arguments (@("$round") + $commonArgs)
    }
    else {
      Write-AgentLog "略過 feedback round $round：讀者回饋已存在。"
    }

    if (-not (Test-RevisionPlanComplete -Round $round)) {
      Invoke-AgentScript -ScriptPath $revisionPlanScript -Name ("revision plan round {0}" -f $round) -Arguments (@("$round") + $commonArgs)
    }
    else {
      Write-AgentLog "略過 revision plan round $round：修訂計畫已存在。"
    }

    Invoke-AgentScript -ScriptPath $reviseScript -Name ("revise round {0}" -f $round) -Arguments (@("$round") + $commonArgs)
  }

  Write-AgentLog "resume 流程完成。"
}
catch {
  Write-AgentLog "Fatal error: $($_.Exception.Message)"
  exit 1
}


