
#requires -Version 5.1

# ==================================================
# APPLICATION UPDATE TARGETS
# ==================================================

function Get-ApplicationUpdateTargets {
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [object[]]$Applications,
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [object[]]$Policies,
        [switch]$IncludeSelectionLabel
    )
    $storePolicies = @{}
    foreach ($policy in $Policies) {
        if ($policy.ParentID -notlike '*/AppStore') {
            continue
        }
        if ([string]::IsNullOrWhiteSpace($policy.InstanceID)) {
            continue
        }
        if ($storePolicies.ContainsKey($policy.InstanceID)) {
            throw "Duplicate application update policy: $($policy.InstanceID)"
        }
        $storePolicies[$policy.InstanceID] = $policy
    }
    $groups = @(
        $Applications |
            Where-Object {
                -not $_.IsFramework -and
                -not $_.IsResourcePackage -and
                -not [string]::IsNullOrWhiteSpace($_.PackageFamilyName)
            } |
            Group-Object -Property PackageFamilyName
    )
    $targets = foreach ($group in $groups) {
        $packageFamilyName = $group.Name
        if (-not $storePolicies.ContainsKey($packageFamilyName)) {
            continue
        }
        $application = $group.Group[0]
        $policy = $storePolicies[$packageFamilyName]
        $versions = @(
            $group.Group |
                ForEach-Object { [string]$_.Version } |
                Sort-Object -Unique
        )
        $status = switch ($policy.DoNotUpdate) {
            0 { 'Enabled' }
            1 { 'Disabled' }
            default { 'Unknown' }
        }
        $target = [ordered]@{
            Name              = $application.Name
            Version           = $versions -join ', '
            UpdateStatus      = $status
            PackageFamilyName = $packageFamilyName
        }
        if ($IncludeSelectionLabel) {
            $target['DisplayName'] = '{0} [Updates: {1}]' -f $application.Name, $status
        }
        [PSCustomObject]$target
    }
    $targets | Sort-Object Name
}


# ==================================================
# APPLICATION UPDATE POLICY
# ==================================================

function Set-ApplicationUpdatePolicy {
    param(
        [Parameter(Mandatory)]
        [object[]]$Applications,
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [object[]]$Policies,
        [Parameter(Mandatory)]
        [ValidateRange(0, 1)]
        [int]$DoNotUpdate
    )
    foreach ($application in $Applications) {
        $name = $application.Name
        $packageFamilyName = $application.PackageFamilyName
        $result = 'Failed'
        $message = $null
        try {
            if ([string]::IsNullOrWhiteSpace($packageFamilyName)) {
                throw 'Application package family name is missing.'
            }
            $matches = @(
                $Policies | Where-Object {
                    $_.InstanceID -eq $packageFamilyName -and
                    $_.ParentID -like '*/AppStore'
                }
            )
            if ($matches.Count -ne 1) {
                throw "Expected one Store update policy, found $($matches.Count)."
            }
            $policy = $matches[0]
            if ($null -ne $policy.DoNotUpdate -and
                $policy.DoNotUpdate -eq $DoNotUpdate) {
                $result = 'Unchanged'
                $message = 'Policy already configured.'
            }
            else {
                $null = Set-CimInstance `
                    -InputObject $policy `
                    -Property @{ DoNotUpdate = $DoNotUpdate } `
                    -ErrorAction Stop
                $result = 'Applied'
                $message = 'Policy change submitted.'
            }
        }
        catch {
            $message = $_.Exception.Message
        }
        [PSCustomObject]@{
            Name              = $name
            PackageFamilyName = $packageFamilyName
            RequestedValue    = $DoNotUpdate
            Result            = $result
            Message           = $message
        }
    }
}


# ==================================================
# APPLICATION UPDATE VERIFICATION
# ==================================================

function Get-ApplicationUpdateResults {
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [object[]]$OperationResults,
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [object[]]$Policies
    )
    foreach ($operation in $OperationResults) {
        $packageFamilyName = $operation.PackageFamilyName
        $requestedValue = $operation.RequestedValue
        $actualValue = $null
        $result = 'Failed'
        $message = $operation.Message
        $matches = @(
            $Policies | Where-Object {
                $_.InstanceID -eq $packageFamilyName -and
                $_.ParentID -like '*/AppStore'
            }
        )
        if ($matches.Count -eq 1) {
            $actualValue = $matches[0].DoNotUpdate
        }
        if ($operation.Result -eq 'Failed') {
            $result = 'Failed'
        }
        elseif ($matches.Count -ne 1) {
            $message = 'Unable to locate a unique update policy.'
        }
        elseif ($null -eq $actualValue) {
            $message = 'Unable to determine the current update policy.'
        }
        elseif ($actualValue -ne $requestedValue) {
            $message = 'Verification failed: policy value does not match.'
        }
        elseif ($operation.Result -eq 'Unchanged') {
            $result = 'AlreadyConfigured'
            $message = 'Existing policy verified. No change required.'
        }
        else {
            $result = 'Verified'
            $message = 'Policy change verified.'
        }
        $requestedStatus = if ($requestedValue -eq 1) {
            'Disabled'
        }
        else {
            'Enabled'
        }
        $actualStatus = switch ($actualValue) {
            0 { 'Enabled' }
            1 { 'Disabled' }
            default { 'Unknown' }
        }
        [PSCustomObject]@{
            Name      = $operation.Name
            Requested = $requestedStatus
            Actual    = $actualStatus
            Result    = $result
            Message   = $message
        }
    }
}


# ==================================================
# MODULE EXPORTS
# ==================================================

Export-ModuleMember -Function @(
    'Get-ApplicationUpdateTargets'
    'Set-ApplicationUpdatePolicy'
    'Get-ApplicationUpdateResults'
)
