# As Buildroot's network-manager in neptune4max_defconfig: no crypto library
# (no gnutls or nss in the image: -Dcrypto=null), no ifupdown plugin, nmcli,
# Wi-Fi through wpa_supplicant, connectivity check with libcurl
PACKAGECONFIG:kiln = "readline crypto-null nmcli wifi concheck"
# Buildroot passes no firewall default: NetworkManager picks one at run time
# (none in either image); OE's default recommends nftables
NETWORKMANAGER_FIREWALL_DEFAULT:kiln = ""
