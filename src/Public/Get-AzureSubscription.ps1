function Get-AzureSubscription {
    <#
    .SYNOPSIS
    Resolves the Azure subscription to use for tests.

    .DESCRIPTION
    Uses the explicit subscription or settings directory, then PSSQLTESTSERVER_AZURE_SUBSCRIPTION,
    then .PsSqlTestServer.settings.json in the current directory, calling script's directory, or $HOME.
    If none is configured, uses the current Az context's subscription ID.
    Settings values are converted to a single string without validation. Non-terminating errors may accompany a result.
    Does not change the Azure context or create resources.

    .EXAMPLE
    PS> $env:PSSQLTESTSERVER_AZURE_SUBSCRIPTION = 'My test subscription'
    PS> Get-SqlTestAzureSubscription
    Resolves the subscription from the environment variable. The value shown is illustrative.
    My test subscription
    PS> Remove-Item Env:\PSSQLTESTSERVER_AZURE_SUBSCRIPTION

    .OUTPUTS
    System.String

    .LINK
    https://abbgrade.github.io/PsSqlTestServer/docs/Get-SqlTestAzureSubscription.html
    #>
    [CmdletBinding(DefaultParameterSetName = 'Automatic')]
    [OutputType([string])]
    param(
        # Specifies a non-empty subscription name or ID, overriding all other sources.
        [Parameter(Mandatory, ParameterSetName = 'Subscription', Position = 0)]
        [ValidateNotNullOrEmpty()]
        [string] $Subscription,

        # Specifies a directory containing the settings file instead of using other sources.
        [Parameter(Mandatory, ParameterSetName = 'Directory')]
        [ValidateScript({ Test-Path -LiteralPath (Join-Path -Path $_ -ChildPath '.PsSqlTestServer.settings.json') -PathType Leaf })]
        [System.IO.DirectoryInfo] $Directory
    )

    $settingsPath = $null
    switch ( $PSCmdlet.ParameterSetName ) {
        Subscription {
            Write-Verbose 'Using the explicitly specified Azure subscription.'
            return $Subscription
        }
        Directory {
            $settingsPath = Join-Path -Path $Directory -ChildPath '.PsSqlTestServer.settings.json'
        }
        Automatic {
            $environmentSubscription = [Environment]::GetEnvironmentVariable('PSSQLTESTSERVER_AZURE_SUBSCRIPTION')
            if ( $environmentSubscription ) {
                Write-Verbose 'Using Azure subscription from PSSQLTESTSERVER_AZURE_SUBSCRIPTION.'
                return $environmentSubscription
            }

            $location = Get-Location
            foreach ( $candidateDirectory in @($location.Path, $MyInvocation.PSScriptRoot, $HOME) ) {
                $candidate = Join-Path -Path $candidateDirectory -ChildPath '.PsSqlTestServer.settings.json'
                if ( Test-Path -LiteralPath $candidate ) {
                    $settingsPath = $candidate
                    break
                }
            }
        }
    }

    if ( $settingsPath ) {
        Write-Verbose "Using Azure subscription from settings file '$settingsPath'."
        return [string] (Get-Content -Path $settingsPath -Raw | ConvertFrom-Json).AzureSubscription
    }

    $context = Get-AzContext
    if ( $context -and $context.Subscription.Id ) {
        Write-Verbose 'Using Azure subscription from the current Az context.'
        return [string] $context.Subscription.Id
    }
    Write-Error -Message 'No Azure test subscription could be resolved. Configure one or connect to Azure with a subscription.'
    return
}
