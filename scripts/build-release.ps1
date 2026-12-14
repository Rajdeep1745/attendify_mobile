param(
    [ValidatePattern('^\d+\.\d+\.\d+$')]
    [string]$Version,

    [ValidateRange(1, 2100000000)]
    [int]$BuildNumber,

    [string]$PreviousApk,

    [string]$WebsiteApkDirectory,

    [switch]$InitialRelease,

    [switch]$CopyToWebsite
)

$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path -Parent $PSScriptRoot
$androidRoot = Join-Path $projectRoot 'android'
$websiteApkDirectory = if ($WebsiteApkDirectory) {
    [System.IO.Path]::GetFullPath($WebsiteApkDirectory)
} else {
    Join-Path (Split-Path -Parent $projectRoot) 'attendance-app-cu\public\apk'
}
$pubspecPath = Join-Path $projectRoot 'pubspec.yaml'
$expectedId = 'com.attendify.mobile'
$expectedCertificate = '9548c3684f23e8e37a0f61b22de4011d1e7b94699bf44bcea2ddf89ce156d647'

function Get-ApkMetadata {
    param([string]$ApkPath, [string]$Aapt, [string]$ApkSigner)

    $ErrorActionPreference = 'Continue'

    $badging = & $Aapt dump badging $ApkPath 2>&1
    if ($LASTEXITCODE -ne 0) { throw "Could not inspect APK: $ApkPath" }

    $package = $badging |
        Select-String "^package: name='([^']+)' versionCode='(\d+)' versionName='([^']+)'" |
        Select-Object -First 1
    if (-not $package) { throw "Could not read package and version from $ApkPath" }

    $signature = & $ApkSigner verify --print-certs $ApkPath 2>&1
    if ($LASTEXITCODE -ne 0) { throw "APK signature verification failed: $ApkPath" }

    $certificate = $signature |
        Select-String '^(?:Signer #1|V[0-9]+ Signer:) certificate SHA-256 digest: ([0-9a-fA-F]{64})\s*$' |
        Select-Object -First 1
    if (-not $certificate) { throw "Could not read signing certificate from $ApkPath" }

    return [pscustomobject]@{
        Id = $package.Matches[0].Groups[1].Value
        Code = [int]$package.Matches[0].Groups[2].Value
        Name = $package.Matches[0].Groups[3].Value
        Certificate = $certificate.Matches[0].Groups[1].Value.ToLowerInvariant()
    }
}

try {
    Write-Host 'Validating version and previous APK...'
    if ($CopyToWebsite -and -not (Test-Path -LiteralPath $websiteApkDirectory -PathType Container)) {
        throw "Website APK folder not found: $websiteApkDirectory"
    }
    $pubspec = Get-Content $pubspecPath -Raw
    $versionMatch = [regex]::Match($pubspec, '(?m)^version:\s*(\d+\.\d+\.\d+)\+(\d+)\s*$')
    if (-not $versionMatch.Success) { throw 'pubspec.yaml needs a version in major.minor.patch+build format.' }

    $releaseVersion = if ($PSBoundParameters.ContainsKey('Version')) { $Version } else { $versionMatch.Groups[1].Value }
    $releaseCode = if ($PSBoundParameters.ContainsKey('BuildNumber')) { $BuildNumber } else { [int]$versionMatch.Groups[2].Value }

    if (-not $PreviousApk) {
        $versionedApks = @(Get-ChildItem -LiteralPath $websiteApkDirectory -Filter '*.apk' -File -ErrorAction SilentlyContinue |
            ForEach-Object {
                if ($_.Name -match '^Attendify-\d+\.\d+\.\d+\+(\d+)\.apk$') {
                    [pscustomobject]@{ File = $_; BuildNumber = [int]$Matches[1] }
                }
            } |
            Sort-Object BuildNumber -Descending)
        $PreviousApk = if ($versionedApks.Count -gt 0) {
            $versionedApks[0].File.FullName
        } else {
            Join-Path $websiteApkDirectory 'Attendify.apk'
        }
    }
    if (-not (Test-Path -LiteralPath $PreviousApk -PathType Leaf)) {
        throw 'Previous APK is required to prevent version downgrades. Pass -PreviousApk with the latest distributed APK.'
    }

    $sdkLine = Get-Content (Join-Path $androidRoot 'local.properties') |
        Where-Object { $_ -match '^sdk.dir=' } | Select-Object -First 1
    if (-not $sdkLine) { throw 'Android SDK is not configured in android/local.properties.' }
    $sdk = ($sdkLine -split '=', 2)[1] -replace '\\\\', '\' -replace '\\:', ':'
    $buildTools = Get-ChildItem (Join-Path $sdk 'build-tools') -Directory |
        Sort-Object { [version]($_.Name -replace '-.*$', '') } -Descending | Select-Object -First 1
    if (-not $buildTools) { throw 'Android SDK build tools are missing.' }
    $aapt = Join-Path $buildTools.FullName 'aapt.exe'
    $apkSigner = Join-Path $buildTools.FullName 'apksigner.bat'

    $previous = Get-ApkMetadata -ApkPath $PreviousApk -Aapt $aapt -ApkSigner $apkSigner
    if ((Split-Path -Leaf $PreviousApk) -match '^Attendify-(\d+\.\d+\.\d+)\+(\d+)\.apk$' -and
        ($previous.Name -ne $Matches[1] -or $previous.Code -ne [int]$Matches[2])) {
        throw 'The previous APK filename does not match its embedded version.'
    }
    if ($previous.Id -ne $expectedId) { throw "Previous APK application ID is $($previous.Id), expected $expectedId." }
    if ($previous.Certificate -ne $expectedCertificate) { throw 'Previous APK has a different signing certificate.' }
    if ($InitialRelease) {
        if ($releaseVersion -ne '1.0.0' -or $releaseCode -ne 1 -or
            $previous.Name -ne '1.0.0' -or $previous.Code -ne 1) {
            throw '-InitialRelease is only for rebuilding 1.0.0+1 against the existing 1.0.0+1 APK.'
        }
        Write-Warning 'This rebuild has the same version code as the existing APK. Use build number 2 or higher for subsequent updates.'
    } elseif ($releaseCode -le $previous.Code) {
        throw "Build number $releaseCode must exceed the distributed APK build number $($previous.Code)."
    }
    Write-Host "Previous release: $($previous.Name)+$($previous.Code)"

    $properties = @{}
    $keyProperties = Join-Path $androidRoot 'key.properties'
    if (Test-Path $keyProperties) {
        Get-Content $keyProperties | Where-Object { $_ -match '^\s*[^#=]+=' } | ForEach-Object {
            $parts = $_ -split '=', 2
            $properties[$parts[0].Trim()] = $parts[1].Trim()
        }
    }
    $signing = @{
        storeFile = if ($env:ATTENDIFY_STORE_FILE) { $env:ATTENDIFY_STORE_FILE } else { $properties.storeFile }
        storePassword = if ($env:ATTENDIFY_STORE_PASSWORD) { $env:ATTENDIFY_STORE_PASSWORD } else { $properties.storePassword }
        keyAlias = if ($env:ATTENDIFY_KEY_ALIAS) { $env:ATTENDIFY_KEY_ALIAS } else { $properties.keyAlias }
        keyPassword = if ($env:ATTENDIFY_KEY_PASSWORD) { $env:ATTENDIFY_KEY_PASSWORD } else { $properties.keyPassword }
    }
    foreach ($name in $signing.Keys) {
        if ([string]::IsNullOrWhiteSpace($signing[$name])) { throw "Missing release signing setting: $name" }
    }
    $storePath = if ([System.IO.Path]::IsPathRooted($signing.storeFile)) {
        $signing.storeFile
    } else {
        Join-Path $androidRoot $signing.storeFile
    }
    if (-not (Test-Path -LiteralPath $storePath -PathType Leaf)) { throw 'Release keystore file does not exist.' }

    $releaseId = $env:ORG_GRADLE_PROJECT_ATTENDIFY_APPLICATION_ID
    if (-not $releaseId) {
        $gradleProperties = Join-Path (Join-Path $HOME '.gradle') 'gradle.properties'
        if (Test-Path $gradleProperties) {
            $idLine = Get-Content $gradleProperties | Where-Object { $_ -match '^ATTENDIFY_APPLICATION_ID=' } | Select-Object -First 1
            if ($idLine) { $releaseId = ($idLine -split '=', 2)[1].Trim() }
        }
    }
    if ($releaseId -ne $expectedId) {
        throw "Set ATTENDIFY_APPLICATION_ID=$expectedId in private Gradle properties or ORG_GRADLE_PROJECT_ATTENDIFY_APPLICATION_ID."
    }
    Write-Host 'Release identity and signing inputs are configured.'

    if ($releaseVersion -ne $versionMatch.Groups[1].Value -or $releaseCode -ne [int]$versionMatch.Groups[2].Value) {
        $updated = $pubspec.Substring(0, $versionMatch.Index) +
            "version: $releaseVersion+$releaseCode" +
            $pubspec.Substring($versionMatch.Index + $versionMatch.Length)
        [System.IO.File]::WriteAllText($pubspecPath, $updated)
        Write-Host "Updated pubspec.yaml to $releaseVersion+$releaseCode"
    }

    Push-Location $projectRoot
    try {
        $ErrorActionPreference = 'Continue'
        & flutter build apk --release
        $ErrorActionPreference = 'Stop'
        if ($LASTEXITCODE -ne 0) { throw 'Flutter release build failed.' }
    } finally {
        $ErrorActionPreference = 'Stop'
        Pop-Location
    }

    $builtApk = Join-Path $projectRoot 'build\app\outputs\flutter-apk\app-release.apk'
    if (-not (Test-Path $builtApk -PathType Leaf)) { throw 'Flutter completed without an APK.' }
    $built = Get-ApkMetadata -ApkPath $builtApk -Aapt $aapt -ApkSigner $apkSigner
    if ($built.Id -ne $expectedId -or $built.Code -ne $releaseCode -or $built.Name -ne $releaseVersion) {
        throw 'Built APK identity or version differs from pubspec.yaml.'
    }
    if ($built.Certificate -ne $previous.Certificate) { throw 'Built APK certificate does not match the distributed APK.' }

    $releaseDirectory = Join-Path $projectRoot 'build\releases'
    New-Item -ItemType Directory -Path $releaseDirectory -Force | Out-Null
    $destination = Join-Path $releaseDirectory "Attendify-$releaseVersion+$releaseCode.apk"
    Copy-Item -LiteralPath $builtApk -Destination $destination -Force
    Write-Host "Signed release APK: $destination"
    Write-Host "Application ID: $($built.Id); version: $($built.Name)+$($built.Code)"
    Write-Host "Signing certificate SHA-256: $($built.Certificate)"

    if ($CopyToWebsite) {
        $websiteDestination = Join-Path $websiteApkDirectory (Split-Path -Leaf $destination)
        $sourceHash = (Get-FileHash -LiteralPath $destination -Algorithm SHA256).Hash

        if (Test-Path -LiteralPath $websiteDestination -PathType Leaf) {
            $existingHash = (Get-FileHash -LiteralPath $websiteDestination -Algorithm SHA256).Hash
            if ($existingHash -ne $sourceHash) {
                throw "A different APK already exists at $websiteDestination. Resolve it before copying."
            }
            Write-Host "Website APK is already current: $websiteDestination"
        } else {
            $stagedPath = Join-Path $websiteApkDirectory ".$([guid]::NewGuid().ToString('N')).tmp"
            try {
                Copy-Item -LiteralPath $destination -Destination $stagedPath
                $stagedHash = (Get-FileHash -LiteralPath $stagedPath -Algorithm SHA256).Hash
                if ($stagedHash -ne $sourceHash) {
                    throw 'Website APK copy did not match the verified release APK.'
                }
                Move-Item -LiteralPath $stagedPath -Destination $websiteDestination
            } finally {
                if (Test-Path -LiteralPath $stagedPath) {
                    Remove-Item -LiteralPath $stagedPath
                }
            }
            Write-Host "Copied website APK: $websiteDestination"
        }
    }
} catch {
    Write-Error "Release process failed: $($_.Exception.Message)"
    exit 1
}
