[CmdletBinding()]
param(
  [Parameter(Mandatory = $true, Position = 0)]
  [string]$Target,
  [string]$WorkingDirectory = $PSScriptRoot,
  [string]$CodexCli = $(if ($env:CODEX_CLI_PATH) { $env:CODEX_CLI_PATH } else { "codex" }),
  [string]$Model = $(if ($env:CODEX_STORY_MODEL) { $env:CODEX_STORY_MODEL } else { "gpt-5" }),
  [int]$MaxRetries = 2,
  [switch]$SkipExisting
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

function Write-AgentLog {
  param([Parameter(Mandatory = $true)][string]$Message)
  $timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
  Write-Host "[$timestamp] $Message"
}

function Ensure-Directory {
  param([Parameter(Mandatory = $true)][string]$Path)
  if (-not (Test-Path -LiteralPath $Path)) {
    [void](New-Item -Path $Path -ItemType Directory -Force)
  }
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

function Invoke-CodexStage {
  param(
    [Parameter(Mandatory = $true)][string]$Stage,
    [Parameter(Mandatory = $true)][string]$Prompt
  )

  for ($attempt = 0; $attempt -le $MaxRetries; $attempt++) {
    $lastMessagePath = Join-Path $storybookDirectory ("codex-last-message-{0}-{1}.txt" -f $Stage, ([Guid]::NewGuid().ToString("N")))
    Write-AgentLog "[$Stage] 呼叫 Codex CLI（嘗試 $($attempt + 1)/$($MaxRetries + 1)）"

    $output = $Prompt | & $CodexCli exec `
      --cd $resolvedWorkingDirectory `
      --skip-git-repo-check `
      --sandbox workspace-write `
      --model $Model `
      -c 'model_reasoning_effort="high"' `
      --output-last-message $lastMessagePath `
      - 2>&1

    $exitCode = $LASTEXITCODE
    $outputText = ""
    if ($output) {
      $outputText = ($output | Out-String).Trim()
    }

    if (-not [string]::IsNullOrWhiteSpace($outputText)) {
      Write-AgentLog "[$Stage] Codex output:`n$outputText"
    }

    $lastMessage = ""
    if (Test-Path -LiteralPath $lastMessagePath) {
      $lastMessageRaw = Get-Content -Raw -Path $lastMessagePath -ErrorAction SilentlyContinue
      if ($null -ne $lastMessageRaw) {
        $lastMessage = $lastMessageRaw.Trim()
      }
      Remove-Item -Path $lastMessagePath -Force -ErrorAction SilentlyContinue
    }

    if ($exitCode -eq 0) {
      if (-not [string]::IsNullOrWhiteSpace($lastMessage)) {
        Write-AgentLog "[$Stage] 摘要：$lastMessage"
      }
      return
    }

    if ($attempt -eq $MaxRetries) {
      throw "[$Stage] Codex CLI 執行失敗（exit code = $exitCode）。"
    }

    $sleepSeconds = [Math]::Min(20, 5 * ($attempt + 1))
    Write-AgentLog "[$Stage] 執行失敗，$sleepSeconds 秒後重試..."
    Start-Sleep -Seconds $sleepSeconds
  }
}

function Get-ChapterMemorySnapshot {
  param([Parameter(Mandatory = $true)][string]$Path)

  if (-not (Test-Path -LiteralPath $Path)) {
    return [pscustomobject]@{
      LastUpdatedChapter = $null
      ChapterNumbers = @()
    }
  }

  $raw = Get-Content -Raw -Path $Path
  if ([string]::IsNullOrWhiteSpace($raw)) {
    return [pscustomobject]@{
      LastUpdatedChapter = $null
      ChapterNumbers = @()
    }
  }

  try {
    $memory = $raw | ConvertFrom-Json -ErrorAction Stop
  }
  catch {
    throw "無法解析 $Path。原因: $($_.Exception.Message)"
  }

  $chapterNumbers = New-Object 'System.Collections.Generic.List[int]'
  if ($null -ne $memory.chapters) {
    foreach ($entry in @($memory.chapters)) {
      if ($null -eq $entry) {
        continue
      }

      $chapterNumber = 0
      if ([int]::TryParse([string]$entry.chapter, [ref]$chapterNumber) -and $chapterNumber -ge 1 -and -not $chapterNumbers.Contains($chapterNumber)) {
        [void]$chapterNumbers.Add($chapterNumber)
      }
    }
  }

  $lastUpdatedChapter = $null
  $parsedLastUpdatedChapter = 0
  if ($null -ne $memory.lastUpdatedChapter -and [int]::TryParse([string]$memory.lastUpdatedChapter, [ref]$parsedLastUpdatedChapter) -and $parsedLastUpdatedChapter -ge 1) {
    $lastUpdatedChapter = $parsedLastUpdatedChapter
  }

  return [pscustomobject]@{
    LastUpdatedChapter = $lastUpdatedChapter
    ChapterNumbers = $chapterNumbers.ToArray()
  }
}

function Assert-ChapterMemoryUpdated {
  param(
    [Parameter(Mandatory = $true)][int]$ChapterIndex,
    [Parameter(Mandatory = $true)][pscustomobject]$BeforeSnapshot
  )

  $afterSnapshot = Get-ChapterMemorySnapshot -Path $chapterMemoryPath

  if ($afterSnapshot.ChapterNumbers -notcontains $ChapterIndex) {
    throw "chapter-memory.json 未包含第 $ChapterIndex 章記錄。"
  }

  foreach ($existingChapter in @($BeforeSnapshot.ChapterNumbers)) {
    if ($afterSnapshot.ChapterNumbers -notcontains $existingChapter) {
      throw "chapter-memory.json 更新後遺失既有章節記錄：第 $existingChapter 章。"
    }
  }

  if ($afterSnapshot.LastUpdatedChapter -ne $ChapterIndex) {
    throw "chapter-memory.json 的 lastUpdatedChapter 應為 $ChapterIndex，實際為 $($afterSnapshot.LastUpdatedChapter)。"
  }
}

function Get-ChapterPrompt {
  param([Parameter(Mandatory = $true)][int]$ChapterIndex)
  $chapterOutputPath = Join-Path $draftChaptersDirectory ("chapter-{0:D2}.md" -f $ChapterIndex)

  @"
你是「DreamMaker 小說正文 Agent」，擅長現代言情與娛樂圈題材。

請在工作目錄中直接操作檔案，完成第 $ChapterIndex 章生成與記憶更新：
1. 讀取藍圖：``$blueprintOutputPath``（chapter = $ChapterIndex）
2. 讀取 todo：``$chapterTodosPath``（chapter = $ChapterIndex）
3. 若 ``$chapterMemoryPath`` 存在，先讀取既有章節記憶並延續
4. 產出本章正文（繁體中文，至少 3000 字，建議 4000-5000 字）
5. 以 Markdown 覆寫：``$chapterOutputPath``
6. 依據本章內容更新記憶 JSON：``$chapterMemoryPath``
   - 若檔案不存在，建立新檔
   - 若檔案已存在，必須保留既有 `chapters` 內容，只新增目前章節或覆寫同章節記錄，禁止刪除其他章節
   - `chapters` 請依章節順序排列，並將 `lastUpdatedChapter` 更新為 $ChapterIndex

正文硬性要求：
- 嚴格遵循角色設定，不可 OOC
- 依照 events + todos 推進，不可遺漏核心事件
- 對話須有潛台詞；場景需有感官描寫
- 章尾必須依藍圖 endingHook 留下懸念

chapter-memory.json 必要結構：
{
  "lastUpdatedChapter": $ChapterIndex,
  "chapters": [
    ...既有其他章節記錄（若檔案原本存在，必須保留）...,
    {
      "chapter": $ChapterIndex,
      "keyEvents": ["3-5 條關鍵事件"],
      "characterStates": {
        "角色名": {
          "emotionalState": "章末情緒",
          "keyActions": ["本章關鍵行動"],
          "relationshipStatus": "關係現況"
        }
      },
      "newInfoRevealed": ["新揭露資訊或伏筆"],
      "openThreads": ["未解懸念"],
      "endingStatus": "最後一幕狀態"
    }
  ]
}

完成後請只回覆：
- 「第 $ChapterIndex 章產生完成」
- 「字數：XXXX」
- 一段 2 行內章末懸念摘要
"@
}

function Invoke-ChapterWorkflow {
  param([Parameter(Mandatory = $true)][int]$ChapterIndex)

  Write-AgentLog "開始執行 chapter $ChapterIndex workflow..."
  Ensure-Directory -Path $storybookDirectory
  Ensure-Directory -Path $draftChaptersDirectory
  Ensure-FileExists -Path $blueprintOutputPath -Hint "請先執行 blueprint。"
  Ensure-FileExists -Path $chapterTodosPath -Hint "請先執行 todo。"
  $memorySnapshotBefore = Get-ChapterMemorySnapshot -Path $chapterMemoryPath
  $chapterOutputPath = Join-Path $draftChaptersDirectory ("chapter-{0:D2}.md" -f $ChapterIndex)

  if ($SkipExisting -and (Test-Path -LiteralPath $chapterOutputPath) -and $memorySnapshotBefore.ChapterNumbers -contains $ChapterIndex) {
    Write-AgentLog "chapter $ChapterIndex 已存在且 chapter-memory.json 已登錄，resume 模式略過。"
    return
  }

  Invoke-CodexStage -Stage ("chapter-{0:D2}" -f $ChapterIndex) -Prompt (Get-ChapterPrompt -ChapterIndex $ChapterIndex)
  Ensure-FileExists -Path $chapterOutputPath -Hint "Codex 未產出章節 Markdown，請檢查上方 log。"
  Ensure-FileExists -Path $chapterMemoryPath -Hint "Codex 未更新 chapter-memory.json，請檢查上方 log。"
  Assert-ChapterMemoryUpdated -ChapterIndex $ChapterIndex -BeforeSnapshot $memorySnapshotBefore
  Write-AgentLog "chapter $ChapterIndex workflow 完成。"
}

try {
  if (-not (Get-Command $CodexCli -ErrorAction SilentlyContinue)) {
    throw "找不到 Codex CLI：$CodexCli。請先安裝並確認命令可執行。"
  }

  if ($Target -eq "all") {
    $chapterCount = Get-ConfiguredChapterCount
    for ($i = 1; $i -le $chapterCount; $i++) {
      Invoke-ChapterWorkflow -ChapterIndex $i
    }
    return
  }

  $chapterIndex = 0
  if (-not [int]::TryParse($Target, [ref]$chapterIndex) -or $chapterIndex -lt 1) {
    throw "chapter target 格式錯誤：$Target。請使用正整數或 all。"
  }

  $chapterCount = Get-ConfiguredChapterCount
  if ($chapterIndex -gt $chapterCount) {
    throw "chapter target 超出範圍：$chapterIndex（chapterCount = $chapterCount）。"
  }

  Invoke-ChapterWorkflow -ChapterIndex $chapterIndex
}
catch {
  Write-AgentLog "Fatal error: $($_.Exception.Message)"
  exit 1
}


