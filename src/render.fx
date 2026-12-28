module neko.render : view
use neko.app.*
use neko.iso.*
use wgpu.gfx.*

// 45° 方位，30° 俯角。与 neko.iso 的 2:1 投影共享格宽。
const yaw_iso: f32 = 0.7853981634
const pitch_iso: f32 = -0.5235987756

fn begin_iso() {
    let span = f32(world.device.height) * 0.70710678 / max(f32(world.lens.half_width), 1.0)
    let off_x = f32(world.lens.shift_x) * f32(world.device.width) * 0.5 / max(f32(world.lens.half_width), 1.0)
    let off_y = f32(world.lens.shift_y) * f32(world.device.height) / max(f32(world.lens.half_width), 1.0)
    camera_orthographic(f32(world.lens.x) - off_x - off_y + 39.191836, 32.0,
                        f32(world.lens.z) + off_x - off_y + 39.191836, yaw_iso, pitch_iso, span)
}

// 只提交旋转后朝相机的 +Z 面。精灵参与 3D 深度测试，坐标为脚底锚点。
fn billboard(x: f32, y: f32, z: f32, w: f32, h: f32, tint: Color, slot: i32 = -1) {
    draw_box_rotated(x - h * 0.1767767, y + h * 0.4330127, z - h * 0.1767767,
                     w, h, 0.001, pitch_iso, yaw_iso, 0.0, tint, -1, slot, -1, 4)
}

// 竖直精灵和菱形地块使用同一份原始点阵尺寸。pixels 是菱形长对角线的像素数。
// 竖直放置的画片可参与水面镜像，避免俯仰角使脚底倒影漂移。
fn upright(x: f32, y: f32, z: f32, w: f32, h: f32, slot: i32, tint: Color) {
    let tall = h * 1.15470054
    draw_box_rotated(x, y + tall * 0.5, z, w, tall, 0.001,
                     0.0, yaw_iso, 0.0, tint, -1, slot, -1, 4)
}

fn diamond_tile(x: f32, y: f32, z: f32, size: f32, slot: i32, tint: Color) {
    let side = size * 1.41421356
    draw_box_rotated(x, y, z, side, side, 0.001,
                     -1.57079633, yaw_iso, 0.0, tint, -1, slot, -1, 4)
}
