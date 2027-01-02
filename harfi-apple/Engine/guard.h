#pragma once
/// يسجل سبب الانهيار في ملف ليظهر عند الفتح التالي
void hf_guard(const char *path, const char *version);
void hf_mark(const char *step);
