@{

    # ==================================================
    # TOOL DEFINITION
    # ==================================================

    'TOOL_TYPE' = 'WINDOWS UPDATE CONFIGURATION'
    'DESCRIPTION' = 'Manage Windows Update settings, Microsoft Store updates, services and configuration backups.'
    'CONFIG_PATH' = 'config/WindowsUpdatesConfig.json'
    'CONFIG_DOC' = 'doc/WindowsUpdatesDoc.json'
    'REQUIRES_ADMIN' = $true
    'MODULE' = @(
        'modules/RegistryUtils.psm1'
        'modules/ServiceUtils.psm1'
        'modules/WindowsUpdatesUtils.psm1'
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
        'service_timeout' = @{
            'Type' = 'Integer'
            'Minimum' = 1
            'Maximum' = 300
            'Target' = 'ServiceTimeout'
        }
        'backup_prefix' = @{
            'Type' = 'FolderName'
            'Target' = 'BackupPrefix'
        }
        'timestamp_format' = @{
            'Type' = 'String'
            'Pattern' = '^[yMdHhmsfF_-]+$'
            'Target' = 'TimestampFormat'
        }
        'store_pause_date' = @{
            'Type' = 'String'
            'Pattern' = '^[0-9]{4}-(0[1-9]|1[0-2])-(0[1-9]|[12][0-9]|3[01])T([01][0-9]|2[0-3]):[0-5][0-9]:[0-5][0-9][+-]((0[0-9]|1[0-3]):[0-5][0-9]|14:00)$'
            'Target' = 'StorePauseDate'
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
        'ServiceName' = 'wuauserv'
        'ServiceRegistry' = 'HKLM:\SYSTEM\CurrentControlSet\Services\wuauserv'
        'ServiceControl' = '%SystemRoot%\System32\sc.exe'
        'ManualMode' = 'demand'
        'StoreDownloadPath' = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsStore\WindowsUpdate'
        'StoreStatePath' = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\InstallService\State'
        'StorePausedMode' = 2
        'StoreEnabledMode' = 4
        'StoreStatus' = $null
        'UXPath' = 'HKLM:\SOFTWARE\Microsoft\WindowsUpdate\UX\Settings'
        'AUPath' = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU'
        'WindowsVersion' = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion'
        'UpdateSettings' = 'ms-settings:windowsupdate'
        'AutomaticUpdateProperty' = 'NoAutoUpdate'
        'AutomaticUpdatesEnabled' = 0
        'AutomaticUpdatesDisabled' = 1
        'PolicyType' = 'DWord'
        'RegistryProperties' = @{
            'HKLM:\SOFTWARE\Microsoft\WindowsUpdate\UX\Settings' = @(
                'FlightSettingsMaxPauseDays'
                'PauseFeatureUpdatesStartTime'
                'PauseFeatureUpdatesEndTime'
                'PauseQualityUpdatesStartTime'
                'PauseQualityUpdatesEndTime'
                'PauseUpdatesExpiryTime'
            )
            'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU' = @(
                'NoAutoUpdate'
                'NoAutoRebootWithLoggedOnUsers'
            )
        }
        'StartupLabels' = @{
            'auto' = 'Automatic'
            'delayed-auto' = 'Automatic (Delayed)'
            'demand' = 'Manual'
            'disabled' = 'Disabled'
        }
        'BackupExtension' = '.json'
        'BackupFilter' = '*.json'
        'RequiredBackupProperties' = @(
            'Computer'
            'Created'
            'Registry'
            'Service'
        )
        'RestoreConfirm' = 'Restore the selected trusted local Windows Update backup?'
        'ServiceConfirm' = 'Change the disabled update service to Manual startup?'
        'SelectedBackups' = @()
        'RegistryConfiguration' = @()
        'ServiceConfiguration' = $null
        'UpdateConfiguration' = $null
        'RestoreConfiguration' = $null
        'BackupDestination' = $null
    }


    # ==================================================
    # DEPENDENCIES
    # ==================================================

    'DEPENDENCIES' = @(
        'Get-Service'
        'Set-Service'
        'Start-Service'
        'Stop-Service'
        'Get-CimInstance'
        'Get-ExecutionPolicy'
    )


    # ==================================================
    # STATUS FUNCTION CONFIGURATION
    # ==================================================

    'STATUS_FN_CONFIG' = @{
        'Command' = 'Get-WindowsUpdateStatus'
        'Args' = @{
            'Config' = '@config'
            'Menu' = $true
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
            'Name' = 'View Windows Update status'
            'Group' = 'STATUS AND INFORMATION'
            'Color' = 'White'
            'Confirm' = $null
            'ExecuteState' = 'VIEW'
        }
        '2' = @{
            'Name' = 'View Windows build information'
            'Group' = 'STATUS AND INFORMATION'
            'Color' = 'White'
            'Confirm' = $null
            'ExecuteState' = 'BUILD'
        }
        '3' = @{
            'Name' = 'View PowerShell execution policy'
            'Group' = 'STATUS AND INFORMATION'
            'Color' = 'White'
            'Confirm' = $null
            'ExecuteState' = 'POLICY'
        }
        '4' = @{
            'Name' = 'View ALL Windows Update information'
            'Group' = 'STATUS AND INFORMATION'
            'Color' = 'White'
            'Confirm' = $null
            'ExecuteState' = 'VIEW_ALL'
        }

        # --------------------------------------------------
        # ENABLE UPDATE ACTIONS
        # --------------------------------------------------

        '5' = @{
            'Name' = 'Enable automatic Windows Updates'
            'Group' = 'UPDATE CONFIGURATION\ENABLE UPDATES'
            'Color' = 'Green'
            'Confirm' = 'Back up configuration and enable automatic Windows Updates?'
            'ExecuteState' = 'ENABLE_AUTOMATIC'
        }
        '6' = @{
            'Name' = 'Enable Windows Update service'
            'Group' = 'UPDATE CONFIGURATION\ENABLE UPDATES'
            'Color' = 'Green'
            'Confirm' = 'Back up configuration and enable the Windows Update service?'
            'ExecuteState' = 'ENABLE_SERVICE'
        }
        '7' = @{
            'Name' = 'Remove legacy Windows Update overrides'
            'Group' = 'UPDATE CONFIGURATION\ENABLE UPDATES'
            'Color' = 'Yellow'
            'Confirm' = 'Back up and remove legacy update overrides? Only proceed on a computer you manage.'
            'ExecuteState' = 'REMOVE_OVERRIDES'
        }
        '8' = @{
            'Name' = 'Enable ALL Windows Update settings'
            'Group' = 'UPDATE CONFIGURATION\ENABLE UPDATES'
            'Color' = 'Green'
            'Confirm' = 'Back up configuration and restore normal Windows Update operation?'
            'ExecuteState' = 'ENABLE_ALL'
        }

        # --------------------------------------------------
        # DISABLE UPDATE ACTIONS
        # --------------------------------------------------

        '9' = @{
            'Name' = 'Disable automatic Windows Updates'
            'Group' = 'UPDATE CONFIGURATION\DISABLE UPDATES'
            'Color' = 'Yellow'
            'Confirm' = 'Back up configuration and disable automatic updates? Updates may require manual installation.'
            'ExecuteState' = 'DISABLE_AUTOMATIC'
        }
        '10' = @{
            'Name' = 'Stop Windows Update service'
            'Group' = 'UPDATE CONFIGURATION\DISABLE UPDATES'
            'Color' = 'Yellow'
            'Confirm' = 'Stop the Windows Update service? Do not proceed during an active update installation.'
            'ExecuteState' = 'STOP_SERVICE'
        }
        '11' = @{
            'Name' = 'Disable ALL automatic Windows Updates'
            'Group' = 'UPDATE CONFIGURATION\DISABLE UPDATES'
            'Color' = 'Red'
            'Confirm' = 'Back up configuration, disable automatic updates and stop the update service? Do not proceed during an active update installation.'
            'ExecuteState' = 'DISABLE_ALL'
        }

        # --------------------------------------------------
        # PAUSE UPDATE ACTIONS
        # --------------------------------------------------

        '12' = @{
            'Name' = 'Pause Windows Updates in Settings'
            'Group' = 'UPDATE CONFIGURATION'
            'Color' = 'Yellow'
            'Confirm' = 'Open Windows Settings to temporarily pause updates?'
            'ExecuteState' = 'PAUSE'
        }

        # --------------------------------------------------
        # SERVICE MANAGEMENT ACTIONS
        # --------------------------------------------------

        '13' = @{
            'Name' = 'Enable Windows Update service'
            'Group' = 'SERVICE MANAGEMENT'
            'Color' = 'Green'
            'Confirm' = 'Back up configuration and enable the Windows Update service?'
            'ExecuteState' = 'ENABLE_SERVICE'
        }
        '14' = @{
            'Name' = 'Start Windows Update service'
            'Group' = 'SERVICE MANAGEMENT'
            'Color' = 'Green'
            'Confirm' = 'Start the Windows Update service?'
            'ExecuteState' = 'START_SERVICE'
        }
        '15' = @{
            'Name' = 'Stop Windows Update service'
            'Group' = 'SERVICE MANAGEMENT'
            'Color' = 'Yellow'
            'Confirm' = 'Stop the Windows Update service? Do not proceed during an active update installation.'
            'ExecuteState' = 'STOP_SERVICE'
        }
        '16' = @{
            'Name' = 'Restart Windows Update service'
            'Group' = 'SERVICE MANAGEMENT'
            'Color' = 'Green'
            'Confirm' = 'Restart the Windows Update service? Do not proceed during an active update installation.'
            'ExecuteState' = 'RESTART_SERVICE'
        }

        # --------------------------------------------------
        # CONFIGURATION BACKUP ACTIONS
        # --------------------------------------------------

        '17' = @{
            'Name' = 'Back up Windows Update configuration'
            'Group' = 'CONFIGURATION BACKUP'
            'Color' = 'Green'
            'Confirm' = $null
            'ExecuteState' = 'BACKUP'
        }
        '18' = @{
            'Name' = 'Restore Windows Update configuration'
            'Group' = 'CONFIGURATION BACKUP'
            'Color' = 'Yellow'
            'Confirm' = 'Restore the selected trusted local Windows Update backup? Previous update restrictions may be reinstated.'
            'ExecuteState' = 'RESTORE'
            'TargetSelection' = @{
                'Title' = 'SELECT WINDOWS UPDATE BACKUP'
                'Command' = 'Get-BackupFiles'
                'Args' = @{
                    'Path' = '@config.BackupPath'
                    'Filter' = '@config.BackupFilter'
                    'Prefixes' = '@config.BackupPrefix'
                }
                'ConfigKey' = 'SelectedBackups'
                'DisplayProperty' = 'Name'
            }
        }

        # --------------------------------------------------
        # SYSTEM SETTINGS ACTIONS
        # --------------------------------------------------

        '19' = @{
            'Name' = 'Open Windows Update settings'
            'Group' = 'GENERAL OPERATIONS'
            'Color' = 'White'
            'Confirm' = $null
            'ExecuteState' = 'SETTINGS'
        }

        # --------------------------------------------------
        # FILE MANAGEMENT ACTIONS
        # --------------------------------------------------

        '20' = @{
            'Name' = 'Open backup folder'
            'Group' = 'GENERAL OPERATIONS'
            'Color' = 'White'
            'Confirm' = $null
            'ExecuteState' = 'FOLDER'
        }

        # --------------------------------------------------
        # MICROSOFT STORE UPDATE ACTIONS
        # --------------------------------------------------

        '21' = @{
            'Name' = 'View Microsoft Store update settings'
            'Group' = 'MICROSOFT STORE'
            'Color' = 'White'
            'Confirm' = $null
            'ExecuteState' = 'STORE_STATUS'
        }
        '22' = @{
            'Name' = 'Pause Microsoft Store automatic updates'
            'Group' = 'MICROSOFT STORE'
            'Color' = 'Yellow'
            'Confirm' = 'Pause automatic Store updates including security fixes until the configured date? Close Store and finish downloads first. This temporarily stops InstallService.'
            'ExecuteState' = 'STORE_PAUSE'
        }
        '23' = @{
            'Name' = 'Resume Microsoft Store automatic updates'
            'Group' = 'MICROSOFT STORE'
            'Color' = 'Green'
            'Confirm' = 'Enable automatic Store updates and clear the pause date? Close Store and finish downloads first. This temporarily stops InstallService.'
            'ExecuteState' = 'STORE_RESUME'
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

        'SHOW_STATUS' = @{
            'Command' = 'Get-WindowsUpdateStatus'
            'Args' = @{
                'Config' = '@config'
            }
            'Output' = 'List'
        }
        'SHOW_SERVICE' = @{
            'Command' = 'Get-Service'
            'Args' = @{
                'Name' = '@config.ServiceName'
            }
            'Output' = 'Table'
        }
        'SHOW_WINDOWS_BUILD' = @{
            'Command' = 'Get-WindowsBuild'
            'Args' = @{
                'VersionPath' = '@config.WindowsVersion'
            }
            'Output' = 'List'
        }
        'SHOW_EXECUTION_POLICIES' = @{
            'Command' = 'Get-ExecutionPolicy'
            'Args' = @{
                'List' = $true
            }
            'Output' = 'Table'
        }
        'SHOW_EFFECTIVE_POLICY_LABEL' = @{
            'Command' = 'Write-Host'
            'Args' = @{
                'Object' = 'Effective execution policy:'
                'ForegroundColor' = 'Cyan'
            }
            'Output' = 'Host'
        }
        'SHOW_EFFECTIVE_POLICY' = @{
            'Command' = 'Get-ExecutionPolicy'
            'Args' = @{}
            'Output' = 'Host'
        }

        # --------------------------------------------------
        # AUTOMATIC UPDATE CONFIGURATION STEPS
        # --------------------------------------------------

        'ENABLE_AUTOMATIC_UPDATES' = @{
            'Command' = 'Set-RegistryValue'
            'Args' = @{
                'Path' = '@config.AUPath'
                'Name' = '@config.AutomaticUpdateProperty'
                'Value' = '@config.AutomaticUpdatesEnabled'
                'Type' = '@config.PolicyType'
            }
            'Output' = 'Host'
        }
        'DISABLE_AUTOMATIC_UPDATES' = @{
            'Command' = 'Set-RegistryValue'
            'Args' = @{
                'Path' = '@config.AUPath'
                'Name' = '@config.AutomaticUpdateProperty'
                'Value' = '@config.AutomaticUpdatesDisabled'
                'Type' = '@config.PolicyType'
            }
            'Output' = 'Host'
        }
        'REMOVE_UPDATE_OVERRIDES' = @{
            'Command' = 'Remove-WindowsUpdateOverrides'
            'Args' = @{
                'RegistryProperties' = '@config.RegistryProperties'
            }
            'Output' = 'Host'
        }

        # --------------------------------------------------
        # SERVICE MANAGEMENT STEPS
        # --------------------------------------------------

        'ENABLE_UPDATE_SERVICE' = @{
            'Command' = 'Set-ServiceStartupMode'
            'Args' = @{
                'Name' = '@config.ServiceName'
                'ServiceControlPath' = '@config.ServiceControl'
                'Mode' = '@config.ManualMode'
            }
            'Output' = 'Host'
        }
        'START_UPDATE_SERVICE' = @{
            'Command' = 'Start-SystemService'
            'Args' = @{
                'Name' = '@config.ServiceName'
                'Timeout' = '@config.ServiceTimeout'
            }
            'Output' = 'Host'
        }
        'STOP_UPDATE_SERVICE' = @{
            'Command' = 'Stop-SystemService'
            'Args' = @{
                'Name' = '@config.ServiceName'
                'Timeout' = '@config.ServiceTimeout'
            }
            'Output' = 'Host'
        }

        # --------------------------------------------------
        # MICROSOFT STORE STATUS STEPS
        # --------------------------------------------------

        'GET_STORE_STATUS' = @{
            'Command' = 'Get-StoreUpdateStatus'
            'Args' = @{
                'Config' = '@config'
            }
            'Output' = 'Store'
            'Result' = 'StoreStatus'
        }
        'SHOW_STORE_VALUES' = @{
            'Command' = 'Write-Output'
            'Args' = @{
                'InputObject' = '@config.StoreStatus'
            }
            'Output' = 'List'
        }

        # --------------------------------------------------
        # MICROSOFT STORE REGISTRY STEPS
        # --------------------------------------------------

        'SET_STORE_PAUSE_DATE' = @{
            'Command' = 'Set-RegistryValue'
            'Args' = @{
                'Path' = '@config.StoreStatePath'
                'Name' = 'AutoUpdatePauseEndTime'
                'Value' = '@config.StorePauseDate'
                'Type' = 'String'
            }
            'Output' = 'Discard'
        }
        'PAUSE_STORE_DOWNLOADS' = @{
            'Command' = 'Set-RegistryValue'
            'Args' = @{
                'Path' = '@config.StoreDownloadPath'
                'Name' = 'AutoDownload'
                'Value' = '@config.StorePausedMode'
                'Type' = 'DWord'
            }
            'Output' = 'Discard'
        }
        'RESUME_STORE_DOWNLOADS' = @{
            'Command' = 'Set-RegistryValue'
            'Args' = @{
                'Path' = '@config.StoreDownloadPath'
                'Name' = 'AutoDownload'
                'Value' = '@config.StoreEnabledMode'
                'Type' = 'DWord'
            }
            'Output' = 'Discard'
        }
        'CLEAR_STORE_PAUSE_DATE' = @{
            'Command' = 'Remove-RegistryProperties'
            'Args' = @{
                'Path' = '@config.StoreStatePath'
                'Properties' = 'AutoUpdatePauseEndTime'
            }
            'Output' = 'Discard'
        }

        # --------------------------------------------------
        # MICROSOFT STORE SERVICE STEPS
        # --------------------------------------------------

        'STOP_STORE_INSTALL_SERVICE' = @{
            'Command' = 'Stop-Service'
            'Args' = @{
                'Name' = 'InstallService'
                'ErrorAction' = 'Stop'
            }
            'Output' = 'Discard'
        }

        # --------------------------------------------------
        # MICROSOFT STORE VERIFICATION STEPS
        # --------------------------------------------------

        'VERIFY_STORE_PAUSE' = @{
            'Command' = 'Assert-StoreUpdateStatus'
            'Args' = @{
                'Status' = '@config.StoreStatus'
                'ExpectedMode' = '@config.StorePausedMode'
                'ExpectedEnd' = '@config.StorePauseDate'
            }
            'Output' = 'Discard'
        }
        'VERIFY_STORE_RESUME' = @{
            'Command' = 'Assert-StoreUpdateStatus'
            'Args' = @{
                'Status' = '@config.StoreStatus'
                'ExpectedMode' = '@config.StoreEnabledMode'
            }
            'Output' = 'Discard'
        }

        # --------------------------------------------------
        # CONFIGURATION BACKUP STEPS
        # --------------------------------------------------

        'GET_REGISTRY_CONFIGURATION' = @{
            'Command' = 'Get-RegistryConfiguration'
            'Args' = @{
                'RegistryProperties' = '@config.RegistryProperties'
            }
            'Output' = 'Store'
            'Result' = 'RegistryConfiguration'
        }
        'GET_SERVICE_CONFIGURATION' = @{
            'Command' = 'Get-ServiceConfiguration'
            'Args' = @{
                'Name' = '@config.ServiceName'
                'RegistryPath' = '@config.ServiceRegistry'
                'ComputerName' = '@config.ComputerName'
            }
            'Output' = 'Store'
            'Result' = 'ServiceConfiguration'
        }
        'GET_CONFIGURATION' = @{
            'Command' = 'Get-WindowsUpdateConfiguration'
            'Args' = @{
                'Registry' = '@config.RegistryConfiguration'
                'Service' = '@config.ServiceConfiguration'
            }
            'Output' = 'Store'
            'Result' = 'UpdateConfiguration'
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
                'Configuration' = '@config.UpdateConfiguration'
                'Destination' = '@config.BackupDestination'
            }
            'Output' = 'Host'
        }

        # --------------------------------------------------
        # CONFIGURATION RESTORATION STEPS
        # --------------------------------------------------

        'READ_BACKUP' = @{
            'Command' = 'Read-WindowsUpdateBackup'
            'Args' = @{
                'Config' = '@config'
                'Backups' = '@config.SelectedBackups'
            }
            'Output' = 'Store'
            'Result' = 'RestoreConfiguration'
        }
        'VALIDATE_RESTORE_CONFIGURATION' = @{
            'Command' = 'Assert-WindowsUpdateConfiguration'
            'Args' = @{
                'Configuration' = '@config.RestoreConfiguration'
                'ServiceName' = '@config.ServiceName'
                'ComputerName' = '@config.ComputerName'
                'RegistryProperties' = '@config.RegistryProperties'
            }
            'Output' = 'Discard'
        }
        'RESTORE_REGISTRY_CONFIGURATION' = @{
            'Command' = 'Restore-RegistrySnapshot'
            'Args' = @{
                'Snapshot' = '@config.RestoreConfiguration.Registry'
                'RegistryProperties' = '@config.RegistryProperties'
            }
            'Output' = 'Host'
        }
        'RESTORE_SERVICE_CONFIGURATION' = @{
            'Command' = 'Restore-ServiceConfiguration'
            'Args' = @{
                'Configuration' = '@config.RestoreConfiguration.Service'
                'Name' = '@config.ServiceName'
                'RegistryPath' = '@config.ServiceRegistry'
                'ComputerName' = '@config.ComputerName'
                'ServiceControlPath' = '@config.ServiceControl'
                'Timeout' = '@config.ServiceTimeout'
            }
            'Output' = 'Host'
        }
        'VERIFY_RESTORE_CONFIGURATION' = @{
            'Command' = 'Assert-WindowsUpdateRestoration'
            'Args' = @{
                'Configuration' = '@config.RestoreConfiguration'
            }
            'Output' = 'Discard'
        }
        'SHOW_RESTORE_COMPLETE' = @{
            'Command' = 'Write-Host'
            'Args' = @{
                'Object' = 'Windows Update configuration restored and verified.'
                'ForegroundColor' = 'Green'
            }
            'Output' = 'Host'
        }

        # --------------------------------------------------
        # INFORMATION AND SETTINGS STEPS
        # --------------------------------------------------

        'SHOW_PAUSE_INSTRUCTIONS' = @{
            'Command' = 'Write-Host'
            'Args' = @{
                'Object' = 'Select a temporary pause period in Windows Settings.'
                'ForegroundColor' = 'Cyan'
            }
            'Output' = 'Host'
        }
        'SHOW_RESUME_INSTRUCTIONS' = @{
            'Command' = 'Write-Host'
            'Args' = @{
                'Object' = 'Select Resume updates if updates remain paused.'
                'ForegroundColor' = 'Cyan'
            }
            'Output' = 'Host'
        }
        'SHOW_MANUAL_UPDATE_WARNING' = @{
            'Command' = 'Write-Host'
            'Args' = @{
                'Object' = 'Automatic updates have been configured as disabled. Install security updates manually. Windows may restart the update service when required.'
                'ForegroundColor' = 'Yellow'
            }
            'Output' = 'Host'
        }
        'OPEN_UPDATE_SETTINGS' = @{
            'Command' = 'Open-SystemSettings'
            'Args' = @{
                'URI' = '@config.UpdateSettings'
            }
            'Output' = 'Host'
        }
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

        'VIEW' = @(
            'SHOW_STATUS'
        )
        'BUILD' = @(
            'SHOW_WINDOWS_BUILD'
        )
        'POLICY' = @(
            'SHOW_EXECUTION_POLICIES'
            'SHOW_EFFECTIVE_POLICY_LABEL'
            'SHOW_EFFECTIVE_POLICY'
        )
        'VIEW_ALL' = @(
            'SHOW_STATUS'
            'SHOW_WINDOWS_BUILD'
            'SHOW_EXECUTION_POLICIES'
            'SHOW_EFFECTIVE_POLICY_LABEL'
            'SHOW_EFFECTIVE_POLICY'
        )

        # --------------------------------------------------
        # ENABLE UPDATE PIPELINES
        # --------------------------------------------------

        'ENABLE_AUTOMATIC' = @(
            'GET_REGISTRY_CONFIGURATION'
            'GET_SERVICE_CONFIGURATION'
            'GET_CONFIGURATION'
            'GET_BACKUP_PATH'
            'BACKUP_CONFIGURATION'
            'ENABLE_AUTOMATIC_UPDATES'
            'SHOW_STATUS'
        )
        'ENABLE_SERVICE' = @(
            'GET_REGISTRY_CONFIGURATION'
            'GET_SERVICE_CONFIGURATION'
            'GET_CONFIGURATION'
            'GET_BACKUP_PATH'
            'BACKUP_CONFIGURATION'
            'ENABLE_UPDATE_SERVICE'
            'START_UPDATE_SERVICE'
            'SHOW_SERVICE'
        )
        'REMOVE_OVERRIDES' = @(
            'GET_REGISTRY_CONFIGURATION'
            'GET_SERVICE_CONFIGURATION'
            'GET_CONFIGURATION'
            'GET_BACKUP_PATH'
            'BACKUP_CONFIGURATION'
            'REMOVE_UPDATE_OVERRIDES'
            'SHOW_STATUS'
        )
        'ENABLE_ALL' = @(
            'GET_REGISTRY_CONFIGURATION'
            'GET_SERVICE_CONFIGURATION'
            'GET_CONFIGURATION'
            'GET_BACKUP_PATH'
            'BACKUP_CONFIGURATION'
            'REMOVE_UPDATE_OVERRIDES'
            'ENABLE_AUTOMATIC_UPDATES'
            'ENABLE_UPDATE_SERVICE'
            'START_UPDATE_SERVICE'
            'SHOW_STATUS'
            'SHOW_RESUME_INSTRUCTIONS'
            'OPEN_UPDATE_SETTINGS'
        )

        # --------------------------------------------------
        # DISABLE UPDATE PIPELINES
        # --------------------------------------------------

        'DISABLE_AUTOMATIC' = @(
            'GET_REGISTRY_CONFIGURATION'
            'GET_SERVICE_CONFIGURATION'
            'GET_CONFIGURATION'
            'GET_BACKUP_PATH'
            'BACKUP_CONFIGURATION'
            'DISABLE_AUTOMATIC_UPDATES'
            'SHOW_STATUS'
            'SHOW_MANUAL_UPDATE_WARNING'
        )
        'STOP_SERVICE' = @(
            'GET_REGISTRY_CONFIGURATION'
            'GET_SERVICE_CONFIGURATION'
            'GET_CONFIGURATION'
            'GET_BACKUP_PATH'
            'BACKUP_CONFIGURATION'
            'STOP_UPDATE_SERVICE'
            'SHOW_SERVICE'
        )
        'DISABLE_ALL' = @(
            'GET_REGISTRY_CONFIGURATION'
            'GET_SERVICE_CONFIGURATION'
            'GET_CONFIGURATION'
            'GET_BACKUP_PATH'
            'BACKUP_CONFIGURATION'
            'DISABLE_AUTOMATIC_UPDATES'
            'STOP_UPDATE_SERVICE'
            'SHOW_STATUS'
            'SHOW_MANUAL_UPDATE_WARNING'
        )

        # --------------------------------------------------
        # SERVICE MANAGEMENT PIPELINES
        # --------------------------------------------------

        'START_SERVICE' = @(
            'GET_REGISTRY_CONFIGURATION'
            'GET_SERVICE_CONFIGURATION'
            'GET_CONFIGURATION'
            'GET_BACKUP_PATH'
            'BACKUP_CONFIGURATION'
            'START_UPDATE_SERVICE'
            'SHOW_SERVICE'
        )
        'RESTART_SERVICE' = @(
            'GET_REGISTRY_CONFIGURATION'
            'GET_SERVICE_CONFIGURATION'
            'GET_CONFIGURATION'
            'GET_BACKUP_PATH'
            'BACKUP_CONFIGURATION'
            'STOP_UPDATE_SERVICE'
            'START_UPDATE_SERVICE'
            'SHOW_SERVICE'
        )

        # --------------------------------------------------
        # MICROSOFT STORE UPDATE PIPELINES
        # --------------------------------------------------

        'STORE_STATUS' = @(
            'GET_STORE_STATUS'
            'SHOW_STORE_VALUES'
        )
        'STORE_PAUSE' = @(
            'SET_STORE_PAUSE_DATE'
            'PAUSE_STORE_DOWNLOADS'
            'STOP_STORE_INSTALL_SERVICE'
            'GET_STORE_STATUS'
            'VERIFY_STORE_PAUSE'
            'SHOW_STORE_VALUES'
        )
        'STORE_RESUME' = @(
            'RESUME_STORE_DOWNLOADS'
            'CLEAR_STORE_PAUSE_DATE'
            'STOP_STORE_INSTALL_SERVICE'
            'GET_STORE_STATUS'
            'VERIFY_STORE_RESUME'
            'SHOW_STORE_VALUES'
        )

        # --------------------------------------------------
        # CONFIGURATION BACKUP PIPELINES
        # --------------------------------------------------

        'BACKUP' = @(
            'GET_REGISTRY_CONFIGURATION'
            'GET_SERVICE_CONFIGURATION'
            'GET_CONFIGURATION'
            'GET_BACKUP_PATH'
            'BACKUP_CONFIGURATION'
        )
        'RESTORE' = @(
            'READ_BACKUP'
            'VALIDATE_RESTORE_CONFIGURATION'
            'GET_REGISTRY_CONFIGURATION'
            'GET_SERVICE_CONFIGURATION'
            'GET_CONFIGURATION'
            'GET_BACKUP_PATH'
            'BACKUP_CONFIGURATION'
            'RESTORE_REGISTRY_CONFIGURATION'
            'RESTORE_SERVICE_CONFIGURATION'
            'VERIFY_RESTORE_CONFIGURATION'
            'SHOW_RESTORE_COMPLETE'
            'SHOW_STATUS'
        )

        # --------------------------------------------------
        # SETTINGS AND GENERAL OPERATION PIPELINES
        # --------------------------------------------------

        'PAUSE' = @(
            'GET_REGISTRY_CONFIGURATION'
            'GET_SERVICE_CONFIGURATION'
            'GET_CONFIGURATION'
            'GET_BACKUP_PATH'
            'BACKUP_CONFIGURATION'
            'SHOW_PAUSE_INSTRUCTIONS'
            'OPEN_UPDATE_SETTINGS'
        )
        'SETTINGS' = @(
            'OPEN_UPDATE_SETTINGS'
        )
        'FOLDER' = @(
            'OPEN_BACKUP_FOLDER'
        )
    }
}