# Buildroot's nginx in neptune4max_defconfig: default modules plus
# BR2_PACKAGE_NGINX_HTTP_GUNZIP_MODULE; no SSL module (not selected there)
PACKAGECONFIG:kiln = "fastcgi scgi uwsgi gunzip ${@bb.utils.filter('DISTRO_FEATURES', 'ipv6', d)}"
