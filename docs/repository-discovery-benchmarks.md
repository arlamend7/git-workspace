# Repository discovery benchmark

Run `flutter test --no-pub --reporter expanded tool/repository_discovery_benchmark_test.dart`. The test creates temporary repositories, generated source/build/dependency trees, an independent nested repository, an invalid marker with a valid descendant, overlapping roots and a symlink loop on Unix. Fixture creation is outside the timing. The timed operation is Auto-discover before registration.

| Run | Median of three | Directories visited | Git calls | Valid results | Invalid markers | Provider API calls |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Baseline (macOS) | 96 ms | 254 | 6 | 4 | 1 | 0 |

The fixture contains 2,880 generated files beneath two valid worktrees. The baseline scanner enumerates those file entries as part of its directory listings. Linked worktree coverage is in the existing functionality suite. Peak memory and inaccessible-directory behavior are unmeasured in this fixture.

After repository-boundary pruning, the same fixture took a median of **35 ms**, visited **7 directories**, ran **5 Git calls**, returned **3 repositories** and skipped the same invalid marker. The fourth baseline repository is independently nested and is discoverable when monitored explicitly. Default discovery avoided 247 directory visits and enumeration of all 2,880 generated fixture files.

The final isolated run after streaming traversal took a median of **32 ms**. It retained the same 7 visits, 5 Git calls, 3 valid results, 1 invalid marker and 0 API calls. A concurrent full-suite run took 38 ms. Timing is specific to this machine and fixture; the directory and subprocess counts are the more stable comparison.
