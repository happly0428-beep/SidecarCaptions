# SPDX-License-Identifier: GPL-3.0-only
param([string]$GameSub,[string]$GameRoot,[string[]]$Players,[switch]$AudioOnly)
$ErrorActionPreference = 'Stop'
function Resolve-LocalPath([string]$Path) {
    $p = (Get-Item -LiteralPath $Path.Trim().Trim('"')).FullName
    if ($p -notmatch '^[A-Za-z]:\\') { throw '请选择本地磁盘上的目录或文件。' }
    return $p
}
if (!$GameSub) { $GameSub = Read-Host '输入可信 Veyra 安装中的 GameSub 文件夹路径' }
$base = Resolve-LocalPath $GameSub
foreach ($name in 'resources.json','runtime/python.exe','app/gamesub/veyra_worker.py') {
    if (!(Test-Path -LiteralPath (Join-Path $base $name) -PathType Leaf)) { throw "GameSub 缺少 $name" }
}
$python = Join-Path $base 'runtime/python.exe'
& $python -B -c 'import numpy, pyaudiowpatch, gamesub.veyra_worker'
if ($LASTEXITCODE) { throw 'GameSub 环境自检失败。' }
$paths = @()
if (!$AudioOnly -and !$GameRoot) {
    $GameRoot = Read-Host '可选剧情字幕：输入含 pack 的游戏目录，回车跳过'
}
if (!$AudioOnly -and $GameRoot) {
    if (!$Players) { $Players = (Read-Host '输入 larp.exe 的完整路径，多个用分号隔开').Split(';') }
    foreach ($player in $Players) {
        $path = Resolve-LocalPath $player
        if ((Split-Path $path -Leaf) -ne 'larp.exe' -or !(Test-Path -LiteralPath $path -PathType Leaf)) { throw '请选择 larp.exe' }
        $paths += $path
    }
    & $python -B "$PSScriptRoot/index_story.py" (Resolve-LocalPath $GameRoot)
    if ($LASTEXITCODE) { throw '剧情索引生成失败。可以重新运行并跳过剧情字幕。' }
}
@{gameSub=$base;players=$paths} | ConvertTo-Json | Set-Content -LiteralPath "$PSScriptRoot/config.local.json" -Encoding utf8
Write-Host '配置完成。双击 Start.cmd 启动。'
