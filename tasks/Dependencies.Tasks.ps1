task InstallBuildDependencies -Jobs InstallReleaseDependencies, {
    Install-Module platyPs -Scope CurrentUser -ErrorAction Stop -Verbose
}

task InstallTestDependencies -Jobs InstallReleaseDependencies, {
    Install-Module psdocker -Scope CurrentUser -MinimumVersion 1.10.0 -ErrorAction Stop -Verbose -AllowPrerelease:$AllowPrerelease
    Install-Module PsSqlLocalDb -Scope CurrentUser -MinimumVersion 0.6.0 -ErrorAction Stop -Verbose -AllowPrerelease:$AllowPrerelease
}

task InstallReleaseDependencies -Jobs {
    Install-Module PsSqlClient -Scope CurrentUser -MinimumVersion 2.4.0-alpha0037 -ErrorAction Stop -Verbose -AllowPrerelease:$AllowPrerelease -AllowClobber
}
