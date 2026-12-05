---
external help file: PsSqlTestServer-help.xml
Module Name: PsSqlTestServer
online version: https://abbgrade.github.io/PsSqlTestServer/docs/Test-SqlTestBackend.html
schema: 2.0.0
---

# Test-SqlTestBackend

## SYNOPSIS
Tests whether a backend is available for generic SQL test instances.

## SYNTAX

```
Test-SqlTestBackend [[-Backend] <String>] [[-ExcludeBackend] <String[]>] [-ProgressAction <ActionPreference>]
 [<CommonParameters>]
```

## DESCRIPTION
Checks providers in the same order as New-SqlTestInstance, limited by -Backend and
-ExcludeBackend.
The default Auto backend tries LocalDB, Docker, and then Azure.
Explicitly selected backends are checked alone, and an explicitly selected backend
cannot also be excluded.

Azure is eligible only when billable-resource consent is configured.
With consent,
Azure requires the Az modules and an authenticated context.
The Azure check does not
verify resource groups, permissions, networking, or database connectivity.
Unavailable providers are reported in verbose output.
Provider errors are reported
by the provider, and its result determines whether later providers are checked.
Terminating provider exceptions propagate.
Error action follows PowerShell scoping
and any error handling within the providers.
Errors reading or parsing the selected consent settings file also terminate the check.
A true result does not guarantee that provisioning will succeed.

This command only checks prerequisites.
It does not create or remove resources or
change the Azure context.

## EXAMPLES

### EXAMPLE 1
```
Import-Module PsSqlTestServer
Test-SqlTestBackend
```

Checks whether a backend can be used without creating resources.
Illustrative output: $true when an eligible backend is available; otherwise $false.

### EXAMPLE 2
```
Import-Module PsSqlTestServer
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
```

Uses the Boolean result to skip provisioning-dependent tests during Pester discovery.
No resources are created during discovery.
Illustrative output: discovery skips the Describe block when no backend is available.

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

### -ProgressAction
Controls how PowerShell responds to progress updates during the command.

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

### bool
## NOTES

## RELATED LINKS

[https://abbgrade.github.io/PsSqlTestServer/docs/Test-SqlTestBackend.html](https://abbgrade.github.io/PsSqlTestServer/docs/Test-SqlTestBackend.html)

