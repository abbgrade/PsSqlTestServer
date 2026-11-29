function Remove-Database {

    <#

    .SYNOPSIS
    Removes a database.

    .DESCRIPTION
    Removes a database returned by New-SqlTestDatabase. Local databases require the instance connection;
    Azure databases use their server and resource group metadata. An owned database connection is closed
    before removal, but the separate instance connection remains open. Azure server resources are not removed.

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
        [Microsoft.Data.SqlClient.SqlConnection] $InstanceConnection
    )

    process {
        $database = if ( $MyInvocation.ExpectingInput ) { $_ }
        $isAzure = $database.Backend -eq 'Azure' -or
            ( $database.ResourceGroupName -and $database.ServerName )

        if ( $isAzure ) {
            if ( -not $database.ResourceGroupName -or -not $database.ServerName ) {
                Write-Error 'Azure database removal requires server and resource group metadata.'
                return
            }
        }
        elseif ( -not $InstanceConnection ) {
            Write-Error 'InstanceConnection is required to remove a local database.'
            return
        }

        if ( -not $PSCmdlet.ShouldProcess($Name, 'Remove SQL database') ) {
            return
        }

        if ( $database.Connection -and -not [object]::ReferenceEquals($database.Connection, $InstanceConnection) ) {
            Write-Verbose "Closing the connection to database '$Name'."
            $database.Connection.Close()
        }

        if ( $isAzure ) {
            Write-Verbose "Removing Azure SQL database '$Name' from server '$($database.ServerName)' in resource group '$($database.ResourceGroupName)'."
            Remove-AzureDatabase -ResourceGroupName $database.ResourceGroupName `
                -ServerName $database.ServerName -DatabaseName $Name -Confirm:$false
        }
        else {
            Write-Verbose "Removing local database '$Name' from instance '$($InstanceConnection.DataSource)'."
            Invoke-TSqlCommand 'USE [master];' -Connection $InstanceConnection
            Invoke-TSqlCommand "ALTER DATABASE [$Name] SET SINGLE_USER WITH ROLLBACK IMMEDIATE" -Connection $InstanceConnection
            Invoke-TSqlCommand "DROP DATABASE [$Name]" -Connection $InstanceConnection
        }
    }
}
