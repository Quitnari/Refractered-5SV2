#!/bin/bash
# uso: ./build.sh disco_vm.img salida.img [MAXP]
set -e
cd "$(dirname "$0")"
VM="$1"; OUT="$2"; MAXP="${3:-2000000000}"
gcc -m32 -ffreestanding -fno-builtin -fno-pic -fno-pie -fno-stack-protector -fno-asynchronous-unwind-tables -mno-sse -mno-mmx -O2 -DMAXP=${MAXP}u -c hw.c -o hw.o
ld -m elf_i386 -T link.ld -nostdlib hw.o -o hw.elf
objcopy -O binary --only-section=.text --only-section=.rodata --only-section=.data hw.elf hw.bin
nasm -f bin boot2.asm -o boot2.bin
cat boot2.bin hw.bin > stage2.bin
SZ=$(stat -c %s stage2.bin); SECT=$(( (SZ+511)/512 ))
[ $SECT -le 62 ] || { echo "etapa 2 demasiado grande: $SECT sectores"; exit 1; }
nasm -f bin -DSTAGE2_SECT=$SECT boot.asm -o boot.bin
dd if=/dev/zero of="$OUT" bs=1M count=4 status=none
dd if=boot.bin of="$OUT" conv=notrunc status=none
dd if=stage2.bin of="$OUT" bs=512 seek=1 conv=notrunc status=none
dd if="$VM" of="$OUT" bs=512 seek=64 conv=notrunc status=none
echo "etapa 2: $SZ bytes ($SECT sectores); imagen: $OUT"
