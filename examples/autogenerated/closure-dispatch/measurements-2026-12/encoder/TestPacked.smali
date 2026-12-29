.class public final LTestPacked;
.super Ljava/lang/Object;

.method public static atEven(I)I
    .registers 2

    packed-switch v1, :packed_table_0
    goto/32 :packed_default_0
:packed_table_0
    .packed-switch 0x0
        :label_0
        :label_1
    .end packed-switch
    nop
:packed_default_0
    const/4 v0, -1
    return v0
:label_0
    const/4 v0, 4
    return v0
:label_1
    const/4 v0, 5
    return v0
.end method

.method public static atOdd(I)I
    .registers 2

    const/4 v0, 0
    packed-switch v1, :packed_table_1
    goto/32 :packed_default_1
    nop
:packed_table_1
    .packed-switch 0x0
        :label_0
        :label_1
    .end packed-switch
:packed_default_1
    const/4 v0, -1
    return v0
:label_0
    const/4 v0, 4
    return v0
:label_1
    const/4 v0, 5
    return v0
.end method

.method public static high(I)I
    .registers 260

    move/16 v258, v259
    move/from16 v0, v258
    packed-switch v0, :packed_table_5
    goto/32 :packed_default_5
    nop
:packed_table_5
    .packed-switch 0x0
        :label_0
        :label_1
    .end packed-switch
:packed_default_5
    const/4 v2, -1
    return v2
:label_0
    const/4 v2, 4
    return v2
:label_1
    const/4 v2, 5
    return v2
.end method

