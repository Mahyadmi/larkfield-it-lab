# Runs the code checks and tests. Used by GitHub, and works on your own computer too.
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
Import-Module PSScriptAnalyzer
Import-Module Pester -RequiredVersion 4.10.1
# The stand-in directory copies Microsoft's command names and parameters, so it isn't checked for style.
$files = Get-ChildItem $root -Recurse -Include *.ps1, *.psm1, *.psd1 | Where-Object Name -ne 'FakeDirectory.psm1'
$problems = @($files | ForEach-Object { Invoke-ScriptAnalyzer -Path $_.FullName -Settings "$PSScriptRoot/AnalyzerSettings.psd1" })
$problems | Format-Table RuleName, ScriptName, Line, Message -Wrap | Out-Host
$result = Invoke-Pester "$PSScriptRoot/Accounts.Tests.ps1" -PassThru
Write-Host "$($problems.Count) code problems, $($result.FailedCount) failed tests"
if ($problems.Count -or $result.FailedCount -or -not $result.PassedCount) { exit 1 }
