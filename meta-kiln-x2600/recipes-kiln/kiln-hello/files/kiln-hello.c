#include <math.h>
#include <stdio.h>
#include <stdlib.h>

/* Prints the NaN encoding the FPU produced (NaN2008: quiet bit set),
 * a double-precision result and the C library version. */
#include <gnu/libc-version.h>
int main(int argc, char **argv)
{
	volatile double z = 0.0;
	double n = z / z;
	unsigned long long bits;
	__builtin_memcpy(&bits, &n, sizeof bits);
	printf("kiln-hello: glibc %s, sqrt(2)=%.17g, 0/0 bits=%016llx (%s)\n",
	       gnu_get_libc_version(), sqrt(argc + 1.0), bits,
	       (bits >> 51 & 1) ? "quiet bit set: nan2008" : "quiet bit clear: legacy NaN");
	return 0;
}
