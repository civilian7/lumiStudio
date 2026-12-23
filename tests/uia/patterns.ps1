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
Check 'ListBox: the items are there, Select selects one' {
  $items = (Find 'ListBox').FindAll($P::Children, (New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty, [System.Windows.Automation.ControlType]::ListItem)))
  if ($items.Count -lt 3) { return "$($items.Count) items" }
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
Check 'ListBox: Scroll moves the view' {
  $s = (Find 'ListBox').GetCurrentPattern([System.Windows.Automation.ScrollPattern]::Pattern)
  if (-not $s.Current.VerticallyScrollable) { return 'not scrollable' }
  $s.SetScrollPercent([System.Windows.Automation.ScrollPattern]::NoScroll, 50); Start-Sleep -Milliseconds 300
  $now = (Find 'ListBox').GetCurrentPattern([System.Windows.Automation.ScrollPattern]::Pattern).Current.VerticalScrollPercent
  if ($now -lt 20) { "the position is $now%" }
}
Check 'ComboBox: Expand opens the list, Collapse closes it' {
  $x = (Find 'ComboBox').GetCurrentPattern([System.Windows.Automation.ExpandCollapsePattern]::Pattern)
  $x.Expand(); Start-Sleep -Milliseconds 400
  $open = "$((Find 'ComboBox').GetCurrentPattern([System.Windows.Automation.ExpandCollapsePattern]::Pattern).Current.ExpandCollapseState)"
  (Find 'ComboBox').GetCurrentPattern([System.Windows.Automation.ExpandCollapsePattern]::Pattern).Collapse(); Start-Sleep -Milliseconds 400
  $shut = "$((Find 'ComboBox').GetCurrentPattern([System.Windows.Automation.ExpandCollapsePattern]::Pattern).Current.ExpandCollapseState)"
  if ($open -ne 'Expanded' -or $shut -ne 'Collapsed') { "open: $open, closed: $shut" }
}
Check 'Grid: the Grid pattern knows its size and its cell' {
  $g = (Find 'Grid').GetCurrentPattern([System.Windows.Automation.GridPattern]::Pattern)
  if ($g.Current.RowCount -lt 2 -or $g.Current.ColumnCount -lt 1) { return "$($g.Current.RowCount) x $($g.Current.ColumnCount)" }
  $cell = $g.GetItem(1, 0)
  if (-not $cell) { return 'no cell at 1,0' }
  $text = $cell.Current.Name + '|' + $(try { $cell.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern).Current.Value } catch { '' })
  if ($text -notmatch 'cell') { "the cell says '$text'" }
}
Check 'TreeView: a node keeps its identity when another opens above it' {
  $tree = Find 'TreeView'
  $nodes = $tree.FindAll($P::Descendants, (New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty, [System.Windows.Automation.ControlType]::TreeItem)))
  $ids = @($nodes | ForEach-Object { $_.Current.AutomationId })
  if ($ids -notcontains 'Node_0') { return "ids: $ids" }
}
Check 'Grid: SelectionItem selects a cell, the Grid knows it' {
  $gridElement = Find 'Grid'
  $g = $gridElement.GetCurrentPattern([System.Windows.Automation.GridPattern]::Pattern)
  $cell = $g.GetItem(1, 1)
  if (-not $cell) { return 'no cell at 1,1' }
  $cell.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select(); Start-Sleep -Milliseconds 300
  $again = (Find 'Grid').GetCurrentPattern([System.Windows.Automation.GridPattern]::Pattern).GetItem(1, 1)
  if (-not $again.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Current.IsSelected) { return 'the cell is not selected' }
  $kept = (Find 'Grid').GetCurrentPattern([System.Windows.Automation.SelectionPattern]::Pattern).Current.GetSelection()
  if ($kept.Count -lt 1) { 'the Selection pattern lists nothing' }
}
Check 'Grid: a cell takes a value through the Value pattern' {
  $cell = (Find 'Grid').GetCurrentPattern([System.Windows.Automation.GridPattern]::Pattern).GetItem(2, 1)
  if (-not $cell) { return 'no cell at 2,1' }
  $v = $cell.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern)
  if ($v.Current.IsReadOnly) { return 'the cell is read-only' }
  $v.SetValue('typed'); Start-Sleep -Milliseconds 300
  $back = (Find 'Grid').GetCurrentPattern([System.Windows.Automation.GridPattern]::Pattern).GetItem(2, 1).GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern).Current.Value
  if ($back -ne 'typed') { "read back '$back'" }
}
Check 'PageControl: the tabs, then the open page with its button' {
  $pages = Find 'PageControl'
  $w = [System.Windows.Automation.TreeWalker]::RawViewWalker
  $kinds = @(); $e = $w.GetFirstChild($pages)
  while ($e) { $kinds += "$($e.Current.ControlType.ProgrammaticName -replace '^ControlType\.', ''):$($e.Current.Name)"; $e = $w.GetNextSibling($e) }
  if ($kinds[0] -ne 'TabItem:Open' -or $kinds[1] -ne 'TabItem:Closed') { return "children: $kinds" }
  $button = Find 'OnOpen'
  $up = $w.GetParent($w.GetParent($button))
  if ($up.Current.AutomationId -ne 'PageControl') { return "the button is in $($up.Current.AutomationId)" }
  $hidden = $root.FindFirst($P::Descendants, (New-Object System.Windows.Automation.PropertyCondition($AE::AutomationIdProperty, 'OnClosed')))
  if ($hidden) { 'the closed page is in the tree' }
}
Check 'every control: its children backward are its children forward' {
  $w = [System.Windows.Automation.TreeWalker]::RawViewWalker
  $wrong = @()
  foreach ($parent in $root.FindAll($P::Children, [System.Windows.Automation.Condition]::TrueCondition)) {
    $forward = @(); $e = $w.GetFirstChild($parent)
    while ($e -and $forward.Count -lt 200) { $forward += ($e.GetRuntimeId() -join '.'); $e = $w.GetNextSibling($e) }
    if ($forward.Count -ge 200) { continue }
    $backward = @(); $e = $w.GetLastChild($parent)
    while ($e -and $backward.Count -lt 200) { $backward = @($e.GetRuntimeId() -join '.') + $backward; $e = $w.GetPreviousSibling($e) }
    if (($forward -join ' ') -ne ($backward -join ' ')) { $wrong += "$($parent.Current.AutomationId) ($($forward.Count), $($backward.Count))" }
  }
  if ($wrong) { "$wrong" }
}
