module neko.voxels : sim

// X、Z 为 -24..23，Y 为 -8..23。列按 8 层一个 i64 保存，低层在低端。
// 每字的低 48 位沿用六位编码，高 8 位逐层补一位，旧岛自然解码到 0..63。
// 第 0 号材料始终为空气。网格按 8×8 列缓存，发生变化时只重烘相邻块。
const map_span:i32=48
const land_size:i32=2304
const below:i32=-8
const above:i32=23
const area_size:i32=73728

// 64..127 由游戏在运行中登记。编号和贴图槽位随岛保存。
resource masonry {
    names:[Text;64]
    fronts:[i32;64]
    sides:[i32;64]
    makers:[i32;64]
    count:i32
}
fn new_matter(m:i32,name:Text,top:i32,side:i32,maker:i32){
    if m<64 or m>127 or name=="" or top<1 or side<1 {return}
    alias lib=world.masonry
    let i=m-64
    let refresh=i<lib.count and (lib.fronts[i]!=top or lib.sides[i]!=side)
    lib.names[i]=name
    lib.fronts[i]=top
    lib.sides[i]=side
    lib.makers[i]=maker
    lib.count=max(lib.count,i+1)
    if refresh {
        alias v=world.vox
        v.serial=if v.serial>2000000000 {1}else{v.serial+1}
        for j in 0..36 {v.revision[j]=v.serial}
    }
}
fn face_art(m:i32,side:bool)->i32{
    if m>=64 and m<64+world.masonry.count {
        let pic=if side {world.masonry.sides[m-64]}else{world.masonry.fronts[m-64]}
        if pic>0 {return pic}
    }
    (if side {664}else{600})+clamp(m,1,63)
}
fn upper_factor(n:i32)->i64{
    let digit=match n {0=>1,1=>2,2=>4,3=>8,4=>16,5=>32,6=>64,_=>128}
    i64(digit)*16777216*16777216
}
struct Hit { k:i32, y:i32, side:i32 }
resource vox {
    layers:[i64;9216]
    roof:[i32;2304]
    floor:[i32;2304]
    mixed:[bool;2304]
    props:[i32;2304]
    glows:[i32;2304]
    pieces:[i32]
    lamps:[i32]
    depth:[i32;2304]
    coast:[i32;768]
    revision:[i32;36]
    factor:[i64;8]
    serial:i32
    sea:i32
    intakes:[i32]
    water_queue:[i32]
    offset:i32
    elapsed:fix
}
fn init_blocks(){
    alias v=world.vox
    var a:i64=1
    for i in 0..8 {v.factor[i]=a
        a*=64}
    for k in 0..2304 {
        v.roof[k]=-9
        v.floor[k]=24
        v.mixed[k]=false
        v.depth[k]=0
        v.props[k]=0
        v.glows[k]=0
    }
    v.serial+=1
    for i in 0..36 {v.revision[i]=v.serial}
    v.water_queue.clear()
    v.intakes.clear()
    v.offset=0
    v.elapsed=0.0
    v.pieces.clear()
    v.lamps.clear()
}
fn cell(x:i32,z:i32)->i32 {
    if x< -24 or z< -24 or x>23 or z>23 {-1} else {(x+24)*48+z+24}
}
fn east(k:i32)->i32 {k/48-24}
fn south(k:i32)->i32 {k%48-24}
fn tile_at(k:i32,y:i32)->i32 {
    if k<0 or k>=2304 or y< -8 or y>23 {return 0}
    let n=(y+8)%8
    let row=world.vox.layers[k*4+(y+8)/8]
    let lo=i32(row/world.vox.factor[n]%64)
    if row>=i64(16777216)*16777216 {lo+64*i32(row/upper_factor(n)%2)}else{lo}
}
fn peek(k:i32)->i32 {if k>=0 and k<2304 {world.vox.roof[k]} else {-9}}
fn surface(x:i32,z:i32)->i32 {peek(cell(x,z))}
fn wet(k:i32)->bool {k<0 or k>=2304 or world.vox.depth[k]>0}
fn packed(k:i32,y:i32)->i32 {k*32+y+8}
fn next_to(k:i32,side:i32)->i32{
    if side==0 {if k/48==47 {-1} else {k+48}}
    else if side==1 {if k/48==0 {-1} else {k-48}}
    else if side==2 {if k%48==47 {-1} else {k+1}}
    else {if k%48==0 {-1} else {k-1}}
}
fn dirty(k:i32){
    alias v=world.vox
    let x=k/48
    let z=k%48
    let region=x/8*6+z/8
    v.serial=if v.serial>2000000000 {1} else {v.serial+1}
    v.revision[region]=v.serial
    if x%8==0 and x>0 {v.revision[region-6]=v.serial}
    if x%8==7 and x<47 {v.revision[region+6]=v.serial}
    if z%8==0 and z>0 {v.revision[region-1]=v.serial}
    if z%8==7 and z<47 {v.revision[region+1]=v.serial}
}
fn tile_write(k:i32,y:i32,m:i32){
    alias v=world.vox
    if k<0 or k>=2304 or m<0 or m>=64+world.masonry.count or m>127 or y< -8 or y>23 {return}
    let old=tile_at(k,y)
    if old==m {return}
    let n=(y+8)%8
    var delta=i64(m%64-old%64)*v.factor[n]
    if m/64!=old/64 {delta+=i64(m/64-old/64)*upper_factor(n)}
    v.layers[k*4+(y+8)/8]+=delta
    let prev=v.roof[k]
    if m>0 {
        if prev>=-8 and (y>prev+1 or y<v.floor[k]-1) {v.mixed[k]=true}
        v.roof[k]=max(y,prev)
        v.floor[k]=min(y,v.floor[k])
    } else {
        if y==prev {
            var high=-9
            for i in 0..(prev+8) {
                let at=prev-1-i
                if tile_at(k,at)!=0 {high=at
                    break}
            }
            v.roof[k]=high
        } else {v.mixed[k]=true}
        if y==v.floor[k] {
            v.floor[k]=24
            for i in (y+1)..24 {
                if tile_at(k,i)>0 {v.floor[k]=i
                    break}
            }
        }
        if v.roof[k]==-9 {v.mixed[k]=false}
    }
    dirty(k)
}

fn member(list:inout [i32],k:i32,add:bool){
    if add {list.push(k)
        return}
    for i in 0..list.len(){
        if list[i]==k {
            if i+1<list.len(){list[i]=list[list.len()-1]}
            list.pop()
            break
        }
    }
}
fn set_prop(k:i32,value:i32){
    if k<0 or k>=2304 or value<0 or value>=33792 or value%1024>511 {return}
    let prev=world.vox.props[k]
    if prev==value{return}
    if prev==0 or value==0 {member(&world.vox.pieces,k,value!=0)}
    world.vox.props[k]=value
}
fn set_glow(k:i32,value:i32){
    if k<0 or k>=2304 or value<0 or value>255{return}
    let prev=world.vox.glows[k]
    if prev==value {return}
    if prev==0 or value==0 {member(&world.vox.lamps,k,value!=0)}
    world.vox.glows[k]=value
}
fn floor_y(k:i32)->i32 {
    if k<0 or k>=2304 {return world.vox.sea}
    if wet(k){max(world.vox.sea-1,world.vox.roof[k])} else {world.vox.roof[k]}
}
fn beach_byte(k:i32)->i32{
    // bit 7 是当前水面，低五位为脚下层高。折射与白浪依据实际水位。
    (if world.vox.depth[k]>0 {128} else {0})+min(63,world.vox.roof[k]+9)
}
fn shore_pack(k:i32){
    let a=k-k%3
    world.vox.coast[k/3]=beach_byte(a)+256*beach_byte(a+1)+65536*beach_byte(a+2)
}
fn water_gap(k:i32)->bool{
    let level=world.vox.sea-1
    if k<0 {return true}
    world.vox.roof[k]<=level or world.vox.mixed[k] and tile_at(k,level+1)==0
}
fn flood_cell(k:i32){
    alias v=world.vox
    if k<0 or v.depth[k]!=0 or not water_gap(k) {return}
    v.depth[k]=max(1,v.sea-v.roof[k])
    v.water_queue.push(k)
    v.intakes.push(k)
    shore_pack(k)
    dirty(k)
}
fn flood_wave(count:i32){
    alias v=world.vox
    let finish=min(v.offset+count,v.water_queue.len())
    for head in v.offset..finish {
        let k=v.water_queue[head]
        for n in 0..4 {
            let next=next_to(k,n)
            if next>=0 and v.depth[next]==0 {flood_cell(next)}
        }
    }
    v.offset=finish
    if finish==v.water_queue.len(){v.water_queue.clear()
        v.offset=0}
}
fn touch_water(k:i32){
    alias v=world.vox
    if not water_gap(k) {v.depth[k]=0}
    else if v.depth[k]>0 {v.depth[k]=max(1,v.sea-v.roof[k])}
    else {
        for dir in 0..4 {
            let p=next_to(k,dir)
            if wet(p) {flood_cell(k)
                break}
        }
    }
    shore_pack(k)
}
fn recede(level:i32){
    alias v=world.vox
    v.sea=clamp(level,-8,22)
    v.intakes.clear()
    v.water_queue.clear()
    v.offset=0
    for k in 0..2304 {
        v.depth[k]=0
        if k%3==2 {shore_pack(k)}
    }
    for i in 0..48 {
        flood_cell(i)
        flood_cell(i+2256)
        flood_cell(i*48)
        flood_cell(i*48+47)
    }
    for n in 0..36 {v.revision[n]=v.serial+1+n}
    v.serial+=37
}
fn tide_step(dt:fix){
    alias v=world.vox
    v.elapsed+=dt
    if v.elapsed>0.076 {
        v.elapsed=0.0
        if v.water_queue.len()>0 {flood_wave(128)}
    }
}
