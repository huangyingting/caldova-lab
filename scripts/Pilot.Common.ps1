Set-StrictMode -Version Latest

function Protect-LabText([string]$Text) {
    $safe = $Text -replace '(?i)(https?://)[^/@\s]+@', '$1<redacted>@'
    $safe = $safe -replace '(?i)(SharedAccessKey|AccountKey|access_token|refresh_token|client_secret|password|sig)(\s*[=:]\s*)[^;\s,"'']+', '$1$2<redacted>'
    $safe = $safe -replace '(?i)Bearer\s+[^\s,"'']+', 'Bearer <redacted>'
    $safe = $safe -replace '\beyJ[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\b', '<redacted-jwt>'
    if ($env:EVENTSTREAM_CONNECTION_STRING) { $safe = $safe.Replace($env:EVENTSTREAM_CONNECTION_STRING, '<redacted-connection>') }
    return $safe
}

function Resolve-LabFile([string]$Root, [string]$Path) {
    if ([string]::IsNullOrWhiteSpace($Path)) { throw 'A file path is required.' }
    $base = [IO.Path]::GetFullPath($Root).TrimEnd([IO.Path]::DirectorySeparatorChar)
    $full = if ([IO.Path]::IsPathRooted($Path)) { [IO.Path]::GetFullPath($Path) } else { [IO.Path]::GetFullPath((Join-Path $base $Path)) }
    if (-not $full.StartsWith($base + [IO.Path]::DirectorySeparatorChar, [StringComparison]::OrdinalIgnoreCase)) {
        throw 'Lab file paths must stay inside this repository.'
    }
    return $full
}

function Write-LabJson([string]$Path, $Value) {
    [IO.Directory]::CreateDirectory((Split-Path -Parent $Path)) | Out-Null
    [IO.File]::WriteAllText($Path, ($Value | ConvertTo-Json -Depth 50), [Text.UTF8Encoding]::new($false))
}

function Invoke-LabNative {
    param([Parameter(Mandatory)][string]$File, [string[]]$Arguments = @(),
          [Parameter(Mandatory)][string]$LogFile, [switch]$Capture)
    if ([IO.Path]::GetFileName($File) -match '^(az|az.cmd)$') {
        foreach ($word in $Arguments) {
            if ($word -match '[&|<>^%!\r\n]') { throw 'Azure CLI arguments must not contain shell control characters.' }
        }
    }
    $safeCommand = Protect-LabText ($File + ' ' + ($Arguments -join ' '))
    $nativeFile = (Get-Command -Name $File -CommandType Application -ErrorAction Stop | Select-Object -First 1).Source
    Add-Content -LiteralPath $LogFile -Value ("COMMAND: " + $safeCommand) -Encoding utf8
    $lines = [Collections.Generic.List[string]]::new()
    $previousPreference = $ErrorActionPreference
    try {
        # Windows PowerShell represents native stderr as ErrorRecord objects. Inspect
        # the actual process exit code after draining both streams.
        $ErrorActionPreference = 'Continue'
        & $nativeFile @Arguments 2>&1 | ForEach-Object {
            $safe = Protect-LabText ([string]$_)
            $lines.Add($safe)
            Add-Content -LiteralPath $LogFile -Value $safe -Encoding utf8 -ErrorAction Stop
            if (-not $Capture) { Write-Host $safe }
        }
        $code = $LASTEXITCODE
    } finally { $ErrorActionPreference = $previousPreference }
    if ($code -ne 0) { throw "Command failed with exit code $code. See the redacted command log; do not repeat a deployment or POST blindly." }
    if ($Capture) { return ($lines -join [Environment]::NewLine) }
}

function Assert-LabContext($Expected, $Actual) {
    foreach ($field in @('tenant_id','subscription_id','resource_group','lab_instance_id')) {
        if ([string]::IsNullOrWhiteSpace([string]$Expected.$field)) { throw "Fill $field in the pilot configuration first." }
    }
    if ($Actual.tenantId -ne $Expected.tenant_id -or $Actual.id -ne $Expected.subscription_id) {
        throw 'Azure CLI tenant/subscription does not match this pilot. Run SignIn; do not reuse another lab context.'
    }
    if ($Actual.state -ne 'Enabled') { throw 'The selected subscription is not enabled.' }
}
