# Buildroot's pillow (BR2_PACKAGE_PYTHON_PILLOW, nothing else selected):
# zlib and jpeg only; no tiff, freetype, lcms, openjpeg in that image.
# The recipe adds its list with +=, so this replaces the whole list
PEP517_BUILD_OPTS = " \
    -C platform-guessing=disable \
    -C zlib=enable \
    -C jpeg=enable \
    -C tiff=disable \
    -C freetype=disable \
    -C lcms=disable \
    -C jpeg2000=disable \
    -C webp=disable \
    -C webpmux=disable \
    -C imagequant=disable \
"
DEPENDS:remove = "tiff freetype lcms openjpeg"
