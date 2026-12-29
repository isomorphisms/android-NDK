.class public final LIdric/ReaderFields;
.super Ljava/lang/Object;

.method public static main([Ljava/lang/String;)V
    .locals 7
    sget-object v0, Ljava/lang/System;->out:Ljava/io/PrintStream;
    const/4 v6, 0x0
    const-string v1, "vChordReader/Idric/1\nP2:202:246:GuitarA1:1S1:11:🎵4:🧪\r\n♯S1:20:0:O1:11:𝄪L4:Show1:31:21:11:2R1:112:reading_song1:21:12:47"
    const-string v2, "1ChordReader/Idric/1\nP2:202:246:GuitarA1:1S1:11:🎵4:🧪\r\n♯S1:20:0:O1:11:𝄪L4:Show1:31:21:11:2R1:112:reading_song1:21:12:47"
    invoke-static {v1}, LIdric/Generated;->application_request(Ljava/lang/String;)Ljava/lang/String;
    move-result-object v3
    invoke-virtual {v2,v3}, Ljava/lang/String;->equals(Ljava/lang/Object;)Z
    move-result v4
    if-eqz v4, :fail
    const/4 v6, 0x1
    const-string v1, "vChordReader/Idric/1\nP2:202:246:GuitarA1:1S1:10:0:S1:20:0:O1:10:L4:Show1:31:21:11:2R1:112:reading_song1:21:12:47"
    const-string v2, "1ChordReader/Idric/1\nP2:202:246:GuitarA1:1S1:10:0:S1:20:0:O1:10:L4:Show1:31:21:11:2R1:112:reading_song1:21:12:47"
    invoke-static {v1}, LIdric/Generated;->application_request(Ljava/lang/String;)Ljava/lang/String;
    move-result-object v3
    invoke-virtual {v2,v3}, Ljava/lang/String;->equals(Ljava/lang/Object;)Z
    move-result v4
    if-eqz v4, :fail
    const/4 v6, 0x2
    const-string v1, "vChordReader/Idric/1\nP2:202:246:GuitarA1:1S1:10:0:S1:20:0:S1:10:0:"
    const-string v2, "0Duplicate song identifier in stored library"
    invoke-static {v1}, LIdric/Generated;->application_request(Ljava/lang/String;)Ljava/lang/String;
    move-result-object v3
    invoke-virtual {v2,v3}, Ljava/lang/String;->equals(Ljava/lang/Object;)Z
    move-result v4
    if-eqz v4, :fail
    const/4 v6, 0x3
    const-string v1, "vChordReader/Idric/1\nP2:202:246:GuitarA1:1S1:10:0:O1:20:S1:20:0:"
    const-string v2, "0Cleanup original refers to an unknown song"
    invoke-static {v1}, LIdric/Generated;->application_request(Ljava/lang/String;)Ljava/lang/String;
    move-result-object v3
    invoke-virtual {v2,v3}, Ljava/lang/String;->equals(Ljava/lang/Object;)Z
    move-result v4
    if-eqz v4, :fail
    const/4 v6, 0x4
    const-string v1, "vChordReader/Idric/1\nP2:202:246:GuitarA1:1S1:10:0:R1:212:reading_song1:21:12:47"
    const-string v2, "0Stored reader refers to an unknown song"
    invoke-static {v1}, LIdric/Generated;->application_request(Ljava/lang/String;)Ljava/lang/String;
    move-result-object v3
    invoke-virtual {v2,v3}, Ljava/lang/String;->equals(Ljava/lang/Object;)Z
    move-result v4
    if-eqz v4, :fail
    const/4 v6, 0x5
    const-string v1, "vChordReader/Idric/1\nP2:202:246:GuitarA1:1S1:10:2:🎵"
    const-string v2, "0Truncated song record"
    invoke-static {v1}, LIdric/Generated;->application_request(Ljava/lang/String;)Ljava/lang/String;
    move-result-object v3
    invoke-virtual {v2,v3}, Ljava/lang/String;->equals(Ljava/lang/Object;)Z
    move-result v4
    if-eqz v4, :fail
    const-string v5, "PASS reader fields: Unicode, index, duplicate song, forward backup, unknown selection, truncated scalar count"
    invoke-virtual {v0,v5}, Ljava/io/PrintStream;->println(Ljava/lang/String;)V
    return-void
    :fail
    invoke-virtual {v0,v6}, Ljava/io/PrintStream;->println(I)V
    invoke-virtual {v0,v3}, Ljava/io/PrintStream;->println(Ljava/lang/String;)V
    const/16 v4, 0x49
    invoke-static {v4}, Ljava/lang/System;->exit(I)V
    return-void
.end method
