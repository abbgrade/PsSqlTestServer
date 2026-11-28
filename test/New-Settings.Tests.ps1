#Requires -Modules @{ ModuleName='Pester'; ModuleVersion='5.0.0' }

Describe New-Settings {
    BeforeAll {
        Import-Module $PSScriptRoot\..\src\PsSqlTestServer.psd1 -ErrorAction Stop
    }

    Context UnitTests -Tag UnitTest {
        BeforeEach {
            $previousLocation = Get-Location
            $directory = Join-Path $TestDrive (New-Guid)
            New-Item -ItemType Directory -Path $directory | Out-Null
            Set-Location $directory
        }

        AfterEach {
            Set-Location $previousLocation
        }

        It 'creates a settings file in the working directory' {
            # Act
            New-SqlTestSettings -AzureSubscription 'test subscription'

            # Assert
            $path = Join-Path $directory '.PsSqlTestServer.settings.json'
            Test-Path -LiteralPath $path -PathType Leaf | Should -BeTrue
            Get-SqlTestAzureSubscription -Directory $directory | Should -Be 'test subscription'
        }

        It 'creates the conventional settings file in an explicit directory' {
            # Arrange
            [System.IO.DirectoryInfo] $target = New-Item -ItemType Directory -Path (Join-Path $directory 'target')
            $path = Join-Path $target '.PsSqlTestServer.settings.json'

            # Act
            New-SqlTestSettings -AzureSubscription 'custom subscription' -Directory $target

            # Assert
            Test-Path -LiteralPath $path -PathType Leaf | Should -BeTrue
            Get-SqlTestAzureSubscription -Directory $target | Should -Be 'custom subscription'
        }

        It 'resolves a relative directory from the working directory' {
            # Arrange
            New-Item -ItemType Directory -Path 'relative' | Out-Null

            # Act
            New-SqlTestSettings -AzureSubscription 'relative' -Directory 'relative'

            # Assert
            $path = Join-Path (Join-Path $directory 'relative') '.PsSqlTestServer.settings.json'
            Test-Path -LiteralPath $path -PathType Leaf | Should -BeTrue
            Get-SqlTestAzureSubscription -Directory 'relative' | Should -Be 'relative'
        }

        It 'does not overwrite an existing file' {
            # Arrange
            $path = Join-Path $directory '.PsSqlTestServer.settings.json'
            Set-Content -LiteralPath $path -Value '{"other":true}'

            # Act
            $action = { New-SqlTestSettings -AzureSubscription 'new' -ErrorAction Stop }

            # Assert
            $action | Should -Throw
            Get-Content -LiteralPath $path -Raw | Should -Match '"other":true'
        }

        It 'rejects a file as the target directory' {
            # Arrange
            $path = Join-Path $directory 'custom.json'
            Set-Content -LiteralPath $path -Value '{"other":true}'

            # Act
            $action = { New-SqlTestSettings -AzureSubscription 'new' -Directory $path -ErrorAction Stop }

            # Assert
            $action | Should -Throw
            Get-Content -LiteralPath $path -Raw | Should -Match '"other":true'
        }

        It 'does not create a file with WhatIf' {
            # Arrange
            $path = Join-Path $directory '.PsSqlTestServer.settings.json'

            # Act
            New-SqlTestSettings -AzureSubscription 'new' -WhatIf

            # Assert
            Test-Path -LiteralPath $path | Should -BeFalse
        }
    }
}
