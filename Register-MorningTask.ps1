# 毎朝 指定時刻に StockMorning.ps1 を実行するタスクを Windows タスクスケジューラに登録します
# 使い方: powershell -ExecutionPolicy Bypass -File Register-MorningTask.ps1 [-Time 08:00]
# 解除:   Unregister-ScheduledTask -TaskName 'StockMorning' -Confirm:$false
param([string]$Time = '08:00')

$script = Join-Path (Split-Path -Parent $MyInvocation.MyCommand.Path) 'StockMorning.ps1'
$action  = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$script`""
$trigger = New-ScheduledTaskTrigger -Weekly -DaysOfWeek Monday,Tuesday,Wednesday,Thursday,Friday -At $Time
$settings = New-ScheduledTaskSettingsSet -StartWhenAvailable -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries
Register-ScheduledTask -TaskName 'StockMorning' -Action $action -Trigger $trigger -Settings $settings -Description '毎朝の株価取得' -Force | Out-Null
Write-Host "登録しました: 平日 $Time に $script を実行"
