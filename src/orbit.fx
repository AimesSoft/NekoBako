module neko.orbit : sim
use neko.voxels.*
use neko.flow.*
use neko.iso.*
use neko.app.*

// 等距视图的水平面。顶点在 y=0 时离海面 0.21 格。
const slab:fix=0.56
const rise:fix=1.2247448714
resource section {
    cap:i32
    start_y:i32
    enabled:bool
    version:i32
}
fn cut_to(y:i32) {
    let limit=clamp(y,-8,23)
    if limit!=world.section.cap {
        world.section.cap=limit
        world.section.enabled=limit<23
        world.section.version=(world.section.version+1)%1000
    }
}
fn level(y:i32)->fix {fix(y)*slab}
fn waterline()->fix{level(world.vox.sea)-0.218}
fn at_height(x:fix,y:fix,z:fix)->Point{
    var p=project(x,z)
    p.y-=y*rise*world.lens.half_width
    p
}
fn slice_top(k:i32)->i32{
    if k<0 or k>=2304 {return -9}
    let high=world.vox.roof[k]
    if high<=world.section.cap {return high}
    if world.vox.floor[k]>world.section.cap {return -9}
    if not world.vox.mixed[k] {return world.section.cap}
    for i in 0..(world.section.cap+9){
        if tile_at(k,world.section.cap-i)>0 {return world.section.cap-i}
    }
    -9
}
fn on_top(k:i32)->fix {
    let y=slice_top(k)
    let h=level(y)-flow_gap(k,y)
    if wet(k) and not world.section.enabled {max(waterline(),h)}
    else {h}
}
fn ray_origin(px:fix,py:fix,h:fix)->Point {
    let width=max(1.0,world.lens.half_width)
    let u=(px-fix(world.device.width)*(0.5+world.lens.shift_x))*0.5/width
    let v=(py-fix(world.device.height)*(0.5+world.lens.shift_y))/width+h*rise
    Point{x:world.lens.x+v+u,y:world.lens.z+v-u}
}
fn under(px:fix,py:fix,h:fix)->i32{
    let ray=ray_origin(px,py,h)
    cell(i32(floor(ray.x+0.5)),i32(floor(ray.y+0.5)))
}
// side 0 为顶面，1 和 2 为向着镜头的两侧，3 为海面或空格。
// 用连续射线求侧面进入顺序，避免沿高塔墙根点到后面的东西。
fn pick(px:fix,py:fix)->Hit{
    let cap=world.section.cap
    // 干井射线继续到岩盘，只有水真正覆盖视线才停在海面。
    let surface_cell=if world.section.enabled {-1} else {under(px,py,waterline())}
    let ocean=not world.section.enabled and wet(surface_cell)
    let low=if ocean {world.vox.sea} else {-8}
    let startp=ray_origin(px,py,level(cap))
    let delta=slab*rise
    var x=startp.x+0.5
    var z=startp.y+0.5
    for n in 0..(cap-low+1){
        let y=cap-n
        var a=i32(floor(x))
        var b=i32(floor(z))
        let dx=x-fix(a)
        let dz=z-fix(b)
        let k=cell(a,b)
        if peek(k)>=y and tile_at(k,y)>0 {return Hit{k:k,y:y,side:0}}
        let dist=if y==low and ocean {0.218*rise} else {delta}
        let cross_x=dx<=dist
        let cross_z=dz<=dist
        if cross_x or cross_z {
            let first=dx<dz
            if first {a-=1} else {b-=1}
            let j=cell(a,b)
            if peek(j)>=y and tile_at(j,y)>0 {return Hit{k:j,y:y,side:if first {1} else {2}}}
            if cross_x and cross_z {
                if first {b-=1} else {a-=1}
                let last=cell(a,b)
                if peek(last)>=y and tile_at(last,y)>0 {return Hit{k:last,y:y,side:if first {2} else {1}}}
            }
        }
        x-=delta
        z-=delta
    }
    let plane=if world.section.enabled {cap} else {world.vox.sea}
    let final_k=if world.section.enabled {under(px,py,level(cap))}else{surface_cell}
    Hit{k:final_k,y:plane,side:3}
}
fn add_target(hit:Hit)->Hit {
    let y=if hit.side==0 {hit.y+1} else {hit.y}
    let k=if hit.k<0 {-1} else if hit.side==1 {next_to(hit.k,0)} else if hit.side==2 {next_to(hit.k,2)} else {hit.k}
    Hit{k:k,y:y,side:0}
}
fn drag_view(dx:fix,dy:fix){
    let hw=max(1.0,world.lens.half_width)
    world.lens.x=clamp(world.lens.x-(dy+0.5*dx)/hw,-29.0,29.0)
    world.lens.z=clamp(world.lens.z-(dy-0.5*dx)/hw,-29.0,29.0)
}
fn magnify(steps:i32,px:fix,py:fix){
    let before=world.lens.half_width
    world.lens.zoom=clamp(world.lens.zoom+fix(steps)*max(0.1,world.lens.zoom*0.14),0.54,5.0)
    fit()
    let ratio=1.0-world.lens.half_width/max(before,1.0)
    drag_view((px-fix(world.device.width)*(0.5+world.lens.shift_x))*ratio,(py-fix(world.device.height)*(0.5+world.lens.shift_y))*ratio)
}
