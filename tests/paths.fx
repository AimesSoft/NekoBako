module test.paths : sim
use std.game.*
use neko.app.*
use neko.grid.*

struct FloorplanState { map: Routes, bad: i32, first: i32, second: i32 }
var floorplan: FloorplanState = default

system doors in pre_update {
    alias f=floorplan
    if time.frame==1 {
        reset_grid(&f.map,5,3)
        for i in 0..2 {f.map.open[i*5+1]=false}
        chart_paths(&f.map,0)
        f.first=outward(f.map,0,2)
        if f.map.cost[2]!=6 or f.map.cost[6]!=-1 {f.bad+=1}
        if outward(f.map,2,0)!=-1 or outward(f.map,0,1)!=-1 or outward(f.map,-1,2)!=-1 {f.bad+=1}
        if adjacent(4,0,5,3)!=-1 or adjacent(5,2,5,3)!=-1 {f.bad+=1}
    }
    if time.frame==2 {
        f.map.open[1]=true
        chart_paths(&f.map,0)
        f.second=outward(f.map,0,2)
        if f.map.cost[2]!=2 or f.map.order.len()!=14 {f.bad+=1}
        if outward(f.map,2,5)!=-1 or outward(f.map,1,1)!=-1 {f.bad+=1}
    }
    if time.frame==3 {
        chart_paths(&f.map,6)
        if f.map.order.len()!=0 or f.map.cost[2]!=-1 {f.bad+=1}
        reset_grid(&f.map,-3,2)
        chart_paths(&f.map,0)
        if f.map.parent.len()!=0 or f.map.root!=-1 {f.bad+=1}
    }
}
