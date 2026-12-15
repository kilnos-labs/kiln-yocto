# Kiln OS: version recipe pinned to Kiln's Buildroot (2026.02.3 + Kiln) version,
# owner decision 2026-12-14. Based on Wrynose's nginx_1.28.3.bb (meta-webserver);
# changes: 1.28.3 -> 1.30.2 (stable). Backports whose commits are in release-1.30.2
# dropped: CVE-2026-40701, -42934, -42946_p1/_p2, -42945, -9256; the other 28
# still apply in order and are kept. fixed-version CVE_STATUS lines for 1.28.x
# dropped. nginx.inc and files/ are Wrynose's copies, unchanged (meta-oe's
# nginx.inc at the 1.30.2 upgrade commit 39321ae90b is identical).

require nginx.inc

SRC_URI:append = " \
    file://CVE-2026-42055.patch \
    file://CVE-2026-48142.patch \
    file://CVE-2026-42533_p1.patch \
    file://CVE-2026-42533_p2.patch \
    file://CVE-2026-42533_p3.patch \
    file://CVE-2026-42533_p4.patch \
    file://CVE-2026-42533_p5.patch \
    file://CVE-2026-56434.patch \
    file://CVE-2026-95101.patch \
    file://CVE-2026-97629.patch \
    file://CVE-2026-15176.patch \
    file://CVE-2026-97205.patch \
    file://CVE-2026-123633.patch \
    file://CVE-2026-123640_p1.patch \
    file://CVE-2026-123640_p2.patch \
    file://CVE-2026-120967.patch \
    file://CVE-2026-118899_p1.patch \
    file://CVE-2026-118899_p2.patch \
    file://CVE-2026-123634-dependent.patch \
    file://CVE-2026-123634.patch \
    file://CVE-2026-123007.patch \
    file://CVE-2026-113425-dependent.patch \
    file://CVE-2026-113425_p1.patch \
    file://CVE-2026-113425_p2.patch \
    file://CVE-2026-113425_p3.patch \
    file://CVE-2026-113425_p4.patch \
    file://CVE-2026-121810.patch \
    file://CVE-2026-125283.patch \
"

# LICENSE: only the copyright years changed (2011-2026), still BSD-2-Clause
LIC_FILES_CHKSUM = "file://LICENSE;md5=79da1c70d587d3a199af9255ad393f99"

SRC_URI[sha256sum] = "7df3090907fca3cc0e456d6dc00ceb230da74ea88026ceff0affc29dbbd9ac4c"

CVE_STATUS[CVE-2026-40460] = "${@ 'unpatched' if '--with-http_v3_module' in ((d.getVar('EXTRA_OECONF') or '').split() + (d.getVar('PACKAGECONFIG_CONFARGS') or '').split()) else 'not-applicable-config: ngx_http_v3_module is not enabled'}"
CVE_STATUS[CVE-2026-60005] = "${@ 'unpatched' if '--with-http_slice_module' in ( (d.getVar('EXTRA_OECONF') or '').split() + (d.getVar('PACKAGECONFIG_CONFARGS') or '').split()) else 'not-applicable-config: ngx_http_slice_module is not enabled' }"
