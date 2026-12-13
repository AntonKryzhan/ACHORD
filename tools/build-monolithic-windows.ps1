$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$root = Split-Path -Parent $PSScriptRoot
$cpu = [Environment]::GetEnvironmentVariable('CHORD_BUILD_CPU')
if ([string]::IsNullOrWhiteSpace($cpu)) { $cpu = 'auto' }
$cpuFlags = @()
$targetName = 'vst3-windows-achord'
if ($cpu -eq 'x86-64-v3') {
    $cpuFlags = @('-march=x86-64-v3','-DDN_CPU_PROFILE=3')
    $targetName = 'vst3-windows-achord-avx2'
} elseif ($cpu -ne 'auto') {
    throw 'CHORD_BUILD_CPU must be auto or x86-64-v3.'
}
$target = Join-Path $root ('dist\' + $targetName)
$work = Join-Path $root ('dist\' + $targetName + '.build-' + [Guid]::NewGuid().ToString('N'))
$dlm = $env:DLM_EXE
$cc = $env:CC
$utf8 = New-Object System.Text.UTF8Encoding($false)

function Invoke-Checked([string]$exe, [string[]]$arguments) {
    & $exe @arguments
    if ($LASTEXITCODE -ne 0) { throw "$exe failed (exit $LASTEXITCODE)" }
}

# Keep the DSP and editor runtime state separate, just as in the two DLL build.
# Only their public runtime helper names collide; the state itself is TU-local.
function Write-ObjectSource([string]$inputFile, [string]$outputFile, [bool]$editor) {
    $source = [IO.File]::ReadAllText($inputFile)
    $pattern = '(?m)^([ \t]*#define[ \t]+DN_EXPORT)[ \t]+__declspec\(dllexport\)[ \t]*\r?$'
    if ([regex]::Matches($source, $pattern).Count -ne 1) {
        throw "Unsupported DLM generated C export declaration: $inputFile"
    }
    $source = [regex]::Replace($source, $pattern, '$1')
    if ($editor) {
        $names = @([regex]::Matches($source, '(?m)^DN_EXPORT[^\r\n]*?\b(dlm_native_[A-Za-z0-9_]+)\s*\(') | ForEach-Object { $_.Groups[1].Value } | Sort-Object -Unique)
        foreach ($required in @('dlm_native_last_error','dlm_native_runtime_init','dlm_native_runtime_shutdown')) {
            if ($names -notcontains $required) { throw "DLM UI runtime symbol missing: $required" }
        }
        $prefix = ($names | ForEach-Object { "#define $_ chord_ui_$_" }) -join "`n"
        $source = $prefix + "`n" + $source
    }
    [IO.File]::WriteAllText($outputFile, $source, $utf8)
}

function New-DlmObject([string]$name, [string]$relativeSource, [bool]$editor) {
    $source = Join-Path $root $relativeSource
    if (-not (Test-Path -LiteralPath $source -PathType Leaf)) { throw "Missing source: $source" }
    $output = Join-Path $work ($name + '.dll')
    # Generate fresh native C for both independent DLM runtimes.
    Invoke-Checked $dlm @('build','--allow-unsafe','--c-only','--target','sharedlib','-o',$output,$source)
    $generated = $output + '.c'
    if (-not (Test-Path -LiteralPath $generated -PathType Leaf)) { throw "DLM did not emit $generated" }
    $objectSource = Join-Path $work ($name + '.static.c')
    $object = Join-Path $work ($name + '.o')
    Write-ObjectSource $generated $objectSource $editor
    if ($editor) {
        # The cache adapter reuses the pinned SDK's exact software rasterizer.
        $prepare = Join-Path $root 'tools\prepare_editor.py'
        $launcher = Get-Command py.exe -CommandType Application -ErrorAction SilentlyContinue
        if ($launcher) { Invoke-Checked $launcher.Source @('-3',$prepare,$objectSource) }
        else {
            $python = (Get-Command python.exe -CommandType Application -ErrorAction Stop).Source
            Invoke-Checked $python @($prepare,$objectSource)
        }
        # Keep Win32 callbacks, TLS, SEH/setjmp and the renderer outside whole-program LTO.
        Invoke-Checked $cc @('-std=gnu11','-O2','-fno-lto','-fno-fast-math','-ffp-contract=off','-w','-c',$objectSource,'-o',$object)
    } else {
        Invoke-Checked $cc (@('-std=gnu11','-O3','-flto','-funroll-loops','-ftree-vectorize','-fno-fast-math','-ffp-contract=off','-w','-c',$objectSource,'-o',$object) + $cpuFlags)
    }
}

try {
    if (-not $dlm -or -not $cc) { throw 'Run build-monolithic-windows.cmd to initialize DLM and GCC.' }
    if (Test-Path -LiteralPath $target) { throw "Output already exists. Move it aside before rebuilding: $target" }
    $machine = (& $cc '-dumpmachine' | Out-String).Trim()
    if ($LASTEXITCODE -ne 0 -or $machine -notmatch '^x86_64-.*mingw') { throw "A Windows x64 MinGW GCC is required: $machine" }
    $objdump = (& $cc '-print-prog-name=objdump' | Out-String).Trim()
    if ($LASTEXITCODE -ne 0 -or -not $objdump) { throw 'Cannot locate MinGW objdump.' }
    if (-not [IO.Path]::IsPathRooted($objdump)) {
        $ccDir = Split-Path -Parent (Get-Command $cc -CommandType Application).Source
        $objdumpName = if ($objdump.EndsWith('.exe')) { $objdump } else { $objdump + '.exe' }
        $sibling = Join-Path $ccDir $objdumpName
        if (Test-Path -LiteralPath $sibling -PathType Leaf) { $objdump = $sibling }
    }
    [void](New-Item -ItemType Directory -Path $work)
    New-DlmObject 'core' 'src\live_core.dlm' $false
    New-DlmObject 'editor' 'src\live_editor.dlm' $true
    $plugin = Join-Path $work 'ACHORD.vst3'
    $bridge = Join-Path $root 'vst3\bridge.c'
    $include = Join-Path $root 'include'
    $bridgeObject = Join-Path $work 'bridge.o'
    Invoke-Checked $cc @('-std=gnu11','-O2','-fno-lto','-fno-fast-math','-ffp-contract=off','-DCHORD_MONOLITHIC',"-I$include",'-c',$bridge,'-o',$bridgeObject)
    # -static applies to GCC's support libraries, not to the PE DLL output.
    # The Windows system import libraries remain ordinary OS imports.
    Invoke-Checked $cc (@('-std=gnu11','-O3','-flto','-funroll-loops','-fno-fast-math','-ffp-contract=off','-shared','-static','-static-libgcc','-static-libstdc++',$bridgeObject,(Join-Path $work 'core.o'),(Join-Path $work 'editor.o'),'-Wl,--no-undefined,--exclude-all-symbols','-Wl,-Bstatic','-Wl,--start-group','-latomic','-lwinpthread','-Wl,--end-group','-lcomdlg32','-luser32','-lgdi32','-lshell32','-lws2_32','-ladvapi32','-lm','-o',$plugin) + $cpuFlags)
    if (-not (Test-Path -LiteralPath $plugin -PathType Leaf)) { throw 'No VST3 output.' }
    $pe = & $objdump '-p' $plugin
    if ($LASTEXITCODE -ne 0) { throw 'Cannot inspect VST3 PE imports/exports.' }
    $peText = $pe -join "`n"
    if ($peText -notmatch 'file format pei-x86-64' -or $peText -notmatch '(?m)^\s*DLL\s*$') { throw 'Output is not a Windows x64 PE DLL.' }
    $imports = @([regex]::Matches($peText, '(?im)^\s*DLL Name:\s*(\S+)') | ForEach-Object { $_.Groups[1].Value.ToLowerInvariant() } | Sort-Object -Unique)
    if ($imports.Count -eq 0) { throw 'No PE imports found; refusing unverified output.' }
    $system = @('kernel32.dll','kernelbase.dll','ntdll.dll','msvcrt.dll','ucrtbase.dll','user32.dll','gdi32.dll','gdi32full.dll','comdlg32.dll','shell32.dll','ws2_32.dll','advapi32.dll','ole32.dll','oleaut32.dll','bcrypt.dll','secur32.dll','shlwapi.dll','combase.dll','rpcrt4.dll','opengl32.dll','winmm.dll','version.dll','psapi.dll','normaliz.dll')
    foreach ($dll in $imports) {
        if ($system -notcontains $dll -and $dll -notmatch '^api-ms-win-(core|crt)-[a-z0-9-]+\.dll$') { throw "Non-system DLL dependency: $dll" }
    }
    if ($peText -notmatch '(?m)^\s*\[\s*\d+\]\s+(?:\+base\[\s*\d+\]\s+[0-9a-fA-F]+\s+)?GetPluginFactory\s*$' -or $peText -notmatch '(?m)^\s*\[\s*\d+\]\s+(?:\+base\[\s*\d+\]\s+[0-9a-fA-F]+\s+)?InitDll\s*$' -or $peText -notmatch '(?m)^\s*\[\s*\d+\]\s+(?:\+base\[\s*\d+\]\s+[0-9a-fA-F]+\s+)?ExitDll\s*$') { throw 'Required VST3 exports missing.' }
    Write-Host ('Verified system imports: ' + ($imports -join ', '))
    if ($env:CHORD_TEST_GUI -ne '0') {
        $test = Join-Path $root 'tools\test_vst3_editor_windows.py'
        $launcher = Get-Command py.exe -CommandType Application -ErrorAction SilentlyContinue
        try {
            if ($launcher) { Invoke-Checked $launcher.Source @('-3',$test,$plugin,'--open-only') }
            else {
                $python = (Get-Command python.exe -CommandType Application -ErrorAction Stop).Source
                Invoke-Checked $python @($test,$plugin,'--open-only')
            }
        } catch {
            $log = Join-Path ([IO.Path]::GetTempPath()) 'ACHORD-GUI.log'
            if (Test-Path -LiteralPath $log) { Get-Content -LiteralPath $log -Tail 30 | Out-Host }
            throw
        }
        Write-Host 'Verified: Win32 VST3 GUI opened, five tabs painted and editor reopened.'
    } else { Write-Warning 'GUI smoke test explicitly disabled (CHORD_TEST_GUI=0).' }
    # Standard VST3 bundle, containing exactly one self-contained PE module.
    $bundle = Join-Path $work 'publish\ACHORD.vst3'
    $bin = Join-Path $bundle 'Contents\x86_64-win'
    [void](New-Item -ItemType Directory -Path $bin -Force)
    Move-Item -LiteralPath $plugin -Destination (Join-Path $bin 'ACHORD.vst3')
    Move-Item -LiteralPath (Join-Path $work 'publish') -Destination $target -ErrorAction Stop
    Write-Host ('READY: ' + (Join-Path $target 'ACHORD.vst3'))
    Write-Host 'Standard Windows x64 VST3 bundle; one self-contained module, no additional DLLs.'
    if ($cpu -eq 'x86-64-v3') { Write-Host 'CPU-specific x86-64-v3 build: use only on compatible CPUs (AVX2, FMA, BMI and other v3 features).' }
} catch {
    [Console]::Error.WriteLine($_.Exception.Message)
    exit 1
} finally {
    if (Test-Path -LiteralPath $work) { Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue }
}
exit 0
