#Requires -Modules @{ ModuleName='Pester'; ModuleVersion='5.0.0' }

Describe Test-Backend {

    BeforeAll {
        Import-Module $PSScriptRoot\..\src\PsSqlTestServer.psd1 -ErrorAction Stop
    }

    Context UnitTests -Tag UnitTest {
        Context 'Mocked consent' {
            BeforeEach {
                Mock Test-LocalDb { $false } -ModuleName PsSqlTestServer
                Mock Test-Docker { $false } -ModuleName PsSqlTestServer
                Mock Test-AzureConsent { $false } -ModuleName PsSqlTestServer
                Mock Test-Azure { $false } -ModuleName PsSqlTestServer
            }

            It 'returns one Boolean and stops after LocalDB is available' {
                # Arrange
                Mock Test-LocalDb { $true } -ModuleName PsSqlTestServer

                # Act
                $result = @(Test-SqlTestBackend)

                # Assert
                $result.Count | Should -Be 1
                $result[0] | Should -BeOfType [bool]
                $result[0] | Should -BeTrue
                Should -Invoke Test-Docker -ModuleName PsSqlTestServer -Times 0 -Exactly
                Should -Invoke Test-AzureConsent -ModuleName PsSqlTestServer -Times 0 -Exactly
                Should -Invoke Test-Azure -ModuleName PsSqlTestServer -Times 0 -Exactly
            }

            It 'requires configured consent for an explicitly selected Azure backend' {
                # Arrange
                Mock Test-Azure { $true } -ModuleName PsSqlTestServer

                # Act
                $result = Test-SqlTestBackend -Backend Azure

                # Assert
                $result | Should -BeFalse
                Should -Invoke Test-LocalDb -ModuleName PsSqlTestServer -Times 0 -Exactly
                Should -Invoke Test-Docker -ModuleName PsSqlTestServer -Times 0 -Exactly
                Should -Invoke Test-AzureConsent -ModuleName PsSqlTestServer -Times 1 -Exactly
                Should -Invoke Test-Azure -ModuleName PsSqlTestServer -Times 0 -Exactly
            }

            It 'checks Docker after LocalDB is unavailable and stops on success' {
                # Arrange
                Mock Test-Docker { $true } -ModuleName PsSqlTestServer

                # Act
                $result = Test-SqlTestBackend

                # Assert
                $result | Should -BeOfType [bool]
                $result | Should -BeTrue
                Should -Invoke Test-LocalDb -ModuleName PsSqlTestServer -Times 1 -Exactly
                Should -Invoke Test-AzureConsent -ModuleName PsSqlTestServer -Times 0 -Exactly
                Should -Invoke Test-Azure -ModuleName PsSqlTestServer -Times 0 -Exactly
            }

            It 'checks only the explicitly selected <Backend> backend' -TestCases @(
                @{ Backend = 'LocalDb'; LocalDbCalls = 1; DockerCalls = 0; AzureCalls = 0 }
                @{ Backend = 'Docker'; LocalDbCalls = 0; DockerCalls = 1; AzureCalls = 0 }
                @{ Backend = 'Azure'; LocalDbCalls = 0; DockerCalls = 0; AzureCalls = 1 }
            ) {
                # Arrange
                Mock Test-LocalDb { $true } -ModuleName PsSqlTestServer
                Mock Test-Docker { $true } -ModuleName PsSqlTestServer
                Mock Test-AzureConsent { $true } -ModuleName PsSqlTestServer
                Mock Test-Azure { $true } -ModuleName PsSqlTestServer

                # Act
                $result = Test-SqlTestBackend -Backend $Backend

                # Assert
                $result | Should -BeTrue
                Should -Invoke Test-LocalDb -ModuleName PsSqlTestServer -Times $LocalDbCalls -Exactly
                Should -Invoke Test-Docker -ModuleName PsSqlTestServer -Times $DockerCalls -Exactly
                Should -Invoke Test-AzureConsent -ModuleName PsSqlTestServer -Times $AzureCalls -Exactly
                Should -Invoke Test-Azure -ModuleName PsSqlTestServer -Times $AzureCalls -Exactly
            }

            It 'does not fall back when the explicitly selected backend is unavailable' {
                # Act
                $result = Test-SqlTestBackend -Backend LocalDb

                # Assert
                $result | Should -BeOfType [bool]
                $result | Should -BeFalse
                Should -Invoke Test-LocalDb -ModuleName PsSqlTestServer -Times 1 -Exactly
                Should -Invoke Test-Docker -ModuleName PsSqlTestServer -Times 0 -Exactly
                Should -Invoke Test-AzureConsent -ModuleName PsSqlTestServer -Times 0 -Exactly
            }

            It 'skips excluded providers during automatic selection' {
                # Arrange
                Mock Test-Docker { $true } -ModuleName PsSqlTestServer

                # Act
                $result = Test-SqlTestBackend -ExcludeBackend LocalDb

                # Assert
                $result | Should -BeTrue
                Should -Invoke Test-LocalDb -ModuleName PsSqlTestServer -Times 0 -Exactly
                Should -Invoke Test-Docker -ModuleName PsSqlTestServer -Times 1 -Exactly
                Should -Invoke Test-AzureConsent -ModuleName PsSqlTestServer -Times 0 -Exactly
            }

            It 'checks Azure only after both local providers fail and consent is granted' {
                # Arrange
                Mock Test-AzureConsent { $true } -ModuleName PsSqlTestServer
                Mock Test-Azure { $true } -ModuleName PsSqlTestServer

                # Act
                $result = Test-SqlTestBackend

                # Assert
                $result | Should -BeOfType [bool]
                $result | Should -BeTrue
                Should -Invoke Test-LocalDb -ModuleName PsSqlTestServer -Times 1 -Exactly
                Should -Invoke Test-Docker -ModuleName PsSqlTestServer -Times 1 -Exactly
                Should -Invoke Test-AzureConsent -ModuleName PsSqlTestServer -Times 1 -Exactly
                Should -Invoke Test-Azure -ModuleName PsSqlTestServer -Times 1 -Exactly
            }

            It 'does not check Azure when it is excluded' {
                # Arrange
                Mock Test-AzureConsent { $true } -ModuleName PsSqlTestServer
                Mock Test-Azure { $true } -ModuleName PsSqlTestServer

                # Act
                $result = Test-SqlTestBackend -ExcludeBackend Azure

                # Assert
                $result | Should -BeFalse
                Should -Invoke Test-AzureConsent -ModuleName PsSqlTestServer -Times 0 -Exactly
                Should -Invoke Test-Azure -ModuleName PsSqlTestServer -Times 0 -Exactly
            }

            It 'checks Azure after excluding both local providers' {
                # Arrange
                Mock Test-AzureConsent { $true } -ModuleName PsSqlTestServer
                Mock Test-Azure { $true } -ModuleName PsSqlTestServer

                # Act
                $result = Test-SqlTestBackend -ExcludeBackend LocalDb, Docker

                # Assert
                $result | Should -BeTrue
                Should -Invoke Test-LocalDb -ModuleName PsSqlTestServer -Times 0 -Exactly
                Should -Invoke Test-Docker -ModuleName PsSqlTestServer -Times 0 -Exactly
                Should -Invoke Test-AzureConsent -ModuleName PsSqlTestServer -Times 1 -Exactly
                Should -Invoke Test-Azure -ModuleName PsSqlTestServer -Times 1 -Exactly
            }

            It 'rejects a selected backend that is also excluded' {
                # Act
                $action = {
                    Test-SqlTestBackend -Backend Docker -ExcludeBackend Docker -ErrorAction Stop
                }

                # Assert
                $action | Should -Throw '*cannot be selected and excluded*'
                Should -Invoke Test-LocalDb -ModuleName PsSqlTestServer -Times 0 -Exactly
                Should -Invoke Test-Docker -ModuleName PsSqlTestServer -Times 0 -Exactly
                Should -Invoke Test-AzureConsent -ModuleName PsSqlTestServer -Times 0 -Exactly
            }

            It 'rejects invalid <Parameter> values' -TestCases @(
                @{ Parameter = 'Backend'; Parameters = @{ Backend = 'Invalid' } }
                @{ Parameter = 'ExcludeBackend'; Parameters = @{ ExcludeBackend = 'Invalid' } }
            ) {
                # Act
                $action = { Test-SqlTestBackend @Parameters }

                # Assert
                $action | Should -Throw
                Should -Invoke Test-LocalDb -ModuleName PsSqlTestServer -Times 0 -Exactly
            }

            It 'returns false when all providers are unavailable' {
                # Arrange
                Mock Test-AzureConsent { $true } -ModuleName PsSqlTestServer

                # Act
                $result = @(Test-SqlTestBackend)

                # Assert
                $result.Count | Should -Be 1
                $result[0] | Should -BeOfType [bool]
                $result[0] | Should -BeFalse
                Should -Invoke Test-Azure -ModuleName PsSqlTestServer -Times 1 -Exactly
            }

            It 'continues when a provider reports an error and returns false' {
                # Arrange
                Mock Test-LocalDb {
                    Write-Error 'LocalDB probe failed.'
                    $false
                } -ModuleName PsSqlTestServer
                Mock Test-Docker { $true } -ModuleName PsSqlTestServer
                $errors = @()

                # Act
                $result = Test-SqlTestBackend -ErrorVariable +errors

                # Assert
                $result | Should -BeTrue
                ($errors | ForEach-Object { $_.ToString() }) -join "`n" |
                    Should -Match 'LocalDB probe failed'
                Should -Invoke Test-Docker -ModuleName PsSqlTestServer -Times 1 -Exactly
                Should -Invoke Test-Azure -ModuleName PsSqlTestServer -Times 0 -Exactly
            }

            It 'uses the Docker result when its probe also reports an error' {
                # Arrange
                Mock Test-Docker {
                    Write-Error 'Docker probe failed.'
                    $true
                } -ModuleName PsSqlTestServer
                Mock Test-AzureConsent { $true } -ModuleName PsSqlTestServer
                Mock Test-Azure { $true } -ModuleName PsSqlTestServer
                $errors = @()

                # Act
                $result = @(Test-SqlTestBackend -ErrorAction SilentlyContinue -ErrorVariable +errors)

                # Assert
                $result.Count | Should -Be 1
                $result[0] | Should -BeOfType [bool]
                $result[0] | Should -BeTrue
                ($errors | ForEach-Object { $_.ToString() }) -join "`n" |
                    Should -Match 'Docker probe failed'
                Should -Invoke Test-AzureConsent -ModuleName PsSqlTestServer -Times 0 -Exactly
                Should -Invoke Test-Azure -ModuleName PsSqlTestServer -Times 0 -Exactly
            }

            It 'propagates a terminating provider error without checking later providers' {
                # Arrange
                Mock Test-LocalDb { throw 'LocalDB probe failed.' } -ModuleName PsSqlTestServer

                # Act
                $action = { Test-SqlTestBackend }

                # Assert
                $action | Should -Throw '*LocalDB probe failed*'
                Should -Invoke Test-Docker -ModuleName PsSqlTestServer -Times 0 -Exactly
                Should -Invoke Test-AzureConsent -ModuleName PsSqlTestServer -Times 0 -Exactly
            }

            It 'does not invoke any resource creation commands' {
                # Arrange
                Mock Test-AzureConsent { $true } -ModuleName PsSqlTestServer
                Mock New-LocalInstance {} -ModuleName PsSqlTestServer
                Mock New-DockerInstance {} -ModuleName PsSqlTestServer
                Mock New-AzureInstance {} -ModuleName PsSqlTestServer

                # Act
                $null = Test-SqlTestBackend

                # Assert
                Should -Invoke New-LocalInstance -ModuleName PsSqlTestServer -Times 0 -Exactly
                Should -Invoke New-DockerInstance -ModuleName PsSqlTestServer -Times 0 -Exactly
                Should -Invoke New-AzureInstance -ModuleName PsSqlTestServer -Times 0 -Exactly
            }
        }

        Context 'Consent settings' {
            BeforeEach {
                $previousLocation = Get-Location
                $previousConsent = $env:PSSQLTESTSERVER_ALLOW_BILLABLE_RESOURCES
                $env:PSSQLTESTSERVER_ALLOW_BILLABLE_RESOURCES = $null
                $testDirectory = Join-Path $TestDrive (New-Guid)
                New-Item -ItemType Directory -Path $testDirectory | Out-Null
                Set-Location $testDirectory
                Mock Test-LocalDb { $false } -ModuleName PsSqlTestServer
                Mock Test-Docker { $false } -ModuleName PsSqlTestServer
                Mock Test-Azure { $true } -ModuleName PsSqlTestServer
            }

            AfterEach {
                Set-Location $previousLocation
                $env:PSSQLTESTSERVER_ALLOW_BILLABLE_RESOURCES = $previousConsent
            }

            It 'propagates malformed consent settings without probing Azure' {
                # Arrange
                Set-Content -LiteralPath (Join-Path $testDirectory '.PsSqlTestServer.settings.json') -Value '{'

                # Act
                $action = { Test-SqlTestBackend }

                # Assert
                $action | Should -Throw
                Should -Invoke Test-Azure -ModuleName PsSqlTestServer -Times 0 -Exactly
            }
        }
    }
}
