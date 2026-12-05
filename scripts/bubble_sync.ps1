param(
  [string[]]$Rooms = @('sy', 'hw', 'bae'),
  [Parameter(Mandatory = $true)][string]$Config,
  [Parameter(Mandatory = $true)][string]$StateFile,
  [Parameter(Mandatory = $true)][string]$Parser,
  [string]$Delta = ""
)

# adb needs a writable TMP; the sandbox blocks %TEMP% for child processes
$safeTmp = Join-Path $PSScriptRoot '_tmp'
New-Item -ItemType Directory -Force -Path $safeTmp | Out-Null
$env:TEMP = $safeTmp
$env:TMP = $safeTmp
# Run the incremental bubble reader for several rooms in a row ("sync").
# ASCII-only source. Calls bubble_delta.ps1 once per room and prints a blank line between rooms.
$ErrorActionPreference = 'Continue'
if (-not $Delta) { $Delta = Join-Path $PSScriptRoot 'bubble_delta.ps1' }

# make sure the wireless adb link is alive before spending minutes on dumps
$adbExe = @($env:DSH_ADB, "$env:USERPROFILE\Desktop\_工具\_android_setup\platform-tools\adb.exe",
  "$env:USERPROFILE\Desktop\_android_setup\platform-tools\adb.exe") | Where-Object { $_ -and (Test-Path $_) } | Select-Object -First 1
if ($adbExe) {
  & $adbExe connect PHONE_IP:5555 | Out-Null
  Start-Sleep -Seconds 1
  $dev = (& $adbExe devices) -join "`n"
  if ($dev -notmatch '192\.168\.3\.16:5555\s+device') { "adb link down; aborting sync"; exit 9 }
}
$allOut = New-Object System.Collections.ArrayList
foreach ($room in $Rooms) {
  "##### ROOM $room #####"
  $out = powershell -NoProfile -ExecutionPolicy Bypass -File $Delta -Room $room -Config $Config -StateFile $StateFile -Parser $Parser 2>&1
  $out
  [void]$allOut.Add("ROOM $room`n" + ($out | Out-String))
  # the old phone sometimes needs more than one try before the chat list renders
  if (($out | Out-String) -match 'room open failed|list dump failed') {
    "##### RETRY $room #####"
    Start-Sleep -Seconds 2
    $retry = powershell -NoProfile -ExecutionPolicy Bypass -File $Delta -Room $room -Config $Config -StateFile $StateFile -Parser $Parser 2>&1
    $retry
    [void]$allOut.Add("RETRY $room`n" + ($retry | Out-String))
  }
  ""
}


# merge the scraped lines into the transcripts so the page/mail pick them up
$nodeExe = 'node'
$bundledNode = Join-Path $env:USERPROFILE '.dsh\dsh-runtimes\dsh-primary-runtime\dependencies\node\bin\node.exe'
if (Test-Path $bundledNode) { $nodeExe = $bundledNode }
$projRoot = Get-ChildItem "$env:USERPROFILE\Desktop" -Directory | Where-Object { Test-Path (Join-Path $_.FullName 'bubble_view\merge_new.js') } | Select-Object -First 1
if ($projRoot) {
  $viewer = Join-Path $projRoot.FullName 'bubble_view'
  $notesDir = Get-ChildItem "$env:USERPROFILE\Desktop" -Directory -Recurse -Depth 2 -ErrorAction SilentlyContinue | Where-Object { Test-Path (Join-Path $_.FullName 'bubble_zh.json') } | Select-Object -First 1
  if ($notesDir) {
    & $nodeExe (Join-Path $viewer 'merge_new.js') (Join-Path $PSScriptRoot '_work') $notesDir.FullName
    & $nodeExe (Join-Path $viewer 'build_data.js')
  }
}
# after the rooms are read, push the viewer to the cloud so the phone sees fresh data
$projDir = Get-ChildItem "$env:USERPROFILE\Desktop" -Directory | Where-Object { Test-Path (Join-Path $_.FullName 'bubble_view\publish.ps1') } | Select-Object -First 1
if ($projDir) {
  $site = Join-Path $projDir.FullName 'bubble_view'
  & powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $site 'publish.ps1') -SiteDir $site 2>&1 | Select-Object -Last 1
}
# report + mail (success or failure)
$post = Join-Path $PSScriptRoot 'post_sync.ps1'
if (Test-Path $post) {
  # only the LAST attempt per room counts: a retry that succeeded is a success
  $bad = 0
  foreach ($chunk in $allOut) {
    $lines = $chunk -split "`n"
    $okLine = @($lines | Where-Object { $_ -match 'ROOM=\S+\s+NEW=' }).Count
    if ($okLine -eq 0) { $bad++ }
  }
  $status = if ($bad -gt 0) { 'fail' } else { 'ok' }
  $summary = ($allOut -join "`n")
  $mailOut = & powershell -NoProfile -ExecutionPolicy Bypass -File $post -Status $status -Summary $summary 2>&1 | Select-Object -Last 1
  $mailOut
}
