
@{

    # ==================================================
    # TOOL DEFINITION
    # ==================================================

    'TOOL_TYPE' = 'PIPELINE TESTS'
    'DESCRIPTION' = 'Validate tool definitions and all or selected pipeline structures.'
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
        'PipelineSelectionTitle' = 'SELECT PIPELINE TO TEST'
        'PipelineSelectionPrompt' = 'Select an option'
        'PipelineAllLabel' = 'ALL pipelines'
        'SelectedTools' = @()
        'AvailablePipelines' = @()
        'SelectedPipelines' = @()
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
            'Name' = 'Run all pipelines'
            'Color' = 'Green'
            'Confirm' = $null
            'ExecuteState' = 'RUN_TESTS'
            'TargetSelection' = @{
                'Title' = 'SELECT TOOL TO TEST'
                'Command' = 'Write-Output'
                'Args' = @{
                    'InputObject' = '@config.ConstantsModules'
                }
                'ConfigKey' = 'SelectedTools'
                'AllLabel' = 'ALL tools'
            }
        }
        '2' = @{
            'Name' = 'Run selected pipelines'
            'Color' = 'Green'
            'Confirm' = $null
            'ExecuteState' = 'RUN_SELECTED_TESTS'
            'TargetSelection' = @{
                'Title' = 'SELECT TOOL TO TEST'
                'Command' = 'Write-Output'
                'Args' = @{
                    'InputObject' = '@config.ConstantsModules'
                }
                'ConfigKey' = 'SelectedTools'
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
        # PIPELINE SELECTION STEPS
        # --------------------------------------------------

        'GET_PIPELINE_NAMES' = @{
            'Command' = 'Get-TestPipelineNames'
            'Args' = @{
                'Tools' = '@config.SelectedTools'
                'Root' = '@config.Root'
                'RequiredConstants' = '@config.RequiredConstants'
            }
            'Output' = 'Store'
            'Result' = 'AvailablePipelines'
            'StopOnEmpty' = $true
        }
        'SELECT_PIPELINES' = @{
            'Command' = 'Select-ToolTargets'
            'Args' = @{
                'Targets' = '@config.AvailablePipelines'
                'Title' = '@config.PipelineSelectionTitle'
                'Width' = '@config.MenuWidth'
                'Prompt' = '@config.PipelineSelectionPrompt'
                'AllLabel' = '@config.PipelineAllLabel'
            }
            'Output' = 'Store'
            'Result' = 'SelectedPipelines'
            'StopOnEmpty' = $true
        }

        # --------------------------------------------------
        # VALIDATION STEPS
        # --------------------------------------------------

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
        'TEST_SELECTED_PIPELINE_STRUCTURES' = @{
            'Command' = 'Test-PipelineStructures'
            'Args' = @{
                'Tools' = '@config.SelectedTools'
                'Root' = '@config.Root'
                'RequiredConstants' = '@config.RequiredConstants'
                'ComputerName' = '@config.ComputerName'
                'Pipelines' = '@config.SelectedPipelines'
            }
            'Output' = 'Store'
            'Result' = 'TestResults'
        }

        # --------------------------------------------------
        # RESULTS STEPS
        # --------------------------------------------------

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
        'RUN_SELECTED_TESTS' = @(
            'GET_PIPELINE_NAMES'
            'SELECT_PIPELINES'
            'TEST_SELECTED_PIPELINE_STRUCTURES'
            'SHOW_TEST_RESULTS'
            'CHECK_TEST_RESULTS'
        )
    }
}
