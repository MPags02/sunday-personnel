param(
    [Parameter(Mandatory)][string]$Core,
    [Parameter(Mandatory)][string]$Scratch,
    [Parameter(Mandatory)][ValidateSet('field', 'end-zone', 'games', 'unchanged')][string]$Observer,
    [string]$Candidate
)
$ErrorActionPreference = 'Stop'
$vswhere = Join-Path ([Environment]::GetFolderPath('ProgramFilesX86')) 'Microsoft Visual Studio/Installer/vswhere.exe'
$vs = & $vswhere -latest -products '*' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
Import-Module (Join-Path $vs 'Common7/Tools/Microsoft.VisualStudio.DevShell.dll')
Enter-VsDevShell -VsInstallPath $vs -SkipAutomaticLocation -DevCmdArguments '-arch=x64 -host_arch=x64' | Out-Null
$env:Path += ';' + [Environment]::GetEnvironmentVariable('Path', 'User')
if (!$env:SDKROOT) { $env:SDKROOT = [Environment]::GetEnvironmentVariable('SDKROOT', 'User') }
$Core = (Resolve-Path $Core).Path
$module = Join-Path $Core '.build/out/Intermediates.noindex/PersonnelCore.build/Release-windows-x86_64/PersonnelCore-t.build/Objects-normal/x86_64/Modules'
$library = Join-Path $Core '.build/out/Products/Release-windows-x86_64/PersonnelCore.lib'
$folder = (New-Item -ItemType Directory -Force (Join-Path $Scratch $Observer)).FullName
$sources = @{ 'field' = 'main.swift'; 'end-zone' = 'end_zone.swift'; 'games' = 'full_games.swift'; 'unchanged' = 'ordinary_field_control.swift' }
$main = Join-Path $folder 'main.swift'
Copy-Item -LiteralPath (Join-Path $PSScriptRoot $sources[$Observer]) -Destination $main
$inputs = @($main)
if ($Observer -in @('field', 'end-zone')) {
    if (!$Candidate) { throw 'Supply the candidate checkout containing the run model.' }
    $names = @('InterceptionPursuit.swift')
    if ($Observer -eq 'end-zone') { $names += 'EndZoneInterception.swift' }
    foreach ($name in $names) {
        $from = Join-Path $Candidate "Sources/PersonnelCore/Football/$name"
        $to = Join-Path $folder $name
        [IO.File]::WriteAllText($to, "import PersonnelCore`n" + [IO.File]::ReadAllText((Resolve-Path $from).Path))
        $inputs += $to
    }
}
$exe = Join-Path $folder "$Observer.exe"
& swiftc -Osize -I $module @inputs $library -o $exe
if ($LASTEXITCODE) { exit $LASTEXITCODE }
Write-Output $exe
