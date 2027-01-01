#requires -Version 7
<#
.SYNOPSIS
  أداة «إضافة البرامج» للأسطوانة — Free Toolkit program manager.
  Adds programs (from WinGet or a file), checks them before and after adding (download + official hash),
  gives any program on the disc a "run without installing" version, and rebuilds the ISO.

.EXAMPLE
  ./tools/add-program.ps1                                   # opens the window
  ./tools/add-program.ps1 -WingetId Flameshot.Flameshot -DescriptionAr 'التقاط الشاشة والتعليق عليها' -Pages office
  ./tools/add-program.ps1 -File D:\setup.exe -Name 'My App' -DescriptionAr 'وصف' -Pages system -SilentArgs '/S'
  ./tools/add-program.ps1 -File D:\tool.exe -Portable -Name 'Tool' -DescriptionAr 'وصف' -Pages system   # runs without installing
  ./tools/add-program.ps1 -PortableFor Publisher.Program -Source msi -RunFile program.exe      # use your program's names here
  ./tools/add-program.ps1 -PortableFor Publisher.Program -Source github -Repo owner/repository -Asset 'program-1.2.3-win-x64.zip' -RunFile program.exe
  ./tools/add-program.ps1 -Check Flameshot.Flameshot         # checks only, adds nothing
#>
param(
    [string]$WingetId,
    [string]$File,
    [string]$Name,
    [string]$DescriptionAr,
    [string[]]$Pages,
    [string]$SilentArgs,
    [switch]$Portable,   # a program that runs without setup (one exe, or a zip of its folder)
    [ValidateSet('', 'oss', 'freeware')][string]$LicenseType = '',
    [string]$License,
    [string]$WhatAr, [string]$UseAr, [string]$WhatEn, [string]$UseEn,   # hover card (catalog/tips.json)
    [string]$Check,
    [string]$PortableFor, [ValidateSet('', 'msi', 'github', 'local')][string]$Source = '', [Alias('Repo')][string]$GitHubRepo, [string]$Asset,
    [string]$PortableFile, [string]$RunFile, [switch]$ConsoleTool,
    [switch]$NoVerify,   # skip the download check after adding
    [string]$IsoPath = (Join-Path ([Environment]::GetFolderPath('MyVideos')) "FreeToolkit_$(Get-Date -Format 'yyyy-MM').iso")
)
$ErrorActionPreference = 'Stop'
$Lib = Join-Path (Split-Path $PSScriptRoot -Parent) 'lib\AddProgram.Helpers.ps1'
. $Lib
if ($Pages) { $Pages = @($Pages -split ',' | ForEach-Object { $_.Trim() } | Where-Object { $_ }) }

# ---------------------------------------------------------------- shared steps (used by both modes)
# The download check: build.ps1 fetches just this program (and its portable build) and verifies the official hash.
$VerifyScript = {
    param($id, $log)
    $build = Join-Path $script:Repo 'build.ps1'
    & pwsh -NoProfile -File $build -Only $id -DownloadOnly 2>&1 | ForEach-Object { & $log "$_" }
    $state = Join-Path $script:BuildRoot 'state\last-download-full.json'
    $rows = @(Get-Content -Raw $state | ConvertFrom-Json | Where-Object { $_.id -eq $id -or $_.id -eq "$id (portable)" })
    [pscustomobject]@{ ok = ($rows.Count -gt 0 -and -not ($rows | Where-Object status -eq 'failed')); rows = $rows }
}
# "Run without installing" checked with the disc's own engine (Windows PowerShell 5.1), straight from the cache.
$PortableTestScript = {
    param($id, $launch, $log)
    $a2 = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', (Join-Path $script:Repo 'tools\test-portable.ps1'), '-Id', $id)
    if ($launch) { $a2 += '-Launch' }
    $out = (& powershell.exe @a2 2>&1 | Out-String).Trim()
    & $log $out
    $out
}
function Get-CheckIcon([string]$Level) { switch ($Level) { 'ok' { '✓' } 'warn' { '⚠' } default { '✗' } } }

# ---------------------------------------------------------------- command-line mode
$ConsoleLog = { param($t) Write-Host $t }
if ($Check) {
    $r = Test-WingetCandidate $Check
    foreach ($c in $r.checks) { Write-Host "$(Get-CheckIcon $c.level) $($c.text)" }
    return
}
if ($WingetId -or $File) {
    if (-not $DescriptionAr -or -not $Pages) { throw '-DescriptionAr and -Pages are required' }
    if ($WingetId) {
        $r = Test-WingetCandidate $WingetId
        foreach ($c in $r.checks) { Write-Host "$(Get-CheckIcon $c.level) $($c.text)" }
        if (-not $r.canAdd) { throw 'Not added (see ✗ above)' }
        $e = New-WingetEntry $WingetId $DescriptionAr $Pages $LicenseType
    } else {
        if (-not $Name) { throw '-Name is required with -File' }
        $e = New-LocalEntry $File $Name $DescriptionAr $Pages $SilentArgs $LicenseType $License $Portable.IsPresent
    }
    Add-CatalogProgram $e
    Save-Tip $e.id $WhatAr $UseAr $WhatEn $UseEn
    Write-Host "Added $($e.name) ($($e.id))" -ForegroundColor Green
    if (-not $NoVerify) {
        $v = & $VerifyScript $e.id $ConsoleLog
        if (-not $v.ok) { Remove-CatalogProgram $e.id; throw "Download check failed, so it was removed again: $(($v.rows | ForEach-Object message) -join '; ')" }
        Write-Host 'Downloaded and verified against the official hash.' -ForegroundColor Green
    }
    return
}
if ($PortableFor) {
    if (-not $Source) { throw '-Source msi|github|local is required with -PortableFor' }
    $opt = @{ id = $PortableFor; runFile = $RunFile; console = $ConsoleTool.IsPresent }
    if ($Source -eq 'github') {
        if (-not $GitHubRepo -or -not $Asset) { throw '-Repo and -Asset (a file name from the latest release) are required' }
        $opt.repo = $GitHubRepo; $opt.assetPattern = ConvertTo-AssetPattern $Asset; $opt.kind = Get-PortableKind $Asset
    }
    if ($Source -eq 'local') { if (-not $PortableFile) { throw '-PortableFile is required' }; $opt.path = $PortableFile }
    $old = (Get-CatalogProgram $PortableFor).portable
    Set-CatalogPortable $PortableFor (New-PortableSpec $Source $opt)
    $v = & $VerifyScript $PortableFor $ConsoleLog
    $t = if ($v.ok) { & $PortableTestScript $PortableFor $false $ConsoleLog } else { 'FAIL download' }
    if ($t -notlike 'OK*') { Set-CatalogPortable $PortableFor $old; throw "Portable check failed, previous setting restored: $t" }
    Write-Host "Portable version works: $t" -ForegroundColor Green
    return
}

# ---------------------------------------------------------------- window
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase
[xml]$x = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="إدارة برامج الأسطوانة — Free Toolkit" Width="1120" Height="860" FlowDirection="RightToLeft" FontFamily="Segoe UI" FontSize="14"
        WindowStartupLocation="CenterScreen" Background="#F4F6FA">
  <Window.Resources>
    <Style TargetType="Button"><Setter Property="Padding" Value="14,6"/><Setter Property="Margin" Value="0,0,8,0"/></Style>
    <Style TargetType="TextBox"><Setter Property="Padding" Value="5,4"/><Setter Property="Margin" Value="0,3"/></Style>
    <Style TargetType="GroupBox"><Setter Property="Padding" Value="8"/><Setter Property="Margin" Value="0,0,0,8"/></Style>
  </Window.Resources>
  <Grid Margin="14">
    <Grid.RowDefinitions><RowDefinition Height="*"/><RowDefinition Height="150"/><RowDefinition Height="Auto"/></Grid.RowDefinitions>
    <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>

    <TabControl x:Name="Tabs">
      <TabItem Header="➕ برنامج من WinGet">
        <Grid Margin="8">
          <Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition Height="*"/><RowDefinition Height="Auto"/><RowDefinition Height="*"/></Grid.RowDefinitions>
          <DockPanel>
            <Button x:Name="BtnSearch" DockPanel.Dock="Right" Content="بحث" Margin="8,0,0,0"/>
            <TextBox x:Name="Query" FlowDirection="LeftToRight"/>
          </DockPanel>
          <ListView x:Name="Results" Grid.Row="1" FlowDirection="LeftToRight" Margin="0,6,0,0">
            <ListView.View><GridView>
              <GridViewColumn Header="Name" DisplayMemberBinding="{Binding Name}" Width="300"/>
              <GridViewColumn Header="Id" DisplayMemberBinding="{Binding Id}" Width="300"/>
              <GridViewColumn Header="Version" DisplayMemberBinding="{Binding Version}" Width="120"/>
            </GridView></ListView.View>
          </ListView>
          <TextBlock Grid.Row="2" Text="الفحص قبل الإضافة" FontWeight="SemiBold" Margin="0,10,0,4"/>
          <ListBox x:Name="Checks" Grid.Row="3">
            <ListBox.ItemTemplate><DataTemplate>
              <StackPanel Orientation="Horizontal">
                <TextBlock Text="{Binding Icon}" Foreground="{Binding Color}" FontWeight="Bold" Width="22"/>
                <TextBlock Text="{Binding text}" TextWrapping="Wrap" MaxWidth="560"/>
              </StackPanel>
            </DataTemplate></ListBox.ItemTemplate>
          </ListBox>
        </Grid>
      </TabItem>

      <TabItem Header="📁 من ملف على جهازك">
        <Border x:Name="Drop" AllowDrop="True" Margin="8" BorderBrush="#9AA6B6" BorderThickness="2" CornerRadius="10" Background="White">
          <StackPanel VerticalAlignment="Center" HorizontalAlignment="Center">
            <TextBlock Text="اسحب ملف التثبيت أو البرنامج المحمول (exe / msi / zip) إلى هنا" FontSize="17" HorizontalAlignment="Center"/>
            <Button x:Name="BtnBrowse" Content="أو اختر ملفًا…" Margin="0,12" HorizontalAlignment="Center"/>
            <CheckBox x:Name="FPortable" Content="هذا برنامج محمول: يعمل دون تثبيت (ملف exe منفرد أو ملف zip فيه مجلد البرنامج)" Margin="0,0,0,10" HorizontalAlignment="Center"/>
            <TextBlock x:Name="FileInfo" TextWrapping="Wrap" MaxWidth="560" FlowDirection="LeftToRight" Foreground="#5B6778"/>
          </StackPanel>
        </Border>
      </TabItem>

      <TabItem Header="🎒 نسخة محمولة لبرنامج على الأسطوانة">
        <Grid Margin="8">
          <Grid.ColumnDefinitions><ColumnDefinition Width="380"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions>
          <DockPanel Margin="0,0,10,0">
            <TextBox x:Name="PFilter" DockPanel.Dock="Top" ToolTip="ابحث باسم البرنامج"/>
            <ComboBox x:Name="PStateFilter" DockPanel.Dock="Top" Margin="0,3,0,6" SelectedIndex="0">
              <ComboBoxItem Content="جميع البرامج"/><ComboBoxItem Content="يمكن إنشاء نسخة محمولة له (MSI أو بلا نسخة)"/><ComboBoxItem Content="له نسخة محمولة بالفعل"/>
            </ComboBox>
            <ListView x:Name="PList">
              <ListView.View><GridView>
                <GridViewColumn Header="البرنامج" DisplayMemberBinding="{Binding Name}" Width="190"/>
                <GridViewColumn Header="التشغيل دون تثبيت" DisplayMemberBinding="{Binding StateText}" Width="160"/>
              </GridView></ListView.View>
            </ListView>
          </DockPanel>
          <ScrollViewer Grid.Column="1" VerticalScrollBarVisibility="Auto">
            <StackPanel>
              <TextBlock x:Name="PTitle" FontSize="17" FontWeight="SemiBold" Text="اختر برنامجًا من القائمة" Margin="0,0,0,8" TextWrapping="Wrap"/>
              <GroupBox Header="مصدر النسخة المحمولة">
                <StackPanel>
                  <RadioButton x:Name="PSrcMsi" GroupName="src" Content="فك ملف التثبيت (MSI) دون تثبيت — لا يحتاج إلى تنزيل ولا يزيد حجم الأسطوانة" Margin="0,3"/>
                  <RadioButton x:Name="PSrcGh" GroupName="src" Content="نسخة محمولة رسمية من صفحة البرنامج على GitHub" Margin="0,3"/>
                  <RadioButton x:Name="PSrcFile" GroupName="src" Content="ملف محمول لديّ (zip / 7z / exe) من موقع البرنامج الرسمي" Margin="0,3"/>
                </StackPanel>
              </GroupBox>
              <GroupBox x:Name="PGhBox" Header="GitHub">
                <StackPanel>
                  <DockPanel>
                    <Button x:Name="PBtnAssets" DockPanel.Dock="Right" Content="جلب ملفات آخر إصدار" Margin="8,0,0,0"/>
                    <TextBox x:Name="PRepo" FlowDirection="LeftToRight" ToolTip="owner/repo مثل obsproject/obs-studio"/>
                  </DockPanel>
                  <ListView x:Name="PAssets" Height="150" FlowDirection="LeftToRight" Margin="0,6,0,0">
                    <ListView.View><GridView>
                      <GridViewColumn Header="File" DisplayMemberBinding="{Binding Name}" Width="330"/>
                      <GridViewColumn Header="MB" DisplayMemberBinding="{Binding SizeMB}" Width="60"/>
                      <GridViewColumn Header="Hash" DisplayMemberBinding="{Binding Verified}" Width="110"/>
                    </GridView></ListView.View>
                  </ListView>
                </StackPanel>
              </GroupBox>
              <GroupBox x:Name="PFileBox" Header="الملف">
                <DockPanel>
                  <Button x:Name="PBrowse" DockPanel.Dock="Right" Content="اختر…" Margin="8,0,0,0"/>
                  <TextBox x:Name="PFile" IsReadOnly="True" FlowDirection="LeftToRight"/>
                </DockPanel>
              </GroupBox>
              <GroupBox Header="البرنامج الرئيسي الذي يُفتح">
                <StackPanel>
                  <DockPanel>
                    <Button x:Name="PBtnExes" DockPanel.Dock="Right" Content="جلب ملفات exe" Margin="8,0,0,0"/>
                    <ComboBox x:Name="PRunFile" IsEditable="True" FlowDirection="LeftToRight"/>
                  </DockPanel>
                  <CheckBox x:Name="PConsole" Content="أداة سطر أوامر (تُفتح في نافذة أوامر جاهزة، مثل node و adb)" Margin="0,6,0,0"/>
                  <CheckBox x:Name="PDataDir" Content="احفظ إعداداته داخل مجلده (مجلد data — مثل VS Code)" Margin="0,4,0,0"/>
                  <DockPanel Margin="0,6,0,0">
                    <TextBlock Text="وسائط إضافية (اختياري):" VerticalAlignment="Center"/>
                    <TextBox x:Name="PArgs" FlowDirection="LeftToRight" ToolTip="{}{dir} = مجلد البرنامج المؤقت"/>
                  </DockPanel>
                </StackPanel>
              </GroupBox>
              <WrapPanel>
                <Button x:Name="PBtnSave" Content="حفظ وتجربة" Background="#1E4E8C" Foreground="White" FontWeight="SemiBold"/>
                <Button x:Name="PBtnLaunch" Content="افتحه الآن (تجربة)"/>
                <Button x:Name="PBtnRemove" Content="إزالة النسخة المحمولة"/>
              </WrapPanel>
            </StackPanel>
          </ScrollViewer>
        </Grid>
      </TabItem>

      <TabItem Header="🗂 البرامج التي أضفتها">
        <DockPanel Margin="8">
          <WrapPanel DockPanel.Dock="Bottom" Margin="0,8,0,0">
            <Button x:Name="ABtnRecheck" Content="إعادة تجربة التنزيل"/>
            <Button x:Name="ABtnRemove" Content="إزالته من الأسطوانة"/>
          </WrapPanel>
          <ListView x:Name="AList">
            <ListView.View><GridView>
              <GridViewColumn Header="البرنامج" DisplayMemberBinding="{Binding Name}" Width="230"/>
              <GridViewColumn Header="Id" DisplayMemberBinding="{Binding Id}" Width="280"/>
              <GridViewColumn Header="المصدر" DisplayMemberBinding="{Binding Source}" Width="90"/>
              <GridViewColumn Header="تاريخ الإضافة" DisplayMemberBinding="{Binding Added}" Width="150"/>
              <GridViewColumn Header="محمول" DisplayMemberBinding="{Binding Portable}" Width="120"/>
            </GridView></ListView.View>
          </ListView>
        </DockPanel>
      </TabItem>
    </TabControl>

    <!-- program details (WinGet + file tabs) -->
    <Border x:Name="FormPanel" Grid.Column="1" Width="380" Margin="12,24,0,0" Background="White" CornerRadius="10" BorderBrush="#DCE2EA" BorderThickness="1" Padding="12">
      <ScrollViewer VerticalScrollBarVisibility="Auto">
        <StackPanel>
          <TextBlock Text="بيانات البرنامج" FontWeight="SemiBold" FontSize="16" Margin="0,0,0,6"/>
          <TextBlock Text="الاسم"/><TextBox x:Name="FName" FlowDirection="LeftToRight"/>
          <TextBlock Text="وصف قصير بالعربية (يظهر على البطاقة)"/><TextBox x:Name="FDesc"/>
          <TextBlock Text="ما هو؟ (يظهر عند تمرير الفأرة)"/><TextBox x:Name="FWhat" TextWrapping="Wrap"/>
          <TextBlock Text="الاستخدامات"/><TextBox x:Name="FUse" TextWrapping="Wrap"/>
          <TextBlock Text="أمر التثبيت الصامت (للملفات فقط)"/><TextBox x:Name="FArgs" FlowDirection="LeftToRight"/>
          <StackPanel Orientation="Horizontal" Margin="0,6">
            <RadioButton x:Name="LOss" Content="مفتوح المصدر" Margin="0,0,16,0"/><RadioButton x:Name="LFree" Content="مجاني" IsChecked="True"/>
          </StackPanel>
          <TextBlock Text="الصفحات"/>
          <WrapPanel x:Name="FPages" Margin="0,3"/>
          <Button x:Name="BtnAdd" Content="إضافة وتجربة التنزيل" Margin="0,10,0,0" Background="#1E4E8C" Foreground="White" FontWeight="SemiBold" HorizontalAlignment="Left"/>
        </StackPanel>
      </ScrollViewer>
    </Border>

    <TextBox x:Name="LogBox" Grid.Row="1" Grid.ColumnSpan="2" Margin="0,10,0,0" IsReadOnly="True" FontFamily="Consolas" FontSize="12"
             FlowDirection="LeftToRight" VerticalScrollBarVisibility="Auto" TextWrapping="NoWrap" HorizontalScrollBarVisibility="Auto" Background="#10151D" Foreground="#DCE2EA"/>

    <DockPanel Grid.Row="2" Grid.ColumnSpan="2" Margin="0,10,0,0">
      <StackPanel DockPanel.Dock="Left" Orientation="Horizontal">
        <Button x:Name="BtnBuild" Content="إعادة بناء الأسطوانة"/>
        <CheckBox x:Name="BReplace" Content="احذف ملف ISO القديم إذا لم تكفِ المساحة للاثنين" VerticalAlignment="Center" Margin="0,0,12,0"/>
        <TextBlock x:Name="SpaceText" VerticalAlignment="Center" Foreground="#5B6778"/>
      </StackPanel>
      <TextBlock x:Name="Msg" VerticalAlignment="Center" Margin="12,0" TextWrapping="Wrap" Foreground="#1E7F48"/>
    </DockPanel>
  </Grid>
</Window>
'@
$win = [Windows.Markup.XamlReader]::Load([System.Xml.XmlNodeReader]::new($x))
$u = @{}
foreach ($node in $x.SelectNodes('//*')) { $n = $node.GetAttribute('Name', 'http://schemas.microsoft.com/winfx/2006/xaml'); if ($n) { $u[$n] = $win.FindName($n) } }

# ---------------------------------------------------------------- log + background work (the window never freezes)
$LogQueue = [Collections.Concurrent.ConcurrentQueue[string]]::new()
function Write-Log([string]$t) { $u.LogBox.AppendText("$t`r`n"); $u.LogBox.ScrollToEnd() }
function Show-Msg([string]$t, [bool]$err = $false) { $u.Msg.Text = $t; $u.Msg.Foreground = $(if ($err) { 'Firebrick' } else { '#1E7F48' }) }
$script:Job = $null
$ActionButtons = 'BtnSearch', 'BtnAdd', 'BtnBuild', 'PBtnAssets', 'PBtnExes', 'PBtnSave', 'PBtnLaunch', 'PBtnRemove', 'ABtnRecheck', 'ABtnRemove'

function Start-Work([string]$Title, [scriptblock]$Work, [object[]]$ArgList, [scriptblock]$OnDone) {
    # Runs $Work in a background runspace (helpers loaded; $a = arguments, & $log 'text' writes to the log);
    # $OnDone($result, $errorText) then runs on the window.
    if ($script:Job) { Show-Msg 'انتظر حتى تنتهي العملية الجارية' $true; return }
    foreach ($b in $ActionButtons) { $u[$b].IsEnabled = $false }
    $win.Cursor = 'AppStarting'
    Write-Log "▶ $Title"; Show-Msg "$Title…"
    $ps = [powershell]::Create()
    $code = "param(`$lib, `$queue, `$a)`n`$ErrorActionPreference = 'Stop'`n. `$lib`n`$log = { param(`$t) `$queue.Enqueue([string]`$t) }`n" +
    "`$VerifyScript = {$VerifyScript}`n`$PortableTestScript = {$PortableTestScript}`n" + $Work.ToString()
    $null = $ps.AddScript($code).AddArgument($Lib).AddArgument($LogQueue).AddArgument(@($ArgList))
    $script:Job = @{ ps = $ps; handle = $ps.BeginInvoke(); done = $OnDone; title = $Title }
}

$timer = [Windows.Threading.DispatcherTimer]::new()
$timer.Interval = [TimeSpan]::FromMilliseconds(250)
$timer.add_Tick({
        $line = $null
        $n = 0; while ($n -lt 200 -and $LogQueue.TryDequeue([ref]$line)) { Write-Log $line; $n++ }
        $j = $script:Job
        if (-not $j -or -not $j.handle.IsCompleted) { return }
        $script:Job = $null
        $result = $null; $err = $null
        try { $result = $j.ps.EndInvoke($j.handle); if ($result.Count -eq 1) { $result = $result[0] } }
        catch { $err = $_.Exception.InnerException.Message; if (-not $err) { $err = $_.Exception.Message } }
        if (-not $err -and $j.ps.HadErrors -and $j.ps.Streams.Error.Count) { $err = "$($j.ps.Streams.Error[0])" }
        $j.ps.Dispose()
        while ($LogQueue.TryDequeue([ref]$line)) { Write-Log $line }
        foreach ($b in $ActionButtons) { $u[$b].IsEnabled = $true }
        $win.Cursor = $null
        if ($err) { Write-Log "✗ $err"; Show-Msg $err $true }
        try { & $j.done $result $err } catch { Write-Log "✗ $($_.Exception.Message)"; Show-Msg $_.Exception.Message $true }
        Update-Space
    })
$timer.Start()

function Update-Space {
    try {
        $free = Get-FreeSpaceGB $IsoPath
        $old = if (Test-Path $IsoPath) { [math]::Round((Get-Item $IsoPath).Length / 1GB, 1) } else { 0 }
        $u.SpaceText.Text = "المساحة الفارغة على القرص: $free GB · ملف ISO الحالي: $old GB"
        if ($old -gt 0 -and $free -lt ($old + 3)) { $u.BReplace.IsChecked = $true }
    } catch { $u.SpaceText.Text = '' }
}

# ---------------------------------------------------------------- form (WinGet + file tabs)
$catalog = Read-Catalog
foreach ($pg in $catalog.pages) {
    $cb = [Windows.Controls.CheckBox]::new(); $cb.Content = "$($pg.icon) $($pg.title.ar)"; $cb.Tag = $pg.id; $cb.Margin = '0,2,12,2'
    [void]$u.FPages.Children.Add($cb)
}
function Get-PickedPages { @($u.FPages.Children | Where-Object IsChecked | ForEach-Object Tag) }
$script:Picked = $null; $script:LocalFile = $null
$u.Tabs.add_SelectionChanged({ param($s, $e) if ($e.OriginalSource -eq $u.Tabs) { $u.FormPanel.Visibility = if ($u.Tabs.SelectedIndex -le 1) { 'Visible' } else { 'Collapsed' } } })

function Show-Checks($checks) {
    $u.Checks.ItemsSource = @($checks | ForEach-Object {
            [pscustomobject]@{ text = $_.text; Icon = (Get-CheckIcon $_.level)
                Color = $(switch ($_.level) { 'ok' { '#1E7F48' } 'warn' { '#A86400' } default { '#C2372F' } }) }
        })
}

$u.BtnSearch.add_Click({
        if (-not $u.Query.Text.Trim()) { return }
        Start-Work "البحث في WinGet عن «$($u.Query.Text)»" { Search-Winget $a[0] } @($u.Query.Text.Trim()) {
            param($r, $err) if ($err) { return }
            $u.Results.ItemsSource = @($r); Show-Msg "عدد النتائج: $(@($r).Count) — اختر واحدة لفحصها"
        }
    })
$u.Query.add_KeyDown({ param($s, $e) if ($e.Key -eq 'Return') { $u.BtnSearch.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent)) } })
$u.Results.add_SelectionChanged({
        $r = $u.Results.SelectedItem; if (-not $r -or $script:Job) { return }
        $script:Picked = $null; $u.Checks.ItemsSource = $null
        Start-Work "فحص $($r.Id)" { Test-WingetCandidate $a[0] } @($r.Id) {
            param($res, $err) if ($err) { return }
            $script:Picked = $res
            Show-Checks $res.checks
            $u.FName.Text = $res.info.name; $u.FArgs.Text = '(من WinGet)'
            if ($res.licenseType -eq 'oss') { $u.LOss.IsChecked = $true } else { $u.LFree.IsChecked = $true }
            foreach ($c in $res.checks) { Write-Log "  $(Get-CheckIcon $c.level) $($c.text)" }
            if ($res.canAdd) { Show-Msg 'اكتمل الفحص: اكتب الوصف واختر الصفحات ثم اضغط «إضافة وتجربة التنزيل»' } else { Show-Msg 'لا يمكن إضافته: راجع العلامة ✗' $true }
        }
    })

function Set-LocalFile([string]$p) {
    $script:LocalFile = $p
    $type = Get-InstallerTypeFromFile $p; $sig = Get-FileSignatureInfo $p
    $hash = (Get-FileHash -LiteralPath $p -Algorithm SHA256).Hash.ToLowerInvariant()
    $u.FileInfo.Text = "$p`nType: $type`nSHA256: $hash`nSignature: $($sig.status) $($sig.signer)"
    if ($type -eq 'zip') { $u.FPortable.IsChecked = $true }
    if ($u.FArgs.Text -eq '(من WinGet)') { $u.FArgs.Text = '' }
    if (-not $u.FArgs.Text -and $script:DefaultSilent.ContainsKey($type)) { $u.FArgs.Text = $script:DefaultSilent[$type] }
    $vi = (Get-Item $p).VersionInfo
    $u.FName.Text = if ($vi.ProductName) { $vi.ProductName.Trim() } else { [IO.Path]::GetFileNameWithoutExtension($p) }
    if ($sig.status -ne 'Valid') { Show-Msg 'تنبيه: الملف غير موقّع رقميًا. تأكد من أنه من الموقع الرسمي.' $true } else { Show-Msg "موقّع من:$($sig.signer)" }
}
$u.Drop.add_Drop({ param($s, $e) $f = $e.Data.GetData([Windows.DataFormats]::FileDrop); if ($f) { Set-LocalFile $f[0] } })
$u.BtnBrowse.add_Click({
        $d = [Microsoft.Win32.OpenFileDialog]::new(); $d.Filter = 'Programs|*.exe;*.msi;*.zip;*.msix'
        if ($d.ShowDialog()) { Set-LocalFile $d.FileName }
    })

$AfterAdd = {
    param($r, $err)
    if ($err) { return }
    Update-Lists
    if ($r.ok) { Show-Msg "أُضيف «$($r.name)» ونُزِّل وطابق بصمته الرسمية. اضغط «إعادة بناء الأسطوانة» ليدخل ملف ISO." }
    else {
        $why = (@($r.rows | Where-Object status -eq 'failed' | ForEach-Object message) -join '; ')
        $ans = [Windows.MessageBox]::Show($win, "فشل التنزيل أو التحقق:`n$why`n`nهل أزيله من الكتالوج حتى لا تتعطل الأسطوانة؟", 'فشل الفحص', 'YesNo', 'Warning')
        if ($ans -eq 'Yes') { Remove-CatalogProgram $r.id; Update-Lists; Show-Msg "أُزيل «$($r.name)»." }
        else { Show-Msg "بقي «$($r.name)» في الكتالوج، لكنه لن يدخل الأسطوانة حتى ينجح التنزيل." $true }
    }
}

$u.BtnAdd.add_Click({
        $pages = Get-PickedPages
        if (-not $pages) { Show-Msg 'اختر صفحة واحدة على الأقل' $true; return }
        if (-not $u.FDesc.Text.Trim()) { Show-Msg 'اكتب الوصف بالعربية' $true; return }
        $lt = if ($u.LOss.IsChecked) { 'oss' } else { 'freeware' }
        if ($u.Tabs.SelectedIndex -eq 0) {
            if (-not $script:Picked) { Show-Msg 'اختر برنامجًا من نتائج البحث وانتظر الفحص' $true; return }
            if (-not $script:Picked.canAdd) { Show-Msg 'لا يمكن إضافة هذا البرنامج (راجع الفحص)' $true; return }
            Start-Work "إضافة $($script:Picked.info.id) وتجربة تنزيله" {
                $e = New-WingetEntry $a[0] $a[1] $a[2] $a[3]
                Add-CatalogProgram $e; Save-Tip $e.id $a[4] $a[5] $null $null
                & $log "أُضيف إلى الكتالوج: $($e.name). جارٍ التنزيل والمطابقة مع البصمة…"
                $v = & $VerifyScript $e.id $log
                [pscustomobject]@{ id = $e.id; name = $e.name; ok = $v.ok; rows = $v.rows }
            } @($script:Picked.info.id, $u.FDesc.Text.Trim(), $pages, $lt, $u.FWhat.Text.Trim(), $u.FUse.Text.Trim()) $AfterAdd
        } else {
            if (-not $script:LocalFile) { Show-Msg 'اختر الملف أولًا' $true; return }
            if (-not $u.FName.Text.Trim()) { Show-Msg 'اكتب اسم البرنامج' $true; return }
            $argsText = if ($u.FArgs.Text -eq '(من WinGet)') { '' } else { $u.FArgs.Text.Trim() }
            Start-Work "إضافة «$($u.FName.Text)» من ملف وتجربته" {
                $e = New-LocalEntry $a[0] $a[1] $a[2] $a[3] $a[4] $a[5] $null $a[6]
                Add-CatalogProgram $e; Save-Tip $e.id $a[7] $a[8] $null $null
                & $log "أُضيف إلى الكتالوج: $($e.name) (النوع: $($e.source.installerType)، أمر التثبيت الصامت: $($e.source.args))"
                $v = & $VerifyScript $e.id $log
                [pscustomobject]@{ id = $e.id; name = $e.name; ok = $v.ok; rows = $v.rows }
            } @($script:LocalFile, $u.FName.Text.Trim(), $u.FDesc.Text.Trim(), $pages, $argsText, $lt, [bool]$u.FPortable.IsChecked, $u.FWhat.Text.Trim(), $u.FUse.Text.Trim()) $AfterAdd
        }
    })

# ---------------------------------------------------------------- portable tab
$script:PAll = @()
function Update-Lists {
    Start-Work 'تحميل قائمة البرامج' {
        $c = Read-Catalog
        $rows = foreach ($p in $c.programs) {
            $s = Get-PortableState $p
            $e = Get-CacheEntry $p.id
            [pscustomobject]@{ Id = $p.id; Name = $p.name; State = $s.state; StateText = $s.text; Type = $s.type
                Repo = (Get-GitHubRepoFromText @($(if ($p.source.repo) { "github.com/$($p.source.repo)" }), $p.source.url, $e.homepage, $e.sourceUrl))
                Spec = $p.portable; AddedBy = $p.addedBy; Added = $p.addedAt; Source = $p.source.type }
        }
        , @($rows)
    } @() {
        param($rows, $err) if ($err) { return }
        $script:PAll = @($rows)
        Update-PList
        $u.AList.ItemsSource = @($script:PAll | Where-Object AddedBy -eq 'add-program' | ForEach-Object {
                [pscustomobject]@{ Name = $_.Name; Id = $_.Id; Source = $_.Source; Added = $(if ($_.Added) { ([datetime]$_.Added).ToString('yyyy-MM-dd HH:mm') }); Portable = $_.StateText } })
        Show-Msg "عدد البرامج في الكتالوج: $($script:PAll.Count)، منها $(@($script:PAll | Where-Object { $_.State -in 'native', 'portable' }).Count) تعمل دون تثبيت"
    }
}
function Update-PList {
    $q = $u.PFilter.Text.Trim().ToLowerInvariant()
    $list = $script:PAll | Where-Object { -not $q -or $_.Name.ToLowerInvariant().Contains($q) -or $_.Id.ToLowerInvariant().Contains($q) }
    $list = switch ($u.PStateFilter.SelectedIndex) { 1 { $list | Where-Object State -in 'msi', 'none' } 2 { $list | Where-Object State -in 'native', 'portable' } default { $list } }
    $u.PList.ItemsSource = @($list | Sort-Object Name)
}
$u.PFilter.add_TextChanged({ Update-PList })
$u.PStateFilter.add_SelectionChanged({ Update-PList })

function Update-PSourceBoxes {
    $u.PGhBox.Visibility = if ($u.PSrcGh.IsChecked) { 'Visible' } else { 'Collapsed' }
    $u.PFileBox.Visibility = if ($u.PSrcFile.IsChecked) { 'Visible' } else { 'Collapsed' }
}
foreach ($rb in 'PSrcMsi', 'PSrcGh', 'PSrcFile') { $u[$rb].add_Checked({ Update-PSourceBoxes }) }

$u.PList.add_SelectionChanged({
        $p = $u.PList.SelectedItem; if (-not $p) { return }
        $u.PTitle.Text = "$($p.Name)  ·  $($p.StateText)"
        $u.PAssets.ItemsSource = $null; $u.PRunFile.ItemsSource = $null; $u.PRunFile.Text = ''; $u.PFile.Text = ''
        $u.PConsole.IsChecked = $false; $u.PDataDir.IsChecked = $false; $u.PArgs.Text = ''
        $u.PRepo.Text = [string]$p.Repo
        $u.PSrcMsi.IsEnabled = $p.Type -in 'msi', 'wix'
        $s = $p.Spec
        if ($s) {
            switch ($s.resolver) { 'msiAdmin' { $u.PSrcMsi.IsChecked = $true } 'local' { $u.PSrcFile.IsChecked = $true; $u.PFile.Text = $s.path } default { $u.PSrcGh.IsChecked = $true; if ($s.repo) { $u.PRepo.Text = $s.repo } } }
            $u.PRunFile.Text = [string]$s.runFile; $u.PConsole.IsChecked = [bool]$s.console; $u.PArgs.Text = [string]$s.runArgs
            $u.PDataDir.IsChecked = @($s.makeDirs) -contains 'data'
        } elseif ($p.Type -in 'msi', 'wix') { $u.PSrcMsi.IsChecked = $true }
        elseif ($p.Repo) { $u.PSrcGh.IsChecked = $true }
        else { $u.PSrcFile.IsChecked = $true }
        Update-PSourceBoxes
        if ($p.State -eq 'native') { Show-Msg 'هذا البرنامج محمول أصلًا، وعليه زر «▶ تشغيل» دون أي إعداد.' }
        elseif ($p.State -eq 'none' -and -not $p.Repo -and $p.Type -notin 'msi', 'wix') { Show-Msg 'لا يوجد ملف MSI ولا صفحة GitHub معروفة: إذا وفّر المطوّر نسخة محمولة على موقعه، فنزّلها واخترها ملفًا.' }
        else { Show-Msg '' }
    })

$u.PBtnAssets.add_Click({
        $repo = $u.PRepo.Text.Trim() -replace '^https?://github\.com/', '' -replace '/$', ''
        if ($repo -notmatch '^[\w.-]+/[\w.-]+$') { Show-Msg 'اكتب اسم المستودع بهذا الشكل: owner/repo' $true; return }
        Start-Work "ملفات آخر إصدار في $repo" { , @(Get-GitHubPortableAssets $a[0]) } @($repo) {
            param($r, $err) if ($err) { return }
            $u.PAssets.ItemsSource = @($r)
            if (@($r).Count) { $u.PAssets.SelectedIndex = 0; Show-Msg "عدد الملفات: $(@($r).Count) — الأنسب في الأعلى. لا تدخل الأسطوانة إلا الملفات التي عليها «✓ بصمة رسمية»." }
            else { Show-Msg 'لا توجد ملفات zip/7z/exe لويندوز في آخر إصدار' $true }
        }
    })
$u.PBrowse.add_Click({
        $d = [Microsoft.Win32.OpenFileDialog]::new(); $d.Filter = 'Portable|*.zip;*.7z;*.exe'
        if ($d.ShowDialog()) { $u.PFile.Text = $d.FileName }
    })

function Select-MainExe([string[]]$Exes, [string]$ProgName) {
    # Best guess: an exe named like the program, not an uninstaller/updater/helper, shallowest path.
    $word = (($ProgName -replace '[^A-Za-z0-9 ]', ' ').Trim() -split '\s+')[0].ToLowerInvariant()
    $bad = 'unins|uninst|update|updater|crash|helper|setup|install|elevat|7z\.sfx|python|java|gdb|vc_redist'
    $Exes | Where-Object { [IO.Path]::GetFileName($_) -notmatch $bad } |
        Sort-Object @{ e = { if ([IO.Path]::GetFileNameWithoutExtension($_).ToLowerInvariant().StartsWith($word)) { 0 } else { 1 } } }, @{ e = { ($_ -split '[\\/]').Count } } |
        Select-Object -First 1
}

$u.PBtnExes.add_Click({
        $p = $u.PList.SelectedItem; if (-not $p) { Show-Msg 'اختر برنامجًا أولًا' $true; return }
        if ($u.PSrcMsi.IsChecked) { $job = { , @(Get-ProgramExes $a[0]) }; $arg = @($p.Id) }
        elseif ($u.PSrcFile.IsChecked) { if (-not $u.PFile.Text) { Show-Msg 'اختر الملف أولًا' $true; return }; $job = { , @(Get-ArchiveExes $a[0]) }; $arg = @($u.PFile.Text) }
        else {
            $as = $u.PAssets.SelectedItem; if (-not $as) { Show-Msg 'اختر ملفًا من ملفات GitHub أولًا' $true; return }
            $job = {
                # Downloads the release file once just to look inside it.
                $dir = Join-Path $script:BuildRoot 'cache\_probe'; New-Item -ItemType Directory -Force $dir | Out-Null
                $f = Join-Path $dir $a[1]
                if (-not (Test-Path $f)) { & $log "جارٍ تنزيل $($a[1]) لفحص محتواه…"; Invoke-WebRequest $a[0] -OutFile $f -Headers @{ 'User-Agent' = 'FreeToolkit-Builder' } }
                , @(Get-ArchiveExes $f)
            }
            $arg = @($as.Url, $as.Name)
        }
        Start-Work 'جارٍ البحث عن ملفات exe' $job $arg {
            param($r, $err) if ($err) { return }
            $names = @($r | ForEach-Object { [IO.Path]::GetFileName($_) } | Select-Object -Unique)
            $u.PRunFile.ItemsSource = $names
            $best = Select-MainExe @($r) $u.PList.SelectedItem.Name
            if ($best) { $u.PRunFile.Text = [IO.Path]::GetFileName($best) }
            if ($names.Count) { Show-Msg "عدد ملفات exe: $($names.Count) — تأكد من أن الملف المختار هو البرنامج نفسه" } else { Show-Msg 'لم يُعثر على ملفات exe: اكتب اسم الملف يدويًا' $true }
        }
    })

$u.PBtnSave.add_Click({
        $p = $u.PList.SelectedItem; if (-not $p) { Show-Msg 'اختر برنامجًا أولًا' $true; return }
        if ($p.State -eq 'native') { Show-Msg 'هذا البرنامج محمول أصلًا، ولا يحتاج إلى شيء' $true; return }
        $opt = @{ id = $p.Id; runFile = $u.PRunFile.Text.Trim(); console = [bool]$u.PConsole.IsChecked; runArgs = $u.PArgs.Text.Trim() }
        if ($u.PDataDir.IsChecked) { $opt.makeDirs = @('data') }
        if ($u.PSrcMsi.IsChecked) { $src = 'msi' }
        elseif ($u.PSrcFile.IsChecked) { if (-not $u.PFile.Text) { Show-Msg 'اختر الملف أولًا' $true; return }; $src = 'local'; $opt.path = $u.PFile.Text }
        else {
            $as = $u.PAssets.SelectedItem; if (-not $as) { Show-Msg 'اختر ملفًا من ملفات GitHub' $true; return }
            if (-not $as.Digest) { Show-Msg 'لا ينشر GitHub بصمة هذا الملف: لا يمكن إدخاله الأسطوانة دون تحقق' $true; return }
            $src = 'github'; $opt.repo = ($u.PRepo.Text.Trim() -replace '^https?://github\.com/', '' -replace '/$', ''); $opt.assetPattern = $as.Pattern; $opt.kind = $as.Kind
            $probe = Join-Path $script:BuildRoot "cache\_probe\$($as.Name)"; if (Test-Path $probe) { $opt.kind = Get-PortableKindFromFile $probe }   # e.g. a 7z SFX named only ".exe"
        }
        if (-not $opt.runFile) { Show-Msg 'اختر البرنامج الرئيسي (اضغط «جلب ملفات exe»)' $true; return }
        Start-Work "حفظ النسخة المحمولة لـ $($p.Name) وتجربتها" {
            $id = $a[0]
            $old = (Get-CatalogProgram $id).portable
            Set-CatalogPortable $id (New-PortableSpec $a[1] $a[2])
            & $log 'حُفظ. جارٍ التنزيل والمطابقة مع البصمة…'
            $v = & $VerifyScript $id $log
            $t = if ($v.ok) { & $log 'جارٍ تجربة فك النسخة المحمولة…'; & $PortableTestScript $id $false $log } else { 'FAIL download' }
            if ($t -notlike 'OK*') { Set-CatalogPortable $id $old; & $log 'أُعيد الإعداد السابق.' }
            [pscustomobject]@{ ok = ($t -like 'OK*'); text = $t }
        } @($p.Id, $src, $opt) {
            param($r, $err) if ($err) { return }
            Update-Lists
            if ($r.ok) { Show-Msg "النسخة المحمولة تعمل ($($r.text)). اضغط «افتحه الآن» لتراه بنفسك، ثم «إعادة بناء الأسطوانة»." }
            else { Show-Msg "فشلت التجربة ($($r.text))، فأُعيد الإعداد السابق. جرّب ملفًا آخر أو برنامجًا رئيسيًا آخر." $true }
        }
    })
$u.PBtnLaunch.add_Click({
        $p = $u.PList.SelectedItem; if (-not $p) { return }
        Start-Work "فتح $($p.Name) دون تثبيت" { & $PortableTestScript $a[0] $true $log } @($p.Id) {
            param($r, $err) if ($err) { return }
            if ("$r" -like 'OK*') { Show-Msg 'فُتح البرنامج. أغلقه عند الانتهاء.' } else { Show-Msg "$r" $true }
        }
    })
$u.PBtnRemove.add_Click({
        $p = $u.PList.SelectedItem; if (-not $p -or -not $p.Spec) { Show-Msg 'لا توجد نسخة محمولة مضافة لهذا البرنامج' $true; return }
        if ([Windows.MessageBox]::Show($win, "هل تريد إزالة النسخة المحمولة من $($p.Name)؟", 'تأكيد', 'YesNo', 'Question') -ne 'Yes') { return }
        Set-CatalogPortable $p.Id $null; Update-Lists; Show-Msg 'أُزيلت.'
    })

# ---------------------------------------------------------------- "added by me" tab
$u.ABtnRemove.add_Click({
        $r = $u.AList.SelectedItem; if (-not $r) { return }
        if ([Windows.MessageBox]::Show($win, "هل تريد إزالة «$($r.Name)» من الأسطوانة؟ (تبقى الملفات المنزَّلة في ذاكرة التخزين المؤقت)", 'تأكيد', 'YesNo', 'Question') -ne 'Yes') { return }
        Remove-CatalogProgram $r.Id; Update-Lists; Show-Msg "أُزيل «$($r.Name)»."
    })
$u.ABtnRecheck.add_Click({
        $r = $u.AList.SelectedItem; if (-not $r) { return }
        Start-Work "تجربة تنزيل $($r.Name)" { $v = & $VerifyScript $a[0] $log; [pscustomobject]@{ id = $a[0]; name = $a[1]; ok = $v.ok; rows = $v.rows } } @($r.Id, $r.Name) $AfterAdd
    })

# ---------------------------------------------------------------- build
$u.BtnBuild.add_Click({
        if ((Test-Path $IsoPath) -and (Get-DiskImage -ImagePath $IsoPath -ErrorAction SilentlyContinue).Attached) {
            Show-Msg 'ملف ISO القديم مُركَّب: افصله أولًا (النقر بالزر الأيمن ← Eject)' $true; return
        }
        $replace = [bool]$u.BReplace.IsChecked
        Start-Work 'بناء الأسطوانة' {
            $a2 = @('-NoProfile', '-File', (Join-Path $script:Repo 'build.ps1'), '-IsoPath', $a[0])
            if ($a[1]) { $a2 += '-ReplaceIso' }
            & pwsh @a2 2>&1 | ForEach-Object { & $log "$_" }
            if ($LASTEXITCODE) { throw "فشل البناء (exit $LASTEXITCODE) — راجع السجل" }
            $a[0]
        } @($IsoPath, $replace) {
            param($r, $err) if ($err) { return }
            Show-Msg "بُنيت الأسطوانة وتُحقِّق منها: $r"
        }
    })

$win.add_Closing({ param($s, $e) if ($script:Job -and [Windows.MessageBox]::Show($win, 'توجد عملية جارية. هل تريد الإغلاق رغم ذلك؟', 'تأكيد', 'YesNo') -ne 'Yes') { $e.Cancel = $true } })
$win.add_ContentRendered({ Update-Space; Update-Lists })
[void]$win.ShowDialog()
