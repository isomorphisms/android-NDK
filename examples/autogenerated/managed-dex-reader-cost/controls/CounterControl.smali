.class public final Ltest/CounterControl;
.super Ljava/lang/Object;

.method private static allocated()J
    .registers 2
    const-string v0, "art.gc.bytes-allocated"
    invoke-static {v0}, Ldalvik/system/VMDebug;->getRuntimeStat(Ljava/lang/String;)Ljava/lang/String;
    move-result-object v0
    invoke-static {v0}, Ljava/lang/Long;->parseLong(Ljava/lang/String;)J
    move-result-wide v0
    return-wide v0
.end method

.method public static main([Ljava/lang/String;)V
    .registers 15
    sget-object v0, Ljava/lang/System;->out:Ljava/io/PrintStream;
    const/16 v1, 0x10
    const v2, 0x100000
    const-string v3, "idle\t"
    const-string v4, "1MiB\t"
    :loop
    invoke-static {}, Ltest/CounterControl;->allocated()J
    move-result-wide v5
    invoke-static {}, Ljava/lang/System;->nanoTime()J
    move-result-wide v7
    invoke-static {}, Ljava/lang/System;->nanoTime()J
    move-result-wide v9
    sub-long/2addr v9, v7
    invoke-static {}, Ltest/CounterControl;->allocated()J
    move-result-wide v7
    sub-long/2addr v7, v5
    invoke-virtual {v0, v3}, Ljava/io/PrintStream;->print(Ljava/lang/String;)V
    invoke-virtual {v0, v7, v8}, Ljava/io/PrintStream;->println(J)V
    add-int/lit8 v1,v1,-1
    if-gtz v1,:loop

    invoke-static {}, Ltest/CounterControl;->allocated()J
    move-result-wide v5
    new-array v11,v2,[B
    invoke-static {}, Ltest/CounterControl;->allocated()J
    move-result-wide v7
    sub-long/2addr v7, v5
    invoke-virtual {v0, v4}, Ljava/io/PrintStream;->print(Ljava/lang/String;)V
    invoke-virtual {v0, v7, v8}, Ljava/io/PrintStream;->println(J)V
    array-length v12,v11
    if-ne v2,v12,:fail
    int-to-long v9,v2
    cmp-long v13,v7,v9
    if-ltz v13,:fail
    return-void
    :fail
    new-instance v0, Ljava/lang/AssertionError;
    invoke-direct {v0}, Ljava/lang/AssertionError;-><init>()V
    throw v0
.end method
