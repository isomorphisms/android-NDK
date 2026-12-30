// Android's AAssetManager is simulated only in the Linux activity check.
.section .rodata
.balign 4
.global camera, camera_end, ledger, ledger_end
camera:
    .incbin CLIP
camera_end:
.balign 4
ledger:
    .incbin LEDGER
ledger_end:
.section .note.GNU-stack,"",%progbits
