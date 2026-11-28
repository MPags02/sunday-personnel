param([string]$OutputDirectory = (Join-Path $PSScriptRoot '..\build\windows'),
      [string]$SwiftVersion = '6.4.3')
$ErrorActionPreference = 'Stop'
$repo = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$out = [IO.Path]::GetFullPath($OutputDirectory)
$stage = Join-Path $out 'SundayPersonnel'
if (Test-Path -LiteralPath $stage) { throw "Choose an empty build destination. $stage already exists." }
$bin = (New-Item -ItemType Directory -Path "$stage\engine" -Force).FullName
$notices = (New-Item -ItemType Directory -Path "$stage\Notices" -Force).FullName
$env:Path = [Environment]::GetEnvironmentVariable('Path','Machine') + ';' + [Environment]::GetEnvironmentVariable('Path','User') + ';' + $env:Path
if (!$env:SDKROOT) { $env:SDKROOT = [Environment]::GetEnvironmentVariable('SDKROOT','User') }
if (!$env:SDKROOT) { $env:SDKROOT = [Environment]::GetEnvironmentVariable('SDKROOT','Machine') }
$compiler = (Get-Command swiftc.exe -ErrorAction Stop).Source
$version = (& $compiler --version) -join ' '
if ($version -notmatch [regex]::Escape("Swift version $SwiftVersion ") -or $version -notmatch 'x86_64-unknown-windows-msvc') {
    throw "Expected the Swift $SwiftVersion x64 Windows toolchain. Found $version"
}
$sources = @(Get-ChildItem "$repo\Sources\PersonnelCore" -Recurse -Filter *.swift) + @(Get-ChildItem "$PSScriptRoot\Engine" -Filter *.swift)
& $compiler -O -whole-module-optimization -module-name PersonnelWindows $sources.FullName -o "$bin\PersonnelEngine.exe"
if ($LASTEXITCODE) { throw 'Swift compilation failed.' }
Get-ChildItem -LiteralPath $bin -File | Where-Object Extension -in '.exp','.lib' | Remove-Item

$runtime = $env:Path.Split(';') | Where-Object { $_ -and $_ -match '[\\/]Runtimes[\\/]' -and (Test-Path (Join-Path $_ 'swiftCore.dll')) } | Select-Object -First 1
if (!$runtime) { throw 'Could not locate the official Swift runtime.' }
$vswhere = Join-Path ([Environment]::GetFolderPath('ProgramFilesX86')) 'Microsoft Visual Studio\Installer\vswhere.exe'
$vs = & $vswhere -latest -products '*' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
$dump = Get-ChildItem "$vs\VC\Tools\MSVC\*\bin\Hostx64\x64\dumpbin.exe" | Sort-Object FullName -Descending | Select-Object -First 1
if (!$dump) { throw 'Install Visual Studio C++ build tools.' }
# Follow imports into the official redistributables, leaving OS components to Windows.
$queue = [Collections.Generic.Queue[string]]::new()
$queue.Enqueue("$bin\PersonnelEngine.exe")
while ($queue.Count -gt 0) {
    $binary = $queue.Dequeue()
    foreach ($line in (& $dump.FullName /nologo /dependents $binary)) {
        if ($line -notmatch '^\s+([^\s]+\.dll)\s*$') { continue }
        $name = $matches[1]
        $dest = Join-Path $bin $name
        $source = Join-Path $runtime $name
        if ((Test-Path -LiteralPath $source) -and !(Test-Path -LiteralPath $dest)) {
            Copy-Item -LiteralPath $source -Destination $dest
            $queue.Enqueue($dest)
        }
    }
}
$fx = "$env:windir\Microsoft.NET\Framework64\v4.0.30319"
Add-Type -AssemblyName System.Drawing
$art = [Drawing.Image]::FromFile("$repo\App\Assets.xcassets\AppIcon.appiconset\AppIcon.png")
$thumb = [Drawing.Bitmap]::new($art, 64, 64)
$icon = [Drawing.Icon]::FromHandle($thumb.GetHicon())
$iconPath = Join-Path $out 'SundayPersonnel.ico'
$stream = [IO.File]::Create($iconPath)
try { $icon.Save($stream) } finally { $stream.Dispose(); $icon.Dispose(); $thumb.Dispose(); $art.Dispose() }
& "$fx\csc.exe" /nologo /target:winexe /platform:x64 /optimize+ "/win32icon:$iconPath" "/out:$stage\SundayPersonnel.exe" "/resource:$PSScriptRoot\Desktop.xaml,Desktop.xaml" "/resource:$repo\App\Assets.xcassets\PlayerArt.dataset\parts.json,PortraitParts.json" "/resource:$repo\App\Assets.xcassets\ClubCrests.imageset\clubs.png,ClubCrests.png" "/r:$fx\WPF\PresentationFramework.dll" "/r:$fx\WPF\PresentationCore.dll" "/r:$fx\WPF\WindowsBase.dll" "/r:$fx\System.Xaml.dll" "/r:$fx\System.Web.Extensions.dll" "$PSScriptRoot\Desktop.cs" "$PSScriptRoot\Appearance.cs" "$PSScriptRoot\Scouting.cs" "$PSScriptRoot\PlayerCards.cs"
if ($LASTEXITCODE) { throw 'Desktop compilation failed.' }
$licenses = @{
    'swift/LICENSE.txt' = 'Swift.txt'
    'swift-corelibs-foundation/LICENSE' = 'Foundation.txt'
    'swift-foundation/LICENSE.md' = 'FoundationEssentials.txt'
    'swift-foundation/NOTICE.txt' = 'FoundationNotices.txt'
    'swift-corelibs-libdispatch/LICENSE' = 'Dispatch.txt'
    'swift-foundation-icu/LICENSE.md' = 'FoundationICU.txt'
}
foreach ($path in $licenses.Keys) {
    $project, $name = $path.Split('/')
    Invoke-WebRequest -UseBasicParsing "https://raw.githubusercontent.com/swiftlang/$project/swift-$SwiftVersion-RELEASE/$name" -OutFile (Join-Path $notices $licenses[$path])
}
Copy-Item -LiteralPath "$PSScriptRoot\Play.txt" -Destination $stage
$zip = Join-Path $out 'SundayPersonnel-Windows-x64.zip'
Compress-Archive -Path "$stage\*" -DestinationPath $zip -CompressionLevel Optimal
Write-Output $zip
