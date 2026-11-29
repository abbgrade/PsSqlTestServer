#Requires -Modules @{ ModuleName='Pester'; ModuleVersion='5.0.0' }

Describe Remove-Database {

    BeforeAll {
        Import-Module $PSScriptRoot\..\src\PsSqlTestServer.psd1 -ErrorAction Stop
    }

    Context UnitTests -Tag UnitTest {
        It 'does not remove a database when WhatIf is specified' {
            # Arrange
            Mock Invoke-TSqlCommand {} -ModuleName PsSqlTestServer
            $connection = [Microsoft.Data.SqlClient.SqlConnection]::new()

            # Act
            Remove-SqlTestDatabase -Name 'test-database' -InstanceConnection $connection -WhatIf

            # Assert
            Should -Invoke Invoke-TSqlCommand -ModuleName PsSqlTestServer -Times 0
        }

        It 'removes an Azure database without removing its server' {
            # Arrange
            Mock Remove-AzureDatabase {} -ModuleName PsSqlTestServer
            Mock Write-Verbose {} -ModuleName PsSqlTestServer
            $connection = [pscustomobject]@{ WasClosed = $false }
            $connection | Add-Member -MemberType ScriptMethod -Name Close -Value { $this.WasClosed = $true }
            $database = [pscustomobject]@{
                InitialCatalog = 'test-database'
                ResourceGroupName = 'test-group'
                ServerName = 'test-server'
                RemoveServer = $true
                Connection = $connection
            }

            # Act
            $database | Remove-SqlTestDatabase

            # Assert
            $connection.WasClosed | Should -BeTrue
            Should -Invoke Remove-AzureDatabase -ModuleName PsSqlTestServer -Times 1 -Exactly -ParameterFilter {
                $ResourceGroupName -eq 'test-group' -and $ServerName -eq 'test-server' -and
                $DatabaseName -eq 'test-database' -and -not $RemoveServer
            }
            Should -Invoke Write-Verbose -ModuleName PsSqlTestServer -Times 1 -Exactly -ParameterFilter {
                $Message -eq "Removing Azure SQL database 'test-database' from server 'test-server' in resource group 'test-group'."
            }
            Should -Invoke Write-Verbose -ModuleName PsSqlTestServer -Times 1 -Exactly -ParameterFilter {
                $Message -eq "Closing the connection to database 'test-database'."
            }
        }

        It 'does not close the instance connection when removing a local database' {
            # Arrange
            Mock Invoke-TSqlCommand {} -ModuleName PsSqlTestServer
            $connection = [Microsoft.Data.SqlClient.SqlConnection]::new()
            $connection | Add-Member -MemberType NoteProperty -Name WasClosed -Value $false
            $connection | Add-Member -MemberType ScriptMethod -Name Close -Value { $this.WasClosed = $true } -Force
            $database = [pscustomobject]@{
                InitialCatalog = 'test-database'
                InstanceConnection = $connection
                Connection = $connection
            }

            # Act
            $database | Remove-SqlTestDatabase

            # Assert
            $connection.WasClosed | Should -BeFalse
            Should -Invoke Invoke-TSqlCommand -ModuleName PsSqlTestServer -Times 3 -Exactly
        }

        It 'closes the separate database connection before local removal' {
            # Arrange
            Mock Invoke-TSqlCommand {} -ModuleName PsSqlTestServer
            Mock Write-Verbose {} -ModuleName PsSqlTestServer
            $instanceConnection = [Microsoft.Data.SqlClient.SqlConnection]::new('Data Source=localhost')
            $databaseConnection = [pscustomobject]@{ WasClosed = $false }
            $databaseConnection | Add-Member -MemberType ScriptMethod -Name Close -Value { $this.WasClosed = $true }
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
            Should -Invoke Write-Verbose -ModuleName PsSqlTestServer -Times 1 -Exactly -ParameterFilter {
                $Message -eq "Removing local database 'test-database' from instance 'localhost'."
            }
        }

        It 'does not close or remove an Azure database with WhatIf' {
            # Arrange
            Mock Remove-AzureDatabase {} -ModuleName PsSqlTestServer
            Mock Write-Verbose {} -ModuleName PsSqlTestServer
            $connection = [pscustomobject]@{ WasClosed = $false }
            $connection | Add-Member -MemberType ScriptMethod -Name Close -Value { $this.WasClosed = $true }
            $database = [pscustomobject]@{
                InitialCatalog = 'test-database'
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
