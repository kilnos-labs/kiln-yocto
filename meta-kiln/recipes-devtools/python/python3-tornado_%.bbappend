# Buildroot's python-tornado: no certifi or pycurl (tornado's curl client is
# optional; Moonraker uses the simple HTTP client)
RDEPENDS:${PN}:remove:kiln = "python3-certifi python3-pycurl"
