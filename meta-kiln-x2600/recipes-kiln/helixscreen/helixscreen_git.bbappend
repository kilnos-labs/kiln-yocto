# Upstream's unified MIPS build (mk/cross.mk; K1, AD5X and Creator 5), as
# helixscreen.mk's PLATFORM_TARGET
HELIX_PLATFORM:x2600 = "mips"
# helixscreen.mk's CPU flags. The xburst2 tune passes the same three; here
# again because GCC records its options in the debug info, and the program's
# Build ID is a hash over that: without them the code is the same and the
# file isn't
HELIX_CPU_CFLAGS:x2600 = "-march=mips32r5 -mnan=2008 -mfp64"
