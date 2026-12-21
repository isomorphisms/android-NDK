#!/usr/bin/env python3
"""Decode actual bytes independently of the offline fixed fixture encoder."""
import hashlib, pathlib, struct, sys, zlib
p=pathlib.Path(sys.argv[1]); expected=pathlib.Path(sys.argv[2]).read_bytes(); b=p.read_bytes()
u16=lambda off:struct.unpack_from('<H',b,off)[0]
u32=lambda off:struct.unpack_from('<I',b,off)[0]
assert b[:8]==b'dex\n035\0' and u32(32)==len(b) and u32(36)==112
assert b[12:32]==hashlib.sha1(b[32:]).digest() and u32(8)==zlib.adler32(b[12:])&0xffffffff
assert u32(96)==1 and u32(88)==2 and u32(80)==0
cd=u32(u32(100)+24)
def leb():
    global cd
    v=shift=0
    while True:
        c=b[cd];cd+=1;v|=(c&127)<<shift
        if c<128:return v
        shift+=7
assert [leb() for _ in range(4)]==[0,0,2,0]
methods=[]
for i in range(2):
    assert leb()==i and leb()==9
    methods.append(leb())
a,r=methods
assert u16(a)==1 and u16(a+2)==0 and u16(r)==2 and u16(r+2)==1
x=a+16; y=r+16
assert u16(x)==0x0013 and u16(x+2)==len(expected)
assert u16(x+4)==0x0023 and u16(x+8)==0x0026 and u16(x+14)==0x0011
array_type=u16(x+6); string_id=u32(u32(68)+4*array_type); string_off=u32(u32(60)+4*string_id)
assert b[string_off:string_off+4]==b'\x02[B\x00'
payload=x+8+2*u32(x+10)
assert payload%4==0 and u16(payload)==0x0300 and u16(payload+2)==1 and u32(payload+4)==len(expected)
assert b[payload+8:payload+8+len(expected)]==expected
assert u16(y)==0x012b and u16(y+6)==0xf012 and u16(y+8)==0x000f
sw=y+2*u32(y+2)
assert sw%4==0 and u16(sw)==0x0100 and u16(sw+2)==len(expected) and u32(sw+4)==0
for i,v in enumerate(expected):
    arm=y+2*u32(sw+8+4*i)
    assert y+10<=arm<sw and u16(arm)==0x0013 and u16(arm+2)==v and u16(arm+4)==0x000f
assert a+16+2*u32(a+12)==payload+8+len(expected)
assert r+16+2*u32(r+12)==sw+8+4*len(expected)
print(f'dex_bytes\t{len(b)}\narray_code_bytes\t{2*u32(a+12)}\narray_payload_bytes\t{len(expected)}\nrow_code_bytes\t{2*u32(r+12)}\narray_new_array_instructions\t1\narray_fill_array_data_instructions\t1\nrow_new_array_instructions\t0\nrow_fill_array_data_instructions\t0\nall_70_values\tPASS')
