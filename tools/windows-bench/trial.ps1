# Use Windows PowerShell's desktop UI Automation client on the TreeSize process.
# Choose only the vendor's Demo version, then confirm the visible radio selection.
param([int]$ProcessId)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName UIAutomationClient,UIAutomationTypes
$owner = New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::ProcessIdProperty, $ProcessId)
function Get-NamedControl($parent, $name) {
    $filter = New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::NameProperty, $name)
    $parent.FindFirst([System.Windows.Automation.TreeScope]::Descendants, $filter)
}
foreach ($win in [System.Windows.Automation.AutomationElement]::RootElement.FindAll([System.Windows.Automation.TreeScope]::Children, $owner)) {
    if ($win.Current.Name -ne 'Change License') { continue }
    $demo = Get-NamedControl $win 'Demo version'
    $ok = Get-NamedControl $win 'OK'
    if (!$demo -or !$ok) { continue }
    $radio = $demo.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern)
    $radio.Select()
    if (!$radio.Current.IsSelected -or !$ok.Current.IsEnabled) { throw 'No evaluation selected' }
    $ok.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke()
    Write-Output 'Confirmed Demo version'
    exit 0
}
exit 1
