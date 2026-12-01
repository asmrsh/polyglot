# src/main.s — polyglot: Pure x86_64 Linux GAS polyglot executable builder (zero libc)
# Modular templates:
#   polyglot elf-zip <code.bin> <archive.zip> <out>   — Valid ELF64 + Valid ZIP (adjusts CD/EOCD offsets)
#   polyglot elf-pdf <code.bin> <doc.pdf> <out>       — Valid ELF64 + Valid PDF (%PDF- within first 1024B)
#   polyglot prefix  <prefix.bin> <code.bin> <out>    — 16-byte aligned header prefix + native payload

.equ SYS_READ,   0
.equ SYS_WRITE,  1
.equ SYS_OPEN,   2
.equ SYS_CLOSE,  3
.equ SYS_EXIT,   60
.equ SYS_CHMOD,  90

.equ O_RDONLY,   0
.equ O_WRCREAT,  0x241
.equ MODE_EXEC,  0755

.equ POLYGLOT_ELF_BASE,   0x400000
.equ POLYGLOT_ELF_HDR,    120
.equ POLYGLOT_MAX_FILE,   524288
.equ POLYGLOT_PDF_WINDOW, 900

.equ ZIP_SIG_EOCD, 0x06054b50
.equ ZIP_SIG_CDH,  0x02014b50
.equ PDF_SIG_4,    0x46445025       # "%PDF"

.section .rodata
str_tpl_zip: .asciz "elf-zip"
str_tpl_pdf: .asciz "elf-pdf"
str_tpl_pfx: .asciz "prefix"

msg_usage:
    .ascii "usage: polyglot <elf-zip|elf-pdf|prefix> <file1> <file2> <out>\n"
.equ msg_usage_len, . - msg_usage

msg_ver:
    .ascii "polyglot 0.1.0 (pure x86_64 assembly: elf-zip, elf-pdf, prefix)\n"
.equ msg_ver_len, . - msg_ver

err_mode:
    .ascii "polyglot: error: unknown template (expected elf-zip, elf-pdf, or prefix)\n"
.equ err_mode_len, . - err_mode

err_read1:
    .ascii "polyglot: error: cannot read first input file (missing, empty, or >512 KiB)\n"
.equ err_read1_len, . - err_read1

err_read2:
    .ascii "polyglot: error: cannot read second input file (missing, empty, or >512 KiB)\n"
.equ err_read2_len, . - err_read2

err_zip:
    .ascii "polyglot: error: second input is not a valid ZIP archive (missing EOCD)\n"
.equ err_zip_len, . - err_zip

err_pdf_sig:
    .ascii "polyglot: error: second input does not start with %PDF-\n"
.equ err_pdf_sig_len, . - err_pdf_sig

err_pdf_win:
    .ascii "polyglot: error: layout conflict — ELF+code exceeds 900-byte PDF header window\n"
.equ err_pdf_win_len, . - err_pdf_win

err_out:
    .ascii "polyglot: error: cannot write output file\n"
.equ err_out_len, . - err_out

msg_ok:
    .ascii "polyglot: wrote executable polyglot binary\n"
.equ msg_ok_len, . - msg_ok

pad_zeros:
    .space 16, 0

.section .bss
.align 8
pg_elf_hdr: .space 120
pg_buf1:    .space 524289
pg_buf2:    .space 524289

.section .text

# polyglot_streq(rdi=a, rsi=b) -> eax = 1 if equal else 0
polyglot_streq:
.Lse_loop:
    movzbl (%rdi), %eax
    movzbl (%rsi), %edx
    cmpb  %dl, %al
    jne   .Lse_no
    testb %al, %al
    jz    .Lse_yes
    incq  %rdi
    incq  %rsi
    jmp   .Lse_loop
.Lse_yes:
    movl  $1, %eax
    ret
.Lse_no:
    xorl  %eax, %eax
    ret

# polyglot_read_file(rdi=path, rsi=buf) -> rax = bytes read (1..MAX), or -1 on error
polyglot_read_file:
    pushq %rbx
    pushq %r12
    pushq %r13
    movq  %rsi, %r12

    movq  $SYS_OPEN, %rax
    movq  $O_RDONLY, %rsi
    xorq  %rdx, %rdx
    syscall
    testq %rax, %rax
    js    .Lrf_err
    movq  %rax, %rbx

    xorq  %r13, %r13
.Lrf_loop:
    movq  $POLYGLOT_MAX_FILE + 1, %rdx
    subq  %r13, %rdx
    jz    .Lrf_done
    movq  $SYS_READ, %rax
    movq  %rbx, %rdi
    leaq  (%r12,%r13,1), %rsi
    syscall
    cmpq  $0, %rax
    jle   .Lrf_done
    addq  %rax, %r13
    jmp   .Lrf_loop
.Lrf_done:
    movq  $SYS_CLOSE, %rax
    movq  %rbx, %rdi
    syscall

    testq %r13, %r13
    jz    .Lrf_err
    cmpq  $POLYGLOT_MAX_FILE, %r13
    ja    .Lrf_err
    movq  %r13, %rax
    popq  %r13
    popq  %r12
    popq  %rbx
    ret
.Lrf_err:
    movq  $-1, %rax
    popq  %r13
    popq  %r12
    popq  %rbx
    ret

# polyglot_write_all(rdi=fd, rsi=buf, rdx=len) -> rax = 0 ok, -1 err
polyglot_write_all:
    pushq %rbx
    pushq %r12
    pushq %r13
    movq  %rdi, %rbx
    movq  %rsi, %r12
    movq  %rdx, %r13
.Lwa_loop:
    testq %r13, %r13
    jz    .Lwa_ok
    movq  $SYS_WRITE, %rax
    movq  %rbx, %rdi
    movq  %r12, %rsi
    movq  %r13, %rdx
    syscall
    cmpq  $0, %rax
    jle   .Lwa_err
    addq  %rax, %r12
    subq  %rax, %r13
    jmp   .Lwa_loop
.Lwa_ok:
    xorq  %rax, %rax
    popq  %r13
    popq  %r12
    popq  %rbx
    ret
.Lwa_err:
    movq  $-1, %rax
    popq  %r13
    popq  %r12
    popq  %rbx
    ret

# polyglot_build_elf(rdi=code_size) -> builds 120-byte ELF64 header in pg_elf_hdr
.globl polyglot_build_elf
polyglot_build_elf:
    leaq  pg_elf_hdr(%rip), %r8
    xorq  %rcx, %rcx
.Lbe_z:
    movq  $0, (%r8,%rcx,8)
    incq  %rcx
    cmpq  $15, %rcx
    jb    .Lbe_z

    movl  $0x464c457f, 0(%r8)
    movb  $2, 4(%r8)
    movb  $1, 5(%r8)
    movb  $1, 6(%r8)
    movw  $2, 16(%r8)
    movw  $62, 18(%r8)
    movl  $1, 20(%r8)
    movq  $(POLYGLOT_ELF_BASE + POLYGLOT_ELF_HDR), 24(%r8)
    movq  $64, 32(%r8)
    movw  $64, 52(%r8)
    movw  $56, 54(%r8)
    movw  $1, 56(%r8)

    movl  $1, 64(%r8)
    movl  $5, 68(%r8)
    movq  $0, 72(%r8)
    movq  $POLYGLOT_ELF_BASE, 80(%r8)
    movq  $POLYGLOT_ELF_BASE, 88(%r8)
    leaq  POLYGLOT_ELF_HDR(%rdi), %rax
    movq  %rax, 96(%r8)
    movq  %rax, 104(%r8)
    movq  $0x1000, 112(%r8)
    ret

# polyglot_reloc_zip(rdi=zip_buf, rsi=zip_len, rdx=delta) -> rax = 0 ok, -1 invalid ZIP
# Finds End of Central Directory (PK\x05\x06), adjusts central_dir_offset and
# every Central Directory Header's local_header_offset by +delta so strict ZIP
# readers (including Python zipfile & unzip) parse the ELF+ZIP polyglot cleanly.
.globl polyglot_reloc_zip
polyglot_reloc_zip:
    cmpq  $22, %rsi
    jb    .Lrz_err

    # Scan backwards from zip_len - 22 for EOCD signature 0x06054b50
    movq  %rsi, %rcx
    subq  $22, %rcx
.Lrz_find_eocd:
    cmpl  $ZIP_SIG_EOCD, (%rdi,%rcx,1)
    je    .Lrz_got_eocd
    testq %rcx, %rcx
    jz    .Lrz_err
    decq  %rcx
    jmp   .Lrz_find_eocd

.Lrz_got_eocd:
    # EOCD + 16 = central directory offset (u32), +12 = cd_size (u32)
    movl  16(%rdi,%rcx,1), %r8d     # old cd_offset
    movl  12(%rdi,%rcx,1), %r9d     # cd_size
    leaq  (%r8,%r9,1), %rax
    cmpq  %rsi, %rax
    ja    .Lrz_err

    # Relocate EOCD's cd_offset += delta
    movl  %r8d, %eax
    addl  %edx, %eax
    movl  %eax, 16(%rdi,%rcx,1)

    # Walk each Central Directory Header in [r8 .. r8 + r9)
    leaq  (%r8,%r9,1), %r10         # cd_end
.Lrz_cd_loop:
    leaq  46(%r8), %rax
    cmpq  %r10, %rax
    ja    .Lrz_ok
    cmpl  $ZIP_SIG_CDH, (%rdi,%r8,1)
    jne   .Lrz_err
    # local_header_offset at +42 (u32)
    addl  %edx, 42(%rdi,%r8,1)
    # Advance: 46 + name_len(+28) + extra_len(+30) + comment_len(+32)
    movzwl 28(%rdi,%r8,1), %eax
    movzwl 30(%rdi,%r8,1), %r11d
    addl  %r11d, %eax
    movzwl 32(%rdi,%r8,1), %r11d
    addl  %r11d, %eax
    addq  $46, %rax
    addq  %rax, %r8
    jmp   .Lrz_cd_loop

.Lrz_ok:
    xorq  %rax, %rax
    ret
.Lrz_err:
    movq  $-1, %rax
    ret

.globl _start
_start:
    movq  0(%rsp), %r12             # argc
    leaq  8(%rsp), %r13             # argv

    cmpq  $2, %r12
    jb    .Lusage
    movq  8(%r13), %rdi
    cmpb  $'-', 0(%rdi)
    jne   .Lchk_argc
    cmpb  $'h', 1(%rdi)
    je    .Lusage_ok
    cmpb  $'V', 1(%rdi)
    je    .Lshow_ver
    cmpb  $'-', 1(%rdi)
    jne   .Lusage
    cmpb  $'h', 2(%rdi)
    je    .Lusage_ok
    cmpb  $'v', 2(%rdi)
    je    .Lshow_ver
    jmp   .Lusage

.Lchk_argc:
    cmpq  $5, %r12
    jb    .Lusage

    # Identify template: 1=elf-zip, 2=elf-pdf, 3=prefix
    xorq  %rbp, %rbp
    movq  8(%r13), %rdi
    leaq  str_tpl_zip(%rip), %rsi
    call  polyglot_streq
    testl %eax, %eax
    jnz   .Lset_zip

    movq  8(%r13), %rdi
    leaq  str_tpl_pdf(%rip), %rsi
    call  polyglot_streq
    testl %eax, %eax
    jnz   .Lset_pdf

    movq  8(%r13), %rdi
    leaq  str_tpl_pfx(%rip), %rsi
    call  polyglot_streq
    testl %eax, %eax
    jnz   .Lset_pfx
    jmp   .Lerr_mode

.Lset_zip:
    movq  $1, %rbp
    jmp   .Lload_inputs
.Lset_pdf:
    movq  $2, %rbp
    jmp   .Lload_inputs
.Lset_pfx:
    movq  $3, %rbp

.Lload_inputs:
    # Read file1 -> pg_buf1 (len in r14)
    movq  16(%r13), %rdi
    leaq  pg_buf1(%rip), %rsi
    call  polyglot_read_file
    testq %rax, %rax
    js    .Lerr_read1
    movq  %rax, %r14

    # Read file2 -> pg_buf2 (len in r15)
    movq  24(%r13), %rdi
    leaq  pg_buf2(%rip), %rsi
    call  polyglot_read_file
    testq %rax, %rax
    js    .Lerr_read2
    movq  %rax, %r15

    cmpq  $1, %rbp
    je    .Ldo_elf_zip
    cmpq  $2, %rbp
    je    .Ldo_elf_pdf
    jmp   .Ldo_prefix

# --- Template 1: ELF64 + ZIP ---
.Ldo_elf_zip:
    movq  %r14, %rdi
    call  polyglot_build_elf
    # Relocate ZIP offsets by delta = 120 + code_len
    leaq  pg_buf2(%rip), %rdi
    movq  %r15, %rsi
    leaq  POLYGLOT_ELF_HDR(%r14), %rdx
    call  polyglot_reloc_zip
    testq %rax, %rax
    js    .Lerr_zip
    jmp   .Lwrite_elf_poly

# --- Template 2: ELF64 + PDF ---
.Ldo_elf_pdf:
    # Verify PDF magic "%PDF"
    cmpq  $5, %r15
    jb    .Lerr_pdf_sig
    cmpl  $PDF_SIG_4, pg_buf2(%rip)
    jne   .Lerr_pdf_sig
    # Verify 120 + code_len <= 900 so %PDF- stays inside PDF 1024B scan window
    leaq  POLYGLOT_ELF_HDR(%r14), %rax
    cmpq  $POLYGLOT_PDF_WINDOW, %rax
    ja    .Lerr_pdf_win
    movq  %r14, %rdi
    call  polyglot_build_elf

.Lwrite_elf_poly:
    movq  $SYS_OPEN, %rax
    movq  32(%r13), %rdi
    movq  $O_WRCREAT, %rsi
    movq  $MODE_EXEC, %rdx
    syscall
    testq %rax, %rax
    js    .Lerr_out
    movq  %rax, %rbx

    movq  %rbx, %rdi
    leaq  pg_elf_hdr(%rip), %rsi
    movq  $POLYGLOT_ELF_HDR, %rdx
    call  polyglot_write_all
    testq %rax, %rax
    js    .Lerr_out

    movq  %rbx, %rdi
    leaq  pg_buf1(%rip), %rsi
    movq  %r14, %rdx
    call  polyglot_write_all
    testq %rax, %rax
    js    .Lerr_out

    movq  %rbx, %rdi
    leaq  pg_buf2(%rip), %rsi
    movq  %r15, %rdx
    call  polyglot_write_all
    testq %rax, %rax
    js    .Lerr_out
    jmp   .Lfinish_out

# --- Template 3: 16-byte aligned prefix + payload ---
.Ldo_prefix:
    movq  $SYS_OPEN, %rax
    movq  32(%r13), %rdi
    movq  $O_WRCREAT, %rsi
    movq  $MODE_EXEC, %rdx
    syscall
    testq %rax, %rax
    js    .Lerr_out
    movq  %rax, %rbx

    movq  %rbx, %rdi
    leaq  pg_buf1(%rip), %rsi
    movq  %r14, %rdx
    call  polyglot_write_all
    testq %rax, %rax
    js    .Lerr_out

    # Pad to 16-byte boundary
    movq  %r14, %rdx
    andq  $15, %rdx
    jz    .Lpfx_no_pad
    movq  $16, %rax
    subq  %rdx, %rax
    movq  %rbx, %rdi
    leaq  pad_zeros(%rip), %rsi
    movq  %rax, %rdx
    call  polyglot_write_all
    testq %rax, %rax
    js    .Lerr_out
.Lpfx_no_pad:
    movq  %rbx, %rdi
    leaq  pg_buf2(%rip), %rsi
    movq  %r15, %rdx
    call  polyglot_write_all
    testq %rax, %rax
    js    .Lerr_out

.Lfinish_out:
    movq  $SYS_CLOSE, %rax
    movq  %rbx, %rdi
    syscall
    movq  $SYS_CHMOD, %rax
    movq  32(%r13), %rdi
    movq  $MODE_EXEC, %rsi
    syscall

    movq  $SYS_WRITE, %rax
    movq  $1, %rdi
    leaq  msg_ok(%rip), %rsi
    movq  $msg_ok_len, %rdx
    syscall
    movq  $SYS_EXIT, %rax
    xorq  %rdi, %rdi
    syscall

.Lshow_ver:
    movq  $SYS_WRITE, %rax
    movq  $1, %rdi
    leaq  msg_ver(%rip), %rsi
    movq  $msg_ver_len, %rdx
    syscall
    movq  $SYS_EXIT, %rax
    xorq  %rdi, %rdi
    syscall

.Lusage_ok:
    movq  $SYS_WRITE, %rax
    movq  $1, %rdi
    leaq  msg_usage(%rip), %rsi
    movq  $msg_usage_len, %rdx
    syscall
    movq  $SYS_EXIT, %rax
    xorq  %rdi, %rdi
    syscall

.Lusage:
    leaq  msg_usage(%rip), %rsi
    movq  $msg_usage_len, %rdx
    jmp   .Ldie
.Lerr_mode:
    leaq  err_mode(%rip), %rsi
    movq  $err_mode_len, %rdx
    jmp   .Ldie
.Lerr_read1:
    leaq  err_read1(%rip), %rsi
    movq  $err_read1_len, %rdx
    jmp   .Ldie
.Lerr_read2:
    leaq  err_read2(%rip), %rsi
    movq  $err_read2_len, %rdx
    jmp   .Ldie
.Lerr_zip:
    leaq  err_zip(%rip), %rsi
    movq  $err_zip_len, %rdx
    jmp   .Ldie
.Lerr_pdf_sig:
    leaq  err_pdf_sig(%rip), %rsi
    movq  $err_pdf_sig_len, %rdx
    jmp   .Ldie
.Lerr_pdf_win:
    leaq  err_pdf_win(%rip), %rsi
    movq  $err_pdf_win_len, %rdx
    jmp   .Ldie
.Lerr_out:
    leaq  err_out(%rip), %rsi
    movq  $err_out_len, %rdx
.Ldie:
    movq  $SYS_WRITE, %rax
    movq  $2, %rdi
    syscall
    movq  $SYS_EXIT, %rax
    movq  $1, %rdi
    syscall
