<div align="center">

<img src="app/logo.png" width="88" height="88" alt="Free Toolkit logo">

# Free Toolkit · حقيبة البرامج الحرّة

**Build one Windows disc with more than 270 free programs, then set up any PC offline, without pressing Next.**

**ابنِ أسطوانة واحدة فيها أكثر من 270 برنامجًا مجانيًا لويندوز، ثم جهّز بها أي حاسوب دون إنترنت ودون الضغط على Next.**

[English](#english) &nbsp;•&nbsp; [العربية](#العربية)

[![Tests](https://github.com/micro4tricks-ai/free-toolkit/actions/workflows/tests.yml/badge.svg)](https://github.com/micro4tricks-ai/free-toolkit/actions/workflows/tests.yml)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue)](LICENSE)

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/main-en-dark.png">
  <img src="docs/screenshots/main-en.png" width="860" alt="The home page of Free Toolkit: ready-made sets of programs, paid programs with what replaces them, and the bag at the bottom that holds what you pick">
</picture>

</div>

## English

Free Toolkit makes an ISO file that opens like a disc. Inside it is one window with free Windows programs sorted into 14 pages. You pick what you want and it installs everything, one program after another, with no internet and no questions.

- **More than 190 programs are open source; the rest are free to use.** Each card says which.
- **The files are the official ones.** The build script downloads them from their publishers; a few exceptions are named under "Is it safe?" below. Nothing is cracked or patched.
- **The window works in Arabic and English**, with a light and a dark theme.

> [!IMPORTANT]
> **There is no ISO to download here.** This repository has the window, the program list and the build script. You run the script once on your own PC; it downloads the programs and writes the ISO there.

### Build your first disc

You need 64-bit Windows 10 or 11, an NTFS drive, and three free tools: [PowerShell 7](https://learn.microsoft.com/powershell/scripting/install/installing-powershell-on-windows), [Git](https://git-scm.com/download/win) and [WinGet](https://learn.microsoft.com/windows/package-manager/winget/), which is already part of Windows 11.

Start with the small disc. It holds the 24 essential programs, it is for your own PCs only, and building it needs about 6 GB of free space.

```powershell
git clone https://github.com/micro4tricks-ai/free-toolkit.git
cd free-toolkit
pwsh ./build.ps1 -Profile basic
```

The script adds the small `powershell-yaml` module for your user account if it is missing, then writes the ISO to `C:\FreeToolkit-build\out`. If `failed` appears in red beside a program, the ISO is written without it; run the same command again and only what is missing is downloaded.

On the PC you want to set up:

1. Double-click the ISO. Windows opens it as a drive.
2. Run `Start.exe` and accept the administrator prompt. It appears once. The window opens in Arabic: press **English** at the top, and it stays in English from then on.
3. Fill the bag at the bottom of the window. Press **Help me choose** and answer three questions: it chooses only from the programs on the disc. Or press programs yourself, and press one again to take it out. Cards marked **Downloads at install** are not on the disc and need the internet. Of the ready-made sets, only **New PC** stays within this small disc; the others, such as **Student**, also bring programs that are not on it.
4. Press **Install**.

### Choose the size of your disc

| Profile | Pages | Programs on the disc | Of these, you may share |
|---|---|---:|---:|
| `basic` | Essentials | 24 | 13 |
| `student` | Essentials, Office, Education | 77 | 55 |
| `design` | Essentials, Designers, Audio and video | 78 | 55 |
| `dev` | Essentials, Developers | 101 | 63 |
| `full` (default) | All 14 pages | 285 | 195 |

The full disc is about 50 GB. Building it needs about 110 GB of free space for the downloads and the ISO together.

**Making a disc for someone else?** Add `-Edition public -Update`, and give the disc away free of charge. This edition has only the programs whose publishers allow their setup files to be passed on. It leaves out the rest, such as Google Chrome, Brave, and Microsoft's .NET and Visual C++ runtimes, as well as the driver packs. Some programs, such as LibreOffice, need one of those runtimes, so connect a PC that does not have it to the internet when you install them. Which programs may be shared is this project's own reading of their licenses, not legal advice. For more than 90 programs that reading included the publisher's own terms; for the other open source programs it rests on the license they state.

Without this option you get the personal edition, which is for your own PCs only. In both editions, programs that are not on the disc still appear in the window. Most are downloaded through WinGet when you install them; for a few, such as DaVinci Resolve, the window opens the official page instead.

### Only need a few programs?

The **small edition** is the same window without the disc: a zip of about 1 MB with no programs in it. Make it with `pwsh ./build.ps1 -Edition online`. Extract the whole zip on any PC that has WinGet and internet, run `Start.cmd`, pick programs and press **Install**. WinGet downloads each one and checks its hash. Five programs that are not in WinGet open their own page instead.

**For a PC without internet**, pick programs and press **Save to a USB stick**. The stick gets this window, the programs you picked and what they need, such as Visual C++ or Java, and then installs them offline. Save to the same stick again later and only what changed is downloaded. The button is on the disc too, for taking part of it along. What you save is for your own PCs: some licenses do not allow passing the files on. Every file is checked as it is written, and **Check the files** finds damage later. It cannot tell you that someone changed the stick on purpose, so do not install from one that was in a PC you do not trust.

### What the window can do

<table>
<tr>
<td width="50%"><img src="docs/screenshots/search-en.png" alt="Searching for Photoshop shows Krita, GIMP, Affinity and Paint.NET"></td>
<td width="50%"><img src="docs/screenshots/wizard-en.png" alt="The questions of Help me choose: what will you do on this PC"></td>
</tr>
<tr>
<td><b>Find a free replacement.</b> Type the name of a paid program, in English or Arabic, and see what can replace it. 126 paid programs are covered, with a plain note where the replacement falls short or there is none, and small spelling mistakes are forgiven.</td>
<td><b>Get help choosing.</b> Three questions fill the bag with suitable programs, and you review them before anything is installed.</td>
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

It also has favorites, a details panel for every program, cards or a compact list, light and dark colors, a check of free space before you install, **Update all programs**, and **Verify disc integrity**, which compares every file with its recorded hash.

**No network after a fresh Windows install?** Run `pwsh ./tools/fetch-drivers.ps1` before you build. It adds 21 packs of network, Wi-Fi, Bluetooth and sound drivers (5.7 GB) that install from the disc with Snappy Driver Installer Origin. They go on the personal edition only.

### Is it safe?

- **Sources.** 271 programs come through WinGet, which lists a download address and the file's SHA-256 hash. For most of them the address is the publisher's own. The exceptions include FFmpeg (built by Gyan Doshi), OpenSSL (built by Shining Light Productions), LosslessCut and mpv (packaged by volunteers), PostgreSQL (from EDB, which its own site links to) and MSI Afterburner (from a mirror server, not from MSI). Four other programs come from the publisher's GitHub releases, two (Scratch and FreeFileSync) from the publisher's own site, and one (Equalizer APO) from its project page on SourceForge. DaVinci Resolve needs a registration form, so the window only opens its page.
- **Checks.** The hash is compared with the published one when the file is downloaded, and checked again when the disc is put together, on the finished ISO, and just before a program is installed. The script has no published hash for Scratch, FreeFileSync and Equalizer APO, so it records the hash of the file it downloaded and uses that for the later checks.
- **Antivirus warnings about `Start.exe`.** It is not code-signed, and six VirusTotal engines flagged it in October 2026. It is a small launcher and [its source is here](launcher/Start.cs). `Start.cmd` opens the same window without it.

**What was tested, and when.** On October 11, 2026 the disc had 228 programs:

| Test | Result |
|---|---|
| Silent installation in Windows Sandbox, no network | 223 installed. MySQL failed because the sandbox has no VBScript. Four were left out: two ask questions, one needs the internet, and Docker Desktop cannot run in a sandbox. |
| VirusTotal, 256 files | 209 clean, 30 flagged by one or two engines, 5 flagged by three or more (one of them is `Start.exe`), 12 too large to upload. |

58 programs were added after these tests: 50 in the same week and eight in January 2027. They passed the hash checks, but these two results do not cover them. Full results: [installation](docs/reports/sandbox-test-2026-10.md), [VirusTotal](docs/reports/virustotal-2026-10.md).

### Commands

| To do this | Run |
|---|---|
| Build the full disc for yourself | `pwsh ./build.ps1` |
| Get newer versions, downloading only what changed | add `-Update` to the command you built the disc with |
| Choose where the ISO goes | add `-IsoPath D:\FreeToolkit.iso` |
| Keep the downloads on another NTFS drive | add `-BuildRoot E:\FreeToolkit-build` to `build.ps1`, and to `fetch-drivers.ps1` and `export-kit.ps1` when you use them |
| Leave the drivers out | add `-NoDrivers` |
| Make the small edition, a zip with no programs in it | `pwsh ./build.ps1 -Edition online` |
| Add, remove or check programs in a window | double-click `Free Toolkit Manager.cmd` |
| Copy the toolkit and its downloads to a USB drive | `pwsh ./tools/export-kit.ps1 -To D:\FreeToolkit-Kit` |
| Rebuild the full personal disc automatically every four weeks | `pwsh ./tools/register-monthly-update.ps1` (add `-Profile basic` for the small personal disc) |
| Repeat the installation test | `pwsh ./tools/sandbox-test.ps1` |
| Repeat the VirusTotal check with your own key | `pwsh ./tools/virustotal-check.ps1` |
| Run the project's tests | `pwsh ./tests/run-tests.ps1` |

See also: [how to add a program to the disc](docs/add-programs.md).

### Folders

| Folder | Contents |
|---|---|
| `catalog/` | The program list, descriptions, replacements for paid programs, and browser add-ons |
| `app/` | The window (WPF on Windows PowerShell 5.1), the installation engine, and saving to a USB stick |
| `build.ps1`, `lib/` | Downloading, checking, putting the disc together and writing the ISO |
| `launcher/`, `disc-static/` | `Start.exe`, `Start.cmd` and the other files at the top of the disc |
| `tools/`, `tests/` | The program manager, drivers, test tools and the project's tests |

### Good to know

- Equalizer APO and FreeFileSync cannot be installed silently. They are marked in the window and run last, and you answer their questions. Rustup needs the internet.
- Each program keeps its own license. The disc has a page listing all of them with links.
- Program names and logos belong to their owners. This project is not affiliated with them.
- The choice of programs started from the lists on [mutaz.net](https://mutaz.net/free-programs/) and SourceForge. The window uses the IBM Plex Sans Arabic font, under the [SIL Open Font License](app/fonts/OFL.txt).

### License

The toolkit's own code and texts are under the [MIT License](LICENSE). You may use them, change them and pass them on, as long as the license text stays with them. Every disc carries a copy in `app\LICENSE.txt`.

The license does not cover the programs the build script downloads, their names and logos, the descriptions that come from WinGet, or the font. **It gives no permission to pass the programs on:** for a disc made for someone else, use `-Edition public`.

---

<div dir="rtl">

## العربية

تصنع «حقيبة البرامج الحرّة» ملف ISO يُفتح كأنه أسطوانة، وفيه نافذة واحدة تجمع برامج ويندوز المجانية في 14 صفحة. حدّد ما تريد، فتُثبَّت البرامج واحدًا تلو الآخر دون إنترنت ودون أسئلة.

- **أكثر من 190 برنامجًا مفتوح المصدر، والباقي مجاني.** وعلى كل بطاقة ما يبيّن ذلك.
- **الملفات هي النسخ الرسمية.** ينزّلها سكربت البناء من ناشريها، إلا استثناءات قليلة مذكورة في قسم «هل هي آمنة؟» أدناه. ولا توجد برامج مقرصنة ولا معدَّلة.
- **الواجهة بالعربية والإنجليزية**، بمظهر فاتح وآخر داكن.

> **لا يوجد هنا ملف ISO جاهز للتنزيل.** يضم هذا المستودع الواجهة وقائمة البرامج وسكربت البناء. شغّل السكربت مرة واحدة على حاسوبك، فينزّل البرامج ويكتب ملف ISO عندك.

<div align="center">
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/main-ar-dark.png">
  <img src="docs/screenshots/main-ar.png" width="860" alt="الصفحة الرئيسية لحقيبة البرامج الحرّة: مجموعات جاهزة، وبرامج مدفوعة أمامها بدائلها، والحقيبة في الأسفل وفيها ما تختاره">
</picture>
</div>

### ابنِ أسطوانتك الأولى

تحتاج إلى ويندوز 10 أو 11 بنظام 64 بت، وقرص بنظام NTFS، وثلاث أدوات مجانية: [PowerShell 7](https://learn.microsoft.com/powershell/scripting/install/installing-powershell-on-windows) و[Git](https://git-scm.com/download/win) و[WinGet](https://learn.microsoft.com/windows/package-manager/winget/)، والأخيرة موجودة في ويندوز 11.

ابدأ بالأسطوانة الصغيرة: فيها 24 برنامجًا أساسيًا، وهي لأجهزتك أنت فقط، ويحتاج بناؤها إلى نحو 6 غيغابايت من المساحة الفارغة.

<div dir="ltr">

```powershell
git clone https://github.com/micro4tricks-ai/free-toolkit.git
cd free-toolkit
pwsh ./build.ps1 -Profile basic
```

</div>

يضيف السكربت وحدة `powershell-yaml` الصغيرة إلى حسابك إن لم تكن موجودة، ثم يكتب ملف ISO في المجلد `C:\FreeToolkit-build\out`. وإذا ظهرت كلمة `failed` باللون الأحمر أمام برنامج فسيُكتب ملف ISO من دونه؛ شغّل الأمر نفسه مرة أخرى، ولن يُنزَّل إلا ما ينقص.

وعلى الحاسوب الذي تريد تجهيزه:

1. انقر ملف ISO نقرًا مزدوجًا، فيفتحه ويندوز كأنه قرص.
2. شغّل `Start.exe` ووافق على صلاحيات المسؤول. يظهر الطلب مرة واحدة.
3. املأ الحقيبة التي في أسفل النافذة. اضغط **ساعدني في الاختيار** وأجب عن ثلاثة أسئلة، فتمتلئ ببرامج موجودة على الأسطوانة. أو اضغط على البرامج بنفسك، واضغط على البرنامج مرة أخرى لإخراجه. أما البطاقات التي عليها عبارة «يُنزَّل عند التثبيت» فبرامجها ليست على الأسطوانة وتحتاج إلى الإنترنت. ومن المجموعات الجاهزة لا تقتصر على هذه الأسطوانة الصغيرة إلا **جهاز جديد**، وبقيتها، مثل **طالب**، فيها أيضًا برامج ليست عليها.
4. اضغط **تثبيت**.

### اختر حجم الأسطوانة

| الاسم في الأمر | الصفحات | البرامج على الأسطوانة | ما يجوز توزيعه منها |
|---|---|---:|---:|
| `basic` | الأساسيات | 24 | 13 |
| `student` | الأساسيات والمكتب والتعليم | 77 | 55 |
| `design` | الأساسيات والتصميم والصوت والفيديو | 78 | 55 |
| `dev` | الأساسيات والبرمجة | 101 | 63 |
| `full` (الافتراضي) | الصفحات كلها | 285 | 195 |

حجم الأسطوانة الكاملة نحو 50 غيغابايت، ويحتاج بناؤها إلى نحو 110 غيغابايت من المساحة الفارغة للبرامج المنزَّلة وملف ISO معًا.

**هل تصنع الأسطوانة لغيرك؟** أضف <code dir="ltr">-Edition public -Update</code>، ووزّع الأسطوانة مجانًا. لا تضم هذه النسخة إلا البرامج التي يسمح ناشروها بتوزيع ملفات تثبيتها، فلا تجد فيها Google Chrome و Brave مثلًا، ولا مكتبتي Microsoft: &lrm;.NET و Visual C++&lrm;، ولا حزم التعريفات. وتحتاج بعض البرامج، مثل LibreOffice، إلى إحدى هاتين المكتبتين، فإن لم تكن على الجهاز فاتصل بالإنترنت قبل تثبيت هذه البرامج. وتحديد ما يجوز توزيعه هو قراءة هذا المشروع للرخص، وليس استشارة قانونية. وقد شملت هذه القراءة شروط الناشر نفسه في أكثر من 90 برنامجًا، أما بقية البرامج المفتوحة المصدر فاعتُمد فيها على الرخصة التي تعلنها.

ومن دون هذا الخيار تحصل على النسخة الشخصية، وهي لأجهزتك أنت فقط. وفي النسختين تظهر البرامج غير الموجودة على الأسطوانة في الواجهة أيضًا، ويُنزَّل معظمها عبر WinGet عند تثبيتها. وبعضها، مثل DaVinci Resolve، تفتح الواجهة صفحته الرسمية بدلًا من تنزيله.

### هل تحتاج إلى برامج قليلة فقط؟

**النسخة الصغيرة** هي الواجهة نفسها دون الأسطوانة: ملف zip حجمه نحو ميغابايت واحد، وليس فيه أي برنامج. اصنعه بالأمر `pwsh ./build.ps1 -Edition online`. فُكّ ضغط الملف كله على أي جهاز فيه WinGet وإنترنت، وشغّل `Start.cmd`، ثم اختر البرامج واضغط **تثبيت**. ينزّل WinGet كل برنامج ويتحقق من بصمته. أما البرامج الخمسة غير الموجودة في WinGet فتُفتح صفحاتها.

**ولجهاز بلا إنترنت** اختر البرامج واضغط **حفظ على فلاشة**. تُحفظ على ذاكرة USB هذه الواجهة والبرامج التي اخترتها وما تحتاج إليه، مثل Visual C++&lrm; أو Java، ثم تُثبَّت منها دون إنترنت. وإذا حفظت على الذاكرة نفسها لاحقًا فلا يُنزَّل إلا ما تغيّر. والزر موجود في الأسطوانة أيضًا، لتأخذ منها جزءًا معك. وما تحفظه لأجهزتك أنت، لأن بعض الرخص لا تسمح بتوزيع الملفات. يُتحقَّق من كل ملف عند كتابته، ويكشف زر **التحقق من سلامة الملفات** ما يتلف بعد ذلك. لكنه لا يكشف تعديلًا متعمدًا، فلا تثبّت من ذاكرة مرّت على جهاز لا تثق به.

### ماذا تقدّم الواجهة؟

<table>
<tr>
<td width="50%"><img src="docs/screenshots/search-ar.png" alt="البحث عن فوتوشوب يعرض أربعة بدائل مجانية"></td>
<td width="50%"><img src="docs/screenshots/wizard-ar.png" alt="من أسئلة المساعدة في الاختيار: ماذا ستفعل على الجهاز؟"></td>
</tr>
<tr>
<td><b>ابحث عن بديل مجاني.</b> اكتب اسم برنامج مدفوع، بالعربية أو بالإنجليزية، لترى ما يغني عنه. تضم القائمة 126 برنامجًا مدفوعًا، ومعها ملاحظة صريحة حين يكون البديل ناقصًا أو غير موجود، ويتسامح البحث مع الأخطاء الإملائية البسيطة.</td>
<td><b>اطلب المساعدة في الاختيار.</b> ثلاثة أسئلة تملأ الحقيبة بالبرامج المناسبة، ثم تراجعها قبل تثبيت أي شيء.</td>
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

وفي الواجهة أيضًا: المفضلة، وعرض البرامج بطاقاتٍ أو قائمةً مختصرة، والألوان الفاتحة والداكنة، والتحقق من المساحة الفارغة قبل التثبيت، و«تحديث جميع البرامج»، و«التحقق من سلامة الأسطوانة» الذي يقارن كل ملف ببصمته المسجَّلة.

**هل الجهاز بلا إنترنت بعد تثبيت ويندوز؟** شغّل `pwsh ./tools/fetch-drivers.ps1` قبل البناء. يضيف 21 حزمة من تعريفات الشبكة والواي فاي والبلوتوث والصوت (5.7 غيغابايت)، وتُثبَّت من الأسطوانة ببرنامج Snappy Driver Installer Origin. ولا تدخل هذه الحزم إلا في النسخة الشخصية.

### هل هي آمنة؟

- **المصادر:** 271 برنامجًا عبر WinGet، وهو يسجّل عنوان التنزيل وبصمة SHA-256 لكل ملف. والعنوان هو عنوان الناشر نفسه في أغلب البرامج. ومن الاستثناءات: FFmpeg من إعداد Gyan Doshi، و OpenSSL من إعداد Shining Light Productions، و LosslessCut و mpv من إعداد متطوعين، و PostgreSQL من شركة EDB التي يحيل إليها موقعه، و MSI Afterburner من موقع مرآة (mirror) لا من موقع MSI. وأربعة برامج أخرى من إصدارات ناشريها على GitHub، واثنان (Scratch و FreeFileSync) من موقعي ناشريهما، وواحد (Equalizer APO) من صفحة مشروعه على SourceForge. أما DaVinci Resolve فيشترط تعبئة نموذج تسجيل، لذلك تكتفي الواجهة بفتح صفحته.
- **التحقق:** تُقارن البصمة بالبصمة المنشورة عند التنزيل، ثم يُتحقَّق منها عند تجميع الأسطوانة، وفي ملف ISO بعد كتابته، وقبيل تثبيت كل برنامج. ولا توجد لدى السكربت بصمة منشورة لبرامج Scratch و FreeFileSync و Equalizer APO، لذلك يسجّل بصمة الملف الذي نزّله ويعتمد عليها في بقية المراحل.
- **تحذير برامج الحماية من `Start.exe`:** هذا الملف غير موقَّع رقميًا، وقد حذّرت منه ستة محركات فحص في VirusTotal في أكتوبر 2026. هو مشغّل صغير، و[كوده منشور هنا](launcher/Start.cs). ويمكنك استخدام `Start.cmd` بدلًا منه، فهو يفتح النافذة نفسها.

**ما الذي اختُبر، ومتى؟** في 11 أكتوبر 2026 كان على الأسطوانة 228 برنامجًا:

| الاختبار | النتيجة |
|---|---|
| تثبيت صامت داخل Windows Sandbox دون شبكة | ثُبّت 223 برنامجًا. فشل MySQL لأن بيئة الاختبار لا تضم VBScript. واستُثنيت أربعة برامج: اثنان يطرحان أسئلة، وواحد يحتاج إلى الإنترنت، و Docker Desktop لا يعمل داخل بيئة الاختبار. |
| فحص 256 ملفًا على VirusTotal | 209 ملفات سليمة، و30 ملفًا حذّر منها محرك أو محركان، و5 ملفات حذّرت منها ثلاثة محركات أو أكثر (أحد هذه الملفات `Start.exe`)، و12 ملفًا أكبر من الحد المسموح برفعه. |

أُضيف 58 برنامجًا بعد ذلك: 50 في الأسبوع نفسه، و8 في يناير 2027. اجتازت هذه البرامج مطابقة البصمات، لكنها لم تدخل في نتائج هذين الاختبارين. النتائج الكاملة: [التثبيت](docs/reports/sandbox-test-2026-10.md)، و[VirusTotal](docs/reports/virustotal-2026-10.md).

### الأوامر

| ما تريده | الأمر |
|---|---|
| بناء الأسطوانة الكاملة لنفسك | `pwsh ./build.ps1` |
| جلب الإصدارات الأحدث وتنزيل ما تغيّر فقط | أضف <code dir="ltr">-Update</code> إلى الأمر الذي بنيت به الأسطوانة |
| اختيار مكان ملف ISO | أضف <code dir="ltr">-IsoPath D:\FreeToolkit.iso</code> |
| حفظ البرامج المنزَّلة على قرص NTFS آخر | أضف <code dir="ltr">-BuildRoot E:\FreeToolkit-build</code> إلى `build.ps1`، وكذلك إلى `fetch-drivers.ps1` و `export-kit.ps1` عند استخدامهما |
| الاستغناء عن التعريفات | أضف <code dir="ltr">-NoDrivers</code> |
| صنع النسخة الصغيرة، وهي ملف zip بلا برامج | `pwsh ./build.ps1 -Edition online` |
| إضافة البرامج أو حذفها أو فحصها من نافذة | انقر `Free Toolkit Manager.cmd` نقرًا مزدوجًا |
| نسخ الأداة وما نزّلته إلى ذاكرة USB | `pwsh ./tools/export-kit.ps1 -To D:\FreeToolkit-Kit` |
| إعادة بناء الأسطوانة الكاملة الشخصية تلقائيًا كل أربعة أسابيع | `pwsh ./tools/register-monthly-update.ps1` (وللأسطوانة الصغيرة الشخصية أضف <code dir="ltr">-Profile basic</code>) |
| إعادة اختبار التثبيت | `pwsh ./tools/sandbox-test.ps1` |
| إعادة فحص VirusTotal بمفتاحك الخاص | `pwsh ./tools/virustotal-check.ps1` |
| تشغيل اختبارات المشروع | `pwsh ./tests/run-tests.ps1` |

واقرأ أيضًا: [كيف تضيف برنامجًا إلى الأسطوانة](docs/add-programs.md#العربية).

### معلومات تهمّك

- لا يمكن تثبيت Equalizer APO و FreeFileSync تثبيتًا صامتًا، لذلك تجد عليهما علامة في الواجهة ويأتيان في آخر القائمة، وتجيب أنت عن أسئلتهما. ويحتاج Rustup إلى الإنترنت.
- لكل برنامج رخصته، وعلى الأسطوانة صفحة تجمع الرخص كلها مع روابطها.
- أسماء البرامج وشعاراتها ملك لأصحابها، ولا تربط هذا المشروع بهم أي علاقة.
- انطلق اختيار البرامج من قوائم [موقع معتز](https://mutaz.net/free-programs/) و SourceForge. وخط الواجهة هو IBM Plex Sans Arabic برخصة [SIL Open Font License](app/fonts/OFL.txt).

### الرخصة

كود الأداة ونصوصها برخصة [MIT](LICENSE). لك أن تستخدمها وتعدّلها وتوزّعها، بشرط أن يبقى نص الرخصة معها. وعلى كل أسطوانة نسخة منه في <code dir="ltr">app\LICENSE.txt</code>.

ولا تشمل هذه الرخصة البرامج التي ينزّلها سكربت البناء، ولا أسماءها وشعاراتها، ولا الأوصاف القادمة من WinGet، ولا خط الواجهة. **وهي لا تسمح بتوزيع البرامج نفسها:** إذا صنعت أسطوانة لغيرك، فاستخدم <code dir="ltr">-Edition public</code>.

</div>
