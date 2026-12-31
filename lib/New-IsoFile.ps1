<#
.SYNOPSIS
  Writes a UDF ISO image from a folder using IMAPI2 (built into Windows, nothing to install).
  Runs under Windows PowerShell 5.1 (powershell.exe), where IMAPI2's COM IStream works reliably.
#>
param(
    [Parameter(Mandatory)][string]$Source,
    [Parameter(Mandatory)][string]$Path,
    [string]$Label = 'FreeToolkit'
)
$ErrorActionPreference = 'Stop'

if (-not ('FreeToolkit.IsoWriter' -as [type])) {
    Add-Type -TypeDefinition @'
using System;
using System.IO;
using System.Runtime.InteropServices.ComTypes;
namespace FreeToolkit {
    public static class IsoWriter {
        public static void Write(object comStream, string path, long totalBytes) {
            IStream src = (IStream)comStream;
            byte[] buf = new byte[4 * 1024 * 1024];
            IntPtr readPtr = System.Runtime.InteropServices.Marshal.AllocHGlobal(4);
            long done = 0; int lastPct = -1;
            try {
                using (FileStream dst = new FileStream(path, FileMode.Create, FileAccess.Write, FileShare.None, 1 << 20)) {
                    while (true) {
                        src.Read(buf, buf.Length, readPtr);
                        int read = System.Runtime.InteropServices.Marshal.ReadInt32(readPtr);
                        if (read <= 0) break;
                        dst.Write(buf, 0, read);
                        done += read;
                        int pct = totalBytes > 0 ? (int)(done * 100 / totalBytes) : 0;
                        if (pct != lastPct && pct % 5 == 0) { Console.WriteLine("ISO " + pct + "%"); lastPct = pct; }
                    }
                }
            } finally { System.Runtime.InteropServices.Marshal.FreeHGlobal(readPtr); }
        }
    }
}
'@
}

$Source = (Resolve-Path -LiteralPath $Source).ProviderPath
$bytes = (Get-ChildItem -LiteralPath $Source -Recurse -File | Measure-Object Length -Sum).Sum
$blocks = [int][Math]::Min([int]::MaxValue, [Math]::Ceiling(($bytes * 1.05 + 64MB) / 2048))

$fsi = New-Object -ComObject IMAPI2FS.MsftFileSystemImage
$fsi.FileSystemsToCreate = 4          # UDF only: long Unicode (Arabic) names and large files
$fsi.UDFRevision = 0x250
$fsi.FreeMediaBlocks = $blocks
$fsi.VolumeName = $Label
Write-Host "Adding $([Math]::Round($bytes / 1GB, 2)) GB from $Source ..."
$fsi.Root.AddTree($Source, $false)
$result = $fsi.CreateResultImage()
$total = [int64]$result.TotalBlocks * [int64]$result.BlockSize
Write-Host "Writing $Path ($([Math]::Round($total / 1GB, 2)) GB) ..."
[FreeToolkit.IsoWriter]::Write($result.ImageStream, $Path, $total)
[System.Runtime.InteropServices.Marshal]::ReleaseComObject($fsi) | Out-Null
Write-Host "ISO done: $Path"
