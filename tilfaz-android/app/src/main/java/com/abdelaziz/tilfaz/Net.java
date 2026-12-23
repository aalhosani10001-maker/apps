package com.abdelaziz.tilfaz;

import java.io.ByteArrayOutputStream;
import java.io.InputStream;
import java.net.HttpURLConnection;
import java.net.URL;
import java.security.SecureRandom;
import java.security.cert.X509Certificate;
import java.util.ArrayList;
import java.util.List;
import java.util.zip.GZIPInputStream;

import javax.net.ssl.HostnameVerifier;
import javax.net.ssl.HttpsURLConnection;
import javax.net.ssl.SSLContext;
import javax.net.ssl.SSLSession;
import javax.net.ssl.TrustManager;
import javax.net.ssl.X509TrustManager;

/** طلبات الشبكة: تقبل شهادات السيرفرات غير الموثوقة وتجرب أكثر من هوية تطبيق. */
public final class Net {
    public static final String[] AGENTS = {
            "VLC/3.0.20 LibVLC/3.0.20",
            "IPTVSmartersPro",
            "okhttp/4.12.0",
            "Mozilla/5.0 (Linux; Android 12) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0 Safari/537.36"
    };

    public static final class Result {
        public int code;
        public String body = "";
        public String error = "";
        public String agent = "";
    }

    private Net() {}

    public static void trustAll() {
        try {
            TrustManager[] tm = {new X509TrustManager() {
                public void checkClientTrusted(X509Certificate[] c, String a) {}
                public void checkServerTrusted(X509Certificate[] c, String a) {}
                public X509Certificate[] getAcceptedIssuers() { return new X509Certificate[0]; }
            }};
            SSLContext ctx = SSLContext.getInstance("TLS");
            ctx.init(null, tm, new SecureRandom());
            HttpsURLConnection.setDefaultSSLSocketFactory(ctx.getSocketFactory());
            HttpsURLConnection.setDefaultHostnameVerifier(new HostnameVerifier() {
                public boolean verify(String h, SSLSession s) { return true; }
            });
        } catch (Exception ignored) {}
    }

    /** يجرب الهوية المفضلة أولاً ثم البقية، ثم يجرب بدل الآمن العادي. */
    public static Result get(String url, String preferredAgent) {
        List<String> agents = new ArrayList<>();
        if (preferredAgent != null && preferredAgent.length() > 0) agents.add(preferredAgent);
        for (String a : AGENTS) if (!agents.contains(a)) agents.add(a);

        List<String> urls = new ArrayList<>();
        urls.add(url);
        if (url.startsWith("https://")) urls.add("http://" + url.substring(8));

        Result last = null;
        for (String u : urls) {
            for (String a : agents) {
                Result r = once(u, a);
                if (r.code > 0 && r.code < 400 && r.body.length() > 0) return r;
                last = r;
                // خطأ في الاسم أو كلمة السر: لا داعي لتجربة باقي الهويات
                if (r.code == 401 || r.code == 404) break;
            }
        }
        return last != null ? last : new Result();
    }

    private static Result once(String url, String agent) {
        Result r = new Result();
        r.agent = agent;
        HttpURLConnection c = null;
        try {
            String cur = url;
            for (int hop = 0; hop < 6; hop++) {
                c = (HttpURLConnection) new URL(cur).openConnection();
                c.setInstanceFollowRedirects(false);
                c.setConnectTimeout(20000);
                c.setReadTimeout(60000);
                c.setRequestProperty("User-Agent", agent);
                c.setRequestProperty("Accept", "*/*");
                c.setRequestProperty("Accept-Encoding", "gzip");
                int code = c.getResponseCode();
                if (code >= 300 && code < 400 && c.getHeaderField("Location") != null) {
                    cur = new URL(new URL(cur), c.getHeaderField("Location")).toString();
                    c.disconnect();
                    continue;
                }
                r.code = code;
                InputStream in = code >= 400 ? c.getErrorStream() : c.getInputStream();
                if (in == null) return r;
                if ("gzip".equalsIgnoreCase(c.getContentEncoding())) in = new GZIPInputStream(in);
                ByteArrayOutputStream out = new ByteArrayOutputStream();
                byte[] buf = new byte[32768];
                int n;
                while ((n = in.read(buf)) > 0) out.write(buf, 0, n);
                in.close();
                byte[] b = out.toByteArray();
                // ملفات مضغوطة بدون إعلان (دليل البرامج)
                if (b.length > 2 && (b[0] & 0xff) == 0x1f && (b[1] & 0xff) == 0x8b) {
                    GZIPInputStream gz = new GZIPInputStream(new java.io.ByteArrayInputStream(b));
                    out = new ByteArrayOutputStream();
                    while ((n = gz.read(buf)) > 0) out.write(buf, 0, n);
                    b = out.toByteArray();
                }
                r.body = new String(b, "UTF-8");
                return r;
            }
            r.error = "redirects";
        } catch (Exception e) {
            r.error = e.getClass().getSimpleName() + ": " + e.getMessage();
        } finally {
            if (c != null) c.disconnect();
        }
        return r;
    }
}
