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
  Ensure-FileExists -Path $blueprintScript -Hint "請確認 story-agent.blueprint.ps1 存在。"
  Ensure-FileExists -Path $todoScript -Hint "請確認 story-agent.todo.ps1 存在。"
  Ensure-FileExists -Path $chapterScript -Hint "請確認 story-agent.chapter.ps1 存在。"
  Ensure-FileExists -Path $feedbackScript -Hint "請確認 story-agent.feedback.ps1 存在。"
  Ensure-FileExists -Path $revisionPlanScript -Hint "請確認 story-agent.revision-plan.ps1 存在。"
  Ensure-FileExists -Path $reviseScript -Hint "請確認 story-agent.revise.ps1 存在。"

  $commonArgs = @(
    "-WorkingDirectory", $resolvedWorkingDirectory,
    "-CodexCli", $CodexCli,
    "-Model", $Model,
    "-MaxRetries", "$MaxRetries"
  )

  Invoke-AgentScript -ScriptPath $blueprintScript -Name "blueprint" -Arguments $commonArgs
  Invoke-AgentScript -ScriptPath $todoScript -Name "todo" -Arguments $commonArgs
  Invoke-AgentScript -ScriptPath $chapterScript -Name "chapter all" -Arguments (@("all") + $commonArgs)

  foreach ($round in 1..3) {
    Invoke-AgentScript -ScriptPath $feedbackScript -Name ("feedback round {0}" -f $round) -Arguments (@("$round") + $commonArgs)
    Invoke-AgentScript -ScriptPath $revisionPlanScript -Name ("revision plan round {0}" -f $round) -Arguments (@("$round") + $commonArgs)
    Invoke-AgentScript -ScriptPath $reviseScript -Name ("revise round {0}" -f $round) -Arguments (@("$round") + $commonArgs)
  }

  Write-AgentLog "完整故事生成與三輪自動修訂流程完成。"
}
catch {
  Write-AgentLog "Fatal error: $($_.Exception.Message)"
  exit 1
}
