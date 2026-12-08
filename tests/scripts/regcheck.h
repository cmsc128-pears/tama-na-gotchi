/* Register discipline check shared by the tests: call f(a, b) the cdecl way and
 * report whether EBX, ESI, EDI and EBP came back unchanged.
 * Inputs and results live in static variables (absolute addresses), because the
 * check overwrites EBX/ESI/EDI/EBP, which the compiler may be using. */
#ifdef _WIN32
#define SYM(x) "_" #x      /* C names get a leading underscore on 32-bit Windows */
#else
#define SYM(x) #x
#endif
static void *g_f; static unsigned g_a, g_b;
static unsigned g_ebx, g_esi, g_edi, g_ebp;

static int preserved(void *f, unsigned a, unsigned b) {
    g_f = f; g_a = a; g_b = b;
    __asm__ volatile(
        "pushl %%ebx\n\tpushl %%esi\n\tpushl %%edi\n\tpushl %%ebp\n\t"
        "movl $0x11111111, %%ebx\n\tmovl $0x22222222, %%esi\n\t"
        "movl $0x33333333, %%edi\n\tmovl $0x44444444, %%ebp\n\t"
        "pushl " SYM(g_b) "\n\tpushl " SYM(g_a) "\n\tcall *" SYM(g_f) "\n\taddl $8, %%esp\n\t"
        "movl %%ebx, " SYM(g_ebx) "\n\tmovl %%esi, " SYM(g_esi) "\n\t"
        "movl %%edi, " SYM(g_edi) "\n\tmovl %%ebp, " SYM(g_ebp) "\n\t"
        "popl %%ebp\n\tpopl %%edi\n\tpopl %%esi\n\tpopl %%ebx\n\t"
        ::: "eax", "ecx", "edx", "memory", "cc");
    return g_ebx == 0x11111111 && g_esi == 0x22222222 &&
           g_edi == 0x33333333 && g_ebp == 0x44444444;
}