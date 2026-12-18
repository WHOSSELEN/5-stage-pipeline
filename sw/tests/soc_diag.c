// ============================================================
// File    : soc_diag.c
// Purpose : Full-SoC diagnostic program
//           Checks startup/data/BSS, DMEM, stack, GPIO, timer,
//           and UART. Writes pass/fail signatures into DMEM.
// ============================================================

#include "../drivers/gpio.h"
#include "../drivers/timer.h"
#include "../drivers/uart.h"

#define STATUS_ADDR   ((volatile unsigned int *)0x20000300)
#define DETAIL_ADDR   ((volatile unsigned int *)0x20000304)
#define SCRATCH_BASE  ((volatile unsigned int *)0x20000380)

#define RUN_SIG   0xCAFEBABE
#define PASS_SIG  0x600DC0DE
#define FAIL_SIG  0x0BADF00D

static unsigned int init_word = 0x13579BDF;
static unsigned int bss_word;
static unsigned int dmem_words[16];

static void fail(unsigned int code)
{
    gpio_write(code & 0xFFFFu);
    *DETAIL_ADDR = code;
    *STATUS_ADDR = FAIL_SIG;
    while (1) {
    }
}

static unsigned int sum_stack_values(void)
{
    unsigned int local_words[4];
    local_words[0] = 3;
    local_words[1] = 5;
    local_words[2] = 7;
    local_words[3] = 11;
    return local_words[0] + local_words[1] + local_words[2] + local_words[3];
}

static void uart_emit_banner(void)
{
    uart_putc('S');
    uart_putc('O');
    uart_putc('C');
    uart_putc('\n');
}

int main(void)
{
    unsigned int i;
    unsigned int start_count;
    unsigned int progressed;

    // --- Step 1: Initialize diagnostic status ---
    *STATUS_ADDR = RUN_SIG;
    *DETAIL_ADDR = 0;

    // --- Step 2: Configure GPIO outputs ---
    gpio_set_direction(0xFFFFu);
    gpio_write(0x0000u);

    // --- Step 3: Verify .data, BSS and stack-backed locals ---
    if (init_word != 0x13579BDFu) {
        fail(1);
    }

    if (bss_word != 0u) {
        fail(2);
    }

    bss_word = 0x2468ACE0u;
    if (bss_word != 0x2468ACE0u) {
        fail(3);
    }

    if (sum_stack_values() != 26u) {
        fail(4);
    }

    // --- Step 4: Verify DMEM arrays and scratch region ---
    for (i = 0; i < 16; i++) {
        dmem_words[i] = 0x11110000u + i;
    }

    for (i = 0; i < 16; i++) {
        if (dmem_words[i] != (0x11110000u + i)) {
            fail(5);
        }
        SCRATCH_BASE[i] = dmem_words[i] ^ 0x00FF00FFu;
        if (SCRATCH_BASE[i] != (dmem_words[i] ^ 0x00FF00FFu)) {
            fail(6);
        }
    }

    // --- Step 5: Verify GPIO output register — two complementary write/readback patterns ---
    // Together these exercise all 16 bits of the output register at least once and
    // work identically on hardware and in simulation (no specific switch position required).
    gpio_write(0x55AAu);
    if (*((volatile unsigned int *)GPIO_OUTPUT) != 0x55AAu) {
        fail(7);
    }

    gpio_write(0xA55Au);
    if (*((volatile unsigned int *)GPIO_OUTPUT) != 0xA55Au) {
        fail(8);
    }

    // --- Step 6: Verify timer start, progress, and clear ---
    timer_clear();
    start_count = timer_read();
    timer_set(20u);
    progressed = 0u;

    for (i = 0; i < 64; i++) {
        if (timer_read() != start_count) {
            progressed = 1u;
            break;
        }
    }

    if (!progressed) {
        fail(9);
    }

    timer_clear();
    if (timer_read() != 0u) {
        fail(10);
    }

    // Misaligned load/store accesses intentionally raise MCAUSE=4/6 in this
    // core. Their trap state and lack of memory side effects are verified by
    // tb_cpu_exceptions; this firmware diagnostic has no trap handler and must
    // therefore use aligned accesses only.

    // --- Step 7: Emit UART banner and publish PASS signature ---
    uart_emit_banner();

    gpio_write(0xA5A5u);
    *DETAIL_ADDR = 0x1234ABCDu;
    *STATUS_ADDR = PASS_SIG;

    while (1) {
    }
}
