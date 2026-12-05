function New-Database {

    <#

    .SYNOPSIS
    Creates a new database and returns the connection parameters.

    .DESCRIPTION
    Creates a database for temporary use on an existing SQL Server instance. Local databases require an instance
    connection, which is returned for later removal. Azure databases use the current Az context and require consent
    through -AllowBillableResources, PSSQLTESTSERVER_ALLOW_BILLABLE_RESOURCES, or the AllowBillableResources
    property in .PsSqlTestServer.settings.json. Use -Connected to also open and return a database connection.
    If an Azure operation fails, resources may remain and incur charges. Check the subscription for resources created
    by this command and remove them when they are no longer needed.

    .EXAMPLE
    PS> $instance = New-SqlTestInstance
    PS> $instanceConnection = $instance | Connect-TSqlInstance
    PS> $database = New-SqlTestDatabase -Instance $instance -InstanceConnection $instanceConnection
    Creates a temporary database on the SQL Server instance.
    Captured output (temporary database and instance names redacted):

    Name             : test-<redacted>
    Version          : 15.0.4382.1
    DataSource       : (LocalDb)\test-<redacted>
    ConnectTimeout   : 30
    InitialCatalog   : test-<redacted>
    ConnectionString : Data Source=(LocalDb)\test-<redacted>;Connect Timeout=30;Integrated Security=True;Initial Catalog=test-<redacted>

    PS> $database | Remove-SqlTestDatabase
    PS> Disconnect-TSqlInstance -Connection $instanceConnection
    PS> $instance | Remove-SqlTestInstance
    Removes the database, closes the instance connection, and removes the server instance.

    .EXAMPLE
    PS> Connect-AzAccount
    PS> $instance = Get-SqlTestAzureInstance
    PS> $database = New-SqlTestDatabase -Instance $instance -AllowBillableResources -Connected
    Creates a billable Azure SQL database on an existing server with an open connection. Requires the Az modules,
    a configured subscription, permission to create databases, and network access to the Azure SQL Server.
    Illustrative output: $database contains the database metadata and an open Connection.
    PS> $database | Remove-SqlTestDatabase
    Closes the database connection and removes the database; the existing server and resource group remain.

    .LINK
    https://abbgrade.github.io/PsSqlTestServer/docs/New-SqlTestDatabase.html

    #>

    [CmdletBinding(SupportsShouldProcess)]
    param (
        # Specifies the instance, to create the database in.
        [Parameter( Mandatory, ValueFromPipeline )]
        [ValidateNotNullOrEmpty()]
        [PsObject] $Instance,

        # Specifies the open SQL instance connection required for local databases.
        [Parameter( ValueFromPipelineByPropertyName )]
        [ValidateNotNullOrEmpty()]
        [Alias('Connection')]
        [Microsoft.Data.SqlClient.SqlConnection] $InstanceConnection,

        # Specifies the name of the database to create.
        [Parameter()]
        [ValidateNotNullOrEmpty()]
        [string] $Name = ( New-DatabaseName ),

        # Specifies whether a SqlClient connection should be created.
        [Parameter()]
        [switch] $Connected,

        # Allows the creation of billable Azure SQL databases.
        [Parameter()]
        [switch] $AllowBillableResources
    )

    process {
        $isAzure = $Instance.Backend -eq 'Azure' -or
        ( $Instance.ResourceGroupName -and $Instance.ServerName -and $Instance.FullyQualifiedDomainName )

        if ( $isAzure ) {
            $consent = Test-AzureConsent -AllowBillableResources:$AllowBillableResources `
                -CallerDirectory $MyInvocation.PSScriptRoot

            if ( -not $consent ) {
                Write-Error 'Creating an Azure SQL database requires -AllowBillableResources or configured consent.'
                return
            }
            if ( -not $Instance.ResourceGroupName -or -not $Instance.ServerName -or -not $Instance.FullyQualifiedDomainName ) {
                Write-Error 'Azure database creation requires server, resource group, and fully qualified domain name metadata.'
                return
            }
        }
        elseif ( -not $InstanceConnection ) {
            Write-Error 'InstanceConnection is required to create a local database.'
            return
        }

        if ( -not $PSCmdlet.ShouldProcess($Name, 'Create SQL database') ) {
            return
        }

        if ( $isAzure ) {
            New-AzureDatabase -Server $Instance -Name $Name -Connected:$Connected -Confirm:$false
            return
        }
        else {
            $Database = $Instance.PsObject.Copy()
            $Database | Add-Member InstanceName $Database.Name
            $Database.Name = $Name

            Invoke-TSqlCommand "CREATE DATABASE [$Name]" -Connection $InstanceConnection

            $Database | Add-Member InitialCatalog $Name
            $Database.ConnectionString = New-SqlConnectionString `
                -ConnectionString $Database.ConnectionString `
                -InitialCatalog $Database.InitialCatalog
            $Database | Add-Member InstanceConnection $InstanceConnection

            if ( $Connected.IsPresent ) {
                $DatabaseConnection = $Database | Connect-TSqlInstance
                if ( $DatabaseConnection | Test-TSqlConnection ) {
                    $Database.Connection = $DatabaseConnection
                }
                else {
                    Write-Error "Failed to connect database."
                }
            }

            Write-Output $Database
        }
    }
}
