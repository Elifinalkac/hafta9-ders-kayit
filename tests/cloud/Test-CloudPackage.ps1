Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$Provider = 'aws'
. "$PSScriptRoot/../../scripts/cloud/Cloud-Common.ps1"
$checks = 0
function Expect-Reject([scriptblock]$Action) {
 $rejected = $false
 try { & $Action } catch { $rejected = $true }
 if (-not $rejected) { throw 'Geçersiz girdi kabul edildi.' }
}
$all = Get-ChildItem (Join-Path $RepoRoot 'scripts/cloud') -Filter *.ps1
foreach ($file in $all) {
 $tokens=$null; $parseErrors=$null
 [System.Management.Automation.Language.Parser]::ParseFile($file.FullName,[ref]$tokens,[ref]$parseErrors) | Out-Null
 if ($parseErrors.Count) { throw "PowerShell sözdizimi: $($file.Name)" }
}
$checks++
$module = Get-Content -Raw (Join-Path $RepoRoot 'infra/modules/course_service/main.tf')
if ($module -notmatch '(?s)container\s*\{.*?security_context\s*\{[^}]*run_as_non_root\s*=\s*true') { throw 'Ek 2 ortak modülünde konteyner düzeyinde run_as_non_root=true bulunamadı.' }
$checks++
Check-Image ('ghcr.io/example/service@sha256:' + ('a'*64)) ('b'*40)
Expect-Reject { Check-Image 'ghcr.io/example/service:latest' ('b'*40) }
Expect-Reject { Check-Image ('ghcr.io/example/service@sha256:' + ('a'*64)) 'main' }
$checks++
$tempDir = Join-Path ([System.IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory $tempDir | Out-Null
try {
 $KubeFile=Join-Path $tempDir 'kubeconfig'; Set-Content $KubeFile 'test'
 $Target=[pscustomobject]@{ endpoint='https://cloud.example'; context='hafta9-aws' }
 $plan=Join-Path $tempDir 'test.tfplan'; Set-Content $plan 'plan'
 $record=Join-Path $tempDir 'test.json'
 @{ sha256=(Get-FileHash $plan).Hash; provider='aws'; kind='Plan'; endpoint=$Target.endpoint; context=$Target.context; kube_hash=(Get-FileHash $KubeFile).Hash } | ConvertTo-Json | Set-Content $record
 $null=Check-PlanRecord $plan $record 'Plan'; $checks++
 Set-Content $plan 'changed'; Expect-Reject { Check-PlanRecord $plan $record 'Plan' }; $checks++
 Set-Content $plan 'plan'; $Target.context='docker-desktop'
 Expect-Reject { Check-PlanRecord $plan $record 'Plan' }; $checks++
} finally { Remove-Item -Recurse -Force $tempDir }
if ($checks -ne 6) { throw 'Altı kontrol tamamlanmadı.' }
$global:LASTEXITCODE=0
Write-Host '6 bulut paket kontrolü geçti. Gerçek bulut veya Kubernetes kullanılmadı.'
