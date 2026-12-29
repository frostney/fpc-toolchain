/* Stands for the crtbegin.o of GCC 7.5 and other versions that compile it without position independent code: it holds
   two addresses in read-only data, and the handle of a program. The linker has to take crtbeginS.o for a library. */
	.weak	_ITM_deregisterTMCloneTable
	.weak	_ITM_registerTMCloneTable
	.section	.rodata.cst8,"aM",%progbits,8
	.balign	8
	.quad	_ITM_deregisterTMCloneTable
	.quad	_ITM_registerTMCloneTable
	.globl	__dso_handle
	.hidden	__dso_handle
	.bss
	.balign	8
__dso_handle:
	.zero	8
