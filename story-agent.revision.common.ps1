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

function Get-ChapterFilePath {
  param(
    [Parameter(Mandatory = $true)][string]$Directory,
    [Parameter(Mandatory = $true)][int]$ChapterIndex
  )

  return Join-Path $Directory ("chapter-{0:D2}.md" -f $ChapterIndex)
}

function Get-DefaultReaderProfiles {
  return [ordered]@{
    version = 1
    readers = @(
      [ordered]@{
        id = "A"
        displayName = "A"
        age = 22
        archetype = "嗑 CP 型"
        focus = @("chemistry", "名場面", "情緒張力")
        summary = "22 歲，嗑 CP 型，重 chemistry、名場面、情緒張力。"
      },
      [ordered]@{
        id = "B"
        displayName = "B"
        age = 24
        archetype = "娛樂圈題材敏感型"
        focus = @("職場真實感", "輿論線", "節目運作細節")
        summary = "24 歲，娛樂圈題材敏感，重職場真實感、輿論線、節目運作細節。"
      },
      [ordered]@{
        id = "C"
        displayName = "C"
        age = 26
        archetype = "文字描寫控"
        focus = @("意象", "節奏", "伏筆回收", "句子質感")
        summary = "26 歲，文字描寫控，重意象、節奏、伏筆回收、句子質感。"
      },
      [ordered]@{
        id = "D"
        displayName = "D"
        age = 28
        archetype = "情緒代入型"
        focus = @("角色是否讓人心疼", "誤會是否成立", "追妻是否夠痛")
        summary = "28 歲，情緒代入型，重角色是否讓人心疼、誤會是否成立、追妻是否夠痛。"
      },
      [ordered]@{
        id = "E"
        displayName = "E"
        age = 30
        archetype = "結構分析型"
        focus = @("章節功能", "高潮配置", "前後呼應", "收尾完整度")
        summary = "30 歲，結構分析型，重章節功能、高潮配置、前後呼應與收尾完整度。"
      }
    )
  }
}

function Ensure-ReaderProfilesFile {
  param([Parameter(Mandatory = $true)][string]$Path)

  if (Test-Path -LiteralPath $Path) {
    return
  }

  $defaultProfiles = Get-DefaultReaderProfiles | ConvertTo-Json -Depth 10
  Set-Content -LiteralPath $Path -Value $defaultProfiles -Encoding UTF8
}

function Get-RevisionRoundContext {
  param([Parameter(Mandatory = $true)][int]$Round)

  if ($Round -lt 1 -or $Round -gt 3) {
    throw "revision round 僅支援 1-3。"
  }

  $readerProfilesPath = Join-Path $storybookDirectory "reader-profiles.json"
  $roundDirectory = Join-Path $storybookDirectory ("revision-round-{0}" -f $Round)
  $revisionChaptersDirectory = Join-Path $roundDirectory "chapters"
  $readerFeedbackPath = Join-Path $roundDirectory "reader-feedback.md"
  $readerMemoryPath = Join-Path $roundDirectory "reader-memory.json"
  $revisionPlanPath = Join-Path $roundDirectory "revision-plan.json"
  $consistencyReportPath = Join-Path $roundDirectory "consistency-report.json"
  $blueprintRoundPath = Join-Path $storybookDirectory ("blueprint.round-{0}.json" -f $Round)
  $chapterTodosRoundPath = Join-Path $storybookDirectory ("chapter-todos.round-{0}.json" -f $Round)
  $chapterMemoryRoundPath = Join-Path $storybookDirectory ("chapter-memory.round-{0}.json" -f $Round)

  $sourceLabel = "base"
  $sourceBlueprintPath = $blueprintOutputPath
  $sourceTodoPath = $chapterTodosPath
  $sourceMemoryPath = $chapterMemoryPath
  $sourceReaderMemoryPath = $null
  $sourceChaptersDirectory = $draftChaptersDirectory

  if ($Round -gt 1) {
    $previousRound = $Round - 1
    $sourceLabel = "round-$previousRound"
    $sourceBlueprintPath = Join-Path $storybookDirectory ("blueprint.round-{0}.json" -f $previousRound)
    $sourceTodoPath = Join-Path $storybookDirectory ("chapter-todos.round-{0}.json" -f $previousRound)
    $sourceMemoryPath = Join-Path $storybookDirectory ("chapter-memory.round-{0}.json" -f $previousRound)
    $sourceReaderMemoryPath = Join-Path (Join-Path $storybookDirectory ("revision-round-{0}" -f $previousRound)) "reader-memory.json"
    $sourceChaptersDirectory = Join-Path (Join-Path $storybookDirectory ("revision-round-{0}" -f $previousRound)) "chapters"
  }

  return [pscustomobject]@{
    Round = $Round
    ReaderProfilesPath = $readerProfilesPath
    RoundDirectory = $roundDirectory
    RevisionChaptersDirectory = $revisionChaptersDirectory
    ReaderFeedbackPath = $readerFeedbackPath
    ReaderMemoryPath = $readerMemoryPath
    RevisionPlanPath = $revisionPlanPath
    ConsistencyReportPath = $consistencyReportPath
    BlueprintRoundPath = $blueprintRoundPath
    ChapterTodosRoundPath = $chapterTodosRoundPath
    ChapterMemoryRoundPath = $chapterMemoryRoundPath
    SourceLabel = $sourceLabel
    SourceBlueprintPath = $sourceBlueprintPath
    SourceTodoPath = $sourceTodoPath
    SourceMemoryPath = $sourceMemoryPath
    SourceReaderMemoryPath = $sourceReaderMemoryPath
    SourceChaptersDirectory = $sourceChaptersDirectory
    ChapterCount = (Get-ConfiguredChapterCount)
  }
}

function Copy-ChapterSet {
  param(
    [Parameter(Mandatory = $true)][string]$SourceDirectory,
    [Parameter(Mandatory = $true)][string]$DestinationDirectory,
    [Parameter(Mandatory = $true)][int]$ChapterCount
  )

  Ensure-Directory -Path $DestinationDirectory

  for ($i = 1; $i -le $ChapterCount; $i++) {
    $sourcePath = Get-ChapterFilePath -Directory $SourceDirectory -ChapterIndex $i
    $destinationPath = Get-ChapterFilePath -Directory $DestinationDirectory -ChapterIndex $i
    Ensure-FileExists -Path $sourcePath -Hint "請確認來源章節已完整產出。"
    Copy-Item -LiteralPath $sourcePath -Destination $destinationPath -Force
  }
}

