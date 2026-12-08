# jobq-file-queue

File queue for small shell jobs. Jobs move through pending, claimed, done, and failed directories under one root. No daemon, no database.

## Why

Cron scripts and shell workers need a handoff that survives a reboot. A directory tree plus atomic rename is enough for low-volume batches.

## Behavior

- `add` writes one `.job` file to `pending/`.
- `claim` takes the oldest pending file and records an owner in `claimed/`.
- `done` and `fail` move claimed files to their final state.
- A queue lock serializes claim; lock waits are bounded by `lock_timeout`.
- Job ids are timestamp, pid, and `$RANDOM`; filenames sort by time.
- `status` prints counts only; `list` prints ids per state.
- Missing config falls back to `.jobq` and owner from `id -un`.
- Empty payloads and unknown commands exit non-zero.

## Usage

```sh
./bin/jobq init
./bin/jobq add 'build docs'
./bin/jobq claim alice
./bin/jobq done 1712345678-4242-12345
./bin/jobq status
```

Config is flat YAML:

```yaml
root: .jobq
lock_timeout: 10
max_attempts: 3
owner: local
```

## Caveats

- Not for high contention; claim scans a flat directory.
- Claimed jobs stay claimed if a worker dies.
- Requeue a stale claim by moving its file back to `pending/`.
- Payloads are opaque text. This does not validate JSON.
- No retry counter yet; `max_attempts` is read but unused.

## Tests

```sh
./tests/run.sh
```
