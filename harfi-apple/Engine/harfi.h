// محرك «حرفي»: اقتراح وتصحيح وكتابة بالسحب، من قاموس مضغوط يُقرأ مباشرة من الملف.
#ifndef HARFI_H
#define HARFI_H
#include <stdint.h>
#define HF_MAXLEN 47
typedef struct hf_dict hf_dict;
typedef struct {
    uint16_t text[HF_MAXLEN + 1];
    int32_t len;
    float score, cost, zipf;
    int32_t completion;   // 1: الكلمة أطول مما كُتب
    int32_t user;         // من كلمات المستخدم
} hf_result;

hf_dict *hf_open(const char *path);
void hf_close(hf_dict *d);
// مراكز المفاتيح بوحدة عرض المفتاح
void hf_keys(hf_dict *d, const uint16_t *ch, const float *x, const float *y, int n);
void hf_user_clear(hf_dict *d);
void hf_user_add(hf_dict *d, const uint16_t *w, int n, int count);
// شيوع الكلمة (0 = غير موجودة)
float hf_zipf(hf_dict *d, const uint16_t *w, int n);
// tx/ty مواضع اللمس لكل حرف أو NULL؛ يعيد عدد النتائج مرتبة
int hf_suggest(hf_dict *d, const uint16_t *typed, int n, const float *tx, const float *ty,
               const uint16_t *prev, int pn, hf_result *out, int max);
// الكلمة التالية بعد prev (فارغة = بداية جملة)
int hf_next(hf_dict *d, const uint16_t *prev, int pn, hf_result *out, int max);
// هل نصحح؟ يعيد فهرس النتيجة المختارة أو -1. strength 1..3
int hf_autocorrect(hf_dict *d, const uint16_t *typed, int n, const hf_result *r, int count, int strength);
int hf_glide(hf_dict *d, const float *x, const float *y, int n, const uint16_t *prev, int pn, hf_result *out, int max);
#endif
