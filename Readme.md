# Readme

PsSqlTestServer provides commands to manage SQL servers for tests.

For details, visit the [GitHub Pages](https://abbgrade.github.io/PsSqlTestServer/).

## Installation

This module can be installed from [PsGallery](https://www.powershellgallery.com/packages/PsSqlTestServer).

```powershell
Install-Module -Name PsSqlTestServer
```

Alternatively it can be built and installed from the sources:

1. Install the development dependencies
2. Download or clone it from GitHub
3. Run the installation task:

```powershell
Invoke-Build Install
```

### Backends

Install only the dependencies for the backend you plan to use. Non-Azure
backends do not require Az modules.

#### Azure SQL

```powershell
Install-Module -Name Az.Accounts, Az.Resources, Az.Sql
Connect-AzAccount
```

The Azure SQL backend requires `Az.Accounts`, `Az.Resources`, and `Az.Sql`.
Sign in with an account that has permission to create Azure SQL resources.

Compatibility was tested with Az 12.2.0 and 16.4.0:

| Module | [Az 12.2.0](https://www.powershellgallery.com/packages/Az/12.2.0) | [Az 16.4.0](https://www.powershellgallery.com/packages/Az/16.4.0) |
| --- | --- | --- |
| `Az.Accounts` | 3.0.3 | 5.5.4 |
| `Az.Resources` | 7.3.0 | 10.2.2 |
| `Az.Sql` | 5.2.0 | 7.3.0 |

#### SQL Server in Docker

```powershell
Install-Module -Name psdocker -MinimumVersion 1.10.0
```

Install and start Docker separately. Creating a SQL Server container also
requires accepting the SQL Server EULA with `-AcceptEula`.
Compatibility: psdocker 1.10.0 or later.

#### SQL Server LocalDB

```powershell
Install-Module -Name PsSqlLocalDb -MinimumVersion 0.6.0
```

LocalDB also requires the
[SQL Server Express LocalDB utility](https://learn.microsoft.com/sql/database-engine/configure-windows/sql-server-express-localdb),
which must be installed separately.
Compatibility: PsSqlLocalDb 0.6.0 or later.

## Usage

See [the command reference](./docs/) for descriptions and examples.

### Create a temporary SQL Server

`New-SqlTestInstance` prefers LocalDB, then Docker, and then Azure when
billable resources are allowed. It accepts the SQL Server EULA when using Docker:

```powershell
$instance = New-SqlTestInstance

# Use $instance.ConnectionString with SQL client libraries or tools.

$instance | Remove-SqlTestInstance
```

Use provider-specific commands when you need to control the backend:

```powershell
# LocalDB
$instance = New-SqlTestLocalInstance
$instance | Remove-SqlTestLocalInstance

# Docker
$instance = New-SqlTestDockerInstance `
    -DockerContainerName 'sql-test' `
    -Port 58955 `
    -AcceptEula
$instance | Remove-SqlTestDockerInstance

# Azure SQL
Connect-AzAccount
$instance = New-SqlTestAzureInstance -FirewallRule justme
$instance | Remove-SqlTestAzureInstance
```

LocalDB also supports a direct connection with `-Connected`. Docker requires
Docker, `psdocker`, and SQL Server EULA acceptance. Azure SQL requires the
authenticated Az modules and permission to create resources. If the Azure
resource group does not exist, pass `-Location` to `New-SqlTestAzureInstance`.
Azure resources may incur charges; removing the server leaves its resource group.

### Opt in to generic Azure fixtures

`New-SqlTestInstance` and `New-SqlTestDatabase` allow Azure creation when any
of these sources grants consent:

- The `-AllowBillableResources` switch.
- `PSSQLTESTSERVER_ALLOW_BILLABLE_RESOURCES=true` in the environment.
- `"AllowBillableResources": true` in `.PsSqlTestServer.settings.json`.

The environment value must be `true` or `false`, case-insensitive and without
whitespace; the file value must be a JSON boolean. The first file found in the
current directory, calling script directory, or `$HOME` is used. Invalid values
warn; malformed or unreadable files stop creation when file lookup is needed.
False does not override another source's true value. To revoke consent, remove
or set every configured grant to false and do not pass the switch.

Consent allows automatic Azure fallback when LocalDB and Docker are unavailable,
unless Azure is excluded. It also permits explicit Azure instance and database
creation. Provider-specific Azure commands are not gated by these settings.

Azure requires authentication, permissions, and network access. Generic instance
creation also requires an existing `PsSqlTestServer` resource group and access
to `https://ipv4.icanhazip.com`. Resources can incur charges and remain after
failure; check the subscription and manually remove leftovers.

### Check provider availability

Use [`Test-SqlTestBackend`](./docs/Test-SqlTestBackend.md) to check whether the
generic instance workflow has an eligible backend without creating resources.
It checks LocalDB, Docker, then Azure; Azure requires configured billable-resource
consent. A true result does not guarantee that provisioning will succeed.

```powershell
Test-SqlTestBackend
```

Use `-Backend` and `-ExcludeBackend` to match the selection passed to
`New-SqlTestInstance`. See the command reference for a Pester discovery example
and details. To check individual providers:

```powershell
Test-SqlTestLocalDb -Verbose
Test-SqlTestDocker -Verbose
Test-SqlTestAzure -Verbose
```

### Create and remove a temporary database

Open a connection to a local instance, create an isolated database, and clean
it up together with the instance:

```powershell
$instance = $null
$instanceConnection = $null
$database = $null

try {
    $instance = New-SqlTestInstance -ErrorAction Stop
    $instanceConnection = $instance | Connect-TSqlInstance -ErrorAction Stop
    $database = New-SqlTestDatabase `
        -Instance $instance `
        -InstanceConnection $instanceConnection `
        -ErrorAction Stop

    # Use $database.ConnectionString in your test.
}
finally {
    try {
        if ($database) {
            $database | Remove-SqlTestDatabase -ErrorAction Stop
        }
    }
    finally {
        try {
            if ($instanceConnection) {
                Disconnect-TSqlInstance -Connection $instanceConnection -ErrorAction Stop
            }
        }
        finally {
            if ($instance) {
                $instance | Remove-SqlTestInstance -ErrorAction Stop
            }
        }
    }
}
```

The cleanup uses the returned objects. If creation fails after provisioning a
resource but before returning it, that resource may require manual cleanup.

For an existing Azure SQL Server in the default `PsSqlTestServer` resource
group, retrieve the server first. If there are multiple servers, the command
selects the first:

```powershell
Connect-AzAccount
$instance = Get-SqlTestAzureInstance
$database = New-SqlTestAzureDatabase -Server $instance
$database | Remove-SqlTestAzureDatabase
```

This removes the database, not the existing server.

To create a temporary Azure SQL Server and database in one operation, pass a
subscription instead:

```powershell
$database = New-SqlTestAzureDatabase -Subscription 'My Azure subscription'
$database | Remove-SqlTestAzureDatabase
```

When `RemoveServer` is included on the returned Azure database, removing the
database also removes the server created for it.

### Azure test subscription

[`Get-SqlTestAzureSubscription`](./docs/Get-SqlTestAzureSubscription.md)
resolves a subscription name or ID without changing the Azure context or
creating resources. It uses the first configured source in this order:

1. The `-Subscription` argument or settings file in the specified `-Directory`.
2. The `PSSQLTESTSERVER_AZURE_SUBSCRIPTION` environment variable.
3. `.PsSqlTestServer.settings.json` in the current working directory.
4. That file in the calling script's directory, if called from a script.
5. That file in `$HOME`.
6. The current Az context's subscription ID.

`-Subscription` and `-Directory` are mutually exclusive.

Create a settings file in the current directory with
[`New-SqlTestSettings`](./docs/New-SqlTestSettings.md):

```powershell
New-SqlTestSettings -AzureSubscription 'My Azure subscription'
```

The command accepts `-Directory` to select a different directory and always
uses the file name `.PsSqlTestServer.settings.json`. It does not overwrite an
existing file. The file can also be configured manually:

```json
{
    "AzureSubscription": "My Azure subscription"
}
```

The resolver converts `AzureSubscription` to a single string without validation.
Missing or null values become an empty string; arrays are converted using
PowerShell's string conversion. Use a non-empty subscription name or ID when
passing the result to Azure commands. Settings-file reads interpret paths as
wildcard paths.

Reading or parsing settings errors are reported without falling back; partial
content can still produce output after a non-terminating read error. Malformed
JSON can produce a terminating error. If checking a default settings location
fails, the error is reported and the search continues. Use `-ErrorAction Stop`
to stop on non-terminating errors. A context returned with a non-terminating Az
error may still supply an ID. An explicit `-Directory` without a settings file
fails during parameter binding. Az.Accounts and an authenticated context are
needed only for the last fallback.

```powershell
$subscription = Get-SqlTestAzureSubscription -ErrorAction Stop
$database = New-SqlTestAzureDatabase -Subscription $subscription -ErrorAction Stop
$database | Remove-SqlTestAzureDatabase
```

The resolver does not change the context, but the database creation command
selects the supplied subscription and creates Azure resources.

## Changelog

See the [changelog](./CHANGELOG.md) file.

## Architecture Decision Records

See the [Architecture Decision Records](./adr/README.md).

## Development

- This is a [Portable Module](https://docs.microsoft.com/de-de/powershell/scripting/dev-cross-plat/writing-portable-modules?view=powershell-7).
- [VSCode](https://code.visualstudio.com) is recommended as IDE. [VSCode Tasks](https://code.visualstudio.com/docs/editor/tasks) are configured.
- Build automation is based on [InvokeBuild](https://github.com/nightroman/Invoke-Build)
- Test automation is based on [Pester](https://pester.dev)
- Azure tests can use a local, Git-ignored `.PsSqlTestServer.settings.json` file
  in the repository root:

  ```json
  {
      "AzureSubscription": "My Azure subscription"
  }
  ```

  Azure integration tests use `Get-SqlTestAzureSubscription`. The
  `PSSQLTESTSERVER_AZURE_SUBSCRIPTION` environment variable takes precedence
  over the file. If no settings are configured, tests use the current Azure
  context rather than a fixed subscription. For example:

  ```powershell
  $env:PSSQLTESTSERVER_AZURE_SUBSCRIPTION = 'My Azure subscription'
  Invoke-Pester
  ```

  Run tests from the repository root to discover its settings file. The
  resolver also checks the calling script's directory and `$HOME`. Integration
  tests require exactly one non-empty subscription; errors stop test setup.

- Azure integration tests create SQL servers. Set `PSSQLTESTSERVER_AZURE_LOCATION`
  to a region where your subscription can create SQL servers (for example,
  `northeurope`). Without it, the existing resource group's location is used.
  If the group does not exist, the variable is required for tests that create
  servers directly. Region availability depends on the subscription.
  The `New-SqlTestAzureDatabase -Subscription` integration test creates its own
  server internally and cannot pass this location override; it requires an
  existing `PsSqlTestServer` resource group in a usable region.
  To troubleshoot provisioning, enable verbose output for the test run:

  ```powershell
  & { $VerbosePreference = 'Continue'; Invoke-Pester -Path .\test\Get-AzureInstance.Tests.ps1 }
  ```

  Verbose output includes Azure account and resource identifiers; review it
  before sharing.
- Commands are named based on [Approved Verbs for PowerShell Commands](https://docs.microsoft.com/de-de/powershell/scripting/developer/cmdlet/approved-verbs-for-windows-powershell-commands)
- This project uses [git-flow](https://github.com/nvie/gitflow).
- This project uses [keep a changelog](https://keepachangelog.com/en/1.0.0/).
- This project uses [PsBuildTasks](https://github.com/abbgrade/PsBuildTasks).
- Architectural decisions are documented as [MADR](https://adr.github.io/madr/).

### Build

The build scripts require InvokeBuild. If it is not installed, install it with the command `Install-Module InvokeBuild`.

You can build the module using the VS Code build task or with the command `Invoke-Build Build`.

### Release

1. Create a release branch using git-flow.
2. Update the version number in the module manifest.
3. Extend the changelog in `CHANGELOG.md`.
4. If you want to create a pre-release.
   1. Push the release branch to GitHub, to publish the pre-release to PsGallery.
5. Finish release using git-flow.
6. Check if tags are not pushed to GitHub.
7. Check if the release branch is deleted on GitHub.
8. Create the release on GitHub.
