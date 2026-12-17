# Contributing

Build with Xcode Command Line Tools that support arm64 and a macOS 13 deployment target. Run `./build.sh` and `./test.sh` before submitting changes. Use the hardware check in the [README](README.md) when changing the sampler on Apple silicon.

- Keep sampling off the main thread. Show unavailable readings as a dash and distinguish them from a measured zero.
- For sensor changes, include the chip variant, macOS version, units, and the independent reading used for comparison. Avoid assumptions based on a different chip family.
- For interface changes, check narrow windows, light and dark appearances, and keyboard navigation. Keep instructions in help text or documentation.
- Use synthetic data in examples. Remove process names, serial numbers, network addresses, and local paths from reports and screenshots.
- Update both README files when changing behavior or build steps.

Open a focused pull request with a short description and the checks you ran. Contributions are licensed under the [MIT License](LICENSE).
