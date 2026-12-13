
#requires -Version 5.1

# ==================================================
# ADMINISTRATOR FUNCTIONS
# ==================================================

function Test-Administrator {
    param(
        [Parameter(Mandatory)]
        [Security.Principal.WindowsBuiltInRole]$Role
    )
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    try {
        $principal = [Security.Principal.WindowsPrincipal]::new($identity)
        return $principal.IsInRole($Role)
    }
    finally {
        $identity.Dispose()
    }
}


# ==================================================
# SYSTEM INFORMATION FUNCTIONS
# ==================================================

function Get-WindowsBuild {
    param(
        [string]$VersionPath
    )
    $os = Get-CimInstance -ClassName Win32_OperatingSystem -ErrorAction Stop
    $version = Get-ItemProperty -LiteralPath $VersionPath -ErrorAction Stop
    return [PSCustomObject]@{
        ProductName    = $os.Caption
        Edition        = $version.EditionID
        DisplayVersion = $version.DisplayVersion
        BuildNumber    = $version.CurrentBuild
        UBR            = $version.UBR
        Architecture   = $os.OSArchitecture
    }
}


# ==================================================
# SYSTEM SETTINGS FUNCTIONS
# ==================================================

function Open-SystemSettings {
    param(
        [string]$URI
    )
    Start-Process -FilePath $URI -ErrorAction Stop
}


# ==================================================
# ASSEMBLY FUNCTIONS
# ==================================================

function Initialize-Assemblies {
    param(
        [string[]]$Assemblies
    )
    foreach ($assembly in $Assemblies) {
        Add-Type -AssemblyName $assembly -ErrorAction Stop
    }
}


# ==================================================
# MODULE EXPORTS
# ==================================================

Export-ModuleMember -Function @(
    'Test-Administrator'
    'Get-WindowsBuild'
    'Open-SystemSettings'
    'Initialize-Assemblies'
)
