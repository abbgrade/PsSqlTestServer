#Requires -Modules @{ ModuleName='Pester'; ModuleVersion='5.0.0' }

Describe Remove-Database {

    BeforeAll {
        Import-Module $PSScriptRoot\..\src\PsSqlTestServer.psd1 -ErrorAction Stop
    }

    Context UnitTests -Tag UnitTest {
        It 'removes an Azure database using an explicit server override without removing the server' {
            # Arrange
            Mock Remove-AzureDatabase {} -ModuleName PsSqlTestServer
            $connection = [Microsoft.Data.SqlClient.SqlConnection]::new()
            $connection | Add-Member -MemberType NoteProperty -Name WasClosed -Value $false
            $connection | Add-Member -MemberType ScriptMethod -Name Close -Value { $this.WasClosed = $true } -Force
            $database = [pscustomobject]@{
                InitialCatalog = 'test-database'
                Backend = 'Azure'
                ResourceGroupName = 'test-group'
                ServerName = 'piped-server'
                RemoveServer = $true
                Connection = $connection
            }

            # Act
            $database | Remove-SqlTestDatabase -ServerName 'test-server'

            # Assert
            $connection.WasClosed | Should -BeTrue
            Should -Invoke Remove-AzureDatabase -ModuleName PsSqlTestServer -Times 1 -Exactly -ParameterFilter {
                $ResourceGroupName -eq 'test-group' -and $ServerName -eq 'test-server' -and
                $DatabaseName -eq 'test-database' -and -not $RemoveServer
            }
        }

        It 'closes Connection when it differs from the effective instance connection' {
            # Arrange
            Mock Invoke-TSqlCommand {} -ModuleName PsSqlTestServer
            $pipedConnection = [Microsoft.Data.SqlClient.SqlConnection]::new()
            $pipedConnection | Add-Member -MemberType NoteProperty -Name WasClosed -Value $false
            $pipedConnection | Add-Member -MemberType ScriptMethod -Name Close -Value { $this.WasClosed = $true } -Force
            $replacementConnection = [Microsoft.Data.SqlClient.SqlConnection]::new()
            $database = [pscustomobject]@{
                InitialCatalog = 'test-database'
                InstanceConnection = $pipedConnection
                Connection = $pipedConnection
            }

            # Act
            $database | Remove-SqlTestDatabase -InstanceConnection $replacementConnection -ErrorAction Stop

            # Assert
            $pipedConnection.WasClosed | Should -BeTrue
            Should -Invoke Invoke-TSqlCommand -ModuleName PsSqlTestServer -Times 3 -Exactly -ParameterFilter {
                [object]::ReferenceEquals($Connection, $replacementConnection)
            }
        }

        It 'accepts explicit Azure removal metadata' {
            # Arrange
            Mock Remove-AzureDatabase {} -ModuleName PsSqlTestServer
            $connection = [Microsoft.Data.SqlClient.SqlConnection]::new()
            $connection | Add-Member -MemberType NoteProperty -Name WasClosed -Value $false
            $connection | Add-Member -MemberType ScriptMethod -Name Close -Value { $this.WasClosed = $true } -Force

            # Act
            Remove-SqlTestDatabase -Name 'test-database' -Backend Azure -ResourceGroupName 'test-group' `
                -ServerName 'test-server' -Connection $connection -ErrorAction Stop

            # Assert
            $connection.WasClosed | Should -BeTrue
            Should -Invoke Remove-AzureDatabase -ModuleName PsSqlTestServer -Times 1 -Exactly -ParameterFilter {
                $ResourceGroupName -eq 'test-group' -and $ServerName -eq 'test-server' -and
                $DatabaseName -eq 'test-database'
            }
        }

        It 'does not route unmarked Azure metadata to Azure removal' {
            # Arrange
            Mock Invoke-TSqlCommand {} -ModuleName PsSqlTestServer
            Mock Remove-AzureDatabase {} -ModuleName PsSqlTestServer
            $database = [pscustomobject]@{
                InitialCatalog = 'test-database'
                InstanceConnection = [Microsoft.Data.SqlClient.SqlConnection]::new()
                ResourceGroupName = 'test-group'
                ServerName = 'test-server'
            }

            # Act
            $database | Remove-SqlTestDatabase -ErrorAction Stop

            # Assert
            Should -Invoke Invoke-TSqlCommand -ModuleName PsSqlTestServer -Times 1 -Exactly -ParameterFilter {
                $Text -eq 'DROP DATABASE [test-database]'
            }
            Should -Invoke Remove-AzureDatabase -ModuleName PsSqlTestServer -Times 0 -Exactly
        }

        Context 'Owned local connections' {
            BeforeEach {
                Mock Invoke-TSqlCommand {} -ModuleName PsSqlTestServer
                $ownedConnection = [Microsoft.Data.SqlClient.SqlConnection]::new()
                $ownedConnection | Add-Member -MemberType NoteProperty -Name WasDisposed -Value $false
                $ownedConnection | Add-Member -MemberType ScriptMethod -Name Dispose -Value { $this.WasDisposed = $true } -Force
                $replacementConnection = [Microsoft.Data.SqlClient.SqlConnection]::new()
                $replacementConnection | Add-Member -MemberType NoteProperty -Name WasDisposed -Value $false
                $replacementConnection | Add-Member -MemberType ScriptMethod -Name Dispose -Value { $this.WasDisposed = $true } -Force
                $databaseConnection = [Microsoft.Data.SqlClient.SqlConnection]::new()
                $databaseConnection | Add-Member -MemberType NoteProperty -Name WasDisposed -Value $false
                $databaseConnection | Add-Member -MemberType ScriptMethod -Name Dispose -Value { $this.WasDisposed = $true } -Force
                $database = [pscustomobject]@{
                    InitialCatalog = 'test-database'
                    InstanceConnection = $ownedConnection
                    DisconnectInstanceConnection = $true
                    Connection = $databaseConnection
                    DisconnectConnection = $true
                }
            }

            It 'accepts explicit owned connection metadata' {
                # Act
                Remove-SqlTestDatabase -Name 'test-database' -InstanceConnection $ownedConnection `
                    -DisconnectInstanceConnection $true `
                    -DisconnectConnection $true -Connection $databaseConnection -ErrorAction Stop

                # Assert
                $ownedConnection.WasDisposed | Should -BeTrue
                $databaseConnection.WasDisposed | Should -BeTrue
                Should -Invoke Invoke-TSqlCommand -ModuleName PsSqlTestServer -Times 3 -Exactly -ParameterFilter {
                    [object]::ReferenceEquals($Connection, $ownedConnection)
                }
            }

            It 'keeps ownership metadata separate for each piped database' {
                # Arrange
                $databaseConnection | Add-Member -MemberType NoteProperty -Name DisposalCount -Value 0
                $databaseConnection | Add-Member -MemberType ScriptMethod -Name Dispose -Value { $this.DisposalCount++ } -Force
                $callerConnection = [Microsoft.Data.SqlClient.SqlConnection]::new()
                $callerConnection | Add-Member -MemberType NoteProperty -Name WasDisposed -Value $false
                $callerConnection | Add-Member -MemberType ScriptMethod -Name Dispose -Value { $this.WasDisposed = $true } -Force
                $otherDatabase = [pscustomobject]@{
                    InitialCatalog = 'other-database'
                    InstanceConnection = $callerConnection
                }

                # Act
                $database, $otherDatabase | Remove-SqlTestDatabase -ErrorAction Stop

                # Assert
                $ownedConnection.WasDisposed | Should -BeTrue
                $databaseConnection.DisposalCount | Should -Be 1
                $callerConnection.WasDisposed | Should -BeFalse
                Should -Invoke Invoke-TSqlCommand -ModuleName PsSqlTestServer -Times 1 -Exactly -ParameterFilter {
                    $Text -eq 'DROP DATABASE [other-database]' -and
                    [object]::ReferenceEquals($Connection, $callerConnection)
                }
            }

            It 'applies piped cleanup flags to explicit connection overrides' {
                # Arrange
                $databaseConnection | Add-Member -MemberType NoteProperty -Name WasClosed -Value $false
                $databaseConnection | Add-Member -MemberType ScriptMethod -Name Close -Value { $this.WasClosed = $true } -Force
                $explicitConnection = [Microsoft.Data.SqlClient.SqlConnection]::new()
                $explicitConnection | Add-Member -MemberType NoteProperty -Name WasClosed -Value $false
                $explicitConnection | Add-Member -MemberType NoteProperty -Name WasDisposed -Value $false
                $explicitConnection | Add-Member -MemberType ScriptMethod -Name Close -Value { $this.WasClosed = $true } -Force
                $explicitConnection | Add-Member -MemberType ScriptMethod -Name Dispose -Value { $this.WasDisposed = $true } -Force

                # Act
                $database | Remove-SqlTestDatabase -Connection $explicitConnection `
                    -InstanceConnection $replacementConnection -ErrorAction Stop

                # Assert
                $databaseConnection.WasClosed | Should -BeFalse
                $databaseConnection.WasDisposed | Should -BeFalse
                $explicitConnection.WasClosed | Should -BeFalse
                $explicitConnection.WasDisposed | Should -BeTrue
                $ownedConnection.WasDisposed | Should -BeFalse
                $replacementConnection.WasDisposed | Should -BeTrue
                Should -Invoke Invoke-TSqlCommand -ModuleName PsSqlTestServer -Times 1 -Exactly -ParameterFilter {
                    $Text -eq 'DROP DATABASE [test-database]' -and
                    [object]::ReferenceEquals($Connection, $replacementConnection)
                }
            }

            It 'respects explicit false cleanup flags for connection overrides' {
                # Arrange
                $explicitConnection = [Microsoft.Data.SqlClient.SqlConnection]::new()
                $explicitConnection | Add-Member -MemberType NoteProperty -Name WasClosed -Value $false
                $explicitConnection | Add-Member -MemberType NoteProperty -Name WasDisposed -Value $false
                $explicitConnection | Add-Member -MemberType ScriptMethod -Name Close -Value { $this.WasClosed = $true } -Force
                $explicitConnection | Add-Member -MemberType ScriptMethod -Name Dispose -Value { $this.WasDisposed = $true } -Force

                # Act
                $database | Remove-SqlTestDatabase -InstanceConnection $replacementConnection -Connection $explicitConnection `
                    -DisconnectInstanceConnection $false -DisconnectConnection $false -ErrorAction Stop

                # Assert
                $explicitConnection.WasClosed | Should -BeTrue
                $explicitConnection.WasDisposed | Should -BeFalse
                $replacementConnection.WasDisposed | Should -BeFalse
                $ownedConnection.WasDisposed | Should -BeFalse
                $databaseConnection.WasDisposed | Should -BeFalse
            }

            It 'does not close a matching connection as a database connection with instance cleanup <Cleanup>' -TestCases @(
                @{ Cleanup = $false }
                @{ Cleanup = $true }
            ) {
                # Arrange
                $databaseConnection | Add-Member -MemberType NoteProperty -Name WasClosed -Value $false
                $databaseConnection | Add-Member -MemberType ScriptMethod -Name Close -Value { $this.WasClosed = $true } -Force

                # Act
                $database | Remove-SqlTestDatabase -InstanceConnection $databaseConnection `
                    -DisconnectInstanceConnection $Cleanup -ErrorAction Stop

                # Assert
                $databaseConnection.WasClosed | Should -BeFalse
                $databaseConnection.WasDisposed | Should -Be $Cleanup
                $ownedConnection.WasDisposed | Should -BeFalse
                Should -Invoke Invoke-TSqlCommand -ModuleName PsSqlTestServer -Times 3 -Exactly -ParameterFilter {
                    [object]::ReferenceEquals($Connection, $databaseConnection)
                }
            }

            It 'keeps connections untouched with WhatIf' {
                # Act
                $database | Remove-SqlTestDatabase -WhatIf

                # Assert
                $ownedConnection.WasDisposed | Should -BeFalse
                $databaseConnection.WasDisposed | Should -BeFalse
                Should -Invoke Invoke-TSqlCommand -ModuleName PsSqlTestServer -Times 0 -Exactly
            }

            It 'respects caller error preference for SQL removal' {
                # Arrange
                Mock Invoke-TSqlCommand {
                    if ( $Text -like 'ALTER DATABASE*' ) { Write-Error 'Alter failed' }
                } -ModuleName PsSqlTestServer
                $errors = @()

                # Act
                $database | Remove-SqlTestDatabase -ErrorAction Continue -ErrorVariable errors 2>$null

                # Assert
                ($errors | ForEach-Object { $_.ToString() }) | Should -Contain 'Alter failed'
                Should -Invoke Invoke-TSqlCommand -ModuleName PsSqlTestServer -Times 0 -Exactly -ParameterFilter { $ErrorAction -eq 'Stop' }
                Should -Invoke Invoke-TSqlCommand -ModuleName PsSqlTestServer -Times 1 -Exactly -ParameterFilter {
                    $Text -eq 'DROP DATABASE [test-database]'
                }
                $ownedConnection.WasDisposed | Should -BeTrue
                $databaseConnection.WasDisposed | Should -BeTrue
            }

            It 'disposes the database connection when a drop with an instance override fails' {
                # Arrange
                Mock Invoke-TSqlCommand {
                    if ( $Text -like 'DROP DATABASE*' ) { throw 'Drop failed' }
                } -ModuleName PsSqlTestServer

                # Act
                $action = { $database | Remove-SqlTestDatabase -InstanceConnection $replacementConnection -ErrorAction Stop }

                # Assert
                $action | Should -Throw '*Drop failed*'
                $ownedConnection.WasDisposed | Should -BeFalse
                $databaseConnection.WasDisposed | Should -BeTrue
                $replacementConnection.WasDisposed | Should -BeTrue
            }

            It 'reports disposal failure when the drop also fails' {
                # Arrange
                Mock Invoke-TSqlCommand {
                    if ( $Text -like 'DROP DATABASE*' ) { throw 'Drop failed' }
                } -ModuleName PsSqlTestServer
                $ownedConnection | Add-Member -MemberType ScriptMethod -Name Dispose -Value { throw 'Dispose failed' } -Force

                # Act
                $action = { $database | Remove-SqlTestDatabase -ErrorAction Stop }

                # Assert
                $action | Should -Throw '*Dispose failed*'
                $databaseConnection.WasDisposed | Should -BeTrue
                Should -Invoke Invoke-TSqlCommand -ModuleName PsSqlTestServer -Times 1 -Exactly -ParameterFilter {
                    $Text -like 'DROP DATABASE*'
                }
            }
        }

        It 'closes the separate database connection before local removal' {
            # Arrange
            Mock Invoke-TSqlCommand {
                if ( -not $databaseConnection.WasClosed ) { throw 'Database connection was not closed before removal' }
            } -ModuleName PsSqlTestServer
            $instanceConnection = [Microsoft.Data.SqlClient.SqlConnection]::new('Data Source=localhost')
            $databaseConnection = [Microsoft.Data.SqlClient.SqlConnection]::new()
            $databaseConnection | Add-Member -MemberType NoteProperty -Name WasClosed -Value $false
            $databaseConnection | Add-Member -MemberType ScriptMethod -Name Close -Value { $this.WasClosed = $true } -Force
            $database = [pscustomobject]@{
                InitialCatalog = 'test-database'
                InstanceConnection = $instanceConnection
                Connection = $databaseConnection
            }

            # Act
            $database | Remove-SqlTestDatabase

            # Assert
            $databaseConnection.WasClosed | Should -BeTrue
            Should -Invoke Invoke-TSqlCommand -ModuleName PsSqlTestServer -Times 3 -Exactly
        }

        It 'does not close or remove an Azure database with WhatIf' {
            # Arrange
            Mock Remove-AzureDatabase {} -ModuleName PsSqlTestServer
            Mock Write-Verbose {} -ModuleName PsSqlTestServer
            $connection = [Microsoft.Data.SqlClient.SqlConnection]::new()
            $connection | Add-Member -MemberType NoteProperty -Name WasClosed -Value $false
            $connection | Add-Member -MemberType ScriptMethod -Name Close -Value { $this.WasClosed = $true } -Force
            $database = [pscustomobject]@{
                InitialCatalog = 'test-database'
                Backend = 'Azure'
                ResourceGroupName = 'test-group'
                ServerName = 'test-server'
                Connection = $connection
            }

            # Act
            $database | Remove-SqlTestDatabase -WhatIf

            # Assert
            $connection.WasClosed | Should -BeFalse
            Should -Invoke Remove-AzureDatabase -ModuleName PsSqlTestServer -Times 0 -Exactly
            Should -Invoke Write-Verbose -ModuleName PsSqlTestServer -Times 0 -Exactly
        }

        It 'rejects multiple valid <Source> database connections before cleanup' -TestCases @(
            @{ Source = 'explicit' }
            @{ Source = 'piped' }
        ) {
            # Arrange
            Mock Invoke-TSqlCommand {} -ModuleName PsSqlTestServer
            $instanceConnection = [Microsoft.Data.SqlClient.SqlConnection]::new()
            $firstConnection = [Microsoft.Data.SqlClient.SqlConnection]::new()
            $firstConnection | Add-Member -MemberType NoteProperty -Name WasClosed -Value $false
            $firstConnection | Add-Member -MemberType ScriptMethod -Name Close -Value { $this.WasClosed = $true } -Force
            $secondConnection = [Microsoft.Data.SqlClient.SqlConnection]::new()
            $secondConnection | Add-Member -MemberType NoteProperty -Name WasClosed -Value $false
            $secondConnection | Add-Member -MemberType ScriptMethod -Name Close -Value { $this.WasClosed = $true } -Force
            $database = [pscustomobject]@{
                InitialCatalog = 'test-database'
                InstanceConnection = $instanceConnection
            }
            $connections = @($firstConnection, $secondConnection)
            $parameters = @{}
            if ( $Source -eq 'piped' ) {
                $database | Add-Member Connection $connections
            }
            else {
                $parameters.Connection = $connections
            }

            # Act
            $action = { $database | Remove-SqlTestDatabase @parameters -ErrorAction Stop }

            # Assert
            $action | Should -Throw
            $firstConnection.WasClosed | Should -BeFalse
            $secondConnection.WasClosed | Should -BeFalse
            Should -Invoke Invoke-TSqlCommand -ModuleName PsSqlTestServer -Times 0 -Exactly
        }

        It 'rejects a <Source> connection from another ADO.NET SQL client' -TestCases @(
            @{ Source = 'explicit' }
            @{ Source = 'piped' }
        ) {
            # Arrange
            Mock Invoke-TSqlCommand {} -ModuleName PsSqlTestServer
            $databaseConnection = [System.Data.SqlClient.SqlConnection]::new()
            $databaseConnection | Add-Member -MemberType NoteProperty -Name WasClosed -Value $false
            $databaseConnection | Add-Member -MemberType ScriptMethod -Name Close -Value { $this.WasClosed = $true } -Force
            $database = [pscustomobject]@{
                InitialCatalog = 'test-database'
                InstanceConnection = [Microsoft.Data.SqlClient.SqlConnection]::new()
            }
            $parameters = @{}
            if ( $Source -eq 'piped' ) {
                $database | Add-Member Connection $databaseConnection
            }
            else {
                $parameters.Connection = $databaseConnection
            }

            # Act
            $action = { $database | Remove-SqlTestDatabase @parameters -ErrorAction Stop }

            # Assert
            $action | Should -Throw
            $databaseConnection.WasClosed | Should -BeFalse
            Should -Invoke Invoke-TSqlCommand -ModuleName PsSqlTestServer -Times 0 -Exactly
        }

        It 'requires an instance connection for local removal' {
            # Arrange
            Mock Invoke-TSqlCommand {} -ModuleName PsSqlTestServer
            $errors = @()

            # Act
            Remove-SqlTestDatabase -Name 'test-database' -ErrorVariable errors -ErrorAction SilentlyContinue

            # Assert
            $errors | Should -Not -BeNullOrEmpty
            $errors[0] | Should -BeLike '*InstanceConnection is required*'
            Should -Invoke Invoke-TSqlCommand -ModuleName PsSqlTestServer -Times 0 -Exactly
        }

        It 'removes local and Azure databases from the same pipeline' {
            # Arrange
            Mock Invoke-TSqlCommand {} -ModuleName PsSqlTestServer
            Mock Remove-AzureDatabase {} -ModuleName PsSqlTestServer
            $localDatabase = [pscustomobject]@{
                InitialCatalog = 'local-database'
                InstanceConnection = [Microsoft.Data.SqlClient.SqlConnection]::new()
            }
            $azureDatabase = [pscustomobject]@{
                InitialCatalog = 'azure-database'
                Backend = 'Azure'
                ResourceGroupName = 'test-group'
                ServerName = 'test-server'
            }

            # Act
            $localDatabase, $azureDatabase | Remove-SqlTestDatabase

            # Assert
            Should -Invoke Invoke-TSqlCommand -ModuleName PsSqlTestServer -Times 1 -Exactly -ParameterFilter {
                $Text -eq 'DROP DATABASE [local-database]'
            }
            Should -Invoke Remove-AzureDatabase -ModuleName PsSqlTestServer -Times 1 -Exactly -ParameterFilter {
                $DatabaseName -eq 'azure-database'
            }
        }
    }

    Context IntegrationTests -Tag IntegrationTest {
        Context Instance {
        BeforeAll {
            $Instance = New-SqlTestInstance
            $InstanceConnection = $Instance | Connect-TSqlInstance
        }

        AfterAll {
            if ( $Instance ) {
                $Instance | Remove-SqlTestInstance
            }
            if ( $InstanceConnection ) {
                Disconnect-TSqlInstance -Connection $InstanceConnection
            }
        }

        Context Database {
            BeforeEach {
                $Database = New-SqlTestDatabase -Instance $Instance -InstanceConnection $InstanceConnection
            }

            It 'Removes the database' {
                # Act
                $Database | Remove-SqlTestDatabase

                # Assert
                {
                    $SqlConnection = $Database | Connect-TSqlInstance -ErrorAction Stop
                } | Should -Throw
            }
        }
        }
    }
}
