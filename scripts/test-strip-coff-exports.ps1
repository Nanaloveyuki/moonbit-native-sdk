$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'strip-coff-exports.ps1')

function New-CoffObject([byte[]]$Directives, [bool]$BigObject) {
    $headerSize = if ($BigObject) { 56 } else { 20 }
    $start = $headerSize + 40
    $data = [byte[]]::new($start + $Directives.Length)
    if ($BigObject) {
        [BitConverter]::GetBytes([uint32]0xffff0000L).CopyTo($data, 0)
        [BitConverter]::GetBytes([uint16]0x8664).CopyTo($data, 6)
        [BitConverter]::GetBytes([uint32]0xd1baa1c7L).CopyTo($data, 12)
        [BitConverter]::GetBytes([uint32]1).CopyTo($data, 44)
    } else {
        [BitConverter]::GetBytes([uint16]0x8664).CopyTo($data, 0)
        [BitConverter]::GetBytes([uint16]1).CopyTo($data, 2)
    }
    [Text.Encoding]::ASCII.GetBytes('.drectve').CopyTo($data, $headerSize)
    [BitConverter]::GetBytes([uint32]$Directives.Length).CopyTo($data, $headerSize + 16)
    [BitConverter]::GetBytes([uint32]$start).CopyTo($data, $headerSize + 20)
    $Directives.CopyTo($data, $start)
    return ,$data
}

$export = '/EXPORT:first'
$quotedOption = '"-export:second,PRIVATE"'
$quotedValue = '/EXPORT:"third symbol",DATA'
$preserved = '/DEFAULTLIB:msvcrt "/LIBPATH:C:\SDK /EXPORT:directory" /INCLUDE:anchor'
$separator = [string][char]0
$directives = "$export $preserved $quotedOption$separator$quotedValue$separator"
$expected = (' ' * $export.Length) + " $preserved " + (' ' * $quotedOption.Length) +
    $separator + (' ' * $quotedValue.Length) + $separator

foreach ($bigObject in @($false, $true)) {
    $bom = if ($bigObject) { [Text.Encoding]::UTF8.GetPreamble() } else { @() }
    $object = New-CoffObject ($bom + [Text.Encoding]::UTF8.GetBytes($directives)) $bigObject
    $reference = New-CoffObject ($bom + [Text.Encoding]::UTF8.GetBytes($expected)) $bigObject
    Clear-CoffExports $object 0 $object.Length
    if ([Convert]::ToBase64String($object) -cne [Convert]::ToBase64String($reference)) {
        throw "COFF directive filtering changed the wrong bytes for big object = $bigObject"
    }
}

Write-Output 'COFF export filtering passed for ordinary and big objects'
