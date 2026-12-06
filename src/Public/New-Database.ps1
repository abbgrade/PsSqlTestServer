function New-Database {

    <#

    .SYNOPSIS
    Creates a new database and returns the connection parameters.

    .DESCRIPTION
    Creates a database for temporary use on an existing SQL Server instance with an Azure, LocalDb, or Docker Backend.
    For local databases, supply an instance connection or use -Connected to open one internally. The instance
    connection is returned for later removal. Use -Connected to also open and return a database connection.
    For local databases, Remove-SqlTestDatabase disposes connections opened by this command; a supplied instance
    connection remains open unless its cleanup flag is set. Azure databases use the current Az context and require
    consent through -AllowBillableResources, PSSQLTESTSERVER_ALLOW_BILLABLE_RESOURCES, or the AllowBillableResources property in
    .PsSqlTestServer.settings.json.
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

    .EXAMPLE
    PS> $instance = $null
    PS> $database = $null
    PS> try {
    >>     $instance = New-SqlTestInstance -Backend LocalDb -ErrorAction Stop
    >>     $database = $instance | New-SqlTestDatabase -Connected -ErrorAction Stop
    >>     $database.Connection.State
    >> } finally {
    >>     if ($database) { $database | Remove-SqlTestDatabase -ErrorAction Continue }
    >>     if ($instance) { $instance | Remove-SqlTestInstance -ErrorAction Continue }
    >> }
    Creates a connected LocalDB database without a caller-supplied instance connection, then removes both resources.
    Requires LocalDB and PsSqlLocalDb. Illustrative output: Open.

    .LINK
    https://abbgrade.github.io/PsSqlTestServer/docs/New-SqlTestDatabase.html

    #>

    [CmdletBinding(SupportsShouldProcess)]
    param (
        # Specifies the instance, which must have an Azure, LocalDb, or Docker Backend property.
        [Parameter( Mandatory, ValueFromPipeline )]
        [ValidateNotNullOrEmpty()]
        [PsObject] $Instance,

        # Specifies the open SQL instance connection required for unconnected local databases.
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
        # Require a known backend before choosing the provider.
        if ( $Instance.Backend -notin 'Azure', 'LocalDb', 'Docker' ) {
            Write-Error 'Instance Backend must be Azure, LocalDb, or Docker.'
            return
        }
        $isAzure = $Instance.Backend -eq 'Azure'

        # Validate Azure consent and provider metadata before creating resources.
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
        elseif ( -not $InstanceConnection -and -not $Connected.IsPresent ) {
            # Unconnected local calls must supply their own administrative connection.
            Write-Error 'InstanceConnection is required to create a local database.'
            return
        }

        # Honor WhatIf and confirmation before opening an internal connection.
        if ( -not $PSCmdlet.ShouldProcess($Name, 'Create SQL database') ) {
            return
        }

        # The Azure provider handles creation after the outer confirmation.
        if ( $isAzure ) {
            New-AzureDatabase -Server $Instance -Name $Name -Connected:$Connected -Confirm:$false
            return
        }
        $localInstanceConnection = $InstanceConnection
        $databaseConnection = $null

        try {
            # Only connected creation may open a missing administrative connection.
            if ( $Connected.IsPresent -and -not $localInstanceConnection ) {
                $localInstanceConnection = Connect-TSqlInstance -ConnectionString $Instance.ConnectionString
                if ( -not $localInstanceConnection -or -not ( $localInstanceConnection | Test-TSqlConnection ) ) {
                    Write-Error 'Failed to connect to the SQL instance.'
                    return
                }
            }

            # Project provider metadata onto a writable wrapper without changing the instance.
            $Database = $Instance | Select-Object -Property *
            $Database | Add-Member -NotePropertyName InstanceName -NotePropertyValue $Instance.Name -Force
            $Database | Add-Member -NotePropertyName Name -NotePropertyValue $Name -Force

            # Leave SQL output and errors to the caller's PowerShell preferences.
            Invoke-TSqlCommand "CREATE DATABASE [$Name]" -Connection $localInstanceConnection

            # Retain the administrative connection for later database removal.
            $Database | Add-Member InitialCatalog $Name -Force
            $Database.ConnectionString = New-SqlConnectionString `
                -ConnectionString $Database.ConnectionString `
                -InitialCatalog $Database.InitialCatalog
            $Database | Add-Member -NotePropertyMembers ([ordered]@{
                InstanceConnection = $localInstanceConnection
                DisconnectInstanceConnection = -not $InstanceConnection
            }) -Force

            # A connected fixture also needs a database-specific connection.
            if ( $Connected.IsPresent ) {
                $databaseConnection = Connect-TSqlInstance -ConnectionString $Database.ConnectionString
                if ( -not $databaseConnection -or -not ( $databaseConnection | Test-TSqlConnection ) ) {
                    Write-Error 'Failed to connect database.'
                    return
                }
                $Database | Add-Member Connection $databaseConnection -Force
                $Database | Add-Member DisconnectConnection $true -Force
            }

            # Transfer owned connections to the returned database.
            $databaseConnection = $null
            $localInstanceConnection = $null
            Write-Output $Database
        }
        finally {
            # Caller-supplied instance connections remain the caller's responsibility.
            if ( $InstanceConnection ) { $localInstanceConnection = $null }
            # Connections not transferred to the fixture remain the module's responsibility.
            foreach ( $connection in $databaseConnection, $localInstanceConnection ) {
                if ( $connection ) {
                    try {
                        $connection.Dispose()
                    }
                    catch {
                        # Report the failure without skipping cleanup of the other connection.
                        Write-Error "Failed to dispose a fixture connection: $_" -ErrorAction Continue
                    }
                }
            }
        }
    }
}
