// 把这个测试本身作为独立模组，检查输入系统之后的相机与负坐标格心。
module test.picking : sim
use neko.app.*
use neko.iso.*

resource checks { count: i32, errors: i32 }

system verify in pre_update {
    if world.time.frame == 1 { frame_grid(11) }
    if world.time.frame == 2 { pan(104.5, -43.0) }
    if world.time.frame == 3 { zoom_by(7) }
    for x in -5..6 {
        for z in -5..6 {
            let pos = project(fix(x), fix(z))
            let cell = unproject(pos.x, pos.y)
            if cell.x != x or cell.z != z { world.checks.errors += 1 }
            world.checks.count += 1
        }
    }
}
