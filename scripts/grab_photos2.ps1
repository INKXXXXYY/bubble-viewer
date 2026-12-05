param(
  [Parameter(Mandatory = $true)][string]$Room,
  [Parameter(Mandatory = $true)][string]$OutDir,
  [Parameter(Mandatory = $true)][string]$Parser,
  [Parameter(Mandatory = $true)][string]$MapFile,
  [int]$Count = 30,
  [int]$Swipe = 800,
  [int]$MaxImages = 30
)
# Tap every "no text" row: if the photo viewer opens, hit the download arrow, verify that a new
# file appeared in /sdcard/Bubble_JYP, pull it, and record time -> file.
# Stickers / background just do nothing, so we only press back inside the viewer.
$ErrorActionPreference = 'Continue'
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
$adb = @($env:DSH_ADB, "$env:USERPROFILE\Desktop\_android_setup\platform-tools\adb.exe") |
  Where-Object { $_ -and (Test-Path $_) } | Select-Object -First 1
$serial = "192.168.3.16:5555"
& $adb connect $serial | Out-Null

$map = @{}
if (Test-Path $MapFile) {
  try {
    $raw = Get-Content $MapFile -Raw -Encoding UTF8
    foreach ($k in ($raw | ConvertFrom-Json -AsHashtable).GetEnumerator()) {
      if ($k.Key) { $map[$k.Key] = $k.Value }
    }
  } catch { }
}
$got = 0
function NewestBubbleName { return (& $adb -s $serial shell "ls -t /sdcard/Bubble_JYP 2>/dev/null | head -1" | Out-String).Trim() }
function FocusNow { return (& $adb -s $serial shell "dumpsys window | grep mCurrentFocus" | Out-String) }

for ($k = 1; $k -le $Count -and $got -lt $MaxImages; $k++) {
  if ((FocusNow) -notmatch 'ChatRoomActivity|ContentsViewerActivity') {
    & $adb -s $serial shell "am start -n com.dearu.bubble.jyp/com.everysing.lysn.MainMenuActivity" | Out-Null
    Start-Sleep -Seconds 3
  }
  $ok = $false
  for ($t = 0; $t -lt 3 -and -not $ok; $t++) {
    $r = (& $adb -s $serial shell "uiautomator dump --compressed /sdcard/r.xml 2>&1" | Out-String)
    if ($r -match 'dumped to') { $ok = $true } else { Start-Sleep -Milliseconds 700 }
  }
  if (-not $ok) { continue }
  $xmlPath = Join-Path $env:TEMP ("rows_" + $Room + ".xml")
  & $adb -s $serial pull /sdcard/r.xml $xmlPath 2>&1 | Out-Null
  $rows = @(& node $Parser $xmlPath)
  foreach ($line in $rows) {
    if ($got -ge $MaxImages) { break }
    $p = $line -split '\|'
    if ($p.Count -lt 3) { continue }
    $time = ($p[0] -replace '\s', '')
    $y1 = [int]$p[1]; $y2 = [int]$p[2]
    if (($y2 - $y1) -lt 260) { continue }
    if ($map.ContainsKey($time)) { continue }
    $cy = [int](($y1 + $y2) / 2)
    & $adb -s $serial shell input tap 540 $cy | Out-Null
    Start-Sleep -Milliseconds 2800
    if ((FocusNow) -notmatch 'ContentsViewerActivity') { continue }
    $before = NewestBubbleName
    & $adb -s $serial shell input tap 991 170 | Out-Null
    Start-Sleep -Milliseconds 2800
    $after = NewestBubbleName
    if ($after -and $after -ne $before) {
      $ext = [IO.Path]::GetExtension($after)
      if (-not $ext) { $ext = '.jpg' }
      $leaf = "$Room`_$([regex]::Replace($time, '[^0-9]', ''))$ext"
      $dest = Join-Path $OutDir $leaf
      & $adb -s $serial pull ("/sdcard/Bubble_JYP/" + $after) $dest 2>&1 | Out-Null
      if (Test-Path $dest) { $map[$time] = $leaf; $got++ }
    }
    & $adb -s $serial shell input keyevent 4 | Out-Null
    Start-Sleep -Milliseconds 900
  }
  & $adb -s $serial shell input swipe 540 700 540 (700 + $Swipe) 350 | Out-Null
  Start-Sleep -Milliseconds 1100
}
($map | ConvertTo-Json -Depth 4) | Set-Content $MapFile -Encoding UTF8
"room=$Room images=$got entries=$($map.Count)"
