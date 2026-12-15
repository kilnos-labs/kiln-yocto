# mbedTLS 3.6.7 for the recovery OS, as Kiln's Buildroot pins it (board/
# common/recovery/package-override.mk: Buildroot has 3.6.5, the recovery's
# SWUpdate and ad5x-ff-decrypt take 3.6.7). meta-networking has 3.6.6: its
# recipe with the 3.6.7 tag's commit. Drop this file when meta-networking
# moves to 3.6.7 or later (the require then fails, on purpose).
require recipes-connectivity/mbedtls/mbedtls_3.6.6.bb
SRCREV = "068ff080b369adfac81509f9b57b2afabaf82dc5"
# meta-networking's run-ptest is in its own layer's folder; no ptest here
SRC_URI:remove = "file://run-ptest"
PTEST_ENABLED = "0"
