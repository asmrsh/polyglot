#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."
mkdir -p build

# 1. Assemble raw x86_64 payload: print "polyglot native ok!\n" & exit(77)
cat > build/payload.s << 'EOF'
.section .text
    movq  $1, %rax
    movq  $1, %rdi
    leaq  msg(%rip), %rsi
    movq  $20, %rdx
    syscall
    movq  $60, %rax
    movq  $77, %rdi
    syscall
msg:
    .ascii "polyglot native ok!\n"
EOF
as build/payload.s -o build/payload.o
objcopy -O binary -j .text build/payload.o build/payload.bin

# 2. Test elf-zip polyglot (valid Linux ELF64 executable + valid ZIP archive)
python3 -c '
import zipfile
with zipfile.ZipFile("build/sample.zip", "w") as z:
    z.writestr("secret.txt", "hello-from-zip-polyglot")
'
./build/polyglot elf-zip build/payload.bin build/sample.zip build/poly_elf_zip

set +e
OUT=$(./build/poly_elf_zip)
RC=$?
set -e
test "$OUT" = "polyglot native ok!"
test "$RC" -eq 77

ZIP_TEXT=$(python3 -c '
import zipfile
with zipfile.ZipFile("build/poly_elf_zip", "r") as z:
    print(z.read("secret.txt").decode(), end="")
')
test "$ZIP_TEXT" = "hello-from-zip-polyglot"
echo "✓ elf-zip polyglot: native exec ('$OUT', rc=$RC) + valid ZIP ('$ZIP_TEXT')"

# 3. Test elf-pdf polyglot (valid Linux ELF64 executable + %PDF-1.4 within first 1024B)
printf '%%PDF-1.4\n1 0 obj\n<<>>\nendobj\n%%%%EOF\n' > build/sample.pdf
./build/polyglot elf-pdf build/payload.bin build/sample.pdf build/poly_elf_pdf.pdf
set +e
OUT2=$(./build/poly_elf_pdf.pdf)
RC2=$?
set -e
test "$OUT2" = "polyglot native ok!"
test "$RC2" -eq 77
head -c 1024 build/poly_elf_pdf.pdf | grep -q '%PDF-1.4'
echo "✓ elf-pdf polyglot: native exec ('$OUT2', rc=$RC2) + %PDF-1.4 in 1024B header window"

# 4. Test aligned prefix + payload template
printf '#!/bin/sh\necho hi\n' > build/pfx.sh
./build/polyglot prefix build/pfx.sh build/payload.bin build/poly_pfx
test -x build/poly_pfx
echo "✓ prefix template: executable aligned output generated"

# 5. Test invalid input error handling
if ./build/polyglot elf-zip build/payload.bin build/sample.pdf build/bad 2>/dev/null; then
  echo "ERROR: expected rejection of non-ZIP archive"
  exit 1
fi
truncate -s 524288 build/max.bin
./build/polyglot prefix build/max.bin build/payload.bin build/max-prefix
test "$(stat -c%s build/max-prefix)" -eq "$((524288 + $(stat -c%s build/payload.bin)))"
truncate -s 524289 build/max.bin
if ./build/polyglot prefix build/max.bin build/payload.bin build/bad 2>build/input-error; then
  exit 1
fi
grep -Fq 'cannot read first input file' build/input-error
echo "✓ polyglot all tests passed!"
