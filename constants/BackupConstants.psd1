@{

    # ==================================================
    # TOOL DEFINITION
    # ==================================================

    'TOOL_TYPE' = 'BACKUP UTILITY'
    'DESCRIPTION' = 'Copy folders and files and create ZIP archives.'
    'CONFIG_PATH' = 'config/BackupConfig.json'
    'CONFIG_DOC' = 'doc/BackupDoc.json'
    'REQUIRES_ADMIN' = $false
    'MODULE' = 'modules/BackupUtils.psm1'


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
        'robocopy_options' = @{
            'Type' = 'StringArray'
            'Target' = 'RobocopyOptions'
        }
        'jobs' = @{
            'Type' = 'Object'
            'Target' = 'Jobs'
        }
    }


    # ==================================================
    # CONFIGURATION CONSTANTS
    # ==================================================

    'CONFIG' = @{
        'ConfirmPrompt' = 'Type Y to continue'
        'ConfirmResponse' = 'Y'
        'SelectedJobs' = @()
        'BackupItems' = @()
        'FolderResults' = @()
        'FileResults' = @()
        'ArchiveResults' = @()
    }


    # ==================================================
    # DEPENDENCIES
    # ==================================================

    'DEPENDENCIES' = @(
        'robocopy.exe'
        'Copy-Item'
    )


    # ==================================================
    # STATUS FUNCTION CONFIGURATION
    # ==================================================

    'STATUS_FN_CONFIG' = @{
        'Command' = 'Get-BackupStatus'
        'Args' = @{
            'Jobs' = '@config.Jobs'
        }
    }


    # ==================================================
    # MENU ACTIONS
    # ==================================================

    'ACTIONS' = @{
        '1' = @{
            'Name' = 'Copy folders'
            'Color' = 'Green'
            'Confirm' = 'Copy folders for the selected jobs?'
            'ExecuteState' = 'COPY_FOLDERS'
            'TargetSelection' = @{
                'Title' = 'SELECT BACKUP JOB'
                'Command' = 'Get-BackupJobs'
                'Args' = @{
                    'Jobs' = '@config.Jobs'
                }
                'ConfigKey' = 'SelectedJobs'
                'DisplayProperty' = 'Name'
                'AllLabel' = 'ALL jobs'
            }
        }
        '2' = @{
            'Name' = 'Copy files'
            'Color' = 'Green'
            'Confirm' = 'Copy individual files for the selected jobs?'
            'ExecuteState' = 'COPY_FILES'
            'TargetSelection' = @{
                'Title' = 'SELECT BACKUP JOB'
                'Command' = 'Get-BackupJobs'
                'Args' = @{
                    'Jobs' = '@config.Jobs'
                }
                'ConfigKey' = 'SelectedJobs'
                'DisplayProperty' = 'Name'
                'AllLabel' = 'ALL jobs'
            }
        }
        '3' = @{
            'Name' = 'Create ZIP archives'
            'Color' = 'Green'
            'Confirm' = 'Create ZIP archives for the selected jobs?'
            'ExecuteState' = 'CREATE_ZIP'
            'TargetSelection' = @{
                'Title' = 'SELECT BACKUP JOB'
                'Command' = 'Get-BackupJobs'
                'Args' = @{
                    'Jobs' = '@config.Jobs'
                }
                'ConfigKey' = 'SelectedJobs'
                'DisplayProperty' = 'Name'
                'AllLabel' = 'ALL jobs'
            }
        }
        '4' = @{
            'Name' = 'Run all tasks'
            'Color' = 'Green'
            'Confirm' = 'Run all backup tasks for the selected jobs?'
            'ExecuteState' = 'ALL_TASKS'
            'TargetSelection' = @{
                'Title' = 'SELECT BACKUP JOB'
                'Command' = 'Get-BackupJobs'
                'Args' = @{
                    'Jobs' = '@config.Jobs'
                }
                'ConfigKey' = 'SelectedJobs'
                'DisplayProperty' = 'Name'
                'AllLabel' = 'ALL jobs'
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
        # BACKUP ITEM RETRIEVAL STEPS
        # --------------------------------------------------

        'GET_BACKUP_FOLDERS' = @{
            'Command' = 'Get-BackupFolders'
            'Args' = @{
                'Jobs' = '@config.SelectedJobs'
            }
            'Output' = 'Store'
            'Result' = 'BackupItems'
        }
        'GET_BACKUP_FILES' = @{
            'Command' = 'Get-BackupFiles'
            'Args' = @{
                'Jobs' = '@config.SelectedJobs'
            }
            'Output' = 'Store'
            'Result' = 'BackupItems'
        }
        'GET_BACKUP_ARCHIVES' = @{
            'Command' = 'Get-BackupArchives'
            'Args' = @{
                'Jobs' = '@config.SelectedJobs'
            }
            'Output' = 'Store'
            'Result' = 'BackupItems'
        }

        # --------------------------------------------------
        # VALIDATION STEPS
        # --------------------------------------------------

        'VALIDATE_BACKUP_FOLDERS' = @{
            'Command' = 'Test-BackupFolders'
            'Args' = @{
                'Items' = '@config.BackupItems'
                'Options' = '@config.RobocopyOptions'
            }
            'Output' = 'Discard'
        }
        'VALIDATE_BACKUP_FILES' = @{
            'Command' = 'Test-BackupFiles'
            'Args' = @{
                'Items' = '@config.BackupItems'
            }
            'Output' = 'Discard'
        }
        'VALIDATE_BACKUP_ARCHIVES' = @{
            'Command' = 'Test-BackupArchives'
            'Args' = @{
                'Items' = '@config.BackupItems'
            }
            'Output' = 'Discard'
        }

        # --------------------------------------------------
        # DIRECTORY CREATION STEPS
        # --------------------------------------------------

        'CREATE_BACKUP_DIRECTORIES' = @{
            'Command' = 'Initialize-BackupDirectories'
            'Args' = @{
                'Items' = '@config.BackupItems'
            }
            'Output' = 'Discard'
        }

        # --------------------------------------------------
        # COPY STEPS
        # --------------------------------------------------

        'COPY_BACKUP_FOLDERS' = @{
            'Command' = 'Copy-BackupFolders'
            'Args' = @{
                'Items' = '@config.BackupItems'
                'Options' = '@config.RobocopyOptions'
            }
            'Output' = 'Store'
            'Result' = 'FolderResults'
        }
        'COPY_BACKUP_FILES' = @{
            'Command' = 'Copy-BackupFiles'
            'Args' = @{
                'Items' = '@config.BackupItems'
            }
            'Output' = 'Store'
            'Result' = 'FileResults'
        }

        # --------------------------------------------------
        # ARCHIVE CREATION STEPS
        # --------------------------------------------------

        'CREATE_BACKUP_ARCHIVES' = @{
            'Command' = 'New-BackupArchives'
            'Args' = @{
                'Items' = '@config.BackupItems'
            }
            'Output' = 'Store'
            'Result' = 'ArchiveResults'
        }

        # --------------------------------------------------
        # RESULTS STEPS
        # --------------------------------------------------

        'SHOW_BACKUP_RESULTS' = @{
            'Command' = 'Show-BackupResults'
            'Args' = @{
                'FolderResults' = '@config.FolderResults'
                'FileResults' = '@config.FileResults'
                'ArchiveResults' = '@config.ArchiveResults'
            }
            'Output' = 'Host'
        }
    }


    # ==================================================
    # PIPELINE STATES
    # ==================================================

    'PIPELINE_STATES' = @{
        'COPY_FOLDERS' = @(
            'GET_BACKUP_FOLDERS'
            'VALIDATE_BACKUP_FOLDERS'
            'CREATE_BACKUP_DIRECTORIES'
            'COPY_BACKUP_FOLDERS'
            'SHOW_BACKUP_RESULTS'
        )
        'COPY_FILES' = @(
            'GET_BACKUP_FILES'
            'VALIDATE_BACKUP_FILES'
            'CREATE_BACKUP_DIRECTORIES'
            'COPY_BACKUP_FILES'
            'SHOW_BACKUP_RESULTS'
        )
        'CREATE_ZIP' = @(
            'GET_BACKUP_ARCHIVES'
            'VALIDATE_BACKUP_ARCHIVES'
            'CREATE_BACKUP_DIRECTORIES'
            'CREATE_BACKUP_ARCHIVES'
            'SHOW_BACKUP_RESULTS'
        )
        'ALL_TASKS' = @(
            'GET_BACKUP_FOLDERS'
            'VALIDATE_BACKUP_FOLDERS'
            'CREATE_BACKUP_DIRECTORIES'
            'COPY_BACKUP_FOLDERS'
            'GET_BACKUP_FILES'
            'VALIDATE_BACKUP_FILES'
            'CREATE_BACKUP_DIRECTORIES'
            'COPY_BACKUP_FILES'
            'GET_BACKUP_ARCHIVES'
            'VALIDATE_BACKUP_ARCHIVES'
            'CREATE_BACKUP_DIRECTORIES'
            'CREATE_BACKUP_ARCHIVES'
            'SHOW_BACKUP_RESULTS'
        )
    }
}