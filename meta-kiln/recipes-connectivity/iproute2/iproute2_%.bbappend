# Buildroot's iproute2: no libelf (elfutils is not in the image), and all
# its tools (Buildroot installs them all: ss, nstat, genl, ...)
PACKAGECONFIG:remove = "elf"
