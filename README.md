<div align="center">

<img src="app/logo.png" width="88" height="88" alt="Free Toolkit logo">

# Free Toolkit · حقيبة البرامج الحرّة

**Build one Windows disc with more than 270 free programs, then set up any PC offline, without pressing Next.**

**ابنِ أسطوانة واحدة فيها أكثر من 270 برنامجًا مجانيًا لويندوز، ثم جهّز بها أي حاسوب دون إنترنت ودون الضغط على Next.**

[English](#english) &nbsp;•&nbsp; [العربية](#العربية)

[![Tests](https://github.com/micro4tricks-ai/free-toolkit/actions/workflows/tests.yml/badge.svg)](https://github.com/micro4tricks-ai/free-toolkit/actions/workflows/tests.yml)

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/main-en-dark.png">
  <img src="docs/screenshots/main-en.png" width="860" alt="Free Toolkit: a sidebar with 14 pages of programs, quick-pick buttons, and a card for each program with its version, size and license">
</picture>

</div>

## English

Free Toolkit makes an ISO file that opens like a disc. Inside it is one window with free Windows programs sorted into 14 pages. You pick what you want and it installs everything, one program after another, with no internet and no questions.

- **219 programs are open source and 60 are free to use.** Each card says which.
- **Every file is the official one.** The build script downloads it from its publisher. Nothing is cracked, patched or repacked.
- **The window works in Arabic and English**, with a light and a dark theme.

> [!IMPORTANT]
> **There is no ISO to download here.** This repository has the window, the program list and the build script. You run the script once on your own PC; it downloads the programs and writes the ISO there.

### Build your first disc

You need 64-bit Windows 10 or 11, an NTFS drive, and three free tools: [PowerShell 7](https://learn.microsoft.com/powershell/scripting/install/installing-powershell-on-windows), [Git](https://git-scm.com/download/win) and [WinGet](https://learn.microsoft.com/windows/package-manager/winget/), which is already part of Windows 11.

Start with the small disc. It holds 21 essential programs and needs about 5 GB of free space while it is being built.

```powershell
git clone https://github.com/micro4tricks-ai/free-toolkit.git
cd free-toolkit
pwsh ./build.ps1 -Profile basic -Edition public
```

The script adds the small `powershell-yaml` module for your user account if it is missing, then writes the ISO to `C:\FreeToolkit-build\out`. On the PC you want to set up:

1. Double-click the ISO. Windows opens it as a drive.
2. Run `Start.exe` and accept the administrator prompt. It appears once.
3. Pick your programs, or press a quick pick such as **New PC** or **Student**.
4. Press **Install selected**.

### Choose the size of your disc

| Profile | Pages | Programs on the disc | Of these, you may share |
|---|---|---:|---:|
| `basic` | Essentials | 24 | 21 |
| `student` | Essentials, Office, Education | 74 | 66 |
| `design` | Essentials, Designers, Audio and video | 77 | 64 |
| `dev` | Essentials, Developers | 100 | 84 |
| `full` (default) | All 14 pages | 278 | 223 |

The full disc is about 50 GB. Building it needs about 110 GB of free space for the downloads and the ISO together.

**Making a disc for someone else?** Add `-Edition public`. It leaves out programs that are free to use but may not be passed on, such as Google Chrome. Without it you get the personal edition, which is for your own PCs only. Programs that are not on the disc still appear in the window and are downloaded when you install them.

### What the window can do

<table>
<tr>
<td width="50%"><img src="docs/screenshots/search-en.png" alt="Searching for Photoshop shows Krita, GIMP, Affinity and Paint.NET"></td>
<td width="50%"><img src="docs/screenshots/wizard-en.png" alt="The wizard asks what you will do on this PC"></td>
</tr>
<tr>
<td><b>Find a free replacement.</b> Type the name of a paid program and see what can replace it. 58 paid programs are covered, and spelling mistakes are fine.</td>
<td><b>Let the wizard choose.</b> It asks three questions, then shows a list of suitable programs to review before anything is installed.</td>
</tr>
<tr>
<td><img src="docs/screenshots/install-en.png" alt="The installation queue with a result beside each program"></td>
<td><img src="docs/screenshots/portable-en.png" alt="The page of programs that run without being installed"></td>
</tr>
<tr>
<td><b>Install in one go.</b> Each program shows its result. Anything it needs, such as .NET, Visual C++, Java or Git, is installed first. (The picture is a trial run that installs nothing.)</td>
<td><b>Run without installing.</b> More than 50 programs on the full disc have a <b>Run</b> button, including LibreOffice, VLC, OBS, Krita, Blender and VS Code. (The picture shows the small disc.)</td>
</tr>
</table>

It also has favorites, a details panel for every program, a check of free space before you install, **Update all programs**, and **Verify disc integrity**, which compares every file with its recorded hash.

**No network after a fresh Windows install?** Run `pwsh ./tools/fetch-drivers.ps1` before you build. It adds 21 packs of network, Wi-Fi, Bluetooth and sound drivers (5.7 GB) that install from the disc with Snappy Driver Installer Origin.

### Is it safe?

- **Sources.** 271 programs come through WinGet, which lists the publisher's download address and the file's SHA-256 hash. Four come from the publisher's GitHub releases and three from the publisher's own site. DaVinci Resolve needs a registration form, so the window only opens its page.
- **Checks.** The hash is compared when the file is downloaded, when the disc is put together, on the finished ISO, and again just before a program is installed.
- **Antivirus warnings about `Start.exe`.** It is not code-signed, and six VirusTotal engines flagged it in October 2026. It is a small launcher and [its source is here](launcher/Start.cs). `Start.cmd` opens the same window without it.

**What was tested, and when.** On October 11, 2026 the disc had 228 programs:

| Test | Result |
|---|---|
| Silent installation in Windows Sandbox, no network | 223 installed. MySQL failed because the sandbox has no VBScript. Four were left out: two ask questions, one needs the internet, and Docker Desktop cannot run in a sandbox. |
| VirusTotal, 256 files | 209 clean, 30 flagged by one or two engines, 5 flagged by three or more (one of them is `Start.exe`), 12 too large to upload. |

48 programs were added two days later. They passed the hash checks but have not been through these two tests. Full results: [installation](docs/reports/sandbox-test-2026-10.md), [VirusTotal](docs/reports/virustotal-2026-10.md).

### Commands

| To do this | Run |
|---|---|
| Build the full disc for yourself | `pwsh ./build.ps1` |
| Get newer versions, downloading only what changed | `pwsh ./build.ps1 -Update` |
| Choose where the ISO goes | add `-IsoPath D:\FreeToolkit.iso` |
| Keep the downloads on another NTFS drive | add `-BuildRoot E:\FreeToolkit-build` |
| Leave the drivers out | add `-NoDrivers` |
| Add, remove or check programs in a window | double-click `Free Toolkit Manager.cmd` |
| Copy the toolkit and its downloads to a USB drive | `pwsh ./tools/export-kit.ps1 -To D:\FreeToolkit-Kit` |
| Rebuild automatically every four weeks | `pwsh ./tools/register-monthly-update.ps1` |
| Repeat the installation test | `pwsh ./tools/sandbox-test.ps1` |
| Repeat the VirusTotal check with your own key | `pwsh ./tools/virustotal-check.ps1` |
| Run the project's tests | `pwsh ./tests/run-tests.ps1` |

See also: [how to add a program to the disc](docs/add-programs.md).

### Folders

| Folder | Contents |
|---|---|
| `catalog/` | The program list, descriptions, replacements for paid programs, and browser add-ons |
| `app/` | The window (WPF on Windows PowerShell 5.1) and the installation engine |
| `build.ps1`, `lib/` | Downloading, checking, putting the disc together and writing the ISO |
| `launcher/`, `disc-static/` | `Start.exe`, `Start.cmd` and the other files at the top of the disc |
| `tools/`, `tests/` | The program manager, drivers, test tools and the project's tests |

### Good to know

- Equalizer APO and FreeFileSync cannot be installed silently. They are marked in the window and run last, and you answer their questions. Rustup needs the internet.
- Each program keeps its own license. The disc has a page listing all of them with links.
- Program names and logos belong to their owners. This project is not affiliated with them.
- The choice of programs started from the lists on [mutaz.net](https://mutaz.net/free-programs/) and SourceForge. The window uses the IBM Plex Sans Arabic font, under the [SIL Open Font License](app/fonts/OFL.txt).

---

<div dir="rtl">

## العربية

تصنع «حقيبة البرامج الحرّة» ملف ISO يُفتح كأنه أسطوانة، وفيه نافذة واحدة تجمع برامج ويندوز المجانية في 14 صفحة. حدّد ما تريد، فتُثبَّت البرامج واحدًا تلو الآخر دون إنترنت ودون أسئلة.

- **219 برنامجًا مفتوح المصدر، و60 برنامجًا مجانيًا.** وعلى كل بطاقة ما يبيّن ذلك.
- **كل ملف هو النسخة الرسمية.** ينزّله سكربت البناء من ناشره، فلا برامج مقرصنة ولا معدَّلة.
- **الواجهة بالعربية والإنجليزية**، بمظهر فاتح وآخر داكن.

> **لا يوجد هنا ملف ISO جاهز للتنزيل.** يضم هذا المستودع الواجهة وقائمة البرامج وسكربت البناء. شغّل السكربت مرة واحدة على حاسوبك، فينزّل البرامج ويكتب ملف ISO عندك.

<div align="center">
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/main-ar-dark.png">
  <img src="docs/screenshots/main-ar.png" width="860" alt="واجهة حقيبة البرامج الحرّة: شريط جانبي فيه 14 صفحة، وأزرار اختيار سريع، وبطاقة لكل برنامج فيها إصداره وحجمه ورخصته">
</picture>
</div>

### ابنِ أسطوانتك الأولى

تحتاج إلى ويندوز 10 أو 11 بنظام 64 بت، وقرص بنظام NTFS، وثلاث أدوات مجانية: [PowerShell 7](https://learn.microsoft.com/powershell/scripting/install/installing-powershell-on-windows) و[Git](https://git-scm.com/download/win) و[WinGet](https://learn.microsoft.com/windows/package-manager/winget/)، والأخيرة موجودة في ويندوز 11.

ابدأ بالأسطوانة الصغيرة: فيها 21 برنامجًا أساسيًا، ويحتاج بناؤها إلى نحو 5 غيغابايت من المساحة الفارغة.

<div dir="ltr">

```powershell
git clone https://github.com/micro4tricks-ai/free-toolkit.git
cd free-toolkit
pwsh ./build.ps1 -Profile basic -Edition public
```

</div>

يضيف السكربت وحدة `powershell-yaml` الصغيرة إلى حسابك إن لم تكن موجودة، ثم يكتب ملف ISO في المجلد `C:\FreeToolkit-build\out`. وعلى الحاسوب الذي تريد تجهيزه:

1. انقر ملف ISO نقرًا مزدوجًا، فيفتحه ويندوز كأنه قرص.
2. شغّل `Start.exe` ووافق على صلاحيات المسؤول. يظهر الطلب مرة واحدة.
3. حدّد البرامج، أو اضغط اختيارًا سريعًا مثل **جهاز جديد** أو **طالب**.
4. اضغط **تثبيت المحدد**.

### اختر حجم الأسطوانة

| الاسم في الأمر | الصفحات | البرامج على الأسطوانة | ما يجوز توزيعه منها |
|---|---|---:|---:|
| `basic` | الأساسيات | 24 | 21 |
| `student` | الأساسيات والمكتب والتعليم | 74 | 66 |
| `design` | الأساسيات والتصميم والصوت والفيديو | 77 | 64 |
| `dev` | الأساسيات والبرمجة | 100 | 84 |
| `full` (الافتراضي) | الصفحات كلها | 278 | 223 |

حجم الأسطوانة الكاملة نحو 50 غيغابايت، ويحتاج بناؤها إلى نحو 110 غيغابايت من المساحة الفارغة للبرامج المنزَّلة وملف ISO معًا.

**هل تصنع الأسطوانة لغيرك؟** أضف <code dir="ltr">-Edition public</code>، فتُستبعد البرامج المجانية التي لا يجوز توزيعها، مثل Google Chrome. ومن دون هذا الخيار تحصل على النسخة الشخصية، وهي لأجهزتك أنت فقط. أما البرامج غير الموجودة على الأسطوانة فتظهر في الواجهة، وتُنزَّل عند تثبيتها.

### ماذا تقدّم الواجهة

<table>
<tr>
<td width="50%"><img src="docs/screenshots/search-ar.png" alt="البحث عن فوتوشوب يعرض أربعة بدائل مجانية"></td>
<td width="50%"><img src="docs/screenshots/wizard-ar.png" alt="المعالج يسأل: ماذا ستفعل على الجهاز؟"></td>
</tr>
<tr>
<td><b>ابحث عن بديل مجاني.</b> اكتب اسم برنامج مدفوع لترى ما يغني عنه. تضم القائمة 58 برنامجًا مدفوعًا، ويتسامح البحث مع الأخطاء الإملائية.</td>
<td><b>دع المعالج يختار لك.</b> يطرح ثلاثة أسئلة، ثم يعرض البرامج المناسبة لتراجعها قبل تثبيت أي شيء.</td>
</tr>
<tr>
<td><img src="docs/screenshots/install-ar.png" alt="قائمة التثبيت، وأمام كل برنامج نتيجته"></td>
<td><img src="docs/screenshots/details-ar.png" alt="لوحة تفاصيل برنامج LibreOffice"></td>
</tr>
<tr>
<td><b>ثبّت كل شيء مرة واحدة.</b> تظهر نتيجة كل برنامج أمامه، ويُثبَّت قبله ما يحتاج إليه، مثل Java و Git و Visual C++&lrm;. (الصورة من تشغيل تجريبي لا يثبّت شيئًا.)</td>
<td><b>اعرف البرنامج قبل تثبيته.</b> لكل برنامج لوحة فيها وصفه واستخداماته وإصداره وحجمه ورخصته، مع رابط موقعه الرسمي.</td>
</tr>
</table>

**التشغيل دون تثبيت:** على أكثر من 50 برنامجًا في الأسطوانة الكاملة زر «تشغيل» يفتح البرنامج مباشرة، ومنها LibreOffice و VLC و OBS و Krita و Blender و VS Code.

وفي الواجهة أيضًا: المفضلة، والتحقق من المساحة الفارغة قبل التثبيت، و«تحديث جميع البرامج»، و«التحقق من سلامة الأسطوانة» الذي يقارن كل ملف ببصمته المسجَّلة.

**هل الجهاز بلا إنترنت بعد تثبيت ويندوز؟** شغّل `pwsh ./tools/fetch-drivers.ps1` قبل البناء. يضيف 21 حزمة من تعريفات الشبكة والواي فاي والبلوتوث والصوت (5.7 غيغابايت)، وتُثبَّت من الأسطوانة ببرنامج Snappy Driver Installer Origin.

### هل هي آمنة؟

- **المصادر:** 271 برنامجًا عبر WinGet، وهو يسجّل عنوان التنزيل عند الناشر وبصمة SHA-256 لكل ملف. وأربعة برامج من إصدارات ناشريها على GitHub، وثلاثة من مواقع ناشريها. أما DaVinci Resolve فيشترط تعبئة نموذج تسجيل، لذلك تكتفي الواجهة بفتح صفحته.
- **التحقق:** تُقارن البصمة عند التنزيل، وعند تجميع الأسطوانة، وفي ملف ISO بعد كتابته، ثم مرة أخرى قبيل تثبيت كل برنامج.
- **تحذير برامج الحماية من `Start.exe`:** هذا الملف غير موقَّع رقميًا، وقد علّمت عليه ستة محركات في VirusTotal في أكتوبر 2026. هو مشغّل صغير، و[كوده منشور هنا](launcher/Start.cs). ويمكنك استخدام `Start.cmd` بدلًا منه، فهو يفتح النافذة نفسها.

**ما الذي اختُبر، ومتى؟** في 11 أكتوبر 2026 كان على الأسطوانة 228 برنامجًا:

| الاختبار | النتيجة |
|---|---|
| تثبيت صامت داخل Windows Sandbox دون شبكة | ثُبّت 223 برنامجًا. فشل MySQL لأن بيئة الاختبار لا تضم VBScript. واستُثنيت أربعة برامج: اثنان يطرحان أسئلة، وواحد يحتاج إلى الإنترنت، و Docker Desktop لا يعمل داخل بيئة الاختبار. |
| فحص 256 ملفًا على VirusTotal | 209 ملفات سليمة، و30 علّم عليها محرك أو محركان، و5 علّمت عليها ثلاثة محركات أو أكثر (أحدها `Start.exe`)، و12 ملفًا أكبر من الحد المسموح برفعه. |

أُضيف 48 برنامجًا بعد ذلك بيومين. اجتازت هذه البرامج مطابقة البصمات، لكنها لم تمر بهذين الاختبارين. النتائج الكاملة: [التثبيت](docs/reports/sandbox-test-2026-10.md)، و[VirusTotal](docs/reports/virustotal-2026-10.md).

### الأوامر

| ما تريده | الأمر |
|---|---|
| بناء الأسطوانة الكاملة لنفسك | `pwsh ./build.ps1` |
| جلب الإصدارات الأحدث وتنزيل ما تغيّر فقط | `pwsh ./build.ps1 -Update` |
| اختيار مكان ملف ISO | أضف <code dir="ltr">-IsoPath D:\FreeToolkit.iso</code> |
| حفظ البرامج المنزَّلة على قرص NTFS آخر | أضف <code dir="ltr">-BuildRoot E:\FreeToolkit-build</code> |
| الاستغناء عن التعريفات | أضف <code dir="ltr">-NoDrivers</code> |
| إضافة البرامج أو حذفها أو فحصها من نافذة | انقر `Free Toolkit Manager.cmd` نقرًا مزدوجًا |
| نسخ الأداة وما نزّلته إلى ذاكرة USB | `pwsh ./tools/export-kit.ps1 -To D:\FreeToolkit-Kit` |
| إعادة البناء تلقائيًا كل أربعة أسابيع | `pwsh ./tools/register-monthly-update.ps1` |
| إعادة اختبار التثبيت | `pwsh ./tools/sandbox-test.ps1` |
| إعادة فحص VirusTotal بمفتاحك الخاص | `pwsh ./tools/virustotal-check.ps1` |
| تشغيل اختبارات المشروع | `pwsh ./tests/run-tests.ps1` |

واقرأ أيضًا: [كيف تضيف برنامجًا إلى الأسطوانة](docs/add-programs.md#العربية).

### معلومات تهمّك

- لا يمكن تثبيت Equalizer APO و FreeFileSync تثبيتًا صامتًا، لذلك تجد عليهما علامة في الواجهة ويأتيان في آخر القائمة، وتجيب أنت عن أسئلتهما. ويحتاج Rustup إلى الإنترنت.
- لكل برنامج رخصته، وعلى الأسطوانة صفحة تجمع الرخص كلها مع روابطها.
- أسماء البرامج وشعاراتها ملك لأصحابها، ولا تربط هذا المشروع بهم أي علاقة.
- انطلق اختيار البرامج من قوائم [موقع معتز](https://mutaz.net/free-programs/) و SourceForge. وخط الواجهة هو IBM Plex Sans Arabic برخصة [SIL Open Font License](app/fonts/OFL.txt).

</div>
