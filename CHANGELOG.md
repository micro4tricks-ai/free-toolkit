# Changelog · سجل التغييرات

Changes to the toolkit itself. Each disc also carries its own list of the program versions that changed since the previous build.

تغييرات الأداة نفسها. وتحمل كل أسطوانة قائمتها الخاصة بإصدارات البرامج التي تغيّرت منذ البناء السابق.

## 2027-01-02

- Seven more programs, 286 in all: Manager.io (accounting), QElectroTech (electrical diagrams), AB Download Manager, SimulIDE (Arduino and PIC circuits), GanttProject, MultiDrive (copies and erases disks) and Lunacy (screen design without internet). The rows for QuickBooks, AutoCAD Electrical and Microsoft Project, which had no program, now have one. Each card says what its program cannot do. Manager.io, MultiDrive and Lunacy are left out of a `-Edition public` disc.
- Firefox and Thunderbird are now Mozilla's Arabic builds. Their language can be changed in their settings. For English ones, take `.ar` off their sources, `Mozilla.Firefox.ar` and `Mozilla.Thunderbird.ar`, in `catalog/catalog.json`.
- The catalog can keep a GitHub program at one fixed release (`tag`). GanttProject stays at 3.3 because 3.4 has a fault when linking tasks.
- Fixed: a version such as 2.0 was read as 2, so that program was downloaded again at every `-Update`.
- Fixed: saving to a folder given by its short Windows name (such as `C:\Users\LONGNA~1`) wrote a wrong list of hashes.

<div dir="rtl">

- سبعة برامج جديدة، فصار المجموع 286: Manager.io للمحاسبة، و QElectroTech للمخططات الكهربائية، و AB Download Manager، و SimulIDE لدوائر Arduino و PIC، و GanttProject، و MultiDrive لنسخ الأقراص ومسحها، و Lunacy لتصميم الواجهات دون إنترنت. وصار لكل من QuickBooks و AutoCAD Electrical و Microsoft Project بديل بعد أن كانت صفوفها بلا برنامج. وعلى كل بطاقة ما لا يفعله برنامجها. ولا تدخل Manager.io و MultiDrive و Lunacy في أسطوانة <code dir="ltr">-Edition public</code>.
- صار Firefox و Thunderbird بالنسخة العربية من Mozilla، ويمكن تغيير لغتهما من الإعدادات. ولمن يريد الإنجليزية: احذف `.ar` من مصدريهما `Mozilla.Firefox.ar` و `Mozilla.Thunderbird.ar` في `catalog/catalog.json`.
- يمكن للقائمة أن تثبّت برنامجًا من GitHub على إصدار بعينه (`tag`). وبقي GanttProject على 3.3 لأن في 3.4 عطلًا يصيب ربط المهام.
- إصلاح: كان الإصدار 2.0 مثلًا يُقرأ 2، فيُنزَّل برنامجه من جديد مع كل `-Update`.
- إصلاح: كان الحفظ في مجلد مكتوب باسمه المختصر في ويندوز (مثل <code dir="ltr">C:\Users\LONGNA~1</code>) يكتب قائمة بصمات خاطئة.

</div>

## 2027-01-01

- New: a small edition, `./build.ps1 -Edition online`. It is a zip of about 1 MB with the window and the list, and it downloads what you pick through WinGet.
- New look. What you pick goes into a bag at the bottom of the window, where you see it and take it out again. A home page has ready-made sets, paid programs with their replacements, and the tools. Programs show their real logos, as cards or as a compact list, and the window remembers that choice, the language and the colors. The wizard no longer covers the window at the first start: it is **Help me choose** on the home page.
- New: a button hides the programs that are already installed.
- Fixed: on the page of replacements, "Select whole page" selected the programs of the page seen before it.
- New: **Save to a USB stick**, on the disc too. It saves the programs you pick, what they need and the window itself, to install on a PC without internet. Saving again fetches only what changed.
- Fixed: about twenty portable programs, such as Rufus, Ventoy, FFmpeg and yt-dlp, could no longer be installed when they are not on the disc. Since its version of December 8, 2026, WinGet refuses them in an administrator window unless it is asked to install them for the whole PC; the window now does that, and adds a Start menu shortcut for them.
- Fixed: Windows App Runtime was copied to the PC but not installed, from the disc too, because WinGet lists its setup as a portable program.
- Qalculate!, Synfig Studio and Scratch are installed through WinGet when they are not on the disc. Before, only their page was opened.
- 68 more paid programs in the list of replacements, 126 in all. Where the replacement falls short, or there is no honest one, a note says so, on the page and in the search results. The rows for AutoCAD and Photoshop have such a note too.
- The search knows other spellings and what people type instead of a name, and a paid program it knows no longer brings unrelated programs (Visio in Arabic found FFmpeg).
- Fixed: a disc program added to the PATH of Windows rewrote entries such as `%SystemRoot%` as plain paths. They stay as they were.
- When there is no internet, programs that are not on the disc are marked as needing it and stay selected. Before, the window said it had opened their page.
- The window no longer compiles code each time it opens. Antivirus programs distrust scripts that do, and it opens slightly faster.
- LibreOffice from the disc is asked to install its Arabic and English menus.
- SyncTrayzor comes from the project that maintains it today, and GPT4All, which is no longer developed, was removed. Deno was added because yt-dlp needs it for some sites.
- The notes about single programs are in Arabic too.
- Twelve more programs are left out of a `-Edition public` disc. This time the terms of the ready-made builds were read, not only the license of the source code, and these publishers forbid passing the setup file on or do not clearly allow it: Bruno, draw.io, Duplicati, GitHub Desktop, Logseq, Nextcloud Desktop, PowerShell 7, PowerToys, Signal, Thorium, Windows Subsystem for Linux and Zed.
- EarTrumpet, TranslucentTB and Windows Terminal are left out of it too, because Microsoft packages that may not be passed on would come with them. The personal disc still has all fifteen.
- Bruno, Duplicati, Thorium and Windows Subsystem for Linux are marked "Free" instead of "Open source": their official builds contain closed parts.
- The page on a public disc says that some programs need the internet. On every disc it names files that do not come from the program's own publisher.
- Several Arabic descriptions were corrected, and the numbers in the Manager's messages read correctly.
- `export-kit.ps1` removes older versions of programs from the kit when it is run again. It keeps everything else that is only there, and puts a differing copy of this folder aside instead of writing over it.
- The toolkit's own code is under the MIT License, and every new disc carries its text. The programs keep their own licenses.

<div dir="rtl">

- جديد: نسخة صغيرة تُصنع بالأمر <code dir="ltr">./build.ps1 -Edition online</code>. هي ملف zip حجمه نحو ميغابايت واحد فيه الواجهة والقائمة، وتنزّل ما تختاره عبر WinGet.
- شكل جديد. ما تختاره يدخل إلى حقيبة في أسفل النافذة، فتراه وتخرجه منها متى شئت. وفي الصفحة الرئيسية مجموعات جاهزة، وبرامج مدفوعة أمامها بدائلها، والأدوات. تظهر البرامج بشعاراتها الحقيقية، بطاقاتٍ أو قائمةً مختصرة، وتتذكر النافذة ذلك الاختيار واللغة والألوان. ولم يعد المعالج يغطي النافذة عند أول تشغيل، فهو الآن «ساعدني في الاختيار» في الصفحة الرئيسية.
- جديد: زر يخفي البرامج المثبَّتة لديك.
- إصلاح: كان «تحديد كل الصفحة» في صفحة البدائل يحدّد برامج الصفحة التي كانت مفتوحة قبلها.
- جديد: **حفظ على فلاشة**، وهو في الأسطوانة أيضًا. يحفظ البرامج التي تختارها وما تحتاج إليه والواجهة نفسها، لتثبّتها على جهاز بلا إنترنت. وإذا حفظت مرة أخرى فلا يُنزَّل إلا ما تغيّر.
- إصلاح: تعذّر تثبيت نحو عشرين برنامجًا محمولًا، مثل Rufus و Ventoy و FFmpeg و yt-dlp، إذا لم تكن على الأسطوانة. فمنذ إصدار 8 ديسمبر 2026 يرفضها WinGet في نافذة المسؤول إلا إذا طُلب تثبيتها للجهاز كله. صارت الواجهة تطلب ذلك، وتضيف لها اختصارًا في قائمة ابدأ.
- إصلاح: كان Windows App Runtime يُنسخ إلى الجهاز ولا يُثبَّت، حتى من الأسطوانة، لأن WinGet يصف ملف تثبيته بأنه برنامج محمول.
- يُثبَّت Qalculate!‎ و Synfig Studio و Scratch عبر WinGet إذا لم تكن على الأسطوانة، وكانت الواجهة تفتح صفحاتها فقط.
- أُضيف 68 برنامجًا مدفوعًا إلى قائمة البدائل فصارت 126. وحين يكون البديل ناقصًا أو لا يوجد بديل يصح الاعتماد عليه تظهر ملاحظة صريحة، في الصفحة وفي نتائج البحث. ولبرنامجي AutoCAD و Photoshop ملاحظة كذلك.
- يعرف البحث طرق كتابة أخرى للأسماء وما يكتبه الناس بدلًا منها، ولا يعرض برامج لا علاقة لها بالبرنامج المدفوع الذي يعرفه (كان البحث عن «فيزيو» يعرض FFmpeg).
- إصلاح: كانت إضافة برنامج من الأسطوانة إلى متغيّر PATH في ويندوز تحوّل مداخل مثل <code dir="ltr">%SystemRoot%</code> إلى مسارات ثابتة. صارت تبقى كما هي.
- عند انقطاع الإنترنت تظهر البرامج غير الموجودة على الأسطوانة بعلامة «يحتاج إلى الإنترنت» وتبقى محددة، وكانت الواجهة تقول إنها فتحت صفحاتها.
- لم تعد الواجهة تُصرّف كودًا في كل مرة تُفتح فيها. فبرامج الحماية ترتاب من ذلك، وصارت تفتح أسرع قليلًا.
- يُطلب من LibreOffice عند تثبيته من الأسطوانة أن يثبّت قوائمه بالعربية والإنجليزية.
- يأتي SyncTrayzor من المشروع الذي يتولى صيانته اليوم، وحُذف GPT4All لتوقف تطويره، وأُضيف Deno لأن yt-dlp يحتاج إليه مع بعض المواقع.
- صارت الملاحظات الخاصة ببعض البرامج بالعربية أيضًا.
- لم تعد أسطوانة التوزيع (<code dir="ltr">-Edition public</code>) تضم اثني عشر برنامجًا آخر. قُرئت هذه المرة شروط النسخ الجاهزة نفسها، لا رخصة الكود وحدها، وناشرو هذه البرامج يمنعون توزيع ملف التثبيت أو لا يسمحون به بوضوح: Bruno و draw.io و Duplicati و GitHub Desktop و Logseq و Nextcloud Desktop و PowerShell 7 و PowerToys و Signal و Thorium و Windows Subsystem for Linux و Zed.
- ولا تضم أيضًا EarTrumpet و TranslucentTB و Windows Terminal، لأنها كانت ستجلب معها حزمًا من Microsoft لا يجوز توزيعها. وتبقى البرامج الخمسة عشر كلها على الأسطوانة الشخصية.
- صارت علامة Bruno و Duplicati و Thorium و Windows Subsystem for Linux «مجاني» بدلًا من «مفتوح المصدر»، لأن في نسخها الرسمية أجزاء مغلقة.
- تنبّه الصفحة الموجودة على أسطوانة التوزيع إلى أن بعض البرامج يحتاج إلى الإنترنت. وتذكر على كل أسطوانة الملفات التي لا تأتي من ناشر البرنامج نفسه.
- صُحّحت أوصاف عربية، وصارت الأعداد في رسائل المدير صحيحة الصياغة.
- عند تشغيل `export-kit.ps1` مرة أخرى تُحذف من النسخة إصدارات البرامج الأقدم. ويبقى كل ما سواها مما لا يوجد إلا فيها، وإذا اختلف مجلد الأداة هناك وُضع جانبًا ولم يُكتب فوقه.
- صار كود الأداة برخصة MIT، وعلى كل أسطوانة جديدة نسخة من نصها. ولكل برنامج رخصته كما هي.

</div>

## 2026-12-31

The first public version.

- Fixed: the window closed when a search, the favorites page or the selected programs page had exactly one program in it.
- Fixed: page names in the sidebar were black on a dark background in the dark theme.
- The sidebar is wider, so long page names are no longer cut in English, and scroll bars follow the theme.
- A build no longer changes files inside the repository. The list of version changes is kept in the build folder and copied to the disc.
- Setup files added from your own PC are ignored by Git.
- A paid program is found even when a letter is missing in its name.
- The numbers in the window's messages read correctly for every count, in both languages.
- Fixed: some descriptions that came from WinGet had broken characters. A program without an English description now shows its short tip instead.
- Programs whose terms do not clearly allow passing them on are no longer on a `-Edition public` disc. These include Microsoft's .NET and Visual C++ runtimes, the JetBrains IDEs, Brave, FreeFileSync, Scratch and XAMPP. Such a disc never has the driver packs either.
- The page on the disc says whether the disc is personal or made to be given away.
- Fixed: Bitwarden could no longer be downloaded. The disc now has its open source build.
- At its end, a build names the programs that could not be downloaded.
- New readme and guide in Arabic and English, with new pictures.

<div dir="rtl">

النسخة العامة الأولى.

- إصلاح: كانت النافذة تُغلق إذا كانت نتيجة البحث أو صفحة المفضلة أو صفحة البرامج المحددة تضم برنامجًا واحدًا فقط.
- إصلاح: كانت أسماء الصفحات في الشريط الجانبي سوداء على خلفية داكنة في المظهر الداكن.
- صار الشريط الجانبي أعرض، فلم تعد أسماء الصفحات الطويلة تُقطع بالإنجليزية، وصارت أشرطة التمرير تتبع المظهر.
- لم يعد البناء يغيّر أي ملف داخل المستودع. تُحفظ قائمة تغيّر الإصدارات في مجلد البناء، وتُنسخ إلى الأسطوانة.
- يتجاهل Git ملفات التثبيت التي تضيفها من جهازك.
- يجد البحث البرنامج المدفوع حتى إذا نقص حرف من اسمه.
- صارت الأعداد في رسائل الواجهة صحيحة الصياغة في كل الحالات، باللغتين.
- إصلاح: كانت بعض الأوصاف المأخوذة من WinGet تحتوي على رموز مشوّهة. والبرنامج الذي ليس له وصف بالإنجليزية يظهر الآن شرحه القصير بدلًا منه.
- لم تعد أسطوانة التوزيع (<code dir="ltr">-Edition public</code>) تضم البرامج التي لا تسمح شروطها صراحةً بتوزيعها، ومنها مكتبتا Microsoft &lrm;.NET و Visual C++&lrm;، وبرامج JetBrains، و Brave و FreeFileSync و Scratch و XAMPP. ولا تدخلها حزم التعريفات أبدًا.
- تبيّن الصفحة الموجودة على الأسطوانة هل هي نسخة شخصية أم صُنعت للتوزيع.
- إصلاح: تعذّر تنزيل Bitwarden. وعلى الأسطوانة الآن نسخته المفتوحة المصدر.
- يذكر البناء في نهايته أسماء البرامج التي تعذّر تنزيلها.
- صفحة تعريف ودليل جديدان بالعربية والإنجليزية، مع صور جديدة.

</div>

## 2026-10-13

- 49 more programs, 279 in all: 278 on the full disc, and DaVinci Resolve as a link only.

<div dir="rtl">

- أُضيف 49 برنامجًا، فصار المجموع 279: على الأسطوانة الكاملة 278، أما DaVinci Resolve فرابط فقط.

</div>

## 2026-10-11

- First complete disc: 228 programs. 223 of them were installed one by one in Windows Sandbox. The files were checked on VirusTotal, except 12 that are too large for it.
- Google Chrome Canary was added after these tests.

<div dir="rtl">

- أول أسطوانة كاملة: 228 برنامجًا. ثُبّت 223 منها واحدًا تلو الآخر داخل Windows Sandbox. وفُحصت الملفات على VirusTotal، ما عدا 12 ملفًا أكبر من الحد المسموح برفعه.
- أُضيف Google Chrome Canary بعد هذين الاختبارين.

</div>
