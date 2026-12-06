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
                Backend = 'LocalDb'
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

        It 'rejects a <Label> backend before creating a database' -TestCases @(
            @{ Label = 'missing'; Backend = $null }
            @{ Label = 'unknown'; Backend = 'Other' }
        ) {
            # Arrange
            Mock New-AzureDatabase {} -ModuleName PsSqlTestServer
            Mock Connect-TSqlInstance {} -ModuleName PsSqlTestServer
            Mock Invoke-TSqlCommand {} -ModuleName PsSqlTestServer
            $instance = [pscustomobject]@{
                ServerName = 'test-server'
                ResourceGroupName = 'test-group'
                FullyQualifiedDomainName = 'server.example.com'
            }
            if ( $Backend ) {
                $instance | Add-Member Backend $Backend
            }
            $errors = @()

            # Act
            $database = New-SqlTestDatabase -Instance $instance -Connected -AllowBillableResources `
                -ErrorAction SilentlyContinue -ErrorVariable errors

            # Assert
            $database | Should -BeNullOrEmpty
            $errors[0] | Should -BeLike '*Instance Backend must be*'
            Should -Invoke New-AzureDatabase -ModuleName PsSqlTestServer -Times 0 -Exactly
            Should -Invoke Connect-TSqlInstance -ModuleName PsSqlTestServer -Times 0 -Exactly
            Should -Invoke Invoke-TSqlCommand -ModuleName PsSqlTestServer -Times 0 -Exactly
        }

        It 'creates and removes by backend even when a local instance has Azure server metadata' {
            # Arrange
            Mock New-AzureDatabase {} -ModuleName PsSqlTestServer
            Mock Remove-AzureDatabase {} -ModuleName PsSqlTestServer
            Mock Invoke-TSqlCommand {} -ModuleName PsSqlTestServer
            $instance = [pscustomobject]@{
                Backend = 'LocalDb'
                Name = 'test-instance'
                ConnectionString = 'Data Source=localhost;Integrated Security=True'
                ServerName = 'test-server'
                ResourceGroupName = 'test-group'
                FullyQualifiedDomainName = 'server.example.com'
            }
            $connection = [Microsoft.Data.SqlClient.SqlConnection]::new()

            # Act
            $database = New-SqlTestDatabase -Instance $instance -InstanceConnection $connection -Name 'test-database' -ErrorAction Stop
            $database | Remove-SqlTestDatabase -ErrorAction Stop

            # Assert
            $database.Backend | Should -Be 'LocalDb'
            Should -Invoke Invoke-TSqlCommand -ModuleName PsSqlTestServer -Times 4 -Exactly
            Should -Invoke New-AzureDatabase -ModuleName PsSqlTestServer -Times 0 -Exactly
            Should -Invoke Remove-AzureDatabase -ModuleName PsSqlTestServer -Times 0 -Exactly
        }

        It 'requires explicit opt-in before creating an Azure database' {
            # Arrange
            Mock New-AzureDatabase {} -ModuleName PsSqlTestServer
            $instance = $azureInstance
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

        It 'uses a generated name for an Azure database when omitted' {
            # Arrange
            Mock New-AzureDatabase { [pscustomobject]@{ InitialCatalog = $Name } } -ModuleName PsSqlTestServer
            Mock New-DatabaseName { 'test-generated' } -ModuleName PsSqlTestServer
            $instance = $azureInstance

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
            $instance = $azureInstance

            # Act
            $database = New-SqlTestDatabase -Instance $instance -Name 'test-database' -Connected -AllowBillableResources
            $database | Remove-SqlTestDatabase

            # Assert
            $database.Backend | Should -Be 'Azure'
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
            $instance = $azureInstance

            # Act
            $database = New-SqlTestDatabase -Instance $instance -AllowBillableResources -WhatIf

            # Assert
            $database | Should -BeNullOrEmpty
            Should -Invoke New-AzureDatabase -ModuleName PsSqlTestServer -Times 0 -Exactly
        }

        It 'requires an instance connection for local creation' {
            # Arrange
            Mock Invoke-TSqlCommand {} -ModuleName PsSqlTestServer
            $instance = [pscustomobject]@{ Backend = 'LocalDb'; Name = 'test-instance' }
            $errors = @()

            # Act
            $database = New-SqlTestDatabase -Instance $instance -ErrorAction SilentlyContinue -ErrorVariable errors

            # Assert
            $database | Should -BeNullOrEmpty
            $errors[0] | Should -BeLike '*InstanceConnection is required*'
            Should -Invoke Invoke-TSqlCommand -ModuleName PsSqlTestServer -Times 0 -Exactly
        }

        It 'uses the <Source> connection without opening another connection' -TestCases @(
            @{ Source = 'piped' }
            @{ Source = 'explicit' }
        ) {
            # Arrange
            Mock Invoke-TSqlCommand {} -ModuleName PsSqlTestServer
            Mock Connect-TSqlInstance {} -ModuleName PsSqlTestServer
            $instance = [pscustomobject]@{
                Backend = 'LocalDb'
                Name = 'test-instance'
                ConnectionString = 'Data Source=localhost;Integrated Security=True'
            }
            $instanceConnection = [Microsoft.Data.SqlClient.SqlConnection]::new()
            if ( $Source -eq 'piped' ) {
                $instance | Add-Member Connection $instanceConnection
            }

            # Act
            $database = if ( $Source -eq 'piped' ) {
                $instance | New-SqlTestDatabase -Name 'test-database'
            }
            else {
                New-SqlTestDatabase -Instance $instance -Connection $instanceConnection -Name 'test-database'
            }

            # Assert
            [object]::ReferenceEquals($database.InstanceConnection, $instanceConnection) | Should -BeTrue
            Should -Invoke Invoke-TSqlCommand -ModuleName PsSqlTestServer -Times 1 -Exactly -ParameterFilter {
                $Text -eq 'CREATE DATABASE [test-database]' -and
                [object]::ReferenceEquals($Connection, $instanceConnection)
            }
            Should -Invoke Connect-TSqlInstance -ModuleName PsSqlTestServer -Times 0 -Exactly
        }

        It 'preserves Docker instance metadata when creating a local database' {
            # Arrange
            $env:PSSQLTESTSERVER_ALLOW_BILLABLE_RESOURCES = 'invalid'
            Mock Invoke-TSqlCommand {} -ModuleName PsSqlTestServer
            $instance = [pscustomobject]@{
                Backend = 'Docker'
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

        It 'creates a connected database without changing an instance with a read-only Name' {
            # Arrange
            Mock Invoke-TSqlCommand {} -ModuleName PsSqlTestServer
            $instance = [System.IO.FileInfo]::new('test-container')
            $instance | Add-Member -NotePropertyMembers ([ordered]@{
                Backend = 'Docker'
                IsDocker = $true
                DataSource = 'localhost'
                ConnectionString = 'Data Source=localhost;TrustServerCertificate=True'
            })
            $instanceConnection = [Microsoft.Data.SqlClient.SqlConnection]::new()
            $databaseConnection = [Microsoft.Data.SqlClient.SqlConnection]::new()
            Mock Connect-TSqlInstance {
                if ( $ConnectionString -eq $instance.ConnectionString ) { $instanceConnection }
                else { $databaseConnection }
            } -ModuleName PsSqlTestServer
            Mock Test-TSqlConnection { $true } -ModuleName PsSqlTestServer
            Mock Remove-DockerInstance {} -ModuleName PsSqlTestServer

            # Act
            $database = New-SqlTestDatabase -Instance $instance -Name 'test-database' -Connected -ErrorAction Stop
            $database | Remove-SqlTestDatabase -ErrorAction Stop
            $instance | Remove-SqlTestInstance -ErrorAction Stop

            # Assert
            $instance.PSObject.Properties['Name'].MemberType | Should -Be 'Property'
            $database.PSObject.Properties['Name'].MemberType | Should -Be 'NoteProperty'
            $database.Name | Should -Be 'test-database'
            $database.InitialCatalog | Should -Be 'test-database'
            $database.InstanceName | Should -Be 'test-container'
            $database.Backend | Should -Be 'Docker'
            $database.IsDocker | Should -BeTrue
            $database.DataSource | Should -Be 'localhost'
            $database.ConnectionString | Should -Be 'Data Source=localhost;TrustServerCertificate=True;Initial Catalog=test-database'
            [object]::ReferenceEquals($database.InstanceConnection, $instanceConnection) | Should -BeTrue
            [object]::ReferenceEquals($database.Connection, $databaseConnection) | Should -BeTrue
            $instance.Name | Should -Be 'test-container'
            $instance.Backend | Should -Be 'Docker'
            $instance.ConnectionString | Should -Be 'Data Source=localhost;TrustServerCertificate=True'
            $instance.PSObject.Properties['InstanceName'] | Should -BeNullOrEmpty
            Should -Invoke Invoke-TSqlCommand -ModuleName PsSqlTestServer -Times 1 -Exactly -ParameterFilter {
                $Text -eq 'DROP DATABASE [test-database]' -and
                [object]::ReferenceEquals($Connection, $instanceConnection)
            }
            Should -Invoke Remove-DockerInstance -ModuleName PsSqlTestServer -Times 1 -Exactly -ParameterFilter {
                [object]::ReferenceEquals($Server, $instance) -and $Server.Name -eq 'test-container'
            }
        }

        It 'overwrites conflicting fixture metadata for an unconnected database' {
            # Arrange
            Mock Invoke-TSqlCommand {} -ModuleName PsSqlTestServer
            Mock Connect-TSqlInstance {} -ModuleName PsSqlTestServer
            $instanceConnection = [Microsoft.Data.SqlClient.SqlConnection]::new()
            $staleConnection = [Microsoft.Data.SqlClient.SqlConnection]::new()
            $staleConnection | Add-Member -MemberType NoteProperty -Name WasDisposed -Value $false
            $staleConnection | Add-Member -MemberType ScriptMethod -Name Dispose -Value { $this.WasDisposed = $true } -Force
            $instance = [pscustomobject]@{
                Backend = 'LocalDb'
                Name = 'test-instance'
                ConnectionString = 'Data Source=localhost;Integrated Security=True'
                InstanceName = 'old-instance'
                InitialCatalog = 'old-database'
                InstanceConnection = $staleConnection
                DisconnectInstanceConnection = $true
            }

            # Act
            $database = New-SqlTestDatabase -Instance $instance -InstanceConnection $instanceConnection `
                -Name 'test-database' -ErrorAction Stop
            $database | Remove-SqlTestDatabase -ErrorAction Stop

            # Assert
            $database.InstanceName | Should -Be 'test-instance'
            $database.InitialCatalog | Should -Be 'test-database'
            $database.ConnectionString | Should -BeLike '*Initial Catalog=test-database*'
            [object]::ReferenceEquals($database.InstanceConnection, $instanceConnection) | Should -BeTrue
            $database.DisconnectInstanceConnection | Should -BeFalse
            $staleConnection.WasDisposed | Should -BeFalse
            Should -Invoke Connect-TSqlInstance -ModuleName PsSqlTestServer -Times 0 -Exactly
            Should -Invoke Invoke-TSqlCommand -ModuleName PsSqlTestServer -Times 1 -Exactly -ParameterFilter {
                $Text -eq 'DROP DATABASE [test-database]'
            }
        }

        Context 'Local connected fixtures' {
            BeforeEach {
                $instance = [pscustomobject]@{
                    Backend = 'LocalDb'
                    Name = 'test-instance'
                    DataSource = 'localhost'
                    ConnectionString = 'Data Source=localhost;Integrated Security=True'
                }
                $adminConnection = [Microsoft.Data.SqlClient.SqlConnection]::new()
                $adminConnection | Add-Member -MemberType NoteProperty -Name WasDisposed -Value $false
                $adminConnection | Add-Member -MemberType ScriptMethod -Name Dispose -Value { $this.WasDisposed = $true } -Force
                $databaseConnection = [Microsoft.Data.SqlClient.SqlConnection]::new()
                $databaseConnection | Add-Member -MemberType NoteProperty -Name WasDisposed -Value $false
                $databaseConnection | Add-Member -MemberType ScriptMethod -Name Dispose -Value { $this.WasDisposed = $true } -Force
                Mock Invoke-TSqlCommand {} -ModuleName PsSqlTestServer
                Mock Connect-TSqlInstance {
                    if ( $ConnectionString -eq $instance.ConnectionString ) { $adminConnection }
                    else { $databaseConnection }
                } -ModuleName PsSqlTestServer
                Mock Test-TSqlConnection { $true } -ModuleName PsSqlTestServer
            }

            It 'creates and removes a connected <Backend> database without a supplied connection' -TestCases @(
                @{ Backend = 'LocalDb' }
                @{ Backend = 'Docker' }
            ) {
                # Arrange
                $instance | Add-Member Backend $Backend -Force

                # Act
                $database = $instance | New-SqlTestDatabase -Name 'test-database' -Connected -ErrorAction Stop
                $database | Remove-SqlTestDatabase -ErrorAction Stop

                # Assert
                @($database).Count | Should -Be 1
                $database.DisconnectInstanceConnection | Should -BeTrue
                $database.DisconnectConnection | Should -BeTrue
                [object]::ReferenceEquals($database.Connection, $databaseConnection) | Should -BeTrue
                [object]::ReferenceEquals($database.InstanceConnection, $adminConnection) | Should -BeTrue
                $databaseConnection.WasDisposed | Should -BeTrue
                $adminConnection.WasDisposed | Should -BeTrue
                Should -Invoke Connect-TSqlInstance -ModuleName PsSqlTestServer -Times 2 -Exactly
                Should -Invoke Invoke-TSqlCommand -ModuleName PsSqlTestServer -Times 1 -Exactly -ParameterFilter {
                    $Text -eq 'DROP DATABASE [test-database]' -and [object]::ReferenceEquals($Connection, $adminConnection)
                }
            }

            It 'respects Continue for non-terminating creation errors' {
                # Arrange
                Mock Invoke-TSqlCommand {
                    if ( $Text -like 'CREATE DATABASE*' ) {
                        Write-Error 'Create failed'
                        'creation output'
                    }
                } -ModuleName PsSqlTestServer
                $errors = @()

                # Act
                $result = @($instance | New-SqlTestDatabase -Name 'test-database' -Connected `
                    -ErrorAction Continue -ErrorVariable errors 2>$null)
                $result[1] | Remove-SqlTestDatabase -ErrorAction Stop

                # Assert
                $result.Count | Should -Be 2
                $result[0] | Should -Be 'creation output'
                $result[1].InitialCatalog | Should -Be 'test-database'
                $adminConnection.WasDisposed | Should -BeTrue
                $databaseConnection.WasDisposed | Should -BeTrue
                ($errors | ForEach-Object { $_.ToString() }) | Should -Contain 'Create failed'
            }

            It 'retains a pipeline-bound caller instance connection during removal' {
                # Arrange
                $instance | Add-Member Connection $adminConnection

                # Act
                $database = $instance | New-SqlTestDatabase -Name 'test-database' -Connected -ErrorAction Stop
                $database | Remove-SqlTestDatabase -ErrorAction Stop

                # Assert
                $database.DisconnectInstanceConnection | Should -BeFalse
                [object]::ReferenceEquals($database.Connection, $databaseConnection) | Should -BeTrue
                $databaseConnection.WasDisposed | Should -BeTrue
                $adminConnection.WasDisposed | Should -BeFalse
                Should -Invoke Connect-TSqlInstance -ModuleName PsSqlTestServer -Times 1 -Exactly
            }

            It 'resolves connection ownership separately for each piped instance' {
                # Arrange
                $callerConnection = [Microsoft.Data.SqlClient.SqlConnection]::new()
                $instance | Add-Member Connection $callerConnection
                $otherInstance = [pscustomobject]@{
                    Backend = 'LocalDb'
                    Name = 'other-instance'
                    DataSource = 'localhost'
                    ConnectionString = $instance.ConnectionString
                }

                # Act
                $databases = @($instance, $otherInstance | New-SqlTestDatabase -Name 'test-database' -Connected -ErrorAction Stop)

                # Assert
                $databases.Count | Should -Be 2
                [object]::ReferenceEquals($databases[0].InstanceConnection, $callerConnection) | Should -BeTrue
                $databases[0].DisconnectInstanceConnection | Should -BeFalse
                [object]::ReferenceEquals($databases[1].InstanceConnection, $adminConnection) | Should -BeTrue
                $databases[1].DisconnectInstanceConnection | Should -BeTrue
                Should -Invoke Connect-TSqlInstance -ModuleName PsSqlTestServer -Times 3 -Exactly
            }

            It 'respects Continue for non-terminating <Stage> connection errors' -TestCases @(
                @{ Stage = 'instance' }
                @{ Stage = 'database' }
            ) {
                # Arrange
                Mock Connect-TSqlInstance {
                    if ( $ConnectionString -eq $instance.ConnectionString ) {
                        if ( $Stage -eq 'instance' ) { Write-Error 'Connection warning' }
                        $adminConnection
                    }
                    else {
                        if ( $Stage -eq 'database' ) { Write-Error 'Connection warning' }
                        $databaseConnection
                    }
                } -ModuleName PsSqlTestServer
                $errors = @()

                # Act
                $database = $instance | New-SqlTestDatabase -Name 'test-database' -Connected `
                    -ErrorAction Continue -ErrorVariable errors 2>$null
                $database | Remove-SqlTestDatabase -ErrorAction Stop

                # Assert
                ($errors | ForEach-Object { $_.ToString() }) | Should -Contain 'Connection warning'
                $database.InitialCatalog | Should -Be 'test-database'
                $adminConnection.WasDisposed | Should -BeTrue
                $databaseConnection.WasDisposed | Should -BeTrue
            }

            It 'disposes an invalid internal instance connection before database creation' {
                # Arrange
                Mock Test-TSqlConnection { $false } -ModuleName PsSqlTestServer

                # Act
                $action = { $instance | New-SqlTestDatabase -Name 'test-database' -Connected -ErrorAction Stop }

                # Assert
                $action | Should -Throw '*Failed to connect to the SQL instance*'
                $adminConnection.WasDisposed | Should -BeTrue
                Should -Invoke Invoke-TSqlCommand -ModuleName PsSqlTestServer -Times 0 -Exactly
            }

            It 'does not acquire an internal connection with WhatIf' {
                # Act
                $database = $instance | New-SqlTestDatabase -Name 'test-database' -Connected -WhatIf

                # Assert
                $database | Should -BeNullOrEmpty
                Should -Invoke Connect-TSqlInstance -ModuleName PsSqlTestServer -Times 0 -Exactly
                Should -Invoke Invoke-TSqlCommand -ModuleName PsSqlTestServer -Times 0 -Exactly
            }

            It 'disposes the internal instance connection when database creation fails' {
                # Arrange
                Mock Invoke-TSqlCommand { throw 'Create failed' } -ModuleName PsSqlTestServer

                # Act
                $action = { $instance | New-SqlTestDatabase -Name 'test-database' -Connected -ErrorAction Stop }

                # Assert
                $action | Should -Throw '*Create failed*'
                $adminConnection.WasDisposed | Should -BeTrue
                $databaseConnection.WasDisposed | Should -BeFalse
                Should -Invoke Connect-TSqlInstance -ModuleName PsSqlTestServer -Times 1 -Exactly
                Should -Invoke Invoke-TSqlCommand -ModuleName PsSqlTestServer -Times 1 -Exactly -ParameterFilter {
                    $Text -eq 'CREATE DATABASE [test-database]'
                }
            }

            It 'overwrites conflicting fixture metadata for a connected database' {
                # Arrange
                $staleConnection = [Microsoft.Data.SqlClient.SqlConnection]::new()
                $instance | Add-Member -NotePropertyMembers @{
                    InstanceName = 'old-instance'
                    InitialCatalog = 'old-database'
                    InstanceConnection = $staleConnection
                    DisconnectInstanceConnection = $false
                    DisconnectConnection = $false
                    Connection = $staleConnection
                }

                # Act
                $database = New-SqlTestDatabase -Instance $instance -Name 'test-database' -Connected -ErrorAction Stop
                $database | Remove-SqlTestDatabase -ErrorAction Stop

                # Assert
                $database.InstanceName | Should -Be 'test-instance'
                $database.InitialCatalog | Should -Be 'test-database'
                $database.ConnectionString | Should -BeLike '*Initial Catalog=test-database*'
                [object]::ReferenceEquals($database.InstanceConnection, $adminConnection) | Should -BeTrue
                [object]::ReferenceEquals($database.Connection, $databaseConnection) | Should -BeTrue
                $adminConnection.WasDisposed | Should -BeTrue
                $databaseConnection.WasDisposed | Should -BeTrue
                Should -Invoke Invoke-TSqlCommand -ModuleName PsSqlTestServer -Times 1 -Exactly -ParameterFilter {
                    $Text -eq 'DROP DATABASE [test-database]'
                }
            }

            It 'cleans up when metadata creation fails under Stop' {
                # Arrange
                Mock New-SqlConnectionString { throw 'Metadata failed' } -ModuleName PsSqlTestServer

                # Act
                $action = { $instance | New-SqlTestDatabase -Name 'test-database' -Connected -ErrorAction Stop }

                # Assert
                $action | Should -Throw '*Metadata failed*'
                $adminConnection.WasDisposed | Should -BeTrue
                Should -Invoke Connect-TSqlInstance -ModuleName PsSqlTestServer -Times 1 -Exactly
            }

            It 'disposes both owned connections when validation fails' {
                # Arrange
                Mock Test-TSqlConnection { [object]::ReferenceEquals($Connection, $adminConnection) } -ModuleName PsSqlTestServer

                # Act
                $failure = try {
                    $instance | New-SqlTestDatabase -Name 'test-database' -Connected -ErrorAction Stop
                }
                catch {
                    $_
                }

                # Assert
                $failure.Exception.Message | Should -BeLike '*Failed to connect database*'
                $adminConnection.WasDisposed | Should -BeTrue
                $databaseConnection.WasDisposed | Should -BeTrue
                Should -Invoke Invoke-TSqlCommand -ModuleName PsSqlTestServer -Times 0 -Exactly -ParameterFilter {
                    $Text -like 'DROP DATABASE*'
                }
            }

            It 'disposes an invalid database connection without disposing a supplied instance connection' {
                # Arrange
                Mock Test-TSqlConnection { $false } -ModuleName PsSqlTestServer

                # Act
                $action = {
                    New-SqlTestDatabase -Instance $instance -InstanceConnection $adminConnection `
                        -Name 'test-database' -Connected -ErrorAction Stop
                }

                # Assert
                $action | Should -Throw '*Failed to connect database*'
                $databaseConnection.WasDisposed | Should -BeTrue
                $adminConnection.WasDisposed | Should -BeFalse
                Should -Invoke Connect-TSqlInstance -ModuleName PsSqlTestServer -Times 1 -Exactly
            }

            It 'reports invalid database connections without forcing termination under Continue' {
                # Arrange
                Mock Test-TSqlConnection { [object]::ReferenceEquals($Connection, $adminConnection) } -ModuleName PsSqlTestServer
                $errors = @()

                # Act
                $database = $instance | New-SqlTestDatabase -Name 'test-database' -Connected `
                    -ErrorAction Continue -ErrorVariable errors 2>$null

                # Assert
                $database | Should -BeNullOrEmpty
                ($errors | ForEach-Object { $_.ToString() }) | Should -Contain 'Failed to connect database.'
                $adminConnection.WasDisposed | Should -BeTrue
                $databaseConnection.WasDisposed | Should -BeTrue
            }

            It 'reports disposal failure without masking setup failure or skipping instance cleanup' {
                # Arrange
                Mock Test-TSqlConnection { [object]::ReferenceEquals($Connection, $adminConnection) } -ModuleName PsSqlTestServer
                $databaseConnection | Add-Member -MemberType ScriptMethod -Name Dispose -Value { throw 'Dispose failed' } -Force

                # Act
                $errors = @(
                    try { $instance | New-SqlTestDatabase -Name 'test-database' -Connected -ErrorAction Stop 2>&1 }
                    catch { $_ }
                )

                # Assert
                ($errors | ForEach-Object { $_.ToString() } | Where-Object { $_ -like '*Failed to dispose a fixture connection*Dispose failed*' }) | Should -Not -BeNullOrEmpty
                ($errors | ForEach-Object { $_.ToString() } | Where-Object { $_ -like '*Failed to connect database*' }) | Should -Not -BeNullOrEmpty
                $adminConnection.WasDisposed | Should -BeTrue
            }

            It 'leaves a supplied instance connection open when database connection setup fails' {
                # Arrange
                Mock Connect-TSqlInstance { throw 'Connection failed' } -ModuleName PsSqlTestServer

                # Act
                $action = {
                    New-SqlTestDatabase -Instance $instance -InstanceConnection $adminConnection `
                        -Name 'test-database' -Connected -ErrorAction Stop
                }

                # Assert
                $action | Should -Throw '*Connection failed*'
                $adminConnection.WasDisposed | Should -BeFalse
                Should -Invoke Invoke-TSqlCommand -ModuleName PsSqlTestServer -Times 1 -Exactly -ParameterFilter {
                    $Text -eq 'CREATE DATABASE [test-database]'
                }
                Should -Invoke Invoke-TSqlCommand -ModuleName PsSqlTestServer -Times 0 -Exactly -ParameterFilter {
                    $Text -like 'DROP DATABASE*'
                }
            }
        }

    }

    Context IntegrationTests -Tag IntegrationTest {
        Context 'Connected LocalDB lifecycle' -Tag LocalDb {
            BeforeAll {
                $Instance = New-SqlTestInstance -Backend LocalDb -ErrorAction Stop
            }

            AfterAll {
                if ( $Instance ) {
                    $Instance | Remove-SqlTestInstance -ErrorAction Stop
                }
            }

            AfterEach {
                if ( $Database ) {
                    $Database | Remove-SqlTestDatabase -ErrorAction Stop
                }
            }

            It 'opens and cleans up connections for a connected local database' {
                # Act
                $Database = $Instance | New-SqlTestDatabase -Connected -ErrorAction Stop
                $connection = $Database.Connection
                $instanceConnection = $Database.InstanceConnection
                $connectionState = $connection.State
                $instanceConnectionState = $instanceConnection.State
                $Database | Remove-SqlTestDatabase -ErrorAction Stop
                $Database = $null

                # Assert
                $connectionState | Should -Be 'Open'
                $instanceConnectionState | Should -Be 'Open'
                $connection.State | Should -Be 'Closed'
                $instanceConnection.State | Should -Be 'Closed'
            }
        }

        Context Docker -Tag Docker -Skip:( -Not ( Test-SqlTestDocker )) {
            BeforeAll {
                $Instance = New-SqlTestInstance -Backend Docker -ErrorAction Stop
            }

            AfterAll {
                if ( $Instance ) {
                    $Instance | Remove-SqlTestInstance -ErrorAction Stop
                }
            }

            AfterEach {
                if ( $VerificationConnection ) {
                    Disconnect-TSqlInstance -Connection $VerificationConnection
                }
                if ( $Database ) {
                    $Database | Remove-SqlTestDatabase -ErrorAction Continue
                }
            }

            It 'creates, queries, and removes a connected database on a Docker instance' {
                # Act
                $Database = $Instance | New-SqlTestDatabase -Connected -ErrorAction Stop
                $DatabaseName = $Database.Name
                $queryResult = Invoke-TSqlCommand -Connection $Database.Connection -Text 'SELECT 1' -ErrorAction Stop
                $Database | Remove-SqlTestDatabase -ErrorAction Stop
                $Database = $null
                $VerificationConnection = Connect-TSqlInstance -ConnectionString $Instance.ConnectionString -ErrorAction Stop
                $databaseExists = Invoke-TSqlCommand -Connection $VerificationConnection `
                    -Text "SELECT CASE WHEN DB_ID(N'$DatabaseName') IS NULL THEN 0 ELSE 1 END AS Column1" `
                    -ErrorAction Stop

                # Assert
                $DatabaseName | Should -Not -Be $Instance.Name
                $queryResult.Column1 | Should -Be 1
                $databaseExists.Column1 | Should -Be 0
            }
        }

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
