# libsqlite3 as on the AD5X (meta-ad5x's bbappend; creator5_defconfig has
# no BR2_PACKAGE_SQLITE_* options either): the same values as :ad5x, so
# the tune-arch recipe keeps one signature and one package for both
PACKAGECONFIG:creator5 = "dyn_ext"
CFLAGS:remove:creator5 = "-DSQLITE_ENABLE_COLUMN_METADATA"
