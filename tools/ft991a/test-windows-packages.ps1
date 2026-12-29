# Checks that the portable zip and the installer made by build-windows.ps1 give a wfview that
# starts and keeps running, without Qt or Visual Studio in the PATH. Used by GitHub Actions.
$ErrorActionPreference = "Stop"
$Repo = (Resolve-Path (Join-Path $PSScriptRoot "..\..")).Path
$Version = (Get-Content (Join-Path $PSScriptRoot "version.txt") -TotalCount 1).Trim()
$Work = Join-Path $env:TEMP "wfview package test"
if (Test-Path $Work) { Remove-Item -Recurse -Force $Work }
New-Item -ItemType Directory -Path $Work | Out-Null
$env:PATH = "$env:SystemRoot\System32;$env:SystemRoot"
Get-ChildItem env: | Where-Object { $_.Name -match "^(QT|QML)" } | ForEach-Object { Remove-Item "env:$($_.Name)" }

function Test-Program([string]$Folder, [string]$Name) {
    $Exe = Join-Path $Folder "wfview.exe"
    foreach ($File in $Exe, (Join-Path $Folder "rigs\FT-991A.rig")) {
        if (-not (Test-Path $File)) { throw "$Name has no $File" }
    }
    $Log = Join-Path $Work "$Name.log"
    $Settings = Join-Path $Work "$Name.ini"
    $Process = Start-Process $Exe -PassThru -ArgumentList "--no-autoconnect", "--settings", "`"$Settings`"", "--logfile", "`"$Log`""
    Start-Sleep -Seconds 20
    if (Test-Path $Log) { Get-Content $Log -Tail 15 | Out-Host }
    if ($Process.HasExited) { throw "$Name stopped by itself with exit code $($Process.ExitCode)" }
    if (-not (Select-String -Path $Log -SimpleMatch $Version -Quiet)) { throw "$Name does not report version $Version" }
    $Process.CloseMainWindow() | Out-Null
    if (-not $Process.WaitForExit(10000)) { $Process.Kill() }
    Write-Host "OK: $Name"
}

Expand-Archive -Path (Join-Path $Repo "releases\wfview-$Version-win64-portable.zip") -DestinationPath $Work
Test-Program (Join-Path $Work "wfview-$Version-win64") "portable"

$Target = Join-Path $Work "installed"
$Setup = Join-Path $Repo "releases\wfview-$Version-win64-setup.exe"
$Process = Start-Process $Setup -PassThru -ArgumentList "install", "--root", "`"$Target`"", "--accept-licenses", "--accept-messages", "--confirm-command"
if (-not $Process.WaitForExit(300000)) { $Process.Kill(); throw "The installer did not finish" }
if ($Process.ExitCode -ne 0) { throw "The installer failed with exit code $($Process.ExitCode)" }
Test-Program $Target "installer"
