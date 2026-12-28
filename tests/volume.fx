module volume_test : sim
use std.game.*
use neko.app.*
use neko.voxels.*
use neko.orbit.*
use neko.iso.*

struct WitnessState { written:i32, bad:i32, tests:i32 }
var witness: WitnessState = default

fn compare(a:i32,b:i32){
    witness.tests+=1
    if a!=b {witness.bad+=1}
}

// 64 种运行时材料填满两个相邻方柱。读回并替换奇数层，确认高位不会污染邻居。
// 留一条位于地下和一条位于地上的通道，再依次移除最高点与最低点。
system inspect in pre_update {
    if time.frame==1 {
        let k=cell(-8,0)
        let j=cell(-9,0)
        for i in 0..64 {
            new_matter(64+i,"Ceramic",900+i,1000+i,7)
            tile_write(if i<32{k}else{j},i%32-8,64+i)
            witness.written+=1
        }
        for i in 0..64 {
            let c=if i<32{k}else{j}
            let y=i%32-8
            compare(tile_at(c,y),64+i)
            compare(face_art(64+i,true),1000+i)
            if i%2==1 {tile_write(c,y,i%63+1)}
        }
        for i in 0..64 {
            let c=if i<32{k}else{j}
            compare(tile_at(c,i%32-8),if i%2==1{i%63+1}else{64+i})
        }
        tile_write(k,-3,0)
        tile_write(k,10,0)
        cut_to(-3)
        compare(slice_top(k),-4)
        cut_to(10)
        compare(slice_top(k),9)
        cut_to(23)
        tile_write(k,-8,0)
        tile_write(k,23,0)
        compare(vox.floor[k],-7)
        compare(vox.roof[k],22)
        compare(tile_at(j,22),126)
        tile_write(k,24,10)
        tile_write(k,22,128)
        tile_write(k,-9,20)
        compare(tile_at(k,22),94)
        compare(tile_at(k,24),0)
        compare(cell(24,0),-1)
        compare(tile_at(cell(-25,0),2),0)
    }
}
