# Add a program to the disc · إضافة برنامج إلى الأسطوانة

[English](#english) &nbsp;•&nbsp; [العربية](#العربية)

## English

Double-click `Free Toolkit Manager.cmd` in the main folder. If PowerShell 7 is missing, it offers to install it. The window is in Arabic and has four tabs.

<img src="screenshots/manager.png" width="860" alt="The program manager window with its four tabs">

### 1. From WinGet (برنامج من WinGet)

1. Search by name and select a result.
2. The tool checks it before you add it: is it already on the disc, is there a 64-bit version, does it install silently, what else does it need, and which license it has.
3. Write a short description, choose the pages it belongs to, and add it.
4. The tool downloads the program right away and compares it with its official hash. If that fails, it offers to remove it again.

### 2. From a file on your PC (من ملف على جهازك)

Drop an `exe`, `msi` or `zip` file into the window. Check that it came from the official site: the tool shows its hash and digital signature, but it cannot know where you got it. If the program runs without being installed, tick the portable box.

Files added this way stay in the `local-packages` folder on your PC. Git ignores that folder, so do not commit a catalog entry that depends on it.

### 3. A portable version of a program already on the disc (نسخة محمولة)

This gives a program the **Run** button. Choose where the portable version comes from:

- **Unpack the MSI installer.** No extra download, and the disc does not grow.
- **An official portable file from the program's GitHub page.** Only files with a published hash are accepted.
- **A file you already have** from the publisher's site.

Then choose the main `exe` and save. The tool tries the program with the disc's own engine and restores the previous setting if it fails.

### 4. Programs you added (البرامج التي أضفتها)

Remove a program, or test its download again.

When you are done, press the build button at the bottom to make a new ISO.

### The same from the command line

```powershell
# check a program without adding it
pwsh ./tools/add-program.ps1 -Check Inkscape.Inkscape

# add a program from WinGet
pwsh ./tools/add-program.ps1 -WingetId Inkscape.Inkscape -DescriptionAr 'رسم متجه' -Pages designers

# add a file; use -Portable if it runs without being installed
pwsh ./tools/add-program.ps1 -File D:\setup.exe -Name 'My App' -DescriptionAr 'وصف قصير' -Pages system -SilentArgs '/S'

# give a program a Run button from its own MSI, or from a file in its GitHub releases
pwsh ./tools/add-program.ps1 -PortableFor VideoLAN.VLC -Source msi -RunFile vlc.exe
pwsh ./tools/add-program.ps1 -PortableFor OBSProject.OBSStudio -Source github -Repo obsproject/obs-studio -Asset 'OBS-Studio-32.2.2-Windows-x64.zip' -RunFile obs64.exe
```

Page names: `essentials`, `office`, `education`, `developers`, `designers`, `media`, `engineers`, `internet`, `security`, `system`, `backup`, `mobile`, `ai`, `games`.

---

<div dir="rtl">

## العربية

انقر الملف `Free Toolkit Manager.cmd` في المجلد الرئيسي نقرًا مزدوجًا. وإذا لم يكن PowerShell 7 مثبَّتًا، فستعرض الأداة تثبيته. في النافذة أربعة تبويبات.

### 1. برنامج من WinGet

1. ابحث بالاسم واختر نتيجة.
2. تفحص الأداة البرنامج قبل إضافته: هل هو على الأسطوانة مسبقًا؟ وهل له نسخة 64 بت؟ وهل يُثبَّت بصمت؟ وما الذي يحتاج إليه؟ وما رخصته؟
3. اكتب وصفًا قصيرًا، واختر الصفحات التي يظهر فيها، ثم أضفه.
4. تنزّل الأداة البرنامج فورًا وتطابقه مع بصمته الرسمية. وإذا فشل ذلك عرضت عليك إزالته.

### 2. من ملف على جهازك

اسحب ملف `exe` أو `msi` أو `zip` إلى النافذة. تأكد من أنه من الموقع الرسمي: تعرض الأداة بصمته وتوقيعه الرقمي، لكنها لا تعرف من أين حصلت عليه. وإذا كان البرنامج يعمل دون تثبيت فحدّد خانة البرنامج المحمول.

تبقى الملفات المضافة بهذه الطريقة في المجلد `local-packages` على جهازك، ويتجاهله Git. لذلك لا ترفع إلى المستودع برنامجًا يعتمد عليه.

### 3. نسخة محمولة لبرنامج على الأسطوانة

يضيف هذا التبويب زر «تشغيل» إلى البرنامج. اختر مصدر النسخة المحمولة:

- **فك ملف التثبيت MSI:** لا يحتاج إلى تنزيل، ولا يزيد حجم الأسطوانة.
- **ملف محمول رسمي من صفحة البرنامج على GitHub:** لا تُقبل إلا الملفات التي لها بصمة منشورة.
- **ملف لديك** من موقع الناشر.

ثم اختر ملف `exe` الرئيسي واحفظ. تجرّب الأداة تشغيل البرنامج بمحرك الأسطوانة نفسه، وإذا فشلت التجربة أعادت الإعداد السابق.

### 4. البرامج التي أضفتها

أزِل برنامجًا، أو أعد تجربة تنزيله.

وعندما تنتهي، اضغط «إعادة بناء الأسطوانة» في الأسفل لإنشاء ملف ISO جديد.

### من سطر الأوامر

الأوامر نفسها موجودة في [القسم الإنجليزي](#the-same-from-the-command-line)، ومعها أسماء الصفحات.

</div>
