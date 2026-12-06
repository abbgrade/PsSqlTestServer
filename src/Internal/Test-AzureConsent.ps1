function Test-AzureConsent {
    <#
    .SYNOPSIS
    Tests consent for billable Azure resources.

    .DESCRIPTION
    Returns a Boolean for explicit or configured consent. A nonempty environment value takes precedence; invalid environment values are treated as false.
    File consent is honored only for a JSON Boolean; other values or non-object roots deny consent.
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

    $setting = Get-Setting -Name 'AllowBillableResources' `
        -EnvironmentVariable 'PSSQLTESTSERVER_ALLOW_BILLABLE_RESOURCES' `
        -CallerDirectory $CallerDirectory -ErrorAction Stop
    if ( $setting ) {
        if ( $setting.Source -eq 'Environment' ) {
            $environmentAllowsConsent = $false
            $null = [bool]::TryParse($setting.Value, [ref]$environmentAllowsConsent)
            return $environmentAllowsConsent
        }
        elseif ( $setting.PropertyExists -and $setting.Value -is [bool] ) {
            return $setting.Value
        }
    }

    return $false
}
