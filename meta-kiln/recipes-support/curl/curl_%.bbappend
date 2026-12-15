# Buildroot's libcurl: no IDN (libidn2 and libunistring are not in it)
PACKAGECONFIG:remove:kiln = "libidn"
