.ifndef POLYGLOT_INC
.equ POLYGLOT_INC, 1

.equ POLYGLOT_ELF_BASE,   0x400000
.equ POLYGLOT_ELF_HDR,    120
.equ POLYGLOT_MAX_FILE,   524288    # 512 KiB per input
.equ POLYGLOT_PDF_WINDOW, 900       # max offset so %PDF- stays inside 1024-byte PDF scan window

.endif
