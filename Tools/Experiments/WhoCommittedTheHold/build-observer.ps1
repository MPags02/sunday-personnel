param([string]$SourceRoot,[string]$Script,[string]$OutputPath)
$ErrorActionPreference='Stop'
$vssearch=Join-Path ([Environment]::GetFolderPath('ProgramFilesX86')) 'Microsoft Visual Studio/Installer/vswhere.exe'
$devpath=& $vssearch -latest -products '*' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
Import-Module (Join-Path $devpath 'Common7/Tools/Microsoft.VisualStudio.DevShell.dll')
Enter-VsDevShell -VsInstallPath $devpath -SkipAutomaticLocation -DevCmdArguments '-arch=x64 -host_arch=x64' | Out-Null
$env:Path += ';' + [Environment]::GetEnvironmentVariable('Path','User')
if (!$env:SDKROOT) {$env:SDKROOT=[Environment]::GetEnvironmentVariable('SDKROOT','User')}
$module="$SourceRoot/.build/out/Intermediates.noindex/PersonnelCore.build/Release-windows-x86_64/PersonnelCore-t.build/Objects-normal/x86_64/Modules"
$library="$SourceRoot/.build/out/Products/Release-windows-x86_64/PersonnelCore.lib"
& swiftc -Osize -I $module $Script $library -o $OutputPath
exit $LASTEXITCODE
