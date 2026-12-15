# As Buildroot's network-manager in neptune4max_defconfig: no crypto library
# (no gnutls or nss in the image: -Dcrypto=null), no ifupdown plugin, nmcli,
# Wi-Fi through wpa_supplicant, connectivity check with libcurl
PACKAGECONFIG = "readline crypto-null nmcli wifi concheck"
