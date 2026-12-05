param(
  [Parameter(Mandatory = $true)][string]$Room,
  [Parameter(Mandatory = $true)][string]$OutMap,
  [int]$MaxItems = 25
)
# Expand collapsed quote bubbles ("查看全部") and record old truncated text -> new full text.
# ASCII-only source.
$ErrorActionPreference = 'Continue'
$adb = @($env:DSH_ADB, "$env:USERPROFILE\Desktop\_工具\_android_setup\platform-tools\adb.exe",
  "$env:USERPROFILE\Desktop\_android_setup\platform-tools\adb.exe") |
  Where-Object { $_ -and (Test-Path $_) } | Select-Object -First 1
$serial = "192.168.3.16:5555"
& $adb connect $serial | Out-Null
$tmpXml = Join-Path $env:TEMP 'q.xml'

$map = @{}
if (Test-Path $OutMap) {
  (Get-Content $OutMap -Raw -Encoding UTF8 | ConvertFrom-Json).PSObject.Properties |
    ForEach-Object { $map[$_.Name] = $_.Value }
}

function DumpText {
  & $adb -s $serial shell "uiautomator dump --compressed /sdcard/q.xml" 2>&1 | Out-Null
  & $adb -s $serial pull /sdcard/q.xml $tmpXml 2>&1 | Out-Null
  if (-not (Test-Path $tmpXml)) { return '' }
  return [IO.File]::ReadAllText($tmpXml, [Text.Encoding]::UTF8)
}

function NodeTexts([string]$xml) {
  $out = @()
  foreach ($m in [regex]::Matches($xml, '<node[^>]*>')) {
    $tag = $m.Value
    if ($tag -notmatch 'text="([^"]*)"') { continue }
    $t = [System.Net.WebUtility]::HtmlDecode($matches[1]).Trim()
    if (-not $t) { continue }
    if ($tag -notmatch 'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"') { continue }
    $out += [pscustomobject]@{
      text = $t
      cx = [int]((([int]$matches[1]) + ([int]$matches[3])) / 2)
      cy = [int]((([int]$matches[2]) + ([int]$matches[4])) / 2)
    }
  }
  return $out
}

$done = 0
for ($round = 1; $round -le $MaxItems; $round++) {
  $xml = DumpText
  if (-not $xml) { break }
  $nodes = NodeTexts $xml
  $target = $nodes | Where-Object { $_.text -like '*查看全部*' } | Select-Object -First 1
  $tries = 0
  while (-not $target -and $tries -lt 30) {
    & $adb -s $serial shell input swipe 540 700 540 1500 300 | Out-Null
    Start-Sleep -Milliseconds 1100
    $xml = DumpText
    if (-not $xml) { break }
    $nodes = NodeTexts $xml
    $target = $nodes | Where-Object { $_.text -like '*查看全部*' } | Select-Object -First 1
    $tries++
  }
  if (-not $target) { break }
  $before = $target.text
  $prefix = $before.Substring(0, [Math]::Min(18, $before.Length))
  & $adb -s $serial shell input tap $target.cx $target.cy | Out-Null
  Start-Sleep -Milliseconds 1400
  $xml2 = DumpText
  if (-not $xml2) { break }
  $after = (NodeTexts $xml2) | Where-Object { $_.text.StartsWith($prefix) -and $_.text.Length -gt $before.Length } | Select-Object -First 1
  if ($after) {
    if (-not $map.ContainsKey($before)) { $map[$before] = $after.text; $done++ }
  }
  & $adb -s $serial shell input swipe 540 700 540 1500 300 | Out-Null
  Start-Sleep -Milliseconds 900
}
($map | ConvertTo-Json -Depth 3) | Set-Content $OutMap -Encoding UTF8
"expanded=$done total=$($map.Count) map=$OutMap"
