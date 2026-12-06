function New-AzureDatabase {

    <#

    .SYNOPSIS
    Creates a new Azure SQL Database and returns the connection parameters.

    .DESCRIPTION
    Creates a database for temporary use on an existing Azure SQL Server. Requires Az modules and an authenticated
    Azure context. Use -CreateServer to create a server as well; its subscription is resolved from the test
    subscription settings or the current Azure context when -Subscription is omitted. When creating a server,
    the returned database has a RemoveServer property that allows Remove-SqlTestAzureDatabase to remove the server too.
    The returned database includes Backend = Azure. Use -Name to choose the database name and -Connected to open and
    return a database connection.
    If an error occurs, Azure resources may remain and incur charges. Check the subscription for resources created by
    this command and remove them when they are no longer needed.

    .EXAMPLE
    PS> Connect-AzAccount
    PS> $instance = New-SqlTestAzureInstance -FirewallRule justme
    PS> $database = New-SqlTestAzureDatabase -Server $instance
    Creates a temporary database on the specified Azure SQL Server.
    Captured output (temporary server and database names redacted):

    DatabaseName     : <redacted>
    DataSource       : <redacted>.database.windows.net
    InitialCatalog   : <redacted>
    ConnectTimeout   : 30
    ConnectionString : Data Source=<redacted>.database.windows.net;Connect Timeout=30;Initial Catalog=<redacted>
    PS> $database | Remove-SqlTestAzureDatabase
    PS> $instance | Remove-SqlTestAzureInstance
    Removes the database and the server created for this example.

    .LINK
    https://abbgrade.github.io/PsSqlTestServer/docs/New-SqlTestAzureDatabase.html

    #>

    [CmdletBinding(SupportsShouldProcess, DefaultParameterSetName = 'UseServer')]
    param(
        # Specifies the Azure SQL Server.
        [Parameter( Mandatory, ParameterSetName='UseServer' )]
        [ValidateNotNullOrEmpty()]
        [Alias( 'Instance' )]
        # [Microsoft.Azure.Commands.Sql.Server.Model.AzureSqlServerModel]
        $Server,

        # Specifies the Azure Subscription name.
        [Parameter(ParameterSetName = 'NewServer')]
        [ValidateNotNullOrEmpty()]
        [string] $Subscription,

        # Selects server creation when no subscription is specified.
        [Parameter(ParameterSetName = 'NewServer')]
        [switch] $CreateServer,

        # Specifies the name of the database to create.
        [Parameter(ParameterSetName = 'UseServer')]
        [Parameter(ParameterSetName = 'NewServer')]
        [ValidateNotNullOrEmpty()]
        [string] $Name = ( New-Guid ),

        # Specifies whether a SqlClient connection should be created.
        [Parameter(ParameterSetName = 'UseServer')]
        [Parameter(ParameterSetName = 'NewServer')]
        [switch] $Connected
    )

    switch ( $PSCmdlet.ParameterSetName ) {
        NewServer {
            $newServerParameters = @{ WhatIf = $WhatIfPreference }
            if ( $Subscription ) {
                $newServerParameters.Subscription = $Subscription
            }
            $Server = New-AzureInstance @newServerParameters
            if ( -not $Server ) {
                return
            }
        }
    }

    if ( -not $WhatIfPreference -and -not $PSCmdlet.ShouldProcess($Server.ServerName, 'Create Azure SQL database') ) {
        return
    }

    $Database = New-AzSqlDatabase `
        -DatabaseName $Name `
        -ServerName $Server.ServerName `
        -ResourceGroupName $Server.ResourceGroupName `
        -Edition GeneralPurpose -Vcore 1 -ComputeGeneration Gen5 -ComputeModel Serverless `
        -WhatIf:$WhatIfPreference -Confirm:$false

    if ( -not $Database ) {
        return
    }

    $metadata = [ordered]@{
        DataSource = $Server.FullyQualifiedDomainName
        InitialCatalog = $Database.DatabaseName
        ConnectTimeout = 30
        ConnectionString = New-SqlConnectionString `
            -DataSource $Server.FullyQualifiedDomainName `
            -ConnectTimeout 30 `
            -InitialCatalog $Database.DatabaseName
    }
    if ( $PSCmdlet.ParameterSetName -eq 'NewServer' ) {
        $metadata.RemoveServer = $true
    }
    $Database | Add-Member -NotePropertyMembers $metadata
    $Database | Add-Member Backend Azure -Force

    if ( $Connected.IsPresent ) {
        $accessToken = Get-AzureSqlAccessToken
        if ( -not $accessToken ) {
            Write-Error 'Failed to acquire an Azure SQL access token.'
            return
        }

        $DatabaseConnection = Connect-TSqlInstance `
            -ConnectionString $Database.ConnectionString `
            -AccessToken $accessToken
        if ( -not $DatabaseConnection -or -not ( $DatabaseConnection | Test-TSqlConnection ) ) {
            Write-Error "Failed to connect Azure SQL database '$($Database.DatabaseName)'."
            return
        }
        $Database | Add-Member Connection $DatabaseConnection
    }

    $Database | Write-Output
}
