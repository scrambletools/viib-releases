# usage: .\windows.ps1 -Results FOLDER
param([Parameter(Mandatory)][string]$Results)
$ErrorActionPreference = "Stop"
$ProgressPreference = "SilentlyContinue"
$site = "https://viib.run"
$publisher = "Scramble Tools LLC"
New-Item -ItemType Directory -Force $Results | Out-Null
$Results = (Resolve-Path $Results).Path
$files = Join-Path ([IO.Path]::GetTempPath()) "viib-install-test"
if (Test-Path $files) { Remove-Item -Recurse -Force $files }
New-Item -ItemType Directory $files | Out-Null
$machine = if ("ARM64" -in $env:RUNNER_ARCH, $env:PROCESSOR_ARCHITECTURE, $env:PROCESSOR_ARCHITEW6432) { "arm64" } else { "x86_64" }
$system = "Windows $machine"
$curl = (Get-Command curl.exe, curl -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1).Source
$script:failed = $false

function Write-Summary([string]$Line) {
    Write-Host $Line
    if ($env:GITHUB_STEP_SUMMARY) { [IO.File]::AppendAllText($env:GITHUB_STEP_SUMMARY, "$Line`n") }
}
function Skip-File([string]$File, [string]$Why) {
    Write-Summary "| $File | skipped, $Why |"
    Write-Host "::notice title=Skipped on ${system}::${File}: $Why"
}
function Test-File([string]$File, [scriptblock]$Steps) {
    $script:step = "the download"
    try {
        & $Steps
        Write-Summary "| $File | passed |"
    } catch {
        $script:failed = $true
        Write-Summary "| $File | failed, at `"$script:step`" |"
        Write-Host "::error title=Failed on ${system}::${File}, at `"$script:step`": $($_.Exception.Message)"
        Write-Host $_.ScriptStackTrace
    }
}
function Enter-Step([string]$Name) {
    $script:step = $Name
    Write-Host "== $Name"
}

# $true when the file is there and $false when the site has none; anything else is an error.
function Get-File([string]$Address, [string]$To) {
    $code = & $curl -sSL --connect-timeout 20 --max-time 300 --retry 3 -o $To -w "%{http_code}" $Address
    if ($LASTEXITCODE -ne 0) { throw "$Address could not be reached" }
    if ($code -eq "200") { return $true }
    Remove-Item $To -ErrorAction SilentlyContinue
    if ($code -eq "404") { return $false }
    throw "$Address answered $code"
}
function Get-Hash256([string]$Path) { (Get-FileHash $Path -Algorithm SHA256).Hash.ToLowerInvariant() }

function Assert-Signed([string]$Path) {
    $signature = Get-AuthenticodeSignature $Path
    Write-Host "$(Split-Path $Path -Leaf): $($signature.Status), $($signature.SignerCertificate.Subject)"
    if ($signature.Status -ne "Valid") { throw "$(Split-Path $Path -Leaf) is not signed properly: $($signature.StatusMessage)" }
    if ($signature.SignerCertificate.Subject -notlike "*$publisher*") { throw "$(Split-Path $Path -Leaf) is signed by someone else" }
}

function Invoke-Tool([string]$Path) {
    & $Path --version | Out-Host
    if ($LASTEXITCODE -ne 0) { throw "viib --version ended with $LASTEXITCODE" }
}

function Add-WindowPictures {
    if ("ViibTest.Window" -as [type]) { return }
    Add-Type -AssemblyName System.Drawing
    Add-Type -Namespace ViibTest -Name Window -MemberDefinition @"
[StructLayout(LayoutKind.Sequential)] public struct Area { public int Left, Top, Right, Bottom; }
[DllImport("user32.dll")] public static extern bool GetClientRect(IntPtr window, out Area area);
[DllImport("user32.dll")] public static extern bool PrintWindow(IntPtr window, IntPtr target, uint flags);
[DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
"@
    [ViibTest.Window]::SetProcessDPIAware() | Out-Null
}

# How many colours are inside the window's frame. One that has not drawn has one or two.
function Get-Colours([IntPtr]$Window, [string]$Picture) {
    $area = New-Object ViibTest.Window+Area
    [ViibTest.Window]::GetClientRect($Window, [ref]$area) | Out-Null
    if ($area.Right -lt 1 -or $area.Bottom -lt 1) { return 0 }
    $bitmap = New-Object Drawing.Bitmap $area.Right, $area.Bottom
    try {
        $graphics = [Drawing.Graphics]::FromImage($bitmap)
        $target = $graphics.GetHdc()
        # 3: only what is inside the frame, and also what the graphics card drew
        $drawn = [ViibTest.Window]::PrintWindow($Window, $target, 3)
        $graphics.ReleaseHdc($target)
        $graphics.Dispose()
        if (-not $drawn) { return 0 }
        $bitmap.Save($Picture, [Drawing.Imaging.ImageFormat]::Png)
        $colours = New-Object 'Collections.Generic.HashSet[int]'
        for ($y = 0; $y -lt $bitmap.Height; $y += 3) {
            for ($x = 0; $x -lt $bitmap.Width; $x += 3) { $colours.Add($bitmap.GetPixel($x, $y).ToArgb()) | Out-Null }
        }
        return $colours.Count
    } finally { $bitmap.Dispose() }
}

function Get-App([string]$Folder) {
    @(Get-Process viib-app -ErrorAction SilentlyContinue | Where-Object { $_.Path -and $_.Path.StartsWith($Folder, [StringComparison]::OrdinalIgnoreCase) })
}
function Stop-App([string]$Folder) {
    foreach ($process in Get-App $Folder) {
        Stop-Process $process -Force
        $process.WaitForExit(10000) | Out-Null
    }
}
# Windows can hold on to a program's file for a moment after it ends.
function Remove-Folder([string]$Folder) {
    foreach ($attempt in 1..15) {
        try { Remove-Item -Recurse -Force $Folder; return }
        catch {
            if ($attempt -eq 15) { throw }
            Write-Host "still in use: $($_.Exception.Message)"
            Start-Sleep 2
        }
    }
}
function Assert-Draws([string]$Folder, [string]$Picture) {
    Add-WindowPictures
    $colours = 0
    foreach ($attempt in 1..60) {
        Start-Sleep 2
        $running = Get-App $Folder
        if (-not $running) {
            if ($attempt -gt 5) { throw "the app ended by itself" }
            continue
        }
        $window = $running | Where-Object { $_.MainWindowHandle -ne 0 } | Select-Object -First 1
        if ($window) { $colours = Get-Colours $window.MainWindowHandle $Picture }
        if ($colours -gt 30) { break }
    }
    Write-Host "colours in the window: $colours"
    if ($colours -le 30) { throw "the app has no window that shows anything" }
}

function Test-Zip($Listed) {
    Test-File $Listed.file {
        $zip = Join-Path $files $Listed.file
        if (-not (Get-File "$site/kit/$($Listed.file)" $zip)) { throw "viib.run lists it but does not have it" }
        Enter-Step "it unpacks"
        $folder = Join-Path $files "zip"
        Expand-Archive $zip $folder -Force
        if ((Get-Hash256 "$folder\viib-app.exe") -ne $Listed.sha256) { throw "its app is not the one viib.run lists" }
        Assert-Signed "$folder\viib-app.exe"
        Assert-Signed "$folder\viib.exe"
        try {
            Enter-Step "the viib command runs"
            Invoke-Tool "$folder\viib.exe"
            Enter-Step "the app opens and draws"
            Start-Process "$folder\viib-app.exe"
            Assert-Draws $folder "$Results\zip.png"
        } finally { Stop-App $folder }
        Enter-Step "it can be removed"
        Remove-Folder $folder
    }
}

function Test-Msix([string]$File, [string]$Address, [string]$Hash) {
    Test-File $File {
        $msix = Join-Path $files $File
        if (-not (Get-File $Address $msix)) { throw "viib.run lists it but does not have it" }
        if ((Get-Hash256 $msix) -ne $Hash) { throw "it is not the file viib.run lists" }
        Assert-Signed $msix
        Enter-Step "it installs"
        Add-AppxPackage $msix
        $package = Get-AppxPackage ScrambleTools.viib
        if (-not $package) { throw "Windows does not list it as installed" }
        $command = "$env:LOCALAPPDATA\Microsoft\WindowsApps\viib.exe"
        try {
            Enter-Step "the viib command runs"
            Invoke-Tool $command
            Enter-Step "the app opens and draws"
            Start-Process "shell:AppsFolder\$($package.PackageFamilyName)!viib"
            Assert-Draws $package.InstallLocation "$Results\msix.png"
        } finally {
            Stop-App $package.InstallLocation
            Remove-AppxPackage $package.PackageFullName
        }
        Enter-Step "it can be removed"
        if (Get-AppxPackage ScrambleTools.viib) { throw "Windows still lists it as installed" }
        if (Test-Path $command) { throw "the viib command is still there" }
    }
}

Write-Summary "| $system | Result |"
Write-Summary "|---|---|"
if (-not (Get-File "$site/kit/current.json" "$files/current.json")) { throw "$site has no list of current files" }
$apps = (Get-Content -Raw "$files/current.json" | ConvertFrom-Json).app
$x64 = $apps.'windows-x86_64'
$own = if ($machine -eq "arm64") { $apps.'windows-aarch64' } else { $x64 }
if ($own) { Test-Zip $own } else { Skip-File "viib-app-windows-$machine.zip" "viib.run has none yet" }
if (-not $own -and $machine -eq "arm64" -and $x64) { Test-Zip $x64 }

if (-not (Get-File "$site/kit/windows/releases.json" "$files/releases.json")) {
    Skip-File "the MSIX package" "viib.run has none yet"
} else {
    $version = (Get-Content -Raw "$files/releases.json" | ConvertFrom-Json).latest
    $msix = "viib-$version-windows-$machine.msix"
    if (-not (Get-File "$site/kit/windows/$version/SHA256SUMS" "$files/SHA256SUMS")) {
        Test-File $msix { throw "viib.run lists version $version but not its files" }
    } else {
        $line = Get-Content "$files/SHA256SUMS" | Where-Object { $_.EndsWith("  $msix") }
        if ($line) { Test-Msix $msix "$site/kit/windows/$version/$msix" ($line -split "  ")[0] }
        else { Skip-File $msix "version $version has none for this processor" }
    }
}
Remove-Item -Recurse -Force $files -ErrorAction SilentlyContinue
if ($script:failed) { exit 1 }
