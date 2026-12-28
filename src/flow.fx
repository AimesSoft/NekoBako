module neko.flow : sim
use neko.voxels.*

// 材料表由游戏决定。源头与下游都写入整数体素，流量压成每格 4 位。
// 0 表示未流动（包括源头），1..8 是横向余量，9 是有上游的垂直水柱。
// 10 表示从海床孔洞灌入的海水。只占据内部的空腔，不会替换外海。
resource streams {
    water:i32
    lava:i32
    basalt:i32
    sand:i32
    ember:i32
    gravity:i32
    weights:[i64;6912]
    flags:[i64;2304]
    bits:[i64;32]
    digits:[i64;12]
    queue:[i32]
    head:i32
    until:i32
    clock:fix
    fires:[i32]
    broken:[i32]
    reactions:[i32]
    volume:i32
    frame:i32
    sleeping:[i32]
    submerged:[i32]
    salt_mask:[i64;2304]
    last_tide:i32
    rinse:i32
}
fn fluid_setup(water:i32,lava:i32,rock:i32,sand:i32,ember:i32){
    alias f=world.streams
    f.water=water
    f.lava=lava
    f.basalt=rock
    f.sand=sand
    f.ember=ember
    f.gravity=50
    f.last_tide=world.vox.sea
    f.rinse=-1
    var m:i64=1
    for i in 0..32{f.bits[i]=m
        m*=2}
    m=1
    for i in 0..12 {f.digits[i]=m
        m*=16}
}
fn liquid(m:i32)->bool{m>0 and (m==world.streams.water or m==world.streams.lava)}
fn volume_at(k:i32,y:i32)->i32{
    if k<0 or k>=2304 or y< -8 or y>23{return 0}
    i32(world.streams.weights[k*3+(y+8)/12]/world.streams.digits[(y+8)%12]%16)
}
fn volume_write(k:i32,y:i32,n:i32){
    alias f=world.streams
    let prev=volume_at(k,y)
    if prev==n{return}
    if prev==0 {f.volume+=1}
    else if n==0{f.volume-=1}
    f.weights[k*3+(y+8)/12]+=i64(n-prev)*f.digits[(y+8)%12]
    dirty(k)
}
fn stir(k:i32,y:i32){
    alias f=world.streams
    if k<0 or k>=2304 or y< -8 or y>23 {return}
    let bit=f.bits[y+8]
    if f.flags[k]/bit%2!=0{return}
    let m=tile_at(k,y)
    if m==0 or m!=f.water and m!=f.lava and m!=f.sand and m!=f.ember {return}
    f.flags[k]+=bit
    f.queue.push(packed(k,y))
}
fn jostle(k:i32,y:i32){
    for n in 0..4 {stir(next_to(k,n),y)}
    stir(k,y+1)
    stir(k,y-1)
}
// 挖掉洞顶以后，接通海面的积水与外海合并。不能继续把水格当成
// 海床，否则折射会留下整片假浅滩。仅合并 10 号海水，保留泉眼与流柱。
fn join_sea(k:i32)->bool{
    if k<0 or k>=2304 or not wet(k) or world.streams.salt_mask[k]==0 {return false}
    var joined=false
    for n in 0..32 {
        let h=peek(k)
        if h< -8 or h>=world.vox.sea or volume_at(k,h)!=10 {break}
        volume_write(k,h,0)
        tile_write(k,h,0)
        joined=true
    }
    if joined {touch_water(k)}
    joined
}
fn material_edit(k:i32,y:i32,m:i32){
    if k<0 or k>=2304 or y< -8 or y>23 or m<0 or m>=64+world.masonry.count or m>127 {return}
    let old=tile_at(k,y)
    if old==m and volume_at(k,y)==0{return}
    let pos=packed(k,y)
    alias f=world.streams
    if old==f.lava or old==f.ember {member(&f.fires,pos,false)}
    if (m==f.lava or m==f.ember) and f.fires.len()<144 {f.fires.push(pos)}
    volume_write(k,y,0)
    tile_write(k,y,m)
    touch_water(k)
    if m==0 and join_sea(k) {world.vox.intakes.push(k)}
    stir(k,y)
    jostle(k,y)
    if m==0 and y<world.vox.sea {open_seam(k,y)}
}
fn gravity_rule(n:i32){
    alias f=world.streams
    let before=f.gravity
    f.gravity=clamp(n,0,100)
    if before==0 and f.gravity>0 {
        for p in f.sleeping {stir(p/32,p%32-8)}
        f.sleeping.clear()
    }
}
fn immersed(k:i32,y:i32)->bool{
    if y>world.vox.sea or not wet(k){return false}
    if k<0 or y>peek(k) {return true}
    if not world.vox.mixed[k] {return false}
    for layer in y..(world.vox.sea+1) {
        if tile_at(k,layer)!=0 {return false}
    }
    true
}
// 海面仍由列深度表示，内部空腔有真实水格。挖开薄壁时从破口开始，
// 和流泉共用分帧队列，沿上下左右传压。封住洞口后水会留在低处。
fn sea_pocket(k:i32,y:i32){
    if k<0 or k>=2304 or y< -8 or y>=world.vox.sea {return}
    alias f=world.streams
    let old=tile_at(k,y)
    if old==f.lava or old==f.ember {cool_at(k,y)
        return}
    if old!=0 or immersed(k,y) {return}
    tile_write(k,y,f.water)
    volume_write(k,y,10)
    let bit=f.bits[y+8]
    if f.salt_mask[k]/bit%2==0 {
        f.salt_mask[k]+=bit
        f.submerged.push(packed(k,y))
    }
    touch_water(k)
    stir(k,y)
}
fn open_seam(k:i32,y:i32){
    if immersed(k,y){
        for n in 0..4 {sea_pocket(next_to(k,n),y)}
        sea_pocket(k,y-1)
        return
    }
    for n in 0..4{
        let p=next_to(k,n)
        if immersed(p,y) {sea_pocket(k,y)
            return}
    }
    if immersed(k,y+1) {sea_pocket(k,y)}
}
fn seepage(){
    alias v=world.vox
    alias f=world.streams
    if f.last_tide!=v.sea {
        f.last_tide=v.sea
        f.rinse=f.submerged.len()-1
    }
    if f.rinse>=0 {
        let n=min(56,f.rinse+1)
        for _i in 0..n {
            let pos=f.submerged[f.rinse]
            let k=pos/32
            let y=pos%32-8
            let owns=volume_at(k,y)==10
            if not owns or y>=v.sea {
                if owns {material_edit(k,y,0)}
                f.salt_mask[k]-=f.bits[y+8]
                let last=f.submerged.len()-1
                if last!=f.rinse {f.submerged[f.rinse]=f.submerged[last]}
                let removed=f.submerged.pop()
            }else{stir(k,y)}
            f.rinse-=1
        }
    }
    let n=min(24,v.intakes.len())
    for _i in 0..n {
        let k=v.intakes[v.intakes.len()-1]
        v.intakes.pop()
        if not wet(k) {continue}
        join_sea(k)
        let lo=max(-8,peek(k)+1)
        for dir in 0..4{
            let p=next_to(k,dir)
            if p<0 or not v.mixed[p] {continue}
            for y in lo..v.sea {
                if y<peek(p) and tile_at(p,y)==0 {sea_pocket(p,y)}
            }
        }
    }
}
fn can_hold(k:i32,y:i32)->bool{
    if y<=-8 {return true}
    let m=tile_at(k,y-1)
    m!=0 and m!=world.streams.water and m!=world.streams.lava
}
fn supply(k:i32,y:i32,m:i32)->i32{
    if tile_at(k,y+1)==m {return 9}
    var best=0
    for n in 0..4{
        let p=next_to(k,n)
        if p>=0 and tile_at(p,y)==m and can_hold(p,y) {
            let u=volume_at(p,y)
            if u==10 {continue}
            let level=if u==0 or u==9 {if m==world.streams.water {8} else {4}}else{u}
            best=max(best,level-1)
        }
    }
    best
}
fn cool_at(k:i32,y:i32){
    alias f=world.streams
    let m=tile_at(k,y)
    if m!=f.lava and m!=f.ember{return}
    material_edit(k,y,f.basalt)
    if f.reactions.len()<24 {f.reactions.push(packed(k,y))}
}
fn drip(k:i32,y:i32,m:i32,power:i32){
    alias f=world.streams
    if k<0 or k>=2304 or y< -8 or y>23 or power<=0 {return}
    let old=tile_at(k,y)
    if old==m {
        let level=volume_at(k,y)
        if level>0 and power>level {
            volume_write(k,y,power)
            stir(k,y)
        }
        return
    }
    if old==f.lava or old==f.ember {
        if m==f.water {cool_at(k,y)}
        return
    }
    if old!=0 or immersed(k,y){return}
    tile_write(k,y,m)
    volume_write(k,y,power)
    touch_water(k)
    stir(k,y)
    if m==f.lava and f.fires.len()<144 {f.fires.push(packed(k,y))}
    // 发出真正被熔岩淹没的三维格子。游戏按脚底高度结算，
    // 不能因为地下岩浆进入某列就摧毁屋顶上的物件。
    if m==f.lava and f.broken.len()<160 {f.broken.push(packed(k,y))}
}
fn wet_neighbor(k:i32,y:i32)->bool{
    let water=world.streams.water
    if tile_at(k,y+1)==water or tile_at(k,y-1)==water {return true}
    for n in 0..4{
        let p=next_to(k,n)
        if tile_at(p,y)==water or immersed(p,y) and tile_at(p,y)==0{return true}
    }
    false
}
fn react(k:i32,y:i32,m:i32){
    alias f=world.streams
    if m==0{return}
    if m==f.sand {
        if y<=-8 or tile_at(k,y-1)!=0{return}
        if f.gravity==0 {
            let p=packed(k,y)
            if not f.sleeping.contains(p) {f.sleeping.push(p)}
            return
        }
        material_edit(k,y,0)
        material_edit(k,y-1,m)
        return
    }
    if m==f.lava or m==f.ember{
        if wet_neighbor(k,y) {cool_at(k,y)
            return}
        if m==f.ember {return}
    }
    if not liquid(m){return}
    let v=volume_at(k,y)
    if v==10 {
        if y>=world.vox.sea {return}
        if y==peek(k) and join_sea(k) {world.vox.intakes.push(k)
            return}
        sea_pocket(k,y-1)
        for n in 0..4 {sea_pocket(next_to(k,n),y)}
        sea_pocket(k,y+1)
        return
    }
    var amount=if m==f.water {8}else{4}
    if v>0{
        let power=supply(k,y,m)
        if power<=0 {
            material_edit(k,y,0)
            return
        }
        if power!=v {
            volume_write(k,y,power)
            jostle(k,y)
        }
        if power<9{amount=power}
    }
    if not can_hold(k,y){
        drip(k,y-1,m,9)
        return
    }
    if amount<=1{return}
    for n in 0..4{
        drip(next_to(k,n),y,m,amount-1)
    }
}
fn flow_step(dt:fix){
    seepage()
    alias f=world.streams
    if f.queue.len()==0 {return}
    f.clock+=dt
    if f.head>=f.until {
        let period=clamp(0.129-fix(f.gravity)*0.001,0.037,0.115)
        if f.clock<period {return}
        f.clock=min(period,f.clock-period)
        f.until=f.queue.len()
        f.frame+=1
    }
    let end=min(f.until,f.head+40)
    for i in f.head..end{
        let pos=f.queue[i]
        let k=pos/32
        let y=pos%32-8
        f.flags[k]-=f.bits[y+8]
        react(k,y,tile_at(k,y))
    }
    f.head=end
    if end==f.queue.len() {
        f.head=0
        f.until=0
        f.queue.clear()
        f.clock=0.0
    }else if f.head>=4096 and f.head==f.until{
        var remain:[i32]=[]
        for i in f.head..f.queue.len(){remain.push(f.queue[i])}
        f.queue=remain.clone()
        f.head=0
        f.until=0
    }
}

// 液面厚度由输入流量决定，顶部保留一条石岸，不改变逻辑格心。
fn flow_gap(k:i32,y:i32)->fix{
    if k<0 or y< -8 or y>23{return 0.0}
    let m=tile_at(k,y)
    if not liquid(m) or tile_at(k,y+1)==m{return 0.0}
    liquid_depth(m==world.streams.water,volume_at(k,y))
}
fn liquid_depth(is_water:bool,p:i32)->fix{
    if p==10 {return 0.054}
    if p==9 or p==0 {return 0.098}
    if p>10 {return 0.0}
    if is_water {0.105+fix(8-p)*0.042} else {max(0.0,0.075+fix(4-p)*0.055)}
}
