---
external help file: PsSqlTestServer-help.xml
Module Name: PsSqlTestServer
online version: https://abbgrade.github.io/PsSqlTestServer/docs/New-SqlTestInstance.html
schema: 2.0.0
---

# New-SqlTestInstance

## SYNOPSIS
Returns connection parameter for a SQL server.

## SYNTAX

```
New-SqlTestInstance [[-Backend] <String>] [[-ExcludeBackend] <String[]>] [-AllowBillableResources]
 [-ProgressAction <ActionPreference>] [-WhatIf] [-Confirm] [<CommonParameters>]
```

## DESCRIPTION
Creates an instance using LocalDB, Docker, or Azure.
Automatic selection tries them in that order.
Use -Backend to select a provider or -ExcludeBackend to omit providers from automatic selection.
An explicitly selected backend cannot also be excluded.
Azure requires consent through -AllowBillableResources, PSSQLTESTSERVER_ALLOW_BILLABLE_RESOURCES,
or the AllowBillableResources property in .PsSqlTestServer.settings.json.
Azure requires Az modules, an authenticated context, permissions, an existing PsSqlTestServer resource group,
and access to https://ipv4.icanhazip.com to determine the current IPv4 address for its firewall.
Azure resources may remain and incur charges after an error; check the subscription and remove unneeded resources.

## EXAMPLES

### EXAMPLE 1
```
$instance = New-SqlTestInstance
Creates a temporary SQL Server instance using an available provider.
Captured output (temporary instance name redacted; LocalDB was selected on the example system):
```

Name             : test-\<redacted\>
Version          : 15.0.4382.1
DataSource       : (LocalDb)\test-\<redacted\>
ConnectTimeout   : 30
ConnectionString : Data Source=(LocalDb)\test-\<redacted\>;Connect Timeout=30;Integrated Security=True
IsLocalDb        : True
Backend          : LocalDb
PS\> $instance | Remove-SqlTestInstance
Removes the instance created by this example.

### EXAMPLE 2
```
Connect-AzAccount
PS> $instance = New-SqlTestInstance -Backend Azure -AllowBillableResources
Creates a billable Azure SQL Server in the existing PsSqlTestServer resource group. Requires the Az modules,
an authenticated context, permission to create the server, and access to https://ipv4.icanhazip.com.
Illustrative output: the server metadata includes Backend = Azure and RemoveServer = True.
PS> $instance | Remove-SqlTestInstance
Removes the server; the resource group remains.
```

## PARAMETERS

### -Backend
Specifies Auto, LocalDb, Docker, or Azure.

```yaml
Type: String
Parameter Sets: (All)
Aliases:

Required: False
Position: 1
Default value: Auto
Accept pipeline input: False
Accept wildcard characters: False
```

### -ExcludeBackend
Excludes LocalDb, Docker, or Azure from automatic selection.

```yaml
Type: String[]
Parameter Sets: (All)
Aliases:

Required: False
Position: 2
Default value: @()
Accept pipeline input: False
Accept wildcard characters: False
```

### -AllowBillableResources
Allows the creation of billable Azure SQL resources.

```yaml
Type: SwitchParameter
Parameter Sets: (All)
Aliases:

Required: False
Position: Named
Default value: False
Accept pipeline input: False
Accept wildcard characters: False
```

### -WhatIf
Shows what would happen if the cmdlet runs.
The cmdlet is not run.

```yaml
Type: SwitchParameter
Parameter Sets: (All)
Aliases: wi

Required: False
Position: Named
Default value: None
Accept pipeline input: False
Accept wildcard characters: False
```

### -Confirm
Prompts you for confirmation before running the cmdlet.

```yaml
Type: SwitchParameter
Parameter Sets: (All)
Aliases: cf

Required: False
Position: Named
Default value: None
Accept pipeline input: False
Accept wildcard characters: False
```

### -ProgressAction
{{ Fill ProgressAction Description }}

```yaml
Type: ActionPreference
Parameter Sets: (All)
Aliases: proga

Required: False
Position: Named
Default value: None
Accept pipeline input: False
Accept wildcard characters: False
```

### CommonParameters
This cmdlet supports the common parameters: -Debug, -ErrorAction, -ErrorVariable, -InformationAction, -InformationVariable, -OutVariable, -OutBuffer, -PipelineVariable, -Verbose, -WarningAction, and -WarningVariable. For more information, see [about_CommonParameters](http://go.microsoft.com/fwlink/?LinkID=113216).

## INPUTS

## OUTPUTS

## NOTES

## RELATED LINKS

[https://abbgrade.github.io/PsSqlTestServer/docs/New-SqlTestInstance.html](https://abbgrade.github.io/PsSqlTestServer/docs/New-SqlTestInstance.html)

