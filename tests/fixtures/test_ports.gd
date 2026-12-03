class_name TestPorts
extends RefCounted
## Hands out a UDP port no other test in this run has been given.
##
## Lives outside tests/unit so GUT does not scan it for tests.
##
## **Why this exists.** Tests that bind a socket used to pick a port at random
## out of a few hundred and hope. Hope is not a strategy for about seven draws:
## roughly one run in twenty, two tests drew the same number while the first
## was still holding it, and the second failed to bind. That produced a red run
## that nobody could reproduce — three failed asserts in one test, gone on the
## next run — and it sat in docs/testing.md as unexplained for a day before the
## engine error underneath it ("Couldn't create an ENet host") named the cause.
##
## Counting is enough within one run. A port is never handed out twice in a
## process.
##
## **Two runs at once.** This project is worked on in several git worktrees, and
## two suites can run side by side. When every process counted from the same
## fixed numbers, they took the same ports in the same order and the second to
## bind failed (docs/test-audit.md FW29). So each process takes its own block of
## `BLOCK_SIZE` ports, chosen from its process id, and counts inside that.
## Two runs still share a block one time in `BLOCK_COUNT`; a probe could rule
## that out, but see the next paragraph.
##
## **No probe bind.** Checking a port by binding it would push an engine error
## on the attempt that failed, and GUT fails a test for an engine error it was
## not told to expect — so the check would cause the thing it was meant to
## prevent. The same is why `NetHarness` no longer retries on a failed bind.
##
## Each caller takes its own band inside the block, so two scripts cannot meet
## in the middle. Every block sits between 43000 and 48999: clear of the game's
## own default of 42420, which a developer may well have a copy of the game
## sitting on, and below 49152, where the operating system picks ports for its
## own outgoing connections.


## Where the first block starts, how wide each block is, and how many there are.
const FIRST_BLOCK: int = 43000
const BLOCK_SIZE: int = 500
const BLOCK_COUNT: int = 12

## Each caller's band, as an offset into the process's block. `NetHarness`
## starts about two hundred matches a run, so it gets the wide band.
const LOBBY_BASE: int = 0
const LAUNCH_BASE: int = 50
const TRANSPORT_BASE: int = 100
const HARNESS_BASE: int = 150

## How many ports each band holds. Past that, a band starts again at its first
## port, which the test that took it closed long ago.
const BAND_WIDTH: Dictionary[int, int] = {
	LOBBY_BASE: 50,
	LAUNCH_BASE: 50,
	TRANSPORT_BASE: 50,
	HARNESS_BASE: 350,
}


static var _taken: Dictionary[int, int] = {}

## This process's block, worked out on first use. -1 until then.
static var _block: int = -1


## The next unused port in `base`'s band of this process's block.
static func next(base: int) -> int:
	var offset: int = _taken.get(base, 0)
	_taken[base] = offset + 1
	return block_start() + base + offset % BAND_WIDTH[base]


## The first port of this process's block.
static func block_start() -> int:
	if _block < 0:
		# Windows process ids are multiples of four, so the last two bits say
		# nothing and are dropped before picking a block.
		_block = (OS.get_process_id() / 4) % BLOCK_COUNT
	return FIRST_BLOCK + _block * BLOCK_SIZE
