
#requires -Version 5.1

# ==================================================
# SERVICE STATUS FUNCTIONS
# ==================================================

function Get-ServiceStatus {
    param(
        [string]$Name
    )
    $service = Get-Service -Name $Name -ErrorAction Stop
    return $service.Status.ToString()
}


function Get-ServiceStartupStatus {
    param(
        [string]$Name
    )
    $service = Get-Service -Name $Name -ErrorAction Stop
    return $service.StartType.ToString()
}


function Assert-ServiceStatus {
    param(
        [string]$Name,
        [string]$Status
    )
    $service = Get-Service -Name $Name -ErrorAction Stop
    if ($service.Status -ne $Status) {
        throw "Service $Name is not $Status."
    }
}


# ==================================================
# SERVICE CONTROL FUNCTIONS
# ==================================================

function Stop-SystemService {
    param(
        [string]$Name,
        [int]$Timeout = 30
    )
    $service = Get-Service -Name $Name -ErrorAction Stop
    if ($service.Status -ne 'Stopped') {
        Stop-Service -InputObject $service -ErrorAction Stop
        $service.WaitForStatus(
            [ServiceProcess.ServiceControllerStatus]::Stopped,
            [TimeSpan]::FromSeconds($Timeout)
        )
    }
    $service.Refresh()
    if ($service.Status -ne 'Stopped') {
        throw "Service $Name is not Stopped."
    }
}


function Start-SystemService {
    param(
        [string]$Name,
        [int]$Timeout = 30
    )
    $service = Get-Service -Name $Name -ErrorAction Stop
    if ($service.Status -ne 'Running') {
        if ($service.StartType -eq 'Disabled') {
            throw "Service startup is disabled: $Name"
        }
        Start-Service -InputObject $service -ErrorAction Stop
        $service.WaitForStatus(
            [ServiceProcess.ServiceControllerStatus]::Running,
            [TimeSpan]::FromSeconds($Timeout)
        )
    }
    $service.Refresh()
    if ($service.Status -ne 'Running') {
        throw "Service $Name is not Running."
    }
}


function Restart-SystemService {
    param(
        [string]$Name,
        [int]$Timeout = 30
    )
    $service = Get-Service -Name $Name -ErrorAction Stop
    if ($service.Status -ne 'Running') {
        throw "Service $Name is not Running."
    }
    if ($service.StartType -eq 'Disabled') {
        throw "Cannot restart a disabled service: $Name"
    }
    try {
        Stop-Service -InputObject $service -ErrorAction Stop
        $service.WaitForStatus(
            [ServiceProcess.ServiceControllerStatus]::Stopped,
            [TimeSpan]::FromSeconds($Timeout)
        )
    }
    finally {
        $service.Refresh()
        if ($service.Status -ne 'Running') {
            Start-Service -InputObject $service -ErrorAction Stop
            $service.WaitForStatus(
                [ServiceProcess.ServiceControllerStatus]::Running,
                [TimeSpan]::FromSeconds($Timeout)
            )
        }
    }
    $service.Refresh()
    if ($service.Status -ne 'Running') {
        throw "Service $Name is not Running."
    }
}


# ==================================================
# SERVICE CONFIGURATION FUNCTIONS
# ==================================================

function Get-ServiceConfiguration {
    param(
        [string]$Name,
        [string]$RegistryPath,
        [string]$ComputerName,
        [bool]$RequireStable = $true
    )
    $service = Get-Service -Name $Name -ErrorAction Stop
    $registry = Get-ItemProperty -LiteralPath $RegistryPath -ErrorAction Stop
    $status = $service.Status.ToString()
    if ($RequireStable -and $status -notin @('Running', 'Stopped')) {
        throw "Service is not in a stable state: $Name"
    }
    if ($registry.Start -notin @(2, 3, 4)) {
        throw "Unsupported service startup type: $Name"
    }
    return [PSCustomObject]@{
        Computer    = $ComputerName
        ServiceName = $Name
        Start       = [int]$registry.Start
        Delayed     = [int]$registry.DelayedAutoStart
        Running     = ($status -eq 'Running')
        Status      = $status
    }
}


function Get-ServiceStartupMode {
    param(
        [int]$Start,
        [int]$Delayed
    )
    switch ($Start) {
        2 {
            if ($Delayed -eq 1) {
                return 'delayed-auto'
            }
            return 'auto'
        }
        3 {
            return 'demand'
        }
        4 {
            return 'disabled'
        }
        default {
            throw "Unsupported service startup mode: $Start"
        }
    }
}


function Set-ServiceStartupMode {
    param(
        [string]$Name,
        [string]$ServiceControlPath,
        [ValidateSet('auto', 'delayed-auto', 'demand', 'disabled')]
        [string]$Mode
    )
    $output = & $ServiceControlPath config $Name 'start=' $Mode
    if ($LASTEXITCODE -ne 0) {
        throw ('Unable to configure service {0}: {1}' -f $Name, ($output -join ' '))
    }
}


# ==================================================
# SERVICE VALIDATION FUNCTIONS
# ==================================================

function Test-ServiceConfiguration {
    param(
        [object]$Configuration,
        [string]$Name,
        [string]$ComputerName
    )
    if ($null -eq $Configuration) {
        return $false
    }
    if ($Configuration.Computer -ne $ComputerName) {
        return $false
    }
    if ($Configuration.ServiceName -ne $Name) {
        return $false
    }
    if ($Configuration.Start -notin @(2, 3, 4)) {
        return $false
    }
    if ($Configuration.Delayed -notin @(0, 1)) {
        return $false
    }
    if ($Configuration.Running -isnot [bool]) {
        return $false
    }
    return $true
}


function Compare-ServiceConfigurations {
    param(
        [object]$Expected,
        [object]$Actual
    )
    if ($null -eq $Expected -or $null -eq $Actual) {
        return $false
    }
    return (
        $Expected.Computer -eq $Actual.Computer -and
        $Expected.ServiceName -eq $Actual.ServiceName -and
        $Expected.Start -eq $Actual.Start -and
        $Expected.Running -eq $Actual.Running -and
        ($Expected.Start -ne 2 -or $Expected.Delayed -eq $Actual.Delayed)
    )
}


# ==================================================
# SERVICE RESTORATION FUNCTIONS
# ==================================================

function Restore-ServiceConfiguration {
    param(
        [object]$Configuration,
        [string]$Name,
        [string]$RegistryPath,
        [string]$ComputerName,
        [string]$ServiceControlPath,
        [int]$Timeout = 30
    )
    $valid = Test-ServiceConfiguration `
        -Configuration $Configuration `
        -Name $Name `
        -ComputerName $ComputerName
    if (-not $valid) {
        throw 'Invalid saved service configuration.'
    }
    $current = Get-ServiceConfiguration `
        -Name $Name `
        -RegistryPath $RegistryPath `
        -ComputerName $ComputerName
    $matches = Compare-ServiceConfigurations `
        -Expected $Configuration `
        -Actual $current
    if ($matches) {
        return
    }
    $mode = Get-ServiceStartupMode `
        -Start $Configuration.Start `
        -Delayed $Configuration.Delayed
    if (-not $Configuration.Running -and $current.Running) {
        Stop-SystemService -Name $Name -Timeout $Timeout
    }
    if ($Configuration.Running -and $mode -eq 'disabled') {
        if (-not $current.Running) {
            Set-ServiceStartupMode `
                -Name $Name `
                -ServiceControlPath $ServiceControlPath `
                -Mode 'demand'
            try {
                Start-SystemService -Name $Name -Timeout $Timeout
            }
            finally {
                Set-ServiceStartupMode `
                    -Name $Name `
                    -ServiceControlPath $ServiceControlPath `
                    -Mode $mode
            }
        }
        else {
            Set-ServiceStartupMode `
                -Name $Name `
                -ServiceControlPath $ServiceControlPath `
                -Mode $mode
        }
    }
    else {
        Set-ServiceStartupMode `
            -Name $Name `
            -ServiceControlPath $ServiceControlPath `
            -Mode $mode
        if ($Configuration.Running) {
            Start-SystemService -Name $Name -Timeout $Timeout
        }
    }
    $actual = Get-ServiceConfiguration `
        -Name $Name `
        -RegistryPath $RegistryPath `
        -ComputerName $ComputerName
    $verified = Compare-ServiceConfigurations `
        -Expected $Configuration `
        -Actual $actual
    if (-not $verified) {
        throw "Service configuration verification failed: $Name"
    }
}


# ==================================================
# MODULE EXPORTS
# ==================================================

Export-ModuleMember -Function @(
    'Get-ServiceStatus'
    'Get-ServiceStartupStatus'
    'Assert-ServiceStatus'
    'Stop-SystemService'
    'Start-SystemService'
    'Restart-SystemService'
    'Get-ServiceConfiguration'
    'Get-ServiceStartupMode'
    'Set-ServiceStartupMode'
    'Test-ServiceConfiguration'
    'Compare-ServiceConfigurations'
    'Restore-ServiceConfiguration'
)
