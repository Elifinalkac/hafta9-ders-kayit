param([Parameter(Mandatory=$true)][ValidateSet('aws','azure','gcp')][string]$Provider,
 [ValidateRange(1024,65535)][int]$LocalPort=18090)
. "$PSScriptRoot/Cloud-Common.ps1"
Assert-Cloud
$listener = [System.Net.Sockets.TcpListener]::new([System.Net.IPAddress]::Loopback,$LocalPort)
try { $listener.Start() } catch { throw "127.0.0.1:$LocalPort kullanımda. Başka LocalPort seçin; çalışan işlemi rastgele kapatmayın." } finally { $listener.Stop() }
Write-Host "http://127.0.0.1:$LocalPort — pencere açık kalmalı; Ctrl+C ile durdurun."
Native kubectl --kubeconfig $KubeFile --context $Target.context -n hafta9 port-forward service/ders-kayit "${LocalPort}:80" --address 127.0.0.1
