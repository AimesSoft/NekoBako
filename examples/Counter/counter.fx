module counter : sim
use neko.app.*

component Counter { value: i32 }

fn setup() {
    spawn(Counter { value: 0 })
}

fn increment() -> i32 { 1 }

system count in update {
    for (_, item) in query(&Counter) {
        item.value += increment()
    }
}
