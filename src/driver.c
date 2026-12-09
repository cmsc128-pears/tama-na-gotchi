/* driver.c - C entry point; calls asm_main from main.asm.
 * The __asm__ label keeps the symbol name exactly "asm_main". */
int asm_main(void) __asm__("asm_main");

int main(void)
{
    return asm_main();
}