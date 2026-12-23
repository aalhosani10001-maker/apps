package com.abdelaziz.tilfaz;

import android.app.Activity;
import android.content.Intent;
import android.graphics.Color;
import android.graphics.Typeface;
import android.graphics.drawable.GradientDrawable;
import android.net.Uri;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.util.TypedValue;
import android.view.Gravity;
import android.view.KeyEvent;
import android.view.View;
import android.view.WindowManager;
import android.widget.FrameLayout;
import android.widget.TextView;

import androidx.annotation.NonNull;
import androidx.media3.common.C;
import androidx.media3.common.MediaItem;
import androidx.media3.common.MediaMetadata;
import androidx.media3.common.MimeTypes;
import androidx.media3.common.PlaybackException;
import androidx.media3.common.Player;
import androidx.media3.datasource.DefaultHttpDataSource;
import androidx.media3.exoplayer.DefaultLoadControl;
import androidx.media3.exoplayer.DefaultRenderersFactory;
import androidx.media3.exoplayer.ExoPlayer;
import androidx.media3.exoplayer.source.DefaultMediaSourceFactory;
import androidx.media3.exoplayer.trackselection.DefaultTrackSelector;
import androidx.media3.extractor.DefaultExtractorsFactory;
import androidx.media3.extractor.ts.DefaultTsPayloadReaderFactory;
import androidx.media3.ui.AspectRatioFrameLayout;
import androidx.media3.ui.PlayerView;

import org.json.JSONArray;
import org.json.JSONObject;

import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

/** المشغل: قنوات مباشرة (أعلى/أسفل يغيّر القناة) وأفلام وحلقات (استئناف وحلقة تالية). */
public class PlayerActivity extends Activity {
    private ExoPlayer player;
    private PlayerView view;
    private TextView banner, message;
    private final Handler h = new Handler(Looper.getMainLooper());
    private JSONArray items;
    private boolean live, ar = true;
    private String kind = "live";
    private int retries = 0, resize = 0;
    private final Runnable hideBanner = new Runnable() { public void run() { banner.setVisibility(View.GONE); } };

    @Override
    protected void onCreate(Bundle b) {
        super.onCreate(b);
        getWindow().addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
        getWindow().getDecorView().setSystemUiVisibility(View.SYSTEM_UI_FLAG_LAYOUT_STABLE
                | View.SYSTEM_UI_FLAG_FULLSCREEN | View.SYSTEM_UI_FLAG_HIDE_NAVIGATION
                | View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY);

        JSONObject o;
        try { o = new JSONObject(getIntent().getStringExtra("json")); } catch (Exception e) { finish(); return; }
        items = o.optJSONArray("items");
        if (items == null || items.length() == 0) { finish(); return; }
        kind = o.optString("kind", "live");
        live = "live".equals(kind);
        ar = !"en".equals(o.optString("lang", "ar"));
        String agent = o.optString("agent", Net.AGENTS[0]);
        int bufferSec = Math.max(2, o.optInt("buffer", 4));

        FrameLayout root = new FrameLayout(this);
        root.setBackgroundColor(Color.BLACK);
        view = new PlayerView(this);
        view.setKeepScreenOn(true);
        view.setShowBuffering(PlayerView.SHOW_BUFFERING_ALWAYS);
        view.setControllerShowTimeoutMs(live ? 2500 : 4000);
        view.setShowNextButton(items.length() > 1);
        view.setShowPreviousButton(items.length() > 1);
        if (live) { view.setShowFastForwardButton(false); view.setShowRewindButton(false); }
        root.addView(view, new FrameLayout.LayoutParams(-1, -1));

        banner = new TextView(this);
        banner.setTextColor(Color.WHITE);
        banner.setTextSize(TypedValue.COMPLEX_UNIT_SP, 22);
        banner.setTypeface(Typeface.DEFAULT_BOLD);
        banner.setPadding(dp(28), dp(16), dp(28), dp(16));
        GradientDrawable g = new GradientDrawable();
        g.setColor(0xCC0B0E13);
        g.setCornerRadius(dp(14));
        banner.setBackground(g);
        FrameLayout.LayoutParams bl = new FrameLayout.LayoutParams(-2, -2, Gravity.TOP | Gravity.CENTER_HORIZONTAL);
        bl.topMargin = dp(28);
        root.addView(banner, bl);
        banner.setVisibility(View.GONE);

        message = new TextView(this);
        message.setTextColor(Color.WHITE);
        message.setTextSize(TypedValue.COMPLEX_UNIT_SP, 18);
        message.setGravity(Gravity.CENTER);
        message.setPadding(dp(24), dp(16), dp(24), dp(16));
        message.setBackground(g.getConstantState().newDrawable());
        root.addView(message, new FrameLayout.LayoutParams(-2, -2, Gravity.CENTER));
        message.setVisibility(View.GONE);
        setContentView(root);

        DefaultHttpDataSource.Factory http = new DefaultHttpDataSource.Factory()
                .setUserAgent(agent)
                .setAllowCrossProtocolRedirects(true)
                .setConnectTimeoutMs(20000)
                .setReadTimeoutMs(30000);
        Map<String, String> hdr = new HashMap<>();
        hdr.put("Accept", "*/*");
        http.setDefaultRequestProperties(hdr);

        DefaultExtractorsFactory ex = new DefaultExtractorsFactory()
                .setTsExtractorFlags(DefaultTsPayloadReaderFactory.FLAG_ALLOW_NON_IDR_KEYFRAMES
                        | DefaultTsPayloadReaderFactory.FLAG_DETECT_ACCESS_UNITS)
                .setConstantBitrateSeekingEnabled(true);

        DefaultLoadControl lc = new DefaultLoadControl.Builder()
                .setBufferDurationsMs(Math.max(bufferSec * 1000, 15000), 50000, bufferSec * 500, bufferSec * 1000)
                .build();

        DefaultTrackSelector ts = new DefaultTrackSelector(this);
        ts.setParameters(ts.buildUponParameters()
                .setPreferredAudioLanguage(ar ? "ar" : "en")
                .setPreferredTextLanguage(ar ? "ar" : "en")
                .setForceHighestSupportedBitrate(true));

        DefaultRenderersFactory rf = new DefaultRenderersFactory(this)
                .setExtensionRendererMode(DefaultRenderersFactory.EXTENSION_RENDERER_MODE_PREFER)
                .setEnableDecoderFallback(true);

        player = new ExoPlayer.Builder(this, rf)
                .setMediaSourceFactory(new DefaultMediaSourceFactory(http, ex))
                .setLoadControl(lc)
                .setTrackSelector(ts)
                .build();
        view.setPlayer(player);

        List<MediaItem> list = new ArrayList<>();
        for (int i = 0; i < items.length(); i++) {
            JSONObject it = items.optJSONObject(i);
            String url = it.optString("url");
            MediaItem.Builder mb = new MediaItem.Builder()
                    .setUri(Uri.parse(url))
                    .setMediaId(String.valueOf(i))
                    .setMediaMetadata(new MediaMetadata.Builder().setTitle(it.optString("title")).build());
            String low = url.toLowerCase();
            if (low.contains(".m3u8") || low.contains("/hls/") || low.endsWith(".m3u")) mb.setMimeType(MimeTypes.APPLICATION_M3U8);
            if (live) mb.setLiveConfiguration(new MediaItem.LiveConfiguration.Builder().setTargetOffsetMs(bufferSec * 1000L).build());
            list.add(mb.build());
        }
        int index = Math.max(0, Math.min(o.optInt("index", 0), list.size() - 1));
        long start = o.optLong("start", 0);
        player.setMediaItems(list, index, live || start <= 0 ? C.TIME_UNSET : start);
        player.setPlayWhenReady(true);
        player.addListener(new Player.Listener() {
            @Override
            public void onPlayerError(@NonNull PlaybackException e) { failed(e); }

            @Override
            public void onMediaItemTransition(MediaItem m, int reason) {
                retries = 0;
                message.setVisibility(View.GONE);
                showBanner();
            }

            @Override
            public void onPlaybackStateChanged(int s) {
                if (s == Player.STATE_READY) { retries = 0; message.setVisibility(View.GONE); }
                if (s == Player.STATE_ENDED && !live) {
                    // نهاية الفيلم أو آخر حلقة
                    if (!player.hasNextMediaItem()) finishWithResult(true);
                }
            }
        });
        player.prepare();
        showBanner();
    }

    private int dp(int v) { return (int) (v * getResources().getDisplayMetrics().density + 0.5f); }

    private String t(String a, String e) { return ar ? a : e; }

    private void showBanner() {
        int i = player.getCurrentMediaItemIndex();
        JSONObject it = items.optJSONObject(i);
        if (it == null) return;
        String num = live ? (it.optString("num", String.valueOf(i + 1)) + "  ") : "";
        String now = it.optString("now", "");
        banner.setText(num + it.optString("title") + (now.length() > 0 ? "\n" + now : ""));
        banner.setVisibility(View.VISIBLE);
        h.removeCallbacks(hideBanner);
        h.postDelayed(hideBanner, 3500);
    }

    private void failed(PlaybackException e) {
        String why = e.getErrorCodeName();
        getSharedPreferences("tilfaz", MODE_PRIVATE).edit().putString("playerError",
                why + " " + (e.getCause() != null ? e.getCause().toString() : "")).apply();
        if (retries < (live ? 30 : 3)) {
            retries++;
            message.setText(t("جاري إعادة الاتصال…", "Reconnecting…"));
            message.setVisibility(View.VISIBLE);
            h.postDelayed(new Runnable() {
                public void run() {
                    if (player == null) return;
                    if (live) player.seekToDefaultPosition();
                    player.prepare();
                    player.play();
                }
            }, retries < 3 ? 1500 : 4000);
            return;
        }
        String extra = "";
        if (e.errorCode == PlaybackException.ERROR_CODE_PARSING_CONTAINER_UNSUPPORTED
                || e.errorCode == PlaybackException.ERROR_CODE_DECODING_FORMAT_UNSUPPORTED)
            extra = t("\nصيغة الملف غير مدعومة على هذا الجهاز", "\nThis format isn't supported on this device");
        else if (live)
            extra = t("\nجرّب تغيير صيغة البث من الإعدادات", "\nTry switching the live format in Settings");
        message.setText(t("تعذّر التشغيل", "Can't play this") + extra + "\n(" + why + ")");
        message.setVisibility(View.VISIBLE);
    }

    private void zap(int d) {
        if (d > 0 && player.hasNextMediaItem()) player.seekToNextMediaItem();
        else if (d < 0 && player.hasPreviousMediaItem()) player.seekToPreviousMediaItem();
        else if (d > 0) player.seekTo(0, C.TIME_UNSET);
        else player.seekTo(items.length() - 1, C.TIME_UNSET);
        player.prepare();
        player.play();
    }

    @Override
    public boolean dispatchKeyEvent(KeyEvent e) {
        if (e.getAction() == KeyEvent.ACTION_DOWN) {
            int k = e.getKeyCode();
            if (k == KeyEvent.KEYCODE_CHANNEL_UP) { zap(-1); return true; }
            if (k == KeyEvent.KEYCODE_CHANNEL_DOWN) { zap(1); return true; }
            if (live && !view.isControllerFullyVisible()) {
                if (k == KeyEvent.KEYCODE_DPAD_UP) { zap(-1); return true; }
                if (k == KeyEvent.KEYCODE_DPAD_DOWN) { zap(1); return true; }
                if (k == KeyEvent.KEYCODE_DPAD_CENTER || k == KeyEvent.KEYCODE_ENTER) { showBanner(); view.showController(); return true; }
            }
            if (k == KeyEvent.KEYCODE_MENU || k == KeyEvent.KEYCODE_INFO) {
                // تبديل ملء الشاشة
                resize = (resize + 1) % 3;
                view.setResizeMode(resize == 0 ? AspectRatioFrameLayout.RESIZE_MODE_FIT
                        : resize == 1 ? AspectRatioFrameLayout.RESIZE_MODE_ZOOM : AspectRatioFrameLayout.RESIZE_MODE_FILL);
                message.setText(resize == 0 ? t("الحجم الأصلي", "Fit") : resize == 1 ? t("تكبير", "Zoom") : t("ملء الشاشة", "Fill"));
                message.setVisibility(View.VISIBLE);
                h.postDelayed(new Runnable() { public void run() { message.setVisibility(View.GONE); } }, 1500);
                return true;
            }
        }
        return super.dispatchKeyEvent(e);
    }

    @Override
    public void onBackPressed() {
        if (view.isControllerFullyVisible() && !live) { view.hideController(); return; }
        finishWithResult(false);
    }

    private void finishWithResult(boolean ended) {
        try {
            JSONObject r = new JSONObject();
            int i = player.getCurrentMediaItemIndex();
            JSONObject it = items.optJSONObject(i);
            r.put("kind", kind);
            r.put("index", i);
            r.put("id", it != null ? it.optString("id") : "");
            r.put("position", ended ? 0 : Math.max(0, player.getCurrentPosition()));
            r.put("duration", Math.max(0, player.getDuration()));
            r.put("ended", ended);
            setResult(RESULT_OK, new Intent().putExtra("result", r.toString()));
        } catch (Exception ignored) {}
        finish();
    }

    @Override
    protected void onStop() {
        super.onStop();
        if (player != null) player.pause();
    }

    @Override
    protected void onStart() {
        super.onStart();
        if (player != null) player.play();
    }

    @Override
    protected void onDestroy() {
        h.removeCallbacksAndMessages(null);
        if (player != null) { player.release(); player = null; }
        super.onDestroy();
    }
}
