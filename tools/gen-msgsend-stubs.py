#!/usr/bin/env python3
# يولّد بدائل objc_msgSend$selector التي تحتاجها المكتبات الجاهزة المبنية بأدوات أبل الحديثة،
# لأن رابط البناء على لينكس لا ينشئها بنفسه.
# الاستخدام: gen-msgsend-stubs.py <مجلد المكتبات> <ملف الإخراج>
import os, re, sys
libdir, out = sys.argv[1], sys.argv[2]
sels = set()
pat = re.compile(rb'_objc_msgSend\$([A-Za-z0-9_:]+)')
for f in sorted(os.listdir(libdir)):
    if f.endswith('.a'):
        sels.update(m.decode() for m in pat.findall(open(os.path.join(libdir, f), 'rb').read()))
sels = sorted(sels)
L = ['// Generated: objc_msgSend selector stubs for prebuilt libraries', '.section __TEXT,__text,regular,pure_instructions']
for i, s in enumerate(sels):
    L += [f'.globl "_objc_msgSend${s}"', '.p2align 2', f'"_objc_msgSend${s}":', f'  adrp x1, Lsel{i}@PAGE', f'  ldr x1, [x1, Lsel{i}@PAGEOFF]', '  b _objc_msgSend']
L += ['.section __DATA,__objc_selrefs,literal_pointers,no_dead_strip', '.p2align 3']
for i in range(len(sels)):
    L += [f'Lsel{i}:', f'  .quad Lname{i}']
L += ['.section __TEXT,__objc_methname,cstring_literals']
for i, s in enumerate(sels):
    L += [f'Lname{i}:', f'  .asciz "{s}"']
open(out, 'w').write('\n'.join(L) + '\n')
print(f'stubs: {len(sels)}')
