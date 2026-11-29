#Requires -Modules @{ ModuleName='Pester'; ModuleVersion='5.0.0' }

Describe Get-AzureSubscription {
    BeforeAll {
        if ( Get-Module Az.Accounts -ListAvailable ) {
            Import-Module Az.Accounts
        }
        $azTestStubs = $null
        if ( -not (Get-Command Get-AzContext -ErrorAction SilentlyContinue) ) {
            # Pester needs commands to exist before it can mock them.
            $azTestStubs = New-Module -Name PsSqlTestServerAzTestStubs -ScriptBlock {
                function Get-AzContext { throw 'Unexpected Azure context lookup.' }
                function Set-AzContext { throw 'Unexpected Azure context change.' }
                Export-ModuleMember -Function Get-AzContext, Set-AzContext
            }
            Import-Module $azTestStubs
        }
        Import-Module $PSScriptRoot\..\src\PsSqlTestServer.psd1 -ErrorAction Stop
    }

    AfterAll {
        if ( $azTestStubs ) {
            Remove-Module $azTestStubs
        }
    }

    Context UnitTests -Tag UnitTest {
        BeforeEach {
            # Save the user's state and clear the subscription so it cannot override test settings.
            $previousLocation = Get-Location
            $previousSubscription = $env:PSSQLTESTSERVER_AZURE_SUBSCRIPTION
            $env:PSSQLTESTSERVER_AZURE_SUBSCRIPTION = $null

            # Use separate temporary directories to test working-directory and caller precedence.
            $testDirectory = Join-Path $TestDrive (New-Guid)
            $workingDirectory = Join-Path $testDirectory 'working'
            $callerDirectory = Join-Path $testDirectory 'caller'
            New-Item -ItemType Directory -Path $workingDirectory, $callerDirectory | Out-Null
            Set-Location $workingDirectory
            $workingSettings = Join-Path $workingDirectory '.PsSqlTestServer.settings.json'
            $callerSettings = Join-Path $callerDirectory '.PsSqlTestServer.settings.json'
            $homeSettings = Join-Path $HOME '.PsSqlTestServer.settings.json'
            $callerScript = Join-Path $callerDirectory 'caller.ps1'
            # A real script gives the resolver a caller directory distinct from the working directory.
            Set-Content -LiteralPath $callerScript -Value 'Get-SqlTestAzureSubscription'

            # Do not let the user's home settings or Azure context affect the tests.
            Mock Test-Path { $false } -ModuleName PsSqlTestServer -ParameterFilter { $LiteralPath -eq $homeSettings }
            Mock Get-AzContext { [pscustomobject]@{ Subscription = @{ Id = 'context-id' } } } -ModuleName PsSqlTestServer
            Mock Set-AzContext { throw 'Context must not be changed.' } -ModuleName PsSqlTestServer
        }

        AfterEach {
            Set-Location $previousLocation
            $env:PSSQLTESTSERVER_AZURE_SUBSCRIPTION = $previousSubscription
            Should -Invoke Set-AzContext -ModuleName PsSqlTestServer -Times 0 -Exactly
        }

        It 'uses the explicit subscription before other sources' {
            # Arrange
            $env:PSSQLTESTSERVER_AZURE_SUBSCRIPTION = 'environment'
            Set-Content -LiteralPath $workingSettings -Value '{ invalid'

            # Act
            $result = @(Get-SqlTestAzureSubscription -Subscription 'explicit')

            # Assert
            $result.Count | Should -Be 1
            $result[0] | Should -BeOfType [string]
            $result[0] | Should -Be 'explicit'
            Should -Invoke Get-AzContext -ModuleName PsSqlTestServer -Times 0 -Exactly
        }

        It 'uses the explicit directory before the environment and discovered files' {
            # Arrange
            $env:PSSQLTESTSERVER_AZURE_SUBSCRIPTION = 'environment'
            [System.IO.DirectoryInfo] $explicitDirectory = $testDirectory
            $explicitSettings = Join-Path $explicitDirectory '.PsSqlTestServer.settings.json'
            Set-Content -LiteralPath $explicitSettings -Value '{"AzureSubscription":"explicit-file"}'
            Set-Content -LiteralPath $workingSettings -Value '{"AzureSubscription":"working"}'

            # Act
            $result = Get-SqlTestAzureSubscription -Directory $explicitDirectory

            # Assert
            $result | Should -Be 'explicit-file'
            Should -Invoke Get-AzContext -ModuleName PsSqlTestServer -Times 0 -Exactly
        }

        It 'rejects incompatible subscription and directory parameters' {
            # Act
            $action = { Get-SqlTestAzureSubscription -Subscription 'explicit' -Directory $testDirectory }

            # Assert
            $action | Should -Throw -ExceptionType ([System.Management.Automation.ParameterBindingException])
        }

        It 'rejects a missing explicit file without falling back' {
            # Arrange
            $env:PSSQLTESTSERVER_AZURE_SUBSCRIPTION = 'environment'

            # Act
            $action = { Get-SqlTestAzureSubscription -Directory $testDirectory }

            # Assert
            $action | Should -Throw -ExceptionType ([System.Management.Automation.ParameterBindingException])
            Should -Invoke Get-AzContext -ModuleName PsSqlTestServer -Times 0 -Exactly
        }

        It 'rejects a missing explicit directory without falling back' {
            # Arrange
            $env:PSSQLTESTSERVER_AZURE_SUBSCRIPTION = 'environment'
            $missingDirectory = Join-Path $testDirectory 'missing'

            # Act
            $action = { Get-SqlTestAzureSubscription -Directory $missingDirectory }

            # Assert
            $action | Should -Throw -ExceptionType ([System.Management.Automation.ParameterBindingException])
            Should -Invoke Get-AzContext -ModuleName PsSqlTestServer -Times 0 -Exactly
        }

        It 'rejects a file as an explicit directory' {
            # Arrange
            $env:PSSQLTESTSERVER_AZURE_SUBSCRIPTION = 'environment'
            Set-Content -LiteralPath $workingSettings -Value '{"AzureSubscription":"working"}'

            # Act
            $action = { Get-SqlTestAzureSubscription -Directory $workingSettings }

            # Assert
            $action | Should -Throw -ExceptionType ([System.Management.Automation.ParameterBindingException])
            Should -Invoke Get-AzContext -ModuleName PsSqlTestServer -Times 0 -Exactly
        }

        It 'uses the environment before discovered files' {
            # Arrange
            $env:PSSQLTESTSERVER_AZURE_SUBSCRIPTION = 'environment'
            Set-Content -LiteralPath $workingSettings -Value '{"AzureSubscription":"working"}'

            # Act
            $result = & $callerScript

            # Assert
            $result | Should -Be 'environment'
        }

        It 'reports the selected source when verbose output is requested' {
            # Arrange
            $env:PSSQLTESTSERVER_AZURE_SUBSCRIPTION = 'environment'

            # Act
            $output = @(Get-SqlTestAzureSubscription -Verbose 4>&1)
            $verboseOutput = $output | Where-Object { $_ -is [System.Management.Automation.VerboseRecord] }
            $subscription = $output | Where-Object { $_ -isnot [System.Management.Automation.VerboseRecord] }

            # Assert
            $verboseOutput.Message | Should -Contain 'Using Azure subscription from PSSQLTESTSERVER_AZURE_SUBSCRIPTION.'
            $subscription | Should -Be 'environment'
        }

        It 'uses working directory settings before caller settings' {
            # Arrange
            Set-Content -LiteralPath $workingSettings -Value '{"AzureSubscription":"working"}'
            Set-Content -LiteralPath $callerSettings -Value '{"AzureSubscription":"caller"}'

            # Act
            $result = & $callerScript

            # Assert
            $result | Should -Be 'working'
        }

        It 'uses caller settings before home settings' {
            # Arrange
            Set-Content -LiteralPath $callerSettings -Value '{"AzureSubscription":"caller"}'
            Mock Test-Path { $true } -ModuleName PsSqlTestServer -ParameterFilter { $LiteralPath -eq $homeSettings }
            Mock Get-Content { '{"AzureSubscription":"home"}' } -ModuleName PsSqlTestServer -ParameterFilter { $Path -eq $homeSettings }

            # Act
            $result = & $callerScript

            # Assert
            $result | Should -Be 'caller'
        }

        It 'uses home settings when no nearer file exists' {
            # Arrange
            # Simulate home settings without creating or changing files in the user's home.
            Mock Test-Path { $true } -ModuleName PsSqlTestServer -ParameterFilter { $LiteralPath -eq $homeSettings }
            Mock Get-Content { '{"AzureSubscription":"home"}' } -ModuleName PsSqlTestServer -ParameterFilter { $Path -eq $homeSettings }

            # Act
            $result = & $callerScript

            # Assert
            $result | Should -Be 'home'
        }

        It 'uses the current context when no settings are configured' {
            # Act
            $result = & $callerScript

            # Assert
            $result | Should -Be 'context-id'
            Should -Invoke Get-AzContext -ModuleName PsSqlTestServer -Times 1 -Exactly
        }

        It 'reports malformed selected settings without falling back' {
            # Arrange
            Set-Content -LiteralPath $workingSettings -Value '{ invalid'
            Set-Content -LiteralPath $callerSettings -Value '{"AzureSubscription":"caller"}'
            Set-Content -LiteralPath $callerScript -Value 'Get-SqlTestAzureSubscription -ErrorAction Stop'

            # Act
            $action = { & $callerScript }

            # Assert
            $action | Should -Throw
            Should -Invoke Get-AzContext -ModuleName PsSqlTestServer -Times 0 -Exactly
        }

        It 'returns an empty string for a missing settings property without falling back' {
            # Arrange
            Set-Content -LiteralPath $workingSettings -Value '{}'
            Set-Content -LiteralPath $callerSettings -Value '{"AzureSubscription":"caller"}'

            # Act
            $result = @(& $callerScript)

            # Assert
            $result.Count | Should -Be 1
            $result[0] | Should -BeOfType [string]
            $result[0] | Should -BeExactly ''
            Should -Invoke Get-AzContext -ModuleName PsSqlTestServer -Times 0 -Exactly
        }

        It 'records a suppressed resolution error without returning a value' {
            # Arrange
            Mock Get-AzContext { $null } -ModuleName PsSqlTestServer
            Set-Content -LiteralPath $callerScript -Value 'Get-SqlTestAzureSubscription -ErrorAction SilentlyContinue -ErrorVariable errors; $errors'

            # Act
            $result = @(& $callerScript)

            # Assert
            $result.Count | Should -Be 1
            $result[0] | Should -BeOfType [System.Management.Automation.ErrorRecord]
            $result[0].Exception.Message | Should -BeLike '*No Azure test subscription*'
        }

        It 'converts a null or array settings value to one string' -ForEach @(
            @{ json = '{"AzureSubscription":null}'; expected = '' }
            @{ json = '{"AzureSubscription":[]}'; expected = '' }
            @{ json = '{"AzureSubscription":["one"]}'; expected = 'one' }
            @{ json = '{"AzureSubscription":["one","two"]}'; expected = 'one two' }
        ) {
            # Arrange
            $OFS = ' '
            Set-Content -LiteralPath $workingSettings -Value $json
            Set-Content -LiteralPath $callerSettings -Value '{"AzureSubscription":"caller"}'

            # Act
            $result = @(& $callerScript)

            # Assert
            $result.Count | Should -Be 1
            $result[0] | Should -BeOfType [string]
            $result[0] | Should -BeExactly $expected
            Should -Invoke Get-AzContext -ModuleName PsSqlTestServer -Times 0 -Exactly
        }

        It 'converts a scalar settings value to one string' {
            # Arrange
            Set-Content -LiteralPath $workingSettings -Value '{"AzureSubscription":42}'

            # Act
            $result = @(& $callerScript)

            # Assert
            $result.Count | Should -Be 1
            $result[0] | Should -BeOfType [string]
            $result[0] | Should -BeExactly '42'
        }

        It 'reports a missing context as a non-terminating error' {
            # Arrange
            Mock Get-AzContext { $null } -ModuleName PsSqlTestServer

            # Act
            $result = @(& $callerScript 2>&1)

            # Assert
            $result.Count | Should -Be 1
            $result[0] | Should -BeOfType [System.Management.Automation.ErrorRecord]
            $result[0].Exception.Message | Should -BeLike '*No Azure test subscription*'
        }

        It 'honors ErrorAction Stop for a missing context' {
            # Arrange
            Mock Get-AzContext { $null } -ModuleName PsSqlTestServer
            Set-Content -LiteralPath $callerScript -Value 'Get-SqlTestAzureSubscription -ErrorAction Stop'

            # Act
            $action = { & $callerScript }

            # Assert
            $action | Should -Throw '*No Azure test subscription*'
        }

        It 'reports a read error even when content is returned' {
            # Arrange
            $explicitSettings = Join-Path $testDirectory '.PsSqlTestServer.settings.json'
            Set-Content -LiteralPath $explicitSettings -Value '{"AzureSubscription":"explicit-file"}'
            # A non-terminating read error can accompany partial output.
            Mock Get-Content {
                Write-Error 'Settings read failed'
                '{"AzureSubscription":"partial"}'
            } -ModuleName PsSqlTestServer

            # Act
            $result = @(Get-SqlTestAzureSubscription -Directory $testDirectory 2>&1)

            # Assert
            $result.Count | Should -Be 2
            $result[0] | Should -BeOfType [System.Management.Automation.ErrorRecord]
            $result[0].Exception.Message | Should -BeLike '*Settings read failed*'
            $result[1] | Should -Be 'partial'
        }

        It 'reports a location check error and continues searching' {
            # Arrange
            Set-Content -LiteralPath $callerSettings -Value '{"AzureSubscription":"caller"}'
            Mock Test-Path { Write-Error 'Location check failed'; $false } -ModuleName PsSqlTestServer -ParameterFilter {
                $LiteralPath -eq $workingSettings
            }

            # Act
            $result = @(& $callerScript 2>&1)

            # Assert
            $result.Count | Should -Be 2
            $result[0] | Should -BeOfType [System.Management.Automation.ErrorRecord]
            $result[0].Exception.Message | Should -BeLike '*Location check failed*'
            $result[1] | Should -Be 'caller'
        }

        It 'reports a context lookup error alongside the returned ID' {
            # Arrange
            Mock Get-AzContext {
                Write-Error 'Context lookup failed'
                [pscustomobject]@{ Subscription = @{ Id = 'context-id' } }
            } -ModuleName PsSqlTestServer

            # Act
            $result = @(& $callerScript 2>&1)

            # Assert
            $result.Count | Should -Be 2
            $result[0] | Should -BeOfType [System.Management.Automation.ErrorRecord]
            $result[0].Exception.Message | Should -BeLike '*Context lookup failed*'
            $result[1] | Should -Be 'context-id'
        }
    }
}
