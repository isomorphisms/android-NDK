.class public final Lacceptance/AssertionFailure;
.super Ljava/lang/Object;

# Independent observer boundary, retained from isomorphisms/ai-ci
# 640fddf9b5d2621749d62997a8580076eb055014:
# ib-source/reader/AssertionFailure.smali.
# Flush the exact assertion first, then stop this process without racing ART's
# JIT teardown. The controller must require 137 AND the intended assertion;
# a verifier error, another crash, or a timeout cannot qualify a mutation.
.method public static terminate()V
    .registers 2
    sget-object v0, Ljava/lang/System;->err:Ljava/io/PrintStream;
    invoke-virtual {v0}, Ljava/io/PrintStream;->flush()V
    sget-object v0, Ljava/lang/System;->out:Ljava/io/PrintStream;
    invoke-virtual {v0}, Ljava/io/PrintStream;->flush()V
    invoke-static {}, Landroid/os/Process;->myPid()I
    move-result v0
    invoke-static {v0}, Landroid/os/Process;->killProcess(I)V
    new-instance v0, Ljava/lang/AssertionError;
    const-string v1, "Independent assertion process termination failed"
    invoke-direct {v0, v1}, Ljava/lang/AssertionError;-><init>(Ljava/lang/Object;)V
    throw v0
.end method
