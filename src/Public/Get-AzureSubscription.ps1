function Get-AzureSubscription {
    <#
    .SYNOPSIS
    Resolves the Azure subscription to use for tests.

    .DESCRIPTION
    Uses the explicit subscription or settings directory, then PSSQLTESTSERVER_AZURE_SUBSCRIPTION,
    then .PsSqlTestServer.settings.json in the current directory, calling script's directory, or $HOME.
    If none is configured, uses the current Az context's subscription ID.
    Settings values are converted to a single string without validation. Non-terminating errors may accompany a result.
    If the explicit settings file is not found after parameter validation, reports an error without using the Az context.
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

    $settingParameters = @{
        Name = 'AzureSubscription'
    }
    switch ( $PSCmdlet.ParameterSetName ) {
        Subscription {
            Write-Verbose 'Using the explicitly specified Azure subscription.'
            return $Subscription
        }
        Directory {
            $settingParameters.SearchDirectory = @($Directory)
        }
        Automatic {
            $settingParameters.EnvironmentVariable = 'PSSQLTESTSERVER_AZURE_SUBSCRIPTION'
            $settingParameters.CallerDirectory = $MyInvocation.PSScriptRoot
        }
    }

    $setting = Get-Setting @settingParameters
    if ( $setting ) {
        return [string] $setting.Value
    }

    if ( $PSCmdlet.ParameterSetName -eq 'Directory' ) {
        Write-Error -Message "No Azure test settings file was found in '$Directory'."
        return
    }

    $context = Get-AzContext
    if ( $context -and $context.Subscription.Id ) {
        Write-Verbose 'Using Azure subscription from the current Az context.'
        return [string] $context.Subscription.Id
    }
    Write-Error -Message 'No Azure test subscription could be resolved. Configure one or connect to Azure with a subscription.'
    return
}
