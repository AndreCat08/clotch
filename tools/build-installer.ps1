<#
.SYNOPSIS
  Publishes Clotch and builds both Inno Setup installers.

.DESCRIPTION
  Output in artifacts/installer:
    Clotch-<version>-setup-x64.exe     self-contained (no .NET needed)
    Clotch-<version>-setup-x64-fd.exe  framework-dependent (needs the .NET 10 Desktop Runtime)
  The version comes from Directory.Build.props. Requires Inno Setup 6
  (winget install JRSoftware.InnoSetup).

.EXAMPLE
  powershell -NoProfile -ExecutionPolicy Bypass -File tools/build-installer.ps1
#>
[CmdletBinding()]
param(
    [string]$Iscc,
    [switch]$SkipTests
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
Set-Location $root

function Invoke-Checked([string]$exe, [string[]]$argv) {
    Write-Host "> $exe $($argv -join ' ')"
    & $exe @argv
    if ($LASTEXITCODE -ne 0) { throw "$exe exited with code $LASTEXITCODE" }
}

if (-not $Iscc) {
    $candidates = @(
        (Get-Command ISCC.exe -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Source),
        "$env:LOCALAPPDATA\Programs\Inno Setup 6\ISCC.exe",
        "${env:ProgramFiles(x86)}\Inno Setup 6\ISCC.exe",
        "$env:ProgramFiles\Inno Setup 6\ISCC.exe"
    ) | Where-Object { $_ -and (Test-Path $_) }
    $Iscc = $candidates | Select-Object -First 1
}
if (-not $Iscc) { throw 'ISCC.exe not found. Install Inno Setup 6: winget install JRSoftware.InnoSetup' }

[xml]$props = Get-Content (Join-Path $root 'Directory.Build.props')
$version = ($props.Project.PropertyGroup | Where-Object { $_.Version } | Select-Object -First 1).Version
if (-not $version) { throw 'Version not found in Directory.Build.props' }
Write-Host "Clotch version $version"

if (-not $SkipTests) {
    Invoke-Checked dotnet @('test', 'Clotch.slnx', '-c', 'Release')
}

$artifacts = Join-Path $root 'artifacts'
$outDir = Join-Path $artifacts 'installer'
$flavors = @(
    @{ Name = 'sc'; Dir = Join-Path $artifacts 'publish';    Args = @('--self-contained', '-p:IncludeNativeLibrariesForSelfExtract=true') },
    @{ Name = 'fd'; Dir = Join-Path $artifacts 'publish-fd'; Args = @('--self-contained', 'false') }
)

foreach ($f in $flavors) {
    if (Test-Path $f.Dir) { Remove-Item $f.Dir -Recurse -Force }
    Invoke-Checked dotnet (@('publish', 'src/Clotch.App', '-c', 'Release', '-r', 'win-x64',
        '-p:PublishSingleFile=true', '-o', $f.Dir) + $f.Args)
    Invoke-Checked $Iscc @('/Q', "/DAppVersion=$version", "/DFlavor=$($f.Name)",
        "/DSourceDir=$($f.Dir)", "/DOutputDir=$outDir", (Join-Path $root 'installer\Clotch.iss'))
}

Get-ChildItem $outDir -Filter "Clotch-$version-setup-*.exe" | ForEach-Object {
    $hash = (Get-FileHash $_.FullName -Algorithm SHA256).Hash.ToLowerInvariant()
    '{0}  {1}  ({2:N1} MB)' -f $hash, $_.Name, ($_.Length / 1MB)
}
