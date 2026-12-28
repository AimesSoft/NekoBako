module pool : sim
use wgpu.input.*
use neko.app.*
use neko.voxels.*
use neko.flow.*
use neko.iso.*
use neko.orbit.*

resource tank {
    cursor:Hit
    x:fix
    y:fix
    pointed:bool
    open:bool
    paused:bool
    water_cells:i32
    outlet:i32
    sand_y:i32
}

fn falling()->i32 {50}
fn scope(k:i32)->bool {k>=0 and abs(east(k))<5 and abs(south(k))<4}

fn setup(){
    init_blocks()
    world.vox.sea=-8
    fluid_setup(25,26,15,2,24)
    gravity_rule(falling())
    frame_grid(13)
    compose(0.5,0.55)
    cut_to(23)
    new_matter(64,"Brass",611,675,0)
    world.tank.cursor.k=-1
    world.tank.paused=falling()==0
    // 单层石地、两座相连的小池和一道铜闸。水源悬在左池上方。
    for x in -5..6 {
        for z in -4..5 {
            let k=cell(x,z)
            tile_write(k,-1,4)
            if abs(x)==5 or abs(z)==4 or x==0 {
                tile_write(k,0,if x==0 and z==0 {64}else{1})
            }
        }
    }
    material_edit(cell(-3,0),4,25)
    material_edit(cell(3,1),5,2)
}
fn sluice(){
    world.tank.open=not world.tank.open
    material_edit(cell(0,0),0,if world.tank.open {0}else{64})
}

system play in update {
    alias pool=world.tank
    for ev in world.device.actions {
        match ev {
            InputEvent.Key(name,down)=>{
                if down and name=="Space" {sluice()}
                if down and name=="KeyG" {
                    pool.paused=not pool.paused
                    gravity_rule(if pool.paused {0}else{max(1,falling())})
                }
                if down and name=="KeyV"{cut_to(if world.section.enabled {23}else{0})}
            }
            InputEvent.PointerPos(x,y)=>{
                pool.pointed=true
                pool.x=fix(x)
                pool.y=fix(y)
            }
            InputEvent.MouseButton(button,down)=>{
                let p=pick(pool.x,pool.y)
                if down and pool.pointed and scope(p.k) and east(p.k)!=0 {
                    if button==0 and p.y<7 {material_edit(p.k,p.y+1,2)}
                    else if button==2 and p.y>=0 {material_edit(p.k,p.y,0)}
                }
            }
            InputEvent.Wheel(n)=>zoom_by(n)
            _=>{}
        }
    }
    flow_step(world.time.delta)
    if pool.pointed {pool.cursor=pick(pool.x,pool.y)}
    pool.water_cells=world.streams.volume
    pool.outlet=tile_at(cell(1,0),0)
    pool.sand_y=peek(cell(3,1))
}
