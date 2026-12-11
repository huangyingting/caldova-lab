# Run ONE requested stage inside the existing -21 lab VM. Never launches or ends a lab.
[CmdletBinding()]
param(
    [ValidateSet('Configure','Preflight','PrepareTools','SignIn','Offline','DeployTemplate','BuildImages',
        'Initialize','PinSource','Specialists','Deploy','Status','GuardrailChecks','CoreCheck','FixtureChecks',
        'FixtureEvaluation','FaultChecks','Route','ExportConnector','Inventory','Checkpoint','Restore',
        'DryRunEvents','PrimeEvents','ReplayEvents')][string]$Step = 'Preflight',
    [ValidateSet('orchestrator','guardrail','fixture','procurement')][string]$Service = 'orchestrator',
    [string]$PilotConfig = 'config/pilot.local.json', [string]$PythonExe,
    [string]$Version, [string]$Image, [string]$InputFile, [string]$PlanFile,
    [ValidateSet('foundation','foundry','procurement')][string]$Template = 'foundation',
    [string]$ParametersFile, [string]$ApiUrl,
    [ValidateSet('timeout','missing-verdict','wrong-version')][string]$FaultMode = 'timeout',
    [ValidateSet('starter','repaired')][string]$FixtureState = 'starter',
    [ValidateSet('D0','D1','D2','D3','D4')][string]$Stage = 'D3'
)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'Pilot.Common.ps1')
$root = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$runId = [DateTime]::UtcNow.ToString('yyyyMMddTHHmmssfffZ') + '-' + $Step + '-' + [Guid]::NewGuid().ToString('N').Substring(0,8)
$runDir = Resolve-LabFile $root ('state/pilot/runs/' + $runId)
[IO.Directory]::CreateDirectory($runDir) | Out-Null
$log = Join-Path $runDir 'commands.redacted.log'
$configPath = Resolve-LabFile $root $PilotConfig
$summary = [ordered]@{ step=$Step; service=$Service; started_utc=[DateTime]::UtcNow.ToString('o');
    status='RUNNING'; scope='Single operator-run stage; does not certify end-to-end readiness';
    lab_instance_id=''; revision=''; detail=''; artifacts=$runDir }

function Read-Json([string]$Path) { return (Get-Content -LiteralPath $Path -Raw | ConvertFrom-Json) }
function Need([string]$Value, [string]$Prompt) {
    if ([string]::IsNullOrWhiteSpace($Value)) { $Value = Read-Host $Prompt }
    if ([string]::IsNullOrWhiteSpace($Value)) { throw 'A required value was not supplied.' }
    return $Value
}
function Run-Python([string[]]$Words) { Invoke-LabNative -File $script:python -Arguments $Words -LogFile $log }
function Runtime([string]$Operation, [string]$Config, [string]$Output, [string[]]$More = @()) {
    Run-Python (@('scripts/runtime_admin.py',$Operation,'--config',$Config,'--output',$Output) + $More)
}
function Service-Config {
    $path = Resolve-LabFile $root $pilot.services.$Service.config
    if (-not (Test-Path -LiteralPath $path)) { throw "Missing $path. Complete configuration with the assistant first." }
    return $path
}
function Service-Name {
    $name = Need $pilot.services.$Service.name "Actual isolated Foundry name for $Service"
    if ($name -notmatch '^[a-z0-9][a-z0-9-]{2,80}$') { throw 'Use the actual isolated agent name (letters, digits and hyphens).' }
    $pilot.services.$Service.name = $name
    Write-LabJson $configPath $pilot
    return $name
}
function Service-Version {
    if ($Version) { return $Version }
    $saved = Resolve-LabFile $root ("state/pilot/$Service-deployment.json")
    if (Test-Path -LiteralPath $saved) { return [string](Read-Json $saved).version }
    return (Need '' "Concrete version for $Service (never latest)")
}
function Service-Image {
    if ($Image) { return $Image }
    $saved = Resolve-LabFile $root ("state/images-$($summary.revision).json")
    if (Test-Path -LiteralPath $saved) {
        $images = Read-Json $saved
        if ($Service -eq 'fixture') { return $images.fixture }
        return $images.core
    }
    return (Need '' 'Actual immutable image registry.azurecr.io/path@sha256:digest')
}
function Invoke-And-Export([string]$Config, [string]$Name, [string]$SelectedVersion, [string]$Request, [string]$Label) {
    $invocation = Join-Path $runDir ($Label + '-invocation.json')
    $record = Join-Path $runDir ($Label + '-record.json')
    Runtime 'invoke' $Config $invocation @('--name',$Name,'--version',$SelectedVersion,'--input',$Request)
    Runtime 'export' $Config $record @('--input',$invocation)
    return $record
}

Push-Location $root
try {
    $summary.revision = Invoke-LabNative -File 'git' -Arguments @('rev-parse','HEAD') -LogFile $log -Capture
    if ($Step -eq 'Configure') {
        if (Test-Path -LiteralPath $configPath) { throw 'Pilot configuration already exists. Edit/reuse it instead of overwriting current lab state.' }
        $pilot = Read-Json (Join-Path $root 'config/pilot.example.json')
        $pilot.lab_instance_id = Need '' 'Current -21 lab instance ID from Resources'
        $pilot.tenant_id = Need '' 'Actual Azure tenant GUID'
        $pilot.subscription_id = Need '' 'Actual Azure subscription GUID'
        $pilot.resource_group = Need '' 'Assigned resource group'
        foreach ($key in @('tenant_id','subscription_id')) {
            if ($pilot.$key -notmatch '^[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}$') { throw "Invalid $key" }
        }
        Write-LabJson $configPath $pilot
        foreach ($role in @('orchestrator','guardrail','fixture','procurement')) {
            $destination = Resolve-LabFile $root $pilot.services.$role.config
            if (-not (Test-Path -LiteralPath $destination)) {
                $settings = Read-Json (Join-Path $root "config/$role.example.json")
                $settings.tenant_id = $pilot.tenant_id
                $settings.revision = $summary.revision
                Write-LabJson $destination $settings
            }
        }
        $summary.detail = 'Created ignored local configuration. The assistant and operator must fill actual endpoints, IDs and connections before deployment.'
    } else {
        if ($Step -notin @('PrepareTools','Offline','DryRunEvents','Preflight') -and -not (Test-Path -LiteralPath $configPath)) {
            throw 'Run Configure first for this lab instance.'
        }
        if (Test-Path -LiteralPath $configPath) {
            $pilot = Read-Json $configPath
            $summary.lab_instance_id = $pilot.lab_instance_id
        }
        $venvPython = Join-Path $root '.venv-pilot/Scripts/python.exe'
        if ($PythonExe -and $Step -ne 'PrepareTools') {
            $venvPython = (Get-Command -Name $PythonExe -CommandType Application -ErrorAction Stop | Select-Object -First 1).Source
        }
        if ($Step -eq 'PrepareTools') {
            if (-not $PythonExe) {
                if (Get-Command py -ErrorAction SilentlyContinue) {
                    $PythonExe = Invoke-LabNative -File 'py' -Arguments @('-3.12','-c','import sys; print(sys.executable)') -LogFile $log -Capture
                } else { $PythonExe = (Get-Command python -CommandType Application -ErrorAction Stop | Select-Object -First 1).Source }
            }
            $minor = Invoke-LabNative -File $PythonExe -Arguments @('-c',"import sys; print(str(sys.version_info.major)+'.'+str(sys.version_info.minor))") -LogFile $log -Capture
            if ($minor.Trim() -ne '3.12') { throw 'Install Python 3.12 or supply -PythonExe with its actual executable. Do not upgrade the pinned runtime implicitly.' }
            Invoke-LabNative -File $PythonExe -Arguments @('-m','venv',(Join-Path $root '.venv-pilot')) -LogFile $log
            $script:python = $venvPython
            Run-Python @('-m','pip','install','-r','requirements.lock.txt')
            Run-Python @('-m','pip','install','-r','Allfiles/L300-TW-Data/event-simulator/requirements.txt')
            Run-Python @('-m','pip','check')
            $freeze = Invoke-LabNative -File $script:python -Arguments @('-m','pip','freeze') -LogFile $log -Capture
            [IO.File]::WriteAllText((Join-Path $runDir 'installed-packages.txt'),$freeze)
        } elseif ($Step -eq 'Preflight') {
            $missing = @()
            foreach ($tool in @('git','az')) { if (-not (Get-Command $tool -ErrorAction SilentlyContinue)) { $missing += $tool } }
            if (-not (Test-Path -LiteralPath $venvPython)) { $missing += 'pilot Python environment (run PrepareTools)' }
            if (-not (Test-Path -LiteralPath $configPath)) { $missing += 'local pilot configuration (run Configure)' }
            if ($missing.Count) { throw ('Missing: ' + ($missing -join ', ')) }
            $summary.detail = 'Local tools/configuration exist. Authentication, service access, ODBC Driver 18, quota and live integrations are not inferred.'
        } else {
            if (-not (Test-Path -LiteralPath $venvPython)) { throw 'Run PrepareTools first.' }
            $script:python = $venvPython
            if ($Step -eq 'SignIn') {
                # Interactive authentication output is deliberately not captured in logs.
                & az login --tenant $pilot.tenant_id --output none
                if ($LASTEXITCODE -ne 0) { throw 'Azure sign-in failed.' }
                Invoke-LabNative -File 'az' -Arguments @('account','set','--subscription',$pilot.subscription_id) -LogFile $log
            }
            if ($Step -notin @('Offline','DryRunEvents','PrimeEvents','ReplayEvents')) {
                $account = Invoke-LabNative -File 'az' -Arguments @('account','show','--output','json','--only-show-errors') -LogFile $log -Capture
                Assert-LabContext $pilot ($account | ConvertFrom-Json)
            }
            switch ($Step) {
                'SignIn' { $summary.detail = 'Actual CLI tenant/subscription matches this pilot; service connections still require separate checks.' }
                'Offline' { Run-Python @('scripts/validate_repository.py','--fixture-state',$FixtureState) }
                { $_ -in @('DryRunEvents','PrimeEvents','ReplayEvents') } {
                    $mode = @{DryRunEvents='dry-run';PrimeEvents='prime';ReplayEvents='replay'}[$Step]
                    $oldConnection = [Environment]::GetEnvironmentVariable('EVENTSTREAM_CONNECTION_STRING','Process')
                    $oldEntity = [Environment]::GetEnvironmentVariable('EVENTSTREAM_ENTITY_NAME','Process')
                    try {
                        if ($Step -ne 'DryRunEvents') {
                            $secure = Read-Host 'Paste the Eventstream connection string (hidden; never saved)' -AsSecureString
                            $env:EVENTSTREAM_CONNECTION_STRING = [Net.NetworkCredential]::new('', $secure).Password
                            $env:EVENTSTREAM_ENTITY_NAME = Need '' 'Actual Eventstream entity name'
                        }
                        Run-Python @('scripts/pilot_checks.py','events','--mode',$mode,'--output',$runDir)
                        $summary.detail = 'Exact cohort and KQL saved. Verify ingestion in Fabric; publishing alone is not an ingestion pass.'
                    } finally {
                        [Environment]::SetEnvironmentVariable('EVENTSTREAM_CONNECTION_STRING',$oldConnection,'Process')
                        [Environment]::SetEnvironmentVariable('EVENTSTREAM_ENTITY_NAME',$oldEntity,'Process')
                    }
                }
                'DeployTemplate' {
                    $parameters = Resolve-LabFile $root (Need $ParametersFile 'Actual ARM parameter file under config')
                    Invoke-LabNative -File 'az' -Arguments @('deployment','group','create','--resource-group',$pilot.resource_group,
                        '--template-file',"deploy/$Template.bicep",'--parameters',('@'+$parameters),'--only-show-errors','--output','json') -LogFile $log
                }
                'BuildImages' {
                    $registry = Need $pilot.registry_name 'Actual ACR name'
                    $pilot.registry_name = $registry; Write-LabJson $configPath $pilot
                    $shell = (Get-Process -Id $PID).Path
                    Invoke-LabNative -File $shell -Arguments @('-NoProfile','-File','scripts/Build-Runtime.ps1','-Registry',$registry,'-Revision',$summary.revision) -LogFile $log
                }
                default {
                    $serviceConfig = Service-Config
                    $settings = Read-Json $serviceConfig
                    if ($settings.tenant_id -ne $pilot.tenant_id) { throw 'Service configuration belongs to a different tenant.' }
                    if ($Step -eq 'PinSource') {
                        $pinned = Join-Path $runDir 'pinned-config.local.json'
                        Runtime 'source-pin' $serviceConfig $pinned
                        Copy-Item -LiteralPath $pinned -Destination $serviceConfig
                        $summary.detail = 'Saved actual source pin. Copy this same value to both core service configurations before deployment.'
                    } elseif ($Step -eq 'Specialists') {
                        $plan = Resolve-LabFile $root (Need $PlanFile 'Completed core/fixture specialist plan under config')
                        $refs = Join-Path $runDir 'specialists.json'
                        Runtime 'specialists' $serviceConfig $refs @('--plan',$plan)
                        $actual = Read-Json $refs
                        foreach ($role in @('capacity','cmo','coo')) { $settings.agents.$role = $actual.$role }
                        Write-LabJson $serviceConfig $settings
                    } elseif ($Step -eq 'ExportConnector') {
                        Run-Python @('scripts/export_connector.py','--config',$serviceConfig,'--url',(Need $ApiUrl 'Actual HTTPS action API origin'),
                            '--output',(Join-Path $runDir 'procurement.swagger.json'))
                    } elseif ($Step -eq 'FixtureEvaluation') {
                        if ($Service -ne 'fixture' -or $FixtureState -ne 'repaired') { throw 'FixtureEvaluation requires -Service fixture -FixtureState repaired.' }
                        $registry = Resolve-LabFile $root (Need $InputFile 'Actual normalized registry export path')
                        $results = Resolve-LabFile $root 'state/pilot/fixture-results.jsonl'
                        Run-Python @('Labfiles/04-caldova-agents/Python/qualification-tool/evaluate.py','--results',$results,'--registry',$registry,
                            '--output',(Join-Path $runDir 'scorecard.json'))
                    } elseif ($Step -eq 'Inventory') {
                        Runtime 'inventory' $serviceConfig (Join-Path $runDir 'foundry-inventory.json') @('--input',(Resolve-LabFile $root (Need $InputFile 'Actual Foundry-to-registry mapping file')))
                    } else {
                        $name = Service-Name
                        if ($Step -eq 'Initialize') {
                            $identityFile = Join-Path $runDir 'identity.json'
                            Runtime 'initialize' $serviceConfig $identityFile @('--name',$name,'--image',(Service-Image))
                            $identity = (Read-Json $identityFile).instance_identity
                            $settings.runtime_identity_oid = $identity.principal_id
                            $settings.managed_identity_client_id = $identity.client_id
                            Write-LabJson $serviceConfig $settings
                        } elseif ($Step -eq 'Deploy') {
                            $output = Join-Path $runDir 'deployment.json'
                            Runtime 'deploy' $serviceConfig $output @('--name',$name,'--image',(Service-Image))
                            Copy-Item -LiteralPath $output -Destination (Resolve-LabFile $root "state/pilot/$Service-deployment.json")
                            $summary.detail = 'Candidate created; run Status until active. Existing endpoint selector was not promoted.'
                        } elseif ($Step -eq 'Restore') {
                            Runtime 'restore' $serviceConfig (Join-Path $runDir 'restore.json') @('--input',(Resolve-LabFile $root (Need $InputFile 'Actual saved checkpoint file')))
                            $summary.detail = 'Selector restored. New-session positive and negative checks are still required.'
                        } elseif ($Step -eq 'Checkpoint') {
                            $deployment = Resolve-LabFile $root (Need $InputFile 'Actual deployment record path')
                            Runtime 'checkpoint' $serviceConfig (Join-Path $runDir "$Stage.json") @('--stage',$Stage,'--input',$deployment)
                        } else {
                            $selectedVersion = Service-Version
                            switch ($Step) {
                                'Status' { Runtime 'status' $serviceConfig (Join-Path $runDir 'status.json') @('--name',$name,'--version',$selectedVersion) }
                                'Route' {
                                    $more = @('--name',$name,'--version',$selectedVersion)
                                    if ($Service -eq 'orchestrator') { $more += '--activity' }
                                    Runtime 'route' $serviceConfig (Join-Path $runDir 'route.json') $more
                                }
                                'CoreCheck' {
                                    if ($Service -ne 'orchestrator') { throw 'CoreCheck requires the orchestrator service.' }
                                    $record = Invoke-And-Export $serviceConfig $name $selectedVersion 'config/requests/core.json' 'core'
                                    Run-Python @('scripts/pilot_checks.py','core-result','--config',$serviceConfig,'--input',$record)
                                }
                                'GuardrailChecks' {
                                    if ($Service -ne 'guardrail') { throw 'Use -Service guardrail for these tests.' }
                                    Run-Python @('scripts/pilot_checks.py','guardrail-inputs','--config',$serviceConfig,'--output',$runDir)
                                    foreach ($case in @('valid','changed-gap','unknown-supplier','wrong-source')) {
                                        $invocation = Join-Path $runDir "$case-invocation.json"
                                        Runtime 'invoke' $serviceConfig $invocation @('--name',$name,'--version',$selectedVersion,'--input',(Join-Path $runDir "$case.json"))
                                        Run-Python @('scripts/pilot_checks.py','guardrail-result','--config',$serviceConfig,'--input',$invocation,'--case',$case)
                                        if ($case -ne 'wrong-source') { Runtime 'export' $serviceConfig (Join-Path $runDir "$case-record.json") @('--input',$invocation) }
                                    }
                                }
                                'FixtureChecks' {
                                    if ($Service -ne 'fixture') { throw 'Use -Service fixture.' }
                                    $records = @()
                                    foreach ($case in @('external-support','internal-sufficient','conflicting-evidence')) {
                                        $record = Invoke-And-Export $serviceConfig $name $selectedVersion "config/requests/$case.json" $case
                                        Run-Python @('scripts/pilot_checks.py','fixture-result','--config',$serviceConfig,'--input',$record,'--fixture-state',$FixtureState)
                                        $records += $record
                                    }
                                    $results = Join-Path $runDir 'agent-results.jsonl'
                                    Run-Python (@('scripts/verify_live.py','--config',$serviceConfig,'--records')+$records+@('--output',$results))
                                    Copy-Item -LiteralPath $results -Destination (Resolve-LabFile $root 'state/pilot/fixture-results.jsonl')
                                }
                                'FaultChecks' {
                                    if ($Service -ne 'orchestrator' -or $settings.fault_mode -ne 'none' -or $settings.allow_test_faults) {
                                        throw 'FaultChecks requires the normal orchestrator configuration with faults disabled.'
                                    }
                                    if ($InputFile) {
                                        $faultState = Read-Json (Resolve-LabFile $root $InputFile)
                                        if ($faultState.name -ne $name) { throw 'Saved fault candidate belongs to a different agent.' }
                                        $faultConfig = Resolve-LabFile $root $faultState.config
                                        $faultVersion = [string]$faultState.version
                                        $FaultMode = $faultState.mode
                                    } else {
                                        # Verify a normal candidate first. Only a new, unpromoted
                                        # version receives the fault configuration; no route call.
                                        $baseline = Invoke-And-Export $serviceConfig $name $selectedVersion 'config/requests/core.json' 'baseline'
                                        Run-Python @('scripts/pilot_checks.py','core-result','--config',$serviceConfig,'--input',$baseline)
                                        $fault = $settings | ConvertTo-Json -Depth 50 | ConvertFrom-Json
                                        $fault.fault_mode = $FaultMode; $fault.allow_test_faults = $true
                                        $faultConfig = Join-Path $runDir 'fault.local.json'
                                        Write-LabJson $faultConfig $fault
                                        $faultDeployment = Join-Path $runDir 'fault-deployment.json'
                                        Runtime 'deploy' $faultConfig $faultDeployment @('--name',$name,'--image',(Service-Image))
                                        $actualFault = Read-Json $faultDeployment
                                        $faultVersion = [string]$actualFault.version
                                        $faultState = @{name=$name;version=$faultVersion;mode=$FaultMode;config=$faultConfig;base_version=$selectedVersion}
                                        Write-LabJson (Join-Path $runDir 'fault-state.json') $faultState
                                        Write-Host "Fault candidate $faultVersion created. If it is still creating, rerun FaultChecks with -InputFile pointing to this run's fault-state.json; do not create another version."
                                    }
                                    $savedFault = Read-Json $faultConfig
                                    if ($savedFault.tenant_id -ne $pilot.tenant_id -or $savedFault.expected_source_version -ne $settings.expected_source_version -or
                                        $savedFault.fault_mode -ne $FaultMode -or -not $savedFault.allow_test_faults) {
                                        throw 'Saved fault configuration does not match this pilot/source/mode.'
                                    }
                                    Runtime 'status' $faultConfig (Join-Path $runDir 'fault-status.json') @('--name',$name,'--version',$faultVersion)
                                    $record = Invoke-And-Export $faultConfig $name $faultVersion 'config/requests/core.json' 'fault'
                                    Run-Python @('scripts/pilot_checks.py','fault-result','--config',$faultConfig,'--input',$record,'--mode',$FaultMode)
                                    $summary.detail = 'Expected rejection verified on an unpromoted candidate. The endpoint selector was not changed.'
                                }
                            }
                        }
                    }
                }
            }
        }
    }
    $summary.status = 'PASS'
} catch {
    $summary.status = 'FAIL'
    $summary.detail = Protect-LabText $_.Exception.Message
    Write-Host ("STOP: " + $summary.detail) -ForegroundColor Red
} finally {
    $summary['finished_utc'] = [DateTime]::UtcNow.ToString('o')
    Write-LabJson (Join-Path $runDir 'summary.json') $summary
    Write-Host ("Stage: " + $summary.status + '. Summary: ' + (Join-Path $runDir 'summary.json'))
    Pop-Location
}
if ($summary.status -eq 'FAIL') { exit 1 }
