param([Parameter(Mandatory=$true)][ValidateSet('aws','azure','gcp')][string]$Provider)
. "$PSScriptRoot/Cloud-Common.ps1"
New-Item -ItemType Directory -Force $CloudDir | Out-Null
# Read exact cluster identity from the infrastructure state, not from a typed context name.
$raw = & terraform "-chdir=$InfraDir" output -json cluster
if ($LASTEXITCODE -ne 0) { throw 'Altyapı tamamlanmadan bağlantı kurulamaz.' }
$cluster = ($raw -join "`n") | ConvertFrom-Json
if ($cluster.provider -ne $Provider) { throw 'Sağlayıcı kimliği uyuşmuyor.' }
switch ($Provider) {
 'aws' {
   $account = & aws sts get-caller-identity --query Account --output text
   if ($LASTEXITCODE -ne 0 -or $account.Trim() -ne $cluster.account) { throw 'AWS hesabı farklı veya oturum süresi dolmuş.' }
   Native aws eks update-kubeconfig --name $cluster.name --region $cluster.region --kubeconfig $KubeFile --alias "hafta9-$Provider"
 }
 'azure' {
   $account = & az account show --query id -o tsv
   if ($LASTEXITCODE -ne 0 -or $account.Trim() -ne $cluster.account) { throw 'Azure aboneliği farklı.' }
   Native az aks get-credentials --subscription $cluster.account --resource-group $cluster.resource_group --name $cluster.name --file $KubeFile --overwrite-existing --context "hafta9-$Provider"
   Native kubelogin convert-kubeconfig -l azurecli --kubeconfig $KubeFile
 }
 'gcp' {
   $oldKube = $env:KUBECONFIG
   try {
     $env:KUBECONFIG = $KubeFile
     Native gcloud container clusters get-credentials $cluster.name "--zone=$($cluster.zone)" "--project=$($cluster.account)"
   } finally { $env:KUBECONFIG = $oldKube }
 }
}
$ctx = (& kubectl --kubeconfig $KubeFile config current-context)
if ($LASTEXITCODE -ne 0) { throw 'Bağlam okunamadı.' }
$cfg = & kubectl --kubeconfig $KubeFile --context $ctx config view --minify -o json
if ($LASTEXITCODE -ne 0) { throw 'Kubeconfig okunamadı.' }
$endpoint = (($cfg -join "`n") | ConvertFrom-Json).clusters[0].cluster.server
if ($endpoint.TrimEnd('/') -ne $cluster.endpoint.TrimEnd('/')) { throw 'Küme uç noktası altyapı çıktısıyla uyuşmuyor.' }
$record = @{ context=$ctx; endpoint=$endpoint; account=$cluster.account; provider=$Provider }
$record | ConvertTo-Json | Set-Content -LiteralPath $TargetFile -Encoding UTF8
Assert-Cloud
Native kubectl --kubeconfig $KubeFile --context $ctx get nodes
Write-Host "Bulut hedefi doğrulandı: $Provider / $($cluster.account) / $ctx"
