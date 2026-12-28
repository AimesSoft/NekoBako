module counter_double : sim
use counter.increment

patch double_step on increment {
    map(value) { value * 2 }
}
