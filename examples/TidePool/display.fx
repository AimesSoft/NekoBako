module pool.display : view
use wgpu.gfx.*
use neko.app.*
use neko.voxels.*
use neko.flow.*
use neko.orbit.*
use neko.render.*
use pool.*

fn tint(m:i32,k:i32,y:i32)->Color{
    if m==25 {
        let pulse=f32(volume_at(k,y))*0.023
        return Color.rgb(0.07,0.49+pulse,0.79+pulse)
    }
    if m==64 {return Color.rgb(1.0,0.42,0.19)}
    if m==1 {return Color.rgb(0.19,0.75,0.53)}
    if m==2 {return Color.rgb(1.0,0.82,0.43)}
    if k%2==0 {Color.rgb(0.31,0.39,0.56)}else{Color.rgb(0.36,0.46,0.61)}
}
system draw_pool in render {
    clear(Color.rgb(0.055,0.09,0.18))
    begin_iso()
    light(0.32,0.89,0.62,0.77,0.51)
    for x in -5..6 {
        for z in -4..5 {
            let k=cell(x,z)
            for y in -1..(slice_top(k)+1){
                let m=tile_at(k,y)
                if m==0 {continue}
                let gap=flow_gap(k,y)
                draw_box(f32(x),f32(level(y)-(slab+gap)*0.5),f32(z),
                    1.0,f32(slab-gap),1.0,tint(m,k,y))
            }
        }
    }
    let h=world.tank.cursor
    if scope(h.k) and east(h.k)!=0 {
        draw_box_wireframe(f32(east(h.k)),f32(level(h.y)-0.28),f32(south(h.k)),
                           1.01,0.57,1.01,Color.rgb(1.0,0.95,0.67))
    }
}
system label_pool in hud {
    draw_text_2d(32.0,28.0,"TIDE POOL   /   "+format(world.tank.water_cells)+" flowing voxels",Color.rgb(0.77,0.98,0.92),2.0)
    draw_text_2d(32.0,58.0,if world.tank.open {"Sluice open"}else{"Sluice closed"},Color.rgb(1.0,0.77,0.42),1.5)
    draw_text_2d(32.0,f32(world.device.height)-45.0,"SPACE gate     LMB add sand     RMB dig     G gravity     V slice", Color.rgb(0.77,0.86,0.96),1.5)
}
