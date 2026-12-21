#!/usr/bin/env python3
"""Generate identical native and smali test-oracle inputs, not product code."""
from pathlib import Path
import sys
base=Path(__file__).parent
out=Path(sys.argv[1]); out.mkdir(parents=True, exist_ok=True)
lines=[l.split() for l in (base/'glyphs.txt').read_text().splitlines()]
assert [x[0] for x in lines]==list('0123456789') and all(len(x)==8 and all(len(r)==5 and set(r)<=set('01') for r in x[1:]) for x in lines)
rows=bytes(int(r,2) for x in lines for r in x[1:]); n=len(rows)
(out/'font.bin').write_bytes(rows)
(out/'font_expected.txt').write_text(''.join(f'{v}\n' for v in rows))
(out/'font_generated.h').write_text(f'#define FONT_ROWS {n}\n#define FONT_INITIALIZER {{'+','.join(map(str,rows))+'}\n')
s=out/'smali'; s.mkdir(exist_ok=True)
(s/'FontOracle.smali').write_text(f'''.class public final LReadiness/FontOracle;
.super Ljava/lang/Object;

.method public static array()[B
    .registers 1
    const/16 v0, {n}
    new-array v0, v0, [B
    fill-array-data v0, :data
    return-object v0
    :data
    .array-data 1
'''+''.join(f'        0x{v:02x}t\n' for v in rows)+'''    .end array-data
.end method

.method public static row(I)I
    .registers 2
    packed-switch p0, :table
    const/4 v0, -1
    return v0
'''+''.join(f'    :row{i}\n    const/16 v0, {v}\n    return v0\n' for i,v in enumerate(rows))+'''    :table
    .packed-switch 0
'''+''.join(f'        :row{i}\n' for i in range(n))+'''    .end packed-switch
.end method
''')
r=out/'runner'; r.mkdir(exist_ok=True)
(r/'FontRunner.smali').write_text(f'''.class public final LReadiness/FontRunner;
.super Ljava/lang/Object;
.method public static main([Ljava/lang/String;)V
    .registers 9
    invoke-static {{}}, LReadiness/FontOracle;->array()[B
    move-result-object v0
    invoke-static {{}}, LReadiness/FontOracle;->array()[B
    move-result-object v1
    if-eq v0, v1, :fail
    array-length v2, v0
    const/16 v3, {n}
    if-ne v2, v3, :fail
    array-length v2, v1
    if-ne v2, v3, :fail
    const/4 v2, 0
    :loop
    aget-byte v4, v0, v2
    aget-byte v5, v1, v2
    invoke-static {{v2}}, LReadiness/FontOracle;->row(I)I
    move-result v6
    if-ne v4, v5, :fail
    if-ne v4, v6, :fail
    sget-object v7, Ljava/lang/System;->out:Ljava/io/PrintStream;
    invoke-virtual {{v7, v6}}, Ljava/io/PrintStream;->println(I)V
    add-int/lit8 v2, v2, 1
    if-lt v2, v3, :loop
    const/4 v2, 0
    aget-byte v4, v1, v2
    xor-int/lit8 v5, v4, 31
    aput-byte v5, v0, v2
    aget-byte v5, v1, v2
    if-ne v4, v5, :fail
    invoke-static {{v2}}, LReadiness/FontOracle;->row(I)I
    move-result v6
    if-ne v4, v6, :fail
    const/4 v2, -1
    invoke-static {{v2}}, LReadiness/FontOracle;->row(I)I
    move-result v6
    if-ne v2, v6, :fail
    invoke-static {{v3}}, LReadiness/FontOracle;->row(I)I
    move-result v6
    if-ne v2, v6, :fail
    const/4 v0, 0
    invoke-static {{v0}}, Ljava/lang/System;->exit(I)V
    return-void
    :fail
    const/4 v0, 1
    invoke-static {{v0}}, Ljava/lang/System;->exit(I)V
    return-void
.end method
''')
# Future direct-DEX candidate: ordinary checked source, no Java/Kotlin. Its
# generated case lowering, boxing and allocations must be independently inspected.
(out/'FontRows.idric').write_text('module FontRows\n\nexport\n%export "dex:row"\nrow : Int32 → Int32\n'+''.join(f'row {i} = {v}\n' for i,v in enumerate(rows))+'row _ = −1\n\nmain : IO ()\nmain = pure ()\n')

# Independent runner against the direct compiler's scalar export.
c=out/'candidate-runner'; c.mkdir(exist_ok=True)
(c/'CandidateRunner.smali').write_text(f""".class public final LReadiness/CandidateRunner;
.super Ljava/lang/Object;
.method public static main([Ljava/lang/String;)V
    .registers 5
    const/4 v0, 0
    const/16 v1, {n}
    :loop
    invoke-static {{v0}}, LIdric/Generated;->row(I)I
    move-result v2
    sget-object v3, Ljava/lang/System;->out:Ljava/io/PrintStream;
    invoke-virtual {{v3, v2}}, Ljava/io/PrintStream;->println(I)V
    add-int/lit8 v0, v0, 1
    if-lt v0, v1, :loop
    const/4 v0, -1
    invoke-static {{v0}}, LIdric/Generated;->row(I)I
    move-result v2
    if-ne v0, v2, :fail
    invoke-static {{v1}}, LIdric/Generated;->row(I)I
    move-result v2
    if-ne v0, v2, :fail
    const/4 v0, 0
    invoke-static {{v0}}, Ljava/lang/System;->exit(I)V
    return-void
    :fail
    const/4 v0, 1
    invoke-static {{v0}}, Ljava/lang/System;->exit(I)V
    return-void
.end method
""")
