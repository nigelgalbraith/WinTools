
@{

    # ==================================================
    # TOOL DEFINITION
    # ==================================================

    'TOOL_TYPE' = 'PIPELINE TESTS'
    'DESCRIPTION' = 'Validate tool definitions and pipeline structures.'
    'CONFIG_PATH' = 'config/TestsConfig.json'
    'CONFIG_DOC' = 'doc/TestsDoc.json'
    'REQUIRES_ADMIN' = $false
    'MODULE' = 'modules/TestUtils.psm1'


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
        'constants_modules' = @{
            'Type' = 'StringArray'
            'Target' = 'ConstantsModules'
        }
    }


    # ==================================================
    # CONFIGURATION CONSTANTS
    # ==================================================

    'CONFIG' = @{
        'SelectedTools' = @()
        'TestResults' = @()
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
            'Name' = 'Run tests'
            'Color' = 'Green'
            'Confirm' = $null
            'ExecuteState' = 'RUN_TESTS'
            'TargetSelection' = @{
                'Title' = 'SELECT TOOL TO TEST'
                'Command' = 'Get-TestTargets'
                'Args' = @{
                    'ConstantsModules' = '@config.ConstantsModules'
                }
                'ConfigKey' = 'SelectedTools'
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
        'TEST_PIPELINE_STRUCTURES' = @{
            'Command' = 'Test-PipelineStructures'
            'Args' = @{
                'Tools' = '@config.SelectedTools'
                'Root' = '@config.Root'
                'RequiredConstants' = '@config.RequiredConstants'
                'ComputerName' = '@config.ComputerName'
            }
            'Output' = 'Store'
            'Result' = 'TestResults'
        }
        'SHOW_TEST_RESULTS' = @{
            'Command' = 'Show-TestResults'
            'Args' = @{
                'Results' = '@config.TestResults'
            }
            'Output' = 'Host'
        }
        'CHECK_TEST_RESULTS' = @{
            'Command' = 'Assert-TestResults'
            'Args' = @{
                'Results' = '@config.TestResults'
            }
            'Output' = 'Discard'
        }
    }


    # ==================================================
    # PIPELINE STATES
    # ==================================================

    'PIPELINE_STATES' = @{
        'RUN_TESTS' = @(
            'TEST_PIPELINE_STRUCTURES'
            'SHOW_TEST_RESULTS'
            'CHECK_TEST_RESULTS'
        )
    }
}
