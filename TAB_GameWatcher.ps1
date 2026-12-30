# ==============================================================================
# TAB_GameWatcher.ps1 - Veille légère en arrière-plan
# Lance automatiquement TAB_SaveManager.ps1 dès que TheyAreBillions.exe démarre
# ==============================================================================

$mutexName = "Global\TAB_SaveManager_GameWatcher_Mutex"
$createdNew = $false
$mutex = New-Object System.Threading.Mutex($true, $mutexName, [ref]$createdNew)
if (-not $createdNew) { exit }

$appDir   = $PSScriptRoot
$launcher = Join-Path $appDir "Lancer_TAB_SaveManager.vbs"
$wasRunning = $false

try {
    while ($true) {
        $gameProc = Get-Process -Name "TheyAreBillions" -ErrorAction SilentlyContinue
        $isRunning = ($null -ne $gameProc)

        if ($isRunning -and -not $wasRunning) {
            $uiOpen = Get-CimInstance Win32_Process -Filter "Name='powershell.exe' OR Name='pwsh.exe'" -ErrorAction SilentlyContinue |
                      Where-Object { $_.CommandLine -like "*TAB_SaveManager.ps1*" }

            if (-not $uiOpen -and (Test-Path -LiteralPath $launcher)) {
                Start-Process -FilePath "wscript.exe" -ArgumentList "`"$launcher`" /auto" -WindowStyle Hidden
            }
        }

        $wasRunning = $isRunning
        Start-Sleep -Seconds 5
    }
}
finally {
    if ($mutex) {
        $mutex.ReleaseMutex()
        $mutex.Dispose()
    }
}
