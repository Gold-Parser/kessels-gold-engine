	.file	"simple_rt.c"
 # GNU C17 (GCC) version 13.2.0 (x86_64-w64-mingw32)
 #	compiled by GNU C version 13.2.0, GMP version 6.3.0, MPFR version 4.2.1, MPC version 1.3.1, isl version isl-0.24-GMP

 # GGC heuristics: --param ggc-min-expand=100 --param ggc-min-heapsize=131072
 # options passed: -mtune=generic -march=x86-64
	.text
	.def	fprintf;	.scl	3;	.type	32;	.endef
	.seh_proc	fprintf
fprintf:
	pushq	%rbp	 #
	.seh_pushreg	%rbp
	movq	%rsp, %rbp	 #,
	.seh_setframe	%rbp, 0
	subq	$48, %rsp	 #,
	.seh_stackalloc	48
	.seh_endprologue
	movq	%rcx, 16(%rbp)	 # __stream, __stream
	movq	%rdx, 24(%rbp)	 # __format, __format
	movq	%r8, 32(%rbp)	 #,
	movq	%r9, 40(%rbp)	 #,
 # C:/Programas/dev/cpp/mingw/x86_64-w64-mingw32/include/stdio.h:363:   __builtin_va_list __local_argv; __builtin_va_start( __local_argv, __format );
	leaq	32(%rbp), %rax	 #, tmp85
	movq	%rax, -16(%rbp)	 # tmp85, MEM[(char * *)&__local_argv]
 # C:/Programas/dev/cpp/mingw/x86_64-w64-mingw32/include/stdio.h:364:   __retval = __mingw_vfprintf( __stream, __format, __local_argv );
	movq	-16(%rbp), %rcx	 # __local_argv, __local_argv.17_1
	movq	24(%rbp), %rdx	 # __format, tmp86
	movq	16(%rbp), %rax	 # __stream, tmp87
	movq	%rcx, %r8	 # __local_argv.17_1,
	movq	%rax, %rcx	 # tmp87,
	call	__mingw_vfprintf	 #
	movl	%eax, -4(%rbp)	 # tmp88, __retval
 # C:/Programas/dev/cpp/mingw/x86_64-w64-mingw32/include/stdio.h:366:   return __retval;
	movl	-4(%rbp), %eax	 # __retval, _9
 # C:/Programas/dev/cpp/mingw/x86_64-w64-mingw32/include/stdio.h:367: }
	addq	$48, %rsp	 #,
	popq	%rbp	 #
	ret	
	.seh_endproc
	.def	snprintf;	.scl	3;	.type	32;	.endef
	.seh_proc	snprintf
snprintf:
	pushq	%rbp	 #
	.seh_pushreg	%rbp
	movq	%rsp, %rbp	 #,
	.seh_setframe	%rbp, 0
	subq	$48, %rsp	 #,
	.seh_stackalloc	48
	.seh_endprologue
	movq	%rcx, 16(%rbp)	 # __stream, __stream
	movq	%rdx, 24(%rbp)	 # __n, __n
	movq	%r8, 32(%rbp)	 # __format, __format
	movq	%r9, 40(%rbp)	 #,
 # C:/Programas/dev/cpp/mingw/x86_64-w64-mingw32/include/stdio.h:461:   __builtin_va_list __local_argv; __builtin_va_start( __local_argv, __format );
	leaq	40(%rbp), %rax	 #, tmp85
	movq	%rax, -16(%rbp)	 # tmp85, MEM[(char * *)&__local_argv]
 # C:/Programas/dev/cpp/mingw/x86_64-w64-mingw32/include/stdio.h:462:   __retval = __mingw_vsnprintf( __stream, __n, __format, __local_argv );
	movq	-16(%rbp), %r8	 # __local_argv, __local_argv.22_1
	movq	32(%rbp), %rcx	 # __format, tmp86
	movq	24(%rbp), %rdx	 # __n, tmp87
	movq	16(%rbp), %rax	 # __stream, tmp88
	movq	%r8, %r9	 # __local_argv.22_1,
	movq	%rcx, %r8	 # tmp86,
	movq	%rax, %rcx	 # tmp88,
	call	__mingw_vsnprintf	 #
	movl	%eax, -4(%rbp)	 # tmp89, __retval
 # C:/Programas/dev/cpp/mingw/x86_64-w64-mingw32/include/stdio.h:464:   return __retval;
	movl	-4(%rbp), %eax	 # __retval, _10
 # C:/Programas/dev/cpp/mingw/x86_64-w64-mingw32/include/stdio.h:465: }
	addq	$48, %rsp	 #,
	popq	%rbp	 #
	ret	
	.seh_endproc
	.def	strtod;	.scl	3;	.type	32;	.endef
	.seh_proc	strtod
strtod:
	pushq	%rbp	 #
	.seh_pushreg	%rbp
	movq	%rsp, %rbp	 #,
	.seh_setframe	%rbp, 0
	subq	$32, %rsp	 #,
	.seh_stackalloc	32
	.seh_endprologue
	movq	%rcx, 16(%rbp)	 # _Str, _Str
	movq	%rdx, 24(%rbp)	 # _EndPtr, _EndPtr
 # C:/Programas/dev/cpp/mingw/x86_64-w64-mingw32/include/stdlib.h:487:   return __mingw_strtod( _Str, _EndPtr);
	movq	24(%rbp), %rdx	 # _EndPtr, tmp84
	movq	16(%rbp), %rax	 # _Str, tmp85
	movq	%rax, %rcx	 # tmp85,
	call	__mingw_strtod	 #
	movq	%xmm0, %rax	 #, _5
 # C:/Programas/dev/cpp/mingw/x86_64-w64-mingw32/include/stdlib.h:488: }
	movq	%rax, %xmm0	 # <retval>,
	addq	$32, %rsp	 #,
	popq	%rbp	 #
	ret	
	.seh_endproc
	.section .rdata,"dr"
.LC0:
	.ascii "program\0"
	.data
	.align 8
g_file:
	.quad	.LC0
.lcomm g_arena,8,8
.lcomm g_arena_count,8,8
.lcomm g_arena_capacity,8,8
	.section .rdata,"dr"
.LC1:
	.ascii "out of memory\12\0"
	.text
	.def	arena_alloc;	.scl	3;	.type	32;	.endef
	.seh_proc	arena_alloc
arena_alloc:
	pushq	%rbp	 #
	.seh_pushreg	%rbp
	movq	%rsp, %rbp	 #,
	.seh_setframe	%rbp, 0
	subq	$48, %rsp	 #,
	.seh_stackalloc	48
	.seh_endprologue
	movq	%rcx, 16(%rbp)	 # size, size
 # simple_rt.c:47:     if (g_arena_count == g_arena_capacity) {
	movq	g_arena_count(%rip), %rdx	 # g_arena_count, g_arena_count.0_1
	movq	g_arena_capacity(%rip), %rax	 # g_arena_capacity, g_arena_capacity.1_2
 # simple_rt.c:47:     if (g_arena_count == g_arena_capacity) {
	cmpq	%rax, %rdx	 # g_arena_capacity.1_2, g_arena_count.0_1
	jne	.L8	 #,
 # simple_rt.c:48:         g_arena_capacity = g_arena_capacity ? g_arena_capacity * 2 : 64;
	movq	g_arena_capacity(%rip), %rax	 # g_arena_capacity, g_arena_capacity.3_3
 # simple_rt.c:48:         g_arena_capacity = g_arena_capacity ? g_arena_capacity * 2 : 64;
	testq	%rax, %rax	 # g_arena_capacity.3_3
	je	.L9	 #,
 # simple_rt.c:48:         g_arena_capacity = g_arena_capacity ? g_arena_capacity * 2 : 64;
	movq	g_arena_capacity(%rip), %rax	 # g_arena_capacity, g_arena_capacity.4_4
 # simple_rt.c:48:         g_arena_capacity = g_arena_capacity ? g_arena_capacity * 2 : 64;
	addq	%rax, %rax	 # iftmp.2_18
	jmp	.L10	 #
.L9:
 # simple_rt.c:48:         g_arena_capacity = g_arena_capacity ? g_arena_capacity * 2 : 64;
	movl	$64, %eax	 #, iftmp.2_18
.L10:
 # simple_rt.c:48:         g_arena_capacity = g_arena_capacity ? g_arena_capacity * 2 : 64;
	movq	%rax, g_arena_capacity(%rip)	 # iftmp.2_18, g_arena_capacity
 # simple_rt.c:49:         g_arena = (char**)realloc(g_arena, g_arena_capacity * sizeof *g_arena);
	movq	g_arena_capacity(%rip), %rax	 # g_arena_capacity, g_arena_capacity.5_5
	leaq	0(,%rax,8), %rdx	 #, _6
	movq	g_arena(%rip), %rax	 # g_arena, g_arena.6_7
	movq	%rax, %rcx	 # g_arena.6_7,
	call	realloc	 #
 # simple_rt.c:49:         g_arena = (char**)realloc(g_arena, g_arena_capacity * sizeof *g_arena);
	movq	%rax, g_arena(%rip)	 # _8, g_arena
 # simple_rt.c:50:         if (!g_arena) { fputs("out of memory\n", stderr); exit(2); }
	movq	g_arena(%rip), %rax	 # g_arena, g_arena.7_9
 # simple_rt.c:50:         if (!g_arena) { fputs("out of memory\n", stderr); exit(2); }
	testq	%rax, %rax	 # g_arena.7_9
	jne	.L8	 #,
 # simple_rt.c:50:         if (!g_arena) { fputs("out of memory\n", stderr); exit(2); }
	movl	$2, %ecx	 #,
	movq	__imp___acrt_iob_func(%rip), %rax	 #, tmp101
	call	*%rax	 # tmp101
	movq	%rax, %r9	 # _10,
	movl	$14, %r8d	 #,
	movl	$1, %edx	 #,
	leaq	.LC1(%rip), %rax	 #, tmp102
	movq	%rax, %rcx	 # tmp102,
	call	fwrite	 #
 # simple_rt.c:50:         if (!g_arena) { fputs("out of memory\n", stderr); exit(2); }
	movl	$2, %ecx	 #,
	call	exit	 #
.L8:
 # simple_rt.c:52:     char* block = (char*)malloc(size);
	movq	16(%rbp), %rax	 # size, tmp103
	movq	%rax, %rcx	 # tmp103,
	call	malloc	 #
	movq	%rax, -8(%rbp)	 # tmp104, block
 # simple_rt.c:53:     if (!block) { fputs("out of memory\n", stderr); exit(2); }
	cmpq	$0, -8(%rbp)	 #, block
	jne	.L11	 #,
 # simple_rt.c:53:     if (!block) { fputs("out of memory\n", stderr); exit(2); }
	movl	$2, %ecx	 #,
	movq	__imp___acrt_iob_func(%rip), %rax	 #, tmp105
	call	*%rax	 # tmp105
	movq	%rax, %r9	 # _11,
	movl	$14, %r8d	 #,
	movl	$1, %edx	 #,
	leaq	.LC1(%rip), %rax	 #, tmp106
	movq	%rax, %rcx	 # tmp106,
	call	fwrite	 #
 # simple_rt.c:53:     if (!block) { fputs("out of memory\n", stderr); exit(2); }
	movl	$2, %ecx	 #,
	call	exit	 #
.L11:
 # simple_rt.c:54:     g_arena[g_arena_count++] = block;
	movq	g_arena(%rip), %rcx	 # g_arena, g_arena.8_12
 # simple_rt.c:54:     g_arena[g_arena_count++] = block;
	movq	g_arena_count(%rip), %rax	 # g_arena_count, g_arena_count.9_13
	leaq	1(%rax), %rdx	 #, _15
	movq	%rdx, g_arena_count(%rip)	 # _15, g_arena_count
 # simple_rt.c:54:     g_arena[g_arena_count++] = block;
	salq	$3, %rax	 #, _16
	leaq	(%rcx,%rax), %rdx	 #, _17
 # simple_rt.c:54:     g_arena[g_arena_count++] = block;
	movq	-8(%rbp), %rax	 # block, tmp107
	movq	%rax, (%rdx)	 # tmp107, *_17
 # simple_rt.c:55:     return block;
	movq	-8(%rbp), %rax	 # block, _34
 # simple_rt.c:56: }
	addq	$48, %rsp	 #,
	popq	%rbp	 #
	ret	
	.seh_endproc
	.globl	sv_reset
	.def	sv_reset;	.scl	2;	.type	32;	.endef
	.seh_proc	sv_reset
sv_reset:
	pushq	%rbp	 #
	.seh_pushreg	%rbp
	movq	%rsp, %rbp	 #,
	.seh_setframe	%rbp, 0
	subq	$32, %rsp	 #,
	.seh_stackalloc	32
	.seh_endprologue
 # simple_rt.c:59:     while (g_arena_count > 0) free(g_arena[--g_arena_count]);
	jmp	.L14	 #
.L15:
 # simple_rt.c:59:     while (g_arena_count > 0) free(g_arena[--g_arena_count]);
	movq	g_arena(%rip), %rax	 # g_arena, g_arena.11_1
 # simple_rt.c:59:     while (g_arena_count > 0) free(g_arena[--g_arena_count]);
	movq	g_arena_count(%rip), %rdx	 # g_arena_count, g_arena_count.12_2
	subq	$1, %rdx	 #, _3
 # simple_rt.c:59:     while (g_arena_count > 0) free(g_arena[--g_arena_count]);
	movq	%rdx, g_arena_count(%rip)	 # _3, g_arena_count
 # simple_rt.c:59:     while (g_arena_count > 0) free(g_arena[--g_arena_count]);
	movq	g_arena_count(%rip), %rdx	 # g_arena_count, g_arena_count.13_4
 # simple_rt.c:59:     while (g_arena_count > 0) free(g_arena[--g_arena_count]);
	salq	$3, %rdx	 #, _5
	addq	%rdx, %rax	 # _5, _6
 # simple_rt.c:59:     while (g_arena_count > 0) free(g_arena[--g_arena_count]);
	movq	(%rax), %rax	 # *_6, _7
	movq	%rax, %rcx	 # _7,
	call	free	 #
.L14:
 # simple_rt.c:59:     while (g_arena_count > 0) free(g_arena[--g_arena_count]);
	movq	g_arena_count(%rip), %rax	 # g_arena_count, g_arena_count.14_8
	testq	%rax, %rax	 # g_arena_count.14_8
	jne	.L15	 #,
 # simple_rt.c:60: }
	nop	
	nop	
	addq	$32, %rsp	 #,
	popq	%rbp	 #
	ret	
	.seh_endproc
	.globl	sv_init
	.def	sv_init;	.scl	2;	.type	32;	.endef
	.seh_proc	sv_init
sv_init:
	pushq	%rbp	 #
	.seh_pushreg	%rbp
	movq	%rsp, %rbp	 #,
	.seh_setframe	%rbp, 0
	subq	$32, %rsp	 #,
	.seh_stackalloc	32
	.seh_endprologue
	movq	%rcx, 16(%rbp)	 # file_name, file_name
 # simple_rt.c:63:     g_file = file_name;
	movq	16(%rbp), %rax	 # file_name, tmp82
	movq	%rax, g_file(%rip)	 # tmp82, g_file
 # simple_rt.c:65:     SetConsoleOutputCP(CP_UTF8);
	movl	$65001, %ecx	 #,
	movq	__imp_SetConsoleOutputCP(%rip), %rax	 #, tmp83
	call	*%rax	 # tmp83
 # simple_rt.c:67: }
	nop	
	addq	$32, %rsp	 #,
	popq	%rbp	 #
	ret	
	.seh_endproc
	.section .rdata,"dr"
.LC2:
	.ascii "%s:%d:%d: runtime error: \0"
.LC3:
	.ascii "\0"
	.text
	.def	fail;	.scl	3;	.type	32;	.endef
	.seh_proc	fail
fail:
	pushq	%rbp	 #
	.seh_pushreg	%rbp
	pushq	%rdi	 #
	.seh_pushreg	%rdi
	pushq	%rsi	 #
	.seh_pushreg	%rsi
	pushq	%rbx	 #
	.seh_pushreg	%rbx
	subq	$56, %rsp	 #,
	.seh_stackalloc	56
	leaq	48(%rsp), %rbp	 #,
	.seh_setframe	%rbp, 48
	.seh_endprologue
	movq	%rcx, 48(%rbp)	 # at, at
	movl	%edx, 56(%rbp)	 # which, which
	movq	%r8, 64(%rbp)	 # format, format
	movq	%r9, 72(%rbp)	 # a, a
 # simple_rt.c:70:     fflush(stdout);
	movl	$1, %ecx	 #,
	movq	__imp___acrt_iob_func(%rip), %rax	 #, tmp90
	call	*%rax	 # tmp90
 # simple_rt.c:70:     fflush(stdout);
	movq	%rax, %rcx	 # _1,
	call	fflush	 #
 # simple_rt.c:71:     fprintf(stderr, "%s:%d:%d: runtime error: ", g_file, (int)at->pos[which][0], (int)at->pos[which][1]);
	movq	48(%rbp), %rax	 # at, tmp91
	movl	56(%rbp), %edx	 # which, tmp93
	movslq	%edx, %rdx	 # tmp93, tmp92
	movl	4(%rax,%rdx,8), %ebx	 # at_12(D)->pos[which_13(D)][1], _2
 # simple_rt.c:71:     fprintf(stderr, "%s:%d:%d: runtime error: ", g_file, (int)at->pos[which][0], (int)at->pos[which][1]);
	movq	48(%rbp), %rax	 # at, tmp94
	movl	56(%rbp), %edx	 # which, tmp96
	movslq	%edx, %rdx	 # tmp96, tmp95
	movl	(%rax,%rdx,8), %edi	 # at_12(D)->pos[which_13(D)][0], _3
 # simple_rt.c:71:     fprintf(stderr, "%s:%d:%d: runtime error: ", g_file, (int)at->pos[which][0], (int)at->pos[which][1]);
	movq	g_file(%rip), %rsi	 # g_file, g_file.15_4
	movl	$2, %ecx	 #,
	movq	__imp___acrt_iob_func(%rip), %rax	 #, tmp97
	call	*%rax	 # tmp97
	movq	%rax, %rcx	 #, _5
 # simple_rt.c:71:     fprintf(stderr, "%s:%d:%d: runtime error: ", g_file, (int)at->pos[which][0], (int)at->pos[which][1]);
	movl	%ebx, 32(%rsp)	 # _2,
	movl	%edi, %r9d	 # _3,
	movq	%rsi, %r8	 # g_file.15_4,
	leaq	.LC2(%rip), %rax	 #, tmp98
	movq	%rax, %rdx	 # tmp98,
	call	fprintf	 #
 # simple_rt.c:72:     fprintf(stderr, format, a ? a : "");
	cmpq	$0, 72(%rbp)	 #, a
	je	.L18	 #,
 # simple_rt.c:72:     fprintf(stderr, format, a ? a : "");
	movq	72(%rbp), %rbx	 # a, iftmp.16_8
	jmp	.L19	 #
.L18:
 # simple_rt.c:72:     fprintf(stderr, format, a ? a : "");
	leaq	.LC3(%rip), %rbx	 #, iftmp.16_8
.L19:
 # simple_rt.c:72:     fprintf(stderr, format, a ? a : "");
	movl	$2, %ecx	 #,
	movq	__imp___acrt_iob_func(%rip), %rax	 #, tmp99
	call	*%rax	 # tmp99
	movq	%rax, %rcx	 #, _6
 # simple_rt.c:72:     fprintf(stderr, format, a ? a : "");
	movq	64(%rbp), %rax	 # format, tmp100
	movq	%rbx, %r8	 # iftmp.16_8,
	movq	%rax, %rdx	 # tmp100,
	call	fprintf	 #
 # simple_rt.c:73:     fputc('\n', stderr);
	movl	$2, %ecx	 #,
	movq	__imp___acrt_iob_func(%rip), %rax	 #, tmp101
	call	*%rax	 # tmp101
 # simple_rt.c:73:     fputc('\n', stderr);
	movq	%rax, %rdx	 # _7,
	movl	$10, %ecx	 #,
	call	fputc	 #
 # simple_rt.c:74:     exit(1);
	movl	$1, %ecx	 #,
	call	exit	 #
	nop	
	.seh_endproc
	.def	parse_number;	.scl	3;	.type	32;	.endef
	.seh_proc	parse_number
parse_number:
	pushq	%rbp	 #
	.seh_pushreg	%rbp
	movq	%rsp, %rbp	 #,
	.seh_setframe	%rbp, 0
	subq	$80, %rsp	 #,
	.seh_stackalloc	80
	.seh_endprologue
	movq	%rcx, 16(%rbp)	 # text, text
	movq	%rdx, 24(%rbp)	 # out, out
 # simple_rt.c:81:     while (*text && isspace((unsigned char)*text)) ++text;
	jmp	.L21	 #
.L23:
 # simple_rt.c:81:     while (*text && isspace((unsigned char)*text)) ++text;
	addq	$1, 16(%rbp)	 #, text
.L21:
 # simple_rt.c:81:     while (*text && isspace((unsigned char)*text)) ++text;
	movq	16(%rbp), %rax	 # text, tmp106
	movzbl	(%rax), %eax	 # *text_23, _1
 # simple_rt.c:81:     while (*text && isspace((unsigned char)*text)) ++text;
	testb	%al, %al	 # _1
	je	.L22	 #,
 # simple_rt.c:81:     while (*text && isspace((unsigned char)*text)) ++text;
	movq	16(%rbp), %rax	 # text, tmp107
	movzbl	(%rax), %eax	 # *text_23, _2
 # simple_rt.c:81:     while (*text && isspace((unsigned char)*text)) ++text;
	movzbl	%al, %eax	 # _3, _4
	movl	%eax, %ecx	 # _4,
	movq	__imp_isspace(%rip), %rax	 #, tmp108
	call	*%rax	 # tmp108
 # simple_rt.c:81:     while (*text && isspace((unsigned char)*text)) ++text;
	testl	%eax, %eax	 # _5
	jne	.L23	 #,
.L22:
 # simple_rt.c:82:     size_t length = strlen(text);
	movq	16(%rbp), %rax	 # text, tmp109
	movq	%rax, %rcx	 # tmp109,
	call	strlen	 #
	movq	%rax, -8(%rbp)	 # tmp110, length
 # simple_rt.c:83:     while (length > 0 && isspace((unsigned char)text[length - 1])) --length;
	jmp	.L24	 #
.L26:
 # simple_rt.c:83:     while (length > 0 && isspace((unsigned char)text[length - 1])) --length;
	subq	$1, -8(%rbp)	 #, length
.L24:
 # simple_rt.c:83:     while (length > 0 && isspace((unsigned char)text[length - 1])) --length;
	cmpq	$0, -8(%rbp)	 #, length
	je	.L25	 #,
 # simple_rt.c:83:     while (length > 0 && isspace((unsigned char)text[length - 1])) --length;
	movq	-8(%rbp), %rax	 # length, tmp111
	leaq	-1(%rax), %rdx	 #, _6
	movq	16(%rbp), %rax	 # text, tmp112
	addq	%rdx, %rax	 # _6, _7
	movzbl	(%rax), %eax	 # *_7, _8
 # simple_rt.c:83:     while (length > 0 && isspace((unsigned char)text[length - 1])) --length;
	movzbl	%al, %eax	 # _9, _10
	movl	%eax, %ecx	 # _10,
	movq	__imp_isspace(%rip), %rax	 #, tmp113
	call	*%rax	 # tmp113
 # simple_rt.c:83:     while (length > 0 && isspace((unsigned char)text[length - 1])) --length;
	testl	%eax, %eax	 # _11
	jne	.L26	 #,
.L25:
 # simple_rt.c:84:     if (length == 0) return 0;
	cmpq	$0, -8(%rbp)	 #, length
	jne	.L27	 #,
 # simple_rt.c:84:     if (length == 0) return 0;
	movl	$0, %eax	 #, _26
 # simple_rt.c:84:     if (length == 0) return 0;
	jmp	.L34	 #
.L27:
 # simple_rt.c:85:     char* body = (char*)arena_alloc(length + 1);
	movq	-8(%rbp), %rax	 # length, tmp114
	addq	$1, %rax	 #, _12
	movq	%rax, %rcx	 # _12,
	call	arena_alloc	 #
	movq	%rax, -24(%rbp)	 # tmp115, body
 # simple_rt.c:86:     memcpy(body, text, length);
	movq	-8(%rbp), %rcx	 # length, tmp116
	movq	16(%rbp), %rdx	 # text, tmp117
	movq	-24(%rbp), %rax	 # body, tmp118
	movq	%rcx, %r8	 # tmp116,
	movq	%rax, %rcx	 # tmp118,
	call	memcpy	 #
 # simple_rt.c:87:     body[length] = 0;
	movq	-24(%rbp), %rdx	 # body, tmp119
	movq	-8(%rbp), %rax	 # length, tmp120
	addq	%rdx, %rax	 # tmp119, _13
 # simple_rt.c:87:     body[length] = 0;
	movb	$0, (%rax)	 #, *_13
 # simple_rt.c:88:     for (size_t i = 0; i < length; ++i) {
	movq	$0, -16(%rbp)	 #, i
 # simple_rt.c:88:     for (size_t i = 0; i < length; ++i) {
	jmp	.L29	 #
.L31:
 # simple_rt.c:89:         const char c = body[i];
	movq	-24(%rbp), %rdx	 # body, tmp121
	movq	-16(%rbp), %rax	 # i, tmp122
	addq	%rdx, %rax	 # tmp121, _14
 # simple_rt.c:89:         const char c = body[i];
	movzbl	(%rax), %eax	 # *_14, tmp123
	movb	%al, -33(%rbp)	 # tmp123, c
 # simple_rt.c:90:         if (!(isdigit((unsigned char)c) || c == '.' || c == '-' || c == '+' || c == 'e' || c == 'E')) return 0;
	movzbl	-33(%rbp), %eax	 # c, c.18_15
 # simple_rt.c:90:         if (!(isdigit((unsigned char)c) || c == '.' || c == '-' || c == '+' || c == 'e' || c == 'E')) return 0;
	movzbl	%al, %eax	 # c.18_15, _16
	subl	$48, %eax	 #, _17
 # simple_rt.c:90:         if (!(isdigit((unsigned char)c) || c == '.' || c == '-' || c == '+' || c == 'e' || c == 'E')) return 0;
	cmpl	$9, %eax	 #, _17
	jbe	.L30	 #,
 # simple_rt.c:90:         if (!(isdigit((unsigned char)c) || c == '.' || c == '-' || c == '+' || c == 'e' || c == 'E')) return 0;
	cmpb	$46, -33(%rbp)	 #, c
	je	.L30	 #,
 # simple_rt.c:90:         if (!(isdigit((unsigned char)c) || c == '.' || c == '-' || c == '+' || c == 'e' || c == 'E')) return 0;
	cmpb	$45, -33(%rbp)	 #, c
	je	.L30	 #,
 # simple_rt.c:90:         if (!(isdigit((unsigned char)c) || c == '.' || c == '-' || c == '+' || c == 'e' || c == 'E')) return 0;
	cmpb	$43, -33(%rbp)	 #, c
	je	.L30	 #,
 # simple_rt.c:90:         if (!(isdigit((unsigned char)c) || c == '.' || c == '-' || c == '+' || c == 'e' || c == 'E')) return 0;
	cmpb	$101, -33(%rbp)	 #, c
	je	.L30	 #,
 # simple_rt.c:90:         if (!(isdigit((unsigned char)c) || c == '.' || c == '-' || c == '+' || c == 'e' || c == 'E')) return 0;
	cmpb	$69, -33(%rbp)	 #, c
	je	.L30	 #,
 # simple_rt.c:90:         if (!(isdigit((unsigned char)c) || c == '.' || c == '-' || c == '+' || c == 'e' || c == 'E')) return 0;
	movl	$0, %eax	 #, _26
 # simple_rt.c:90:         if (!(isdigit((unsigned char)c) || c == '.' || c == '-' || c == '+' || c == 'e' || c == 'E')) return 0;
	jmp	.L34	 #
.L30:
 # simple_rt.c:88:     for (size_t i = 0; i < length; ++i) {
	addq	$1, -16(%rbp)	 #, i
.L29:
 # simple_rt.c:88:     for (size_t i = 0; i < length; ++i) {
	movq	-16(%rbp), %rax	 # i, tmp124
	cmpq	-8(%rbp), %rax	 # length, tmp124
	jb	.L31	 #,
 # simple_rt.c:92:     char* tail = NULL;
	movq	$0, -48(%rbp)	 #, tail
 # simple_rt.c:93:     errno = 0;
	movq	__imp__errno(%rip), %rax	 #, tmp125
	call	*%rax	 # tmp125
 # simple_rt.c:93:     errno = 0;
	movl	$0, (%rax)	 #, *_18
 # simple_rt.c:94:     const double value = strtod(body, &tail);
	leaq	-48(%rbp), %rdx	 #, tmp126
	movq	-24(%rbp), %rax	 # body, tmp127
	movq	%rax, %rcx	 # tmp127,
	call	strtod	 #
	movq	%xmm0, %rax	 #, tmp128
	movq	%rax, -32(%rbp)	 # tmp128, value
 # simple_rt.c:95:     if (tail != body + length || errno == ERANGE) return 0;
	movq	-24(%rbp), %rdx	 # body, tmp129
	movq	-8(%rbp), %rax	 # length, tmp130
	addq	%rax, %rdx	 # tmp130, _19
 # simple_rt.c:95:     if (tail != body + length || errno == ERANGE) return 0;
	movq	-48(%rbp), %rax	 # tail, tail.19_20
 # simple_rt.c:95:     if (tail != body + length || errno == ERANGE) return 0;
	cmpq	%rax, %rdx	 # tail.19_20, _19
	jne	.L32	 #,
 # simple_rt.c:95:     if (tail != body + length || errno == ERANGE) return 0;
	movq	__imp__errno(%rip), %rax	 #, tmp131
	call	*%rax	 # tmp131
 # simple_rt.c:95:     if (tail != body + length || errno == ERANGE) return 0;
	movl	(%rax), %eax	 # *_21, _22
 # simple_rt.c:95:     if (tail != body + length || errno == ERANGE) return 0;
	cmpl	$34, %eax	 #, _22
	jne	.L33	 #,
.L32:
 # simple_rt.c:95:     if (tail != body + length || errno == ERANGE) return 0;
	movl	$0, %eax	 #, _26
 # simple_rt.c:95:     if (tail != body + length || errno == ERANGE) return 0;
	jmp	.L34	 #
.L33:
 # simple_rt.c:96:     *out = value;
	movq	24(%rbp), %rax	 # out, tmp132
	movsd	-32(%rbp), %xmm0	 # value, tmp133
	movsd	%xmm0, (%rax)	 # tmp133, *out_45(D)
 # simple_rt.c:97:     return 1;
	movl	$1, %eax	 #, _26
.L34:
 # simple_rt.c:98: }
	addq	$80, %rsp	 #,
	popq	%rbp	 #
	ret	
	.seh_endproc
	.section .rdata,"dr"
.LC4:
	.ascii "True\0"
.LC5:
	.ascii "False\0"
.LC6:
	.ascii "NaN\0"
.LC8:
	.ascii "-Infinity\0"
.LC9:
	.ascii "Infinity\0"
.LC12:
	.ascii "%.0f\0"
.LC13:
	.ascii "-0\0"
.LC14:
	.ascii "%.12g\0"
	.text
	.def	to_text;	.scl	3;	.type	32;	.endef
	.seh_proc	to_text
to_text:
	pushq	%rbp	 #
	.seh_pushreg	%rbp
	movq	%rsp, %rbp	 #,
	.seh_setframe	%rbp, 0
	subq	$48, %rsp	 #,
	.seh_stackalloc	48
	.seh_endprologue
	movq	%rcx, 16(%rbp)	 # v, v
 # simple_rt.c:101:     switch (v->tag) {
	movq	16(%rbp), %rax	 # v, tmp91
	movq	(%rax), %rax	 # v_15(D)->tag, _1
 # simple_rt.c:101:     switch (v->tag) {
	cmpq	$2, %rax	 #, _1
	je	.L36	 #,
	cmpq	$3, %rax	 #, _1
	je	.L37	 #,
 # simple_rt.c:104:         default: break;
	nop	
 # simple_rt.c:106:     const double number = v->u.d;
	movq	16(%rbp), %rax	 # v, tmp94
	movsd	8(%rax), %xmm0	 # v_15(D)->u.d, tmp95
	movsd	%xmm0, -8(%rbp)	 # tmp95, number
 # simple_rt.c:107:     if (isnan(number)) return "NaN";
	movq	-8(%rbp), %rax	 # number, tmp96
	movq	%rax, %xmm0	 # tmp96,
	call	__isnan	 #
 # simple_rt.c:107:     if (isnan(number)) return "NaN";
	testl	%eax, %eax	 # _3
	je	.L42	 #,
	jmp	.L56	 #
.L36:
 # simple_rt.c:102:         case SV_STR: return v->u.s;
	movq	16(%rbp), %rax	 # v, tmp92
	movq	8(%rax), %rax	 # v_15(D)->u.s, iftmp.20_9
	jmp	.L39	 #
.L37:
 # simple_rt.c:103:         case SV_BOOL: return v->u.b ? "True" : "False";
	movq	16(%rbp), %rax	 # v, tmp93
	movq	8(%rax), %rax	 # v_15(D)->u.b, _2
 # simple_rt.c:103:         case SV_BOOL: return v->u.b ? "True" : "False";
	testq	%rax, %rax	 # _2
	je	.L40	 #,
 # simple_rt.c:103:         case SV_BOOL: return v->u.b ? "True" : "False";
	leaq	.LC4(%rip), %rax	 #, iftmp.20_9
 # simple_rt.c:103:         case SV_BOOL: return v->u.b ? "True" : "False";
	jmp	.L39	 #
.L40:
 # simple_rt.c:103:         case SV_BOOL: return v->u.b ? "True" : "False";
	leaq	.LC5(%rip), %rax	 #, iftmp.20_9
 # simple_rt.c:103:         case SV_BOOL: return v->u.b ? "True" : "False";
	jmp	.L39	 #
.L56:
 # simple_rt.c:107:     if (isnan(number)) return "NaN";
	leaq	.LC6(%rip), %rax	 #, iftmp.20_9
 # simple_rt.c:107:     if (isnan(number)) return "NaN";
	jmp	.L39	 #
.L42:
 # simple_rt.c:108:     if (isinf(number)) return number < 0 ? "-Infinity" : "Infinity";
	movq	-8(%rbp), %rax	 # number, tmp97
	movq	%rax, %xmm0	 # tmp97,
	call	__fpclassify	 #
 # simple_rt.c:108:     if (isinf(number)) return number < 0 ? "-Infinity" : "Infinity";
	cmpl	$1280, %eax	 #, _4
	jne	.L43	 #,
 # simple_rt.c:108:     if (isinf(number)) return number < 0 ? "-Infinity" : "Infinity";
	pxor	%xmm0, %xmm0	 # tmp98
	comisd	-8(%rbp), %xmm0	 # number, tmp98
	jbe	.L57	 #,
 # simple_rt.c:108:     if (isinf(number)) return number < 0 ? "-Infinity" : "Infinity";
	leaq	.LC8(%rip), %rax	 #, iftmp.20_9
 # simple_rt.c:108:     if (isinf(number)) return number < 0 ? "-Infinity" : "Infinity";
	jmp	.L39	 #
.L57:
 # simple_rt.c:108:     if (isinf(number)) return number < 0 ? "-Infinity" : "Infinity";
	leaq	.LC9(%rip), %rax	 #, iftmp.20_9
 # simple_rt.c:108:     if (isinf(number)) return number < 0 ? "-Infinity" : "Infinity";
	jmp	.L39	 #
.L43:
 # simple_rt.c:109:     char* buffer = (char*)arena_alloc(48);
	movl	$48, %ecx	 #,
	call	arena_alloc	 #
	movq	%rax, -16(%rbp)	 # tmp99, buffer
 # simple_rt.c:110:     if (number == floor(number) && fabs(number) < 1e15) {
	movq	-8(%rbp), %rax	 # number, tmp100
	movq	%rax, %xmm0	 # tmp100,
	call	floor	 #
	movq	%xmm0, %rax	 #, _5
 # simple_rt.c:110:     if (number == floor(number) && fabs(number) < 1e15) {
	movq	%rax, %xmm2	 # _5, _5
	ucomisd	-8(%rbp), %xmm2	 # number, _5
	jp	.L47	 #,
	movq	%rax, %xmm4	 # _5, _5
	ucomisd	-8(%rbp), %xmm4	 # number, _5
	jne	.L47	 #,
 # simple_rt.c:110:     if (number == floor(number) && fabs(number) < 1e15) {
	movsd	-8(%rbp), %xmm0	 # number, tmp101
	movq	.LC10(%rip), %xmm1	 #, tmp102
	andpd	%xmm0, %xmm1	 # tmp101, _6
 # simple_rt.c:110:     if (number == floor(number) && fabs(number) < 1e15) {
	movsd	.LC11(%rip), %xmm0	 #, tmp103
	comisd	%xmm1, %xmm0	 # _6, tmp103
	jbe	.L47	 #,
 # simple_rt.c:111:         snprintf(buffer, 48, "%.0f", number);
	movsd	-8(%rbp), %xmm0	 # number, tmp104
	movq	-8(%rbp), %rdx	 # number, tmp105
	movq	-16(%rbp), %rax	 # buffer, tmp106
	movapd	%xmm0, %xmm3	 # tmp104,
	movq	%rdx, %r9	 # tmp105,
	leaq	.LC12(%rip), %r8	 #,
	movl	$48, %edx	 #,
	movq	%rax, %rcx	 # tmp106,
	call	snprintf	 #
 # simple_rt.c:112:         if (strcmp(buffer, "-0") == 0) strcpy(buffer, "0");
	movq	-16(%rbp), %rax	 # buffer, tmp107
	leaq	.LC13(%rip), %rdx	 #, tmp108
	movq	%rax, %rcx	 # tmp107,
	call	strcmp	 #
 # simple_rt.c:112:         if (strcmp(buffer, "-0") == 0) strcpy(buffer, "0");
	testl	%eax, %eax	 # _7
	jne	.L51	 #,
 # simple_rt.c:112:         if (strcmp(buffer, "-0") == 0) strcpy(buffer, "0");
	movq	-16(%rbp), %rax	 # buffer, tmp109
	movw	$48, (%rax)	 #, MEM <char[1:2]> [(void *)buffer_24]
 # simple_rt.c:112:         if (strcmp(buffer, "-0") == 0) strcpy(buffer, "0");
	jmp	.L51	 #
.L47:
 # simple_rt.c:114:         snprintf(buffer, 48, "%.12g", number);
	movsd	-8(%rbp), %xmm0	 # number, tmp110
	movq	-8(%rbp), %rdx	 # number, tmp111
	movq	-16(%rbp), %rax	 # buffer, tmp112
	movapd	%xmm0, %xmm3	 # tmp110,
	movq	%rdx, %r9	 # tmp111,
	leaq	.LC14(%rip), %r8	 #,
	movl	$48, %edx	 #,
	movq	%rax, %rcx	 # tmp112,
	call	snprintf	 #
.L51:
 # simple_rt.c:116:     return buffer;
	movq	-16(%rbp), %rax	 # buffer, iftmp.20_9
.L39:
 # simple_rt.c:117: }
	addq	$48, %rsp	 #,
	popq	%rbp	 #
	ret	
	.seh_endproc
	.section .rdata,"dr"
.LC15:
	.ascii "'%s' is not a number\0"
	.align 8
.LC16:
	.ascii "a True/False value is not a number\0"
	.text
	.def	number_of;	.scl	3;	.type	32;	.endef
	.seh_proc	number_of
number_of:
	pushq	%rbp	 #
	.seh_pushreg	%rbp
	movq	%rsp, %rbp	 #,
	.seh_setframe	%rbp, 0
	subq	$48, %rsp	 #,
	.seh_stackalloc	48
	.seh_endprologue
	movq	%rcx, 16(%rbp)	 # v, v
	movq	%rdx, 24(%rbp)	 # at, at
	movl	%r8d, 32(%rbp)	 # which, which
 # simple_rt.c:120:     if (v->tag == SV_NUM) return v->u.d;
	movq	16(%rbp), %rax	 # v, tmp89
	movq	(%rax), %rax	 # v_10(D)->tag, _1
 # simple_rt.c:120:     if (v->tag == SV_NUM) return v->u.d;
	cmpq	$1, %rax	 #, _1
	jne	.L59	 #,
 # simple_rt.c:120:     if (v->tag == SV_NUM) return v->u.d;
	movq	16(%rbp), %rax	 # v, tmp90
	movsd	8(%rax), %xmm0	 # v_10(D)->u.d, _6
 # simple_rt.c:120:     if (v->tag == SV_NUM) return v->u.d;
	jmp	.L60	 #
.L59:
 # simple_rt.c:121:     if (v->tag == SV_STR) {
	movq	16(%rbp), %rax	 # v, tmp91
	movq	(%rax), %rax	 # v_10(D)->tag, _2
 # simple_rt.c:121:     if (v->tag == SV_STR) {
	cmpq	$2, %rax	 #, _2
	jne	.L61	 #,
 # simple_rt.c:122:         double parsed = 0;
	pxor	%xmm0, %xmm0	 # tmp92
	movsd	%xmm0, -8(%rbp)	 # tmp92, parsed
 # simple_rt.c:123:         if (parse_number(v->u.s, &parsed)) return parsed;
	movq	16(%rbp), %rax	 # v, tmp93
	movq	8(%rax), %rax	 # v_10(D)->u.s, _3
 # simple_rt.c:123:         if (parse_number(v->u.s, &parsed)) return parsed;
	leaq	-8(%rbp), %rdx	 #, tmp94
	movq	%rax, %rcx	 # _3,
	call	parse_number	 #
 # simple_rt.c:123:         if (parse_number(v->u.s, &parsed)) return parsed;
	testl	%eax, %eax	 # _4
	je	.L62	 #,
 # simple_rt.c:123:         if (parse_number(v->u.s, &parsed)) return parsed;
	movsd	-8(%rbp), %xmm0	 # parsed, _6
 # simple_rt.c:123:         if (parse_number(v->u.s, &parsed)) return parsed;
	jmp	.L60	 #
.L62:
 # simple_rt.c:124:         fail(at, which, "'%s' is not a number", v->u.s);
	movq	16(%rbp), %rax	 # v, tmp95
	movq	8(%rax), %rcx	 # v_10(D)->u.s, _5
 # simple_rt.c:124:         fail(at, which, "'%s' is not a number", v->u.s);
	movl	32(%rbp), %edx	 # which, tmp96
	movq	24(%rbp), %rax	 # at, tmp97
	movq	%rcx, %r9	 # _5,
	leaq	.LC15(%rip), %r8	 #,
	movq	%rax, %rcx	 # tmp97,
	call	fail	 #
.L61:
 # simple_rt.c:126:     fail(at, which, "a True/False value is not a number", NULL);
	movl	32(%rbp), %edx	 # which, tmp98
	movq	24(%rbp), %rax	 # at, tmp99
	movl	$0, %r9d	 #,
	leaq	.LC16(%rip), %r8	 #,
	movq	%rax, %rcx	 # tmp99,
	call	fail	 #
 # simple_rt.c:127:     return 0;
	pxor	%xmm0, %xmm0	 # _6
.L60:
 # simple_rt.c:128: }
	movq	%xmm0, %rax	 # _6, <retval>
	movq	%rax, %xmm0	 # <retval>,
	addq	$48, %rsp	 #,
	popq	%rbp	 #
	ret	
	.seh_endproc
	.def	as_number;	.scl	3;	.type	32;	.endef
	.seh_proc	as_number
as_number:
	pushq	%rbp	 #
	.seh_pushreg	%rbp
	movq	%rsp, %rbp	 #,
	.seh_setframe	%rbp, 0
	subq	$32, %rsp	 #,
	.seh_stackalloc	32
	.seh_endprologue
	movq	%rcx, 16(%rbp)	 # v, v
	movq	%rdx, 24(%rbp)	 # out, out
 # simple_rt.c:131:     if (v->tag == SV_NUM) { *out = v->u.d; return 1; }
	movq	16(%rbp), %rax	 # v, tmp88
	movq	(%rax), %rax	 # v_8(D)->tag, _1
 # simple_rt.c:131:     if (v->tag == SV_NUM) { *out = v->u.d; return 1; }
	cmpq	$1, %rax	 #, _1
	jne	.L65	 #,
 # simple_rt.c:131:     if (v->tag == SV_NUM) { *out = v->u.d; return 1; }
	movq	16(%rbp), %rax	 # v, tmp89
	movsd	8(%rax), %xmm0	 # v_8(D)->u.d, _2
 # simple_rt.c:131:     if (v->tag == SV_NUM) { *out = v->u.d; return 1; }
	movq	24(%rbp), %rax	 # out, tmp90
	movsd	%xmm0, (%rax)	 # _2, *out_10(D)
 # simple_rt.c:131:     if (v->tag == SV_NUM) { *out = v->u.d; return 1; }
	movl	$1, %eax	 #, _5
 # simple_rt.c:131:     if (v->tag == SV_NUM) { *out = v->u.d; return 1; }
	jmp	.L66	 #
.L65:
 # simple_rt.c:132:     if (v->tag == SV_STR) return parse_number(v->u.s, out);
	movq	16(%rbp), %rax	 # v, tmp91
	movq	(%rax), %rax	 # v_8(D)->tag, _3
 # simple_rt.c:132:     if (v->tag == SV_STR) return parse_number(v->u.s, out);
	cmpq	$2, %rax	 #, _3
	jne	.L67	 #,
 # simple_rt.c:132:     if (v->tag == SV_STR) return parse_number(v->u.s, out);
	movq	16(%rbp), %rax	 # v, tmp92
	movq	8(%rax), %rax	 # v_8(D)->u.s, _4
 # simple_rt.c:132:     if (v->tag == SV_STR) return parse_number(v->u.s, out);
	movq	24(%rbp), %rdx	 # out, tmp93
	movq	%rax, %rcx	 # _4,
	call	parse_number	 #
 # simple_rt.c:132:     if (v->tag == SV_STR) return parse_number(v->u.s, out);
	jmp	.L66	 #
.L67:
 # simple_rt.c:133:     return 0;
	movl	$0, %eax	 #, _5
.L66:
 # simple_rt.c:134: }
	addq	$32, %rsp	 #,
	popq	%rbp	 #
	ret	
	.seh_endproc
	.section .rdata,"dr"
	.align 8
.LC17:
	.ascii "%s:%d:%d: runtime error: variable '%s' has no value\12\0"
	.text
	.globl	sv_need
	.def	sv_need;	.scl	2;	.type	32;	.endef
	.seh_proc	sv_need
sv_need:
	pushq	%rbp	 #
	.seh_pushreg	%rbp
	pushq	%rdi	 #
	.seh_pushreg	%rdi
	pushq	%rsi	 #
	.seh_pushreg	%rsi
	pushq	%rbx	 #
	.seh_pushreg	%rbx
	subq	$56, %rsp	 #,
	.seh_stackalloc	56
	leaq	48(%rsp), %rbp	 #,
	.seh_setframe	%rbp, 48
	.seh_endprologue
	movq	%rcx, 48(%rbp)	 # var, var
	movq	%rdx, 56(%rbp)	 # at, at
	movq	%r8, 64(%rbp)	 # name, name
 # simple_rt.c:139:     if (var->tag == SV_UNDEF) {
	movq	48(%rbp), %rax	 # var, tmp88
	movq	(%rax), %rax	 # var_8(D)->tag, _1
 # simple_rt.c:139:     if (var->tag == SV_UNDEF) {
	testq	%rax, %rax	 # _1
	jne	.L70	 #,
 # simple_rt.c:140:         fflush(stdout);
	movl	$1, %ecx	 #,
	movq	__imp___acrt_iob_func(%rip), %rax	 #, tmp89
	call	*%rax	 # tmp89
 # simple_rt.c:140:         fflush(stdout);
	movq	%rax, %rcx	 # _2,
	call	fflush	 #
 # simple_rt.c:142:                 (int)at->pos[0][1], name);
	movq	56(%rbp), %rax	 # at, tmp90
	movl	4(%rax), %ebx	 # at_11(D)->pos[0][1], _3
 # simple_rt.c:141:         fprintf(stderr, "%s:%d:%d: runtime error: variable '%s' has no value\n", g_file, (int)at->pos[0][0],
	movq	56(%rbp), %rax	 # at, tmp91
	movl	(%rax), %edi	 # at_11(D)->pos[0][0], _4
 # simple_rt.c:141:         fprintf(stderr, "%s:%d:%d: runtime error: variable '%s' has no value\n", g_file, (int)at->pos[0][0],
	movq	g_file(%rip), %rsi	 # g_file, g_file.23_5
	movl	$2, %ecx	 #,
	movq	__imp___acrt_iob_func(%rip), %rax	 #, tmp92
	call	*%rax	 # tmp92
	movq	%rax, %rcx	 #, _6
 # simple_rt.c:141:         fprintf(stderr, "%s:%d:%d: runtime error: variable '%s' has no value\n", g_file, (int)at->pos[0][0],
	movq	64(%rbp), %rax	 # name, tmp93
	movq	%rax, 40(%rsp)	 # tmp93,
	movl	%ebx, 32(%rsp)	 # _3,
	movl	%edi, %r9d	 # _4,
	movq	%rsi, %r8	 # g_file.23_5,
	leaq	.LC17(%rip), %rax	 #, tmp94
	movq	%rax, %rdx	 # tmp94,
	call	fprintf	 #
 # simple_rt.c:143:         exit(1);
	movl	$1, %ecx	 #,
	call	exit	 #
.L70:
 # simple_rt.c:145: }
	nop	
	addq	$56, %rsp	 #,
	popq	%rbx	 #
	popq	%rsi	 #
	popq	%rdi	 #
	popq	%rbp	 #
	ret	
	.seh_endproc
	.def	set_variable;	.scl	3;	.type	32;	.endef
	.seh_proc	set_variable
set_variable:
	pushq	%rbp	 #
	.seh_pushreg	%rbp
	movq	%rsp, %rbp	 #,
	.seh_setframe	%rbp, 0
	subq	$64, %rsp	 #,
	.seh_stackalloc	64
	.seh_endprologue
	movq	%rcx, 16(%rbp)	 # var, var
	movq	%rdx, 24(%rbp)	 # src, src
 # simple_rt.c:148:     Value copy = *src;
	movq	24(%rbp), %rax	 # src, tmp90
	movq	8(%rax), %rdx	 # *src_12(D),
	movq	(%rax), %rax	 # *src_12(D), tmp91
	movq	%rax, -32(%rbp)	 # tmp91, copy
	movq	%rdx, -24(%rbp)	 #, copy
 # simple_rt.c:149:     if (src->tag == SV_STR) {
	movq	24(%rbp), %rax	 # src, tmp92
	movq	(%rax), %rax	 # src_12(D)->tag, _1
 # simple_rt.c:149:     if (src->tag == SV_STR) {
	cmpq	$2, %rax	 #, _1
	jne	.L72	 #,
 # simple_rt.c:150:         const size_t length = strlen(src->u.s);
	movq	24(%rbp), %rax	 # src, tmp93
	movq	8(%rax), %rax	 # src_12(D)->u.s, _2
 # simple_rt.c:150:         const size_t length = strlen(src->u.s);
	movq	%rax, %rcx	 # _2,
	call	strlen	 #
	movq	%rax, -8(%rbp)	 # tmp94, length
 # simple_rt.c:151:         char* own = (char*)malloc(length + 1);
	movq	-8(%rbp), %rax	 # length, tmp95
	addq	$1, %rax	 #, _3
	movq	%rax, %rcx	 # _3,
	call	malloc	 #
	movq	%rax, -16(%rbp)	 # tmp96, own
 # simple_rt.c:152:         if (!own) { fputs("out of memory\n", stderr); exit(2); }
	cmpq	$0, -16(%rbp)	 #, own
	jne	.L73	 #,
 # simple_rt.c:152:         if (!own) { fputs("out of memory\n", stderr); exit(2); }
	movl	$2, %ecx	 #,
	movq	__imp___acrt_iob_func(%rip), %rax	 #, tmp97
	call	*%rax	 # tmp97
	movq	%rax, %r9	 # _4,
	movl	$14, %r8d	 #,
	movl	$1, %edx	 #,
	leaq	.LC1(%rip), %rax	 #, tmp98
	movq	%rax, %rcx	 # tmp98,
	call	fwrite	 #
 # simple_rt.c:152:         if (!own) { fputs("out of memory\n", stderr); exit(2); }
	movl	$2, %ecx	 #,
	call	exit	 #
.L73:
 # simple_rt.c:153:         memcpy(own, src->u.s, length + 1);
	movq	-8(%rbp), %rax	 # length, tmp99
	leaq	1(%rax), %rcx	 #, _5
 # simple_rt.c:153:         memcpy(own, src->u.s, length + 1);
	movq	24(%rbp), %rax	 # src, tmp100
	movq	8(%rax), %rdx	 # src_12(D)->u.s, _6
 # simple_rt.c:153:         memcpy(own, src->u.s, length + 1);
	movq	-16(%rbp), %rax	 # own, tmp101
	movq	%rcx, %r8	 # _5,
	movq	%rax, %rcx	 # tmp101,
	call	memcpy	 #
 # simple_rt.c:154:         copy.u.s = own;
	movq	-16(%rbp), %rax	 # own, tmp102
	movq	%rax, -24(%rbp)	 # tmp102, copy.u.s
.L72:
 # simple_rt.c:156:     if (var->tag == SV_STR) free((void*)var->u.s);  /* after the copy: src may be the same string */
	movq	16(%rbp), %rax	 # var, tmp103
	movq	(%rax), %rax	 # var_22(D)->tag, _7
 # simple_rt.c:156:     if (var->tag == SV_STR) free((void*)var->u.s);  /* after the copy: src may be the same string */
	cmpq	$2, %rax	 #, _7
	jne	.L74	 #,
 # simple_rt.c:156:     if (var->tag == SV_STR) free((void*)var->u.s);  /* after the copy: src may be the same string */
	movq	16(%rbp), %rax	 # var, tmp104
	movq	8(%rax), %rax	 # var_22(D)->u.s, _8
 # simple_rt.c:156:     if (var->tag == SV_STR) free((void*)var->u.s);  /* after the copy: src may be the same string */
	movq	%rax, %rcx	 # _8,
	call	free	 #
.L74:
 # simple_rt.c:157:     *var = copy;
	movq	16(%rbp), %rcx	 # var, tmp105
	movq	-32(%rbp), %rax	 # copy, tmp106
	movq	-24(%rbp), %rdx	 # copy,
	movq	%rax, (%rcx)	 # tmp106, *var_22(D)
	movq	%rdx, 8(%rcx)	 #, *var_22(D)
 # simple_rt.c:158: }
	nop	
	addq	$64, %rsp	 #,
	popq	%rbp	 #
	ret	
	.seh_endproc
	.globl	sv_assign
	.def	sv_assign;	.scl	2;	.type	32;	.endef
	.seh_proc	sv_assign
sv_assign:
	pushq	%rbp	 #
	.seh_pushreg	%rbp
	movq	%rsp, %rbp	 #,
	.seh_setframe	%rbp, 0
	subq	$32, %rsp	 #,
	.seh_stackalloc	32
	.seh_endprologue
	movq	%rcx, 16(%rbp)	 # var, var
	movq	%rdx, 24(%rbp)	 # src, src
 # simple_rt.c:160: void sv_assign(Value* var, const Value* src) { set_variable(var, src); }
	movq	24(%rbp), %rdx	 # src, tmp82
	movq	16(%rbp), %rax	 # var, tmp83
	movq	%rax, %rcx	 # tmp83,
	call	set_variable	 #
 # simple_rt.c:160: void sv_assign(Value* var, const Value* src) { set_variable(var, src); }
	nop	
	addq	$32, %rsp	 #,
	popq	%rbp	 #
	ret	
	.seh_endproc
	.globl	sv_display
	.def	sv_display;	.scl	2;	.type	32;	.endef
	.seh_proc	sv_display
sv_display:
	pushq	%rbp	 #
	.seh_pushreg	%rbp
	pushq	%rbx	 #
	.seh_pushreg	%rbx
	subq	$40, %rsp	 #,
	.seh_stackalloc	40
	leaq	32(%rsp), %rbp	 #,
	.seh_setframe	%rbp, 32
	.seh_endprologue
	movq	%rcx, 32(%rbp)	 # v, v
 # simple_rt.c:163:     fputs(to_text(v), stdout);
	movl	$1, %ecx	 #,
	movq	__imp___acrt_iob_func(%rip), %rax	 #, tmp85
	call	*%rax	 # tmp85
	movq	%rax, %rbx	 #, _1
 # simple_rt.c:163:     fputs(to_text(v), stdout);
	movq	32(%rbp), %rax	 # v, tmp86
	movq	%rax, %rcx	 # tmp86,
	call	to_text	 #
 # simple_rt.c:163:     fputs(to_text(v), stdout);
	movq	%rbx, %rdx	 # _1,
	movq	%rax, %rcx	 # _2,
	call	fputs	 #
 # simple_rt.c:164:     fputc('\n', stdout);
	movl	$1, %ecx	 #,
	movq	__imp___acrt_iob_func(%rip), %rax	 #, tmp87
	call	*%rax	 # tmp87
 # simple_rt.c:164:     fputc('\n', stdout);
	movq	%rax, %rdx	 # _3,
	movl	$10, %ecx	 #,
	call	fputc	 #
 # simple_rt.c:165: }
	nop	
	addq	$40, %rsp	 #,
	popq	%rbx	 #
	popq	%rbp	 #
	ret	
	.seh_endproc
	.section .rdata,"dr"
.LC18:
	.ascii "no more input to read\0"
	.text
	.globl	sv_read
	.def	sv_read;	.scl	2;	.type	32;	.endef
	.seh_proc	sv_read
sv_read:
	pushq	%rbp	 #
	.seh_pushreg	%rbp
	movq	%rsp, %rbp	 #,
	.seh_setframe	%rbp, 0
	subq	$112, %rsp	 #,
	.seh_stackalloc	112
	.seh_endprologue
	movq	%rcx, 16(%rbp)	 # var, var
	movq	%rdx, 24(%rbp)	 # at, at
 # simple_rt.c:168:     fflush(stdout);
	movl	$1, %ecx	 #,
	movq	__imp___acrt_iob_func(%rip), %rax	 #, tmp95
	call	*%rax	 # tmp95
 # simple_rt.c:168:     fflush(stdout);
	movq	%rax, %rcx	 # _1,
	call	fflush	 #
 # simple_rt.c:169:     size_t length = 0, capacity = 64;
	movq	$0, -8(%rbp)	 #, length
 # simple_rt.c:169:     size_t length = 0, capacity = 64;
	movq	$64, -16(%rbp)	 #, capacity
 # simple_rt.c:170:     char* line = (char*)arena_alloc(capacity);
	movq	-16(%rbp), %rax	 # capacity, tmp96
	movq	%rax, %rcx	 # tmp96,
	call	arena_alloc	 #
	movq	%rax, -24(%rbp)	 # tmp97, line
 # simple_rt.c:172:     while ((c = fgetc(stdin)) != EOF && c != '\n') {
	jmp	.L78	 #
.L81:
 # simple_rt.c:173:         if (length + 1 >= capacity) {
	movq	-8(%rbp), %rax	 # length, tmp98
	addq	$1, %rax	 #, _2
 # simple_rt.c:173:         if (length + 1 >= capacity) {
	cmpq	-16(%rbp), %rax	 # capacity, _2
	jb	.L79	 #,
 # simple_rt.c:174:             char* bigger = (char*)arena_alloc(capacity * 2);
	movq	-16(%rbp), %rax	 # capacity, tmp99
	addq	%rax, %rax	 # _3
	movq	%rax, %rcx	 # _3,
	call	arena_alloc	 #
	movq	%rax, -40(%rbp)	 # tmp100, bigger
 # simple_rt.c:175:             memcpy(bigger, line, length);
	movq	-8(%rbp), %rcx	 # length, tmp101
	movq	-24(%rbp), %rdx	 # line, tmp102
	movq	-40(%rbp), %rax	 # bigger, tmp103
	movq	%rcx, %r8	 # tmp101,
	movq	%rax, %rcx	 # tmp103,
	call	memcpy	 #
 # simple_rt.c:176:             line = bigger;
	movq	-40(%rbp), %rax	 # bigger, tmp104
	movq	%rax, -24(%rbp)	 # tmp104, line
 # simple_rt.c:177:             capacity *= 2;
	salq	-16(%rbp)	 # capacity
.L79:
 # simple_rt.c:179:         line[length++] = (char)c;
	movq	-8(%rbp), %rax	 # length, length.24_4
	leaq	1(%rax), %rdx	 #, tmp105
	movq	%rdx, -8(%rbp)	 # tmp105, length
 # simple_rt.c:179:         line[length++] = (char)c;
	movq	-24(%rbp), %rdx	 # line, tmp106
	addq	%rdx, %rax	 # tmp106, _5
 # simple_rt.c:179:         line[length++] = (char)c;
	movl	-28(%rbp), %edx	 # c, tmp107
 # simple_rt.c:179:         line[length++] = (char)c;
	movb	%dl, (%rax)	 # _6, *_5
.L78:
 # simple_rt.c:172:     while ((c = fgetc(stdin)) != EOF && c != '\n') {
	movl	$0, %ecx	 #,
	movq	__imp___acrt_iob_func(%rip), %rax	 #, tmp108
	call	*%rax	 # tmp108
 # simple_rt.c:172:     while ((c = fgetc(stdin)) != EOF && c != '\n') {
	movq	%rax, %rcx	 # _7,
	call	fgetc	 #
	movl	%eax, -28(%rbp)	 # tmp109, c
 # simple_rt.c:172:     while ((c = fgetc(stdin)) != EOF && c != '\n') {
	cmpl	$-1, -28(%rbp)	 #, c
	je	.L80	 #,
 # simple_rt.c:172:     while ((c = fgetc(stdin)) != EOF && c != '\n') {
	cmpl	$10, -28(%rbp)	 #, c
	jne	.L81	 #,
.L80:
 # simple_rt.c:181:     if (c == EOF && length == 0) fail(at, 0, "no more input to read", NULL);
	cmpl	$-1, -28(%rbp)	 #, c
	jne	.L82	 #,
 # simple_rt.c:181:     if (c == EOF && length == 0) fail(at, 0, "no more input to read", NULL);
	cmpq	$0, -8(%rbp)	 #, length
	jne	.L82	 #,
 # simple_rt.c:181:     if (c == EOF && length == 0) fail(at, 0, "no more input to read", NULL);
	movq	24(%rbp), %rax	 # at, tmp110
	movl	$0, %r9d	 #,
	leaq	.LC18(%rip), %r8	 #,
	movl	$0, %edx	 #,
	movq	%rax, %rcx	 # tmp110,
	call	fail	 #
.L82:
 # simple_rt.c:182:     if (length > 0 && line[length - 1] == '\r') --length;
	cmpq	$0, -8(%rbp)	 #, length
	je	.L83	 #,
 # simple_rt.c:182:     if (length > 0 && line[length - 1] == '\r') --length;
	movq	-8(%rbp), %rax	 # length, tmp111
	leaq	-1(%rax), %rdx	 #, _8
	movq	-24(%rbp), %rax	 # line, tmp112
	addq	%rdx, %rax	 # _8, _9
	movzbl	(%rax), %eax	 # *_9, _10
 # simple_rt.c:182:     if (length > 0 && line[length - 1] == '\r') --length;
	cmpb	$13, %al	 #, _10
	jne	.L83	 #,
 # simple_rt.c:182:     if (length > 0 && line[length - 1] == '\r') --length;
	subq	$1, -8(%rbp)	 #, length
.L83:
 # simple_rt.c:183:     line[length] = 0;
	movq	-24(%rbp), %rdx	 # line, tmp113
	movq	-8(%rbp), %rax	 # length, tmp114
	addq	%rdx, %rax	 # tmp113, _11
 # simple_rt.c:183:     line[length] = 0;
	movb	$0, (%rax)	 #, *_11
 # simple_rt.c:185:     double number = 0;
	pxor	%xmm0, %xmm0	 # tmp115
	movsd	%xmm0, -72(%rbp)	 # tmp115, number
 # simple_rt.c:186:     if (parse_number(line, &number)) {
	leaq	-72(%rbp), %rdx	 #, tmp116
	movq	-24(%rbp), %rax	 # line, tmp117
	movq	%rax, %rcx	 # tmp117,
	call	parse_number	 #
 # simple_rt.c:186:     if (parse_number(line, &number)) {
	testl	%eax, %eax	 # _12
	je	.L84	 #,
 # simple_rt.c:187:         value.tag = SV_NUM;
	movq	$1, -64(%rbp)	 #, value.tag
 # simple_rt.c:188:         value.u.d = number;
	movsd	-72(%rbp), %xmm0	 # number, number.25_13
	movsd	%xmm0, -56(%rbp)	 # number.25_13, value.u.d
	jmp	.L85	 #
.L84:
 # simple_rt.c:190:         value.tag = SV_STR;
	movq	$2, -64(%rbp)	 #, value.tag
 # simple_rt.c:191:         value.u.s = line;
	movq	-24(%rbp), %rax	 # line, tmp118
	movq	%rax, -56(%rbp)	 # tmp118, value.u.s
.L85:
 # simple_rt.c:193:     set_variable(var, &value);
	leaq	-64(%rbp), %rdx	 #, tmp119
	movq	16(%rbp), %rax	 # var, tmp120
	movq	%rax, %rcx	 # tmp120,
	call	set_variable	 #
 # simple_rt.c:194: }
	nop	
	addq	$112, %rsp	 #,
	popq	%rbp	 #
	ret	
	.seh_endproc
	.section .rdata,"dr"
	.align 8
.LC19:
	.ascii "the condition must be a comparison (True or False), not %s\0"
	.text
	.globl	sv_cond
	.def	sv_cond;	.scl	2;	.type	32;	.endef
	.seh_proc	sv_cond
sv_cond:
	pushq	%rbp	 #
	.seh_pushreg	%rbp
	movq	%rsp, %rbp	 #,
	.seh_setframe	%rbp, 0
	subq	$32, %rsp	 #,
	.seh_stackalloc	32
	.seh_endprologue
	movq	%rcx, 16(%rbp)	 # v, v
	movq	%rdx, 24(%rbp)	 # at, at
 # simple_rt.c:197:     if (v->tag == SV_BOOL) return v->u.b != 0;
	movq	16(%rbp), %rax	 # v, tmp88
	movq	(%rax), %rax	 # v_8(D)->tag, _1
 # simple_rt.c:197:     if (v->tag == SV_BOOL) return v->u.b != 0;
	cmpq	$3, %rax	 #, _1
	jne	.L87	 #,
 # simple_rt.c:197:     if (v->tag == SV_BOOL) return v->u.b != 0;
	movq	16(%rbp), %rax	 # v, tmp89
	movq	8(%rax), %rax	 # v_8(D)->u.b, _2
 # simple_rt.c:197:     if (v->tag == SV_BOOL) return v->u.b != 0;
	testq	%rax, %rax	 # _2
	setne	%al	 #, _3
	movzbl	%al, %eax	 # _3, _5
 # simple_rt.c:197:     if (v->tag == SV_BOOL) return v->u.b != 0;
	jmp	.L88	 #
.L87:
 # simple_rt.c:198:     fail(at, 0, "the condition must be a comparison (True or False), not %s", to_text(v));
	movq	16(%rbp), %rax	 # v, tmp90
	movq	%rax, %rcx	 # tmp90,
	call	to_text	 #
	movq	%rax, %rdx	 #, _4
 # simple_rt.c:198:     fail(at, 0, "the condition must be a comparison (True or False), not %s", to_text(v));
	movq	24(%rbp), %rax	 # at, tmp91
	movq	%rdx, %r9	 # _4,
	leaq	.LC19(%rip), %r8	 #,
	movl	$0, %edx	 #,
	movq	%rax, %rcx	 # tmp91,
	call	fail	 #
 # simple_rt.c:199:     return 0;
	movl	$0, %eax	 #, _5
.L88:
 # simple_rt.c:200: }
	addq	$32, %rsp	 #,
	popq	%rbp	 #
	ret	
	.seh_endproc
	.globl	sv_add
	.def	sv_add;	.scl	2;	.type	32;	.endef
	.seh_proc	sv_add
sv_add:
	pushq	%rbp	 #
	.seh_pushreg	%rbp
	movq	%rsp, %rbp	 #,
	.seh_setframe	%rbp, 0
	subq	$48, %rsp	 #,
	.seh_stackalloc	48
	.seh_endprologue
	movq	%rcx, 16(%rbp)	 # dst, dst
	movq	%rdx, 24(%rbp)	 # a, a
	movq	%r8, 32(%rbp)	 # b, b
	movq	%r9, 40(%rbp)	 # at, at
 # simple_rt.c:205:     const double x = number_of(a, at, 0), y = number_of(b, at, 1);
	movq	40(%rbp), %rdx	 # at, tmp83
	movq	24(%rbp), %rax	 # a, tmp84
	movl	$0, %r8d	 #,
	movq	%rax, %rcx	 # tmp84,
	call	number_of	 #
	movq	%xmm0, %rax	 #, tmp85
	movq	%rax, -8(%rbp)	 # tmp85, x
 # simple_rt.c:205:     const double x = number_of(a, at, 0), y = number_of(b, at, 1);
	movq	40(%rbp), %rdx	 # at, tmp86
	movq	32(%rbp), %rax	 # b, tmp87
	movl	$1, %r8d	 #,
	movq	%rax, %rcx	 # tmp87,
	call	number_of	 #
	movq	%xmm0, %rax	 #, tmp88
	movq	%rax, -16(%rbp)	 # tmp88, y
 # simple_rt.c:206:     dst->tag = SV_NUM; dst->u.d = x + y;
	movq	16(%rbp), %rax	 # dst, tmp89
	movq	$1, (%rax)	 #, dst_10(D)->tag
 # simple_rt.c:206:     dst->tag = SV_NUM; dst->u.d = x + y;
	movsd	-8(%rbp), %xmm0	 # x, tmp90
	addsd	-16(%rbp), %xmm0	 # y, _1
 # simple_rt.c:206:     dst->tag = SV_NUM; dst->u.d = x + y;
	movq	16(%rbp), %rax	 # dst, tmp91
	movsd	%xmm0, 8(%rax)	 # _1, dst_10(D)->u.d
 # simple_rt.c:207: }
	nop	
	addq	$48, %rsp	 #,
	popq	%rbp	 #
	ret	
	.seh_endproc
	.globl	sv_sub
	.def	sv_sub;	.scl	2;	.type	32;	.endef
	.seh_proc	sv_sub
sv_sub:
	pushq	%rbp	 #
	.seh_pushreg	%rbp
	movq	%rsp, %rbp	 #,
	.seh_setframe	%rbp, 0
	subq	$48, %rsp	 #,
	.seh_stackalloc	48
	.seh_endprologue
	movq	%rcx, 16(%rbp)	 # dst, dst
	movq	%rdx, 24(%rbp)	 # a, a
	movq	%r8, 32(%rbp)	 # b, b
	movq	%r9, 40(%rbp)	 # at, at
 # simple_rt.c:209:     const double x = number_of(a, at, 0), y = number_of(b, at, 1);
	movq	40(%rbp), %rdx	 # at, tmp83
	movq	24(%rbp), %rax	 # a, tmp84
	movl	$0, %r8d	 #,
	movq	%rax, %rcx	 # tmp84,
	call	number_of	 #
	movq	%xmm0, %rax	 #, tmp85
	movq	%rax, -8(%rbp)	 # tmp85, x
 # simple_rt.c:209:     const double x = number_of(a, at, 0), y = number_of(b, at, 1);
	movq	40(%rbp), %rdx	 # at, tmp86
	movq	32(%rbp), %rax	 # b, tmp87
	movl	$1, %r8d	 #,
	movq	%rax, %rcx	 # tmp87,
	call	number_of	 #
	movq	%xmm0, %rax	 #, tmp88
	movq	%rax, -16(%rbp)	 # tmp88, y
 # simple_rt.c:210:     dst->tag = SV_NUM; dst->u.d = x - y;
	movq	16(%rbp), %rax	 # dst, tmp89
	movq	$1, (%rax)	 #, dst_10(D)->tag
 # simple_rt.c:210:     dst->tag = SV_NUM; dst->u.d = x - y;
	movsd	-8(%rbp), %xmm0	 # x, tmp90
	subsd	-16(%rbp), %xmm0	 # y, _1
 # simple_rt.c:210:     dst->tag = SV_NUM; dst->u.d = x - y;
	movq	16(%rbp), %rax	 # dst, tmp91
	movsd	%xmm0, 8(%rax)	 # _1, dst_10(D)->u.d
 # simple_rt.c:211: }
	nop	
	addq	$48, %rsp	 #,
	popq	%rbp	 #
	ret	
	.seh_endproc
	.globl	sv_mul
	.def	sv_mul;	.scl	2;	.type	32;	.endef
	.seh_proc	sv_mul
sv_mul:
	pushq	%rbp	 #
	.seh_pushreg	%rbp
	movq	%rsp, %rbp	 #,
	.seh_setframe	%rbp, 0
	subq	$48, %rsp	 #,
	.seh_stackalloc	48
	.seh_endprologue
	movq	%rcx, 16(%rbp)	 # dst, dst
	movq	%rdx, 24(%rbp)	 # a, a
	movq	%r8, 32(%rbp)	 # b, b
	movq	%r9, 40(%rbp)	 # at, at
 # simple_rt.c:213:     const double x = number_of(a, at, 0), y = number_of(b, at, 1);
	movq	40(%rbp), %rdx	 # at, tmp83
	movq	24(%rbp), %rax	 # a, tmp84
	movl	$0, %r8d	 #,
	movq	%rax, %rcx	 # tmp84,
	call	number_of	 #
	movq	%xmm0, %rax	 #, tmp85
	movq	%rax, -8(%rbp)	 # tmp85, x
 # simple_rt.c:213:     const double x = number_of(a, at, 0), y = number_of(b, at, 1);
	movq	40(%rbp), %rdx	 # at, tmp86
	movq	32(%rbp), %rax	 # b, tmp87
	movl	$1, %r8d	 #,
	movq	%rax, %rcx	 # tmp87,
	call	number_of	 #
	movq	%xmm0, %rax	 #, tmp88
	movq	%rax, -16(%rbp)	 # tmp88, y
 # simple_rt.c:214:     dst->tag = SV_NUM; dst->u.d = x * y;
	movq	16(%rbp), %rax	 # dst, tmp89
	movq	$1, (%rax)	 #, dst_10(D)->tag
 # simple_rt.c:214:     dst->tag = SV_NUM; dst->u.d = x * y;
	movsd	-8(%rbp), %xmm0	 # x, tmp90
	mulsd	-16(%rbp), %xmm0	 # y, _1
 # simple_rt.c:214:     dst->tag = SV_NUM; dst->u.d = x * y;
	movq	16(%rbp), %rax	 # dst, tmp91
	movsd	%xmm0, 8(%rax)	 # _1, dst_10(D)->u.d
 # simple_rt.c:215: }
	nop	
	addq	$48, %rsp	 #,
	popq	%rbp	 #
	ret	
	.seh_endproc
	.section .rdata,"dr"
.LC20:
	.ascii "division by zero\0"
	.text
	.globl	sv_div
	.def	sv_div;	.scl	2;	.type	32;	.endef
	.seh_proc	sv_div
sv_div:
	pushq	%rbp	 #
	.seh_pushreg	%rbp
	movq	%rsp, %rbp	 #,
	.seh_setframe	%rbp, 0
	subq	$48, %rsp	 #,
	.seh_stackalloc	48
	.seh_endprologue
	movq	%rcx, 16(%rbp)	 # dst, dst
	movq	%rdx, 24(%rbp)	 # a, a
	movq	%r8, 32(%rbp)	 # b, b
	movq	%r9, 40(%rbp)	 # at, at
 # simple_rt.c:217:     const double x = number_of(a, at, 0), y = number_of(b, at, 1);
	movq	40(%rbp), %rdx	 # at, tmp83
	movq	24(%rbp), %rax	 # a, tmp84
	movl	$0, %r8d	 #,
	movq	%rax, %rcx	 # tmp84,
	call	number_of	 #
	movq	%xmm0, %rax	 #, tmp85
	movq	%rax, -8(%rbp)	 # tmp85, x
 # simple_rt.c:217:     const double x = number_of(a, at, 0), y = number_of(b, at, 1);
	movq	40(%rbp), %rdx	 # at, tmp86
	movq	32(%rbp), %rax	 # b, tmp87
	movl	$1, %r8d	 #,
	movq	%rax, %rcx	 # tmp87,
	call	number_of	 #
	movq	%xmm0, %rax	 #, tmp88
	movq	%rax, -16(%rbp)	 # tmp88, y
 # simple_rt.c:218:     if (y == 0) fail(at, 2, "division by zero", NULL);
	pxor	%xmm0, %xmm0	 # tmp89
	ucomisd	-16(%rbp), %xmm0	 # y, tmp89
	jp	.L93	 #,
	pxor	%xmm0, %xmm0	 # tmp90
	ucomisd	-16(%rbp), %xmm0	 # y, tmp90
	jne	.L93	 #,
 # simple_rt.c:218:     if (y == 0) fail(at, 2, "division by zero", NULL);
	movq	40(%rbp), %rax	 # at, tmp91
	movl	$0, %r9d	 #,
	leaq	.LC20(%rip), %r8	 #,
	movl	$2, %edx	 #,
	movq	%rax, %rcx	 # tmp91,
	call	fail	 #
.L93:
 # simple_rt.c:219:     dst->tag = SV_NUM; dst->u.d = x / y;
	movq	16(%rbp), %rax	 # dst, tmp92
	movq	$1, (%rax)	 #, dst_12(D)->tag
 # simple_rt.c:219:     dst->tag = SV_NUM; dst->u.d = x / y;
	movsd	-8(%rbp), %xmm0	 # x, tmp93
	divsd	-16(%rbp), %xmm0	 # y, _1
 # simple_rt.c:219:     dst->tag = SV_NUM; dst->u.d = x / y;
	movq	16(%rbp), %rax	 # dst, tmp94
	movsd	%xmm0, 8(%rax)	 # _1, dst_12(D)->u.d
 # simple_rt.c:220: }
	nop	
	addq	$48, %rsp	 #,
	popq	%rbp	 #
	ret	
	.seh_endproc
	.globl	sv_neg
	.def	sv_neg;	.scl	2;	.type	32;	.endef
	.seh_proc	sv_neg
sv_neg:
	pushq	%rbp	 #
	.seh_pushreg	%rbp
	movq	%rsp, %rbp	 #,
	.seh_setframe	%rbp, 0
	subq	$48, %rsp	 #,
	.seh_stackalloc	48
	.seh_endprologue
	movq	%rcx, 16(%rbp)	 # dst, dst
	movq	%rdx, 24(%rbp)	 # a, a
	movq	%r8, 32(%rbp)	 # at, at
 # simple_rt.c:222:     const double x = number_of(a, at, 0);
	movq	32(%rbp), %rdx	 # at, tmp83
	movq	24(%rbp), %rax	 # a, tmp84
	movl	$0, %r8d	 #,
	movq	%rax, %rcx	 # tmp84,
	call	number_of	 #
	movq	%xmm0, %rax	 #, tmp85
	movq	%rax, -8(%rbp)	 # tmp85, x
 # simple_rt.c:223:     dst->tag = SV_NUM; dst->u.d = -x;
	movq	16(%rbp), %rax	 # dst, tmp86
	movq	$1, (%rax)	 #, dst_7(D)->tag
 # simple_rt.c:223:     dst->tag = SV_NUM; dst->u.d = -x;
	movsd	-8(%rbp), %xmm0	 # x, tmp87
	movq	.LC21(%rip), %xmm1	 #, tmp88
	xorpd	%xmm1, %xmm0	 # tmp88, _1
 # simple_rt.c:223:     dst->tag = SV_NUM; dst->u.d = -x;
	movq	16(%rbp), %rax	 # dst, tmp89
	movsd	%xmm0, 8(%rax)	 # _1, dst_7(D)->u.d
 # simple_rt.c:224: }
	nop	
	addq	$48, %rsp	 #,
	popq	%rbp	 #
	ret	
	.seh_endproc
	.globl	sv_cat
	.def	sv_cat;	.scl	2;	.type	32;	.endef
	.seh_proc	sv_cat
sv_cat:
	pushq	%rbp	 #
	.seh_pushreg	%rbp
	movq	%rsp, %rbp	 #,
	.seh_setframe	%rbp, 0
	subq	$80, %rsp	 #,
	.seh_stackalloc	80
	.seh_endprologue
	movq	%rcx, 16(%rbp)	 # dst, dst
	movq	%rdx, 24(%rbp)	 # a, a
	movq	%r8, 32(%rbp)	 # b, b
 # simple_rt.c:226:     const char* x = to_text(a);
	movq	24(%rbp), %rax	 # a, tmp86
	movq	%rax, %rcx	 # tmp86,
	call	to_text	 #
	movq	%rax, -8(%rbp)	 # tmp87, x
 # simple_rt.c:227:     const char* y = to_text(b);
	movq	32(%rbp), %rax	 # b, tmp88
	movq	%rax, %rcx	 # tmp88,
	call	to_text	 #
	movq	%rax, -16(%rbp)	 # tmp89, y
 # simple_rt.c:228:     const size_t lx = strlen(x), ly = strlen(y);
	movq	-8(%rbp), %rax	 # x, tmp90
	movq	%rax, %rcx	 # tmp90,
	call	strlen	 #
	movq	%rax, -24(%rbp)	 # tmp91, lx
 # simple_rt.c:228:     const size_t lx = strlen(x), ly = strlen(y);
	movq	-16(%rbp), %rax	 # y, tmp92
	movq	%rax, %rcx	 # tmp92,
	call	strlen	 #
	movq	%rax, -32(%rbp)	 # tmp93, ly
 # simple_rt.c:229:     char* text = (char*)arena_alloc(lx + ly + 1);
	movq	-24(%rbp), %rdx	 # lx, tmp94
	movq	-32(%rbp), %rax	 # ly, tmp95
	addq	%rdx, %rax	 # tmp94, _1
 # simple_rt.c:229:     char* text = (char*)arena_alloc(lx + ly + 1);
	addq	$1, %rax	 #, _2
	movq	%rax, %rcx	 # _2,
	call	arena_alloc	 #
	movq	%rax, -40(%rbp)	 # tmp96, text
 # simple_rt.c:230:     memcpy(text, x, lx);
	movq	-24(%rbp), %rcx	 # lx, tmp97
	movq	-8(%rbp), %rdx	 # x, tmp98
	movq	-40(%rbp), %rax	 # text, tmp99
	movq	%rcx, %r8	 # tmp97,
	movq	%rax, %rcx	 # tmp99,
	call	memcpy	 #
 # simple_rt.c:231:     memcpy(text + lx, y, ly + 1);
	movq	-32(%rbp), %rax	 # ly, tmp100
	leaq	1(%rax), %r8	 #, _3
 # simple_rt.c:231:     memcpy(text + lx, y, ly + 1);
	movq	-40(%rbp), %rdx	 # text, tmp101
	movq	-24(%rbp), %rax	 # lx, tmp102
	leaq	(%rdx,%rax), %rcx	 #, _4
 # simple_rt.c:231:     memcpy(text + lx, y, ly + 1);
	movq	-16(%rbp), %rax	 # y, tmp103
	movq	%rax, %rdx	 # tmp103,
	call	memcpy	 #
 # simple_rt.c:232:     dst->tag = SV_STR; dst->u.s = text;
	movq	16(%rbp), %rax	 # dst, tmp104
	movq	$2, (%rax)	 #, dst_18(D)->tag
 # simple_rt.c:232:     dst->tag = SV_STR; dst->u.s = text;
	movq	16(%rbp), %rax	 # dst, tmp105
	movq	-40(%rbp), %rdx	 # text, tmp106
	movq	%rdx, 8(%rax)	 # tmp106, dst_18(D)->u.s
 # simple_rt.c:233: }
	nop	
	addq	$80, %rsp	 #,
	popq	%rbp	 #
	ret	
	.seh_endproc
	.def	order;	.scl	3;	.type	32;	.endef
	.seh_proc	order
order:
	pushq	%rbp	 #
	.seh_pushreg	%rbp
	pushq	%rbx	 #
	.seh_pushreg	%rbx
	subq	$72, %rsp	 #,
	.seh_stackalloc	72
	leaq	64(%rsp), %rbp	 #,
	.seh_setframe	%rbp, 64
	.seh_endprologue
	movq	%rcx, 32(%rbp)	 # a, a
	movq	%rdx, 40(%rbp)	 # b, b
 # simple_rt.c:236:     double x = 0, y = 0;
	pxor	%xmm0, %xmm0	 # tmp94
	movsd	%xmm0, -16(%rbp)	 # tmp94, x
 # simple_rt.c:236:     double x = 0, y = 0;
	pxor	%xmm0, %xmm0	 # tmp95
	movsd	%xmm0, -24(%rbp)	 # tmp95, y
 # simple_rt.c:237:     if (as_number(a, &x) && as_number(b, &y)) return x < y ? -1 : (x > y ? 1 : 0);
	leaq	-16(%rbp), %rdx	 #, tmp96
	movq	32(%rbp), %rax	 # a, tmp97
	movq	%rax, %rcx	 # tmp97,
	call	as_number	 #
 # simple_rt.c:237:     if (as_number(a, &x) && as_number(b, &y)) return x < y ? -1 : (x > y ? 1 : 0);
	testl	%eax, %eax	 # _1
	je	.L99	 #,
 # simple_rt.c:237:     if (as_number(a, &x) && as_number(b, &y)) return x < y ? -1 : (x > y ? 1 : 0);
	leaq	-24(%rbp), %rdx	 #, tmp98
	movq	40(%rbp), %rax	 # b, tmp99
	movq	%rax, %rcx	 # tmp99,
	call	as_number	 #
 # simple_rt.c:237:     if (as_number(a, &x) && as_number(b, &y)) return x < y ? -1 : (x > y ? 1 : 0);
	testl	%eax, %eax	 # _2
	je	.L99	 #,
 # simple_rt.c:237:     if (as_number(a, &x) && as_number(b, &y)) return x < y ? -1 : (x > y ? 1 : 0);
	movsd	-16(%rbp), %xmm1	 # x, x.27_3
	movsd	-24(%rbp), %xmm0	 # y, y.28_4
 # simple_rt.c:237:     if (as_number(a, &x) && as_number(b, &y)) return x < y ? -1 : (x > y ? 1 : 0);
	comisd	%xmm1, %xmm0	 # x.27_3, y.28_4
	jbe	.L108	 #,
 # simple_rt.c:237:     if (as_number(a, &x) && as_number(b, &y)) return x < y ? -1 : (x > y ? 1 : 0);
	movl	$-1, %eax	 #, iftmp.26_12
 # simple_rt.c:237:     if (as_number(a, &x) && as_number(b, &y)) return x < y ? -1 : (x > y ? 1 : 0);
	jmp	.L106	 #
.L108:
 # simple_rt.c:237:     if (as_number(a, &x) && as_number(b, &y)) return x < y ? -1 : (x > y ? 1 : 0);
	movsd	-16(%rbp), %xmm0	 # x, x.29_5
	movsd	-24(%rbp), %xmm1	 # y, y.30_6
	comisd	%xmm1, %xmm0	 # y.30_6, x.29_5
	seta	%al	 #, _7
 # simple_rt.c:237:     if (as_number(a, &x) && as_number(b, &y)) return x < y ? -1 : (x > y ? 1 : 0);
	movzbl	%al, %eax	 # _7, iftmp.26_12
 # simple_rt.c:237:     if (as_number(a, &x) && as_number(b, &y)) return x < y ? -1 : (x > y ? 1 : 0);
	jmp	.L106	 #
.L99:
 # simple_rt.c:238:     const int c = strcmp(to_text(a), to_text(b));
	movq	40(%rbp), %rax	 # b, tmp100
	movq	%rax, %rcx	 # tmp100,
	call	to_text	 #
	movq	%rax, %rbx	 #, _8
 # simple_rt.c:238:     const int c = strcmp(to_text(a), to_text(b));
	movq	32(%rbp), %rax	 # a, tmp101
	movq	%rax, %rcx	 # tmp101,
	call	to_text	 #
 # simple_rt.c:238:     const int c = strcmp(to_text(a), to_text(b));
	movq	%rbx, %rdx	 # _8,
	movq	%rax, %rcx	 # _9,
	call	strcmp	 #
	movl	%eax, -4(%rbp)	 # tmp102, c
 # simple_rt.c:239:     return c < 0 ? -1 : (c > 0 ? 1 : 0);
	cmpl	$0, -4(%rbp)	 #, c
	js	.L104	 #,
 # simple_rt.c:239:     return c < 0 ? -1 : (c > 0 ? 1 : 0);
	cmpl	$0, -4(%rbp)	 #, c
	setg	%al	 #, _10
 # simple_rt.c:239:     return c < 0 ? -1 : (c > 0 ? 1 : 0);
	movzbl	%al, %eax	 # _10, iftmp.26_12
 # simple_rt.c:239:     return c < 0 ? -1 : (c > 0 ? 1 : 0);
	jmp	.L106	 #
.L104:
 # simple_rt.c:239:     return c < 0 ? -1 : (c > 0 ? 1 : 0);
	movl	$-1, %eax	 #, iftmp.26_12
.L106:
 # simple_rt.c:240: }
	addq	$72, %rsp	 #,
	popq	%rbx	 #
	popq	%rbp	 #
	ret	
	.seh_endproc
	.def	set_bool;	.scl	3;	.type	32;	.endef
	.seh_proc	set_bool
set_bool:
	pushq	%rbp	 #
	.seh_pushreg	%rbp
	movq	%rsp, %rbp	 #,
	.seh_setframe	%rbp, 0
	.seh_endprologue
	movq	%rcx, 16(%rbp)	 # dst, dst
	movl	%edx, 24(%rbp)	 # flag, flag
 # simple_rt.c:241: static void set_bool(Value* dst, int flag) { dst->tag = SV_BOOL; dst->u.b = flag; }
	movq	16(%rbp), %rax	 # dst, tmp83
	movq	$3, (%rax)	 #, dst_3(D)->tag
 # simple_rt.c:241: static void set_bool(Value* dst, int flag) { dst->tag = SV_BOOL; dst->u.b = flag; }
	movl	24(%rbp), %eax	 # flag, tmp84
	movslq	%eax, %rdx	 # tmp84, _1
	movq	16(%rbp), %rax	 # dst, tmp85
	movq	%rdx, 8(%rax)	 # _1, dst_3(D)->u.b
 # simple_rt.c:241: static void set_bool(Value* dst, int flag) { dst->tag = SV_BOOL; dst->u.b = flag; }
	nop	
	popq	%rbp	 #
	ret	
	.seh_endproc
	.globl	sv_gt
	.def	sv_gt;	.scl	2;	.type	32;	.endef
	.seh_proc	sv_gt
sv_gt:
	pushq	%rbp	 #
	.seh_pushreg	%rbp
	movq	%rsp, %rbp	 #,
	.seh_setframe	%rbp, 0
	subq	$32, %rsp	 #,
	.seh_stackalloc	32
	.seh_endprologue
	movq	%rcx, 16(%rbp)	 # dst, dst
	movq	%rdx, 24(%rbp)	 # a, a
	movq	%r8, 32(%rbp)	 # b, b
 # simple_rt.c:243: void sv_gt(Value* dst, const Value* a, const Value* b) { set_bool(dst, order(a, b) > 0); }
	movq	32(%rbp), %rdx	 # b, tmp85
	movq	24(%rbp), %rax	 # a, tmp86
	movq	%rax, %rcx	 # tmp86,
	call	order	 #
 # simple_rt.c:243: void sv_gt(Value* dst, const Value* a, const Value* b) { set_bool(dst, order(a, b) > 0); }
	testl	%eax, %eax	 # _1
	setg	%al	 #, _2
	movzbl	%al, %edx	 # _2, _3
	movq	16(%rbp), %rax	 # dst, tmp87
	movq	%rax, %rcx	 # tmp87,
	call	set_bool	 #
 # simple_rt.c:243: void sv_gt(Value* dst, const Value* a, const Value* b) { set_bool(dst, order(a, b) > 0); }
	nop	
	addq	$32, %rsp	 #,
	popq	%rbp	 #
	ret	
	.seh_endproc
	.globl	sv_lt
	.def	sv_lt;	.scl	2;	.type	32;	.endef
	.seh_proc	sv_lt
sv_lt:
	pushq	%rbp	 #
	.seh_pushreg	%rbp
	movq	%rsp, %rbp	 #,
	.seh_setframe	%rbp, 0
	subq	$32, %rsp	 #,
	.seh_stackalloc	32
	.seh_endprologue
	movq	%rcx, 16(%rbp)	 # dst, dst
	movq	%rdx, 24(%rbp)	 # a, a
	movq	%r8, 32(%rbp)	 # b, b
 # simple_rt.c:244: void sv_lt(Value* dst, const Value* a, const Value* b) { set_bool(dst, order(a, b) < 0); }
	movq	32(%rbp), %rdx	 # b, tmp85
	movq	24(%rbp), %rax	 # a, tmp86
	movq	%rax, %rcx	 # tmp86,
	call	order	 #
 # simple_rt.c:244: void sv_lt(Value* dst, const Value* a, const Value* b) { set_bool(dst, order(a, b) < 0); }
	shrl	$31, %eax	 #, tmp87
	movzbl	%al, %edx	 # _2, _3
	movq	16(%rbp), %rax	 # dst, tmp88
	movq	%rax, %rcx	 # tmp88,
	call	set_bool	 #
 # simple_rt.c:244: void sv_lt(Value* dst, const Value* a, const Value* b) { set_bool(dst, order(a, b) < 0); }
	nop	
	addq	$32, %rsp	 #,
	popq	%rbp	 #
	ret	
	.seh_endproc
	.globl	sv_le
	.def	sv_le;	.scl	2;	.type	32;	.endef
	.seh_proc	sv_le
sv_le:
	pushq	%rbp	 #
	.seh_pushreg	%rbp
	movq	%rsp, %rbp	 #,
	.seh_setframe	%rbp, 0
	subq	$32, %rsp	 #,
	.seh_stackalloc	32
	.seh_endprologue
	movq	%rcx, 16(%rbp)	 # dst, dst
	movq	%rdx, 24(%rbp)	 # a, a
	movq	%r8, 32(%rbp)	 # b, b
 # simple_rt.c:245: void sv_le(Value* dst, const Value* a, const Value* b) { set_bool(dst, order(a, b) <= 0); }
	movq	32(%rbp), %rdx	 # b, tmp85
	movq	24(%rbp), %rax	 # a, tmp86
	movq	%rax, %rcx	 # tmp86,
	call	order	 #
 # simple_rt.c:245: void sv_le(Value* dst, const Value* a, const Value* b) { set_bool(dst, order(a, b) <= 0); }
	testl	%eax, %eax	 # _1
	setle	%al	 #, _2
	movzbl	%al, %edx	 # _2, _3
	movq	16(%rbp), %rax	 # dst, tmp87
	movq	%rax, %rcx	 # tmp87,
	call	set_bool	 #
 # simple_rt.c:245: void sv_le(Value* dst, const Value* a, const Value* b) { set_bool(dst, order(a, b) <= 0); }
	nop	
	addq	$32, %rsp	 #,
	popq	%rbp	 #
	ret	
	.seh_endproc
	.globl	sv_ge
	.def	sv_ge;	.scl	2;	.type	32;	.endef
	.seh_proc	sv_ge
sv_ge:
	pushq	%rbp	 #
	.seh_pushreg	%rbp
	movq	%rsp, %rbp	 #,
	.seh_setframe	%rbp, 0
	subq	$32, %rsp	 #,
	.seh_stackalloc	32
	.seh_endprologue
	movq	%rcx, 16(%rbp)	 # dst, dst
	movq	%rdx, 24(%rbp)	 # a, a
	movq	%r8, 32(%rbp)	 # b, b
 # simple_rt.c:246: void sv_ge(Value* dst, const Value* a, const Value* b) { set_bool(dst, order(a, b) >= 0); }
	movq	32(%rbp), %rdx	 # b, tmp85
	movq	24(%rbp), %rax	 # a, tmp86
	movq	%rax, %rcx	 # tmp86,
	call	order	 #
 # simple_rt.c:246: void sv_ge(Value* dst, const Value* a, const Value* b) { set_bool(dst, order(a, b) >= 0); }
	notl	%eax	 # tmp87
	shrl	$31, %eax	 #, tmp88
	movzbl	%al, %edx	 # _2, _3
	movq	16(%rbp), %rax	 # dst, tmp89
	movq	%rax, %rcx	 # tmp89,
	call	set_bool	 #
 # simple_rt.c:246: void sv_ge(Value* dst, const Value* a, const Value* b) { set_bool(dst, order(a, b) >= 0); }
	nop	
	addq	$32, %rsp	 #,
	popq	%rbp	 #
	ret	
	.seh_endproc
	.globl	sv_eq
	.def	sv_eq;	.scl	2;	.type	32;	.endef
	.seh_proc	sv_eq
sv_eq:
	pushq	%rbp	 #
	.seh_pushreg	%rbp
	movq	%rsp, %rbp	 #,
	.seh_setframe	%rbp, 0
	subq	$32, %rsp	 #,
	.seh_stackalloc	32
	.seh_endprologue
	movq	%rcx, 16(%rbp)	 # dst, dst
	movq	%rdx, 24(%rbp)	 # a, a
	movq	%r8, 32(%rbp)	 # b, b
 # simple_rt.c:247: void sv_eq(Value* dst, const Value* a, const Value* b) { set_bool(dst, order(a, b) == 0); }
	movq	32(%rbp), %rdx	 # b, tmp85
	movq	24(%rbp), %rax	 # a, tmp86
	movq	%rax, %rcx	 # tmp86,
	call	order	 #
 # simple_rt.c:247: void sv_eq(Value* dst, const Value* a, const Value* b) { set_bool(dst, order(a, b) == 0); }
	testl	%eax, %eax	 # _1
	sete	%al	 #, _2
	movzbl	%al, %edx	 # _2, _3
	movq	16(%rbp), %rax	 # dst, tmp87
	movq	%rax, %rcx	 # tmp87,
	call	set_bool	 #
 # simple_rt.c:247: void sv_eq(Value* dst, const Value* a, const Value* b) { set_bool(dst, order(a, b) == 0); }
	nop	
	addq	$32, %rsp	 #,
	popq	%rbp	 #
	ret	
	.seh_endproc
	.globl	sv_ne
	.def	sv_ne;	.scl	2;	.type	32;	.endef
	.seh_proc	sv_ne
sv_ne:
	pushq	%rbp	 #
	.seh_pushreg	%rbp
	movq	%rsp, %rbp	 #,
	.seh_setframe	%rbp, 0
	subq	$32, %rsp	 #,
	.seh_stackalloc	32
	.seh_endprologue
	movq	%rcx, 16(%rbp)	 # dst, dst
	movq	%rdx, 24(%rbp)	 # a, a
	movq	%r8, 32(%rbp)	 # b, b
 # simple_rt.c:248: void sv_ne(Value* dst, const Value* a, const Value* b) { set_bool(dst, order(a, b) != 0); }
	movq	32(%rbp), %rdx	 # b, tmp85
	movq	24(%rbp), %rax	 # a, tmp86
	movq	%rax, %rcx	 # tmp86,
	call	order	 #
 # simple_rt.c:248: void sv_ne(Value* dst, const Value* a, const Value* b) { set_bool(dst, order(a, b) != 0); }
	testl	%eax, %eax	 # _1
	setne	%al	 #, _2
	movzbl	%al, %edx	 # _2, _3
	movq	16(%rbp), %rax	 # dst, tmp87
	movq	%rax, %rcx	 # tmp87,
	call	set_bool	 #
 # simple_rt.c:248: void sv_ne(Value* dst, const Value* a, const Value* b) { set_bool(dst, order(a, b) != 0); }
	nop	
	addq	$32, %rsp	 #,
	popq	%rbp	 #
	ret	
	.seh_endproc
	.section .rdata,"dr"
	.align 16
.LC10:
	.long	-1
	.long	2147483647
	.long	0
	.long	0
	.align 8
.LC11:
	.long	640942080
	.long	1124887541
	.align 16
.LC21:
	.long	0
	.long	-2147483648
	.long	0
	.long	0
	.ident	"GCC: (GNU) 13.2.0"
	.def	__mingw_vfprintf;	.scl	2;	.type	32;	.endef
	.def	__mingw_vsnprintf;	.scl	2;	.type	32;	.endef
	.def	__mingw_strtod;	.scl	2;	.type	32;	.endef
	.def	realloc;	.scl	2;	.type	32;	.endef
	.def	fwrite;	.scl	2;	.type	32;	.endef
	.def	exit;	.scl	2;	.type	32;	.endef
	.def	malloc;	.scl	2;	.type	32;	.endef
	.def	free;	.scl	2;	.type	32;	.endef
	.def	fflush;	.scl	2;	.type	32;	.endef
	.def	fputc;	.scl	2;	.type	32;	.endef
	.def	strlen;	.scl	2;	.type	32;	.endef
	.def	memcpy;	.scl	2;	.type	32;	.endef
	.def	__isnan;	.scl	2;	.type	32;	.endef
	.def	__fpclassify;	.scl	2;	.type	32;	.endef
	.def	floor;	.scl	2;	.type	32;	.endef
	.def	strcmp;	.scl	2;	.type	32;	.endef
	.def	fputs;	.scl	2;	.type	32;	.endef
	.def	fgetc;	.scl	2;	.type	32;	.endef
