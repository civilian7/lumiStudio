# UI Automation's Invoke on what opens a modal dialog: it comes back at once, and the program goes on answering while
# the dialog is open; the lists of drop-downs are in the tree. Prints "ok <what>" or "FAIL <what>: <why>"; exit 1 when one failed. Windows PowerShell:
#   bin\lumi.exe build tests\uia\modal
#   powershell -NoProfile -File tests\uia\modal\modal.ps1
$root = (Resolve-Path (Join-Path $PSScriptRoot '..\..\..')).Path
$env:PATH = "$root\bin;$env:PATH"
Add-Type -AssemblyName UIAutomationClient, UIAutomationTypes
$AE = [System.Windows.Automation.AutomationElement]
$program = Start-Process (Join-Path $root 'out\tests\uia\modal\UiaModal.exe') -PassThru
$script:failed = 0

function Find([string]$Name) {
  $named = New-Object System.Windows.Automation.PropertyCondition($AE::NameProperty, $Name)
  $ours = New-Object System.Windows.Automation.PropertyCondition($AE::ProcessIdProperty, $program.Id)
  $AE::RootElement.FindFirst([System.Windows.Automation.TreeScope]::Descendants, (New-Object System.Windows.Automation.AndCondition($named, $ours)))
}
function WaitFor([string]$Name, [int]$Ms = 5000) {
  $watch = [Diagnostics.Stopwatch]::StartNew()
  do { $e = Find $Name; if ($e) { return $e }; Start-Sleep -Milliseconds 100 } while ($watch.ElapsedMilliseconds -lt $Ms)
  throw "no '$Name'"
}
function OpenMenu {
  (WaitFor 'File').GetCurrentPattern([System.Windows.Automation.ExpandCollapsePattern]::Pattern).Expand()
}
function Check([string]$What, [scriptblock]$Body) {
  try { $why = & $Body } catch { $why = $_.Exception.Message }
  if ($why) { $script:failed++; "FAIL ${What}: $why" } else { "ok $What" }
}
function Expand([string]$Name) {
  (WaitFor $Name).GetCurrentPattern([System.Windows.Automation.ExpandCollapsePattern]::Pattern).Expand()
}
function Fruit { (WaitFor 'Fruit').GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern) }
# the invoke runs in a runspace of its own: a program that does not come back from it must not hold this script
function InvokeDialog([string]$Name) {
  $element = WaitFor $Name
  $shell = [powershell]::Create().AddScript('Add-Type -AssemblyName UIAutomationClient, UIAutomationTypes; $args[0].GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke()').AddArgument($element)
  $running = $shell.BeginInvoke()
  if (-not $running.AsyncWaitHandle.WaitOne(4000)) { return 'Invoke did not come back while the dialog was open' }
  (WaitFor 'CloseIt').GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke()
  $null = WaitFor 'dialog 1'
  if (Find 'CloseIt') { return 'the dialog is still open' }
}

try {
  $null = WaitFor 'ButtonDialog' 15000
  Check 'a button opens a dialog' { InvokeDialog 'ButtonDialog' }
  Check 'a tool bar item opens a dialog' { InvokeDialog 'ToolDialog' }
  Check 'a menu item opens a dialog' { OpenMenu; InvokeDialog 'MenuDialog' }
  Check 'a menu item runs' { OpenMenu; (WaitFor 'SayQuick').GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke(); $null = WaitFor 'said quick' }
  Check 'a drop-down shows its list, an item of it runs' {
    Expand 'Choices'
    (WaitFor 'FirstChoice').GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select()
    $null = WaitFor 'chose first'
    if (Find 'FirstChoice') { 'the list is still there' }
  }
  Check 'an item of a drop-down opens a dialog' {
    Expand 'Choices'
    (WaitFor 'ChoiceDialog').GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select()
    (WaitFor 'CloseIt').GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke()
    $null = WaitFor 'dialog 1'
  }
  Check 'a combo box shows its list, an item of it is picked' {
    Expand 'Fruit'
    (WaitFor 'Plum').GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select()
    $null = WaitFor 'fruit 2 Plum'
  }
  Check 'a combo box takes the name of an item' { (Fruit).SetValue('pear'); $null = WaitFor 'fruit 1 Pear' }
  Check 'a list-only combo box keeps its item for a name it has not' {
    (Fruit).SetValue('Banana'); Start-Sleep -Milliseconds 300
    if ((Fruit).Current.Value -ne 'Pear') { "the value is '$((Fruit).Current.Value)'" }
  }
} finally {
  if (-not $program.HasExited) { $null = $program.CloseMainWindow(); if (-not $program.WaitForExit(4000)) { Stop-Process -Id $program.Id -Force } }
}
exit [int]($script:failed -gt 0)
