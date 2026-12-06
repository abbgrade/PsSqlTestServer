# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [1.11.0] - 2026-11-29

### Added

- Added `Test-SqlTestBackend`, with `-Backend` and `-ExcludeBackend`, to check generic SQL backend eligibility without provisioning resources.
- `New-SqlTestInstance` and `New-SqlTestDatabase` accept billable-resource consent from an environment variable or settings file.
- `New-SqlTestInstance` can automatically select Azure when local providers are unavailable and consent is granted.

### Changed

- `New-SqlTestDatabase` requires an instance with a recognized `Backend`; provider-specific instance commands now return this metadata.
- `New-SqlTestDatabase -Connected` can open its own local instance connection. `Remove-SqlTestDatabase` disposes module-owned local connections while leaving an unflagged caller-supplied instance connection open.
- `Remove-SqlTestDatabase` accepts backend, connection, and cleanup metadata as parameters and identifies Azure databases by `Backend` rather than server metadata.
- `New-SqlTestAzureDatabase` returns `Backend = Azure` for generic database removal.
- A nonempty `PSSQLTESTSERVER_ALLOW_BILLABLE_RESOURCES` value takes precedence over settings-file consent; invalid environment values, non-Boolean file values, and non-object roots deny consent without warnings.
- `New-SqlTestInstance` supports backend selection and exclusions, with explicit opt-in for Azure; `Remove-SqlTestInstance` removes Azure servers marked with `RemoveServer`.
- `New-SqlTestAzureDatabase` now supports a custom database name and returning an authenticated database connection.
- `New-SqlTestDatabase` and `Remove-SqlTestDatabase` support Azure databases, with explicit billing opt-in for creation.
- Database removal closes the database connection while leaving the separate instance connection open.
- `Remove-SqlTestDatabase` reports the removal target and connection closure in verbose output.
- Azure resources may remain after setup errors and must be removed when no longer needed.

### Fixed

- `New-SqlTestDatabase -Connected` now supports Docker instances whose container `Name` property is read-only without changing the original instance.

## [1.10.0] - 2026-11-29

### Changed

- `Get-SqlTestAzureInstance` now uses the configured test subscription by default, falling back to the current Azure context.
- `New-SqlTestAzureInstance` and new-server creation with `New-SqlTestAzureDatabase -CreateServer` use the configured test subscription when none is specified.
- Added verbose diagnostics identifying the source used by `Get-SqlTestAzureSubscription`.

## [1.9.0] - 2026-11-10

### Added

- Added verbose output showing the versions of the Az modules used by `Test-SqlTestAzure`.
- Added verbose output showing installed LocalDB versions in `Test-SqlTestLocalDb`.
- Added `Get-SqlTestAzureSubscription` to resolve one test subscription from an explicit subscription or settings directory, ambient configuration, or the current Azure context.
- Added `New-SqlTestSettings` to create a settings file.

### Changed

- Azure integration tests use the shared subscription resolver and fall back to the current Azure context.
- Clarified the optional dependencies and tested versions for the Azure SQL, Docker, and LocalDB backends in the README.

## [1.8.0] - 2026-11-08

### Changed

- Added standard `-WhatIf` support to commands that create or remove SQL instances and databases, forwarding previews to the Docker and LocalDB providers.
- Updated the PsSqlLocalDb dependency to 0.6.0.
- Updated the psdocker dependency to 1.10.0.
- Expanded comment-based help and refreshed generated Markdown help for all public commands.
- Added captured LocalDB output to the `Get-SqlTestInstance` example.
- Replaced illustrative output with captured output for locally runnable Get and New command examples.
- Replaced illustrative Azure Get/New output with captured output and redacted temporary resource names.
- Changed the Azure SQL `justme` firewall rule to resolve an IPv4 address.
- Report `justme` IPv4 lookup failures as terminating errors; the Azure SQL server may already have been created.
- Consolidated SQL connection string construction across Azure, LocalDB, and database commands.
- Added verbose diagnostics to `Get-AzureInstance` for the selected Azure context and resource group, and validation that the requested subscription and resource group exist.
- Added an optional `Location` parameter to `New-SqlTestAzureInstance` and a location override for the Get-AzureInstance integration test. A location must be supplied when creating a resource group.
- Added verbose Azure SQL provisioning diagnostics to `New-SqlTestAzureInstance`.

## [1.7.4] - 2026-11-06

### Changed

- Updated the psdocker dependency to 1.9.0.
- Updated the Docker instance test to use an available ephemeral port.

## [1.7.3] - 2026-01-05

### Changed

- Reverted dependency to minimum version.

## [1.7.2] - 2026-01-02

### Changed

- Changed dependency to RequiredVersion.

## [1.7.1] - 2025-12-18

### Changed

- Updated PsSqlClient to 2.3.1 for compatibility with Az v14.

## [1.7.0] - 2025-12-17

### Changed

- Updated PsSqlClient to 2.3.0.

### Added

- Added new command `Get-AzureInstance` that works like `New-AzureInstance` but does not create new resources but reuses existing.
- Added new parameter set to `New-AzureDatabase` that creates a server and extended `Remove-AzureDatabase` to clean up that created server.

## [1.6.2] - 2026-01-02

### Changed

- Reverted dependency to minimum version.

## [1.6.1] - 2026-01-02

### Changed

- Set dependency to required version.

## [1.6.0] - 2023-03-07

### Added

- Added Version filter parameter for `Get-LocalInstance`.
- Parameter to create a SqlClientConnection in `New-LocalInstance`.
- Parameter to create a SqlClientConnection in `New-Database`.

## [1.5.0] - 2022-09-30

### Added

- Parameter to specify sql server version in `New-LocalInstance`.

## [1.4.0] - 2022-09-27

## Added

- Added `Clear-LocalInstance` command.
- Added DatabaseCredential property to `New-DockerInstance`.

## [1.3.0] - 2022-08-07

### Added

- New-AzureInstance, Remove-AzureInstance and New-DatabaseName commands

### Changed

- New-AzureDatabase does not create a server anymore.

## [1.2.0] - 2022-03-27

### Added

- Commands New-LocalInstance, Remove-LocalInstance and Get-Instance.
- Parameter First Get-LocalInstance, to limit number or results.

### Changed

- New-Instance does not reuse a existing but creates a new localdb instance.
- Remove-Instance removes local db instances.

## [1.1.0] - 2022-03-27

### Added

- Commands New-Database and Remove-Database.

## [1.0.0] - 2022-03-20

### Added

- Optional Port parameter for New-DockerSqlServer.
- Commands for Azure-based test databases.

### Changed

- Added default command prefix `SqlTest`.
- Changed almost all command names.

<!-- markdownlint-configure-file {"MD024": { "siblings_only": true } } -->
