param(
 [Parameter(Mandatory=$true)][ValidateSet('aws','azure','gcp')][string]$Provider,
 [Parameter(Mandatory=$true)][ValidateSet('bootstrap','app')][string]$Layer,
 [Parameter(Mandatory=$true)][ValidateSet('Init','Plan','Show','Apply','DestroyPlan','DestroyApply')][string]$Action,
 [string]$ImageRef, [string]$ExpectedCommit,
 [string]$Banner='Bulutta Ders Kayıt Hizmeti', [string]$ConfirmTarget
)
. "$PSScriptRoot/Cloud-Common.ps1"
Assert-Cloud
if ($Layer -eq 'bootstrap' -and $Action -in @('DestroyPlan','DestroyApply')) {
 $existingApp = & kubectl --kubeconfig $KubeFile --context $Target.context -n hafta9 get deployment ders-kayit --ignore-not-found -o name
 if ($LASTEXITCODE -ne 0) { throw 'Uygulama kaldırma kontrolü başarısız.' }
 if ($existingApp) { throw 'Önce app katmanını Terraform ile kaldırın.' }
}
$dir = Join-Path $RepoRoot "infra/cloud-$Layer"
# Separate provider data directory AND state for each cloud and layer.
$oldData = $env:TF_DATA_DIR
try {
 $env:TF_DATA_DIR = Join-Path $CloudDir "tfdata-$Layer"
 $statePath = (Join-Path $CloudDir "$Layer.tfstate").Replace('\','/')
 if ($Action -eq 'Init') {
   Native terraform "-chdir=$dir" init -reconfigure -lockfile=readonly "-backend-config=path=$statePath"
   Native terraform "-chdir=$dir" validate
   return
 }
 $planPath = Join-Path $CloudDir "$Layer.tfplan"
 $recordPath = Join-Path $CloudDir "$Layer-plan.json"
 if ($Action -eq 'Show') {
   Native terraform "-chdir=$dir" show $planPath
   return
 }
 if ($Action -in @('Plan','DestroyPlan')) {
   $vars = @("-var=kubeconfig_path=$($KubeFile.Replace('\','/'))", "-var=context=$($Target.context)")
   if ($Layer -eq 'app') {
     if ($Action -eq 'DestroyPlan') {
       $lastPath = Join-Path $CloudDir 'last-deployment.json'
       if (Test-Path $lastPath) {
         $last = Get-Content -Raw $lastPath | ConvertFrom-Json
         $ImageRef=$last.image_ref; $ExpectedCommit=$last.expected_commit
       }
     }
     Check-Image $ImageRef $ExpectedCommit
     # A failed first apply may leave state without a last-deployment record; explicit image/commit is accepted.
     $vars += @("-var=image_ref=$ImageRef", "-var=banner=$Banner")
   }
   $args = @("-chdir=$dir",'plan','-input=false',"-out=$planPath") + $vars
   if ($Action -eq 'DestroyPlan') { $args += '-destroy' }
   Native terraform @args
   @{ sha256=(Get-FileHash $planPath -Algorithm SHA256).Hash; provider=$Provider; context=$Target.context; endpoint=$Target.endpoint; kind=$Action; kube_hash=(Get-FileHash $KubeFile -Algorithm SHA256).Hash; image_ref=$ImageRef; expected_commit=$ExpectedCommit } | ConvertTo-Json | Set-Content $recordPath -Encoding UTF8
   Write-Host "İnceleme: terraform -chdir=$dir show $planPath"
 } else {
   $kind = if ($Action -eq 'DestroyApply') { 'DestroyPlan' } else { 'Plan' }
   $r = Check-PlanRecord $planPath $recordPath $kind
   $expected = "$Provider/$($Target.account)/hafta9"
   if ($ConfirmTarget -ne $expected) { throw "-ConfirmTarget '$expected' gereklidir." }
   Native terraform "-chdir=$dir" apply -input=false $planPath
   if ($Layer -eq 'app' -and $Action -eq 'Apply') {
     Native kubectl --kubeconfig $KubeFile --context $Target.context -n hafta9 rollout status deployment/ders-kayit --timeout=180s
     $r | ConvertTo-Json | Set-Content (Join-Path $CloudDir 'last-deployment.json') -Encoding UTF8
   }
   if ($Layer -eq 'bootstrap' -and $Action -eq 'DestroyApply') {
     Remove-Item (Join-Path $CloudDir 'api-token.txt') -ErrorAction SilentlyContinue
   }
   Remove-Item $planPath,$recordPath
 }
} finally { $env:TF_DATA_DIR = $oldData }
