param(
  [Parameter(Mandatory = $true)][string]$Room,
  [Parameter(Mandatory = $true)][string]$Config,
  [Parameter(Mandatory = $true)][string]$StateFile,
  [int]$MaxRounds = 12,
  [int]$Swipe = 600,
  [Parameter(Mandatory = $true)][string]$Parser
)
# Incremental reader for one bubble chat room: opens the room, dumps rendered text,
# stops when it reaches the previously seen line, prints only the new lines.
# ASCII-only source (PowerShell 5.1 reads BOM-less scripts as ANSI; CJK literals break).
$ErrorActionPreference = 'Continue'
function N([string]$s) { return (($s -replace '\s+', '')) }
if (-not $Config) { "need -Config"; exit 2 }
if (-not $StateFile) { "need -StateFile"; exit 2 }

$candidates = @($env:DSH_ADB,
  "$env:USERPROFILE\Desktop\_android_setup\platform-tools\adb.exe",
  "$env:USERPROFILE\.dsh\skills\android-phone-control\platform-tools\adb.exe")
$adb = $candidates | Where-Object { $_ -and (Test-Path $_) } | Select-Object -First 1
if (-not $adb) { "adb not found"; exit 3 }
$serial = "PHONE_IP:5555"
& $adb connect $serial | Out-Null
# 0) wake + unlock (the phone locks itself; without this the dump is the lock screen)
& $adb -s $serial shell input keyevent 224 | Out-Null
& $adb -s $serial shell wm dismiss-keyguard | Out-Null
Start-Sleep -Milliseconds 600
& $adb -s $serial shell input swipe 540 2000 540 600 200 | Out-Null
Start-Sleep -Milliseconds 800

$cfg = Get-Content $Config -Raw -Encoding UTF8 | ConvertFrom-Json
$titles = @($cfg.$Room.titles) | Where-Object { $_ }
if (-not $titles -or $titles.Count -eq 0) { "unknown room id: $Room"; exit 2 }

$work = Join-Path (Join-Path $PSScriptRoot '_work') $Room
if (Test-Path $work) { Remove-Item $work -Recurse -Force }
New-Item -ItemType Directory -Force -Path $work | Out-Null

function Dump-To([string]$leaf) {
for ($i = 0; $i -lt 8; $i++) {
    $r = (& $adb -s $serial shell "uiautomator dump --compressed /sdcard/x.xml 2>&1" | Out-String)
    if ($r -match 'dumped to') {
      & $adb -s $serial pull /sdcard/x.xml (Join-Path $work $leaf) 2>&1 | Out-Null
      if ((Get-Item (Join-Path $work $leaf) -ErrorAction SilentlyContinue).Length -gt 4000) {
        & $adb -s $serial shell screencap -p /sdcard/s.png | Out-Null
        & $adb -s $serial pull /sdcard/s.png (Join-Path $work ('shot_' + $leaf -replace '\.xml$','.png')) 2>&1 | Out-Null
        return $true
      }
    }
    Start-Sleep -Milliseconds 2500
  }
  return $false
}

# 1) bring the app to front WITHOUT force-stopping it (force-stop makes it render blank)
& $adb -s $serial shell input keyevent 3 | Out-Null
Start-Sleep -Milliseconds 800
& $adb -s $serial shell "monkey -p com.dearu.bubble.jyp -c android.intent.category.LAUNCHER 1" 2>&1 | Out-Null
Start-Sleep -Seconds 9
# 1a) if the app is left in a photo viewer or a popup sheet, back out first
for ($g = 0; $g -lt 4; $g++) {
  $fz = (& $adb -s $serial shell "dumpsys window | grep mCurrentFocus" | Out-String)
  if ($fz -match 'ContentsViewerActivity') { & $adb -s $serial shell input keyevent 4 | Out-Null; Start-Sleep -Milliseconds 900; continue }
  if ($fz -match 'TextEditActivity|EditActivity|Dialog') { & $adb -s $serial shell input keyevent 4 | Out-Null; Start-Sleep -Milliseconds 900; continue }
  if ($fz -match 'com\.android\.settings') { & $adb -s $serial shell input tap 540 2120 | Out-Null; Start-Sleep -Milliseconds 700; continue }
  break
}
# 1b) when a promo popup covers the chat list, untick 'do not show' and close it
$probe = '/sdcard/pd.xml'
for ($p = 0; $p -lt 3; $p++) {
  & $adb -s $serial shell "uiautomator dump --compressed $probe" 2>&1 | Out-Null
  $pd = Join-Path $work 'probe.xml'
  & $adb -s $serial pull $probe $pd 2>&1 | Out-Null
  $sz = 0
  if (Test-Path $pd) { $sz = (Get-Item $pd).Length }
  if ($sz -gt 6000) { break }
  & $adb -s $serial shell input tap 446 2007 | Out-Null
  Start-Sleep -Milliseconds 500
  & $adb -s $serial shell input tap 946 399 | Out-Null
  Start-Sleep -Seconds 2
}

# 2) find the room row by exact title text, tap its center
if (-not (Dump-To 'list.xml')) { "list dump failed"; exit 5 }
$listXml = [IO.File]::ReadAllText((Join-Path $work 'list.xml'), [Text.Encoding]::UTF8)
$hit = $null
$all = @()
foreach ($m in [regex]::Matches($listXml, '<node[^>]*text="([^"]*)"[^>]*bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"')) {
  $cand = [System.Net.WebUtility]::HtmlDecode($m.Groups[1].Value).Trim()
  $candN = ($cand -replace '&#\d+;', '').Trim()
  if ($candN.Length -lt 2) { continue }
  $b = @([int]$m.Groups[2].Value, [int]$m.Groups[3].Value, [int]$m.Groups[4].Value, [int]$m.Groups[5].Value)
  $all += [pscustomobject]@{ t = $candN; b = $b }
  if (-not $hit) {
    if ($titles | Where-Object { $_ -and ($candN.Length -ge 3) -and ($candN.StartsWith((($_ -replace '&#\d+;', '').Trim()).Substring(0,[Math]::Min(3,(($_ -replace '&#\d+;', '').Trim()).Length)))) }) {
      $hit = @([int]$b[0], [int]$b[1], [int]$b[2], [int]$b[3])
    }
  }
}
# fallback: name changed -> take the first row below the header, verification will confirm
if (-not $hit) {
  foreach ($row in $all) {
    if ($row.b[1] -lt 300) { continue }
    $hit = @([int]$row.b[0], [int]$row.b[1], [int]$row.b[2], [int]$row.b[3])
    break
  }
}
$cx = [int](($hit[0] + $hit[2]) / 2)
$cy = [int](($hit[1] + $hit[3]) / 2)
# 2a) verify we really opened the intended room; retry up to 3 times
$want = ($titles | Select-Object -First 1).Trim()
$wantHead = $want.Substring(0, [Math]::Min(3, $want.Length))
$inRoom = $false
for ($tryRoom = 0; $tryRoom -lt 3 -and -not $inRoom; $tryRoom++) {
  & $adb -s $serial shell input tap $cx $cy | Out-Null
  Start-Sleep -Seconds 3
  & $adb -s $serial shell "uiautomator dump --compressed /sdcard/v.xml" | Out-Null
  & $adb -s $serial pull /sdcard/v.xml (Join-Path $work "verify.xml") 2>&1 | Out-Null
  $vx = [IO.File]::ReadAllText((Join-Path $work "verify.xml"), [Text.Encoding]::UTF8)
  $tag = [regex]::Match($vx, '<node[^>]*room_title_name[^>]*>').Value
  $vt = [regex]::Match($tag, 'text="([^"]*)"').Groups[1].Value
  $vt = ([System.Net.WebUtility]::HtmlDecode($vt) -replace '&#\d+;', '').Trim()
  if (-not $vt) { $inRoom = $true }
  elseif ($vt.StartsWith($wantHead)) { $inRoom = $true }
  else { & $adb -s $serial shell input keyevent 4 | Out-Null; Start-Sleep -Milliseconds 800 }
}
if (-not $inRoom) { "room open failed after 3 tries: $Room"; exit 7 }

# 2b) pin to newest (the app restores the previous scroll position)
for ($i = 0; $i -lt 8; $i++) { & $adb -s $serial shell input swipe 540 1900 540 600 200 | Out-Null; Start-Sleep -Milliseconds 250 }
Start-Sleep -Milliseconds 900

# 3) dump newest screen, then walk up until the previous line is seen
$state = @{}
if (Test-Path $StateFile) {
  $raw = Get-Content $StateFile -Raw -Encoding UTF8
  if ($raw.Trim()) { (ConvertFrom-Json $raw).PSObject.Properties | ForEach-Object { $state[$_.Name] = @($_.Value) } }
}
$prev = @()
if ($state.ContainsKey($Room)) { $prev = @($state[$Room]) }
$seen = @()
$found = $false
for ($r = 1; $r -le $MaxRounds; $r++) {
  $leaf = "ui_{0:D2}.xml" -f $r
  if (-not (Dump-To $leaf)) { break }
  Push-Location $work
  & node $Parser $work (Join-Path $work 'cur.txt') | Out-Null
  Pop-Location
  $cur = @(Get-Content (Join-Path $work 'cur.txt') -Encoding UTF8)
  if ($cur.Count -gt 0) { $seen = $cur }
  if ($prev.Count -gt 0) {
    if ($prev.Count -gt 0) { $last = $prev[-1]; if (($cur | ForEach-Object { N $_ }) -contains (N $last)) { $found = $true } }
  }
  if ($found) { break }
  & $adb -s $serial shell input swipe 540 900 540 (900 + $Swipe) 350 | Out-Null
  Start-Sleep -Milliseconds 1200
}

# 4) print + update state
$new = @()
if ($prev.Count -eq 0) {
  $new = $seen
} else {
  $idx = -1
  for ($i = $seen.Count - 1; $i -ge 0; $i--) { if (($prev | ForEach-Object { N $_ }) -contains (N $seen[$i])) { $idx = $i; break } }
  if ($idx -ge 0 -and $idx -lt ($seen.Count - 1)) { $new = $seen[($idx + 1)..($seen.Count - 1)] }
  elseif ($idx -lt 0) { $new = @("[WARN] previous position not found in this window") + $seen }
}
if ($seen.Count -gt 0) { $state[$Room] = @($seen[($seen.Count - [Math]::Min(20, $seen.Count))..($seen.Count - 1)] | ForEach-Object { N $_ }) }
if ($new.Count -gt 0) { $new | Set-Content (Join-Path $work 'new.txt') -Encoding UTF8 }
$state | ConvertTo-Json -Depth 4 | Set-Content $StateFile -Encoding UTF8

& $adb -s $serial shell input keyevent 3 | Out-Null
"ROOM=$Room  NEW=$($new.Count)  SCANNED=$($seen.Count)"
$shots = Get-ChildItem $work -Filter 'shot_*.png' -ErrorAction SilentlyContinue | Select-Object -ExpandProperty FullName
if ($shots) { 'SHOTS=' + ($shots -join ';') }
$new
