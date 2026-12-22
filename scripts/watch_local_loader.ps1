# Read only numeric batch bounds from the current user's local loader.
# No connection details, process command lines or candidate data are written.
[CmdletBinding()]
param([switch]$Once)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$output = Join-Path $root 'benchmarks/local-runner.json'
$stopFile = Join-Path $root 'benchmarks/stop-runner-watch'
$until = (Get-Date).AddHours(24)
$misses = 0
$utf8 = [System.Text.UTF8Encoding]::new($false)
$sessionId = (Get-Process -Id $PID).SessionId
do {
    if (Test-Path -LiteralPath $stopFile) { break }
    $batches = @(Get-CimInstance Win32_Process -Filter "Name='psql.exe' AND SessionId=$sessionId" |
        ForEach-Object {
            if ($_.CommandLine -match 'scale_applications\.sql' -and
                $_.CommandLine -match 'talentra_bench\b' -and
                $_.CommandLine -match '127\.0\.0\.1:5432' -and
                $_.CommandLine -match 'application_start=(\d+).*application_end=(\d+)') {
                $first = [int]$Matches[1]
                $last = [int]$Matches[2]
                if ($first -ge 1 -and $last -le 5000000 -and ($first-1)%50000 -eq 0 -and ($last-$first) -eq 49999) {
                    [ordered]@{first=$first; last=$last; started=$_.CreationDate.ToUniversalTime().ToString('o')}
                }
            }
        })
    if ($batches.Count -eq 0) { $misses++ } else { $misses=0 }
    $summary = [ordered]@{
        source='local-runner'
        checked=[DateTime]::UtcNow.ToString('o')
        writers=$batches.Count
        batch=if ($batches.Count -eq 1) { $batches[0] } else { $null }
    }
    [System.IO.File]::WriteAllText($output, ($summary | ConvertTo-Json -Compress), $utf8)
    if ($Once -or $misses -ge 3) { break }
    Start-Sleep -Seconds 15
} while ((Get-Date) -lt $until)
