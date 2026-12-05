function New-Instance {

    <#

    .SYNOPSIS
    Returns connection parameter for a SQL server.

    .DESCRIPTION
    Creates an instance using LocalDB, Docker, or Azure. Automatic selection tries them in that order.
    Use -Backend to select a provider or -ExcludeBackend to omit providers from automatic selection.
    An explicitly selected backend cannot also be excluded.
    Azure requires consent through -AllowBillableResources, PSSQLTESTSERVER_ALLOW_BILLABLE_RESOURCES,
    or the AllowBillableResources property in .PsSqlTestServer.settings.json.
    Azure requires Az modules, an authenticated context, permissions, an existing PsSqlTestServer resource group,
    and access to https://ipv4.icanhazip.com to determine the current IPv4 address for its firewall.
    Azure resources may remain and incur charges after an error; check the subscription and remove unneeded resources.

    .EXAMPLE
    PS> $instance = New-SqlTestInstance
    Creates a temporary SQL Server instance using an available provider.
    Captured output (temporary instance name redacted; LocalDB was selected on the example system):

    Name             : test-<redacted>
    Version          : 15.0.4382.1
    DataSource       : (LocalDb)\test-<redacted>
    ConnectTimeout   : 30
    ConnectionString : Data Source=(LocalDb)\test-<redacted>;Connect Timeout=30;Integrated Security=True
    IsLocalDb        : True
    Backend          : LocalDb
    PS> $instance | Remove-SqlTestInstance
    Removes the instance created by this example.

    .EXAMPLE
    PS> Connect-AzAccount
    PS> $instance = New-SqlTestInstance -Backend Azure -AllowBillableResources
    Creates a billable Azure SQL Server in the existing PsSqlTestServer resource group. Requires the Az modules,
    an authenticated context, permission to create the server, and access to https://ipv4.icanhazip.com.
    Illustrative output: the server metadata includes Backend = Azure and RemoveServer = True.
    PS> $instance | Remove-SqlTestInstance
    Removes the server; the resource group remains.

    .LINK
    https://abbgrade.github.io/PsSqlTestServer/docs/New-SqlTestInstance.html

    #>

    [CmdletBinding(SupportsShouldProcess)]
    param (
        # Specifies Auto, LocalDb, Docker, or Azure.
        [Parameter()]
        [ValidateSet('Auto', 'LocalDb', 'Docker', 'Azure')]
        [string] $Backend = 'Auto',

        # Excludes LocalDb, Docker, or Azure from automatic selection.
        [Parameter()]
        [ValidateSet('LocalDb', 'Docker', 'Azure')]
        [string[]] $ExcludeBackend = @(),

        # Allows the creation of billable Azure SQL resources.
        [Parameter()]
        [switch] $AllowBillableResources
    )

    if ( $Backend -ne 'Auto' -and $Backend -in $ExcludeBackend ) {
        Write-Error "Backend '$Backend' cannot be selected and excluded."
        return
    }

    if ( $Backend -in 'Auto', 'LocalDb' -and 'LocalDb' -notin $ExcludeBackend -and ( Test-LocalDb ) ) {
        $selectedBackend = 'LocalDb'
        $instance = New-LocalInstance -WhatIf:$WhatIfPreference
    }
    elseif ( $Backend -in 'Auto', 'Docker' -and 'Docker' -notin $ExcludeBackend -and ( Test-Docker ) ) {
        $selectedBackend = 'Docker'
        $instance = New-DockerInstance -AcceptEula -WhatIf:$WhatIfPreference
    }
    elseif ( $Backend -in 'Auto', 'Azure' -and 'Azure' -notin $ExcludeBackend -and
        ( Test-AzureConsent -AllowBillableResources:$AllowBillableResources `
            -CallerDirectory $MyInvocation.PSScriptRoot ) -and ( Test-Azure ) ) {
        $selectedBackend = 'Azure'
        $instance = New-AzureInstance -FirewallRule justme -WhatIf:$WhatIfPreference
    }
    else {
        Write-Error "No eligible SQL server provider is available for backend '$Backend'."
        return
    }

    if ( $instance ) {
        $instance | Add-Member Backend $selectedBackend
        if ( $selectedBackend -eq 'Azure' ) {
            $instance | Add-Member RemoveServer $true
        }
        $instance | Write-Output
    }
}
