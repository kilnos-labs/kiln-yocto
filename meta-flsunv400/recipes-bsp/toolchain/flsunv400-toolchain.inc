# Arm's GNU toolchain 14.2.Rel1 for bare-metal AArch64 (board/flsunv400/
# toolchain.sh): the pad's kernel, TF-A and U-Boot are AArch64 code, the
# image's own toolchain is the 32-bit system's. Prebuilt, x86_64 only
A64TC = "arm-gnu-toolchain-14.2.rel1-x86_64-aarch64-none-elf"
SRC_URI += "https://developer.arm.com/-/media/Files/downloads/gnu/14.2.rel1/binrel/${A64TC}.tar.xz;name=a64tc;subdir=a64tc"
SRC_URI[a64tc.sha256sum] = "eb54c4727440d03199a6af9a6d021e77f45410cad39effce4e5a1c10a88b7f04"
A64CROSS = "${UNPACKDIR}/a64tc/${A64TC}/bin/aarch64-none-elf-"
INHIBIT_DEFAULT_DEPS = "1"
PACKAGE_ARCH = "${MACHINE_ARCH}"
COMPATIBLE_MACHINE = "flsunv400"
# The programs for the build machine, with the native sysroot's headers and
# libraries. (No quotes or blanks at the ends: make's command line)
A64_HOST_MAKE = 'HOSTCC="${BUILD_CC}" HOSTCXX="${BUILD_CXX}" HOSTCFLAGS="${BUILD_CFLAGS}" \
	HOSTCXXFLAGS="${BUILD_CXXFLAGS}" HOSTLDFLAGS="${BUILD_LDFLAGS}"'
# OE's compiler variables are for the image's CPU
a64_env() {
	unset CFLAGS CPPFLAGS CXXFLAGS LDFLAGS CC CXX CPP LD AR AS NM OBJCOPY OBJDUMP STRIP RANLIB READELF MACHINE
}
