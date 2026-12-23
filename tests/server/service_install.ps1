<# lumiserver as a service of Windows, for real: registers one for this test, looks at it and removes it again.

    Run in a PowerShell window of an administrator, after tests\server\run_supervisor.py has built everything:
    pwsh -ExecutionPolicy Bypass -File tests\server\service_install.ps1

It runs as the virtual account "NT SERVICE\LumiServerTest" with the folders labelled as an installation labels them.
The output is also in out\tests\server\winservice.log. Last line: SERVICE OK. #>

$ErrorActionPreference = 'Stop'
$Name = 'LumiServerTest'
$Root = (Resolve-Path "$PSScriptRoot\..\..").Path
$Out = "$Root\out\tests\server"
$Work = "$Out\winservice"
$Server = "$Root\bin\lumiserver.exe"
$Log = "$Out\winservice.log"
$script:Failures = 0
Set-Content $Log '' -Encoding utf8

function Write-Line([string] $Text) { Write-Host $Text; Add-Content $Log $Text -Encoding utf8 }

function Test-Fact([bool] $Ok, [string] $What, $Detail = '') {
    if ($Ok) { Write-Line "[OK]   $What" } else { $script:Failures++; Write-Line "[FAIL] $What  ($Detail)" }
}

function Invoke-Checked([string] $Program, [string[]] $Arguments) {
    $text = & $Program @Arguments 2>&1 | Out-String
    if ($LASTEXITCODE -ne 0) { throw "$Program $Arguments ended with ${LASTEXITCODE}: $text" }
}

# one question over the supervisor's pipe
function Get-Answer([string] $Command) {
    $hash = [Security.Cryptography.SHA256]::Create().ComputeHash([Text.Encoding]::UTF8.GetBytes("$Work\config\server.json".ToUpper()))
    $pipeName = 'lumiserver-' + (-join ($hash | ForEach-Object { $_.ToString('x2') })).Substring(0, 24)
    $pipe = New-Object IO.Pipes.NamedPipeClientStream('.', $pipeName, [IO.Pipes.PipeDirection]::InOut)
    try {
        $pipe.Connect(5000)
        $pipe.ReadMode = [IO.Pipes.PipeTransmissionMode]::Message
        $question = [Text.Encoding]::UTF8.GetBytes("{`"command`":`"$Command`"}")
        $pipe.Write($question, 0, $question.Length)
        $memory = New-Object IO.MemoryStream
        $buffer = New-Object byte[] 65536
        do { $memory.Write($buffer, 0, $pipe.Read($buffer, 0, $buffer.Length)) } until ($pipe.IsMessageComplete)
        return [Text.Encoding]::UTF8.GetString($memory.ToArray()) | ConvertFrom-Json
    }
    finally { $pipe.Dispose() }
}

function Wait-Worker([int] $OtherThan = 0) {
    $end = (Get-Date).AddSeconds(20)
    while ((Get-Date) -lt $end) {
        $status = Get-Answer 'status'
        if ($status.worker.ready -and $status.worker.processId -ne $OtherThan) { return $status }
        Start-Sleep -Milliseconds 200
    }
    throw "no worker came up: $($status | ConvertTo-Json -Depth 5 -Compress)"
}

$identity = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
if (-not $identity.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) { throw 'this needs an administrator' }
if (Get-Service $Name -ErrorAction SilentlyContinue) { throw "a service $Name is there already: sc.exe delete $Name removes it" }

try {
    if (Test-Path $Work) { Remove-Item $Work -Recurse -Force }
    foreach ($folder in 'config', 'services', 'data', 'log') { New-Item -ItemType Directory "$Work\$folder" | Out-Null }
    Copy-Item "$Out\service\*.fpl" "$Work\services"
    @{
        listen = @{ port = 0 }; databases = @{ main = @{ uri = '..\data\erp.db'; initSql = @(
            'create table if not exists customers (id integer primary key, name text, phone text, email text, row_version integer)') } }
        log = @{ folder = '..\log' }
        services = @{ trouble = @{ package = 'customers.fpl'; settings = @{ Greeting = 'hello'; ApiPassword = 'env:SERVER_TEST_SECRET' } } }
    } | ConvertTo-Json -Depth 8 | ForEach-Object { [IO.File]::WriteAllText("$Work\config\server.json", $_) }

    # sc.exe reads its own command line: the quotes inside binPath are written \"
    $command = "\`"$Server\`" service \`"$Work\config\server.json\`" --services \`"$Work\services\`""
    $create = Start-Process sc.exe -ArgumentList "create $Name binPath= `"$command`" obj= `"NT SERVICE\$Name`" start= demand" -Wait -PassThru -WindowStyle Hidden
    if ($create.ExitCode -ne 0) { throw "sc create ended with $($create.ExitCode)" }
    New-ItemProperty "HKLM:\SYSTEM\CurrentControlSet\Services\$Name" Environment -PropertyType MultiString -Value @(
        "PATH=$Root\bin;$Root\third_party\win64;$env:SystemRoot\System32;$env:SystemRoot", 'SERVER_TEST_SECRET=secret-of-the-service-test') | Out-Null

    # what an installation does: the services and the configuration for the supervisor alone, by their label
    Invoke-Checked icacls.exe @("$Root\bin", '/grant', "NT SERVICE\${Name}:(OI)(CI)RX", '/Q')
    Invoke-Checked icacls.exe @("$Work", '/grant', "NT SERVICE\${Name}:(OI)(CI)M", '/T', '/Q')
    foreach ($folder in 'config', 'services') { Invoke-Checked icacls.exe @("$Work\$folder", '/setintegritylevel', '(OI)(CI)H', '/T', '/Q') }

    Start-Service $Name
    $status = Wait-Worker
    Test-Fact ($status.state -eq 'running') 'starts, and an administrator can ask it' ($status | ConvertTo-Json -Compress)
    $owners = foreach ($id in $status.processId, $status.worker.processId) {
        (Get-CimInstance Win32_Process -Filter "ProcessId=$id" | Invoke-CimMethod -MethodName GetOwner).User }
    Test-Fact (($owners | Select-Object -Unique) -eq $Name) 'both processes have the virtual account' ($owners -join ', ')
    Test-Fact (-not ($status.worker.warnings -match 'may write to')) 'the worker cannot write to services and config' ($status.worker.warnings -join '; ')
    $address = "http://127.0.0.1:$($status.worker.port)"
    $answer = Invoke-WebRequest "$address/trouble/leave" -UseBasicParsing
    Test-Fact ($answer.StatusCode -eq 200) 'serves and writes to its database' $answer.StatusCode
    Test-Fact ((Get-ChildItem "$Work\log\server-*.log").Count -eq 1 -and (Get-ChildItem "$Work\log\supervisor-*.log").Count -eq 1) 'both logs are written'

    $first = $status.worker.processId
    Stop-Process -Id $first -Force
    $status = Wait-Worker $first
    Test-Fact ($status.restarts -eq 1) 'a killed worker is replaced' $status.restarts

    $slow = Start-Job { param($Address) (Invoke-WebRequest "$Address/trouble/sleep/3000" -UseBasicParsing).StatusCode } -ArgumentList "http://127.0.0.1:$($status.worker.port)"
    $end = (Get-Date).AddSeconds(20)
    while ((Get-Answer 'status').worker.activeRequests -ne 1 -and (Get-Date) -lt $end) { Start-Sleep -Milliseconds 100 }
    Stop-Service $Name
    Test-Fact ((Receive-Job $slow -Wait) -eq 200) 'stopping lets the request under way finish'
    $service = Get-CimInstance Win32_Service -Filter "Name='$Name'"
    Test-Fact ($service.State -eq 'Stopped' -and $service.ExitCode -eq 0) 'stopped with 0' "$($service.State) $($service.ExitCode)"
    Test-Fact (-not (Get-Process -Id $status.processId, $status.worker.processId -ErrorAction SilentlyContinue)) 'no process is left'
}
catch {
    $script:Failures++
    Write-Line "[FAIL] broke off: $($_.Exception.Message) at line $($_.InvocationInfo.ScriptLineNumber)"
    Get-ChildItem "$Work\log\*.log" -ErrorAction SilentlyContinue | ForEach-Object { Write-Line "--- $($_.Name)"; Get-Content $_ | ForEach-Object { Write-Line $_ } }
}
finally {
    if (Get-Service $Name -ErrorAction SilentlyContinue) {
        Stop-Service $Name -Force -ErrorAction SilentlyContinue
        & icacls.exe "$Root\bin" /remove "NT SERVICE\$Name" /Q | Out-Null
        & sc.exe delete $Name | Out-Null
    }
}
Write-Line $(if ($script:Failures) { 'SERVICE FAILED' } else { 'SERVICE OK' })
exit [int]($script:Failures -gt 0)
