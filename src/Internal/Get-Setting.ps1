function Get-Setting {
    <#
    .SYNOPSIS
    Gets a setting from the environment or a settings file.

    .DESCRIPTION
    Returns the selected source and value, or no output when no source exists.
    A selected file produces a result even when the property is missing.
    File results include whether the root is an object and the property exists.
    #>
    [CmdletBinding()]
    param(
        # JSON property to retrieve.
        [Parameter(Mandatory)]
        [string] $Name,

        # Environment variable to check before discovered settings files.
        [string] $EnvironmentVariable,

        # Directories to search instead of the default locations.
        [AllowEmptyCollection()]
        [object[]] $SearchDirectory,

        # Calling script directory to search between the current directory and home.
        [AllowEmptyString()]
        [string] $CallerDirectory
    )

    if ( $EnvironmentVariable ) {
        $environmentValue = [Environment]::GetEnvironmentVariable($EnvironmentVariable)
        if ( $environmentValue ) {
            Write-Verbose "Using $Name from $EnvironmentVariable."
            return [PSCustomObject]@{
                Source = 'Environment'
                Value = $environmentValue
            }
        }
    }

    if ( -not $PSBoundParameters.ContainsKey('SearchDirectory') ) {
        $SearchDirectory = @((Get-Location).Path)
        if ( $CallerDirectory ) {
            $SearchDirectory += $CallerDirectory
        }
        $SearchDirectory += $HOME
    }

    foreach ( $directory in $SearchDirectory ) {
        $settingsPath = Join-Path -Path $directory -ChildPath '.PsSqlTestServer.settings.json'
        if ( Test-Path -LiteralPath $settingsPath ) {
            Write-Verbose "Using $Name from settings file '$settingsPath'."
            $json = Get-Content -Path $settingsPath -Raw
            $settings = ConvertFrom-Json -InputObject $json
            return [PSCustomObject]@{
                Source = 'File'
                Value = $settings.$Name
                SettingsIsObject = ($null -ne $settings) -and ($settings -is [PSCustomObject])
                PropertyExists = @($settings.PSObject.Properties.Name) -contains $Name
            }
        }
    }
}
