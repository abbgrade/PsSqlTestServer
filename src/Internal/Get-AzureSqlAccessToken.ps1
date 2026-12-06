function Get-AzureSqlAccessToken {

    <#

    .SYNOPSIS
    Gets an Azure SQL-scoped access token from the current Az context.

    .DESCRIPTION
    Requests a Microsoft Entra access token for Azure SQL using the caller's current Az context.
    This command is internal and is not exported.

    #>

    [CmdletBinding()]
    param ()

    $tokenResult = Get-AzAccessToken `
        -ResourceUrl 'https://database.windows.net/'

    if ( -not $tokenResult ) {
        return
    }

    if ( $tokenResult.Token -is [System.Security.SecureString] ) {
        return [System.Net.NetworkCredential]::new('', $tokenResult.Token).Password
    }

    return [string] $tokenResult.Token
}
