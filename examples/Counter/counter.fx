module counter : sim
use std.game.*
use neko.app.*

struct Counter { value: i32 }
impl Component for Counter {}

fn setup() {
    spawn(Counter { value: 0 })
}

fn increment() -> i32 { 1 }

system count in update {
    for (_, item) in query1::<&Counter>() {
        item.value += increment()
    }
}
