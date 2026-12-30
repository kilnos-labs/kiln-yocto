# libsqlite3 as Buildroot builds it without options: no FTS, R*Tree or column
# metadata, which nothing on the printer uses (as meta-kiln-x2600)
PACKAGECONFIG:r528 = "dyn_ext"
CFLAGS:remove:r528 = "-DSQLITE_ENABLE_COLUMN_METADATA"
