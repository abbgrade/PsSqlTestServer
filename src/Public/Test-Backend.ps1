function Test-Backend {
    <#
    .SYNOPSIS
    Tests whether a backend is available for generic SQL test instances.

    .DESCRIPTION
    Checks providers in the same order as New-SqlTestInstance, limited by -Backend and
    -ExcludeBackend. The default Auto backend tries LocalDB, Docker, and then Azure.
    Explicitly selected backends are checked alone, and an explicitly selected backend
    cannot also be excluded.

    Azure is eligible only when billable-resource consent is configured. With consent,
    Azure requires the Az modules and an authenticated context. The Azure check does not
    verify resource groups, permissions, networking, or database connectivity.
    Unavailable providers are reported in verbose output. Provider errors are reported
    by the provider, and its result determines whether later providers are checked.
    Terminating provider exceptions propagate. Error action follows PowerShell scoping
    and any error handling within the providers.
    Errors reading or parsing the selected consent settings file also terminate the check.
    A true result does not guarantee that provisioning will succeed.

    This command only checks prerequisites. It does not create or remove resources or
    change the Azure context.

    .EXAMPLE
    PS> Import-Module PsSqlTestServer
    Test-SqlTestBackend

    Checks whether a backend can be used without creating resources.
    Illustrative output: $true when an eligible backend is available; otherwise $false.

    .EXAMPLE
    PS> Import-Module PsSqlTestServer
    BeforeDiscovery {
        $SqlTestBackendAvailable = Test-SqlTestBackend
    }
    Describe 'SQL test' -Skip:(-not $SqlTestBackendAvailable) {
        It 'uses a provisioned test instance' {
            $instance = New-SqlTestInstance -ErrorAction Stop
            # Use $instance.ConnectionString.
            $instance | Remove-SqlTestInstance
        }
    }

    Uses the Boolean result to skip provisioning-dependent tests during Pester discovery.
    No resources are created during discovery.
    Illustrative output: discovery skips the Describe block when no backend is available.

    .LINK
    https://abbgrade.github.io/PsSqlTestServer/docs/Test-SqlTestBackend.html

    .OUTPUTS
    bool
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param (
        # Specifies Auto, LocalDb, Docker, or Azure.
        [Parameter()]
        [ValidateSet('Auto', 'LocalDb', 'Docker', 'Azure')]
        [string] $Backend = 'Auto',

        # Excludes LocalDb, Docker, or Azure from automatic selection.
        [Parameter()]
        [ValidateSet('LocalDb', 'Docker', 'Azure')]
        [string[]] $ExcludeBackend = @()
    )

    if ( $Backend -ne 'Auto' -and $Backend -in $ExcludeBackend ) {
        Write-Error "Backend '$Backend' cannot be selected and excluded."
        return
    }

    foreach ( $provider in 'LocalDb', 'Docker', 'Azure' ) {
        if ( $Backend -notin 'Auto', $provider ) {
            Write-Verbose "$provider is not eligible for backend '$Backend'."
            continue
        }
        if ( $provider -in $ExcludeBackend ) {
            Write-Verbose "$provider is excluded from automatic selection."
            continue
        }

        if ( $provider -eq 'Azure' ) {
            if ( -not (Test-AzureConsent -CallerDirectory $MyInvocation.PSScriptRoot) ) {
                Write-Verbose 'Azure is not eligible because consent is missing, false, or invalid.'
                return $false
            }
        }

        switch ( $provider ) {
            LocalDb { $available = Test-LocalDb }
            Docker { $available = Test-Docker }
            Azure { $available = Test-Azure }
        }
        if ( $available ) {
            Write-Verbose "$provider is available for a generic SQL test instance."
            return $true
        }
        Write-Verbose "$provider is not available for a generic SQL test instance."
    }
    return $false
}
