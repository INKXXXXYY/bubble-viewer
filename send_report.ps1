param(
  [Parameter(Mandatory = $true)][string]$Status,      # ok | fail
  [string]$Summary = "",
  [string[]]$Attachments = @(),
  [string]$Config = "C:\Users\hqy0309\Desktop\资料\配置与凭据\mail.json"
)
# Send the bubble sync report by mail. Reads SMTP settings from $Config:
# { "host": "...", "port": 465, "user": "...", "pass": "...", "from": "...", "to": ["..."] }
$ErrorActionPreference = 'Continue'
Add-Type -AssemblyName System.Net.Mail -ErrorAction SilentlyContinue
if (-not (Test-Path $Config)) { "mail config missing: $Config"; exit 3 }
$cfg = Get-Content $Config -Raw -Encoding UTF8 | ConvertFrom-Json

$subject = if ($Status -eq 'ok') { "[bubble] 同步成功 " + (Get-Date -Format 'MM-dd HH:mm') } else { "[bubble] 同步失败 " + (Get-Date -Format 'MM-dd HH:mm') }

$body = @"
<html><body style="font-family:-apple-system,'Segoe UI',sans-serif;font-size:14px;line-height:1.6;color:#222">
<h2 style="margin:0 0 12px">bubble 同步报告 · $Status</h2>
<p style="color:#666;margin:0 0 16px">$((Get-Date).ToString('yyyy-MM-dd HH:mm:ss'))</p>
<pre style="white-space:pre-wrap;background:#f6f7f9;padding:12px;border-radius:8px">$([System.Net.WebUtility]::HtmlEncode($Summary))</pre>
<p style="color:#999;font-size:12px;margin-top:18px">完整聊天记录见附件</p>
</body></html>
"@

try {
  $msg = New-Object System.Net.Mail.MailMessage
  $msg.From = New-Object System.Net.Mail.MailAddress($cfg.from)
  foreach ($t in @($cfg.to)) { $msg.To.Add($t) }
  $msg.Subject = $subject
  $msg.Body = $body
  $msg.IsBodyHtml = $true
  foreach ($a in $Attachments) {
    if ($a -and (Test-Path $a)) { $msg.Attachments.Add((New-Object System.Net.Mail.Attachment($a))) }
  }
  $smtp = New-Object System.Net.Mail.SmtpClient($cfg.host, [int]$cfg.port)
  $smtp.EnableSsl = $true
  $smtp.Credentials = New-Object System.Net.NetworkCredential($cfg.user, $cfg.pass)
  $smtp.Send($msg)
  "mail sent -> " + ($cfg.to -join ',')
} catch {
  "mail failed: " + $_.Exception.Message
  exit 4
}
