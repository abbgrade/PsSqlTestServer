function Get-TestAzureInstanceParameter {
    <#
    .SYNOPSIS
    Gets the Azure instance parameters for integration tests.

    .DESCRIPTION
    Uses the shared subscription resolver and optional Azure location environment variable.
    Requires exactly one non-empty subscription.

    .EXAMPLE
    Get-TestAzureInstanceParameter
    Returns the configured subscription and, when set, location in a hashtable.
    #>
    [CmdletBinding()]
    param()

    $subscription = Get-SqlTestAzureSubscription
    if ( -not $subscription ) {
        Write-Error 'Azure integration tests require a non-empty subscription.'
        return
    }

    $parameters = @{ Subscription = $subscription }
    if ( $env:PSSQLTESTSERVER_AZURE_LOCATION ) {
        $parameters.Location = $env:PSSQLTESTSERVER_AZURE_LOCATION
        Write-Verbose "Using Azure location '$($parameters.Location)' from environment variable PSSQLTESTSERVER_AZURE_LOCATION."
    }

    return $parameters
}
