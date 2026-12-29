# Compare local desktop bundles with the same offline APK. Each sample starts a
# fresh JVM. Preserve each variant's profile between runs for the warm numbers.
# Run with PowerShell 7. On Windows use the JRE distributed with each JAR.
param(
    [Parameter(Mandatory)][string]$BaselineJava,
    [Parameter(Mandatory)][string]$BaselineJar,
    [Parameter(Mandatory)][string]$CandidateJava,
    [Parameter(Mandatory)][string]$CandidateJar,
    [Parameter(Mandatory)][string]$Fixture,
    [ValidateRange(1, 50)][int]$Runs = 5
)

$ErrorActionPreference = 'Stop'
$root = [IO.Directory]::CreateTempSubdirectory('mangatan-bridge-')
$payload = @{
    method = 'extensionInfo'
    preferences = @()
    data = [Convert]::ToBase64String([IO.File]::ReadAllBytes((Resolve-Path $Fixture).Path))
} | ConvertTo-Json -Compress
$handler = [Net.Http.HttpClientHandler]::new()
$handler.UseProxy = $false
$client = [Net.Http.HttpClient]::new($handler)
$client.Timeout = [TimeSpan]::FromSeconds(45)

function Measure-BridgeLaunch([string]$Variant, [string]$Java, [string]$Jar, [bool]$Tier1, [int]$Run) {
    $profile = [IO.Directory]::CreateDirectory((Join-Path $root.FullName $Variant))
    $file = Get-Item -LiteralPath $Jar
    $info = [Diagnostics.ProcessStartInfo]::new((Resolve-Path $Java).Path)
    $info.WorkingDirectory = $file.DirectoryName
    $info.UseShellExecute = $false
    $info.RedirectStandardOutput = $true
    $info.RedirectStandardError = $true
    if ($Tier1) { $info.ArgumentList.Add('-XX:TieredStopAtLevel=1') }
    foreach ($arg in @('-jar', $file.Name, '0', $profile.FullName)) {
        $info.ArgumentList.Add($arg)
    }
    $timer = [Diagnostics.Stopwatch]::StartNew()
    $process = [Diagnostics.Process]::Start($info)
    try {
        $errors = $process.StandardError.ReadToEndAsync()
        do {
            $line = $process.StandardOutput.ReadLineAsync()
            if (!$line.Wait(45000) -or $timer.Elapsed.TotalSeconds -gt 45) {
                throw "Timed out waiting for $Variant to bind"
            }
            if ($null -eq $line.Result) { throw "Startup failed: $($errors.Result)" }
        } until ($line.Result -match 'server started on port (\d+)')
        $base = "http://127.0.0.1:$($Matches[1])"
        $drain = $process.StandardOutput.ReadToEndAsync()
        $capabilities = $client.GetStringAsync("$base/capabilities").GetAwaiter().GetResult()
        $ready = $timer.ElapsedMilliseconds
        if (!(ConvertFrom-Json $capabilities).sourceFactory) { throw 'Missing source factory support' }
        $body = [Net.Http.StringContent]::new($payload, [Text.Encoding]::UTF8, 'application/json')
        $response = $client.PostAsync("$base/dalvik", $body).GetAwaiter().GetResult()
        $extension = $timer.ElapsedMilliseconds
        $json = $response.Content.ReadAsStringAsync().GetAwaiter().GetResult()
        if (!$response.IsSuccessStatusCode -or (ConvertFrom-Json $json).itemType -ne 'manga') {
            throw "$Variant failed the fixture lookup"
        }
        $body.Dispose()
        $response.Dispose()
        $null = $client.GetStringAsync("$base/stop").GetAwaiter().GetResult()
        $null = $process.WaitForExit(5000)
        [PSCustomObject]@{
            Variant = $Variant
            Run = $Run
            ReadyMs = $ready
            FirstExtensionMs = $extension
            ExtensionOnlyMs = $extension - $ready
        }
    } finally {
        if (!$process.HasExited) { $process.Kill($true); $process.WaitForExit() }
        $process.Dispose()
    }
}

try {
    # Run zero includes a fresh profile and client initialization. Alternate
    # order and exclude that first pass from the warm summary.
    $samples = for ($i = 0; $i -le $Runs; $i++) {
        if ($i % 2 -eq 0) {
            Measure-BridgeLaunch released $BaselineJava $BaselineJar $false $i
            Measure-BridgeLaunch candidate $CandidateJava $CandidateJar $false $i
            Measure-BridgeLaunch tier1 $CandidateJava $CandidateJar $true $i
        } else {
            Measure-BridgeLaunch tier1 $CandidateJava $CandidateJar $true $i
            Measure-BridgeLaunch candidate $CandidateJava $CandidateJar $false $i
            Measure-BridgeLaunch released $BaselineJava $BaselineJar $false $i
        }
    }
    $samples | Format-Table -AutoSize
    $warm = $samples | Where-Object { $_.Run -gt 0 }
    foreach ($group in ($warm | Group-Object Variant)) {
        $median = [ordered]@{Variant = $group.Name; Samples = $group.Count}
        foreach ($metric in @('ReadyMs', 'FirstExtensionMs', 'ExtensionOnlyMs')) {
            $values = @($group.Group.$metric | Sort-Object)
            $middle = [int][Math]::Floor($values.Count / 2)
            $median[$metric] = ($values[$middle] + $values[$middle - 1 + ($values.Count % 2)]) / 2
        }
        Write-Host "Warm median $(ConvertTo-Json $median -Compress)"
    }
} finally {
    $client.Dispose()
    $root.Delete($true)
}
