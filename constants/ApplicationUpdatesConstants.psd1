
@{
    # ==================================================
    # TOOL DEFINITION
    # ==================================================

    'TOOL_TYPE' = 'APPLICATION UPDATE MANAGEMENT'
    'DESCRIPTION' = 'View installed applications and manage Microsoft Store automatic update protection.'
    'CONFIG_PATH' = 'config/ApplicationUpdatesConfig.json'
    'CONFIG_DOC' = 'doc/ApplicationUpdatesDoc.json'
    'REQUIRES_ADMIN' = $true
    'MODULE' = 'modules/ApplicationUpdatesUtils.psm1'


    # ==================================================
    # VALIDATION CONFIGURATION
    # ==================================================

    'VALIDATION_CONFIG' = @{
        'menu_width' = @{
            'Type' = 'Integer'
            'Minimum' = 40
            'Maximum' = 160
            'Target' = 'MenuWidth'
        }
    }


    # ==================================================
    # CONFIGURATION CONSTANTS
    # ==================================================

    'CONFIG' = @{
        'ConfirmPrompt' = 'Type Y to continue'
        'ConfirmResponse' = 'Y'
        'PackageTypeFilter' = 'Main'
        'PolicyNamespace' = 'root\cimv2\mdm\dmmap'
        'PolicyClassName' = 'MDM_EnterpriseModernAppManagement_AppManagement01_02'
        'InstalledApplications' = @()
        'UpdatePolicies' = @()
        'SelectedApplications' = @()
        'OperationResults' = @()
        'VerificationResults' = @()
    }


    # ==================================================
    # DEPENDENCIES
    # ==================================================

    'DEPENDENCIES' = @(
        'Get-AppxPackage'
        'Get-CimInstance'
        'Set-CimInstance'
    )


    # ==================================================
    # STATUS FUNCTION CONFIGURATION
    # ==================================================

    'STATUS_FN_CONFIG' = $null


    # ==================================================
    # MENU ACTIONS
    # ==================================================

    'ACTIONS' = @{
        '1' = @{
            'Name' = 'View installed applications'
            'Color' = 'White'
            'Confirm' = $null
            'ExecuteState' = 'INSTALLED_APPLICATIONS'
        }
        '2' = @{
            'Name' = 'View application update status'
            'Color' = 'White'
            'Confirm' = $null
            'ExecuteState' = 'UPDATE_STATUS'
        }
        '3' = @{
            'Name' = 'Disable application updates'
            'Color' = 'Yellow'
            'Confirm' = 'Disable automatic updates for the selected applications? This may prevent security updates.'
            'ExecuteState' = 'DISABLE_UPDATES'
            'TargetSelection' = @{
                'Title' = 'SELECT APPLICATIONS TO DISABLE UPDATES'
                'DiscoveryState' = 'APPLICATION_DISCOVERY'
                'Command' = 'Get-ApplicationUpdateTargets'
                'Args' = @{
                    'Applications' = '@config.InstalledApplications'
                    'Policies' = '@config.UpdatePolicies'
                    'IncludeSelectionLabel' = $true
                }
                'ConfigKey' = 'SelectedApplications'
                'DisplayProperty' = 'DisplayName'
                'AllLabel' = 'ALL applications'
            }
        }
        '4' = @{
            'Name' = 'Enable application updates'
            'Color' = 'Green'
            'Confirm' = 'Remove update restrictions for the selected applications?'
            'ExecuteState' = 'ENABLE_UPDATES'
            'TargetSelection' = @{
                'Title' = 'SELECT APPLICATIONS TO ENABLE UPDATES'
                'DiscoveryState' = 'APPLICATION_DISCOVERY'
                'Command' = 'Get-ApplicationUpdateTargets'
                'Args' = @{
                    'Applications' = '@config.InstalledApplications'
                    'Policies' = '@config.UpdatePolicies'
                    'IncludeSelectionLabel' = $true
                }
                'ConfigKey' = 'SelectedApplications'
                'DisplayProperty' = 'DisplayName'
                'AllLabel' = 'ALL applications'
            }
        }
        '0' = @{
            'Name' = 'Return to tool selection'
            'Color' = 'Red'
            'Confirm' = $null
            'ExecuteState' = $null
        }
    }


    # ==================================================
    # REUSABLE PIPELINE STEPS
    # ==================================================

    'PIPELINE_STEPS' = @{

        # --------------------------------------------------
        # APPLICATION DISCOVERY STEPS
        # --------------------------------------------------

        'GET_INSTALLED_APPLICATIONS' = @{
            'Command' = 'Get-AppxPackage'
            'Args' = @{
                'AllUsers' = $true
                'PackageTypeFilter' = '@config.PackageTypeFilter'
                'ErrorAction' = 'Stop'
            }
            'Output' = 'Store'
            'Result' = 'InstalledApplications'
        }
        'GET_UPDATE_POLICIES' = @{
            'Command' = 'Get-CimInstance'
            'Args' = @{
                'Namespace' = '@config.PolicyNamespace'
                'ClassName' = '@config.PolicyClassName'
                'ErrorAction' = 'Stop'
            }
            'Output' = 'Store'
            'Result' = 'UpdatePolicies'
        }

        # --------------------------------------------------
        # STATUS AND INFORMATION STEPS
        # --------------------------------------------------

        'SHOW_INSTALLED_APPLICATIONS' = @{
            'Command' = 'Write-Output'
            'Args' = @{
                'InputObject' = '@config.InstalledApplications'
            }
            'Output' = 'Table'
        }
        'SHOW_UPDATE_STATUS' = @{
            'Command' = 'Get-ApplicationUpdateTargets'
            'Args' = @{
                'Applications' = '@config.InstalledApplications'
                'Policies' = '@config.UpdatePolicies'
            }
            'Output' = 'Table'
        }

        # --------------------------------------------------
        # APPLICATION UPDATE POLICY STEPS
        # --------------------------------------------------

        'DISABLE_APPLICATION_UPDATES' = @{
            'Command' = 'Set-ApplicationUpdatePolicy'
            'Args' = @{
                'Applications' = '@config.SelectedApplications'
                'Policies' = '@config.UpdatePolicies'
                'DoNotUpdate' = 1
            }
            'Output' = 'Store'
            'Result' = 'OperationResults'
        }
        'ENABLE_APPLICATION_UPDATES' = @{
            'Command' = 'Set-ApplicationUpdatePolicy'
            'Args' = @{
                'Applications' = '@config.SelectedApplications'
                'Policies' = '@config.UpdatePolicies'
                'DoNotUpdate' = 0
            }
            'Output' = 'Store'
            'Result' = 'OperationResults'
        }

        # --------------------------------------------------
        # VERIFICATION AND RESULT STEPS
        # --------------------------------------------------

        'VERIFY_UPDATE_POLICIES' = @{
            'Command' = 'Get-ApplicationUpdateResults'
            'Args' = @{
                'OperationResults' = '@config.OperationResults'
                'Policies' = '@config.UpdatePolicies'
            }
            'Output' = 'Store'
            'Result' = 'VerificationResults'
        }
        'SHOW_OPERATION_RESULTS' = @{
            'Command' = 'Write-Output'
            'Args' = @{
                'InputObject' = '@config.VerificationResults'
            }
            'Output' = 'Table'
        }
    }


    # ==================================================
    # PIPELINE STATES
    # ==================================================

    'PIPELINE_STATES' = @{
        'APPLICATION_DISCOVERY' = @(
            'GET_INSTALLED_APPLICATIONS'
            'GET_UPDATE_POLICIES'
        )
        'INSTALLED_APPLICATIONS' = @(
            'GET_INSTALLED_APPLICATIONS'
            'SHOW_INSTALLED_APPLICATIONS'
        )
        'UPDATE_STATUS' = @(
            'GET_INSTALLED_APPLICATIONS'
            'GET_UPDATE_POLICIES'
            'SHOW_UPDATE_STATUS'
        )
        'DISABLE_UPDATES' = @(
            'DISABLE_APPLICATION_UPDATES'
            'GET_UPDATE_POLICIES'
            'VERIFY_UPDATE_POLICIES'
            'SHOW_OPERATION_RESULTS'
        )
        'ENABLE_UPDATES' = @(
            'ENABLE_APPLICATION_UPDATES'
            'GET_UPDATE_POLICIES'
            'VERIFY_UPDATE_POLICIES'
            'SHOW_OPERATION_RESULTS'
        )
    }
}
