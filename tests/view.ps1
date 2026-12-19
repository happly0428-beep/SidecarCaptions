$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms
$caption = [Windows.Forms.PictureBox]::new()
$timer = [Windows.Forms.Timer]::new()
$script:zoom = 100
. "$PSScriptRoot/../panels.ps1"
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
    if (!(Test-SameLine @{en='hello!'} @{en="Hello.`nGood morning."})) { throw 'Duplicate voice not suppressed' }
    Update-SubtitleView @{kind='story';zh='再等一下';en='Hold on.'}
    Update-SubtitleView @{kind='speech';npc=@(@{zh='你好';en='Hello.'});radio=@()}
    Update-SubtitleView @{kind='police';zh='巡逻中';en='On patrol.'}
    $t = [Environment]::TickCount64
    1..8 | ForEach-Object { Step-Media ($t+100*$_) }
    if ($script:storySpace -lt .44 -or $script:storySpace+$script:otherSpace -ge 1) { throw 'Mixed layout failed' }
    $script:focusStory = $true
    1..8 | ForEach-Object { Step-Media ($t+800+100*$_) }
    if ($script:storySpace -ne 1 -or $script:otherSpace -ne 0) { throw 'Focus failed' }
    $before = $script:recent.Count
    Remember-Caption '街头' @{zh='猜测';predicted=$true}
    if ($script:recent.Count -ne $before) { throw 'Prediction stored' }
    Write-Host 'View checks passed'
} finally {
    $timer.Dispose()
    $caption.Dispose()
}
