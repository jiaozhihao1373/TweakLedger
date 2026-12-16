# Contributing

A good first contribution is a small, reproducible case where a setting differs between Windows builds. Please name the setting ID and the Windows build, give the expected and observed values and mention whether signing out changed the result. Do not post full registry exports, local history files, usernames or machine identifiers.

## Adding a preference

1. Find the user-facing Windows control. Verify the stored type and both directions on a disposable profile, and link a public reference.
2. Add a stable ID, the exact HKCU path and value name, a bounded choice map, and English and Chinese explanations to `Get-TLCatalog`. Never reuse an ID for another address. Older receipts depend on it.
3. Check the absent, unexpected-type and unknown-value cases. Preserve manual edits on undo. Keep machine-wide policy and service changes out of the catalog.
4. Update [the reference](docs/settings.md), the inventory count, and tests for any new formats. If the [optional fixture](docs/validation.md#public-registry-files) changes, explain the mapping changes in the pull request.
5. Run `.\tests\Run.ps1` from Windows PowerShell 5.1 and PowerShell 7. Save PowerShell source as UTF-8 with BOM so Windows PowerShell reads the Chinese strings correctly.

## Reviewing a release

Run both offline suites and check the synthetic comparison. Inspect the distribution for local profiles, receipts and private paths. Test the extracted files under a folder containing spaces and non-ASCII characters. Publish checksums only after rebuilding the final archives.
