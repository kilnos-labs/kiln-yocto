# Buildroot's image has no openssl program; the certificate bundle and hash
# links are made at build time (update-ca-certificates runs on the host)
RDEPENDS:${PN}:remove:class-target = "openssl-bin"
