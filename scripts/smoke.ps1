<#
.SYNOPSIS
  Hello world for every target an installed fpc-toolchain build has units for (Windows hosts).
.DESCRIPTION
  smoke.ps1 -Fpc <path to fpc-<ver>.cmd> -Tree <toolchains\<ver>> -Out <dir> [-HostId x86_64-win64]
  Writes <Out>\smoke.tsv (target, compile, link, run, detail) and exits 1 on a compile failure, a link failure
  of an internal-class target, a run failure, or a missing run of a target listed in SMOKE_REQUIRE_RUN.
  Compile-only (-Cn) for embedded/freertos targets and for targets whose class is sdk or that need an Apple SDK.
  Runs: the host's own target, i386-win32 on x64, x86_64-win64 on ARM64 (emulation), wasm32 with wasmtime.
  Links every internal and binutils target (with the binutils shipped in cross\bin).
  Each check program next to this script, smoke-<name>.pas, gives the row <target>:<name> for each target in the
  build's SMOKE_<NAME> (the keys of its toolchain.conf, versions\<version>\toolchain.conf here): it is built with
  the options of its `{ %OPT=... }` first line, if it has one, where the hello world links, and run where the hello
  world runs, and must print "<name> ok". Each of its compiles is stopped after 300 s, and each program run here
  (the hello worlds' too) after 120 s. The
  row fails on any compile, link or run failure, whatever the target's class, and the host's own target fails when
  its row is missing or did not run. A build without the key gets no row.
  A program whose first line is `{ %NEEDLIBC }` links the C library, which the build has for no Linux target: it is
  not built for those.
  A companion directory smoke-<name>/ provides unit sources only to the first compile.
  The linking compile must load their compiled units from the target output directory.
  For each target in SMOKE_LIBRARY that is this host's own, or i386-win32 on x64, the row <target>:library builds a DLL
  and a C program that loads it (smoke-library\) with clang, and runs that program, which checks what the DLL does to
  its host (issues #117 and #118).
#>
param([Parameter(Mandatory)][string]$Fpc, [Parameter(Mandatory)][string]$Tree, [Parameter(Mandatory)][string]$Out,
      [string]$HostId)
$ErrorActionPreference = 'Stop'
if (-not $HostId) {
  $HostId = if ([System.Runtime.InteropServices.RuntimeInformation]::OSArchitecture.ToString() -eq 'Arm64') { 'aarch64-win64' } else { 'x86_64-win64' }
}
New-Item -ItemType Directory -Force $Out | Out-Null
$cls = @{}; $margs = @{}
foreach ($l in Get-Content (Join-Path $Tree 'share\fpc-toolchain\targets.tsv')) {
  if ($l -match '^#') { continue }
  $f = $l -split "`t"; if ($f.Count -ge 5) { $cls[$f[0]] = $f[1]; $margs[$f[0]] = $f[4] }
}
$conf = Get-Content (Join-Path $Tree 'share\fpc-toolchain\toolchain.conf')
# the comma list of a toolchain.conf key, empty when the build does not set it: Select-String emits no match then,
# while piping its (null) .Matches would run ForEach-Object once with $null
function ConfList([string]$Key) {
  @($conf | Select-String "^$Key=(.*)$" | ForEach-Object { $_.Matches[0].Groups[1].Value }) -split ',' | Where-Object { $_ }
}
$req = ConfList 'SMOKE_REQUIRE_RUN'
# Limit SECS LOG EXE ARGS: run EXE with ARGS in the current directory, with no input and both output streams to LOG,
# and return its exit code; after SECS seconds stop it and every process it started and return 124, so a compiler or
# a program that never finishes fails its row instead of holding the job
function Limit([int]$Secs, [string]$Log, [string]$Exe, [string[]]$Arguments) {
  $si = [System.Diagnostics.ProcessStartInfo]::new($Exe)
  foreach ($a in $Arguments) { $si.ArgumentList.Add($a) }
  $si.WorkingDirectory = (Get-Location).ProviderPath
  $si.UseShellExecute = $false; $si.RedirectStandardInput = $true
  $si.RedirectStandardOutput = $true; $si.RedirectStandardError = $true
  $p = [System.Diagnostics.Process]::Start($si)
  $p.StandardInput.Close()
  $so = $p.StandardOutput.ReadToEndAsync(); $se = $p.StandardError.ReadToEndAsync()
  $done = $p.WaitForExit($Secs * 1000)
  if (-not $done) { $p.Kill($true); $p.WaitForExit() }
  Set-Content -Path $Log -Value ($so.Result + $se.Result) -NoNewline
  if ($done) { $p.ExitCode } else { 124 }
}
# how wasmtime runs a program: it finds the directory it runs in under names with a drive, as a host on Windows gives them
$wasmRun = @('run', '--dir', '.::C:/smoke', '--dir', '.::E:\smoke\', '--dir', '.::D:')
# the check programs and their targets
$checks = [ordered]@{}
foreach ($f in Get-ChildItem $PSScriptRoot -Filter 'smoke-*.pas' | Sort-Object Name) {
  $n = $f.BaseName.Substring(6)
  $tl = ConfList ('SMOKE_' + $n.ToUpperInvariant())
  if ($tl) { $checks[$n] = @($tl) }
}
$hello = "program hello; begin writeln('hello from ', {`$I %FPCTARGETCPU%}, '-', {`$I %FPCTARGETOS%}); end."
$unit = "unit hellounit; interface function Greeting: string; implementation function Greeting: string; begin Greeting := 'hello'; end; end."
$unitdir = @{}
foreach ($k in @($margs.Keys)) { foreach ($m in ($margs[$k] -split ';')) { if ($m -like 'UNITDIR=*') { $unitdir[$m.Substring(8)] = $k } } }
$rows = @("target`tcompile`tlink`trun`tdetail"); $bad = $false
foreach ($dir in Get-ChildItem (Join-Path $Tree 'units') -Directory) {
  $t = $dir.Name
  if ($unitdir.ContainsKey($t)) { $t = $unitdir[$t] }
  elseif ($t -notmatch '-') { $t = ($cls.Keys | Where-Object { $_ -like "*-$($dir.Name)" } | Select-Object -First 1) }
  if (-not $t) { continue }
  $cpu, $os = $t -split '-', 2
  $o = Join-Path $Out $t; New-Item -ItemType Directory -Force $o | Out-Null
  # compile inside the target's directory: some linker scripts name objects relative to it
  $opts = @("-P$cpu", "-T$os", '-FE.', '-FU.')
  $src = 'hello.pas'; Set-Content (Join-Path $o 'hello.pas') $hello; Set-Content (Join-Path $o 'hellounit.pas') $unit
  foreach ($m in ($margs[$t] -split ';')) {
    if ($m -like 'SUBARCH=*') { $opts += "-Cp$($m.Substring(8))" }
    if ($m -like 'CROSSOPT=*') { $opts += ($m.Substring(9) -split ' ') }
    if ($m -eq 'SMOKE=unit') { $src = 'hellounit.pas' } elseif ($m -like 'SMOKE=*') { $opts += ($m.Substring(6) -split ' ') }
  }
  $compileOnly = ($os -in @('embedded', 'freertos', 'darwin', 'ios', 'iphonesim')) -or ($cls[$t] -eq 'sdk') -or ($src -ne 'hello.pas')
  Push-Location $o
  & $Fpc @opts -Cn $src *> (Join-Path $o 'compile.log')
  $c = if ($LASTEXITCODE -eq 0) { 'ok' } else { 'FAIL' }
  $lk = '-'; $r = '-'; $detail = ''
  if ($c -eq 'ok' -and -not $compileOnly) {
    & $Fpc @opts $src *> (Join-Path $o 'link.log')
    $lk = if ($LASTEXITCODE -eq 0) { 'ok' } else { 'FAIL' }
  }
  Pop-Location
  if ($lk -eq 'ok') {
    $exe = Get-ChildItem $o -File | Where-Object { $_.Name -in 'hello.exe', 'hello.wasm' } | Select-Object -First 1
    $runs = ($t -eq $HostId) -or ($t -eq 'i386-win32' -and $HostId -eq 'x86_64-win64') -or ($t -eq 'x86_64-win64' -and $HostId -eq 'aarch64-win64')
    # wasmtime 49 dropped wasi-threads, so wasip1threads binaries are linked, not run
    if ($exe -and $exe.Extension -eq '.wasm' -and $os -eq 'wasip1' -and (Get-Command wasmtime -ErrorAction SilentlyContinue)) {
      Push-Location $o
      $ec = Limit 120 (Join-Path $o 'run.log') (Get-Command wasmtime).Source ($wasmRun + $exe.FullName)
      Pop-Location
      $txt = (Get-Content (Join-Path $o 'run.log')) -join ' '; $r = if ($txt -match 'hello from') { 'ok' } else { 'FAIL' }; $detail = $txt
      if ($ec -eq 124) { $detail = 'the program did not finish in 120 s' }
    } elseif ($exe -and $runs) {
      $ec = Limit 120 (Join-Path $o 'run.log') $exe.FullName @()
      $txt = (Get-Content (Join-Path $o 'run.log')) -join ' '; $r = if ($txt -match 'hello from') { 'ok' } else { 'FAIL' }; $detail = $txt
      if ($ec -eq 124) { $detail = 'the program did not finish in 120 s' }
    } else { $r = 'no-emulator' }
  }
  if ($c -eq 'FAIL') { $detail = (Select-String -Path (Join-Path $o 'compile.log') -Pattern 'Error|Fatal' | Select-Object -First 1).Line }
  if ($lk -eq 'FAIL') { $detail = (Select-String -Path (Join-Path $o 'link.log') -Pattern 'Error|Fatal' | Select-Object -First 1).Line }
  if ($c -eq 'FAIL' -or $r -eq 'FAIL' -or ($lk -eq 'FAIL' -and $cls[$t] -in @('internal', 'binutils')) -or ($t -in $req -and $r -ne 'ok')) { $bad = $true }
  $rows += "$t`t$c`t$lk`t$r`t$detail"
  Write-Host ("{0,-24} compile={1,-4} link={2,-5} run={3,-11} {4}" -f $t, $c, $lk, $r, $detail)
  # the check programs for this target: built where hello links, run where it ran; on the host's own target it must run
  foreach ($n in $checks.Keys) {
    if ($lk -ne 'ok' -or $t -notin $checks[$n]) { continue }
    $f = Join-Path $PSScriptRoot "smoke-$n.pas"
    $xo = @()
    $first = Get-Content $f -TotalCount 1
    if ($first -eq '{ %NEEDLIBC }' -and $t -like '*-linux') { continue }
    if ($first -match '^\{ %OPT=(.*) \}$') { $xo = @($Matches[1] -split ' ' | Where-Object { $_ }) }
    Copy-Item $f (Join-Path $o "$n.pas")
    Push-Location $o
    $log = Join-Path $o "$n.log"
    # a check can include another one
    $xo += "-Fi$PSScriptRoot"
    $compileOpts = $opts + $xo
    $companion = Join-Path $PSScriptRoot "smoke-$n"
    if (Test-Path -LiteralPath $companion -PathType Container) {
      # Rebuild the companion even when -Out still holds a PPU from a previous run.
      $compileOpts += @('-B', "-Fu$companion")
    }
    $ec = Limit 300 $log $Fpc ($compileOpts + @('-Cn', "$n.pas"))
    $nc = if ($ec -eq 0) { 'ok' } else { 'FAIL' }
    $nl = '-'; $nr = '-'; $nd = ''
    if ($nc -eq 'ok') {
      $ec = Limit 300 $log $Fpc ($opts + $xo + @("$n.pas"))
      $nl = if ($ec -eq 0) { 'ok' } else { 'FAIL' }
    }
    if ($nl -eq 'ok') {
      if ($r -eq 'ok') {
        # run as the hello world ran: wasm32 under wasmtime
        $runlog = Join-Path $o "$n.run.log"
        if ($os -eq 'wasip1') { $ec = Limit 120 $runlog (Get-Command wasmtime).Source ($wasmRun + (Join-Path $o "$n.wasm")) }
        else { $ec = Limit 120 $runlog (Join-Path $o "$n.exe") @() }
        $nd = (Get-Content $runlog) -join ' '
        $nr = if ($ec -eq 0 -and $nd -match "$n ok") { 'ok' } else { 'FAIL' }
        if ($ec -eq 124) { $nd = "the program did not finish in 120 s" }
      } elseif ($r -eq 'no-emulator') { $nr = 'no-emulator' }
      if ($t -eq $HostId -and $nr -ne 'ok' -and $nr -ne 'FAIL') { $nr = 'FAIL'; $nd = "not run: the host's hello world did not run" }
    } elseif ($ec -eq 124) { $nd = 'the compiler did not finish in 300 s' }
    else { $nd = (Select-String -Path $log -Pattern 'Error|Fatal' | Select-Object -First 1).Line }
    Pop-Location
    if ($nc -eq 'FAIL' -or $nl -eq 'FAIL' -or $nr -eq 'FAIL') { $bad = $true }
    $rows += "${t}:$n`t$nc`t$nl`t$nr`t$nd"
    Write-Host ("{0,-24} compile={1,-4} link={2,-5} run={3,-11} {4}" -f "${t}:$n", $nc, $nl, $nr, $nd)
  }
}
# the host's own target in a check's SMOKE_<NAME> must have its row, even when its units or its hello world were missing
foreach ($n in $checks.Keys) {
  if ($HostId -in $checks[$n] -and -not ($rows | Where-Object { $_ -like "${HostId}:$n`t*" })) {
    $bad = $true
    $rows += "${HostId}:$n`t-`t-`tFAIL`tnot run: no hello world of the host's own target linked"
    Write-Host ("{0,-24} compile={1,-4} link={2,-5} run={3,-11} {4}" -f "${HostId}:$n", '-', '-', 'FAIL', "not run: no hello world of the host's own target linked")
  }
}
# a DLL in a host that is not a Pascal program: smoke-library\host.c, built with clang, loads, calls and unloads
# smoke-library\smokelib.pas. The DLL is built three times: with -O2, with -O2 and stack checking (-Ct, which adds no
# checks on Windows), and with -O4 and line information.
$triples = @{ 'x86_64-win64' = 'x86_64-pc-windows-msvc'; 'i386-win32' = 'i686-pc-windows-msvc'; 'aarch64-win64' = 'aarch64-pc-windows-msvc' }
foreach ($t in ConfList 'SMOKE_LIBRARY') {
  if (-not ($t -eq $HostId -or ($t -eq 'i386-win32' -and $HostId -eq 'x86_64-win64'))) { continue }
  $o = Join-Path $Out "library-$t"; New-Item -ItemType Directory -Force $o | Out-Null
  Copy-Item (Join-Path $PSScriptRoot 'smoke-library\*') $o
  $cpu, $os = $t -split '-', 2
  $c = 'ok'; $lk = 'ok'; $r = 'ok'; $detail = ''
  $cc = (Get-Command clang -ErrorAction SilentlyContinue).Source
  Push-Location $o
  $hostLog = Join-Path $o 'host.log'
  if (-not $cc) { $c = 'FAIL'; $lk = '-'; $r = '-'; $detail = 'no clang for host.c' }
  elseif ((Limit 300 $hostLog $cc @("--target=$($triples[$t])", '-O1', '-o', 'host.exe', 'host.c', '-lpsapi')) -ne 0) {
    $c = 'FAIL'; $lk = '-'; $r = '-'
    $detail = "host.c: $((Select-String -Path $hostLog -Pattern 'error' | Select-Object -First 1).Line)"
  } else {
    foreach ($w in 'O2', 'O2stack', 'O4lines') {
      $wo = switch ($w) { 'O2' { @('-O2') } 'O2stack' { @('-O2', '-Ct') } 'O4lines' { @('-O4', '-g', '-gl') } }
      $dir = Join-Path $o $w; New-Item -ItemType Directory -Force $dir | Out-Null
      $log = Join-Path $o "$w.log"
      if ((Limit 300 $log $Fpc (@("-P$cpu", "-T$os", "-FU$dir", "-FE$dir", '-B') + $wo + @('smokelib.pas'))) -ne 0) {
        $c = 'FAIL'; $lk = '-'; $r = '-'
        $detail = "${w}: $((Select-String -Path $log -Pattern 'Error|Fatal' | Select-Object -First 1).Line)"; break
      }
      $runlog = Join-Path $o "$w.run.log"
      $ec = Limit 120 $runlog (Join-Path $o 'host.exe') @((Join-Path $dir 'smokelib.dll'))
      $txt = @(Get-Content $runlog)
      if ($ec -ne 0 -or ($txt -join ' ') -notmatch 'library ok') {
        # the place of a crash if there is one, as other lines can follow it, or else the last line
        $line = @(@($txt -match '^library CRASH') + @($txt | Select-Object -Last 1))[0]
        $r = 'FAIL'; $detail = "${w}: exit code $ec, $line"; break
      }
      $detail = 'library ok (O2 O2stack O4lines)'
    }
  }
  Pop-Location
  if ($c -eq 'FAIL' -or $r -eq 'FAIL') { $bad = $true }
  $rows += "${t}:library`t$c`t$lk`t$r`t$detail"
  Write-Host ("{0,-24} compile={1,-4} link={2,-5} run={3,-11} {4}" -f "${t}:library", $c, $lk, $r, $detail)
}
$rows | Set-Content (Join-Path $Out 'smoke.tsv')
if ($bad) { Write-Error 'smoke failed'; exit 1 }
'smoke ok'
