.class public final Lacceptance/TextNumberCastObserver;
.super Ljava/lang/Object;

# Independent caller extended from isomorphisms/ai-ci
# 640fddf9b5d2621749d62997a8580076eb055014:
# ib-source/reader/TextNumberCastObserver.smali.
# This file produces only observer DEX. All candidate methods below must be
# compiled from checked TextNumberCast.idric through the maintained backend.
# Expected values come from a separately reviewed UTF-8 TSV, never the candidate.

.method private static harness_failure(Ljava/lang/String;)V
    .locals 2
    const-string v0, "HARNESS_ERROR\t"
    invoke-virtual {v0, p0}, Ljava/lang/String;->concat(Ljava/lang/String;)Ljava/lang/String;
    move-result-object v0
    sget-object v1, Ljava/lang/System;->err:Ljava/io/PrintStream;
    invoke-virtual {v1, v0}, Ljava/io/PrintStream;->println(Ljava/lang/String;)V
    invoke-static {}, Lacceptance/AssertionFailure;->terminate()V
    return-void
.end method

.method private static failure(Ljava/lang/String;Ljava/lang/String;)V
    .locals 2
    const-string v0, "FAIL\t"
    invoke-virtual {v0, p0}, Ljava/lang/String;->concat(Ljava/lang/String;)Ljava/lang/String;
    move-result-object v0
    sget-object v1, Ljava/lang/System;->err:Ljava/io/PrintStream;
    invoke-virtual {v1, v0}, Ljava/io/PrintStream;->println(Ljava/lang/String;)V
    invoke-virtual {v1, p1}, Ljava/io/PrintStream;->println(Ljava/lang/String;)V
    invoke-static {}, Lacceptance/AssertionFailure;->terminate()V
    return-void
.end method

.method private static difference(Ljava/lang/String;Ljava/lang/String;)Ljava/lang/String;
    .locals 2
    new-instance v0, Ljava/lang/StringBuilder;
    invoke-direct {v0}, Ljava/lang/StringBuilder;-><init>()V
    const-string v1, "expected: "
    invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    invoke-virtual {v0, p0}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    const-string v1, "; observed: "
    invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    invoke-virtual {v0, p1}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    invoke-virtual {v0}, Ljava/lang/StringBuilder;->toString()Ljava/lang/String;
    move-result-object v0
    return-object v0
.end method

.method private static invoke(Ljava/lang/String;Ljava/lang/String;)Ljava/lang/String;
    .locals 2
    const-string v0, "integer_text"
    invoke-virtual {v0, p0}, Ljava/lang/String;->equals(Ljava/lang/Object;)Z
    move-result v1
    if-eqz v1, :signed_byte
    invoke-static {p1}, LIdric/Generated;->integer_text(Ljava/lang/String;)Ljava/lang/String;
    move-result-object v0
    return-object v0
  :signed_byte
    const-string v0, "signed_byte"
    invoke-virtual {v0, p0}, Ljava/lang/String;->equals(Ljava/lang/Object;)Z
    move-result v1
    if-eqz v1, :unsigned_byte
    invoke-static {p1}, LIdric/Generated;->signed_byte(Ljava/lang/String;)I
    move-result v1
    invoke-static {v1}, Ljava/lang/Integer;->toString(I)Ljava/lang/String;
    move-result-object v0
    return-object v0
  :unsigned_byte
    const-string v0, "unsigned_byte"
    invoke-virtual {v0, p0}, Ljava/lang/String;->equals(Ljava/lang/Object;)Z
    move-result v1
    if-eqz v1, :signed_16
    invoke-static {p1}, LIdric/Generated;->unsigned_byte(Ljava/lang/String;)I
    move-result v1
    invoke-static {v1}, Ljava/lang/Integer;->toString(I)Ljava/lang/String;
    move-result-object v0
    return-object v0
  :signed_16
    const-string v0, "signed_16_text"
    invoke-virtual {v0, p0}, Ljava/lang/String;->equals(Ljava/lang/Object;)Z
    move-result v1
    if-eqz v1, :unsigned_16
    invoke-static {p1}, LIdric/Generated;->signed_16_text(Ljava/lang/String;)Ljava/lang/String;
    move-result-object v0
    return-object v0
  :unsigned_16
    const-string v0, "unsigned_16_text"
    invoke-virtual {v0, p0}, Ljava/lang/String;->equals(Ljava/lang/Object;)Z
    move-result v1
    if-eqz v1, :signed_32
    invoke-static {p1}, LIdric/Generated;->unsigned_16_text(Ljava/lang/String;)Ljava/lang/String;
    move-result-object v0
    return-object v0
  :signed_32
    const-string v0, "signed_32_text"
    invoke-virtual {v0, p0}, Ljava/lang/String;->equals(Ljava/lang/Object;)Z
    move-result v1
    if-eqz v1, :unsigned_32
    invoke-static {p1}, LIdric/Generated;->signed_32_text(Ljava/lang/String;)Ljava/lang/String;
    move-result-object v0
    return-object v0
  :unsigned_32
    const-string v0, "unsigned_32_text"
    invoke-virtual {v0, p0}, Ljava/lang/String;->equals(Ljava/lang/Object;)Z
    move-result v1
    if-eqz v1, :signed_64
    invoke-static {p1}, LIdric/Generated;->unsigned_32_text(Ljava/lang/String;)Ljava/lang/String;
    move-result-object v0
    return-object v0
  :signed_64
    const-string v0, "signed_64_text"
    invoke-virtual {v0, p0}, Ljava/lang/String;->equals(Ljava/lang/Object;)Z
    move-result v1
    if-eqz v1, :unsigned_64
    invoke-static {p1}, LIdric/Generated;->signed_64_text(Ljava/lang/String;)Ljava/lang/String;
    move-result-object v0
    return-object v0
  :unsigned_64
    const-string v0, "unsigned_64_text"
    invoke-virtual {v0, p0}, Ljava/lang/String;->equals(Ljava/lang/Object;)Z
    move-result v1
    if-eqz v1, :unknown_operation
    invoke-static {p1}, LIdric/Generated;->unsigned_64_text(Ljava/lang/String;)Ljava/lang/String;
    move-result-object v0
    return-object v0
  :unknown_operation
    const-string v0, "unknown operation: "
    invoke-virtual {v0, p0}, Ljava/lang/String;->concat(Ljava/lang/String;)Ljava/lang/String;
    move-result-object v0
    invoke-static {v0}, Lacceptance/TextNumberCastObserver;->harness_failure(Ljava/lang/String;)V
    const/4 v0, 0x0
    return-object v0
.end method

.method private static check([Ljava/lang/String;)V
    .locals 8
    const/4 v5, 0x0
    aget-object v0, p0, v5
    const/4 v5, 0x1
    aget-object v1, p0, v5
    const/4 v5, 0x2
    aget-object v2, p0, v5
    const/4 v5, 0x3
    aget-object v3, p0, v5
    const/4 v5, 0x4
    aget-object v4, p0, v5

    const-string v5, "value"
    invoke-virtual {v5, v3}, Ljava/lang/String;->equals(Ljava/lang/Object;)Z
    move-result v6
    if-nez v6, :invoke_start
    const-string v5, "throws"
    invoke-virtual {v5, v3}, Ljava/lang/String;->equals(Ljava/lang/Object;)Z
    move-result v6
    if-eqz v6, :bad_kind
    const-string v5, "java.lang.UnsupportedOperationException"
    invoke-virtual {v5, v4}, Ljava/lang/String;->equals(Ljava/lang/Object;)Z
    move-result v6
    if-nez v6, :invoke_start
    const-string v5, "java.lang.NumberFormatException"
    invoke-virtual {v5, v4}, Ljava/lang/String;->equals(Ljava/lang/Object;)Z
    move-result v6
    if-eqz v6, :bad_exception

  :invoke_start
    invoke-static {v1, v2}, Lacceptance/TextNumberCastObserver;->invoke(Ljava/lang/String;Ljava/lang/String;)Ljava/lang/String;
    move-result-object v5
  :invoke_end
    const-string v6, "value"
    invoke-virtual {v6, v3}, Ljava/lang/String;->equals(Ljava/lang/Object;)Z
    move-result v6
    if-eqz v6, :mismatch
    invoke-virtual {v4, v5}, Ljava/lang/String;->equals(Ljava/lang/Object;)Z
    move-result v6
    if-eqz v6, :mismatch
    goto :passed

    # Only these two declared exceptions are observation results. In particular,
    # VerifyError, other LinkageError types, and unexpected exceptions escape.
    .catch Ljava/lang/UnsupportedOperationException; {:invoke_start .. :invoke_end} :caught
    .catch Ljava/lang/NumberFormatException; {:invoke_start .. :invoke_end} :caught
  :caught
    move-exception v6
    invoke-virtual {v6}, Ljava/lang/Object;->getClass()Ljava/lang/Class;
    move-result-object v5
    invoke-virtual {v5}, Ljava/lang/Class;->getName()Ljava/lang/String;
    move-result-object v5
    const-string v7, "throws"
    invoke-virtual {v7, v3}, Ljava/lang/String;->equals(Ljava/lang/Object;)Z
    move-result v7
    if-eqz v7, :mismatch
    invoke-virtual {v4, v5}, Ljava/lang/String;->equals(Ljava/lang/Object;)Z
    move-result v7
    if-eqz v7, :mismatch
    const-string v7, "java.lang.UnsupportedOperationException"
    invoke-virtual {v7, v5}, Ljava/lang/String;->equals(Ljava/lang/Object;)Z
    move-result v7
    if-eqz v7, :passed
    invoke-virtual {v6}, Ljava/lang/Throwable;->getMessage()Ljava/lang/String;
    move-result-object v5
    const-string v4, "Idriç DEX Text integer cast: unqualified complex, precision or nonfinite notation"
    invoke-virtual {v4, v5}, Ljava/lang/String;->equals(Ljava/lang/Object;)Z
    move-result v7
    if-eqz v7, :mismatch
    goto :passed

  :mismatch
    invoke-static {v4, v5}, Lacceptance/TextNumberCastObserver;->difference(Ljava/lang/String;Ljava/lang/String;)Ljava/lang/String;
    move-result-object v5
    invoke-static {v0, v5}, Lacceptance/TextNumberCastObserver;->failure(Ljava/lang/String;Ljava/lang/String;)V
    return-void
  :bad_kind
    const-string v5, "unknown expectation kind"
    invoke-static {v5}, Lacceptance/TextNumberCastObserver;->harness_failure(Ljava/lang/String;)V
    return-void
  :bad_exception
    const-string v5, "undeclared expected exception class"
    invoke-static {v5}, Lacceptance/TextNumberCastObserver;->harness_failure(Ljava/lang/String;)V
    return-void
  :passed
    const-string v5, "PASS\t"
    invoke-virtual {v5, v0}, Ljava/lang/String;->concat(Ljava/lang/String;)Ljava/lang/String;
    move-result-object v5
    sget-object v6, Ljava/lang/System;->out:Ljava/io/PrintStream;
    invoke-virtual {v6, v5}, Ljava/io/PrintStream;->println(Ljava/lang/String;)V
    return-void
.end method

.method private static expected_count(Ljava/lang/String;)I
    .locals 2
  :parse_start
    invoke-static {p0}, Ljava/lang/Integer;->parseInt(Ljava/lang/String;)I
    move-result v0
  :parse_end
    if-lez v0, :bad_count
    return v0
    .catch Ljava/lang/NumberFormatException; {:parse_start .. :parse_end} :bad_format
  :bad_format
    move-exception v1
  :bad_count
    const-string v1, "expected count must be a positive Int32"
    invoke-static {v1}, Lacceptance/TextNumberCastObserver;->harness_failure(Ljava/lang/String;)V
    const/4 v0, 0x0
    return v0
.end method

.method public static main([Ljava/lang/String;)V
    .locals 12
    array-length v0, p0
    const/4 v1, 0x2
    if-eq v0, v1, :arguments_valid
    const-string v0, "usage: TextNumberCastObserver MANIFEST EXPECTED_COUNT"
    invoke-static {v0}, Lacceptance/TextNumberCastObserver;->harness_failure(Ljava/lang/String;)V
    return-void
  :arguments_valid
    const/4 v0, 0x0
    aget-object v2, p0, v0
    const/4 v0, 0x1
    aget-object v3, p0, v0
    invoke-static {v3}, Lacceptance/TextNumberCastObserver;->expected_count(Ljava/lang/String;)I
    move-result v3

    new-instance v4, Ljava/io/FileInputStream;
    invoke-direct {v4, v2}, Ljava/io/FileInputStream;-><init>(Ljava/lang/String;)V
    new-instance v5, Ljava/io/InputStreamReader;
    const-string v6, "UTF-8"
    invoke-direct {v5, v4, v6}, Ljava/io/InputStreamReader;-><init>(Ljava/io/InputStream;Ljava/lang/String;)V
    new-instance v2, Ljava/io/BufferedReader;
    invoke-direct {v2, v5}, Ljava/io/BufferedReader;-><init>(Ljava/io/Reader;)V
    invoke-virtual {v2}, Ljava/io/BufferedReader;->readLine()Ljava/lang/String;
    move-result-object v4
    const-string v5, "id\toperation\tinput\tkind\texpected"
    invoke-virtual {v5, v4}, Ljava/lang/String;->equals(Ljava/lang/Object;)Z
    move-result v6
    if-eqz v6, :bad_header
    new-instance v7, Ljava/util/HashSet;
    invoke-direct {v7}, Ljava/util/HashSet;-><init>()V
    const/4 v8, 0x0

  :next_row
    invoke-virtual {v2}, Ljava/io/BufferedReader;->readLine()Ljava/lang/String;
    move-result-object v4
    if-eqz v4, :end_rows
    if-ge v8, v3, :bad_row_count
    const-string v5, "\t"
    const/4 v6, -0x1
    invoke-virtual {v4, v5, v6}, Ljava/lang/String;->split(Ljava/lang/String;I)[Ljava/lang/String;
    move-result-object v4
    array-length v5, v4
    const/4 v6, 0x5
    if-ne v5, v6, :bad_fields
    const/4 v5, 0x0
    aget-object v5, v4, v5
    const-string v6, "[A-Za-z0-9][A-Za-z0-9_.-]*"
    invoke-virtual {v5, v6}, Ljava/lang/String;->matches(Ljava/lang/String;)Z
    move-result v9
    if-eqz v9, :bad_identifier
    invoke-virtual {v7, v5}, Ljava/util/HashSet;->add(Ljava/lang/Object;)Z
    move-result v9
    if-eqz v9, :duplicate_identifier
    invoke-static {v4}, Lacceptance/TextNumberCastObserver;->check([Ljava/lang/String;)V
    add-int/lit8 v8, v8, 0x1
    goto :next_row

  :end_rows
    invoke-virtual {v2}, Ljava/io/BufferedReader;->close()V
    if-ne v8, v3, :bad_row_count
    sget-object v0, Ljava/lang/System;->out:Ljava/io/PrintStream;
    const-string v1, "PASS checked Text numeric casts on ART"
    invoke-virtual {v0, v1}, Ljava/io/PrintStream;->println(Ljava/lang/String;)V
    return-void
  :bad_header
    const-string v0, "TSV header differs from declared schema"
    invoke-static {v0}, Lacceptance/TextNumberCastObserver;->harness_failure(Ljava/lang/String;)V
    return-void
  :bad_fields
    const-string v0, "TSV row must have exactly five fields"
    invoke-static {v0}, Lacceptance/TextNumberCastObserver;->harness_failure(Ljava/lang/String;)V
    return-void
  :bad_identifier
    const-string v0, "TSV row identifier is empty or invalid"
    invoke-static {v0}, Lacceptance/TextNumberCastObserver;->harness_failure(Ljava/lang/String;)V
    return-void
  :duplicate_identifier
    const-string v0, "duplicate TSV row identifier"
    invoke-static {v0}, Lacceptance/TextNumberCastObserver;->harness_failure(Ljava/lang/String;)V
    return-void
  :bad_row_count
    const-string v0, "TSV row count differs from expected count"
    invoke-static {v0}, Lacceptance/TextNumberCastObserver;->harness_failure(Ljava/lang/String;)V
    return-void
.end method
