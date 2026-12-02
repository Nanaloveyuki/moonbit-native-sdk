function Clear-CoffExports([byte[]]$Data, [int]$Offset, [int]$Size) {
    if ($Size -lt 20) { return }

    $machine = [BitConverter]::ToUInt16($Data, $Offset)
    if ($machine -eq 0x8664) {
        $sectionCount = [BitConverter]::ToUInt16($Data, $Offset + 2)
        $headerSize = 20 + [BitConverter]::ToUInt16($Data, $Offset + 16)
    }
    elseif ($Size -ge 56 -and [BitConverter]::ToUInt32($Data, $Offset) -eq 0xffff0000L -and
        [BitConverter]::ToUInt16($Data, $Offset + 6) -eq 0x8664 -and
        [BitConverter]::ToUInt32($Data, $Offset + 12) -eq 0xd1baa1c7L) {
        $sectionCount = [BitConverter]::ToUInt32($Data, $Offset + 44)
        $headerSize = 56
    }
    else { return }

    if ($headerSize + 40 * $sectionCount -gt $Size) {
        throw 'Invalid COFF section table.'
    }
    for ($index = 0; $index -lt $sectionCount; $index++) {
        $header = $Offset + $headerSize + 40 * $index
        if ([Text.Encoding]::ASCII.GetString($Data, $header, 8) -cne '.drectve') { continue }

        $count = [BitConverter]::ToUInt32($Data, $header + 16)
        $start = [BitConverter]::ToUInt32($Data, $header + 20)
        if ($start + $count -gt $Size) { throw 'Invalid COFF directive section.' }

        $encoding = [Text.Encoding]::GetEncoding(28591)
        $directives = $encoding.GetString($Data, $Offset + $start, $count)
        # Keep the archive index and other linker directives intact.
        $filtered = [regex]::Replace($directives, '(?i)(?<![^\s\x00])[-/]EXPORT:(?:"[^"]*"|[^"\s\x00])+', {
            param($match)
            ' ' * $match.Length
        })
        $null = $encoding.GetBytes($filtered, 0, $filtered.Length, $Data, $Offset + $start)
    }
}

function Copy-CoffArchiveWithoutExports([string]$Source, [string]$Destination) {
    $bytes = [IO.File]::ReadAllBytes($Source)
    $ascii = [Text.Encoding]::ASCII
    if ($bytes.Length -lt 8 -or $ascii.GetString($bytes, 0, 8) -cne "!<arch>`n") {
        throw "Expected a COFF archive at $Source."
    }

    for ($member = 8; $member -lt $bytes.Length;) {
        $start = $member + 60
        if ($start -gt $bytes.Length -or $bytes[$member + 58] -ne 0x60 -or $bytes[$member + 59] -ne 0x0a) {
            throw 'Invalid COFF archive member header.'
        }

        $size = 0
        $rawSize = $ascii.GetString($bytes, $member + 48, 10).Trim()
        if (-not [int]::TryParse($rawSize, [ref]$size) -or $size -lt 0 -or $size -gt ($bytes.Length - $start)) {
            throw 'Invalid COFF archive member size.'
        }

        $name = $ascii.GetString($bytes, $member, 16).Trim()
        if ($name -notin @('/', '//', '/SYM64/')) {
            Clear-CoffExports $bytes $start $size
        }
        $member = $start + $size + ($size % 2)
    }
    [IO.File]::WriteAllBytes($Destination, $bytes)
}
