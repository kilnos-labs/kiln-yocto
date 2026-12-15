# Buildroot's pillow (BR2_PACKAGE_PYTHON_PILLOW, nothing else selected):
# zlib and jpeg only; no tiff, freetype, lcms, openjpeg in that image.
# The :kiln override replaces the recipe's whole list.
# python3-pillow-native draws Kiln's screens at build time (ad5x-system:
# tools/make_install_screens.py, ImageFont.truetype): FreeType there, as on
# Kiln's builder (Debian's Pillow); no raqm (the builder's has it: text may
# be laid out by Pillow's basic engine instead)
KILN_PILLOW_FREETYPE = "disable"
KILN_PILLOW_FREETYPE:class-native = "enable"
PEP517_BUILD_OPTS:kiln = " \
    -C platform-guessing=disable \
    -C zlib=enable \
    -C jpeg=enable \
    -C tiff=disable \
    -C freetype=${KILN_PILLOW_FREETYPE} \
    -C raqm=disable \
    -C lcms=disable \
    -C jpeg2000=disable \
    -C webp=disable \
    -C webpmux=disable \
    -C imagequant=disable \
"
KILN_PILLOW_DROP = "tiff freetype lcms openjpeg"
KILN_PILLOW_DROP:class-native = "tiff lcms openjpeg"
DEPENDS:remove:kiln = "${KILN_PILLOW_DROP}"
