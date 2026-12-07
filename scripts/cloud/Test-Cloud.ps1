param([Parameter(Mandatory=$true)][ValidateSet('aws','azure','gcp')][string]$Provider,
 [ValidateRange(1024,65535)][int]$LocalPort=18090)
. "$PSScriptRoot/Cloud-Common.ps1"
Assert-Cloud
$recordPath = Join-Path $CloudDir 'last-deployment.json'
if (-not (Test-Path $recordPath)) { throw 'Önce uygulama Apply tamamlanmalıdır.' }
$r = Get-Content -Raw $recordPath | ConvertFrom-Json
if ($r.provider -ne $Provider -or $r.endpoint -ne $Target.endpoint -or $r.context -ne $Target.context) { throw 'Son dağıtım kaydı farklı hedefe ait.' }
$image = & kubectl --kubeconfig $KubeFile --context $Target.context -n hafta9 get deployment ders-kayit -o 'jsonpath={.spec.template.spec.containers[0].image}'
if ($LASTEXITCODE -ne 0 -or $image -ne $r.image_ref) { throw 'Çalışan imaj digest uyuşmuyor.' }
# Use curl explicitly to bypass proxy and fail on HTTP errors, including on Windows PowerShell 5.1.
$readyRaw = & curl.exe --noproxy '*' --fail --silent --show-error "http://127.0.0.1:$LocalPort/readyz"
if ($LASTEXITCODE -ne 0) { throw 'Hazır olma HTTP kontrolü başarısız.' }
if ((($readyRaw -join "`n") | ConvertFrom-Json).status -ne 'ok') { throw 'Hazır olma yanıtı beklenenden farklı.' }
$versionRaw = & curl.exe --noproxy '*' --fail --silent --show-error "http://127.0.0.1:$LocalPort/version"
if ($LASTEXITCODE -ne 0) { throw 'Sürüm HTTP kontrolü başarısız.' }
$v = ($versionRaw -join "`n") | ConvertFrom-Json
if ($v.commit -ne $r.expected_commit) { throw 'Kaynak commit uyuşmuyor.' }
Native curl.exe --noproxy '*' --fail --silent --show-error "http://127.0.0.1:$LocalPort/api/courses"
$code = & curl.exe --noproxy '*' --silent --show-error -o NUL -w '%{http_code}' "http://127.0.0.1:$LocalPort/api/enrollments"
if ($LASTEXITCODE -ne 0 -or $code -ne '401') { throw 'Kimliksiz kayıt isteği 401 dönmedi.' }
Write-Host "Bulut uygulaması doğrulandı. Sürüm: $($v.version), commit: $($v.commit)"
