// GLES 画布会把主贴图和法线贴图绑定到这两个位置。在 16 槽设备上材料
// 的第九、第十张图会读到白图和默认法线。仅占位，不从这两个槽采样。
// 引用此文件前应恰好声明 8 个 sampler，包含嵌套的 include。
uniform sampler2D canvas_texture_unit;
uniform sampler2D canvas_normal_unit;
