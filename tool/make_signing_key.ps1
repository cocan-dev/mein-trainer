# Makes the key that signs the app, once. Android only lets an update install
# over an app signed with the same key, so keep a copy of the key file and its
# password somewhere safe: without them, updating means uninstalling.
#
#   .\tool\make_signing_key.ps1
#
# You are asked for a password. It is written, readable, to android\key.properties
# on this computer, where the build looks for it; git ignores that file.

param([string]$Folder = (Join-Path $HOME 'mein-trainer-key'))

$ErrorActionPreference = 'Stop'
$store = Join-Path $Folder 'mein-trainer.jks'
$settings = Join-Path (Split-Path $PSScriptRoot -Parent) 'android\key.properties'

# A key is never written over: the installed app depends on it.
foreach ($there in $store, $settings) {
    if (Test-Path $there) {
        Write-Host "There is already a $there. Nothing was changed."
        exit 1
    }
}

$keytool = @(
    $(if ($env:JAVA_HOME) { Join-Path $env:JAVA_HOME 'bin\keytool.exe' }),
    (Join-Path $env:ProgramFiles 'Android\Android Studio\jbr\bin\keytool.exe')
) | Where-Object { $_ -and (Test-Path $_) } | Select-Object -First 1
if (-not $keytool) {
    Write-Host 'Java''s keytool was not found. It comes with Android Studio.'
    exit 1
}

function Read-Password($ask) {
    $secure = Read-Host $ask -AsSecureString
    [Runtime.InteropServices.Marshal]::PtrToStringAuto(
        [Runtime.InteropServices.Marshal]::SecureStringToBSTR($secure))
}

while ($true) {
    $password = Read-Password 'Choose a password for the key (8 characters or more)'
    if ($password -notmatch '^[!-~][ -~]{6,}[!-~]$') {
        Write-Host 'Use 8 or more plain letters, digits and signs, not starting or ending with a space.'
    } elseif ($password -cne (Read-Password 'The same password again')) {
        Write-Host 'The two were not the same.'
    } else {
        break
    }
}

New-Item -ItemType Directory -Force $Folder | Out-Null
$env:MEIN_TRAINER_KEY = $password
try {
    & $keytool -genkeypair -keystore $store -storetype PKCS12 -alias mein-trainer `
        -keyalg RSA -keysize 4096 -validity 10000 -dname 'CN=Mein Trainer' `
        '-storepass:env' MEIN_TRAINER_KEY '-keypass:env' MEIN_TRAINER_KEY
    if ($LASTEXITCODE -ne 0 -or -not (Test-Path $store)) {
        Write-Host 'The key could not be made.'
        exit 1
    }
} finally {
    Remove-Item Env:\MEIN_TRAINER_KEY
}

$written = $password.Replace('\', '\\')
[IO.File]::WriteAllText($settings, @"
storeFile=$($store.Replace('\', '/'))
storePassword=$written
keyAlias=mein-trainer
keyPassword=$written
"@, (New-Object Text.UTF8Encoding $false))

Write-Host ''
Write-Host "Done. Your key is $store"
Write-Host 'Now copy that file, and note the password, somewhere away from this computer.'
