$ErrorActionPreference = 'Stop'
Set-Location -LiteralPath $PSScriptRoot
Add-Type -AssemblyName System.Windows.Forms
$config = Get-Content config.local.json -Raw | ConvertFrom-Json
Write-Host 'SidecarCaptions    /    本机自检' -ForegroundColor Cyan
Write-Host '只读取游戏信息，模拟存档使用临时目录。不会启动游戏。'
Write-Host "当前屏幕数量  $([Windows.Forms.Screen]::AllScreens.Count)"
$py = Join-Path $config.gameSub 'runtime/python.exe'
if (!(Test-Path -LiteralPath $py)) { throw '找不到 GameSub。请按使用说明修改 config.local.json 中的 gameSub 路径。' }
& $py -X utf8 -B "$PSScriptRoot/diagnose.py"
$issues=$LASTEXITCODE
Write-Host '正在连接默认播放设备，测试约需 10–30 秒…'
& "$PSHOME/pwsh.exe" -STA -NoProfile -ExecutionPolicy Bypass -File "$PSScriptRoot/screen.ps1" -Test
if ($issues -or $LASTEXITCODE) { Write-Host '有项目需要检查，请参考README.md。' -ForegroundColor Yellow; exit 1 }
Write-Host '自检完成。字幕效果请在游戏中确认。' -ForegroundColor Green
