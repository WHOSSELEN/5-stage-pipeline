# ============================================================
# File    : pipeline_demo.S
# Purpose : FPGA-visible RV32IM pipeline demonstration.
#
# Exercises:
#   - EX/MEM and MEM/WB forwarding
#   - store-data forwarding
#   - single-port store/load structural hazard
#   - load-use stall and bubble
#   - taken-branch flush
#   - multi-cycle MUL/DIV stall
#   - JAL flush
#
# SW[2:0] selects the value shown on the 16 LEDs:
#   000 -> 0x100F : forwarding result x7  = 15
#   001 -> 0x2014 : forwarding result x8  = 20
#   010 -> 0x3014 : load-use result   x10 = 20
#   011 -> 0x4032 : MUL result        x12 = 50
#   100 -> 0x5002 : DIV result        x13 = 2
#   101 -> 0x6034 : final result      x14 = 52
#   110 -> 0x7001 : wrong-path writes were flushed
#   111 -> 0xA55A : all checks passed (0xF00F on failure)
# ============================================================

    .section .text
    .align  2
    .globl  main
    .type   main, @function

main:
    # Memory-mapped regions.
    lui   x20, 0x20000          # DMEM base = 0x20000000
    lui   x21, 0x40002          # GPIO base = 0x40002000

    # Configure all 16 GPIO pins as LED outputs.
    addi  x22, x0, -1
    sw    x22, 0(x21)           # GPIO_DIRECTION = 0xFFFF

    # Known initial state for results that wrong-path stores must not alter.
    sw    x0, 0(x20)
    sw    x0, 4(x20)
    sw    x0, 8(x20)
    sw    x0, 12(x20)
    addi  x11, x0, 0
    addi  x16, x0, 0

    # --------------------------------------------------------
    # P1-P4: forwarding
    # --------------------------------------------------------
    addi  x5,  x0, 5           # P1: x5 = 5
    addi  x6,  x0, 10          # P2: x6 = 10
    add   x7,  x5, x6          # P3: x7 = 15; MEM/WB + EX/MEM forwarding
    add   x8,  x7, x5          # P4: x8 = 20; EX/MEM forwarding

    # --------------------------------------------------------
    # P5-P7: store/load port conflict and load-use stall
    # --------------------------------------------------------
    sw    x8,  0(x20)          # P5: DMEM[0] = 20; store-data forwarding
    lw    x9,  0(x20)          # P6: x9 = 20
    add   x10, x9, x0          # P7: x10 = 20; load-use bubble required

    # --------------------------------------------------------
    # P8-P10: taken branch flushes two younger instructions
    # --------------------------------------------------------
    beq   x10, x8, branch_taken
    addi  x11, x0, 99          # P9: wrong path; must be flushed
    sw    x11, 4(x20)          # P10: wrong path; must be flushed

branch_taken:
    # --------------------------------------------------------
    # P11-P13: multi-cycle MDU stalls
    # --------------------------------------------------------
    mul   x12, x5, x6          # P11: x12 = 50
    div   x13, x6, x5          # P12: x13 = 2
    add   x14, x12, x13        # P13: x14 = 52

    # --------------------------------------------------------
    # P14-P16: JAL flushes two younger instructions
    # --------------------------------------------------------
    jal   x15, demo_done
    addi  x16, x0, 77          # P15: wrong path; must be flushed
    sw    x16, 8(x20)          # P16: wrong path; must be flushed

demo_done:
    sw    x14, 12(x20)         # P17: DMEM[3] = 52

    # --------------------------------------------------------
    # Interactive result display
    # --------------------------------------------------------
display_loop:
    lw    x23, 8(x21)          # GPIO_INPUT: switches[15:0], buttons[20:16]
    andi  x23, x23, 7          # Use SW[2:0] as selector

    beq   x23, x0, show_forward_1
    addi  x24, x0, 1
    beq   x23, x24, show_forward_2
    addi  x24, x0, 2
    beq   x23, x24, show_load_use
    addi  x24, x0, 3
    beq   x23, x24, show_mul
    addi  x24, x0, 4
    beq   x23, x24, show_div
    addi  x24, x0, 5
    beq   x23, x24, show_final
    addi  x24, x0, 6
    beq   x23, x24, show_flush
    jal   x0, show_all

show_forward_1:
    lui   x25, 0x1
    or    x25, x25, x7         # 0x1000 | 0x000F = 0x100F
    jal   x0, write_leds

show_forward_2:
    lui   x25, 0x2
    or    x25, x25, x8         # 0x2000 | 0x0014 = 0x2014
    jal   x0, write_leds

show_load_use:
    lui   x25, 0x3
    or    x25, x25, x10        # 0x3000 | 0x0014 = 0x3014
    jal   x0, write_leds

show_mul:
    lui   x25, 0x4
    or    x25, x25, x12        # 0x4000 | 0x0032 = 0x4032
    jal   x0, write_leds

show_div:
    lui   x25, 0x5
    or    x25, x25, x13        # 0x5000 | 0x0002 = 0x5002
    jal   x0, write_leds

show_final:
    lui   x25, 0x6
    or    x25, x25, x14        # 0x6000 | 0x0034 = 0x6034
    jal   x0, write_leds

show_flush:
    # Both wrong-path registers and memory words must remain zero.
    lw    x26, 4(x20)
    lw    x27, 8(x20)
    or    x26, x26, x27
    or    x26, x26, x11
    or    x26, x26, x16
    bne   x26, x0, show_flush_fail

    lui   x25, 0x7
    addi  x25, x25, 1          # 0x7001 = flush checks passed
    jal   x0, write_leds

show_flush_fail:
    lui   x25, 0x8
    addi  x25, x25, -256       # 0x7F00 = flush check failed
    jal   x0, write_leds

show_all:
    # Verify every architectural result before displaying the all-pass code.
    addi  x24, x0, 15
    bne   x7, x24, show_all_fail
    addi  x24, x0, 20
    bne   x8, x24, show_all_fail
    bne   x10, x24, show_all_fail
    addi  x24, x0, 50
    bne   x12, x24, show_all_fail
    addi  x24, x0, 2
    bne   x13, x24, show_all_fail
    addi  x24, x0, 52
    bne   x14, x24, show_all_fail

    lw    x26, 0(x20)
    addi  x24, x0, 20
    bne   x26, x24, show_all_fail
    lw    x26, 4(x20)
    bne   x26, x0, show_all_fail
    lw    x26, 8(x20)
    bne   x26, x0, show_all_fail
    lw    x26, 12(x20)
    addi  x24, x0, 52
    bne   x26, x24, show_all_fail
    bne   x11, x0, show_all_fail
    bne   x16, x0, show_all_fail

    lui   x25, 0xA
    addi  x25, x25, 0x55A      # 0xA55A = all checks passed
    jal   x0, write_leds

show_all_fail:
    lui   x25, 0xF
    addi  x25, x25, 0x00F      # 0xF00F = at least one check failed

write_leds:
    sw    x25, 4(x21)          # GPIO_OUTPUT
    jal   x0, display_loop

    .size main, .-main
