# Repository discovery benchmark

Run `flutter test --no-pub --reporter expanded tool/repository_discovery_benchmark_test.dart`. The test creates temporary repositories, generated source/build/dependency trees, an independent nested repository, an invalid marker with a valid descendant, overlapping roots and a symlink loop on Unix. Fixture creation is outside the timing. The timed operation is Auto-discover before registration.

| Run | Median of three | Directories visited | Git calls | Valid results | Invalid markers | Provider API calls |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Baseline (macOS) | 96 ms | 254 | 6 | 4 | 1 | 0 |

The fixture contains 2,880 generated files beneath two valid worktrees. The baseline scanner enumerates those file entries as part of its directory listings. Linked worktree coverage is in the existing functionality suite. Peak memory and inaccessible-directory behavior are unmeasured in this fixture.
