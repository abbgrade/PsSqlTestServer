function Remove-Instance {

    <#

    .SYNOPSIS
    Removes a test SQL server.

    .DESCRIPTION
    Removes a SQL Server instance created by New-SqlTestInstance, using its provider-specific removal command.
    Azure servers must have Backend = Azure and RemoveServer = True. This marker is metadata, not an authorization
    control. The resource group is not removed.

    .EXAMPLE
    PS> $Instance = New-SqlTestInstance
    PS> $Instance | Remove-SqlTestInstance
    Removes the instance created by this example.
    Illustrative output: the instance is removed; output depends on the selected provider.

    .LINK
    https://abbgrade.github.io/PsSqlTestServer/docs/Remove-SqlTestInstance.html

    #>

    [CmdletBinding( SupportsShouldProcess, PositionalBinding=$false )]
    param (
        # Specifies the server to remove.
        [Parameter( Mandatory, ValueFromPipeline )]
        [ValidateNotNullOrEmpty()]
        $Instance
    )

    process {
        if ( $Instance.Backend -eq 'Azure' -or ( $Instance.ResourceGroupName -and $Instance.ServerName ) ) {
            if ( $Instance.Backend -ne 'Azure' -or $Instance.RemoveServer -isnot [bool] -or -not $Instance.RemoveServer ) {
                Write-Error 'The Azure server was not created by this fixture flow.'
                return
            }
            $Instance | Remove-AzureInstance -WhatIf:$WhatIfPreference
            return
        }

        if ( $Instance.IsDocker ) {
            $Instance | Remove-DockerInstance -WhatIf:$WhatIfPreference
        }

        if ( $Instance.IsLocalDb ) {
            $Instance | Remove-LocalInstance -WhatIf:$WhatIfPreference
        }
    }
}
