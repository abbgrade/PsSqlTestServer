#Requires -Modules @{ ModuleName='Pester'; ModuleVersion='5.0.0' }

Describe New-AzureDatabase -Tag Azure {

    BeforeDiscovery {
        # PsSqlClient bundles an older Azure.Identity. Az.Accounts must load first, otherwise token acquisition fails.
        if ( Get-Module Az.Accounts -ListAvailable ) {
            Import-Module Az.Accounts
        }
        Import-Module $PSScriptRoot\..\src\PsSqlTestServer.psd1 -ErrorAction Stop
    }

    Context UnitTests -Tag UnitTest {
        It 'creates a server using the configured subscription when requested' {
            # Arrange
            Mock New-AzureInstance {
                [pscustomobject]@{
                    ServerName = 'test-server'
                    ResourceGroupName = 'PsSqlTestServer'
                    FullyQualifiedDomainName = 'server.example.com'
                }
            } -ModuleName PsSqlTestServer
            Mock New-AzSqlDatabase { [pscustomobject]@{ DatabaseName = 'test-database' } } -ModuleName PsSqlTestServer

            # Act
            $database = New-SqlTestAzureDatabase -CreateServer

            # Assert
            $database.Backend | Should -Be 'Azure'
            $database.RemoveServer | Should -BeTrue
            Should -Invoke New-AzureInstance -ModuleName PsSqlTestServer -Times 1 -Exactly -ParameterFilter {
                -not $Subscription
            }
        }

        It 'forwards an explicitly specified subscription when creating a server' {
            # Arrange
            Mock New-AzureInstance {
                [pscustomobject]@{
                    ServerName = 'test-server'
                    ResourceGroupName = 'PsSqlTestServer'
                    FullyQualifiedDomainName = 'server.example.com'
                }
            } -ModuleName PsSqlTestServer
            Mock New-AzSqlDatabase { [pscustomobject]@{ DatabaseName = 'test-database' } } -ModuleName PsSqlTestServer

            # Act
            $database = New-SqlTestAzureDatabase -Subscription 'explicit-subscription'

            # Assert
            $database.RemoveServer | Should -BeTrue
            Should -Invoke New-AzureInstance -ModuleName PsSqlTestServer -Times 1 -Exactly -ParameterFilter {
                $Subscription -eq 'explicit-subscription'
            }
        }

        It 'still requires an explicit server creation choice when no parameters are supplied' {
            # Arrange
            Mock New-AzSqlDatabase {} -ModuleName PsSqlTestServer

            # Act
            $action = { New-SqlTestAzureDatabase }

            # Assert
            $action | Should -Throw
            Should -Invoke New-AzSqlDatabase -ModuleName PsSqlTestServer -Times 0
        }

        It 'returns a connection string with the database catalog' {
            # Arrange
            Mock New-AzSqlDatabase {
                [pscustomobject]@{
                    DatabaseName = $DatabaseName
                    ResourceGroupName = 'PsSqlTestServer'
                    ServerName = 'test-server'
                }
            } -ModuleName PsSqlTestServer
            $server = [pscustomobject]@{
                ServerName = 'test-server'
                ResourceGroupName = 'PsSqlTestServer'
                FullyQualifiedDomainName = 'server.example.com'
            }

            # Act
            $database = New-SqlTestAzureDatabase -Server $server -Name 'named-database'

            # Assert
            $database.Backend | Should -Be 'Azure'
            $database.DataSource | Should -Be 'server.example.com'
            $database.InitialCatalog | Should -Be 'named-database'
            $database.ConnectTimeout | Should -Be 30
            $database.ConnectionString | Should -Be 'Data Source=server.example.com;Connect Timeout=30;Initial Catalog=named-database'
            Should -Invoke New-AzSqlDatabase -ModuleName PsSqlTestServer -Times 1 -Exactly -ParameterFilter {
                $DatabaseName -eq 'named-database'
            }
        }

        It 'creates a connected database using the existing SQL client connection command' {
            # Arrange
            Mock New-AzSqlDatabase {
                [pscustomobject]@{
                    DatabaseName = 'test-database'
                    ResourceGroupName = 'PsSqlTestServer'
                    ServerName = 'test-server'
                }
            } -ModuleName PsSqlTestServer
            Mock Get-AzureSqlAccessToken { 'test-token' } -ModuleName PsSqlTestServer
            $databaseConnection = [Microsoft.Data.SqlClient.SqlConnection]::new()
            Mock Connect-TSqlInstance { $databaseConnection } -ModuleName PsSqlTestServer
            Mock Test-TSqlConnection { $true } -ModuleName PsSqlTestServer
            $server = [pscustomobject]@{
                ServerName = 'test-server'
                ResourceGroupName = 'PsSqlTestServer'
                FullyQualifiedDomainName = 'server.example.com'
            }

            # Act
            $database = New-SqlTestAzureDatabase -Server $server -Connected

            # Assert
            $database.Connection | Should -Be $databaseConnection
            Should -Invoke Get-AzureSqlAccessToken -ModuleName PsSqlTestServer -Times 1 -Exactly
            Should -Invoke Connect-TSqlInstance -ModuleName PsSqlTestServer -Times 1 -Exactly -ParameterFilter {
                $AccessToken -eq 'test-token'
            }
        }

        It 'uses the Azure SQL scoped token from the current context' {
            # Arrange
            Mock New-AzSqlDatabase { [pscustomobject]@{ DatabaseName = 'test-database' } } -ModuleName PsSqlTestServer
            Mock Get-AzAccessToken {
                [pscustomobject]@{ Token = ConvertTo-SecureString 'test-token' -AsPlainText -Force }
            } -ModuleName PsSqlTestServer
            $databaseConnection = [Microsoft.Data.SqlClient.SqlConnection]::new()
            Mock Connect-TSqlInstance { $databaseConnection } -ModuleName PsSqlTestServer
            Mock Test-TSqlConnection { $true } -ModuleName PsSqlTestServer
            $server = [pscustomobject]@{
                ServerName = 'test-server'
                ResourceGroupName = 'test-group'
                FullyQualifiedDomainName = 'server.example.com'
            }

            # Act
            $database = New-SqlTestAzureDatabase -Server $server -Connected

            # Assert
            $database.Connection | Should -Be $databaseConnection
            Should -Invoke Get-AzAccessToken -ModuleName PsSqlTestServer -Times 1 -Exactly -ParameterFilter {
                $ResourceUrl -eq 'https://database.windows.net/'
            }
            Should -Invoke Connect-TSqlInstance -ModuleName PsSqlTestServer -Times 1 -Exactly -ParameterFilter {
                $AccessToken -eq 'test-token'
            }
        }

        It 'leaves the database when token acquisition returns no token' {
            # Arrange
            Mock New-AzSqlDatabase { [pscustomobject]@{ DatabaseName = 'test-database' } } -ModuleName PsSqlTestServer
            Mock Get-AzAccessToken { [pscustomobject]@{ Token = $null } } -ModuleName PsSqlTestServer
            Mock Connect-TSqlInstance {} -ModuleName PsSqlTestServer
            Mock Remove-AzSqlDatabase {} -ModuleName PsSqlTestServer
            $server = [pscustomobject]@{
                ServerName = 'test-server'
                ResourceGroupName = 'test-group'
                FullyQualifiedDomainName = 'server.example.com'
            }
            $errors = @()

            # Act
            $database = New-SqlTestAzureDatabase -Server $server -Connected -ErrorAction Continue -ErrorVariable errors

            # Assert
            $database | Should -BeNullOrEmpty
            $errors[0] | Should -BeLike '*Failed to acquire an Azure SQL access token*'
            Should -Invoke Connect-TSqlInstance -ModuleName PsSqlTestServer -Times 0 -Exactly
            Should -Invoke Remove-AzSqlDatabase -ModuleName PsSqlTestServer -Times 0 -Exactly
        }

        It 'leaves the database when connected setup fails' {
            # Arrange
            Mock New-AzSqlDatabase {
                [pscustomobject]@{
                    DatabaseName = 'test-database'
                    ResourceGroupName = 'PsSqlTestServer'
                    ServerName = 'test-server'
                }
            } -ModuleName PsSqlTestServer
            Mock Get-AzureSqlAccessToken { throw 'Token acquisition failed' } -ModuleName PsSqlTestServer
            Mock Connect-TSqlInstance {} -ModuleName PsSqlTestServer
            Mock Remove-AzSqlDatabase {} -ModuleName PsSqlTestServer
            $server = [pscustomobject]@{
                ServerName = 'test-server'
                ResourceGroupName = 'PsSqlTestServer'
                FullyQualifiedDomainName = 'server.example.com'
            }

            # Act
            $action = { New-SqlTestAzureDatabase -Server $server -Connected -ErrorAction Stop }

            # Assert
            $action | Should -Throw '*Token acquisition failed*'
            Should -Invoke Get-AzureSqlAccessToken -ModuleName PsSqlTestServer -Times 1 -Exactly
            Should -Invoke Remove-AzSqlDatabase -ModuleName PsSqlTestServer -Times 0 -Exactly
        }

        It 'leaves the database after a non-terminating connection error' {
            # Arrange
            Mock New-AzSqlDatabase {
                [pscustomobject]@{ DatabaseName = 'test-database' }
            } -ModuleName PsSqlTestServer
            Mock Get-AzureSqlAccessToken { 'test-token' } -ModuleName PsSqlTestServer
            Mock Connect-TSqlInstance { Write-Error 'Connection failed' } -ModuleName PsSqlTestServer
            Mock Remove-AzSqlDatabase {} -ModuleName PsSqlTestServer
            $server = [pscustomobject]@{
                ServerName = 'test-server'
                ResourceGroupName = 'test-group'
                FullyQualifiedDomainName = 'server.example.com'
            }
            $errors = @()

            # Act
            $database = New-SqlTestAzureDatabase -Server $server -Connected -ErrorAction Continue -ErrorVariable errors

            # Assert
            $database | Should -BeNullOrEmpty
            $errors | Should -Not -BeNullOrEmpty
            $errors[0] | Should -BeLike '*Connection failed*'
            Should -Invoke Remove-AzSqlDatabase -ModuleName PsSqlTestServer -Times 0 -Exactly
        }

        It 'skips connection and leaves the database after a non-terminating token error' {
            # Arrange
            Mock New-AzSqlDatabase { [pscustomobject]@{ DatabaseName = 'test-database' } } -ModuleName PsSqlTestServer
            Mock Get-AzureSqlAccessToken { Write-Error 'Token acquisition failed' } -ModuleName PsSqlTestServer
            Mock Connect-TSqlInstance {} -ModuleName PsSqlTestServer
            Mock Remove-AzSqlDatabase {} -ModuleName PsSqlTestServer
            $server = [pscustomobject]@{
                ServerName = 'test-server'
                ResourceGroupName = 'test-group'
                FullyQualifiedDomainName = 'server.example.com'
            }
            $errors = @()

            # Act
            $database = New-SqlTestAzureDatabase -Server $server -Connected -ErrorAction Continue -ErrorVariable errors

            # Assert
            $database | Should -BeNullOrEmpty
            $errors[0] | Should -BeLike '*Token acquisition failed*'
            Should -Invoke Connect-TSqlInstance -ModuleName PsSqlTestServer -Times 0 -Exactly
            Should -Invoke Remove-AzSqlDatabase -ModuleName PsSqlTestServer -Times 0 -Exactly
        }

        It 'propagates a terminating setup error when Continue is requested' {
            # Arrange
            Mock New-AzSqlDatabase { [pscustomobject]@{ DatabaseName = 'test-database' } } -ModuleName PsSqlTestServer
            Mock Get-AzureSqlAccessToken { throw 'Token acquisition failed' } -ModuleName PsSqlTestServer
            Mock Remove-AzSqlDatabase {} -ModuleName PsSqlTestServer
            $server = [pscustomobject]@{
                ServerName = 'test-server'
                ResourceGroupName = 'test-group'
                FullyQualifiedDomainName = 'server.example.com'
            }
            # Act
            $action = { New-SqlTestAzureDatabase -Server $server -Connected -ErrorAction Continue }

            # Assert
            $action | Should -Throw '*Token acquisition failed*'
            Should -Invoke Remove-AzSqlDatabase -ModuleName PsSqlTestServer -Times 0 -Exactly
        }

        It 'leaves the database if metadata setup fails' {
            # Arrange
            Mock New-AzSqlDatabase {
                [pscustomobject]@{
                    DatabaseName = 'test-database'
                    DataSource = 'existing-value'
                }
            } -ModuleName PsSqlTestServer
            Mock Remove-AzSqlDatabase {} -ModuleName PsSqlTestServer
            $server = [pscustomobject]@{
                ServerName = 'test-server'
                ResourceGroupName = 'test-group'
                FullyQualifiedDomainName = 'server.example.com'
            }

            # Act
            $action = { New-SqlTestAzureDatabase -Server $server -ErrorAction Stop }

            # Assert
            $action | Should -Throw
            Should -Invoke Remove-AzSqlDatabase -ModuleName PsSqlTestServer -Times 0 -Exactly
        }

        It 'returns the database after a non-terminating metadata error' {
            # Arrange
            Mock New-AzSqlDatabase {
                [pscustomobject]@{ DatabaseName = 'test-database'; DataSource = 'existing-value' }
            } -ModuleName PsSqlTestServer
            Mock Remove-AzSqlDatabase {} -ModuleName PsSqlTestServer
            $server = [pscustomobject]@{
                ServerName = 'test-server'
                ResourceGroupName = 'test-group'
                FullyQualifiedDomainName = 'server.example.com'
            }
            $errors = @()

            # Act
            $database = New-SqlTestAzureDatabase -Server $server -ErrorAction Continue -ErrorVariable errors

            # Assert
            $database.DatabaseName | Should -Be 'test-database'
            $errors | Should -Not -BeNullOrEmpty
            Should -Invoke Remove-AzSqlDatabase -ModuleName PsSqlTestServer -Times 0 -Exactly
        }

        It 'returns the database after a non-terminating connection metadata error' {
            # Arrange
            Mock New-AzSqlDatabase {
                [pscustomobject]@{ DatabaseName = 'test-database'; Connection = 'existing-value' }
            } -ModuleName PsSqlTestServer
            Mock Get-AzureSqlAccessToken { 'test-token' } -ModuleName PsSqlTestServer
            $databaseConnection = [Microsoft.Data.SqlClient.SqlConnection]::new()
            Mock Connect-TSqlInstance { $databaseConnection } -ModuleName PsSqlTestServer
            Mock Test-TSqlConnection { $true } -ModuleName PsSqlTestServer
            Mock Remove-AzSqlDatabase {} -ModuleName PsSqlTestServer
            $server = [pscustomobject]@{
                ServerName = 'test-server'
                ResourceGroupName = 'test-group'
                FullyQualifiedDomainName = 'server.example.com'
            }
            $errors = @()

            # Act
            $database = New-SqlTestAzureDatabase -Server $server -Connected -ErrorAction Continue -ErrorVariable errors

            # Assert
            $database.Connection | Should -Be 'existing-value'
            $errors | Should -Not -BeNullOrEmpty
            Should -Invoke Remove-AzSqlDatabase -ModuleName PsSqlTestServer -Times 0 -Exactly
            $databaseConnection.Dispose()
        }

        It 'leaves its newly created server and database when metadata setup fails' {
            # Arrange
            Mock New-AzureInstance {
                [pscustomobject]@{
                    ServerName = 'test-server'
                    ResourceGroupName = 'test-group'
                    FullyQualifiedDomainName = 'server.example.com'
                }
            } -ModuleName PsSqlTestServer
            Mock New-AzSqlDatabase {
                [pscustomobject]@{ DatabaseName = 'test-database'; DataSource = 'existing-value' }
            } -ModuleName PsSqlTestServer
            Mock Remove-AzSqlDatabase {} -ModuleName PsSqlTestServer
            Mock Remove-AzSqlServer {} -ModuleName PsSqlTestServer

            # Act
            $action = { New-SqlTestAzureDatabase -CreateServer -ErrorAction Stop }

            # Assert
            $action | Should -Throw
            Should -Invoke Remove-AzSqlDatabase -ModuleName PsSqlTestServer -Times 0 -Exactly
            Should -Invoke Remove-AzSqlServer -ModuleName PsSqlTestServer -Times 0 -Exactly
        }

        It 'returns after a non-terminating database creation error' {
            # Arrange
            Mock New-AzSqlDatabase { Write-Error 'Database creation failed' } -ModuleName PsSqlTestServer
            $server = [pscustomobject]@{
                ServerName = 'test-server'
                ResourceGroupName = 'PsSqlTestServer'
                FullyQualifiedDomainName = 'server.example.com'
            }
            $errors = @()

            # Act
            $database = New-SqlTestAzureDatabase -Server $server -ErrorAction SilentlyContinue -ErrorVariable errors

            # Assert
            $database | Should -BeNullOrEmpty
            $errors.Count | Should -Be 1
            $errors[0].ToString() | Should -BeLike '*Database creation failed*'
        }

        It 'passes WhatIf to Azure SQL database creation' {
            # Arrange
            Mock New-AzSqlDatabase {} -ModuleName PsSqlTestServer
            $server = [pscustomobject]@{
                ServerName = 'test-server'
                ResourceGroupName = 'PsSqlTestServer'
                FullyQualifiedDomainName = 'server.example.com'
            }

            # Act
            $database = New-SqlTestAzureDatabase -Server $server -WhatIf

            # Assert
            $database | Should -BeNullOrEmpty
            Should -Invoke New-AzSqlDatabase -ModuleName PsSqlTestServer -Times 1 -Exactly -ParameterFilter {
                $WhatIf -and $Confirm -eq $false
            }
        }
    }

    Context IntegrationTests -Tag IntegrationTest {
        BeforeAll {
            $AzureAvailable = Test-SqlTestAzure
            if ( $AzureAvailable ) {
                . $PSScriptRoot\Helper\Get-TestAzureInstanceParameter.ps1
                $Subscription = (Get-TestAzureInstanceParameter -ErrorAction Stop).Subscription
            }
        }

        Context Instance {
            BeforeAll {
                if ( $AzureAvailable ) {
                    $parameters = Get-TestAzureInstanceParameter -ErrorAction Stop
                    $Instance = New-SqlTestAzureInstance @parameters
                }
            }

            AfterAll {
                if ( $Instance ) {
                    $Instance | Remove-SqlTestAzureInstance
                }
            }

            Context Database {

                BeforeAll {
                    if ( $AzureAvailable ) {
                        $Database = New-SqlTestAzureDatabase -Instance $Instance
                    }
                }

                AfterAll {
                    if ( $Database ) {
                        $Database | Remove-SqlTestAzureDatabase
                    }
                }

                BeforeDiscovery {
                    $PsSqlClient = Import-Module PsSqlClient -PassThru -ErrorAction SilentlyContinue
                }

                It 'returns Azure database metadata for a server' {
                    if ( -Not $AzureAvailable ) {
                        Set-ItResult -Skipped -Because 'Azure modules or an authenticated context are unavailable'
                    }
                    # Assert
                    $Database | Should -Not -BeNullOrEmpty
                    $Database.DataSource | Should -Not -BeNullOrEmpty
                    $Database.InitialCatalog | Should -Not -BeNullOrEmpty
                    $Database.ConnectTimeout | Should -Not -BeNullOrEmpty
                    $Database.ConnectionString | Should -Not -BeNullOrEmpty
                }

                Context PsSqlClient -Skip:( -Not $PsSqlClient ) {
                    AfterEach {
                        if ( $SqlConnection ) {
                            Disconnect-TSqlInstance -Connection $SqlConnection
                        }
                    }

                    It 'connects using pipeline input' {
                        if ( -Not $AzureAvailable ) {
                            Set-ItResult -Skipped -Because 'Azure modules or an authenticated context are unavailable'
                        }
                        # Act
                        $SqlConnection = $Database | Connect-TSqlInstance -ErrorAction Stop

                        # Assert
                        $SqlConnection | Should -Not -BeNullOrEmpty
                    }

                    It 'connects using the data source' {
                        if ( -Not $AzureAvailable ) {
                            Set-ItResult -Skipped -Because 'Azure modules or an authenticated context are unavailable'
                        }
                        # Act
                        $SqlConnection = Connect-TSqlInstance `
                            -DataSource $Database.DataSource `
                            -InitialCatalog $Database.InitialCatalog `
                            -ConnectTimeout $Database.ConnectTimeout `
                            -ErrorAction Stop

                        # Assert
                        $SqlConnection | Should -Not -BeNullOrEmpty
                    }

                    It 'connects using the connection string' {
                        if ( -Not $AzureAvailable ) {
                            Set-ItResult -Skipped -Because 'Azure modules or an authenticated context are unavailable'
                        }
                        # Act
                        $SqlConnection = Connect-TSqlInstance -ConnectionString $Database.ConnectionString -ErrorAction Stop

                        # Assert
                        $SqlConnection | Should -Not -BeNullOrEmpty
                    }
                }
            }
        }

        Context Database {

            BeforeAll {
                if ( $AzureAvailable ) {
                    $Database = New-SqlTestAzureDatabase -Subscription $Subscription -ErrorAction Stop
                }
            }

            AfterAll {
                if ( $Database ) {
                    $Database | Remove-SqlTestAzureDatabase
                }
            }

            It 'returns Azure database connection metadata' {
                if ( -Not $AzureAvailable ) {
                    Set-ItResult -Skipped -Because 'Azure modules or an authenticated context are unavailable'
                }
                # Assert
                $Database | Should -Not -BeNullOrEmpty
                $Database.DataSource | Should -Not -BeNullOrEmpty
                $Database.InitialCatalog | Should -Not -BeNullOrEmpty
                $Database.ConnectTimeout | Should -Not -BeNullOrEmpty
                $Database.ConnectionString | Should -Not -BeNullOrEmpty
            }
        }
    }
}
