#requires -Version 7
# Writes docs\اقرأني.html on the disc and in the small edition: how to use it, and every program with its license and official site.
param([Parameter(Mandatory)][string]$Catalog, [Parameter(Mandatory)][string]$Out)
$ErrorActionPreference = 'Stop'
$c = Get-Content -Raw $Catalog | ConvertFrom-Json -AsHashtable
function Enc([string]$s) { [System.Net.WebUtility]::HtmlEncode($s) }
function Size($b) { if (-not $b) { '' } elseif ($b -ge 1GB) { '{0:0.0} GB' -f ($b / 1GB) } else { '{0:0} MB' -f [Math]::Max(1, $b / 1MB) } }

$onDisc = @($c.programs | Where-Object onDisc).Count
$online = $c.medium -eq 'online'   # the small edition: no programs in it, no versions, sizes or hashes to list
$sections = foreach ($pg in $c.pages) {
    $rows = $c.programs | Where-Object { $_.pages -contains $pg.id } |
        Sort-Object @{ e = { if ($_.licenseType -eq 'oss') { 0 } else { 1 } } }, order | ForEach-Object {
            $badge = if ($_.licenseType -eq 'oss') { '<span class="b oss">مفتوح المصدر</span>' } else { '<span class="b free">مجاني</span>' }
            $where = if ($_.onDisc) { 'على الأسطوانة' } elseif ($_.source.type -ne 'winget' -and -not $_.source.wingetId) { '<span class="dl">يُفتح موقعه الرسمي</span>' } elseif ($online) { 'عبر WinGet' } else { '<span class="dl">يُنزَّل عند التثبيت</span>' }
            $site = if ($_.homepage) { "<a href=""$(Enc $_.homepage)"">الموقع الرسمي</a>" } else { '' }
            $lic = if ($_.licenseUrl) { "<a href=""$(Enc $_.licenseUrl)"">$(Enc $_.license)</a>" } else { Enc $_.license }
            $file = if ($online) { '' } else { "<td dir=""ltr"">$(Enc $_.version)</td><td>$(Size $_.size)</td>" }
            "<tr><td dir=""ltr"" class=""n"">$(Enc $_.name)</td><td>$(Enc $_.description.ar)</td><td>$badge $lic</td>$file<td>$where</td><td>$site</td></tr>"
        }
    @"
<h2 id="$($pg.id)">$($pg.icon) $(Enc $pg.title.ar) <small>$(Enc $pg.description.ar)</small></h2>
<table><thead><tr><th>البرنامج</th><th>الاستخدام</th><th>الرخصة</th>$(if (-not $online) { '<th>الإصدار</th><th>الحجم</th>' })<th>المكان</th><th></th></tr></thead><tbody>
$($rows -join "`n")
</tbody></table>
"@
}
$toc = ($c.pages | ForEach-Object { "<a href=""#$($_.id)"">$($_.icon) $(Enc $_.title.ar)</a>" }) -join ' '

$html = @"
<!doctype html>
<html lang="ar" dir="rtl"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<title>حقيبة البرامج الحرّة — اقرأني</title>
<style>
@font-face { font-family: Plex; src: url("../app/fonts/IBMPlexSansArabic-Regular.ttf"); }
@font-face { font-family: Plex; font-weight: 700; src: url("../app/fonts/IBMPlexSansArabic-Bold.ttf"); }
:root { --bg:#f4f6fa; --s:#fff; --t:#16202e; --m:#5b6778; --l:#dce2ea; --a:#1e4e8c; --g:#1e7f48; --gs:#ddf3e6; --bs:#e3ecf8; --am:#8a5200; }
@media (prefers-color-scheme: dark) { :root { --bg:#10151d; --s:#18202b; --t:#e8edf4; --m:#9aa6b6; --l:#2c3746; --a:#7fb0f0; --g:#5cd08f; --gs:#183526; --bs:#1d3352; --am:#f0b455; } }
body { font-family: Plex, "Segoe UI", Tahoma, sans-serif; background: var(--bg); color: var(--t); margin: 0; line-height: 1.7; }
main { max-width: 1100px; margin: auto; padding: 24px 16px 60px; }
header { display: flex; gap: 14px; align-items: center; }
header img { width: 56px; height: 56px; }
h1 { margin: 0; font-size: 28px; } h2 { margin-top: 36px; font-size: 21px; } h2 small { color: var(--m); font-size: 14px; font-weight: 400; margin-inline-start: 8px; }
.card { background: var(--s); border: 1px solid var(--l); border-radius: 12px; padding: 16px 20px; margin: 16px 0; }
.toc a { display: inline-block; margin: 4px 0 4px 10px; color: var(--a); text-decoration: none; }
table { width: 100%; border-collapse: collapse; background: var(--s); border: 1px solid var(--l); border-radius: 10px; overflow: hidden; font-size: 14px; }
th, td { padding: 7px 10px; border-bottom: 1px solid var(--l); text-align: start; vertical-align: top; }
th { background: var(--bs); font-weight: 700; }
td.n { font-weight: 700; text-align: left; white-space: nowrap; }
a { color: var(--a); }
.b { display: inline-block; border-radius: 5px; padding: 0 6px; font-size: 12px; }
.oss { background: var(--gs); color: var(--g); } .free { background: var(--bs); color: var(--a); } .dl { color: var(--am); }
code { background: var(--bs); padding: 1px 6px; border-radius: 4px; direction: ltr; unicode-bidi: embed; }
.wrap { overflow-x: auto; }
</style></head><body><main>
<header><img src="../app/logo.png" alt=""><div><h1>حقيبة البرامج الحرّة</h1><div style="color:var(--m)">Free Toolkit · إصدار $(Enc $c.release) · عدد البرامج: $($c.programs.Count)$(if (-not $online) { "، منها $onDisc على الأسطوانة" })</div></div></header>

<div class="card">
$(if ($online) { @'
<p>هذه <b>النسخة الصغيرة</b> من الحقيبة: فيها الواجهة وقائمة البرامج، وليس فيها أي برنامج. تختار ما تريد، فتنزّله الحقيبة من مصدره الرسمي عبر WinGet وتثبّته. كل ما في القائمة <b>مجاني أو مفتوح المصدر</b>، ولا توجد أي برامج مقرصنة.</p>
<h3>طريقة الاستخدام</h3>
<ol>
<li>فُكّ ضغط الملف كله أولًا، ثم شغّل <code>Start.cmd</code> من المجلد الجديد ووافق على صلاحيات المسؤول. قد يسألك ويندوز عن الملف لأنه نُزِّل من الإنترنت.</li>
<li>اضغط على أي برنامج فيدخل إلى الحقيبة في أسفل النافذة، أو ابدأ من الصفحة الرئيسية بمجموعة جاهزة مثل «جهاز جديد» أو «طالب».</li>
<li>اضغط «تثبيت». تُنزَّل البرامج وتُثبَّت واحدًا تلو الآخر <b>دون الحاجة إلى الضغط على Next</b>. يقارن WinGet كل ملف ببصمته المسجَّلة قبل تثبيته.</li>
<li>يحدّث زر «تحديث جميع البرامج» البرامجَ من مواقعها الرسمية (<code>winget upgrade --all</code>).</li>
<li>البرامج المعلَّمة بـ «يُفتح موقعه الرسمي» ليست في WinGet، فتفتح الحقيبة صفحتها لتنزّلها بنفسك.</li>
</ol>
<p>تحتاج الحقيبة إلى الإنترنت وإلى أداة WinGet، وهي موجودة في Windows 11 والإصدارات الحديثة من Windows 10. إن لم تكن على جهازك فثبّت «App Installer» من متجر Microsoft.</p>
'@ } else { @"
<p>أسطوانة تضم برامج <b>مجانية ومفتوحة المصدر فقط</b>، وملفاتها هي النسخ <b>الرسمية</b> من مواقع الشركات والمطوّرين، نُزِّلت عبر WinGet أو من صفحات ناشريها وسُجّلت بصمة SHA256 لكل ملف. ومن الاستثناءات في القائمة أدناه (ويبيّن عمود «المكان» ما هو على الأسطوانة منها): FFmpeg من إعداد Gyan Doshi، و OpenSSL من إعداد Shining Light Productions، و LosslessCut و mpv من إعداد متطوعين، و PostgreSQL من شركة EDB، و MSI Afterburner من موقع مرآة (mirror). لا توجد أي برامج مقرصنة.</p>
$(if ($c.edition -eq 'public') { '<p><b>صُنعت هذه الأسطوانة لتُوزَّع مجانًا</b>، ولا تضم إلا البرامج التي تسمح رخصها بتوزيعها. وتحتاج بعض برامجها، مثل LibreOffice، إلى مكتبة &lrm;.NET أو Visual C++&lrm; من Microsoft، وهما ليستا على الأسطوانة. فإن لم تكن المكتبة على الجهاز فاتصل بالإنترنت قبل تثبيت هذه البرامج.</p>' } else { '<p><b>هذه نسخة شخصية لأجهزتك أنت فقط</b>، لأن فيها برامج مجانية لا يسمح ناشروها بتوزيعها. ولصنع أسطوانة لغيرك ابنِها بالخيار <code>-Edition public</code>.</p>' })
<h3>طريقة الاستخدام</h3>
<ol>
<li>افتح ملف ISO بالنقر المزدوج (يفتحه ويندوز كأنه أسطوانة)، ثم شغّل <code>Start.exe</code> ووافق على صلاحيات المسؤول مرة واحدة. <b>إذا منع برنامج الحماية تشغيل Start.exe</b> (وهو إنذار كاذب لأنه غير موقّع رقميًا)، فشغّل <code>Start.cmd</code> بدلًا منه، وسيفتح البرنامج نفسه.</li>
<li>اضغط على أي برنامج فيدخل إلى الحقيبة في أسفل النافذة، أو ابدأ من الصفحة الرئيسية بمجموعة جاهزة مثل «جهاز جديد» أو «طالب».</li>
<li>اضغط «تثبيت». تُثبَّت البرامج واحدًا تلو الآخر <b>دون الحاجة إلى الضغط على Next</b>، ودون إنترنت$(if ($c.edition -eq 'public') { ' إلا ما ذُكر أعلاه' }).</li>
<li>يحدّث زر «تحديث جميع البرامج» البرامجَ من مواقعها الرسمية إذا توفر الإنترنت (<code>winget upgrade --all</code>)، أو من الأسطوانة إذا لم يتوفر. والأمر نفسه موجود في <code>tools\update-all.cmd</code>.</li>
<li>البرامج المعلَّمة بـ «يُنزَّل عند التثبيت» ليست داخل الأسطوانة: يُنزَّل معظمها عبر WinGet وقت التثبيت إذا توفر الإنترنت، وبعضها، مثل DaVinci Resolve، تفتح الحقيبة صفحته الرسمية لتنزّله بنفسك.</li>
</ol>
"@ })
<h3>💾 الحفظ على فلاشة لجهاز بلا إنترنت</h3>
<p>اختر البرامج واضغط «حفظ على فلاشة»، ثم اختر ذاكرة USB أو أي مجلد. تُحفظ هناك، في مجلد اسمه <code>FreeToolkit</code>، البرامج التي اخترتها وما تحتاج إليه وهذه النافذة نفسها. وعلى الجهاز الآخر شغّل <code>Start.cmd</code> من ذلك المجلد، فتُثبَّت البرامج دون إنترنت. وإذا حفظت على الذاكرة نفسها مرة أخرى فلا يُنزَّل إلا ما تغيّر. <b>ما تحفظه لأجهزتك أنت</b>، لأن رخص بعض البرامج لا تسمح بتوزيعها. ولا تثبّت من ذاكرة مرّت على جهاز لا تثق به.</p>
<h3>✨ أدوات تسهّل الاختيار</h3>
<ul>
<li><b>الحقيبة:</b> فيها صور البرامج التي اخترتها. اضغط على صورة برنامج لإخراجه، أو على كلمة «في الحقيبة» لمراجعتها كلها.</li>
<li><b>ساعدني في الاختيار:</b> في الصفحة الرئيسية. ثلاثة أسئلة (لمن الجهاز، وماذا ستفعل عليه، وتفضيلاتك)، ثم تمتلئ الحقيبة بالبرامج المناسبة لتراجعها قبل التثبيت.</li>
<li><b>بطاقات أو قائمة:</b> زران أعلى كل صفحة يبدّلان طريقة العرض، وتتذكر الحقيبة اختيارك واللغة والألوان.</li>
<li><b>لوحة التفاصيل:</b> اضغط ⓘ على أي بطاقة لترى الوصف الكامل والإصدار والحجم والرخصة والحالة، مع أزرار الإضافة إلى الحقيبة والتشغيل والموقع الرسمي.</li>
<li><b>المفضلة:</b> اضغط ☆ على أي بطاقة لإضافتها إلى صفحة «المفضلة»، وتُحفظ على الجهاز.</li>
<li><b>البحث الفوري:</b> تظهر النتائج أثناء الكتابة مع اقتراحات أسفل خانة البحث، ويتسامح البحث مع الأخطاء الإملائية البسيطة والتشكيل والهمزات.</li>
$(if (-not $online) { '<li><b>عدّاد المساحة:</b> يعرض المساحة التقريبية التي تحتاجها برامج الحقيبة والمساحة المتاحة، وينبّهك إذا لم تكفِ.</li>' })
<li><b>متابعة التثبيت:</b> الوقت المنقضي والمتبقي، وشريط التقدم على أيقونة شريط المهام، وإشعار من ويندوز عند الانتهاء.</li>
</ul>$(if (-not $online) { @'
<h3>🎒 التشغيل دون تثبيت (البرامج المحمولة)</h3>
<p>على البرامج المحمولة زر <b>«تشغيل»</b>، وكلها مجمّعة في صفحة «التشغيل دون تثبيت». يفتح هذا الزر البرنامج مباشرة دون تثبيته: لا يُنسخ إلى Program Files، ولا يُنشأ له اختصار، ولا يظهر في «إزالة البرامج». يُفكّ البرنامج في مجلد مؤقت (<code>%ProgramFiles%\FreeToolkitWork\run</code>، لا يكتب فيه إلا المسؤول، حتى لا يستبدل أحد الملفات قبل تشغيلها)، ويُحذف هذا المجلد عند إغلاق الحقيبة. بعض البرامج مثل OBS و VS Code و Krita و PortableGit معها نسخة محمولة رسمية من المطوّر داخل الأسطوانة. وبرامج أخرى مثل LibreOffice و VLC و Inkscape و Blender يُفكّ ملف تثبيتها دون تثبيت (administrative install)، ويستغرق ذلك دقيقة أو دقيقتين في المرة الأولى. أدوات سطر الأوامر (adb و ffmpeg و yt-dlp) تُفتح في نافذة أوامر جاهزة. والمجموعات التي تضم أدوات كثيرة (Sysinternals و TestDisk) يُفتح مجلدها لتختار الأداة التي تريدها.</p>
'@ })
$(if ($c.drivers) { @"
<h3>📶 تعريفات الشبكة والصوت (دون إنترنت)</h3>
<p>لجهاز مُثبَّت حديثًا بلا إنترنت (بطاقة الشبكة أو الواي فاي بلا تعريف) أو بلا صوت: اضغط «تعريفات الشبكة والصوت» في الصفحة الرئيسية. سيُفتح <b>Snappy Driver Installer Origin</b> من الأسطوانة، وهو يعمل دون إنترنت. حدّد تعريفات الشبكة (LAN / WLAN) والصوت التي تظهر ناقصة واضغط «تثبيت»، ثم أعد تشغيل الجهاز إذا طُلب منك ذلك.</p>
<p>داخل الأسطوانة $(@($c.drivers.packs).Count) حزمة تعريفات ($($c.drivers.sizeGB) GB): بطاقات الشبكة السلكية (Intel و Realtek وغيرها)، والواي فاي، والبلوتوث، والصوت (Realtek و Intel Smart Sound و Conexant و IDT و VIA و C-Media و Creative و HDMI). ويمكنك تشغيله يدويًا أيضًا من <code>$(Enc ($c.drivers.app64 -replace '/', '\'))</code>.</p>
"@ })
$(if (-not $online) { @'
<h3>التحقق من سلامة الأسطوانة</h3>
<p>اضغط «التحقق من سلامة الأسطوانة» داخل البرنامج، أو قارن أي ملف بنفسك بالبصمة الموجودة في <code>SHA256SUMS.txt</code>:<br>
<code>Get-FileHash -Algorithm SHA256 "packages\7zip.7zip\..."</code></p>
'@ })
<p>يُحفظ سجل التثبيت في <code>%ProgramData%\FreeToolkit\logs</code>. والبرامج التي لا تحتاج إلى ملف تثبيت (المحمولة) تُنسخ إلى <code>%ProgramFiles%\$(if ($online) { 'WinGet\Packages' } else { 'FreeToolkit' })</code> ويُنشأ لها اختصار في قائمة ابدأ تحت «Free Toolkit».</p>
<p style="color:var(--m)">لكل برنامج رخصته الخاصة (مكتوبة في الجدول ورابطها بجانبها). <span class="b oss">مفتوح المصدر</span> يعني أن كوده منشور برخصة حرة، و<span class="b free">مجاني</span> يعني أنه مجاني للاستخدام لكنه ليس مفتوح المصدر. اعتمد اختيار البرامج على قوائم <a href="https://mutaz.net/free-programs/">موقع معتز</a> و SourceForge مرجعًا.</p>
<p style="color:var(--m)">كود الأداة وسكربت بناء الأسطوانة على GitHub: <a href="https://github.com/micro4tricks-ai/free-toolkit" dir="ltr">github.com/micro4tricks-ai/free-toolkit</a>. والكود برخصة MIT، ونصها في <code>app\LICENSE.txt</code>، ولا تشمل البرامج نفسها.</p>
</div>

<div class="toc card">$toc</div>
<div class="wrap">
$($sections -join "`n")
</div>
</main></body></html>
"@
Set-Content -LiteralPath $Out -Value $html -Encoding utf8
