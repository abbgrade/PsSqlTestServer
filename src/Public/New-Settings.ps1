function New-Settings {
    <#
    .SYNOPSIS
    Creates a settings file for PsSqlTestServer.

    .DESCRIPTION
    Creates .PsSqlTestServer.settings.json containing an Azure subscription. An existing file is not overwritten.

    .EXAMPLE
    PS> New-SqlTestSettings -AzureSubscription 'My test subscription'
    Creates .PsSqlTestServer.settings.json in the current directory. The command produces no output.

    .LINK
    https://abbgrade.github.io/PsSqlTestServer/docs/New-SqlTestSettings.html
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        # Azure subscription name or ID to save.
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string] $AzureSubscription,

        # Directory in which to create the settings file; defaults to the current directory.
        [Parameter()]
        [ValidateNotNullOrEmpty()]
        [System.IO.DirectoryInfo] $Directory = (Get-Location).Path
    )

    $path = Join-Path -Path $Directory -ChildPath '.PsSqlTestServer.settings.json'
    if ( $PSCmdlet.ShouldProcess($path, 'Create settings file') ) {
        @{ AzureSubscription = $AzureSubscription } | ConvertTo-Json |
            Out-File -LiteralPath $path -Encoding utf8 -NoClobber
    }
}
