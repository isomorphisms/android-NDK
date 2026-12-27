# Appended to the original independent observer's check and allocated methods.
# Never reject a counter observation. A wrong field value still throws.
.method private static metric(Ljava/io/PrintStream;Ljava/lang/String;)V
    .locals 1
    const/16 v0, 9
    invoke-virtual {p0, v0}, Ljava/io/PrintStream;->print(C)V
    invoke-static {p1}, Landroid/os/Debug;->getRuntimeStat(Ljava/lang/String;)Ljava/lang/String;
    move-result-object v0
    invoke-virtual {p0, v0}, Ljava/io/PrintStream;->print(Ljava/lang/String;)V
    return-void
.end method

.method private static number(Ljava/io/PrintStream;J)V
    .locals 1
    const/16 v0, 9
    invoke-virtual {p0, v0}, Ljava/io/PrintStream;->print(C)V
    invoke-virtual {p0, p1, p2}, Ljava/io/PrintStream;->print(J)V
    return-void
.end method

.method private static snapshot(Ljava/lang/String;)V
    .locals 6
    sget-object v0, Ljava/lang/System;->out:Ljava/io/PrintStream;
    invoke-virtual {v0, p0}, Ljava/io/PrintStream;->print(Ljava/lang/String;)V
    invoke-static {}, Landroid/os/SystemClock;->elapsedRealtime()J
    move-result-wide v1
    invoke-static {v0, v1, v2}, Lacceptance/FieldObserver;->number(Ljava/io/PrintStream;J)V
    const-string v1, "art.gc.gc-count"
    invoke-static {v0, v1}, Lacceptance/FieldObserver;->metric(Ljava/io/PrintStream;Ljava/lang/String;)V
    const-string v1, "art.gc.gc-time"
    invoke-static {v0, v1}, Lacceptance/FieldObserver;->metric(Ljava/io/PrintStream;Ljava/lang/String;)V
    const-string v1, "art.gc.bytes-allocated"
    invoke-static {v0, v1}, Lacceptance/FieldObserver;->metric(Ljava/io/PrintStream;Ljava/lang/String;)V
    const-string v1, "art.gc.bytes-freed"
    invoke-static {v0, v1}, Lacceptance/FieldObserver;->metric(Ljava/io/PrintStream;Ljava/lang/String;)V
    const-string v1, "art.gc.blocking-gc-count"
    invoke-static {v0, v1}, Lacceptance/FieldObserver;->metric(Ljava/io/PrintStream;Ljava/lang/String;)V
    invoke-static {}, Ljava/lang/Runtime;->getRuntime()Ljava/lang/Runtime;
    move-result-object v3
    invoke-virtual {v3}, Ljava/lang/Runtime;->totalMemory()J
    move-result-wide v1
    invoke-virtual {v3}, Ljava/lang/Runtime;->freeMemory()J
    move-result-wide v4
    invoke-static {v0, v1, v2}, Lacceptance/FieldObserver;->number(Ljava/io/PrintStream;J)V
    invoke-static {v0, v4, v5}, Lacceptance/FieldObserver;->number(Ljava/io/PrintStream;J)V
    invoke-virtual {v3}, Ljava/lang/Runtime;->maxMemory()J
    move-result-wide v1
    invoke-static {v0, v1, v2}, Lacceptance/FieldObserver;->number(Ljava/io/PrintStream;J)V
    invoke-static {}, Landroid/os/Debug;->getNativeHeapAllocatedSize()J
    move-result-wide v1
    invoke-static {v0, v1, v2}, Lacceptance/FieldObserver;->number(Ljava/io/PrintStream;J)V
    invoke-virtual {v0}, Ljava/io/PrintStream;->println()V
    return-void
.end method

.method private static block(II)V
    .locals 11
    const/16 v0, 32
    const-string v1, "A𝄞BCA𝄞BCA𝄞BCA𝄞BCA𝄞BCA𝄞BCA𝄞BCA𝄞BC"
    const v2, 1491436433
    if-eqz p1, :ready
    const v2, 1800862065
  :ready
    const/4 v3, 0
  :sample
    invoke-static {}, Lacceptance/FieldObserver;->allocated()J
    move-result-wide v4
    const/16 v6, 8
  :call
    if-ltz p0, :skip
    invoke-static {p0, v0, v1, p1, v2}, Lacceptance/FieldObserver;->check(IILjava/lang/String;II)V
  :skip
    add-int/lit8 v6, v6, -1
    if-nez v6, :call
    invoke-static {}, Lacceptance/FieldObserver;->allocated()J
    move-result-wide v6
    sget-object v8, Ljava/lang/System;->out:Ljava/io/PrintStream;
    const-string v9, "batch"
    invoke-virtual {v8, v9}, Ljava/io/PrintStream;->print(Ljava/lang/String;)V
    int-to-long v9, p0
    invoke-static {v8, v9, v10}, Lacceptance/FieldObserver;->number(Ljava/io/PrintStream;J)V
    int-to-long v9, p1
    invoke-static {v8, v9, v10}, Lacceptance/FieldObserver;->number(Ljava/io/PrintStream;J)V
    int-to-long v9, v3
    invoke-static {v8, v9, v10}, Lacceptance/FieldObserver;->number(Ljava/io/PrintStream;J)V
    invoke-static {v8, v4, v5}, Lacceptance/FieldObserver;->number(Ljava/io/PrintStream;J)V
    invoke-static {v8, v6, v7}, Lacceptance/FieldObserver;->number(Ljava/io/PrintStream;J)V
    const-string v9, "\tstats"
    invoke-static {v9}, Lacceptance/FieldObserver;->snapshot(Ljava/lang/String;)V
    add-int/lit8 v3, v3, 1
    const/4 v8, 4
    if-lt v3, v8, :sample
    return-void
.end method

.method private static collect()V
    .locals 2
    invoke-static {}, Ljava/lang/System;->gc()V
    invoke-static {}, Ljava/lang/System;->runFinalization()V
    invoke-static {}, Ljava/lang/System;->gc()V
    const-wide/16 v0, 100
    invoke-static {v0, v1}, Ljava/lang/Thread;->sleep(J)V
    const-string v0, "requested"
    invoke-static {v0}, Lacceptance/FieldObserver;->snapshot(Ljava/lang/String;)V
    return-void
.end method

# Each digit encodes 2 * variant + selector. 'X' is the observer-only control.
.method public static main([Ljava/lang/String;)V
    .locals 8
  :begin
    const/4 v0, 0
    aget-object v1, p0, v0
    const/4 v2, 1
    aget-object v2, p0, v2
    invoke-static {v2}, Ljava/lang/Integer;->parseInt(Ljava/lang/String;)I
    move-result v2
    const-string v3, "start"
    invoke-static {v3}, Lacceptance/FieldObserver;->snapshot(Ljava/lang/String;)V
  :round
    const/4 v3, 0
  :step
    invoke-virtual {v1, v3}, Ljava/lang/String;->charAt(I)C
    move-result v4
    add-int/lit8 v4, v4, -48
    shr-int/lit8 v5, v4, 1
    and-int/lit8 v6, v4, 1
    const/16 v7, 40
    if-ne v4, v7, :field
    const/4 v5, -1
  :field
    invoke-static {v5, v6}, Lacceptance/FieldObserver;->block(II)V
    add-int/lit8 v3, v3, 1
    invoke-virtual {v1}, Ljava/lang/String;->length()I
    move-result v7
    if-lt v3, v7, :step
    add-int/lit8 v0, v0, 1
    const/4 v7, 4
    if-eq v0, v7, :collect
    if-eqz v2, :round
  :collect
    invoke-static {}, Lacceptance/FieldObserver;->collect()V
    const/4 v7, 4
    if-lt v0, v7, :round
    sget-object v0, Ljava/lang/System;->out:Ljava/io/PrintStream;
    const-string v1, "done"
    invoke-virtual {v0, v1}, Ljava/io/PrintStream;->println(Ljava/lang/String;)V
  :end
    return-void
    .catch Ljava/lang/Throwable; {:begin .. :end} :error
  :error
    move-exception v0
    invoke-virtual {v0}, Ljava/lang/Throwable;->printStackTrace()V
    const/16 v1, 70
    invoke-static {v1}, Ljava/lang/System;->exit(I)V
    return-void
.end method
