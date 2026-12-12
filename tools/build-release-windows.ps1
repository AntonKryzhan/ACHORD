param([switch]$UseExistingBundles)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$root = Split-Path -Parent $PSScriptRoot
$version = (Get-Content -LiteralPath (Join-Path $root 'VERSION') -Raw).Trim()
if ($version -notmatch '^\d+\.\d+\.\d+$') { throw 'Invalid ACHORD VERSION.' }
$release = Join-Path $root 'release'
if (Test-Path -LiteralPath $release) { throw "Move the existing release directory aside first: $release" }
function Invoke-Checked([string]$exe, [string[]]$arguments) {
    & $exe @arguments
    if ($LASTEXITCODE -ne 0) { throw "$exe failed ($LASTEXITCODE)" }
}
$oldCpu = $env:CHORD_BUILD_CPU
$oldTest = $env:CHORD_TEST_GUI
$python = Get-Command python.exe -CommandType Application -ErrorAction SilentlyContinue
$launcher = Get-Command py.exe -CommandType Application -ErrorAction SilentlyContinue
if (-not $python -and -not $launcher) { throw 'Python 3 x64 is required.' }
function Invoke-Python([string[]]$arguments) {
    if ($launcher) { Invoke-Checked $launcher.Source (@('-3') + $arguments) }
    else { Invoke-Checked $python.Source $arguments }
}
try {
    $env:CHORD_TEST_GUI = '1'
    if (-not $UseExistingBundles) {
        $env:CHORD_BUILD_CPU = 'auto'
        Invoke-Checked (Join-Path $root 'tools\build-monolithic-windows.cmd') @()
        $env:CHORD_BUILD_CPU = 'x86-64-v3'
        Invoke-Checked (Join-Path $root 'tools\build-monolithic-windows.cmd') @()
    }
    $universal = Join-Path $root 'dist\vst3-windows-achord\ACHORD.vst3'
    $avx2 = Join-Path $root 'dist\vst3-windows-achord-avx2\ACHORD.vst3'
    foreach ($bundle in @($universal,$avx2)) {
        $module = Join-Path $bundle 'Contents\x86_64-win\ACHORD.vst3'
        if (-not (Test-Path -LiteralPath $module -PathType Leaf)) { throw "Missing module: $module" }
        if ($UseExistingBundles) {
            Invoke-Python @((Join-Path $root 'tools\test_vst3_editor_windows.py'),$module,'--open-only')
        }
        Invoke-Python @((Join-Path $root 'tests\vst3\test_factory_preset.py'),$module)
        Invoke-Python @((Join-Path $root 'tools\validate_vst3_windows.py'),$module)
    }
    $iscc = Get-Command ISCC.exe -CommandType Application -ErrorAction SilentlyContinue
    $isccPath = if ($iscc) { $iscc.Source } else { Join-Path ${env:ProgramFiles(x86)} 'Inno Setup 6\ISCC.exe' }
    if (-not (Test-Path -LiteralPath $isccPath -PathType Leaf)) { throw 'Inno Setup 6.3+ is required. Install it from https://jrsoftware.org/isinfo.php.' }
    [void](New-Item -ItemType Directory -Path $release)
    $module = Join-Path $universal 'Contents\x86_64-win\ACHORD.vst3'
    Invoke-Checked $isccPath @("/DAppVersion=$version","/DPluginPath=$module","/DReleaseOutput=$release",(Join-Path $root 'tools\ACHORD.iss'))
    $installer = Join-Path $release "ACHORD-v$version-windows-x86_64-Setup.exe"
    Invoke-Python @((Join-Path $root 'tools\package_windows.py'),'--universal',$universal,'--avx2',$avx2,'--installer',$installer,'--output',$release)
} finally {
    $env:CHORD_BUILD_CPU = $oldCpu
    $env:CHORD_TEST_GUI = $oldTest
}
