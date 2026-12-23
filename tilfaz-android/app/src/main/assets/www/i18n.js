// النصوص بالعربي والإنجليزي — الأرقام دائماً غربية
var STR = {
  appName: ['تلفاز', 'Tilfaz'],
  live: ['البث المباشر', 'Live TV'], movies: ['الأفلام', 'Movies'], series: ['المسلسلات', 'Series'],
  favorites: ['المفضلة', 'Favorites'], search: ['البحث', 'Search'], settings: ['الإعدادات', 'Settings'],
  all: ['الكل', 'All'], recent: ['شوهدت مؤخراً', 'Recently watched'], cont: ['متابعة المشاهدة', 'Continue watching'],
  favLive: ['قنوات مفضلة', 'Favorite channels'], favMovies: ['أفلام مفضلة', 'Favorite movies'], favSeries: ['مسلسلات مفضلة', 'Favorite series'],
  noAccount: ['ما في اشتراك مضاف.\nأضف اشتراكك من الإعدادات.', 'No subscription yet.\nAdd one in Settings.'],
  addAccount: ['إضافة اشتراك', 'Add subscription'], goSettings: ['افتح الإعدادات', 'Open Settings'],
  nothing: ['ما في شي هنا', 'Nothing here'], noFav: ['اضغط زر القائمة في الريموت على أي قناة أو فيلم لإضافته للمفضلة', 'Press the Menu button on any channel or movie to add it to Favorites'],
  play: ['تشغيل', 'Play'], resume: ['استئناف', 'Resume'], fromStart: ['من البداية', 'From start'],
  addFav: ['إضافة للمفضلة', 'Add to favorites'], remFav: ['إزالة من المفضلة', 'Remove from favorites'],
  addedFav: ['أضيف للمفضلة', 'Added to favorites'], removedFav: ['أزيل من المفضلة', 'Removed from favorites'],
  season: ['الموسم', 'Season'], episode: ['الحلقة', 'Episode'], seasons: ['المواسم', 'Seasons'],
  loading: ['جاري التحميل…', 'Loading…'], loadingAcct: ['جاري تحميل القنوات والأفلام…', 'Loading channels and movies…'],
  searchHint: ['اكتب اسم قناة أو فيلم أو مسلسل', 'Type a channel, movie or series name'],
  results: ['النتائج', 'Results'],
  xtream: ['اشتراك سيرفر (اسم مستخدم وكلمة سر)', 'Server subscription (username & password)'],
  m3u: ['رابط قائمة تشغيل', 'Playlist link'],
  server: ['رابط السيرفر', 'Server URL'], user: ['اسم المستخدم', 'Username'], pass: ['كلمة السر', 'Password'],
  listUrl: ['رابط القائمة', 'Playlist URL'], accName: ['اسم الاشتراك (اختياري)', 'Name (optional)'],
  save: ['حفظ وتحميل', 'Save & load'], cancel: ['إلغاء', 'Cancel'], del: ['حذف', 'Delete'], refresh: ['تحديث', 'Refresh'],
  activate: ['تفعيل', 'Use this'], active: ['المفعّل', 'Active'],
  accounts: ['الاشتراكات', 'Subscriptions'], general: ['عام', 'General'],
  liveFmt: ['صيغة البث المباشر', 'Live stream format'], liveFmtHint: ['إذا القنوات ما اشتغلت جرّب الصيغة الثانية', 'If channels fail, try the other format'],
  buffer: ['التخزين المؤقت', 'Buffer'], bufferHint: ['زِده إذا البث يقطّع', 'Increase if playback stutters'], sec: ['ثانية', 's'], secN: ['ثانية', 'seconds'],
  language: ['اللغة', 'Language'], langName: ['العربية', 'English'],
  diag: ['سجل التشخيص', 'Diagnostics'], version: ['النسخة', 'Version'], noDiag: ['ما في أخطاء مسجلة', 'No errors logged'], clear: ['مسح', 'Clear'],
  expires: ['ينتهي', 'Expires'], conns: ['الاتصالات', 'Connections'], unlimited: ['غير محدود', 'Unlimited'],
  errLogin: ['اسم المستخدم أو كلمة السر غير صحيحة', 'Wrong username or password'],
  errConn: ['تعذّر الاتصال بالسيرفر', "Can't reach the server"],
  errExpired: ['الاشتراك منتهي', 'Subscription expired'],
  errFields: ['اكتب الرابط واسم المستخدم وكلمة السر', 'Enter the URL, username and password'],
  errM3u: ['القائمة فاضية أو الرابط غير صحيح', 'The playlist is empty or the link is wrong'],
  confirmDel: ['متأكد تبي تحذف هذا الاشتراك؟', 'Delete this subscription?'], yes: ['نعم، احذف', 'Yes, delete'],
  saved: ['تم الحفظ', 'Saved'], channels: ['قناة', 'channels'], moviesN: ['فيلم', 'movies'], seriesN: ['مسلسل', 'series'],
  liveHint: ['داخل التشغيل: أعلى وأسفل لتغيير القناة، وزر القائمة لتغيير حجم الصورة', 'While playing: Up/Down to change channel, Menu to change picture size'],
  nowOn: ['الآن', 'Now'], next: ['التالي', 'Next'], noEpg: ['ما في دليل برامج لهذه القناة', 'No guide for this channel'],
  exitQ: ['تبي تطلع من التطبيق؟', 'Exit the app?'], exit: ['خروج', 'Exit'], stay: ['بقاء', 'Stay'],
  rating: ['التقييم', 'Rating'], year: ['السنة', 'Year'], duration: ['المدة', 'Duration'], min: ['دقيقة', 'min'],
  episodesN: ['حلقة', 'episodes'], noEpisodes: ['ما في حلقات', 'No episodes']
};
function lang() { try { return (Store.state.prefs.lang || 'ar'); } catch (e) { return 'ar'; } }
function T(k) { var s = STR[k]; if (!s) return k; return lang() === 'en' ? s[1] : s[0]; }
function applyDir() {
  var en = lang() === 'en';
  document.documentElement.lang = en ? 'en' : 'ar';
  document.documentElement.dir = en ? 'ltr' : 'rtl';
}
// عدد مع الاسم بالعربي الصحيح: قناة واحدة، قناتان، 3 قنوات، 11 قناة
function countLabel(n, kind) {
  if (lang() === 'en') return n + ' ' + T(kind);
  var f = {
    channels: ['قناة واحدة', 'قناتان', 'قنوات', 'قناة'],
    moviesN: ['فيلم واحد', 'فيلمان', 'أفلام', 'فيلم'],
    seriesN: ['مسلسل واحد', 'مسلسلان', 'مسلسلات', 'مسلسل'],
    episodesN: ['حلقة واحدة', 'حلقتان', 'حلقات', 'حلقة'],
    secN: ['ثانية واحدة', 'ثانيتان', 'ثوانٍ', 'ثانية']
  }[kind];
  if (!f) return n + '';
  if (n === 1) return f[0];
  if (n === 2) return f[1];
  var m = n % 100;
  if (n >= 3 && m >= 3 && m <= 10) return n + ' ' + f[2];
  return n + ' ' + f[3];
}
