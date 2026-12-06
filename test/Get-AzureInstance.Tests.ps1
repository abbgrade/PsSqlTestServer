#Requires -Modules @{ ModuleName='Pester'; ModuleVersion='5.0.0' }

Describe Get-AzureInstance -Tag Azure {

    BeforeDiscovery {
        # PsSqlClient bundles an older Azure.Identity. Az.Accounts must load first, otherwise token acquisition fails.
        if ( Get-Module Az.Accounts -ListAvailable ) {
            Import-Module Az.Accounts
        }
        Import-Module $PSScriptRoot\..\src\PsSqlTestServer.psd1 -ErrorAction Stop
    }

    Context UnitTests -Tag UnitTest {

        BeforeAll {
            . $PSScriptRoot\Helper\Get-TestAzureInstanceParameter.ps1
        }

        It 'uses the resolved subscription for integration test parameters' {
            # Arrange
            Mock Get-SqlTestAzureSubscription { 'test-subscription' }

            # Act
            $parameters = Get-TestAzureInstanceParameter -ErrorAction Stop

            # Assert
            $parameters.Subscription | Should -Be 'test-subscription'
        }

        It 'rejects an empty resolved subscription' -ForEach @(
            @{ subscriptionValue = $null }
            @{ subscriptionValue = '' }
        ) {
            # Arrange
            Mock Get-SqlTestAzureSubscription { $subscriptionValue }

            # Act
            $action = { Get-TestAzureInstanceParameter -ErrorAction Stop }

            # Assert
            $action | Should -Throw '*non-empty subscription*'
        }

        It 'stops when subscription resolution reports an error' {
            # Arrange
            Mock Get-SqlTestAzureSubscription {
                Write-Error 'Subscription lookup failed'
                'partial-subscription'
            }

            # Act
            $action = { Get-TestAzureInstanceParameter -ErrorAction Stop }

            # Assert
            $action | Should -Throw '*Subscription lookup failed*'
        }

        It 'returns the expected connection metadata' {
            # Arrange
            Mock Get-AzureSubscription { 'configured-subscription' } -ModuleName PsSqlTestServer
            Mock Get-AzSubscription {
                [pscustomobject]@{
                    Name = 'Test subscription'
                    Id = '00000000-0000-0000-0000-000000000001'
                }
            } -ModuleName PsSqlTestServer
            Mock Set-AzContext {
                @{
                    Subscription = @{
                        Name = 'Test subscription'
                        Id = '00000000-0000-0000-0000-000000000001'
                    }
                }
            } -ModuleName PsSqlTestServer
            Mock Get-AzResourceGroup {
                @{ ResourceGroupName = 'PsSqlTestServer' }
            } -ModuleName PsSqlTestServer
            Mock Get-AzSqlServer {
                [pscustomobject]@{
                    FullyQualifiedDomainName = 'server.example.com'
                }
            } -ModuleName PsSqlTestServer

            # Act
            $instance = Get-SqlTestAzureInstance

            # Assert
            $instance.Backend | Should -Be 'Azure'
            $instance.DataSource | Should -Be 'server.example.com'
            $instance.ConnectTimeout | Should -Be 30
            $instance.ConnectionString | Should -Be 'Data Source=server.example.com;Connect Timeout=30;Authentication=Active Directory Integrated'
            Should -Invoke Get-AzureSubscription -ModuleName PsSqlTestServer -Times 1 -Exactly
            Should -Invoke Get-AzSubscription -ModuleName PsSqlTestServer -Times 1 -Exactly -ParameterFilter {
                $SubscriptionName -eq 'configured-subscription'
            }
            Should -Invoke Set-AzContext -ModuleName PsSqlTestServer -Times 1 -Exactly -ParameterFilter {
                $Subscription -eq '00000000-0000-0000-0000-000000000001'
            }
        }

        It 'writes an error and returns when the default subscription cannot be resolved' {
            # Arrange
            Mock Get-AzureSubscription { $null } -ModuleName PsSqlTestServer
            Mock Get-AzSubscription { throw 'Subscription lookup must not run.' } -ModuleName PsSqlTestServer
            Mock Set-AzContext { throw 'Context change must not run.' } -ModuleName PsSqlTestServer
            Mock Get-AzResourceGroup { throw 'Resource group lookup must not run.' } -ModuleName PsSqlTestServer
            $errors = @()

            # Act
            $instance = Get-SqlTestAzureInstance -ErrorAction SilentlyContinue -ErrorVariable errors

            # Assert
            $instance | Should -BeNullOrEmpty
            $errors.Count | Should -Be 1
            $errors[0].ToString() | Should -BeLike '*No Azure test subscription could be resolved.*'
            Should -Invoke Get-AzSubscription -ModuleName PsSqlTestServer -Times 0 -Exactly
            Should -Invoke Set-AzContext -ModuleName PsSqlTestServer -Times 0 -Exactly
            Should -Invoke Get-AzResourceGroup -ModuleName PsSqlTestServer -Times 0 -Exactly
            Should -Invoke Get-AzureSubscription -ModuleName PsSqlTestServer -Times 1 -Exactly
        }

        It 'writes a non-terminating error when requested subscription is unavailable' {
            # Arrange
            Mock Get-AzureSubscription { throw 'Resolver must not run for an explicit subscription.' } -ModuleName PsSqlTestServer
            Mock Get-AzSubscription { $null } -ModuleName PsSqlTestServer
            Mock Set-AzContext { throw 'Context change must not run.' } -ModuleName PsSqlTestServer
            Mock Get-AzResourceGroup { throw 'Resource group lookup must not run.' } -ModuleName PsSqlTestServer
            $errors = @()

            # Act
            $instance = Get-SqlTestAzureInstance -Subscription 'Missing subscription' -ErrorAction SilentlyContinue -ErrorVariable errors

            # Assert
            $instance | Should -BeNullOrEmpty
            $errors.Count | Should -Be 1
            $errors[0].ToString() | Should -BeLike "*Azure subscription 'Missing subscription' was not found or is not accessible to the current account.*"
            Should -Invoke Get-AzSubscription -ModuleName PsSqlTestServer -Times 1 -Exactly -ParameterFilter {
                $SubscriptionName -eq 'Missing subscription'
            }
            Should -Invoke Set-AzContext -ModuleName PsSqlTestServer -Times 0 -Exactly
            Should -Invoke Get-AzResourceGroup -ModuleName PsSqlTestServer -Times 0 -Exactly
            Should -Invoke Get-AzureSubscription -ModuleName PsSqlTestServer -Times 0 -Exactly
        }

        It 'terminates when caller requests terminating errors' {
            # Arrange
            Mock Get-AzSubscription { $null } -ModuleName PsSqlTestServer
            Mock Set-AzContext { throw 'Context change must not run.' } -ModuleName PsSqlTestServer
            Mock Get-AzResourceGroup { throw 'Resource group lookup must not run.' } -ModuleName PsSqlTestServer

            # Act
            $action = { Get-SqlTestAzureInstance -Subscription 'Missing subscription' -ErrorAction Stop }

            # Assert
            $action | Should -Throw "*Azure subscription 'Missing subscription' was not found or is not accessible to the current account.*"
            Should -Invoke Set-AzContext -ModuleName PsSqlTestServer -Times 0 -Exactly
            Should -Invoke Get-AzResourceGroup -ModuleName PsSqlTestServer -Times 0 -Exactly
        }
    }

    Context IntegrationTests -Tag IntegrationTest {

        BeforeAll {
            . $PSScriptRoot\Helper\Get-TestAzureInstanceParameter.ps1
        }

        AfterEach {
            if ( $createdInstance ) {
                $createdInstance | Remove-SqlTestAzureInstance
            }
        }

        It 'returns an existing Azure SQL server' {
            # Arrange
            if ( -Not ( Test-SqlTestAzure ) ) {
                Set-ItResult -Skipped -Because 'Azure modules or an authenticated context are unavailable'
            }
            $parameters = Get-TestAzureInstanceParameter -ErrorAction Stop
            $createdInstance = New-SqlTestAzureInstance @parameters

            # Act
            $instance = Get-SqlTestAzureInstance -Subscription $parameters.Subscription

            # Assert
            $instance | Should -Not -BeNullOrEmpty
            $instance.ConnectionString | Should -Not -BeNullOrEmpty
            $instance.DataSource | Should -Not -BeNullOrEmpty
        }
    }

}
