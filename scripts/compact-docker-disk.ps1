# Docker Desktop のデータディスク（docker_data.vhdx）を縮め、C ドライブの空きを戻す。
# vhdx は中身を消しても自動では縮まない。ext4 の空きを fstrim でホストに伝えてから compact する。
# compact は Docker を止めて行うため、実行中のコンテナはすべて一度止まる。

$ErrorActionPreference = 'Stop'

$vhdx = Join-Path $env:LOCALAPPDATA 'Docker\wsl\disk\docker_data.vhdx'

function Invoke-Native([scriptblock]$command) {
    & $command
    if ($LASTEXITCODE -ne 0) { throw "失敗: $command (exit $LASTEXITCODE)" }
}

function Show-Size([string]$label) {
    '{0}: vhdx {1:N2} GB / C の空き {2:N2} GB' -f $label, ((Get-Item $vhdx).Length / 1GB), ((Get-PSDrive C).Free / 1GB)
}

Show-Size '前'

Invoke-Native { docker desktop start --timeout 300 }

Write-Host '未使用のビルドキャッシュを消す'
Invoke-Native { docker builder prune -f }

# fstrim しないと、消したデータのブロックが使用中のまま残り compact で縮まない
Write-Host 'データディスクの空きをホストに伝える（fstrim）'
$hadAlpine = [bool](docker image ls -q alpine:latest)
Invoke-Native { docker run --rm --privileged --pid=host alpine nsenter -t 1 -m -- fstrim -av }
if (-not $hadAlpine) { Invoke-Native { docker rmi alpine:latest } }

Write-Host 'Docker と WSL を止める'
Invoke-Native { docker desktop stop }
Invoke-Native { wsl --shutdown }

try {
    Write-Host 'compact する（UAC で「はい」を押す）'
    $dir = Join-Path $env:TEMP "compact-docker-disk-$PID"
    New-Item -ItemType Directory -Force $dir | Out-Null
    @"
select vdisk file="$vhdx"
attach vdisk readonly
compact vdisk
detach vdisk
exit
"@ | Set-Content -Encoding ascii "$dir\diskpart.txt"
    # diskpart は管理者権限が必要。昇格したプロセスの出力は直接受け取れないのでファイル経由で読む
    $p = Start-Process powershell -Verb RunAs -Wait -PassThru -ArgumentList `
        "-NoProfile -Command `"diskpart /s '$dir\diskpart.txt' *> '$dir\diskpart.log'; exit `$LASTEXITCODE`""
    Get-Content "$dir\diskpart.log" | Where-Object { $_ -notmatch '%' -and $_.Trim() }
    if ($p.ExitCode -ne 0) { throw "diskpart が失敗した (exit $($p.ExitCode))" }
    Remove-Item -Recurse -Force $dir
}
finally {
    Write-Host 'Docker を起動し直す'
    Invoke-Native { docker desktop start --timeout 300 }
}

Show-Size '後'
