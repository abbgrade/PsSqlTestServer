#Requires -Modules @{ ModuleName='Pester'; ModuleVersion='5.0.0' }

Describe New-Database {

    BeforeDiscovery {
        if ( Get-Module Az.Accounts -ListAvailable ) {
            Import-Module Az.Accounts
        }
        Import-Module $PSScriptRoot\..\src\PsSqlTestServer.psd1 -ErrorAction Stop
    }

    Context UnitTests -Tag UnitTest {
        BeforeEach {
            $previousLocation = Get-Location
            $previousConsent = $env:PSSQLTESTSERVER_ALLOW_BILLABLE_RESOURCES
            $env:PSSQLTESTSERVER_ALLOW_BILLABLE_RESOURCES = $null
            $testDirectory = Join-Path $TestDrive (New-Guid)
            New-Item -ItemType Directory -Path $testDirectory | Out-Null
            Set-Location $testDirectory
            $homeSettings = Join-Path $HOME '.PsSqlTestServer.settings.json'
            Mock Test-Path { $false } -ModuleName PsSqlTestServer -ParameterFilter {
                $LiteralPath -eq $homeSettings
            }
            $azureInstance = [pscustomobject]@{
                Backend = 'Azure'
                ServerName = 'test-server'
                ResourceGroupName = 'test-group'
                FullyQualifiedDomainName = 'server.example.com'
            }
        }

        AfterEach {
            Set-Location $previousLocation
            $env:PSSQLTESTSERVER_ALLOW_BILLABLE_RESOURCES = $previousConsent
        }

        It 'does not create a database when WhatIf is specified' {
            # Arrange
            Mock Invoke-TSqlCommand {} -ModuleName PsSqlTestServer
            $instance = [pscustomobject]@{
                Name = 'test-instance'
                DataSource = 'localhost'
                ConnectionString = 'Data Source=localhost;Integrated Security=True'
            }
            $connection = [Microsoft.Data.SqlClient.SqlConnection]::new()

            # Act
            $database = New-SqlTestDatabase -Instance $instance -InstanceConnection $connection -Name 'test-database' -WhatIf

            # Assert
            $database | Should -BeNullOrEmpty
            Should -Invoke Invoke-TSqlCommand -ModuleName PsSqlTestServer -Times 0
        }

        It 'requires explicit opt-in before creating an Azure database' {
            # Arrange
            Mock New-AzureDatabase {} -ModuleName PsSqlTestServer
            $instance = [pscustomobject]@{
                ServerName = 'test-server'
                ResourceGroupName = 'test-group'
                FullyQualifiedDomainName = 'server.example.com'
            }
            $errors = @()

            # Act
            $database = New-SqlTestDatabase -Instance $instance -ErrorAction SilentlyContinue -ErrorVariable errors

            # Assert
            $database | Should -BeNullOrEmpty
            $errors[0] | Should -BeLike '*requires -AllowBillableResources*'
            Should -Invoke New-AzureDatabase -ModuleName PsSqlTestServer -Times 0 -Exactly
        }

        It 'uses environment consent with a false switch and pipeline input' {
            # Arrange
            $env:PSSQLTESTSERVER_ALLOW_BILLABLE_RESOURCES = 'true'
            Mock New-AzureDatabase { [pscustomobject]@{ InitialCatalog = $Name } } -ModuleName PsSqlTestServer

            # Act
            $database = $azureInstance | New-SqlTestDatabase -Name 'test-database' -AllowBillableResources:$false

            # Assert
            $database.InitialCatalog | Should -Be 'test-database'
            Should -Invoke New-AzureDatabase -ModuleName PsSqlTestServer -Times 1 -Exactly -ParameterFilter {
                $Server -eq $azureInstance -and $Name -eq 'test-database'
            }
        }

        It 'does not let false environment consent be overridden by file consent' {
            # Arrange
            $env:PSSQLTESTSERVER_ALLOW_BILLABLE_RESOURCES = 'false'
            Set-Content -LiteralPath (Join-Path (Get-Location).Path '.PsSqlTestServer.settings.json') `
                -Value '{"AllowBillableResources":true}'
            Mock New-AzureDatabase { [pscustomobject]@{ InitialCatalog = $Name } } -ModuleName PsSqlTestServer

            # Act
            $database = New-SqlTestDatabase -Instance $azureInstance -Name 'test-database' `
                -ErrorAction SilentlyContinue -ErrorVariable errors

            # Assert
            $database | Should -BeNullOrEmpty
            ($errors | ForEach-Object { $_.ToString() }) | Should -Contain 'Creating an Azure SQL database requires -AllowBillableResources or configured consent.'
            Should -Invoke New-AzureDatabase -ModuleName PsSqlTestServer -Times 0 -Exactly
        }

        It 'denies Azure database creation without a settings object root' {
            # Arrange
            Set-Content -LiteralPath (Join-Path (Get-Location).Path '.PsSqlTestServer.settings.json') -Value '[]'
            Mock New-AzureDatabase {} -ModuleName PsSqlTestServer
            # Act
            $database = New-SqlTestDatabase -Instance $azureInstance -ErrorAction SilentlyContinue -ErrorVariable errors

            # Assert
            $database | Should -BeNullOrEmpty
            ($errors | ForEach-Object { $_.ToString() }) | Should -Not -Contain 'The selected Azure test settings file must contain a JSON object.'
            ($errors | ForEach-Object { $_.ToString() }) | Should -Contain 'Creating an Azure SQL database requires -AllowBillableResources or configured consent.'
            Should -Invoke New-AzureDatabase -ModuleName PsSqlTestServer -Times 0 -Exactly
        }

        It 'rejects a malformed settings file before creating an Azure database' {
            # Arrange
            Set-Content -LiteralPath (Join-Path (Get-Location).Path '.PsSqlTestServer.settings.json') -Value '{'
            Mock New-AzureDatabase {} -ModuleName PsSqlTestServer
            # Act
            $action = {
                New-SqlTestDatabase -Instance $azureInstance -ErrorAction Continue
            }

            # Assert
            $action | Should -Throw
            Should -Invoke New-AzureDatabase -ModuleName PsSqlTestServer -Times 0 -Exactly
        }

        It 'creates a connected Azure database using existing server metadata' {
            # Arrange
            $databaseConnection = [Microsoft.Data.SqlClient.SqlConnection]::new()
            Mock New-AzureDatabase {
                [pscustomobject]@{
                    InitialCatalog = $Name
                    ServerName = $Server.ServerName
                    ResourceGroupName = $Server.ResourceGroupName
                    Connection = $databaseConnection
                }
            } -ModuleName PsSqlTestServer
            $instance = [pscustomobject]@{
                ServerName = 'test-server'
                ResourceGroupName = 'test-group'
                FullyQualifiedDomainName = 'server.example.com'
            }

            # Act
            $database = $instance | New-SqlTestDatabase -Name 'test-database' -Connected -AllowBillableResources

            # Assert
            $database.InitialCatalog | Should -Be 'test-database'
            $database.Connection | Should -Be $databaseConnection
            Should -Invoke New-AzureDatabase -ModuleName PsSqlTestServer -Times 1 -Exactly -ParameterFilter {
                $Server -eq $instance -and $Name -eq 'test-database' -and $Connected
            }
        }

        It 'uses a generated name for an Azure database when omitted' {
            # Arrange
            Mock New-AzureDatabase { [pscustomobject]@{ InitialCatalog = $Name } } -ModuleName PsSqlTestServer
            Mock New-DatabaseName { 'test-generated' } -ModuleName PsSqlTestServer
            $instance = [pscustomobject]@{
                Backend = 'Azure'
                ServerName = 'test-server'
                ResourceGroupName = 'test-group'
                FullyQualifiedDomainName = 'server.example.com'
            }

            # Act
            $database = New-SqlTestDatabase -Instance $instance -AllowBillableResources

            # Assert
            $database.InitialCatalog | Should -Be 'test-generated'
            Should -Invoke New-AzureDatabase -ModuleName PsSqlTestServer -Times 1 -Exactly -ParameterFilter {
                $Name -eq 'test-generated' -and -not $Connected
            }
        }

        It 'retains the connected Azure provider result until generic removal' {
            # Arrange
            Mock New-AzSqlDatabase {
                [pscustomobject]@{
                    DatabaseName = $DatabaseName
                    ServerName = $ServerName
                    ResourceGroupName = $ResourceGroupName
                }
            } -ModuleName PsSqlTestServer
            Mock Get-AzureSqlAccessToken { 'test-token' } -ModuleName PsSqlTestServer
            $databaseConnection = [Microsoft.Data.SqlClient.SqlConnection]::new()
            Mock Connect-TSqlInstance { $databaseConnection } -ModuleName PsSqlTestServer
            Mock Test-TSqlConnection { $true } -ModuleName PsSqlTestServer
            Mock Remove-AzSqlDatabase {} -ModuleName PsSqlTestServer
            Mock Remove-AzSqlServer {} -ModuleName PsSqlTestServer
            $instance = [pscustomobject]@{
                ServerName = 'test-server'
                ResourceGroupName = 'test-group'
                FullyQualifiedDomainName = 'server.example.com'
            }

            # Act
            $database = New-SqlTestDatabase -Instance $instance -Name 'test-database' -Connected -AllowBillableResources
            $database | Remove-SqlTestDatabase

            # Assert
            $database.Connection | Should -Be $databaseConnection
            Should -Invoke Connect-TSqlInstance -ModuleName PsSqlTestServer -Times 1 -Exactly
            Should -Invoke Remove-AzSqlDatabase -ModuleName PsSqlTestServer -Times 1 -Exactly -ParameterFilter {
                $DatabaseName -eq 'test-database' -and $ServerName -eq 'test-server' -and
                $ResourceGroupName -eq 'test-group'
            }
            Should -Invoke Remove-AzSqlServer -ModuleName PsSqlTestServer -Times 0 -Exactly
        }

        It 'does not create an Azure database with WhatIf' {
            # Arrange
            Mock New-AzureDatabase {} -ModuleName PsSqlTestServer
            $instance = [pscustomobject]@{
                ServerName = 'test-server'
                ResourceGroupName = 'test-group'
                FullyQualifiedDomainName = 'server.example.com'
            }

            # Act
            $database = New-SqlTestDatabase -Instance $instance -AllowBillableResources -WhatIf

            # Assert
            $database | Should -BeNullOrEmpty
            Should -Invoke New-AzureDatabase -ModuleName PsSqlTestServer -Times 0 -Exactly
        }

        It 'requires an instance connection for local creation' {
            # Arrange
            Mock Invoke-TSqlCommand {} -ModuleName PsSqlTestServer
            $instance = [pscustomobject]@{ Name = 'test-instance' }
            $errors = @()

            # Act
            $database = New-SqlTestDatabase -Instance $instance -ErrorAction SilentlyContinue -ErrorVariable errors

            # Assert
            $database | Should -BeNullOrEmpty
            $errors[0] | Should -BeLike '*InstanceConnection is required*'
            Should -Invoke Invoke-TSqlCommand -ModuleName PsSqlTestServer -Times 0 -Exactly
        }

        It 'preserves Docker instance metadata when creating a local database' {
            # Arrange
            $env:PSSQLTESTSERVER_ALLOW_BILLABLE_RESOURCES = 'invalid'
            Mock Invoke-TSqlCommand {} -ModuleName PsSqlTestServer
            $instance = [pscustomobject]@{
                Name = 'test-container'
                IsDocker = $true
                DataSource = 'localhost'
                ConnectionString = 'Data Source=localhost;TrustServerCertificate=True'
            }
            $instanceConnection = [Microsoft.Data.SqlClient.SqlConnection]::new()

            # Act
            $database = New-SqlTestDatabase -Instance $instance -InstanceConnection $instanceConnection -Name 'test-database'

            # Assert
            $database.Name | Should -Be 'test-database'
            $database.InstanceName | Should -Be 'test-container'
            $database.IsDocker | Should -BeTrue
            $database.InstanceConnection | Should -Be $instanceConnection
            $database.ConnectionString | Should -Be 'Data Source=localhost;TrustServerCertificate=True;Initial Catalog=test-database'
        }

        It 'leaves a local database when connection setup fails' {
            # Arrange
            Mock Invoke-TSqlCommand {} -ModuleName PsSqlTestServer
            Mock Connect-TSqlInstance { throw 'Connection failed' } -ModuleName PsSqlTestServer
            $instance = [pscustomobject]@{
                Name = 'test-instance'
                DataSource = 'localhost'
                ConnectionString = 'Data Source=localhost;Integrated Security=True'
            }

            $instanceConnection = [Microsoft.Data.SqlClient.SqlConnection]::new()

            # Act
            $action = {
                New-SqlTestDatabase -Instance $instance -InstanceConnection $instanceConnection `
                    -Name 'test-database' -Connected -ErrorAction Stop
            }

            # Assert
            $action | Should -Throw '*Connection failed*'
            Should -Invoke Invoke-TSqlCommand -ModuleName PsSqlTestServer -Times 0 -Exactly -ParameterFilter {
                $Text -like 'DROP DATABASE*'
            }
        }

        It 'does not drop a local database when creation reports an error' {
            # Arrange
            Mock Invoke-TSqlCommand { throw 'Create failed' } -ModuleName PsSqlTestServer
            $instance = [pscustomobject]@{
                Name = 'test-instance'
                ConnectionString = 'Data Source=localhost;Integrated Security=True'
            }
            $instanceConnection = [Microsoft.Data.SqlClient.SqlConnection]::new()

            # Act
            $action = {
                New-SqlTestDatabase -Instance $instance -InstanceConnection $instanceConnection -Name 'test-database'
            }

            # Assert
            $action | Should -Throw '*Create failed*'
            Should -Invoke Invoke-TSqlCommand -ModuleName PsSqlTestServer -Times 1 -Exactly -ParameterFilter {
                $Text -eq 'CREATE DATABASE [test-database]'
            }
        }

    }

    Context IntegrationTests -Tag IntegrationTest {
        Context Instance {
        BeforeAll {
            $Instance = New-SqlTestInstance
        }

        AfterAll {
            if ( $Instance ) {
                $Instance | Remove-SqlTestInstance
            }
        }

        Context PsSqlClient {

            BeforeAll {
                $InstanceConnection = $Instance | Connect-TSqlInstance
                $Instance | Add-Member Connection $InstanceConnection
            }

            AfterAll {
                if ( $InstanceConnection ) {
                    Disconnect-TSqlInstance -Connection $InstanceConnection
                }
            }

            Context Database {

                Context Disconnected {

                    BeforeAll {
                        $Database = New-SqlTestDatabase -Instance $Instance -InstanceConnection $InstanceConnection
                    }

                    AfterAll {
                        if ( $Database ) {
                            $Database | Remove-SqlTestDatabase
                        }
                    }

                    AfterEach {
                        if ( $SqlConnection ) {
                            Disconnect-TSqlInstance -Connection $SqlConnection
                        }
                    }

                    It 'creates a new database' {
                        # Assert
                        $Database | Should -Not -BeNullOrEmpty
                        $Database.ConnectionString | Should -Not -BeNullOrEmpty
                        $Database.DataSource | Should -Not -BeNullOrEmpty
                        $Database.InitialCatalog | Should -Not -BeNullOrEmpty
                        $Database.InstanceConnection | Should -Not -BeNullOrEmpty
                        $Database.ConnectionString | Should -Be "$($Instance.ConnectionString);Initial Catalog=$($Database.InitialCatalog)"
                    }

                    It 'connects using database properties' {
                        # Act
                        $SqlConnection = Connect-TSqlInstance `
                            -DataSource $Database.DataSource `
                            -InitialCatalog $Database.InitialCatalog `
                            -ConnectTimeout $Database.ConnectTimeout

                        # Assert
                        $SqlConnection.Database | Should -Be $Database.InitialCatalog
                        $SqlConnection | Test-TSqlConnection | Should -Be $true
                    }

                    It 'connects using the database connection string' {
                        # Act
                        $SqlConnection = Connect-TSqlInstance -ConnectionString $Database.ConnectionString

                        # Assert
                        $SqlConnection.Database | Should -Be $Database.InitialCatalog
                        $SqlConnection | Test-TSqlConnection | Should -Be $true
                    }

                    It 'connects using pipeline input' {
                        # Act
                        $SqlConnection = $Database | Connect-TSqlInstance

                        # Assert
                        $SqlConnection.Database | Should -Be $Database.InitialCatalog
                        $SqlConnection | Test-TSqlConnection | Should -Be $true
                    }
                }

                Context Connected {

                    AfterEach {
                        if ( $Database ) {
                            $Database | Remove-SqlTestDatabase
                        }
                    }

                    It 'creates a database with an open connection' {
                        # Act
                        $Database = New-SqlTestDatabase -Instance $Instance -InstanceConnection $InstanceConnection -Connected

                        # Assert
                        $Database | Should -Not -BeNullOrEmpty
                        $Database.ConnectionString | Should -Not -BeNullOrEmpty
                        $Database.DataSource | Should -Not -BeNullOrEmpty
                        $Database.InitialCatalog | Should -Not -BeNullOrEmpty
                        $Database.InstanceConnection | Should -Not -BeNullOrEmpty
                        $Database.Connection | Should -Not -BeNullOrEmpty

                        $Database.Connection | Test-TSqlConnection | Should -Be $true
                    }

                    It 'creates a database with an open connection from pipeline input' {
                        # Act
                        $Database = $Instance | New-SqlTestDatabase -Connected

                        # Assert
                        $Database | Should -Not -BeNullOrEmpty
                        $Database.ConnectionString | Should -Not -BeNullOrEmpty
                        $Database.DataSource | Should -Not -BeNullOrEmpty
                        $Database.InitialCatalog | Should -Not -BeNullOrEmpty
                        $Database.InstanceConnection | Should -Not -BeNullOrEmpty
                        $Database.Connection | Should -Not -BeNullOrEmpty

                        $Database.Connection | Test-TSqlConnection | Should -Be $true
                    }

                    It 'closes only the database connection during removal' {
                        # Arrange
                        $Database = New-SqlTestDatabase -Instance $Instance -InstanceConnection $InstanceConnection -Connected

                        # Act
                        $Database | Remove-SqlTestDatabase

                        # Assert
                        $Database.Connection.State | Should -Be 'Closed'
                        $InstanceConnection.State | Should -Be 'Open'
                        $Database = $null
                    }
                }
                }
            }
        }
    }
}
