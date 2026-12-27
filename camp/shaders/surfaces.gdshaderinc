// The scanned surfaces of the dugout, one layer per material. Order as in camp/tools/forge.gd.
uniform sampler2DArray surface_color : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray surface_detail : filter_linear_mipmap, repeat_enable;

const float FROST_LAYER = 12.0;
const float TIN_LAYER = 13.0;
