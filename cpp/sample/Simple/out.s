# x86-64 assembly for samples\Countdown.txt, written by simple --generate (Windows target)
# Build: gcc program.s simple_rt.c -o program.exe
    .intel_syntax noprefix
    .text
    .globl main
main:
    push rbp
    mov rbp, rsp
    sub rsp, 48
    lea rcx, [rip+.Ls0]
    call sv_init
    # line 1: assign n = 10
    call sv_reset
    lea rcx, [rip+v_n]
    lea rdx, [rip+.Lk0]
    call sv_assign
.Lwhile0:
    # line 2: while n >= 1 do
    call sv_reset
    lea rcx, [rip+v_n]
    lea rdx, [rip+.Lp0]
    lea r8, [rip+.Ls1]
    call sv_need
    lea rcx, [rbp-16]
    lea rdx, [rip+v_n]
    lea r8, [rip+.Lk1]
    call sv_ge
    lea rcx, [rbp-16]
    lea rdx, [rip+.Lp0]
    call sv_cond
    test eax, eax
    jz .Lendwhile1
    # line 3: display n
    call sv_reset
    lea rcx, [rip+v_n]
    lea rdx, [rip+.Lp1]
    lea r8, [rip+.Ls1]
    call sv_need
    lea rcx, [rip+v_n]
    call sv_display
    # line 4: assign n = n - 1
    call sv_reset
    lea rcx, [rip+v_n]
    lea rdx, [rip+.Lp2]
    lea r8, [rip+.Ls1]
    call sv_need
    lea rcx, [rbp-16]
    lea rdx, [rip+v_n]
    lea r8, [rip+.Lk1]
    lea r9, [rip+.Lp3]
    call sv_sub
    lea rcx, [rip+v_n]
    lea rdx, [rbp-16]
    call sv_assign
    jmp .Lwhile0
.Lendwhile1:
    # line 6: display 'Blast off!'
    call sv_reset
    lea rcx, [rip+.Lk2]
    call sv_display
    xor eax, eax
    leave
    ret

    .section .rdata,"dr"
.Ls0: .asciz "samples\134Countdown.txt"
.Ls1: .asciz "n"
.Ls2: .asciz "Blast off!"
    .balign 4
.Lp0: .long 2,7,0,0,0,0
.Lp1: .long 3,13,0,0,0,0
.Lp2: .long 4,16,0,0,0,0
.Lp3: .long 4,16,4,20,4,18

    .data
    .balign 16
.Lk0:
    .quad 1, 0x4024000000000000
.Lk1:
    .quad 1, 0x3ff0000000000000
.Lk2:
    .quad 2, .Ls2

    .bss
    .balign 16
v_n: .zero 16
