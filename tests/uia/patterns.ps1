# The UI Automation patterns of the UiaAudit form, used from outside: invoke, toggle, select, expand, range value.
# Prints one line per check: "ok <what>" or "FAIL <what>: <why>".
param([Parameter(Mandatory)][long]$Hwnd)
Add-Type -AssemblyName UIAutomationClient, UIAutomationTypes
$AE = [System.Windows.Automation.AutomationElement]
$P = [System.Windows.Automation.TreeScope]
$root = $AE::FromHandle([IntPtr]$Hwnd)

function Find([string]$Id) {
  $e = $root.FindFirst($P::Descendants, (New-Object System.Windows.Automation.PropertyCondition($AE::AutomationIdProperty, $Id)))
  if (-not $e) { throw "no element '$Id'" }
  $e
}
function Check([string]$What, [scriptblock]$Body) {
  try { $why = & $Body; if ($why) { "FAIL ${What}: $why" } else { "ok $What" } } catch { "FAIL ${What}: $($_.Exception.Message)" }
}

Check 'Button: Invoke runs OnClick' {
  $b = Find 'Button'
  $b.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke()
  Start-Sleep -Milliseconds 400
  $name = (Find 'Button').Current.Name
  if ($name -ne 'Clicked') { "the name is '$name'" }
}
Check 'CheckBox: Toggle flips the state' {
  $c = Find 'CheckBox'
  $t = $c.GetCurrentPattern([System.Windows.Automation.TogglePattern]::Pattern)
  $before = $t.Current.ToggleState; $t.Toggle(); Start-Sleep -Milliseconds 300
  $after = (Find 'CheckBox').GetCurrentPattern([System.Windows.Automation.TogglePattern]::Pattern).Current.ToggleState
  if ($before -eq $after) { "still $after" }
}
Check 'Switch: Toggle flips the state' {
  $t = (Find 'Switch').GetCurrentPattern([System.Windows.Automation.TogglePattern]::Pattern)
  $before = $t.Current.ToggleState; $t.Toggle(); Start-Sleep -Milliseconds 300
  $after = (Find 'Switch').GetCurrentPattern([System.Windows.Automation.TogglePattern]::Pattern).Current.ToggleState
  if ($before -eq $after) { "still $after" }
}
Check 'ListBox: the three items are there, Select selects one' {
  $items = (Find 'ListBox').FindAll($P::Children, (New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty, [System.Windows.Automation.ControlType]::ListItem)))
  if ($items.Count -ne 3) { return "$($items.Count) items" }
  $items[1].GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select(); Start-Sleep -Milliseconds 300
  $now = (Find 'ListBox').FindAll($P::Children, (New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty, [System.Windows.Automation.ControlType]::ListItem)))
  if (-not $now[1].GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Current.IsSelected) { 'the item is not selected' }
}
Check 'TreeView: Expand opens the node' {
  $tree = Find 'TreeView'
  $node = $tree.FindFirst($P::Children, (New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty, [System.Windows.Automation.ControlType]::TreeItem)))
  if (-not $node) { return 'no node' }
  $x = $node.GetCurrentPattern([System.Windows.Automation.ExpandCollapsePattern]::Pattern)
  $x.Expand(); Start-Sleep -Milliseconds 300
  $state = $x.Current.ExpandCollapseState
  if ("$state" -ne 'Expanded') { "the state is $state" }
}
Check 'Slider: RangeValue sets the position' {
  $r = (Find 'Slider').GetCurrentPattern([System.Windows.Automation.RangeValuePattern]::Pattern)
  $r.SetValue(40); Start-Sleep -Milliseconds 300
  $got = (Find 'Slider').GetCurrentPattern([System.Windows.Automation.RangeValuePattern]::Pattern).Current.Value
  if ([int]$got -ne 40) { "the value is $got" }
}
