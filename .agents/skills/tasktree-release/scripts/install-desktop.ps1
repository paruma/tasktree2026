param(
    [Parameter(Mandatory=$true)][string]$Version,
    [Parameter(Mandatory=$true)][string]$Source,
    [Parameter(Mandatory=$true)][string]$ExpectedHash,
    [switch]$CloseTaskTree
)
$ErrorActionPreference = 'Stop'
$desktop = [Environment]::GetFolderPath('Desktop')
$destination = Join-Path $desktop 'tasktree.exe'
$stamp = Get-Date -Format 'yyyyMMdd-HHmmss-fff'
$backupRoot = Join-Path $env:TEMP 'tasktree-backups'
$backup = Join-Path $backupRoot "tasktree-$stamp.exe"
$stage = Join-Path $desktop ".tasktree-$stamp.new"

if ((Get-FileHash -LiteralPath $Source -Algorithm SHA256).Hash -ne $ExpectedHash) {
    throw 'Release EXE SHA-256 mismatch'
}
if ((Get-Item -LiteralPath $Source).VersionInfo.ProductVersion -ne $Version) {
    throw 'Unexpected Release EXE version'
}
$oldHash = (Get-FileHash -LiteralPath $destination -Algorithm SHA256).Hash
if ($oldHash -eq $ExpectedHash) {
    [pscustomobject]@{ Version=$Version; Installed=$destination; SHA256=$oldHash; AlreadyInstalled=$true } | ConvertTo-Json -Compress
    exit 0
}
$running = @(Get-Process -Name tasktree -ErrorAction SilentlyContinue | Where-Object { $_.Path -eq $destination })
if ($running.Count -gt 0 -and !$CloseTaskTree) {
    throw 'Desktop Task Tree is open. Obtain approval before using --close-task-tree.'
}
[void][IO.Directory]::CreateDirectory($backupRoot)
[IO.File]::Copy($Source, $stage)
try {
    if ((Get-FileHash -LiteralPath $stage -Algorithm SHA256).Hash -ne $ExpectedHash) {
        throw 'Staged EXE SHA-256 mismatch'
    }
    foreach ($process in $running) {
        if (!$process.CloseMainWindow() -and !$process.HasExited) { throw 'Could not close Task Tree normally' }
        if (!$process.WaitForExit(8000)) { throw 'Task Tree did not exit normally' }
    }
    [IO.File]::Replace($stage, $destination, $backup)
    $installedHash = (Get-FileHash -LiteralPath $destination -Algorithm SHA256).Hash
    $backupHash = (Get-FileHash -LiteralPath $backup -Algorithm SHA256).Hash
    if ($installedHash -ne $ExpectedHash -or $backupHash -ne $oldHash) {
        throw 'Installed EXE or backup SHA-256 mismatch'
    }
    $process = Start-Process -FilePath $destination -WorkingDirectory $desktop -PassThru
    for ($attempt=0; $attempt -lt 40; $attempt++) {
        Start-Sleep -Milliseconds 200
        $process.Refresh()
        if ($process.HasExited -or $process.MainWindowHandle) { break }
    }
    if (!$process.MainWindowHandle) { throw 'Updated Task Tree did not open a window' }
    [pscustomobject]@{ Version=$Version; Installed=$destination; SHA256=$installedHash; Backup=$backup; RestartedProcess=$process.Id } | ConvertTo-Json -Compress
} finally {
    if ([IO.File]::Exists($stage)) { [IO.File]::Delete($stage) }
}
