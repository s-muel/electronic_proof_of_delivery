[CmdletBinding()]
param(
    [ValidateRange(1024, 65535)]
    [int]$Port = 9999
)

$ErrorActionPreference = 'Stop'
$npx = Get-Command npx.cmd -CommandType Application -ErrorAction Stop
$names = @('BAJ_R2_ACCOUNT_ID', 'BAJ_R2_ACCESS_KEY_ID',
    'BAJ_R2_SECRET_ACCESS_KEY', 'BAJ_R2_BUCKET_NAME', 'BAJ_SMS_FIREBASE_WEB_API_KEY')
$original = @{}
foreach ($name in $names) {
    $original[$name] = [Environment]::GetEnvironmentVariable($name, 'Process')
}

function Read-RequiredValue([string]$Label, [switch]$Hidden) {
    do {
        if ($Hidden) {
            $secureValue = Read-Host $Label -AsSecureString
            try {
                $value = ([System.Net.NetworkCredential]::new('', $secureValue)).Password.Trim()
            } finally {
                $secureValue.Dispose()
            }
        } else {
            $value = (Read-Host $Label).Trim()
        }
        if (!$value) { Write-Host 'A value is required. Please try again.' }
    } while (!$value)
    return $value
}

Push-Location -LiteralPath $PSScriptRoot
try {
    Write-Host 'BAJ quote upload server setup'
    Write-Host 'Credentials stay in this process only and are not saved to a file.'
    if (!$env:BAJ_R2_ACCOUNT_ID) {
        $env:BAJ_R2_ACCOUNT_ID = Read-RequiredValue 'Cloudflare Account ID'
    }
    if (!$env:BAJ_R2_ACCESS_KEY_ID) {
        $env:BAJ_R2_ACCESS_KEY_ID = Read-RequiredValue 'R2 Access Key ID' -Hidden
    }
    if (!$env:BAJ_R2_SECRET_ACCESS_KEY) {
        $env:BAJ_R2_SECRET_ACCESS_KEY = Read-RequiredValue 'R2 Secret Access Key' -Hidden
    }
    $env:BAJ_R2_BUCKET_NAME = 'baj'
    if (!$env:BAJ_SMS_FIREBASE_WEB_API_KEY) {
        $env:BAJ_SMS_FIREBASE_WEB_API_KEY = Read-RequiredValue 'Firebase Web API key for bajfreight-system' -Hidden
    }
    Write-Host "Starting Netlify functions at http://localhost:$Port"
    Write-Host 'In another terminal, run:'
    Write-Host "flutter run -d chrome --dart-define=DOCUMENT_FUNCTION_BASE_URL=http://localhost:$Port --dart-define=SMS_FUNCTION_BASE_URL=http://localhost:$Port"
    Write-Host 'Stop any other functions server using this port first. Press Ctrl+C to stop.'
    & $npx.Source netlify-cli functions:serve --port $Port
    if ($LASTEXITCODE -ne 0) { throw "Netlify exited with code $LASTEXITCODE." }
} finally {
    foreach ($name in $names) {
        [Environment]::SetEnvironmentVariable($name, $original[$name], 'Process')
    }
    Pop-Location
}
