function Test-AzureConsent {
    <#
    .SYNOPSIS
    Tests consent for billable Azure resources.

    .DESCRIPTION
    Returns a Boolean for explicit or configured consent. Invalid settings produce an error and deny consent.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        # Allows the creation of billable Azure resources.
        [switch] $AllowBillableResources,

        # Calling script directory to search for settings.
        [AllowEmptyString()]
        [string] $CallerDirectory
    )

    if ( $AllowBillableResources.IsPresent ) {
        return $true
    }

    $environment = Get-Setting -Name 'AllowBillableResources' `
        -EnvironmentVariable 'PSSQLTESTSERVER_ALLOW_BILLABLE_RESOURCES' `
        -SearchDirectory @() -ErrorAction Stop
    if ( $environment ) {
        if ( $environment.Value -match '\A(?:true|false)\z' ) {
            if ( [bool]::Parse($environment.Value) ) {
                return $true
            }
        }
        else {
            Write-Warning 'PSSQLTESTSERVER_ALLOW_BILLABLE_RESOURCES must be true or false.'
        }
    }

    $setting = Get-Setting -Name 'AllowBillableResources' -CallerDirectory $CallerDirectory -ErrorAction Stop
    if ( $setting ) {
        if ( -not $setting.SettingsIsObject ) {
            Write-Error 'The selected Azure test settings file must contain a JSON object.'
            return $false
        }
        elseif ( $setting.PropertyExists ) {
            if ( $setting.Value -is [bool] ) {
                return $setting.Value
            }
            Write-Warning 'AllowBillableResources in the settings file must be a JSON boolean.'
        }
    }

    return $false
}
