param(
  [string]$RepoRoot = $PSScriptRoot,
  [string]$Branch = "main",
  [string]$Remote = "origin",
  [int]$DebounceSeconds = 3
)

Set-Location $RepoRoot

$script:Pending = $false
$script:LastChange = Get-Date

function Invoke-Git {
  param(
    [Parameter(Mandatory = $true)]
    [string[]]$Arguments
  )

  & git @Arguments
  if ($LASTEXITCODE -ne 0) {
    throw "git $($Arguments -join ' ') failed with exit code $LASTEXITCODE"
  }
}

function Publish-Changes {
  $status = & git status --porcelain
  if ([string]::IsNullOrWhiteSpace($status)) {
    return
  }

  Invoke-Git -Arguments @("add", "-A")

  $stamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
  $message = "Auto sync $stamp"

  try {
    Invoke-Git -Arguments @("commit", "-m", $message)
  } catch {
    return
  }

  Invoke-Git -Arguments @("push", $Remote, $Branch)
}

$watcher = New-Object System.IO.FileSystemWatcher
$watcher.Path = $RepoRoot
$watcher.IncludeSubdirectories = $true
$watcher.Filter = "*"
$watcher.NotifyFilter = [System.IO.NotifyFilters]'FileName, LastWrite, Size, CreationTime'
$watcher.EnableRaisingEvents = $true

$action = {
  $script:Pending = $true
  $script:LastChange = Get-Date
}

Register-ObjectEvent $watcher Changed -Action $action | Out-Null
Register-ObjectEvent $watcher Created -Action $action | Out-Null
Register-ObjectEvent $watcher Deleted -Action $action | Out-Null
Register-ObjectEvent $watcher Renamed -Action $action | Out-Null

Write-Host "Watching $RepoRoot and auto-pushing to $Remote/$Branch. Press Ctrl+C to stop."

try {
  while ($true) {
    Start-Sleep -Seconds 1

    if (-not $script:Pending) {
      continue
    }

    $elapsed = (Get-Date) - $script:LastChange
    if ($elapsed.TotalSeconds -lt $DebounceSeconds) {
      continue
    }

    $script:Pending = $false
    Publish-Changes
  }
}
finally {
  Get-EventSubscriber | Unregister-Event -Force
  $watcher.Dispose()
}
