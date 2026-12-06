#Requires -Modules @{ ModuleName='Pester'; ModuleVersion='5.0.0' }

Describe New-Instance {

    BeforeAll {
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
            Mock Test-LocalDb { $true } -ModuleName PsSqlTestServer
            Mock Test-Docker { $true } -ModuleName PsSqlTestServer
            Mock Test-Azure { $true } -ModuleName PsSqlTestServer
            Mock New-LocalInstance { [pscustomobject]@{ IsLocalDb = $true; Backend = 'LocalDb' } } -ModuleName PsSqlTestServer
            Mock New-DockerInstance { [pscustomobject]@{ IsDocker = $true; Backend = 'Docker' } } -ModuleName PsSqlTestServer
            Mock New-AzureInstance {
                [pscustomobject]@{ Backend = 'Azure'; ServerName = 'test-server'; ResourceGroupName = 'test-group' }
            } -ModuleName PsSqlTestServer
        }

        AfterEach {
            Set-Location $previousLocation
            $env:PSSQLTESTSERVER_ALLOW_BILLABLE_RESOURCES = $previousConsent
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

        It 'accepts a <Requested> provider result that already has a backend' -TestCases @(
            @{ Requested = 'LocalDb' }
            @{ Requested = 'Docker' }
            @{ Requested = 'Azure' }
        ) {
            # Act
            $instance = New-SqlTestInstance -Backend $Requested -AllowBillableResources -ErrorAction Stop

            # Assert
            $instance.Backend | Should -Be $Requested
            if ( $Requested -eq 'Azure' ) {
                $instance.RemoveServer | Should -BeTrue
            }
        }

        It 'finds consent in the calling script directory' {
            # Arrange
            $callerDirectory = Join-Path $TestDrive (New-Guid)
            New-Item -ItemType Directory -Path $callerDirectory | Out-Null
            Set-Content -LiteralPath (Join-Path $callerDirectory '.PsSqlTestServer.settings.json') `
                -Value '{"AllowBillableResources":true}'
            $callerScript = Join-Path $callerDirectory 'create-instance.ps1'
            Set-Content -LiteralPath $callerScript -Value 'New-SqlTestInstance -Backend Azure'

            # Act
            $instance = & $callerScript

            # Assert
            $instance.Backend | Should -Be 'Azure'
            Should -Invoke New-AzureInstance -ModuleName PsSqlTestServer -Times 1 -Exactly
        }

        It 'does not let invalid environment consent fall back to file consent' {
            # Arrange
            $env:PSSQLTESTSERVER_ALLOW_BILLABLE_RESOURCES = 'invalid'
            Set-Content -LiteralPath (Join-Path (Get-Location).Path '.PsSqlTestServer.settings.json') `
                -Value '{"AllowBillableResources":true}'
            $warnings = @()

            # Act
            $instance = New-SqlTestInstance -Backend Azure -WarningVariable warnings -ErrorAction SilentlyContinue

            # Assert
            $instance | Should -BeNullOrEmpty
            $warnings | Should -BeNullOrEmpty
            Should -Invoke New-AzureInstance -ModuleName PsSqlTestServer -Times 0 -Exactly
        }

        It 'denies a non-boolean settings value without warning' {
            # Arrange
            Set-Content -LiteralPath (Join-Path (Get-Location).Path '.PsSqlTestServer.settings.json') `
                -Value '{"AllowBillableResources":"false"}'
            $warnings = @()

            # Act
            $instance = New-SqlTestInstance -Backend Azure -WarningVariable warnings -ErrorAction SilentlyContinue

            # Assert
            $instance | Should -BeNullOrEmpty
            $warnings | Should -BeNullOrEmpty
            Should -Invoke New-AzureInstance -ModuleName PsSqlTestServer -Times 0 -Exactly
        }

        It 'does not read the file when the environment grants consent' {
            # Arrange
            $env:PSSQLTESTSERVER_ALLOW_BILLABLE_RESOURCES = 'true'
            Set-Content -LiteralPath (Join-Path (Get-Location).Path '.PsSqlTestServer.settings.json') -Value '{'

            # Act
            $instance = New-SqlTestInstance -Backend Azure

            # Assert
            $instance.Backend | Should -Be 'Azure'
            Should -Invoke New-AzureInstance -ModuleName PsSqlTestServer -Times 1 -Exactly
        }

        It 'rejects a malformed settings file before checking Azure' {
            # Arrange
            Set-Content -LiteralPath (Join-Path (Get-Location).Path '.PsSqlTestServer.settings.json') -Value '{'

            # Act
            $action = { New-SqlTestInstance -Backend Azure -ErrorAction Continue }

            # Assert
            $action | Should -Throw
            Should -Invoke Test-Azure -ModuleName PsSqlTestServer -Times 0 -Exactly
            Should -Invoke New-AzureInstance -ModuleName PsSqlTestServer -Times 0 -Exactly
        }

        It 'lets an explicit grant override invalid configured consent' {
            # Arrange
            $env:PSSQLTESTSERVER_ALLOW_BILLABLE_RESOURCES = 'invalid'

            # Act
            $instance = New-SqlTestInstance -Backend Azure -AllowBillableResources

            # Assert
            $instance.Backend | Should -Be 'Azure'
            Should -Invoke New-AzureInstance -ModuleName PsSqlTestServer -Times 1 -Exactly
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
            $errors[0] | Should -BeLike '*No eligible SQL server provider*'
            Should -Invoke Test-Azure -ModuleName PsSqlTestServer -Times 0 -Exactly
            Should -Invoke New-AzureInstance -ModuleName PsSqlTestServer -Times 0 -Exactly
        }

        It 'selects Azure automatically when <Source> grants consent' -TestCases @(
            @{ Source = 'environment' }
            @{ Source = 'settings file' }
        ) {
            # Arrange
            if ( $Source -eq 'environment' ) {
                $env:PSSQLTESTSERVER_ALLOW_BILLABLE_RESOURCES = 'TrUe'
            }
            else {
                $env:PSSQLTESTSERVER_ALLOW_BILLABLE_RESOURCES = $null
                Set-Content -LiteralPath (Join-Path (Get-Location).Path '.PsSqlTestServer.settings.json') `
                    -Value '{"AllowBillableResources":true}'
            }
            Mock Test-LocalDb { $false } -ModuleName PsSqlTestServer
            Mock Test-Docker { $false } -ModuleName PsSqlTestServer

            # Act
            $instance = New-SqlTestInstance -AllowBillableResources:$false

            # Assert
            $instance.Backend | Should -Be 'Azure'
            Should -Invoke Test-Azure -ModuleName PsSqlTestServer -Times 1 -Exactly
            Should -Invoke New-AzureInstance -ModuleName PsSqlTestServer -Times 1 -Exactly
        }

        It 'does not consider Azure automatically when no source grants consent' {
            # Arrange
            $env:PSSQLTESTSERVER_ALLOW_BILLABLE_RESOURCES = 'false'
            Set-Content -LiteralPath (Join-Path (Get-Location).Path '.PsSqlTestServer.settings.json') `
                -Value '{"AllowBillableResources":false}'
            Mock Test-LocalDb { $false } -ModuleName PsSqlTestServer
            Mock Test-Docker { $false } -ModuleName PsSqlTestServer

            # Act
            $action = { New-SqlTestInstance -AllowBillableResources:$false -ErrorAction Stop }

            # Assert
            $action | Should -Throw '*No eligible SQL server provider*'
            Should -Invoke Test-Azure -ModuleName PsSqlTestServer -Times 0 -Exactly
            Should -Invoke New-AzureInstance -ModuleName PsSqlTestServer -Times 0 -Exactly
        }

        It 'does not read consent when a local provider is selected or Azure is excluded' -TestCases @(
            @{ LocalAvailable = $true; DockerAvailable = $true; ExcludeAzure = $false; Expected = 'LocalDb' }
            @{ LocalAvailable = $false; DockerAvailable = $true; ExcludeAzure = $false; Expected = 'Docker' }
            @{ LocalAvailable = $false; DockerAvailable = $false; ExcludeAzure = $true; Expected = $null }
        ) {
            # Arrange
            Set-Content -LiteralPath (Join-Path (Get-Location).Path '.PsSqlTestServer.settings.json') -Value '{'
            Mock Test-LocalDb { $LocalAvailable } -ModuleName PsSqlTestServer
            Mock Test-Docker { $DockerAvailable } -ModuleName PsSqlTestServer

            # Act
            $parameters = @{}
            if ( $ExcludeAzure ) {
                $parameters.ExcludeBackend = 'Azure'
            }
            $instance = New-SqlTestInstance @parameters -ErrorAction SilentlyContinue

            # Assert
            $instance.Backend | Should -Be $Expected
            Should -Invoke Test-Azure -ModuleName PsSqlTestServer -Times 0 -Exactly
            Should -Invoke New-AzureInstance -ModuleName PsSqlTestServer -Times 0 -Exactly
        }

        It 'denies invalid configured consent during automatic selection' {
            # Arrange
            $env:PSSQLTESTSERVER_ALLOW_BILLABLE_RESOURCES = 'invalid'
            Mock Test-LocalDb { $false } -ModuleName PsSqlTestServer
            Mock Test-Docker { $false } -ModuleName PsSqlTestServer
            $warnings = @()

            # Act
            $instance = New-SqlTestInstance -WarningVariable warnings -ErrorAction SilentlyContinue

            # Assert
            $instance | Should -BeNullOrEmpty
            $warnings | Should -BeNullOrEmpty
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

        It 'does not select Azure when prerequisites are unavailable' -TestCases @(
            @{ Requested = 'Auto' }
            @{ Requested = 'Azure' }
        ) {
            # Arrange
            Mock Test-LocalDb { $false } -ModuleName PsSqlTestServer
            Mock Test-Docker { $false } -ModuleName PsSqlTestServer
            Mock Test-Azure { $false } -ModuleName PsSqlTestServer

            # Act
            $action = { New-SqlTestInstance -Backend $Requested -AllowBillableResources -ErrorAction Stop }

            # Assert
            $action | Should -Throw '*No eligible SQL server provider*'
            Should -Invoke Test-Azure -ModuleName PsSqlTestServer -Times 1 -Exactly
            Should -Invoke New-AzureInstance -ModuleName PsSqlTestServer -Times 0 -Exactly
        }

        It 'forwards WhatIf when configured consent makes Azure eligible automatically' {
            # Arrange
            $env:PSSQLTESTSERVER_ALLOW_BILLABLE_RESOURCES = 'true'
            Mock Test-LocalDb { $false } -ModuleName PsSqlTestServer
            Mock Test-Docker { $false } -ModuleName PsSqlTestServer
            Mock New-AzureInstance {} -ModuleName PsSqlTestServer

            # Act
            $instance = New-SqlTestInstance -WhatIf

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
