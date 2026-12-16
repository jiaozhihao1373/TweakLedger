# Windows-only test fixture. RegLoadAppKey creates an empty, private hive in a
# temporary directory. The test never opens HKEY_CURRENT_USER for writing.
function New-TLPrivateHive([string]$Folder) {
    if (!('TweakLedgerTests.PrivateHive' -as [type])) {
        Add-Type -TypeDefinition @'
using System;
using System.ComponentModel;
using System.Runtime.InteropServices;
using Microsoft.Win32;
using Microsoft.Win32.SafeHandles;
namespace TweakLedgerTests {
    public static class PrivateHive {
        [DllImport("advapi32.dll", CharSet=CharSet.Unicode, ExactSpelling=true)]
        static extern int RegLoadAppKeyW(string file, out SafeRegistryHandle key,
                                        int access, int options, int reserved);

        public static RegistryKey Create(string file) {
            SafeRegistryHandle handle;
            const int ReadWrite = 0x20019 | 0x20006;
            const int ProcessOnly = 1;
            int error = RegLoadAppKeyW(file, out handle, ReadWrite, ProcessOnly, 0);
            if (error != 0) throw new Win32Exception(error);
            return RegistryKey.FromHandle(handle);
        }
    }
}
'@
    }
    $path = [IO.Path]::Combine($Folder, [guid]::NewGuid().ToString('N')+'.hiv')
    $root = [TweakLedgerTests.PrivateHive]::Create($path)
    if (!$root -or $root.SubKeyCount -ne 0 -or $root.ValueCount -ne 0) { throw 'Expected an empty private hive' }
    return [pscustomobject]@{
        Sample=$false; Data=$null; Root=$root; Directory=$path+'.history'
        Owner='private-hive'; Build=26100; Writable=$true; Receipts=$null
    }
}
