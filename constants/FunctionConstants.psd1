
@{

    # ==================================================
    # TOOL DEFINITION
    # ==================================================

    'TOOL_TYPE' = 'FUNCTION ANALYSIS UTILITY'
    'DESCRIPTION' = 'Analyse function usage and view function documentation.'
    'CONFIG_PATH' = 'config/FunctionsConfig.json'
    'CONFIG_DOC' = 'doc/FunctionDoc.json'
    'REQUIRES_ADMIN' = $false
    'MODULE' = 'modules/FunctionUtils.psm1'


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
        'modules' = @{
            'Type' = 'StringArray'
            'Target' = 'Modules'
        }
        'module_folder' = @{
            'Type' = 'FolderName'
            'Target' = 'ModuleFolder'
        }
        'check_folders' = @{
            'Type' = 'StringArray'
            'Target' = 'CheckFolders'
        }
        'check_files' = @{
            'Type' = 'StringArray'
            'Target' = 'CheckFiles'
        }
        'source_extensions' = @{
            'Type' = 'StringArray'
            'Target' = 'SourceExtensions'
        }
    }


    # ==================================================
    # CONFIGURATION CONSTANTS
    # ==================================================

    'CONFIG' = @{
        'SelectedModules' = @()
        'ModuleFunctions' = @()
        'FunctionUsage' = @()
        'FunctionDocumentation' = @()
    }


    # ==================================================
    # DEPENDENCIES
    # ==================================================

    'DEPENDENCIES' = @()


    # ==================================================
    # STATUS FUNCTION CONFIGURATION
    # ==================================================

    'STATUS_FN_CONFIG' = $null


    # ==================================================
    # MENU ACTIONS
    # ==================================================

    'ACTIONS' = @{
        '1' = @{
            'Name' = 'Check function usage'
            'Color' = 'Green'
            'Confirm' = $null
            'ExecuteState' = 'CHECK_FUNCTION_USAGE'
            'TargetSelection' = @{
                'Title' = 'SELECT MODULE'
                'Command' = 'Get-FunctionTargets'
                'Args' = @{
                    'Modules' = '@config.Modules'
                }
                'ConfigKey' = 'SelectedModules'
                'DisplayProperty' = 'Name'
                'AllLabel' = 'All'
            }
        }
        '2' = @{
            'Name' = 'View function documentation'
            'Color' = 'White'
            'Confirm' = $null
            'ExecuteState' = 'VIEW_FUNCTION_DOCUMENTATION'
            'TargetSelection' = @{
                'Title' = 'SELECT MODULE'
                'Command' = 'Get-FunctionTargets'
                'Args' = @{
                    'Modules' = '@config.Modules'
                }
                'ConfigKey' = 'SelectedModules'
                'DisplayProperty' = 'Name'
                'AllLabel' = 'All'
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
        # FUNCTION DISCOVERY STEPS
        # --------------------------------------------------

        'LOAD_MODULE_FUNCTIONS' = @{
            'Command' = 'Get-ModuleFunctions'
            'Args' = @{
                'Root' = '@config.Root'
                'ModuleFolder' = '@config.ModuleFolder'
                'Modules' = '@config.SelectedModules'
            }
            'Output' = 'Store'
            'Result' = 'ModuleFunctions'
        }

        # --------------------------------------------------
        # FUNCTION USAGE STEPS
        # --------------------------------------------------

        'SCAN_FUNCTION_USAGE' = @{
            'Command' = 'Get-FunctionUsage'
            'Args' = @{
                'Root' = '@config.Root'
                'ModuleFolder' = '@config.ModuleFolder'
                'Functions' = '@config.ModuleFunctions'
                'CheckFolders' = '@config.CheckFolders'
                'CheckFiles' = '@config.CheckFiles'
                'SourceExtensions' = '@config.SourceExtensions'
            }
            'Output' = 'Store'
            'Result' = 'FunctionUsage'
        }
        'SHOW_FUNCTION_USAGE' = @{
            'Command' = 'Show-FunctionUsage'
            'Args' = @{
                'Results' = '@config.FunctionUsage'
            }
            'Output' = 'Host'
        }

        # --------------------------------------------------
        # FUNCTION DOCUMENTATION STEPS
        # --------------------------------------------------

        'LOAD_FUNCTION_DOCUMENTATION' = @{
            'Command' = 'Get-FunctionDocumentation'
            'Args' = @{
                'Functions' = '@config.ModuleFunctions'
            }
            'Output' = 'Store'
            'Result' = 'FunctionDocumentation'
        }
        'SHOW_FUNCTION_DOCUMENTATION' = @{
            'Command' = 'Show-FunctionDocumentation'
            'Args' = @{
                'Results' = '@config.FunctionDocumentation'
            }
            'Output' = 'Host'
        }
    }


    # ==================================================
    # PIPELINE STATES
    # ==================================================

    'PIPELINE_STATES' = @{

        # --------------------------------------------------
        # FUNCTION USAGE PIPELINES
        # --------------------------------------------------

        'CHECK_FUNCTION_USAGE' = @(
            'LOAD_MODULE_FUNCTIONS'
            'SCAN_FUNCTION_USAGE'
            'SHOW_FUNCTION_USAGE'
        )

        # --------------------------------------------------
        # FUNCTION DOCUMENTATION PIPELINES
        # --------------------------------------------------

        'VIEW_FUNCTION_DOCUMENTATION' = @(
            'LOAD_MODULE_FUNCTIONS'
            'LOAD_FUNCTION_DOCUMENTATION'
            'SHOW_FUNCTION_DOCUMENTATION'
        )
    }
}
