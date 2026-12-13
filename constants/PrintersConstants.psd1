
@{

    # ==================================================
    # TOOL DEFINITION
    # ==================================================

    'TOOL_TYPE' = 'PRINTER MANAGEMENT UTILITY'
    'DESCRIPTION' = 'Manage printers, printer drivers, print queues, spooler services and printing system resets.'
    'CONFIG_PATH' = 'config/PrintersConfig.json'
    'CONFIG_DOC' = 'doc/PrintersDoc.json'
    'REQUIRES_ADMIN' = $true
    'MODULE' = @(
        'modules/ZipUtils.psm1'
        'modules/ServiceUtils.psm1'
        'modules/PrintersUtils.psm1'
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
        'restore_prefix' = @{
            'Type' = 'FolderName'
            'Target' = 'RestorePrefix'
        }
        'configuration_backup_prefix' = @{
            'Type' = 'FolderName'
            'Target' = 'ConfigurationBackupPrefix'
        }
        'timestamp_format' = @{
            'Type' = 'String'
            'Pattern' = '^[yMdHhmsfF_-]+$'
            'Target' = 'TimestampFormat'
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
        'ServiceName' = 'Spooler'
        'SpoolerPath' = '%SystemRoot%\System32\spool\PRINTERS'
        'PrintBrmPath' = '%SystemRoot%\System32\spool\tools\PrintBrm.exe'
        'ConfigurationBackupExtension' = '.printerExport'
        'ConfigurationBackupFilter' = '*.printerExport'
        'BackupFilter' = '*.zip'
        'BackupExtension' = '.zip'
        'Extensions' = @(
            '.spl'
            '.shd'
        )
        'StartupEnabled' = 'Automatic'
        'StartupDisabled' = 'Disabled'
        'SelectedPrinters' = @()
        'SelectedBackups' = @()
        'QueueBackups' = @()
        'BackupPrefixes' = @()
        'PrintJobs' = @()
        'InstalledPrinters' = @()
        'InstalledDrivers' = @()
        'StatusReport' = $null
        'ConfigurationBackupDestination' = $null
    }


    # ==================================================
    # DEPENDENCIES
    # ==================================================

    'DEPENDENCIES' = @(
        'Get-Printer'
        'Get-PrinterDriver'
        'Get-PrintJob'
        'Remove-PrintJob'
        'Remove-Printer'
        'Remove-PrinterDriver'
        'Get-Service'
        'Set-Service'
        'Start-Service'
        'Stop-Service'
    )


    # ==================================================
    # STATUS FUNCTION CONFIGURATION
    # ==================================================

    'STATUS_FN_CONFIG' = @{
        'Command' = 'Get-PrinterStatus'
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
            'Name' = 'View Print Spooler status'
            'Group' = 'STATUS AND INFORMATION'
            'Color' = 'White'
            'Confirm' = $null
            'ExecuteState' = 'VIEW'
        }
        '2' = @{
            'Name' = 'View printer information'
            'Group' = 'STATUS AND INFORMATION'
            'Color' = 'White'
            'Confirm' = $null
            'ExecuteState' = 'VIEW_PRINTERS'
            'TargetSelection' = @{
                'Title' = 'SELECT PRINTER'
                'Command' = 'Get-Printer'
                'Args' = @{}
                'ConfigKey' = 'SelectedPrinters'
                'DisplayProperty' = 'Name'
                'AllLabel' = 'ALL printers'
            }
        }
        '3' = @{
            'Name' = 'View printer drivers'
            'Group' = 'STATUS AND INFORMATION'
            'Color' = 'White'
            'Confirm' = $null
            'ExecuteState' = 'VIEW_DRIVERS'
            'TargetSelection' = @{
                'Title' = 'SELECT PRINTER'
                'Command' = 'Get-Printer'
                'Args' = @{}
                'ConfigKey' = 'SelectedPrinters'
                'DisplayProperty' = 'Name'
                'AllLabel' = 'ALL printers'
            }
        }
        '4' = @{
            'Name' = 'View pending print jobs'
            'Group' = 'STATUS AND INFORMATION'
            'Color' = 'White'
            'Confirm' = $null
            'ExecuteState' = 'VIEW_JOBS'
            'TargetSelection' = @{
                'Title' = 'SELECT PRINTER'
                'Command' = 'Get-Printer'
                'Args' = @{}
                'ConfigKey' = 'SelectedPrinters'
                'DisplayProperty' = 'Name'
                'AllLabel' = 'ALL printers'
            }
        }
        '5' = @{
            'Name' = 'View ALL printer information'
            'Group' = 'STATUS AND INFORMATION'
            'Color' = 'White'
            'Confirm' = $null
            'ExecuteState' = 'VIEW_ALL'
            'TargetSelection' = @{
                'Title' = 'SELECT PRINTER'
                'Command' = 'Get-Printer'
                'Args' = @{}
                'ConfigKey' = 'SelectedPrinters'
                'DisplayProperty' = 'Name'
                'AllLabel' = 'ALL printers'
            }
        }

        # --------------------------------------------------
        # SERVICE ACTIONS
        # --------------------------------------------------

        '6' = @{
            'Name' = 'Enable Print Spooler'
            'Group' = 'SERVICE MANAGEMENT'
            'Color' = 'Green'
            'Confirm' = 'Enable and start the Print Spooler?'
            'ExecuteState' = 'ENABLE'
        }
        '7' = @{
            'Name' = 'Disable Print Spooler'
            'Group' = 'SERVICE MANAGEMENT'
            'Color' = 'Yellow'
            'Confirm' = 'Stop and disable the Print Spooler?'
            'ExecuteState' = 'DISABLE'
        }
        '8' = @{
            'Name' = 'Start Print Spooler'
            'Group' = 'SERVICE MANAGEMENT'
            'Color' = 'Green'
            'Confirm' = 'Start the Print Spooler?'
            'ExecuteState' = 'START'
        }
        '9' = @{
            'Name' = 'Stop Print Spooler'
            'Group' = 'SERVICE MANAGEMENT'
            'Color' = 'Yellow'
            'Confirm' = 'Stop the Print Spooler?'
            'ExecuteState' = 'STOP'
        }
        '10' = @{
            'Name' = 'Restart Print Spooler'
            'Group' = 'SERVICE MANAGEMENT'
            'Color' = 'Green'
            'Confirm' = 'Restart the Print Spooler?'
            'ExecuteState' = 'RESTART'
        }

        # --------------------------------------------------
        # PRINT QUEUE ACTIONS
        # --------------------------------------------------

        '11' = @{
            'Name' = 'Back up print queue'
            'Group' = 'PRINT QUEUE MANAGEMENT'
            'Color' = 'Green'
            'Confirm' = 'Back up the current print queue?'
            'ExecuteState' = 'BACKUP_QUEUE'
        }
        '12' = @{
            'Name' = 'Restore print queue'
            'Group' = 'PRINT QUEUE MANAGEMENT'
            'Color' = 'Green'
            'Confirm' = 'Restore this trusted backup? Pending jobs may print again.'
            'ExecuteState' = 'RESTORE_QUEUE'
            'TargetSelection' = @{
                'Title' = 'SELECT PRINT QUEUE BACKUP'
                'DiscoveryState' = 'DISCOVER_QUEUE_BACKUPS'
                'Command' = 'Write-Output'
                'Args' = @{
                    'InputObject' = '@config.QueueBackups'
                }
                'ConfigKey' = 'SelectedBackups'
                'DisplayProperty' = 'Name'
            }
        }
        '13' = @{
            'Name' = 'Back up and clear all spool files'
            'Group' = 'PRINT QUEUE MANAGEMENT'
            'Color' = 'Yellow'
            'Confirm' = 'Back up and clear all pending print jobs?'
            'ExecuteState' = 'CLEAR_QUEUE'
        }

        # --------------------------------------------------
        # CONFIGURATION BACKUP ACTIONS
        # --------------------------------------------------

        '14' = @{
            'Name' = 'Back up printer configuration'
            'Group' = 'CONFIGURATION BACKUP'
            'Color' = 'Green'
            'Confirm' = 'Back up installed printers, drivers and ports?'
            'ExecuteState' = 'BACKUP_CONFIGURATION'
        }
        '15' = @{
            'Name' = 'Restore printer configuration'
            'Group' = 'CONFIGURATION BACKUP'
            'Color' = 'Green'
            'Confirm' = 'Restore the selected printer configuration backup?'
            'ExecuteState' = 'RESTORE_CONFIGURATION'
            'TargetSelection' = @{
                'Title' = 'SELECT PRINTER CONFIGURATION BACKUP'
                'Command' = 'Get-BackupFiles'
                'Args' = @{
                    'Path' = '@config.BackupPath'
                    'Filter' = '@config.ConfigurationBackupFilter'
                    'Prefixes' = '@config.ConfigurationBackupPrefix'
                }
                'ConfigKey' = 'SelectedBackups'
                'DisplayProperty' = 'Name'
            }
        }

        # --------------------------------------------------
        # PRINTER MANAGEMENT ACTIONS
        # --------------------------------------------------

        '16' = @{
            'Name' = 'Reset printer queues'
            'Group' = 'PRINTER MANAGEMENT'
            'Color' = 'Yellow'
            'Confirm' = 'Cancel pending print jobs for the selected printers without backing up the jobs?'
            'ExecuteState' = 'RESET_PRINTER_QUEUES'
            'TargetSelection' = @{
                'Title' = 'SELECT PRINTER'
                'Command' = 'Get-Printer'
                'Args' = @{}
                'ConfigKey' = 'SelectedPrinters'
                'DisplayProperty' = 'Name'
                'AllLabel' = 'ALL printers'
            }
        }
        '17' = @{
            'Name' = 'Remove printers'
            'Group' = 'PRINTER MANAGEMENT'
            'Color' = 'Red'
            'Confirm' = 'Back up the printer configuration and remove the selected printers?'
            'ExecuteState' = 'REMOVE_PRINTERS'
            'TargetSelection' = @{
                'Title' = 'SELECT PRINTER'
                'Command' = 'Get-Printer'
                'Args' = @{}
                'ConfigKey' = 'SelectedPrinters'
                'DisplayProperty' = 'Name'
                'AllLabel' = 'ALL printers'
            }
        }
        '18' = @{
            'Name' = 'Remove unused printer drivers'
            'Group' = 'PRINTER MANAGEMENT'
            'Color' = 'Yellow'
            'Confirm' = 'Back up the printer configuration and remove unused printer drivers?'
            'ExecuteState' = 'REMOVE_DRIVERS'
        }

        # --------------------------------------------------
        # PRINTING SYSTEM RESET ACTIONS
        # --------------------------------------------------

        '19' = @{
            'Name' = 'Reset Printing System'
            'Group' = 'PRINTING SYSTEM RESET'
            'Color' = 'Yellow'
            'Confirm' = 'Back up and clear pending jobs, enable and start the Print Spooler?'
            'ExecuteState' = 'RESET_SYSTEM'
        }
        '20' = @{
            'Name' = 'Full Printer Reset - Remove Printers and Drivers'
            'Group' = 'PRINTING SYSTEM RESET'
            'Color' = 'Red'
            'Confirm' = 'Back up the printing system and remove installed printers, pending jobs and removable drivers?'
            'ExecuteState' = 'FULL_RESET'
        }

        # --------------------------------------------------
        # FILE MANAGEMENT ACTIONS
        # --------------------------------------------------

        '21' = @{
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

        'GET_STATUS' = @{
            'Command' = 'Get-PrinterStatus'
            'Args' = @{
                'Config' = '@config'
                'Detailed' = $true
            }
            'Output' = 'Store'
            'Result' = 'StatusReport'
        }
        'SHOW_STATUS' = @{
            'Command' = 'Show-PrinterStatus'
            'Args' = @{
                'Report' = '@config.StatusReport'
            }
            'Output' = 'Host'
        }
        'SHOW_SERVICE' = @{
            'Command' = 'Get-Service'
            'Args' = @{
                'Name' = '@config.ServiceName'
            }
            'Output' = 'Table'
        }
        'GET_PRINTERS' = @{
            'Command' = 'Get-Printer'
            'Args' = @{}
            'Output' = 'Store'
            'Result' = 'InstalledPrinters'
        }
        'GET_DRIVERS' = @{
            'Command' = 'Get-PrinterDriver'
            'Args' = @{}
            'Output' = 'Store'
            'Result' = 'InstalledDrivers'
        }
        'SHOW_DRIVERS' = @{
            'Command' = 'Get-PrinterDriver'
            'Args' = @{}
            'Output' = 'Table'
        }

        # --------------------------------------------------
        # SELECTED PRINTER STATUS STEPS
        # --------------------------------------------------

        'SHOW_SELECTED_PRINTERS' = @{
            'Command' = 'Write-Output'
            'Args' = @{
                'InputObject' = '@config.SelectedPrinters'
            }
            'Output' = 'List'
        }
        'SHOW_SELECTED_DRIVERS' = @{
            'Command' = 'Get-SelectedPrinterDrivers'
            'Args' = @{
                'Printers' = '@config.SelectedPrinters'
            }
            'Output' = 'Table'
        }
        'GET_SELECTED_JOBS' = @{
            'Command' = 'Get-SelectedPrintJobs'
            'Args' = @{
                'Printers' = '@config.SelectedPrinters'
            }
            'Output' = 'Store'
            'Result' = 'PrintJobs'
        }
        'SHOW_SELECTED_JOBS' = @{
            'Command' = 'Show-SelectedPrintJobs'
            'Args' = @{
                'Printers' = '@config.SelectedPrinters'
                'Jobs' = '@config.PrintJobs'
            }
            'Output' = 'Host'
        }

        # --------------------------------------------------
        # SERVICE STEPS
        # --------------------------------------------------

        'ENABLE_SPOOLER' = @{
            'Command' = 'Set-Service'
            'Args' = @{
                'Name' = '@config.ServiceName'
                'StartupType' = '@config.StartupEnabled'
            }
            'Output' = 'Host'
        }
        'DISABLE_SPOOLER' = @{
            'Command' = 'Set-Service'
            'Args' = @{
                'Name' = '@config.ServiceName'
                'StartupType' = '@config.StartupDisabled'
            }
            'Output' = 'Host'
        }
        'START_SPOOLER' = @{
            'Command' = 'Start-SystemService'
            'Args' = @{
                'Name' = '@config.ServiceName'
                'Timeout' = '@config.ServiceTimeout'
            }
            'Output' = 'Host'
        }
        'STOP_SPOOLER' = @{
            'Command' = 'Stop-SystemService'
            'Args' = @{
                'Name' = '@config.ServiceName'
                'Timeout' = '@config.ServiceTimeout'
            }
            'Output' = 'Host'
        }
        'RESTART_SPOOLER' = @{
            'Command' = 'Restart-SystemService'
            'Args' = @{
                'Name' = '@config.ServiceName'
                'Timeout' = '@config.ServiceTimeout'
            }
            'Output' = 'Host'
        }

        # --------------------------------------------------
        # BACKUP DISCOVERY STEPS
        # --------------------------------------------------

        'GET_QUEUE_BACKUP_PREFIX' = @{
            'Command' = 'Write-Output'
            'Args' = @{
                'InputObject' = '@config.BackupPrefix'
            }
            'Output' = 'Store'
            'Result' = 'BackupPrefixes'
        }
        'GET_QUEUE_RESTORE_PREFIX' = @{
            'Command' = 'Write-Output'
            'Args' = @{
                'InputObject' = '@config.RestorePrefix'
            }
            'Output' = 'Store'
            'Result' = 'BackupPrefixes'
        }
        'GET_QUEUE_BACKUPS' = @{
            'Command' = 'Get-BackupFiles'
            'Args' = @{
                'Path' = '@config.BackupPath'
                'Filter' = '@config.BackupFilter'
                'Prefixes' = '@config.BackupPrefixes'
            }
            'Output' = 'Store'
            'Result' = 'QueueBackups'
        }

        # --------------------------------------------------
        # PRINT QUEUE STEPS
        # --------------------------------------------------

        'BACKUP_QUEUE' = @{
            'Command' = 'Backup-PrintQueue'
            'Args' = @{
                'Config' = '@config'
            }
            'Output' = 'Host'
        }
        'CLEAR_QUEUE' = @{
            'Command' = 'Clear-PrintQueue'
            'Args' = @{
                'Config' = '@config'
            }
            'Output' = 'Host'
        }
        'RESTORE_QUEUE' = @{
            'Command' = 'Restore-PrintQueue'
            'Args' = @{
                'Config' = '@config'
                'Backups' = '@config.SelectedBackups'
            }
            'Output' = 'Host'
        }

        # --------------------------------------------------
        # PRINTER MANAGEMENT STEPS
        # --------------------------------------------------

        'RESET_PRINTER_QUEUES' = @{
            'Command' = 'Reset-PrinterQueues'
            'Args' = @{
                'Printers' = '@config.SelectedPrinters'
            }
            'Output' = 'Host'
        }
        'REMOVE_PRINTERS' = @{
            'Command' = 'Remove-Printers'
            'Args' = @{
                'Printers' = '@config.SelectedPrinters'
            }
            'Output' = 'Host'
        }
        'REMOVE_ALL_PRINTERS' = @{
            'Command' = 'Remove-Printers'
            'Args' = @{
                'Printers' = '@config.InstalledPrinters'
                'RequireAllRemoved' = $true
            }
            'Output' = 'Host'
        }
        'REMOVE_DRIVERS' = @{
            'Command' = 'Remove-UnusedPrinterDrivers'
            'Args' = @{
                'Printers' = '@config.InstalledPrinters'
                'Drivers' = '@config.InstalledDrivers'
            }
            'Output' = 'Host'
        }

        # --------------------------------------------------
        # CONFIGURATION BACKUP STEPS
        # --------------------------------------------------

        'GET_CONFIGURATION_BACKUP_PATH' = @{
            'Command' = 'Get-TimestampedFilePath'
            'Args' = @{
                'Path' = '@config.BackupPath'
                'Prefix' = '@config.ConfigurationBackupPrefix'
                'Extension' = '@config.ConfigurationBackupExtension'
                'TimestampFormat' = '@config.TimestampFormat'
            }
            'Output' = 'Store'
            'Result' = 'ConfigurationBackupDestination'
        }
        'BACKUP_CONFIGURATION' = @{
            'Command' = 'Backup-PrinterConfiguration'
            'Args' = @{
                'PrintBrmPath' = '@config.PrintBrmPath'
                'ServiceName' = '@config.ServiceName'
                'Destination' = '@config.ConfigurationBackupDestination'
            }
            'Output' = 'Host'
        }
        'RESTORE_CONFIGURATION' = @{
            'Command' = 'Restore-PrinterConfiguration'
            'Args' = @{
                'Config' = '@config'
                'Backups' = '@config.SelectedBackups'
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

        'VIEW' = @(
            'SHOW_SERVICE'
        )
        'VIEW_PRINTERS' = @(
            'SHOW_SELECTED_PRINTERS'
        )
        'VIEW_DRIVERS' = @(
            'SHOW_SELECTED_DRIVERS'
        )
        'VIEW_JOBS' = @(
            'GET_SELECTED_JOBS'
            'SHOW_SELECTED_JOBS'
        )
        'VIEW_ALL' = @(
            'SHOW_SELECTED_PRINTERS'
            'SHOW_SELECTED_DRIVERS'
            'GET_SELECTED_JOBS'
            'SHOW_SELECTED_JOBS'
        )

        # --------------------------------------------------
        # SERVICE PIPELINES
        # --------------------------------------------------

        'ENABLE' = @(
            'ENABLE_SPOOLER'
            'START_SPOOLER'
            'GET_STATUS'
            'SHOW_STATUS'
        )
        'DISABLE' = @(
            'STOP_SPOOLER'
            'DISABLE_SPOOLER'
            'GET_STATUS'
            'SHOW_STATUS'
        )
        'START' = @(
            'START_SPOOLER'
            'SHOW_SERVICE'
        )
        'STOP' = @(
            'STOP_SPOOLER'
            'SHOW_SERVICE'
        )
        'RESTART' = @(
            'RESTART_SPOOLER'
            'SHOW_SERVICE'
        )

        # --------------------------------------------------
        # BACKUP DISCOVERY PIPELINES
        # --------------------------------------------------

        'DISCOVER_QUEUE_BACKUPS' = @(
            'GET_QUEUE_BACKUP_PREFIX'
            'GET_QUEUE_RESTORE_PREFIX'
            'GET_QUEUE_BACKUPS'
        )

        # --------------------------------------------------
        # PRINT QUEUE PIPELINES
        # --------------------------------------------------

        'BACKUP_QUEUE' = @(
            'BACKUP_QUEUE'
        )
        'CLEAR_QUEUE' = @(
            'CLEAR_QUEUE'
            'START_SPOOLER'
            'GET_STATUS'
            'SHOW_STATUS'
        )
        'RESTORE_QUEUE' = @(
            'RESTORE_QUEUE'
            'GET_STATUS'
            'SHOW_STATUS'
        )

        # --------------------------------------------------
        # PRINTER MANAGEMENT PIPELINES
        # --------------------------------------------------

        'RESET_PRINTER_QUEUES' = @(
            'RESET_PRINTER_QUEUES'
            'SHOW_SELECTED_PRINTERS'
            'GET_SELECTED_JOBS'
            'SHOW_SELECTED_JOBS'
        )
        'REMOVE_PRINTERS' = @(
            'GET_CONFIGURATION_BACKUP_PATH'
            'BACKUP_CONFIGURATION'
            'REMOVE_PRINTERS'
            'GET_STATUS'
            'SHOW_STATUS'
        )
        'REMOVE_DRIVERS' = @(
            'GET_CONFIGURATION_BACKUP_PATH'
            'BACKUP_CONFIGURATION'
            'GET_PRINTERS'
            'GET_DRIVERS'
            'REMOVE_DRIVERS'
            'SHOW_DRIVERS'
        )

        # --------------------------------------------------
        # CONFIGURATION BACKUP PIPELINES
        # --------------------------------------------------

        'BACKUP_CONFIGURATION' = @(
            'GET_CONFIGURATION_BACKUP_PATH'
            'BACKUP_CONFIGURATION'
        )
        'RESTORE_CONFIGURATION' = @(
            'GET_CONFIGURATION_BACKUP_PATH'
            'BACKUP_CONFIGURATION'
            'RESTORE_CONFIGURATION'
            'GET_STATUS'
            'SHOW_STATUS'
        )

        # --------------------------------------------------
        # PRINTING SYSTEM RESET PIPELINES
        # --------------------------------------------------

        'RESET_SYSTEM' = @(
            'CLEAR_QUEUE'
            'ENABLE_SPOOLER'
            'START_SPOOLER'
            'GET_STATUS'
            'SHOW_STATUS'
        )
        'FULL_RESET' = @(
            'ENABLE_SPOOLER'
            'START_SPOOLER'
            'GET_CONFIGURATION_BACKUP_PATH'
            'BACKUP_CONFIGURATION'
            'CLEAR_QUEUE'
            'GET_PRINTERS'
            'REMOVE_ALL_PRINTERS'
            'GET_PRINTERS'
            'GET_DRIVERS'
            'REMOVE_DRIVERS'
            'RESTART_SPOOLER'
            'GET_STATUS'
            'SHOW_STATUS'
        )

        # --------------------------------------------------
        # FILE MANAGEMENT PIPELINES
        # --------------------------------------------------

        'FOLDER' = @(
            'OPEN_BACKUP_FOLDER'
        )
    }
}
