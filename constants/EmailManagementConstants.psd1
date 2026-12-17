@{
    # ==================================================
    # TOOL DEFINITION
    # ==================================================

    'TOOL_TYPE' = 'EMAIL MANAGEMENT'
    'DESCRIPTION' = 'Migrate Outlook emails between mail accounts.'
    'CONFIG_PATH' = 'config/EmailManagementConfig.json'
    'CONFIG_DOC' = 'doc/EmailManagementDoc.json'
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
        'OutlookMigrationTool' = 'applications/OutlookMigrationTool/OutlookMigrationTool.bat'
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
            'Name' = 'Outlook migration tool'
            'Color' = 'Green'
            'Confirm' = $null
            'ExecuteState' = 'OUTLOOK_MIGRATION'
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
        'OPEN_OUTLOOK_MIGRATION_TOOL' = @{
            'Command' = 'Start-Process'
            'Args' = @{
                'FilePath' = '@config.OutlookMigrationTool'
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
        'OUTLOOK_MIGRATION' = @(
            'OPEN_OUTLOOK_MIGRATION_TOOL'
        )
    }
}