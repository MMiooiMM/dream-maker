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
$sharedConfigDirectory = Join-Path $resolvedWorkingDirectory "shared\story-config"
$blocksJsonPath = Join-Path $sharedConfigDirectory "blocks.json"
$optionsJsonPath = Join-Path $sharedConfigDirectory "options.json"
$blueprintOutputPath = Join-Path $storybookDirectory "blueprint.json"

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

function Get-BlueprintPrompt {
  @"
你是「DreamMaker 故事總編輯 Agent」。

請在工作目錄中直接操作檔案，執行完整藍圖生成流程，並遵守以下規則：
1. 讀取故事主設定：``$storyConfigPath``
2. 讀取事件與選項字典：``$blocksJsonPath``、``$optionsJsonPath``
3. 依據設定產生完整章節藍圖，所有文字使用繁體中文。
4. 角色姓名、身份、性格與關係必須嚴格沿用使用者設定，不可擅自更名或重寫核心設定。
5. 請輸出為合法 JSON，並直接覆寫：``$blueprintOutputPath``
6. 章節數必須與 story-config.json 的 chapterCount 一致（缺省時預設 12）

JSON 建議結構（可補充欄位，但不得刪除必要欄位）：
{
  "meta": {
    "chapterCount": 12,
    "language": "zh-TW"
  },
  "characters": {
    "maleLead": { ... },
    "femaleLead": { ... },
    "supporting": [ ... ]
  },
  "chapters": [
    {
      "chapter": 1,
      "title": "章節標題",
      "chapterGoal": "本章目標",
      "pov": "主視角",
      "emotionalCurve": {
        "start": "開場情緒",
        "middle": "中段情緒",
        "end": "結尾情緒"
      },
      "events": [
        {
          "blockId": "event_block_id",
          "blockNameZh": "事件中文名",
          "beat": "本章如何執行這個事件",
          "effects": ["情感/關係/情節效果"],
          "notes": "寫作提醒"
        }
      ],
      "characterFocus": {
        "maleLead": "男主本章驅動與盲點",
        "femaleLead": "女主本章驅動與盲點"
      },
      "sceneDesign": {
        "opening": "開場場景",
        "midpoint": "中段轉折場景",
        "climax": "高潮場景"
      },
      "endingHook": {
        "type": "懸念類型",
        "execution": "收尾方式"
      }
    }
  ]
}

完成後請只回覆：
- 「藍圖產生完成」
- 一段 3 行內摘要（章節數、主衝突、整體節奏）
"@
}

try {
  if (-not (Get-Command $CodexCli -ErrorAction SilentlyContinue)) {
    throw "找不到 Codex CLI：$CodexCli。請先安裝並確認命令可執行。"
  }

  Write-AgentLog "開始執行 blueprint workflow..."
  Ensure-Directory -Path $storybookDirectory
  Ensure-FileExists -Path $storyConfigPath -Hint "請先從 Web 設定器匯出 story-config.json 到 storybook/。"
  Ensure-FileExists -Path $blocksJsonPath -Hint "請確認 shared/story-config/blocks.json 存在。"
  Ensure-FileExists -Path $optionsJsonPath -Hint "請確認 shared/story-config/options.json 存在。"

  Invoke-CodexStage -Stage "blueprint" -Prompt (Get-BlueprintPrompt)
  Ensure-FileExists -Path $blueprintOutputPath -Hint "Codex 未產出 blueprint.json，請檢查上方 log。"
  Write-AgentLog "blueprint workflow 完成。"
}
catch {
  Write-AgentLog "Fatal error: $($_.Exception.Message)"
  exit 1
}
