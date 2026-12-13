
@{

    # ==================================================
    # TOOL DEFINITION
    # ==================================================

    'TOOL_TYPE' = 'WINDOWS SECURITY CONFIGURATION'
    'DESCRIPTION' = 'Manage SmartScreen, view Defender status and access Windows Security settings.'
    'CONFIG_PATH' = 'config/SecurityConfig.json'
    'CONFIG_DOC' = 'doc/SecurityDoc.json'
    'REQUIRES_ADMIN' = $true
    'MODULE' = @(
        'modules/RegistryUtils.psm1'
        'modules/SecurityUtils.psm1'
    )


    # ==================================================
    # VALIDATION CONFIGURATION
    # ==================================================

    'VALIDATION_CONFIG' = @{
        'backup_location' = @{
            'Type' = 'DirectoryPath'
            'Target' = 'BackupLocation'
        }
        'backup_folder' = @{
            'Type' = 'FolderName'
            'Target' = 'BackupFolder'
        }
        'menu_width' = @{
            'Type' = 'Integer'
            'Minimum' = 40
            'Maximum' = 160
            'Target' = 'MenuWidth'
        }
    }


    # ==================================================
    # DERIVED PATHS
    # ==================================================

    'DERIVED_PATHS' = @{
        'BackupPath' = @{
            'Location' = 'BackupLocation'
            'Folder' = 'BackupFolder'
        }
    }


    # ==================================================
    # CONFIGURATION CONSTANTS
    # ==================================================

    'CONFIG' = @{
        'ConfirmPrompt' = 'Type Y to continue'
        'ConfirmResponse' = 'Y'
        'RestorePrompt' = 'Select a backup'
        'CancelLabel' = 'Cancel'
        'TimestampFormat' = 'yyyy-MM-dd_HH-mm-ss-fff'
        'WindowsPath' = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\System'
        'EdgePath' = 'HKLM:\SOFTWARE\Policies\Microsoft\Edge'
        'SecuritySettings' = 'windowsdefender:'
        'DefenderSettings' = @{
            'DisableRealtimeMonitoring' = $false
            'DisableBehaviorMonitoring' = $false
            'DisableIOAVProtection' = $false
            'DisableScriptScanning' = $false
            'DisableBlockAtFirstSeen' = $false
            'DisableArchiveScanning' = $false
            'MAPSReporting' = 2
            'SubmitSamplesConsent' = 1
            'PUAProtection' = 1
        }
        'DisableDefenderSettings' = @{
            'DisableRealtimeMonitoring' = $true
            'DisableBehaviorMonitoring' = $true
            'DisableIOAVProtection' = $true
            'DisableScriptScanning' = $true
            'DisableBlockAtFirstSeen' = $true
            'DisableArchiveScanning' = $true
            'MAPSReporting' = 0
            'SubmitSamplesConsent' = 2
            'PUAProtection' = 0
        }
        'RegistryProperties' = @{
            'HKLM:\SOFTWARE\Policies\Microsoft\Windows\System' = @(
                'EnableSmartScreen'
            )
            'HKLM:\SOFTWARE\Policies\Microsoft\Edge' = @(
                'SmartScreenEnabled'
                'SmartScreenPuaEnabled'
            )
        }
        'PolicyEnabled' = 1
        'PolicyDisabled' = 0
        'PolicyType' = 'DWord'
        'BackupPrefix' = 'WindowsSecurityState'
        'BackupExtension' = '.json'
        'BackupFilter' = '*.json'
        'MAPSStates' = @{
            '0' = 'Disabled'
            '1' = 'Basic'
            '2' = 'Advanced'
        }
        'SampleStates' = @{
            '0' = 'Prompt'
            '1' = 'Send safe samples'
            '2' = 'Never send'
            '3' = 'Send all samples'
        }
        'PUAStates' = @{
            '0' = 'Disabled'
            '1' = 'Enabled'
            '2' = 'Audit mode'
        }
        'SecurityConfiguration' = $null
        'BackupDestination' = $null
    }


    # ==================================================
    # DEPENDENCIES
    # ==================================================

    'DEPENDENCIES' = @(
        'Get-MpPreference'
        'Get-MpComputerStatus'
        'Set-MpPreference'
    )


    # ==================================================
    # STATUS FUNCTION CONFIGURATION
    # ==================================================

    'STATUS_FN_CONFIG' = @{
        'Command' = 'Get-SecurityMenuStatus'
        'Args' = @{
            'Config' = '@config'
        }
    }


    # ==================================================
    # MENU ACTIONS
    # ==================================================

    'ACTIONS' = @{

        # --------------------------------------------------
        # STATUS ACTIONS
        # --------------------------------------------------

        '1' = @{
            'Name' = 'View Microsoft Defender status'
            'Group' = 'STATUS AND INFORMATION'
            'Color' = 'White'
            'Confirm' = $null
            'ExecuteState' = 'DEFENDER'
        }
        '2' = @{
            'Name' = 'View SmartScreen status'
            'Group' = 'STATUS AND INFORMATION'
            'Color' = 'White'
            'Confirm' = $null
            'ExecuteState' = 'SMARTSCREEN'
        }
        '3' = @{
            'Name' = 'View ALL security status'
            'Group' = 'STATUS AND INFORMATION'
            'Color' = 'White'
            'Confirm' = $null
            'ExecuteState' = 'STATUS_ALL'
        }

        # --------------------------------------------------
        # ENABLE SMARTSCREEN PROTECTION ACTIONS
        # --------------------------------------------------

        '4' = @{
            'Name' = 'Enable Windows SmartScreen'
            'Group' = 'SMARTSCREEN PROTECTION\ENABLE PROTECTION'
            'Color' = 'Green'
            'Confirm' = 'Enable Windows SmartScreen?'
            'ExecuteState' = 'ENABLE_WINDOWS_SMARTSCREEN'
        }
        '5' = @{
            'Name' = 'Enable Edge SmartScreen'
            'Group' = 'SMARTSCREEN PROTECTION\ENABLE PROTECTION'
            'Color' = 'Green'
            'Confirm' = 'Enable Edge SmartScreen?'
            'ExecuteState' = 'ENABLE_EDGE_SMARTSCREEN'
        }
        '6' = @{
            'Name' = 'Enable ALL SmartScreen protections'
            'Group' = 'SMARTSCREEN PROTECTION\ENABLE PROTECTION'
            'Color' = 'Green'
            'Confirm' = 'Back up current settings and enable all SmartScreen protections?'
            'ExecuteState' = 'ENABLE_ALL'
        }

        # --------------------------------------------------
        # DISABLE SMARTSCREEN PROTECTION ACTIONS
        # --------------------------------------------------

        '7' = @{
            'Name' = 'Disable Windows SmartScreen'
            'Group' = 'SMARTSCREEN PROTECTION\DISABLE PROTECTION'
            'Color' = 'Red'
            'Confirm' = 'Disable Windows SmartScreen?'
            'ExecuteState' = 'DISABLE_WINDOWS_SMARTSCREEN'
        }
        '8' = @{
            'Name' = 'Disable Edge SmartScreen'
            'Group' = 'SMARTSCREEN PROTECTION\DISABLE PROTECTION'
            'Color' = 'Red'
            'Confirm' = 'Disable Edge SmartScreen?'
            'ExecuteState' = 'DISABLE_EDGE_SMARTSCREEN'
        }
        '9' = @{
            'Name' = 'Disable ALL SmartScreen protections'
            'Group' = 'SMARTSCREEN PROTECTION\DISABLE PROTECTION'
            'Color' = 'Red'
            'Confirm' = 'Back up current settings and disable all SmartScreen protections?'
            'ExecuteState' = 'DISABLE_ALL'
        }

        # --------------------------------------------------
        # CONFIGURATION BACKUP ACTIONS
        # --------------------------------------------------

        '10' = @{
            'Name' = 'Back up security configuration'
            'Group' = 'CONFIGURATION BACKUP'
            'Color' = 'White'
            'Confirm' = $null
            'ExecuteState' = 'BACKUP'
        }

        # --------------------------------------------------
        # SYSTEM SETTINGS ACTIONS
        # --------------------------------------------------

        '11' = @{
            'Name' = 'Manage Windows Security protections (incl. Smart App Control)'
            'Group' = 'GENERAL OPERATIONS'
            'Color' = 'Yellow'
            'Confirm' = $null
            'ExecuteState' = 'SETTINGS'
        }

        # --------------------------------------------------
        # FILE MANAGEMENT ACTIONS
        # --------------------------------------------------

        '12' = @{
            'Name' = 'Open backup folder'
            'Group' = 'GENERAL OPERATIONS'
            'Color' = 'White'
            'Confirm' = $null
            'ExecuteState' = 'FOLDER'
        }

        # --------------------------------------------------
        # NAVIGATION ACTIONS
        # --------------------------------------------------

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
        # STATUS STEPS
        # --------------------------------------------------

        'SHOW_DEFENDER' = @{
            'Command' = 'Get-DefenderStatus'
            'Args' = @{
                'Config' = '@config'
            }
            'Output' = 'List'
        }
        'SHOW_SMARTSCREEN' = @{
            'Command' = 'Get-SmartScreenStatus'
            'Args' = @{
                'Config' = '@config'
            }
            'Output' = 'List'
        }
        'SHOW_POLICY_VALUES' = @{
            'Command' = 'Write-Host'
            'Args' = @{
                'Object' = 'Policy values: 1 = Enabled, 0 = Disabled, blank = Not configured.'
                'ForegroundColor' = 'Cyan'
            }
            'Output' = 'Host'
        }
        'SHOW_POLICY_WARNING' = @{
            'Command' = 'Write-Host'
            'Args' = @{
                'Object' = 'Policy values do not necessarily represent effective protection.'
                'ForegroundColor' = 'Cyan'
            }
            'Output' = 'Host'
        }

        # --------------------------------------------------
        # ENABLE SMARTSCREEN PROTECTION STEPS
        # --------------------------------------------------

        'ENABLE_WINDOWS_SMARTSCREEN' = @{
            'Command' = 'Enable-SecuritySetting'
            'Args' = @{
                'Config' = '@config'
                'Setting' = 'EnableSmartScreen'
            }
            'Output' = 'Host'
        }
        'ENABLE_EDGE_SMARTSCREEN' = @{
            'Command' = 'Enable-SecuritySetting'
            'Args' = @{
                'Config' = '@config'
                'Setting' = 'SmartScreenEnabled'
            }
            'Output' = 'Host'
        }

        # --------------------------------------------------
        # DISABLE SMARTSCREEN PROTECTION STEPS
        # --------------------------------------------------

        'DISABLE_WINDOWS_SMARTSCREEN' = @{
            'Command' = 'Disable-SecuritySetting'
            'Args' = @{
                'Config' = '@config'
                'Setting' = 'EnableSmartScreen'
            }
            'Output' = 'Host'
        }
        'DISABLE_EDGE_SMARTSCREEN' = @{
            'Command' = 'Disable-SecuritySetting'
            'Args' = @{
                'Config' = '@config'
                'Setting' = 'SmartScreenEnabled'
            }
            'Output' = 'Host'
        }

        # --------------------------------------------------
        # CONFIGURATION BACKUP STEPS
        # --------------------------------------------------

        'GET_CONFIGURATION' = @{
            'Command' = 'Get-SecurityConfiguration'
            'Args' = @{
                'Config' = '@config'
            }
            'Output' = 'Store'
            'Result' = 'SecurityConfiguration'
        }
        'GET_BACKUP_PATH' = @{
            'Command' = 'Get-TimestampedFilePath'
            'Args' = @{
                'Path' = '@config.BackupPath'
                'Prefix' = '@config.BackupPrefix'
                'Extension' = '@config.BackupExtension'
                'TimestampFormat' = '@config.TimestampFormat'
            }
            'Output' = 'Store'
            'Result' = 'BackupDestination'
        }
        'BACKUP_CONFIGURATION' = @{
            'Command' = 'New-ConfigurationBackup'
            'Args' = @{
                'ComputerName' = '@config.ComputerName'
                'Configuration' = '@config.SecurityConfiguration'
                'Destination' = '@config.BackupDestination'
            }
            'Output' = 'Host'
        }

        # --------------------------------------------------
        # SYSTEM SETTINGS STEPS
        # --------------------------------------------------

        'OPEN_SECURITY_SETTINGS' = @{
            'Command' = 'Start-Process'
            'Args' = @{
                'FilePath' = '@config.SecuritySettings'
            }
            'Output' = 'Host'
        }

        # --------------------------------------------------
        # FILE MANAGEMENT STEPS
        # --------------------------------------------------

        'OPEN_BACKUP_FOLDER' = @{
            'Command' = 'Invoke-Item'
            'Args' = @{
                'LiteralPath' = '@config.BackupPath'
            }
            'Output' = 'Host'
        }
    }


    # ==================================================
    # PIPELINE STATES
    # ==================================================

    'PIPELINE_STATES' = @{

        # --------------------------------------------------
        # STATUS PIPELINES
        # --------------------------------------------------

        'DEFENDER' = @(
            'SHOW_DEFENDER'
        )
        'SMARTSCREEN' = @(
            'SHOW_SMARTSCREEN'
            'SHOW_POLICY_VALUES'
            'SHOW_POLICY_WARNING'
        )
        'STATUS_ALL' = @(
            'SHOW_DEFENDER'
            'SHOW_SMARTSCREEN'
            'SHOW_POLICY_VALUES'
            'SHOW_POLICY_WARNING'
        )

        # --------------------------------------------------
        # ENABLE SMARTSCREEN PROTECTION PIPELINES
        # --------------------------------------------------

        'ENABLE_WINDOWS_SMARTSCREEN' = @(
            'GET_CONFIGURATION'
            'GET_BACKUP_PATH'
            'BACKUP_CONFIGURATION'
            'ENABLE_WINDOWS_SMARTSCREEN'
            'SHOW_SMARTSCREEN'
        )
        'ENABLE_EDGE_SMARTSCREEN' = @(
            'GET_CONFIGURATION'
            'GET_BACKUP_PATH'
            'BACKUP_CONFIGURATION'
            'ENABLE_EDGE_SMARTSCREEN'
            'SHOW_SMARTSCREEN'
        )
        'ENABLE_ALL' = @(
            'GET_CONFIGURATION'
            'GET_BACKUP_PATH'
            'BACKUP_CONFIGURATION'
            'ENABLE_WINDOWS_SMARTSCREEN'
            'ENABLE_EDGE_SMARTSCREEN'
            'SHOW_SMARTSCREEN'
            'SHOW_POLICY_VALUES'
            'SHOW_POLICY_WARNING'
        )

        # --------------------------------------------------
        # DISABLE SMARTSCREEN PROTECTION PIPELINES
        # --------------------------------------------------

        'DISABLE_WINDOWS_SMARTSCREEN' = @(
            'GET_CONFIGURATION'
            'GET_BACKUP_PATH'
            'BACKUP_CONFIGURATION'
            'DISABLE_WINDOWS_SMARTSCREEN'
            'SHOW_SMARTSCREEN'
        )
        'DISABLE_EDGE_SMARTSCREEN' = @(
            'GET_CONFIGURATION'
            'GET_BACKUP_PATH'
            'BACKUP_CONFIGURATION'
            'DISABLE_EDGE_SMARTSCREEN'
            'SHOW_SMARTSCREEN'
        )
        'DISABLE_ALL' = @(
            'GET_CONFIGURATION'
            'GET_BACKUP_PATH'
            'BACKUP_CONFIGURATION'
            'DISABLE_WINDOWS_SMARTSCREEN'
            'DISABLE_EDGE_SMARTSCREEN'
            'SHOW_SMARTSCREEN'
            'SHOW_POLICY_VALUES'
            'SHOW_POLICY_WARNING'
        )

        # --------------------------------------------------
        # CONFIGURATION BACKUP PIPELINES
        # --------------------------------------------------

        'BACKUP' = @(
            'GET_CONFIGURATION'
            'GET_BACKUP_PATH'
            'BACKUP_CONFIGURATION'
        )

        # --------------------------------------------------
        # SYSTEM SETTINGS PIPELINES
        # --------------------------------------------------

        'SETTINGS' = @(
            'OPEN_SECURITY_SETTINGS'
        )

        # --------------------------------------------------
        # FILE MANAGEMENT PIPELINES
        # --------------------------------------------------

        'FOLDER' = @(
            'OPEN_BACKUP_FOLDER'
        )
    }
}
