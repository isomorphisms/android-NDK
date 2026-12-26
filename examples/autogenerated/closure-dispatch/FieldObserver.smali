.class public final Lacceptance/FieldObserver;
.super Ljava/lang/Object;

.field private static smoke:Z

# Independent observer only. The five exports reside in the unchanged candidate.
.method private static check(IILjava/lang/String;II)V
    .locals 2
    # variant, count, text, mode, expected
    if-eqz p0, :known
    const/4 v0, 1
    if-eq p0, v0, :dynamic
    const/4 v0, 2
    if-eq p0, v0, :repeated
    const/4 v0, 3
    if-eq p0, v0, :specialized
    invoke-static {p1, p2, p3}, LIdric/Generated;->field_direct(ILjava/lang/String;I)I
    move-result v0
    goto :compare
  :known
    invoke-static {p1, p2, p3}, LIdric/Generated;->field_known(ILjava/lang/String;I)I
    move-result v0
    goto :compare
  :dynamic
    invoke-static {p1, p2, p3}, LIdric/Generated;->field_dynamic(ILjava/lang/String;I)I
    move-result v0
    goto :compare
  :repeated
    invoke-static {p1, p2, p3}, LIdric/Generated;->field_repeated(ILjava/lang/String;I)I
    move-result v0
    goto :compare
  :specialized
    invoke-static {p1, p2, p3}, LIdric/Generated;->field_specialized(ILjava/lang/String;I)I
    move-result v0
  :compare
    if-eq v0, p4, :passed
    sget-object v1, Ljava/lang/System;->err:Ljava/io/PrintStream;
    invoke-virtual {v1, p0}, Ljava/io/PrintStream;->println(I)V
    invoke-virtual {v1, p2}, Ljava/io/PrintStream;->println(Ljava/lang/String;)V
    invoke-virtual {v1, p3}, Ljava/io/PrintStream;->println(I)V
    invoke-virtual {v1, p4}, Ljava/io/PrintStream;->println(I)V
    invoke-virtual {v1, v0}, Ljava/io/PrintStream;->println(I)V
    new-instance v0, Ljava/lang/AssertionError;
    const-string v1, "Field mismatch (variant, text, mode, expected, actual)"
    invoke-direct {v0, v1}, Ljava/lang/AssertionError;-><init>(Ljava/lang/Object;)V
    throw v0
  :passed
    return-void
.end method

.method private static allocated()J
    .locals 2
    const-string v0, "art.gc.bytes-allocated"
    invoke-static {v0}, Landroid/os/Debug;->getRuntimeStat(Ljava/lang/String;)Ljava/lang/String;
    move-result-object v0
    invoke-static {v0}, Ljava/lang/Long;->parseLong(Ljava/lang/String;)J
    move-result-wide v0
    return-wide v0
.end method

# Fixed 32 scalars. Check every reply, including warmups. Print only outside
# the interval. Keep raw process counters so decreases are detectable.
.method private static samples(ILjava/lang/String;II)V
    .locals 9
    const/16 v0, 32
    const-string v1, "A𝄞BCA𝄞BCA𝄞BCA𝄞BCA𝄞BCA𝄞BCA𝄞BCA𝄞BC"
    sget-boolean v2, Lacceptance/FieldObserver;->smoke:Z
    if-eqz v2, :measure
    invoke-static {p0, v0, v1, p2, p3}, Lacceptance/FieldObserver;->check(IILjava/lang/String;II)V
    return-void
  :measure
    const/4 v2, 0
  :sample
    invoke-static {}, Lacceptance/FieldObserver;->allocated()J
    move-result-wide v3
    const/16 v5, 2
  :call
    invoke-static {p0, v0, v1, p2, p3}, Lacceptance/FieldObserver;->check(IILjava/lang/String;II)V
    add-int/lit8 v5, v5, -1
    if-nez v5, :call
    invoke-static {}, Lacceptance/FieldObserver;->allocated()J
    move-result-wide v5
    if-eqz v2, :next
    cmp-long v7, v5, v3
    if-gtz v7, :record
    new-instance v7, Ljava/lang/AssertionError;
    const-string v8, "Non-increasing ART allocation counter"
    invoke-direct {v7, v8}, Ljava/lang/AssertionError;-><init>(Ljava/lang/Object;)V
    throw v7
  :record
    sget-object v7, Ljava/lang/System;->out:Ljava/io/PrintStream;
    const-string v8, "sample\t"
    invoke-virtual {v7, v8}, Ljava/io/PrintStream;->print(Ljava/lang/String;)V
    invoke-virtual {v7, p1}, Ljava/io/PrintStream;->print(Ljava/lang/String;)V
    const-string v8, "\t"
    invoke-virtual {v7, v8}, Ljava/io/PrintStream;->print(Ljava/lang/String;)V
    invoke-virtual {v7, p2}, Ljava/io/PrintStream;->print(I)V
    invoke-virtual {v7, v8}, Ljava/io/PrintStream;->print(Ljava/lang/String;)V
    invoke-virtual {v7, v2}, Ljava/io/PrintStream;->print(I)V
    invoke-virtual {v7, v8}, Ljava/io/PrintStream;->print(Ljava/lang/String;)V
    invoke-virtual {v7, v3, v4}, Ljava/io/PrintStream;->print(J)V
    invoke-virtual {v7, v8}, Ljava/io/PrintStream;->print(Ljava/lang/String;)V
    invoke-virtual {v7, v5, v6}, Ljava/io/PrintStream;->print(J)V
    invoke-virtual {v7, v8}, Ljava/io/PrintStream;->print(Ljava/lang/String;)V
    sub-long/2addr v5, v3
    invoke-virtual {v7, v5, v6}, Ljava/io/PrintStream;->println(J)V
  :next
    add-int/lit8 v2, v2, 1
    const/4 v7, 4
    if-lt v2, v7, :sample
    return-void
.end method

.method private static variant(ILjava/lang/String;I)V
    .locals 4
    # p2 is 1 for runtime-selected subtraction and 0 for a fixed addition.
    const/4 v0, 0
    const-string v1, ""
    const/4 v2, 0
    const/4 v3, 1
    invoke-static {p0, v0, v1, v2, v3}, Lacceptance/FieldObserver;->check(IILjava/lang/String;II)V
    const/4 v0, 2
    const-string v1, "A𝄞!"
    const v3, 119274
    invoke-static {p0, v0, v1, v2, v3}, Lacceptance/FieldObserver;->check(IILjava/lang/String;II)V
    const-string v1, "A𝄞?"
    const/4 v2, 1
    if-eqz p2, :prefix
    const v3, -119256
  :prefix
    invoke-static {p0, v0, v1, v2, v3}, Lacceptance/FieldObserver;->check(IILjava/lang/String;II)V
    const/4 v0, 3
    const-string v1, "A𝄞"
    const/4 v3, -1
    invoke-static {p0, v0, v1, v2, v3}, Lacceptance/FieldObserver;->check(IILjava/lang/String;II)V
    const/4 v2, 0
    const v3, 1491436433
    invoke-static {p0, p1, v2, v3}, Lacceptance/FieldObserver;->samples(ILjava/lang/String;II)V
    if-eqz p2, :done
    const v3, 1800862065
    invoke-static {p0, p1, p2, v3}, Lacceptance/FieldObserver;->samples(ILjava/lang/String;II)V
  :done
    return-void
.end method

.method public static main([Ljava/lang/String;)V
    .locals 4
    array-length v0, p0
    if-eqz v0, :smoke
    # argv = variant ordinal, result label, selector. One warmed pair
    # per fresh process. The ordinary no-argument path checks everything.
    const/4 v1, 0
    aget-object v0, p0, v1
    invoke-static {v0}, Ljava/lang/Integer;->parseInt(Ljava/lang/String;)I
    move-result v0
    const/4 v1, 1
    aget-object v1, p0, v1
    const/4 v2, 2
    aget-object v2, p0, v2
    invoke-static {v2}, Ljava/lang/Integer;->parseInt(Ljava/lang/String;)I
    move-result v2
    const v3, 1491436433
    if-eqz v2, :selected
    const v3, 1800862065
  :selected
    invoke-static {v0, v1, v2, v3}, Lacceptance/FieldObserver;->samples(ILjava/lang/String;II)V
    return-void
  :smoke
    const/4 v0, 1
    sput-boolean v0, Lacceptance/FieldObserver;->smoke:Z
    const/4 v0, 2
    const/4 v1, 3
    const/4 v2, 4
    invoke-static {v0, v1, v2}, LIdric/Generated;->reuse(III)I
    move-result v0
    # 231 + 10*242 + 100*233
    const/16 v1, 25951
    if-ne v0, v1, :fail
    const/16 v0, 41
    invoke-static {v0}, LIdric/Generated;->bare(I)I
    move-result v0
    const/16 v1, 42
    if-ne v0, v1, :fail
    # BEGIN EXTRA
    const/4 v0, 5
    const/4 v1, 7
    invoke-static {v0, v1}, LIdric/Generated;->other_0(II)I
    move-result v0
    const/16 v1, 19
    if-ne v0, v1, :fail
    # END EXTRA
    const/4 v0, 0
    const-string v1, "known"
    const/4 v2, 0
    invoke-static {v0, v1, v2}, Lacceptance/FieldObserver;->variant(ILjava/lang/String;I)V
    const/4 v0, 1
    const-string v1, "dynamic"
    const/4 v2, 1
    invoke-static {v0, v1, v2}, Lacceptance/FieldObserver;->variant(ILjava/lang/String;I)V
    const/4 v0, 2
    const-string v1, "repeated"
    invoke-static {v0, v1, v2}, Lacceptance/FieldObserver;->variant(ILjava/lang/String;I)V
    const/4 v0, 3
    const-string v1, "specialized"
    const/4 v2, 0
    invoke-static {v0, v1, v2}, Lacceptance/FieldObserver;->variant(ILjava/lang/String;I)V
    const/4 v0, 4
    const-string v1, "direct"
    const/4 v2, 1
    invoke-static {v0, v1, v2}, Lacceptance/FieldObserver;->variant(ILjava/lang/String;I)V
    sget-object v0, Ljava/lang/System;->out:Ljava/io/PrintStream;
    const-string v1, "PASS checked closure fields on ART"
    invoke-virtual {v0, v1}, Ljava/io/PrintStream;->println(Ljava/lang/String;)V
    return-void
  :fail
    new-instance v0, Ljava/lang/AssertionError;
    const-string v1, "Reusable partial or other command failed"
    invoke-direct {v0, v1}, Ljava/lang/AssertionError;-><init>(Ljava/lang/Object;)V
    throw v0
.end method
