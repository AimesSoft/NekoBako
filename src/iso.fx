// 地表位于 XZ 平面，格心坐标为整数。相机朝向固定，平移单位为世界格。
module neko.iso : sim
use neko.app.*

struct Cell { x: i32, z: i32 }
struct Point { x: fix, y: fix }
resource lens {
    x: fix
    z: fix
    half_width: fix
    zoom: fix
    diameter: fix
    shift_x: fix
    shift_y: fix
}

fn frame_grid(diameter: i32) {
    world.lens.diameter = fix(max(diameter, 1))
    world.lens.x = 0.0
    world.lens.z = 0.0
    world.lens.zoom = 1.0
    fit()
}

// 2:1 菱形。每次窗口变化时按地图直径重新取景。
fn fit() {
    alias cam = world.lens
    let available = min(fix(world.device.width), fix(world.device.height) * 1.6)
    cam.half_width = max(1.0, available * cam.zoom / (cam.diameter * 2.0 + 4.0))
}

system fit_viewport in input after poll {
    if world.lens.diameter > 0.0 { fit() }
}

fn project(x: fix, z: fix) -> Point {
    let dx = x - world.lens.x
    let dz = z - world.lens.z
    let hw = world.lens.half_width
    Point {
        x: fix(world.device.width) * (0.5 + world.lens.shift_x) + (dx - dz) * hw
        y: fix(world.device.height) * (0.5 + world.lens.shift_y) + (dx + dz) * hw * 0.5
    }
}

fn unproject(px: fix, py: fix) -> Cell {
    let hw = max(world.lens.half_width, 1.0)
    let a = (px - fix(world.device.width) * (0.5 + world.lens.shift_x)) / (2.0 * hw)
    let b = (py - fix(world.device.height) * (0.5 + world.lens.shift_y)) / hw
    Cell {
        x: i32(floor(world.lens.x + b + a + 0.5))
        z: i32(floor(world.lens.z + b - a + 0.5))
    }
}

fn pan(dx: fix, dy: fix) {
    alias cam = world.lens
    let hw = max(cam.half_width, 1.0)
    let limit = cam.diameter * 0.5
    cam.x = clamp(cam.x - (dy + dx * 0.5) / hw, -limit, limit)
    cam.z = clamp(cam.z - (dy - dx * 0.5) / hw, -limit, limit)
}

fn zoom_by(steps: i32) {
    world.lens.zoom = clamp(world.lens.zoom + fix(steps) * 0.125, 0.5, 3.0)
    fit()
}

// 把沙盘中心移到指定的视口比例，同时保留手动平移。
fn compose(x: fix, y: fix) {
    world.lens.shift_x = x - 0.5
    world.lens.shift_y = y - 0.5
}

// 先按屏幕锚点记录相机中心的偏移，再用缩放后的格宽抵消这段偏移。
// 不经过 Cell 的整数取整，所以拉近和拉远不会跳格。
fn zoom_at(steps:i32, px:fix, py:fix) {
    let old=max(world.lens.half_width,1.0)
    let origin_x=fix(world.device.width)*(0.5+world.lens.shift_x)
    let origin_y=fix(world.device.height)*(0.5+world.lens.shift_y)
    zoom_by(steps)
    let change=1.0-world.lens.half_width/old
    pan((px-origin_x)*change,(py-origin_y)*change)
}

// upright 精灵的脚底锚点投到屏幕，再换算成原图行列。指针使用物理像素。
// pixels 与长对角线的源像素宽度对应。画片的 1.1547 竖向拉伸已被俯角抵消。
fn sprite_texel(px:fix,py:fix,wx:fix,wz:fix,rise:fix,width:i32,height:i32,scale:fix,pixels:i32=48)->i32{
    if scale<=0.0 or width<=0 or height<=0 or pixels<=0 {return -1}
    let foot=project(wx,wz)
    let half=max(1.0,world.lens.half_width)
    let unit=half*2.0*scale/fix(pixels)
    let u=i32(floor((px-foot.x)/unit+fix(width)*0.5))
    if u<0 or u>=width {return -1}
    let v=i32(floor((py-foot.y+rise*1.2247448714*half)/unit))+height
    if v<0 or v>=height {-1} else {v*width+u}
}

// 低位在前，每个 ASCII 字符保存 6 个像素的透明度测试结果。
// 字符表为 0-9 A-Z a-z - _。模拟不读取 GPU 纹理，回放和窗口使用同一份数据。
fn has_pixel(silhouette:Text,index:i32)->bool{
    if index<0 {return false}
    let bit=text_take(text_drop(silhouette,index/6),1)
    if bit=="" {return false}
    match index%6 {
        0=>text_contains("13579BDFHJLNPRTVXZbdfhjlnprtvxz_",bit)
        1=>text_contains("2367ABEFIJMNQRUVYZcdghklopstwx-_",bit)
        2=>text_contains("4567CDEFKLMNSTUVabcdijklqrstyz-_",bit)
        3=>text_contains("89ABCDEFOPQRSTUVefghijkluvwxyz-_",bit)
        4=>text_contains("GHIJKLMNOPQRSTUVmnopqrstuvwxyz-_",bit)
        _=>text_contains("WXYZabcdefghijklmnopqrstuvwxyz-_",bit)
    }
}
