# libsqlite3 as Kiln's Buildroot builds it for the X2600 printers
# (package/sqlite with no BR2_PACKAGE_SQLITE_* options: threadsafe, math and percentile
# functions, load-extension; no FTS3/4/5, R*Tree or column metadata).
# Its only user in the image (as in Buildroot's) is Python's _sqlite3
# (Moonraker's database); neither Moonraker 0.11.0+git11 nor the Kiln tree
# uses FTS, R*Tree or column metadata; load-extension stays (_sqlite3
# links sqlite3_enable_load_extension). Measured: +477,012 B vs Buildroot
# before this
PACKAGECONFIG:x2600 = "dyn_ext"
CFLAGS:remove:x2600 = "-DSQLITE_ENABLE_COLUMN_METADATA"
