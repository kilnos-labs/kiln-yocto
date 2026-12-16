# Kiln OS: version recipe, Kiln's own nginx line (owner decision 2026-12-14:
# Buildroot's 1.30.2 then). Based on Wrynose's nginx_1.28.3.bb (meta-webserver);
# changes: 1.28.3 -> 1.30.9 (stable, 2026-12-09). Every backport the
# 1.30.2 recipe carried (28 patches) is in release-1.30.9 (nginx's git,
# release-1.30.2..release-1.30.9, each commit matched by subject), so the
# recipe has none. The CVE_STATUS lines for CVE-2026-40460 (fixed in 1.30.1)
# and CVE-2026-60005 (fixed in 1.30.4) went with them. nginx.inc and files/
# are Wrynose's copies, unchanged; their four patches apply to 1.30.9.

require nginx.inc

# LICENSE: the same file as 1.30.2's (BSD-2-Clause, 2011-2026)
LIC_FILES_CHKSUM = "file://LICENSE;md5=79da1c70d587d3a199af9255ad393f99"

SRC_URI[sha256sum] = "ac9d2bdee6da1f98e12eedf25775048dab2ca2253a4979f54f0402eaaf414039"
