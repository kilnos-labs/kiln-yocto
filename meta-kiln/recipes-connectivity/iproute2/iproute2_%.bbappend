# Buildroot's iproute2: no libelf (elfutils is not in the Kiln images)
PACKAGECONFIG:remove:kiln = "elf"
