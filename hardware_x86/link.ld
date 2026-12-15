ENTRY(kmain)
SECTIONS {
  . = 0x8000;
  .text : { *(.text.kmain) *(.text*) }
  .rodata : { *(.rodata*) }
  .data : { *(.data*) }
  _fin = .;
  . = 0x100000;
  .bss (NOLOAD) : { *(.bss*) *(COMMON) }
}
