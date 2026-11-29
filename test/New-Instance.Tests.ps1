#Requires -Modules @{ ModuleName='Pester'; ModuleVersion='5.0.0' }

Describe New-Instance {

    BeforeAll {
        Import-Module $PSScriptRoot\..\src\PsSqlTestServer.psd1 -ErrorAction Stop
    }

    Context UnitTests -Tag UnitTest {
        BeforeEach {
            Mock Test-LocalDb { $true } -ModuleName PsSqlTestServer
            Mock Test-Docker { $true } -ModuleName PsSqlTestServer
            Mock Test-Azure { $true } -ModuleName PsSqlTestServer
            Mock New-LocalInstance { [pscustomobject]@{ IsLocalDb = $true } } -ModuleName PsSqlTestServer
            Mock New-DockerInstance { [pscustomobject]@{ IsDocker = $true } } -ModuleName PsSqlTestServer
            Mock New-AzureInstance {
                [pscustomobject]@{ ServerName = 'test-server'; ResourceGroupName = 'test-group' }
            } -ModuleName PsSqlTestServer
        }

        It 'does not query or create providers when WhatIf is specified' {
            # Arrange
            Mock Test-LocalDb { $true } -ModuleName PsSqlTestServer
            Mock New-LocalInstance {} -ModuleName PsSqlTestServer

            # Act
            $instance = New-SqlTestInstance -WhatIf

            # Assert
            $instance | Should -BeNullOrEmpty
            Should -Invoke Test-LocalDb -ModuleName PsSqlTestServer -Times 1
            Should -Invoke New-LocalInstance -ModuleName PsSqlTestServer -Times 1 -Exactly -ParameterFilter {
                $WhatIf
            }
        }

        It 'selects the first available backend without considering Azure unless allowed' -TestCases @(
            @{ LocalAvailable = $true; DockerAvailable = $true; AllowAzure = $false; Expected = 'LocalDb' }
            @{ LocalAvailable = $false; DockerAvailable = $true; AllowAzure = $false; Expected = 'Docker' }
            @{ LocalAvailable = $false; DockerAvailable = $false; AllowAzure = $true; Expected = 'Azure' }
        ) {
            # Arrange
            Mock Test-LocalDb { $LocalAvailable } -ModuleName PsSqlTestServer
            Mock Test-Docker { $DockerAvailable } -ModuleName PsSqlTestServer

            # Act
            $instance = New-SqlTestInstance -AllowBillableResources:$AllowAzure

            # Assert
            $instance.Backend | Should -Be $Expected
            if ( $Expected -eq 'Azure' ) {
                $instance.RemoveServer | Should -BeTrue
                Should -Invoke New-AzureInstance -ModuleName PsSqlTestServer -Times 1 -Exactly -ParameterFilter {
                    $FirewallRule -eq 'justme'
                }
            }
            else {
                Should -Invoke Test-Azure -ModuleName PsSqlTestServer -Times 0 -Exactly
            }
        }

        It 'selects an explicitly requested backend' -TestCases @(
            @{ Requested = 'LocalDb' }
            @{ Requested = 'Docker' }
            @{ Requested = 'Azure' }
        ) {
            # Act
            $instance = New-SqlTestInstance -Backend $Requested -AllowBillableResources

            # Assert
            $instance.Backend | Should -Be $Requested
        }

        It 'removes an Azure server returned by generic creation' {
            # Arrange
            Mock Remove-AzureInstance {} -ModuleName PsSqlTestServer

            # Act
            $instance = New-SqlTestInstance -Backend Azure -AllowBillableResources
            $instance | Remove-SqlTestInstance

            # Assert
            Should -Invoke Remove-AzureInstance -ModuleName PsSqlTestServer -Times 1 -Exactly -ParameterFilter {
                $ServerName -eq 'test-server' -and $ResourceGroupName -eq 'test-group'
            }
        }

        It 'excludes multiple backends during automatic selection' {
            # Act
            $instance = New-SqlTestInstance -ExcludeBackend LocalDb, Docker -AllowBillableResources

            # Assert
            $instance.Backend | Should -Be 'Azure'
            Should -Invoke Test-LocalDb -ModuleName PsSqlTestServer -Times 0 -Exactly
            Should -Invoke Test-Docker -ModuleName PsSqlTestServer -Times 0 -Exactly
        }

        It 'rejects an explicitly excluded backend' {
            # Act
            $action = { New-SqlTestInstance -Backend Docker -ExcludeBackend Docker -ErrorAction Stop }

            # Assert
            $action | Should -Throw '*cannot be selected and excluded*'
            Should -Invoke New-DockerInstance -ModuleName PsSqlTestServer -Times 0 -Exactly
        }

        It 'requires billing opt-in for explicit Azure selection' {
            # Arrange
            $errors = @()

            # Act
            $instance = New-SqlTestInstance -Backend Azure -ErrorAction SilentlyContinue -ErrorVariable errors

            # Assert
            $instance | Should -BeNullOrEmpty
            $errors[0] | Should -BeLike '*requires -AllowBillableResources*'
            Should -Invoke Test-Azure -ModuleName PsSqlTestServer -Times 0 -Exactly
            Should -Invoke New-AzureInstance -ModuleName PsSqlTestServer -Times 0 -Exactly
        }

        It 'does not consider Azure in automatic selection without billing opt-in' {
            # Arrange
            Mock Test-LocalDb { $false } -ModuleName PsSqlTestServer
            Mock Test-Docker { $false } -ModuleName PsSqlTestServer

            # Act
            $action = { New-SqlTestInstance -ErrorAction Stop }

            # Assert
            $action | Should -Throw '*No eligible SQL server provider*'
            Should -Invoke Test-Azure -ModuleName PsSqlTestServer -Times 0 -Exactly
            Should -Invoke New-AzureInstance -ModuleName PsSqlTestServer -Times 0 -Exactly
        }

        It 'reports an unavailable explicitly selected backend' {
            # Arrange
            Mock Test-Docker { $false } -ModuleName PsSqlTestServer

            # Act
            $action = { New-SqlTestInstance -Backend Docker -ErrorAction Stop }

            # Assert
            $action | Should -Throw '*No eligible SQL server provider*'
            Should -Invoke New-DockerInstance -ModuleName PsSqlTestServer -Times 0 -Exactly
        }

        It 'forwards WhatIf to Azure without returning fixture metadata' {
            # Arrange
            Mock New-AzureInstance {} -ModuleName PsSqlTestServer

            # Act
            $instance = New-SqlTestInstance -Backend Azure -AllowBillableResources -WhatIf

            # Assert
            $instance | Should -BeNullOrEmpty
            Should -Invoke New-AzureInstance -ModuleName PsSqlTestServer -Times 1 -Exactly -ParameterFilter {
                $WhatIf -and $FirewallRule -eq 'justme'
            }
        }

        It 'rejects invalid backend exclusions' {
            # Act
            $action = { New-SqlTestInstance -ExcludeBackend LocalDb, Invalid }

            # Assert
            $action | Should -Throw
            Should -Invoke New-LocalInstance -ModuleName PsSqlTestServer -Times 0 -Exactly
        }
    }

    Context IntegrationTests -Tag IntegrationTest {
        AfterEach {
            if ( $Instance ) {
                $Instance | Remove-SqlTestInstance
            }
        }

        It 'creates a SQL server when a provider is available' {
            # Act
            $Instance = New-SqlTestInstance

            # Assert
            $Instance | Should -Not -BeNullOrEmpty
            $Instance.ConnectionString | Should -Not -BeNullOrEmpty
            $Instance.DataSource | Should -Not -BeNullOrEmpty
        }

        It 'creates SQL servers with unique data sources' {
            # Act
            $Instance = @((New-SqlTestInstance), (New-SqlTestInstance))

            # Assert
            $Instance.Count | Should -Be 2
            $Instance[0].DataSource | Should -Not -Be $Instance[1].DataSource -Because 'two instances must have unique names'
        }
    }
}
