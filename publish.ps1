param(
  [Parameter(Mandatory = $true)][string]$SiteDir,
  [string]$Remote = "root@your-server",
  [string]$RemoteDir = "/var/www/bubble",
  [string]$StateFile = "$env:LOCALAPPDATA\bubble_view\publish_state.json"
)
# Push the viewer to the cloud server: data.json always, images only when new/changed.
# ASCII-only source.
$ErrorActionPreference = 'Continue'

$dataPath = Join-Path $SiteDir 'data.json'
if (-not (Test-Path $dataPath)) { "data.json missing"; exit 3 }

# 1) data.json (small, always)
& scp -o BatchMode=yes (Join-Path $SiteDir 'index.html') "$Remote`:$RemoteDir/index.html" 2>&1 | Out-Null
& scp -o BatchMode=yes $dataPath "$Remote`:$RemoteDir/data.json" 2>&1 | Out-Null
if ($LASTEXITCODE -ne 0) { "data.json upload failed"; exit 4 }
# translate anything still missing, right on the server
& ssh -o BatchMode=yes $Remote "cd /opt && node prefill.js 2>&1 | tail -2" 2>&1 | Out-Null

# 2) images: upload only files that are new or whose size changed
$imgDir = Join-Path $SiteDir 'images'
New-Item -ItemType Directory -Force -Path (Split-Path $StateFile) | Out-Null
$state = @{}
if (Test-Path $StateFile) {
  (Get-Content $StateFile -Raw -Encoding UTF8 | ConvertFrom-Json).PSObject.Properties |
    ForEach-Object { $state[$_.Name] = [string]$_.Value }
}
$changed = @()
foreach ($f in Get-ChildItem $imgDir -File) {
  $sig = "$($f.Length)"
  if (-not $state.ContainsKey($f.Name) -or $state[$f.Name] -ne $sig) { $changed += $f }
}
$uploaded = 0
if ($changed.Count -gt 0) {
  foreach ($f in $changed) {
    & scp -o BatchMode=yes $f.FullName "$Remote`:$RemoteDir/images/$($f.Name)" 2>&1 | Out-Null
    if ($LASTEXITCODE -eq 0) { $state[$f.Name] = "$($f.Length)"; $uploaded++ }
  }
}

($state | ConvertTo-Json -Depth 3) | Set-Content $StateFile -Encoding UTF8
"published: data.json ok, images=$uploaded (total tracked $($state.Count))"
