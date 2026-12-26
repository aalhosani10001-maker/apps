# لقطة (Laqta) — حالة التطبيق

محرر فيديو صغير مثل كاب كات، كود واحد بلغة أبل الحديثة (SwiftUI) للآيفون/الآيباد (iOS 16+) والماك (macOS 13+).
آخر نسخة: 1.6.1 — المعرّف com.abdelaziz.laqta (والماك com.abdelaziz.laqta.mac).
البناء: .github/workflows/build-apple.yml على خادم ماك (xcodegen + xcodebuild) → إصدار Laqta-<نسخة> فيه ملف الآيفون وملف الماك.
لقطات المحاكي: تشغيل المسار يدوياً مع shots=yes (ci/shots.sh، مقطع ci/sample.mp4، وسائط التشغيل -demo/-demoSelect/-demoExport/-demoEmpty).

## خريطة الملفات
- App/LaqtaApp.swift — نقطة البداية، RootView (التنقل، تنبيه العطل السابق، وضع التجربة)
- Model/Models.swift — AspectRatio، Clip (start/end/speed/volume/fill)، Project (starts، locate)؛ قراءة متسامحة للحقول الجديدة
- Model/ProjectStore.swift — مجلد لكل مشروع في Application Support/Laqta/Projects/<id> (project.json + media/)، addMedia
- Model/Effects.swift — ColorAdjust وColorFilter، Transition/TransitionKind، TextItem، AudioItem
- Engine/CompositionBuilder.swift — make() (المقاس ← صور النصوص ← build)، مساران فيديو وصوت متناوبان للانتقالات، الموسيقى، تعليمات الرسم؛ TextRender/TextBadge
- Engine/Compositor.swift — راسم إطارات خاص (LaqtaInstruction + LaqtaCompositor) بمحرك الصور: الألوان، الفلاتر، الانتقالات، النصوص؛ Effects
- Engine/VoiceRecorder.swift — تسجيل التعليق الصوتي (إذن الميكروفون، جلسة الصوت)
- UI/MoreSheets.swift — تعديل الإطار (تدوير، قلب، تقريب، تحريك، حركة تقريب)، الملصق، التعليق الصوتي
- Resources/Fonts — المراعي، تجوّل، القاهرة، أميري، ريم كوفي، لاله‌زار (تُسجَّل عند التشغيل)
- Engine/AudioEnhancer.swift — تحسين الصوت دون اتصال: وحدة عزل الصوت في النظام + مرشّح + رفع المستوى (Clip.audioFile / AudioItem.originalFile)
- Engine/VideoEnhancer.swift — رفع الدقة بالذكاء الاصطناعي (VTFrameProcessor، نظام 26+، ليس في المحاكي) (Clip.originalFile)
- Engine/SmartFrame.swift — تتبع الوجه بالرؤية الحاسوبية (trackX/trackY كل trackStep)
- UI/EditorModel+AI.swift + UI/AISheet.swift — نافذة «الذكاء» وشريط التقدم
- Compositor: خلفية سينمائية بقناع الأشخاص (bokeh)، تتبع الوجه، الحدّة والتنقية في ColorAdjust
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

- Engine/Music/MusicStyle.swift — أنواع الموسيقى العشرة، كشف النوع والطاقة من الوصف، مولّد بذرة ثابت
- Engine/Music/MusicSynth.swift — آلات بالحساب (بيانو بنغمات جزئية متخامدة، وتر مقروص/عود، ماريمبا، جرس، باص، وسائد ووتريات بجدول موجة، إيقاع كامل ودم/تك)، صدى، إتقان نهائي
- Engine/Music/MusicComposer.swift — التأليف: سرعة تُضبط لتطابق طول الفيديو، خريطة طاقة للجمل (مقدمة/بناء/ذروة/استراحة/خاتمة)، تآلفات وقيادة أصوات، لحن من جمل إيقاعية، كتابة إلى ملف صوت
- UI/MusicSheet.swift — نافذة «مؤلف لقطة» + معاينة + نسخة أخرى + إضافة؛ وتجربة المحاكي -demoMusic / -demoMusicRun / -demoMusicRender

## القرارات
- الحفظ التلقائي: كل تعديل يُحفظ فوراً (saveNow)، ويُحفظ أيضاً عند الخروج من المحرر وعند ترك التطبيق، وكل نافذة تعديل تحفظ آخر قيمة عند إغلاقها. علامة «محفوظ» في الشريط العلوي.
- الواجهة عربية من اليمين لليسار، والخط الزمني دائماً من اليسار لليمين.
- لا قوائم ضغط مطوّل (مشكلة انعكاس العربي) — زر ⋯ بورقة إجراءات.
- الاستيراد من الصور بالترميز الأصلي (بدون تحويل).

## المراحل
1. (1.0.0) الهيكل، الاستيراد، القص والتقسيم، السرعة والصوت، المقاس، التصدير
2+3. (1.1.0) الانتقالات (٩ أنواع)، الألوان والفلاتر، النص العربي، الموسيقى وصوت الفيديو، الصور كمقاطع — طلب تجربتها كلها مرة واحدة

3+. (1.2.0) تعديل الإطار، خلفية ضبابية/لون للفراغات، ملصقات وشعارات، تعليق صوتي، ٦ خطوط عربية، حركات ظهور للنص والملصق، سحب وإفلات الملفات
- (1.3.0) الجودة الذكية: تحسين الصوت، رفع الدقة، خلفية سينمائية لأي فيديو، تتبع الوجه، الحدّة والتنقية
- التالي: 1.3.x الوضع السينمائي الحقيقي من الآيفون (إطار Cinematic)؛ ثم «مؤلف لقطة» للموسيقى المجانية الطويلة؛ ثم 1.4 الكلام
- الباقي (لم يُبنَ): ترجمة تلقائية للكلام، طبقات فيديو فوق بعض، إطارات مفتاحية، عكس الفيديو، تجميد إطار، قوالب جاهزة.

- (1.4.0) «مؤلف لقطة»: موسيقى مجانية بطول الفيديو على الجهاز بلا نماذج ولا تحميل (3 دقائق ≈ 26 ثانية على محاكي إنتل). عينات من كل نوع تُكتب في فرع النتائج shots/music-*.m4a. الخطوة القادمة الممكنة: نموذج صوتي مفتوح صغير لطبقة إضافية، وتحرير الوضع السينمائي الأصلي.

## دروس (مهمة)
- لا تضع عنصراً منفصلاً لكل صورة مصغّرة داخل الخط الزمني تحت التنقل: سبّب تعليقاً كاملاً عند فتح المحرر (حلقة تفضيلات التنقل). الخط الزمني الآن لوحة رسم واحدة (Canvas) + ThumbStore.
- لا تمرّر دوالاً تُنشأ داخل كائن معزول على الخيط الرئيسي إلى كود يعمل في الخلفية؛ مرّر مسار المجلد بدلاً منها.
- مشغّل الفيديو في محاكي خوادم جت هب يظهر أسود؛ لذلك صورة ثابتة للإطار الحالي (poster) عند التوقف — مفيدة على الجهاز أيضاً.
- خوادم الماك بمعالج أبل قد تتأخر أو تُلغى لنقص السعة: صار الافتراضي macos-15-intel (أبطأ لكنه متاح دائماً).
- عدّادات الرسم (RenderCount) في السجل تكشف أي حلقة إعادة رسم.

## المشاكل المفتوحة
- لم يُجرَّب على جهاز حقيقي بعد (المحاكي: الفتح، التحديد، التصدير ١٠٨٠ نجح بحجم ١٧ م.ب لعشر ثوانٍ).

## وثيقة المبادرة
- docs/initiative/laqta.html (المصدر، يُطبع بكروم: الخطوط من Resources/Fonts تُنسخ بجانبه) + laqta-initiative.pdf — المبادرة رقم 2 بعد «راصد»، ثيم المدينة البنفسجي.

## 1.5.0 (2026-12-13)
- «الكلام لنص»: Engine/Transcriber.swift (نموذج ويسبر large-v3-v20240930_626MB عبر مكتبة argmax-oss-swift 1.1.1، يتحمّل أول مرة إلى Application Support/Laqta/Models؛ صوت المقاطع + التعليق الصوتي فقط على الخط الزمني 16 كيلوهرتز)، Model/Captions.swift (تقسيم الأسطر الذكي، حذف العبارات المخترعة، أرقام إنجليزية، ملف ترجمة بالتوقيت/نص)، UI/CaptionSheet.swift (مراجعة وتصحيح، وضعها على الفيديو كنصوص caption=true، نسخ، مشاركة).
- التصدير: فيديو (مع/بدون طباعة الترجمة) / صوت (كامل أو بدون الموسيقى) / ترجمة (ملف بالتوقيت أو نص) — كل واحد بروحه؛ «حفظ في الملفات» على الآيفون.
- صور النصوص مخزنة مؤقتاً (TextRender.cached) لأن الترجمة قد تكون مئات الأسطر.
- المستودع صار عاماً (2026-12-13) بعد توقف دقائق البناء المدفوعة؛ مهلة البناء 70 دقيقة. تجربة الاستخراج على المحاكي لم تكتمل في أول تشغيل (انتهت المهلة)، أُعيد التشغيل للتحقق.

## 1.6.x (2026-12-14) تحرير مثل كاب كات
- UI/EditorModel+Edit.swift: حذف اليسار/اليمين من المؤشر لأي عنصر، تقسيم شامل، نسخ/لصق (عدة عناصر)، تكرار، فصل صوت المقطع (يسمّى «تعليق - صوت المقطع» حتى يدخل في الكلام لنص)، الطبقات، إعادة ترتيب بالسحب، تجميد الإطار (3 ث)، القفز بين القصّات، الالتصاق بالمؤشر وحواف المقاطع، التحديد المتعدد (Set<Selection>).
- Model/Layers.swift + Compositor/CompositionBuilder: طبقات فيديو/صورة فوق المشهد (مسارات مشتركة للطبقات غير المتداخلة، صوتها في المزيج)، LayerSheet للحجم والشفافية والصوت والموضع.
- TimelineView: صف الطبقات، سحب طرف أي مقطع للقص، سحب المقطع المحدد من وسطه لإعادة ترتيبه، مستطيل تحديد بالسحب في الفراغ (الماك دائماً، الجوال في وضع «تحديد عدة»)، زر الأوامر/التكبير مع النقر للإضافة، موجة الصوت للمقاطع وصف الصوت (Engine/Waveform.swift)، عجلة الماوس للتنقل ومع زر الأوامر للتكبير (Support/ScrollWheel.swift)، زر «تناسب».
- اختصارات: ⌘B تقسيم، Q/W حذف يسار/يمين، ⌘C/⌘V/⌘D، ⌘A تحديد الكل، Esc إلغاء، الأسهم إطار/ثانية، فوق/تحت القصّة السابقة/التالية، ⌘=/⌘- تكبير.
- «الكلام لنص» على المحاكي (إنتل) علِق عند الاستماع بنموذج صغير — لم يُتحقق منه بعد على جهاز.

## 1.7.0 (2026-12-15) ضغط الفيديو
- Engine/VideoCompressor.swift: إعادة ترميز إتش إي في سي بنفس الدقة والإطارات، معدل بيانات حسب البكسل (0.10/0.07/0.045)، لا يضغط إن لن يصغر 20%، يحافظ على الإتش دي آر (10 بت + خصائص الألوان)، الصوت كما هو إن كان إيه إيه سي، البيانات (التاريخ والموقع) بملف mov.
- UI/CompressView.swift: طابور عدة فيديوهات من الصور (photoLibrary .shared للمعرّف) أو الملفات؛ الحفظ في الصور بتاريخ الأصل وموقعه ومفضلته؛ خيار حذف الأصول (المحذوفة مؤخراً)؛ ملفات الماك تُحفظ بجانب الأصل «-مضغوط.mov». زر في الرئيسية.

## 1.7.3 (2026-12-17)
- Files picker on iPhone: SwiftUI fileImporter replaced by UIKit UIDocumentPickerViewController (Support/FilePicker.swift, `.filePicker` modifier; macOS keeps fileImporter). Root cause: the SwiftUI importer lost selection when the screen re-rendered.
- Verified by real UI test (UITests/FilesPickerTests.swift, target LaqtaUITests, runs inside ci/shots.sh): drives the picker via XCUIApplication(bundleIdentifier: "com.apple.DocumentManagerUICore.Service") — Browse → On My iPhone → لقطة → tap 2 files (checkmarks) → Open → editor shows 00:08. PASSED. Create ci/uitest-only to stop shots.sh right after the test.

## 1.8.0 (2026-12-23)
- Home: drop zone (drag & drop videos/photos anywhere on Home → new project), tools «ضغط الفيديو» + «تقسيم الفيديو حسب الحجم» (SplitView.swift / Engine/VideoSplitter.swift). Compress & split sheets also accept drops (Support/DropLoader.swift, `.dropFiles`).
- Split: passthrough (no re-encode), cuts only at keyframes (keyframe list via AVAssetReader, nil output settings; sample cursors are macOS-only), size planned from cumulative video bytes + audio overhead, re-export one keyframe shorter if over. Presets 25/40/50/100/200/500 MB + custom; MB = 1,000,000 with 2% margin. Output: Photos (toggle) or Files → On My iPhone → لقطة → مقاطع مقسمة; Mac: folder «<name>-مقسم» beside original.
- Verified on simulator: 20 s 5.4 MB test (ci/split-test.mp4, 1 s keyframes) at 1 MB → 7 parts, all < 980,000 bytes, contiguous. A video with one keyframe can't be split below its GOP size → clear message.
- CI lesson: `xcodebuild test` reinstalls the app → new data container; shots.sh re-reads DATA after the UI test.

## 1.9.0 (2026-12-26)
- Home tool «تقسيم الفيديو حسب الوقت» = SplitView(byTime: true): presets 15s/30s/1m/2m/3m + typed time (45 or 1:30). VideoSplitter.splitByTime cuts at the last keyframe within the limit (no re-encode, part ≤ chosen time, may be ~1s shorter); no keyframe list → exact time cuts.
- Verified on simulator: 20s test at 6s → 4 parts (0–5.07, 5.07–11.07, 11.07–17.07, 17.07–20). Files-picker UI test still passes.
