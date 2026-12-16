# mbedTLS 3.6.8 for the recovery OS (SWUpdate's SSL back end and
# ad5x-ff-decrypt). Kiln's Buildroot pinned 3.6.7 (board/common/recovery/
# package-override.mk: Buildroot has 3.6.5); 3.6.8 (2026-11-16) has 21
# security fixes. meta-networking has 3.6.6: its recipe with the v3.6.8
# tag's commit (on branch mbedtls-3.6; LICENSE md5 unchanged). Drop this
# file when meta-networking moves to 3.6.8 or later (the require then
# fails, on purpose).
require recipes-connectivity/mbedtls/mbedtls_3.6.6.bb
SRCREV = "82e69999f91126589a28b70dd75b69fbcabe2711"
# meta-networking's run-ptest is in its own layer's folder; no ptest here
SRC_URI:remove = "file://run-ptest"
PTEST_ENABLED = "0"
