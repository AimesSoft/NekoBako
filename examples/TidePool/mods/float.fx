module pool_float : sim
use pool.falling

patch suspend_sand on falling {
    map(n) { 0 }
}
