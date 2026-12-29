<#
Builds, tests and packages the FT-991A build of wfview for 64-bit Windows.
GitHub Actions runs this same script.

Makes two files in the releases folder at the top of the repository:
  wfview-<version>-win64-setup.exe      installer
  wfview-<version>-win64-portable.zip   unzip and run

Needs git, Visual Studio 2022 or newer with "Desktop development with C++", and
Qt 6 (MSVC 2022 64-bit) with the Serial Port, WebSockets and Multimedia modules
and the Qt Installer Framework. The other libraries are downloaded.

  powershell -ExecutionPolicy Bypass -File tools\ft991a\build-windows.ps1
#>
param(
    # Qt's compiler folder, for example C:\Qt\6.10.3\msvc2022_64. Found by itself if left out.
    [string]$QtDir = "",
    # Where the build happens. The path can't have spaces, because wfview.pro doesn't quote its paths.
    [string]$BuildRoot = "$env:SystemDrive\wfview-ft991a-build",
    [switch]$SkipInstaller,
    [switch]$SkipTests
)

$ErrorActionPreference = "Stop"
$ProgressPreference = "SilentlyContinue"
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12

$Repo = (Resolve-Path (Join-Path $PSScriptRoot "..\..")).Path
$Version = (Get-Content (Join-Path $PSScriptRoot "version.txt") -TotalCount 1).Trim()
$Releases = Join-Path $Repo "releases"
$Source = Join-Path $BuildRoot "wfview"

function Step([string]$Text) { Write-Host "`n=== $Text ===" -ForegroundColor Cyan }

function Run([string]$Exe, [string[]]$Arguments) {
    & $Exe @Arguments | Out-Host
    if ($LASTEXITCODE -ne 0) { throw "$Exe failed with exit code $LASTEXITCODE" }
}

function Find-QtDir {
    if ($env:QT_ROOT_DIR) { return $env:QT_ROOT_DIR }
    $Found = foreach ($Drive in (Get-PSDrive -PSProvider FileSystem)) {
        Get-ChildItem -Path (Join-Path $Drive.Root "Qt\6.*\msvc*_64") -Directory -ErrorAction SilentlyContinue |
            Where-Object { $_.Name -notmatch "arm64" }
    }
    $Newest = $Found | Sort-Object { [version]$_.Parent.Name } | Select-Object -Last 1
    if (-not $Newest) { throw "Qt 6 for MSVC was not found. Give its folder with -QtDir." }
    return $Newest.FullName
}

function Find-Tool([string]$Name, [string[]]$Patterns) {
    $Command = Get-Command $Name -ErrorAction SilentlyContinue
    if ($Command) { return $Command.Source }
    $Item = Get-ChildItem -Path $Patterns -File -ErrorAction SilentlyContinue | Sort-Object FullName | Select-Object -Last 1
    if ($Item) { return $Item.FullName }
    return $null
}

Step "Checking the tools"
if ($BuildRoot -match "\s") { throw "BuildRoot can't have spaces in it: $BuildRoot" }
if (-not (Get-Command git -ErrorAction SilentlyContinue)) { throw "git was not found." }

if (-not $QtDir) { $QtDir = Find-QtDir }
foreach ($Module in "SerialPort", "WebSockets", "Multimedia", "QuickControls2") {
    if (-not (Test-Path (Join-Path $QtDir "lib\Qt6$Module.lib"))) {
        throw "Qt in $QtDir has no $Module module. Add it with the Qt Maintenance Tool."
    }
}
$QtTools = Join-Path (Split-Path (Split-Path $QtDir)) "Tools"

$VsWhere = Join-Path ${env:ProgramFiles(x86)} "Microsoft Visual Studio\Installer\vswhere.exe"
if (-not (Test-Path $VsWhere)) { throw "Visual Studio was not found." }
$VsPath = & $VsWhere -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
if (-not $VsPath) { throw "Visual Studio has no C++ compiler. Add 'Desktop development with C++'." }
cmd /c "`"$VsPath\VC\Auxiliary\Build\vcvarsall.bat`" x64 >nul && set" | ForEach-Object {
    if ($_ -match "^([^=]+)=(.*)$") { Set-Item -Path "env:$($Matches[1])" -Value $Matches[2] }
}
if (-not (Get-Command cl -ErrorAction SilentlyContinue)) { throw "The Visual Studio compiler could not be set up." }
$env:PATH = (Join-Path $QtDir "bin") + ";" + $env:PATH

$CMake = Find-Tool "cmake" @("$VsPath\Common7\IDE\CommonExtensions\Microsoft\CMake\CMake\bin\cmake.exe", "$QtTools\CMake_64\bin\cmake.exe")
if (-not $CMake) { throw "cmake was not found." }

$BinaryCreator = $null
if (-not $SkipInstaller) {
    $BinaryCreator = Find-Tool "binarycreator" @("$QtTools\QtInstallerFramework\*\bin\binarycreator.exe")
    if (-not $BinaryCreator) {
        throw "The Qt Installer Framework was not found. Add it with the Qt Maintenance Tool, or use -SkipInstaller."
    }
}

New-Item -ItemType Directory -Force -Path $BuildRoot, $Releases | Out-Null
$Jom = Find-Tool "jom" @("$QtTools\QtCreator\bin\jom\jom.exe", "$BuildRoot\jom\jom.exe")
if (-not $Jom) {
    Invoke-WebRequest -UseBasicParsing -Uri "https://download.qt.io/official_releases/jom/jom.zip" -OutFile "$BuildRoot\jom.zip"
    Expand-Archive -Force -Path "$BuildRoot\jom.zip" -DestinationPath "$BuildRoot\jom"
    $Jom = "$BuildRoot\jom\jom.exe"
}
Write-Host "Version $Version`nQt      $QtDir`nVS      $VsPath`nBuild   $BuildRoot"

Step "Copying the source"
# robocopy returns 0 to 7 when it worked.
robocopy $Repo $Source /MIR /XD $Releases (Join-Path $Repo "wfview-release") (Join-Path $Repo "release") /NFL /NDL /NJH /NJS /NP | Out-Host
if ($LASTEXITCODE -ge 8) { throw "Copying the source failed with exit code $LASTEXITCODE" }

Step "Getting and building the libraries"
$Libraries = @(
    @{ Name = "portaudio"; Url = "https://github.com/PortAudio/portaudio.git" },
    @{ Name = "opus"; Url = "https://github.com/xiph/opus.git" },
    @{ Name = "hidapi"; Url = "https://github.com/libusb/hidapi.git" },
    @{ Name = "rtaudio"; Url = "https://github.com/thestk/rtaudio.git" },
    @{ Name = "r8brain-free-src"; Url = "https://github.com/avaneev/r8brain-free-src.git" },
    @{ Name = "eigen"; Url = "https://gitlab.com/libeigen/eigen.git"; Branch = "5.0.1" }
)
foreach ($Library in $Libraries) {
    $Path = Join-Path $BuildRoot $Library.Name
    if (Test-Path (Join-Path $Path ".git")) { continue }
    $Arguments = @("clone", "--quiet", "--depth=1")
    if ($Library.Branch) { $Arguments += @("--branch", $Library.Branch) }
    Run "git" ($Arguments + @($Library.Url, $Path))
}

# wfview.pro looks for each library under a fixed name in a fixed folder.
function Build-Library([string]$Name, [string]$Target, [string]$OutputName, [string]$LibName, [string]$Folder, [string[]]$Options) {
    $Path = Join-Path $BuildRoot $Name
    $Destination = Join-Path $Path $Folder
    if (Test-Path (Join-Path $Destination $LibName)) { return }
    if ($Target) {
        $Lists = Join-Path $Path "CMakeLists.txt"
        $Line = "set_target_properties($Target PROPERTIES OUTPUT_NAME $OutputName)"
        if (-not (Select-String -Path $Lists -SimpleMatch $Line -Quiet)) { Add-Content -Path $Lists -Value "`n$Line" }
    }
    $Build = Join-Path $Path "build"
    Run $CMake (@("-S", $Path, "-B", $Build, "-G", "NMake Makefiles", "-DCMAKE_BUILD_TYPE=Release",
            "-DCMAKE_POLICY_VERSION_MINIMUM=3.5") + $Options)
    Run $CMake @("--build", $Build)
    New-Item -ItemType Directory -Force -Path $Destination | Out-Null
    foreach ($Pair in @(@("$OutputName.dll", "$OutputName.dll"), @("$OutputName.lib", $LibName))) {
        $File = Get-ChildItem -Path $Build -Recurse -Filter $Pair[0] | Select-Object -First 1
        if (-not $File) { throw "$Name did not build $($Pair[0])" }
        Copy-Item -Force $File.FullName (Join-Path $Destination $Pair[1])
    }
}
Build-Library "portaudio" "portaudio" "portaudio_x64" "portaudio_x64.lib" "msvc\X64\Release" @("-DPA_BUILD_SHARED=ON", "-DPA_BUILD_STATIC=OFF")
Build-Library "hidapi" "" "hidapi" "hidapi.lib" "windows\X64\Release" @("-DBUILD_SHARED_LIBS=ON")
Build-Library "opus" "opus" "opus-0" "opus.lib" "win32\VS2015\x64\ReleaseDLL" @("-DBUILD_SHARED_LIBS=ON")

if (-not $SkipTests) {
    Step "Running the unit tests"
    $TestBuild = Join-Path $BuildRoot "tests-build"
    New-Item -ItemType Directory -Force -Path $TestBuild | Out-Null
    Push-Location $TestBuild
    try {
        Run "qmake" @("..\wfview\tests\tests.pro", "CONFIG+=release", "CONFIG-=debug_and_release")
        Run $Jom @("/NOLOGO")
        $TestExe = Get-ChildItem -Path $TestBuild -Recurse -Filter "wfview-tests.exe" | Select-Object -First 1
        # Through a file, because Qt Test sends its results to the debugger when there is no console.
        $TestLog = Join-Path $TestBuild "tests.log"
        $env:QT_FORCE_STDERR_LOGGING = "1"
        cmd /c "$($TestExe.FullName) > $TestLog 2>&1"
        $TestCode = $LASTEXITCODE
        Get-Content $TestLog | Where-Object { $TestCode -ne 0 -or $_ -match "^(FAIL|Totals)" } | Out-Host
        if ($TestCode -ne 0) { throw "The unit tests failed with exit code $TestCode" }
    } finally { Pop-Location }
}

Step "Building wfview"
$App = Join-Path $Source "wfview-release"
if (Test-Path $App) { Remove-Item -Recurse -Force $App }
Push-Location $Source
try {
    Run "qmake" @("wfview.pro", "CONFIG+=release", "WFVIEW_TAG_OVERRIDE=v$Version", "CONFIG+=mcp")
    Run $Jom @("/NOLOGO")
} finally { Pop-Location }
Run "windeployqt" @("--release", "--qmldir", (Join-Path $Source "qml"), "--no-system-d3d-compiler", (Join-Path $App "wfview.exe"))
Copy-Item -Force (Join-Path $Source "LICENSE") $App
if (-not (Test-Path (Join-Path $App "rigs\FT-991A.rig"))) { throw "FT-991A.rig is missing from the build." }

# With the compiler's runtime beside the program, the portable copy runs on a PC without it.
$Runtime = Get-ChildItem -Path "$env:VCToolsRedistDir\x64\Microsoft.VC*.CRT" -Directory | Select-Object -First 1
if (-not $Runtime) { throw "The Visual C++ runtime files were not found." }
Copy-Item -Force (Join-Path $Runtime.FullName "*.dll") $App

Step "Making the portable zip"
$Redist = Join-Path $App "vc_redist.x64.exe"
$RedistCopy = Join-Path $BuildRoot "vc_redist.x64.exe"
if (Test-Path $Redist) { Move-Item -Force $Redist $RedistCopy }
$PortableName = "wfview-$Version-win64"
$Portable = Join-Path $BuildRoot $PortableName
if (Test-Path $Portable) { Remove-Item -Recurse -Force $Portable }
Copy-Item -Recurse $App $Portable
$Zip = Join-Path $Releases "$PortableName-portable.zip"
if (Test-Path $Zip) { Remove-Item -Force $Zip }
Compress-Archive -Path $Portable -DestinationPath $Zip

if (-not $SkipInstaller) {
    Step "Making the installer"
    $Installer = Join-Path $BuildRoot "installer"
    if (Test-Path $Installer) { Remove-Item -Recurse -Force $Installer }
    Copy-Item -Recurse (Join-Path $Source "installer") $Installer
    $Package = Join-Path $Installer "packages\org.wfview.wfview"
    Copy-Item -Recurse $App (Join-Path $Package "data")
    if (-not (Test-Path $RedistCopy)) {
        Invoke-WebRequest -UseBasicParsing -Uri "https://aka.ms/vs/17/release/vc_redist.x64.exe" -OutFile $RedistCopy
    }
    Copy-Item -Force $RedistCopy (Join-Path $Package "data")

    # Its own name and folder. The stock installer removes whatever wfview is in its folder.
    $Number = ($Version -split "-")[0]
    $ConfigFile = Join-Path $Installer "config\config.xml"
    (Get-Content $ConfigFile) `
        -replace "<Name>.*</Name>", "<Name>wfview FT-991A (x64)</Name>" `
        -replace "<Version>.*</Version>", "<Version>$Number</Version>" `
        -replace "<Title>.*</Title>", "<Title>wfview $Version (x64) installer</Title>" `
        -replace "<StartMenuDir>.*</StartMenuDir>", "<StartMenuDir>wfview FT-991A</StartMenuDir>" `
        -replace "<TargetDir>.*</TargetDir>", "<TargetDir>@ApplicationsDir@/wfview-FT991A</TargetDir>" |
        Set-Content -Encoding ASCII $ConfigFile
    $PackageFile = Join-Path $Package "meta\package.xml"
    (Get-Content $PackageFile) `
        -replace "wfview \(x64\)", "wfview FT-991A (x64)" `
        -replace "<Version>.*</Version>", "<Version>$Number</Version>" `
        -replace "<ReleaseDate>.*</ReleaseDate>", "<ReleaseDate>$(Get-Date -Format 'yyyy-MM-dd')</ReleaseDate>" |
        Set-Content -Encoding ASCII $PackageFile

    $Setup = Join-Path $Releases "$PortableName-setup.exe"
    if (Test-Path $Setup) { Remove-Item -Force $Setup }
    Run $BinaryCreator @("--offline-only", "-c", $ConfigFile, "-p", (Join-Path $Installer "packages"), $Setup)
}

Step "Done"
Get-ChildItem $Releases -Filter "wfview-$Version-win64*" | Select-Object Name, Length | Format-Table -AutoSize | Out-Host
