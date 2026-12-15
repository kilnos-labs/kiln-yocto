# Buildroot's iproute2: no libelf and no iptables (tc without xtables), neither
# is in the Kiln images
PACKAGECONFIG:remove:kiln = "elf iptables"
