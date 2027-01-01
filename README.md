# bench

Programs in [Wyve](https://github.com/wyve-lang/wyve) that are there to be measured, and how to measure them.

`arena/` has the 24 jobs of [CompilerBench](https://github.com/CompilerBench/leaderboards), written as one writes Wyve: with the standard library first, and nothing worked out ahead of time. It is being prepared, and is not on their page yet.

The workflow *Arena* builds `wyvec` from a commit, fetches CompilerBench, puts `arena/` into it, and lets it run everything in its own way: it checks every answer, the unit tests, the eight change requests and the two broken programs, and then measures. The machine is the kind that they use. Numbers from one run on a shared machine are for finding out what to improve, and are not results.
