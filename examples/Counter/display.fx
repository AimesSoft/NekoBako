module counter.display : view
use std.game.*
use counter.Counter
use wgpu.gfx.*

system draw_counter in render {
    clear(Color.rgb(0.04, 0.08, 0.13))
    for (_, item) in query1::<Counter>() {
        draw_text_2d(32.0, 32.0, "Counter " + format(item.value), Color.rgb(0.4, 0.9, 0.85), 3.0)
    }
}
