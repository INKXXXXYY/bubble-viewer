param(
  [Parameter(Mandatory = $true)][string]$OutDir,
  [int]$Rounds = 40,
  [int]$Step = 420,
  [int]$MaxGap = 3
)
# Continuity-checked scroll back through a chat: dumps a screen, scrolls a small step,
# and verifies the next screen overlaps the previous one. Reports any gap it could not
# bridge instead of silently skipping a block.
$ErrorActionPreference = 'Continue'
$adb = @($env:DSH_ADB,
  "$env:USERPROFILE\Desktop\_\u5de5\u5177\_android_setup\platform-tools\adb.exe",
  "$env:USERPROFILE\Desktop\_android_setup\platform-tools\adb.exe") |
  Where-Object { $_ -and (Test-Path $_) } | Select-Object -First 1
if (-not $adb) { "adb not found"; exit 3 }
$serial = "PHONE_IP:5555"
& $adb connect $serial | Out-Null
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null

$prevTail = @()
$n = 0
$gaps = 0
for ($i = 1; $i -le $Rounds; $i++) {
  $ok = $false
  for ($t = 0; $t -lt 4 -and -not $ok; $t++) {
    $r = (& $adb -s $serial shell "uiautomator dump --compressed /sdcard/b.xml 2>&1" | Out-String)
    if ($r -match 'dumped to') { $ok = $true } else { Start-Sleep -Milliseconds 900 }
  }
  if (-not $ok) { continue }
  $leaf = Join-Path $OutDir ("ui_{0:00}.xml" -f $i)
  & $adb -s $serial pull /sdcard/b.xml $leaf 2>&1 | Out-Null
  $sz = (Get-Item $leaf -ErrorAction SilentlyContinue).Length
  if (-not $sz -or $sz -lt 4000) { "round ${i}: empty dump ($sz bytes)"; Start-Sleep -Seconds 1; continue }
  $n++

  # check overlap with the previous screen
  $txt = (& $adb -s $serial shell "cat /sdcard/b.xml") -join "`n"
  $texts = [regex]::Matches($txt, 'text="([^"]{4,})"') | ForEach-Object { $_.Groups[1].Value }
  $head = @($texts | Select-Object -First 6)
  if ($prevTail.Count -gt 0) {
    $overlap = 0
    foreach ($h in $head) { if ($prevTail -contains $h) { $overlap++ } }
    if ($overlap -eq 0) { $gaps++; "round ${i}: GAP - no overlap with previous screen" }
  }
  $prevTail = @($texts | Select-Object -Last 6)

  & $adb -s $serial shell input swipe 540 900 540 (900 + $Step) 320 | Out-Null
  Start-Sleep -Milliseconds 700
}
"screens=$n gaps=$gaps out=$OutDir"
