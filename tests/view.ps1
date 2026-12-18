$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms
$caption = [Windows.Forms.PictureBox]::new()
$timer = [Windows.Forms.Timer]::new()
$script:zoom = 100
. "$PSScriptRoot/../view.ps1"
try {
    $track = '{"kind":"music","song":{"title":"Test","audio_id":"a","current_index":-1,"center":8,"cues":[{"index":4,"original":"first"},{"index":8,"original":"second"},{"index":10,"original":"third"}]}}'
    Update-SubtitleView ($track | ConvertFrom-Json)
    if ($script:song.slot -ne 1) { throw 'Incorrect center during instrumental break' }
    Update-SubtitleView (($track.Replace(':-1',':8')) | ConvertFrom-Json)
    if ($script:scrolling) { throw 'Double scroll at verse start' }
    Update-SubtitleView ([pscustomobject]@{kind='story';zh='早上好';en='Hello'})
    $t = [Environment]::TickCount64
    1..5 | ForEach-Object { Step-Media ($t + 100*$_) }
    Update-SubtitleView @{kind='story';zh='';en=''}
    Step-Media ($script:voices.story.clear-1)
    if (!$script:story -or $script:voices.story.level -ne 1) { throw 'Flicker during short gap' }
    $t = $script:voices.story.clear
    1..6 | ForEach-Object { Step-Media ($t + 100*$_) }
    if ($script:story) { throw 'Stale line after fade' }
    Write-Host 'View checks passed'
} finally {
    $timer.Dispose()
    $caption.Dispose()
}
