param(
  [Parameter(Mandatory = $true)][string]$Room,
  [Parameter(Mandatory = $true)][string]$OutDir,
  [Parameter(Mandatory = $true)][string]$Parser,
  [int]$Count = 12,
  [int]$Swipe = 800
)
# Crop every "no text" chat row (photo / video cover / sticker) out of the screenshots
# while scrolling a room. Writes PNGs + a JSON map of time -> file name. ASCII-only source.
$ErrorActionPreference = 'Continue'
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
Add-Type -AssemblyName System.Drawing

$candidates = @($env:DSH_ADB, "$env:USERPROFILE\Desktop\_android_setup\platform-tools\adb.exe",
  "$env:USERPROFILE\.dsh\skills\android-phone-control\platform-tools\adb.exe")
$adb = $candidates | Where-Object { $_ -and (Test-Path $_) } | Select-Object -First 1
if (-not $adb) { "adb not found"; exit 3 }
$serial = "192.168.3.16:5555"
& $adb connect $serial | Out-Null

$map = @{}
$shotPath = Join-Path $env:TEMP ("shot_" + $Room + ".png")
$xmlPath = Join-Path $env:TEMP ("dump_" + $Room + ".xml")
$idx = 0

for ($k = 1; $k -le $Count; $k++) {
  $ok = $false
  for ($try = 0; $try -lt 3 -and -not $ok; $try++) {
    $r = (& $adb -s $serial shell "uiautomator dump --compressed /sdcard/r.xml 2>&1" | Out-String)
    if ($r -match 'dumped to') { $ok = $true } else { Start-Sleep -Milliseconds 800 }
  }
  if (-not $ok) { "round $k dump failed"; continue }
  & $adb -s $serial pull /sdcard/r.xml $xmlPath 2>&1 | Out-Null
  $rows = & node $Parser $xmlPath
  & $adb -s $serial shell screencap -p /sdcard/s.png | Out-Null
  & $adb -s $serial pull /sdcard/s.png $shotPath 2>&1 | Out-Null
  if (-not (Test-Path $shotPath)) { continue }
  $img = [System.Drawing.Image]::FromFile($shotPath)
  foreach ($line in $rows) {
    $p = $line -split '\|'
    if ($p.Count -lt 3) { continue }
    $time = $p[0]; $y1 = [int]$p[1]; $y2 = [int]$p[2]
    if ($y2 - $y1 -lt 180) { continue }
    if ($y2 - $y1 -gt 820) { continue }
    $h = [Math]::Min($y2 - $y1 - 10, 1200)
    $top = $y1 + 5
    if ($top + $h -gt $img.Height) { $h = $img.Height - $top }
    if ($h -lt 120) { continue }
    $idx++
    $name = "$Room`_$($idx)_$([regex]::Replace($time, '[^0-9]', '')).png"
    $bmp = New-Object System.Drawing.Bitmap 900, $h
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.DrawImage($img, (New-Object System.Drawing.Rectangle 0,0,900,$h), (New-Object System.Drawing.Rectangle 140,$top,900,$h), [System.Drawing.GraphicsUnit]::Pixel)
    $g.Dispose()
    $bmp.Save((Join-Path $OutDir $name), [System.Drawing.Imaging.ImageFormat]::Png); $bmp.Dispose()
    if (-not $map.ContainsKey($time)) { $map[$time] = $name }
  }
  $img.Dispose()
  & $adb -s $serial shell input swipe 540 700 540 (700 + $Swipe) 350 | Out-Null
  Start-Sleep -Milliseconds 1200
}
$mapFile = Join-Path $OutDir ("$Room`_imgs.json")
($map | ConvertTo-Json -Depth 4) | Set-Content $mapFile -Encoding UTF8
"cropped=$idx map=$mapFile"
