Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
$InfraDir = Join-Path $RepoRoot "infra/cloud/$Provider"
$CloudDir = Join-Path $RepoRoot ".cloud/$Provider"
$KubeFile = Join-Path $CloudDir 'kubeconfig'
$TargetFile = Join-Path $CloudDir 'target.json'
function Native {
 param([string]$Program, [Parameter(ValueFromRemainingArguments=$true)][object[]]$Arguments)
 & $Program @Arguments
 if ($LASTEXITCODE -ne 0) { throw "$Program başarısız. Çıkış kodu: $LASTEXITCODE" }
}
function Assert-Cloud {
 if (-not (Test-Path $TargetFile) -or -not (Test-Path $KubeFile)) { throw 'Önce Connect-Cloud.ps1 çalıştırın.' }
 $script:Target = Get-Content -Raw $TargetFile | ConvertFrom-Json
 if ($Target.provider -ne $Provider -or $Target.context -eq 'docker-desktop') { throw 'Bulut hedefi geçersiz.' }
 $cfg = & kubectl --kubeconfig $KubeFile --context $Target.context config view --minify -o json
 if ($LASTEXITCODE -ne 0) { throw 'Bulut kubeconfig okunamadı.' }
 $server = (($cfg -join "`n") | ConvertFrom-Json).clusters[0].cluster.server
 if ($server -ne $Target.endpoint) { throw 'Küme uç noktası değişmiş; hedefi yeniden doğrulayın.' }
 Native kubectl --kubeconfig $KubeFile --context $Target.context get --raw=/readyz
}
function Check-PlanRecord {
 param([string]$PlanPath,[string]$RecordPath,[string]$Kind)
 if (-not (Test-Path $PlanPath) -or -not (Test-Path $RecordPath)) { throw 'Önce yeni plan oluşturun.' }
 $r = Get-Content -Raw $RecordPath | ConvertFrom-Json
 if ($r.sha256 -ne (Get-FileHash $PlanPath -Algorithm SHA256).Hash -or $r.provider -ne $Provider -or $r.kind -ne $Kind -or $r.endpoint -ne $Target.endpoint -or $r.context -ne $Target.context -or $r.kube_hash -ne (Get-FileHash $KubeFile -Algorithm SHA256).Hash) { throw 'Planın içeriği veya hedefi değişmiş. Yeni plan oluşturun.' }
 return $r
}
function Check-Image {
 param([string]$Image,[string]$Commit)
 if ($Image -notmatch '^ghcr\.io/[a-z0-9][a-z0-9_./-]*@sha256:[0-9a-f]{64}$' -or $Commit -notmatch '^[0-9a-f]{40}$') { throw 'GHCR tam digest ve 40 karakterli kaynak commit gereklidir.' }
}
