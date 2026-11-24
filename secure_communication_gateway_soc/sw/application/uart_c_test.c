/* =============================================================================
 * uart_c_test.c  –  External UART Peripheral Verification C Application
 *
 * Verifies:
 *   1. Hardware UART Initialization (Baud Divider, TX Enable, RX Enable)
 *   2. Non-blocking TX FIFO status check (TX_FULL bit)
 *   3. Serial byte transmission of raw hex vectors (0x55, 0xAA, 0x12, 0x34)
 *   4. Boundary transmission vectors (0x00, 0xFF)
 *   5. ASCII message streaming to external receiver
 *   6. GPIO handshake flag asserting on transmission completion
 * =============================================================================
 */

#include <stdint.h>
#include "soc_map.h"
#include "uart.h"
#include "gpio.h"

#define BAUD_DIV_SIM 4u  /* 4 clock cycles per bit for fast simulation */

/* External test vectors */
static const uint8_t raw_vectors[6] = {
    0x55,  /* Alternating bits: 01010101 */
    0xAA,  /* Alternating bits: 10101010 */
    0x00,  /* All zeros */
    0xFF,  /* All ones */
    0x12,  /* Arbitrary test byte 1 */
    0x34   /* Arbitrary test byte 2 */
};

int main(void)
{
    /* 1. Configure GPIO: Pin 7 as output for status handshake */
    gpio_set_dir(0x80u, 0x80u);
    gpio_clr_pin(7);

    /* 2. Configure UART at Baud Div = 4 (TX_EN=1, RX_EN=1) */
    uart_init(BAUD_DIV_SIM);

    /* 3. Transmit Raw Hex Test Vectors */
    for (int i = 0; i < 6; i++) {
        uart_putc((char)raw_vectors[i]);
    }

    /* 4. Transmit ASCII Synchronization String terminated with \n */
    uart_puts("\r\n[UART_C_TEST:EXTERNAL_RECEIVER_PASS]\n");

    /* 5. Small delay to allow final byte shift to complete, then signal GPIO */
    for (volatile int d = 0; d < 200; d++);
    gpio_set_pin(7);

    /* Infinite halt loop */
    while (1) {
        /* CPU idle */
    }

    return 0;
}
