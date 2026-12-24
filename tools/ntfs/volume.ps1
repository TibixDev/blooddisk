function New-BenchmarkVolume([int]$SizeMiB = 953675) {
    if (Test-Path V:\) { throw 'V is in use' }
    $image = Join-Path $work.FullName 'metadata.vhdx'
    if (Test-Path -LiteralPath $image) { throw 'Unexpected disk image' }
    # The script stops on any error. It only targets the newly created VHDX.
    @"
create vdisk file="$image" maximum=$SizeMiB type=expandable
select vdisk file="$image"
attach vdisk
"@ | Set-Content create.txt -Encoding ascii
    diskpart.exe /s create.txt
    if ($LASTEXITCODE -ne 0) { throw 'Could not create an expandable volume' }
    $disk = Get-DiskImage -ImagePath $image | Get-Disk
    if (!$disk -or @($disk).Count -ne 1 -or $disk.IsBoot -or $disk.IsSystem -or $disk.Size -ne ($SizeMiB * 1MB) -or $disk.PartitionStyle -ne 'RAW') {
        $disk | Format-Table Number,BusType,PartitionStyle,Size,IsBoot,IsSystem
        throw 'Unexpected VHDX properties'
    }
    $partition = $disk | Initialize-Disk -PartitionStyle GPT -PassThru | New-Partition -UseMaximumSize -DriveLetter V
    $partition | Format-Volume -FileSystem NTFS -NewFileSystemLabel BloodDiskBench -Confirm:$false | Format-Table DriveLetter,FileSystem,Size,SizeRemaining
    if ((Get-Volume -DriveLetter V).FileSystemLabel -ne 'BloodDiskBench') { throw 'Missing test volume' }
}
