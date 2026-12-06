function Remove-Database {

    <#

    .SYNOPSIS
    Removes a database.

    .DESCRIPTION
    Removes a database returned by New-SqlTestDatabase. Local databases require the instance connection;
    Azure databases are identified by their Backend and use their server and resource group metadata. The database
    connection is closed before removal.
    A Connection matching the effective InstanceConnection is not closed as a database connection. The instance
    connection is disposed after removal when its cleanup flag is set. Explicit connection parameters override piped
    values, which are not separately tracked. Piped cleanup flags apply to the effective connections, including overrides.
    Do not replace a fixture's module-owned InstanceConnection or Connection. Azure server resources are not removed.

    .EXAMPLE
    PS> $instance = New-SqlTestInstance
    PS> $instanceConnection = $instance | Connect-TSqlInstance
    PS> $database = New-SqlTestDatabase -Instance $instance -InstanceConnection $instanceConnection
    PS> $database | Remove-SqlTestDatabase
    Removes the database created for this example.
    Illustrative output: the database is dropped; output depends on the SQL client module version.
    PS> Disconnect-TSqlInstance -Connection $instanceConnection
    PS> $instance | Remove-SqlTestInstance
    Closes the connection and removes the server instance. Provider availability varies by environment.

    .LINK
    https://abbgrade.github.io/PsSqlTestServer/docs/Remove-SqlTestDatabase.html

    #>

    [CmdletBinding(SupportsShouldProcess)]
    param (
        # Specifies the database name, or accepts the InitialCatalog property from the pipeline.
        [Parameter( Mandatory, ValueFromPipelineByPropertyName )]
        [ValidateNotNullOrEmpty()]
        [Alias('InitialCatalog')]
        [string] $Name,

        # Specifies the open instance connection required for local databases.
        [Parameter( ValueFromPipelineByPropertyName )]
        [ValidateNotNullOrEmpty()]
        [Microsoft.Data.SqlClient.SqlConnection] $InstanceConnection,

        # Specifies the database backend.
        [Parameter( ValueFromPipelineByPropertyName )]
        [string] $Backend,

        # Specifies the Azure resource group.
        [Parameter( ValueFromPipelineByPropertyName )]
        [string] $ResourceGroupName,

        # Specifies the Azure SQL server.
        [Parameter( ValueFromPipelineByPropertyName )]
        [string] $ServerName,

        # Specifies a connection to the database.
        [Parameter( ValueFromPipelineByPropertyName )]
        [Microsoft.Data.SqlClient.SqlConnection] $Connection,

        # Specifies whether to dispose the fixture instance connection after removal.
        [Parameter( ValueFromPipelineByPropertyName )]
        [bool] $DisconnectInstanceConnection,

        # Specifies whether to dispose the database connection instead of only closing it.
        [Parameter( ValueFromPipelineByPropertyName )]
        [bool] $DisconnectConnection
    )

    process {
        $isAzure = $Backend -eq 'Azure'

        # Validate provider-specific removal inputs before touching connections.
        if ( $isAzure ) {
            if ( -not $ResourceGroupName -or -not $ServerName ) {
                Write-Error 'Azure database removal requires server and resource group metadata.'
                return
            }
        }
        elseif ( -not $InstanceConnection ) {
            Write-Error 'InstanceConnection is required to remove a local database.'
            return
        }

        # Honor WhatIf and confirmation before closing connections or removing resources.
        if ( -not $PSCmdlet.ShouldProcess($Name, 'Remove SQL database') ) {
            return
        }

        try {
            # Do not close the instance connection as a database connection.
            if ( $Connection -and -not [object]::ReferenceEquals($InstanceConnection, $Connection) ) {
                Write-Verbose "Closing the connection to database '$Name'."
                if ( $DisconnectConnection ) {
                    $Connection.Dispose()
                }
                else {
                    $Connection.Close()
                }
            }

            # Azure removal leaves the server and resource group intact.
            if ( $isAzure ) {
                Write-Verbose "Removing Azure SQL database '$Name' from server '$($ServerName)' in resource group '$($ResourceGroupName)'."
                Remove-AzureDatabase -ResourceGroupName $ResourceGroupName `
                    -ServerName $ServerName -DatabaseName $Name -Confirm:$false
            }
            else {
                # Switch to master and disconnect database users before dropping it.
                Write-Verbose "Removing local database '$Name' from instance '$($InstanceConnection.DataSource)'."
                Invoke-TSqlCommand 'USE [master];' -Connection $InstanceConnection
                Invoke-TSqlCommand "ALTER DATABASE [$Name] SET SINGLE_USER WITH ROLLBACK IMMEDIATE" -Connection $InstanceConnection
                Invoke-TSqlCommand "DROP DATABASE [$Name]" -Connection $InstanceConnection
            }
        }
        finally {
            # Apply the instance cleanup flag even when removal fails.
            if ( $InstanceConnection -and $DisconnectInstanceConnection ) {
                $InstanceConnection.Dispose()
            }
        }
    }
}
