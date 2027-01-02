[English](README.md) | [简体中文](README.zh-CN.md) | [日本語](README.ja.md) | [한국어](README.ko.md) | [Español](README.es.md) | [Português (Brasil)](README.pt-BR.md) | [Русский](README.ru.md) | [Deutsch](README.de.md) | [Français](README.fr.md) | **العربية**

<div align="center">

<img src="docs/images/logo.png" alt="Boost" width="112" height="112">

# Boost

**تطبيق مجاني ومفتوح المصدر للذاكرة ومساحة القرص، على ماك وويندوز.**<br>
يعمل من شريط القوائم، ويُظهر ما يستهلك ذاكرة RAM فعلاً، ويوقف مؤقتاً التطبيقات التي لا تستخدمها، ويجد ما يمكن حذفه بأمان. كما يعثر على خوادم التطوير وخوادم MCP ووكلاء البرمجة التي ما زالت تعمل بعد إغلاق الطرفية.

[![Release](https://img.shields.io/github/v/release/Kernel-Hunter/boost?style=for-the-badge&logo=github&logoColor=white&labelColor=0d1117&color=159e86)](https://github.com/Kernel-Hunter/boost/releases/latest)
[![Stars](https://img.shields.io/github/stars/Kernel-Hunter/boost?style=for-the-badge&logo=github&logoColor=white&labelColor=0d1117&color=159e86)](https://github.com/Kernel-Hunter/boost/stargazers)
[![License](https://img.shields.io/badge/license-GPL--3.0-159e86?style=for-the-badge&logo=gnu&logoColor=white&labelColor=0d1117)](LICENSE)
[![macOS](https://img.shields.io/badge/macOS-14%2B-159e86?style=for-the-badge&logo=apple&logoColor=white&labelColor=0d1117)](https://github.com/Kernel-Hunter/boost/releases/latest)
[![Windows](https://img.shields.io/badge/Windows-10_and_11-159e86?style=for-the-badge&logo=data:image/svg%2Bxml;base64,PHN2ZyB4bWxucz0iaHR0cDovL3d3dy53My5vcmcvMjAwMC9zdmciIHZpZXdCb3g9IjAgMCAyNCAyNCIgZmlsbD0iI2ZmZiI%2BPHBhdGggZD0iTTIgMmg5LjV2OS41SDJ6TTEyLjUgMkgyMnY5LjVoLTkuNXpNMiAxMi41aDkuNVYyMkgyek0xMi41IDEyLjVIMjJWMjJoLTkuNXoiLz48L3N2Zz4%3D&labelColor=0d1117)](https://github.com/Kernel-Hunter/boost/releases/latest)

[الموقع](https://kernel-hunter.github.io/boost/) &nbsp;·&nbsp;
[التنزيل](https://github.com/Kernel-Hunter/boost/releases/latest) &nbsp;·&nbsp;
[الأدلة](https://kernel-hunter.github.io/boost/guides/) &nbsp;·&nbsp;
[الإبلاغ عن خطأ](https://github.com/Kernel-Hunter/boost/issues/new/choose)

<br>

<img src="docs/images/memory.png" alt="Boost's Memory tab: a pressure gauge, a history chart, and running apps grouped with their helper processes" width="820">

</div>

<br>

> ترجمة مختصرة. النسخة الإنجليزية [README](README.md) هي النسخة الكاملة والمرجع المعتمد.

إذا نظرت إلى CleanMyMac أو iStat Menus أو AppCleaner ولم ترغب في اشتراك، فإن Boost يغطي الأجزاء التي يستخدمها معظم الناس فعلاً. لا حساب ولا تحليلات، ولا يرسل سوى أمرين يمكنك إيقافهما: التحقق من التحديثات، وتقرير بعد حدوث عطل.

## التثبيت

| حاسوبك | التنزيل | بعد ذلك |
| --- | --- | --- |
| **Mac**, macOS 14 أو أحدث، Apple Silicon أو Intel | [Boost.zip](https://github.com/Kernel-Hunter/boost/releases/latest/download/Boost.zip) | افتحه واسحب Boost إلى مجلد التطبيقات |
| **Windows** 10 أو 11 | [Boost.exe](https://github.com/Kernel-Hunter/boost/releases/latest/download/Boost.exe) | ضعه في مكان ثابت ثم افتحه |

على ويندوز يظهر تحذير SmartScreen في المرة الأولى. اختر **مزيد من المعلومات** ثم **التشغيل على أي حال**.

على ماك يمكنك أيضاً استخدام Homebrew:

```bash
brew install --cask kernel-hunter/boost/boost
```

أو ابنِه بنفسك. يستغرق الوقت نفسه تقريباً ولا يمر عبر Gatekeeper إطلاقاً:

```bash
git clone https://github.com/Kernel-Hunter/boost.git
cd boost && ./Scripts/build.sh
```

يتطلب macOS 14 أو أحدث. ملف تنفيذي شامل واحد يعمل على Apple Silicon وIntel. يُبنى باستخدام Command Line Tools، فلا حاجة إلى Xcode.

### التحديث

بدءاً من الإصدار 1.5.0 يحدّث Boost نفسه. اختر Check for Updates… من قائمة Boost، أو دعه يتحقق عند فتحه ثم كل خمس دقائق. عندما يصدر إصدار جديد ترى ما تغيّر وتنقر Install. لا شيء تحذفه أو تنزّله يدوياً، ويعمل الأمر بالطريقة نفسها إذا ثبّته عبر Homebrew.

إذا كان لديك الإصدار 1.4.1 أو أقدم، فحدّث مرة واحدة بالطريقة القديمة (`brew upgrade --cask boost`، أو نزّل ملف zip الجديد). بعد ذلك يتولى التطبيق الأمر.

<details>
<summary><b>حول التوقيع وGatekeeper</b></summary>

<br>

لم يخضع Boost للتوثيق (notarization)، لأن التوثيق يتطلب حساب مطوّر Apple مدفوعاً. سيمنع Gatekeeper ملف `.zip` المنزَّل في أول مرة. يزيل Homebrew cask علامة الحجر الصحي نيابةً عنك، والبناء من المصدر لا يضعها أصلاً، فاستخدم إحدى هاتين الطريقتين.

إذا نزّلت ملف zip رغم ذلك: في macOS 14 انقر بزر الفأرة الأيمن على التطبيق واختر Open. في macOS 15 وما بعده افتحه مرة واحدة، ثم انتقل إلى System Settings ثم Privacy & Security، وانقر Open Anyway بجانب الرسالة المتعلقة بـ Boost.

</details>

## ماذا يفعل

| | |
| --- | --- |
| **نافذة شريط القوائم** | ضغط الذاكرة، ورسم بياني قصير، والـ swap، والذاكرة المخزّنة مؤقتاً والمضغوطة، وأكثر خمسة تطبيقات استهلاكاً. أشِر إلى أحدها لإيقافه مؤقتاً أو إغلاقه. Free Memory على بعد نقرة واحدة. |
| **العمليات المتروكة** | يعثر على خوادم MCP وخوادم التطوير ووكلاء البرمجة وغيرها من أدوات المطورين التي تبقى تعمل بعد إغلاق الطرفية أو التطبيق (تظهر باسم Left Running). يعرض ذاكرة كل منها ومجلد المشروع والأمر. لا يُحدَّد شيء تلقائياً، ولا تظهر خدمات launchd أو `brew services`. |
| **أسبوع من السجل** | قراءة واحدة كل دقيقة لمدة سبعة أيام. اعرضها كرسم بياني لآخر ساعتين أو 24 ساعة أو 7 أيام، مع الذروة والمتوسط وعدد مرات دخول جهازك في الـ swap. |
| **إيقاف مؤقت لا إغلاق** | يجمّد التطبيق وعملياته المساعدة. لا استهلاك للمعالج، وتبقى الحالة محفوظة، ويستأنف تماماً من حيث توقف. أوقف التطبيقات مؤقتاً تلقائياً بعد 5 إلى 60 دقيقة في الخلفية. |
| **تنبيهات ذات معنى** | إشعار عندما يتجاوز الـ swap ‏1 أو 2 أو 4 GB، أو عندما تبقى الذاكرة شحيحة دقيقة كاملة. يذكر التطبيق الأكثر استهلاكاً. تُتجاهل الارتفاعات القصيرة. |
| **القرص** | ذاكرات مؤقتة تعيد الأداة المالكة بناءها: Homebrew وnpm وpip وCargo وGradle وXcode DerivedData ودعم الأجهزة والمحاكيات وذاكرات التطبيقات المؤقتة والسجلات. تُعرض صورة قرص Docker مع أمر تصغيرها ولا تُحذف أبداً. |
| **المشاريع** | مجلدات `node_modules` القديمة و`target` الخاصة بـ Rust و`.build` الخاصة بـ SwiftPM وvirtualenvs وCocoaPods في مشاريع لم تلمسها منذ 30 إلى 180 يوماً. |
| **الملفات الكبيرة** | أكبر الملفات في Downloads وDesktop وDocuments وMovies وMusic وPictures، مع تاريخ آخر مرة فتحت فيها كل ملف. |
| **نماذج الذكاء الاصطناعي** | النماذج التي نزّلتها Ollama وHugging Face وLM Studio مع أحجامها. تتشارك نماذج Ollama الملفات، لذا يمثّل كل حجم ما يحرره حذف ذلك النموذج وحده. |
| **إلغاء التثبيت** | اختر تطبيقاً أو أسقط واحداً على النافذة. تُعرض البقايا في Library مع أحجامها قبل نقل أي شيء، مع إمكانية Undo. |
| **Copy Report** | ملخص بنص عادي للإبلاغ عن الأخطاء: جهازك، والضغط، والـ swap، وأكبر التطبيقات. أسماء التطبيقات وأحجامها فقط، بلا مسارات ملفات، ولا يُرسل شيء إلى أي مكان. |

وأيضاً: التشغيل عند تسجيل الدخول، وشارة في Dock، واختصار عام اختياري (⌥⌘B)، والوضعان الفاتح والداكن، وLiquid Glass على macOS 26. تحصل الأنظمة الأقدم على مظهر مادة بسيط.

## لقطات الشاشة

<table>
  <tr>
    <td width="50%"><img src="docs/images/disk.png" alt="Boost's Disk tab: reclaimable caches with an explanation of each and nothing ticked by default"></td>
    <td width="50%"><img src="docs/images/ai-models.png" alt="Boost's AI Models tab: Ollama and Hugging Face models with sizes and last use, nothing ticked"></td>
  </tr>
  <tr>
    <td align="center"><sub><b>Disk</b>: لا شيء محدد مسبقاً</sub></td>
    <td align="center"><sub><b>AI Models</b>: ما يحرره حذف كل نموذج</sub></td>
  </tr>
  <tr>
    <td width="50%"><img src="docs/images/uninstall.png" alt="Boost's Uninstall tab: a searchable list of installed apps with sizes and when each was last used"></td>
    <td width="50%" align="center"><img src="docs/images/popover.png" alt="Boost's menu bar popover: a memory pressure gauge, a graph, the apps using the most memory, and free disk space" width="240"></td>
  </tr>
  <tr>
    <td align="center"><sub><b>Uninstall</b>: تُعرض البقايا قبل نقل أي شيء</sub></td>
    <td align="center"><sub><b>نافذة شريط القوائم</b></sub></td>
  </tr>
</table>

<a href="https://kernel-hunter.github.io/boost/#film"><img src="docs/images/video.jpg" alt="شاهد الفيديو" width="100%"></a>

## لماذا بُني بهذه الطريقة

تعرض معظم أدوات تنظيف ماك رقماً كبيراً وتعرض تصغيره. وهذا الرقم غالباً هو الذاكرة المخزّنة مؤقتاً، وهي ذاكرة يستفيد منها macOS جيداً، وتقليصها يجعل جهازك أبطأ. يفعل Boost العكس عن قصد.

- **يخبرك عندما لا يوجد ما يستدعي فعل شيء.** إذا كان الـ swap عند الصفر، يقول العنوان إن جهازك يتحمل الحمل.
- **يشرح الرقم قبل أن يعرض تغييره.** تُعرض الذاكرة المخزّنة مؤقتاً على أنها متاحة، لأنها كذلك فعلاً.
- **لا شيء محدد مسبقاً نيابةً عنك.** حذف الملفات ينبغي أن يكون قراراً منك.
- **يذهب كل شيء تقريباً إلى سلة المهملات،** فيمكنك إعادته. وحدها الذاكرات المؤقتة في تبويب Disk تُحذف، وتذكر الشاشة ذلك.
- **طبقتا أمان تحميان الحذف.** قائمة سماح بما يجوز فحصه، وفحص ثانٍ للمسار بعد تحليله قبل كل عملية إزالة مباشرة. الرابط الرمزي داخل ذاكرة مؤقتة يشير إلى مستنداتك هو الطريقة التي تدمّر بها أدوات كهذه البيانات، وفي المشروع اختبار يبني هذا الفخ بالضبط.

هل الموضوع جديد عليك؟ تشرح [الأدلة](https://kernel-hunter.github.io/boost/guides/) ضغط الذاكرة والذاكرة المخزّنة مؤقتاً وSystem Data وكيفية إزالة تطبيق بالكامل، سواء مع Boost أو بدونه.

## FAQ

<details>
<summary><b>هل يعمل Free Memory فعلاً؟</b></summary>

<br>

تستدعي أدوات ويندوز مثل Mem Reduct الدالة `EmptyWorkingSet`، التي تتيح لعملية دفع صفحات عملية أخرى إلى ملف الترحيل. لا يوجد في macOS ما يعادلها علناً، كما يُظهر [الكود المصدري لنواة Apple](https://github.com/apple-oss-distributions/xnu/blob/main/doc/vm/memorystatus_notify.md). ولن يفيد ذلك أصلاً. فـ macOS يضغط الذاكرة بدل أن يلجأ إلى الـ swap مبكراً، وقراءة صفحة مضغوطة من RAM أسرع بكثير من إعادة قراءتها من SSD.

لذلك يستخدم Boost ما يوفره macOS فعلاً. يطلب الذاكرة من النظام عبر أداة Apple نفسها `memory_pressure`، التي تدفع النواة إلى تحرير الصفحات الخاملة وضغط ما تستطيع. ثم يقارن القراءات قبل ذلك وبعده ولا يبلّغ إلا عما توقف استخدامه فعلاً. لا يغلق تطبيقات ولا يحذف ملفات ولا يطلب كلمة مرور، ويتوقف مبكراً إذا بدأ الـ swap بالازدياد.

توقع من بضع مئات من MB إلى نحو غيغابايت في تشغيل عادي. وإذا لم يكن جهازك يعاني نقصاً في الذاكرة، فلا يوجد الكثير من الخامل ليُعاد. منذ الإصدار 1.7 يطلب Boost بقوة أكبر افتراضياً لأنه يستعيد المزيد. عند هذا المستوى قد ينهي macOS أيضاً عمليات مساعدة خاملة في الخلفية، كما يفعل كلما نفدت الذاكرة. أوقف Reclaim more في Settings للطريقة الألطف.

</details>

<details>
<summary><b>ما الأذونات التي يحتاجها؟</b></summary>

<br>

| ماذا | لماذا | متى |
| --- | --- | --- |
| لا شيء | قراءة جدول العمليات وإحصاءات الذاكرة، وإرسال إشارات إلى تطبيقاتك أنت | دائماً |
| Accessibility | معرفة ما إذا كانت للتطبيق نافذة مفتوحة | فقط لخيار «زر الإغلاق يُنهي التطبيق»، ولترك تطبيق ما زال يسألك شيئاً بعد Close |
| مجلداتك | العثور على الملفات الكبيرة في Desktop وDocuments وDownloads | قد يسألك macOS في أول مرة تنقر فيها Scan |
| Notifications | تنبيهات الـ swap والضغط | فقط إذا فعّلتها |
| Login item | تشغيل Boost عند تسجيل الدخول | فقط إذا فعّلته |
| Admin password | `/usr/sbin/purge` | فقط إذا فعّلت التفريغ الاختياري لذاكرة القرص المؤقتة |

لا يتتبع Boost كيف تستخدمه. وهو يجري نوعين من الطلبات الشبكية. الأول هو التحقق من التحديثات: ينزّل عبر HTTPS ملفاً صغيراً يذكر أحدث إصدار من `kernel-hunter.github.io`. لا يرسل أي معرّفات، بل ما يرسله أي تنزيل فقط (عنوان IP الخاص بك وUser-Agent يذكر إصدار Boost). يحدث ذلك عند فتح Boost، وكل بضع دقائق أثناء عمله، وعند نقرك Check for Updates. أوقف التحقق التلقائي من Settings ضمن Updates.

الثاني هو تقرير العطل. إذا تعطل Boost أو تجمّد، يرسل ما الذي تعطل وإصداره وإصدار macOS وطراز جهاز Mac، حتى يمكن إصلاح الخلل. لا اسم ولا ملفات ولا قائمة تطبيقات. يخبرك Boost قبل أول تقرير، ويمكنك إيقاف التقارير من Settings. راجع [SECURITY.md](SECURITY.md).

</details>

<details>
<summary><b>هل الإيقاف المؤقت لتطبيق آمن؟</b></summary>

<br>

يرسل الإيقاف المؤقت `SIGSTOP` إلى التطبيق وعملياته المساعدة، ويرسل الاستئناف `SIGCONT`. يكتب Boost ما جمّده في ملف إيجار ويشغّل حارساً صغيراً (watchdog)، فإذا تعطل Boost أو أُنهي، يُستأنف كل ما جمّده. لا يوقف نفسه مؤقتاً أبداً، ويمكن للتنبيه إيقاف التطبيقات التي حددتها مؤقتاً لكنه لا يستطيع إغلاقها.

</details>

<details>
<summary><b>هل هو مجاني فعلاً؟</b></summary>

<br>

نعم، والأجزاء المهمة ستبقى كذلك دائماً. الأمان والقراءات الصادقة وكل ما صدر مجانياً لن يُنقل خلف جدار دفع. القواعد مكتوبة في [`Pro.swift`](Sources/BoostKit/Pro.swift).

يعرض الشريط الجانبي أيضاً شاشات عليها قفل. هي تابعة لتطبيق Boost Pro، وهو تطبيق منفصل ما زال قيد الإنشاء وليس معروضاً للبيع. يمكنك إخفاؤها من Settings ضمن General.

</details>

<details>
<summary><b>هل توجد نسخة لسطر الأوامر؟</b></summary>

<br>

يؤدي `boost.sh` العمل نفسه دون واجهة، لاختصار لوحة مفاتيح أو لسكربت:

```bash
./boost.sh              # close apps and helpers
./boost.sh --pause      # freeze them instead
./boost.sh --resume     # unfreeze everything, system-wide
./boost.sh --dry-run    # show what it would touch, change nothing
```

تُكتب العناصر المثبّتة من التطبيق في `~/Library/Application Support/Boost/keep.txt`، ويقرأ السكربت الملف نفسه.

</details>

## البناء والمساهمة

```bash
./Scripts/build.sh          # build and install to /Applications
./Scripts/test.sh           # run the suite
```

استخدم `Scripts/test.sh` بدلاً من `swift test`. راجع [CONTRIBUTING.md](CONTRIBUTING.md) لمعرفة الخيارين اللذين يحتاجهما ولماذا تُحمّل رسائل الخطأ المسؤولية لشيء آخر. نرحب بالـ issues والـ pull requests. يطلب نموذج الإبلاغ عن الأخطاء Copy Report من النافذة، وهذا يسهّل كثيراً تتبع مشكلات الذاكرة.

الترجمات مرحّب بها، وكذلك تصحيحات المتحدثين الأصليين عبر pull request. النسخة الإنجليزية من README هي المصدر.

## الترخيص

GPL-3.0. راجع [LICENSE](LICENSE).

<div align="center">
<br>
من تطوير <a href="https://github.com/Kernel-Hunter">Karim Masmoudi</a>. إذا أفادك Boost، فإن نجمة تساعد الآخرين على اكتشافه.
</div>
