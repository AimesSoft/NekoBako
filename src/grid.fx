// 四邻接网格的最短路树。按行存放，格子编号 = 行号 * width + 列号。
// 在出入口或路障改变时重算一次，整群行人共享结果。等距路线按东南西北固定择一。
module neko.grid : sim

struct Routes {
    width:i32
    height:i32
    root:i32
    open:[bool]
    parent:[i32]
    cost:[i32]
    order:[i32]
}
fn reset_grid(net:inout Routes,width:i32,height:i32,walkable:bool=true){
    net.root=-1
    net.width=0
    net.height=0
    net.open.clear()
    net.order.clear()
    net.parent.clear()
    net.cost.clear()
    if width<=0 or height<=0 or i64(width)*i64(height)>2147483647 {return}
    net.width=width
    net.height=height
    for i in 0..(width*height) {
        net.open.push(walkable)
        net.parent.push(-1)
        net.cost.push(-1)
    }
}
fn adjacent(key:i32,side:i32,width:i32,height:i32)->i32 {
    if width<=0 or height<=0 or key<0 or key/width>=height {return -1}
    if side==0 and key%width+1<width {return key+1}
    if side==1 and key/width+1<height {return key+width}
    if side==2 and key%width>0 {return key-1}
    if side==3 and key>=width {return key-width}
    -1
}
fn chart_paths(net:inout Routes,origin:i32){
    net.root=-1
    for n in net.order {
        net.parent[n]=-1
        net.cost[n]=-1
    }
    net.order.clear()
    if origin<0 or origin>=net.open.len() or not net.open[origin] {return}
    net.root=origin
    net.parent[origin]=origin
    net.cost[origin]=0
    net.order.push(origin)
    for head in 0..net.open.len() {
        if head>=net.order.len() {break}
        let p=net.order[head]
        for side in 0..4 {
            let v=adjacent(p,side,net.width,net.height)
            if v<0 or not net.open[v] or net.parent[v]>=0 {continue}
            net.parent[v]=p
            net.cost[v]=net.cost[p]+1
            net.order.push(v)
        }
    }
}
// 从树上的某点前往其子树中的目标。不存在这样的分支时返回 -1。
fn outward(net:Routes,source:i32,to:i32)->i32{
    if source<0 or source>=net.cost.len() or to<0 or to>=net.cost.len() {return -1}
    let distance=net.cost[to]-net.cost[source]
    if net.cost[source]<0 or distance<=0 {return -1}
    var id=to
    for i in 1..distance {id=net.parent[id]}
    if net.parent[id]==source {id} else {-1}
}
