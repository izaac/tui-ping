# tui-ping CLI scenarios

Black box CLI checks run by [bbt](https://github.com/LionelDraghi/bbt). Run them from the repository
root with `just bbt`. Every scenario exits during argument parsing, so no ping process is spawned.

## CLI checks

### Scenario: long version flag

- When I run `bin/tui_ping --version`
- Then the output matches `tui-ping [0-9]+\.[0-9]+\.[0-9]+`
- And the exit code is `0`

### Scenario: short version flag

- When I run `bin/tui_ping -v`
- Then the output matches `tui-ping [0-9]+\.[0-9]+\.[0-9]+`
- And the exit code is `0`

### Scenario: uppercase version flag

- When I run `bin/tui_ping -V`
- Then the output matches `tui-ping [0-9]+\.[0-9]+\.[0-9]+`
- And the exit code is `0`

### Scenario: long help flag

- When I run `bin/tui_ping --help`
- Then the output contains `Usage: tui-ping [OPTIONS] [HOST]`
- And the output contains `-b, --buffer`
- And the output contains `-n, --watch-interval`
- And the output contains `--ymin`
- And the output contains `--ymax`
- And the exit code is `0`

### Scenario: short help flag

- When I run `bin/tui_ping -h`
- Then the output contains `Usage: tui-ping [OPTIONS] [HOST]`
- And the exit code is `0`

### Scenario: unknown option

- When I run `bin/tui_ping --bogus`
- Then the exit code is `2`
- And the error output contains `unknown option: --bogus`
- And the error output contains `Try 'tui-ping --help' for more information.`

### Scenario: invalid watch interval

- When I run `bin/tui_ping -n 0`
- Then the exit code is `2`
- And the error output contains `invalid watch interval: 0`
- And the error output contains `Try 'tui-ping --help' for more information.`

### Scenario: missing buffer argument

- When I run `bin/tui_ping -b`
- Then the exit code is `2`
- And the error output contains `option requires an argument: -b`
- And the error output contains `Try 'tui-ping --help' for more information.`

### Scenario: invalid ymin value

- When I run `bin/tui_ping --ymin abc`
- Then the exit code is `2`
- And the error output contains `invalid --ymin value: abc`
- And the error output contains `Try 'tui-ping --help' for more information.`

### Scenario: extra positional argument

- When I run `bin/tui_ping host-a host-b`
- Then the exit code is `2`
- And the error output contains `unexpected argument: host-b`
- And the error output contains `Try 'tui-ping --help' for more information.`
