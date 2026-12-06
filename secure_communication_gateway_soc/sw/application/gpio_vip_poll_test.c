/* =============================================================================
 * gpio_vip_poll_test.c  –  C Firmware Preloaded Test for External VIP Polling
 *
 * Flow (runs in parallel with External GPIO VIP in tb_gpio_vip_c_poll.sv):
 *   1. Configures UART (BAUD_DIV = 4) and GPIO direction (pins 7,6,1,0 output).
 *   2. Sets gpio_out[0] = 1 (CPU_POLL_READY) and enters polling loop on
 *      GPIO_DATA_IN (0x1000_0204).
 *   3. Polls GPIO_DATA_IN (0x1000_0204) until non-zero byte arrives from the
 *      External GPIO VIP, stores byte, pulses gpio_out[1] (BYTE_ACK) handshake,
 *      and repeats for all 7 bytes of "735-017".
 *   4. Verifies the polled data matches "735-017" byte-for-byte.
 *   5. Logs result to DMEM (0x0001_0000), asserts gpio_out[7] on PASS, and
 *      prints confirmation over UART.
 * =============================================================================
 */

#include <stdint.h>
#include "soc_map.h"
#include "uart.h"
#include "gpio.h"

#define BAUD_DIV_SIM  4u
#define PAYLOAD_LEN   7u
#define DMEM_MAGIC_OK 0x600D0735u
#define DMEM_MAGIC_ER 0xBAD00735u

int main(void)
{
    static const char expected[PAYLOAD_LEN] = {'7', '3', '5', '-', '0', '1', '7'};
    char rx_buf[PAYLOAD_LEN + 1];
    uint32_t i;
    uint8_t val;
    int match = 1;

    /* Initialize UART for console reporting */
    uart_init(BAUD_DIV_SIM);

    /* Configure GPIO[7,6,1,0] as outputs; inputs on gpio_in[7:0] remain readable */
    gpio_write(0x00u);
    gpio_set_dir(0xFFu, 0xC3u);

    /* Signal to External VIP that CPU is ready and actively polling GPIO_DATA_IN */
    gpio_set_pin(0);

    for (i = 0; i < PAYLOAD_LEN; i++) {
        /* Poll GPIO_DATA_IN (0x1000_0204) until External VIP drives non-zero data */
        do {
            val = gpio_read();
        } while (val == 0u);

        rx_buf[i] = (char)val;

        /* Acknowledge byte capture on gpio_out[1] */
        gpio_set_pin(1);

        /* Wait for External VIP to return gpio_in to idle (0x00) */
        while (gpio_read() != 0u)
            ;

        gpio_clr_pin(1);
    }
    rx_buf[PAYLOAD_LEN] = '\0';

    /* Verify polled string against expected "735-017" */
    for (i = 0; i < PAYLOAD_LEN; i++) {
        if (rx_buf[i] != expected[i]) {
            match = 0;
        }
    }

    /* Record verification result in DMEM and assert status LED */
    if (match) {
        REG32(DMEM_BASE, 0x00u) = DMEM_MAGIC_OK;
        uart_puts("[C_POLL] GPIO_DATA_IN (0x10000204) = ");
        uart_puts(rx_buf);
        uart_puts(" -> VERIFY PASS\n");
        gpio_set_pin(7);
    } else {
        REG32(DMEM_BASE, 0x00u) = DMEM_MAGIC_ER;
        uart_puts("[C_POLL] VERIFY FAIL: ");
        uart_puts(rx_buf);
        uart_puts("\n");
        gpio_set_pin(6);
    }

    while (1) {
        /* Halt */
    }

    return 0;
}

