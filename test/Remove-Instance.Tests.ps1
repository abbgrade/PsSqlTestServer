#Requires -Modules @{ ModuleName='Pester'; ModuleVersion='5.0.0' }

Describe Remove-Instance {

    BeforeAll {
        Import-Module $PSScriptRoot\..\src\PsSqlTestServer.psd1 -ErrorAction Stop
    }

    Context UnitTests -Tag UnitTest {
        It 'does not call a provider when WhatIf is specified' {
            # Arrange
            Mock Remove-LocalInstance {} -ModuleName PsSqlTestServer
            $instance = [pscustomobject]@{
                Name = 'test-instance'
                IsLocalDb = $true
            }

            # Act
            $instance | Remove-SqlTestInstance -WhatIf

            # Assert
            Should -Invoke Remove-LocalInstance -ModuleName PsSqlTestServer -Times 1 -Exactly -ParameterFilter {
                $WhatIf
            }
        }

        It 'removes a fixture-created Azure server without removing its resource group' {
            # Arrange
            Mock Remove-AzureInstance {} -ModuleName PsSqlTestServer
            $instance = [pscustomobject]@{
                Backend = 'Azure'
                RemoveServer = $true
                ServerName = 'test-server'
                ResourceGroupName = 'test-group'
            }

            # Act
            $instance | Remove-SqlTestInstance

            # Assert
            Should -Invoke Remove-AzureInstance -ModuleName PsSqlTestServer -Times 1 -Exactly -ParameterFilter {
                $ServerName -eq 'test-server' -and $ResourceGroupName -eq 'test-group'
            }
        }

        It 'rejects Azure servers without a valid fixture marker' -TestCases @(
            @{ Backend = 'Azure'; Marker = $false }
            @{ Backend = 'Azure'; Marker = 'true' }
            @{ Backend = $null; Marker = $null }
        ) {
            # Arrange
            Mock Remove-AzureInstance {} -ModuleName PsSqlTestServer
            $instance = [pscustomobject]@{
                Backend = $Backend
                RemoveServer = $Marker
                ServerName = 'test-server'
                ResourceGroupName = 'test-group'
            }

            # Act
            $action = { $instance | Remove-SqlTestInstance -ErrorAction Stop }

            # Assert
            $action | Should -Throw '*not created by this fixture flow*'
            Should -Invoke Remove-AzureInstance -ModuleName PsSqlTestServer -Times 0 -Exactly
        }

        It 'forwards WhatIf for a fixture-created Azure server' {
            # Arrange
            Mock Remove-AzureInstance {} -ModuleName PsSqlTestServer
            $instance = [pscustomobject]@{
                Backend = 'Azure'
                RemoveServer = $true
                ServerName = 'test-server'
                ResourceGroupName = 'test-group'
            }

            # Act
            $instance | Remove-SqlTestInstance -WhatIf

            # Assert
            Should -Invoke Remove-AzureInstance -ModuleName PsSqlTestServer -Times 1 -Exactly -ParameterFilter {
                $WhatIf
            }
        }

        It 'removes local and Azure instances from the same pipeline' {
            # Arrange
            Mock Remove-LocalInstance {} -ModuleName PsSqlTestServer
            Mock Remove-AzureInstance {} -ModuleName PsSqlTestServer
            $local = [pscustomobject]@{ IsLocalDb = $true; Name = 'test-local' }
            $azure = [pscustomobject]@{
                Backend = 'Azure'
                RemoveServer = $true
                ServerName = 'test-server'
                ResourceGroupName = 'test-group'
            }

            # Act
            $local, $azure | Remove-SqlTestInstance

            # Assert
            Should -Invoke Remove-LocalInstance -ModuleName PsSqlTestServer -Times 1 -Exactly
            Should -Invoke Remove-AzureInstance -ModuleName PsSqlTestServer -Times 1 -Exactly
        }
    }

    Context IntegrationTests -Tag IntegrationTest {
        It 'removes a created SQL server instance' {
            # Arrange
            $Instance = New-SqlTestInstance

            # Act
            $Instance | Remove-SqlTestInstance

            # Assert
            {
                $Instance | Connect-TSqlInstance -ErrorAction Stop
            } | Should -Throw
        }

        Context Docker -Tag Docker -Skip:( -Not ( Test-SqlTestDocker )) {
            BeforeEach {
                $Container = New-SqlTestDockerInstance -Port 7027 -AcceptEula
            }

            It 'removes the Docker container' {
                # Act
                $Container | Remove-SqlTestInstance

                # Assert
                Get-DockerContainer -Name $Container.Name | Should -BeNullOrEmpty
            }
        }
    }
}
