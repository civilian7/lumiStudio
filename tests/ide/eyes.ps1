# What is on the screen, for the tests that work as a person does: reads window handles from standard input, one a line,
# and answers each with one line of JSON - every element of that window with its type, name, value and place.
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = New-Object System.Text.UTF8Encoding($false)
Add-Type -AssemblyName UIAutomationClient, UIAutomationTypes
$AE = [System.Windows.Automation.AutomationElement]
$Value = [System.Windows.Automation.ValuePattern]
$cache = New-Object System.Windows.Automation.CacheRequest
foreach ($p in $AE::ControlTypeProperty, $AE::NameProperty, $AE::AutomationIdProperty, $AE::ClassNameProperty,
  $AE::IsEnabledProperty, $AE::BoundingRectangleProperty, $AE::HasKeyboardFocusProperty, $Value::ValueProperty) { $cache.Add($p) }
$cache.Add($Value::Pattern)
while ($null -ne ($line = [Console]::In.ReadLine())) {
  $rows = New-Object System.Collections.ArrayList
  try {
    $active = $cache.Activate()
    try {
      $all = $AE::FromHandle([IntPtr][long]$line).FindAll([System.Windows.Automation.TreeScope]::Subtree,
        [System.Windows.Automation.Condition]::TrueCondition)
    } finally { $active.Dispose() }
    foreach ($e in $all) {
      $c = $e.Cached; $r = $c.BoundingRectangle
      if ($r.IsEmpty -or $r.Width -lt 1) { continue }
      $v = $e.GetCachedPropertyValue($Value::ValueProperty)
      [void]$rows.Add(@{ type = $c.ControlType.ProgrammaticName.Substring(12); name = [string]$c.Name; id = [string]$c.AutomationId
        cls = [string]$c.ClassName; enabled = $c.IsEnabled; focused = $c.HasKeyboardFocus; value = [string]$v
        x = [int]$r.X; y = [int]$r.Y; width = [int]$r.Width; height = [int]$r.Height })
    }
  } catch { }
  [Console]::Out.WriteLine((ConvertTo-Json -Compress -Depth 3 @($rows)))
}
