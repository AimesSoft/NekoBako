// 把这个测试本身作为独立模组，检查输入系统之后的相机与负坐标格心。
module test.picking : sim
use std.game.*
use neko.app.*
use neko.iso.*

struct ChecksState { count: i32, errors: i32 }
var checks: ChecksState = default

system verify in pre_update {
    if time.frame == 1 { frame_grid(11) }
    if time.frame == 2 { pan(104.5, -43.0) }
    if time.frame == 3 { zoom_by(7) }
    for x in -5..6 {
        for z in -5..6 {
            let pos = project(fix(x), fix(z))
            let cell = unproject(pos.x, pos.y)
            if cell.x != x or cell.z != z { checks.errors += 1 }
            checks.count += 1
        }
    }
}
