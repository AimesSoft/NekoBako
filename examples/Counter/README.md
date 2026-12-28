# Counter

在这个目录下运行 `../../bin/neko check` 检查全部模块。入口生成一个带有 `Counter` 组件的实体，每帧 `update` 阶段的系统给它加一。图形窗口只读取已提交的组件快照。

```sh
../../bin/neko sim --frames 3 --dump
../../bin/neko sim --frames 3 --dump --mod mods/double.fx
../../bin/neko run --mod mods/double.fx
```

前两条命令的 `Counter.value` 分别为 3 和 6。模组通过 `map` 将每次递增的值翻倍，只有显式传入 `--mod` 才会加载。运行图形窗口时按 Esc 退出。
