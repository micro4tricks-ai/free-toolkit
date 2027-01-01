<#
  Free Toolkit / حقيبة البرامج الحرّة — the main window of the disc, the small edition and a saved USB stick (WPF, Windows PowerShell 5.1).
  Start.exe runs this elevated. Test switches:
    -DiscRoot <folder>   use a staged disc folder (default: the folder above app\)
    -DryRun              do everything except actually running installers
    -Screenshot <png>    draw the window to a PNG and exit (with -Page, -Lang, -Theme, -Mode, -Width, -Height, -Search, -SelectProfile)
    -Frame               with -Screenshot: copy the window from the screen, with its title bar and hover cards
#>
param(
    [string]$DiscRoot,
    [switch]$DryRun,
    [string]$Screenshot,
    [string]$Page,
    [ValidateSet('', 'ar', 'en')][string]$Lang = '',
    [ValidateSet('', 'light', 'dark')][string]$Theme = '',
    [ValidateSet('', 'cards', 'list')][string]$Mode = '',
    [int]$Width, [int]$Height, [switch]$Frame,
    [string]$Search,
    [string]$SelectProfile,
    [string]$ShowOverlay,
    [string]$SaveTo   # with -ShowOverlay save: saves the selection there, for a picture of it
)
$ErrorActionPreference = 'Stop'
# Started from Start.cmd (or by hand) without admin rights: ask Windows for them, then continue elevated.
# Installing programs needs admin; the UAC prompt names Windows PowerShell (signed by Microsoft).
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin -and -not $Screenshot -and -not $DryRun) {
    $relaunch = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-STA', '-WindowStyle', 'Minimized', '-File', "`"$PSCommandPath`"")
    if ($DiscRoot) { $relaunch += @('-DiscRoot', "`"$DiscRoot`"") }
    try { Start-Process powershell.exe -Verb RunAs -ArgumentList $relaunch } catch { }
    exit
}
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Xaml
if (-not $DiscRoot) { $DiscRoot = Split-Path $PSScriptRoot -Parent }
$DiscRoot = (Resolve-Path -LiteralPath $DiscRoot).ProviderPath
$AppDir = Join-Path $DiscRoot 'app'
. (Join-Path $AppDir 'Engine.ps1')

# The rows the window shows. They are PowerShell classes, so no C# is compiled when the window opens (antivirus programs stop
# scripts that compile code at every start). Set the values, then call Raise() and the window reads the row again.
# What a list shows must be typed, [ProgramItem[]]: PowerShell wraps what comes out of a pipeline, and the window does not hear a wrapped row.
# Raise() only on the window's own thread: background work sets values and Changed, and the timer raises.
class Row : System.ComponentModel.INotifyPropertyChanged {
    hidden [System.ComponentModel.PropertyChangedEventHandler]$Handler
    [void] add_PropertyChanged([System.ComponentModel.PropertyChangedEventHandler]$h) { $this.Handler = [Delegate]::Combine($this.Handler, $h) }
    [void] remove_PropertyChanged([System.ComponentModel.PropertyChangedEventHandler]$h) { $this.Handler = [Delegate]::Remove($this.Handler, $h) }
    [void] Raise() { if ($this.Handler) { $this.Handler.Invoke($this, [System.ComponentModel.PropertyChangedEventArgs]::new('')) } }
}
class ProgramItem : Row {
    [string]$Id; [string]$Name; [string]$Letter; [string]$AvatarColor; [object]$IconPath; [string]$IconVisibility = 'Collapsed'; [string]$LetterVisibility = 'Visible'; [string]$OutTip
    [object]$Data; [long]$Size; [bool]$IsOss; [bool]$OnDisc; [int]$Order; [string[]]$Pages; [string]$DiscVersion
    [string]$LicenseLabel; [string]$LicenseVisibility = 'Visible'; [string]$LicenseColor = '#2F6FD1'; [string]$LicenseBg = '#262F6FD1'; [string]$Desc; [string]$Meta; [string]$Tooltip
    [string]$NotOnDiscLabel; [string]$NotOnDiscVisibility = 'Collapsed'      # downloaded at install, or only its site opens
    [bool]$CanRun; [string]$RunVisibility = 'Collapsed'; [string]$RunLabel; [string]$RunTip   # "run without installing"
    [string]$TipWhat; [string]$TipUse; [string]$TipWhatLabel; [string]$TipUseLabel; [string]$TipFlow = 'RightToLeft'; [string]$TipUseVisibility = 'Collapsed'
    [bool]$IsSelected; [bool]$Installed; [string]$InstalledVersion; [string]$InstalledLabel; [string]$InstalledVisibility = 'Collapsed'
    [bool]$IsFavorite; [string]$FavGlyph = [char]0xE734; [string]$FavColor = '#8A96A8'; [string]$FavTip; [string]$InfoTip
    [string]$NameNorm; [string]$SearchNorm
}
# A tile of the home page: a ready-made set ("kit"), a paid program or a tool.
class HomeTile : Row {
    [string]$Key; [string]$Title; [string]$Sub; [string]$Side; [string]$Glyph; [string]$Flow = 'LeftToRight'; [object]$Data; [ProgramItem[]]$Icons = @(); [bool]$InBag
    [string]$IconsVisibility = 'Visible'; [string]$SubVisibility = 'Collapsed'
}
class QueueItem : Row {
    [string]$Name; [object]$Program; [string]$Status; [string]$Detail; [string]$StatusColor = '#5B6778'
    [bool]$IsRunning; [string]$RunningVisibility = 'Collapsed'; [bool]$Changed
}
function New-QueueRow([string]$Name, [string]$Status, [string]$Detail, [string]$Color = '#5B6778', $Program) {
    $q = [QueueItem]::new(); $q.Name = $Name; $q.Status = $Status; $q.Detail = $Detail; $q.StatusColor = $Color; $q.Program = $Program
    return $q
}

# ------------------------------------------------------------------ search that forgives a typo or two
function Get-EditDistance([string]$a, [string]$b) {
    $n = $b.Length
    $prev = [int[]](0..$n); $cur = New-Object int[] ($n + 1)
    for ($i = 1; $i -le $a.Length; $i++) {
        $cur[0] = $i; $ch = $a[$i - 1]
        for ($j = 1; $j -le $n; $j++) {
            $v = $prev[$j - 1]; if ($ch -cne $b[$j - 1]) { $v++ }
            if ($cur[$j - 1] -lt $v) { $v = $cur[$j - 1] + 1 }
            if ($prev[$j] -lt $v) { $v = $prev[$j] + 1 }
            $cur[$j] = $v
        }
        $t = $prev; $prev = $cur; $cur = $t
    }
    return $prev[$n]
}
$script:WordBreaks = [char[]]@(' ', '-', '.', '(', ')', '/', '،', ',')
function Test-NearWord([string]$q, [string]$text) {
    # True when every query word of 4+ letters is within 1-2 edits of a word (or of the start of a word) in the text.
    $words = $null; $any = $false
    foreach ($w in $q.Split([char[]]@(' '), [StringSplitOptions]::RemoveEmptyEntries)) {
        $n = $w.Length
        if ($n -lt 4) { if ($text.Contains($w)) { continue }; return $false }
        $max = if ($n -ge 7) { 2 } else { 1 }
        # With 1 (2) edits, one of any 2 (3) pieces of the word is still whole: only texts and words that hold such a piece are measured.
        $cut = [Math]::Floor($n / ($max + 1)); $p1 = $w.Substring(0, $cut)
        if ($max -eq 2) { $p2 = $w.Substring($cut, $cut); $p3 = $w.Substring(2 * $cut) } else { $p2 = $w.Substring($cut); $p3 = $p2 }
        if (-not ($text.Contains($p1) -or $text.Contains($p2) -or $text.Contains($p3))) { return $false }
        if ($null -eq $words) { $words = $text.Split($script:WordBreaks, [StringSplitOptions]::RemoveEmptyEntries) }
        $hit = $false
        foreach ($x in $words) {
            if (-not ($x.Contains($p1) -or $x.Contains($p2) -or $x.Contains($p3))) { continue }
            $d = $x.Length - $n
            if ($d -le $max -and $d -ge -$max -and (Get-EditDistance $w $x) -le $max) { $hit = $true; break }
            if ($d -gt 0 -and (Get-EditDistance $w $x.Substring(0, $n)) -le $max) { $hit = $true; break }
        }
        if (-not $hit) { return $false }
        $any = $true
    }
    return $any
}

# ------------------------------------------------------------------ strings
$Strings = @{
    ar = @{
        title = 'حقيبة البرامج الحرّة'
        search = 'ابحث عن برنامج… أو اكتب اسم برنامج مدفوع مثل فوتوشوب'; lang = 'English'
        home = 'الرئيسية'; homeTitle = 'ماذا يحتاج هذا الجهاز؟'; homeDesc = 'اضغط على مجموعة فتدخل برامجها كلها إلى حقيبتك، ثم أخرج منها ما لا تريد.'
        navPages = 'الأقسام'; navMore = 'المزيد'; navAlt = 'بدائل البرامج المدفوعة'; navExt = 'إضافات المتصفح'; clear = 'إفراغ الحقيبة'; ossOnly = 'مفتوح المصدر فقط'; hideInst = 'إخفاء المُثبَّت لديك'; selectPage = 'إضافة كل ما في الصفحة'; unselectPage = 'إخراج كل ما في الصفحة'
        modeCards = 'بطاقات'; modeList = 'قائمة'; themeTip = 'الوضع الفاتح أو الداكن'; searchClear = 'مسح البحث'
        bagEmpty = 'حقيبتك فارغة'; bagHint = 'اضغط على أي برنامج ليدخل إليها'; bagShow = 'عرض ما في الحقيبة'; bagOut = 'إخراج {0} من الحقيبة'; spaceShort = 'نحو {0} بعد التثبيت'; spaceLowShort = 'المساحة على {0} لا تكفي'
        kitWizard = 'ساعدني في الاختيار'; kitWizardSub = 'ثلاثة أسئلة قصيرة عن الجهاز، ثم تمتلئ الحقيبة بما يناسبه.'; kitCount = 'البرامج: {0}'; kitIn = 'في الحقيبة ✓'
        homePaid = 'اعتدت على برنامج مدفوع؟ هذا بديله المجاني'; paidAll = 'كل البدائل ({0})'; homeTools = 'أدوات للجهاز'
        updateSub = 'تحديث كل ما على الجهاز'; verifySub = 'فحص كل ملف ومطابقته بالأصل'; driversSub = 'لجهاز جديد بلا إنترنت أو صوت'; portableSub = 'شغّل البرنامج مباشرة'; extSub = 'حظر الإعلانات وغيرها'; favSub = 'البرامج التي ميّزتها بنجمة'
        install = 'تثبيت'; update = 'تحديث جميع البرامج'; verify = 'التحقق من سلامة الأسطوانة'; docs = 'اقرأني'
        oss = 'مفتوح المصدر'; free = 'مجاني'; installed = 'مُثبَّت لديك'; notOnDisc = 'يُنزَّل عند التثبيت'
        opensSite = 'يُفتح موقعه الرسمي'; netNeeded = 'برامج الحقيبة تُنزَّل من الإنترنت، والجهاز غير متصل به الآن. اتصل بالإنترنت ثم اضغط «تثبيت» مرة أخرى.'
        wingetAsk = 'تحتاج الحقيبة إلى أداة WinGet من Microsoft لتنزيل البرامج، وهي غير موجودة على هذا الجهاز.

ستجدها في متجر Microsoft باسم «App Installer». ثبّتها ثم افتح الحقيبة من جديد.

هل تريد فتح صفحتها في المتجر الآن؟'
        selected = 'في الحقيبة: {0}'
        status = 'البرامج على الأسطوانة: {0} · المُثبَّت لديك: {1} · إصدار {2}'; notAdmin = ' · ⚠ لا يعمل بصلاحيات المسؤول'; writable = ' · ⚠ تعمل من مجلد قابل للتعديل'
        writableAsk = 'تعمل الحقيبة الآن من مجلد عادي يستطيع أي برنامج على الجهاز تعديل ملفاته، وهي تعمل بصلاحيات المسؤول.

الأفضل: افتح ملف ISO بالنقر المزدوج، أو شغّلها من ذاكرة USB عليها Ventoy، ثم شغّل Start.exe من هناك.'
        alternatives = 'بدائل البرامج المدفوعة'; altDesc = 'اكتب اسم البرنامج المدفوع الذي اعتدت عليه، وستجد بديله المجاني هنا.'
        extensions = 'إضافات المتصفح المقترحة'; extDesc = 'روابط إلى المتاجر الرسمية فقط. تُثبَّت الإضافة من داخل المتصفح.'
        selectedPage = 'ما في حقيبتك'; selectedDesc = 'هذه هي البرامج التي ستُثبَّت عند الضغط على «تثبيت». اضغط على أي برنامج لإخراجه.'
        results = 'نتائج البحث'; resultsDesc = 'عدد النتائج: {0}'; empty = 'لا توجد برامج هنا.'; emptySearch = 'لا يوجد برنامج بهذا الاسم. جرّب كلمة أخرى، أو اكتب اسم البرنامج المدفوع الذي تبحث عن بديله.'; emptyFilter = 'لا شيء هنا يطابق الترشيح. أوقف «مفتوح المصدر فقط» أو «إخفاء المُثبَّت لديك» لترى بقية البرامج.'; emptyBag = 'حقيبتك فارغة. اختر من الأقسام، أو ابدأ بمجموعة جاهزة من الصفحة الرئيسية.'
        qTitle = 'تثبيت البرامج'; qSub = 'اكتمل {0} من {1}…'; qDone = 'اكتمل التثبيت. نجح: {0} · فشل: {1} · يحتاج إلى الإنترنت أو فُتح موقعه: {2}'
        qReboot = ' · بعض البرامج تحتاج إلى إعادة تشغيل الجهاز'; close = 'إغلاق'; openLog = 'فتح السجل'
        tipWhat = 'ما هو؟'; tipUse = 'الاستخدامات'
        drivers = 'تعريفات الشبكة والصوت'; driversTip = 'لجهاز مُثبَّت حديثًا بلا إنترنت أو صوت: يبحث عن بطاقات الشبكة والواي فاي والصوت ويثبّت تعريفاتها من الأسطوانة دون إنترنت'
        driversAsk = 'سيُفتح برنامج Snappy Driver Installer من الأسطوانة، وهو يعمل دون إنترنت.

في البرنامج: حدّد تعريفات الشبكة (LAN / WLAN) والصوت (Sound) التي تظهر ناقصة، ثم اضغط Install.
إذا طلب الجهاز إعادة التشغيل فأعد تشغيله، وبعدها ستعمل الشبكة والصوت.

هل تريد المتابعة؟'
        requiredBy = 'مطلوب من أجل {0}'; interactive = 'سيطلب منك اختيارًا أثناء التثبيت (يُثبَّت في النهاية)'; sep = '، '
        waiting = 'في الانتظار'; running = 'جارٍ التثبيت…'; ok = 'تم التثبيت ✓'; failed = 'فشل ✗'; already = 'مُثبَّت مسبقًا'; reboot = 'تم التثبيت (يلزم إعادة التشغيل)'
        online = 'نُزِّل وثُبِّت'; opened = 'فُتح موقعه'; needsNet = 'يحتاج إلى الإنترنت'; dry = 'تجربة'
        confirmInstall = 'عدد البرامج التي ستُثبَّت بصمت: {0}. قد تُغلق البرامج المفتوحة أثناء التحديث. هل تريد المتابعة؟'
        uTitle = 'تحديث البرامج'; uOnline = 'فُتحت نافذة تحدّث جميع البرامج من مواقعها الرسمية (‎winget upgrade --all‎). اتركها حتى تنتهي.'
        uOffline = 'الجهاز غير متصل بالإنترنت. هذه البرامج نسختها على الأسطوانة أحدث من المُثبَّتة لديك:'
        uOnlineDisc = 'وهذه البرامج نسختها على الأسطوانة أحدث من المُثبَّتة لديك، ويمكنك تحديثها دون إنترنت:'
        uNone = 'جميع برامج الأسطوانة محدَّثة لديك.'; uNoWinget = 'أداة WinGet غير موجودة على هذا الجهاز. ثبّت «App Installer» من متجر مايكروسوفت.'
        uFromDisc = 'التحديث من الأسطوانة'; vTitle = 'التحقق من سلامة الأسطوانة'; vSub = 'جارٍ التحقق من {0} من {1}…'
        vOk = 'الأسطوانة سليمة: جميع الملفات ({0}) مطابقة للأصل تمامًا.'; vBad = 'عدد الملفات المعدَّلة أو المفقودة: {0}. لا تستخدم هذه الأسطوانة!'
        firefox = 'فايرفوكس'; chrome = 'كروم'; paid = 'بدلًا من'
        run = 'تشغيل'; runTip = 'شغّله من الأسطوانة دون تثبيته على الجهاز'
        portablePage = 'التشغيل دون تثبيت'; portableDesc = 'اضغط «تشغيل» وسيفتح البرنامج مباشرة دون تثبيت، ودون أن يترك شيئًا في Program Files أو قائمة ابدأ. تُحذف ملفاته المؤقتة عند إغلاق الحقيبة. البرامج الكبيرة مثل LibreOffice تستغرق دقيقة أو دقيقتين في المرة الأولى.'
        runTitle = 'تجهيز {0}'; runSub = 'جارٍ التحقق من سلامة الملف وفكّه في مجلد مؤقت… البرامج الكبيرة تستغرق دقيقة أو دقيقتين في المرة الأولى، ثم تفتح مباشرة في المرات التالية.'; runFailed = 'تعذّر تشغيله: {0}'
        details = 'التفاصيل'; infoTip = 'عرض تفاصيل البرنامج'; favPage = 'المفضلة'; favDesc = 'البرامج التي ميّزتها بنجمة. تُحفظ على هذا الجهاز.'
        favAdd = 'إضافة إلى المفضلة'; favRemove = 'إزالة من المفضلة'; favEmpty = 'لم تُضف أي برنامج إلى المفضلة بعد. اضغط على النجمة في أي بطاقة.'
        detVersion = 'الإصدار'; detSize = 'حجم الملف'; detLicense = 'الرخصة'; detPages = 'الصفحات'; detStatus = 'الحالة'; detSource = 'المصدر'
        detInstalled = 'مُثبَّت لديك (الإصدار {0})'; detNotInstalled = 'غير مُثبَّت'; detOnDisc = 'على الأسطوانة'; detSite = 'الموقع الرسمي'
        detSelect = 'إضافة إلى الحقيبة'; detUnselect = 'إخراج من الحقيبة'; detRunLabel = 'التشغيل'; detClose = 'إغلاق'; detPortable = 'يعمل دون تثبيت'
        space = 'يحتاج نحو {0} من المساحة · المتاح على {1} ‏{2}'; spaceLow = '⚠ المساحة لا تكفي: يحتاج نحو {0} والمتاح على {1} ‏{2} فقط'
        spaceAsk = 'قد لا تكفي المساحة المتاحة على القرص {0} لبرامج الحقيبة (تحتاج نحو {1}، والمتاح {2}).

هل تريد المتابعة على أي حال؟'
        eta = 'مضى {0} · المتبقي نحو {1}'; etaDone = 'استغرق التثبيت {0}'; toastTitle = 'اكتمل التثبيت'
        wStep = 'الخطوة {0} من 3'; wBack = 'السابق'; wNext = 'التالي'; wFinish = 'املأ الحقيبة'; wSkip = 'إلغاء'
        w1Title = 'لمن هذا الجهاز؟'; w1Sub = 'اختر الوصف الأقرب، وسنقترح البرامج المناسبة له.'
        w2Title = 'ماذا ستفعل على الجهاز؟'; w2Sub = 'اختر كل ما ينطبق. يمكنك تعديل الاختيار بعد ذلك.'
        w3Title = 'التفضيلات'; w3Sub = 'راجع الخيارات الأخيرة ثم اضغط «املأ الحقيبة».'
        wEss = 'الأساسيات لأي جهاز (مكتبات التشغيل وبرامج الضغط والبحث)'; wOss = 'البرامج مفتوحة المصدر فقط'; wSkipInst = 'تجاوز البرامج المُثبَّتة مسبقًا'
        wReplace = 'إفراغ الحقيبة أولًا'; wSummary = 'عدد البرامج التي ستدخل الحقيبة: {0} ({1}). ستراجعها قبل التثبيت.'
        save = 'حفظ على فلاشة'; saveTip = 'يحفظ ما في الحقيبة، ومعه هذه النافذة، على ذاكرة USB لتثبيتها على جهاز آخر دون إنترنت'
        savePick = 'اختر ذاكرة USB أو أي مجلد. ستُحفظ البرامج داخل مجلد اسمه FreeToolkit.'
        saveTaken = 'يوجد في هذا المكان مجلد اسمه FreeToolkit لم تحفظه الحقيبة، فلن تكتب فيه. اختر مكانًا آخر، أو غيّر اسم ذلك المجلد.'
        saveInside = 'هذا المكان داخل مجلد الحقيبة نفسها. اختر مكانًا آخر.'; saveReadonly = 'لا يمكن الكتابة في هذا المكان. اختر مكانًا آخر.'
        saveOffline = 'بعض برامج الحقيبة تُنزَّل من الإنترنت، والجهاز غير متصل به الآن. اتصل بالإنترنت ثم حاول مرة أخرى.'
        saveAsk = 'عدد البرامج التي ستُحفظ: {0}، ومعها ما تحتاج إليه.
المكان: {1}
المساحة المتاحة: {2}

ما حُفظ هنا من قبل يبقى، ويُنزَّل الإصدار الأحدث من برامج الحقيبة فقط.
النسخ المحفوظة لأجهزتك أنت، لأن رخص بعض البرامج لا تسمح بتوزيعها.

هل تريد المتابعة؟'
        sTitle = 'حفظ البرامج على فلاشة'; sSub = 'اكتمل {0} من {1}…'; sCheck = 'جارٍ التحقق من الملفات: {0} من {1}…'; sStop = 'إيقاف بعد البرنامج الحالي'; sStopping = 'سيتوقف الحفظ بعد البرنامج الحالي…'
        sDone = 'اكتمل الحفظ. حُفظ: {0} · محفوظ من قبل: {1} · فشل: {2} · من موقعه فقط: {3}'; sStopped = 'توقف الحفظ كما طلبت. حُفظ: {0} · محفوظ من قبل: {1} · فشل: {2} · من موقعه فقط: {3}'
        sDamaged = 'عدد الملفات التالفة على الفلاشة: {0}. قد تكون الفلاشة معطوبة. احذف هذه الملفات ثم احفظ برامجها مرة أخرى، أو استخدم فلاشة أخرى.'
        sHow = 'على الجهاز الآخر شغّل Start.cmd من هذا المجلد.'; sOpen = 'فتح المجلد'; sError = 'توقف الحفظ: {0}'
        saving = 'جارٍ الحفظ…'; saved = 'حُفظ ✓'; kept = 'محفوظ من قبل'; partial = 'حُفظ، وينقصه ما يحتاج إليه'; site = 'ليس في WinGet: نزّله من موقعه'; with = 'ومعه: {0}'
        rHome = 'المنزل والعائلة'; rStudent = 'طالب'; rOffice = 'موظف وأعمال مكتبية'; rDev = 'مبرمج'; rDesign = 'مصمم وصانع محتوى'; rEng = 'مهندس'; rTech = 'فني صيانة'
        uOfficeW = 'المستندات والمكتب'; uWeb = 'الإنترنت والتواصل'; uWatch = 'مشاهدة الفيديو والاستماع'; uCreate = 'المونتاج وصناعة المحتوى'
        uDesign = 'التصميم والرسم'; uCode = 'البرمجة'; uGames = 'الألعاب'; uLearn = 'التعليم والأطفال'; uSafe = 'الحماية والخصوصية'
        uBackup = 'النسخ الاحتياطي'; uAi = 'الذكاء الاصطناعي'; uPhone = 'ربط الهاتف'; uEng = 'الهندسة والإلكترونيات'; uFix = 'صيانة الأجهزة'
    }
    en = @{
        title = 'Free Toolkit'
        search = 'Search programs… or type a paid app like Photoshop'; lang = 'عربي'
        home = 'Home'; homeTitle = 'What does this PC need?'; homeDesc = 'Press a set and all its programs go into your bag. Then take out what you do not want.'
        navPages = 'Sections'; navMore = 'More'; navAlt = 'Replace paid apps'; navExt = 'Browser add-ons'; clear = 'Empty the bag'; ossOnly = 'Open source only'; hideInst = 'Hide what is installed'; selectPage = 'Add everything on this page'; unselectPage = 'Take out everything on this page'
        modeCards = 'Cards'; modeList = 'List'; themeTip = 'Light or dark'; searchClear = 'Clear the search'
        bagEmpty = 'Your bag is empty'; bagHint = 'Press any program to put it in'; bagShow = 'Show what is in the bag'; bagOut = 'Take {0} out of the bag'; spaceShort = 'About {0} once installed'; spaceLowShort = 'Not enough space on {0}'
        kitWizard = 'Help me choose'; kitWizardSub = 'Three short questions about the PC, then the bag fills with what suits it.'; kitCount = 'Programs: {0}'; kitIn = 'In the bag ✓'
        homePaid = 'Used to a paid program? This replaces it for free'; paidAll = 'All replacements ({0})'; homeTools = 'Tools for this PC'
        updateSub = 'Everything on this PC'; verifySub = 'Compare every file with the original'; driversSub = 'For a new PC without internet or sound'; portableSub = 'Open a program right away'; extSub = 'Ad blocking and more'; favSub = 'Programs you starred'
        install = 'Install'; update = 'Update all programs'; verify = 'Verify disc integrity'; docs = 'Read me'
        oss = 'Open source'; free = 'Free'; installed = 'Installed'; notOnDisc = 'Downloads at install'
        opensSite = 'Opens its site'; netNeeded = 'The programs in the bag are downloaded from the internet, and this PC is offline. Connect it, then press "Install" again.'
        wingetAsk = 'The toolkit needs WinGet, a Microsoft tool, to download programs, and this PC does not have it.

It is in the Microsoft Store under the name "App Installer". Install it, then open the toolkit again.

Open its Store page now?'
        selected = 'In the bag: {0}'
        status = '{0} programs on disc · {1} installed here · release {2}'; notAdmin = ' · ⚠ not running as administrator'; writable = ' · ⚠ running from a folder others can change'
        writableAsk = 'The toolkit is running from a normal folder that any program on this PC could change, and it runs as administrator.

Safer: open the ISO file (double-click) or boot it from the Ventoy USB stick, and run Start.exe from there.'
        alternatives = 'Alternatives to paid apps'; altDesc = 'Type the paid program you are used to and find its free replacement here.'
        extensions = 'Suggested browser add-ons'; extDesc = 'Links to the official stores only. Extensions install inside your browser.'
        selectedPage = 'In your bag'; selectedDesc = 'These are installed when you press "Install". Press a program to take it out.'
        results = 'Search results'; resultsDesc = 'Results: {0}'; empty = 'Nothing here.'; emptySearch = 'No program has that name. Try another word, or type the paid program you want to replace.'; emptyFilter = 'Nothing here matches the filters. Turn off "Open source only" or "Hide what is installed" to see the other programs.'; emptyBag = 'Your bag is empty. Pick from the sections, or start with a ready-made set on the home page.'
        qTitle = 'Installing programs'; qSub = 'Finished {0} of {1}…'; qDone = 'Done: {0} installed · {1} failed · {2} needed internet or opened their site'
        qReboot = ' · some programs need a restart'; close = 'Close'; openLog = 'Open log'
        tipWhat = 'What it is'; tipUse = 'Good for'
        drivers = 'Network & sound drivers'; driversTip = 'For a fresh PC with no internet or no sound: finds network, Wi-Fi and sound cards and installs their drivers from the disc, offline'
        driversAsk = 'This opens Snappy Driver Installer from the disc; it works without internet.

In it, tick the missing network (LAN / WLAN) and sound drivers it shows and click Install.
Restart if asked, and the network and sound will work.

Continue?'
        requiredBy = 'Needed by {0}'; interactive = 'Asks you to choose something during setup (installed last)'; sep = ', '
        waiting = 'Waiting'; running = 'Installing…'; ok = 'Installed ✓'; failed = 'Failed ✗'; already = 'Already installed'; reboot = 'Installed (restart)'
        online = 'Downloaded & installed'; opened = 'Site opened'; needsNet = 'Needs internet'; dry = 'dry run'
        confirmInstall = 'Programs to install silently: {0}. Open programs may be closed while updating. Continue?'
        uTitle = 'Update programs'; uOnline = 'A window is now updating every program from its official source (winget upgrade --all). Leave it until it finishes.'
        uOffline = 'This PC is offline. These programs have a newer version on the disc than what you have:'
        uOnlineDisc = 'These programs have a newer version on the disc, you can update them without internet:'
        uNone = 'Every program from the disc is up to date here.'; uNoWinget = 'WinGet is not available on this PC. Install "App Installer" from the Microsoft Store.'
        uFromDisc = 'Update from disc'; vTitle = 'Disc integrity check'; vSub = 'Checking {0} of {1}…'
        vOk = 'The disc is intact: all {0} files are exactly as built.'; vBad = 'Changed or missing files: {0}. Do not use this disc!'
        firefox = 'Firefox'; chrome = 'Chrome'; paid = 'Instead of'
        run = 'Run'; runTip = 'Run it from the disc without installing it on this PC'
        portablePage = 'Run without installing'; portableDesc = 'Press "Run" and the program opens right away, without installing and without leaving anything in Program Files or the Start menu. Its temporary files are removed when you close the toolkit. Big programs like LibreOffice take a minute or two the first time.'
        runTitle = 'Preparing {0}'; runSub = 'Checking the file and unpacking it to a temporary folder… Big programs take a minute or two the first time; after that they open right away.'; runFailed = 'Could not run it: {0}'
        details = 'Details'; infoTip = 'Show program details'; favPage = 'Favorites'; favDesc = 'Programs you starred. Saved on this PC.'
        favAdd = 'Add to favorites'; favRemove = 'Remove from favorites'; favEmpty = 'No favorites yet. Press the star on any card.'
        detVersion = 'Version'; detSize = 'File size'; detLicense = 'License'; detPages = 'Pages'; detStatus = 'Status'; detSource = 'Source'
        detInstalled = 'Installed here (version {0})'; detNotInstalled = 'Not installed'; detOnDisc = 'On the disc'; detSite = 'Official website'
        detSelect = 'Put in the bag'; detUnselect = 'Take out of the bag'; detRunLabel = 'Running'; detClose = 'Close'; detPortable = 'Runs without installing'
        space = 'Needs about {0} of space · {2} free on {1}'; spaceLow = '⚠ Not enough space: needs about {0}, only {2} free on {1}'
        spaceAsk = 'Drive {0} may not have enough space for the programs in the bag (needs about {1}, {2} free).

Continue anyway?'
        eta = '{0} elapsed · about {1} left'; etaDone = 'Installing took {0}'; toastTitle = 'Installation finished'
        wStep = 'Step {0} of 3'; wBack = 'Back'; wNext = 'Next'; wFinish = 'Fill the bag'; wSkip = 'Cancel'
        w1Title = 'Who is this PC for?'; w1Sub = 'Pick the closest description and we will suggest programs for it.'
        w2Title = 'What will you do on it?'; w2Sub = 'Pick everything that applies. You can change the selection afterwards.'
        w3Title = 'Preferences'; w3Sub = 'Check the last options, then press "Fill the bag".'
        wEss = 'Essentials for any PC (runtimes, archiver, file search)'; wOss = 'Open source programs only'; wSkipInst = 'Skip programs already installed'
        wReplace = 'Empty the bag first'; wSummary = 'Programs that will go into the bag: {0} ({1}). You review them before installing.'
        save = 'Save to a USB stick'; saveTip = 'Saves what is in the bag, together with this window, to a USB stick, to install them on another PC without internet'
        savePick = 'Choose the USB stick or any folder. The programs are saved in a folder named FreeToolkit inside it.'
        saveTaken = 'There is a folder named FreeToolkit there that this toolkit did not make, so it will not write into it. Choose another place, or rename that folder.'
        saveInside = 'That place is inside the folder of the toolkit itself. Choose another place.'; saveReadonly = 'Nothing can be written there. Choose another place.'
        saveOffline = 'Some programs in the bag are downloaded from the internet, and this PC is offline. Connect it and try again.'
        saveAsk = 'Programs to save: {0}, with whatever they need.
Place: {1}
Free space: {2}

What was saved there before stays, and only newer versions of the programs in the bag are downloaded.
The saved copies are for your own PCs: the licenses of some programs do not allow passing them on.

Continue?'
        sTitle = 'Saving programs to a USB stick'; sSub = 'Finished {0} of {1}…'; sCheck = 'Checking the files: {0} of {1}…'; sStop = 'Stop after this program'; sStopping = 'Saving will stop after this program…'
        sDone = 'Done: {0} saved · {1} saved before · {2} failed · {3} only from their site'; sStopped = 'Stopped as you asked: {0} saved · {1} saved before · {2} failed · {3} only from their site'
        sDamaged = 'Damaged files on the stick: {0}. The stick may be failing. Delete these files and save their programs again, or use another stick.'
        sHow = 'On the other PC, run Start.cmd from this folder.'; sOpen = 'Open the folder'; sError = 'Saving stopped: {0}'
        saving = 'Saving…'; saved = 'Saved ✓'; kept = 'Saved before'; partial = 'Saved, but something it needs is missing'; site = 'Not in WinGet: get it from its site'; with = 'With it: {0}'
        rHome = 'Home & family'; rStudent = 'Student'; rOffice = 'Office work'; rDev = 'Developer'; rDesign = 'Designer & creator'; rEng = 'Engineer'; rTech = 'Technician'
        uOfficeW = 'Documents & office'; uWeb = 'Internet & chat'; uWatch = 'Watching & listening'; uCreate = 'Video editing & content'
        uDesign = 'Design & drawing'; uCode = 'Programming'; uGames = 'Games'; uLearn = 'Learning & kids'; uSafe = 'Security & privacy'
        uBackup = 'Backup'; uAi = 'AI'; uPhone = 'Phone link'; uEng = 'Engineering & electronics'; uFix = 'PC maintenance'
    }
}
# What differs when the window does not run from a disc ("medium" in catalog.json).
$MediumStrings = @{
    online = @{
        ar = @{
            status = 'عدد البرامج: {0} · المُثبَّت لديك: {1} · إصدار القائمة {2}'
            confirmInstall = 'عدد البرامج التي ستُنزَّل من مصادرها الرسمية وتُثبَّت بصمت: {0}. قد تُغلق البرامج المفتوحة أثناء التحديث. هل تريد المتابعة؟'
            uNone = 'الجهاز غير متصل بالإنترنت، والتحديث يحتاج إليه.'; writable = ''
        }
        en = @{
            status = '{0} programs · {1} installed here · list of {2}'
            confirmInstall = 'Programs to download from their official sources and install silently: {0}. Open programs may be closed while updating. Continue?'
            uNone = 'This PC is offline, and updating needs the internet.'; writable = ''
        }
    }
    usb = @{
        ar = @{
            status = 'البرامج المحفوظة هنا: {0} · المُثبَّت لديك: {1} · إصدار القائمة {2}'; verify = 'التحقق من سلامة الملفات'; vTitle = 'التحقق من سلامة الملفات'
            vOk = 'الملفات سليمة: جميعها ({0}) كما حُفظت.'; vBad = 'عدد الملفات التالفة أو المفقودة: {0}. احفظ برامجها مرة أخرى قبل أن تثبّتها.'
            savedPage = 'المحفوظ هنا'; savedDesc = 'هذه البرامج تُثبَّت من هنا دون إنترنت. وبقية البرامج في القائمة تُنزَّل عند التثبيت.'
            detOnDisc = 'محفوظ هنا'; runTip = 'شغّله من هنا دون تثبيته على الجهاز'; uFromDisc = 'التحديث من النسخة المحفوظة'
            uOffline = 'الجهاز غير متصل بالإنترنت. هذه البرامج نسختها المحفوظة هنا أحدث من المُثبَّتة لديك:'; uNone = 'البرامج المحفوظة هنا ليست أحدث من المُثبَّتة لديك.'
            uOnlineDisc = 'وهذه البرامج نسختها المحفوظة هنا أحدث من المُثبَّتة لديك، ويمكنك تحديثها دون إنترنت:'
            writableAsk = 'تعمل الحقيبة الآن من ذاكرة أو مجلد تستطيع البرامج الأخرى تعديل ملفاته، وهي تعمل بصلاحيات المسؤول.

إذا مرّت هذه الذاكرة على جهاز لا تثق به فلا تثبّت منها، واحفظ البرامج عليها من جديد.'
        }
        en = @{
            status = '{0} programs saved here · {1} installed here · list of {2}'; verify = 'Check the files'; vTitle = 'Checking the files'
            vOk = 'The files are intact: all {0} are as they were saved.'; vBad = 'Damaged or missing files: {0}. Save their programs again before you install them.'
            savedPage = 'Saved here'; savedDesc = 'These programs install from here without internet. The others in the list are downloaded at install.'
            detOnDisc = 'Saved here'; runTip = 'Run it from here without installing it on this PC'; uFromDisc = 'Update from the saved copy'
            uOffline = 'This PC is offline. These programs have a newer version saved here than what you have:'; uNone = 'Nothing saved here is newer than what you have.'
            uOnlineDisc = 'These programs have a newer version saved here, you can update them without internet:'
            writableAsk = 'The toolkit is running from a stick or folder whose files other programs can change, and it runs as administrator.

If this stick was in a PC you do not trust, do not install from it: save the programs to it again.'
        }
    }
}
function T([string]$k) {
    $m = $MediumStrings[$script:Medium]
    if ($m -and $m[$script:L].ContainsKey($k)) { return $m[$script:L][$k] }
    $Strings[$script:L][$k]
}
function Get-Loc($d) { if ($null -eq $d) { return '' }; $v = $d[$script:L]; if (-not $v) { $v = $d['ar'] }; if (-not $v) { $v = $d['en'] }; [string]$v }
function Format-Size([double]$b) {
    $lrm = [string][char]0x200E
    if ($b -ge 1GB) { $lrm + ('{0:0.0} GB' -f ($b / 1GB)) + $lrm } elseif ($b -ge 1MB) { $lrm + ('{0:0} MB' -f ($b / 1MB)) + $lrm } elseif ($b -gt 0) { $lrm + ('{0:0} KB' -f ($b / 1KB)) + $lrm } else { '' }
}

# Icons come from the symbol font of Windows (Segoe Fluent Icons on 11, Segoe MDL2 Assets on 10): these codes exist in both.
$Glyphs = @{
    home = 0xE80F; essentials = 0xE945; office = 0xE8A5; education = 0xE7BE; developers = 0xE943; designers = 0xE790; media = 0xE714; engineers = 0xED5E; internet = 0xE774
    security = 0xEA18; system = 0xE90F; backup = 0xEDA2; mobile = 0xE8EA; ai = 0xE99A; games = 0xE7FC
    saved = 0xE88E; portable = 0xE768; favorites = 0xE734; alternatives = 0xE8AB; extensions = 0xEA86; update = 0xE895; verify = 0xE930; drivers = 0xE839; wizard = 0xEA80
    newpc = 0xE977; employee = 0xE821; student = 0xE7BE; dev = 0xE943; design = 0xE790
    rHome = 0xE80F; rStudent = 0xE7BE; rOffice = 0xE821; rDev = 0xE943; rDesign = 0xE790; rEng = 0xED5E; rTech = 0xEC7A
    uOfficeW = 0xE8A5; uWeb = 0xE774; uWatch = 0xE8D6; uCreate = 0xE714; uDesign = 0xE790; uCode = 0xE943; uGames = 0xE7FC; uLearn = 0xE82D; uSafe = 0xEA18; uBackup = 0xEDA2; uAi = 0xE99A; uPhone = 0xE8EA; uEng = 0xED5E; uFix = 0xEC7A
    starOn = 0xE735; starOff = 0xE734; sun = 0xE706; moon = 0xE708; globe = 0xE774; play = 0xE768
}
function Get-Glyph([string]$k) { if ($Glyphs[$k]) { [string][char]$Glyphs[$k] } else { [string][char]0xE71D } }

# ------------------------------------------------------------------ data
$Catalog = Read-FtCatalog $DiscRoot
$script:Medium = if ($Catalog['medium']) { [string]$Catalog['medium'] } else { 'disc' }
$IsAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
# Elevated + files that non-admins can edit = their edits would run as admin: say so (read-only media is safe).
$script:DiscProtected = try { Test-FtDiscProtected $DiscRoot } catch { $false }
$LogDir = Join-Path $env:ProgramData 'FreeToolkit\logs'
if (-not $IsAdmin) { $LogDir = Join-Path $env:TEMP 'FreeToolkit\logs' }
New-Item -ItemType Directory -Force $LogDir | Out-Null
$script:LogPath = $null

# Per-user settings: favorites, and how this person likes the window (language, light or dark, cards or list).
$SettingsPath = Join-Path $env:APPDATA 'FreeToolkit\settings.json'
$script:Settings = @{ favorites = @(); lang = ''; theme = ''; mode = '' }
try {
    if (Test-Path -LiteralPath $SettingsPath) {
        $j = Get-Content -Raw -LiteralPath $SettingsPath | ConvertFrom-Json
        if ($j.favorites) { $script:Settings.favorites = @($j.favorites) }
        if (-not $Screenshot) {   # a picture shows what its switches say
            if ($j.lang -in 'ar', 'en') { $script:Settings.lang = [string]$j.lang }
            if ($j.theme -in 'light', 'dark') { $script:Settings.theme = [string]$j.theme }
            if ($j.mode -in 'cards', 'list') { $script:Settings.mode = [string]$j.mode }
        }
    }
} catch { }
$script:L = if ($Lang) { $Lang } elseif ($script:Settings.lang) { $script:Settings.lang } else { 'ar' }
function Save-Settings {
    if ($Screenshot) { return }
    try {
        New-Item -ItemType Directory -Force (Split-Path $SettingsPath) | Out-Null
        ConvertTo-Json @{ favorites = @($script:Settings.favorites); lang = $script:Settings.lang; theme = $script:Settings.theme; mode = $script:Settings.mode } | Set-Content -LiteralPath $SettingsPath -Encoding UTF8
    } catch { }
}
# Search ignores case, Arabic diacritics and letter variants (أ/إ/آ, ة/ه, ى/ي), so «مثبت» finds «مُثبَّت».
function Get-Norm([string]$s) {
    if (-not $s) { return '' }
    $s = $s.ToLowerInvariant() -replace '[ً-ْـ‎‏]', ''
    $s -replace '[أإآ]', ([string][char]0x0627) -replace 'ة', ([string][char]0x0647) -replace 'ى', ([string][char]0x064A) -replace 'ؤ', ([string][char]0x0648) -replace 'ئ', ([string][char]0x064A)
}

$palette = '#5B7BA6', '#8A6FA8', '#5E9478', '#B0766F', '#A58A5C', '#6D8FC4', '#5A9299', '#8C7A72'   # quiet: only for the few programs without a picture
$Apps = Get-FtInstalledApps
$Items = New-Object System.Collections.Generic.List[object]
$ById = @{}
function Set-ItemFiles($it, $p) {
    # What changes when programs are saved to the folder this window runs from.
    $it.Data = $p; $it.OnDisc = [bool]$p['onDisc']
    $it.Size = if ($p['size']) { [int64]$p['size'] } else { 0 }
    $it.DiscVersion = [string]$p['version']
    $it.CanRun = [bool](Test-FtCanRun $p); $it.RunVisibility = if ($it.CanRun) { 'Visible' } else { 'Collapsed' }
}
function Set-ItemInstalled($it, $found) { $it.Installed = $true; $it.InstalledVersion = [string]$found.Version; $it.InstalledVisibility = 'Visible' }
function Set-ItemFavorite($it, [bool]$on) {
    $it.IsFavorite = $on
    $it.FavGlyph = Get-Glyph $(if ($on) { 'starOn' } else { 'starOff' })
    $it.FavColor = if ($on) { '#E0A100' } else { '#8A96A8' }
}
foreach ($p in $Catalog['programs']) {
    $it = [ProgramItem]::new()
    Set-ItemFiles $it $p
    $it.Id = $p['id']; $it.Name = [string][char]0x200E + $p['name'] + [char]0x200E
    $it.Letter = ([string]$p['name']).Substring(0, 1).ToUpperInvariant()
    $it.AvatarColor = $palette[[Math]::Abs($it.Name.GetHashCode()) % $palette.Count]
    if ($p['icon']) { $ip = Join-Path $DiscRoot ($p['icon'] -replace '/', '\'); if (Test-Path -LiteralPath $ip) { $it.IconPath = [string]$ip; $it.IconVisibility = 'Visible'; $it.LetterVisibility = 'Collapsed' } }
    $it.IsOss = ($p['licenseType'] -eq 'oss')
    if ($it.IsOss) { $it.LicenseColor = '#1E9E58'; $it.LicenseBg = '#261E9E58' }
    $it.Order = [int]$p['order']; $it.Pages = @($p['pages'])
    $d = $p['description']
    $tp = $p['tip']; $tipText = if ($tp) { (@($tp['ar']) + @($tp['en'])) -join ' ' } else { '' }
    $it.NameNorm = Get-Norm $p['name']
    $it.SearchNorm = Get-Norm (@($p['name'], $p['id'], $d['ar'], $d['en'], $p['license'], $tipText) -join ' ')
    Set-ItemFavorite $it ($script:Settings.favorites -contains $p['id'])
    $found = Find-FtInstalled $p $Apps
    if ($found) { Set-ItemInstalled $it $found }
    $Items.Add($it); $ById[$it.Id] = $it
}

# ------------------------------------------------------------------ window
$xaml = [IO.File]::ReadAllText((Join-Path $AppDir 'MainWindow.xaml'), [Text.Encoding]::UTF8)
# Windows set to show no animations: none here either.
$script:Motion = [Windows.SystemParameters]::ClientAreaAnimation
if (-not $script:Motion) { $xaml = $xaml -replace '(?s)<!--pop-->.*?<!--/pop-->', '' }
$Win = [Windows.Markup.XamlReader]::Parse($xaml)
if ($Width) { $Win.Width = $Width }; if ($Height) { $Win.Height = $Height }
$names = 'Logo', 'AppTitle', 'BtnLang', 'BtnTheme', 'BtnDocs', 'Search', 'SearchHint', 'SearchClear', 'SearchBox', 'Nav', 'PageTitle', 'PageDesc',
'Home', 'HomeKits', 'HomePaidTitle', 'HomePaid', 'HomeToolsTitle', 'HomeTools', 'FilterBar', 'ModeBox', 'ModeCards', 'ModeList', 'BtnClear', 'OssOnly', 'HideInstalled', 'SelectPage', 'Scroller', 'NoteList', 'Cards', 'AltList', 'ExtList', 'EmptyText',
'BtnSave', 'BtnInstall', 'BtnBag', 'BagRoom', 'BagList', 'BagMore', 'SelText', 'StatusText', 'Overlay', 'OvTitle', 'OvSub', 'OvProgress', 'OvLog', 'OvAction', 'OvClose', 'OvList',
'SuggestPop', 'SuggestList', 'ViewHost', 'SpaceText', 'OvEta', 'Details', 'DetShade', 'DetPanel', 'DetShift', 'DetClose', 'DetAvatar', 'DetLetter',
'DetIconBox', 'DetIcon', 'DetName', 'DetDesc', 'DetSelect', 'DetRun', 'DetFav', 'DetSite', 'DetWhatLabel', 'DetWhat', 'DetUseLabel', 'DetUse', 'DetRows', 'DetNoteBox', 'DetNote',
'Wizard', 'WizCard', 'WStep', 'WDots', 'WTitle', 'WSub', 'WSkip', 'WBack', 'WNext', 'WChips', 'WOpts', 'WSumBox', 'WSummary'
$U = @{}; foreach ($n in $names) { $U[$n] = $Win.FindName($n) }

$fontsUri = New-Object Uri ((Join-Path $AppDir 'fonts') + '\')
$Win.FontFamily = New-Object Windows.Media.FontFamily($fontsUri, './#IBM Plex Sans Arabic, Segoe UI')
$Win.Icon = New-Object Windows.Media.Imaging.BitmapImage (New-Object Uri (Join-Path $AppDir 'icon.ico'))
$U.Logo.Source = New-Object Windows.Media.Imaging.BitmapImage (New-Object Uri (Join-Path $AppDir 'logo.png'))
$Win.TaskbarItemInfo = New-Object System.Windows.Shell.TaskbarItemInfo   # install progress on the taskbar button

$Themes = @{
    light = @{ Bg = '#F4F6FA'; Surface = '#FFFFFF'; Surface2 = '#EBEFF5'; Line = '#DCE2EA'; Text = '#16202E'; SubText = '#5B6778'; Accent = '#1E4E8C'; AccentText = '#FFFFFF'; AccentSoft = '#E3ECF8'; Green = '#1E7F48'; GreenSoft = '#DDF3E6'; Amber = '#8A5200'; AmberSoft = '#FBEED6'; Bag = '#1B365E' }
    dark  = @{ Bg = '#10151D'; Surface = '#18202B'; Surface2 = '#222C39'; Line = '#2C3746'; Text = '#E8EDF4'; SubText = '#9AA6B6'; Accent = '#5B93E0'; AccentText = '#0B1220'; AccentSoft = '#1D3352'; Green = '#5CD08F'; GreenSoft = '#183526'; Amber = '#F0B455'; AmberSoft = '#3A2C14'; Bag = '#1F406F' }
}
function Set-Theme([string]$name) {
    $script:ThemeName = $name
    foreach ($k in $Themes[$name].Keys) {
        $Win.Resources[$k] = [Windows.Media.SolidColorBrush]::new([Windows.Media.Color][Windows.Media.ColorConverter]::ConvertFromString($Themes[$name][$k]))
    }
    $U.BtnTheme.Content = Get-Glyph $(if ($name -eq 'dark') { 'sun' } else { 'moon' })
}
$sysLight = 1
try { $sysLight = (Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize' -Name AppsUseLightTheme -ErrorAction Stop).AppsUseLightTheme } catch {}
Set-Theme $(if ($Theme) { $Theme } elseif ($script:Settings.theme) { $script:Settings.theme } elseif ($sysLight -eq 0) { 'dark' } else { 'light' })

# ------------------------------------------------------------------ views
$script:View = if ($script:Medium -eq 'usb') { 'saved' } else { 'home' }
function Get-SortedItems($list) {
    $list | Sort-Object @{ e = { if ($_.IsOss) { 0 } else { 1 } } }, @{ e = { $_.Order } }
}

function Update-ItemTexts {
    foreach ($it in $Items) {
        $p = $it.Data
        $it.Desc = Get-Loc $p['description']
        $it.LicenseLabel = if ($it.IsOss) { T 'oss' } else { T 'free' }
        $it.InstalledLabel = T 'installed'
        # In the small edition everything is downloaded: only the exceptions are marked.
        $it.NotOnDiscLabel = if ($it.OnDisc) { '' } elseif (-not (Get-FtWingetId $p)) { T 'opensSite' } elseif ($script:Medium -ne 'online') { T 'notOnDisc' } else { '' }
        $it.NotOnDiscVisibility = if ($it.NotOnDiscLabel) { 'Visible' } else { 'Collapsed' }
        # A full line: the coloured dot alone says the license.
        $it.LicenseVisibility = if (@($it.Installed, [bool]$it.NotOnDiscLabel, $it.CanRun | Where-Object { $_ }).Count -gt 1) { 'Collapsed' } else { 'Visible' }
        $it.RunLabel = T 'run'; $it.RunTip = T 'runTip'
        $it.FavTip = if ($it.IsFavorite) { T 'favRemove' } else { T 'favAdd' }; $it.InfoTip = T 'infoTip'
        $meta = @(); if ($it.Size) { $meta += (Format-Size $it.Size) }
        $it.Meta = $meta -join '   '
        $t = $p['tip']; $lang = if ($script:L -eq 'en') { 'en' } else { 'ar' }
        $pair = if ($t -and $t[$lang]) { @($t[$lang]) } else { @($it.Desc, '') }
        $it.TipWhat = [string]$pair[0]; $it.TipUse = [string]$pair[1]
        $it.TipUseVisibility = if ($it.TipUse) { 'Visible' } else { 'Collapsed' }
        $it.TipWhatLabel = T 'tipWhat'; $it.TipUseLabel = T 'tipUse'
        $it.OutTip = (T 'bagOut') -f $it.Name
        $it.TipFlow = if ($lang -eq 'en') { 'LeftToRight' } else { 'RightToLeft' }
        $tip = $p['license']
        if ($it.DiscVersion) { $tip += "`n$(T 'detVersion'): $([char]0x200E)$($it.DiscVersion)$([char]0x200E)" }
        if ($it.Installed -and $it.InstalledVersion) { $tip += "`n$(T 'installed'): $($it.InstalledVersion)" }
        if ($p['notes']) { $tip += "`n$(Get-Loc $p['notes'])" }
        $it.Tooltip = $tip
        $it.Raise()
    }
}

function Update-Nav {
    $nav = New-Object System.Collections.Generic.List[object]
    $add = { param($key, $title, $count) $nav.Add([pscustomobject]@{ Key = $key; Icon = Get-Glyph ($key -replace '^page:', ''); Title = $title; Count = $count }) }
    & $add 'home' (T 'home') ''
    if ($script:Medium -eq 'usb') { & $add 'saved' (T 'savedPage') @($Items | Where-Object OnDisc).Count }
    $fav = @($Items | Where-Object IsFavorite).Count; & $add 'favorites' (T 'favPage') $(if ($fav) { $fav } else { '' })
    & $add 'head' (T 'navPages') ''
    foreach ($pg in $Catalog['pages']) { & $add ('page:' + $pg['id']) (Get-Loc $pg['title']) @($Items | Where-Object { $_.Pages -contains $pg['id'] }).Count }
    & $add 'head' (T 'navMore') ''
    & $add 'alternatives' (T 'navAlt') @($Catalog['alternatives']).Count
    $canRun = @($Items | Where-Object CanRun).Count
    if ($canRun) { & $add 'portable' (T 'portablePage') $canRun }
    & $add 'extensions' (T 'navExt') @($Catalog['extensions']).Count
    $script:NavItems = $nav
    $U.Nav.ItemsSource = $nav
}
# Marks the shown page in the sidebar. The bag has no line there: its button is the bag itself.
function Select-NavItem {
    $script:NavUpdating = $true
    # None while searching: pressing the page in the sidebar then brings it back.
    $U.Nav.SelectedItem = if (-not $U.Search.Text.Trim()) { $script:NavItems | Where-Object Key -eq $script:View | Select-Object -First 1 }
    $script:NavUpdating = $false
    if ($U.Nav.SelectedItem) { $U.Nav.ScrollIntoView($U.Nav.SelectedItem) }
}
function Open-View([string]$view) {
    $script:View = $view
    if ($U.Search.Text) { $U.Search.Text = '' } else { Show-View }
}

function New-TextBlock([string]$text, [double]$size = 14, [string]$weight = 'Normal', [string]$brush = 'Text') {
    $t = New-Object Windows.Controls.TextBlock
    $t.Text = $text; $t.FontSize = $size; $t.FontWeight = $weight; $t.TextWrapping = 'Wrap'
    $t.SetResourceReference([Windows.Controls.TextBlock]::ForegroundProperty, $brush)
    $t
}
# A button's content: its icon, then its text. Both take the colour of the button.
function New-GlyphText([string]$glyph, [string]$text) {
    $s = New-Object Windows.Controls.StackPanel; $s.Orientation = 'Horizontal'
    $g = New-Object Windows.Controls.TextBlock; $g.Style = $Win.Resources['Glyph']; $g.Text = Get-Glyph $glyph; $g.Margin = '0,0,9,0'
    $x = New-Object Windows.Controls.TextBlock; $x.Text = $text; $x.VerticalAlignment = 'Center'
    [void]$s.Children.Add($g); [void]$s.Children.Add($x)
    $s
}

function Start-Anim($target, $prop, [double]$from, [double]$to, [int]$ms) {
    if (-not $script:Motion) { $target.BeginAnimation($prop, $null); $target.SetValue($prop, $to); return }
    $a = New-Object Windows.Media.Animation.DoubleAnimation
    $a.From = $from; $a.To = $to; $a.Duration = [Windows.Duration][TimeSpan]::FromMilliseconds($ms)
    $ease = New-Object Windows.Media.Animation.CubicEase; $ease.EasingMode = 'EaseOut'; $a.EasingFunction = $ease
    $target.BeginAnimation($prop, $a)
}

# How well a search fits one row of "alternatives to paid apps": 'start' when one of its names or search words begins with it,
# 'word' when a later word of the paid name does, 'name' when it is anywhere in the paid name, 'part' when it is anywhere in
# the Arabic text beside it, 'near' for a letter or two off.
# "search" holds other spellings and what people type instead of a name. One general word (video, drawing) does not stand for
# a whole phrase there: «رسم» alone must not bring everything that begins with «رسم …».
function Get-AltMatch($a, [string]$nq) {
    if (-not $script:AltWords) { $script:AltWords = @{} }
    $w = $script:AltWords[$a['paid']]
    if (-not $w) {   # prepared once: a search runs while the user types
        $w = @{ names = Get-Norm ($a['paid'] + ' ' + $a['ar']) }
        foreach ($k in 'paid', 'ar', 'search') { $w[$k] = [string[]]@((Get-Norm $a[$k]) -split '[،/()]' | ForEach-Object { $_.Trim() -replace '(^| )ال', '$1' } | Where-Object { $_ }) }
        $script:AltWords[$a['paid']] = $w
    }
    $names = $w.names
    if ($nq.Length -ge 3) {
        $bare = $nq -replace '(^| )ال', '$1'
        $phrase = $bare.Contains(' ')
        foreach ($e in $w.paid) { if ($e.StartsWith($bare)) { return 'start' } }
        foreach ($e in $w.ar + $w.search) { if ($e -eq $bare -or ($e.StartsWith($bare) -and ($phrase -or -not $e.Contains(' ')))) { return 'start' } }
        if ($bare.Length -ge 5) { foreach ($e in $w.paid) { if ($e.Contains(' ' + $bare)) { return 'word' } } }
    }
    if ((Get-Norm $a['paid']).Contains($nq)) { return 'name' }
    if ($names.Contains($nq)) { return 'part' }
    if ($nq.Length -ge 4 -and (Test-NearWord $nq $names)) { return 'near' }
    return ''
}

# Search results, best first: name starts with the query, name contains it, a paid program it replaces,
# anywhere in the description, then a near miss (one or two letters off: "fierfox" still finds Firefox, and
# "camtesia" still finds what replaces Camtasia).
function Find-Items([string]$q) {
    $nq = Get-Norm $q
    if (-not $nq) { return @() }
    $altHits = @(); $altPart = @(); $altNear = @()
    $known = $false   # one word that is a paid program in the list, or a program nothing replaces: no guesses at near misses
    foreach ($a in $Catalog['alternatives']) {
        switch (Get-AltMatch $a $nq) {
            { $_ -in 'start', 'word', 'name' } { $altHits += @($a['alts']) }
            'start' { if (-not $nq.Contains(' ') -or -not @($a['alts']).Count) { $known = $true } }
            'part' { $altPart += @($a['alts']) }
            'near' { $altNear += @($a['alts']) }
        }
    }
    $hits = foreach ($it in $Items) {
        $r = if ($it.NameNorm.StartsWith($nq)) { 0 }
        elseif ($it.NameNorm.Contains($nq)) { 1 }
        elseif ($altHits -contains $it.Id -or $altHits -contains $it.Data['safeId']) { 2 }
        elseif ($it.SearchNorm.Contains($nq)) { 3 }
        elseif ($altPart -contains $it.Id -or $altPart -contains $it.Data['safeId']) { 4 }
        elseif ($known) { -1 }
        elseif ($altNear -contains $it.Id -or $altNear -contains $it.Data['safeId']) { 5 }
        elseif ($nq.Length -ge 4 -and (Test-NearWord $nq $it.SearchNorm)) { 6 }
        else { -1 }
        if ($r -ge 0) { [pscustomobject]@{ It = $it; R = $r } }
    }
    @($hits | Sort-Object R, @{ e = { if ($_.It.IsOss) { 0 } else { 1 } } }, @{ e = { $_.It.Order } } | ForEach-Object { $_.It })
}

# What a row of "alternatives to paid apps" says besides its programs: what they do not cover, or why there is none.
function New-NoteBox([string]$text, [string]$title) {
    $b = New-Object Windows.Controls.Border; $b.CornerRadius = 8; $b.Padding = '12,8'; $b.Margin = '0,0,12,10'; $b.HorizontalAlignment = 'Left'; $b.MaxWidth = 924
    $b.SetResourceReference([Windows.Controls.Border]::BackgroundProperty, 'AmberSoft')
    $s = New-Object Windows.Controls.StackPanel
    if ($title) { [void]$s.Children.Add((New-TextBlock $title 13.5 'SemiBold')) }
    [void]$s.Children.Add((New-TextBlock $text 13))
    $b.Child = $s
    $b
}
function Get-AltTitle($a) { "$(T 'paid') $($a['paid'])" + $(if ($script:L -eq 'ar') { "  ($($a['ar']))" } else { '' }) }

# Paid programs on the home page: ones most people know. The others are on the page of replacements.
$HomePaid = 'Microsoft Office', 'Adobe Photoshop', 'AutoCAD', 'Adobe Premiere / Vegas', 'Internet Download Manager (IDM)', 'WinRAR / WinZip', 'Adobe Illustrator / CorelDRAW', 'TeamViewer'

function New-HomeTile([string]$key, [string]$title, [string]$sub, [string]$glyph) {
    $h = [HomeTile]::new(); $h.Key = $key; $h.Title = $title; $h.Sub = $sub; $h.Glyph = Get-Glyph $glyph
    return $h
}
function Get-ProfileItems($pr) {
    $pages = @($pr['pages'])
    @($Items | Where-Object { @($_.Pages | Where-Object { $pages -contains $_ }).Count })
}
function Show-Home {
    $script:KitTiles = [HomeTile[]]@(
        foreach ($pr in $Catalog['profiles']) {
            $h = New-HomeTile $pr['id'] (Get-Loc $pr['title']) '' $pr['id']
            $h.Data = [ProgramItem[]]@(Get-ProfileItems $pr)
            # What tells the sets apart comes first: programs of the page it is named after, the ones with a picture.
            $face = if ($pr['id'] -eq 'design') { 'designers' } else { @($pr['pages'])[-1] }
            $h.Icons = [ProgramItem[]]@($h.Data | Where-Object { $_.IconPath -and $_.Pages -contains $face -and $_.Id -notmatch 'VCRedist|DotNet' } | Sort-Object Order | Select-Object -First 8)
            $h
        }
        $w = New-HomeTile 'wizard' (T 'kitWizard') (T 'kitWizardSub') 'wizard'
        $w.IconsVisibility = 'Collapsed'; $w.SubVisibility = 'Visible'; $w
    )
    Update-Kits
    $U.HomeKits.ItemsSource = $script:KitTiles
    $U.HomePaidTitle.Text = T 'homePaid'
    $U.HomePaid.ItemsSource = [HomeTile[]]@(
        foreach ($name in $HomePaid) {
            $a = $Catalog['alternatives'] | Where-Object { $_['paid'] -eq $name } | Select-Object -First 1
            $alts = @($a['alts'] | ForEach-Object { $ById[$_] } | Where-Object { $_ })
            if (-not $alts) { continue }
            $h = New-HomeTile $name ([string][char]0x200E + ($name -replace ' \(.*$|^(Adobe|Microsoft) (?=Photo|Prem|Illus)', '') + [char]0x200E) '' 'alternatives'
            $h.Icons = [ProgramItem[]]@(@($alts | Where-Object IconPath) + @($alts | Where-Object { -not $_.IconPath }) | Select-Object -First 3); $h.Side = @($alts | ForEach-Object Name) -join (T 'sep'); $h.Data = ($name -split ' / ')[0] -replace ' \(.*$', ''
            $h
        }
        $h = New-HomeTile '*' ((T 'paidAll') -f @($Catalog['alternatives']).Count) '' 'alternatives'; $h.Flow = [string]$Win.FlowDirection; $h
    )
    $U.HomeToolsTitle.Text = T 'homeTools'
    $tools = @()
    if ($Catalog['drivers']) { $h = New-HomeTile 'drivers' (T 'drivers') (T 'driversSub') 'drivers'; $h.Side = T 'driversTip'; $tools += $h }
    $tools += New-HomeTile 'update' (T 'update') (T 'updateSub') 'update'
    if (@($Items | Where-Object CanRun).Count) { $tools += New-HomeTile 'portable' (T 'portablePage') (T 'portableSub') 'portable' }
    if ($script:Medium -ne 'online') { $tools += New-HomeTile 'verify' (T 'verify') (T 'verifySub') 'verify' }
    $tools += New-HomeTile 'extensions' (T 'extensions') (T 'extSub') 'extensions'
    if ($script:Medium -eq 'online') { $tools += New-HomeTile 'favorites' (T 'favPage') (T 'favSub') 'favorites' }
    foreach ($h in $tools) { if (-not $h.Side) { $h.Side = $h.Sub } }
    $U.HomeTools.ItemsSource = [HomeTile[]]$tools
}
# Sets that were pressed -> the programs each of them brought into the bag. Programs picked one by one are in none of them.
$script:KitOn = @{}
# Pressing a set puts it in the bag; pressing it again takes out what it brought, except what another pressed set holds too.
function Switch-Kit($h) {
    if (-not $h.InBag) {
        $new = @($h.Data | Where-Object { -not $_.IsSelected })
        $script:KitOn[$h.Key] = @(@($script:KitOn[$h.Key]) + $new | Where-Object { $_ })
        Set-Selected $new $true
        return
    }
    $own = @($script:KitOn[$h.Key] | Where-Object { $_ }); $script:KitOn.Remove($h.Key)
    $others = @($script:KitTiles | Where-Object { $_.Data -and $script:KitOn.ContainsKey($_.Key) })
    $out = @(foreach ($it in $own) {
            $holder = $others | Where-Object { $_.Data -contains $it } | Select-Object -First 1
            if ($holder) { $script:KitOn[$holder.Key] = @($script:KitOn[$holder.Key]) + $it } else { $it }   # it leaves with that set
        })
    # It was not pressed itself (it came with a larger set, or one by one): the press still has to take it out.
    if (-not $own) { $out = @($h.Data) }
    Set-Selected $out $false
}
# A set is marked when everything of it is in the bag.
function Update-Kits {
    foreach ($k in @($script:KitOn.Keys)) {   # what was taken out by hand is no longer a set's
        $tile = $script:KitTiles | Where-Object Key -eq $k
        if (@($tile.Data | Where-Object IsSelected).Count) { $script:KitOn[$k] = @($script:KitOn[$k] | Where-Object IsSelected) } else { $script:KitOn.Remove($k) }
    }
    foreach ($h in $script:KitTiles) {
        if (-not $h.Data) { continue }
        $all = -not @($h.Data | Where-Object { -not $_.IsSelected }).Count
        $side = if ($all) { T 'kitIn' } else { (T 'kitCount') -f @($h.Data).Count }
        if ($h.InBag -ne $all -or $h.Side -ne $side) { $h.InBag = $all; $h.Side = $side; $h.Raise() }
    }
}
function Invoke-HomeTile($h) {
    switch ($h.Key) {
        'wizard' { Show-Wizard }
        'drivers' { Start-Drivers }
        'update' { Start-UpdateAll }
        'verify' { Start-Verify }
        '*' { Open-View 'alternatives' }
        { $_ -in 'portable', 'extensions', 'favorites' } { Open-View $h.Key }
    }
}

# Cards or a list, for every place that shows programs.
function Set-Mode([string]$mode) {
    $script:ListMode = $mode
    $U.ModeCards.IsChecked = ($mode -ne 'list'); $U.ModeList.IsChecked = ($mode -eq 'list')
    $script:ItemTemplate = $Win.Resources[$(if ($mode -eq 'list') { 'ProgramRow' } else { 'ProgramCard' })]
    $script:ItemPanel = $Win.Resources[$(if ($mode -eq 'list') { 'Rows' } else { 'Wrap' })]
    $U.Cards.ItemsSource = $null
    $U.Cards.ItemTemplate = $script:ItemTemplate; $U.Cards.ItemsPanel = $script:ItemPanel
}
# As many cards on a line as fit, each as wide as they can be.
function Update-CardWidth {
    $room = $U.Scroller.ActualWidth - 24 - 14   # its padding, and the scroll bar whether it shows or not
    if ($room -lt 200) { return }
    $n = [Math]::Max(1, [Math]::Floor($room / 302))
    $w = [Math]::Floor($room / $n) - 12
    if ($Win.Resources['CardW'] -ne $w) { $Win.Resources['CardW'] = [double]$w }
}
function Update-PageButton {
    $v = @($script:VisibleItems)
    $script:PageAllIn = $v.Count -gt 0 -and -not @($v | Where-Object { -not $_.IsSelected }).Count
    $U.SelectPage.Content = T $(if ($script:PageAllIn) { 'unselectPage' } else { 'selectPage' })
    $U.SelectPage.Visibility = if ($v.Count -gt 1 -and $script:View -ne 'selected') { 'Visible' } else { 'Collapsed' }
}

function Show-View {
    $q = $U.Search.Text.Trim()
    Select-NavItem
    $U.Cards.ItemsSource = $null; $U.NoteList.Items.Clear(); $U.AltList.Items.Clear(); $U.ExtList.Items.Clear()
    $isHome = $script:View -eq 'home' -and -not $q
    $U.Home.Visibility = if ($isHome) { 'Visible' } else { 'Collapsed' }
    $U.FilterBar.Visibility = if ($isHome -or ($script:View -eq 'extensions' -and -not $q)) { 'Collapsed' } else { 'Visible' }
    $inBag = $script:View -eq 'selected' -and -not $q   # no filters there: nothing that will be installed is hidden
    $U.OssOnly.Visibility = if ($inBag) { 'Collapsed' } else { 'Visible' }
    $U.HideInstalled.Visibility = if (($q -or $script:View -like 'page:*' -or $script:View -in 'portable', 'saved') -and @($Items | Where-Object Installed).Count) { 'Visible' } else { 'Collapsed' }
    $script:VisibleItems = @(); $U.SelectPage.Visibility = 'Collapsed'; $U.EmptyText.Visibility = 'Collapsed'
    $U.Scroller.ScrollToTop()
    # New content fades and slides in.
    Start-Anim $U.ViewHost ([Windows.UIElement]::OpacityProperty) 0 1 220
    Start-Anim $U.ViewHost.RenderTransform ([Windows.Media.TranslateTransform]::YProperty) 12 0 260
    $list = @(); $ranked = $false
    if ($q) {
        $list = @(Find-Items $q); $ranked = $true
        $script:LastResults = $list
        $U.PageTitle.Text = T 'results'
        $nq = Get-Norm $q
        $noted = @($Catalog['alternatives'] | Where-Object { $_['note'] -and (Get-AltMatch $_ $nq) -in 'start', 'word' })
        if ($noted.Count -gt 3) { $noted = @() }   # "adobe": too general for notes
        foreach ($a in $noted) { [void]$U.NoteList.Items.Add((New-NoteBox (Get-Loc $a['note']) (Get-AltTitle $a))) }
    } elseif ($isHome) {
        $U.PageTitle.Text = T 'homeTitle'; $U.PageDesc.Text = T 'homeDesc'
        Show-Home
        return
    } elseif ($script:View -eq 'favorites') {
        $U.PageTitle.Text = T 'favPage'; $U.PageDesc.Text = T 'favDesc'
        $list = @($Items | Where-Object IsFavorite)
    } elseif ($script:View -like 'page:*') {
        $pgId = $script:View.Substring(5)
        $pg = $Catalog['pages'] | Where-Object { $_['id'] -eq $pgId } | Select-Object -First 1
        $U.PageTitle.Text = Get-Loc $pg['title']; $U.PageDesc.Text = Get-Loc $pg['description']
        $list = @($Items | Where-Object { $_.Pages -contains $pgId })
    } elseif ($script:View -eq 'selected') {
        $U.PageTitle.Text = T 'selectedPage'; $U.PageDesc.Text = T 'selectedDesc'
        $list = @($Items | Where-Object IsSelected)
    } elseif ($script:View -eq 'saved') {
        $U.PageTitle.Text = T 'savedPage'; $U.PageDesc.Text = T 'savedDesc'
        $list = @($Items | Where-Object OnDisc)
    } elseif ($script:View -eq 'portable') {
        $U.PageTitle.Text = T 'portablePage'; $U.PageDesc.Text = T 'portableDesc'
        $list = @($Items | Where-Object CanRun)
    } elseif ($script:View -eq 'alternatives') {
        $U.PageTitle.Text = T 'alternatives'; $U.PageDesc.Text = T 'altDesc'
        foreach ($a in $Catalog['alternatives']) {
            $alts = @($a['alts'] | ForEach-Object { $ById[$_] } | Where-Object { $_ })
            if ($U.OssOnly.IsChecked) { $alts = @($alts | Where-Object IsOss) }
            # A row without programs says so in its note (no honest replacement, or Windows already has one).
            if (-not $alts -and (@($a['alts']).Count -or -not $a['note'])) { continue }
            $box = New-Object Windows.Controls.StackPanel; $box.Margin = '0,0,0,14'
            $head = New-TextBlock (Get-AltTitle $a) 15 'SemiBold'
            $head.Margin = '0,0,0,6'; [void]$box.Children.Add($head)
            if ($a['note']) { [void]$box.Children.Add((New-NoteBox (Get-Loc $a['note']))) }
            if (-not $alts) { [void]$U.AltList.Items.Add($box); continue }
            $ic = New-Object Windows.Controls.ItemsControl
            $ic.ItemTemplate = $script:ItemTemplate; $ic.ItemsPanel = $script:ItemPanel; $ic.Focusable = $false
            $ic.ItemsSource = [ProgramItem[]]@(Get-SortedItems $alts)
            [void]$box.Children.Add($ic)
            [void]$U.AltList.Items.Add($box)
        }
        return
    } elseif ($script:View -eq 'extensions') {
        $U.PageTitle.Text = T 'extensions'; $U.PageDesc.Text = T 'extDesc'
        foreach ($x in $Catalog['extensions']) {
            $b = New-Object Windows.Controls.Border; $b.CornerRadius = 10; $b.Padding = 14; $b.Margin = '0,0,14,10'; $b.BorderThickness = 1
            $b.SetResourceReference([Windows.Controls.Border]::BackgroundProperty, 'Surface')
            $b.SetResourceReference([Windows.Controls.Border]::BorderBrushProperty, 'Line')
            $dp = New-Object Windows.Controls.DockPanel
            $btns = New-Object Windows.Controls.StackPanel; $btns.Orientation = 'Horizontal'
            [Windows.Controls.DockPanel]::SetDock($btns, 'Right')
            foreach ($store in 'firefox', 'chrome') {
                if (-not $x[$store]) { continue }
                $btn = New-Object Windows.Controls.Button; $btn.Style = $Win.Resources['Btn']; $btn.Content = T $store; $btn.Tag = [string]$x[$store]
                $btn.add_Click({ param($s) Start-Process explorer.exe $s.Tag })
                [void]$btns.Children.Add($btn)
            }
            [void]$dp.Children.Add($btns)
            $txt = New-Object Windows.Controls.StackPanel
            [void]$txt.Children.Add((New-TextBlock "$($x['name'])  ·  $($x['license'])" 15 'SemiBold'))
            [void]$txt.Children.Add((New-TextBlock ([string]$x[$script:L]) 13 'Normal' 'SubText'))
            [void]$dp.Children.Add($txt)
            $b.Child = $dp
            [void]$U.ExtList.Items.Add($b)
        }
        return
    }
    $before = @($list).Count
    if ($U.OssOnly.IsChecked -and -not $inBag) { $list = @($list | Where-Object IsOss) }
    if ($U.HideInstalled.IsChecked -and $U.HideInstalled.Visibility -eq 'Visible') { $list = @($list | Where-Object { -not $_.Installed }) }
    # @( ) around the whole expression: an 'if' hands back a single item, not a list of one, and ItemsSource needs a list.
    $sorted = @(if ($ranked) { $list } else { Get-SortedItems $list })
    $U.Cards.ItemsSource = [ProgramItem[]]$sorted
    $script:VisibleItems = $sorted
    if ($q) { $U.PageDesc.Text = if ($sorted) { (T 'resultsDesc') -f $sorted.Count } else { '' } }
    $U.EmptyText.Text = T $(if ($before) { 'emptyFilter' } elseif ($q) { 'emptySearch' } elseif ($script:View -eq 'favorites') { 'favEmpty' } elseif ($script:View -eq 'selected') { 'emptyBag' } else { 'empty' })
    $U.EmptyText.Visibility = if ($sorted.Count -or $U.NoteList.Items.Count) { 'Collapsed' } else { 'Visible' }
    Update-PageButton
}

function Set-Selected($list, [bool]$On) {
    foreach ($it in $list) { if ($it.IsSelected -ne $On) { $it.IsSelected = $On; $it.Raise() } }
    Update-Footer
}

# The programs drawn in the bag, newest first: as many as there is room for, and a count of the others.
$script:BagOrder = New-Object System.Collections.Generic.List[string]
$script:BagShown = New-Object System.Collections.ObjectModel.ObservableCollection[ProgramItem]
function Update-BagIcons {
    $room = [Math]::Max(1, [Math]::Floor(($U.BagRoom.ActualWidth - 44) / 46))
    $want = @($script:BagOrder | Select-Object -First $room | ForEach-Object { $ById[$_] })
    for ($i = $script:BagShown.Count - 1; $i -ge 0; $i--) { if ($want -notcontains $script:BagShown[$i]) { $script:BagShown.RemoveAt($i) } }
    for ($i = 0; $i -lt $want.Count; $i++) {
        if ($i -lt $script:BagShown.Count -and [object]::ReferenceEquals($script:BagShown[$i], $want[$i])) { continue }
        [void]$script:BagShown.Remove($want[$i]); $script:BagShown.Insert($i, $want[$i])
    }
    $more = $script:BagOrder.Count - $want.Count
    $U.BagMore.Text = if ($more -gt 0) { [string][char]0x200E + "+$more" } else { '' }
}

function Update-Footer {
    $sel = @($Items | Where-Object IsSelected)
    $ids = @{}; foreach ($it in $sel) { $ids[$it.Id] = $true }
    [void]$script:BagOrder.RemoveAll([Predicate[string]]{ param($id) -not $ids.ContainsKey($id) })
    foreach ($it in $sel) { if (-not $script:BagOrder.Contains($it.Id)) { $script:BagOrder.Insert(0, $it.Id) } }
    Update-BagIcons
    $any = [bool]$sel.Count
    $U.BtnInstall.IsEnabled = $any; $U.BtnSave.IsEnabled = $any; $U.BtnClear.Visibility = if ($any) { 'Visible' } else { 'Collapsed' }
    $script:SpaceLow = $false
    if ($any) {
        $sum = [double](($sel | Measure-Object Size -Sum).Sum)
        $U.SelText.Text = (T 'selected') -f $sel.Count
        # Space counter: installed programs take roughly 2.5x their setup file.
        $script:SpaceNeed = $sum * 2.5
        $script:SpaceFree = try { [double]([IO.DriveInfo]::new($env:SystemDrive)).AvailableFreeSpace } catch { 0 }
        $script:SpaceLow = $script:SpaceFree -gt 0 -and $script:SpaceNeed -gt ($script:SpaceFree - 2GB)
        $U.SpaceText.Text = if (-not $sum) { T 'bagShow' } elseif ($script:SpaceLow) { (T 'spaceLowShort') -f $env:SystemDrive } else { (T 'spaceShort') -f (Format-Size $script:SpaceNeed) }   # no sizes in the small edition
        $U.BtnBag.ToolTip = if ($sum) { (T $(if ($script:SpaceLow) { 'spaceLow' } else { 'space' })) -f (Format-Size $script:SpaceNeed), $env:SystemDrive, (Format-Size $script:SpaceFree) } else { T 'bagShow' }
    } else { $U.SelText.Text = T 'bagEmpty'; $U.SpaceText.Text = T 'bagHint'; $U.BtnBag.ToolTip = $null }
    $U.SpaceText.SetResourceReference([Windows.Controls.TextBlock]::ForegroundProperty, $(if ($script:SpaceLow) { 'Go' } else { 'BagSub' }))
    if ($U.Home.Visibility -eq 'Visible') { Update-Kits }
    Update-PageButton
}

function Update-Language {
    $Win.FlowDirection = if ($script:L -eq 'ar') { 'RightToLeft' } else { 'LeftToRight' }
    $U.AppTitle.Text = T 'title'; $U.SearchHint.Text = T 'search'
    $U.BtnLang.Content = T 'lang'; $U.BtnTheme.ToolTip = T 'themeTip'; $U.BtnDocs.ToolTip = T 'docs'; $U.SearchClear.ToolTip = T 'searchClear'
    $U.OssOnly.Content = T 'ossOnly'; $U.HideInstalled.Content = T 'hideInst'; $U.ModeCards.ToolTip = T 'modeCards'; $U.ModeList.ToolTip = T 'modeList'
    $U.BtnInstall.Content = T 'install'; $U.BtnSave.Content = New-GlyphText 'saved' (T 'save'); $U.BtnSave.ToolTip = T 'saveTip'; $U.BtnClear.ToolTip = T 'clear'
    # Buttons that show only an icon still say their name to a screen reader.
    foreach ($k in 'BtnTheme', 'BtnDocs', 'SearchClear', 'ModeCards', 'ModeList', 'BtnClear') { [Windows.Automation.AutomationProperties]::SetName($U[$k], [string]$U[$k].ToolTip) }
    [Windows.Automation.AutomationProperties]::SetName($U.Search, (T 'search'))
    $Win.Title = "$(T 'title') — $([char]0x200E)$($Catalog['release'])"
    $onDisc = if ($script:Medium -eq 'online') { $Items.Count } else { @($Items | Where-Object OnDisc).Count }
    $U.StatusText.Text = ((T 'status') -f $onDisc, @($Items | Where-Object Installed).Count, $Catalog['release']) + $(if ($Screenshot) { '' } else { "$(if (-not $IsAdmin) { T 'notAdmin' })$(if (-not $script:DiscProtected) { T 'writable' })" })
    $U.StatusText.Text = $U.StatusText.Text.Replace(' · ', "`n")   # one fact on a line
    Update-ItemTexts; Update-Nav; Update-Footer; Show-View
    if ($U.Details.Visibility -eq 'Visible' -and $script:DetItem) { Show-Details $script:DetItem -NoAnim }
    if ($U.Wizard.Visibility -eq 'Visible') { Show-WizardStep }
}

function Update-FromDisc {
    # Saved to the folder this window runs from: the catalog there is new, and older packages are gone.
    try { $script:Catalog = Read-FtCatalog $DiscRoot } catch { return }
    $script:Medium = [string]$Catalog['medium']
    foreach ($p in $Catalog['programs']) { if ($ById[$p['id']]) { Set-ItemFiles $ById[$p['id']] $p } }
    Update-Language
}

# ------------------------------------------------------------------ favorites + details panel
function Switch-Favorite($it) {
    Set-ItemFavorite $it (-not $it.IsFavorite)
    $it.FavTip = if ($it.IsFavorite) { T 'favRemove' } else { T 'favAdd' }
    $it.Raise()
    $script:Settings.favorites = @($Items | Where-Object IsFavorite | ForEach-Object Id)
    Save-Settings
    $f = $script:NavItems | Where-Object Key -eq 'favorites'
    if ($f) { $n = @($script:Settings.favorites).Count; $f.Count = if ($n) { $n } else { '' }; $U.Nav.Items.Refresh() }
    if ($script:View -eq 'favorites' -and -not $U.Search.Text) { Show-View }
    if ($U.Details.Visibility -eq 'Visible' -and $script:DetItem -eq $it) { Update-DetailButtons }
}

function Add-DetRow([string]$label, [string]$value) {
    if (-not $value) { return }
    $r = $U.DetRows.RowDefinitions.Count
    $U.DetRows.RowDefinitions.Add((New-Object Windows.Controls.RowDefinition))
    $a = New-TextBlock $label 13 'SemiBold' 'SubText'; $a.Margin = '0,0,18,8'; $a.TextWrapping = 'NoWrap'
    $b = New-TextBlock $value 13; $b.Margin = '0,0,0,8'
    [Windows.Controls.Grid]::SetRow($a, $r); [Windows.Controls.Grid]::SetRow($b, $r); [Windows.Controls.Grid]::SetColumn($b, 1)
    [void]$U.DetRows.Children.Add($a); [void]$U.DetRows.Children.Add($b)
}

function Update-DetailButtons {
    $it = $script:DetItem
    $U.DetSelect.Content = if ($it.IsSelected) { T 'detUnselect' } else { T 'detSelect' }
    $U.DetFav.Content = if ($it.IsFavorite) { New-GlyphText 'starOn' (T 'favRemove') } else { New-GlyphText 'starOff' (T 'favAdd') }
}

function Show-Details($it, [switch]$NoAnim) {
    $script:DetItem = $it; $p = $it.Data
    $U.SuggestPop.IsOpen = $false
    $U.DetName.Text = $it.Name; $U.DetDesc.Text = $it.Desc
    $U.DetAvatar.Background = [Windows.Media.BrushConverter]::new().ConvertFromString($it.AvatarColor); $U.DetLetter.Text = $it.Letter
    if ($it.IconPath) { $U.DetIcon.Source = New-Object Windows.Media.Imaging.BitmapImage (New-Object Uri $it.IconPath); $U.DetIconBox.Visibility = 'Visible' }
    else { $U.DetIconBox.Visibility = 'Collapsed' }
    $U.DetWhatLabel.Text = T 'tipWhat'; $U.DetWhat.Text = $it.TipWhat
    $U.DetUseLabel.Text = T 'tipUse'; $U.DetUse.Text = $it.TipUse
    $useVis = if ($it.TipUse) { 'Visible' } else { 'Collapsed' }; $U.DetUseLabel.Visibility = $useVis; $U.DetUse.Visibility = $useVis
    $note = if ($p['notes']) { Get-Loc $p['notes'] } else { '' }
    $U.DetNote.Text = $note; $U.DetNoteBox.Visibility = if ($note) { 'Visible' } else { 'Collapsed' }
    $U.DetRows.Children.Clear(); $U.DetRows.RowDefinitions.Clear()
    $lrm = [string][char]0x200E
    Add-DetRow (T 'detVersion') $(if ($it.DiscVersion) { $lrm + $it.DiscVersion + $lrm })
    Add-DetRow (T 'detSize') (Format-Size $it.Size)
    Add-DetRow (T 'detLicense') ("$($it.LicenseLabel) ($lrm$($p['license'])$lrm)")
    Add-DetRow (T 'detStatus') $(if ($it.Installed) { (T 'detInstalled') -f ($lrm + $it.InstalledVersion + $lrm) } else { T 'detNotInstalled' })
    Add-DetRow (T 'detSource') $(if ($it.OnDisc) { T 'detOnDisc' } elseif (Get-FtWingetId $p) { T 'notOnDisc' } else { T 'opensSite' })
    if ($it.CanRun) { Add-DetRow (T 'detRunLabel') (T 'detPortable') }
    $pageNames = @($Catalog['pages'] | Where-Object { $it.Pages -contains $_['id'] } | ForEach-Object { Get-Loc $_['title'] })
    Add-DetRow (T 'detPages') ($pageNames -join (T 'sep'))
    Update-DetailButtons
    $U.DetRun.Content = New-GlyphText 'play' (T 'run'); $U.DetRun.Visibility = if ($it.CanRun) { 'Visible' } else { 'Collapsed' }
    $U.DetSite.Content = New-GlyphText 'globe' (T 'detSite'); $U.DetSite.Visibility = if ($p['homepage']) { 'Visible' } else { 'Collapsed' }
    $U.DetClose.ToolTip = T 'detClose'
    $U.Details.Visibility = 'Visible'
    if (-not $NoAnim) {
        Start-Anim $U.DetShade ([Windows.UIElement]::OpacityProperty) 0 1 200
        Start-Anim $U.DetPanel ([Windows.UIElement]::OpacityProperty) 0 1 220
        Start-Anim $U.DetShift ([Windows.Media.TranslateTransform]::XProperty) 60 0 280
    }
}
function Close-Details { $U.Details.Visibility = 'Collapsed' }

# ------------------------------------------------------------------ wizard: three questions fill the bag
# Who the PC is for (pre-ticks the uses), what it is used for (each use = a short hand-picked list), preferences.
$WizRoles = [ordered]@{
    home = @('rHome', @('officeW', 'web', 'watch', 'learn')); student = @('rStudent', @('officeW', 'web', 'learn', 'watch'))
    office = @('rOffice', @('officeW', 'web', 'safe', 'backup')); dev = @('rDev', @('code', 'web', 'officeW'))
    design = @('rDesign', @('design', 'create', 'watch')); eng = @('rEng', @('eng', 'officeW', 'web')); tech = @('rTech', @('fix', 'backup', 'safe', 'phone'))
}
$WizUses = [ordered]@{
    officeW = @('uOfficeW', 'TheDocumentFoundation.LibreOffice', 'SumatraPDF.SumatraPDF', 'geeksoftwareGmbH.PDF24Creator', 'Obsidian.Obsidian', 'JGraph.Draw', 'Greenshot.Greenshot')
    web = @('uWeb', 'Mozilla.Firefox', 'Google.Chrome', 'Telegram.TelegramDesktop', 'SoftDeluxe.FreeDownloadManager', 'qBittorrent.qBittorrent', 'Zoom.Zoom')
    watch = @('uWatch', 'VideoLAN.VLC', 'CodecGuide.K-LiteCodecPack.Standard', 'PeterPawlowski.foobar2000')
    create = @('uCreate', 'OBSProject.OBSStudio', 'KDE.Kdenlive', 'Audacity.Audacity', 'HandBrake.HandBrake', 'ShareX.ShareX')
    design = @('uDesign', 'GIMP.GIMP.3', 'KDE.Krita', 'Inkscape.Inkscape', 'dotPDN.PaintDotNet', 'Canva.Affinity', 'BlenderFoundation.Blender')
    code = @('uCode', 'Microsoft.VisualStudioCode', 'Git.Git', 'Python.Python.3.14', 'OpenJS.NodeJS.LTS', 'Microsoft.WindowsTerminal', 'Notepad++.Notepad++')
    games = @('uGames', 'Valve.Steam', 'HeroicGamesLauncher.HeroicGamesLauncher', 'Playnite.Playnite', 'Microsoft.DirectX', 'Guru3D.Afterburner')
    learn = @('uLearn', 'KDE.GCompris', 'scratch', 'GeoGebra.Classic', 'Anki.Anki', 'NewBreedSoftware.TuxPaint', 'FelipeEFdeCastro.Klavaro')
    safe = @('uSafe', 'KeePassXCTeam.KeePassXC', 'Bitwarden.Bitwarden', 'IDRIX.VeraCrypt', 'OO-Software.ShutUp10')
    backup = @('uBackup', 'Veeam.VeeamAgent', 'freefilesync', 'Piriform.Recuva')
    ai = @('uAi', 'Jan.Jan', 'Ollama.Ollama', 'ChidiWilliams.Buzz', 'Upscayl.Upscayl')
    phone = @('uPhone', 'LocalSend.LocalSend', 'Genymobile.scrcpy', 'KDE.KDEConnect')
    eng = @('uEng', 'FreeCAD.FreeCAD', 'LibreCAD.LibreCAD', 'KiCad.KiCad', 'GNU.Octave', 'AnalogDevices.LTspice', 'Google.EarthPro')
    fix = @('uFix', 'CPUID.CPU-Z', 'CrystalDewWorld.CrystalDiskInfo', 'REALiX.HWiNFO', 'Microsoft.Sysinternals.Suite', 'Rufus.Rufus', 'Ventoy.Ventoy', 'BleachBit.BleachBit')
}
$WizEssentials = 'Microsoft.VCRedist.2015+.x64', 'Microsoft.VCRedist.2015+.x86', 'Microsoft.DotNet.DesktopRuntime.8', 'Microsoft.DotNet.DesktopRuntime.10',
'7zip.7zip', 'voidtools.Everything', 'Microsoft.PowerToys', 'Notepad++.Notepad++'

function Get-WizardPicks {
    $w = $script:Wiz
    $ids = @(); if ($w.ess) { $ids += $WizEssentials }
    foreach ($k in $w.uses) { $ids += @($WizUses[$k] | Select-Object -Skip 1) }
    $seen = @{}
    foreach ($id in $ids) {
        $it = $ById[$id]
        if (-not $it -or $seen[$id] -or -not ($it.OnDisc -or ($script:Medium -eq 'online' -and (Get-FtWingetId $it.Data)))) { continue }
        if ($w.oss -and -not $it.IsOss) { continue }
        if ($w.skipInst -and $it.Installed) { continue }
        $seen[$id] = $true; $it
    }
}

function New-Chip([string]$glyph, [bool]$on, $tag) {
    $c = New-Object Windows.Controls.Primitives.ToggleButton
    $c.Style = $Win.Resources['Chip']; $c.Content = New-GlyphText $glyph (T $glyph); $c.IsChecked = $on; $c.Tag = $tag
    $c
}

function Show-WizardStep {
    $w = $script:Wiz
    $U.WChips.Children.Clear(); $U.WOpts.Children.Clear(); $U.WDots.Children.Clear()
    foreach ($i in 1..3) {
        $d = New-Object Windows.Shapes.Rectangle; $d.Height = 6; $d.RadiusX = 3; $d.RadiusY = 3; $d.Margin = '0,0,6,0'
        $d.Width = if ($i -eq $w.step) { 34 } else { 14 }
        $d.SetResourceReference([Windows.Shapes.Shape]::FillProperty, $(if ($i -le $w.step) { 'Accent' } else { 'Line' }))
        [void]$U.WDots.Children.Add($d)
    }
    $U.WStep.Text = (T 'wStep') -f $w.step
    $U.WTitle.Text = T "w$($w.step)Title"; $U.WSub.Text = T "w$($w.step)Sub"
    $U.WSkip.Content = T 'wSkip'; $U.WBack.Content = T 'wBack'
    $U.WBack.Visibility = if ($w.step -gt 1) { 'Visible' } else { 'Hidden' }
    $U.WNext.Content = if ($w.step -lt 3) { T 'wNext' } else { T 'wFinish' }
    $U.WChips.Visibility = 'Visible'; $U.WOpts.Visibility = 'Collapsed'; $U.WSumBox.Visibility = 'Collapsed'
    if ($w.step -eq 1) {
        foreach ($k in $WizRoles.Keys) {
            $c = New-Chip $WizRoles[$k][0] ($w.role -eq $k) $k
            $c.add_Click({ param($s) $script:Wiz.role = $s.Tag; $script:Wiz.uses = @($WizRoles[$s.Tag][1]); Show-WizardStep })
            [void]$U.WChips.Children.Add($c)
        }
    } elseif ($w.step -eq 2) {
        foreach ($k in $WizUses.Keys) {
            $c = New-Chip $WizUses[$k][0] ($w.uses -contains $k) $k
            $c.add_Click({ param($s) if ($s.IsChecked) { $script:Wiz.uses = @($script:Wiz.uses) + $s.Tag } else { $script:Wiz.uses = @($script:Wiz.uses | Where-Object { $_ -ne $s.Tag }) } })
            [void]$U.WChips.Children.Add($c)
        }
    } else {
        $U.WChips.Visibility = 'Collapsed'; $U.WOpts.Visibility = 'Visible'; $U.WSumBox.Visibility = 'Visible'
        foreach ($o in @(@('ess', 'wEss'), @('oss', 'wOss'), @('skipInst', 'wSkipInst'), @('replace', 'wReplace'))) {
            $cb = New-Object Windows.Controls.CheckBox; $cb.Content = T $o[1]; $cb.IsChecked = [bool]$w[$o[0]]; $cb.Tag = $o[0]
            $cb.Margin = '0,0,0,10'; $cb.FontSize = 14; $cb.SetResourceReference([Windows.Controls.Control]::ForegroundProperty, 'Text')
            $cb.add_Click({ param($s) $script:Wiz[$s.Tag] = [bool]$s.IsChecked; Update-WizardSummary })
            [void]$U.WOpts.Children.Add($cb)
        }
        Update-WizardSummary
    }
    Start-Anim $U.WizCard.RenderTransform ([Windows.Media.TranslateTransform]::XProperty) 24 0 240
}

function Update-WizardSummary {
    $picks = @(Get-WizardPicks)
    $U.WSummary.Text = ((T 'wSummary') -f $picks.Count, (Format-Size (($picks | Measure-Object Size -Sum).Sum))).Replace(' ()', '')
}

function Show-Wizard([int]$Step = 1) {
    if (-not $script:Wiz) { $script:Wiz = @{ step = 1; role = 'home'; uses = @($WizRoles['home'][1]); ess = $true; oss = $false; skipInst = $true; replace = $true } }
    $script:Wiz.step = $Step
    $U.Wizard.Visibility = 'Visible'
    Start-Anim $U.Wizard ([Windows.UIElement]::OpacityProperty) 0 1 220
    Show-WizardStep
}

function Close-Wizard([bool]$Apply) {
    if ($Apply) {
        $picks = @(Get-WizardPicks)
        if ($script:Wiz.replace) { Set-Selected $Items $false }
        Set-Selected $picks $true
        Open-View 'selected'
    }
    $U.Wizard.Visibility = 'Collapsed'
}

# ------------------------------------------------------------------ search suggestions
function Update-Suggest {
    $q = $U.Search.Text.Trim()
    $top = @($script:LastResults | Select-Object -First 6)
    if (-not $q -or -not $top -or -not $U.Search.IsKeyboardFocusWithin) { $U.SuggestPop.IsOpen = $false; return }
    $U.SuggestList.ItemsSource = [ProgramItem[]]$top
    $U.SuggestPop.IsOpen = $true
}

function Select-Profile($pr) { Set-Selected (Get-ProfileItems $pr) $true }

# ------------------------------------------------------------------ overlay + background work
function Format-Span([TimeSpan]$ts) {
    $lrm = [string][char]0x200E
    $lrm + $(if ($ts.TotalHours -ge 1) { $ts.ToString('h\:mm\:ss') } else { $ts.ToString('m\:ss') }) + $lrm
}

# A Windows notification when a long install finishes (the window may be behind others by then).
function Show-Toast([string]$title, [string]$text) {
    if ($Screenshot) { return }
    try { [System.Media.SystemSounds]::Asterisk.Play() } catch { }
    try {
        Add-Type -AssemblyName System.Windows.Forms, System.Drawing
        if ($script:ToastIcon) { $script:ToastIcon.Dispose() }
        $script:ToastIcon = New-Object System.Windows.Forms.NotifyIcon
        $script:ToastIcon.Icon = New-Object System.Drawing.Icon (Join-Path $AppDir 'icon.ico')
        $script:ToastIcon.Text = T 'title'; $script:ToastIcon.Visible = $true
        $script:ToastIcon.ShowBalloonTip(10000, $title, $text, [System.Windows.Forms.ToolTipIcon]::Info)
    } catch { }
}

function Show-Overlay([string]$title, [string]$sub) {
    $U.OvEta.Visibility = 'Collapsed'
    $U.OvTitle.Text = $title; $U.OvSub.Text = $sub; $U.OvList.ItemsSource = $null
    $U.OvProgress.Value = 0; $U.OvProgress.IsIndeterminate = $false; $U.OvProgress.Visibility = 'Visible'
    $U.OvAction.Visibility = 'Collapsed'; $U.OvClose.Content = T 'close'; $U.OvLog.Content = T 'openLog'
    $U.OvLog.Visibility = if ($script:LogPath) { 'Visible' } else { 'Collapsed' }
    $U.Overlay.Visibility = 'Visible'
}

function Start-Background([scriptblock]$Work, $Sync) {
    $rs = [runspacefactory]::CreateRunspace(); $rs.ApartmentState = 'MTA'; $rs.Open()
    $rs.SessionStateProxy.SetVariable('sync', $Sync)
    $ps = [powershell]::Create(); $ps.Runspace = $rs
    [void]$ps.AddScript($Work.ToString())
    $Sync.handle = $ps.BeginInvoke(); $Sync.ps = $ps
}

function Start-InstallQueue($programItems) {
    $script:LogPath = Join-Path $LogDir ('install-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.log')
    Write-FtLog $script:LogPath "Free Toolkit $($Catalog['release']) from $DiscRoot  DryRun=$DryRun"
    $ordered = Resolve-FtQueue @($programItems | ForEach-Object { $_.Data }) $Catalog['programs'] $script:Apps
    $queue = New-Object System.Collections.ObjectModel.ObservableCollection[QueueItem]
    foreach ($p in $ordered) {
        $q = New-QueueRow ([string][char]0x200E + $p['name'] + [char]0x200E) (T 'waiting') -Program $p
        if ($p['requiredBy']) { $q.Detail = (T 'requiredBy') -f (@($p['requiredBy']) -join (T 'sep')) }
        elseif ($p['install'] -and $p['install']['interactive']) { $q.Detail = T 'interactive' }
        $queue.Add($q)
    }
    Show-Overlay (T 'qTitle') ((T 'qSub') -f 0, $queue.Count)
    $U.OvList.ItemsSource = $queue; $U.OvClose.IsEnabled = $false
    $script:QueueStart = [DateTime]::Now; $U.OvEta.Visibility = 'Visible'; $U.OvEta.Text = ''
    $Win.TaskbarItemInfo.ProgressState = 'Normal'; $Win.TaskbarItemInfo.ProgressValue = 0
    $labels = @{}; foreach ($k in 'running', 'ok', 'failed', 'already', 'reboot', 'online', 'opened', 'needsNet') { $labels[$k] = T $k }
    $sync = [hashtable]::Synchronized(@{ queue = @($queue); disc = $DiscRoot; log = $script:LogPath; engine = (Join-Path $AppDir 'Engine.ps1')
            dry = [bool]$DryRun; labels = $labels; done = 0; finished = $false; results = @{} })
    $script:Job = $sync
    Start-Background {
        . $sync.engine
        $online = Test-FtInternet
        Write-FtLog $sync.log "Internet: $online"
        $colors = @{ ok = '#1E9E58'; reboot = '#1E9E58'; already = '#1E9E58'; online = '#1E9E58'; failed = '#C2372F'; opened = '#A86400'; needsNet = '#A86400' }
        foreach ($q in $sync.queue) {
            $q.IsRunning = $true; $q.RunningVisibility = 'Visible'; $q.Status = $sync.labels.running; $q.Changed = $true
            $r = Install-FtProgram $q.Program $sync.disc $sync.log -DryRun:$sync.dry -AllowOnline:$online
            $q.IsRunning = $false; $q.RunningVisibility = 'Collapsed'
            $q.Status = $sync.labels[$r.status]; $q.StatusColor = $colors[$r.status]
            if ($r.status -in 'failed', 'opened', 'online', 'needsNet' -or $sync.dry) { $q.Detail = $r.message }
            $q.Changed = $true
            $sync.results[$q.Program['id']] = $r.status
            $sync.done++
        }
        Write-FtLog $sync.log 'Queue finished'
        $sync.finished = $true
    } $sync
    $script:Timer.Start()
}

# Asks where to save, and checks the place. Returns the folder, or nothing.
function Select-SaveFolder($programItems) {
    Add-Type -AssemblyName System.Windows.Forms
    $dlg = New-Object System.Windows.Forms.FolderBrowserDialog
    $dlg.Description = T 'savePick'; $dlg.ShowNewFolderButton = $true
    $usb = [IO.DriveInfo]::GetDrives() | Where-Object { $_.DriveType -eq 'Removable' -and $_.IsReady } | Select-Object -First 1
    if ($usb) { $dlg.SelectedPath = $usb.RootDirectory.FullName }
    try { if ($dlg.ShowDialog() -ne 'OK') { return } ; $folder = $dlg.SelectedPath } finally { $dlg.Dispose() }
    $needNet = @($programItems | Where-Object { -not $_.OnDisc -and (Get-FtWingetId $_.Data) })
    $to = Resolve-FtSaveTarget $folder $DiscRoot
    $stop = if ($to.error) { T ('save' + $to.error) } elseif (($needNet -or $to.same) -and -not (Test-FtInternet)) { T 'saveOffline' } elseif ($needNet -and -not (Get-FtWinget)) { T 'uNoWinget' }
    if ($stop) { [void][Windows.MessageBox]::Show($Win, $stop, (T 'title'), 'OK', 'Warning'); return }
    $free = try { Format-Size ([double]([IO.DriveInfo]::new([IO.Path]::GetPathRoot($to.path))).AvailableFreeSpace) } catch { '?' }
    $lrm = [string][char]0x200E
    if ([Windows.MessageBox]::Show($Win, ((T 'saveAsk') -f @($programItems).Count, ($lrm + $to.path + $lrm), $free), (T 'title'), 'OKCancel', 'Question') -eq 'OK') { $to.path }
}

function Start-SaveQueue($programItems, [string]$Target) {
    $script:LogPath = Join-Path $LogDir ('save-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.log')
    Write-FtLog $script:LogPath "Free Toolkit $($Catalog['release']) from $DiscRoot, saving to $Target"
    $ordered = @(Resolve-FtQueue @($programItems | ForEach-Object { $_.Data }) $Catalog['programs'] $null)
    $queue = New-Object System.Collections.ObjectModel.ObservableCollection[QueueItem]
    foreach ($p in $ordered) {
        $q = New-QueueRow ([string][char]0x200E + $p['name'] + [char]0x200E) (T 'waiting') -Program $p
        if ($p['requiredBy']) { $q.Detail = (T 'requiredBy') -f (@($p['requiredBy']) -join (T 'sep')) }
        $queue.Add($q)
    }
    Show-Overlay (T 'sTitle') ((T 'sSub') -f 0, $queue.Count)
    $U.OvList.ItemsSource = $queue; $U.OvClose.Content = T 'sStop'
    $script:QueueStart = [DateTime]::Now; $U.OvEta.Visibility = 'Visible'; $U.OvEta.Text = ''
    $Win.TaskbarItemInfo.ProgressState = 'Normal'; $Win.TaskbarItemInfo.ProgressValue = 0
    $labels = @{}; foreach ($k in 'saving', 'saved', 'kept', 'partial', 'site', 'failed', 'with', 'sep') { $labels[$k] = T $k }
    $sync = [hashtable]::Synchronized(@{ kind = 'save'; queue = @($queue); catalog = $Catalog; disc = $DiscRoot; target = $Target; log = $script:LogPath; engine = (Join-Path $AppDir 'Engine.ps1')
            labels = $labels; done = 0; checkN = 0; checkOf = 0; stop = $false; finished = $false; results = @(); result = $null; error = $null })
    $script:Job = $sync
    Start-Background {
        . $sync.engine
        $colors = @{ saved = '#1E9E58'; kept = '#1E9E58'; partial = '#A86400'; site = '#A86400'; failed = '#C2372F' }
        try {
            $sync.result = Save-FtSelection @($sync.queue | ForEach-Object { $_.Program }) $sync.catalog $sync.disc $sync.target $sync.log {
                param($i) $q = $sync.queue[$i]; $q.IsRunning = $true; $q.RunningVisibility = 'Visible'; $q.Status = $sync.labels.saving; $q.Changed = $true
            } {
                param($i, $r)
                $q = $sync.queue[$i]; $q.IsRunning = $false; $q.RunningVisibility = 'Collapsed'; $q.Status = $sync.labels[$r.status]; $q.StatusColor = $colors[$r.status]
                $d = @(if ($r.status -ne 'site' -and $r.message) { [string][char]0x200E + $r.message + [char]0x200E }) + @(if ($r.with) { $sync.labels.with -f (@($r.with) -join $sync.labels.sep) })
                $q.Detail = $d -join ' · '; $q.Changed = $true
                $sync.results += $r.status; $sync.done++
            } { param($n, $of) $sync.checkN = $n; $sync.checkOf = $of } { $sync.stop }
        } catch { $sync.error = $_.Exception.Message; Write-FtLog $sync.log "FAILED: $($sync.error)" }
        $sync.finished = $true
    } $sync
    $script:Timer.Start()
}

$script:Timer = New-Object Windows.Threading.DispatcherTimer
$script:Timer.Interval = [TimeSpan]::FromMilliseconds(300)
$script:Timer.add_Tick({
        $j = $script:Job
        if (-not $j) { $script:Timer.Stop(); return }
        $ended = [bool]$j.finished   # read before the rows: a row changed after this is raised by the next tick
        foreach ($q in $j.queue) { if ($q.Changed) { $q.Changed = $false; $q.Raise() } }
        if ($j.kind -eq 'run') {
            if ($j.finished) {
                $script:Timer.Stop(); $U.OvClose.IsEnabled = $true
                if ($j.error) { $U.OvProgress.Visibility = 'Collapsed'; $U.OvSub.Text = (T 'runFailed') -f $j.error }
                else {
                    # Terminals keep using their folder after the program list closes: don't clean those up on exit.
                    if ($j.result.mode -eq 'console') { $script:KeepRunDirs += $j.result.dir }
                    $U.Overlay.Visibility = 'Collapsed'
                }
            }
            return
        }
        if ($j.kind -eq 'verify') {
            if ($j.total) { $U.OvProgress.Maximum = $j.total; $U.OvProgress.Value = $j.i; $U.OvSub.Text = (T 'vSub') -f $j.i, $j.total }
            if ($j.finished) {
                $script:Timer.Stop(); $U.OvClose.IsEnabled = $true
                $r = $j.result
                $bad = @($r.bad) + @($r.missing)
                if ($bad.Count -eq 0) { $U.OvSub.Text = (T 'vOk') -f $r.ok }
                else { $U.OvSub.Text = (T 'vBad') -f $bad.Count; $U.OvList.ItemsSource = [QueueItem[]]@($bad | ForEach-Object { New-QueueRow $_ '✗' -Color '#C2372F' }) }
            }
            return
        }
        if ($j.kind -eq 'save') {
            $total = @($j.queue).Count; $el = [DateTime]::Now - $script:QueueStart
            if ($j.checkOf) {
                $U.OvProgress.Maximum = $j.checkOf; $U.OvProgress.Value = $j.checkN; $U.OvSub.Text = (T 'sCheck') -f $j.checkN, $j.checkOf
                if (-not $ended) { $U.OvClose.IsEnabled = $false }
            } else {
                $U.OvProgress.Maximum = [Math]::Max(1, $total); $U.OvProgress.Value = $j.done
                $U.OvSub.Text = if ($j.stop) { T 'sStopping' } else { (T 'sSub') -f $j.done, $total }
                $Win.TaskbarItemInfo.ProgressValue = $j.done / [Math]::Max(1, $total)
            }
            $left = if ($j.done -gt 0) { Format-Span ([TimeSpan]::FromSeconds($el.TotalSeconds / $j.done * ($total - $j.done))) } else { '…' }
            $U.OvEta.Text = (T 'eta') -f (Format-Span $el), $left
            if ($ended) {
                $script:Timer.Stop(); $U.OvClose.IsEnabled = $true; $U.OvClose.Content = T 'close'; $U.OvEta.Visibility = 'Collapsed'
                if ($j.target.TrimEnd('\') -eq $DiscRoot.TrimEnd('\')) { Update-FromDisc }
                $v = @($j.results); $count = { param($k) @($v | Where-Object { $_ -in $k }).Count }
                $failN = & $count 'failed'
                if ($j.error) { $txt = (T 'sError') -f $j.error; $failN = 1 }
                else {
                    $txt = (T $(if ($j.result.stopped) { 'sStopped' } else { 'sDone' })) -f (& $count 'saved', 'partial'), (& $count 'kept'), $failN, (& $count 'site')
                    $bad = @($j.result.damaged)
                    if ($bad) {
                        $failN = 1; $txt += "`n" + ((T 'sDamaged') -f $bad.Count)
                        $U.OvList.ItemsSource = [QueueItem[]]@($bad | ForEach-Object { New-QueueRow $_ '✗' -Color '#C2372F' })
                    } else { $txt += "`n" + (T 'sHow') }
                    $U.OvAction.Content = T 'sOpen'; $U.OvAction.Tag = [string]$j.target; $U.OvAction.Visibility = 'Visible'
                }
                $U.OvSub.Text = $txt
                $Win.TaskbarItemInfo.ProgressState = if ($failN) { 'Error' } else { 'None' }
                Show-Toast (T 'sTitle') $txt
            }
            return
        }
        $total = @($j.queue).Count
        $U.OvProgress.Maximum = [Math]::Max(1, $total); $U.OvProgress.Value = $j.done
        $U.OvSub.Text = (T 'qSub') -f $j.done, $total
        # Elapsed / remaining (average time per finished program) and progress on the taskbar button.
        $el = [DateTime]::Now - $script:QueueStart
        $left = if ($j.done -gt 0) { Format-Span ([TimeSpan]::FromSeconds($el.TotalSeconds / $j.done * ($total - $j.done))) } else { '…' }
        $U.OvEta.Text = (T 'eta') -f (Format-Span $el), $left
        $Win.TaskbarItemInfo.ProgressValue = $j.done / [Math]::Max(1, $total)
        if ($ended) {
            $script:Timer.Stop(); $U.OvClose.IsEnabled = $true
            $v = @($j.results.Values)
            $okN = @($v | Where-Object { $_ -in 'ok', 'reboot', 'already', 'online' }).Count
            $failN = @($v | Where-Object { $_ -eq 'failed' }).Count
            $txt = (T 'qDone') -f $okN, $failN, @($v | Where-Object { $_ -in 'opened', 'needsNet' }).Count
            if ($v -contains 'reboot') { $txt += T 'qReboot' }
            $U.OvSub.Text = $txt
            $U.OvEta.Text = (T 'etaDone') -f (Format-Span $el)
            $Win.TaskbarItemInfo.ProgressState = if ($failN) { 'Error' } else { 'None' }
            Show-Toast (T 'toastTitle') $txt
            $script:Apps = Get-FtInstalledApps
            foreach ($it in $Items) { $f = Find-FtInstalled $it.Data $script:Apps; if ($f) { Set-ItemInstalled $it $f; $it.Raise() } }
            Set-Selected @($j.results.Keys | Where-Object { $j.results[$_] -notin 'failed', 'needsNet' -and $ById[$_] } | ForEach-Object { $ById[$_] }) $false
        }
    })

function Start-Verify {
    $script:LogPath = $null
    Show-Overlay (T 'vTitle') ''
    $U.OvClose.IsEnabled = $false
    $sync = [hashtable]::Synchronized(@{ kind = 'verify'; disc = $DiscRoot; engine = (Join-Path $AppDir 'Engine.ps1'); i = 0; total = 0; finished = $false })
    $script:Job = $sync
    Start-Background {
        . $sync.engine
        $sync.result = Test-FtDisc $sync.disc { param($i, $n, $rel) $sync.i = $i; $sync.total = $n }
        $sync.finished = $true
    } $sync
    $script:Timer.Start()
}

function Start-PortableRun($it) {
    if ($script:Job -and -not $script:Job.finished) { return }
    $script:LogPath = Join-Path $LogDir ('run-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.log')
    Show-Overlay ((T 'runTitle') -f $it.Data['name']) (T 'runSub')
    $U.OvProgress.IsIndeterminate = $true; $U.OvClose.IsEnabled = $false
    $sync = [hashtable]::Synchronized(@{ kind = 'run'; program = $it.Data; disc = $DiscRoot; log = $script:LogPath; engine = (Join-Path $AppDir 'Engine.ps1')
            dry = [bool]$DryRun; finished = $false; result = $null; error = $null })
    $script:Job = $sync
    Start-Background {
        . $sync.engine
        try { $sync.result = Start-FtPortableRun $sync.program $sync.disc $sync.log -NoLaunch:$sync.dry }
        catch { $sync.error = $_.Exception.Message; Write-FtLog $sync.log "FAILED: $($sync.error)" }
        $sync.finished = $true
    } $sync
    $script:Timer.Start()
}

function Start-UpdateAll {
    $script:LogPath = $null
    $newer = @($Items | Where-Object { $_.Installed -and $_.OnDisc -and $_.InstalledVersion -and (Compare-FtVersion $_.InstalledVersion $_.DiscVersion) -lt 0 })
    $online = Test-FtInternet
    $wg = Get-FtWinget
    $msg = ''
    if ($online -and $wg) {
        if (-not $DryRun) {
            Start-Process powershell.exe -ArgumentList '-NoProfile', '-NoExit', '-Command', "& '$wg' upgrade --all --silent --accept-source-agreements --accept-package-agreements"
        }
        $msg = T 'uOnline'
        if ($newer) { $msg += "`n`n" + (T 'uOnlineDisc') }
    } elseif ($online -and -not $wg) {
        $msg = T 'uNoWinget'; if ($newer) { $msg += "`n`n" + (T 'uOnlineDisc') }
    } else {
        $msg = if ($newer) { T 'uOffline' } else { T 'uNone' }
    }
    Show-Overlay (T 'uTitle') $msg
    $U.OvProgress.Visibility = 'Collapsed'
    if ($newer) {
        $U.OvList.ItemsSource = [QueueItem[]]@($newer | ForEach-Object { New-QueueRow $_.Name -Detail "$($_.InstalledVersion)  →  $($_.DiscVersion)" })
        $U.OvAction.Content = T 'uFromDisc'; $U.OvAction.Visibility = 'Visible'; $U.OvAction.Tag = $newer
    }
}

# ------------------------------------------------------------------ events
$U.Nav.add_SelectionChanged({
        if ($script:NavUpdating -or -not $U.Nav.SelectedItem) { return }
        if ($U.Nav.SelectedItem.Key -ne 'head') { Open-View $U.Nav.SelectedItem.Key }
    })
# Search runs a moment after typing stops, then shows the best matches under the box.
$script:SearchTimer = New-Object Windows.Threading.DispatcherTimer
$script:SearchTimer.Interval = [TimeSpan]::FromMilliseconds(180)
$script:SearchTimer.add_Tick({ $script:SearchTimer.Stop(); Show-View; Update-Suggest })
$U.Search.add_TextChanged({
        $U.SearchHint.Visibility = if ($U.Search.Text) { 'Collapsed' } else { 'Visible' }
        $U.SearchClear.Visibility = if ($U.Search.Text) { 'Visible' } else { 'Collapsed' }
        $script:SearchTimer.Stop(); $script:SearchTimer.Start()
    })
$U.Search.add_PreviewKeyDown({
        param($s, $e)
        if ($e.Key -eq 'Down' -and $U.SuggestPop.IsOpen) { $U.SuggestList.SelectedIndex = 0; $U.SuggestList.Focus() | Out-Null; $e.Handled = $true }
        elseif ($e.Key -eq 'Escape' -and -not $U.SuggestPop.IsOpen -and $U.Search.Text) { $U.Search.Text = ''; $e.Handled = $true }
        elseif ($e.Key -in 'Escape', 'Return') { $U.SuggestPop.IsOpen = $false }
    })
$U.SearchClear.add_Click({ $U.Search.Text = ''; [void]$U.Search.Focus() })
$U.Search.add_GotKeyboardFocus({ $U.SearchBox.SetResourceReference([Windows.Controls.Border]::BorderBrushProperty, 'Accent') })
$U.Search.add_LostKeyboardFocus({ $U.SearchBox.SetResourceReference([Windows.Controls.Border]::BorderBrushProperty, 'Line') })
$U.SuggestList.add_PreviewMouseLeftButtonUp({
        $it = $U.SuggestList.SelectedItem
        if ($it) { Show-Details $it }
    })
$U.SuggestList.add_PreviewKeyDown({
        param($s, $e)
        if ($e.Key -eq 'Return' -and $U.SuggestList.SelectedItem) { Show-Details $U.SuggestList.SelectedItem; $e.Handled = $true }
        elseif ($e.Key -eq 'Escape') { $U.SuggestPop.IsOpen = $false; $U.Search.Focus() | Out-Null }
    })
$U.DetClose.add_Click({ Close-Details })
$U.DetShade.add_MouseLeftButtonDown({ Close-Details })
$U.DetSelect.add_Click({ Set-Selected @($script:DetItem) (-not $script:DetItem.IsSelected); Update-DetailButtons })
$U.DetFav.add_Click({ Switch-Favorite $script:DetItem })
$U.DetRun.add_Click({ Close-Details; Start-PortableRun $script:DetItem })
$U.DetSite.add_Click({ $h = [string]$script:DetItem.Data['homepage']; if ($h -match '^https?://') { Start-Process $h } })
$U.WSkip.add_Click({ Close-Wizard $false })
$U.WBack.add_Click({ if ($script:Wiz.step -gt 1) { $script:Wiz.step--; Show-WizardStep } })
$U.WNext.add_Click({ if ($script:Wiz.step -lt 3) { $script:Wiz.step++; Show-WizardStep } else { Close-Wizard $true } })
$Win.add_PreviewKeyDown({
        param($s, $e)
        if ($e.Key -eq 'F' -and [Windows.Input.Keyboard]::Modifiers -eq 'Control') { [void]$U.Search.Focus(); $U.Search.SelectAll(); $e.Handled = $true; return }
        if ($e.Key -ne 'Escape') { return }
        if ($U.Details.Visibility -eq 'Visible') { Close-Details; $e.Handled = $true }
        elseif ($U.Wizard.Visibility -eq 'Visible') { Close-Wizard $false; $e.Handled = $true }
    })
$U.OssOnly.add_Click({ Show-View })
$U.HideInstalled.add_Click({ Show-View })
$U.SelectPage.add_Click({ Set-Selected @($script:VisibleItems) (-not $script:PageAllIn) })
$U.ModeCards.add_Click({ Set-Mode 'cards'; $script:Settings.mode = 'cards'; Save-Settings; Show-View })
$U.ModeList.add_Click({ Set-Mode 'list'; $script:Settings.mode = 'list'; Save-Settings; Show-View })
$U.Scroller.add_SizeChanged({ Update-CardWidth })
$U.BagRoom.add_SizeChanged({ Update-BagIcons })
$U.BagList.ItemsSource = $script:BagShown
$U.BtnBag.add_Click({ Open-View 'selected' })
$U.BtnClear.add_Click({ Set-Selected $Items $false; if ($script:View -eq 'selected') { Show-View } })
$U.BtnLang.add_Click({ $script:L = if ($script:L -eq 'ar') { 'en' } else { 'ar' }; $script:Settings.lang = $script:L; Save-Settings; Update-Language })
$U.BtnTheme.add_Click({ Set-Theme $(if ($script:ThemeName -eq 'dark') { 'light' } else { 'dark' }); $script:Settings.theme = $script:ThemeName; Save-Settings })
if ($U.BtnDocs) { $U.BtnDocs.add_Click({ Start-Process (Join-Path $DiscRoot $(if ($script:Medium -eq 'usb') { 'اقرأني.txt' } else { 'docs\اقرأني.html' })) }) }
$U.BtnInstall.add_Click({
        $sel = @($Items | Where-Object IsSelected)
        if (-not $sel) { return }
        if ($script:Medium -eq 'online' -and -not (Test-FtInternet)) { [void][Windows.MessageBox]::Show($Win, (T 'netNeeded'), (T 'title'), 'OK', 'Warning'); return }
        if ($script:SpaceLow) {
            $sp = [Windows.MessageBox]::Show($Win, ((T 'spaceAsk') -f $env:SystemDrive, (Format-Size $script:SpaceNeed), (Format-Size $script:SpaceFree)), (T 'title'), 'YesNo', 'Warning')
            if ($sp -ne 'Yes') { return }
        }
        $ans = [Windows.MessageBox]::Show($Win, ((T 'confirmInstall') -f $sel.Count), (T 'title'), 'OKCancel', 'Question')
        if ($ans -eq 'OK') { Start-InstallQueue $sel }
    })
$U.BtnSave.add_Click({
        $sel = @($Items | Where-Object IsSelected)
        if (-not $sel) { return }
        $to = Select-SaveFolder $sel
        if ($to) { Start-SaveQueue $sel $to }
    })
function Start-Drivers {
    $d = $Catalog['drivers']
    $answer = [Windows.MessageBox]::Show($Win, (T 'driversAsk'), (T 'drivers'), 'YesNo', 'Information')
    if ($answer -ne 'Yes') { return }
    # SDIO runs straight from the read-only disc; logs and temporary files go to the toolkit's work folder.
    $exe = Join-Path $DiscRoot (($(if ([Environment]::Is64BitOperatingSystem) { $d['app64'] } else { $d['app32'] })) -replace '/', '\')
    $tmp = Join-Path (Get-FtWorkRoot) 'SDIO'   # admin-only: SDIO installs what it unpacks there
    New-Item -ItemType Directory -Force $tmp | Out-Null
    Start-Process $exe -WorkingDirectory (Split-Path $exe -Parent) -ArgumentList "-log_dir:`"$tmp\logs`"", "-output_dir:`"$tmp\txt`"", "-extractdir:`"$tmp\extract`"", '-preservecfg', '-nosnapshot', '-license:1', "-lang:$(if ($script:L -eq 'en') { 'english' } else { 'arabic' })"
}
$U.OvClose.add_Click({
        if ($script:Job -and $script:Job.kind -eq 'save' -and -not $script:Job.finished) { $script:Job.stop = $true; $U.OvClose.IsEnabled = $false; return }
        $U.Overlay.Visibility = 'Collapsed'; if ($script:View -eq 'selected') { Show-View }
    })
$U.OvLog.add_Click({ if ($script:LogPath -and (Test-Path $script:LogPath)) { Start-Process notepad.exe $script:LogPath } })
$U.OvAction.add_Click({ $list = $U.OvAction.Tag; if ($list -is [string]) { Start-Process explorer.exe "`"$list`"" } elseif ($list) { Start-InstallQueue @($list) } })
$Win.add_Closing({ param($s, $e) if ($script:Job -and -not $script:Job.finished) { $e.Cancel = $true } })
# Buttons inside the templates (cards, bag, home page): catch their clicks here.
$Win.AddHandler([Windows.Controls.Primitives.ButtonBase]::ClickEvent, [Windows.RoutedEventHandler]{
        param($s, $e)
        $b = $e.OriginalSource
        if ($b -isnot [Windows.Controls.Button]) { return }
        if ($b.DataContext -is [HomeTile]) {
            $e.Handled = $true; $h = $b.DataContext
            if ($h.Data -is [string]) { $U.Search.Text = $h.Data } elseif ($h.Data) { Switch-Kit $h } else { Invoke-HomeTile $h }
        } elseif ($b.Tag -in 'run', 'fav', 'info', 'unbag' -and $b.DataContext -is [ProgramItem]) {
            $e.Handled = $true
            switch ($b.Tag) {
                'run' { Start-PortableRun $b.DataContext }
                'fav' { Switch-Favorite $b.DataContext }
                'info' { Show-Details $b.DataContext }
                'unbag' { Set-Selected @($b.DataContext) $false }
            }
        }
    })
# A tick on a card: the window writes it to the row itself, so the count below the list is refreshed here (once for many ticks).
$script:FooterDue = $false
$onTick = [Windows.RoutedEventHandler]{
    param($s, $e)
    if ($script:FooterDue -or $e.OriginalSource.DataContext -isnot [ProgramItem]) { return }
    $script:FooterDue = $true
    [void]$Win.Dispatcher.BeginInvoke([Windows.Threading.DispatcherPriority]::Background, [Action]{ $script:FooterDue = $false; Update-Footer })
}
$Win.AddHandler([Windows.Controls.Primitives.ToggleButton]::CheckedEvent, $onTick)
$Win.AddHandler([Windows.Controls.Primitives.ToggleButton]::UncheckedEvent, $onTick)
# Leave nothing behind from "run without installing" (folders of programs still open are kept).
$script:KeepRunDirs = @()
if (-not $Screenshot) {
    try { Clear-FtRunCache } catch { }
    $Win.add_Closed({ try { Clear-FtRunCache $script:KeepRunDirs } catch { } })
}

# ------------------------------------------------------------------ start
$Win.add_Closed({ if ($script:ToastIcon) { try { $script:ToastIcon.Dispose() } catch { } } })
if ($Page) { $script:View = if ($Page -match ':' -or $Page -in 'home', 'alternatives', 'extensions', 'selected', 'portable', 'favorites', 'saved') { $Page } else { "page:$Page" } }
Set-Mode $(if ($Mode) { $Mode } elseif ($script:Settings.mode) { $script:Settings.mode } else { 'cards' })
if ($SelectProfile) { Select-Profile ($Catalog['profiles'] | Where-Object { $_['id'] -eq $SelectProfile }) }
Update-Language
if ($Search) { $U.Search.Text = $Search }

if ($Screenshot) {
    $script:ShotTimer = New-Object Windows.Threading.DispatcherTimer
    $script:ShotTimer.Interval = [TimeSpan]::FromMilliseconds(900)
    $script:ShotStage = 0
    $script:ShotTimer.add_Tick({
            if ($script:ShotStage -eq 0) {
                $script:ShotStage = 1
                if ($ShowOverlay -eq 'verify') { Start-Verify }
                elseif ($ShowOverlay -eq 'install') { Start-InstallQueue @($Items | Where-Object IsSelected | Select-Object -First 8) }
                elseif ($ShowOverlay -eq 'update') { Start-UpdateAll }
                elseif ($ShowOverlay -eq 'save') { Start-SaveQueue @($script:VisibleItems | Select-Object -First 3) (Resolve-FtSaveTarget $SaveTo $DiscRoot).path; $script:ShotTimer.Interval = [TimeSpan]::FromSeconds(1); $script:ShotUntilDone = $true; return }
                elseif ($ShowOverlay -eq 'details') { Show-Details @($script:VisibleItems)[0]; $script:ShotTimer.Interval = [TimeSpan]::FromSeconds(1); return }
                elseif ($ShowOverlay -eq 'wizardapply') { Show-Wizard 3; Close-Wizard $true; $script:ShotTimer.Interval = [TimeSpan]::FromSeconds(1); return }
                elseif ($ShowOverlay -eq 'favorites') {
                    foreach ($it in @($script:VisibleItems | Select-Object -First 3)) { Switch-Favorite $it }
                    Open-View 'favorites'; $script:ShotTimer.Interval = [TimeSpan]::FromSeconds(1); return
                }
                elseif ($ShowOverlay -eq 'home') {
                    # Press a set twice (in, then out), its program in the bag, and a paid program. The result must follow each time.
                    $press = { param($list, $i)
                        $stack = New-Object System.Collections.Stack; $stack.Push($list.ItemContainerGenerator.ContainerFromIndex($i))
                        while ($stack.Count) {
                            $v = $stack.Pop()
                            if ($v -is [Windows.Controls.Button]) { (New-Object Windows.Automation.Peers.ButtonAutomationPeer $v).GetPattern('Invoke').Invoke(); break }
                            for ($c = 0; $c -lt [Windows.Media.VisualTreeHelper]::GetChildrenCount($v); $c++) { $stack.Push([Windows.Media.VisualTreeHelper]::GetChild($v, $c)) }
                        }
                        $Win.Dispatcher.Invoke([Action]{ }, [Windows.Threading.DispatcherPriority]::ApplicationIdle)
                    }
                    $inBag = { @($Items | Where-Object IsSelected).Count }; $wrong = @()
                    $all = @($script:KitTiles[0].Data).Count
                    & $press $U.HomeKits 0; if ((& $inBag) -ne $all -or -not $script:KitTiles[0].InBag -or -not $script:BagShown.Count) { $wrong += 'a set does not fill the bag' }
                    & $press $U.BagList 0; if ((& $inBag) -ne $all - 1 -or $script:KitTiles[0].InBag) { $wrong += 'a program does not leave the bag' }
                    & $press $U.HomeKits 0; & $press $U.HomeKits 0; if (& $inBag) { $wrong += 'a second press does not take a set out' }
                    # Employee (1) and developer (3) share the essentials; a program picked alone belongs to neither.
                    $one = @($script:KitTiles[1].Data); $two = @($script:KitTiles[3].Data); $alone = $Items | Where-Object { $one -notcontains $_ -and $two -notcontains $_ -and $script:KitTiles[2].Data -notcontains $_ } | Select-Object -First 1
                    Set-Selected @($alone) $true; & $press $U.HomeKits 1; & $press $U.HomeKits 3
                    & $press $U.HomeKits 1; if ((& $inBag) -ne $two.Count + 1 -or -not $script:KitTiles[3].InBag) { $wrong += 'taking a set out breaks another one' }
                    & $press $U.HomeKits 3; if ((& $inBag) -ne 1 -or -not $alone.IsSelected) { $wrong += "after both sets left, $(& $inBag) programs are in the bag instead of 1" }
                    # Student (2) holds everything of employee: taking employee out again leaves student whole.
                    & $press $U.HomeKits 1; & $press $U.HomeKits 2; & $press $U.HomeKits 1; if ((& $inBag) -ne @($script:KitTiles[2].Data).Count + 1 -or -not $script:KitTiles[2].InBag) { $wrong += 'taking a set out breaks the larger one that holds it' }
                    & $press $U.HomeKits 2; if ((& $inBag) -ne 1) { $wrong += 'the larger set does not leave' }
                    # A set that came in with a larger one (new PC with student) can still be taken out.
                    & $press $U.HomeKits 2; & $press $U.HomeKits 0; if ($script:KitTiles[0].InBag -or (& $inBag) -ne @($script:KitTiles[2].Data).Count - $all + 1) { $wrong += 'a set inside a larger one does not leave' }
                    Set-Selected $Items $false
                    & $press $U.HomePaid 1; if ($U.Search.Text -ne 'Adobe Photoshop') { $wrong += 'a paid program does not open the search' }
                    if ($wrong) { [Console]::Error.WriteLine($wrong -join '; ') }
                    $script:ShotTimer.Interval = [TimeSpan]::FromSeconds(1); return
                }
                elseif ($ShowOverlay -like 'wizard*') {
                    $n = if ($ShowOverlay -match '\d$') { [int]"$($ShowOverlay[-1])" } else { 1 }
                    Show-Wizard $n; $script:ShotTimer.Interval = [TimeSpan]::FromSeconds(1); return
                }
                elseif ($ShowOverlay -in 'tip', 'tick') {
                    $stack = New-Object System.Collections.Stack; $stack.Push($U.Cards.ItemContainerGenerator.ContainerFromIndex(1)); $cb = $null
                    while ($stack.Count -and -not $cb) {
                        $v = $stack.Pop(); if ($v -is [Windows.Controls.CheckBox]) { $cb = $v; break }
                        for ($i = 0; $i -lt [Windows.Media.VisualTreeHelper]::GetChildrenCount($v); $i++) { $stack.Push([Windows.Media.VisualTreeHelper]::GetChild($v, $i)) }
                    }
                    if ($ShowOverlay -eq 'tick') {
                        # Tick the second card, as a click does, and see that the program and the count below follow. The next tick looks.
                        $script:TickBefore = $U.SelText.Text; $script:TickBox = $cb
                        $peer = New-Object Windows.Automation.Peers.CheckBoxAutomationPeer $cb; $peer.GetPattern('Toggle').Toggle()
                        $script:ShotTimer.Interval = [TimeSpan]::FromSeconds(1); return
                    }
                    # Open the hover card of the second program card, as if the mouse rested on it.
                    if ($cb) { $cb.ToolTip.PlacementTarget = $cb; $cb.ToolTip.Placement = 'Bottom'; $cb.ToolTip.IsOpen = $true }
                    $script:ShotTimer.Interval = [TimeSpan]::FromSeconds(2); return
                }
                if ($ShowOverlay) { $script:ShotTimer.Interval = [TimeSpan]::FromSeconds(10) }
                return
            }
            if ($script:ShotUntilDone) { if (-not $script:Job -or $script:Job.finished) { $script:ShotUntilDone = $false }; return }   # one more tick: the page behind is drawn again
            $script:ShotTimer.Stop()
            if ($script:TickBox) {
                $it = $script:TickBox.DataContext; $wrong = @()
                if (-not $it.IsSelected -or $U.SelText.Text -eq $script:TickBefore) { $wrong += 'ticking a card does not select its program' }
                Set-Selected @($it) $false; if ($script:TickBox.IsChecked) { $wrong += 'the card stays ticked when its program is not selected' }
                Set-Selected @($it) $true
                if ($wrong) { [Console]::Error.WriteLine($wrong -join '; ') }
            }
            $Win.Dispatcher.Invoke([Action]{ }, [Windows.Threading.DispatcherPriority]::ApplicationIdle)   # what was just changed is drawn first
            if (-not $Frame) {
                # The window draws itself: other windows on the screen are never in the picture.
                $root = $Win.Content; $bmp = New-Object Windows.Media.Imaging.RenderTargetBitmap ([int]$root.ActualWidth), ([int]$root.ActualHeight), 96, 96, ([Windows.Media.PixelFormats]::Pbgra32)
                $bmp.Render($root)
                if ($script:L -eq 'ar') { $bmp = New-Object Windows.Media.Imaging.TransformedBitmap $bmp, (New-Object Windows.Media.ScaleTransform -1, 1) }   # drawn before the window mirrors it
                $enc = New-Object Windows.Media.Imaging.PngBitmapEncoder; $enc.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($bmp))
                $fs = [IO.File]::Create($Screenshot); $enc.Save($fs); $fs.Close()
                if ($script:Job -and $script:Job.ps) { try { $script:Job.ps.Stop() } catch {} }
                $script:Job = $null; $Win.Close(); return
            }
            Add-Type -AssemblyName System.Drawing
            $src = [Windows.PresentationSource]::FromVisual($Win)
            $m = $src.CompositionTarget.TransformToDevice
            $x = [int]($Win.Left * $m.M11); $y = [int]($Win.Top * $m.M22)
            $w = [int]($Win.ActualWidth * $m.M11); $h = [int]($Win.ActualHeight * $m.M22)
            $bmp = New-Object System.Drawing.Bitmap $w, $h
            $g = [System.Drawing.Graphics]::FromImage($bmp)
            $g.CopyFromScreen($x, $y, 0, 0, (New-Object System.Drawing.Size $w, $h))
            $g.Dispose(); $bmp.Save($Screenshot, [System.Drawing.Imaging.ImageFormat]::Png); $bmp.Dispose()
            if ($script:Job -and $script:Job.ps) { try { $script:Job.ps.Stop() } catch {} }
            $script:Job = $null
            $Win.Close()
        })
    $Win.Topmost = [bool]$Frame; $Win.ShowActivated = [bool]$Frame; $Win.WindowStartupLocation = 'Manual'; $Win.Left = 20; $Win.Top = 20
    $Win.add_ContentRendered({ $script:ShotTimer.Start() })
}
if ($script:Medium -eq 'online' -and -not $Screenshot -and -not (Get-FtWinget)) {
    $Win.add_ContentRendered({
            if ([Windows.MessageBox]::Show($Win, (T 'wingetAsk'), (T 'title'), 'YesNo', 'Warning') -eq 'Yes') { Start-Process 'ms-windows-store://pdp/?ProductId=9NBLGGH4NNS1' }
        })
}
# Not in the small edition: it is unzipped like any download, and there is no safer way to start it.
if ($IsAdmin -and $script:Medium -ne 'online' -and -not $script:DiscProtected -and -not $Screenshot -and -not $DryRun) {
    # Said once at start: the toolkit is elevated, but its own files sit where non-admins could change them.
    $Win.add_ContentRendered({ [void][Windows.MessageBox]::Show($Win, (T 'writableAsk'), (T 'title'), 'OK', 'Warning') })
}
[void]$Win.ShowDialog()
