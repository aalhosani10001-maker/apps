# محمّل الفيديو للآيفون — يعمل داخل تطبيق إيه شل
# الاستخدام:  python3 محمل.py "الرابط" [best|1080|720|480|audio]
#             python3 محمل.py تحديث
import sys, os, re, glob, shutil, urllib.request

HOME = os.path.expanduser("~/Documents")
OUT = os.path.join(HOME, "تحميلات")
os.makedirs(OUT, exist_ok=True)
UA = ("Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 "
      "(KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1")

def say(t): print(t, flush=True)

if len(sys.argv) > 1 and sys.argv[1] in ("تحديث", "update"):
    os.system("pip install -U yt-dlp")
    sys.exit(0)

try:
    import yt_dlp
except ImportError:
    say("المحرّك غير مثبّت. جاري تثبيته لأول مرة…")
    os.system("pip install -U yt-dlp")
    import yt_dlp

if len(sys.argv) < 2:
    say("الصق الرابط بعد اسم الملف."); sys.exit(1)

url = sys.argv[1].strip()
m = re.search(r"https?://\S+", url)
url = m.group(0) if m else url
quality = (sys.argv[2] if len(sys.argv) > 2 else "best").strip().lower()
audio = "audio" in quality or "صوت" in quality
digits = re.sub(r"\D", "", quality)
H = "" if audio or not digits else "[height<=%d]" % int(digits or 1080)

# ملفات الاختصار: تُحذف القديمة حتى لا يحفظ الاختصار ملفاً سابقاً
for f in glob.glob(os.path.join(OUT, "آخر_تحميل.*")):
    os.remove(f)
open(os.path.join(OUT, "الحالة.txt"), "w").write("جاري التحميل")

def progress(d):
    if d.get("status") == "downloading":
        p = d.get("_percent_str", "").strip()
        if p: print("\r" + "جاري التحميل " + p + "   ", end="", flush=True)
    elif d.get("status") == "finished":
        say("\nاكتمل التنزيل، جاري تجهيز الملف…")

class Quiet:
    def debug(self, m): pass
    def info(self, m): pass
    def warning(self, m): pass
    def error(self, m): pass

def opts(fmt, merge=True, referer=None):
    o = {
        "format": fmt, "outtmpl": os.path.join(OUT, "%(title).80B [%(id)s].%(ext)s"),
        "noplaylist": True, "quiet": True, "noprogress": True, "logger": Quiet(), "no_warnings": True, "progress_hooks": [progress],
        "http_headers": {"User-Agent": UA}, "concurrent_fragment_downloads": 4,
        "format_sort": ["vcodec:h264", "acodec:aac"],
    }
    if referer: o["http_headers"]["Referer"] = referer
    if audio:
        o["format"] = "ba[ext=m4a]/ba/b"
        o.pop("format_sort")
    elif merge:
        o["merge_output_format"] = "mp4"
    return o

def grab(target, referer=None):
    tries = ["bv*%s[ext=mp4]+ba[ext=m4a]/bv*%s+ba/b%s/b" % (H, H, H), "b%s[ext=mp4]/b%s/b" % (H, H), "b"]
    if audio: tries = ["x"]
    last = None
    for i, f in enumerate(tries):
        try:
            with yt_dlp.YoutubeDL(opts(f, merge=(i == 0), referer=referer)) as y:
                info = y.extract_info(target, download=True)
                if info.get("_type") == "playlist" and info.get("entries"):
                    info = info["entries"][0]
                rd = info.get("requested_downloads") or [{}]
                path = rd[0].get("filepath") or y.prepare_filename(info)
                if path and os.path.exists(path):
                    return path, info.get("title", "فيديو")
        except Exception as e:
            last = e
            if "DRM" in str(e): raise
            if i < len(tries) - 1: say("محاولة بطريقة ثانية…")
    raise last or Exception("لم يتم التحميل")

def deep_scan(page):
    say("المحرّك لم يتعرف على الموقع، جاري الفحص العميق للصفحة…")
    req = urllib.request.Request(page, headers={"User-Agent": UA, "Referer": page})
    html = urllib.request.urlopen(req, timeout=30).read().decode("utf8", "replace")
    html = html.replace("\\u002F", "/").replace("\\/", "/").replace("&amp;", "&")
    found = []
    for mm in re.finditer(r"""(?:https?:)?//[^"'\s<>()\\]+?\.(m3u8|mpd|mp4|m4v|webm|mov)(?:\?[^"'\s<>()\\]*)?""", html, re.I):
        s = mm.group(0); s = "https:" + s if s.startswith("//") else s
        if s not in found: found.append(s)
    for mm in re.finditer(r"""<iframe[^>]+src=["']([^"']+)["']""", html, re.I):
        s = mm.group(1); s = "https:" + s if s.startswith("//") else s
        if s.startswith("http") and re.search(r"player|embed|video|vod|stream", s, re.I) and s not in found: found.append(s)
    order = {"m3u8": 0, "mpd": 1, "mp4": 2}
    found.sort(key=lambda s: next((v for k, v in order.items() if "." + k in s.lower()), 5))
    if not found: raise Exception("لم أجد فيديو داخل الصفحة")
    say(f"وجدت {len(found)} رابط داخل الصفحة، جاري تحميل الأفضل…")
    err = None
    for s in found[:5]:
        try: return grab(s, referer=page)
        except Exception as e: err = e
    raise err

try:
    say("جاري استكشاف الرابط…")
    try:
        path, title = grab(url)
    except Exception as e:
        msg = str(e)
        if "DRM" in msg: raise
        if re.search(r"Unsupported URL|no video|Unable to extract", msg, re.I): path, title = deep_scan(url)
        else: raise
    ext = os.path.splitext(path)[1] or ".mp4"
    final = os.path.join(OUT, "آخر_تحميل" + (".m4a" if audio else ".mp4"))
    shutil.copyfile(path, final)
    size = os.path.getsize(path) / 1048576
    open(os.path.join(OUT, "الحالة.txt"), "w").write("تم: " + title)
    say(f"\nتم ✅  {title}\nالحجم: {size:.1f} م.ب\nمحفوظ في مجلد التحميلات داخل إيه شل")
except Exception as e:
    msg = str(e)
    if "DRM" in msg: msg = "هذا الفيديو محمي بتشفير حقوق النشر ولا يمكن تحميله."
    elif re.search(r"sign in|login|private|cookies", msg, re.I): msg = "هذا الفيديو يحتاج تسجيل دخول."
    elif "404" in msg: msg = "الرابط غير صحيح أو الصفحة غير موجودة."
    elif "403" in msg: msg = "الموقع رفض التحميل. جرّب لاحقاً أو حدّث المحرّك."
    open(os.path.join(OUT, "الحالة.txt"), "w").write("خطأ: " + msg[:200])
    say("\n❌ تعذّر التحميل: " + msg[:300])
    sys.exit(1)
