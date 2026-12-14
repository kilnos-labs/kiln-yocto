# Defaults of the cross compiler, as Buildroot configures Kiln's toolchain:
# code built without TUNE_CCARGS (e.g. by a recipe's own flags) still gets
# the X2600 ABI.
EXTRA_OECONF:append:mipsnan2008 = " --with-arch=mips32r5 --with-nan=2008 --with-fp-32=64"
