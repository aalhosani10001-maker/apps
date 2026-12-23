package com.abdelaziz.tilfaz;

import android.annotation.SuppressLint;
import android.app.Activity;
import android.app.UiModeManager;
import android.content.Context;
import android.content.Intent;
import android.content.SharedPreferences;
import android.content.pm.PackageInfo;
import android.content.res.Configuration;
import android.graphics.Color;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.view.KeyEvent;
import android.view.View;
import android.view.WindowManager;
import android.webkit.JavascriptInterface;
import android.webkit.ValueCallback;
import android.webkit.WebChromeClient;
import android.webkit.WebSettings;
import android.webkit.WebView;
import android.webkit.WebViewClient;

import org.json.JSONObject;

import java.io.PrintWriter;
import java.io.StringWriter;
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;

/** الواجهة كلها صفحة داخل التطبيق، والشبكة والتشغيل من النظام. */
public class MainActivity extends Activity {
    static final int REQ_PLAY = 7;
    private WebView web;
    private final Handler main = new Handler(Looper.getMainLooper());
    private final ExecutorService pool = Executors.newFixedThreadPool(4);
    private final ConcurrentHashMap<String, String> results = new ConcurrentHashMap<>();
    private SharedPreferences prefs;

    @SuppressLint({"SetJavaScriptEnabled", "AddJavascriptInterface"})
    @Override
    protected void onCreate(Bundle b) {
        super.onCreate(b);
        prefs = getSharedPreferences("tilfaz", MODE_PRIVATE);
        installCrashReporter();
        Net.trustAll();
        getWindow().addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);

        web = new WebView(this);
        web.setBackgroundColor(Color.parseColor("#0B0E13"));
        WebSettings s = web.getSettings();
        s.setJavaScriptEnabled(true);
        s.setDomStorageEnabled(true);
        s.setDatabaseEnabled(true);
        s.setAllowFileAccess(true);
        s.setMediaPlaybackRequiresUserGesture(false);
        s.setMixedContentMode(WebSettings.MIXED_CONTENT_ALWAYS_ALLOW);
        s.setTextZoom(100);
        web.setWebViewClient(new WebViewClient());
        web.setWebChromeClient(new WebChromeClient());
        web.addJavascriptInterface(new Bridge(), "NativeBridge");
        web.setFocusable(true);
        web.setFocusableInTouchMode(true);
        setContentView(web);
        web.requestFocus();
        hideBars();
        web.loadUrl("file:///android_asset/www/index.html");
    }

    private void hideBars() {
        getWindow().getDecorView().setSystemUiVisibility(View.SYSTEM_UI_FLAG_LAYOUT_STABLE
                | View.SYSTEM_UI_FLAG_FULLSCREEN | View.SYSTEM_UI_FLAG_HIDE_NAVIGATION
                | View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY);
    }

    @Override
    public void onWindowFocusChanged(boolean f) {
        super.onWindowFocusChanged(f);
        if (f) hideBars();
    }

    private void js(final String code) {
        main.post(new Runnable() { public void run() { web.evaluateJavascript(code, null); } });
    }

    @Override
    public void onBackPressed() {
        web.evaluateJavascript("window.tvBack ? tvBack() : false", new ValueCallback<String>() {
            public void onReceiveValue(String v) {
                if (!"true".equals(v)) finish();
            }
        });
    }

    @Override
    public boolean dispatchKeyEvent(KeyEvent e) {
        // أزرار القائمة والتشغيل في الريموت تتحول لأحداث داخل الصفحة
        int k = e.getKeyCode();
        if (e.getAction() == KeyEvent.ACTION_DOWN && (k == KeyEvent.KEYCODE_MENU || k == KeyEvent.KEYCODE_INFO
                || k == KeyEvent.KEYCODE_PROG_RED || k == KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE)) {
            js("window.tvKey && tvKey('" + (k == KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE ? "play" : "menu") + "')");
            return true;
        }
        return super.dispatchKeyEvent(e);
    }

    @Override
    protected void onActivityResult(int req, int res, Intent data) {
        super.onActivityResult(req, res, data);
        if (req == REQ_PLAY && data != null) {
            String r = data.getStringExtra("result");
            if (r != null) js("window.onPlayerDone && onPlayerDone(" + JSONObject.quote(r) + ")");
        }
    }

    private void installCrashReporter() {
        final Thread.UncaughtExceptionHandler prev = Thread.getDefaultUncaughtExceptionHandler();
        Thread.setDefaultUncaughtExceptionHandler(new Thread.UncaughtExceptionHandler() {
            public void uncaughtException(Thread t, Throwable ex) {
                StringWriter sw = new StringWriter();
                ex.printStackTrace(new PrintWriter(sw));
                String st = sw.toString();
                prefs.edit().putString("crash", st.length() > 3000 ? st.substring(0, 3000) : st).commit();
                if (prev != null) prev.uncaughtException(t, ex);
            }
        });
    }

    boolean isTv() {
        UiModeManager m = (UiModeManager) getSystemService(Context.UI_MODE_SERVICE);
        return (m != null && m.getCurrentModeType() == Configuration.UI_MODE_TYPE_TELEVISION)
                || getPackageManager().hasSystemFeature("android.software.leanback");
    }

    /** ما تستدعيه الصفحة. */
    final class Bridge {
        @JavascriptInterface
        public void get(final String id, final String url, final String agent) {
            pool.execute(new Runnable() {
                public void run() {
                    Net.Result r = Net.get(url, agent);
                    results.put(id, r.body == null ? "" : r.body);
                    try {
                        JSONObject o = new JSONObject();
                        o.put("code", r.code);
                        o.put("error", r.error);
                        o.put("agent", r.agent);
                        js("window.__netDone && __netDone(" + JSONObject.quote(id) + "," + o.toString() + ")");
                    } catch (Exception ignored) {}
                }
            });
        }

        @JavascriptInterface
        public String take(String id) {
            String s = results.remove(id);
            return s == null ? "" : s;
        }

        @JavascriptInterface
        public void play(final String json) {
            main.post(new Runnable() {
                public void run() {
                    Intent i = new Intent(MainActivity.this, PlayerActivity.class);
                    i.putExtra("json", json);
                    startActivityForResult(i, REQ_PLAY);
                }
            });
        }

        @JavascriptInterface
        public String device() { return isTv() ? "tv" : "phone"; }

        @JavascriptInterface
        public String version() {
            try {
                PackageInfo p = getPackageManager().getPackageInfo(getPackageName(), 0);
                return p.versionName;
            } catch (Exception e) { return ""; }
        }

        @JavascriptInterface
        public String lastCrash() {
            String c = prefs.getString("crash", "");
            String p = prefs.getString("playerError", "");
            return (c.length() > 0 ? c : "") + (p.length() > 0 ? "\n[player] " + p : "");
        }

        @JavascriptInterface
        public void clearCrash() { prefs.edit().remove("crash").remove("playerError").apply(); }

        @JavascriptInterface
        public void exit() { main.post(new Runnable() { public void run() { finish(); } }); }
    }
}
