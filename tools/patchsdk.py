import struct,sys
f=sys.argv[1]; sdk=sys.argv[2]
maj,mi=map(int,sdk.split('.')); val=(maj<<16)|(mi<<8)
b=bytearray(open(f,'rb').read())
def patch(off):
    magic=struct.unpack_from('<I',b,off)[0]; assert magic==0xfeedfacf, hex(magic)
    ncmds=struct.unpack_from('<I',b,off+16)[0]; p=off+32
    for _ in range(ncmds):
        cmd,sz=struct.unpack_from('<II',b,p)
        if cmd==0x32:
            plat,minos,old=struct.unpack_from('<III',b,p+8)
            struct.pack_into('<I',b,p+16,val); print('patched platform',plat,'min',hex(minos),'sdk',hex(old),'->',hex(val))
        p+=sz
m=struct.unpack_from('>I',b,0)[0]
if m==0xcafebabe:
    n=struct.unpack_from('>I',b,4)[0]
    for i in range(n): patch(struct.unpack_from('>I',b,8+20*i+8)[0])
else: patch(0)
open(f,'wb').write(b)
