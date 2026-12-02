# لقطة (Laqta) — حالة التطبيق

محرر فيديو صغير مثل كاب كات، كود واحد بلغة أبل الحديثة (SwiftUI) للآيفون/الآيباد (iOS 16+) والماك (macOS 13+).
آخر نسخة: 1.0.0 — المعرّف com.abdelaziz.laqta (والماك com.abdelaziz.laqta.mac).
البناء: .github/workflows/build-apple.yml على خادم ماك (xcodegen + xcodebuild) → إصدار Laqta-<نسخة> فيه ملف الآيفون وملف الماك.
لقطات المحاكي: تشغيل المسار يدوياً مع shots=yes (ci/shots.sh، مقطع ci/sample.mp4، وسائط التشغيل -demo/-demoSelect/-demoExport/-demoEmpty).

## خريطة الملفات
- App/LaqtaApp.swift — نقطة البداية، RootView (التنقل، تنبيه العطل السابق، وضع التجربة)
- Model/Models.swift — AspectRatio، Clip (start/end/speed/volume/fill)، Project (starts، locate)؛ قراءة متسامحة للحقول الجديدة
- Model/ProjectStore.swift — مجلد لكل مشروع في Application Support/Laqta/Projects/<id> (project.json + media/)، addMedia
- Engine/CompositionBuilder.swift — تجميع المقاطع (مسار فيديو واحد + صوت)، الاتجاه، ملاءمة/ملء، السرعة، الصوت؛ للمعاينة والتصدير
- Engine/Exporter.swift — ExportSettings (الدقة ٤٨٠–٢١٦٠، ٢٤–٦٠ إطاراً، H.264/HEVC، الحجم المتوقع)، ExportJob
- Engine/Thumbnails.swift — ThumbnailCache (مقرّبة لنصف ثانية) + ThumbTile
- Support/Diagnostics.swift — سجل التشخيص ومبلّغ الأعطال
- Support/Platform.swift — فروق الآيفون/الماك، سطح المشغّل، الحفظ في الصور، نافذة الحفظ للماك
- Support/Theme.swift — الألوان، تنسيق الوقت، rtl()/ltr()، ToolButton
- UI/HomeView.swift — الرئيسية، مشروع جديد من الصور/الملفات، بطاقات المشاريع (زر ⋯ بورقة إجراءات)
- UI/EditorModel.swift — المشغّل، التمرير، التراجع، تقسيم/حذف/تكرار/نقل، قص الأطراف بالسحب
- UI/EditorView.swift — شاشة المحرر وشريط الأدوات واختصارات الماك
- UI/TimelineView.swift — الخط الزمني (مؤشر ثابت، تكبير بالقرص، مقابض القص، المسطرة)
- UI/ToolSheets.swift — السرعة، الصوت، المقاس
- UI/ExportView.swift — نافذة التصدير والنتيجة
- UI/MediaImport.swift — PickedMovie، الاستيراد، BusyOverlay
- UI/SettingsView.swift — الإصدار، المساحة، نسخ سجل التشخيص

## القرارات
- الواجهة عربية من اليمين لليسار، والخط الزمني دائماً من اليسار لليمين.
- لا قوائم ضغط مطوّل (مشكلة انعكاس العربي) — زر ⋯ بورقة إجراءات.
- الاستيراد من الصور بالترميز الأصلي (بدون تحويل).

## المراحل
1. (1.0.0) الهيكل، الاستيراد، القص والتقسيم، السرعة والصوت، المقاس، التصدير — هذه النسخة
2. الانتقالات + تعديل الألوان والفلاتر
3. الموسيقى، النص العربي، الصور كمقاطع

## المشاكل المفتوحة
- لم يُجرَّب على جهاز بعد.
