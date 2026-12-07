param([Parameter(Mandatory=$true)][ValidateSet('aws','azure','gcp')][string]$Provider)
. "$PSScriptRoot/Cloud-Common.ps1"
Assert-Cloud
$tokenFile = Join-Path $CloudDir 'api-token.txt'
$exists = & kubectl --kubeconfig $KubeFile --context $Target.context -n hafta9 get secret ders-kayit-access --ignore-not-found -o name
if ($LASTEXITCODE -ne 0) { throw 'Namespace veya Secret erişimi başarısız.' }
if ($exists) {
 if (-not (Test-Path $tokenFile)) { throw 'Secret var fakat yerel belirteç yok. Otomatik üzerine yazılmaz.' }
 Write-Host 'Mevcut Secret korundu.'
 return
}
if (-not (Test-Path $tokenFile)) {
 $rng = [System.Security.Cryptography.RandomNumberGenerator]::Create()
 try { $bytes = New-Object byte[] 32; $rng.GetBytes($bytes) } finally { $rng.Dispose() }
 [System.IO.File]::WriteAllText($tokenFile,[Convert]::ToBase64String($bytes))
}
Native kubectl --kubeconfig $KubeFile --context $Target.context -n hafta9 create secret generic ders-kayit-access "--from-file=api-token=$tokenFile"
Write-Host 'Secret oluşturuldu. Değer Git ve Terraform girdilerine yazılmadı.'
