---
external help file: PsSqlTestServer-help.xml
Module Name: PsSqlTestServer
online version: https://abbgrade.github.io/PsSqlTestServer/docs/Remove-SqlTestDatabase.html
schema: 2.0.0
---

# Remove-SqlTestDatabase

## SYNOPSIS
Removes a database.

## SYNTAX

```
Remove-SqlTestDatabase [-Name] <String> [[-InstanceConnection] <SqlConnection>] [[-Backend] <String>]
 [[-ResourceGroupName] <String>] [[-ServerName] <String>] [[-Connection] <SqlConnection>]
 [[-DisconnectInstanceConnection] <Boolean>] [[-DisconnectConnection] <Boolean>]
 [-ProgressAction <ActionPreference>] [-WhatIf] [-Confirm] [<CommonParameters>]
```

## DESCRIPTION
Removes a database returned by New-SqlTestDatabase.
Local databases require the instance connection;
Azure databases are identified by their Backend and use their server and resource group metadata.
The database
connection is closed before removal.
A Connection matching the effective InstanceConnection is not closed as a database connection.
The instance
connection is disposed after removal when its cleanup flag is set.
Explicit connection parameters override piped
values, which are not separately tracked.
Piped cleanup flags apply to the effective connections, including overrides.
Do not replace a fixture's module-owned InstanceConnection or Connection.
Azure server resources are not removed.

## EXAMPLES

### EXAMPLE 1
```
$instance = New-SqlTestInstance
PS> $instanceConnection = $instance | Connect-TSqlInstance
PS> $database = New-SqlTestDatabase -Instance $instance -InstanceConnection $instanceConnection
PS> $database | Remove-SqlTestDatabase
Removes the database created for this example.
Illustrative output: the database is dropped; output depends on the SQL client module version.
PS> Disconnect-TSqlInstance -Connection $instanceConnection
PS> $instance | Remove-SqlTestInstance
Closes the connection and removes the server instance. Provider availability varies by environment.
```

## PARAMETERS

### -Name
Specifies the database name, or accepts the InitialCatalog property from the pipeline.

```yaml
Type: String
Parameter Sets: (All)
Aliases: InitialCatalog

Required: True
Position: 1
Default value: None
Accept pipeline input: True (ByPropertyName)
Accept wildcard characters: False
```

### -InstanceConnection
Specifies the open instance connection required for local databases.

```yaml
Type: SqlConnection
Parameter Sets: (All)
Aliases:

Required: False
Position: 2
Default value: None
Accept pipeline input: True (ByPropertyName)
Accept wildcard characters: False
```

### -Backend
Specifies the database backend.

```yaml
Type: String
Parameter Sets: (All)
Aliases:

Required: False
Position: 3
Default value: None
Accept pipeline input: True (ByPropertyName)
Accept wildcard characters: False
```

### -ResourceGroupName
Specifies the Azure resource group.

```yaml
Type: String
Parameter Sets: (All)
Aliases:

Required: False
Position: 4
Default value: None
Accept pipeline input: True (ByPropertyName)
Accept wildcard characters: False
```

### -ServerName
Specifies the Azure SQL server.

```yaml
Type: String
Parameter Sets: (All)
Aliases:

Required: False
Position: 5
Default value: None
Accept pipeline input: True (ByPropertyName)
Accept wildcard characters: False
```

### -Connection
Specifies a connection to the database.

```yaml
Type: SqlConnection
Parameter Sets: (All)
Aliases:

Required: False
Position: 6
Default value: None
Accept pipeline input: True (ByPropertyName)
Accept wildcard characters: False
```

### -DisconnectInstanceConnection
Specifies whether to dispose the fixture instance connection after removal.

```yaml
Type: Boolean
Parameter Sets: (All)
Aliases:

Required: False
Position: 7
Default value: False
Accept pipeline input: True (ByPropertyName)
Accept wildcard characters: False
```

### -DisconnectConnection
Specifies whether to dispose the database connection instead of only closing it.

```yaml
Type: Boolean
Parameter Sets: (All)
Aliases:

Required: False
Position: 8
Default value: False
Accept pipeline input: True (ByPropertyName)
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

[https://abbgrade.github.io/PsSqlTestServer/docs/Remove-SqlTestDatabase.html](https://abbgrade.github.io/PsSqlTestServer/docs/Remove-SqlTestDatabase.html)

