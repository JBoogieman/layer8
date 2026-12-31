# Application deployments: who got an app and who didn't, and why. Build-Layer8Reports.ps1 turns this into Rdl\Application deployments.rdl.
@{
    Name        = 'Application deployments'
    Description = 'How many devices installed an application deployment, and each one that did not, with the error in plain words.'
    Help        = @(
        'Pick the deployment at the top. The list has the application deployments to this collection.'
        'Common errors are in plain words. For any other code, look in AppEnforce.log on the device.'
    )
    Parameters  = @(
        @{ Name = 'AssignmentID'; Prompt = 'Deployment'; ValuesQuery = 'ApplicationDeployments\Deployments.sql' }
        @{ Name = 'Filter'; Prompt = 'Show'; Default = 'All'
           Values = @(@('All', 'All devices'), @('Failed', 'Failed only'), @('NotInstalled', 'Not installed yet'), @('InProgress', 'In progress'), @('NotMet', 'Requirements not met'), @('Unknown', 'Unknown')) }
    )
    DataSets    = @(
        @{
            Name  = 'Tiles'
            Query = 'ApplicationDeployments\Tiles.sql'
            Show  = 'Tiles'
            Tiles = @(
                @{ Field = 'InstalledPercent'; Caption = 'Installed (target 95%)'; OfField = 'Devices'; Format = '0.0'; Suffix = '%'; Target = 95; Amber = 85; NoData = 'no devices' }
                @{ Field = 'Failed'; Caption = 'Failed'; Target = 0; Amber = 5; LowerIsBetter = $true
                   Drill = @{ Report = 'Application deployments'; Params = @{ CollID = '=Parameters!CollID.Value'; AssignmentID = '=Parameters!AssignmentID.Value'; Filter = 'Failed' } } }
                @{ Field = 'InProgress'; Caption = 'In progress'; Drill = @{ Self = @{ Filter = 'InProgress' } } }
                @{ Field = 'RequirementsNotMet'; Caption = 'Requirements not met'; Drill = @{ Self = @{ Filter = 'NotMet' } } }
                @{ Field = 'Unknown'; Caption = 'Unknown'; Drill = @{ Self = @{ Filter = 'Unknown' } } }
            )
        }
        @{
            Name      = 'Devices'
            List      = $true
            Query     = 'ApplicationDeployments\Devices.sql'
            Heading   = 'Devices'
            Per       = @{ Field = 'Device'; Rows = 'results'; Of = 'devices' }
            EmptyText = 'No devices match. Either nothing is targeted yet, or no device is in this state.'
            Columns   = @(
                @{ Field = 'Device'; Header = 'Device'; Width = 1.4
                   Drill = @{ Report = 'Device one-pager'; Params = @{ DeviceName = '=Fields!Device.Value' } } }
                @{ Field = 'UserName';       Header = 'User';            Width = 1.2 }
                @{ Field = 'State';          Header = 'State';           Width = 1.1; Tone = @{ Bad = 'Failed'; Warn = 'Requirements not met'; Good = 'Installed' } }
                @{ Field = 'DeploymentType'; Header = 'Deployment type'; Width = 1.5 }
                @{ Field = 'ErrorCode';      Header = 'Error';           Width = 1.0 }
                @{ Field = 'WhatItMeans';    Header = 'What it means';   Width = 3.7 }
            )
        }
    )
}
