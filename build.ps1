param(
    $fast,
    $ScriptDir = $PSScriptRoot
)
Set-Location $ScriptDir
$ErrorActionPreference = "Stop"
. deps/spiral/scripts/core.ps1
. deps/spiral/lib/spiral/lib.ps1

$notebooks = @(Get-ChildItem lib, apps/regex_laws -Filter *.spi | ForEach-Object { '--path'; $_.FullName }) + @('--path', (Join-Path $ScriptDir 'apps' 'precomputed' 'precomputed_check.spi'))
$env:SPIRAL_CELLS_MEMO = '0'
$cellsStarted = Get-Date
$cellsRunner = @($env:SPIRAL_CELLS_ROOT ? (Join-Path $env:SPIRAL_CELLS_ROOT 'run_grimoire.ps1') : $null; $env:SPIRAL_CELLS_ROOT ? (Join-Path $env:SPIRAL_CELLS_ROOT 'spi' 'run_grimoire.ps1') : $null; (Join-Path $ScriptDir '..' 'rig' 'apps' 'cells' 'run_grimoire.ps1'); (Join-Path $ScriptDir 'deps' 'spiral' 'apps' 'cells' 'spi' 'run_grimoire.ps1')) | Where-Object { $_ -and (Test-Path -LiteralPath $_) } | Select-Object -First 1
Push-Location (Split-Path $cellsRunner)
try { $cells = @(& pwsh -NoProfile -File $cellsRunner --gate @notebooks 2>&1 | ForEach-Object { "$_" }); $cellsExit = $LASTEXITCODE }
finally { Pop-Location }
$cells | ForEach-Object { Write-Output "build.ps1 / cells / $_" }
if ($IsWindows -and ($cells -match 'compiler socket failed')) {
    Get-WinEvent -FilterHashtable @{ LogName = 'Application'; ProviderName = 'Application Error'; StartTime = $cellsStarted } -ErrorAction Ignore |
        Where-Object { $_.Message -match 'Faulting application name: dotnet\.exe' } |
        ForEach-Object { $_.Message -split "`r?`n" | Where-Object { $_ -match '^(Faulting module name|Exception code|Fault offset):' } } |
        ForEach-Object { Write-Output "build.ps1 / cells / compiler crash / $($_.Trim())" }
}
if ($cellsExit -ne 0) { throw "build.ps1 / Spiral test cells exited $cellsExit" }
if (!($cells -match '^spiral-tests total')) { throw "build.ps1 / Spiral test cells printed no spiral-tests total line" }

if (!(BuildSpiral lib/rx_model/rx_model.spi lib/rx_model/rx_model.rs "regex/rx_model")) {
    throw "RUST-FAILED regex/rx_model / compile"
}
foreach ($unit in 'rx_fixtures', 'rx_unicode', 'rx_deriv', 'rx_dfa', 'rx_min', 'rx_cert', 'rx_agree') {
    if (!(BuildSpiral "lib/$unit/$unit.spi" "lib/$unit/$unit.rs" "regex/$unit")) {
        throw "RUST-FAILED regex/$unit / compile"
    }
}
if (!(BuildSpiral lib/rx_workloads/rx_workloads.spi lib/rx_workloads/rx_workloads.rs "regex/rx_workloads")) {
    throw "RUST-FAILED regex/rx_workloads / compile"
}
foreach ($unit in 'rx_bytes', 'rx_table', 'rx_dense', 'rx_rust_lex', 'rx_rust_fold', 'rx_rust_class', 'rx_rust_parts', 'rx_rust_word', 'rx_rust', 'rx_ssv_graph', 'rx_ssv_layout', 'rx_ssv_frame', 'rx_hopcroft') {
    if (!(BuildSpiral "lib/$unit/$unit.spi" "lib/$unit/$unit.rs" "regex/$unit")) {
        throw "RUST-FAILED regex/$unit / compile"
    }
}
if (!(BuildSpiral lib/rx_crate/rx_crate.spi lib/rx_crate/rx_crate.rs "regex/rx_crate")) {
    throw "RUST-FAILED regex/rx_crate / compile"
}
if (!(BuildSpiral lib/rx_lazy/rx_lazy.spi lib/rx_lazy/rx_lazy.rs "regex/rx_lazy")) {
    throw "RUST-FAILED regex/rx_lazy / compile"
}
if (!(BuildSpiral lib/rx_emit/rx_emit.spi lib/rx_emit/rx_emit.rs "regex/rx_emit")) {
    throw "RUST-FAILED regex/rx_emit / compile"
}
if (!(BuildSpiral lib/rx_facts/rx_facts.spi lib/rx_facts/rx_facts.rs "regex/rx_facts")) {
    throw "RUST-FAILED regex/rx_facts / compile"
}
if (!(BuildSpiral lib/rx_conformance/rx_conformance.spi lib/rx_conformance/rx_conformance.rs "regex/rx_conformance")) {
    throw "RUST-FAILED regex/rx_conformance / compile"
}
if (!(BuildSpiral lib/rx_external/rx_external.spi lib/rx_external/rx_external.rs "regex/rx_external")) {
    throw "RUST-FAILED regex/rx_external / compile"
}
if (!(BuildSpiral apps/ssv_video/ssv_video.spi apps/ssv_video/ssv_video.rs "regex/ssv_video")) {
    throw "RUST-FAILED regex/ssv_video / compile"
}
foreach ($unit in 'rx_bench_ext', 'rx_bench_core', 'rx_bench_extra', 'rx_bench_fuzz', 'rx_bench_report') {
    if (!(BuildSpiral "lib/$unit/$unit.spi" "lib/$unit/$unit.rs" "regex/$unit")) {
        throw "RUST-FAILED regex/$unit / compile"
    }
}
if (!(BuildSpiral apps/bench/bench.spi apps/bench/bench.rs "regex/bench")) {
    throw "RUST-FAILED regex/bench / compile"
}
$denseBodies = @(Get-ChildItem apps/bench, lib/rx_bench_core, lib/rx_bench_extra, lib/rx_bench_fuzz, lib/rx_bench_ext, lib/rx_bench_report -Filter *.rs -Recurse | Where-Object { $_.FullName -notmatch '[\\/]target[\\/]' } | ForEach-Object {
        $lines = @(Get-Content $_.FullName)
        for ($i = 0; $i -lt $lines.Count; $i++) {
            if ($lines[$i] -match '^(pub )?fn (dense_full|dense_step)_\d+') {
                $name = $Matches[0] -replace '^(pub )?fn ', ''
                $end = $i + 1
                while ($end -lt $lines.Count -and $lines[$end] -ne '}') { $end++ }
                [pscustomobject]@{ Name = $name; Body = ($lines[($i + 1)..$end] -join "`n") }
            }
        } })
if ($denseBodies.Count -lt 2) { throw "build.ps1 / dense census: found $($denseBodies.Count) of the dense_full and dense_step bodies in the generated bench crates" }
$denseFaults = @($denseBodies | Where-Object { $_.Body -match '\.clone\(\)|Rc::new|wrapping_mul' } | ForEach-Object Name)
if ($denseFaults) { throw "build.ps1 / dense census: the dense matcher loop clones, allocates an Rc or multiplies per step in $($denseFaults -join ', ')" }
Write-Output "build.ps1 / dense census / $($denseBodies.Count) generated bodies, no clone, no Rc::new, no per-step multiply"
{ cargo build --release } | Invoke-Block
$cargoTarget = (cargo metadata --format-version 1 --no-deps | ConvertFrom-Json).target_directory
if (!$cargoTarget) { throw "RUST-FAILED regex / cargo metadata found no target directory" }

$report = @(& (Join-Path $cargoTarget 'release' "regex-bench$(_exe)"))
$benchExit = $LASTEXITCODE
[IO.File]::WriteAllText((Join-Path $ScriptDir 'apps' 'bench' 'report.html'), (($report -join "`n") + "`n"))
if ($benchExit -ne 0) { throw "build.ps1 / regex-bench exited ${benchExit}: a deterministic row or an arm count disagrees (bench/report.html)" }
Write-Output "build.ps1 / bench / bench/report.html"

$env:REGEX_EMIT_PRECOMPUTED = '1'
$precomputed = @(& (Join-Path $cargoTarget 'release' "regex-bench$(_exe)"))
$precomputedExit = $LASTEXITCODE
Remove-Item Env:REGEX_EMIT_PRECOMPUTED
if ($precomputedExit -ne 0) { throw "build.ps1 / regex-bench precomputed emit exited $precomputedExit" }
$precomputedPath = Join-Path $ScriptDir 'apps' 'precomputed' 'precomputed_tables.spi'
$precomputedText = ($precomputed -join "`n") + "`n"
$precomputedNow = if (Test-Path $precomputedPath) { [IO.File]::ReadAllText($precomputedPath).Replace("`r`n", "`n") } else { '' }
$precomputedLayoutFree = { param($s) $s -replace '[\s;]+', '' }
if ($precomputedNow -ne $precomputedText -and (& $precomputedLayoutFree $precomputedNow) -eq (& $precomputedLayoutFree $precomputedText)) {
    Write-Output "build.ps1 / apps/precomputed / precomputed_tables.spi matches the emitter in content (only its layout differs: the formatter ran over it)"
}
elseif ($precomputedNow -ne $precomputedText) {
    [IO.File]::WriteAllText($precomputedPath, $precomputedText)
    throw "build.ps1 / apps/precomputed/precomputed_tables.spi was stale and is now regenerated from the bench emitter; commit the regenerated file"
}
Write-Output "build.ps1 / apps/precomputed / precomputed_tables.spi matches the emitter"

$generated = @(Get-ChildItem apps/bench, apps/ssv_video, lib -Filter *.rs -Recurse | Where-Object { $_.FullName -notmatch '[\\/]target[\\/]' } | ForEach-Object { [pscustomobject]@{ Path = $_.FullName; Lines = @(Get-Content $_.FullName).Count } } | Sort-Object Lines -Descending)
Write-Output "build.ps1 / largest generated file / $($generated[0].Lines) lines / $($generated[0].Path)"
if ($generated[0].Lines -gt 1000) { throw "build.ps1 / 1000-line gate: $($generated[0].Path) has $($generated[0].Lines) lines (split it at the Spiral source)" }
Write-Output "REGEX-OK"
