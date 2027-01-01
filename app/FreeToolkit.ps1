<#
  Free Toolkit / حقيبة البرامج الحرّة — the main window of the disc, the small edition and a saved USB stick (WPF, Windows PowerShell 5.1).
  Start.exe runs this elevated. Test switches:
    -DiscRoot <folder>   use a staged disc folder (default: the folder above app\)
    -DryRun              do everything except actually running installers
    -Screenshot <png>    render the window to a PNG and exit (with -Page, -Lang, -Theme, -Search, -SelectProfile)
#>
param(
    [string]$DiscRoot,
    [switch]$DryRun,
    [string]$Screenshot,
    [string]$Page,
    [ValidateSet('', 'ar', 'en')][string]$Lang = '',
    [ValidateSet('', 'light', 'dark')][string]$Theme = '',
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

if (-not ('FreeToolkit.ProgramItem' -as [type])) {
    $refs = @([System.Windows.Window].Assembly.Location, [System.Windows.UIElement].Assembly.Location,
        [System.Windows.DependencyObject].Assembly.Location, [System.Xaml.XamlReader].Assembly.Location)
    Add-Type -ReferencedAssemblies $refs -TypeDefinition @'
using System.ComponentModel;
using System.Windows;
namespace FreeToolkit {
    public class Observable : INotifyPropertyChanged {
        public event PropertyChangedEventHandler PropertyChanged;
        protected void Raise(string n) { var h = PropertyChanged; if (h != null) h(this, new PropertyChangedEventArgs(n)); }
    }
    public class ProgramItem : Observable {
        public string Id { get; set; }
        public string Name { get; set; }
        public string Letter { get; set; }
        public string AvatarColor { get; set; }
        public string IconPath { get; set; }
        public Visibility IconVisibility { get { return string.IsNullOrEmpty(IconPath) ? Visibility.Collapsed : Visibility.Visible; } }
        public object Data { get; set; }
        public long Size { get; set; }
        public bool IsOss { get; set; }
        public bool OnDisc { get; set; }
        public int Order { get; set; }
        public string[] Pages { get; set; }
        public string SearchText { get; set; }
        public string DiscVersion { get; set; }
        public string LicenseColor { get { return IsOss ? "#1E9E58" : "#2F6FD1"; } }
        public string LicenseBg { get { return IsOss ? "#261E9E58" : "#262F6FD1"; } }
        // Said on the card when the program is not where the others are: downloaded at install, or only its site opens.
        public Visibility NotOnDiscVisibility { get { return string.IsNullOrEmpty(_notOnDisc) ? Visibility.Collapsed : Visibility.Visible; } }
        // Portable programs: "run without installing" button on the card.
        public bool CanRun { get; set; }
        public Visibility RunVisibility { get { return CanRun ? Visibility.Visible : Visibility.Collapsed; } }
        string _runLabel, _runTip;
        public string RunLabel { get { return _runLabel; } set { _runLabel = value; Raise("RunLabel"); } }
        public string RunTip { get { return _runTip; } set { _runTip = value; Raise("RunTip"); } }
        string _desc, _lic, _meta, _instLabel, _notOnDisc, _tip, _instVer; bool _sel, _inst;
        public string Desc { get { return _desc; } set { _desc = value; Raise("Desc"); } }
        public string LicenseLabel { get { return _lic; } set { _lic = value; Raise("LicenseLabel"); } }
        public string Meta { get { return _meta; } set { _meta = value; Raise("Meta"); } }
        public string InstalledLabel { get { return _instLabel; } set { _instLabel = value; Raise("InstalledLabel"); } }
        public string NotOnDiscLabel { get { return _notOnDisc; } set { _notOnDisc = value; Raise("NotOnDiscLabel"); Raise("NotOnDiscVisibility"); } }
        public string Tooltip { get { return _tip; } set { _tip = value; Raise("Tooltip"); } }
        // Hover card: what the program is / what it's good for, in the UI language.
        string _tipWhat, _tipUse, _tipWhatLabel, _tipUseLabel, _tipFlow = "RightToLeft";
        public string TipWhat { get { return _tipWhat; } set { _tipWhat = value; Raise("TipWhat"); } }
        public string TipUse { get { return _tipUse; } set { _tipUse = value; Raise("TipUse"); Raise("TipUseVisibility"); } }
        public string TipWhatLabel { get { return _tipWhatLabel; } set { _tipWhatLabel = value; Raise("TipWhatLabel"); } }
        public string TipUseLabel { get { return _tipUseLabel; } set { _tipUseLabel = value; Raise("TipUseLabel"); } }
        public string TipFlow { get { return _tipFlow; } set { _tipFlow = value; Raise("TipFlow"); } }
        public Visibility TipUseVisibility { get { return string.IsNullOrEmpty(_tipUse) ? Visibility.Collapsed : Visibility.Visible; } }
        public string InstalledVersion { get { return _instVer; } set { _instVer = value; Raise("InstalledVersion"); } }
        public bool IsSelected { get { return _sel; } set { if (_sel != value) { _sel = value; Raise("IsSelected"); } } }
        public bool Installed { get { return _inst; } set { _inst = value; Raise("Installed"); Raise("InstalledVisibility"); } }
        public Visibility InstalledVisibility { get { return _inst ? Visibility.Visible : Visibility.Collapsed; } }
        // Favorites (star on the card) and the details panel button.
        bool _fav; string _favTip, _infoTip;
        public bool IsFavorite { get { return _fav; } set { _fav = value; Raise("IsFavorite"); Raise("FavGlyph"); Raise("FavColor"); } }
        public string FavGlyph { get { return _fav ? "★" : "☆"; } }
        public string FavColor { get { return _fav ? "#E0A100" : "#8A96A8"; } }
        public string FavTip { get { return _favTip; } set { _favTip = value; Raise("FavTip"); } }
        public string InfoTip { get { return _infoTip; } set { _infoTip = value; Raise("InfoTip"); } }
        public string SearchNorm { get; set; }
        public string NameNorm { get; set; }
    }
    public static class TextUtil {
        // Edit distance, for search that forgives a typo or two.
        public static int Lev(string a, string b) {
            int[] prev = new int[b.Length + 1], cur = new int[b.Length + 1];
            for (int j = 0; j <= b.Length; j++) prev[j] = j;
            for (int i = 1; i <= a.Length; i++) {
                cur[0] = i;
                for (int j = 1; j <= b.Length; j++) {
                    int c = a[i - 1] == b[j - 1] ? 0 : 1;
                    cur[j] = System.Math.Min(System.Math.Min(cur[j - 1] + 1, prev[j] + 1), prev[j - 1] + c);
                }
                int[] t = prev; prev = cur; cur = t;
            }
            return prev[b.Length];
        }
        // True when every query word of 4+ letters is within 1-2 edits of a word (or of the start of a word) in the text.
        public static bool Fuzzy(string query, string text) {
            var words = text.Split(new char[] { ' ', '-', '.', '(', ')', '/', '،', ',' }, System.StringSplitOptions.RemoveEmptyEntries);
            bool any = false;
            foreach (var q in query.Split(new char[] { ' ' }, System.StringSplitOptions.RemoveEmptyEntries)) {
                if (q.Length < 4) { if (text.Contains(q)) continue; return false; }
                int max = q.Length >= 7 ? 2 : 1; bool hit = false;
                foreach (var w in words) {
                    if (System.Math.Abs(w.Length - q.Length) <= max && Lev(q, w) <= max) { hit = true; break; }
                    if (w.Length > q.Length && Lev(q, w.Substring(0, q.Length)) <= max) { hit = true; break; }
                }
                if (!hit) return false;
                any = true;
            }
            return any;
        }
    }
    public class QueueItem : Observable {
        public string Name { get; set; }
        public object Program { get; set; }
        string _status, _detail, _color = "#5B6778"; bool _run;
        public string Status { get { return _status; } set { _status = value; Raise("Status"); } }
        public string Detail { get { return _detail; } set { _detail = value; Raise("Detail"); } }
        public string StatusColor { get { return _color; } set { _color = value; Raise("StatusColor"); } }
        public bool IsRunning { get { return _run; } set { _run = value; Raise("IsRunning"); Raise("RunningVisibility"); } }
        public Visibility RunningVisibility { get { return _run ? Visibility.Visible : Visibility.Collapsed; } }
    }
}
'@
}

# ------------------------------------------------------------------ strings
$Strings = @{
    ar = @{
        title = 'حقيبة البرامج الحرّة'; subtitle = 'برامج مجانية ومفتوحة المصدر · نسخ رسمية'
        search = 'ابحث عن برنامج… أو اكتب اسم برنامج مدفوع مثل فوتوشوب'; lang = 'English'
        profiles = 'اختيار سريع:'; clear = 'إلغاء التحديد'; ossOnly = 'مفتوح المصدر فقط'; selectPage = 'تحديد كل الصفحة'
        install = 'تثبيت المحدد'; update = 'تحديث جميع البرامج'; verify = 'التحقق من سلامة الأسطوانة'; docs = 'اقرأني'
        oss = 'مفتوح المصدر'; free = 'مجاني'; installed = 'مُثبَّت لديك'; notOnDisc = 'يُنزَّل عند التثبيت'
        opensSite = 'يُفتح موقعه الرسمي'; netNeeded = 'البرامج المحددة تُنزَّل من الإنترنت، والجهاز غير متصل به الآن. اتصل بالإنترنت ثم اضغط «تثبيت المحدد» مرة أخرى.'
        wingetAsk = 'تحتاج الحقيبة إلى أداة WinGet من Microsoft لتنزيل البرامج، وهي غير موجودة على هذا الجهاز.

ستجدها في متجر Microsoft باسم «App Installer». ثبّتها ثم افتح الحقيبة من جديد.

هل تريد فتح صفحتها في المتجر الآن؟'
        selected = 'البرامج المحددة: {0} · {1}'; noneSelected = 'اختر البرامج التي تريدها، ثم اضغط «تثبيت المحدد»'
        status = 'البرامج على الأسطوانة: {0} · المُثبَّت لديك: {1} · إصدار {2}'; notAdmin = ' · ⚠ لا يعمل بصلاحيات المسؤول'; writable = ' · ⚠ تعمل من مجلد قابل للتعديل'
        writableAsk = 'تعمل الحقيبة الآن من مجلد عادي يستطيع أي برنامج على الجهاز تعديل ملفاته، وهي تعمل بصلاحيات المسؤول.

الأفضل: افتح ملف ISO بالنقر المزدوج، أو شغّلها من ذاكرة USB عليها Ventoy، ثم شغّل Start.exe من هناك.'
        alternatives = 'بدائل البرامج المدفوعة'; altDesc = 'اكتب اسم البرنامج المدفوع الذي اعتدت عليه، وستجد بديله المجاني هنا.'
        extensions = 'إضافات المتصفح المقترحة'; extDesc = 'روابط إلى المتاجر الرسمية فقط. تُثبَّت الإضافة من داخل المتصفح.'
        selectedPage = 'البرامج المحددة'; selectedDesc = 'هذه هي البرامج التي ستُثبَّت عند الضغط على «تثبيت المحدد».'
        results = 'نتائج البحث'; resultsDesc = 'عدد النتائج: {0}'; empty = 'لا توجد برامج هنا.'
        qTitle = 'تثبيت البرامج'; qSub = 'اكتمل {0} من {1}…'; qDone = 'اكتمل التثبيت. نجح: {0} · فشل: {1} · يحتاج إلى الإنترنت أو فُتح موقعه: {2}'
        qReboot = ' · بعض البرامج تحتاج إلى إعادة تشغيل الجهاز'; close = 'إغلاق'; openLog = 'فتح السجل'
        tipWhat = 'ما هو؟'; tipUse = 'الاستخدامات'
        drivers = '📶 تعريفات الشبكة والصوت'; driversTip = 'لجهاز مُثبَّت حديثًا بلا إنترنت أو صوت: يبحث عن بطاقات الشبكة والواي فاي والصوت ويثبّت تعريفاتها من الأسطوانة دون إنترنت'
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
        run = '▶ تشغيل'; runTip = 'شغّله من الأسطوانة دون تثبيته على الجهاز'
        portablePage = 'التشغيل دون تثبيت'; portableDesc = 'اضغط «▶ تشغيل» وسيفتح البرنامج مباشرة دون تثبيت، ودون أن يترك شيئًا في Program Files أو قائمة ابدأ. تُحذف ملفاته المؤقتة عند إغلاق الحقيبة. البرامج الكبيرة مثل LibreOffice تستغرق دقيقة أو دقيقتين في المرة الأولى.'
        runTitle = 'تجهيز {0}'; runSub = 'جارٍ التحقق من سلامة الملف وفكّه في مجلد مؤقت… البرامج الكبيرة تستغرق دقيقة أو دقيقتين في المرة الأولى، ثم تفتح مباشرة في المرات التالية.'; runFailed = 'تعذّر تشغيله: {0}'
        details = 'التفاصيل'; infoTip = 'عرض تفاصيل البرنامج'; favPage = 'المفضلة'; favDesc = 'البرامج التي ميّزتها بنجمة ☆. تُحفظ على هذا الجهاز.'
        favAdd = 'إضافة إلى المفضلة'; favRemove = 'إزالة من المفضلة'; favEmpty = 'لم تُضف أي برنامج إلى المفضلة بعد. اضغط ☆ على أي بطاقة.'
        detVersion = 'الإصدار'; detSize = 'حجم الملف'; detLicense = 'الرخصة'; detPages = 'الصفحات'; detStatus = 'الحالة'; detSource = 'المصدر'
        detInstalled = 'مُثبَّت لديك (الإصدار {0})'; detNotInstalled = 'غير مُثبَّت'; detOnDisc = 'على الأسطوانة'; detSite = 'الموقع الرسمي'
        detSelect = 'تحديد للتثبيت'; detUnselect = 'إلغاء التحديد'; detClose = 'إغلاق'; detPortable = 'يعمل دون تثبيت'
        space = 'يحتاج نحو {0} من المساحة · المتاح على {1} ‏{2}'; spaceLow = '⚠ المساحة لا تكفي: يحتاج نحو {0} والمتاح على {1} ‏{2} فقط'
        spaceAsk = 'قد لا تكفي المساحة المتاحة على القرص {0} للبرامج المحددة (تحتاج نحو {1}، والمتاح {2}).

هل تريد المتابعة على أي حال؟'
        eta = 'مضى {0} · المتبقي نحو {1}'; etaDone = 'استغرق التثبيت {0}'; toastTitle = 'اكتمل التثبيت'
        wizard = '✨ المعالج'; wizardTip = 'اختيار البرامج المناسبة بثلاثة أسئلة'
        wStep = 'الخطوة {0} من 3'; wBack = 'السابق'; wNext = 'التالي'; wFinish = 'تحديد البرامج'; wSkip = 'تخطٍّ'
        w1Title = 'لمن هذا الجهاز؟'; w1Sub = 'اختر الوصف الأقرب، وسنقترح البرامج المناسبة له.'
        w2Title = 'ماذا ستفعل على الجهاز؟'; w2Sub = 'اختر كل ما ينطبق. يمكنك تعديل الاختيار بعد ذلك.'
        w3Title = 'التفضيلات'; w3Sub = 'راجع الخيارات الأخيرة ثم اضغط «تحديد البرامج».'
        wEss = 'الأساسيات لأي جهاز (مكتبات التشغيل وبرامج الضغط والبحث)'; wOss = 'البرامج مفتوحة المصدر فقط'; wSkipInst = 'تجاوز البرامج المُثبَّتة مسبقًا'
        wReplace = 'استبدال التحديد الحالي'; wSummary = 'عدد البرامج التي ستُحدَّد: {0} ({1}). ستجدها في صفحة «البرامج المحددة» لمراجعتها قبل التثبيت.'
        save = '💾 حفظ على فلاشة'; saveTip = 'يحفظ البرامج المحددة، ومعها هذه النافذة، على ذاكرة USB لتثبيتها على جهاز آخر دون إنترنت'
        savePick = 'اختر ذاكرة USB أو أي مجلد. ستُحفظ البرامج داخل مجلد اسمه FreeToolkit.'
        saveTaken = 'يوجد في هذا المكان مجلد اسمه FreeToolkit لم تحفظه الحقيبة، فلن تكتب فيه. اختر مكانًا آخر، أو غيّر اسم ذلك المجلد.'
        saveInside = 'هذا المكان داخل مجلد الحقيبة نفسها. اختر مكانًا آخر.'; saveReadonly = 'لا يمكن الكتابة في هذا المكان. اختر مكانًا آخر.'
        saveOffline = 'بعض البرامج المحددة تُنزَّل من الإنترنت، والجهاز غير متصل به الآن. اتصل بالإنترنت ثم حاول مرة أخرى.'
        saveAsk = 'عدد البرامج التي ستُحفظ: {0}، ومعها ما تحتاج إليه.
المكان: {1}
المساحة المتاحة: {2}

ما حُفظ هنا من قبل يبقى، ويُنزَّل الإصدار الأحدث من البرامج المحددة فقط.
النسخ المحفوظة لأجهزتك أنت، لأن رخص بعض البرامج لا تسمح بتوزيعها.

هل تريد المتابعة؟'
        sTitle = 'حفظ البرامج على فلاشة'; sSub = 'اكتمل {0} من {1}…'; sCheck = 'جارٍ التحقق من الملفات: {0} من {1}…'; sStop = 'إيقاف بعد البرنامج الحالي'; sStopping = 'سيتوقف الحفظ بعد البرنامج الحالي…'
        sDone = 'اكتمل الحفظ. حُفظ: {0} · محفوظ من قبل: {1} · فشل: {2} · من موقعه فقط: {3}'; sStopped = 'توقف الحفظ كما طلبت. حُفظ: {0} · محفوظ من قبل: {1} · فشل: {2} · من موقعه فقط: {3}'
        sDamaged = 'عدد الملفات التالفة على الفلاشة: {0}. قد تكون الفلاشة معطوبة. احذف هذه الملفات ثم احفظ برامجها مرة أخرى، أو استخدم فلاشة أخرى.'
        sHow = 'على الجهاز الآخر شغّل Start.cmd من هذا المجلد.'; sOpen = 'فتح المجلد'; sError = 'توقف الحفظ: {0}'
        saving = 'جارٍ الحفظ…'; saved = 'حُفظ ✓'; kept = 'محفوظ من قبل'; partial = 'حُفظ، وينقصه ما يحتاج إليه'; site = 'ليس في WinGet: نزّله من موقعه'; with = 'ومعه: {0}'
        rHome = '🏠 المنزل والعائلة'; rStudent = '🎓 طالب'; rOffice = '💼 موظف وأعمال مكتبية'; rDev = '💻 مبرمج'; rDesign = '🎨 مصمم وصانع محتوى'; rEng = '📐 مهندس'; rTech = '🛠 فني صيانة'
        uOfficeW = '📄 المستندات والمكتب'; uWeb = '🌐 الإنترنت والتواصل'; uWatch = '🎬 مشاهدة الفيديو والاستماع'; uCreate = '🎥 المونتاج وصناعة المحتوى'
        uDesign = '🖌 التصميم والرسم'; uCode = '⌨ البرمجة'; uGames = '🎮 الألعاب'; uLearn = '📚 التعليم والأطفال'; uSafe = '🛡 الحماية والخصوصية'
        uBackup = '💾 النسخ الاحتياطي'; uAi = '🤖 الذكاء الاصطناعي'; uPhone = '📱 ربط الهاتف'; uEng = '📐 الهندسة والإلكترونيات'; uFix = '🔧 صيانة الأجهزة'
    }
    en = @{
        title = 'Free Toolkit'; subtitle = 'Free & open source · official builds'
        search = 'Search programs… or type a paid app like Photoshop'; lang = 'عربي'
        profiles = 'Quick pick:'; clear = 'Clear selection'; ossOnly = 'Open source only'; selectPage = 'Select whole page'
        install = 'Install selected'; update = 'Update all programs'; verify = 'Verify disc integrity'; docs = 'Read me'
        oss = 'Open source'; free = 'Free'; installed = 'Installed'; notOnDisc = 'Downloads at install'
        opensSite = 'Opens its site'; netNeeded = 'The selected programs are downloaded from the internet, and this PC is offline. Connect it, then press "Install selected" again.'
        wingetAsk = 'The toolkit needs WinGet, a Microsoft tool, to download programs, and this PC does not have it.

It is in the Microsoft Store under the name "App Installer". Install it, then open the toolkit again.

Open its Store page now?'
        selected = 'Programs selected: {0} · {1}'; noneSelected = 'Pick the programs you want, then press "Install selected"'
        status = '{0} programs on disc · {1} installed here · release {2}'; notAdmin = ' · ⚠ not running as administrator'; writable = ' · ⚠ running from a folder others can change'
        writableAsk = 'The toolkit is running from a normal folder that any program on this PC could change, and it runs as administrator.

Safer: open the ISO file (double-click) or boot it from the Ventoy USB stick, and run Start.exe from there.'
        alternatives = 'Alternatives to paid apps'; altDesc = 'Type the paid program you are used to and find its free replacement here.'
        extensions = 'Suggested browser add-ons'; extDesc = 'Links to the official stores only. Extensions install inside your browser.'
        selectedPage = 'Selected programs'; selectedDesc = 'These will be installed when you press "Install selected".'
        results = 'Search results'; resultsDesc = 'Results: {0}'; empty = 'Nothing here.'
        qTitle = 'Installing programs'; qSub = 'Finished {0} of {1}…'; qDone = 'Done: {0} installed · {1} failed · {2} needed internet or opened their site'
        qReboot = ' · some programs need a restart'; close = 'Close'; openLog = 'Open log'
        tipWhat = 'What it is'; tipUse = 'Good for'
        drivers = '📶 Network & sound drivers'; driversTip = 'For a fresh PC with no internet or no sound: finds network, Wi-Fi and sound cards and installs their drivers from the disc, offline'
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
        run = '▶ Run'; runTip = 'Run it from the disc without installing it on this PC'
        portablePage = 'Run without installing'; portableDesc = 'Press "▶ Run" and the program opens right away, without installing and without leaving anything in Program Files or the Start menu. Its temporary files are removed when you close the toolkit. Big programs like LibreOffice take a minute or two the first time.'
        runTitle = 'Preparing {0}'; runSub = 'Checking the file and unpacking it to a temporary folder… Big programs take a minute or two the first time; after that they open right away.'; runFailed = 'Could not run it: {0}'
        details = 'Details'; infoTip = 'Show program details'; favPage = 'Favorites'; favDesc = 'Programs you starred ☆. Saved on this PC.'
        favAdd = 'Add to favorites'; favRemove = 'Remove from favorites'; favEmpty = 'No favorites yet. Press ☆ on any card.'
        detVersion = 'Version'; detSize = 'File size'; detLicense = 'License'; detPages = 'Pages'; detStatus = 'Status'; detSource = 'Source'
        detInstalled = 'Installed here (version {0})'; detNotInstalled = 'Not installed'; detOnDisc = 'On the disc'; detSite = 'Official website'
        detSelect = 'Select to install'; detUnselect = 'Unselect'; detClose = 'Close'; detPortable = 'Runs without installing'
        space = 'Needs about {0} of space · {2} free on {1}'; spaceLow = '⚠ Not enough space: needs about {0}, only {2} free on {1}'
        spaceAsk = 'Drive {0} may not have enough space for the selected programs (needs about {1}, {2} free).

Continue anyway?'
        eta = '{0} elapsed · about {1} left'; etaDone = 'Installing took {0}'; toastTitle = 'Installation finished'
        wizard = '✨ Wizard'; wizardTip = 'Pick the right programs with three questions'
        wStep = 'Step {0} of 3'; wBack = 'Back'; wNext = 'Next'; wFinish = 'Select programs'; wSkip = 'Skip'
        w1Title = 'Who is this PC for?'; w1Sub = 'Pick the closest description and we will suggest programs for it.'
        w2Title = 'What will you do on it?'; w2Sub = 'Pick everything that applies. You can change the selection afterwards.'
        w3Title = 'Preferences'; w3Sub = 'Check the last options, then press "Select programs".'
        wEss = 'Essentials for any PC (runtimes, archiver, file search)'; wOss = 'Open source programs only'; wSkipInst = 'Skip programs already installed'
        wReplace = 'Replace the current selection'; wSummary = 'Programs that will be selected: {0} ({1}). Review them on the "Selected programs" page before installing.'
        save = '💾 Save to a USB stick'; saveTip = 'Saves the selected programs, together with this window, to a USB stick, to install them on another PC without internet'
        savePick = 'Choose the USB stick or any folder. The programs are saved in a folder named FreeToolkit inside it.'
        saveTaken = 'There is a folder named FreeToolkit there that this toolkit did not make, so it will not write into it. Choose another place, or rename that folder.'
        saveInside = 'That place is inside the folder of the toolkit itself. Choose another place.'; saveReadonly = 'Nothing can be written there. Choose another place.'
        saveOffline = 'Some of the selected programs are downloaded from the internet, and this PC is offline. Connect it and try again.'
        saveAsk = 'Programs to save: {0}, with whatever they need.
Place: {1}
Free space: {2}

What was saved there before stays, and only newer versions of the selected programs are downloaded.
The saved copies are for your own PCs: the licenses of some programs do not allow passing them on.

Continue?'
        sTitle = 'Saving programs to a USB stick'; sSub = 'Finished {0} of {1}…'; sCheck = 'Checking the files: {0} of {1}…'; sStop = 'Stop after this program'; sStopping = 'Saving will stop after this program…'
        sDone = 'Done: {0} saved · {1} saved before · {2} failed · {3} only from their site'; sStopped = 'Stopped as you asked: {0} saved · {1} saved before · {2} failed · {3} only from their site'
        sDamaged = 'Damaged files on the stick: {0}. The stick may be failing. Delete these files and save their programs again, or use another stick.'
        sHow = 'On the other PC, run Start.cmd from this folder.'; sOpen = 'Open the folder'; sError = 'Saving stopped: {0}'
        saving = 'Saving…'; saved = 'Saved ✓'; kept = 'Saved before'; partial = 'Saved, but something it needs is missing'; site = 'Not in WinGet: get it from its site'; with = 'With it: {0}'
        rHome = '🏠 Home & family'; rStudent = '🎓 Student'; rOffice = '💼 Office work'; rDev = '💻 Developer'; rDesign = '🎨 Designer & creator'; rEng = '📐 Engineer'; rTech = '🛠 Technician'
        uOfficeW = '📄 Documents & office'; uWeb = '🌐 Internet & chat'; uWatch = '🎬 Watching & listening'; uCreate = '🎥 Video editing & content'
        uDesign = '🖌 Design & drawing'; uCode = '⌨ Programming'; uGames = '🎮 Games'; uLearn = '📚 Learning & kids'; uSafe = '🛡 Security & privacy'
        uBackup = '💾 Backup'; uAi = '🤖 AI'; uPhone = '📱 Phone link'; uEng = '📐 Engineering & electronics'; uFix = '🔧 PC maintenance'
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

# ------------------------------------------------------------------ data
$Catalog = Read-FtCatalog $DiscRoot
$script:Medium = if ($Catalog['medium']) { [string]$Catalog['medium'] } else { 'disc' }
$script:L = if ($Lang) { $Lang } else { 'ar' }
$IsAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
# Elevated + files that non-admins can edit = their edits would run as admin: say so (read-only media is safe).
$script:DiscProtected = try { Test-FtDiscProtected $DiscRoot } catch { $false }
$LogDir = Join-Path $env:ProgramData 'FreeToolkit\logs'
if (-not $IsAdmin) { $LogDir = Join-Path $env:TEMP 'FreeToolkit\logs' }
New-Item -ItemType Directory -Force $LogDir | Out-Null
$script:LogPath = $null

# Per-user settings: favorites and whether the first-run wizard was shown.
$SettingsPath = Join-Path $env:APPDATA 'FreeToolkit\settings.json'
$script:Settings = @{ favorites = @(); wizardDone = $false }
try {
    if (Test-Path -LiteralPath $SettingsPath) {
        $j = Get-Content -Raw -LiteralPath $SettingsPath | ConvertFrom-Json
        if ($j.favorites) { $script:Settings.favorites = @($j.favorites) }
        $script:Settings.wizardDone = [bool]$j.wizardDone
    }
} catch { }
function Save-Settings {
    if ($Screenshot) { return }
    try {
        New-Item -ItemType Directory -Force (Split-Path $SettingsPath) | Out-Null
        ConvertTo-Json @{ favorites = @($script:Settings.favorites); wizardDone = [bool]$script:Settings.wizardDone } | Set-Content -LiteralPath $SettingsPath -Encoding UTF8
    } catch { }
}
# Search ignores case, Arabic diacritics and letter variants (أ/إ/آ, ة/ه, ى/ي), so «مثبت» finds «مُثبَّت».
function Get-Norm([string]$s) {
    if (-not $s) { return '' }
    $s = $s.ToLowerInvariant() -replace '[ً-ْـ‎‏]', ''
    $s -replace '[أإآ]', ([string][char]0x0627) -replace 'ة', ([string][char]0x0647) -replace 'ى', ([string][char]0x064A) -replace 'ؤ', ([string][char]0x0648) -replace 'ئ', ([string][char]0x064A)
}

$palette = '#1E4E8C', '#7A3E9D', '#1E9E58', '#C2372F', '#A86400', '#2F6FD1', '#00838F', '#6D4C41'
$Apps = Get-FtInstalledApps
$Items = New-Object System.Collections.Generic.List[object]
$ById = @{}
function Set-ItemFiles($it, $p) {
    # What changes when programs are saved to the folder this window runs from.
    $it.Data = $p; $it.OnDisc = [bool]$p['onDisc']
    $it.Size = if ($p['size']) { [int64]$p['size'] } else { 0 }
    $it.DiscVersion = [string]$p['version']
    $it.CanRun = Test-FtCanRun $p
}
foreach ($p in $Catalog['programs']) {
    $it = New-Object FreeToolkit.ProgramItem
    Set-ItemFiles $it $p
    $it.Id = $p['id']; $it.Name = [string][char]0x200E + $p['name'] + [char]0x200E
    $it.Letter = ([string]$p['name']).Substring(0, 1).ToUpperInvariant()
    $it.AvatarColor = $palette[[Math]::Abs($it.Name.GetHashCode()) % $palette.Count]
    if ($p['icon']) { $ip = Join-Path $DiscRoot ($p['icon'] -replace '/', '\'); if (Test-Path -LiteralPath $ip) { $it.IconPath = $ip } }
    $it.IsOss = ($p['licenseType'] -eq 'oss')
    $it.Order = [int]$p['order']; $it.Pages = @($p['pages'])
    $d = $p['description']
    $it.SearchText = (@($p['name'], $p['id'], $d['ar'], $d['en'], $p['license']) -join ' ').ToLowerInvariant()
    $tp = $p['tip']; $tipText = if ($tp) { (@($tp['ar']) + @($tp['en'])) -join ' ' } else { '' }
    $it.NameNorm = Get-Norm $p['name']
    $it.SearchNorm = Get-Norm (@($p['name'], $p['id'], $d['ar'], $d['en'], $p['license'], $tipText) -join ' ')
    $it.IsFavorite = $script:Settings.favorites -contains $p['id']
    $found = Find-FtInstalled $p $Apps
    if ($found) { $it.Installed = $true; $it.InstalledVersion = $found.Version }
    $it.add_PropertyChanged({ param($s, $e) if ($e.PropertyName -eq 'IsSelected') { Update-Footer } })
    $Items.Add($it); $ById[$it.Id] = $it
}

# ------------------------------------------------------------------ window
$xaml = [IO.File]::ReadAllText((Join-Path $AppDir 'MainWindow.xaml'), [Text.Encoding]::UTF8)
$Win = [Windows.Markup.XamlReader]::Parse($xaml)
$names = 'Logo', 'AppTitle', 'AppSubtitle', 'BtnLang', 'BtnTheme', 'BtnDocs', 'Search', 'SearchHint', 'Nav', 'PageTitle', 'PageDesc',
'ProfilesLabel', 'ProfileButtons', 'ProfileBar', 'BtnClear', 'OssOnly', 'SelectPage', 'Scroller', 'NoteList', 'Cards', 'AltList', 'ExtList', 'EmptyText',
'BtnVerify', 'BtnUpdate', 'BtnSave', 'BtnInstall', 'BtnDrivers', 'SelText', 'StatusText', 'Overlay', 'OvTitle', 'OvSub', 'OvProgress', 'OvLog', 'OvAction', 'OvClose', 'OvList',
'BtnWizard', 'SuggestPop', 'SuggestList', 'ViewHost', 'SpaceText', 'OvEta', 'Details', 'DetShade', 'DetPanel', 'DetShift', 'DetClose', 'DetAvatar', 'DetLetter',
'DetIconBox', 'DetIcon', 'DetName', 'DetDesc', 'DetSelect', 'DetRun', 'DetFav', 'DetSite', 'DetWhatLabel', 'DetWhat', 'DetUseLabel', 'DetUse', 'DetRows',
'Wizard', 'WizCard', 'WStep', 'WDots', 'WTitle', 'WSub', 'WSkip', 'WBack', 'WNext', 'WChips', 'WOpts', 'WSumBox', 'WSummary'
$U = @{}; foreach ($n in $names) { $U[$n] = $Win.FindName($n) }

$fontsUri = New-Object Uri ((Join-Path $AppDir 'fonts') + '\')
$Win.FontFamily = New-Object Windows.Media.FontFamily($fontsUri, './#IBM Plex Sans Arabic, Segoe UI')
$Win.Icon = New-Object Windows.Media.Imaging.BitmapImage (New-Object Uri (Join-Path $AppDir 'icon.ico'))
$U.Logo.Source = New-Object Windows.Media.Imaging.BitmapImage (New-Object Uri (Join-Path $AppDir 'logo.png'))
$Win.TaskbarItemInfo = New-Object System.Windows.Shell.TaskbarItemInfo   # install progress on the taskbar button

$Themes = @{
    light = @{ Bg = '#F4F6FA'; Surface = '#FFFFFF'; Surface2 = '#EBEFF5'; Line = '#DCE2EA'; Text = '#16202E'; SubText = '#5B6778'; Accent = '#1E4E8C'; AccentText = '#FFFFFF'; AccentSoft = '#E3ECF8'; Green = '#1E7F48'; GreenSoft = '#DDF3E6'; Amber = '#8A5200'; AmberSoft = '#FBEED6' }
    dark  = @{ Bg = '#10151D'; Surface = '#18202B'; Surface2 = '#222C39'; Line = '#2C3746'; Text = '#E8EDF4'; SubText = '#9AA6B6'; Accent = '#5B93E0'; AccentText = '#0B1220'; AccentSoft = '#1D3352'; Green = '#5CD08F'; GreenSoft = '#183526'; Amber = '#F0B455'; AmberSoft = '#3A2C14' }
}
function Set-Theme([string]$name) {
    $script:ThemeName = $name
    foreach ($k in $Themes[$name].Keys) {
        $Win.Resources[$k] = [Windows.Media.SolidColorBrush]::new([Windows.Media.Color][Windows.Media.ColorConverter]::ConvertFromString($Themes[$name][$k]))
    }
    $U.BtnTheme.Content = if ($name -eq 'dark') { '☀' } else { '☾' }
}
$sysLight = 1
try { $sysLight = (Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize' -Name AppsUseLightTheme -ErrorAction Stop).AppsUseLightTheme } catch {}
Set-Theme $(if ($Theme) { $Theme } elseif ($sysLight -eq 0) { 'dark' } else { 'light' })

# ------------------------------------------------------------------ views
$script:View = if ($script:Medium -eq 'usb') { 'saved' } else { 'page:' + $Catalog['pages'][0]['id'] }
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
        $it.RunLabel = T 'run'; $it.RunTip = T 'runTip'
        $it.FavTip = if ($it.IsFavorite) { T 'favRemove' } else { T 'favAdd' }; $it.InfoTip = T 'infoTip'
        $meta = @(); if ($it.DiscVersion) { $meta += 'v' + $it.DiscVersion }; if ($it.Size) { $meta += (Format-Size $it.Size) }
        $it.Meta = $meta -join ' · '
        $t = $p['tip']; $lang = if ($script:L -eq 'en') { 'en' } else { 'ar' }
        $pair = if ($t -and $t[$lang]) { @($t[$lang]) } else { @($it.Desc, '') }
        $it.TipWhat = $pair[0]; $it.TipUse = $pair[1]
        $it.TipWhatLabel = T 'tipWhat'; $it.TipUseLabel = T 'tipUse'
        $it.TipFlow = if ($lang -eq 'en') { 'LeftToRight' } else { 'RightToLeft' }
        $tip = $p['license']
        if ($it.Installed -and $it.InstalledVersion) { $tip += "`n$(T 'installed'): $($it.InstalledVersion)" }
        if ($p['notes']) { $tip += "`n$($p['notes'])" }
        $it.Tooltip = $tip
    }
}

function Update-Nav {
    $nav = New-Object System.Collections.Generic.List[object]
    if ($script:Medium -eq 'usb') { $nav.Add([pscustomobject]@{ Key = 'saved'; Icon = '💾'; Title = T 'savedPage'; Count = @($Items | Where-Object OnDisc).Count }) }
    foreach ($pg in $Catalog['pages']) {
        $n = @($Items | Where-Object { $_.Pages -contains $pg['id'] }).Count
        $nav.Add([pscustomobject]@{ Key = 'page:' + $pg['id']; Icon = $pg['icon']; Title = Get-Loc $pg['title']; Count = $n })
    }
    $canRun = @($Items | Where-Object CanRun).Count
    if ($canRun) { $nav.Add([pscustomobject]@{ Key = 'portable'; Icon = '🎒'; Title = T 'portablePage'; Count = $canRun }) }
    $nav.Add([pscustomobject]@{ Key = 'favorites'; Icon = '⭐'; Title = T 'favPage'; Count = @($Items | Where-Object IsFavorite).Count })
    $nav.Add([pscustomobject]@{ Key = 'alternatives'; Icon = '🔁'; Title = T 'alternatives'; Count = @($Catalog['alternatives']).Count })
    $nav.Add([pscustomobject]@{ Key = 'extensions'; Icon = '🧩'; Title = T 'extensions'; Count = @($Catalog['extensions']).Count })
    $nav.Add([pscustomobject]@{ Key = 'selected'; Icon = '✅'; Title = T 'selectedPage'; Count = @($Items | Where-Object IsSelected).Count })
    $script:NavItems = $nav
    $script:NavUpdating = $true
    $U.Nav.ItemsSource = $nav
    $U.Nav.SelectedItem = $nav | Where-Object Key -eq $script:View | Select-Object -First 1
    $script:NavUpdating = $false
}

function New-TextBlock([string]$text, [double]$size = 14, [string]$weight = 'Normal', [string]$brush = 'Text') {
    $t = New-Object Windows.Controls.TextBlock
    $t.Text = $text; $t.FontSize = $size; $t.FontWeight = $weight; $t.TextWrapping = 'Wrap'
    $t.SetResourceReference([Windows.Controls.TextBlock]::ForegroundProperty, $brush)
    $t
}

function Start-Anim($target, $prop, [double]$from, [double]$to, [int]$ms) {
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
    if ($nq.Length -ge 4 -and [FreeToolkit.TextUtil]::Fuzzy($nq, $names)) { return 'near' }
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
        elseif ($nq.Length -ge 4 -and [FreeToolkit.TextUtil]::Fuzzy($nq, $it.SearchNorm)) { 6 }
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

function Show-View {
    $q = $U.Search.Text.Trim()
    $U.Cards.ItemsSource = $null; $U.NoteList.Items.Clear(); $U.AltList.Items.Clear(); $U.ExtList.Items.Clear()
    $U.ProfileBar.Visibility = 'Visible'
    # New content fades and slides in.
    Start-Anim $U.ViewHost ([Windows.UIElement]::OpacityProperty) 0 1 220
    Start-Anim $U.ViewHost.RenderTransform ([Windows.Media.TranslateTransform]::YProperty) 12 0 260
    $list = @(); $ranked = $false
    if ($q) {
        $list = @(Find-Items $q); $ranked = $true
        $script:LastResults = $list
        $U.PageTitle.Text = T 'results'; $U.PageDesc.Text = (T 'resultsDesc') -f $list.Count
        $nq = Get-Norm $q
        $noted = @($Catalog['alternatives'] | Where-Object { $_['note'] -and (Get-AltMatch $_ $nq) -in 'start', 'word' })
        if ($noted.Count -gt 3) { $noted = @() }   # "adobe": too general for notes
        if ($noted -and -not $list) { $U.PageDesc.Text = '' }
        foreach ($a in $noted) { [void]$U.NoteList.Items.Add((New-NoteBox (Get-Loc $a['note']) (Get-AltTitle $a))) }
    } elseif ($script:View -eq 'favorites') {
        $U.PageTitle.Text = "⭐  $(T 'favPage')"; $U.PageDesc.Text = T 'favDesc'
        $list = @($Items | Where-Object IsFavorite)
    } elseif ($script:View -like 'page:*') {
        $pgId = $script:View.Substring(5)
        $pg = $Catalog['pages'] | Where-Object { $_['id'] -eq $pgId } | Select-Object -First 1
        $U.PageTitle.Text = "$($pg['icon'])  $(Get-Loc $pg['title'])"; $U.PageDesc.Text = Get-Loc $pg['description']
        $list = @($Items | Where-Object { $_.Pages -contains $pgId })
    } elseif ($script:View -eq 'selected') {
        $U.PageTitle.Text = T 'selectedPage'; $U.PageDesc.Text = T 'selectedDesc'
        $list = @($Items | Where-Object IsSelected)
    } elseif ($script:View -eq 'saved') {
        $U.PageTitle.Text = "💾  $(T 'savedPage')"; $U.PageDesc.Text = T 'savedDesc'
        $list = @($Items | Where-Object OnDisc)
    } elseif ($script:View -eq 'portable') {
        $U.PageTitle.Text = "🎒  $(T 'portablePage')"; $U.PageDesc.Text = T 'portableDesc'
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
            $ic.ItemTemplate = $Win.Resources['ProgramCard']; $ic.ItemsPanel = $Win.Resources['Wrap']
            $ic.ItemsSource = @(Get-SortedItems $alts)
            [void]$box.Children.Add($ic)
            [void]$U.AltList.Items.Add($box)
        }
        $U.EmptyText.Visibility = 'Collapsed'
        return
    } elseif ($script:View -eq 'extensions') {
        $U.PageTitle.Text = T 'extensions'; $U.PageDesc.Text = T 'extDesc'; $U.ProfileBar.Visibility = 'Collapsed'
        foreach ($x in $Catalog['extensions']) {
            $b = New-Object Windows.Controls.Border; $b.CornerRadius = 10; $b.Padding = 14; $b.Margin = '0,0,0,10'; $b.BorderThickness = 1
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
        $U.EmptyText.Visibility = 'Collapsed'
        return
    }
    if ($U.OssOnly.IsChecked) { $list = @($list | Where-Object IsOss) }
    # @( ) around the whole expression: an 'if' hands back a single item, not a list of one, and ItemsSource needs a list.
    $sorted = @(if ($ranked) { $list } else { Get-SortedItems $list })
    $U.Cards.ItemsSource = $sorted
    $script:VisibleItems = $sorted
    $U.EmptyText.Text = if ($script:View -eq 'favorites' -and -not $q) { T 'favEmpty' } else { T 'empty' }
    $U.EmptyText.Visibility = if ($sorted.Count -or $U.NoteList.Items.Count) { 'Collapsed' } else { 'Visible' }
    $U.Scroller.ScrollToTop()
}

function Update-Footer {
    $sel = @($Items | Where-Object IsSelected)
    if ($sel.Count) {
        $sum = [double](($sel | Measure-Object Size -Sum).Sum)
        $U.SelText.Text = ((T 'selected') -f $sel.Count, (Format-Size $sum)).TrimEnd(' ', '·')
        $U.BtnInstall.IsEnabled = $true; $U.BtnSave.IsEnabled = $true
        # Space counter: installed programs take roughly 2.5x their setup file.
        $script:SpaceNeed = $sum * 2.5
        $script:SpaceFree = try { [double]([IO.DriveInfo]::new($env:SystemDrive)).AvailableFreeSpace } catch { 0 }
        $script:SpaceLow = $script:SpaceFree -gt 0 -and $script:SpaceNeed -gt ($script:SpaceFree - 2GB)
        $U.SpaceText.Text = (T $(if ($script:SpaceLow) { 'spaceLow' } else { 'space' })) -f (Format-Size $script:SpaceNeed), $env:SystemDrive, (Format-Size $script:SpaceFree)
        $U.SpaceText.SetResourceReference([Windows.Controls.TextBlock]::ForegroundProperty, $(if ($script:SpaceLow) { 'Red' } else { 'SubText' }))
        $U.SpaceText.Visibility = if ($sum) { 'Visible' } else { 'Collapsed' }   # no sizes in the small edition
    } else { $U.SelText.Text = T 'noneSelected'; $U.BtnInstall.IsEnabled = $false; $U.BtnSave.IsEnabled = $false; $U.SpaceText.Visibility = 'Collapsed'; $script:SpaceLow = $false }
    if ($script:NavItems) {
        $s = $script:NavItems | Where-Object Key -eq 'selected'
        if ($s -and $s.Count -ne $sel.Count) { $s.Count = $sel.Count; $U.Nav.Items.Refresh() }
    }
}

function Update-Language {
    $Win.FlowDirection = if ($script:L -eq 'ar') { 'RightToLeft' } else { 'LeftToRight' }
    $U.AppTitle.Text = T 'title'; $U.AppSubtitle.Text = T 'subtitle'; $U.SearchHint.Text = T 'search'
    $U.BtnLang.Content = T 'lang'; $U.ProfilesLabel.Text = T 'profiles'; $U.BtnClear.Content = T 'clear'
    $U.OssOnly.Content = T 'ossOnly'; $U.SelectPage.Content = T 'selectPage'
    $U.BtnInstall.Content = T 'install'; $U.BtnUpdate.Content = T 'update'; $U.BtnVerify.Content = T 'verify'; $U.BtnSave.Content = T 'save'; $U.BtnSave.ToolTip = T 'saveTip'
    if ($U.BtnDocs) { $U.BtnDocs.Content = T 'docs' }
    $U.BtnWizard.Content = T 'wizard'; $U.BtnWizard.ToolTip = T 'wizardTip'
    $U.BtnDrivers.Content = T 'drivers'; $U.BtnDrivers.ToolTip = T 'driversTip'
    $Win.Title = "$(T 'title') — $([char]0x200E)$($Catalog['release'])"
    $U.ProfileButtons.Children.Clear()
    foreach ($pr in $Catalog['profiles']) {
        $b = New-Object Windows.Controls.Button; $b.Style = $Win.Resources['ChipBtn']; $b.Content = Get-Loc $pr['title']; $b.Tag = $pr
        $b.add_Click({ param($s) Select-Profile $s.Tag })
        [void]$U.ProfileButtons.Children.Add($b)
    }
    $U.BtnVerify.Visibility = if ($script:Medium -eq 'online') { 'Collapsed' } else { 'Visible' }
    $onDisc = if ($script:Medium -eq 'online') { $Items.Count } else { @($Items | Where-Object OnDisc).Count }
    $U.StatusText.Text = ((T 'status') -f $onDisc, @($Items | Where-Object Installed).Count, $Catalog['release']) + $(if (-not $IsAdmin) { T 'notAdmin' } else { '' }) + $(if (-not $script:DiscProtected) { T 'writable' } else { '' })
    $U.StatusText.ToolTip = $U.StatusText.Text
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
    $it.IsFavorite = -not $it.IsFavorite
    $it.FavTip = if ($it.IsFavorite) { T 'favRemove' } else { T 'favAdd' }
    $script:Settings.favorites = @($Items | Where-Object IsFavorite | ForEach-Object Id)
    Save-Settings
    $f = $script:NavItems | Where-Object Key -eq 'favorites'
    if ($f) { $f.Count = @($script:Settings.favorites).Count; $U.Nav.Items.Refresh() }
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
    $U.DetFav.Content = if ($it.IsFavorite) { "★  $(T 'favRemove')" } else { "☆  $(T 'favAdd')" }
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
    $U.DetRows.Children.Clear(); $U.DetRows.RowDefinitions.Clear()
    $lrm = [string][char]0x200E
    Add-DetRow (T 'detVersion') $(if ($it.DiscVersion) { $lrm + $it.DiscVersion + $lrm })
    Add-DetRow (T 'detSize') (Format-Size $it.Size)
    Add-DetRow (T 'detLicense') ("$($it.LicenseLabel) · $lrm$($p['license'])$lrm")
    Add-DetRow (T 'detStatus') $(if ($it.Installed) { (T 'detInstalled') -f ($lrm + $it.InstalledVersion + $lrm) } else { T 'detNotInstalled' })
    Add-DetRow (T 'detSource') $(if ($it.OnDisc) { T 'detOnDisc' } elseif (Get-FtWingetId $p) { T 'notOnDisc' } else { T 'opensSite' })
    if ($it.CanRun) { Add-DetRow '▶' (T 'detPortable') }
    $pageNames = @($Catalog['pages'] | Where-Object { $it.Pages -contains $_['id'] } | ForEach-Object { Get-Loc $_['title'] })
    Add-DetRow (T 'detPages') ($pageNames -join (T 'sep'))
    Update-DetailButtons
    $U.DetRun.Content = T 'run'; $U.DetRun.Visibility = if ($it.CanRun) { 'Visible' } else { 'Collapsed' }
    $U.DetSite.Content = "🌐  $(T 'detSite')"; $U.DetSite.Visibility = if ($p['homepage']) { 'Visible' } else { 'Collapsed' }
    $U.DetClose.ToolTip = T 'detClose'
    $U.Details.Visibility = 'Visible'
    if (-not $NoAnim) {
        Start-Anim $U.DetShade ([Windows.UIElement]::OpacityProperty) 0 1 200
        Start-Anim $U.DetPanel ([Windows.UIElement]::OpacityProperty) 0 1 220
        Start-Anim $U.DetShift ([Windows.Media.TranslateTransform]::XProperty) 60 0 280
    }
}
function Close-Details { $U.Details.Visibility = 'Collapsed' }

# ------------------------------------------------------------------ first-run wizard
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

function New-Chip([string]$text, [bool]$on, $tag) {
    $c = New-Object Windows.Controls.Primitives.ToggleButton
    $c.Style = $Win.Resources['Chip']; $c.Content = $text; $c.IsChecked = $on; $c.Tag = $tag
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
            $c = New-Chip (T $WizRoles[$k][0]) ($w.role -eq $k) $k
            $c.add_Click({ param($s) $script:Wiz.role = $s.Tag; $script:Wiz.uses = @($WizRoles[$s.Tag][1]); Show-WizardStep })
            [void]$U.WChips.Children.Add($c)
        }
    } elseif ($w.step -eq 2) {
        foreach ($k in $WizUses.Keys) {
            $c = New-Chip (T $WizUses[$k][0]) ($w.uses -contains $k) $k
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
        if ($script:Wiz.replace) { foreach ($it in $Items) { $it.IsSelected = $false } }
        foreach ($it in $picks) { $it.IsSelected = $true }
        $script:View = 'selected'; $U.Search.Text = ''
        Update-Nav; Show-View
    }
    $script:Settings.wizardDone = $true; Save-Settings
    $U.Wizard.Visibility = 'Collapsed'
}

# ------------------------------------------------------------------ search suggestions
function Update-Suggest {
    $q = $U.Search.Text.Trim()
    $top = @($script:LastResults | Select-Object -First 6)
    if (-not $q -or -not $top -or -not $U.Search.IsKeyboardFocusWithin) { $U.SuggestPop.IsOpen = $false; return }
    $U.SuggestList.ItemsSource = $top
    $U.SuggestPop.IsOpen = $true
}

function Select-Profile($pr) {
    $pages = @($pr['pages'])
    foreach ($it in $Items) { if (@($it.Pages | Where-Object { $pages -contains $_ }).Count) { $it.IsSelected = $true } }
}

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
    $queue = New-Object System.Collections.ObjectModel.ObservableCollection[object]
    foreach ($p in $ordered) {
        $q = New-Object FreeToolkit.QueueItem; $q.Name = [string][char]0x200E + $p['name'] + [char]0x200E; $q.Program = $p; $q.Status = T 'waiting'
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
            $q.IsRunning = $true; $q.Status = $sync.labels.running
            $r = Install-FtProgram $q.Program $sync.disc $sync.log -DryRun:$sync.dry -AllowOnline:$online
            $q.IsRunning = $false
            $q.Status = $sync.labels[$r.status]; $q.StatusColor = $colors[$r.status]
            if ($r.status -in 'failed', 'opened', 'online', 'needsNet' -or $sync.dry) { $q.Detail = $r.message }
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
    $queue = New-Object System.Collections.ObjectModel.ObservableCollection[object]
    foreach ($p in $ordered) {
        $q = New-Object FreeToolkit.QueueItem; $q.Name = [string][char]0x200E + $p['name'] + [char]0x200E; $q.Program = $p; $q.Status = T 'waiting'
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
                param($i) $q = $sync.queue[$i]; $q.IsRunning = $true; $q.Status = $sync.labels.saving
            } {
                param($i, $r)
                $q = $sync.queue[$i]; $q.IsRunning = $false; $q.Status = $sync.labels[$r.status]; $q.StatusColor = $colors[$r.status]
                $d = @(if ($r.status -ne 'site' -and $r.message) { [string][char]0x200E + $r.message + [char]0x200E }) + @(if ($r.with) { $sync.labels.with -f (@($r.with) -join $sync.labels.sep) })
                $q.Detail = $d -join ' · '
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
                else { $U.OvSub.Text = (T 'vBad') -f $bad.Count; $U.OvList.ItemsSource = @($bad | ForEach-Object { $q = New-Object FreeToolkit.QueueItem; $q.Name = $_; $q.Status = '✗'; $q.StatusColor = '#C2372F'; $q }) }
            }
            return
        }
        if ($j.kind -eq 'save') {
            $total = @($j.queue).Count; $el = [DateTime]::Now - $script:QueueStart
            if ($j.checkOf) {
                $U.OvProgress.Maximum = $j.checkOf; $U.OvProgress.Value = $j.checkN; $U.OvSub.Text = (T 'sCheck') -f $j.checkN, $j.checkOf
                if (-not $j.finished) { $U.OvClose.IsEnabled = $false }
            } else {
                $U.OvProgress.Maximum = [Math]::Max(1, $total); $U.OvProgress.Value = $j.done
                $U.OvSub.Text = if ($j.stop) { T 'sStopping' } else { (T 'sSub') -f $j.done, $total }
                $Win.TaskbarItemInfo.ProgressValue = $j.done / [Math]::Max(1, $total)
            }
            $left = if ($j.done -gt 0) { Format-Span ([TimeSpan]::FromSeconds($el.TotalSeconds / $j.done * ($total - $j.done))) } else { '…' }
            $U.OvEta.Text = (T 'eta') -f (Format-Span $el), $left
            if ($j.finished) {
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
                        $U.OvList.ItemsSource = @($bad | ForEach-Object { $q = New-Object FreeToolkit.QueueItem; $q.Name = $_; $q.Status = '✗'; $q.StatusColor = '#C2372F'; $q })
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
        if ($j.finished) {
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
            foreach ($it in $Items) { $f = Find-FtInstalled $it.Data $script:Apps; if ($f) { $it.Installed = $true; $it.InstalledVersion = $f.Version } }
            foreach ($id in $j.results.Keys) { if ($j.results[$id] -notin 'failed', 'needsNet' -and $ById[$id]) { $ById[$id].IsSelected = $false } }
            Update-Footer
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
        $U.OvList.ItemsSource = @($newer | ForEach-Object { $q = New-Object FreeToolkit.QueueItem; $q.Name = $_.Name; $q.Detail = "$($_.InstalledVersion)  →  $($_.DiscVersion)"; $q })
        $U.OvAction.Content = T 'uFromDisc'; $U.OvAction.Visibility = 'Visible'; $U.OvAction.Tag = $newer
    }
}

# ------------------------------------------------------------------ events
$U.Nav.add_SelectionChanged({
        if ($script:NavUpdating -or -not $U.Nav.SelectedItem) { return }
        $script:View = $U.Nav.SelectedItem.Key
        if ($U.Search.Text) { $U.Search.Text = '' } else { Show-View }
    })
# Search runs a moment after typing stops, then shows the best matches under the box.
$script:SearchTimer = New-Object Windows.Threading.DispatcherTimer
$script:SearchTimer.Interval = [TimeSpan]::FromMilliseconds(180)
$script:SearchTimer.add_Tick({ $script:SearchTimer.Stop(); Show-View; Update-Suggest })
$U.Search.add_TextChanged({
        $U.SearchHint.Visibility = if ($U.Search.Text) { 'Collapsed' } else { 'Visible' }
        $script:SearchTimer.Stop(); $script:SearchTimer.Start()
    })
$U.Search.add_PreviewKeyDown({
        param($s, $e)
        if ($e.Key -eq 'Down' -and $U.SuggestPop.IsOpen) { $U.SuggestList.SelectedIndex = 0; $U.SuggestList.Focus() | Out-Null; $e.Handled = $true }
        elseif ($e.Key -in 'Escape', 'Return') { $U.SuggestPop.IsOpen = $false }
    })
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
$U.DetSelect.add_Click({ $script:DetItem.IsSelected = -not $script:DetItem.IsSelected; Update-DetailButtons })
$U.DetFav.add_Click({ Switch-Favorite $script:DetItem })
$U.DetRun.add_Click({ Close-Details; Start-PortableRun $script:DetItem })
$U.DetSite.add_Click({ $h = [string]$script:DetItem.Data['homepage']; if ($h -match '^https?://') { Start-Process $h } })
$U.BtnWizard.add_Click({ Show-Wizard })
$U.WSkip.add_Click({ Close-Wizard $false })
$U.WBack.add_Click({ if ($script:Wiz.step -gt 1) { $script:Wiz.step--; Show-WizardStep } })
$U.WNext.add_Click({ if ($script:Wiz.step -lt 3) { $script:Wiz.step++; Show-WizardStep } else { Close-Wizard $true } })
$Win.add_PreviewKeyDown({
        param($s, $e)
        if ($e.Key -ne 'Escape') { return }
        if ($U.Details.Visibility -eq 'Visible') { Close-Details; $e.Handled = $true }
        elseif ($U.Wizard.Visibility -eq 'Visible') { Close-Wizard $false; $e.Handled = $true }
    })
$U.OssOnly.add_Click({ Show-View })
$U.SelectPage.add_Click({
        $on = [bool]$U.SelectPage.IsChecked
        foreach ($it in @($script:VisibleItems)) { $it.IsSelected = $on }
    })
$U.BtnClear.add_Click({ foreach ($it in $Items) { $it.IsSelected = $false }; $U.SelectPage.IsChecked = $false; if ($script:View -eq 'selected') { Show-View } })
$U.BtnLang.add_Click({ $script:L = if ($script:L -eq 'ar') { 'en' } else { 'ar' }; Update-Language })
$U.BtnTheme.add_Click({ Set-Theme $(if ($script:ThemeName -eq 'dark') { 'light' } else { 'dark' }) })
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
$U.BtnUpdate.add_Click({ Start-UpdateAll })
$U.BtnVerify.add_Click({ Start-Verify })
if ($Catalog['drivers']) {
    $U.BtnDrivers.Visibility = 'Visible'
    $U.BtnDrivers.add_Click({
            $d = $Catalog['drivers']
            $answer = [Windows.MessageBox]::Show($Win, (T 'driversAsk'), (T 'drivers'), 'YesNo', 'Information')
            if ($answer -ne 'Yes') { return }
            # SDIO runs straight from the read-only disc; logs and temporary files go to the toolkit's work folder.
            $exe = Join-Path $DiscRoot (($(if ([Environment]::Is64BitOperatingSystem) { $d['app64'] } else { $d['app32'] })) -replace '/', '\')
            $tmp = Join-Path (Get-FtWorkRoot) 'SDIO'   # admin-only: SDIO installs what it unpacks there
            New-Item -ItemType Directory -Force $tmp | Out-Null
            Start-Process $exe -WorkingDirectory (Split-Path $exe -Parent) -ArgumentList "-log_dir:`"$tmp\logs`"", "-output_dir:`"$tmp\txt`"", "-extractdir:`"$tmp\extract`"", '-preservecfg', '-nosnapshot', '-license:1', "-lang:$(if ($script:L -eq 'en') { 'english' } else { 'arabic' })"
        })
}
$U.OvClose.add_Click({
        if ($script:Job -and $script:Job.kind -eq 'save' -and -not $script:Job.finished) { $script:Job.stop = $true; $U.OvClose.IsEnabled = $false; return }
        $U.Overlay.Visibility = 'Collapsed'; if ($script:View -eq 'selected') { Show-View }
    })
$U.OvLog.add_Click({ if ($script:LogPath -and (Test-Path $script:LogPath)) { Start-Process notepad.exe $script:LogPath } })
$U.OvAction.add_Click({ $list = $U.OvAction.Tag; if ($list -is [string]) { Start-Process explorer.exe "`"$list`"" } elseif ($list) { Start-InstallQueue @($list) } })
$Win.add_Closing({ param($s, $e) if ($script:Job -and -not $script:Job.finished) { $e.Cancel = $true } })
# "▶ Run" buttons live inside the card template: catch their clicks here.
$Win.AddHandler([Windows.Controls.Primitives.ButtonBase]::ClickEvent, [Windows.RoutedEventHandler]{
        param($s, $e)
        $b = $e.OriginalSource
        if ($b -is [Windows.Controls.Button] -and $b.Tag -in 'run', 'fav', 'info' -and $b.DataContext -is [FreeToolkit.ProgramItem]) {
            $e.Handled = $true
            switch ($b.Tag) {
                'run' { Start-PortableRun $b.DataContext }
                'fav' { Switch-Favorite $b.DataContext }
                'info' { Show-Details $b.DataContext }
            }
        }
    })
# Leave nothing behind from "run without installing" (folders of programs still open are kept).
$script:KeepRunDirs = @()
if (-not $Screenshot) {
    try { Clear-FtRunCache } catch { }
    $Win.add_Closed({ try { Clear-FtRunCache $script:KeepRunDirs } catch { } })
}

# ------------------------------------------------------------------ start
$Win.add_Closed({ if ($script:ToastIcon) { try { $script:ToastIcon.Dispose() } catch { } } })
if ($Page) { $script:View = if ($Page -match ':' -or $Page -in 'alternatives', 'extensions', 'selected', 'portable', 'favorites', 'saved') { $Page } else { "page:$Page" } }
Update-Language
if ($SelectProfile) { Select-Profile ($Catalog['profiles'] | Where-Object { $_['id'] -eq $SelectProfile }) }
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
                    $script:View = 'favorites'; Update-Nav; Show-View; $script:ShotTimer.Interval = [TimeSpan]::FromSeconds(1); return
                }
                elseif ($ShowOverlay -like 'wizard*') {
                    $n = if ($ShowOverlay -match '\d$') { [int]"$($ShowOverlay[-1])" } else { 1 }
                    Show-Wizard $n; $script:ShotTimer.Interval = [TimeSpan]::FromSeconds(1); return
                }
                elseif ($ShowOverlay -eq 'tip') {
                    # Open the hover card of the second program card, as if the mouse rested on it.
                    $cont = $U.Cards.ItemContainerGenerator.ContainerFromIndex(1)
                    $stack = New-Object System.Collections.Stack; $stack.Push($cont); $cb = $null
                    while ($stack.Count -and -not $cb) {
                        $v = $stack.Pop(); if ($v -is [Windows.Controls.CheckBox]) { $cb = $v; break }
                        for ($i = 0; $i -lt [Windows.Media.VisualTreeHelper]::GetChildrenCount($v); $i++) { $stack.Push([Windows.Media.VisualTreeHelper]::GetChild($v, $i)) }
                    }
                    if ($cb) { $cb.ToolTip.PlacementTarget = $cb; $cb.ToolTip.Placement = 'Bottom'; $cb.ToolTip.IsOpen = $true }
                    $script:ShotTimer.Interval = [TimeSpan]::FromSeconds(2); return
                }
                if ($ShowOverlay) { $script:ShotTimer.Interval = [TimeSpan]::FromSeconds(10) }
                return
            }
            if ($script:ShotUntilDone) { if (-not $script:Job -or $script:Job.finished) { $script:ShotUntilDone = $false }; return }   # one more tick: the page behind is drawn again
            $script:ShotTimer.Stop()
            # Real screen capture of the window, exactly as the user sees it.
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
    $Win.Topmost = $true; $Win.WindowStartupLocation = 'Manual'; $Win.Left = 20; $Win.Top = 20
    $Win.add_ContentRendered({ $script:ShotTimer.Start() })
}
if (-not $script:Settings.wizardDone -and -not $Screenshot) {
    # First start on this PC: offer the three-question wizard (Skip or Esc closes it for good).
    $Win.add_ContentRendered({ Show-Wizard })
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
