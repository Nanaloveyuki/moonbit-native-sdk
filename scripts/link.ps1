[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [ValidatePattern('^[A-Za-z_][A-Za-z0-9_]*$')]
    [string]$Library,
    [Parameter(Mandatory = $true)]
    [string]$Archive,
    [Parameter(Mandatory = $true)]
    [string]$Generated,
    [Parameter(Mandatory = $true)]
    [string]$Output
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'strip-coff-exports.ps1')
$archivePath = (Get-Item -LiteralPath $Archive).FullName
$sourcePath = (Get-Item -LiteralPath (Join-Path $Generated 'sdk.c')).FullName
$definitionPath = (Get-Item -LiteralPath (Join-Path $Generated 'sdk.def')).FullName
$outputPath = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Output)
$moonHome = $env:MOON_HOME
if (-not $moonHome) {
    $moonHome = Join-Path $env:USERPROFILE '.moon'
}
$includePath = Join-Path $moonHome 'include'

$compiler = $env:MOON_CC
if (-not $compiler) {
    $compiler = Get-Command cl.exe, clang-cl.exe -CommandType Application -ErrorAction SilentlyContinue |
        Select-Object -First 1 -ExpandProperty Source
}
if (-not $compiler) {
    throw 'Open an x64 Native Tools Command Prompt to set up the MSVC compiler and Windows SDK.'
}

$temp = Join-Path ([IO.Path]::GetTempPath()) ([Guid]::NewGuid().ToString('N'))
$null = [IO.Directory]::CreateDirectory($temp)
try {
    $dll = Join-Path $temp "$Library.dll"
    $import = Join-Path $temp "$Library.lib"
    $object = Join-Path $temp 'sdk.obj'
    $privateArchive = Join-Path $temp 'implementation.lib'

    $compile = @('/nologo', '/c', '/MT', '/std:c11', '/utf-8', '/O2', "/I$includePath", "/Fo$object")
    & $compiler @compile $sourcePath
    if ($LASTEXITCODE -ne 0) {
        throw "Windows x64 SDK wrapper compilation failed with exit code $LASTEXITCODE."
    }

    $objectBytes = [IO.File]::ReadAllBytes($object)
    Clear-CoffExports $objectBytes 0 $objectBytes.Length
    [IO.File]::WriteAllBytes($object, $objectBytes)
    Copy-CoffArchiveWithoutExports $archivePath $privateArchive

    $link = @('/link', '/MACHINE:X64', "/DEF:$definitionPath", "/IMPLIB:$import", 'kernel32.lib', 'shell32.lib', 'user32.lib', 'dbghelp.lib', 'uuid.lib')
    & $compiler /nologo /LD /MT "/Fe$dll" $object $privateArchive @link
    if ($LASTEXITCODE -ne 0) {
        throw "Windows x64 SDK link failed with exit code $LASTEXITCODE."
    }

    $null = [IO.Directory]::CreateDirectory($outputPath)
    Copy-Item -LiteralPath $dll, $import -Destination $outputPath -Force
}
finally {
    Remove-Item -LiteralPath $temp -Recurse -Force
}
