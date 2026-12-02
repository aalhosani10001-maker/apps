# لقطة (Laqta) — حالة التطبيق

محرر فيديو صغير مثل كاب كات، كود واحد بلغة أبل الحديثة (SwiftUI) للآيفون/الآيباد (iOS 16+) والماك (macOS 13+).
آخر نسخة: 1.1.0 — المعرّف com.abdelaziz.laqta (والماك com.abdelaziz.laqta.mac).
البناء: .github/workflows/build-apple.yml على خادم ماك (xcodegen + xcodebuild) → إصدار Laqta-<نسخة> فيه ملف الآيفون وملف الماك.
لقطات المحاكي: تشغيل المسار يدوياً مع shots=yes (ci/shots.sh، مقطع ci/sample.mp4، وسائط التشغيل -demo/-demoSelect/-demoExport/-demoEmpty).

## خريطة الملفات
- App/LaqtaApp.swift — نقطة البداية، RootView (التنقل، تنبيه العطل السابق، وضع التجربة)
- Model/Models.swift — AspectRatio، Clip (start/end/speed/volume/fill)، Project (starts، locate)؛ قراءة متسامحة للحقول الجديدة
- Model/ProjectStore.swift — مجلد لكل مشروع في Application Support/Laqta/Projects/<id> (project.json + media/)، addMedia
- Model/Effects.swift — ColorAdjust وColorFilter، Transition/TransitionKind، TextItem، AudioItem
- Engine/CompositionBuilder.swift — make() (المقاس ← صور النصوص ← build)، مساران فيديو وصوت متناوبان للانتقالات، الموسيقى، تعليمات الرسم؛ TextRender/TextBadge
- Engine/Compositor.swift — راسم إطارات خاص (LaqtaInstruction + LaqtaCompositor) بمحرك الصور: الألوان، الفلاتر، الانتقالات، النصوص؛ Effects
- Engine/PhotoVideo.swift — صورة ← فيديو ٣٠ ثانية بإطار كل ثانية (المقطع يبدأ ٣ ثوانٍ)
- Engine/Exporter.swift — ExportSettings (الدقة ٤٨٠–٢١٦٠، ٢٤–٦٠ إطاراً، H.264/HEVC، الحجم المتوقع)، ExportJob
- Engine/Thumbnails.swift — ThumbnailCache (مقرّبة لنصف ثانية) + ThumbTile
- Support/Diagnostics.swift — سجل التشخيص ومبلّغ الأعطال
- Support/Platform.swift — فروق الآيفون/الماك، سطح المشغّل، الحفظ في الصور، نافذة الحفظ للماك
- Support/Theme.swift — الألوان، تنسيق الوقت، rtl()/ltr()، ToolButton
- UI/HomeView.swift — الرئيسية، مشروع جديد من الصور/الملفات، بطاقات المشاريع (زر ⋯ بورقة إجراءات)
- UI/EditorModel.swift — المشغّل، التمرير، الصورة الثابتة، التراجع، التحديد (Selection)، أوامر المقاطع، قص الأطراف
- UI/EditorModel+Items.swift — النصوص، الموسيقى، سحب العناصر على الخط الزمني، الانتقالات والألوان للكل
- UI/EffectSheets.swift — نوافذ الألوان (معاينة حية)، الانتقال، النص، الصوت
- UI/EditorView.swift — شاشة المحرر وشريط الأدوات واختصارات الماك
- UI/TimelineView.swift — الخط الزمني في لوحة واحدة: المقاطع، أيقونات الانتقال، صف النصوص، صف الموسيقى، اللمس والسحب
- UI/ToolSheets.swift — السرعة، الصوت، المقاس
- UI/ExportView.swift — نافذة التصدير والنتيجة
- UI/MediaImport.swift — PickedMovie، الاستيراد، BusyOverlay
- UI/SettingsView.swift — الإصدار، المساحة، نسخ سجل التشخيص

## القرارات
- الواجهة عربية من اليمين لليسار، والخط الزمني دائماً من اليسار لليمين.
- لا قوائم ضغط مطوّل (مشكلة انعكاس العربي) — زر ⋯ بورقة إجراءات.
- الاستيراد من الصور بالترميز الأصلي (بدون تحويل).

## المراحل
1. (1.0.0) الهيكل، الاستيراد، القص والتقسيم، السرعة والصوت، المقاس، التصدير
2+3. (1.1.0) الانتقالات (٩ أنواع)، الألوان والفلاتر، النص العربي، الموسيقى وصوت الفيديو، الصور كمقاطع — طلب تجربتها كلها مرة واحدة

## دروس (مهمة)
- لا تضع عنصراً منفصلاً لكل صورة مصغّرة داخل الخط الزمني تحت التنقل: سبّب تعليقاً كاملاً عند فتح المحرر (حلقة تفضيلات التنقل). الخط الزمني الآن لوحة رسم واحدة (Canvas) + ThumbStore.
- لا تمرّر دوالاً تُنشأ داخل كائن معزول على الخيط الرئيسي إلى كود يعمل في الخلفية؛ مرّر مسار المجلد بدلاً منها.
- مشغّل الفيديو في محاكي خوادم جت هب يظهر أسود؛ لذلك صورة ثابتة للإطار الحالي (poster) عند التوقف — مفيدة على الجهاز أيضاً.
- عدّادات الرسم (RenderCount) في السجل تكشف أي حلقة إعادة رسم.

## المشاكل المفتوحة
- لم يُجرَّب على جهاز حقيقي بعد (المحاكي: الفتح، التحديد، التصدير ١٠٨٠ نجح بحجم ١٧ م.ب لعشر ثوانٍ).
