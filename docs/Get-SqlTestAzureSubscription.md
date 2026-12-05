---
external help file: PsSqlTestServer-help.xml
Module Name: PsSqlTestServer
online version: https://abbgrade.github.io/PsSqlTestServer/docs/Get-SqlTestAzureSubscription.html
schema: 2.0.0
---

# Get-SqlTestAzureSubscription

## SYNOPSIS
Resolves the Azure subscription to use for tests.

## SYNTAX

### Automatic (Default)
```
Get-SqlTestAzureSubscription [-ProgressAction <ActionPreference>] [<CommonParameters>]
```

### Subscription
```
Get-SqlTestAzureSubscription [-Subscription] <String> [-ProgressAction <ActionPreference>] [<CommonParameters>]
```

### Directory
```
Get-SqlTestAzureSubscription -Directory <DirectoryInfo> [-ProgressAction <ActionPreference>]
 [<CommonParameters>]
```

## DESCRIPTION
Uses the explicit subscription or settings directory, then PSSQLTESTSERVER_AZURE_SUBSCRIPTION,
then .PsSqlTestServer.settings.json in the current directory, calling script's directory, or $HOME.
If none is configured, uses the current Az context's subscription ID.
Settings values are converted to a single string without validation.
Non-terminating errors may accompany a result.
If the explicit settings file is not found after parameter validation, reports an error without using the Az context.
Does not change the Azure context or create resources.

## EXAMPLES

### EXAMPLE 1
```
$env:PSSQLTESTSERVER_AZURE_SUBSCRIPTION = 'My test subscription'
PS> Get-SqlTestAzureSubscription
Resolves the subscription from the environment variable. The value shown is illustrative.
My test subscription
PS> Remove-Item Env:\PSSQLTESTSERVER_AZURE_SUBSCRIPTION
```

## PARAMETERS

### -Subscription
Specifies a non-empty subscription name or ID, overriding all other sources.

```yaml
Type: String
Parameter Sets: Subscription
Aliases:

Required: True
Position: 1
Default value: None
Accept pipeline input: False
Accept wildcard characters: False
```

### -Directory
Specifies a directory containing the settings file instead of using other sources.

```yaml
Type: DirectoryInfo
Parameter Sets: Directory
Aliases:

Required: True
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

### System.String
## NOTES

## RELATED LINKS

[https://abbgrade.github.io/PsSqlTestServer/docs/Get-SqlTestAzureSubscription.html](https://abbgrade.github.io/PsSqlTestServer/docs/Get-SqlTestAzureSubscription.html)

