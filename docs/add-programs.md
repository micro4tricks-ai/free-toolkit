# Add a program to the disc · إضافة برنامج إلى الأسطوانة

[English](#english) &nbsp;•&nbsp; [العربية](#العربية)

## English

Double-click `Free Toolkit Manager.cmd` in the main folder. If PowerShell 7 is missing, it offers to install it. The window is in Arabic and has four tabs. It uses the downloads in a `FreeToolkit-build` folder beside the toolkit folder if there is one, otherwise in `C:\FreeToolkit-build`.

<img src="screenshots/manager.png" width="860" alt="The program manager window with its four tabs">

### 1. From WinGet (<span dir="rtl">برنامج من WinGet</span>)

1. Search by name and select a result.
2. The tool checks it before you add it: is it already on the disc, is there a 64-bit version, does it install silently, what else does it need, and which license it has.
3. Write a short description, choose the pages it belongs to, and add it.
4. The tool downloads the program right away and compares it with its official hash. If that fails, it offers to remove it again.

The tool marks every open source program as one you may share. Before you build a `-Edition public` disc, read what the publisher says about passing on the setup file. If it is not allowed, set `redistributable` to `false` for that program in `catalog/catalog.json`.

### 2. From a file on your PC (من ملف على جهازك)

Drop an `exe`, `msi` or `zip` file into the window. Check that it came from the official site: the tool shows its hash and digital signature, but it cannot know where you got it. If the program runs without being installed, tick the portable box.

Files added this way stay in the `local-packages` folder on your PC. Git ignores that folder, so do not commit a catalog entry that depends on it.

### 3. A portable version of a program already on the disc (نسخة محمولة)

This gives a program the **Run** button. Choose where the portable version comes from:

- **Unpack the MSI installer.** No extra download, and the disc does not grow.
- **An official portable file from the program's GitHub page.** Only files with a published hash are accepted.
- **A file you already have** from the publisher's site.

Then choose the main `exe` and save. The tool unpacks it with the disc's own engine, without opening the program, and restores the previous setting if that fails.

### 4. Programs you added (البرامج التي أضفتها)

Remove a program, or test its download again.

When you are done, press the build button at the bottom. It always builds the full personal disc (the first time, about 50 GB of downloads and 110 GB of free space) and saves the ISO in your Videos folder. For the small disc, run `pwsh ./build.ps1 -Profile basic` instead: a program you added is on it only if you put it on the `essentials` page.

### The same from the command line

```powershell
# check a program without adding it
pwsh ./tools/add-program.ps1 -Check Flameshot.Flameshot

# add a program from WinGet
pwsh ./tools/add-program.ps1 -WingetId Flameshot.Flameshot -DescriptionAr 'التقاط الشاشة والتعليق عليها' -Pages office

# add a file; use -Portable if it runs without being installed
pwsh ./tools/add-program.ps1 -File D:\setup.exe -Name 'My App' -DescriptionAr 'وصف قصير' -Pages system -SilentArgs '/S'

# give a program a Run button from its own MSI, or from a file in its GitHub releases (use your program's names)
pwsh ./tools/add-program.ps1 -PortableFor Publisher.Program -Source msi -RunFile program.exe
pwsh ./tools/add-program.ps1 -PortableFor Publisher.Program -Source github -Repo owner/repository -Asset 'program-1.2.3-win-x64.zip' -RunFile program.exe
```

Page names: `essentials`, `office`, `education`, `developers`, `designers`, `media`, `engineers`, `internet`, `security`, `system`, `backup`, `mobile`, `ai`, `games`.

---

<div dir="rtl">

## العربية

انقر الملف `Free Toolkit Manager.cmd` في المجلد الرئيسي نقرًا مزدوجًا. وإذا لم يكن PowerShell 7 مثبَّتًا، فستعرض الأداة تثبيته. في النافذة أربعة تبويبات. وتستخدم الأداة البرامج المنزَّلة في المجلد `FreeToolkit-build` إذا كان بجوار مجلد الأداة، وإلا فتستخدم `C:\FreeToolkit-build`.

### 1. برنامج من WinGet

1. ابحث بالاسم واختر نتيجة.
2. تفحص الأداة البرنامج قبل إضافته: هل هو على الأسطوانة مسبقًا؟ وهل له نسخة 64 بت؟ وهل يُثبَّت بصمت؟ وما الذي يحتاج إليه؟ وما رخصته؟
3. اكتب وصفًا قصيرًا، واختر الصفحات التي يظهر فيها، ثم أضفه.
4. تنزّل الأداة البرنامج فورًا وتطابقه مع بصمته الرسمية. وإذا فشل ذلك عرضت عليك إزالته.

تعدّ الأداة كل برنامج مفتوح المصدر برنامجًا يجوز توزيعه. لذلك اقرأ ما يقوله الناشر عن توزيع ملف التثبيت قبل أن تبني أسطوانة بالخيار <code dir="ltr">-Edition public</code>. فإن لم يسمح به فاجعل قيمة `redistributable` لهذا البرنامج `false` في الملف `catalog/catalog.json`.

### 2. من ملف على جهازك

اسحب ملف `exe` أو `msi` أو `zip` إلى النافذة. تأكد من أنه من الموقع الرسمي: تعرض الأداة بصمته وتوقيعه الرقمي، لكنها لا تستطيع أن تعرف من أي موقع نُزِّل. وإذا كان البرنامج يعمل دون تثبيت فحدّد خانة البرنامج المحمول.

تبقى الملفات المضافة بهذه الطريقة في المجلد `local-packages` على جهازك، ويتجاهل Git هذا المجلد. لذلك لا ترفع إلى المستودع تعديلًا في قائمة البرامج (`catalog/catalog.json`) يشير إلى ملف داخل `local-packages`.

### 3. نسخة محمولة لبرنامج على الأسطوانة

يضيف هذا التبويب زر «تشغيل» إلى البرنامج. اختر مصدر النسخة المحمولة:

- **فك ملف التثبيت MSI:** لا يحتاج إلى تنزيل، ولا يزيد حجم الأسطوانة.
- **ملف محمول رسمي من صفحة البرنامج على GitHub:** لا تُقبل إلا الملفات التي لها بصمة منشورة.
- **ملف لديك** من موقع الناشر.

ثم اختر ملف `exe` الرئيسي واحفظ. تجرّب الأداة فك النسخة المحمولة كما تُفك عند تشغيلها من الأسطوانة، لكنها لا تفتح البرنامج. وإذا فشلت التجربة أعادت الإعداد السابق.

### 4. البرامج التي أضفتها

أزِل برنامجًا، أو أعد تجربة تنزيله.

وعندما تنتهي، اضغط «إعادة بناء الأسطوانة» في الأسفل. يبني هذا الزر الأسطوانة الكاملة الشخصية دائمًا (تنزيل نحو 50 غيغابايت في المرة الأولى، ونحو 110 غيغابايت من المساحة الفارغة)، ويحفظ ملف ISO في مجلد الفيديو. أما الأسطوانة الصغيرة فابنِها بالأمر `pwsh ./build.ps1 -Profile basic`، ولا يدخلها برنامج أضفته إلا إذا وضعته في صفحة «الأساسيات».

### من سطر الأوامر

الأوامر نفسها موجودة في [القسم الإنجليزي](#the-same-from-the-command-line)، ومعها أسماء الصفحات.

</div>
