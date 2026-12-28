module neko.blockview : view
use neko.app.*
use neko.render.*
use neko.iso.*
use neko.voxels.*
use neko.flow.*
use neko.orbit.*
use wgpu.gfx.*

fn face_visible(k:i32,y:i32,drop:fix)->bool{
    if k<0 or world.vox.roof[k]<y or world.vox.floor[k]>y {return true}
    if world.vox.mixed[k] and tile_at(k,y)==0 {return true}
    if world.vox.roof[k]==y or world.vox.mixed[k]{return flow_gap(k,y)>drop}
    false
}
fn block_tex(m:i32,x:i32,z:i32)->i32{
    if m>=64 {return face_art(m,false)}
    if m==1 or m==2 {
        let n=((x+24)*47+(z+24)*71+(x*z+576)*3)%7
        if n==2 or n==6 {return 730+m}
        if n==1 {return 732+m}
        if n==3 {return 734+m}
    }
    if m==4 or m==15 {
        let a=x+24
        let b=z+24
        let index=(a*13+b*7+(a*b+3*a+b*b)/5)%16
        if index!=0 {return (if m==4 {737} else {744})+index%7}
    }
    600+m
}
fn bake_column(k:i32){
    alias v=world.vox
    let h=slice_top(k)
    var lo=v.floor[k]
    if h<lo {return}
    if not world.section.enabled and v.depth[k]!=0 {
        lo=max(v.sea,lo)
        if h<lo {return}
    }
    let xp=next_to(k,0)
    let zp=next_to(k,2)
    let xm=next_to(k,1)
    let zm=next_to(k,3)
    if not v.mixed[k] and xp>=0 and zp>=0 and xm>=0 and zm>=0 and not v.mixed[xp] and not v.mixed[xm] and not v.mixed[zp] and not v.mixed[zm] {
        lo=max(lo,min(h,1+min(min(v.roof[xp],v.roof[xm]),min(v.roof[zp],v.roof[zm]))))
    }
    let x=east(k)
    let z=south(k)
    for y in lo..(h+1){
        let m=tile_at(k,y)
        if m==0 {continue}
        var mask=if y==h or v.mixed[k] and tile_at(k,y+1)==0 {1} else {0}
        let drop=if liquid(m) {flow_gap(k,y)}else{0.0}
        if face_visible(xp,y,drop){mask+=16}
        if face_visible(zp,y,drop){mask+=4}
        if face_visible(xm,y,drop){mask+=32}
        if face_visible(zm,y,drop){mask+=8}
        if mask==0 {continue}
        let tint=if world.section.enabled and y==h and h<v.roof[k] {Color.rgb(0.92,0.92,0.98)} else {Color.rgb(1.0,1.0,1.0)}
        draw_box(f32(x),f32(level(y)-(slab+drop)*0.5),f32(z),1.0,f32(slab-drop),1.0,tint,block_tex(m,x,z),face_art(m,true),-1,mask)
    }
}
fn bake_chunk(n:i32){
    let ox=n/6*8
    let oz=n%6*8
    for a in ox..(ox+8){
        for b in oz..(oz+8){bake_column(a*48+b)}
    }
}
// 模组可为自定义几何关闭批量提交，逐格路径也是画面对照测试的基准。
fn packed_mesh()->bool {true}
fn region_revisions(){
    var versions:[i32]=[]
    var pending=false
    for n in 0..36 {
        let label=200+n
        let rev=(world.vox.revision[n]%50000000)*33+world.section.cap+9
        if mesh_cached(label,rev){versions.push(-1)}
        else {versions.push(rev)
            pending=true}
        draw_mesh(label)
    }
    if not pending {return}
    var art:[i32]=[]
    art.push(1)
    art.push(731)
    art.push(2)
    art.push(2)
    art.push(732)
    art.push(2)
    art.push(4)
    art.push(737)
    art.push(1)
    art.push(15)
    art.push(744)
    art.push(1)
    if world.masonry.count>0 {
        for n in 0..64 {
            art.push(world.masonry.fronts[n])
            art.push(world.masonry.sides[n])
        }
    }
    var gaps:[fix]=[]
    for i in 0..32 {
        gaps.push(liquid_depth(i<16,i%16))
    }
    voxel_batch(200,world.section.cap,world.vox.sea,slab,world.streams.water,world.streams.lava,
        600,664,world.vox.layers,world.streams.weights,world.vox.depth,versions,art,gaps)
}
fn terrain(){
    if packed_mesh(){region_revisions()
        return}
    for n in 0..36 {
        let label=200+n
        let rev=(world.vox.revision[n]%50000000)*33+world.section.cap+9
        if not mesh_cached(label,rev){
            begin_mesh(label,rev)
            bake_chunk(n)
            end_mesh()
        }
        draw_mesh(label)
    }
}
fn tide_map(){
    for n in 0..192 {
        let k=n*4
        environment_data(64+n,f32(world.vox.coast[k]),f32(world.vox.coast[k+1]),f32(world.vox.coast[k+2]),f32(world.vox.coast[k+3]))
    }
}
