@{
    # ==================================================
    # TOOL DEFINITION
    # ==================================================

    'TOOL_TYPE' = 'FILE MANAGEMENT'
    'DESCRIPTION' = 'Copy files and remove duplicate files.'
    'CONFIG_PATH' = 'config/FileManagementConfig.json'
    'CONFIG_DOC' = 'doc/FileManagementDoc.json'
    'REQUIRES_ADMIN' = $false
    'MODULE' = $null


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
        'DuplicateRemovalTool' = 'applications/DuplicateRemovalTool/DuplicateRemovalTool.bat'
        'FileCopyTool' = 'applications/FileCopyTool/FileCopyTool.bat'
    }


    # ==================================================
    # DEPENDENCIES
    # ==================================================

    'DEPENDENCIES' = @(
        'Start-Process'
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
            'Name' = 'Duplicate removal tool'
            'Color' = 'Green'
            'Confirm' = $null
            'ExecuteState' = 'DUPLICATE_REMOVAL'
        }
        '2' = @{
            'Name' = 'File copy tool'
            'Color' = 'Green'
            'Confirm' = $null
            'ExecuteState' = 'FILE_COPY'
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
        'OPEN_FILE_COPY_TOOL' = @{
            'Command' = 'Start-Process'
            'Args' = @{
                'FilePath' = '@config.FileCopyTool'
                'WindowStyle' = 'Minimized'
                'Wait' = $true
            }
            'Output' = 'Discard'
        }
        'OPEN_DUPLICATE_REMOVAL_TOOL' = @{
            'Command' = 'Start-Process'
            'Args' = @{
                'FilePath' = '@config.DuplicateRemovalTool'
                'WindowStyle' = 'Minimized'
                'Wait' = $true
            }
            'Output' = 'Discard'
        }
    }


    # ==================================================
    # PIPELINE STATES
    # ==================================================

    'PIPELINE_STATES' = @{
        'FILE_COPY' = @(
            'OPEN_FILE_COPY_TOOL'
        )
        'DUPLICATE_REMOVAL' = @(
            'OPEN_DUPLICATE_REMOVAL_TOOL'
        )
    }
}