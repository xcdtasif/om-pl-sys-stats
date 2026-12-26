# SysStats

A bar widget for the Omarchy shell that shows CPU, GPU, memory and network usage:

<img src="assets/bar.png" width="357" alt="SysStats on both sides of the bar clock">

| Label | Stat                                                   |
| ----- | ------------------------------------------------------ |
| `CU`  | CPU usage %                                            |
| `GU`  | Intel GPU busy %, estimated from RC6 idle residency    |
| `MU`  | Memory usage %                                         |
| `TS`  | Download + upload on physical network interfaces, Mbps |

Each value is three digits, capped at 999, and refreshes every 2 seconds. The
widget reads `/proc` and `/sys` directly and starts no background processes.

The widget can sit on the bar more than once. Each copy shows the stats in its
`items` setting (`cpu`, `gpu`, `mem`, `net`); an empty or missing list shows all
four. The steps below place `CU GU` left of the clock and `MU TS` right of it.
Drag either copy to move it.

## Install

```bash
omarchy plugin add https://github.com/xcdtasif/om-pl-sys-stats.git --yes
```

This clones the plugin into `~/.config/omarchy/plugins/xcdtasif.sys-stats/`
without putting it on the bar. Omarchy can place only one copy of a widget, so
the next command puts both copies on the bar and gives each its stats:

```bash
f=~/.config/omarchy/shell.json
[ -f "$f" ] || cp "$OMARCHY_PATH/config/omarchy/shell.json" "$f"
cp "$f" "$f.bak.$(date +%Y%m%d-%H%M%S)"
jq '.bar.layout |= (with_entries(.value |= map(select(.id != "xcdtasif.sys-stats")))
  | .centerBegin = [{"id":"xcdtasif.sys-stats","items":["cpu","gpu"]}] + (.centerBegin // [])
  | .centerEnd   = [{"id":"xcdtasif.sys-stats","items":["mem","net"]}] + (.centerEnd // []))' "$f" > "$f.tmp" && mv "$f.tmp" "$f"
omarchy restart shell
```

Running it again does no harm: it removes any copies already on the bar before
adding the two.

## Update

```bash
omarchy plugin update xcdtasif.sys-stats
omarchy restart shell
```

The update shows the changes and asks before applying them. If they fill the
screen, press `q` to get to the question. Your bar layout is kept.

## Uninstall

```bash
omarchy plugin disable xcdtasif.sys-stats
omarchy plugin remove xcdtasif.sys-stats --yes
```

`disable` takes one copy off the bar. `remove` takes the other off and deletes
the plugin folder. The plugin keeps no other files.

Each install also saved a copy of your bar config as
`~/.config/omarchy/shell.json.bak.<timestamp>`. These aren't part of the plugin
and uninstall leaves them alone. Delete them once you no longer need them:

```bash
rm ~/.config/omarchy/shell.json.bak.*
```

## Notes

- `GU` reads the Intel GPU only. On a machine without one it stays at `000`.
- `TS` counts only interfaces backed by hardware, so traffic through tunnels
  such as Tailscale or WireGuard is not counted twice.

## Formatting

Markdown and JSON files are formatted with Prettier:

```bash
npx --yes prettier@3.10.3 --write .
```

Use `--check` instead of `--write` to list unformatted files without changing
them.

## License

[MIT](LICENSE)
