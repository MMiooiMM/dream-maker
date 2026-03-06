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
$blueprintOutputPath = Join-Path $storybookDirectory "blueprint.json"
$chapterTodosPath = Join-Path $storybookDirectory "chapter-todos.json"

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

function Get-TodoPrompt {
  @"
你是「DreamMaker 章節拆解 Agent」。

請在工作目錄中直接操作檔案，為每一章輸出可執行寫作 Todo：
1. 讀取藍圖：``$blueprintOutputPath``
2. 逐章拆解成具體任務（場景、對話、角色行為、情緒轉折、伏筆、章尾鉤子）
3. 所有文字使用繁體中文，任務描述需可直接照著寫，不可空泛
4. 請輸出為合法 JSON，並直接覆寫：``$chapterTodosPath``

JSON 必要結構：
{
  "chapters": [
    {
      "chapter": 1,
      "title": "章節簡稱",
      "todos": [
        {
          "id": 1,
          "type": "scene|dialogue|character|emotion|foreshadowing|hook",
          "task": "具體任務描述",
          "hint": "可選提示"
        }
      ]
    }
  ]
}

品質要求：
- 每章至少 8 個 todo，且六種 type 至少各出現一次（不足時可補充）
- todo 必須對應章節藍圖中的事件與情緒曲線

完成後請只回覆：
- 「Todo List 產生完成」
- 一段 3 行內摘要（總章數、總任務數、最關鍵的寫作風險）
"@
}

try {
  if (-not (Get-Command $CodexCli -ErrorAction SilentlyContinue)) {
    throw "找不到 Codex CLI：$CodexCli。請先安裝並確認命令可執行。"
  }

  Write-AgentLog "開始執行 todo workflow..."
  Ensure-Directory -Path $storybookDirectory
  Ensure-FileExists -Path $blueprintOutputPath -Hint "請先執行 blueprint。"

  Invoke-CodexStage -Stage "todo" -Prompt (Get-TodoPrompt)
  Ensure-FileExists -Path $chapterTodosPath -Hint "Codex 未產出 chapter-todos.json，請檢查上方 log。"
  Write-AgentLog "todo workflow 完成。"
}
catch {
  Write-AgentLog "Fatal error: $($_.Exception.Message)"
  exit 1
}
