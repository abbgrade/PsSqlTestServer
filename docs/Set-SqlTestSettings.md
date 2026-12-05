---
external help file: PsSqlTestServer-help.xml
Module Name: PsSqlTestServer
online version: https://abbgrade.github.io/PsSqlTestServer/docs/Set-SqlTestSettings.html
schema: 2.0.0
---

# Set-SqlTestSettings

## SYNOPSIS
Sets Azure billable-resource consent in a settings file.

## SYNTAX

```
Set-SqlTestSettings [-AllowBillableResources] <Boolean> [[-Directory] <DirectoryInfo>]
 [-ProgressAction <ActionPreference>] [-WhatIf] [-Confirm] [<CommonParameters>]
```

## DESCRIPTION
Creates or updates .PsSqlTestServer.settings.json in the selected directory.
The command preserves existing settings and writes JSON booleans.
It does not
read settings discovery paths or change environment variables.

## EXAMPLES

### EXAMPLE 1
```
Set-SqlTestSettings -AllowBillableResources $true
Grants file-based consent in the current directory. The command emits no output.
```

## PARAMETERS

### -AllowBillableResources
Whether Azure billable resources are allowed through file-based consent.

```yaml
Type: Boolean
Parameter Sets: (All)
Aliases:

Required: True
Position: 1
Default value: False
Accept pipeline input: False
Accept wildcard characters: False
```

### -Directory
Directory containing the settings file; defaults to the current directory.

```yaml
Type: DirectoryInfo
Parameter Sets: (All)
Aliases:

Required: False
Position: 2
Default value: (Get-Location).Path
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

[https://abbgrade.github.io/PsSqlTestServer/docs/Set-SqlTestSettings.html](https://abbgrade.github.io/PsSqlTestServer/docs/Set-SqlTestSettings.html)

