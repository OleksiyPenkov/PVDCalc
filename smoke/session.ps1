[CmdletBinding()]
param(
    [string] $Exe,
    [switch] $KeepWorkdir
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$script:Proc      = $null
$script:NextId    = 100
$script:CallCount = 0

function Say([string] $Text) { Write-Host $Text }

function Fail([string] $Text) {
    Write-Host ''
    Write-Host "FAIL: $Text" -ForegroundColor Red
    Stop-Server
    exit 1
}

function Stop-Server {
    if ($null -eq $script:Proc) { return }
    $proc = $script:Proc
    $script:Proc = $null
    try {
        if (-not $proc.HasExited) {
            $proc.StandardInput.Close()
            if (-not $proc.WaitForExit(15000)) {
                $proc.Kill()
                $null = $proc.WaitForExit(5000)
                Fail 'PVDCalcMCP.exe did not exit within 15 s after stdin close'
            }
        }
        if ($proc.ExitCode -ne 0) {
            Fail "PVDCalcMCP.exe exited with code $($proc.ExitCode), expected 0"
        }
    } finally {
        $proc.Dispose()
    }
}

function Start-Server([string] $ExePath, [string] $WorkDir) {
    $psi = [System.Diagnostics.ProcessStartInfo]::new()
    $psi.FileName               = $ExePath
    $psi.Arguments              = '--workdir "' + $WorkDir + '"'
    $psi.UseShellExecute        = $false
    $psi.RedirectStandardInput  = $true
    $psi.RedirectStandardOutput = $true
    $psi.StandardInputEncoding  = [System.Text.UTF8Encoding]::new($false)
    $psi.StandardOutputEncoding = [System.Text.UTF8Encoding]::new($false)
    $script:Proc = [System.Diagnostics.Process]::Start($psi)
}

function Read-Line([int] $TimeoutSec = 180) {
    $task = $script:Proc.StandardOutput.ReadLineAsync()
    if (-not $task.Wait($TimeoutSec * 1000)) { Fail "no response within $TimeoutSec s" }
    $line = $task.Result
    if ($null -eq $line) { Fail 'the server closed stdout unexpectedly' }
    return $line
}

function Send-Rpc([string] $Method, $Params, [switch] $Notification, [int] $TimeoutSec = 180) {
    $req = [ordered]@{ jsonrpc = '2.0' }
    if (-not $Notification) {
        $script:NextId++
        $req['id'] = $script:NextId
    }
    $req['method'] = $Method
    if ($null -ne $Params) { $req['params'] = $Params }

    $json = $req | ConvertTo-Json -Depth 30 -Compress
    $script:Proc.StandardInput.WriteLine($json)
    $script:Proc.StandardInput.Flush()
    if ($Notification) { return $null }

    $resp = Read-Line -TimeoutSec $TimeoutSec | ConvertFrom-Json
    if ($resp.id -ne $req['id']) { Fail "response id $($resp.id) does not match request id $($req['id'])" }
    return $resp
}

function Invoke-Tool([string] $Name, $Arguments, [switch] $ExpectError, [int] $TimeoutSec = 180) {
    if ($null -eq $Arguments) { $Arguments = @{} }
    $script:CallCount++
    $resp = Send-Rpc 'tools/call' @{ name = $Name; arguments = $Arguments } -TimeoutSec $TimeoutSec

    if ($null -ne $resp.PSObject.Properties['error']) {
        Fail "$Name returned a JSON-RPC error: $($resp.error | ConvertTo-Json -Depth 6 -Compress)"
    }
    $text    = $resp.result.content[0].text
    $payload = $text | ConvertFrom-Json
    $isError = ($null -ne $resp.result.PSObject.Properties['isError']) -and $resp.result.isError

    if ($ExpectError) {
        if (-not $isError) { Fail "$Name was expected to fail but returned: $text" }
        return $payload
    }
    if ($isError) { Fail "$Name failed: $text" }
    return $payload
}

function Wait-JobDone([string] $JobId, [int] $TimeoutSec = 180) {
    $sw = [System.Diagnostics.Stopwatch]::StartNew()
    while ($true) {
        $st = Invoke-Tool 'job_status' @{ job_id = $JobId }
        if ($st.state -in @('finished', 'failed', 'cancelled', 'unknown')) { return $st }
        if ($sw.Elapsed.TotalSeconds -gt $TimeoutSec) {
            Fail "job $JobId still '$($st.state)' after $TimeoutSec s (iteration $($st.iteration)/$($st.max_iterations))"
        }
        Start-Sleep -Milliseconds 200
    }
}

function New-FastWFitProject($CalRelPath, [int] $Pop = 6, [int] $Iters = 3, [int] $FitParticles = 3000, [long] $Seed = 777) {
    return [ordered]@{
        schema_version = 1
        units          = 'canonical_mm_A_eV_V'
        name           = 'MCP_Smoke_W_Fit'
        chamber        = [ordered]@{
            chamber_radius_mm    = 225.0
            chamber_height_mm    = 350.0
            A_wall_mm2           = 400000.0
            chimney_enabled      = $true
            chimney_radius_mm    = 62.0
            chimney_height_mm    = 50.0
            shutter_open         = $true
            shutter_z_mm         = 55.0
            substrate_width_x_mm = 80.0
            substrate_width_y_mm = 80.0
            A_holder_mm2         = 6400.0
            blade_enabled        = $false
            blade_gap_z_mm       = 0.3
            blade_edge_x_mm      = -7.5
        }
        source_mode = 'sequential'
        sources     = @(
            [ordered]@{
                name                 = 'DC_B_W'
                kind                 = 'magnetron'
                material_symbol      = 'W'
                pose                 = [ordered]@{
                    center_x_mm      = 0.0
                    center_y_mm      = 0.0
                    lift_z_mm        = 100.0
                    tilt_theta_rad   = 0.0
                    tilt_phi_rad     = 0.0
                    target_radius_mm = 50.8
                }
                use_imported_b_field = $false
                b_field_csv_path     = ''
                racetrack_r0_mm      = 26.0
                racetrack_sigma_r_mm = 7.0
                ion_current_A        = 1.0
                discharge_power_W    = 460.0
                neg_ion_yield_override = -1.0
            }
        )
        gas = [ordered]@{
            pressure_Ar_mTorr = 3.0
            pressure_O2_mTorr = 0.0
            pressure_N2_mTorr = 0.0
            flow_Ar_sccm      = 30.0
            flow_O2_sccm      = 0.0
            flow_N2_sccm      = 0.0
            pump_speed_Lps    = 120.0
            gas_temp_K        = 300.0
            rarefaction_alpha = 0.5
        }
        reactive = [ordered]@{
            enabled = $false
        }
        substrate = [ordered]@{
            width_x_mm                 = 80.0
            width_y_mm                 = 80.0
            A_holder_mm2               = 6400.0
            motion                     = 'rotate'
            is_insulating              = $true
            thickness_mm               = 0.5
            epsilon_r                  = 4.6
            bias_mode                  = 'floating'
            bias_V                     = 0.0
            include_resputtering       = $false
            include_ion_bias_resputtering = $false
        }
        plasma = [ordered]@{
            Vp0_V            = 15.0
            electron_temp_eV = 2.5
            ni_scale         = 1e16
            metal_ion_frac   = 0.02
            dissoc_O2_frac   = 0.1
            dissoc_N2_frac   = 0.05
        }
        simulation = [ordered]@{
            potential             = 'ZBL'
            chi_min_deg           = 0.5
            grid_nx               = 16
            grid_ny               = 16
            num_particles         = $FitParticles
            deposition_time_sec   = 100.0
            record_blade_packets  = $false
            use_time_sliced_blade = $false
            use_gpu               = $false
            seed                  = $Seed
            num_threads           = 0
        }
        calibration_datasets = @(
            [ordered]@{
                name      = 'w_scan'
                kind      = 'profilm_profile'
                enabled   = $true
                weight    = 1.0
                file_path = $CalRelPath
            }
        )
        fit_bounds = @(
            [ordered]@{
                param        = 'racetrack_r0'
                source_index = 0
                enabled      = $true
                min          = 20.0
                max          = 40.0
                init         = 26.0
                log_scale    = $false
            }
        )
        lfpso = [ordered]@{
            population     = $Pop
            max_iterations = $Iters
            fit_particles  = $FitParticles
            tolerance      = 1e-9
        }
    }
}

$EXPECTED_TOOLS = @(
    'describe_server', 'load_project', 'save_project', 'list_materials',
    'calc_flux', 'calc_reactive_curve', 'fit_chamber', 'optimize_process',
    'export_lammps', 'design_mask', 'export_mask',
    'job_status', 'job_wait', 'job_result', 'cancel_job'
)

$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
if (-not $Exe) {
    $candidates = @(
        (Join-Path $repoRoot 'out\bin\Win64\Release\PVDCalcMCP.exe'),
        (Join-Path $repoRoot 'out\bin\Win64\Debug\PVDCalcMCP.exe'),
        (Join-Path $repoRoot 'out\bin\PVDCalcMCP.exe')
    )
    $Exe = $candidates | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
    if (-not $Exe) { $Exe = $candidates[0] }
}
if (-not (Test-Path -LiteralPath $Exe)) { Fail "server executable not found: $Exe" }

$noArgsErr = & $Exe 2>&1 | Out-String
if ($LASTEXITCODE -ne 1) { Fail "missing --workdir exited with $LASTEXITCODE, expected 1" }
if ($noArgsErr -notmatch 'Fatal:') { Fail "missing --workdir produced unexpected stderr: $noArgsErr" }

$stamp = 'pvdcalc_mcp_session_{0}' -f $PID
$work  = Join-Path $env:TEMP $stamp
if (Test-Path -LiteralPath $work) { Remove-Item -LiteralPath $work -Recurse -Force }
$inboxDir = Join-Path $work 'inbox'
New-Item -ItemType Directory -Path $inboxDir -Force | Out-Null

$calCsv = Join-Path $inboxDir 'cal_w.csv'
$calText = @(
    'X Unit: mm'
    'Z Unit: A'
    'X(mm),Thickness(A)'
    '-20.0,180.0'
    '0.0,220.0'
    '20.0,180.0'
) -join "`r`n"
[System.IO.File]::WriteAllText($calCsv, $calText + "`r`n", [System.Text.UTF8Encoding]::new($false))

$inboxBefore = @(Get-ChildItem -LiteralPath $inboxDir -File |
    Sort-Object Name |
    ForEach-Object { '{0}={1}' -f $_.Name, (Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash })

Say 'PVDCalcMCP end-to-end session'
Say "  exe     : $Exe"
Say "  workdir : $work"
Say "  inbox   : $($inboxBefore -join '; ')"
Say ''

Start-Server $Exe $work

$init = Send-Rpc 'initialize' @{}
if ($init.result.serverInfo.name -ne 'pvdcalc') {
    Fail "serverInfo.name is '$($init.result.serverInfo.name)', expected 'pvdcalc'"
}
Send-Rpc 'notifications/initialized' $null -Notification | Out-Null

$list  = Send-Rpc 'tools/list' $null
$names = @($list.result.tools | ForEach-Object { $_.name })
if ($names.Count -ne $EXPECTED_TOOLS.Count) {
    Fail "tools/list returned $($names.Count) tools, expected $($EXPECTED_TOOLS.Count)"
}
$missing = @($EXPECTED_TOOLS | Where-Object { $_ -notin $names })
$extra   = @($names | Where-Object { $_ -notin $EXPECTED_TOOLS })
if ($missing.Count -or $extra.Count) {
    Fail "tools/list mismatch. missing: $($missing -join ',') extra: $($extra -join ',')"
}
Say "[1/13] tools/list          : $($names.Count) tools verified"

$desc = Invoke-Tool 'describe_server' @{}
if ($desc.server.name -ne 'pvdcalc') { Fail "describe_server server.name = '$($desc.server.name)'" }
if ($null -ne $desc.server.gpu) {
    $tRmse = [double]$desc.server.gpu_self_check_thickness_rmse
    $eDiff = [double]$desc.server.gpu_self_check_energy_rel_diff
    if ($tRmse -gt [double]$desc.limits.gpu_self_check_bound) {
        Fail "GPU self-check thickness RMSE $tRmse exceeded bound $($desc.limits.gpu_self_check_bound)"
    }
    if ($eDiff -gt [double]$desc.limits.gpu_self_check_energy_bound) {
        Fail "GPU self-check energy rel diff $eDiff exceeded bound $($desc.limits.gpu_self_check_energy_bound)"
    }
    Say "[2/13] describe_server     : GPU '$($desc.server.gpu)' ($($desc.server.gpu_shader)), rmse=$tRmse, ediff=$eDiff"
} else {
    Say "[2/13] describe_server     : CPU-only ($($desc.server.gpu_error))"
}

$mats = Invoke-Tool 'list_materials' @{ filter = @('Si', 'B4C'); include_gases = $false }
if ($mats.count -ne 2) { Fail "list_materials returned $($mats.count) entries, expected 2" }
Say "[3/13] list_materials      : $($mats.count) materials for [Si, B4C]"

$preset = Invoke-Tool 'load_project' @{ preset = 'default_ads' }
if (-not $preset.valid) { Fail 'preset default_ads reported valid=false' }

$save = Invoke-Tool 'save_project' ([ordered]@{ name = 'ads_smoke'; project = $preset.project; overwrite = $true })
if ($save.file -ne 'projects\ads_smoke.pvdx') { Fail "save_project returned file '$($save.file)'" }
if ($save.sha256.Length -ne 64) { Fail "save_project sha256 length = $($save.sha256.Length)" }

$loaded = Invoke-Tool 'load_project' @{ name = 'ads_smoke' }
if (-not $loaded.valid) { Fail 'saved project ads_smoke reported valid=false' }
Say "[4/13] load/save_project   : saved $($save.file) ($($save.size_bytes) B) and reloaded"

$reactO2 = Invoke-Tool 'calc_reactive_curve' ([ordered]@{
    project_path = 'projects\ads_smoke.pvdx'; gas = 'O2'; max_sccm = 15.0; steps = 20 })
if ($reactO2.rows -ne 42) { Fail "calc_reactive_curve O2 rows=$($reactO2.rows), expected 42" }
if (-not (Test-Path -LiteralPath (Join-Path $work $reactO2.file))) { Fail "missing $($reactO2.file)" }

$reactN2 = Invoke-Tool 'calc_reactive_curve' ([ordered]@{
    project_path = 'projects\ads_smoke.pvdx'; gas = 'N2'; max_sccm = 15.0; steps = 20 })
if ($reactN2.rows -ne 42) { Fail "calc_reactive_curve N2 rows=$($reactN2.rows), expected 42" }
Say "[5/13] calc_reactive_curve : O2 deltaV=$($reactO2.max_hysteresis_delta_V) V, N2 deltaV=$($reactN2.max_hysteresis_delta_V) V"

$gpuProj = ($preset.project | ConvertTo-Json -Depth 20 -Compress) | ConvertFrom-Json
$gpuProj.md_probes = @()
$gpuProj.chamber.blade_enabled = $false
$gpuProj.chamber.substrate_width_x_mm = 80.0
$gpuProj.chamber.substrate_width_y_mm = 80.0
$gpuProj.substrate.width_x_mm = 80.0
$gpuProj.substrate.width_y_mm = 80.0
$gpuProj.simulation.grid_nx = 16
$gpuProj.simulation.grid_ny = 16
$gpuProj.simulation.record_blade_packets = $false
$gpuProj.simulation.use_time_sliced_blade = $false

$fluxCpu = Invoke-Tool 'calc_flux' ([ordered]@{
    project = $gpuProj; particles = 500000; seed = 42; device = 'cpu' })
if ($fluxCpu.device_used -ne 'CPU') { Fail "calc_flux cpu returned device_used '$($fluxCpu.device_used)'" }
if ([double]$fluxCpu.mean_thickness_A -le 0.0) { Fail 'calc_flux cpu mean_thickness_A <= 0' }
if (-not (Test-Path -LiteralPath (Join-Path $work $fluxCpu.files.thickness_map_csv))) { Fail 'missing thickness_map_csv' }

$fluxAuto = Invoke-Tool 'calc_flux' ([ordered]@{
    project = $gpuProj; particles = 500000; seed = 42; device = 'auto' })
if ([double]$fluxAuto.mean_thickness_A -le 0.0) { Fail 'calc_flux auto mean_thickness_A <= 0' }
if (($null -ne $desc.server.gpu) -and (-not $fluxAuto.device_used.StartsWith('GPU:'))) {
    Fail "calc_flux auto with GPU available returned '$($fluxAuto.device_used)', expected 'GPU:...'"
}
$relDiff = [Math]::Abs([double]$fluxAuto.mean_thickness_A - [double]$fluxCpu.mean_thickness_A) /
    [Math]::Max(1e-12, [double]$fluxCpu.mean_thickness_A)
if ($relDiff -ge 0.05) {
    Fail "calc_flux auto ($($fluxAuto.mean_thickness_A)) vs cpu ($($fluxCpu.mean_thickness_A)) differed by $([Math]::Round($relDiff * 100, 2))%"
}
$siCpu = [double](($fluxCpu.species_fluxes | Where-Object { $_.name -eq 'Si' } | Select-Object -First 1).mean_flux_mm2_s)
$siAuto = [double](($fluxAuto.species_fluxes | Where-Object { $_.name -eq 'Si' } | Select-Object -First 1).mean_flux_mm2_s)
$siRelDiff = [Math]::Abs($siAuto - $siCpu) / [Math]::Max(1e-12, $siCpu)
if ($siRelDiff -ge 0.03) {
    Fail "calc_flux auto Si flux ($siAuto) vs cpu ($siCpu) differed by $([Math]::Round($siRelDiff * 100, 2))%"
}
Say "[6/13] calc_flux           : CPU mean=$($fluxCpu.mean_thickness_A) A, auto=$($fluxAuto.device_used) mean=$($fluxAuto.mean_thickness_A) A"

$lmp = Invoke-Tool 'export_lammps' ([ordered]@{
    project_path = 'projects\ads_smoke.pvdx'; probe_index = 0; impacts = 200; particles = 20000; seed = 42; device = 'cpu' })
if ($lmp.total_exported_rows -lt 200) { Fail "export_lammps total_exported_rows=$($lmp.total_exported_rows)" }
foreach ($f in @($lmp.files.arrival_summary_json, $lmp.files.impacts_schedule_dat, $lmp.files.deposit_script_in)) {
    if (-not (Test-Path -LiteralPath (Join-Path $work $f))) { Fail "missing export_lammps file: $f" }
}
Say "[7/13] export_lammps       : $($lmp.total_exported_rows) impact rows, $($lmp.ead3d_count) EAD3D files"

$fitProj = New-FastWFitProject 'inbox\cal_w.csv' 6 3 3000 777
$fitChi = @()
$fitVal = @()
foreach ($run in 1, 2) {
    $sub = Invoke-Tool 'fit_chamber' ([ordered]@{ project = $fitProj; seed = 777; device = 'cpu' })
    $w   = Invoke-Tool 'job_wait' ([ordered]@{ job_id = $sub.job_id; wait_s = 60 })
    if ($w.state -ne 'finished') { Fail "fit_chamber run $run ended '$($w.state)'" }
    $res = Invoke-Tool 'job_result' @{ job_id = $sub.job_id }
    $fitChi += [double]$res.best_chi2
    $fitVal += [double]$res.fitted_params[0].value
}
if (($fitChi[0] -ne $fitChi[1]) -or ($fitVal[0] -ne $fitVal[1])) {
    Fail "fit_chamber seed=777 not deterministic: chi2=$($fitChi -join ' vs '), val=$($fitVal -join ' vs ')"
}
Say "[8/13] fit_chamber         : 2x seeded chi2=$($fitChi[0]), r0=$($fitVal[0]) mm (identical)"

$bladeSub = Invoke-Tool 'optimize_process' ([ordered]@{
    project_path = 'projects\ads_smoke.pvdx'
    mode         = 'blade_ramp'
    particles    = 10000
    seed         = 123
    device       = 'cpu'
    blade_ramp   = [ordered]@{ min_thick_A = 1000; max_thick_A = 2500; x_min_mm = -6; x_max_mm = 6; segments = 12 }
})
$bladeSt = Invoke-Tool 'job_status' @{ job_id = $bladeSub.job_id }
if ($bladeSt.job_id -ne $bladeSub.job_id) { Fail 'job_status returned wrong job_id' }
$bladeWait = Invoke-Tool 'job_wait' ([ordered]@{ job_id = $bladeSub.job_id; wait_s = 60 })
if ($bladeWait.state -ne 'finished') { Fail "blade_ramp job ended '$($bladeWait.state)'" }
$bladeRes = Invoke-Tool 'job_result' @{ job_id = $bladeSub.job_id }
if ([double]$bladeRes.rel_rmse_pct -ge 5.0) { Fail "blade_ramp rel_rmse_pct=$($bladeRes.rel_rmse_pct) >= 5%" }
if (-not (Test-Path -LiteralPath (Join-Path $work $bladeRes.files.blade_trajectory_csv))) { Fail 'missing blade_trajectory_csv' }

$setProj = New-FastWFitProject 'inbox\cal_w.csv' 6 3 3000 202
$setProj.Remove('calibration_datasets')
$setProj.Remove('fit_bounds')
$setSub = Invoke-Tool 'optimize_process' ([ordered]@{
    project           = $setProj
    mode              = 'process_setpoints'
    process_setpoints = [ordered]@{ targets = [ordered]@{ target_rate_As = 5.0 } }
    population        = 6
    iterations        = 3
    particles         = 3000
    seed              = 202
    device            = 'cpu'
})
$setWait = Invoke-Tool 'job_wait' ([ordered]@{ job_id = $setSub.job_id; wait_s = 60 })
if ($setWait.state -ne 'finished') { Fail "process_setpoints job ended '$($setWait.state)'" }
$setRes = Invoke-Tool 'job_result' @{ job_id = $setSub.job_id }
if ([double]$setRes.achieved_rate_As -le 0.0) { Fail 'process_setpoints achieved_rate_As <= 0' }
Say "[9/13] optimize_process    : blade_ramp rel_rmse=$($bladeRes.rel_rmse_pct)%, setpoints rate=$($setRes.achieved_rate_As) A/s"

$bigProj = New-FastWFitProject 'inbox\cal_w.csv' 24 200 25000 999
$bigSub  = Invoke-Tool 'fit_chamber' ([ordered]@{ project = $bigProj; seed = 999; device = 'cpu' })
$wait1s  = Invoke-Tool 'job_wait' ([ordered]@{ job_id = $bigSub.job_id; wait_s = 1 })
if ($wait1s.state -notin @('running', 'queued')) {
    Fail "1 s job_wait on long job returned '$($wait1s.state)', expected running/queued"
}
if ([double]$wait1s.waited_s -lt 0.85) { Fail "job_wait wait_s=1 returned early after $($wait1s.waited_s) s" }

$cancelAck = Invoke-Tool 'cancel_job' @{ job_id = $bigSub.job_id }
$cancelWait = Wait-JobDone $bigSub.job_id 30
if ($cancelWait.state -ne 'cancelled') { Fail "cancelled job settled '$($cancelWait.state)', expected 'cancelled'" }
$cancelResErr = Invoke-Tool 'job_result' @{ job_id = $bigSub.job_id } -ExpectError
if ($cancelResErr.code -ne 'job_cancelled') { Fail "cancelled job_result returned '$($cancelResErr.code)'" }
Say "[10/13] job_wait/cancel    : 1 s ceiling=$($wait1s.waited_s) s ($($wait1s.state)), cancel->$($cancelWait.state)"

$unkWait = Invoke-Tool 'job_wait' ([ordered]@{ job_id = 'fit-19700101-000000-dead'; wait_s = 30 })
if ($unkWait.state -ne 'unknown') { Fail "unknown job_wait returned '$($unkWait.state)'" }
if ([double]$unkWait.waited_s -gt 1.0) { Fail "unknown job_wait waited $($unkWait.waited_s) s" }
Say "[11/13] job_wait unknown   : state=$($unkWait.state) in $($unkWait.waited_s) s"

$badRead = Invoke-Tool 'load_project' @{ path = '..\..\outside.pvdx' } -ExpectError
if ($badRead.code -ne 'path_outside_workdir') {
    Fail "load_project traversal returned '$($badRead.code)', expected 'path_outside_workdir'"
}
$badWrite = Invoke-Tool 'save_project' ([ordered]@{ project = $preset.project; path = 'inbox\blocked.pvdx' }) -ExpectError
if ($badWrite.code -ne 'inbox_readonly') {
    Fail "save_project inbox write returned '$($badWrite.code)', expected 'inbox_readonly'"
}
Say "[12/13] sandbox checks     : traversal->$($badRead.code), inbox->$($badWrite.code)"

$maskSub = Invoke-Tool 'design_mask' ([ordered]@{
    project   = $gpuProj
    mount     = 'shutter'
    shape     = 'slit'
    particles = 15000
    verify    = $false
    device    = 'auto'
})
$maskWait = Invoke-Tool 'job_wait' ([ordered]@{ job_id = $maskSub.job_id; wait_s = 120 })
if ($maskWait.state -ne 'finished') { Fail "design_mask job ended '$($maskWait.state)'" }
$maskRes = Invoke-Tool 'job_result' @{ job_id = $maskSub.job_id }
if ([int]$maskRes.mask_count -ne 1) { Fail "design_mask returned mask_count=$($maskRes.mask_count)" }
$maskExp = Invoke-Tool 'export_mask' ([ordered]@{
    project_path = $maskRes.files.project_with_mask
    mask_index   = 0
})
foreach ($f in @($maskExp.files.dxf, $maskExp.files.svg, $maskExp.files.csv)) {
    if (-not (Test-Path -LiteralPath (Join-Path $work $f))) { Fail "missing export_mask file: $f" }
}
Say "[13/14] design/export_mask : $($maskRes.mask_count) mask(s), device=$($maskRes.device_used), dxf/svg/csv exported"

Stop-Server
Say '[14/14] clean shutdown     : stdin closed, exit code 0'

Say ''
Say '--- post-session checks ---'

$inboxAfter = @(Get-ChildItem -LiteralPath $inboxDir -File |
    Sort-Object Name |
    ForEach-Object { '{0}={1}' -f $_.Name, (Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash })
if (($inboxBefore -join '|') -ne ($inboxAfter -join '|')) {
    Fail "inbox changed during session!`n  before: $($inboxBefore -join '; ')`n  after : $($inboxAfter -join '; ')"
}
Say "inbox SHA-256 unchanged ($($inboxAfter.Count) file(s)):"
$inboxAfter | ForEach-Object { Say "  $_" }

$journalPath = Join-Path $work 'log\calls.jsonl'
if (-not (Test-Path -LiteralPath $journalPath)) { Fail "missing journal at $journalPath" }
$lines     = @(Get-Content -LiteralPath $journalPath | Where-Object { $_.Trim() -ne '' })
$entries   = @($lines | ForEach-Object { $_ | ConvertFrom-Json })
$toolLines = @($entries | Where-Object { $null -ne $_.PSObject.Properties['tool'] })
$evtLines  = @($entries | Where-Object { $null -ne $_.PSObject.Properties['event'] })
if ($toolLines.Count -ne $script:CallCount) {
    Fail "journal has $($toolLines.Count) tool lines, expected $($script:CallCount)"
}
Say "journal: $($toolLines.Count) tool lines == $($script:CallCount) sent calls (+ $($evtLines.Count) job events)"

$distinct  = @($toolLines | ForEach-Object { $_.tool } | Sort-Object -Unique)
$notCalled = @($EXPECTED_TOOLS | Where-Object { $_ -notin $distinct })
if ($notCalled.Count) { Fail "tools missing from journal: $($notCalled -join ', ')" }
Say "journal: all $($distinct.Count) distinct tools recorded"

if (-not $KeepWorkdir) {
    Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue
} else {
    Say "workdir kept: $work"
}

Say ''
Say 'PASS - every check succeeded.'
exit 0
