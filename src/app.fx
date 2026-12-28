// NekoBako 依赖 Faux 的 ECS 和静态系统排序，插件共享同一份 world。
module neko.app : sim
use std.game.*
use wgpu.input.InputEvent

phase input
phase pre_update after input
phase update after pre_update
phase post_update after update

struct TimeState {
    frame: i32
    delta: fix
    elapsed: fix
}
var time: TimeState = default

struct DeviceState {
    width: i32
    height: i32
    // 二档后端没有 Set<Text> 布局，同时按下的键通常只有几个。
    held: [Text]
    // 按接收次序保存，去掉键盘自动重复与时钟事件。
    actions: [InputEvent]
}
var device: DeviceState = default

system poll in input {
    alias clock = time
    alias dev = device
    if clock.frame == 0 {
        dev.width = 960
        dev.height = 600
    }
    clock.frame += 1
    // fauxc 的无窗模式不发 Tick，默认每步 50ms，与 GPU 离屏模式一致。
    clock.delta = 0.05
    dev.actions.clear()
    for ev in inputs::<InputEvent>() {
        match ev {
            InputEvent.Tick(dt) => { clock.delta = clamp(dt, 0.0, 0.25) }
            InputEvent.Resize(w, h) => {
                dev.width = max(w, 1)
                dev.height = max(h, 1)
            }
            InputEvent.Key(k, down) => {
                if down {
                    if not dev.held.contains(k) {
                        dev.held.push(k)
                        dev.actions.push(ev)
                    }
                } else {
                    for i in 0..dev.held.len() {
                        if dev.held[i] == k {
                            // held 无顺序要求。先取尾元素再弹出，避开二档对 pop()! 的位置检查。
                            let last = dev.held.len() - 1
                            if i < last { dev.held[i] = dev.held[last] }
                            dev.held.pop()
                            break
                        }
                    }
                    dev.actions.push(ev)
                }
            }
            _ => { dev.actions.push(ev) }
        }
    }
    clock.elapsed += clock.delta
}
